/// Карточка приборов учёта квартиры (ИПУ) для окна кассы (`CashierDetailScreen`).
///
/// За обновления сводки отвечает [accountMetersProvider]. Изменение показаний
/// обновляет только эту карточку и чип шапки, сохраняя ввод кассира.
library;

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/offline_identity.dart';
import '../../models/meter_models.dart';
import '../../providers/meter_providers.dart';
import '../../repositories/offline_outbox_repository.dart';
import '../../services/meter_service.dart';
import '../../services/tenant_service.dart';
import '../../utils/app_theme.dart';
import '../../widgets/ios_ui.dart';
import '../../widgets/meters/meter_help_sheet.dart';
import '../../widgets/meters/meter_lifecycle_dialogs.dart';
import '../../widgets/meters/meter_reading_sheet.dart';
import '../../widgets/meters/meter_verification_badge.dart';

class CashierMetersCard extends ConsumerStatefulWidget {
  final int accountId;
  final int? locationId;
  final String? accountNumber;
  final bool canWrite;
  final bool canAddReadings;
  final bool initiallyExpanded;
  final ValueNotifier<int>? expandTrigger;
  final ValueChanged<AccountMetersChipSummary?>? onSummaryChanged;
  final ValueChanged<MeterValueModel>? onReadingSaved;
  final bool Function(MeterValueModel)? canPreviewReading;

  const CashierMetersCard({
    super.key,
    required this.accountId,
    this.locationId,
    this.accountNumber,
    this.canWrite = false,
    this.canAddReadings = false,
    this.initiallyExpanded = true,
    this.expandTrigger,
    this.onSummaryChanged,
    this.onReadingSaved,
    this.canPreviewReading,
  });

  @override
  ConsumerState<CashierMetersCard> createState() => _CashierMetersCardState();
}

class _CashierMetersCardState extends ConsumerState<CashierMetersCard> {
  AccountMetersSummary? _summary;
  bool _loading = true;
  String? _error;
  bool _hiddenOnUnsupported = false;
  late bool _expanded;
  ProviderSubscription<AsyncValue<AccountMetersSummary>>? _subscription;
  final _watchers = <int, StreamSubscription<Object?>>{};
  final _pending = <int, ({String meter, bool failed})>{};
  final _confirmed = <int, MeterValueModel>{};

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
    widget.expandTrigger?.addListener(_onExpandTriggered);
    _watchSummary();
  }

  @override
  void didUpdateWidget(covariant CashierMetersCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expandTrigger != widget.expandTrigger) {
      oldWidget.expandTrigger?.removeListener(_onExpandTriggered);
      widget.expandTrigger?.addListener(_onExpandTriggered);
    }
    if (oldWidget.canAddReadings && !widget.canAddReadings) _clearReadings();
    if (oldWidget.accountId != widget.accountId) {
      _clearReadings();
      _watchSummary();
    }
  }

  @override
  void dispose() {
    widget.expandTrigger?.removeListener(_onExpandTriggered);
    _clearReadings();
    super.dispose();
  }

  void _onExpandTriggered() {
    if (mounted && !_expanded) {
      setState(() => _expanded = true);
    }
  }

  void _clearReadings() {
    for (final watcher in _watchers.values) {
      watcher.cancel();
    }
    _watchers.clear();
    _pending.clear();
    _confirmed.clear();
  }

  void _watchSummary() {
    _subscription?.close();
    final accountId = widget.accountId;
    _subscription = ref.listenManual(accountMetersProvider(accountId), (_, next) {
      if (!mounted || accountId != widget.accountId) return;
      final error = next.error;
      final hidden = error is DioException && const {403, 404}.contains(error.response?.statusCode);
      final summary = hidden ? null : next.value;
      setState(() {
        _summary = summary;
        _hiddenOnUnsupported = hidden;
        _loading = next.isLoading && summary == null;
        _error = hidden || error == null || summary != null ? null : extractMeterError(error).message;
      });
      // fireImmediately может сработать во время сборки родительского экрана.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && accountId == widget.accountId && identical(_summary, summary)) {
          _notifySummary(summary);
        }
      });
    }, fireImmediately: true);
  }

  void _notifySummary(AccountMetersSummary? summary) {
    final cb = widget.onSummaryChanged;
    if (cb == null) return;
    if (summary == null) {
      cb(null);
    } else {
      cb(
        AccountMetersChipSummary(
          total: summary.total,
          expiredCount: summary.expiredCount,
          expiringCount: summary.expiringCount,
        ),
      );
    }
  }

  void _load() => ref.invalidate(accountMetersProvider(widget.accountId));

  bool _belongsToAccount(MeterValueModel value) =>
      value.id > 0 && value.status == 'active' &&
      (value.accountId == null || value.accountId == widget.accountId) &&
      _summary?.items.any((meter) => meter.id == value.meterId && meter.isActive &&
          (meter.accounts.isEmpty || meter.accounts.any((a) => a.accountId == widget.accountId)) &&
          meter.resources.any((r) => r.id == value.meterResourceId && r.resource == value.resource)) == true;

  void _waitForConfirmation(MeterModel meter, MeterValueModel local) {
    final commandId = local.localCommandId;
    if (commandId == null || _watchers.containsKey(commandId)) return;
    final actor = ref.read(outboxActorScopeProvider);
    final owner = ref.read(offlineIdentityProvider);
    final session = TenantService.sessionGeneration;
    final account = widget.accountId;
    final queue = ref.read(offlineOutboxRepositoryProvider);
    setState(() => _pending[commandId] = (meter: meter.serialNumber, failed: false));
    _watchers[commandId] = queue.watchMeterReading(
      actor, commandId: commandId, temporaryId: local.id,
    ).listen((event) {
      if (!mounted || account != widget.accountId || !_pending.containsKey(commandId)) return;
      final current = ref.read(outboxActorScopeProvider);
      if (session != TenantService.sessionGeneration || ref.read(offlineIdentityProvider) != owner ||
          actor.userId != current.userId || actor.organizationId != current.organizationId) {
        setState(_clearReadings);
        return;
      }
      if (event.status != null && event.status != OutboxStatus.synced) {
        setState(() => _pending[commandId] = (
          meter: meter.serialNumber, failed: event.status == OutboxStatus.failedNeedsReview,
        ));
        return;
      }
      setState(() {
        _pending.remove(commandId);
        _watchers.remove(commandId);
        final data = event.reading;
        if (data == null) return;
        final value = MeterValueModel.fromJson(data);
        final requested = DateTime.tryParse(local.period ?? local.readingDate ?? '');
        final accepted = DateTime.tryParse(value.period ?? value.readingDate ?? '');
        if (requested == null || accepted == null || !DateUtils.isSameMonth(requested, accepted) ||
            value.meterId != local.meterId || value.meterResourceId != local.meterResourceId ||
            value.resource != local.resource || value.status != 'active' ||
            data['is_active'] == false || !widget.canAddReadings) {
          return;
        }
        _confirmed[commandId] = value;
      });
      _load();
    }, onError: (Object _) {
      if (!mounted || account != widget.accountId) return;
      setState(() => _pending[commandId] = (meter: meter.serialNumber, failed: true));
    });
  }

  Future<void> _openReadingSheet(MeterModel meter) async {
    final account = widget.accountId;
    final session = TenantService.sessionGeneration;
    final owner = ref.read(offlineIdentityProvider);
    final saved = await showMeterReadingSheet(
      context,
      meter: meter,
      source: 'cashier',
    );
    if (saved == null || !mounted || widget.accountId != account || !widget.canAddReadings ||
        session != TenantService.sessionGeneration || ref.read(offlineIdentityProvider) != owner) {
      return;
    }
    if (saved.id < 0) {
      _waitForConfirmation(meter, saved);
      return;
    }
    // У одного ЛС может быть несколько приборов одной услуги. Чужой
    // ответ не подтверждает ввод, а повтор записи мог бы создать дубль.
    if (saved.meterId != meter.id || !_belongsToAccount(saved)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Проверьте показание по ПУ № ${meter.serialNumber} '
              'в истории прибора. Сервер не подтвердил введённые данные.'),
          backgroundColor: AppTheme.orange(context),
        ),
      );
      _load();
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Показание по ПУ № ${meter.serialNumber} сохранено '
          '(${saved.formatValuesSummary(tariffCount: meter.tariffCount)})',
        ),
        backgroundColor: AppTheme.green(context),
      ),
    );
    widget.onReadingSaved?.call(saved);
    _load();
  }

  Future<void> _openQuickCreate() async {
    final created = await showQuickCreateMeterSheet(
      context,
      accountId: widget.accountId,
      locationId: widget.locationId ?? _summary?.locationId,
      accountNumber: widget.accountNumber ?? _summary?.accountNumber,
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Добавлен прибор учёта № ${created.serialNumber}'),
          backgroundColor: AppTheme.green(context),
        ),
      );
      _load();
    }
  }

  Future<void> _openVerify(MeterModel meter) async {
    final res = await showVerifyMeterDialog(context, meter: meter);
    if (res != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Поверка ПУ № ${meter.serialNumber} зафиксирована'
            '${res.meter.nextVerificationDate != null ? ' до ${MeterUiHelper.formatIsoDateRu(res.meter.nextVerificationDate)}' : ''}',
          ),
          backgroundColor: AppTheme.green(context),
        ),
      );
      _load();
    }
  }

  Future<void> _openReplace(MeterModel meter) async {
    final res = await showReplaceMeterDialog(context, meter: meter);
    if (res != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'ПУ № ${meter.serialNumber} заменён на № ${res.newMeter.serialNumber}',
          ),
          backgroundColor: AppTheme.green(context),
        ),
      );
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_pending.isNotEmpty || _confirmed.isNotEmpty) {
      ref.listen(offlineIdentityProvider, (_, _) => setState(_clearReadings));
      ref.listen(tenantSessionProvider, (_, _) => setState(_clearReadings));
      ref.listen(outboxActorScopeProvider.select((a) => (a.organizationId, a.userId)),
          (_, _) => setState(_clearReadings));
    }
    if (_hiddenOnUnsupported) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final readableAccent = isDark
        ? const Color(0xFF5AC8FA)
        : const Color(0xFF005EC4);
    final secondaryColor = isDark
        ? const Color(0xFFC7C7CC)
        : const Color(0xFF484850);
    final compactBtnTextStyle = theme.textTheme.labelLarge?.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
    );
    final red = AppTheme.red(context);
    final orange = AppTheme.orange(context);
    final items = _summary?.items ?? const <MeterModel>[];
    final alertCount = _summary?.verificationAlertCount ?? 0;
    final loaded = !_loading && _error == null;
    final showReadingsHelp = loaded &&
        widget.canAddReadings &&
        items.any((meter) => meter.isActive);
    final helpLabel = showReadingsHelp
        ? 'Как внести показания'
        : loaded && items.isEmpty && widget.canWrite
            ? 'Как добавить ИПУ'
            : 'Счётчики и поверка';

    return IosGlassCard(
      key: const Key('cashier_meters_card'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Шапка карточки ──
          InkWell(
            key: const Key('cashier_meters_header_toggle'),
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(10),
            child: Row(
              children: [
                IosSquircleIcon(
                  icon: Icons.speed_rounded,
                  color: accent,
                  size: 30,
                  soft: true,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Row(
                    children: [
                      const Flexible(
                        child: Text(
                          'Приборы учёта',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (_summary != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withAlpha(24),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${_summary!.total}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: readableAccent,
                            ),
                          ),
                        ),
                      ],
                      if (alertCount > 0) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: (_summary?.expiredCount ?? 0) > 0
                              ? red
                              : orange,
                        ),
                      ],
                    ],
                  ),
                ),
                if (widget.canWrite)
                  TextButton.icon(
                    key: const Key('cashier_meters_add_btn'),
                    onPressed: _openQuickCreate,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('ИПУ', semanticsLabel: 'Добавить ИПУ'),
                    style: TextButton.styleFrom(
                      foregroundColor: readableAccent,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                      textStyle: compactBtnTextStyle,
                    ),
                  ),
                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: secondaryColor,
                ),
              ],
            ),
          ),

          for (final item in _pending.values)
            Text(item.failed
                ? 'ПУ № ${item.meter} · Проверьте отправку в центре синхронизации'
                : 'ПУ № ${item.meter} · Ожидает отправки'),
          for (final entry in _confirmed.entries)
            if (widget.canAddReadings && widget.onReadingSaved != null &&
                _belongsToAccount(entry.value) && widget.canPreviewReading?.call(entry.value) == true) ...[
              Text(
                'ПУ № ${items.firstWhere((m) => m.id == entry.value.meterId).serialNumber} · '
                '${MeterUiHelper.resourceLabel(entry.value.resource!)} · показание принято',
              ),
              TextButton.icon(
                key: ValueKey('cashier_check_reading_${entry.key}'),
                icon: const Icon(Icons.calculate_outlined),
                label: const Text('Проверить начисление'),
                onPressed: () {
                  final value = _confirmed[entry.key];
                  if (value == null || !_belongsToAccount(value) ||
                      widget.canPreviewReading?.call(value) != true) {
                    return;
                  }
                  setState(() => _confirmed.remove(entry.key));
                  widget.onReadingSaved?.call(value);
                },
              ),
            ],
          if (_expanded) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('meter_help_btn'),
                onPressed: () => showMeterHelpSheet(
                  context,
                  initialSection: showReadingsHelp
                      ? MeterHelpSection.readings
                      : MeterHelpSection.meters,
                ),
                style: TextButton.styleFrom(
                  foregroundColor: readableAccent,
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  visualDensity: VisualDensity.compact,
                  textStyle: compactBtnTextStyle,
                ),
                icon: const Icon(Icons.help_outline_rounded, size: 16),
                label: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(helpLabel),
                    if (showReadingsHelp)
                      const MeterFieldHint(
                        'Сумма оплаты не сбрасывается.',
                        padding: EdgeInsets.zero,
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else if (_error != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _error!,
                      style: TextStyle(fontSize: 12.5, color: red),
                    ),
                  ),
                  TextButton(
                    onPressed: _load,
                    child: const Text('Повторить'),
                  ),
                ],
              )
            else if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  'У лицевого счёта нет активных приборов учёта.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: cs.onSurface.withAlpha(140),
                  ),
                ),
              )
            else
              Column(
                children: [
                  for (int i = 0; i < items.length; i++) ...[
                    _buildMeterRow(context, items[i]),
                    if (i < items.length - 1)
                      Divider(
                        height: 14,
                        thickness: 0.75,
                        color: cs.onSurface.withAlpha(18),
                      ),
                  ],
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildMeterRow(BuildContext context, MeterModel meter) {
    final cs = Theme.of(context).colorScheme;
    final res = meter.primaryResource;
    final resCode = res?.resource ?? 'cold_water';
    final resColor = MeterUiHelper.resourceColor(resCode);
    final unit = res?.shortUnit ?? '';
    final latest = res?.latestValue;
    final tariffCount = res != null ? meter.effectiveTariffCountFor(res) : 1;

    final String readingLine;
    if (latest != null) {
      final valStr = latest.formatValuesSummary(tariffCount: tariffCount);
      final dateStr = MeterUiHelper.formatIsoDateRu(latest.readingDate);
      readingLine = '$valStr $unit · от $dateStr';
    } else if (res?.baseValueT1 != null) {
      readingLine =
          'База: ${MeterUiHelper.displayNumber(res!.baseValueT1)} $unit';
    } else {
      readingLine = 'Показаний ещё нет';
    }

    return Column(
      key: Key('cashier_meter_row_${meter.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IosSquircleIcon(
              icon: MeterUiHelper.resourceIcon(resCode),
              color: resColor,
              size: 32,
              soft: true,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${MeterUiHelper.resourceShortLabel(resCode)} · № ${meter.serialNumber}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (meter.resources.length > 1) ...[
                        const SizedBox(width: 4),
                        Text(
                          '+${meter.resources.length - 1}',
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurface.withAlpha(140),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    readingLine,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: cs.onSurface.withAlpha(200),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.canAddReadings && meter.isActive)
              FilledButton.tonal(
                key: Key('cashier_meter_add_reading_${meter.id}'),
                onPressed: () => _openReadingSheet(meter),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: const Text('Внести'),
              ),
            if (widget.canWrite && meter.isActive)
              PopupMenuButton<String>(
                key: Key('cashier_meter_actions_${meter.id}'),
                padding: EdgeInsets.zero,
                iconSize: 18,
                tooltip: 'Операции с ПУ',
                onSelected: (action) {
                  if (action == 'verify') {
                    _openVerify(meter);
                  } else if (action == 'replace') {
                    _openReplace(meter);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'verify',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.verified_outlined, size: 18),
                      title: Text('Поверка'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'replace',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.swap_horiz_rounded, size: 18),
                      title: Text('Заменить ПУ'),
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            MeterVerificationBadge(
              status: meter.verificationStatus,
              daysLeft: meter.daysUntilVerification,
              nextVerificationDate: meter.nextVerificationDate,
              compact: true,
            ),
            MeterGisBadge(
              hasGisNumber: meter.hasGisNumber,
              gisSyncStatus: meter.gisSyncStatus,
              gisArchivePending: meter.gisArchivePending,
              compact: true,
            ),
          ],
        ),
      ],
    );
  }
}
