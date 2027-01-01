import '../utils/offline_write.dart' show mapDeletionConflict;
import '../management_registry/map_registry.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import '../models/location_models.dart';
import '../models/permission_key.dart';
import '../services/permission_service.dart';
import '../services/base_api_service.dart';
import '../services/location_service.dart';
import '../services/house_write_access.dart';
import '../widgets/house_action_access.dart';
import '../widgets/house_balance_notice.dart';
import '../services/realtime_event_bus.dart';
import '../services/tenant_service.dart';
import '../utils/gis_dictionaries.dart';
import '../widgets/bulk_fields_sheet.dart';
import '../utils/app_theme.dart';
import '../utils/realtime_list_patcher.dart';
import '../utils/realtime_screen_mixin.dart';
import '../widgets/house_form_dialog.dart';
import '../providers/house_directory_providers.dart';
import '../widgets/address_directory_controls.dart';
import '../widgets/address_directory_row.dart';
import '../widgets/merged_map_house.dart';
import '../widgets/ios_ui.dart';
import 'off_balance_screen.dart';
import 'package:latlong2/latlong.dart';
import '../utils/directory_search.dart';

// Only count text matches if there is another page. Unfiltered totals
// and per-kind totals already arrive together for the type selector.
final _searchCount = FutureProvider.autoDispose.family<int?, (String, HouseBuildingKind?)>((
  ref,
  filter,
) async {
  watchHouseDirectoryChanges(ref);
  try {
    return await ref
        .watch(locationServiceProvider)
        .countSavedLocations(query: filter.$1, houseKind: filter.$2);
  } catch (_) {
    return null;
  }
});

class AddressBookScreen extends ConsumerStatefulWidget {
  const AddressBookScreen({super.key});

  @override
  ConsumerState<AddressBookScreen> createState() => _AddressBookScreenState();
}

class _AddressBookScreenState extends ConsumerState<AddressBookScreen>
    with RealtimeScreenMixin<AddressBookScreen> {
  late final _entryScope = ref.read(houseSessionProvider);
  bool get _sameSession => mounted && _entryScope == ref.read(houseSessionProvider);
  HouseActions get _actions => _sameSession ? ref.read(houseActionsProvider) : noHouseActions;
  bool get _canDelete => _actions.delete;

  List<SavedLocationResponse> _locations = [];
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';
  HouseBuildingKind? _houseKind;
  HouseDirectorySort? _sort;
  final _focus = FocusNode(debugLabel: 'Поиск в базе адресов');
  bool get _hasFilters => _houseKind != null || _searchQuery.isNotEmpty;
  Timer? _debounce;
  int _loadRequest = 0;
  bool _windowLoading = false;
  final int _limit = 100;
  bool _hasMore = true;
  bool _isLoadingMore = false;

  // Множественный выбор для пакетного удаления.
  bool _selectionMode = false;
  bool _showSources = false;
  bool _deletingSelected = false;
  final Set<int> _selectedIds = {};

  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();

  bool _matchesLocationSearch(SavedLocationResponse loc, AddressSearchQuery search) {
    if (_houseKind != null && resolveHouseBuildingKind(loc) != _houseKind) return false;
    if (loc.isOffBalanceFor(isRsoOnly: ref.read(currentOrganizationFunctionProvider).isRsoOnly)) {
      return false;
    }
    return search.isEmpty || search.houseScore(loc) > 0;
  }

  bool _tryPatchLocationsInPlace(List<RealtimeDomainEvent> events) {
    if (_windowLoading || _sort != null || events.isEmpty ||
        events.any((e) => e.isBulkReload || e.entityType != 'saved_location')) {
      return false;
    }
    final search = AddressSearchQuery(_searchQuery);
    var current = _locations;
    final loadedIds = current.map((item) => item.id).toSet();
    for (final ev in events) {
      if (!RealtimeListPatcher.canPatchWindow(ev, loadedIds)) return false;
      if (ev.action == RealtimeAction.update) {
        if (_houseKind != null && ev.entityData?.containsKey('gis_house_kind') != true) return false;
        final before = current.where((item) => item.id.toString() == ev.entityId).firstOrNull;
        if (before == null || ev.entityData?['name'] != before.name) return false;
      }
      final patched = RealtimeListPatcher.apply<SavedLocationResponse>(
        current,
        ev,
        idOf: (l) => l.id,
        fromJson: SavedLocationResponse.fromJson,
        matchesFilter: (loc) => _matchesLocationSearch(loc, search),
      );
      if (patched == null) return false;
      current = patched;
    }
    if (_hasMore && current.length != _locations.length) return false;
    setState(() {
      _locations = current;
      RealtimeListPatcher.pruneSelection<int, SavedLocationResponse>(
        _selectedIds,
        _locations,
        (l) => l.id,
      );
      if (_selectedIds.isEmpty) _selectionMode = false;
    });
    return true;
  }

  @override
  void initState() {
    super.initState();
    _loadLocations();
    _scrollController.addListener(_onScroll);
    subscribeRealtime(
      const {'saved_location', 'boiler_house', 'management_company', 'account'},
      readsFromServer: true,
      onEvents: (events) {
        if (_debounce?.isActive == true) return;
        if (_tryPatchLocationsInPlace(events)) return;
        _loadLocations(silent: true, preserveWindow: true);
      },
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scrollController.dispose();
    _searchController.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 200 &&
        !_isLoadingMore &&
        _error == null &&
        _hasMore) {
      _loadMore();
    }
  }

  Future<void> _loadLocations({
    bool append = false,
    bool silent = false,
    bool preserveWindow = false,
  }) async {
    final savedOffset = (silent && _scrollController.hasClients)
        ? _scrollController.offset
        : null;
    final fetchLimit = (preserveWindow && !append)
        ? (_locations.length > _limit ? _locations.length : _limit)
        : _limit;
    final request = ++_loadRequest;
    _windowLoading = true;
    final fetchSkip = append ? _locations.length : 0;

    if (!append) {
      if (!silent) {
        setState(() {
          _isLoading = true;
          _error = null;
          _hasMore = true;
        });
      }
    }

    try {
      final locationService = ref.read(locationServiceProvider);
      final results = <SavedLocationResponse>[];
      // A realtime refresh must preserve the open window even when the
      // operator has scrolled past the API limit of 1,000 full cards.
      while (results.length < fetchLimit) {
        final size = (fetchLimit - results.length).clamp(1, 1000);
        final page = await locationService.searchHouses(
          skip: fetchSkip + results.length,
          limit: size,
          q: _searchQuery.isNotEmpty ? _searchQuery : null,
          houseKind: _houseKind,
          sort: _sort,
        );
        if (!mounted || request != _loadRequest ||
            !identical(locationService, ref.read(locationServiceProvider))) {
          return;
        }
        results.addAll(page);
        if (page.length < size) break;
      }

      if (!mounted || request != _loadRequest) return;
      setState(() {
        _error = null;
        if (append) {
          _locations.addAll(results);
          _hasMore = results.length >= _limit;
        } else {
          _locations = results;
          _hasMore = results.length >= fetchLimit;
        }
        RealtimeListPatcher.pruneSelection<int, SavedLocationResponse>(
          _selectedIds,
          _locations,
          (l) => l.id,
        );
        if (_selectedIds.isEmpty) _selectionMode = false;
        _isLoading = false;
        _isLoadingMore = false;
      });
      if (savedOffset != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && request == _loadRequest && _scrollController.hasClients) {
            final maxExt = _scrollController.position.maxScrollExtent;
            _scrollController.jumpTo(savedOffset.clamp(0.0, maxExt));
          }
        });
      }
    } catch (e) {
      if (!mounted || request != _loadRequest) return;
      setState(() {
        if (!silent || _locations.isEmpty) _error = _dioMessage(e);
        _isLoading = false;
        _isLoadingMore = false;
      });
    } finally {
      if (request == _loadRequest) _windowLoading = false;
    }
  }

  Future<void> _loadMore() async {
    if (_windowLoading) return;
    setState(() => _isLoadingMore = true);
    await _loadLocations(append: true);
  }

  void _sortBy(HouseDirectorySort? value) {
    if (value == _sort) return;
    _sort = value;
    _filter(_searchQuery, _houseKind, force: true);
  }

  void _resetFilters() {
    _searchController.clear();
    _focus.unfocus();
    _sort = null;
    _filter('', null, force: true);
  }

  void _focusSearch() {
    _focus.requestFocus();
    _searchController.selection = TextSelection(baseOffset: 0, extentOffset: _searchController.text.length);
  }

  void _filter(String query, HouseBuildingKind? kind, {bool debounce = false, bool force = false}) {
    final trimmed = query.trim();
    if (!force && _searchQuery == trimmed && _houseKind == kind) return;
    _debounce?.cancel();
    // Hide the previous window immediately, including its bulk actions.
    ++_loadRequest;
    _windowLoading = true;
    setState(() {
      _searchQuery = trimmed;
      _houseKind = kind;
      _locations = [];
      _selectionMode = false;
      _showSources = false;
      _selectedIds.clear();
      _isLoading = true;
      _isLoadingMore = false;
    });
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    if (debounce && trimmed.isNotEmpty) {
      _debounce = Timer(const Duration(milliseconds: 300), _loadLocations);
    } else {
      _loadLocations();
    }
  }

  static const _scope = (boilerHouseId: null, assignedOnly: false, unassignedOnly: false);

  void _invalidateCounts() {
    ref.invalidate(houseKindCountsProvider(_scope));
    if (_searchQuery.isNotEmpty) ref.invalidate(_searchCount((_searchQuery, _houseKind)));
  }

  Future<void> _refreshDirectory({bool silent = false, bool preserveWindow = false}) async {
    if (!mounted) return;
    _invalidateCounts();
    await _loadLocations(silent: silent, preserveWindow: preserveWindow);
  }

  // ── Удаление ──

  Future<void> _deleteSingle(SavedLocationResponse loc) async {
    if (!_canDelete) return;
    final confirmed = await _showSimpleConfirm(
      'Удалить «${loc.name}»?',
      'Адрес будет удалён из справочника.',
    );
    if (!mounted || confirmed != true || !_canDelete) return;
    try {
      final deleted = await deleteConfirmedHouse(
        context, ref.read(locationServiceProvider), loc,
        canDelete: () => _canDelete,
      );
      if (!mounted || !deleted || !_sameSession) return;
      _refreshDirectory();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${loc.name} удалён'),
        backgroundColor: AppTheme.green(context),
      ));
    } catch (e) {
      if (_canDelete && mapDeletionConflict(e)) {
        await _refreshDirectory(silent: true, preserveWindow: true);
      }
      if (_sameSession) _showError(e);
    }
  }

  String _buildBlockerText(SavedLocationResponse loc) {
    final parts = <String>[];
    final acc = loc.accountsCount ?? 0;
    final tar = loc.tariffsCount ?? 0;
    if (acc > 0) parts.add('лицевых счетов: $acc');
    if (tar > 0) parts.add('тарифов: $tar');
    if (parts.isEmpty) return 'С домом связаны данные.';
    return 'С домом связаны: ${parts.join(", ")}.';
  }

  // ── Пакетное удаление ──

  /// Удалить все адреса, не привязанные ни к одной котельной.
  ///
  /// Сначала считаем (dry_run) и показываем оператору, сколько адресов
  /// уйдёт и сколько останется из-за данных: без этого числа кнопка
  /// «удалить всё» — лотерея.
  Future<void> _deleteUnlinked() async {
    bool allowed() => _canDelete && !_hasFilters &&
        !ref.read(currentOrganizationFunctionProvider).hasRso;
    if (!allowed()) return;
    final svc = ref.read(locationServiceProvider);

    Map<String, dynamic> preview;
    try {
      preview = await svc.deleteUnlinkedLocations(dryRun: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Не удалось посчитать. ${houseActionError(e)}'),
        backgroundColor: AppTheme.red(context),
      ));
      return;
    }

    final total = (preview['unlinked_total'] as num?)?.toInt() ?? 0;
    final willDelete = (preview['will_delete'] as num?)?.toInt() ?? 0;
    final withData = (preview['with_data'] as num?)?.toInt() ?? 0;

    if (!mounted || !allowed()) return;
    if (total == 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Все адреса привязаны к котельным — удалять нечего'),
      ));
      return;
    }

    final lines = <String>[
      'Не привязано к котельным: $total',
      'Будет удалено: $willDelete',
      if (withData > 0)
        '\nОстанется $withData — на них есть лицевые счета, тарифы, '
            'инциденты или документы.',
      '\nДействие безвозвратно.',
    ];
    final confirmed = await showIosConfirmDialog(
      context,
      title: 'Удалить адреса без котельной?',
      message: lines.join('\n'),
      confirmLabel: 'Удалить $willDelete',
      isDestructive: true,
      icon: Icons.cleaning_services_rounded,
    );
    if (!confirmed || !mounted || !allowed()) return;

    setState(() => _isLoading = true);
    try {
      final result = await svc.deleteUnlinkedLocations();
      final deleted = (result['deleted'] as num?)?.toInt() ?? 0;
      final skipped = (result['skipped_with_data'] as num?)?.toInt() ?? 0;
      if (!mounted || !_sameSession) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          'Удалено адресов: $deleted'
          '${skipped > 0 ? ', оставлено с данными: $skipped' : ''}',
        ),
        backgroundColor: AppTheme.green(context),
      ));
      await _refreshDirectory();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Удаление не прошло. ${houseActionError(e)}'),
        backgroundColor: AppTheme.red(context),
      ));
    }
  }

  Future<bool> _deleteReview(
    String title,
    List<String> lines, {
    String? action,
    String cancel = 'Отмена',
    bool destructive = true,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            scrollable: true,
            insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            title: Text(title),
            content: Text(lines.join('\n')),
            actions: [
              if (action != null)
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(cancel)),
              FilledButton(
                style: action == null || !destructive
                    ? null
                    : FilledButton.styleFrom(backgroundColor: AppTheme.red(ctx)),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(action ?? 'Закрыть'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _bulkDelete() async {
    if (!_canDelete || _selectedIds.isEmpty || _deletingSelected) return;
    // Подтверждение относится к конкретным адресам, даже при обновлении списка.
    final selected = {
      for (final house in _locations)
        if (_selectedIds.contains(house.id)) house.id: house,
    };
    if (selected.length != _selectedIds.length) {
      _showError('Список изменился. Выберите адреса заново.');
      return;
    }
    final linked = <String>[];
    final other = <String>[];
    for (final house in selected.values) {
      final label = '${house.name} (№ ${house.id})';
      if (house.canDelete == false ||
          (house.accountsCount ?? 0) > 0 ||
          (house.tariffsCount ?? 0) > 0) {
        linked.add('$label — ${_buildBlockerText(house)}');
      } else {
        other.add(label);
      }
    }
    final confirmed = await _deleteReview('Проверьте адреса (${selected.length})', [
      'Сервер сразу удалит дома без связанных данных. Для остальных потребуется отдельное подтверждение. Отмена второго шага не вернёт удалённые дома.',
      if (other.isNotEmpty) ...['\nВ списке связи не указаны (${other.length})', ...other],
      if (linked.isNotEmpty) ...['\nИзвестны связи (${linked.length})', ...linked],
    ], action: 'Удалить без связей');
    if (!confirmed || !mounted || !_canDelete || _deletingSelected) return;
    if (_selectedIds.length != selected.length ||
        !_selectedIds.containsAll(selected.keys) ||
        _locations.any((h) => selected.containsKey(h.id) && selected[h.id]!.name != h.name)) {
      _showError('Список изменился. Проверьте адреса ещё раз.');
      return;
    }

    final errors = <String>[];
    final skipped = <int, String>{};
    var deleted = 0;
    var firstConfirmed = false;
    String? failure;
    var pending = <int>[];
    final uncertain = <int>[];
    final svc = ref.read(locationServiceProvider);
    Future<void> run(List<int> ids, {bool force = false}) async {
      pending = ids;
      final result = await svc.bulkDeleteLocations(ids, force: force);
      final count = result['deleted'] as int;
      final remaining = ids.toSet();
      for (final key in ['errors', 'skipped']) {
        for (final row in result[key] as List? ?? const []) {
          final id = row['id'] as int;
          // Не предлагаем повторное удаление для постороннего адреса.
          if (!remaining.remove(id)) {
            throw const FormatException('Проверьте список адресов после обновления.');
          }
          final name = row['name'] ?? selected[id]!.name;
          if (key == 'errors' || !hasLinkedHouseRecords(row['reason'])) {
            errors.add('№ $id · $name — ${houseActionError(row['error'] ?? 'связанные данные не подтверждены')}');
          } else {
            skipped[id] = '№ $id · $name — ${row['reason']}';
          }
        }
      }
      if (count < 0 || count > remaining.length) {
        throw const FormatException('Сервер вернул противоречивый итог.');
      }
      if (count < remaining.length) uncertain.addAll(remaining);
      deleted += count;
      pending = [];
    }

    setState(() => _deletingSelected = true);
    try {
      await run(selected.keys.toList());
      firstConfirmed = true;
      if (!mounted || !_canDelete) return;
      if (skipped.isNotEmpty) {
        final force = await _deleteReview(
          'Дома со связанными данными',
          [
            'Уже удалено $deleted из ${selected.length}. Это действие нельзя отменить.',
            '\nУдалить ещё ${skipped.length} вместе со связанными данными? Лицевые счета, начисления и оплаты будут утрачены безвозвратно.',
            ...skipped.values,
            if (errors.isNotEmpty) ...['\nОшибки первого шага', ...errors],
          ],
          cancel: 'Оставить',
          action: 'Удалить ${skipped.length}',
        );
        if (!mounted || !_canDelete) return;
        if (force) {
          final retry = skipped.keys.toList();
          skipped.clear();
          await run(retry, force: true);
        }
      }
    } catch (e) {
      if (e is DioException && e.response?.statusCode == 403 && !firstConfirmed) {
        if (_sameSession) _showError(e);
        return;
      }
      failure = e is FormatException ? e.message : _dioMessage(e);
    } finally {
      if (mounted) {
        setState(() {
          _deletingSelected = false;
          if (firstConfirmed) _selectedIds.removeAll(selected.keys);
          _selectionMode = _selectedIds.isNotEmpty;
        });
        if (firstConfirmed && _sameSession) _refreshDirectory();
      }
    }

    if (!mounted || !_sameSession) return;
    if (!firstConfirmed) {
      // После разрыва связи сервер мог успеть завершить операцию. Не
      // повторяем запись и не снимаем выбор до сверки с актуальным списком.
      final refresh = await _deleteReview(
        'Результат удаления неизвестен',
        [
          'Нет подтверждения по адресам (${selected.length}). '
              'Перед повторным удалением обновите список и сверьте выбор.',
          ?failure,
          for (final house in selected.values) '${house.name} (№ ${house.id})',
        ],
        action: 'Обновить список',
        cancel: 'Закрыть',
        destructive: false,
      );
      if (refresh && mounted) await _refreshDirectory(preserveWindow: true);
      return;
    }
    final unknown = selected.length - deleted - skipped.length - errors.length;
    final total = 'Удалено $deleted из ${selected.length}';
    if (failure != null || deleted != selected.length) {
      await _deleteReview('Итог удаления', [
        unknown > 0 ? '$total по подтверждённым ответам.' : total,
        ?failure,
        if (unknown > 0) 'Нет подтверждения по адресам ($unknown). Проверьте обновлённый список.',
        if (uncertain.isNotEmpty) ...[
          'Для этих домов сервер сообщил только общее число удалённых адресов.',
          for (final id in uncertain) '${selected[id]!.name} (№ $id)',
        ],
        for (final id in pending) '${selected[id]!.name} (№ $id)',
        if (skipped.isNotEmpty) ...['\nПропущено ${skipped.length}', ...skipped.values],
        if (errors.isNotEmpty) ...['\nОшибки (${errors.length})', ...errors],
      ]);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(total), backgroundColor: AppTheme.green(context)));
    }
  }

  // ── Создание / Редактирование ──

  Future<void> _openOffBalance() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const OffBalanceScreen()),
    );
    if (mounted) await _refreshDirectory(silent: true, preserveWindow: true);
  }

  Future<void> _openAddDialog() async {
    if (!_actions.create) return;
    final result = await showDialog<SavedLocationResponse>(
      context: context,
      builder: (_) => HouseFormDialog(
        position: const LatLng(42.9831, 47.5075), // Махачкала по умолчанию
        boilerHouseId: 0, // HouseFormDialog required int; 0 = без котельной
        initialLocation: null,
      ),
    );
    if (!mounted || !_sameSession || result == null) return;
    final isRsoOnly = ref.read(currentOrganizationFunctionProvider).isRsoOnly;
    if (result.isOffBalanceFor(isRsoOnly: isRsoOnly)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Дом «${result.name}» сохранён в разделе «Снятые с баланса».'),
        action: SnackBarAction(label: 'Открыть', onPressed: _openOffBalance),
      ));
    }
    await _refreshDirectory();
  }

  Future<void> _openEditDialog(SavedLocationResponse loc, {bool pickKind = false}) async {
    if (!_actions.edit) return;
    final result = await showDialog<SavedLocationResponse>(
      context: context,
      builder: (_) => HouseFormDialog(
        position: LatLng(loc.latitude, loc.longitude),
        boilerHouseId: loc.boilerHouseId ?? 0,
        initialLocation: loc,
        pickHouseKindOnOpen: pickKind,
      ),
    );
    if (result != null && _sameSession) _refreshDirectory();
  }

  // ── Helpers ──

  Future<bool?> _showSimpleConfirm(String title, String content) {
    return showIosConfirmDialog(
      context,
      title: title,
      message: content,
      confirmLabel: 'Удалить',
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );
  }

  String _dioMessage(Object e) => houseActionError(e);

  void _showError(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('❌ ${_dioMessage(e)}'),
      backgroundColor: AppTheme.red(context),
    ));
  }

  // ── UI ──

  /// Массовая простановка полей домам.
  ///
  /// Только ОБЩИЕ для группы поля: название, координаты, ФИАС и
  /// кадастровый номер у каждого дома свои — пачкой их писать нельзя.
  Future<void> _bulkFill() async {
    if (!_actions.manage || _selectedIds.isEmpty) return;
    final ids = _selectedIds.toList();
    const yesNo = ['Да', 'Нет'];
    final fields = <BulkField>[
      BulkField('gis_house_kind', 'Тип дома', options: [
        for (final kind in HouseBuildingKind.values)
          if (kind.gisCode != null) kind.label,
      ]),
      BulkField('gis_state', 'Состояние', options: gisStates,
          help: 'Лист «Характеристики МКД», обязательно для УО'),
      BulkField('gis_lifecycle_stage', 'Стадия жизненного цикла',
          options: gisLifecycleStages),
      BulkField('gis_timezone', 'Часовая зона',
          options: [for (final z in gisTimezones) z.id],
          help: 'В файл уходит город этой зоны — так требует портал'),
      const BulkField('gis_oktmo', 'ОКТМО', hint: '82701000',
          help: 'Код нижнего уровня: 8 или 11 цифр'),
      const BulkField('gis_cultural_heritage',
          'Объект культурного наследия', options: yesNo),
      const BulkField('gis_federal_property',
          'Собственность субъекта РФ', options: yesNo),
      const BulkField('gis_municipal_property',
          'Муниципальная собственность', options: yesNo),
      BulkField('gis_hostel_type', 'Тип общежития',
          options: gisHostelTypes,
          help: 'Заполняется, только если дом — общежитие'),
      const BulkField('floors', 'Этажей', hint: '5', number: true),
      const BulkField('underground_floors', 'Подземных этажей', hint: '0',
          number: true),
      const BulkField('year_built', 'Год постройки', hint: '1973',
          number: true, help: 'Портал принимает 1600–2215'),
      const BulkField('housing_type', 'Тип жилья',
          options: ['privatized', 'municipal', 'departmental']),
      const BulkField('stove_type', 'Тип плит',
          options: ['gas', 'electric', 'mixed']),
      const BulkField('provides_heating', 'Поставляется отопление',
          options: yesNo),
      const BulkField('provides_hot_water', 'Поставляется ГВС',
          options: yesNo),
    ];

    final applied = await showBulkFieldsSheet(
      context: context,
      title: 'Заполнить поля у домов',
      count: ids.length,
      fields: fields,
      onSubmit: (payload, {required overwrite, required dryRun}) async {
        bool canApply() => _actions.manage && ids.length == _selectedIds.length && _selectedIds.containsAll(ids);
        if (!canApply()) {
          throw 'Условия изменились. Проверьте права, подключение и выбор домов.';
        }
        final kindLabel = payload['gis_house_kind'];
        if (kindLabel != null) {
          payload = {...payload, 'gis_house_kind': HouseBuildingKind.values
              .firstWhere((kind) => kind.label == kindLabel).gisCode};
        }
        try {
          final response = await sendHouseWrite(
            ref.read(dioProvider), 'POST', '/locations/bulk-update',
            permitted: (_) => canApply(),
            data: {
              'location_ids': ids,
              'fields': payload,
              'overwrite': overwrite,
              'dry_run': dryRun,
            },
            options: Options(receiveTimeout: const Duration(minutes: 5)),
          );
          return (response.data as Map).cast<String, dynamic>();
        } catch (error) {
          throw houseActionError(error);
        }
      },
    );

    if (mounted && _sameSession && applied) {
      setState(() {
        _selectionMode = false;
        _selectedIds.clear();
      });
      await _refreshDirectory();
    }
  }

  int? _total() {
    if (_isLoading || (_error != null && _locations.isEmpty)) return null;
    if (!_hasMore) return _locations.length;
    if (_searchQuery.isNotEmpty) {
      return ref.watch(_searchCount((_searchQuery, _houseKind))).value;
    }
    final byKind = ref.watch(houseKindCountsProvider(_scope)).value;
    if (byKind == null || byKind.isEmpty) return null;
    return _houseKind == null ? byKind.values.fold<int>(0, (a, b) => a + b) : byKind[_houseKind];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final map = ref.watch(registryMapProvider);
    // Keep selection, edits, deletes and the server cursor on actual source
    // IDs. Never send a derived card or a hidden companion to a bulk action.
    final registry = _selectionMode || _showSources ? map?.sources : map;
    final rows = registry?.directoryRows(_locations) ?? _locations;
    final total = _total();
    final partial = _hasMore && (total == null || total < _locations.length || registry?.mergedHouses.isNotEmpty == true);
    final actions = _entryScope == ref.watch(houseSessionProvider)
        ? ref.watch(houseActionsProvider) : noHouseActions;
    ref.listen(houseActionsProvider, (_, next) {
      if (!next.manage && !next.delete && _selectionMode) {
        setState(() {
          _selectedIds.clear();
          _selectionMode = false;
        });
      }
    });
    final hasRso = ref.watch(currentOrganizationFunctionProvider).hasRso;
    ref.listen(currentOrganizationFunctionProvider, (_, _) => _loadLocations(silent: true));
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        leading: _selectionMode && !_deletingSelected
            ? Center(
                child: IosCircleIconButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Отмена',
                  onPressed: () {
                    setState(() {
                      _selectionMode = false;
                      _selectedIds.clear();
                    });
                  },
                ),
              )
            : null,
        title: Text(
          _deletingSelected
              ? 'Удаление…'
              : _selectionMode
              ? 'Выбрано: ${_selectedIds.length}'
              : 'База адресов',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (!_deletingSelected && _selectionMode && _selectedIds.isNotEmpty) ...[
            // Массовая правка сведений ГИС: состояние, стадия, часовая
            // зона и признаки собственности у домов одной организации
            // совпадают, а заполнялись по карточке на дом.
            if (actions.manage) IosCircleIconButton(
              icon: Icons.edit_note_rounded,
              tooltip: 'Заполнить поля',
              onPressed: _bulkFill,
            ),
            const SizedBox(width: 6),
            if (actions.delete) IosCircleIconButton(
              icon: Icons.delete_outline_rounded,
              iconColor: AppTheme.red(context),
              tooltip: 'Удалить выбранные',
              onPressed: _bulkDelete,
            ),
            const SizedBox(width: 12),
          ],
          if (!_deletingSelected && !_selectionMode) ...[
            if (hasRso)
              IosCircleIconButton(
                icon: Icons.domain_disabled_outlined,
                tooltip: 'Снятые с баланса',
                onPressed: _openOffBalance,
              )
            else if (actions.delete && !_hasFilters)
              IosCircleIconButton(
                icon: Icons.cleaning_services_outlined,
                tooltip: 'Удалить все адреса без котельной',
                onPressed: _deleteUnlinked,
              ),
            const SizedBox(width: 6),
            if (actions.create) IosCircleIconButton(
              icon: Icons.add_rounded,
              tooltip: 'Добавить адрес',
              onPressed: _openAddDialog,
            ),
            const SizedBox(width: 12),
          ],
        ],
      ),
      body: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyF, control: true): _focusSearch,
          const SingleActivator(LogicalKeyboardKey.keyF, meta: true): _focusSearch,
        },
        child: Focus(
          autofocus: true,
          skipTraversal: true,
          child: AbsorbPointer(
            absorbing: _deletingSelected,
            child: IosAdaptiveBody(
              useAmbientBackdrop: false,
              maxWidth: 1400,
              child: SafeArea(
                top: false,
                child: LayoutBuilder(
                  builder: (context, constraints) => _directory(
                    constraints,
                    theme,
                    actions,
                    registry: registry,
                    rows: rows,
                    count: _hasMore && !partial ? total : rows.isEmpty ? null : rows.length,
                    partial: partial,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _directory(
    BoxConstraints constraints,
    ThemeData theme,
    HouseActions actions, {
    required RegistryMapSnapshot? registry,
    required List<SavedLocationResponse> rows,
    required int? count,
    required bool partial,
  }) {
    final width = constraints.maxWidth;
    final inset = width < 600 ? 12.0 : 20.0;
    final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 3.0);
    final columns = AddressColumns(width - inset * 2, scale);
    final compact = constraints.maxHeight < 350;
    final dark = theme.brightness == Brightness.dark;
    final readableTheme = theme.copyWith(
      colorScheme: theme.colorScheme.copyWith(
        onSurfaceVariant: dark ? const Color(0xFFC7C7CC) : const Color(0xFF48484F),
      ),
    );
    final isCompactList =
        !_isLoading && rows.isNotEmpty && !_hasMore && rows.length <= 20;
    return Theme(
      data: readableTheme,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          inset,
          compact ? 2 : 8,
          inset,
          columns.table ? 16 : (compact ? 4 : 12),
        ),
        child: Column(
          children: [
            AddressDirectoryControls(
              controller: _searchController,
              focus: _focus,
              kind: _houseKind,
              sort: _sort,
              count: count,
              partial: partial,
              wide: columns.table,
              compact: compact,
              onSearch: (q) => _filter(q, _houseKind, debounce: true),
              onSubmit: () {
                if (_debounce?.isActive == true) {
                  _debounce?.cancel();
                  _loadLocations();
                }
                _focus.unfocus();
              },
              onKind: (kind) => _filter(_searchQuery, kind),
              onSort: _sortBy,
              onReset: _resetFilters,
            ),
            if (_showSources && !_selectionMode)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.arrow_back_rounded),
                  label: const Text('От исходных записей к объединённым домам'),
                  onPressed: () => setState(() => _showSources = false),
                ),
              ),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: double.infinity,
                  child: Material(
                    color: readableTheme.colorScheme.surface,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        width: .5,
                        color: readableTheme.colorScheme.outlineVariant,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: isCompactList ? MainAxisSize.min : MainAxisSize.max,
                      children: [
                        if (columns.table && !compact)
                          AddressDirectoryHeader(
                            columns: columns,
                            sort: _sort,
                            onSort: _sortBy,
                          ),
                        Flexible(
                          fit: isCompactList ? FlexFit.loose : FlexFit.tight,
                          child: _buildBody(
                            columns,
                            actions,
                            registry: registry,
                            rows: rows,
                            shrinkWrap: isCompactList,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    AddressColumns columns,
    HouseActions actions, {
    required RegistryMapSnapshot? registry,
    required List<SavedLocationResponse> rows,
    required bool shrinkWrap,
  }) {
    if (_isLoading) {
      return const Align(alignment: Alignment.topCenter, child: LinearProgressIndicator(minHeight: 2));
    }
    if (_locations.isEmpty) {
      return Center(child: SingleChildScrollView(child: _emptyState()));
    }
    return RefreshIndicator(
      onRefresh: _refreshDirectory,
      child: ListView.builder(
        controller: _scrollController,
        shrinkWrap: shrinkWrap,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: rows.length + (_hasMore ? 1 : 0),
        padding: EdgeInsets.only(bottom: shrinkWrap ? 0 : 12),
        itemBuilder: (context, index) {
          if (index >= rows.length) {
            if (_error != null) {
              return Center(
                child: TextButton.icon(
                  onPressed: _isLoadingMore ? null : _loadMore,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Повторить загрузку домов'),
                ),
              );
            }
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            );
          }
          final loc = rows[index];
          final pair = registry?.mergeFor(loc);
          void showSources() => setState(() => _showSources = true);
          Widget row(BuildContext context, SavedLocationResponse primary) {
            final valid = primary.boilerHouseId == loc.boilerHouseId;
            final merge = valid ? pair : null;
            final shown = merge?.display(primary) ?? loc;
            final snapshot = valid ? registry : registry?.sources;
            return AddressDirectoryRow(
              registry: snapshot,
              house: shown,
              columns: columns,
              query: _searchQuery,
              selected: _selectedIds.contains(loc.id),
              selecting: _selectionMode,
              onSelect: merge != null ? showSources
                  : actions.manage || actions.delete ? () => _toggleSelection(loc.id) : null,
              onOpen: () async {
                _focus.unfocus();
                final edit = await showAddressDetails(
                  context,
                  shown,
                  registry: snapshot,
                  canEdit: (sheet) => _entryScope == sheet.watch(houseSessionProvider) &&
                      sheet.watch(houseActionsProvider).edit,
                );
                if (!mounted || !edit) return;
                if (merge == null) {
                  await _openEditDialog(loc);
                } else {
                  showSources();
                }
              },
              menu: merge == null
                  ? _houseMenu(loc, actions)
                  : IconButton(
                      icon: const Icon(Icons.unfold_more_rounded),
                      tooltip: 'Показать исходные записи ГИС',
                      onPressed: showSources,
                    ),
            );
          }
          return Column(
            key: ValueKey(loc.id),
            children: [
              if (pair != null && pair.primaryId != loc.id)
                MergedPrimaryRow(merge: pair, builder: row)
              else
                row(context, loc),
              if (index < rows.length - 1 || _hasMore)
                Divider(
                  height: 1,
                  thickness: .5,
                  indent: 72,
                  endIndent: 12,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _emptyState() {
    if (_error != null) {
      return IosEmptyState(
        icon: Icons.error_outline_rounded,
        iconColor: AppTheme.red(context),
        title: 'Ошибка загрузки',
        subtitle: _error!,
        action: FilledButton.icon(
          onPressed: _loadLocations,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Повторить'),
        ),
      );
    }
    return IosEmptyState(
      icon: Icons.home_outlined,
      iconColor: AppTheme.accent(context),
      title: _hasFilters ? 'Ничего не найдено' : 'Адресов нет',
      action: _hasFilters
          ? OutlinedButton(onPressed: _resetFilters, child: const Text('Сбросить поиск'))
          : null,
      subtitle: _hasFilters
          ? 'Попробуйте изменить адрес или тип дома'
          : ref.read(currentOrganizationFunctionProvider).isRsoOnly
          ? 'Проверьте дома без котельной в разделе «Снятые с баланса».'
          : 'Добавьте адрес, нажав + в правом верхнем углу',
    );
  }

  Future<void> _moveToOffBalance(SavedLocationResponse loc) async {
    bool canRead() => _sameSession &&
        ref.read(permissionStateProvider).hasPermission(PermissionKey.savedLocationRead);
    if (!canRead() || !_actions.manage) return;
    var reason = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Снять дом с баланса?'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Дом «${loc.name}» будет перенесён в «Снятые с баланса» и исключён из главного экрана, ПД, ЛС, отчётов и ГИС ЖКХ.',
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: (value) => reason = value.trim(),
                maxLength: 60,
                decoration: const InputDecoration(
                  labelText: 'Причина (необязательно)',
                  hintText: 'Например: дом снесён или передан в другую УК',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.orange(ctx)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Снять с баланса'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !canRead() || !_actions.manage) return;

    try {
      await changeHouseBalanceWithNotice(
        context,
        id: loc.id,
        name: loc.name,
        offBalance: true,
        reason: reason,
        current: canRead,
        present: (_, notice) {
          _invalidateCounts();
          setState(() {
            _locations.removeWhere((l) => l.id == loc.id);
            _selectedIds.remove(loc.id);
            if (_selectedIds.isEmpty) _selectionMode = false;
          });
          return ScaffoldMessenger.of(context).showSnackBar(notice);
        },
      );
    } catch (e) {
      if (!mounted || !canRead()) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(houseActionError(e)),
          backgroundColor: AppTheme.red(context),
        ),
      );
    }
  }

  Widget _houseMenu(SavedLocationResponse loc, HouseActions actions) {
    return PopupMenuButton<String>(
      tooltip: 'Действия с домом',
      icon: Icon(Icons.more_horiz_rounded, color: Theme.of(context).colorScheme.onSurfaceVariant),
      onSelected: (action) {
        switch (action) {
          case 'kind':
            _openEditDialog(loc, pickKind: true);
          case 'edit':
            _openEditDialog(loc);
          case 'off_balance':
            _moveToOffBalance(loc);
          case 'delete':
            _deleteSingle(loc);
          case 'select':
            _toggleSelection(loc.id);
          case 'copy':
            Clipboard.setData(ClipboardData(text: loc.name));
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Адрес скопирован'), duration: Duration(seconds: 1)));
        }
      },
      itemBuilder: (_) => [
        if (actions.edit && resolveHouseBuildingKind(loc) == HouseBuildingKind.unknown)
          const PopupMenuItem(value: 'kind', child: Text('Указать тип')),
        if (actions.edit) const PopupMenuItem(value: 'edit', child: Text('Изменить')),
        const PopupMenuItem(value: 'copy', child: Text('Скопировать адрес')),
        if (actions.manage || actions.delete) const PopupMenuItem(value: 'select', child: Text('Выбрать')),
        if (actions.manage || actions.delete) const PopupMenuDivider(),
        if (actions.manage)
          PopupMenuItem(
            value: 'off_balance',
            child: Text('Снять с баланса', style: TextStyle(color: AppTheme.orange(context))),
          ),
        if (actions.delete) PopupMenuItem(
          value: 'delete',
          child: Text('Удалить', style: TextStyle(color: AppTheme.red(context))),
        ),
      ],
    );
  }

  void _toggleSelection(int id) {
    if (!_actions.manage && !_actions.delete) return;
    setState(() {
      if (!_selectedIds.remove(id)) _selectedIds.add(id);
      _selectionMode = _selectedIds.isNotEmpty;
    });
  }
}
