import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/legal_case_models.dart';
import '../models/location_models.dart';
import '../models/permission_key.dart';
import '../services/location_service.dart';
import '../services/list_revalidation.dart';
import '../widgets/pending_conflict_dialog.dart';
import '../repositories/offline_accounts.dart';
import '../repositories/sync_repository.dart';
import '../providers/connectivity_provider.dart';
import '../providers/offline_edit_permission.dart';
import '../providers/pending_count_provider.dart';
import '../utils/offline_write.dart';
import '../services/permission_service.dart';
import '../services/realtime_event_bus.dart';
import '../services/server_reachability_service.dart';
import '../services/sync_worker.dart';
import '../services/tenant_service.dart';
import '../models/gis_details_models.dart';
import '../services/base_api_service.dart';
import '../widgets/house_selection_dialog.dart';
import '../services/gis_details_service.dart';
import '../services/offline_cache_interceptor.dart';
import '../utils/app_theme.dart';
import '../utils/error_message_mapper.dart';
import '../utils/gis_dictionaries.dart';
import '../utils/network_errors.dart';
import '../utils/realtime_list_patcher.dart';
import '../utils/realtime_screen_mixin.dart';
import '../widgets/account_phone_dialog.dart';
import '../widgets/bulk_fields_sheet.dart';
import '../widgets/ios_ui.dart';
import '../widgets/legal_case_badge.dart';
import '../widgets/legal_case_sheet.dart';
import '../widgets/offline_guard.dart';
import '../widgets/property_note.dart';
import '../widgets/resilient_ui.dart';
import 'account_dossier_360_screen.dart';
import 'account_form_screen.dart';
import 'accounts_bulk_screen.dart';
import 'account_gis_screen.dart';
import 'off_balance_screen.dart';
import 'announcement_editor_screen.dart';
import 'dossier_review_queue_screen.dart';
import 'gis_contact_transfer_screen.dart';
import 'payment_documents_screen.dart';
import '../utils/directory_search.dart';
import '../utils/gis_registry.dart';

/// Экран лицевых счетов (по дому или по всей организации) с поиском,
/// редактированием офлайн и навигацией к платёжным документам.
class AccountsListScreen extends ConsumerStatefulWidget {
  /// null — показать все лицевые счета организации.
  final int? locationId;

  const AccountsListScreen({super.key, this.locationId});

  @override
  ConsumerState<AccountsListScreen> createState() => _AccountsListScreenState();
}

class _AccountsListScreenState extends ConsumerState<AccountsListScreen>
    with RealtimeScreenMixin<AccountsListScreen> {
  List<Map<String, dynamic>> _accounts = [];
  Map<String, dynamic>? _earlyAccount;
  Timer? _earlyDeadline;
  List<Map<String, dynamic>> get _sourceRows =>
      _earlyAccount == null ? _accounts : [..._accounts, ?_earlyAccount];
  List<Map<String, dynamic>> _filteredAccounts = [];
  bool _isLoading = true;
  int _accountsRequest = 0;
  int _pageOffset = 0;
  final _pageIds = <int>{};
  final _changedIds = <int>{};
  int _revision = 0;
  ListRevalidation? _revalidation;
  StreamSubscription<Set<int>>? _localChanges;
  int _entrancesRequest = 0;
  bool _refreshing = false;
  // null — изменений нет. true — хотя бы одно событие требует чтения
  // с сервера, даже если его локальная проекция пока не готова.
  bool? _queuedAccounts;
  final _session = TenantService.sessionGeneration;
  bool _readRevoked = false;
  bool get _readerActive => mounted && !_readRevoked && _session == TenantService.sessionGeneration;
  static const _pageSize = 10000;
  bool _largeList = false;
  bool _hasMore = false;
  bool _isLoadingMore = false;
  String? _loadMoreError;
  Timer? _serverSearchDebounce;
  bool _onlyGisCandidates = false;
  String? _error;
  bool _servedFromCache = false;
  DateTime? _cachedAt;
  final _searchController = TextEditingController();
  String _locationName = '';

  /// Отмеченные счета для массовой правки.
  ///
  /// Часть сведений у счетов дома общая — подъезд, тип помещения, тип
  /// лицевого счёта. Открывать ради одного поля сотню карточек никто не
  /// станет, поэтому значения ставятся сразу отмеченным.
  final Set<int> _selected = {};
  bool _selectMode = false;

  /// Подъезды дома — чтобы в массовой правке подъезд ВЫБИРАЛСЯ, а не
  /// вписывался цифрами: портал связывает помещение с листом
  /// «Подъезды» дословно по номеру.
  List<String> _houseEntrances = const [];
  ProviderSubscription<ServerReachability>? _reachabilitySub;
  ProviderSubscription<AsyncValue<SyncActivity>>? _syncActivitySub;
  bool _wasOffline = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(permissionStateProvider.select((p) => p.hasPermission(PermissionKey.accountRead)),
        (previous, allowed) {
      if (!allowed) {
        ++_accountsRequest;
        ++_entrancesRequest;
        _queuedAccounts = null;
        _serverSearchDebounce?.cancel();
        _revalidation?.cancel();
        _clearEarlyAccount();
        _refreshing = false;
        _changedIds.clear();
        _pageIds.clear();
        setState(() {
          _readRevoked = true;
          _showRows([]);
          _locationName = '';
        });
      } else if (_readRevoked) {
        _readRevoked = false;
        _loadAccounts();
        _loadEntrances();
      }
    });
    ref.listenManual(offlineAccountsProvider, (previous, next) {
      _localChanges?.cancel();
      if (previous != null) {
        ++_accountsRequest;
        _queuedAccounts = null;
        _clearEarlyAccount();
        _revalidation?.cancel();
        _changedIds.clear();
        _pageIds.clear();
        setState(() {
          _accounts = _filteredAccounts = [];
          _selected.clear();
          _selectMode = _largeList = _hasMore = false;
          _locationName = '';
        });
        _loadAccounts();
      }
      _localChanges = next.watchChanges().listen((ids) {
        if (!_readerActive || !identical(next, ref.read(offlineAccountsProvider)) || ids.isEmpty) return;
        _changedIds.addAll(ids);
        ++_revision;
        if (!_refreshing) _applyLocalChanges();
      }, onError: (Object error) {
        if (mounted && identical(next, ref.read(offlineAccountsProvider))) {
          _toast(ErrorMessageMapper.map(error), AppTheme.red(context));
        }
      });
    }, fireImmediately: true);
    _loadAccounts();
    _loadEntrances();
    _searchController.addListener(_filterAccounts);

    _wasOffline =
        ref.read(serverReachabilityProvider) == ServerReachability.unreachable;
    _reachabilitySub = ref.listenManual<ServerReachability>(
      serverReachabilityProvider,
      (prev, next) {
        if (next == ServerReachability.unreachable) {
          _wasOffline = true;
        } else if (next == ServerReachability.reachable && _wasOffline) {
          _wasOffline = false;
          if (mounted) {
            _loadAccounts();
            _loadEntrances();
          }
        }
      },
    );
    _syncActivitySub = ref.listenManual<AsyncValue<SyncActivity>>(
      syncActivityProvider,
      (prev, next) {
        final act = next.value;
        if (act != null && !act.isSyncing && act.lastSentCount > 0 && mounted) {
          _refreshAccounts();
        }
      },
    );

    subscribeRealtime(
      const {
        'account',
        'saved_location',
        'gis_entrance',
        'resident_profile',
        'legal_case',
      },
      readsFromServer: true,
      onEvents: (events) {
        if (!_readerActive) return;
        _revalidation?.cancel();
        if (events.any((e) => e.matchesEntity('gis_entrance'))) {
          _loadEntrances();
        }
        // Патчим ВСЕ коалесированные account и legal_case события in-place
        // через RealtimeListPatcher без сброса скролла, поиска и чекбоксов (_selected).
        final allPatchable = !_refreshing && events.isNotEmpty &&
            !(_largeList && _searchController.text.trim().isNotEmpty) &&
            events.every(
              (e) =>
                  (e.entityType == 'account' || e.entityType == 'legal_case') &&
                  !e.isBulkReload &&
                  (!_largeList || e.entityType == 'legal_case' ||
                      e.action == RealtimeAction.update && RealtimeListPatcher.canPatchWindow(e, _pageIds)),
            );
        if (allPatchable) {
          var current = _sourceRows;
          var allApplied = true;
          for (final ev in events) {
            if (ev.entityType == 'legal_case') {
              final ed = ev.entityData;
              if (ed == null) {
                allApplied = false;
                break;
              }
              final accId = _extractLegalAccountId(ev, ed);
              if (accId == null) {
                allApplied = false;
                break;
              }
              // Патчим только если ЛС присутствует в загруженном списке
              final existsLocally =
                  current.any((a) => (a['id'] as num?)?.toInt() == accId);
              if (!existsLocally) continue;
              final summary = LegalCaseSummary.fromJson(ed);
              final synthetic = RealtimeDomainEvent(
                entityType: 'account',
                action: RealtimeAction.update,
                rawAction: 'update',
                entityId: '$accId',
                entityData: {
                  'id': accId,
                  'legal_case': summary.toJson(),
                  'has_court_decision': summary.isActiveCourtDecision,
                },
                receivedAt: ev.receivedAt,
              );
              final patched = RealtimeListPatcher.applyMaps(
                current,
                synthetic,
                matchesFilter: widget.locationId == null
                    ? null
                    : (m) => m['location_id'] == widget.locationId,
              );
              if (patched == null) {
                allApplied = false;
                break;
              }
              current = patched;
            } else {
              final patched = RealtimeListPatcher.applyMaps(
                current,
                ev,
                matchesFilter: widget.locationId == null
                    ? null
                    : (m) => m['location_id'] == widget.locationId,
              );
              if (patched == null) {
                allApplied = false;
                break;
              }
              current = patched;
            }
          }
          if (allApplied) {
            _applyLocalChanges(patched: current);
            return;
          }
        }
        _refreshAccounts(committed: events.any((e) => e.isBulkReload));
      },
    );
  }

  @override
  void dispose() {
    _clearEarlyAccount();
    _serverSearchDebounce?.cancel();
    _revalidation?.cancel();
    _localChanges?.cancel();
    _reachabilitySub?.close();
    _syncActivitySub?.close();
    _searchController.dispose();
    super.dispose();
  }

  /// Подъезды дома. Ошибку глушим: без списка поле массовой правки
  /// остаётся обычным вводом.
  Future<void> _loadEntrances() async {
    if (!_readerActive) return;
    final request = ++_entrancesRequest;
    final locId = widget.locationId;
    if (locId == null) return;
    try {
      final items = await ref
          .read(gisDetailsServiceProvider)
          .getEntrances(locId);
      if (!mounted || request != _entrancesRequest) return;
      setState(() => _houseEntrances = items
          .map((Entrance e) => e.number.trim())
          .where((n) => n.isNotEmpty)
          .toList());
    } catch (_) {
      // выбора не будет
    }
  }

  bool _hasGisCandidate(Map<String, dynamic> account) =>
      (account['gis_candidate_phones_count'] as num? ?? 0) > 0;

  void _toggleGisCandidates(bool enabled) {
    setState(() => _onlyGisCandidates = enabled);
    if (_largeList) _loadAccounts();
  }

  /// При заполненной первой странице нужные Л/С могут быть за её пределами.
  /// Загружаем все совпадения на сервере, без примеси страниц из офлайн-кэша.
  Future<List<Map<String, dynamic>>?> _loadGisCandidates(Dio dio, int request) async {
    final org = ref.read(currentOrganizationProvider);
    final rows = <Map<String, dynamic>>[];
    final ids = <int>{};
    while (true) {
      if (ref.read(isOfflineProvider)) {
        throw 'Для поиска по всем лицевым счетам подключитесь к серверу';
      }
      final page = await dio.get<List<dynamic>>(
        '/accounts/',
        queryParameters: {
          'only_gis_candidates': true,
          if (widget.locationId != null) 'location_id': widget.locationId,
          'skip': rows.length,
          'limit': _pageSize,
        },
        options: Options(extra: const {
          offlineBypassExtraKey: true,
          offlineNoStoreExtraKey: true,
        }),
      );
      if (!mounted || request != _accountsRequest) return null;
      if (ref.read(currentOrganizationProvider) != org || ref.read(dioProvider) != dio) {
        throw 'Сеанс изменился. Откройте лицевые счета заново';
      }
      final data = page.data;
      if (page.extra[offlineCacheExtraKey] == true || data == null || data.length > _pageSize) {
        throw const FormatException();
      }
      for (final item in data) {
        final account = Map<String, dynamic>.from(item as Map);
        if (!ids.add(account['id'] as int)) {
          throw 'Список изменился во время загрузки. Обновите его';
        }
        rows.add(account);
      }
      if (data.length < _pageSize) return rows;
    }
  }

  void _clearEarlyAccount() {
    _earlyDeadline?.cancel();
    _earlyDeadline = null;
    _earlyAccount = null;
  }

  // WS/GET может обогнать ответ на POST. Откладываем показ только одной
  // новой строки, не связывая ID по номеру ЛС. Входящие события и пагинация
  // продолжают работать с обеими строками. ID заменяет только accept().
  Future<Map<String, dynamic>?> _possibleEcho(
    List<Map<String, dynamic>> data,
    OfflineAccounts local,
  ) async {
    final drafts = data.where((row) =>
        row['id'] is int && (row['id'] as int) < 0 && row[offlinePendingField] == true &&
        row[offlineAccountConflictField] == null).map((row) => row['id'] as int).toSet();
    if (drafts.isEmpty || drafts.length == data.length) return null;
    final change = await local.sendingCreation(drafts);
    if (change == null) return null;
    final sent = SyncRepository.decodePayload(change);
    final number = sent['account_number'];
    if (number is! String || number.isEmpty || sent['location_id'] is! int) return null;
    final matches = data.where((row) =>
        row['id'] is int && (row['id'] as int) > 0 && row[offlinePendingField] != true &&
        row[offlineAccountConflictField] == null && row['location_id'] == sent['location_id'] &&
        row['account_number'] == number &&
        const ['area', 'gis_account_type', 'fio', 'jku_identifier'].every((key) =>
            sent[key] == null || row[key] == null || row[key] == sent[key])).take(2).toList();
    if (matches.length != 1 || _accounts.any((row) => row['id'] == matches.single['id'])) return null;
    return matches.single;
  }

  List<Map<String, dynamic>> _publishable(
    List<Map<String, dynamic>> data,
    Map<String, dynamic>? early,
  ) {
    if (early == null || early['id'] != _earlyAccount?['id']) _clearEarlyAccount();
    if (early == null) return data;
    _earlyAccount = early;
    // Потерянное подтверждение не должно скрывать возможный конфликт.
    // Новые события той же операции не продлевают срок.
    _earlyDeadline ??= Timer(const Duration(seconds: 8), () {
      if (!mounted) return;
      final all = _sourceRows;
      _clearEarlyAccount();
      setState(() => _showRows(all));
      _filterAccounts(triggerServer: false);
    });
    return data.where((row) => !identical(row, early)).toList();
  }

  Future<List<Map<String, dynamic>>?> _merged(
    List<Map<String, dynamic>> rows,
    int request,
  ) async {
    final local = ref.read(offlineAccountsProvider);
    while (mounted && request == _accountsRequest) {
      final revision = _revision;
      final data = await local.mergePage(
        rows,
        locationId: widget.locationId,
        search: _largeList && !_onlyGisCandidates ? _searchController.text.trim() : '',
        changedIds: Set.of(_changedIds),
      );
      if (!mounted || request != _accountsRequest || !identical(local, ref.read(offlineAccountsProvider))) return null;
      final remapped = <int, int>{};
      for (final temp in _selected.where((id) => id < 0 && _changedIds.contains(id)).toList()) {
        final id = await local.resolveId(temp);
        if (id != null && id > 0) remapped[temp] = id;
      }
      final early = await _possibleEcho(data, local);
      if (!mounted || request != _accountsRequest || !identical(local, ref.read(offlineAccountsProvider))) return null;
      if (revision != _revision) continue;
      for (final entry in remapped.entries) {
        if (_selected.remove(entry.key)) _selected.add(entry.value);
      }
      _changedIds.clear();
      return _publishable(data, early);
    }
    return null;
  }

  void _showRows(List<Map<String, dynamic>> data) {
    _accounts = data;
    _filteredAccounts = data;
    RealtimeListPatcher.pruneSelection<int, Map<String, dynamic>>(
      _selected, data, (a) => (a['id'] as num?)?.toInt(),
    );
    if (_selected.isEmpty) _selectMode = false;
  }

  // События не вытесняют ещё не показанную страницу. При смене фильтра
  // пользователь по-прежнему немедленно начинает независимую загрузку.
  void _refreshAccounts({bool committed = false}) {
    if (!_readerActive) return;
    if (_refreshing) {
      _queuedAccounts = committed || _queuedAccounts == true;
    } else {
      _loadAccounts(silent: true, committed: committed);
    }
  }

  void _completeAccounts(int request, {bool checkLocal = false}) {
    if (!_readerActive || request != _accountsRequest) return;
    _refreshing = false;
    final queued = _queuedAccounts;
    _queuedAccounts = null;
    if (queued != null) {
      _loadAccounts(silent: true, committed: queued);
    } else if (checkLocal && _changedIds.isNotEmpty) {
      _applyLocalChanges();
    }
  }

  Future<void> _applyLocalChanges({List<Map<String, dynamic>>? patched}) async {
    final request = patched == null ? _accountsRequest : ++_accountsRequest;
    if (patched != null) _revalidation?.cancel();
    _refreshing = true;
    try {
      final data = await _merged(patched ?? _sourceRows, request);
      if (!_readerActive || request != _accountsRequest || data == null) return;
      setState(() => _showRows(data));
      _filterAccounts(triggerServer: false);
    } catch (error) {
      if (mounted && request == _accountsRequest) {
        _toast(ErrorMessageMapper.map(error), AppTheme.red(context));
      }
    } finally {
      _completeAccounts(request);
    }
  }

  Future<void> _loadAccounts({
    bool silent = false,
    bool append = false,
    bool committed = false,
    Response<dynamic>? fresh,
    int? firstRequest,
  }) async {
    if (append && (_isLoadingMore || _isLoading || !_hasMore || _serverSearchDebounce?.isActive == true)) return;
    if (!_readerActive || firstRequest != null && firstRequest != _accountsRequest) return;
    if (!append && fresh == null) {
      committed = committed || _queuedAccounts == true;
      _queuedAccounts = null;
    }
    _revalidation?.cancel();
    _revalidation = null;
    final request = ++_accountsRequest;
    _refreshing = true;
    final query = _searchController.text.trim();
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
      final List<Map<String, dynamic>> rawRows;
      ListRevalidation? refresh;
      var fromCache = false;
      String? savedAtRaw;
      var pageHasMore = false;
      if (_onlyGisCandidates && _largeList) {
        final matches = await _loadGisCandidates(dio, request);
        if (!mounted || request != _accountsRequest || matches == null) return;
        rawRows = matches;
        pageHasMore = false;
      } else {
        // Preserve the full selection window for bulk actions. Queries in
        // a large directory fetch shorter pages as the user refines them.
        final limit = _largeList && query.isNotEmpty ? 500 : _pageSize;
        // WS сообщает о коммите до записи в Drift. Пропускаем чтение
        // старого снимка, сохраняя новый ответ и объединяя локальные правки.
        final fromServer = committed && !ref.read(isOfflineProvider);
        if (!fromServer && !append && fresh == null && !(_largeList && query.isNotEmpty)) {
          _revalidation = refresh = ListRevalidation();
        }
        final options = fromServer ? Options(extra: const {offlineBypassExtraKey: true}) : refresh?.options();
        final response = fresh ?? await dio.get('/accounts/', options: options, queryParameters: {
          if (append) 'skip': _pageOffset,
          'limit': limit,
          if (widget.locationId != null) 'location_id': widget.locationId,
          if (_largeList && query.isNotEmpty) 'search': query,
        });
        if (!mounted || request != _accountsRequest || !identical(dio, ref.read(dioProvider))) return;
        if (fresh != null && response.data is! List) return;
        final rawList = response.data is List ? response.data as List : const [];
        if (!append && (!_largeList || query.isEmpty)) {
          final firstPage = !_largeList;
          _largeList = rawList.length >= _pageSize;
          if (fresh == null && firstPage && _largeList && _searchController.text.trim().isNotEmpty) {
            return _loadAccounts(silent: silent, committed: committed);
          }
        }
        if (!append && _largeList && _onlyGisCandidates) {
          return _loadAccounts(silent: silent, committed: committed);
        }
        final page = rawList
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        // Позиция серверной страницы не зависит от числа добавленных
        // локальных ЛС или совпадений с правкой на следующей странице.
        if (!append) _pageIds.clear();
        _pageOffset = (append ? _pageOffset : 0) + rawList.length;
        final before = _pageIds.length;
        _pageIds.addAll(page.map((a) => a['id']).whereType<int>());
        pageHasMore = rawList.length >= limit && before != _pageIds.length;
        if (append) {
          final existing = _sourceRows.map((a) => a['id']).toSet();
          rawRows = [..._sourceRows, ...page.where((a) => !existing.contains(a['id']))];
        } else {
          rawRows = page;
        }
        fromCache = response.extra[offlineCacheExtraKey] == true;
        savedAtRaw = response.extra[offlineCacheSavedAtExtraKey]?.toString();
      }
      final data = await _merged(rawRows, request);
      if (!_readerActive || request != _accountsRequest || data == null) return;
      setState(() {
        if (widget.locationId != null && data.isNotEmpty) {
          _locationName = data.first['location_name']?.toString() ?? data.first['address']?.toString() ?? '';
        }
        _showRows(data);
        _hasMore = pageHasMore;
        _error = null;
        _loadMoreError = null;
        _servedFromCache = fromCache;
        _cachedAt = savedAtRaw != null ? DateTime.tryParse(savedAtRaw) : null;
        _isLoading = false;
        _isLoadingMore = false;
      });
      if (_searchController.text.trim().isNotEmpty) _filterAccounts(triggerServer: false);
      refresh?.listen((response) {
        if (!mounted || request != _accountsRequest || !identical(dio, ref.read(dioProvider))) return;
        _loadAccounts(silent: true, fresh: response, firstRequest: request);
      });
    } catch (e) {
      if (!mounted || request != _accountsRequest) return;
      setState(() {
        if (append) {
          _loadMoreError = ErrorMessageMapper.map(e);
        } else if (!silent || _accounts.isEmpty) {
          _error = ErrorMessageMapper.map(e);
        }
        _isLoading = false;
        _isLoadingMore = false;
      });
    } finally {
      _completeAccounts(request, checkLocal: true);
    }
  }

  void _filterAccounts({bool triggerServer = true}) {
    final query = _searchController.text.trim().toLowerCase();
    _serverSearchDebounce?.cancel();
    if (_largeList && !_onlyGisCandidates) {
      // The server ranks the complete directory. Filtering a single page
      // again can hide hits matched through the linked house.
      if (triggerServer) {
        _revalidation?.cancel();
        ++_accountsRequest;
        _refreshing = true;
        _serverSearchDebounce = Timer(const Duration(milliseconds: 300), () {
          if (mounted) _loadAccounts();
        });
      }
      return;
    }
    void apply() {
      if (!mounted) return;
      final results = query.isEmpty ? _accounts :
          AddressSearchQuery(query, identifierMinLength: 1).accounts(_accounts);
      setState(() => _filteredAccounts = results);
    }
    if (triggerServer && query.isNotEmpty && _accounts.length > 500) {
      _serverSearchDebounce = Timer(const Duration(milliseconds: 220), apply);
    } else {
      apply();
    }
  }

  /// Фильтр «что не заполнено» — чем закрывать пробелы перед выгрузкой.
  ///
  /// Главный сценарий массовой правки: найти счета без подъезда (или без
  /// ЕЛС, площади, номера помещения), отметить всё найденное и
  /// проставить значение пачкой. Без фильтра такие счета приходилось
  /// искать глазами по сотне карточек.
  static const _gaps = <String, String>{
    'gis_entrance_number': 'без подъезда',
    'gis_premises_number': 'без номера помещения',
    'gis_els': 'без ЕЛС',
    'jku_identifier': 'без идентификатора ЖКУ',
    'area': 'без площади',
  };

  /// Выбранный фильтр пробелов; null — показывать всё.
  String? _gapFilter;

  /// Фильтр «Судебное решение» (`has_court_decision`).
  bool _onlyCourtDecision = false;

  int? _extractLegalAccountId(
    RealtimeDomainEvent ev,
    Map<String, dynamic> ed,
  ) {
    final fromData = ed['account_id'];
    if (fromData is num) return fromData.toInt();
    if (fromData is String) {
      final parsed = int.tryParse(fromData);
      if (parsed != null) return parsed;
    }
    if (ev.parentType == 'account' && ev.parentId != null) {
      return ev.parentId;
    }
    final rawId = ev.entityId;
    return rawId == null ? null : int.tryParse(rawId);
  }

  bool _hasActiveCourtDecision(Map<String, dynamic> account) {
    final lc = LegalCaseSummary.tryFromDynamic(account['legal_case']);
    if (lc != null) return lc.isActiveCourtDecision;
    return account['has_court_decision'] == true;
  }

  bool _isBlank(Map<String, dynamic> account, String field) {
    final value = account[field];
    if (value == null) return true;
    if (value is String) return value.trim().isEmpty;
    if (value is num) return value == 0;
    return false;
  }

  /// Счета после текстового поиска и всех выбранных фильтров.
  List<Map<String, dynamic>> get _visibleAccounts {
    Iterable<Map<String, dynamic>> items = _filteredAccounts;
    if (_onlyGisCandidates) {
      items = items.where(_hasGisCandidate);
    }
    if (_onlyCourtDecision) {
      items = items.where(_hasActiveCourtDecision);
    }
    final filter = _gapFilter;
    if (filter != null) {
      items = items.where((a) => _isBlank(a, filter));
    }
    return items.toList();
  }

  Future<void> _openLegalCase(Map<String, dynamic> account) async {
    final accId = (account['id'] as num?)?.toInt();
    if (accId == null) return;
    final updated = await showLegalCaseSheet(
      context,
      accountId: accId,
      accountNumber: account['account_number']?.toString(),
      fio: account['fio']?.toString(),
      address: account['address']?.toString(),
      initialSummary: LegalCaseSummary.tryFromDynamic(account['legal_case']),
    );
    if (!mounted || updated == null) return;
    final synthetic = RealtimeDomainEvent(
      entityType: 'account',
      action: RealtimeAction.update,
      rawAction: 'update',
      entityId: '$accId',
      entityData: {
        'id': accId,
        'legal_case': updated.summary.toJson(),
        'has_court_decision': updated.summary.isActiveCourtDecision,
      },
      receivedAt: DateTime.now(),
    );
    final patched = RealtimeListPatcher.applyMaps(_accounts, synthetic);
    if (patched != null) {
      setState(() => _accounts = patched);
      _filterAccounts();
    }
  }

  void _toggle(int accountId) {
    setState(() {
      if (!_selected.remove(accountId)) _selected.add(accountId);
      // Сняли последний — выходим из режима: пустая панель выбора
      // только мешает.
      if (_selected.isEmpty) _selectMode = false;
    });
  }

  /// Отметить всё, что сейчас в списке.
  ///
  /// Именно НАЙДЕННОЕ, а не все счета дома: поиск — главный способ
  /// выбрать нужную группу («все квартиры с 41 по 80» оператор находит
  /// поиском по адресу).
  void _selectAllFiltered() {
    setState(() {
      final ids = _visibleAccounts
          .map((a) => a['id'] as int?)
          .whereType<int>()
          .toSet();
      if (_selected.containsAll(ids)) {
        _selected.removeAll(ids);
        if (_selected.isEmpty) _selectMode = false;
      } else {
        _selected.addAll(ids);
      }
    });
  }

  /// Все подъезды, которые встречаются в доме.
  ///
  /// К заведённым в карточке дома добавляем номера, уже проставленные
  /// счетам: подъезды часто не заводят отдельно, а номер у счетов есть —
  /// и тогда выбор всё равно должен быть списком, а не вводом цифр.
  List<String> get _entranceOptions {
    final set = {..._houseEntrances};
    for (final account in _accounts) {
      final value = (account['gis_entrance_number'] ?? '').toString().trim();
      if (value.isNotEmpty) set.add(value);
    }
    final list = set.toList()
      ..sort((a, b) {
        final na = int.tryParse(a);
        final nb = int.tryParse(b);
        if (na != null && nb != null) return na.compareTo(nb);
        return a.compareTo(b);
      });
    return list;
  }

  /// Массовая простановка одинаковых значений отмеченным счетам.
  ///
  /// Поля — только те, что у счетов дома бывают ОБЩИМИ. Номер ЛС, ФИО и
  /// идентификатор ЖКУ сюда не входят: они у каждого свои, и запись
  /// пачкой испортила бы данные (сервер их тоже не примет).
  Future<void> _bulkFill() async {
    const yesNo = ['Да', 'Нет'];
    final entrances = _entranceOptions;
    final fields = <BulkField>[
      BulkField('gis_entrance_number', 'Подъезд',
          hint: entrances.isEmpty ? 'подъезды дома не заведены' : null,
          options: entrances.isEmpty ? null : entrances,
          help: 'Колонка C листа «Жилые помещения». Портал связывает '
              'помещение с подъездом дословно по номеру'),
      BulkField('gis_premises_type', 'Жилое / нежилое помещение',
          options: gisPremisesTypes,
          help: 'По нему помещение попадает на лист «Жилые» или «Нежилые '
              'помещения» шаблона МКД'),
      BulkField('gis_premises_characteristic', 'Характеристика помещения',
          options: gisPremisesCharacteristics,
          help: 'Обязательна, когда сведения подтверждены поставщиком'),
      const BulkField('gis_confirmed', 'Сведения подтверждены поставщиком',
          options: yesNo,
          help: 'Колонка «Информация подтверждена поставщиком» обоих '
              'листов помещений'),
      const BulkField('gis_common_property',
          'Нежилое: общее имущество МКД', options: yesNo,
          help: 'Колонка C листа «Нежилые помещения»'),
      BulkField('gis_account_type', 'Тип лицевого счёта',
          options: gisAccountTypes,
          help: 'Для управляющей организации — «ЛС УО»'),
      const BulkField('gis_is_tenant', 'Является нанимателем',
          options: yesNo),
      const BulkField('gis_is_split', 'Лицевые счета на помещение разделены',
          options: yesNo),
      BulkField('gis_doc_type', 'Вид документа потребителя',
          options: gisDocumentTypes,
          help: 'Портал принимает вид документа только из своего '
              'справочника'),
      const BulkField('service_type', 'Тип услуги',
          options: [
            'Отопление', 'Горячая вода', 'Техобслуживание', 'ТБО',
            'ОДН Электричество', 'ОДН Вода',
          ],
          help: 'Та же услуга, что в начислениях и отчётах'),
      const BulkField('status', 'Статус счёта',
          options: ['Активный', 'Закрыт', 'Приостановлен']),
      const BulkField('gis_payment_share', 'Доля внесения платы, %',
          hint: '100', number: true,
          help: 'Помещение целиком за одним счётом — 100 %'),
      const BulkField('residents_count', 'Количество проживающих',
          number: true),
      const BulkField('rooms_count', 'Количество комнат', number: true),
      const BulkField('living_area', 'Жилая площадь, кв. м', number: true),
      const BulkField('heated_area', 'Отапливаемая площадь, кв. м',
          number: true),
    ];

    final selectedIds = _selected.toSet();
    final visibleIds = _visibleAccounts
        .map((a) => a['id'] as int?)
        .whereType<int>()
        .toSet();
    final hiddenCount =
        selectedIds.where((id) => !visibleIds.contains(id)).length;
    final applied = await showBulkFieldsSheet(
      context: context,
      title: 'Заполнить поля у счетов',
      count: selectedIds.length,
      hiddenCount: hiddenCount,
      fields: fields,
      onSubmit: (payload, {required overwrite, required dryRun}) async {
        if (!mounted ||
            _selected.length != selectedIds.length ||
            !_selected.containsAll(selectedIds)) {
          throw StateError('Список выбранных счетов изменился. Проверьте выбор.');
        }
        Future<Map<String, dynamic>> runOffline() async {
          if (!ref.read(canEditOfflineProvider)) {
            throw const OfflineWriteNotPermitted();
          }
          var updatedCount = 0;
          var skippedCount = 0;
          final offlineAccounts = ref.read(offlineAccountsProvider);
          final byId = {
            for (final a in _accounts)
              if (a['id'] is int) a['id'] as int: a,
          };
          for (final id in selectedIds) {
            final existing = byId[id];
            if (existing == null) continue;
            final delta = <String, dynamic>{};
            for (final entry in payload.entries) {
              if (overwrite || _isBlank(existing, entry.key)) {
                delta[entry.key] = entry.value;
              }
            }
            if (delta.isEmpty) {
              skippedCount++;
              continue;
            }
            updatedCount++;
            if (!dryRun) {
              await offlineAccounts.update(id, AccountUpdate.fromJson(delta), original: existing);
            }
          }
          return <String, dynamic>{
            'updated': updatedCount,
            'skipped': skippedCount,
            'total': selectedIds.length,
            // AccountUpdate.toJson() исключает null из офлайн-очереди.
            if (overwrite && payload.containsValue(null))
              'warnings': [
                'Без сети очистка полей не сохраняется. Для очистки повторите '
                    'операцию после подключения к сети.',
              ],
          };
        }

        if (ref.read(isOfflineProvider)) {
          return runOffline();
        }
        try {
          final response = await ref.read(dioProvider).post(
                '/accounts/bulk-update',
                data: {
                  'account_ids': selectedIds.toList(),
                  'fields': payload,
                  'overwrite': overwrite,
                  'dry_run': dryRun,
                },
                options: Options(receiveTimeout: const Duration(minutes: 5)),
              );
          return Map<String, dynamic>.from(response.data as Map);
        } catch (e) {
          if (wasNotDelivered(e) && ref.read(canEditOfflineProvider)) {
            return runOffline();
          }
          rethrow;
        }
      },
    );

    if (applied) {
      await _loadAccounts();
      if (mounted) {
        setState(() {
          _selected.clear();
          _selectMode = false;
        });
      }
    }
  }

  /// Метка поля ГИС: значение или «—», если пусто.
  ///
  /// Пустое показываем тускло, но ПОКАЗЫВАЕМ: иначе непонятно, поле не
  /// заполнено или его вообще не существует.
  Widget _gisChip(String label, String value) {
    final filled = value.trim().isNotEmpty;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final accentText = isDark ? const Color(0xFF54A8FF) : accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: filled
            ? accent.withAlpha(isDark ? 34 : 20)
            : AppTheme.subtleFill(context),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: filled
              ? accent.withAlpha(isDark ? 70 : 48)
              : AppTheme.glassBorder(context),
          width: 0.65,
        ),
      ),
      child: Text(
        '$label ${filled ? value : '—'}',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: filled ? FontWeight.w600 : FontWeight.w500,
          color: filled ? accentText : cs.onSurfaceVariant,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_readerActive) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('Нет доступа к лицевым счетам')));
    }
    final visible = _visibleAccounts;
    final visibleIds = visible
        .map((a) => a['id'] as int?)
        .whereType<int>()
        .toSet();
    final hiddenSelectedCount = _selectMode
        ? _selected.where((id) => !visibleIds.contains(id)).length
        : 0;
    final gisCandidateCount = widget.locationId == null && !_largeList
        ? _filteredAccounts.where(_hasGisCandidate).length
        : 0;
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < 640 || size.height < 440;
    final canCreate = ref.watch(permissionStateProvider).hasPermission(PermissionKey.accountCreate);
    final actions = <Widget>[
      if (compact && canCreate && widget.locationId != null)
        IosCircleIconButton(
          tooltip: 'Создать счета по квартирам',
          icon: Icons.playlist_add,
          onPressed: _bulkCreate,
        ),
      if (widget.locationId != null &&
          ref
              .watch(permissionStateProvider)
              .hasPermission(PermissionKey.announcementCreate)) ...[
        IosCircleIconButton(
          icon: Icons.campaign_rounded,
          iconColor: AppTheme.orange(context),
          tooltip: 'Объявление по дому',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => AnnouncementEditorScreen(
                initialTargetType: 'location',
                initialLocationId: widget.locationId,
                initialLocationName: _locationName.isNotEmpty
                    ? _locationName
                    : 'Дом #${widget.locationId}',
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
      ],
      if (ref
          .watch(permissionStateProvider)
          .hasPermission(PermissionKey.residentDossierRead)) ...[
        IosCircleIconButton(
          icon: Icons.badge_rounded,
          iconColor: AppTheme.accent(context),
          tooltip: 'Очередь проверки досье',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const DossierReviewQueueScreen(),
            ),
          ),
        ),
        const SizedBox(width: 6),
      ],
      if (widget.locationId == null) ...[
        IosCircleIconButton(
          key: const Key('accounts_off_balance_btn'),
          icon: Icons.domain_disabled_rounded,
          tooltip: 'Снятые с баланса',
          onPressed: () async {
            await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const OffBalanceScreen(initialTab: 'accounts'),
              ),
            );
            if (mounted) _loadAccounts();
          },
        ),
        const SizedBox(width: 6),
      ],
      if (ref
          .watch(permissionStateProvider)
          .hasPermission(PermissionKey.accountUpdate)) ...[
        IosCircleIconButton(
          icon: Icons.checklist,
          tooltip: 'Выбрать несколько',
          onPressed: () => setState(() => _selectMode = true),
        ),
        const SizedBox(width: 6),
      ],
      IosCircleIconButton(
        icon: Icons.refresh_rounded,
        tooltip: 'Обновить',
        onPressed: _loadAccounts,
      ),
      const SizedBox(width: 12),
    ];
    return Scaffold(
      appBar: _selectMode
          ? AppBar(
              leading: IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Выйти из выбора',
                onPressed: () => setState(() {
                  _selectMode = false;
                  _selected.clear();
                }),
              ),
              titleSpacing: compact ? 4 : null,
              title: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Выбрано: ${_selected.length}'),
                    if (hiddenSelectedCount > 0)
                      Text(
                        'Вне фильтра: $hiddenSelectedCount',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.orange(context),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                IosCircleIconButton(
                  icon: Icons.select_all,
                  tooltip: _hasMore
                      ? 'Выбрать загруженные (${visible.length})'
                      : 'Выбрать всё найденное',
                  onPressed: _selectAllFiltered,
                ),
                const SizedBox(width: 6),
                IosCircleIconButton(
                  icon: Icons.edit_note,
                  tooltip: 'Заполнить поля',
                  iconColor: _selected.isEmpty
                      ? Theme.of(context).colorScheme.onSurface.withAlpha(80)
                      : null,
                  onPressed: _selected.isEmpty ? null : _bulkFill,
                ),
                const SizedBox(width: 12),
              ],
            )
          : AppBar(
              title: Text(
                  _locationName.isNotEmpty ? _locationName : 'Лицевые счета'),
              titleSpacing: compact ? 4 : null,
              actions: compact
                  ? [
                      if (canCreate)
                        IconButton(
                          tooltip: 'Создать лицевой счёт',
                          icon: const Icon(Icons.add_rounded),
                          onPressed: _createAccount,
                        ),
                      PopupMenuButton<VoidCallback>(
                        tooltip: 'Действия со счетами',
                        onSelected: (action) => action(),
                        itemBuilder: (_) => [
                          for (final button in actions.whereType<IosCircleIconButton>())
                            PopupMenuItem<VoidCallback>(
                              key: button.key,
                              value: button.onPressed,
                              enabled: button.onPressed != null,
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(button.icon, color: button.iconColor),
                                title: Text(button.tooltip!),
                              ),
                            ),
                        ],
                      ),
                    ]
                  : actions,
            ),
      floatingActionButton: _selectMode || compact
          ? null
          : canCreate
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (widget.locationId != null) ...[
                      // Массовое создание по номерам квартир: придумывать
                      // номер для каждой квартиры вручную не нужно.
                      FloatingActionButton.small(
                        heroTag: 'bulk',
                        tooltip: 'Создать счета по квартирам',
                        onPressed: _bulkCreate,
                        child: const Icon(Icons.playlist_add),
                      ),
                      const SizedBox(height: 10),
                    ],
                    FloatingActionButton.extended(
                      heroTag: 'single',
                      onPressed: _createAccount,
                      icon: const Icon(Icons.add),
                      label: const Text('Лицевой счёт'),
                    ),
                  ],
                )
              : null,
      body: Center(
        child: IosAdaptiveBody(
          child: Column(
            children: [
              if (_servedFromCache)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: OfflineFreshnessBadge(
                    cachedAt: _cachedAt,
                    onRefresh: _loadAccounts,
                  ),
                ),
              // Поиск
              Builder(
                builder: (context) {
                  final screenW = MediaQuery.sizeOf(context).width;
                  final textScale =
                      (MediaQuery.textScalerOf(context).scale(14) / 14)
                          .clamp(1.0, 2.0);
                  final searchHeight = textScale > 1.15
                      ? (44.0 * textScale.clamp(1.0, 1.35)).ceilToDouble()
                      : 44.0;
                  final searchHint = screenW < 420 || textScale > 1.15
                      ? 'ФИО, Л/С, адрес'
                      : 'ФИО, Л/С или адрес';
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                    child: IosSearchBar(
                      controller: _searchController,
                      hintText: searchHint,
                      height: searchHeight,
                    ),
                  );
                },
              ),

              // Фильтры по контактам, судебным решениям и пробелам в данных ГИС.
              _FilterChipsStrip(
                children: [
                  if (_largeList || gisCandidateCount > 0 || _onlyGisCandidates)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        key: const ValueKey('accounts_filter_gis_candidates'),
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.phone_in_talk_outlined, size: 15),
                        label: Text(
                          _largeList
                              ? 'Проверить телефоны ГИС'
                              : 'Проверить телефоны ГИС · $gisCandidateCount',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(fontSize: 12),
                        ),
                        selected: _onlyGisCandidates,
                        onSelected: _toggleGisCandidates,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      key: const ValueKey('accounts_filter_court_decision'),
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                        Icons.gavel_rounded,
                        size: 15,
                        color: _onlyCourtDecision ? AppTheme.red(context) : null,
                      ),
                      label: Text(
                        'Судебное решение · '
                        '${_filteredAccounts.where(_hasActiveCourtDecision).length}',
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(fontSize: 12),
                      ),
                      selected: _onlyCourtDecision,
                      selectedColor: AppTheme.red(context).withAlpha(45),
                      onSelected: (on) => setState(() => _onlyCourtDecision = on),
                    ),
                  ),
                  for (final entry in _gaps.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          '${entry.value} · '
                          '${_filteredAccounts.where((a) => _isBlank(a, entry.key)).length}',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(fontSize: 12),
                        ),
                        selected: _gapFilter == entry.key,
                        onSelected: (on) => setState(
                            () => _gapFilter = on ? entry.key : null),
                      ),
                    ),
                ],
              ),

              // Предупреждение о выбранных счетах за пределами текущего фильтра (Ф24)
              if (_selectMode && hiddenSelectedCount > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: IosGlassCard(
                    key: const Key('accounts_hidden_selected_banner'),
                    tintColor: AppTheme.orange(context),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(
                      children: [
                        Icon(
                          Icons.visibility_off_rounded,
                          size: 16,
                          color: AppTheme.orange(context),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Скрыто фильтром: $hiddenSelectedCount из ${_selected.length} выбранных',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton(
                          key: const Key('accounts_clear_hidden_selected_btn'),
                          onPressed: () => setState(() {
                            _selected.removeWhere((id) => !visibleIds.contains(id));
                            if (_selected.isEmpty) _selectMode = false;
                          }),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const Text('Снять скрытые'),
                        ),
                      ],
                    ),
                  ),
                ),

              // Счётчик
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        _onlyCourtDecision && _gapFilter == null
                            ? 'С судебным решением: ${visible.length} из ${_filteredAccounts.length}${_hasMore ? '+' : ''}'
                            : _gapFilter == null
                                ? 'Найдено: ${visible.length} из ${_accounts.length}${_hasMore ? ' (загружена часть)' : ''}'
                                : 'Не заполнено «${_gaps[_gapFilter]!.replaceFirst('без ', '')}»: '
                                    '${visible.length} из ${_filteredAccounts.length}${_hasMore ? '+' : ''}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (_hasMore && !_isLoading && _error == null)
                        IconButton(
                          key: const Key('accounts_load_more_top_btn'),
                          tooltip: 'Загрузить ещё лицевые счета',
                          onPressed: _isLoadingMore ? null : () => _loadAccounts(append: true),
                          icon: _isLoadingMore
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.expand_circle_down_outlined),
                        ),
                      if (widget.locationId == null && !_selectMode &&
                          GisContactTransferScreen.available(ref))
                        TextButton.icon(
                          icon: const Icon(Icons.import_export_rounded, size: 17),
                          label: const Text('Телефоны ГИС'),
                          style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => GisContactTransferScreen(
                                onApplied: () {
                                  if (mounted) _loadAccounts(silent: true);
                                },
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              if (_loadMoreError != null)
                Text(
                  _loadMoreError!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: AppTheme.red(context)),
                ),
              // Список
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? IosEmptyState(
                            icon: Icons.error_outline_rounded,
                            iconColor: AppTheme.red(context),
                            title: 'Ошибка загрузки',
                            subtitle: _error!,
                            action: FilledButton.icon(
                              onPressed: _loadAccounts,
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Повторить'),
                            ),
                          )
                        : visible.isEmpty
                            ? IosEmptyState(
                                icon: Icons.search_off_rounded,
                                iconColor: AppTheme.accent(context),
                                title: 'Лицевые счета не найдены',
                                subtitle: _searchController.text.isNotEmpty ||
                                        _gapFilter != null ||
                                        _onlyGisCandidates ||
                                        _onlyCourtDecision
                                    ? 'Попробуйте изменить запрос или сбросить фильтры'
                                    : (widget.locationId != null
                                        ? 'В этом доме пока нет лицевых счетов'
                                        : 'Лицевые счета пока не добавлены'),
                                subtitleColor: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              )
                            : RefreshIndicator(
                                onRefresh: _loadAccounts,
                                child: ListView.builder(
                                  keyboardDismissBehavior:
                                      ScrollViewKeyboardDismissBehavior.onDrag,
                                  // Снизу запас под кнопку «Лицевой счёт»:
                                  // иначе она накрывает последнюю карточку.
                                  padding: EdgeInsets.fromLTRB(16, 2, 16, compact ? 16 : 92),
                                  itemCount: visible.length + (compact ? 1 : 0) + (_hasMore ? 1 : 0),
                                  itemBuilder: (context, index) {
                                    if (compact && index == 0) return _swipeHint();
                                    final itemIndex = compact ? index - 1 : index;
                                    if (itemIndex >= visible.length) {
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 10),
                                        child: Column(
                                          children: [
                                            Text(
                                              'Загружено ${_accounts.length} — есть ещё лицевые счета',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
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
                                              key: const Key('accounts_load_more_btn'),
                                              onPressed: _isLoadingMore
                                                  ? null
                                                  : () => _loadAccounts(append: true),
                                              icon: _isLoadingMore
                                                  ? const SizedBox(
                                                      width: 14,
                                                      height: 14,
                                                      child: CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                      ),
                                                    )
                                                  : const Icon(
                                                      Icons.expand_more_rounded,
                                                      size: 18,
                                                    ),
                                              label: Text(_isLoadingMore
                                                  ? 'Загрузка…'
                                                  : 'Загрузить ещё'),
                                            ),
                                          ],
                                        ),
                                      );
                                    }
                                    return _buildAccountCard(
                                        visible[itemIndex]);
                                  },
                                ),
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Карточка со свайпом: влево — удалить, вправо — редактировать.
  ///
  /// Действия показываются только при наличии права: без `account.update`
  /// свайп вправо не сработает, без `account.delete` — влево. Сервер
  /// проверяет права повторно, это лишь чтобы не предлагать недоступное.
  Widget _buildAccountCard(Map<String, dynamic> account) {
    final perms = ref.watch(permissionStateProvider);
    final canEdit = perms.hasPermission(PermissionKey.accountUpdate);
    final canDelete = perms.hasPermission(PermissionKey.accountDelete);
    final accId = account['id'] as int?;

    // В режиме выбора карточка не открывается и не свайпается: нажатие
    // отмечает счёт, иначе выбрать сотню было бы невозможно.
    if (_selectMode) {
      final checked = accId != null && _selected.contains(accId);
      return Row(
        children: [
          Checkbox(
            value: checked,
            onChanged: accId == null ? null : (_) => _toggle(accId),
          ),
          Expanded(
            child: GestureDetector(
              onTap: accId == null ? null : () => _toggle(accId),
              child: AbsorbPointer(child: _buildAccountCardBody(account)),
            ),
          ),
        ],
      );
    }

    final card = GestureDetector(
      // Долгое нажатие — вход в режим выбора: так это работает в
      // списках почты и файлов, отдельной кнопки не нужно.
      onLongPress: accId == null || !canEdit
          ? null
          : () => setState(() {
                _selectMode = true;
                _selected.add(accId);
              }),
      child: _buildAccountCardBody(account),
    );
    if (accId == null || (!canEdit && !canDelete)) return card;

    return Dismissible(
      key: ValueKey('acc_$accId'),
      direction: canEdit && canDelete
          ? DismissDirection.horizontal
          : (canEdit ? DismissDirection.startToEnd : DismissDirection.endToStart),
      background: _swipeBg(
        color: AppTheme.accent(context),
        icon: Icons.edit,
        label: 'Редактировать',
        alignment: Alignment.centerLeft,
      ),
      secondaryBackground: _swipeBg(
        color: AppTheme.red(context),
        icon: Icons.delete,
        label: 'Удалить',
        alignment: Alignment.centerRight,
      ),
      // confirmDismiss, а не onDismissed: карточка не должна исчезать до
      // подтверждения — правка её вообще не удаляет из списка.
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          await _editAccount(account);
          return false;
        }
        return _confirmDelete(account);
      },
      child: card,
    );
  }

  /// Подсказка про свайп: без неё о жесте никто не узнает.
  /// Показывается только если действия реально доступны по правам.
  Widget _swipeHint() {
    final perms = ref.watch(permissionStateProvider);
    final canEdit = perms.hasPermission(PermissionKey.accountUpdate);
    final canDelete = perms.hasPermission(PermissionKey.accountDelete);
    if (!canEdit && !canDelete) return const SizedBox.shrink();

    final parts = [
      if (canEdit) 'вправо — редактировать',
      if (canDelete) 'влево — удалить',
    ];
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
      child: Row(
        children: [
          Icon(Icons.swipe, size: 14, color: cs.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Свайп по карточке: ${parts.join(', ')}',
              style: TextStyle(
                fontSize: 11.5,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _swipeBg({
    required Color color,
    required IconData icon,
    required String label,
    required Alignment alignment,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      alignment: alignment,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppTheme.cardCornerRadius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 20),
          const SizedBox(width: 8),
          Text(label,
              style: const TextStyle(
                  color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildAccountCardBody(Map<String, dynamic> account) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accountNumber = account['account_number'] ?? '-';
    final premiseTitle = gisPremiseRowTitle(account);
    final source = gisRegistrySourceLabel(account['gis_registry_source'], account['gis_registry_date']);
    final showPremiseFirst = premiseTitle != null &&
        (account['fio'] ?? '').toString().trim().isEmpty;
    final premiseUid = (account['gis_premise_unique_number'] ?? '').toString().trim();
    final fio = account['fio'] ?? 'Без имени';
    final address = account['address'] ?? '';
    final area = (account['area'] as num?)?.toDouble();
    final jku = account['jku_identifier'] ?? '';
    final cadastral = account['cadastral_number'] ?? '';
    final accountId = account['id'] as int?;
    final accountPhone = (account['phone'] ?? '').toString().trim();
    final appealsCount = (account['appeals_count'] as num?)?.toInt() ?? 0;
    final extraPhonesCount =
        (account['extra_phones_count'] as num?)?.toInt() ?? 0;
    final otherResidentsRaw = (account['possible_other_residents'] as List?) ?? const [];
    final otherResidentsNames = otherResidentsRaw
        .whereType<Map>()
        .map((e) => (e['fio'] ?? '').toString().trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final canUpdateAccount = ref
        .watch(permissionStateProvider)
        .hasPermission(PermissionKey.accountUpdate);
    final resident = account['resident'] as Map<String, dynamic>?;
    final conflict = account[offlineAccountConflictField] as int?;
    final isPending = account[offlinePendingField] == true && conflict == null;
    final residentBlocked = resident?['is_blocked'] == true;
    final residentColor = residentBlocked ? AppTheme.red(context) : AppTheme.green(context);
    final legalCase = LegalCaseSummary.tryFromDynamic(account['legal_case']);
    final hasCourtDecision = account['has_court_decision'] == true;
    final isActiveDecision =
        (legalCase?.isActiveCourtDecision ?? false) ||
        (legalCase == null && hasCourtDecision);
    final hasVisibleLegalBadge =
        isActiveDecision || (legalCase != null && legalCase.isInWork);
    final canReadLegal = ref
        .watch(permissionStateProvider)
        .hasPermission(PermissionKey.legalCaseRead);

    final compact = MediaQuery.sizeOf(context).width < 640;
    final actionSession = TenantService.sessionGeneration;
    final canDeleteAccount = ref.watch(permissionStateProvider).hasPermission(PermissionKey.accountDelete);
    final actions = <IconButton>[
      // Полное 360° досье по Л/С (жалобы, оплаты, действия)
      if (accountId != null)
        IconButton(
          key: Key('account_dossier_360_$accountId'),
          icon: Icon(
            Icons.person_search_rounded,
            size: 20,
            color: appealsCount > 0
                ? AppTheme.orange(context)
                : AppTheme.accent(context),
          ),
          tooltip: 'Досье 360° (жалобы ГИС, оплаты, действия)',
          onPressed: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => AccountDossier360Screen(
                  accountId: accountId,
                  accountTitle: premiseTitle ?? 'Л/С $accountNumber · $fio',
                ),
              ),
            );
            if (mounted) _loadAccounts();
          },
        ),
      // Судебно-претензионная работа по ЛС
      if (canReadLegal && accountId != null)
        IconButton(
          key: Key('legal_case_account_$accountId'),
          icon: Icon(
            Icons.gavel_rounded,
            size: 19,
            color: isActiveDecision
                ? AppTheme.red(context)
                : (legalCase?.isInWork ?? false)
                    ? AppTheme.systemPurple
                    : cs.onSurface.withAlpha(140),
          ),
          tooltip: 'Судебное дело',
          onPressed: () => _openLegalCase(account),
        ),
      // Явная кнопка редактирования ЛС (на десктопе и мобильных, не только свайп)
      if (ref.watch(permissionStateProvider).hasPermission(PermissionKey.accountUpdate))
        IconButton(
          key: accountId != null ? Key('edit_account_$accountId') : null,
          icon: Icon(Icons.edit_outlined, size: 19, color: AppTheme.accent(context)),
          tooltip: 'Редактировать лицевой счёт',
          onPressed: () => _editAccount(account),
        ),
      // Правка данных ГИС ЖКХ по этому лицевому счёту: ЕЛС, СНИЛС,
      // площади и прочее из шаблона импорта ЛС.
      IconButton(
        icon: const Icon(Icons.account_balance_outlined,
            size: 19, color: Colors.teal),
        tooltip: 'Данные ГИС ЖКХ',
        onPressed: () => _openGis(account),
      ),
      // Свайп недоступен с частью мышей и при видеоповторе iPhone.
      // Используем то же подтверждение, что и у жеста, включая проверку прав.
      if (!_selectMode && canDeleteAccount && accountId != null && accountId != 0)
        IconButton(
          key: Key('delete_account_$accountId'),
          icon: Icon(Icons.delete_outline_rounded, size: 19, color: AppTheme.red(context)),
          tooltip: accountId < 0 ? 'Отменить создание лицевого счёта' : 'Удалить лицевой счёт',
          onPressed: () async {
            if (!mounted || _selectMode || actionSession != TenantService.sessionGeneration) return;
            if (!ref.read(permissionStateProvider).hasPermission(PermissionKey.accountDelete)) {
              _toast('Нет права на удаление лицевых счетов', AppTheme.red(context));
              return;
            }
            if (!_filteredAccounts.contains(account)) {
              _toast('Список обновился. Выберите счёт заново.', AppTheme.orange(context));
              return;
            }
            await _confirmDelete(account);
          },
        ),
    ];
    return IosGlassCard(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(14),
      onTap: () {
        if (accountId != null) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PaymentDocumentsScreen(
                accountId: accountId,
                accountNumber: accountNumber,
                fio: fio,
              ),
            ),
          );
        }
      },
      child: Row(
        children: [
          // Иконка
          if (!compact && isPending)
            Tooltip(
              message: 'Ожидает синхронизации',
              child: IosSquircleIcon(
                icon: Icons.cloud_upload_rounded,
                color: AppTheme.orange(context),
                size: 42,
              ),
            )
          else if (!compact)
            IosSquircleIcon(
              icon: Icons.receipt_long_rounded,
              color: AppTheme.accent(context),
              size: 42,
            ),
          if (!compact) const SizedBox(width: 12),
          // Инфо
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (conflict != null)
                  TextButton.icon(
                    key: Key('account_conflict_$accountId'),
                    onPressed: !canUpdateAccount ? null : () async {
                      final repo = ref.read(syncRepositoryProvider);
                      final row = await repo.getPendingChangeById(conflict);
                      if (!mounted || row == null || row.syncStatus != 'conflict' ||
                          row.entityId != accountId || !identical(repo, ref.read(syncRepositoryProvider))) {
                        return;
                      }
                      if (await retryWithConflictReview(context, ref, row) && mounted &&
                          identical(repo, ref.read(syncRepositoryProvider))) {
                        await ref.read(syncWorkerProvider).syncPending();
                      }
                    },
                    icon: Icon(Icons.call_split_rounded, color: AppTheme.orange(context), size: 18),
                    label: const Text('Конфликт · Сравнить правки'),
                  ),
                Row(
                  children: [
                    if (compact && isPending)
                      Icon(Icons.cloud_upload_rounded,
                          color: AppTheme.orange(context), size: 18,
                          semanticLabel: 'Ожидает синхронизации'),
                    Expanded(
                      child: Text(
                        showPremiseFirst ? premiseTitle : fio,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
                        overflow: compact || showPremiseFirst ? TextOverflow.visible : TextOverflow.ellipsis,
                      ),
                    ),
                    if (compact && !_selectMode)
                      PopupMenuButton<VoidCallback>(
                        tooltip: premiseTitle == null ? 'Действия с Л/С $accountNumber' : 'Действия · $premiseTitle',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                        iconSize: 20,
                        icon: const Icon(Icons.more_horiz_rounded),
                        onSelected: (action) => action(),
                        itemBuilder: (_) => [
                          for (final button in actions)
                            PopupMenuItem<VoidCallback>(
                              key: button.key,
                              value: button.onPressed,
                              child: ListTile(
                                leading: button.icon,
                                contentPadding: EdgeInsets.zero,
                                title: Text(button.tooltip!),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                if (premiseTitle != null) ...[
                  if (!showPremiseFirst) Text(premiseTitle, style: const TextStyle(fontSize: 13)),
                  if (jku.isNotEmpty) Text('ЖКУ: $jku', style: const TextStyle(fontSize: 12)),
                ] else if (compact) ...[
                  Text(
                    'Л/С: $accountNumber',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  if (jku.isNotEmpty) Text('ЖКУ: $jku', style: const TextStyle(fontSize: 12)),
                ] else
                  Text(
                    'Л/С: $accountNumber${jku.isNotEmpty ? '  •  ЖКУ: $jku' : ''}',
                    style: TextStyle(fontSize: 11.5, color: cs.onSurface.withAlpha(145)),
                    overflow: TextOverflow.ellipsis,
                  ),
                if (address.isNotEmpty || area != null)
                  Text(
                    '${address.isNotEmpty ? address : ''}${area != null ? '${address.isNotEmpty ? '  •  ' : ''}${_formatArea(area)} м²' : ''}',
                    style: TextStyle(fontSize: compact ? 13 : 11.5, color: cs.onSurface.withAlpha(165)),
                    overflow: compact ? TextOverflow.visible : TextOverflow.ellipsis,
                  ),
                // Подъезд, помещение и ЕЛС — прямо в карточке: по
                // ним видно, что ещё не заполнено перед выгрузкой в
                // портал. Раньше это приходилось открывать по
                // одному счёту.
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _gisChip(
                        'подъезд',
                        (account['gis_entrance_number'] ?? '').toString(),
                      ),
                      _gisChip(
                        'пом.',
                        (account['gis_premises_number'] ?? '').toString(),
                      ),
                      _gisChip(
                        'ЕЛС',
                        (account['gis_els'] ?? '').toString(),
                      ),
                    ],
                  ),
                ),
                if (source != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(source, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                  ),
                if (premiseTitle == null && premiseUid.isNotEmpty)
                  Text('ГИС № помещения $premiseUid',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                PropertyNote(account['notes']),
                if (cadastral.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Кадастр: $cadastral',
                      style: const TextStyle(fontSize: 11, color: Colors.teal),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                if (hasVisibleLegalBadge)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: LegalCaseStatusBadge(
                        legalCase: legalCase,
                        hasCourtDecisionFallback: hasCourtDecision,
                        compact: true,
                        onTap: canReadLegal && accountId != null
                            ? () => _openLegalCase(account)
                            : null,
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
                // Жилец + телефон Л/С для WhatsApp
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (resident != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: residentColor.withAlpha(isDark ? 36 : 22),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: residentColor.withAlpha(isDark ? 70 : 45),
                            width: 0.7,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              residentBlocked ? Icons.person_off_rounded : Icons.person_rounded,
                              size: 12,
                              color: residentColor,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                '${resident['full_name'] ?? resident['username'] ?? 'Жилец'}${resident['phone_number'] != null && resident['phone_number'].toString().isNotEmpty ? '  📱${resident['phone_number']}' : ''}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: residentColor,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      IosStatusPill(
                        label: 'Нет жильца',
                        icon: Icons.person_outline_rounded,
                        color: isDark
                            ? AppTheme.orange(context)
                            : const Color(0xFFC46200),
                      ),
                    if (accountId != null && (accountPhone.isNotEmpty || extraPhonesCount > 0 || canUpdateAccount))
                      Builder(
                        builder: (ctx) {
                          final phoneBase = accountPhone.isNotEmpty
                              ? const Color(0xFF25D366)
                              : AppTheme.accent(ctx);
                          final phoneText = accountPhone.isNotEmpty
                              ? (isDark
                                  ? const Color(0xFF34E27A)
                                  : const Color(0xFF1B7F3A))
                              : (isDark
                                  ? const Color(0xFF54A8FF)
                                  : AppTheme.accent(ctx));
                          return InkWell(
                            key: Key('phone_account_$accountId'),
                            onTap: canUpdateAccount
                                ? () => _editAccountPhone(account)
                                : null,
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: phoneBase.withAlpha(isDark ? 36 : 20),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: phoneBase.withAlpha(isDark ? 82 : 55),
                                  width: 0.7,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    accountPhone.isNotEmpty
                                        ? Icons.phone_rounded
                                        : Icons.add_call,
                                    size: 12.5,
                                    color: phoneText,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      accountPhone.isNotEmpty
                                          ? '${formatRuPhoneDisplay(accountPhone)}${extraPhonesCount > 0 ? ' +$extraPhonesCount' : ''}'
                                          : (extraPhonesCount > 0
                                              ? 'Доп. ном.: $extraPhonesCount'
                                              : '+ Телефон'),
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: phoneText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    if (appealsCount > 0 && accountId != null)
                      InkWell(
                        key: Key('appeals_badge_account_$accountId'),
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AccountDossier360Screen(
                                accountId: accountId,
                                accountTitle: premiseTitle ?? 'Л/С $accountNumber · $fio',
                                initialTab: 1,
                              ),
                            ),
                          );
                          if (mounted) _loadAccounts();
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: IosStatusPill(
                          label: 'Жалоб ГИС: $appealsCount',
                          icon: Icons.report_problem_outlined,
                          color: appealsCount >= 3
                              ? AppTheme.red(context)
                              : AppTheme.orange(context),
                        ),
                      ),
                    if (otherResidentsNames.isNotEmpty && accountId != null)
                      InkWell(
                        key: Key('other_resident_badge_account_$accountId'),
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AccountDossier360Screen(
                                accountId: accountId,
                                accountTitle: premiseTitle ?? 'Л/С $accountNumber · $fio',
                                initialTab: 0,
                              ),
                            ),
                          );
                          if (mounted) _loadAccounts();
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: IosStatusPill(
                          label: otherResidentsNames.length == 1
                              ? 'Другой жилец?: ${otherResidentsNames.first}'
                              : 'Другие жильцы?: ${otherResidentsNames.length}',
                          icon: Icons.person_add_alt_1_rounded,
                          color: AppTheme.orange(context),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (!compact) ...[
            Wrap(alignment: WrapAlignment.end, children: actions),
          Icon(Icons.chevron_right_rounded, color: cs.onSurface.withAlpha(90), size: 20),
          ],
        ],
      ),
    );
  }

  Future<void> _editAccountPhone(Map<String, dynamic> account) async {
    final accountId = account['id'] as int?;
    if (accountId == null) return;
    final res = await showAccountPhoneDialog(
      context: context,
      ref: ref,
      accountId: accountId,
      currentPhone: account['phone']?.toString(),
      accountLabel:
          gisPremiseRowTitle(account) ?? 'Л/С ${account['account_number'] ?? '-'} · ${account['fio'] ?? ''}',
    );
    if (res == null || !mounted) return;
    if (res.extraPhonesChanged) {
      await _loadAccounts(silent: true);
      if (mounted) _toast('Телефоны обновлены', AppTheme.green(context));
      return;
    }
    setState(() {
      account['phone'] = res.phone;
    });
    _toast(
      res.phone != null && res.phone!.isNotEmpty
          ? 'Телефон сохранён: ${res.phoneDisplay ?? res.phone}'
          : 'Телефон удалён',
      AppTheme.green(context),
    );
  }

  Future<void> _editAccount(Map<String, dynamic> account) async {
    try {
      final normalized = Map<String, dynamic>.from(account);
      normalized['created_at'] ??=
          normalized['updated_at'] ?? DateTime.now().toUtc().toIso8601String();
      final model = AccountResponse.fromJson(normalized);
      final targetLocId = model.locationId ?? widget.locationId ?? 0;
      final targetLocName = _locationName.isNotEmpty
          ? _locationName
          : (account['location_name']?.toString() ?? '');
      final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => AccountFormScreen(
            account: model,
            locationId: targetLocId,
            locationName: targetLocName.isNotEmpty ? targetLocName : null,
          ),
        ),
      );
      if (changed == true) await _loadAccounts();
    } catch (e) {
      if (mounted) _toast('Не удалось открыть счёт: $e', AppTheme.red(context));
    }
  }

  Future<void> _bulkCreate() async {
    final locId = widget.locationId;
    if (locId == null) return;
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => OfflineGuard(
          feature: 'Массовое создание ЛС',
          child: AccountsBulkScreen(
            locationId: locId,
            locationName: _locationName,
          ),
        ),
      ),
    );
    // Экран генерации не возвращает true, но счета могли появиться —
    // перечитываем список всегда.
    if (mounted) await _loadAccounts();
  }

  Future<void> _createAccount() async {
    int? targetLocId = widget.locationId;
    String? targetLocName = _locationName.isNotEmpty ? _locationName : null;

    if (targetLocId == null) {
      final picked = await _pickLocationForNewAccount();
      if (picked == null || !mounted) return;
      targetLocId = picked.$1;
      targetLocName = picked.$2;
    }

    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AccountFormScreen(
          locationId: targetLocId!,
          locationName: targetLocName,
        ),
      ),
    );
    if (changed == true) await _loadAccounts();
  }

  Future<(int, String)?> _pickLocationForNewAccount() async {
    final picked = await pickActiveHouse(context);
    return picked == null ? null : (picked['id'] as int, picked['name'] as String);
  }

  /// Удаление с подтверждением: вместе со счётом уходят его платёжные
  /// документы и история операций, восстановить это из интерфейса нельзя.
  Future<bool> _confirmDelete(Map<String, dynamic> account) async {
    final id = account['id'] as int?;
    if (id == null || id == 0) return false;
    final session = TenantService.sessionGeneration;
    final accounts = ref.read(offlineAccountsProvider);
    final version = deletionVersionOf(account);
    bool current() => session == TenantService.sessionGeneration &&
        identical(accounts, ref.read(offlineAccountsProvider));

    try {
      final creation = id < 0 ? await accounts.creationSnapshot(id) : null;
      if (!mounted || !current()) return false;
      if (id < 0 && (creation == null || !creation.isUnsentAccountCreation)) {
        final result = creation == null
            ? AccountDeleteResult.changed
            : AccountDeleteResult.awaitingConfirmation;
        _toast(result.message, AppTheme.orange(context));
        if (creation == null) await _loadAccounts();
        return false;
      }

      if (id > 0 && version == null) {
        _toast('Обновите лицевой счёт и проверьте его перед удалением.', AppTheme.orange(context));
        await _loadAccounts();
        return false;
      }
      if (id > 0 && (account[offlinePendingField] == true || account[offlineAccountConflictField] != null)) {
        _toast(AccountDeleteResult.hasDependents.message, AppTheme.orange(context));
        return false;
      }
      final details = creation == null ? account : SyncRepository.decodePayload(creation);
      final number = gisPremiseRowTitle(details) ?? details['account_number'] ?? '—';
      final fio = details['fio'] ?? 'без имени';
      final confirmed = await showIosConfirmDialog(
        context,
        title: id < 0 ? 'Отменить создание лицевого счёта?' : 'Удалить лицевой счёт?',
        message: id < 0
            ? '$number · $fio\n\nДо начала отправки можно удалить локальную запись.'
            : '$number · $fio\n\nВместе со счётом удалятся его начисления и история операций '
                'кассира. Отменить это из приложения нельзя.',
        confirmLabel: id < 0 ? 'Отменить создание' : 'Удалить',
        cancelLabel: id < 0 ? 'Оставить' : 'Отмена',
        isDestructive: true,
        icon: Icons.delete_outline_rounded,
      );
      if (!confirmed || !mounted || !current()) return false;
      if (!ref.read(permissionStateProvider).hasPermission(PermissionKey.accountDelete)) {
        _toast('Нет права на удаление лицевых счетов', AppTheme.red(context));
        return false;
      }
      if (!_readerActive) return false;
      if (creation != null) {
        final result = await accounts.delete(id, expectedCreation: creation);
        if (!mounted || !current()) return false;
        final cancelled = result == AccountDeleteResult.cancelled;
        _toast(result.message, cancelled ? AppTheme.green(context) : AppTheme.orange(context));
        if (cancelled || result == AccountDeleteResult.changed) await _loadAccounts();
        return false;
      }
      final visible = _sourceRows.where((row) => row['id'] == id).firstOrNull;
      if (version == null || visible == null || deletionVersionOf(visible) != version ||
          visible[offlinePendingField] == true || visible[offlineAccountConflictField] != null) {
        _toast(AccountDeleteResult.changed.message, AppTheme.orange(context));
        return false;
      }
      AccountDeleteResult? queued;
      final outcome = await offlineAwareWrite(
        preferQueue: true,
        isOffline: ref.read(isOfflineProvider),
        canEditOffline: ref.read(canEditOfflineProvider),
        online: () => ref.read(locationServiceProvider).deleteAccount(id, ifUnmodifiedSince: version),
        offline: () async {
          queued = await accounts.delete(id, baseVersion: version);
        },
      );
      if (queued != null && queued != AccountDeleteResult.queued) {
        if (mounted && current()) _toast(queued!.message, AppTheme.orange(context));
        return false;
      }
      if (mounted && current()) {
        _toast(
          outcome == WriteOutcome.queued
              ? AccountDeleteResult.queued.message
              : 'Лицевой счёт удалён',
          outcome == WriteOutcome.queued
              ? AppTheme.orange(context)
              : AppTheme.green(context),
        );
        await _loadAccounts();
      }
      // false: список уже перезагружен, Dismissible не должен сам убирать
      // карточку — иначе индексы разъедутся с новыми данными.
      return false;
    } catch (e) {
      if (!mounted || !current()) return false;
      if (e is DioException && const {409, 412}.contains(e.response?.statusCode)) {
        _toast(AccountDeleteResult.changed.message, AppTheme.orange(context));
        await _loadAccounts();
      } else {
        _toast(_deleteErrorText(e), AppTheme.red(context));
      }
      return false;
    }
  }

  String _deleteErrorText(Object e) {
    if (e is OfflineWriteNotPermitted) return offlineNotPermittedMessage;
    if (e is DioException) {
      final data = e.response?.data;
      String? detail;
      if (data is Map) detail = data['detail']?.toString();
      if (detail != null && detail.startsWith('permission_denied')) {
        return 'Нет права на удаление лицевых счетов';
      }
      return detail ?? e.message ?? 'Ошибка сети';
    }
    return 'Не удалось удалить: $e';
  }

  void _toast(String text, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), backgroundColor: color),
    );
  }

  /// Экран правит поля ГИС, поэтому ему нужна типизированная модель.
  /// Список приходит сырыми Map, собираем AccountResponse из той же JSON.
  Future<void> _openGis(Map<String, dynamic> account) async {
    try {
      final normalized = Map<String, dynamic>.from(account);
      normalized['created_at'] ??=
          normalized['updated_at'] ?? DateTime.now().toUtc().toIso8601String();
      final model = AccountResponse.fromJson(normalized);
      final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => AccountGisScreen(account: model)),
      );
      if (changed == true) await _loadAccounts();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Не удалось открыть данные ГИС: $e'),
          backgroundColor: AppTheme.red(context),
        ),
      );
    }
  }
}

/// Горизонтальная лента фильтров со стандартной прокруткой и тонким
/// индикатором снизу без наложения на текст.
class _FilterChipsStrip extends StatefulWidget {
  final List<Widget> children;

  const _FilterChipsStrip({required this.children});

  @override
  State<_FilterChipsStrip> createState() => _FilterChipsStripState();
}

class _FilterChipsStripState extends State<_FilterChipsStrip> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return RawScrollbar(
      controller: _controller,
      thumbVisibility: true,
      thickness: 3,
      radius: const Radius.circular(2),
      mainAxisMargin: 16,
      crossAxisMargin: 1,
      thumbColor: onSurface.withAlpha(64),
      child: SingleChildScrollView(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 2, 10, 9),
        child: Row(children: widget.children),
      ),
    );
  }
}

/// Форматирует площадь без потери сотых (`48.75` → `48,75`, `50.0` → `50`, `48.5` → `48,5`).
String _formatArea(double value) {
  final fixed = value.toStringAsFixed(2);
  final trimmed = fixed.replaceFirst(RegExp(r'\.?0+$'), '');
  return trimmed.replaceAll('.', ',');
}
