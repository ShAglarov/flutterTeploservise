import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/base_api_service.dart';
import '../services/billing_creation.dart';
import '../utils/billing_read_scope.dart';
import '../services/list_revalidation.dart';
import '../utils/app_theme.dart';
import '../utils/billing_input.dart';
import '../utils/error_message_mapper.dart';
import '../utils/offline_write.dart';
import '../utils/realtime_list_patcher.dart';
import '../utils/realtime_screen_mixin.dart';
import '../widgets/billing_creation_guard.dart';
import '../widgets/controlled_dialog.dart';
import '../widgets/ios_ui.dart';
import '../widgets/live_billing_form.dart';
import '../widgets/live_conflict_guard.dart';

/// Экран управления льготами — аналог blgot, blgotn из FoxPro.
/// Позволяет просматривать, создавать, редактировать и удалять льготы абонентов.
class BenefitsScreen extends ConsumerStatefulWidget {
  const BenefitsScreen({super.key});

  @override
  ConsumerState<BenefitsScreen> createState() => _BenefitsScreenState();
}

class _BenefitsScreenState extends ConsumerState<BenefitsScreen>
    with RealtimeScreenMixin<BenefitsScreen>, BillingCreationGuard<BenefitsScreen> {
  List<Map<String, dynamic>> _benefits = [];
  final _categories = ValueNotifier<AsyncValue<Map<String, String>>>(const AsyncLoading());
  bool _isLoading = true;
  String? _error;
  String? _filterCategory;

  static const Map<String, IconData> categoryIcons = {
    'veteran': Icons.military_tech_rounded,
    'veteran_war': Icons.star_rounded,
    'disabled_1': Icons.accessible_rounded,
    'disabled_2': Icons.accessible_rounded,
    'disabled_3': Icons.accessible_rounded,
    'disabled_child': Icons.child_care_rounded,
    'large_family': Icons.family_restroom_rounded,
    'chernobyl': Icons.warning_amber_rounded,
    'repressed': Icons.gavel_rounded,
    'hero': Icons.emoji_events_rounded,
    'single_parent': Icons.person_rounded,
    'orphan': Icons.person_outline_rounded,
    'other': Icons.category_rounded,
  };

  late final _scope = ref.read(billingReadScopeProvider);
  bool get _inScope => mounted && ref.read(billingReadScopeProvider) == _scope;

  @override
  void initState() {
    super.initState();
    _loadCategories();
    _load();
    subscribeRealtime(
      const {'benefit', 'account'},
      readsFromServer: true,
      onEvents: (events) {
        if (!_inScope) return;
        final onlyBenefits = events.isNotEmpty &&
            events.every((e) => e.entityType == 'benefit' && !e.isBulkReload);
        if (onlyBenefits) {
          var current = _benefits;
          var ok = true;
          for (final ev in events) {
            final patched = RealtimeListPatcher.applyMaps(
              current,
              ev,
              matchesFilter: _filterCategory == null
                  ? null
                  : (m) => m['category'] == _filterCategory,
            );
            if (patched == null) {
              ok = false;
              break;
            }
            current = patched;
          }
          if (ok && !_isLoading && !_isLoadingMore && _error == null) {
            _listRead?.cancel();
            ++_loadVersion;
            setState(() => _benefits = current);
            return;
          }
        }
        _load(silent: true);
      },
    );
  }

  bool _loadingCategories = false;
  Future<void> _loadCategories() async {
    if (!billingSessionCurrent || _loadingCategories) return;
    _loadingCategories = true;
    _categories.value = const AsyncLoading();
    try {
      final dio = ref.read(dioProvider);
      final resp = await dio.get('/benefits/categories');
      if (!billingSessionCurrent) return;
      if (!identical(dio, ref.read(dioProvider))) {
        throw StateError('Подключение изменилось');
      }
      if (resp.statusCode != 200 || resp.data is! List) {
        throw const FormatException('Некорректный справочник льгот');
      }
      final labels = <String, String>{};
      for (final item in resp.data as List) {
        if (item is! Map || item['code'] is! String || item['label'] is! String) {
          throw const FormatException('Некорректная категория льготы');
        }
        final code = (item['code'] as String).trim();
        final label = (item['label'] as String).trim();
        if (code.isEmpty || label.isEmpty || labels.containsKey(code)) {
          throw const FormatException('Некорректная категория льготы');
        }
        labels[code] = label;
      }
      _categories.value = AsyncData(labels);
    } catch (e, stack) {
      if (billingSessionCurrent) _categories.value = AsyncError(e, stack);
    } finally {
      _loadingCategories = false;
    }
  }

  Widget _categoryStatus(AsyncValue<Map<String, String>> value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(value.isLoading
              ? 'Загрузка категорий льгот…'
              : value.hasError
                  ? 'Не удалось загрузить категории льгот'
                  : 'Категорий льгот пока нет'),
          if (!value.isLoading)
            TextButton(onPressed: _loadCategories, child: const Text('Повторить')),
        ],
      ),
    );
  }

  Widget _categoryFilter() => ValueListenableBuilder(
    valueListenable: _categories,
    builder: (_, value, _) {
      final labels = value.asData?.value;
      if (labels == null || labels.isEmpty) return _categoryStatus(value);
      return Align(
        alignment: Alignment.centerLeft,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(children: [
            _chip(null, 'Все', Icons.grid_view_rounded),
            for (final entry in labels.entries)
              _chip(entry.key, entry.value, categoryIcons[entry.key] ?? Icons.category_rounded),
          ]),
        ),
      );
    },
  );

  static const int _pageSize = 500;
  bool _hasMore = false;
  bool _isLoadingMore = false;
  String? _loadMoreError;
  ListRevalidation? _listRead;
  int _localDelta = 0;

  @override
  void dispose() {
    _categories.dispose();
    _listRead?.cancel();
    super.dispose();
  }

  int _loadVersion = 0;
  Future<void> _load({bool silent = false, bool append = false}) async {
    if (!_inScope) return;
    if (append && (_isLoadingMore || _isLoading || !_hasMore)) return;
    _listRead?.cancel();
    final refresh = _listRead = ListRevalidation();
    final version = ++_loadVersion;
    if (append) {
      setState(() {
        _isLoadingMore = true;
        _loadMoreError = null;
      });
    } else if (!silent) {
      setState(() {
        _isLoading = true;
        _isLoadingMore = false;
        _error = null;
        _loadMoreError = null;
      });
    }
    try {
      final dio = ref.read(dioProvider);
      final params = <String, dynamic>{
        'skip': append ? (_benefits.length - _localDelta).clamp(0, 1 << 30) : 0,
        'limit': _pageSize,
      };
      if (_filterCategory != null) params['category'] = _filterCategory;
      final initial = await dio.get('/benefits/', queryParameters: params,
          options: append ? null : refresh.options());
      refresh.apply(initial, (resp) {
        if (!_inScope || version != _loadVersion) return;
        if (resp.statusCode == 200) {
          final page = (resp.data as List).cast<Map<String, dynamic>>();
          setState(() {
            if (append) {
              final existingIds = _benefits.map((b) => b['id']).toSet();
              final deduped =
                  page.where((b) => !existingIds.contains(b['id'])).toList();
              _benefits = [..._benefits, ...deduped];
              _hasMore = page.length >= _pageSize && deduped.isNotEmpty;
            } else {
              _error = null;
              _benefits = page;
              _localDelta = refresh.localDelta;
              _hasMore = page.length - _localDelta >= _pageSize;
            }
            _loadMoreError = null;
          });
        }
      });
    } catch (e) {
      if (!_inScope || version != _loadVersion) return;
      if (append) {
        setState(() => _loadMoreError = ErrorMessageMapper.map(e));
      } else if (!silent || _benefits.isEmpty) {
        setState(() => _error = ErrorMessageMapper.map(e));
      }
    }
    if (_inScope && version == _loadVersion) {
      setState(() {
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  Color _mintAccentColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? AppTheme.systemMint
          : const Color(0xFF006B66);

  @override
  Widget build(BuildContext context) {
    if (ref.watch(billingReadScopeProvider) != _scope) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Сеанс изменился. Откройте раздел заново.')),
      );
    }
    final creation = watchCreation(ref);
    return Scaffold(
      bottomNavigationBar: creation.notice,
      appBar: AppBar(
        title: const Text(
          'Льготы',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (creation.allowedNow) IosCircleIconButton(
            icon: Icons.add_rounded,
            tooltip: 'Добавить льготу',
            onPressed: () => _edit(null),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Center(
        child: IosAdaptiveBody(
          child: Column(
            children: [
              _categoryFilter(),
              Expanded(child: _buildBody(context)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String? code, String label, IconData icon) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final mint = _mintAccentColor(context);
    final selectedBg = dark ? const Color(0xFF0A7D77) : mint;
    final selected = _filterCategory == code;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        selected: selected,
        showCheckmark: false,
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: selected ? Colors.white : mint),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? Colors.white : cs.onSurface,
              ),
            ),
          ],
        ),
        selectedColor: selectedBg,
        backgroundColor: AppTheme.subtleFill(context),
        side: BorderSide(
          color: selected ? selectedBg : AppTheme.glassBorder(context),
          width: 0.75,
        ),
        onSelected: (_) {
          setState(() => _filterCategory = selected ? null : code);
          _load();
        },
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final secondary = AppTheme.secondaryText(context);
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: SingleChildScrollView(
          child: IosEmptyState(
            icon: Icons.error_outline_rounded,
            iconColor: AppTheme.red(context),
            title: 'Ошибка загрузки',
            subtitle: _error!,
            subtitleColor: secondary,
            action: FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Повторить'),
            ),
          ),
        ),
      );
    }
    if (_benefits.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: IosEmptyState(
            icon: Icons.card_giftcard_rounded,
            iconColor: AppTheme.systemMint,
            title: 'Нет льгот',
            subtitle: 'Добавьте льготу для абонента и укажите размер скидки',
            subtitleColor: secondary,
            action: FilledButton.icon(
              onPressed: () => _edit(null),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Добавить'),
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: _benefits.length + (_hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          if (i >= _benefits.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  Text(
                    'Загружено: ${_benefits.length}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (_loadMoreError != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      _loadMoreError!,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.red(context),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    key: const Key('benefits_load_more_btn'),
                    onPressed: _isLoadingMore ? null : () => _load(append: true),
                    icon: _isLoadingMore
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.expand_more_rounded, size: 18),
                    label:
                        Text(_isLoadingMore ? 'Загрузка…' : 'Загрузить ещё'),
                  ),
                ],
              ),
            );
          }
          return _card(context, _benefits[i]);
        },
      ),
    );
  }

  Widget _card(BuildContext context, Map<String, dynamic> b) {
    final cs = Theme.of(context).colorScheme;
    final red = AppTheme.red(context);
    final cat = b['category'] as String? ?? '';
    final catLabel = b['category_label'] ?? cat;
    final pct = (b['discount_percent'] as num?)?.toDouble() ?? 0;
    final isActive = b['is_active'] == true;
    final icon = categoryIcons[cat] ?? Icons.category_rounded;

    return Opacity(
      opacity: isActive ? 1.0 : 0.65,
      child: IosGlassCard(
        onTap: () => _edit(b),
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        child: Row(
          children: [
            IosSquircleIcon(
              icon: icon,
              color: isActive ? AppTheme.systemMint : Colors.blueGrey,
              size: 38,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    catLabel,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14.5,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${b['fio'] ?? ''} · ЛС: ${b['account_number'] ?? ''}',
                    style: TextStyle(
                        fontSize: 12.5, color: AppTheme.secondaryText(context)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      IosStatusPill(
                        label: '${pct.toString().replaceFirst(RegExp(r'\.0$'), '').replaceFirst('.', ',')}%',
                        color: _mintAccentColor(context),
                      ),
                      Text(
                        'с ${b['effective_from'] ?? '?'}${b['effective_to'] != null ? ' по ${b['effective_to']}' : ''}',
                        style: TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.secondaryText(context)),
                      ),
                      if (!isActive)
                        IosStatusPill(label: 'Неактивна', color: red),
                    ],
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_horiz_rounded,
                  color: cs.onSurface.withAlpha(150)),
              onSelected: (v) {
                if (v == 'edit') _edit(b);
                if (v == 'delete') _delete(b['id'] as int);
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

  Future<void> _edit(Map<String, dynamic>? existing) async {
    final isNew = existing == null;
    if (isNew && !mayCreateBilling) return;
    String? category = existing?['category'] as String?;
    bool validCategory() => _categories.value.asData?.value.containsKey(category) == true;
    final pctCtrl = TextEditingController(
      text: isNew ? '50' : existing['discount_percent']?.toString() ?? '',
    );
    final countCtrl = TextEditingController(
      text: isNew ? '1' : existing['beneficiaries_count']?.toString() ?? '',
    );
    final docNumCtrl = TextEditingController(
      text: existing?['document_number'] ?? '',
    );
    final fromCtrl = TextEditingController(
      text:
          existing?['effective_from'] ??
          DateTime.now().toIso8601String().substring(0, 10),
    );
    final toCtrl = TextEditingController(text: existing?['effective_to'] ?? '');
    final noteCtrl = TextEditingController(text: existing?['note'] ?? '');
    int? accountId = existing?['account_id'] as int?;
    String accountLabel = existing != null
        ? '${existing['fio'] ?? ''} (ЛС: ${existing['account_number'] ?? ''})'
        : 'Выберите ЛС';
    String? normFormula;
    bool calculatingNorms = false;

    final formKey = GlobalKey<FormState>();
    bool saving = false;
    Future<void> save(BuildContext ctx, LiveConflictController guard) async {
      if (!billingSessionCurrent || isNew && (!mayCreateBilling || !validCategory())) return;
      if (!validateBillingForm(formKey)) return;
      if (isNew && accountId == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Выберите лицевой счёт'),
              backgroundColor: AppTheme.red(context),
            ),
          );
        }
        return;
      }

      final body = <String, dynamic>{
        'category': ?category,
        'discount_percent': billingDecimal(pctCtrl.text)!,
        'beneficiaries_count': billingPositiveInt(countCtrl.text)!,
        'document_number': docNumCtrl.text.isEmpty ? null : docNumCtrl.text,
        'effective_from': fromCtrl.text,
        'note': noteCtrl.text.isEmpty ? null : noteCtrl.text,
      };
      if (!isNew || toCtrl.text.isNotEmpty) {
        body['effective_to'] = toCtrl.text.isEmpty ? null : toCtrl.text;
      }
      if (isNew) body['account_id'] = accountId;

      try {
        final dio = ref.read(dioProvider);
        if (isNew) {
          await postBillingCreation(dio, '/benefits/', data: body,
              permitted: () => mayCreateBilling);
        } else {
          await dio.put(
            '/benefits/${existing['id']}',
            data: body,
            options: offlineWriteOptions(ifUnmodifiedSince: guard.baseVersion),
          );
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(isNew ? 'Льгота создана' : 'Обновлено'),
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
              content: Text('$e'),
              backgroundColor: AppTheme.red(context),
            ),
          );
        }
      }
    }

    await showControlledDialog<bool>(
      controllers: [pctCtrl, countCtrl, docNumCtrl, fromCtrl, toCtrl, noteCtrl],
      context: context,
      builder: (ctx) => guardCreationForm(isNew, ValueListenableBuilder(
        valueListenable: _categories,
        builder: (_, catalog, _) => LiveBillingForm(
        entity: 'benefit',
        path: 'benefits',
        record: existing,
        fields: {
          'discount_percent': pctCtrl,
          'beneficiaries_count': countCtrl,
          'document_number': docNumCtrl,
          'effective_from': fromCtrl,
          'effective_to': toCtrl,
          'note': noteCtrl,
        },
        selection: () => {'category': category},
        applySelection: (values) {
          if (values['category'] != null) category = values['category'];
        },
        builder: (ctx, ss, guard) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          title: Text(isNew ? 'Новая льгота' : 'Редактирование льготы'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (guard.hasWarning) LiveConflictBanner(controller: guard),
                    if (isNew) ...[
                      InkWell(
                        borderRadius: BorderRadius.circular(
                          AppTheme.fieldCornerRadius,
                        ),
                        onTap: () => _pickAccount(
                          ctx,
                          (id, label) {
                            if (!ctx.mounted || !mayCreateBilling) return;
                            ss(() {
                              accountId = id;
                              accountLabel = label;
                              normFormula = null;
                            });
                          },
                        ),
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Лицевой счёт *',
                            isDense: true,
                            prefixIcon: Icon(Icons.person_rounded, size: 19),
                            suffixIcon: Icon(
                              Icons.chevron_right_rounded,
                              size: 19,
                            ),
                          ),
                          child: Text(
                            accountLabel,
                            style: const TextStyle(fontSize: 14),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (catalog.asData?.value.isNotEmpty != true) ...[
                      if (!isNew && category != null)
                        Text('Категория: ${existing['category_label'] ?? category}'),
                      _categoryStatus(catalog),
                    ] else
                      DropdownButtonFormField<String>(
                        key: ValueKey(category),
                        initialValue: category,
                        hint: const Text('Выберите категорию'),
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Категория',
                          isDense: true,
                          prefixIcon: Icon(Icons.category_rounded, size: 19),
                        ),
                        items: [
                          if (!isNew && category != null && !validCategory())
                            DropdownMenuItem(
                              value: category,
                              child: Text(existing['category_label']?.toString() ?? category!),
                            ),
                          for (final item in catalog.requireValue.entries)
                            DropdownMenuItem(
                              value: item.key,
                              child: Text(item.value, style: const TextStyle(fontSize: 14)),
                            ),
                        ],
                        onChanged: (v) => ss(() {
                          category = v;
                          normFormula = null;
                        }),
                      ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: (accountId == null || !validCategory() || calculatingNorms || saving)
                            ? null
                            : () async {
                                if (!ctx.mounted || !billingSessionCurrent || calculatingNorms ||
                                    saving || accountId == null || !validCategory() ||
                                    isNew && !mayCreateBilling) {
                                  return;
                                }
                                final selected = (accountId, category);
                                ss(() => calculatingNorms = true);
                                try {
                                  final dio = ref.read(dioProvider);
                                  final resp = await dio.post(
                                    '/benefits/calculate-by-norms',
                                    queryParameters: {
                                      'account_id': accountId,
                                      'category': category,
                                    },
                                  );
                                  if (!ctx.mounted || !billingSessionCurrent ||
                                      selected != (accountId, category)) {
                                    return;
                                  }
                                  final data =
                                      resp.data as Map<String, dynamic>;
                                  final discount = data['discount_percent'];
                                  if (discount != null) {
                                    pctCtrl.text = discount.toString();
                                  }
                                  ss(() {
                                    normFormula = data['formula']?.toString();
                                  });
                                } catch (e) {
                                  if (!ctx.mounted) return;
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(
                                      content: Text('Ошибка расчёта: $e'),
                                      backgroundColor: AppTheme.red(ctx),
                                    ),
                                  );
                                } finally {
                                  if (ctx.mounted) ss(() => calculatingNorms = false);
                                }
                              },
                        icon: calculatingNorms
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.calculate_outlined, size: 18),
                        label: const Text('Рассчитать по соц. нормам'),
                      ),
                    ),
                    if (normFormula != null && normFormula!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      IosGlassCard(
                        tintColor: AppTheme.systemMint,
                        padding: const EdgeInsets.all(10),
                        child: SizedBox(
                          width: double.infinity,
                          child: Text(
                            normFormula!,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextFormField(
                      validator: validateBillingPercent,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      controller: pctCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Процент льготы (%)',
                        errorMaxLines: 3,
                        isDense: true,
                        prefixIcon: Icon(Icons.percent_rounded, size: 19),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      validator: validateBillingCount,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      controller: countCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Кол-во льготников',
                        errorMaxLines: 3,
                        isDense: true,
                        prefixIcon: Icon(Icons.people_rounded, size: 19),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: docNumCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Номер документа',
                        isDense: true,
                        prefixIcon: Icon(Icons.description_outlined, size: 19),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: fromCtrl,
                      readOnly: true,
                      onTap: () async {
                        final d = await showDatePicker(
                          context: ctx,
                          initialDate:
                              DateTime.tryParse(fromCtrl.text) ??
                              DateTime.now(),
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                        );
                        if (ctx.mounted && d != null) {
                          fromCtrl.text = d.toIso8601String().substring(0, 10);
                        }
                      },
                      decoration: const InputDecoration(
                        labelText: 'С',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: toCtrl,
                      validator: (v) => validateBillingDates(fromCtrl.text, v),
                      readOnly: true,
                      onTap: () async {
                        final d = await showDatePicker(
                          context: ctx,
                          initialDate:
                              DateTime.tryParse(toCtrl.text) ?? DateTime.now(),
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                        );
                        if (ctx.mounted && d != null) {
                          ss(
                            () => toCtrl.text = d.toIso8601String().substring(
                              0,
                              10,
                            ),
                          );
                        }
                      },
                      decoration: InputDecoration(
                        labelText: 'По',
                        errorMaxLines: 3,
                        isDense: true,
                        hintText: 'Бессрочно',
                        suffixIcon: toCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 16),
                                onPressed: () => ss(() => toCtrl.clear()),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Примечание',
                        isDense: true,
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
              onPressed:
                  isNew && !validCategory() ||
                      !guard.canSave ||
                      guard.hasConflict ||
                      calculatingNorms ||
                      saving
                  ? null
                  : () async {
                      if (!ctx.mounted || saving || calculatingNorms ||
                          isNew && (!validCategory() || !mayCreateBilling)) {
                        return;
                      }
                      ss(() => saving = true);
                      try {
                        await save(ctx, guard);
                      } finally {
                        if (ctx.mounted) ss(() => saving = false);
                      }
                    },
              child: Text(isNew ? 'Создать' : 'Сохранить'),
            ),
          ],
        ),
      ))),
    );
  }

  Future<void> _pickAccount(
      BuildContext ctx, void Function(int, String) onPick) async {
    if (!ctx.mounted || !mayCreateBilling) return;
    final dio = ref.read(dioProvider);
    final searchCtrl = TextEditingController();
    Timer? debounce;
    var items = <Map<String, dynamic>>[];
    var loading = true;
    var loadingMore = false;
    var hasMore = false;
    String? loadError;
    var reqId = 0;
    const pageLimit = 200;

    await showControlledDialog(
      controllers: [searchCtrl],
      context: ctx,
      builder: (dlg) => guardCreationForm(true, StatefulBuilder(
        builder: (dlg, ss) {
          Future<void> fetch({bool append = false}) async {
            if (!dlg.mounted || !mayCreateBilling) return;
            if (append && (loadingMore || loading || !hasMore)) return;
            final id = ++reqId;
            final query = searchCtrl.text.trim();
            if (dlg.mounted) {
              ss(() {
                if (append) {
                  loadingMore = true;
                } else {
                  loading = true;
                  loadingMore = false;
                }
                loadError = null;
              });
            }
            try {
              final resp = await dio.get(
                '/accounts/',
                queryParameters: {
                  'skip': append ? items.length : 0,
                  'limit': pageLimit,
                  if (query.isNotEmpty) 'search': query,
                },
              );
              if (!dlg.mounted || id != reqId) return;
              final page = (resp.data as List).cast<Map<String, dynamic>>();
              ss(() {
                if (append) {
                  final existing = items.map((e) => e['id']).toSet();
                  final deduped =
                      page.where((e) => !existing.contains(e['id'])).toList();
                  items = [...items, ...deduped];
                  hasMore = page.length >= pageLimit && deduped.isNotEmpty;
                } else {
                  items = page;
                  hasMore = page.length >= pageLimit;
                }
                loading = false;
                loadingMore = false;
                loadError = null;
              });
            } catch (e) {
              if (!dlg.mounted || id != reqId) return;
              ss(() {
                loading = false;
                loadingMore = false;
                loadError = ErrorMessageMapper.map(e);
              });
            }
          }

          if (reqId == 0) {
            Future.microtask(fetch);
          }

          // Поиск уже выполнен источником данных. Совпадение может быть
          // по названию дома или идентификатору, которого нет в ответе.
          final visible = items;

          return AlertDialog(
            title: const Text('Выбор лицевого счёта'),
            content: SizedBox(
              width: 400,
              height: 420,
              child: Column(
                children: [
                  IosSearchBar(
                    controller: searchCtrl,
                    hintText: 'Поиск по ФИО, Л/С, адресу...',
                    onChanged: (_) {
                      debounce?.cancel();
                      // Отменяем предыдущую выдачу уже на время паузы ввода.
                      ss(() {
                        ++reqId;
                        loading = true;
                      });
                      debounce = Timer(const Duration(milliseconds: 300), () {
                        if (dlg.mounted) fetch();
                      });
                    },
                    onSubmitted: () {
                      debounce?.cancel();
                      fetch();
                    },
                    onClear: () {
                      debounce?.cancel();
                      fetch();
                    },
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: loading
                        ? const Center(child: CircularProgressIndicator())
                        : loadError != null
                            ? Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.error_outline_rounded,
                                        color: AppTheme.red(dlg), size: 32),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Не удалось загрузить лицевые счета',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600),
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      loadError!,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(dlg)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 10),
                                    FilledButton.icon(
                                      onPressed: fetch,
                                      icon: const Icon(Icons.refresh_rounded,
                                          size: 16),
                                      label: const Text('Повторить'),
                                    ),
                                  ],
                                ),
                              )
                            : visible.isEmpty
                                ? Center(
                                    child: Text(
                                      'Лицевые счета не найдены',
                                      style: TextStyle(
                                        color: Theme.of(dlg)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                    ),
                                  )
                                : ListView.builder(
                                    itemCount:
                                        visible.length + (hasMore ? 1 : 0),
                                    itemBuilder: (_, i) {
                                      if (i >= visible.length) {
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 8),
                                          child: Center(
                                            child: OutlinedButton(
                                              onPressed: loadingMore
                                                  ? null
                                                  : () => fetch(append: true),
                                              child: Text(loadingMore
                                                  ? 'Загрузка…'
                                                  : 'Загрузить ещё'),
                                            ),
                                          ),
                                        );
                                      }
                                      final a = visible[i];
                                      return ListTile(
                                        dense: true,
                                        title: Text(
                                          '${a['fio'] ?? ''} (ЛС: ${a['account_number'] ?? ''})',
                                          style:
                                              const TextStyle(fontSize: 13.5),
                                        ),
                                        subtitle: Text(
                                          a['address'] ?? '',
                                          style:
                                              const TextStyle(fontSize: 11.5),
                                        ),
                                        onTap: () {
                                          if (loading ||
                                              !identical(visible, items)) {
                                            return;
                                          }
                                          onPick(
                                            a['id'] as int,
                                            '${a['fio'] ?? ''} (ЛС: ${a['account_number'] ?? ''})',
                                          );
                                          Navigator.pop(dlg);
                                        },
                                      );
                                    },
                                  ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dlg),
                child: const Text('Закрыть'),
              ),
            ],
          );
        },
      )),
    );
    debounce?.cancel();
  }

  Future<void> _delete(int id) async {
    final ok = await showIosConfirmDialog(
      context,
      title: 'Удалить льготу?',
      message: 'Запись о льготе будет удалена безвозвратно.',
      confirmLabel: 'Удалить',
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!ok || !mounted) return;
    try {
      final dio = ref.read(dioProvider);
      await dio.delete('/benefits/$id');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Удалено')));
      }
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('$e'),
          backgroundColor: AppTheme.red(context),
        ));
      }
    }
  }
}
