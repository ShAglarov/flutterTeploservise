import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/location_models.dart';
import '../services/list_revalidation.dart';
import '../services/resource_billing_service.dart';
import 'accountant_help_screen.dart';
import 'resource_rules_screen.dart';
import '../services/base_api_service.dart';
import '../services/billing_creation.dart';
import '../utils/billing_read_scope.dart';
import '../utils/api_json.dart';
import '../utils/app_theme.dart';
import '../utils/billing_input.dart';
import '../utils/offline_write.dart';
import '../utils/tariff_rates.dart';
import '../utils/error_message_mapper.dart';
import '../utils/realtime_list_patcher.dart';
import '../utils/realtime_screen_mixin.dart';
import '../widgets/house_selection_dialog.dart';
import '../widgets/house_kind_filter.dart';
import '../widgets/billing_creation_guard.dart';
import '../widgets/controlled_dialog.dart';
import '../widgets/ios_ui.dart';
import '../widgets/live_billing_form.dart';
import '../widgets/live_conflict_guard.dart';
import '../utils/house_row_search.dart';

/// Экран управления тарифами — аналог cengz, cento, centbo, cenLIF и др. форм FoxPro.
/// Позволяет просматривать, создавать, редактировать и удалять тарифы по услугам.
class TariffsScreen extends ConsumerStatefulWidget {
  const TariffsScreen({super.key});

  @override
  ConsumerState<TariffsScreen> createState() => _TariffsScreenState();
}

class _TariffsScreenState extends ConsumerState<TariffsScreen>
    with RealtimeScreenMixin<TariffsScreen>, BillingCreationGuard<TariffsScreen> {
  List<Map<String, dynamic>> _tariffs = [];
  bool _isLoading = true;
  String? _error;
  String? _selectedService;
  bool _showInactive = false;
  final ScrollController _filterScrollCtrl = ScrollController();

  Map<String, String> _extraServices = {};

  static const serviceLabels = basicBillingServices;

  static const Map<String, IconData> serviceIcons = {
    'heating': Icons.whatshot_rounded,
    'hot_water': Icons.water_drop_rounded,
    'maintenance': Icons.build_circle_rounded,
    'waste': Icons.delete_sweep_rounded,
    'odn_electricity': Icons.electrical_services_rounded,
    'odn_water': Icons.water_rounded,
  };

  static const Map<String, String> unitLabels = {
    'per_sqm': 'за м²',
    'per_person': 'за чел.',
    'fixed': 'фикс.',
  };

  Map<String, String> get _allServices => {...serviceLabels, ..._extraServices};

  IconData _iconFor(String code) =>
      serviceIcons[code] ?? Icons.add_business_rounded;

  Color _colorFor(BuildContext context, String code) => switch (code) {
        'heating' => Colors.deepOrange,
        'hot_water' => AppTheme.accent(context),
        'maintenance' => Colors.teal,
        'waste' => Colors.brown,
        'odn_electricity' => Colors.amber,
        'odn_water' => Colors.cyan,
        _ => AppTheme.systemIndigo,
      };

  late final _scope = ref.read(billingReadScopeProvider);
  bool get _inScope => mounted && ref.read(billingReadScopeProvider) == _scope;

  @override
  void initState() {
    super.initState();
    _load();
    subscribeRealtime(
      const {'tariff', 'extra_service'},
      readsFromServer: true,
      onEvents: (events) {
        if (!_inScope) return;
        final onlyTariffs = events.isNotEmpty &&
            events.every((e) => e.entityType == 'tariff' && !e.isBulkReload);
        if (onlyTariffs) {
          var current = _tariffs;
          var ok = true;
          for (final ev in events) {
            final patched = RealtimeListPatcher.applyMaps(
              current,
              ev,
              matchesFilter: (m) {
                if (!_showInactive && m['is_active'] == false) return false;
                if (_selectedService != null && m['service'] != _selectedService) {
                  return false;
                }
                return true;
              },
            );
            if (patched == null) {
              ok = false;
              break;
            }
            current = patched;
          }
          if (ok && !_isLoading && _error == null) {
            _tariffRead?.cancel();
            ++_loadVersion;
            setState(() => _tariffs = current);
            return;
          }
        }
        _load(silent: true);
      },
    );
  }

  @override
  void dispose() {
    _cancelLists();
    _filterScrollCtrl.dispose();
    super.dispose();
  }

  ListRevalidation? _tariffRead;
  ListRevalidation? _extraRead;

  void _cancelLists() {
    _tariffRead?.cancel();
    _extraRead?.cancel();
  }

  int _loadVersion = 0;
  Future<void> _load({bool silent = false}) async {
    if (!_inScope) return;
    _cancelLists();
    final tariffs = _tariffRead = ListRevalidation();
    final extras = _extraRead = ListRevalidation();
    final version = ++_loadVersion;
    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final dio = ref.read(dioProvider);
      final params = <String, dynamic>{
        'active_only': !_showInactive,
      };
      if (_selectedService != null) params['service'] = _selectedService;

      final resp = await dio.get('/tariffs/', queryParameters: params, options: tariffs.options());
      if (!_inScope || version != _loadVersion) return;
      tariffs.apply(resp, (response) {
        if (!_inScope || version != _loadVersion || response.statusCode != 200) return;
        final rows = List<Map<String, dynamic>>.from(response.data as List);
        setState(() {
          _tariffs = rows;
          _isLoading = false;
          _error = null;
        });
      });

      try {
        final extra = await dio.get('/extra-services/',
            queryParameters: {'active_only': true}, options: extras.options());
        extras.apply(extra, (response) {
          if (!_inScope || !identical(extras, _extraRead)) return;
          final items = (response.data['items'] as List?) ?? [];
          final labels = {
            for (final item in items.cast<Map<String, dynamic>>())
              item['code'] as String: (item['name'] ?? item['code']) as String,
          };
          setState(() => _extraServices = labels);
        });
      } catch (_) {
        // Ошибка подгрузки названий доп. услуг не должна скрывать список тарифов
      }
    } catch (e) {
      if (!_inScope || version != _loadVersion) return;
      if (!silent || _tariffs.isEmpty) {
        setState(() => _error = ErrorMessageMapper.map(e));
      }
    }
    if (_inScope && version == _loadVersion) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(billingReadScopeProvider) != _scope) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Сеанс изменился. Откройте раздел заново.')),
      );
    }
    final creation = watchCreation(ref);
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 440;
    final canPop = Navigator.of(context).canPop();
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14.0;
    final tightHeader = compact && canPop && textScale > 1.15;
    final btnSize = tightHeader ? 34.0 : 36.0;
    final btnIconSize = tightHeader ? 18.0 : 19.0;
    final gap = tightHeader ? 6.0 : 8.0;

    return Scaffold(
      bottomNavigationBar: creation.notice,
      appBar: AppBar(
        centerTitle: compact ? false : null,
        leadingWidth: compact && canPop ? 44 : null,
        titleSpacing: compact
            ? (canPop ? (tightHeader ? 2 : 4) : 16)
            : null,
        title: const Text('Тарифы'),
        actions: [
          const AccountantHelpButton(AccountantTopic.tariffs),
          if (!tightHeader) const SizedBox(width: 2),
          IosCircleIconButton(
            icon: Icons.speed_outlined,
            tooltip: 'Ресурсные тарифы и нормативы',
            size: btnSize,
            iconSize: btnIconSize,
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const ResourceRulesScreen(),
            )),
          ),
          SizedBox(width: gap),
          IosCircleIconButton(
            icon: _showInactive
                ? Icons.visibility_rounded
                : Icons.visibility_off_rounded,
            tooltip:
                _showInactive ? 'Скрыть неактивные' : 'Показать неактивные',
            size: btnSize,
            iconSize: btnIconSize,
            onPressed: () {
              setState(() => _showInactive = !_showInactive);
              _load();
            },
          ),
          SizedBox(width: gap),
          if (creation.allowedNow) IosCircleIconButton(
            icon: Icons.add_rounded,
            tooltip: 'Новый тариф',
            size: btnSize,
            iconSize: btnIconSize,
            onPressed: () => _editTariff(null),
          ),
          SizedBox(width: tightHeader ? 8 : (compact ? 12 : 16)),
        ],
      ),
      body: Center(
        child: IosAdaptiveBody(
          child: Column(
            children: [
              _buildServiceFilter(context),
              Expanded(child: _buildBody(context, creation)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildServiceFilter(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: double.infinity,
      child: RawScrollbar(
        controller: _filterScrollCtrl,
        thumbVisibility: true,
        trackVisibility: true,
        thickness: 3,
        radius: const Radius.circular(3),
        trackRadius: const Radius.circular(3),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
        thumbColor: onSurface.withAlpha(isDark ? 115 : 100),
        trackColor: onSurface.withAlpha(isDark ? 28 : 22),
        trackBorderColor: Colors.transparent,
        child: SingleChildScrollView(
          controller: _filterScrollCtrl,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: Row(
            children: [
              _buildFilterChip(context, null, 'Все', Icons.grid_view_rounded),
              for (final e in _allServices.entries) ...[
                const SizedBox(width: 8),
                _buildFilterChip(context, e.key, e.value, _iconFor(e.key)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChip(
      BuildContext context, String? service, String label, IconData icon) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSelected = _selectedService == service;
    final color =
        service != null ? _colorFor(context, service) : AppTheme.accent(context);
    final unselectedLabel =
        isDark ? const Color(0xFFE5E5EA) : const Color(0xFF2C2C32);

    return FilterChip(
      selected: isSelected,
      showCheckmark: false,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: isSelected ? Colors.white : color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: isSelected ? Colors.white : unselectedLabel,
            ),
          ),
        ],
      ),
      selectedColor: color,
      backgroundColor: isDark
          ? Colors.white.withAlpha(14)
          : Colors.white.withAlpha(235),
      side: BorderSide(
        color: isSelected
            ? color
            : (isDark
                ? Colors.white.withAlpha(38)
                : Colors.black.withAlpha(34)),
        width: 0.85,
      ),
      onSelected: (_) {
        setState(() => _selectedService = isSelected ? null : service);
        _load();
      },
    );
  }

  Widget _buildBody(BuildContext context, BillingCreation creation) {
    final secondaryColor = AppTheme.secondaryText(context);
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(child: SingleChildScrollView(child: IosEmptyState(
        icon: Icons.error_outline_rounded,
        iconColor: AppTheme.red(context),
        title: 'Ошибка загрузки',
        subtitle: _error!,
        subtitleColor: secondaryColor,
        action: FilledButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Повторить'),
        ),
      )));
    }
    if (_tariffs.isEmpty) {
      return Center(child: SingleChildScrollView(child: IosEmptyState(
        icon: Icons.price_change_rounded,
        iconColor: AppTheme.accent(context),
        title: _selectedService != null
            ? 'Нет тарифов для ${_allServices[_selectedService]}'
            : 'Нет тарифов',
        subtitle: 'Добавьте тариф для расчёта начислений по услугам',
        subtitleColor: secondaryColor,
        action: !creation.allowedNow ? null : FilledButton.icon(
          onPressed: () => _editTariff(null),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Добавить тариф'),
        ),
      )));
    }

    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final t in _tariffs) {
      final svc = t['service'] as String? ?? 'unknown';
      grouped.putIfAbsent(svc, () => []).add(t);
    }

    final cs = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: grouped.entries.map((entry) {
          final svc = entry.key;
          final items = entry.value;
          final color = _colorFor(context, svc);
          final icon = _iconFor(svc);
          final label = _allServices[svc] ?? svc;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 8),
                child: Row(
                  children: [
                    IosSquircleIcon(icon: icon, color: color, size: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                    IosStatusPill(label: '${items.length} шт.', color: color),
                  ],
                ),
              ),
              ...items.map((t) => _buildTariffCard(context, t, color)),
              const SizedBox(height: 8),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTariffCard(
      BuildContext context, Map<String, dynamic> t, Color color) {
    final cs = Theme.of(context).colorScheme;
    final isActive = t['is_active'] == true;
    final monthly = parseMonthlyRates(t['monthly_rates']);
    final headline = formatTariffHeadline(t);
    final unitLabel = unitLabels[t['unit']] ?? t['unit'] ?? '';
    final locationName = t['location_name'] ?? 'Все дома';
    final effectiveFrom = t['effective_from'] ?? '';
    final effectiveTo = t['effective_to'];
    final note = t['note'];
    final red = AppTheme.red(context);
    final green = AppTheme.green(context);
    final orange = AppTheme.orange(context);

    return Opacity(
      opacity: isActive ? 1.0 : 0.65,
      child: IosGlassCard(
        margin: const EdgeInsets.only(bottom: 8),
        onTap: () => _editTariff(t),
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 52,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                color: isActive ? color : cs.onSurface.withAlpha(70),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Text(
                        headline,
                        style: TextStyle(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                          color: isActive
                              ? cs.onSurface
                              : cs.onSurface.withAlpha(135),
                        ),
                      ),
                      IosStatusPill(label: unitLabel, color: color),
                      if (monthly != null)
                        IosStatusPill(
                          label: 'По месяцам (${monthly.length})',
                          color: AppTheme.systemIndigo,
                        ),
                      if (!isActive)
                        IosStatusPill(label: 'Неактивен', color: red),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(Icons.home_outlined,
                          size: 14, color: AppTheme.secondaryText(context)),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          locationName,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.secondaryText(context),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 13,
                        color: AppTheme.secondaryText(context),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          effectiveTo != null
                              ? 'с $effectiveFrom по $effectiveTo'
                              : 'с $effectiveFrom',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.secondaryText(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (monthly != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        spacing: 5,
                        runSpacing: 4,
                        children: [
                          for (final item in sortedMonthlyRateEntries(monthly))
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: color.withAlpha(24),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: color.withAlpha(65),
                                  width: 0.6,
                                ),
                              ),
                              child: Text(
                                '${item.label} ${formatTariffRateCompact(item.rate)}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: cs.onSurface.withAlpha(210),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (note != null && note.toString().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        note.toString(),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontStyle: FontStyle.italic,
                          color: cs.onSurface.withAlpha(135),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_horiz_rounded,
                  color: cs.onSurface.withAlpha(150)),
              onSelected: (v) {
                if (v == 'edit') _editTariff(t);
                if (v == 'toggle') _toggleActive(t);
                if (v == 'delete') _delete(t['id'] as int);
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'edit',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.edit_rounded, size: 20),
                    title: Text('Редактировать'),
                  ),
                ),
                PopupMenuItem(
                  value: 'toggle',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      isActive
                          ? Icons.pause_circle_rounded
                          : Icons.play_circle_rounded,
                      size: 20,
                      color: isActive ? orange : green,
                    ),
                    title: Text(isActive ? 'Деактивировать' : 'Активировать'),
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading:
                        Icon(Icons.delete_outline_rounded, size: 20, color: red),
                    title: Text('Удалить', style: TextStyle(color: red)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editTariff(Map<String, dynamic>? existing) async {
    final isNew = existing == null;
    if (isNew && !mayCreateBilling) return;
    String selectedService = (existing?['service'] as String?) ?? 'heating';
    String selectedUnit = (existing?['unit'] as String?) ?? 'per_sqm';
    final initialMonthly = parseMonthlyRates(existing?['monthly_rates']);
    bool useMonthly = initialMonthly != null;
    String? monthlyError;

    final rateCtrl = TextEditingController(
      text: existing != null
          ? asDoubleOrNull(existing['rate'])?.toString() ?? ''
          : '',
    );
    final monthCtrls = <int, TextEditingController>{
      for (var m = 1; m <= 12; m++)
        m: TextEditingController(
          text: initialMonthly?[m] != null
              ? formatTariffRateCompact(initialMonthly![m]!)
              : '',
        ),
    };
    final noteCtrl = TextEditingController(text: existing?['note'] ?? '');
    final fromCtrl = _IsoDisplayDateController(
      text:
          existing?['effective_from'] ??
          DateTime.now().toIso8601String().substring(0, 10),
    );
    final toCtrl = _IsoDisplayDateController(
      text: existing?['effective_to'] ?? '',
    );

    int? selectedLocationId = existing?['location_id'] as int?;
    String selectedLocationName =
        existing?['location_name'] ??
        (selectedLocationId == null ? 'Все дома' : 'Дом №$selectedLocationId');
    final formKey = GlobalKey<FormState>();

    Map<int, double> collectMonthlyRates() {
      final out = <int, double>{};
      for (var m = 1; m <= 12; m++) {
        final txt = monthCtrls[m]!.text.trim();
        if (txt.isEmpty) continue;
        final v = billingDecimal(txt);
        if (v != null && v > 0) out[m] = v;
      }
      return out;
    }

    bool saving = false;
    Future<void> save(
      BuildContext ctx,
      StateSetter setDialogState,
      LiveConflictController guard,
    ) async {
      if (!validateBillingForm(formKey)) return;

      final body = <String, dynamic>{
        'unit': selectedUnit,
        'effective_from': fromCtrl.text,
        'note': noteCtrl.text.isEmpty ? null : noteCtrl.text,
      };
      if (useMonthly) {
        final rates = collectMonthlyRates();
        if (rates.isEmpty) {
          setDialogState(() {
            monthlyError = 'Укажите ставку больше 0 хотя бы для одного месяца';
          });
          return;
        }
        body['monthly_rates'] = serializeMonthlyRates(rates);
        body['rate'] = meanMonthlyRate(rates);
      } else {
        body['rate'] = billingDecimal(rateCtrl.text)!;
        if (!isNew) {
          body['monthly_rates'] = null;
        }
      }
      if (!isNew || toCtrl.text.isNotEmpty) {
        body['effective_to'] = toCtrl.text.isEmpty ? null : toCtrl.text;
      }
      if (isNew) {
        body['service'] = selectedService;
        body['location_id'] = selectedLocationId;
      }

      try {
        final dio = ref.read(dioProvider);
        if (isNew) {
          await postBillingCreation(dio, '/tariffs/', data: body,
              permitted: () => mayCreateBilling);
        } else {
          await dio.put(
            '/tariffs/${existing['id']}',
            data: body,
            options: offlineWriteOptions(ifUnmodifiedSince: guard.baseVersion),
          );
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(isNew ? 'Тариф создан' : 'Тариф обновлён'),
              backgroundColor: AppTheme.green(context),
            ),
          );
        }
        if (ctx.mounted) Navigator.pop(ctx, true);
        if (mounted) _load();
      } catch (e) {
        if (ctx.mounted && guard.handleHttpConflict(e)) return;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(ErrorMessageMapper.map(e)),
              backgroundColor: AppTheme.red(context),
            ),
          );
        }
      }
    }

    await showControlledDialog<bool>(
      controllers: [
        rateCtrl,
        noteCtrl,
        fromCtrl,
        toCtrl,
        ...monthCtrls.values,
      ],
      context: context,
      builder: (ctx) => guardCreationForm(isNew, LiveBillingForm(
        entity: 'tariff',
        path: 'tariffs',
        record: existing,
        fields: {
          'rate': rateCtrl,
          'note': noteCtrl,
          'effective_from': fromCtrl,
          'effective_to': toCtrl,
        },
        selection: () => {
          'unit': selectedUnit,
          'monthly_rates': useMonthly
              ? serializeMonthlyRates(collectMonthlyRates())
              : null,
        },
        applySelection: (values) {
          if (values['unit'] != null) selectedUnit = values['unit'];
          if (values.containsKey('monthly_rates')) {
            final parsed = parseMonthlyRates(values['monthly_rates']);
            useMonthly = parsed != null;
            for (var m = 1; m <= 12; m++) {
              final next = parsed?[m] != null
                  ? formatTariffRateCompact(parsed![m]!)
                  : '';
              if (monthCtrls[m]!.text != next) monthCtrls[m]!.text = next;
            }
          }
        },
        builder: (ctx, setDialogState, guard) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          title: Text(isNew ? 'Новый тариф' : 'Редактирование тарифа'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (guard.hasWarning) LiveConflictBanner(controller: guard),
                    if (isNew) ...[
                      DropdownButtonFormField<String>(
                        key: ValueKey(selectedService),
                        initialValue: selectedService,
                        isDense: false,
                        itemHeight: null,
                        selectedItemBuilder: (_) => [
                          for (final service in _allServices.entries)
                            if (service.key == selectedService)
                              Text(service.value)
                            else
                              const SizedBox.shrink(),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Услуга',
                          isDense: true,
                          prefixIcon: Icon(Icons.category_rounded, size: 19),
                        ),
                        isExpanded: true,
                        items: _allServices.entries
                            .map(
                              (e) => DropdownMenuItem(
                                value: e.key,
                                child: Row(
                                  children: [
                                    Icon(
                                      _iconFor(e.key),
                                      size: 18,
                                      color: _colorFor(ctx, e.key),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 8),
                                        child: Text(e.value),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) =>
                            setDialogState(() => selectedService = v!),
                      ),
                      const SizedBox(height: 14),
                    ] else ...[
                      Row(
                        children: [
                          IosSquircleIcon(
                            icon: _iconFor(selectedService),
                            color: _colorFor(ctx, selectedService),
                            size: 30,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _allServices[selectedService] ?? selectedService,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ],
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment<bool>(
                            value: false,
                            label: Text('Единая ставка'),
                            icon: Icon(Icons.payments_rounded, size: 16),
                          ),
                          ButtonSegment<bool>(
                            value: true,
                            label: Text('По месяцам'),
                            icon: Icon(Icons.calendar_month_rounded, size: 16),
                          ),
                        ],
                        selected: {useMonthly},
                        onSelectionChanged: (sel) => setDialogState(() {
                          useMonthly = sel.first;
                          monthlyError = null;
                        }),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (!useMonthly)
                      TextFormField(
                        controller: rateCtrl,
                        validator: (v) => (billingDecimal(v) ?? 0) > 0
                            ? null
                            : 'Введите ставку больше 0',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Ставка (₽)',
                          errorMaxLines: 3,
                          isDense: true,
                          prefixIcon: Icon(Icons.payments_rounded, size: 19),
                          hintText: '0.00',
                          suffixText: '₽',
                        ),
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Пустое поле — не начисляется в этот месяц',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Theme.of(ctx)
                                        .colorScheme
                                        .onSurface
                                        .withAlpha(155),
                                  ),
                                ),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                onPressed: () => setDialogState(() {
                                  for (final c in monthCtrls.values) {
                                    c.clear();
                                  }
                                  monthlyError = null;
                                }),
                                child: const Text('Очистить'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          LayoutBuilder(
                            builder: (gridCtx, constraints) {
                              final cols = constraints.maxWidth >= 360 ? 3 : 2;
                              const gap = 8.0;
                              final cellWidth =
                                  (constraints.maxWidth - gap * (cols - 1)) /
                                      cols;
                              return Wrap(
                                spacing: gap,
                                runSpacing: 10,
                                children: [
                                  for (var m = 1; m <= 12; m++)
                                    SizedBox(
                                      width: cellWidth,
                                      child: TextFormField(
                                        key: ValueKey('tariff_month_$m'),
                                        controller: monthCtrls[m],
                                        onChanged: (_) {
                                          if (monthlyError != null) {
                                            setDialogState(
                                              () => monthlyError = null,
                                            );
                                          }
                                        },
                                        validator: (v) {
                                          final t = v?.trim() ?? '';
                                          if (t.isEmpty) return null;
                                          final parsed = billingDecimal(t);
                                          if (parsed == null) {
                                            return 'Число ≥ 0';
                                          }
                                          return null;
                                        },
                                        keyboardType:
                                            const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                        decoration: InputDecoration(
                                          labelText:
                                              tariffMonthShortNames[m - 1],
                                          isDense: true,
                                          hintText: '—',
                                          suffixText: '₽',
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                          if (monthlyError != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                monthlyError!,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.red(ctx),
                                ),
                              ),
                            ),
                        ],
                      ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: selectedUnit,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Единица',
                        isDense: true,
                        prefixIcon: Icon(Icons.straighten_rounded, size: 19),
                      ),
                      items: unitLabels.entries
                          .map(
                            (e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setDialogState(() => selectedUnit = v!),
                    ),
                    const SizedBox(height: 14),
                    InkWell(
                      borderRadius: BorderRadius.circular(
                        AppTheme.fieldCornerRadius,
                      ),
                      onTap: !isNew
                          ? null
                          : () => _selectLocation(ctx, selectedLocationId, (
                              id,
                              name,
                            ) {
                              if (!ctx.mounted || !mayCreateBilling) return;
                              setDialogState(() {
                                selectedLocationId = id;
                                selectedLocationName = name;
                              });
                            }),
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Дом',
                          isDense: true,
                          helperText: isNew
                              ? null
                              : 'Дом можно выбрать только при создании тарифа',
                          helperMaxLines: 3,
                          prefixIcon: const Icon(Icons.home_rounded, size: 19),
                          suffixIcon: Icon(
                            isNew
                                ? Icons.chevron_right_rounded
                                : Icons.lock_outline_rounded,
                            size: 19,
                          ),
                        ),
                        child: Text(
                          selectedLocationName,
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (ctx, constraints) {
                        final theme = Theme.of(ctx);
                        final isDark = theme.brightness == Brightness.dark;
                        final secondaryText = isDark
                            ? const Color(0xFFC7C7CC)
                            : const Color(0xFF484850);
                        final hintColor = isDark
                            ? const Color(0xFFA8A8B0)
                            : const Color(0xFF5A5A64);
                        final full = constraints.maxWidth;
                        final width = full < 450 ? full : (full - 10) / 2;
                        final compactIcons = width < 280;
                        final iconConstraints = compactIcons
                            ? const BoxConstraints(minWidth: 36, minHeight: 40)
                            : const BoxConstraints(minWidth: 44, minHeight: 44);
                        return Wrap(
                          spacing: 10,
                          runSpacing: 14,
                          children: [
                            SizedBox(
                              width: width,
                              child: TextField(
                                controller: fromCtrl,
                                style: const TextStyle(fontSize: 15),
                                decoration: InputDecoration(
                                  labelText: 'Действует с',
                                  labelStyle: TextStyle(color: secondaryText),
                                  floatingLabelBehavior:
                                      FloatingLabelBehavior.always,
                                  isDense: true,
                                  hintText: 'ДД.ММ.ГГГГ',
                                  hintStyle: TextStyle(color: hintColor),
                                  suffixIcon: IconButton(
                                    tooltip: 'Выбрать дату начала',
                                    constraints: iconConstraints,
                                    padding: compactIcons
                                        ? EdgeInsets.zero
                                        : null,
                                    icon: const Icon(
                                      Icons.calendar_today_rounded,
                                      size: 18,
                                    ),
                                    onPressed: () async {
                                      await _pickDate(ctx, fromCtrl);
                                      if (ctx.mounted) setDialogState(() {});
                                    },
                                  ),
                                ),
                                onTap: () async {
                                  await _pickDate(ctx, fromCtrl);
                                  if (ctx.mounted) setDialogState(() {});
                                },
                                readOnly: true,
                              ),
                            ),
                            SizedBox(
                              width: width,
                              child: TextFormField(
                                controller: toCtrl,
                                style: const TextStyle(fontSize: 15),
                                validator: (v) =>
                                    validateBillingDates(fromCtrl.text, v),
                                decoration: InputDecoration(
                                  labelText: 'Действует до',
                                  labelStyle: TextStyle(color: secondaryText),
                                  floatingLabelBehavior:
                                      FloatingLabelBehavior.always,
                                  errorMaxLines: 3,
                                  isDense: true,
                                  hintText: 'ДД.ММ.ГГГГ',
                                  hintStyle: TextStyle(color: hintColor),
                                  helperText: 'Пусто — бессрочно',
                                  helperMaxLines: 2,
                                  helperStyle: TextStyle(color: secondaryText),
                                  suffixIcon: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (toCtrl.text.isNotEmpty)
                                        IconButton(
                                          tooltip: 'Очистить дату окончания',
                                          constraints: iconConstraints,
                                          padding: compactIcons
                                              ? EdgeInsets.zero
                                              : null,
                                          icon: const Icon(
                                            Icons.clear_rounded,
                                            size: 17,
                                          ),
                                          onPressed: () => setDialogState(
                                            () => toCtrl.clear(),
                                          ),
                                        ),
                                      IconButton(
                                        tooltip: 'Выбрать дату окончания',
                                        constraints: iconConstraints,
                                        padding: compactIcons
                                            ? EdgeInsets.zero
                                            : null,
                                        icon: const Icon(
                                          Icons.calendar_today_rounded,
                                          size: 18,
                                        ),
                                        onPressed: () async {
                                          await _pickDate(ctx, toCtrl);
                                          if (ctx.mounted) {
                                            setDialogState(() {});
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                                onTap: () async {
                                  await _pickDate(ctx, toCtrl);
                                  if (ctx.mounted) setDialogState(() {});
                                },
                                readOnly: true,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: noteCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Примечание',
                        prefixIcon: Icon(Icons.note_outlined, size: 19),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: !guard.canSave || guard.hasConflict || saving
                  ? null
                  : () async {
                      if (!ctx.mounted || saving || isNew && !mayCreateBilling) return;
                      setDialogState(() => saving = true);
                      try {
                        await save(ctx, setDialogState, guard);
                      } finally {
                        if (ctx.mounted) setDialogState(() => saving = false);
                      }
                    },
              child: Text(isNew ? 'Создать' : 'Сохранить'),
            ),
          ],
        ),
      )),
    );
  }

  Future<void> _pickDate(BuildContext ctx, TextEditingController ctrl) async {
    final firstDate = DateTime(2000);
    final lastDate = DateTime(2100);
    DateTime initial = DateTime.tryParse(ctrl.text) ?? DateTime.now();
    if (initial.isBefore(firstDate)) initial = firstDate;
    if (initial.isAfter(lastDate)) initial = lastDate;
    final picked = await showDatePicker(
      context: ctx,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (ctx.mounted && picked != null) {
      ctrl.text = picked.toIso8601String().substring(0, 10);
    }
  }

  Future<void> _selectLocation(
    BuildContext ctx,
    int? currentId,
    void Function(int?, String) onSelect,
  ) async {
    try {
      final dio = ref.read(dioProvider);
      final locations = await firstHouseMenuPage(dio);
      if (!ctx.mounted) return;
      if (locations.length >= houseMenuLimit) {
        return showPagedHouseFilter(ctx, selectedId: currentId, onSelect: onSelect);
      }
      final searchCtrl = TextEditingController();
      final search = HouseRowSearch(locations);
      HouseBuildingKind? kind;
      var filtered = locations;
      await showControlledDialog(
        controllers: [searchCtrl],
        context: ctx,
        builder: (dlgCtx) {
          return StatefulBuilder(
            builder: (dlgCtx, setState) => AlertDialog(
              insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              title: const Text('Выбор дома', maxLines: 1, overflow: TextOverflow.ellipsis),
              contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              content: SizedBox(
                width: 400,
                height: 420,
                child: Column(
                  children: [
                    IosSearchBar(
                      controller: searchCtrl,
                      hintText: 'Поиск дома...',
                      onChanged: (q) => setState(() => filtered = search.search(q, kind)),
                    ),
                    HouseKindFilter(
                      kinds: search.kinds,
                      value: kind,
                      padding: const EdgeInsets.only(top: 8),
                      onChanged: (value) => setState(() {
                        kind = value;
                        filtered = search.search(searchCtrl.text, kind);
                      }),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ListView(
                        key: ValueKey((searchCtrl.text.trim(), kind)),
                        children: [
                          if (filtered.isEmpty &&
                              searchCtrl.text.trim().isNotEmpty)
                            const ListTile(title: Text('Дома не найдены')),
                          if (searchCtrl.text.trim().isEmpty && kind == null) ...[
                            ListTile(
                              leading: IosSquircleIcon(
                                icon: Icons.public_rounded,
                                color: AppTheme.accent(dlgCtx),
                                size: 28,
                              ),
                              title: const Text(
                                'Все дома',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              trailing: currentId == null
                                  ? Icon(
                                      Icons.check_rounded,
                                      color: AppTheme.accent(dlgCtx),
                                    )
                                  : null,
                              onTap: () {
                                onSelect(null, 'Все дома');
                                Navigator.pop(dlgCtx);
                              },
                            ),
                            Divider(
                              height: 1,
                              thickness: 0.75,
                              color: AppTheme.glassBorder(dlgCtx),
                            ),
                          ],
                          ...filtered.map(
                            (l) => ListTile(
                              leading: IosSquircleIcon(
                                icon: Icons.apartment_rounded,
                                color: AppTheme.accent(dlgCtx),
                                size: 28,
                              ),
                              subtitle: switch (directoryHouseSubtitle(l, query: searchCtrl.text)) {
                                final String text => Text(text),
                                _ => null,
                              },
                              title: directoryHouseTitle(l, query: searchCtrl.text),
                              trailing: l['id'] == currentId
                                  ? Icon(
                                      Icons.check_rounded,
                                      color: AppTheme.accent(dlgCtx),
                                    )
                                  : null,
                              dense: true,
                              onTap: () {
                                onSelect(
                                  l['id'] as int,
                                  l['name'] ?? 'ID: ${l['id']}',
                                );
                                Navigator.pop(dlgCtx);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dlgCtx),
                  child: const Text('Закрыть'),
                ),
              ],
            ),
          );
        },
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Не удалось загрузить список домов. Повторите попытку.',
          ),
        ),
      );
    }
  }

  Future<void> _toggleActive(Map<String, dynamic> t) async {
    final isActive = t['is_active'] == true;
    try {
      final dio = ref.read(dioProvider);
      await dio.put('/tariffs/${t['id']}', data: {'is_active': !isActive});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text(isActive ? 'Тариф деактивирован' : 'Тариф активирован'),
            backgroundColor:
                isActive ? AppTheme.orange(context) : AppTheme.green(context),
          ),
        );
      }
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorMessageMapper.map(e)),
            backgroundColor: AppTheme.red(context),
          ),
        );
      }
    }
  }

  Future<void> _delete(int id) async {
    final ok = await showIosConfirmDialog(
      context,
      title: 'Удалить тариф?',
      message:
          'Тариф будет удалён безвозвратно. Это не повлияет на уже сделанные начисления.',
      confirmLabel: 'Удалить',
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!ok || !mounted) return;

    try {
      final dio = ref.read(dioProvider);
      await dio.delete('/tariffs/$id');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Тариф удалён')));
      }
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorMessageMapper.map(e)),
            backgroundColor: AppTheme.red(context),
          ),
        );
      }
    }
  }
}

/// Отображает ISO-дату (YYYY-MM-DD) как ДД.ММ.ГГГГ, не меняя хранимое значение.
class _IsoDisplayDateController extends TextEditingController {
  _IsoDisplayDateController({super.text});

  static String formatDisplay(String raw) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw);
    if (m == null) return raw;
    return '${m.group(3)}.${m.group(2)}.${m.group(1)}';
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    return TextSpan(style: style, text: formatDisplay(text));
  }
}
