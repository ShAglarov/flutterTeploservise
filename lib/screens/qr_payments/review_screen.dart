import 'dart:async';

import 'package:dio/dio.dart' show DioException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/finance_api.dart';
import '../../finance/finance_sync.dart';
import '../../models/permission_key.dart';
import '../../providers/connectivity_provider.dart';
import '../../services/background_process_gate.dart';
import '../../services/permission_service.dart';
import '../../services/qr_payments_service.dart';
import '../../services/realtime_event_bus.dart';
import '../../services/tenant_service.dart';
import '../../utils/money_format.dart';
import 'decision_screen.dart';
import 'qr_guidance.dart';

class QrReviewScreen extends ConsumerStatefulWidget {
  const QrReviewScreen({super.key});

  @override
  ConsumerState<QrReviewScreen> createState() => _QrReviewScreenState();
}

class _QrReviewScreenState extends ConsumerState<QrReviewScreen>
    with FinanceLiveState<QrReviewScreen> {
  late final AppLifecycleListener _lifecycle;
  late final BackgroundProcessGate _gate;
  late final StreamSubscription<BackgroundProcessMode> _gateChanges;
  late final StreamSubscription<List<RealtimeDomainEvent>> _payments;
  Timer? _fallback;
  int _generation = 0;
  bool _foreground =
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool _manualOnly = false;
  bool _current = false;
  bool _scheduled = false;
  int? _pendingOffset;
  late final QrPaymentsService _api;
  int _offset = 0;
  bool _busy = false;
  String? _error;
  bool _bankDisconnected = false;
  QrTransferPage? _page;
  QrDecisionPage? _records;
  bool _history = false;

  @override
  void initState() {
    super.initState();
    _api = ref.read(qrPaymentsProvider);
    _gate = ref.read(backgroundProcessGateProvider);
    _gateChanges = _gate.modeChanges.listen((mode) {
      if (mode == BackgroundProcessMode.active) {
        _requestRefresh();
      } else {
        _pause();
      }
    });
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _foreground = state == AppLifecycleState.resumed;
        if (_foreground) {
          _requestRefresh();
        } else {
          _pause();
        }
      },
    );
    // A payment signal only invalidates the list. Bank details always
    // come from the authorised, no-store reviews endpoint.
    final organization = ref.read(currentOrganizationProvider);
    _payments = ref
        .read(realtimeEventBusProvider)
        .onEntitiesCoalesced(const {
          'qr_payment_review',
          'payment_document',
          'cashier_operation',
        }, readsFromServer: true)
        .listen((events) {
          if (!_history &&
              events.any(
                (e) =>
                    e.organizationId == null ||
                    e.organizationId == organization,
              )) {
            _requestRefresh();
          }
        });
  }

  @override
  void dispose() {
    _fallback?.cancel();
    _payments.cancel();
    _gateChanges.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  bool get _canRefresh =>
      mounted &&
      _foreground &&
      _gate.isBackgroundWorkAllowed &&
      ref.read(qrPaymentsProvider) == _api &&
      _api.canReview &&
      !ref.read(isOfflineProvider);

  bool get _active => _current && _canRefresh;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context) != false;
    if (_current == current) return;
    _current = current;
    if (!current) {
      // Keep outstanding work while another route covers this page. A late
      // response is discarded and the same offset is loaded on return.
      _generation++;
      _fallback?.cancel();
      if (_busy) _pendingOffset ??= _offset;
      _busy = false;
    } else if (_history) {
      // Opening a receipt does not change the decisions. Only catch up if
      // a financial signal arrived or a previous GET was interrupted.
      _resumeRefresh();
    } else {
      _requestRefresh();
    }
  }

  void _pause({bool clear = false}) {
    // A GET from the previous connection can outlive a reconnect. Only
    // the current generation owns the spinner and pending refresh.
    _generation++;
    _busy = false;
    _pendingOffset = null;
    _fallback?.cancel();
    if (clear) {
      _page = null;
      _records = null;
    }
  }

  // Signals, reconnects and a return from _open may arrive in the same frame.
  // Only a completed match or decision resets the page to the beginning.
  void _requestRefresh({bool firstPage = false}) {
    // Navigator can complete the form before ModalRoute updates isCurrent.
    if (firstPage && mounted && ref.read(qrPaymentsProvider) == _api) {
      _pendingOffset = 0;
    }
    if (!_canRefresh || _manualOnly) return;
    _fallback?.cancel();
    _pendingOffset ??= _offset;
    _resumeRefresh();
  }

  void _resumeRefresh() {
    if (!_current || _busy || _scheduled || _pendingOffset == null) return;
    _scheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _scheduled = false;
      final offset = _pendingOffset;
      if (!mounted || !_current || _busy || offset == null) return;
      _load(offset == _offset ? null : offset);
    });
    binding.ensureVisualUpdate();
  }

  Future<void> _load([int? offset]) async {
    if (!_active) return;
    _fallback?.cancel();
    if (_busy) {
      _pendingOffset = offset ?? _pendingOffset ?? _offset;
      return;
    }
    _pendingOffset = null;
    _manualOnly = false;
    final generation = _generation;
    final gate = _gate.generation;
    bool current() =>
        _active && generation == _generation && _gate.isGenerationCurrent(gate);
    setState(() {
      _busy = true;
      _error = null;
      _bankDisconnected = false;
      if (offset != null) {
        _page = null;
        _records = null;
      }
      _offset = offset ?? _offset;
    });
    try {
      if (_history) {
        final records = await _api.history(_offset);
        if (current()) setState(() => _records = records);
      } else {
        final result = await _api.reviews(_offset);
        if (current()) setState(() => _page = result);
      }
    } catch (e) {
      if (current()) {
        setState(() {
          _bankDisconnected = isQrBankDisconnected(e);
          _manualOnly =
              _bankDisconnected ||
              e is DioException &&
                  const {401, 403, 404}.contains(e.response?.statusCode);
          if (_manualOnly) _pause(clear: true);
          _error = qrFailure(e);
        });
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _busy = false);
        _resumeRefresh();
        // Older servers can create only private QR rows, with neither
        // a cashier WS event nor a financial revision. Count from the last
        // completed GET, so a slow request cannot overlap the next check.
        if (current() && !_history && !_manualOnly && _pendingOffset == null) {
          _fallback = Timer(const Duration(seconds: 30), _requestRefresh);
        }
      }
    }
  }

  Future<void> _open(QrBankTransfer row, {required bool canDecide}) async {
    if (!_active) return;
    // Возможность решения у перевода не заменяет права сотрудника.
    // Без финансового доступа оставляем доступным просмотр этой строки.
    if (canDecide && row.canResolve) {
      final submitted = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => QrDecisionScreen(api: _api, row: row),
        ),
      );
      _requestRefresh(firstPage: submitted == true);
      return;
    }
    final result = await Navigator.push<QrInvoice>(
      context,
      MaterialPageRoute(
        builder: (_) => _MatchScreen(api: _api, transfer: row),
      ),
    );
    if (!mounted || ref.read(qrPaymentsProvider) != _api) return;
    if (result != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Перевод зачислен на ЛС ${result.account}')),
      );
    }
    _requestRefresh(firstPage: result != null);
  }

  @override
  Widget build(BuildContext context) {
    final valid = ref.watch(qrPaymentsProvider) == _api && _api.canReview;
    ref.listen(qrPaymentsProvider, (_, api) {
      if (api != _api) _pause(clear: true);
    });
    final offline = ref.watch(isOfflineProvider);
    final canDecide =
        valid &&
        ref.watch(currentOrganizationFunctionProvider).hasUk &&
        ref
            .watch(permissionStateProvider)
            .hasPermission(PermissionKey.financeReconcile);
    if (canDecide) {
      final api = ref.watch(financeApiProvider);
      api.startFinanceSync();
      watchFinance(api, _requestRefresh);
    }
    ref.listen(isOfflineProvider, (_, offline) {
      if (offline) {
        _pause(clear: true);
      } else {
        _requestRefresh();
      }
    });
    final warning = !valid
        ? 'Сеанс изменился или нет права сверять переводы.'
        : offline
        ? 'Сверка доступна только при подключении к серверу.'
        : _error;
    final page = warning == null && !_history ? _page : null;
    final records = warning == null && _history && canDecide ? _records : null;
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Сверка переводов по QR'),
        ),
        actions: [
          IconButton(
            onPressed: _busy || offline || !valid ? null : () => _load(0),
            icon: const Icon(Icons.refresh),
            tooltip: 'Обновить',
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              key: ValueKey((_offset, _history)),
              padding: const EdgeInsets.all(16),
              children: [
                if (_busy && page == null && records == null)
                  const LinearProgressIndicator(),
                if (valid && !offline && _bankDisconnected)
                  QrBankNotice(
                    onSettingsClosed: () {
                      _manualOnly = false;
                      _requestRefresh(firstPage: true);
                    },
                  )
                else if (warning != null)
                  Text(
                    warning,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (canDecide && !offline && !_bankDisconnected)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      icon: Icon(
                        _history ? Icons.fact_check_outlined : Icons.history,
                      ),
                      label: Text(
                        _history ? 'К спорным переводам' : 'Принятые решения',
                      ),
                      onPressed: _busy
                          ? null
                          : () {
                              _history = !_history;
                              _load(0);
                            },
                    ),
                  ),
                if (records != null) ...[
                  Text(
                    'Решения по спорным переводам',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (records.items.isEmpty) const Text('Пока нет решений.'),
                  for (final item in records.items) QrDecisionCard(item),
                  Wrap(
                    spacing: 12,
                    children: [
                      if (_offset > 0)
                        TextButton(
                          onPressed: () => _load(_offset - 50),
                          child: const Text('Назад'),
                        ),
                      if (records.more)
                        TextButton(
                          onPressed: () => _load(_offset + 50),
                          child: const Text('Дальше'),
                        ),
                    ],
                  ),
                ],
                if (page != null) ...[
                  Text(
                    'Ожидают сверки: ${page.total}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    page.total == 0
                        ? 'Нет переводов, требующих проверки.'
                        : 'Выберите операцию из выписки и сверьте её со счётом.',
                  ),
                  const SizedBox(height: 12),
                  for (final item in page.items)
                    Card(
                      child: ListTile(
                        key: ValueKey('qr-transfer-${item.id}'),
                        title: Text(
                          '${formatMoney(item.amount)} от ${formatDateRu(item.bookedOn)}',
                        ),
                        subtitle: Text(
                          '${item.reason}\n${item.purpose.isEmpty ? 'Без назначения' : item.purpose}',
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                        ),
                        leading: canDecide && item.canResolve
                            ? const Icon(Icons.fact_check_outlined)
                            : null,
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _open(item, canDecide: canDecide),
                      ),
                    ),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      if (_offset > 0)
                        TextButton(
                          onPressed: () =>
                              _load((_offset - 50).clamp(0, _offset)),
                          child: const Text('Назад'),
                        ),
                      if (_offset + page.items.length < page.total &&
                          page.items.isNotEmpty)
                        TextButton(
                          onPressed: () => _load(_offset + page.items.length),
                          child: const Text('Дальше'),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MatchScreen extends ConsumerStatefulWidget {
  const _MatchScreen({required this.api, required this.transfer});
  final QrPaymentsService api;
  final QrBankTransfer transfer;

  @override
  ConsumerState<_MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends ConsumerState<_MatchScreen> {
  late final _code = TextEditingController(text: widget.transfer.reference);
  final _reason = TextEditingController();
  bool _confirmed = false;
  Object? _lookupRequest;
  bool _sending = false;
  bool get _busy => _sending || _lookupRequest != null;
  bool _uncertain = false;
  String? _error;
  QrInvoice? _invoice;

  bool get _authorized =>
      mounted &&
      ref.read(qrPaymentsProvider) == widget.api &&
      widget.api.canReview &&
      !ref.read(isOfflineProvider);

  @override
  void dispose() {
    _code.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    if (_busy || !_authorized || !widget.transfer.canMatch) return;
    final code = _code.text.trim().toUpperCase();
    final request = Object();
    setState(() {
      _invoice = null;
      _confirmed = false;
      _error = null;
      _reason.clear();
      _lookupRequest = request;
    });
    try {
      final invoice = await widget.api.find(code);
      if (_lookupRequest == request && _authorized) {
        setState(() => _invoice = invoice);
      }
    } catch (e) {
      if (_lookupRequest == request && _authorized) {
        setState(() => _error = qrFailure(e));
      }
    } finally {
      if (mounted && _lookupRequest == request) {
        setState(() => _lookupRequest = null);
      }
    }
  }

  Future<void> _submit() async {
    final invoice = _invoice;
    if (!_authorized ||
        _busy ||
        _uncertain ||
        !_confirmed ||
        invoice == null ||
        !invoice.canReceive(widget.transfer.amount) ||
        invoice.reference != _code.text.trim().toUpperCase() ||
        _reason.text.trim().length < 8) {
      return;
    }
    setState(() => _sending = true);
    try {
      final result = await widget.api.match(
        widget.transfer,
        invoice,
        _reason.text,
      );
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(result);
      }
    } catch (e) {
      // The bank credit may already have been posted. Never replay a match
      // automatically or offer a second submit from the same screen.
      if (mounted) {
        setState(() {
          _uncertain = true;
          _error =
              '${qrFailure(e)} Вернитесь в список и проверьте результат сверки.';
        });
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.transfer;
    final invoice = _invoice;
    final valid =
        ref.watch(qrPaymentsProvider) == widget.api && widget.api.canReview;
    final offline = ref.watch(isOfflineProvider);
    ref.listen(isOfflineProvider, (_, disconnected) {
      if (disconnected) {
        setState(() {
          // A manual lookup can start again. A submitted match cannot.
          _lookupRequest = null;
          _invoice = null;
          _confirmed = false;
        });
      }
    });
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Проверка перевода')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (!valid)
                  const Text(
                    'Права или организация изменились. Откройте список заново.',
                  )
                else if (offline)
                  const Text(
                    'Нет подключения. Вернитесь в список и проверьте поступление после восстановления связи.',
                  )
                else ...[
                  Text(
                    'Перевод № ${row.id} от ${formatDateRu(row.bookedOn)}',
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    formatRubForUi(row.amount / 100),
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    row.purpose.isEmpty
                        ? 'Назначение отсутствует'
                        : row.purpose,
                  ),
                  Text(row.reason, style: theme.textTheme.bodySmall),
                  const Divider(height: 32),
                  if (!row.canMatch)
                    const Text(
                      'Ручная привязка недоступна. Сверьте операцию с банком и журналом кассы.',
                    )
                  else ...[
                    TextField(
                      key: const Key('qr-reference'),
                      controller: _code,
                      enabled: !_busy && !_uncertain,
                      autocorrect: false,
                      enableSuggestions: false,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Код счёта',
                        hintText: 'INV-XXXXXXXXXX',
                        helperText:
                            'Откройте платёжный документ и нажмите «Чек» или «Выдать чек». Скопируйте код INV.',
                        helperMaxLines: 3,
                      ),
                      onChanged: (_) => setState(() {
                        _invoice = null;
                        _confirmed = false;
                        _error = null;
                      }),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed:
                          _busy ||
                              _uncertain ||
                              !QrInvoice.referencePattern.hasMatch(
                                _code.text.trim().toUpperCase(),
                              )
                          ? null
                          : _lookup,
                      child: const Text('Найти счёт'),
                    ),
                    if (_busy) const LinearProgressIndicator(),
                    if (_error != null)
                      Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    if (invoice != null && !_uncertain) ...[
                      const SizedBox(height: 12),
                      Text(
                        'ЛС ${invoice.account}',
                        style: theme.textTheme.titleLarge,
                      ),
                      Text(
                        '${formatPeriodRu(invoice.period)}, ${formatRubForUi(invoice.amount / 100)}',
                      ),
                      if (!invoice.canReceive(row.amount))
                        Text(
                          invoice.amount != row.amount
                              ? 'Суммы различаются. Зачисление недоступно.'
                              : 'Счёт уже оплачен или закрыт для привязки.',
                          style: TextStyle(color: theme.colorScheme.error),
                        )
                      else ...[
                        TextField(
                          key: const Key('qr-reason'),
                          controller: _reason,
                          enabled: !_busy,
                          maxLength: 200,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Основание для привязки',
                            helperText:
                                'Укажите, как проверили получателя. Минимум 8 символов.',
                            helperMaxLines: 3,
                          ),
                          onChanged: (_) => setState(() => _confirmed = false),
                        ),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _confirmed,
                          onChanged: _busy
                              ? null
                              : (v) => setState(() => _confirmed = v == true),
                          title: Text(
                            'Проверил перевод и подтверждаю зачисление на ЛС ${invoice.account}',
                          ),
                        ),
                        FilledButton(
                          key: const Key('qr-match'),
                          onPressed:
                              !_confirmed ||
                                  _reason.text.trim().length < 8 ||
                                  _busy
                              ? null
                              : _submit,
                          child: Text(
                            'Зачислить ${formatRubForUi(row.amount / 100)}',
                          ),
                        ),
                      ],
                    ],
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
