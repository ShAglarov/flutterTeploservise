import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/realtime_screen_mixin.dart';
import '../../../widgets/ios_ui.dart';
import '../report_utils.dart';
import '../report_fetchers.dart';
import '../../../utils/directory_search.dart';

/// Открывает интерактивную шторку для выбранной корзины старения долгов или
/// сегмента дисциплины: список жильцов с выбором конкретных ЛС и реестр их
/// реальных платежей (Касса + Реестр XLS/банк).
Future<void> showAgingBucketPaymentsSheet({
  required BuildContext context,
  required Dio dio,
  required String title,
  String? agingBucket,
  String? disciplineSegment,
  String? periodDate,
  String? periodFrom,
  String? periodTo,
  int? locationId,
  int? boilerHouseId,
  String offBalance = 'exclude',
  bool byPaymentDate = false,
  String paymentSource = 'all',
  double courtMinDebt = 5000.0,
  int courtMinMonths = 3,
  bool onlyOverdue = true,
  required void Function(int? docId) onOpenAccountDoc,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => AgingBucketPaymentsSheet(
      dio: dio,
      title: title,
      agingBucket: agingBucket,
      disciplineSegment: disciplineSegment,
      periodDate: periodDate,
      periodFrom: periodFrom,
      periodTo: periodTo,
      locationId: locationId,
      boilerHouseId: boilerHouseId,
      offBalance: offBalance,
      byPaymentDate: byPaymentDate,
      paymentSource: paymentSource,
      courtMinDebt: courtMinDebt,
      courtMinMonths: courtMinMonths,
      onlyOverdue: onlyOverdue,
      onOpenAccountDoc: (docId) {
        Navigator.pop(ctx);
        onOpenAccountDoc(docId);
      },
    ),
  );
}

class AgingBucketPaymentsSheet extends ConsumerStatefulWidget {
  final Dio dio;
  final String title;
  final String? agingBucket;
  final String? disciplineSegment;
  final String? periodDate;
  final String? periodFrom;
  final String? periodTo;
  final int? locationId;
  final int? boilerHouseId;
  final String offBalance;
  final bool byPaymentDate;
  final String paymentSource;
  final double courtMinDebt;
  final int courtMinMonths;
  final bool onlyOverdue;
  final void Function(int? docId) onOpenAccountDoc;

  const AgingBucketPaymentsSheet({
    super.key,
    required this.dio,
    required this.title,
    this.agingBucket,
    this.disciplineSegment,
    this.periodDate,
    this.periodFrom,
    this.periodTo,
    this.locationId,
    this.boilerHouseId,
    this.offBalance = 'exclude',
    this.byPaymentDate = false,
    this.paymentSource = 'all',
    this.courtMinDebt = 5000.0,
    this.courtMinMonths = 3,
    this.onlyOverdue = true,
    required this.onOpenAccountDoc,
  });

  @override
  ConsumerState<AgingBucketPaymentsSheet> createState() =>
      _AgingBucketPaymentsSheetState();
}

class _AgingBucketPaymentsSheetState
    extends ConsumerState<AgingBucketPaymentsSheet>
    with RealtimeScreenMixin<AgingBucketPaymentsSheet> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

  int _activeTab = 0; // 0 = Жильцы, 1 = Платежи выбранных
  bool _loadingResidents = true;
  String? _residentsError;
  bool _isOpenPeriod = false;
  List<Map<String, dynamic>> _residents = const [];
  final Set<int> _selectedAccountIds = <int>{};
  bool _hasLoadedOnce = false;

  bool _loadingPayments = false;
  String? _paymentsError;
  String _paymentSource = 'all'; // all | cashier | xls
  bool _allTimePayments = true; // По умолчанию «За всё время», чтобы видеть прошлые оплаты должников
  int _paymentsReqSeq = 0;

  List<Map<String, dynamic>> _payments = const [];
  double _paymentsTotal = 0.0;
  int _paymentsCount = 0;
  double _cashierTotal = 0.0;
  double _xlsTotal = 0.0;
  int _residentsReqSeq = 0;

  @override
  void initState() {
    super.initState();
    _paymentSource = widget.paymentSource;
    _loadResidents();
    subscribeRealtime(
      const {'payment_document', 'cashier_operation', 'account', 'debt_notice'},
      readsFromServer: true,
      where: (e) {
        if (e.isBulkReload || widget.locationId == null) return true;
        return e.locationId == null || e.locationId == widget.locationId;
      },
      onEvents: (_) => _loadResidents(silent: true),
    );
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  int? _extractAccountId(Map<String, dynamic> d) {
    final v = d['account_id'];
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '');
  }

  int? _extractDocId(Map<String, dynamic> d) {
    final v = d['doc_id'] ?? d['id'];
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '');
  }

  Future<void> _loadResidents({bool silent = false}) async {
    final seq = ++_residentsReqSeq;
    if (!silent) {
      setState(() {
        _loadingResidents = true;
        _residentsError = null;
      });
    }
    try {
      final items = <Map<String, dynamic>>[];
      var isOpen = false;
      while (true) {
        final resp = await widget.dio.get(
          '/payment-documents/reports/debtors',
          queryParameters: {
            'period_date': ?widget.periodDate,
            'location_id': ?widget.locationId,
            'boiler_house_id': ?widget.boilerHouseId,
            'off_balance': widget.offBalance,
            'only_overdue': widget.onlyOverdue,
            'court_min_debt': widget.courtMinDebt,
            'court_min_months': widget.courtMinMonths,
            'aging_bucket': ?widget.agingBucket,
            'discipline_segment': ?widget.disciplineSegment,
            'limit': 500,
            'offset': items.length,
          },
        );
        if (!mounted || seq != _residentsReqSeq) return;
        final data = resp.data;
        final map = data is Map ? data : const {};
        final rawItems = data is List ? data : (map['items'] as List?) ?? const [];
        items.addAll(rawItems.cast<Map<String, dynamic>>());
        isOpen = map['is_open_period'] == true;
        if (items.length >= (map['total_matched'] as int? ?? items.length)) break;
        if (rawItems.isEmpty) throw StateError('Список ЛС изменился. Обновите данные.');
      }

      final availableIds = <int>{};
      for (final item in items) {
        final aid = _extractAccountId(item);
        if (aid != null) availableIds.add(aid);
      }

      setState(() {
        _residents = items;
        _isOpenPeriod = isOpen;
        if (!silent || !_hasLoadedOnce) {
          _selectedAccountIds
            ..clear()
            ..addAll(availableIds);
        } else {
          // Сохраняем выбор пользователя, убирая только выбывшие из корзины ЛС.
          _selectedAccountIds.retainWhere(availableIds.contains);
        }
        _hasLoadedOnce = true;
        _loadingResidents = false;
        _residentsError = null;
      });

      if (_selectedAccountIds.isNotEmpty) {
        await _loadPayments(silent: silent);
      } else {
        await _loadPayments(silent: true);
      }
    } catch (e) {
      if (!mounted || seq != _residentsReqSeq) return;
      if (silent && _residents.isNotEmpty) return;
      setState(() {
        _residentsError = e.toString();
        _loadingResidents = false;
      });
    }
  }

  Future<void> _loadPayments({bool silent = false}) async {
    final reqSeq = ++_paymentsReqSeq;
    if (_selectedAccountIds.isEmpty) {
      setState(() {
        _loadingPayments = false;
        _paymentsError = null;
        _payments = const [];
        _paymentsTotal = 0.0;
        _paymentsCount = 0;
        _cashierTotal = 0.0;
        _xlsTotal = 0.0;
      });
      return;
    }

    if (!silent) {
      setState(() {
        _loadingPayments = true;
        _paymentsError = null;
      });
    }

    final sortedIds = _selectedAccountIds.toList()..sort();
    final params = <String, dynamic>{
      'source': _paymentSource,
      'sort_by': 'date',
      'sort_order': 'desc',
      'location_id': ?widget.locationId,
      'boiler_house_id': ?widget.boilerHouseId,
      'off_balance': widget.offBalance,
      if (!_allTimePayments) ...reportPaymentDates(
        widget.periodFrom ?? widget.periodDate,
        widget.periodTo ?? widget.periodDate,
        byPaymentDate: widget.byPaymentDate,
      ),
    };

    try {
      final items = <Map<String, dynamic>>[];
      // API ограничивает число ЛС в одном запросе. Суммы считаем один раз
      // после объединения непересекающихся выборок.
      for (var offset = 0; offset < sortedIds.length; offset += 500) {
        final batch = await loadGroupedPayments(widget.dio, {
          ...params,
          'account_ids': sortedIds.skip(offset).take(500).join(','),
        });
        if (!mounted || reqSeq != _paymentsReqSeq) return;
        items.addAll(batch['rows'] as List<Map<String, dynamic>>);
      }
      if (sortedIds.length > 500) {
        String stamp(Map row) => '${row['date'] ?? ''} ${row['time'] ?? ''}';
        items.sort((a, b) => stamp(b).compareTo(stamp(a)));
      }
      final body = summarizePayments(items);
      final byCh = body['by_channel'] is Map
          ? Map<String, dynamic>.from(body['by_channel'] as Map)
          : <String, dynamic>{};
      final cMap = byCh['cashier'] is Map
          ? Map<String, dynamic>.from(byCh['cashier'] as Map)
          : <String, dynamic>{};
      final xMap = byCh['xls_registry'] is Map
          ? Map<String, dynamic>.from(byCh['xls_registry'] as Map)
          : <String, dynamic>{};

      setState(() {
        _payments = items;
        _paymentsTotal = (body['total'] as num?)?.toDouble() ?? 0.0;
        _paymentsCount = (body['count'] as num?)?.toInt() ?? items.length;
        _cashierTotal = ((cMap['amount'] ?? cMap['total']) as num?)?.toDouble() ?? 0.0;
        _xlsTotal = ((xMap['amount'] ?? xMap['total']) as num?)?.toDouble() ?? 0.0;
        _loadingPayments = false;
      });
    } catch (e) {
      if (!mounted || reqSeq != _paymentsReqSeq) return;
      setState(() {
        _paymentsError = e.toString();
        _loadingPayments = false;
      });
    }
  }

  void _toggleResident(int accountId) {
    setState(() {
      if (_selectedAccountIds.contains(accountId)) {
        _selectedAccountIds.remove(accountId);
      } else {
        _selectedAccountIds.add(accountId);
      }
    });
  }

  void _selectAllResidents() {
    setState(() {
      for (final r in _filteredResidents) {
        final aid = _extractAccountId(r);
        if (aid != null) _selectedAccountIds.add(aid);
      }
    });
  }

  void _clearSelection() {
    setState(() {
      _selectedAccountIds.clear();
    });
  }

  void _openSingleResidentPayments(int accountId) {
    setState(() {
      _selectedAccountIds
        ..clear()
        ..add(accountId);
      _activeTab = 1;
    });
    _loadPayments();
  }

  void _openSelectedPayments() {
    setState(() {
      _activeTab = 1;
    });
    _loadPayments();
  }

  void _resetToAllBucketResidents() {
    setState(() {
      _selectedAccountIds.clear();
      for (final r in _residents) {
        final aid = _extractAccountId(r);
        if (aid != null) _selectedAccountIds.add(aid);
      }
    });
    _loadPayments();
  }

  List<Map<String, dynamic>> get _filteredResidents {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _residents;
    return AddressSearchQuery(q, identifierMinLength: 1).accounts(_residents);
  }

  bool get _hasPeriodScope =>
      (widget.periodFrom != null && widget.periodFrom!.isNotEmpty) ||
      (widget.periodTo != null && widget.periodTo!.isNotEmpty) ||
      (widget.periodDate != null && widget.periodDate!.isNotEmpty);

  String _selectionSummaryLabel() {
    if (_selectedAccountIds.isEmpty) return 'Жильцы не выбраны';
    if (_selectedAccountIds.length == 1) {
      final aid = _selectedAccountIds.first;
      final match = _residents.where((r) => _extractAccountId(r) == aid);
      if (match.isNotEmpty) {
        final r = match.first;
        final fio = r['fio']?.toString() ?? 'ЛС';
        final acc = r['account_number']?.toString() ?? '';
        return acc.isNotEmpty ? '$fio · ЛС $acc' : fio;
      }
      return '1 жилец';
    }
    if (_selectedAccountIds.length == _residents.length) {
      return 'Все жильцы категории (${_selectedAccountIds.length} ЛС)';
    }
    return 'Выбрано ${_selectedAccountIds.length} из ${_residents.length} ЛС';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = screenWidth < 380;
    final hideTabIcons = screenWidth < 360 * textScale;
    final height = media.size.height * 0.86;

    final titleInk = isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final tabSelectedBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF005FCC);
    final tabUnselectedBg =
        isDark ? const Color(0xFF1F2636) : const Color(0xFFF4F6FA);
    final tabBorder =
        isDark ? const Color(0xFF3B4660) : const Color(0xFFCBD5E1);
    final baseLabel = theme.textTheme.labelLarge ?? const TextStyle();

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.sheetCornerRadius)),
      ),
      child: Column(
        children: [
          IosSheetHeader(
            title: widget.title,
            titleMaxLines: 2,
            icon: Icons.payments_outlined,
            onClose: () => Navigator.pop(context),
          ),
          // Переключатель вкладок «Жильцы / Платежи выбранных»
          Padding(
            padding: EdgeInsets.fromLTRB(isNarrow ? 10 : 14, 6, isNarrow ? 10 : 14, 8),
            child: SizedBox(
              width: isNarrow ? double.infinity : null,
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  backgroundColor: WidgetStateProperty.resolveWith((states) {
                    return states.contains(WidgetState.selected)
                        ? tabSelectedBg
                        : tabUnselectedBg;
                  }),
                  foregroundColor: WidgetStateProperty.resolveWith((states) {
                    return states.contains(WidgetState.selected)
                        ? Colors.white
                        : titleInk;
                  }),
                  side: WidgetStatePropertyAll(BorderSide(color: tabBorder)),
                  padding: WidgetStatePropertyAll(
                    EdgeInsets.symmetric(
                      horizontal: isNarrow ? 8 : 14,
                      vertical: 8,
                    ),
                  ),
                  visualDensity: isNarrow
                      ? VisualDensity.compact
                      : VisualDensity.standard,
                  textStyle: WidgetStatePropertyAll(
                    baseLabel.copyWith(
                      fontSize: isNarrow ? 12.5 : 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                segments: [
                  ButtonSegment<int>(
                    value: 0,
                    icon: hideTabIcons
                        ? null
                        : const Icon(Icons.people_alt_outlined, size: 16),
                    label: Text(
                      'Жильцы (${_residents.length})',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ButtonSegment<int>(
                    value: 1,
                    icon: hideTabIcons
                        ? null
                        : const Icon(Icons.receipt_long_rounded, size: 16),
                    label: Text(
                      _loadingPayments
                          ? 'Платежи…'
                          : 'Платежи ($_paymentsCount)',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                selected: {_activeTab},
                onSelectionChanged: (sel) {
                  final next = sel.first;
                  setState(() => _activeTab = next);
                  if (next == 1) {
                    _loadPayments();
                  }
                },
              ),
            ),
          ),
          Expanded(
            child: _activeTab == 0
                ? _buildResidentsTab(context, cs, isDark)
                : _buildPaymentsTab(context, cs, isDark),
          ),
        ],
      ),
    );
  }

  Widget _buildResidentsTab(BuildContext context, ColorScheme cs, bool isDark) {
    if (_loadingResidents) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (_residentsError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Ошибка загрузки списка: $_residentsError', textAlign: TextAlign.center),
              const SizedBox(height: 10),
              FilledButton.tonal(
                onPressed: _loadResidents,
                child: const Text('Повторить'),
              ),
            ],
          ),
        ),
      );
    }
    if (_residents.isEmpty) {
      return const Center(child: Text('Нет лицевых счетов в этой категории'));
    }

    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = screenWidth < 380;
    final hPad = isNarrow ? 10.0 : 14.0;
    final stackBulkBar = screenWidth < 430 * textScale;

    final titleInk = isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final hintInk = isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final fieldFill =
        isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final actionInk =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF005FCC);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF005FCC);
    final selectedCardBg =
        isDark ? const Color(0xFF1A2942) : const Color(0xFFEFF6FF);
    final selectedCardBorder =
        isDark ? const Color(0xFF60A5FA) : const Color(0xFF3B82F6);
    final unselectedCardBorder =
        isDark ? const Color(0xFF364159) : const Color(0xFFCBD5E1);
    final debtRedInk =
        isDark ? const Color(0xFFFF8A80) : const Color(0xFFB91C1C);
    final paidGreenInk =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final filtered = _filteredResidents;
    final selectedCount = _selectedAccountIds.length;

    final selectAllBtn = TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: actionInk,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: baseLabel.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      onPressed: _selectAllResidents,
      icon: const Icon(Icons.done_all_rounded, size: 15),
      label: Text('Выбрать всех (${filtered.length})'),
    );

    final clearSelectionBtn = selectedCount > 0
        ? TextButton(
            style: TextButton.styleFrom(
              foregroundColor: actionInk,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: baseLabel.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            onPressed: _clearSelection,
            child: const Text('Снять выбор'),
          )
        : null;

    final selectedCountText = Text(
      'Выбрано: $selectedCount',
      style: baseLabel.copyWith(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: actionInk,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 8),
          child: TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _searchQuery = v),
            style: baseBody.copyWith(
              color: titleInk,
              fontSize: isNarrow ? 13.5 : 14.5,
              height: 1.25,
            ),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: fieldFill,
              hintText: 'Поиск жильца по ФИО, ЛС или адресу…',
              hintMaxLines: 2,
              hintStyle: baseBody.copyWith(
                color: hintInk,
                fontSize: isNarrow ? 13.5 : 14.5,
                height: 1.25,
              ),
              prefixIcon: Icon(Icons.search, size: 18, color: hintInk),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: Icon(Icons.close, size: 16, color: hintInk),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: fieldBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: fieldBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: actionInk, width: 1.5),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            ),
          ),
        ),
        // Панель массового выбора
        Padding(
          padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 8),
          child: stackBulkBar
              ? SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      selectAllBtn,
                      ?clearSelectionBtn,
                      selectedCountText,
                    ],
                  ),
                )
              : Row(
                  children: [
                    selectAllBtn,
                    if (clearSelectionBtn != null) ...[
                      const SizedBox(width: 6),
                      clearSelectionBtn,
                    ],
                    const Spacer(),
                    selectedCountText,
                  ],
                ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(child: Text('По запросу жильцы не найдены'))
              : ListView.builder(
                  padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 12),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) {
                    final d = filtered[i];
                    final aid = _extractAccountId(d);
                    final docId = _extractDocId(d);
                    final isSelected = aid != null && _selectedAccountIds.contains(aid);

                    final debt = (d['total_debt_end'] as num?)?.toDouble() ?? 0.0;
                    final overdue = (d['overdue_debt'] as num?)?.toDouble() ?? debt;
                    final paidInPeriod = (d['total_paid'] as num?)?.toDouble() ?? 0.0;
                    final sid = (d['sid_over_36m_debt'] as num?)?.toDouble() ?? 0.0;
                    final oldest = d['oldest_unpaid_label']?.toString();
                    final lastPaidLabel = d['last_paid_label']?.toString();
                    final court = d['court_order_ready'] == true;
                    final tokenPay = d['token_payment'] == true;
                    final isRegular = widget.disciplineSegment == 'regular' || debt <= 0.01;
                    final shownDebt = isRegular
                        ? debt
                        : (_isOpenPeriod && widget.onlyOverdue ? overdue : debt);

                    final debtText = shownDebt < -0.005
                        ? 'Аванс ${fmtRub(-shownDebt)}'
                        : fmtRub(shownDebt);
                    final debtStyle = baseLabel.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                      color: isRegular || shownDebt <= 0.01
                          ? paidGreenInk
                          : debtRedInk,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    );
                    final fioText = Text(
                      d['fio']?.toString() ?? '—',
                      softWrap: true,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: baseLabel.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        height: 1.28,
                        color: titleInk,
                      ),
                    );
                    final hasPills = paidInPeriod > 0.01 ||
                        (lastPaidLabel != null && lastPaidLabel.isNotEmpty) ||
                        (oldest != null && oldest != '—') ||
                        tokenPay ||
                        court ||
                        sid > 0.01;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: isSelected ? selectedCardBg : cs.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? selectedCardBorder
                              : unselectedCardBorder,
                          width: isSelected ? 1.2 : 0.9,
                        ),
                      ),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          isNarrow ? 2 : 4,
                          8,
                          isNarrow ? 10 : 12,
                          10,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Checkbox(
                              value: isSelected,
                              visualDensity: VisualDensity.compact,
                              onChanged: aid != null ? (_) => _toggleResident(aid) : null,
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (isNarrow) ...[
                                    fioText,
                                    const SizedBox(height: 2),
                                    Text(debtText, style: debtStyle),
                                  ] else
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Expanded(child: fioText),
                                        const SizedBox(width: 8),
                                        Text(debtText, style: debtStyle),
                                      ],
                                    ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${d['address'] ?? ''} • ЛС ${d['account_number'] ?? ''}',
                                    softWrap: true,
                                    style: baseBodySmall.copyWith(
                                      fontSize: 12.5,
                                      height: 1.32,
                                      color: secondaryInk,
                                    ),
                                  ),
                                  if (hasPills) ...[
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        if (paidInPeriod > 0.01)
                                          IosStatusPill(
                                            label: 'Опл. в мес.: ${fmtRub(paidInPeriod)}',
                                            color: AppTheme.green(context),
                                          ),
                                        if (lastPaidLabel != null && lastPaidLabel.isNotEmpty)
                                          IosStatusPill(
                                            label: 'Посл. опл.: $lastPaidLabel',
                                            color: Colors.teal,
                                          ),
                                        if (oldest != null && oldest != '—')
                                          IosStatusPill(
                                            label: 'Долг с $oldest',
                                            color: Colors.blueGrey,
                                          ),
                                        if (tokenPay)
                                          IosStatusPill(
                                            label: 'Символ. оплата',
                                            color: AppTheme.orange(context),
                                          ),
                                        if (court)
                                          const IosStatusPill(
                                            label: 'Суд. приказ',
                                            color: AppTheme.systemIndigo,
                                          ),
                                        if (sid > 0.01)
                                          IosStatusPill(
                                            label: 'СИД ${fmtRub(sid)}',
                                            color: AppTheme.red(context),
                                          ),
                                      ],
                                    ),
                                  ],
                                  if (aid != null || docId != null) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        if (aid != null)
                                          FilledButton.tonalIcon(
                                            style: FilledButton.styleFrom(
                                              backgroundColor: primaryBtnBg,
                                              foregroundColor: Colors.white,
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 6,
                                              ),
                                              minimumSize: Size.zero,
                                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                              textStyle: baseLabel.copyWith(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            onPressed: () => _openSingleResidentPayments(aid),
                                            icon: const Icon(Icons.payments_outlined, size: 14),
                                            label: const Text('Платежи жильца'),
                                          ),
                                        if (docId != null)
                                          OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: actionInk,
                                              side: BorderSide(color: actionInk),
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 6,
                                              ),
                                              minimumSize: Size.zero,
                                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                              textStyle: baseLabel.copyWith(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            onPressed: () => widget.onOpenAccountDoc(docId),
                                            icon: const Icon(Icons.open_in_new_rounded, size: 14),
                                            label: const Text('Карточка ЛС'),
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        // Нижняя панель быстрого перехода к платежам выбранных жильцов
        SafeArea(
          top: false,
          child: Container(
            padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 10),
            decoration: BoxDecoration(
              color: cs.surface,
              border: Border(top: BorderSide(color: unselectedCardBorder)),
            ),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: primaryBtnBg,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  textStyle: baseLabel.copyWith(
                    fontSize: isNarrow ? 13.5 : 14.5,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
                onPressed: selectedCount > 0 ? _openSelectedPayments : null,
                icon: const Icon(Icons.receipt_long_rounded, size: 18),
                label: Text(
                  selectedCount > 0
                      ? 'Показать платежи выбранных ($selectedCount ЛС)'
                      : 'Выберите жильцов для просмотра платежей',
                  softWrap: true,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  static final RegExp _isoDateRe =
      RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:$|\s+(.+)$)');

  String _formatIsoDateForDisplay(String raw) {
    final trimmed = raw.trim();
    final m = _isoDateRe.firstMatch(trimmed);
    if (m == null) return raw;
    final month = int.tryParse(m.group(2)!);
    final day = int.tryParse(m.group(3)!);
    if (month == null ||
        day == null ||
        month < 1 ||
        month > 12 ||
        day < 1 ||
        day > 31) {
      return raw;
    }
    final formatted = '${m.group(3)}.${m.group(2)}.${m.group(1)}';
    final tail = m.group(4);
    return tail != null && tail.isNotEmpty ? '$formatted $tail' : formatted;
  }

  Widget _buildPaymentsTab(BuildContext context, ColorScheme cs, bool isDark) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = screenWidth < 380;
    final hPad = isNarrow ? 10.0 : 14.0;
    final isCompactWidth = screenWidth < 430 * textScale;
    final sideBySideFilterGroups =
        _hasPeriodScope && screenWidth >= 600 * textScale;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final actionInk =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF005FCC);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF005FCC);
    final bannerBg =
        isDark ? const Color(0xFF1A2942) : const Color(0xFFEFF6FF);
    final bannerBorder =
        isDark ? const Color(0xFF3B649B) : const Color(0xFF93C5FD);
    final chipSelectedBg =
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE);
    final chipSelectedInk =
        isDark ? const Color(0xFFE0F2FE) : const Color(0xFF0C4A6E);
    final chipSelectedBorder =
        isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
    final chipUnselectedBg =
        isDark ? const Color(0xFF1F2636) : const Color(0xFFF8FAFC);
    final chipUnselectedBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final amountGreenInk =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF166534);
    final cashierPillColor =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF005FCC);
    final xlsPillColor =
        isDark ? const Color(0xFF5EEAD4) : const Color(0xFF115E59);
    final serviceTagBg =
        isDark ? const Color(0xFF252D3F) : const Color(0xFFF1F5F9);
    final serviceTagBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1);
    final errorInk =
        isDark ? const Color(0xFFFF8A80) : const Color(0xFFB91C1C);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    if (_selectedAccountIds.isEmpty) {
      return LayoutBuilder(
        builder: (_, constraints) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            16,
            24,
            16 + media.padding.bottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - 32 - media.padding.bottom)
                  .clamp(0.0, double.infinity),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.person_search_rounded,
                    size: 40,
                    color: secondaryInk,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Не выбран ни один жилец',
                    textAlign: TextAlign.center,
                    style: baseLabel.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: titleInk,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Отметьте конкретных жильцов на вкладке «Жильцы», чтобы увидеть их платежи.',
                    textAlign: TextAlign.center,
                    style: baseBodySmall.copyWith(
                      fontSize: 12.5,
                      height: 1.35,
                      color: secondaryInk,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      backgroundColor: primaryBtnBg,
                      foregroundColor: Colors.white,
                      textStyle: baseLabel.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: () => setState(() => _activeTab = 0),
                    child: const Text('Перейти к выбору жильцов'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget buildFilterChip({
      required String label,
      required bool selected,
      required ValueChanged<bool> onSelected,
    }) {
      return ChoiceChip(
        label: Text(
          label,
          style: baseLabel.copyWith(
            fontSize: isNarrow ? 11.5 : 12,
            fontWeight: FontWeight.w600,
            color: selected ? chipSelectedInk : titleInk,
          ),
        ),
        selected: selected,
        showCheckmark: true,
        checkmarkColor: selected ? chipSelectedInk : titleInk,
        selectedColor: chipSelectedBg,
        backgroundColor: chipUnselectedBg,
        side: BorderSide(
          color: selected ? chipSelectedBorder : chipUnselectedBorder,
          width: selected ? 1.2 : 0.9,
        ),
        visualDensity: isNarrow
            ? const VisualDensity(horizontal: -2, vertical: -2)
            : VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 5 : 8,
          vertical: 2,
        ),
        labelPadding: EdgeInsets.symmetric(horizontal: isNarrow ? 3 : 4),
        onSelected: onSelected,
      );
    }

    Widget buildFilterGroup(String caption, List<Widget> chips) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            caption,
            style: baseBodySmall.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              height: 1.2,
              color: secondaryInk,
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: chips,
          ),
        ],
      );
    }

    final hasResetAction = _selectedAccountIds.length < _residents.length;
    final stackBannerActions = isCompactWidth && hasResetAction;

    final bannerBtnStyle = TextButton.styleFrom(
      foregroundColor: actionInk,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      minimumSize: Size.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: baseLabel.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    );

    final resetBtn = hasResetAction
        ? TextButton(
            style: bannerBtnStyle,
            onPressed: _resetToAllBucketResidents,
            child: const Text('Все в группе'),
          )
        : null;

    final changeBtn = TextButton(
      style: bannerBtnStyle,
      onPressed: () => setState(() => _activeTab = 0),
      child: const Text('Изменить'),
    );

    final bannerSummaryRow = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(Icons.filter_alt_outlined, size: 16, color: actionInk),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            _selectionSummaryLabel(),
            softWrap: true,
            style: baseLabel.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              height: 1.25,
              color: actionInk,
            ),
          ),
        ),
      ],
    );

    final periodGroup = _hasPeriodScope
        ? buildFilterGroup(
            'Период',
            [
              buildFilterChip(
                label: 'За всё время',
                selected: _allTimePayments,
                onSelected: (_) {
                  if (!_allTimePayments) {
                    setState(() => _allTimePayments = true);
                    _loadPayments();
                  }
                },
              ),
              buildFilterChip(
                label: 'За период отчёта',
                selected: !_allTimePayments,
                onSelected: (_) {
                  if (_allTimePayments) {
                    setState(() => _allTimePayments = false);
                    _loadPayments();
                  }
                },
              ),
            ],
          )
        : null;

    final channelGroup = buildFilterGroup(
      'Канал',
      [
        for (final src in const [
          ('all', 'Все каналы'),
          ('cashier', 'Касса'),
          ('xls', 'Реестр XLS'),
        ])
          buildFilterChip(
            label: src.$2,
            selected: _paymentSource == src.$1,
            onSelected: (_) {
              if (_paymentSource != src.$1) {
                setState(() => _paymentSource = src.$1);
                _loadPayments();
              }
            },
          ),
      ],
    );

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 8),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Полоса выбранных жильцов + сброс
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(
                    horizontal: isNarrow ? 10 : 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: bannerBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: bannerBorder),
                  ),
                  child: stackBannerActions
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            bannerSummaryRow,
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                ?resetBtn,
                                changeBtn,
                              ],
                            ),
                          ],
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(child: bannerSummaryRow),
                            const SizedBox(width: 6),
                            ?resetBtn,
                            changeBtn,
                          ],
                        ),
                ),
                const SizedBox(height: 8),
                // Фильтры: период и канал разделены визуально
                if (sideBySideFilterGroups && periodGroup != null)
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      spacing: 16,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.start,
                      children: [
                        periodGroup,
                        channelGroup,
                      ],
                    ),
                  )
                else ...[
                  if (periodGroup != null) ...[
                    periodGroup,
                    const SizedBox(height: 8),
                  ],
                  channelGroup,
                ],
                // Итоговая плашка
                if (!_loadingPayments && _paymentsError == null) ...[
                  const SizedBox(height: 8),
                  IosGlassCard(
                    padding: EdgeInsets.symmetric(
                      horizontal: isNarrow ? 10 : 12,
                      vertical: 9,
                    ),
                    borderRadius: 14,
                    tintColor: amountGreenInk,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Expanded(
                              child: Text(
                                'Платежей: $_paymentsCount',
                                style: baseLabel.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  height: 1.25,
                                  color: titleInk,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              fmtRub(_paymentsTotal),
                              style: baseLabel.copyWith(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                height: 1.2,
                                color: amountGreenInk,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 12,
                          runSpacing: 2,
                          children: [
                            Text(
                              'Касса: ${fmtRub(_cashierTotal)}',
                              style: baseBodySmall.copyWith(
                                fontSize: 12,
                                height: 1.3,
                                color: secondaryInk,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            Text(
                              'Реестр XLS: ${fmtRub(_xlsTotal)}',
                              style: baseBodySmall.copyWith(
                                fontSize: 12,
                                height: 1.3,
                                color: secondaryInk,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_loadingPayments)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else if (_paymentsError != null)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  24,
                  16,
                  24,
                  16 + media.padding.bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Ошибка загрузки платежей: $_paymentsError',
                      textAlign: TextAlign.center,
                      style: baseBody.copyWith(
                        fontSize: 13,
                        height: 1.35,
                        color: errorInk,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        backgroundColor: primaryBtnBg,
                        foregroundColor: Colors.white,
                        textStyle: baseLabel.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: _loadPayments,
                      child: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            ),
          )
        else if (_payments.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  24,
                  16,
                  24,
                  16 + media.padding.bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.payments_outlined,
                      size: 38,
                      color: secondaryInk,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _allTimePayments
                          ? 'У выбранных жильцов платежей не найдено'
                          : 'За выбранный период у этих жильцов нет платежей',
                      textAlign: TextAlign.center,
                      style: baseLabel.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        color: titleInk,
                      ),
                    ),
                    if (!_allTimePayments) ...[
                      const SizedBox(height: 10),
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          backgroundColor: primaryBtnBg,
                          foregroundColor: Colors.white,
                          textStyle: baseLabel.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: () {
                          setState(() => _allTimePayments = true);
                          _loadPayments();
                        },
                        child: const Text('Показать платежи за всё время'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              hPad,
              0,
              hPad,
              16 + media.padding.bottom,
            ),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) {
                  final p = _payments[i];
                  final amount = (p['amount'] as num?)?.toDouble() ?? 0.0;
                  final isCashier = p['channel'] == 'cashier';
                  final chColor = isCashier ? cashierPillColor : xlsPillColor;
                  final docId = p['doc_id'] is num
                      ? (p['doc_id'] as num).toInt()
                      : int.tryParse(p['doc_id']?.toString() ?? '');
                  final dateStr = p['date']?.toString() ?? '—';
                  final formattedDate = _formatIsoDateForDisplay(dateStr);
                  final timeStr = p['time']?.toString();
                  final whenLabel = timeStr != null && timeStr.isNotEmpty
                      ? '$formattedDate $timeStr'
                      : formattedDate;
                  final serviceStr = p['service']?.toString() ?? '';
                  final cashierStr = p['cashier']?.toString() ?? '';
                  final period = paymentPeriodLabel(p);
                  final periodCaption =
                      period.isEmpty ? null : 'Период: $period';

                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: i == _payments.length - 1 ? 0 : 8,
                    ),
                    child: IosGlassCard(
                      padding: EdgeInsets.symmetric(
                        horizontal: isNarrow ? 10 : 12,
                        vertical: 10,
                      ),
                      borderRadius: 14,
                      onTap: docId != null
                          ? () => widget.onOpenAccountDoc(docId)
                          : null,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        p['fio']?.toString() ?? '—',
                                        softWrap: true,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: baseLabel.copyWith(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          height: 1.25,
                                          color: titleInk,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '+${fmtRub(amount)}',
                                      style: baseLabel.copyWith(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        height: 1.25,
                                        color: amountGreenInk,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${p['address'] ?? ''} • ЛС ${p['account_number'] ?? ''}',
                                  softWrap: true,
                                  style: baseBodySmall.copyWith(
                                    fontSize: 12.5,
                                    height: 1.32,
                                    color: secondaryInk,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 5,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    IosStatusPill(
                                      label: p['channel_label']?.toString() ??
                                          (isCashier ? 'Касса' : 'Реестр XLS'),
                                      color: chColor,
                                    ),
                                    Text(
                                      whenLabel,
                                      style: baseBodySmall.copyWith(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        height: 1.25,
                                        color: titleInk,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    if (serviceStr.isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: serviceTagBg,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                            color: serviceTagBorder,
                                            width: 0.7,
                                          ),
                                        ),
                                        child: Text(
                                          serviceStr,
                                          softWrap: true,
                                          style: baseBodySmall.copyWith(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            height: 1.25,
                                            color: secondaryInk,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                if (periodCaption != null ||
                                    cashierStr.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 2,
                                    children: [
                                      if (periodCaption != null)
                                        Text(
                                          periodCaption,
                                          softWrap: true,
                                          style: baseBodySmall.copyWith(
                                            fontSize: 11.5,
                                            height: 1.3,
                                            color: secondaryInk,
                                          ),
                                        ),
                                      if (cashierStr.isNotEmpty)
                                        Text(
                                          cashierStr,
                                          softWrap: true,
                                          style: baseBodySmall.copyWith(
                                            fontSize: 11.5,
                                            height: 1.3,
                                            color: secondaryInk,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (docId != null) ...[
                            const SizedBox(width: 4),
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: secondaryInk,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
                childCount: _payments.length,
              ),
            ),
          ),
      ],
    );
  }
}
