import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/base_api_service.dart';
import '../services/offline_billing_history.dart';
import '../services/offline_cache_store.dart';
import '../providers/connectivity_provider.dart';
import '../utils/app_theme.dart';
import '../utils/error_message_mapper.dart';
import '../utils/money_format.dart';
import 'ios_ui.dart';
import 'month_year_picker_dialog.dart';

/// Выбирает оптимальный опорный месяц для распределения входящего долга
/// из списка `/tariffs/billing-periods`.
///
/// Распределение всегда раскладывает долг назад от начала учёта в системе
/// (документы раньше опорного месяца не перезаписываются), поэтому приоритет —
/// **самый ранний** реальный (не `is_backfill_only`) период с входящим долгом
/// (`accounts_with_opening_debt > 0`), иначе — самый ранний реальный период.
DateTime? pickDefaultDebtBackfillAnchor(List<Map<String, dynamic>> periods) {
  final real = <(DateTime, int)>[];
  for (final p in periods) {
    if (p['is_backfill_only'] == true) continue;
    final parsed = DateTime.tryParse(p['period']?.toString() ?? '');
    if (parsed == null) continue;
    final dt = DateTime(parsed.year, parsed.month, 1);
    final debtAccs = (p['accounts_with_opening_debt'] as num?)?.toInt() ?? 0;
    real.add((dt, debtAccs));
  }
  if (real.isEmpty) return null;
  real.sort((a, b) => a.$1.compareTo(b.$1));
  for (final item in real) {
    if (item.$2 > 0) return item.$1;
  }
  return real.first.$1;
}

/// Открывает диалог предпросмотра и запуска математического распределения
/// входящей задолженности по прошлым месяцам (`POST /payment-documents/period/backfill-debt`).
///
/// Возвращает JSON-результат применения, если распределение выполнено (`dry_run=false`),
/// или `null` при отмене.
Future<Map<String, dynamic>?> showDebtBackfillDialog(
  BuildContext context, {
  required DateTime anchorPeriod,
  DateTime? suggestedEarliestPeriod,
  int? locationId,
  String? locationName,
  int? accountId,
  String? accountLabel,
  List<String>? services,
}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => DebtBackfillDialog(
      anchorPeriod: DateTime(anchorPeriod.year, anchorPeriod.month, 1),
      suggestedEarliestPeriod: suggestedEarliestPeriod != null
          ? DateTime(suggestedEarliestPeriod.year, suggestedEarliestPeriod.month, 1)
          : null,
      locationId: locationId,
      locationName: locationName,
      accountId: accountId,
      accountLabel: accountLabel,
      services: services,
    ),
  );
}

class DebtBackfillDialog extends ConsumerStatefulWidget {
  final DateTime anchorPeriod;
  final DateTime? suggestedEarliestPeriod;
  final int? locationId;
  final String? locationName;
  final int? accountId;
  final String? accountLabel;
  final List<String>? services;

  const DebtBackfillDialog({
    super.key,
    required this.anchorPeriod,
    this.suggestedEarliestPeriod,
    this.locationId,
    this.locationName,
    this.accountId,
    this.accountLabel,
    this.services,
  });

  @override
  ConsumerState<DebtBackfillDialog> createState() => _DebtBackfillDialogState();
}

class _DebtBackfillDialogState extends ConsumerState<DebtBackfillDialog> {
  final ScrollController _scrollCtrl = ScrollController();
  late DateTime _anchorPeriod;
  String _rateSource = 'tariff_then_anchor';
  int _maxMonths = 120;
  bool _heatingSeasonOnly = false;

  bool _loadingPreview = true;
  bool _applying = false;
  Map<String, dynamic>? _preview;
  String? _error;
  int _request = 0;

  static const _rateOptions = <(String, String, String, String, bool)>[
    (
      'tariff_then_anchor',
      'Тарифы БД → начисление периода',
      'Сначала ищет историю тарифов в разделе «Тарифы» за каждый прошлый месяц (если тариф менялся — учтёт старую ставку). Если за прошлый месяц тарифа нет, берёт начисление из файла импорта.',
      'Для baosna + BD9GISTO и большинства случаев: безопасно и сверяет тарифы.',
      true,
    ),
    (
      'anchor_charge_only',
      'По начислению опорного месяца',
      'Делит входящий долг строго на начисление из загруженного месяца (например, долг 3 081,60 ₽ ÷ 1 027,20 ₽ = 3 мес.), не обращаясь к справочнику тарифов.',
      'Когда тариф за прошлые годы не менялся и нужно разложить 1-в-1 как в файле baosna.',
      false,
    ),
    (
      'tariff_strict',
      'Только по тарифам БД',
      'Считает ежемесячную сумму только как площадь × тариф (или жильцы × тариф) из раздела «Тарифы», игнорируя колонку «Начислено» в файле.',
      'Когда в файле за опорный месяц начисление 0 ₽ или разовый перерасчёт, а в БД заведены точные тарифы.',
      false,
    ),
  ];

  static const _depthOptions = <int>[12, 24, 36, 60, 120];

  @override
  void initState() {
    super.initState();
    _anchorPeriod = DateTime(widget.anchorPeriod.year, widget.anchorPeriod.month, 1);
    _runPreview();
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  String get _anchorIso =>
      '${_anchorPeriod.year.toString().padLeft(4, '0')}-'
      '${_anchorPeriod.month.toString().padLeft(2, '0')}-01';

  String get _anchorLabel =>
      '${monthsRu[_anchorPeriod.month]} ${_anchorPeriod.year}';

  Future<void> _pickAnchorPeriod() async {
    final picked = await showMonthYearPickerDialog(
      context: context,
      initialDate: _anchorPeriod,
      firstYear: 2020,
      lastYear: 2100,
      title: 'Опорный месяц',
    );
    if (picked != null && picked != _anchorPeriod && mounted) {
      setState(() => _anchorPeriod = picked);
      _runPreview();
    }
  }

  bool get _showHeatingToggle =>
      widget.services == null ||
      widget.services!.isEmpty ||
      widget.services!.contains('heating');

  Map<String, dynamic> _buildPayload({required bool dryRun}) {
    return <String, dynamic>{
      'anchor_period': _anchorIso,
      if (widget.locationId != null) 'location_id': widget.locationId,
      if (widget.accountId != null) 'account_id': widget.accountId,
      if (widget.services != null && widget.services!.isNotEmpty)
        'services': widget.services,
      'rate_source': _rateSource,
      'max_months': _maxMonths,
      'heating_season_only': _heatingSeasonOnly,
      'dry_run': dryRun,
    };
  }

  Future<void> _runPreview() async {
    if (!mounted) return;
    final request = ++_request;
    final local = ref.read(isOfflineProvider);
    if (local) _rateSource = 'anchor_charge_only';
    if (mounted) {
      setState(() {
        _loadingPreview = true;
        _preview = null;
        _error = null;
      });
    }
    try {
      if (local) {
        final result = await OfflineBillingHistory.estimate(
          ref.read(offlineCacheStoreProvider),
          anchor: _anchorPeriod, location: widget.locationId,
          account: widget.accountId, services: widget.services,
          depth: _maxMonths, heatingSeasonOnly: _heatingSeasonOnly,
        );
        if (!mounted || request != _request) return;
        setState(() {
          _preview = result;
          if (result == null) {
            _error = 'Для оценки нужна полная история платёжных документов. Завершите её загрузку при подключении.';
          }
        });
        return;
      }
      final dio = ref.read(dioProvider);
      final resp = await dio.post(
        '/payment-documents/period/backfill-debt',
        data: _buildPayload(dryRun: true),
        options: Options(
          sendTimeout: const Duration(seconds: 120),
          receiveTimeout: const Duration(seconds: 120),
        ),
      );
      if (resp.statusCode == 200 && resp.data is Map && mounted && request == _request) {
        setState(() {
          _preview = Map<String, dynamic>.from(resp.data as Map);
        });
      }
    } catch (e) {
      if (mounted && request == _request) {
        setState(() => _error = ErrorMessageMapper.map(e));
      }
    } finally {
      if (mounted && request == _request) setState(() => _loadingPreview = false);
    }
  }

  Future<void> _applyBackfill() async {
    if (_applying || _loadingPreview) return;
    setState(() {
      _applying = true;
      _error = null;
    });
    try {
      final dio = ref.read(dioProvider);
      final resp = await dio.post(
        '/payment-documents/period/backfill-debt',
        data: _buildPayload(dryRun: false),
        options: Options(
          sendTimeout: const Duration(seconds: 180),
          receiveTimeout: const Duration(seconds: 180),
        ),
      );
      if (resp.statusCode == 200 && resp.data is Map && mounted) {
        Navigator.of(context).pop(Map<String, dynamic>.from(resp.data as Map));
        return;
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = ErrorMessageMapper.map(e));
      }
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  String _scopeText() {
    if (widget.accountId != null) {
      return widget.accountLabel ?? 'Л/С #${widget.accountId}';
    }
    if (widget.locationId != null) {
      return widget.locationName ?? 'Дом #${widget.locationId}';
    }
    return widget.locationName ?? 'Все дома';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final isCompact = screenWidth < 480;

    final green = AppTheme.green(context);
    final orange = AppTheme.orange(context);
    final red = AppTheme.red(context);
    final indigo = AppTheme.systemIndigo;

    final titleInk = isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final bodyInk = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);
    final secondaryInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final infoBg = isDark ? const Color(0xFF202744) : const Color(0xFFEEF2FF);
    final infoBorder =
        isDark ? const Color(0xFF4F5D95) : const Color(0xFFC7D2FE);
    final infoIcon = isDark ? const Color(0xFFA5B4FC) : const Color(0xFF3730A3);
    final fieldFill =
        isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final selectedBg =
        isDark ? const Color(0xFF24294A) : const Color(0xFFEEF2FF);
    final selectedBorder =
        isDark ? const Color(0xFF818CF8) : const Color(0xFF4338CA);
    final selectedInk =
        isDark ? const Color(0xFFC7D2FE) : const Color(0xFF312E81);
    final selectedWhenInk =
        isDark ? const Color(0xFFA5B4FC) : const Color(0xFF3730A3);
    final cardBg = isDark ? const Color(0xFF212736) : const Color(0xFFF8FAFC);
    final cardBorder =
        isDark ? const Color(0xFF364159) : const Color(0xFFCBD5E1);
    final recBg = isDark ? const Color(0xFF14532D) : const Color(0xFFDCFCE7);
    final recBorder =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
    final recInk = isDark ? const Color(0xFFBBF7D0) : const Color(0xFF14532D);
    final actionInk =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF005FCC);
    const primaryBtnBg = Color(0xFF4338CA);
    final disabledBtnBg =
        isDark ? const Color(0xFF2A3142) : const Color(0xFFE2E8F0);
    final disabledBtnFg =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final p = _preview;
    final accountsProcessed = (p?['accounts_processed'] as num?)?.toInt() ?? 0;
    final monthsCreated = (p?['months_created'] as num?)?.toInt() ?? 0;
    final offline = ref.watch(isOfflineProvider);
    ref.listen<bool>(isOfflineProvider, (previous, next) {
      if (previous != next && !_applying) _runPreview();
    });
    final canApply = !offline &&
        p?['offline_estimate'] != true &&
        !_loadingPreview &&
        !_applying &&
        accountsProcessed > 0 &&
        monthsCreated > 0;

    final scopeSummary = 'Опорный период: $_anchorLabel · ${_scopeText()}';

    final cancelButton = TextButton(
      onPressed: _applying ? null : () => Navigator.of(context).pop(null),
      style: TextButton.styleFrom(
        foregroundColor: actionInk,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: isCompact ? BorderSide(color: cardBorder) : BorderSide.none,
        ),
        textStyle: baseLabel.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: const Text('Отмена'),
    );

    final applyButton = FilledButton.icon(
      key: const Key('backfill_apply_btn'),
      onPressed: canApply ? _applyBackfill : null,
      icon: _applying
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Icon(Icons.auto_fix_high_rounded, size: 17),
      label: Text(
        _applying
            ? 'Распределение...'
            : offline
                ? 'Оценка без сети ($monthsCreated ПД)'
                : 'Распределить по месяцам ($monthsCreated ПД)',
        softWrap: true,
        textAlign: TextAlign.center,
      ),
      style: FilledButton.styleFrom(
        backgroundColor: primaryBtnBg,
        foregroundColor: Colors.white,
        disabledBackgroundColor: disabledBtnBg,
        disabledForegroundColor: disabledBtnFg,
        minimumSize: const Size(0, 44),
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 8 : 16,
          vertical: 10,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: baseLabel.copyWith(
          fontSize: isCompact ? 13.5 : 14,
          fontWeight: FontWeight.w600,
          height: 1.25,
        ),
      ),
    );

    final depthChips = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: _depthOptions.map((m) {
        final selected = _maxMonths == m;
        return ChoiceChip(
          key: ValueKey('backfill_depth_$m'),
          label: Text(
            m == 120 ? 'До 10 лет (120)' : '$m мес.',
            style: baseBodySmall.copyWith(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? selectedInk : titleInk,
            ),
          ),
          selected: selected,
          selectedColor: selectedBg,
          side: BorderSide(
            color: selected ? selectedBorder : cardBorder,
            width: selected ? 1.4 : 1.0,
          ),
          visualDensity: VisualDensity.compact,
          onSelected: (_applying || _loadingPreview)
              ? null
              : (sel) {
                  if (!sel || _maxMonths == m) return;
                  setState(() => _maxMonths = m);
                  _runPreview();
                },
        );
      }).toList(),
    );

    return AlertDialog(
      key: const Key('debt_backfill_dialog'),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 24,
        vertical: isCompact ? 10 : 24,
      ),
      titlePadding: EdgeInsets.fromLTRB(
        isCompact ? 14 : 24,
        isCompact ? 12 : 20,
        isCompact ? 14 : 24,
        isCompact ? 6 : 10,
      ),
      contentPadding: EdgeInsets.fromLTRB(
        isCompact ? 14 : 24,
        4,
        isCompact ? 10 : 20,
        8,
      ),
      actionsPadding: EdgeInsets.fromLTRB(
        isCompact ? 14 : 24,
        0,
        isCompact ? 14 : 24,
        isCompact ? 12 : 16,
      ),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          IosSquircleIcon(
            icon: Icons.auto_fix_high_rounded,
            color: indigo,
            size: isCompact ? 32 : 38,
          ),
          SizedBox(width: isCompact ? 10 : 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Распределение долга по месяцам',
                  softWrap: true,
                  style: (theme.textTheme.titleMedium ?? baseLabel).copyWith(
                    fontSize: isCompact ? 16 : 17.5,
                    fontWeight: FontWeight.w700,
                    height: 1.22,
                    color: titleInk,
                  ),
                ),
                if (!isCompact) ...[
                  const SizedBox(height: 2),
                  Text(
                    scopeSummary,
                    softWrap: true,
                    style: baseBodySmall.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                      color: secondaryInk,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 660,
        child: Scrollbar(
          controller: _scrollCtrl,
          thumbVisibility: isCompact,
          child: SingleChildScrollView(
            controller: _scrollCtrl,
            padding: EdgeInsets.only(
              top: 2,
              right: isCompact ? 8 : 6,
              bottom: 4,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isCompact) ...[
                  Text(
                    scopeSummary,
                    softWrap: true,
                    style: baseBodySmall.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      height: 1.32,
                      color: secondaryInk,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                // Описание принципа
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: infoBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: infoBorder, width: 1.0),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.info_outline_rounded,
                          size: 17,
                          color: infoIcon,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          offline
                              ? 'Оценка по начислению опорного месяца без сверки тарифов. '
                                'Документы не изменятся. После подключения расчёт проверит сервер.'
                              : 'Раскладывает входящую задолженность ($_anchorLabel) назад по '
                                'месяцам с учётом тарифов. Опорный документ $_anchorLabel и '
                                'кассовые операции не изменяются; разбивку можно отменить.',
                          softWrap: true,
                          style: baseBodySmall.copyWith(
                            fontSize: 12.5,
                            height: 1.38,
                            color: bodyInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Выбор опорного периода (когда открыто не для фиксированного одного ЛС)
                if (widget.accountId == null) ...[
                  ExcludeSemantics(
                    child: Text(
                      'Опорный период импорта',
                      softWrap: true,
                      style: baseLabel.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        height: 1.28,
                        color: titleInk,
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Semantics(
                    button: true,
                    enabled: !(_applying || _loadingPreview),
                    label: 'Опорный период импорта: $_anchorLabel',
                    child: Material(
                      color: fieldFill,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(color: fieldBorder),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: const Key('backfill_period_picker_btn'),
                        onTap: (_applying || _loadingPreview)
                            ? null
                            : _pickAnchorPeriod,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.calendar_month_rounded,
                                size: 19,
                                color: secondaryInk,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _anchorLabel,
                                  softWrap: true,
                                  style: baseBody.copyWith(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: titleInk,
                                    height: 1.25,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: secondaryInk,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // Настройки алгоритма: понятные карточки с подробным объяснением каждого режима
                Text(
                  'Как считать ежемесячное начисление:',
                  softWrap: true,
                  style: baseLabel.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1.28,
                    color: titleInk,
                  ),
                ),
                const SizedBox(height: 8),
                Column(
                  key: const Key('backfill_rate_source_options'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _rateOptions
                      .where((o) => !offline || o.$1 == 'anchor_charge_only')
                      .map((o) {
                    final value = o.$1;
                    final title = o.$2;
                    final how = o.$3;
                    final when = o.$4;
                    final recommended = o.$5;
                    final selected = _rateSource == value;
                    final disabled = _applying || _loadingPreview;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Semantics(
                        inMutuallyExclusiveGroup: true,
                        selected: selected,
                        button: true,
                        enabled: !disabled,
                        child: Material(
                          color: selected ? selectedBg : cardBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color: selected ? selectedBorder : cardBorder,
                              width: selected ? 1.5 : 1.0,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            key: ValueKey('backfill_rate_$value'),
                            onTap: disabled
                                ? null
                                : () {
                                    if (_rateSource == value) return;
                                    setState(() => _rateSource = value);
                                    _runPreview();
                                  },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 10,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 1),
                                    child: ExcludeSemantics(
                                      child: Icon(
                                        selected
                                            ? Icons.radio_button_checked_rounded
                                            : Icons
                                                .radio_button_unchecked_rounded,
                                        size: 19,
                                        color: selected
                                            ? selectedBorder
                                            : secondaryInk,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              title,
                                              softWrap: true,
                                              style: baseLabel.copyWith(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                height: 1.28,
                                                color: selected
                                                    ? selectedInk
                                                    : titleInk,
                                              ),
                                            ),
                                            if (recommended)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: recBg,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                  border: Border.all(
                                                    color: recBorder,
                                                    width: 1.0,
                                                  ),
                                                ),
                                                child: Text(
                                                  'Рекомендуется',
                                                  style: baseLabel.copyWith(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w700,
                                                    height: 1.15,
                                                    color: recInk,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          how,
                                          softWrap: true,
                                          style: baseBodySmall.copyWith(
                                            fontSize: 12.5,
                                            height: 1.38,
                                            color: bodyInk,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Когда выбирать: $when',
                                          softWrap: true,
                                          style: baseBodySmall.copyWith(
                                            fontSize: 12,
                                            height: 1.35,
                                            fontWeight: FontWeight.w600,
                                            color: selected
                                                ? selectedWhenInk
                                                : secondaryInk,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 4),

                // Глубина разбивки
                if (isCompact) ...[
                  Text(
                    'Макс. глубина:',
                    softWrap: true,
                    style: baseLabel.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: titleInk,
                    ),
                  ),
                  const SizedBox(height: 6),
                  depthChips,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        'Макс. глубина:',
                        style: baseLabel.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: titleInk,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: depthChips),
                    ],
                  ),
                const SizedBox(height: 5),
                Text(
                  'Сколько прошлых месяцев создать максимум: «До 10 лет (120)» разложит весь долг без остатка; «36 мес.» — только за последние 3 года (остаток старше 3 лет останется входящим).',
                  softWrap: true,
                  style: baseBodySmall.copyWith(
                    fontSize: 12,
                    height: 1.36,
                    color: secondaryInk,
                  ),
                ),

                if (_showHeatingToggle) ...[
                  const SizedBox(height: 10),
                  Material(
                    color: cardBg,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(color: cardBorder),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: SwitchListTile.adaptive(
                      key: const Key('backfill_heating_season_switch'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 2,
                      ),
                      dense: true,
                      title: Text(
                        'Отопление только в отопительный сезон (окт–апр)',
                        softWrap: true,
                        style: baseLabel.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          height: 1.3,
                          color: titleInk,
                        ),
                      ),
                      value: _heatingSeasonOnly,
                      onChanged: (_applying || _loadingPreview)
                          ? null
                          : (v) {
                              setState(() => _heatingSeasonOnly = v);
                              _runPreview();
                            },
                    ),
                  ),
                ],

                const Divider(height: 20),

                if (_loadingPreview)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 10),
                          Text('Расчёт предпросмотра и сверка тарифов...'),
                        ],
                      ),
                    ),
                  )
                else if (_error != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: red.withAlpha(24),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: red.withAlpha(90)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline_rounded, color: red, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: TextStyle(fontSize: 12.5, color: red),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (p != null)
                  _buildPreviewSummary(context, p, green, orange, red, indigo),
              ],
            ),
          ),
        ),
      ),
      actions: [
        SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Divider(height: 1, color: cardBorder),
              const SizedBox(height: 10),
              if (isCompact) ...[
                cancelButton,
                const SizedBox(height: 8),
                applyButton,
              ] else
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    cancelButton,
                    const SizedBox(width: 10),
                    applyButton,
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPreviewSummary(
    BuildContext context,
    Map<String, dynamic> p,
    Color green,
    Color orange,
    Color red,
    Color indigo,
  ) {
    final cs = Theme.of(context).colorScheme;
    final accountsProcessed = (p['accounts_processed'] as num?)?.toInt() ?? 0;
    final accountsWithDebt = (p['accounts_with_debt'] as num?)?.toInt() ?? 0;
    final monthsCreated = (p['months_created'] as num?)?.toInt() ?? 0;
    final distinctPeriods = (p['distinct_periods_count'] as num?)?.toInt() ?? 0;
    final earliestLabel = p['earliest_label']?.toString();
    final latestLabel = p['latest_label']?.toString();
    final distributed = (p['total_debt_distributed'] as num?)?.toDouble() ?? 0;
    final uncovered = (p['total_debt_uncovered'] as num?)?.toDouble() ?? 0;
    final replaced = (p['accounts_replaced_existing_backfill'] as num?)?.toInt() ?? 0;
    final skipHistory = (p['accounts_skipped_has_history'] as num?)?.toInt() ?? 0;
    final skipNoRate = (p['accounts_skipped_no_rate'] as num?)?.toInt() ?? 0;
    final skipProtected = (p['accounts_skipped_protected'] as num?)?.toInt() ?? 0;
    final tariffMatched = (p['tariff_exact_matches'] as num?)?.toInt() ?? 0;
    final tariffMismatch = (p['tariff_mismatches'] as num?)?.toInt() ?? 0;

    final samples = (p['sample_accounts'] as List?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        const <Map<String, dynamic>>[];
    final skippedSamples = (p['skipped_samples'] as List?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        const <Map<String, dynamic>>[];

    if (accountsProcessed == 0) {
      final suggested = widget.suggestedEarliestPeriod;
      final canJumpEarliest = skipHistory > 0 &&
          suggested != null &&
          (suggested.year != _anchorPeriod.year ||
              suggested.month != _anchorPeriod.month);
      final suggestedLabel = suggested != null
          ? '${monthsRu[suggested.month]} ${suggested.year}'
          : null;
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: orange.withAlpha(22),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: orange.withAlpha(80)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              accountsWithDebt == 0
                  ? 'В периоде $_anchorLabel нет лицевых счетов с входящей задолженностью.'
                  : 'Нет лицевых счетов, доступных для распределения.',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: orange),
            ),
            if (skipHistory > 0 || skipNoRate > 0 || skipProtected > 0) ...[
              const SizedBox(height: 6),
              Text(
                [
                  if (skipHistory > 0) 'Уже есть история ПД: $skipHistory ЛС',
                  if (skipNoRate > 0) 'Не найдена ставка/тариф: $skipNoRate ЛС',
                  if (skipProtected > 0) 'Защищено (есть оплаты/ГИС): $skipProtected ЛС',
                ].join(' · '),
                style: TextStyle(fontSize: 12, color: cs.onSurface.withAlpha(180)),
              ),
            ],
            if (skipHistory > 0) ...[
              const SizedBox(height: 8),
              Text(
                'Распределять входящий долг нужно от самого раннего месяца учёта (без предшествующих ПД).',
                style: TextStyle(fontSize: 11.5, color: cs.onSurface.withAlpha(185)),
              ),
            ],
            if (canJumpEarliest && suggestedLabel != null) ...[
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                key: const Key('backfill_jump_earliest_btn'),
                onPressed: _loadingPreview
                    ? null
                    : () {
                        setState(() => _anchorPeriod = suggested);
                        _runPreview();
                      },
                icon: const Icon(Icons.history_rounded, size: 18),
                label: Text('Выбрать самый ранний период ($suggestedLabel)'),
              ),
            ],
          ],
        ),
      );
    }

    final rangeStr = (earliestLabel != null && latestLabel != null)
        ? (earliestLabel == latestLabel
            ? earliestLabel
            : '$earliestLabel — $latestLabel')
        : '—';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            IosStatusPill(label: 'Абонентов: $accountsProcessed ЛС', color: indigo),
            IosStatusPill(label: 'Создастся: $monthsCreated ПД', color: green),
            IosStatusPill(label: 'Периодов: $distinctPeriods мес.', color: AppTheme.accent(context)),
            IosStatusPill(label: 'Сумма долга: ${formatRub(distributed)}', color: green),
            if (tariffMatched > 0)
              Tooltip(
                message: 'У $tariffMatched абонентов начисление из файла совпало с расчётом «тариф × площадь»',
                child: IosStatusPill(
                  label: 'Сверка тарифа OK: $tariffMatched',
                  color: AppTheme.systemMint,
                ),
              ),
            if (tariffMismatch > 0)
              Tooltip(
                message: 'У $tariffMismatch абонентов начисление из файла отличается от «тариф × площадь» (например, льгота или перерасчёт)',
                child: IosStatusPill(
                  label: 'Отличается от тарифа: $tariffMismatch',
                  color: orange,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Охват расчётных месяцев: $rangeStr',
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
        if (replaced > 0 ||
            skipHistory > 0 ||
            skipNoRate > 0 ||
            skipProtected > 0 ||
            uncovered > 0.005) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: orange.withAlpha(20),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: orange.withAlpha(80)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (replaced > 0)
                  Text(
                    '• Пересоздание прошлой разбивки: $replaced ЛС',
                    style: TextStyle(fontSize: 11.5, color: cs.onSurface.withAlpha(210)),
                  ),
                if (uncovered > 0.005)
                  Text(
                    '• Не покрыто лимитом $_maxMonths мес.: ${formatRub(uncovered)} (останется входящим остатком самого раннего месяца)',
                    style: TextStyle(fontSize: 11.5, color: orange, fontWeight: FontWeight.w600),
                  ),
                if (skipHistory > 0)
                  Text(
                    '• Пропущено (уже есть реальная история ПД): $skipHistory ЛС',
                    style: TextStyle(fontSize: 11.5, color: cs.onSurface.withAlpha(210)),
                  ),
                if (skipNoRate > 0)
                  Text(
                    '• Пропущено (не найдена ставка/начисление): $skipNoRate ЛС',
                    style: TextStyle(fontSize: 11.5, color: red),
                  ),
                if (skipProtected > 0)
                  Text(
                    '• Пропущено (на расчётных ПД есть оплаты/ГИС): $skipProtected ЛС',
                    style: TextStyle(fontSize: 11.5, color: red),
                  ),
              ],
            ),
          ),
        ],

        if (samples.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Предпросмотр: как разделится долг (первые ${samples.length} из $accountsProcessed ЛС)',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: cs.onSurface.withAlpha(220),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Пока ничего не сохранено — ниже показано, на какие месяцы разобьётся входящий долг каждого абонента после нажатия кнопки «Распределить».',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.3,
              color: cs.onSurface.withAlpha(155),
            ),
          ),
          const SizedBox(height: 8),
          // Понятная расшифровка обозначений
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withAlpha(70),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: cs.outlineVariant.withAlpha(110)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Расшифровка таблицы:',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface.withAlpha(185),
                  ),
                ),
                const SizedBox(height: 4),
                _legendItem(
                  context,
                  badge: 'Долг справа',
                  badgeColor: indigo,
                  text: 'общий входящий долг абонента, который раскладываем по месяцам.',
                ),
                const SizedBox(height: 3),
                _legendItem(
                  context,
                  badge: 'Остаток за неполный мес.',
                  badgeColor: AppTheme.accent(context),
                  text: 'не ошибка — просто долг не делится на целое число месяцев, поэтому хвостик попадает в самый ранний месяц.',
                ),
                const SizedBox(height: 3),
                _legendItem(
                  context,
                  badge: '✓ Совпало с тарифом',
                  badgeColor: green,
                  text: 'месячное начисление из загруженного файла совпало с формулой «тариф × площадь» (ставка проверена).',
                ),
                if (tariffMismatch > 0) ...[
                  const SizedBox(height: 3),
                  _legendItem(
                    context,
                    badge: '⚠ Отличается от тарифа',
                    badgeColor: orange,
                    text: 'начисление в файле не равно «тариф × площадь» (например, льгота или перерасчёт) — долг всё равно разложен.',
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(maxHeight: 260),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: cs.outlineVariant.withAlpha(130)),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: samples.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (ctx, i) {
                final s = samples[i];
                final accNum = s['account_number']?.toString() ?? '—';
                final fio = s['fio']?.toString() ?? '';
                final area = (s['area'] as num?)?.toDouble() ?? 0;
                final ds = (s['debt_start'] as num?)?.toDouble() ?? 0;
                final mCh = (s['monthly_charge'] as num?)?.toDouble() ?? 0;
                final cnt = (s['months_count'] as num?)?.toInt() ?? 0;
                final pFrom = s['period_from_label']?.toString() ?? '—';
                final pTo = s['period_to_label']?.toString() ?? '—';
                final oldestAmt = (s['oldest_month_amount'] as num?)?.toDouble() ?? 0;
                final remUncovered = (s['uncovered_remainder'] as num?)?.toDouble() ?? 0;
                final tCheck = s['tariff_check']?.toString() ?? '';
                final isPartialOldest = mCh > 0.005 && (mCh - oldestAmt).abs() > 0.1;
                final accent = AppTheme.accent(ctx);

                // Понятное описание раскладки: «8 полн. мес. × 1 030,80 ₽» или «~1 030,80 ₽/мес»
                final String periodLine;
                if (cnt <= 1) {
                  periodLine = isPartialOldest
                      ? '$pFrom (1 неполн. мес., норма ${formatRub(mCh)}/мес)'
                      : '$pFrom (1 полный мес. · ${formatRub(mCh)})';
                } else if (isPartialOldest) {
                  final fullMonths = cnt - 1;
                  final uniformMath =
                      ((fullMonths * mCh + oldestAmt) - ds).abs() <= 0.15;
                  periodLine = uniformMath
                      ? '$pFrom — $pTo ($cnt мес.): $fullMonths полн. × ${formatRub(mCh)}'
                      : '$pFrom — $pTo ($cnt мес., ~${formatRub(mCh)}/мес)';
                } else {
                  final uniformMath = (cnt * mCh - ds).abs() <= 0.15;
                  periodLine = uniformMath
                      ? '$pFrom — $pTo ($cnt полн. мес. × ${formatRub(mCh)})'
                      : '$pFrom — $pTo ($cnt мес., ~${formatRub(mCh)}/мес)';
                }

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Л/С $accNum${fio.isNotEmpty ? ' · $fio' : ''}${area > 0 ? ' (${area.toStringAsFixed(1)} м²)' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Долг: ${formatRub(ds)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: indigo,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            periodLine,
                            style: TextStyle(fontSize: 11.5, color: cs.onSurface.withAlpha(205)),
                          ),
                          if (isPartialOldest)
                            Tooltip(
                              message:
                                  'Долг ${formatRub(ds)} не делится ровно на ${formatRub(mCh)}/мес — неполный остаток ${formatRub(oldestAmt)} записан в самый ранний месяц ($pFrom).',
                              child: _miniChip(
                                label: '+ остаток за $pFrom: ${formatRub(oldestAmt)}',
                                color: accent,
                              ),
                            ),
                          if (tCheck == 'matched')
                            Tooltip(
                              message:
                                  'Ежемесячное начисление (${formatRub(mCh)}) совпало с расчётом «тариф БД × площадь».',
                              child: _miniChip(
                                label: '✓ Совпало с тарифом',
                                color: green,
                              ),
                            )
                          else if (tCheck == 'mismatch')
                            Tooltip(
                              message:
                                  'Начисление в файле (${formatRub(mCh)}) отличается от «тариф БД × площадь» (возможна льгота, перерасчёт или свой тариф).',
                              child: _miniChip(
                                label: '⚠ Отличается от тарифа',
                                color: orange,
                              ),
                            )
                          else if (tCheck == 'no_tariff')
                            Tooltip(
                              message:
                                  'В справочнике тарифов не задан тариф — использована сумма начисления из опорного месяца.',
                              child: _miniChip(
                                label: 'По начислению из файла',
                                color: cs.onSurface.withAlpha(150),
                              ),
                            ),
                          if (remUncovered > 0.005)
                            _miniChip(
                              label: 'Свыше $_maxMonths мес.: ${formatRub(remUncovered)}',
                              color: orange,
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],

        if (skippedSamples.isNotEmpty) ...[
          const SizedBox(height: 10),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              'Пропущенные счета (${skippedSamples.length})',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: orange),
            ),
            children: skippedSamples
                .map(
                  (s) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Л/С ${s['account_number'] ?? '—'} · ${s['fio'] ?? ''}',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      s['detail']?.toString() ?? '',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ],
    );
  }

  Widget _miniChip({required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withAlpha(90), width: 0.7),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _legendItem(
    BuildContext context, {
    required String badge,
    required Color badgeColor,
    required String text,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _miniChip(label: badge, color: badgeColor),
        const SizedBox(width: 6),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 1.5),
            child: Text(
              '— $text',
              style: TextStyle(
                fontSize: 11,
                height: 1.28,
                color: cs.onSurface.withAlpha(180),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
