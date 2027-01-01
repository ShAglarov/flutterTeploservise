import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../finance/advances/api.dart';
import '../finance/advances/assist_links.dart';
import '../models/boiler_house_models.dart';
import '../models/location_models.dart';
import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../providers/map_providers.dart';
import '../services/base_api_service.dart';
import '../services/offline_cache_interceptor.dart';
import '../services/permission_service.dart';
import '../services/realtime_event_bus.dart';
import '../services/tenant_service.dart';
import '../utils/directory_search.dart';
import '../utils/incident_search.dart';
import '../widgets/offline_guard.dart';
import 'account_details_screen.dart';
import 'account_dossier_360_screen.dart';
import 'accountant_help_screen.dart';
import 'action_log_list_screen.dart';
import 'incident_detail_screen.dart';
import 'incident_list_screen.dart';
import 'incident_reports_screen.dart';
import 'meters/meter_detail_screen.dart';
import 'payment_documents_screen.dart';
import 'profile_screen.dart';
import 'settings/settings_catalog.dart';
import 'settings_screen.dart';

typedef _Open = void Function(BuildContext host);

/// Called after the result sheet (or report) pops. The route underneath
/// may still be a form, and starting a second editor would erase its draft.
bool canUseMapFromPalette(BuildContext mapContext, {required bool editing}) {
  if (!mapContext.mounted) return false;
  final visible = ModalRoute.of(mapContext)?.isCurrent == true;
  if (visible && !editing) return true;
  ScaffoldMessenger.of(mapContext).showSnackBar(
    SnackBar(
      content: Text(
        visible
            ? 'Сначала завершите редактирование на карте.'
            : 'Вернитесь на карту и повторите действие через быстрый поиск.',
      ),
    ),
  );
  return false;
}

/// The map remains mounted below other routes. Push on its navigator so
/// returning to the previous form preserves drafts and scroll position.
Future<void> showOperatorPalette(
  BuildContext context,
  WidgetRef ref, {
  required ValueChanged<SavedLocationResponse> onHouse,
  required ValueChanged<BoilerHouseResponse> onBoiler,
  required ValueChanged<int> onFocusSegment,
}) async {
  final session = TenantService.sessionGeneration;
  final identity = ref.read(offlineIdentityProvider);
  final rights = ref.read(permissionStateProvider);
  final function = ref.read(currentOrganizationFunctionProvider);
  final open = await showDialog<_Open>(
    context: context,
    routeSettings: const RouteSettings(name: '/commands'),
    builder: (_) => Consumer(
      builder: (context, ref, _) {
        if (ref.watch(tenantSessionProvider) != session ||
            ref.watch(offlineIdentityProvider) != identity ||
            ref.watch(permissionStateProvider) != rights ||
            ref.watch(currentOrganizationFunctionProvider) != function) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted && ModalRoute.isCurrentOf(context) == true) {
              Navigator.of(context).pop();
            }
          });
          return const SizedBox.shrink();
        }
        return SettingsScreen(
          catalogBuilder: (categories) => _Palette(
            categories: categories,
            advances: advanceMenu(ref),
            rights: rights,
            hasRso: function.hasRso,
            onHouse: onHouse,
            onBoiler: onBoiler,
            onFocusSegment: onFocusSegment,
          ),
        );
      },
    ),
  );
  if (open != null &&
      context.mounted &&
      TenantService.sessionGeneration == session &&
      ref.read(offlineIdentityProvider) == identity &&
      ref.read(permissionStateProvider) == rights &&
      ref.read(currentOrganizationFunctionProvider) == function) {
    open(context);
  }
}

class _Result {
  const _Result(this.title, this.subtitle, this.icon, this.open, {this.target});
  _Result.page(
    String title,
    String subtitle,
    IconData icon,
    Widget page, {
    (String, int)? target,
  }) : this(title, subtitle, icon, (host) {
         Navigator.of(host).push(MaterialPageRoute(builder: (_) => page));
       }, target: target);

  final (String, int)? target;
  final String title;
  final String subtitle;
  final IconData icon;
  final _Open open;
}

class _Palette extends ConsumerStatefulWidget {
  const _Palette({
    required this.categories,
    required this.advances,
    required this.rights,
    required this.hasRso,
    required this.onHouse,
    required this.onBoiler,
    required this.onFocusSegment,
  });

  final List<SettingsCategory> categories;
  final Set<String> advances;
  final PermissionSnapshot rights;
  final bool hasRso;
  final ValueChanged<SavedLocationResponse> onHouse;
  final ValueChanged<BoilerHouseResponse> onBoiler;
  final ValueChanged<int> onFocusSegment;

  @override
  ConsumerState<_Palette> createState() => _PaletteState();
}

class _PaletteState extends ConsumerState<_Palette> {
  final _list = ScrollController();
  late final _focus = FocusNode(onKeyEvent: _handleKey);
  final _results = <_Result>[];
  final _missing = <String, String>{};
  final _requests = <String, CancelToken>{};
  final _deleted = <(String, int)>{};
  final _dirty = <String>{};
  final _refreshing = <String>{};
  final _waiting = <String, RealtimeDomainEvent>{};
  late final StreamSubscription<RealtimeDomainEvent> _events, _commits;
  ProviderSubscription<MapDataState>? _map;
  late final int _session;
  late final OfflineIdentity _identity;
  late final int? _org;
  ModalRoute<dynamic>? _route;
  int _selected = 0;
  Timer? _timer;
  String _query = '';

  bool get _pending => _timer != null || _requests.isNotEmpty;
  bool get _current =>
      mounted &&
      _session == TenantService.sessionGeneration &&
      ref.read(offlineIdentityProvider) == _identity &&
      ref.read(currentOrganizationProvider) == _org &&
      ref.read(permissionStateProvider) == widget.rights &&
      ref.read(currentOrganizationFunctionProvider).hasRso == widget.hasRso;

  @override
  void didUpdateWidget(_Palette oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!setEquals(oldWidget.advances, widget.advances)) {
      _search(_query, resetScroll: false);
    }
  }

  @override
  void initState() {
    super.initState();
    _session = TenantService.sessionGeneration;
    _identity = ref.read(offlineIdentityProvider);
    _org = ref.read(currentOrganizationProvider);
    _results.addAll(_menu(''));
    final bus = ref.read(realtimeEventBusProvider);
    _events = bus.remoteEvents.listen(_changed);
    _commits = bus.all.listen(_committed);
    ref.listenManual(isOfflineProvider, (wasOffline, offline) {
      if (wasOffline == true && !offline) _queue(_missing.keys.toSet());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    if (_route?.isCurrent == true) {
      _schedule();
    } else {
      _timer?.cancel();
      _timer = null;
      _dirty.addAll(_requests.keys);
      _cancelAll();
    }
  }

  void _cancelAll() {
    for (final token in _requests.values) {
      token.cancel();
    }
    _requests.clear();
    _refreshing.clear();
  }

  @override
  void dispose() {
    _events.cancel();
    _commits.cancel();
    _map?.close();
    _timer?.cancel();
    _cancelAll();
    _focus.dispose();
    _list.dispose();
    super.dispose();
  }

  Iterable<_Result> _menu(String query) sync* {
    bool matches(String title) =>
        query.isEmpty || normalizeSettingsQuery(title).contains(query);
    if (matches('Настройки')) {
      yield _Result.page(
        'Настройки',
        'Все разделы',
        Icons.settings_outlined,
        const SettingsScreen(),
      );
    }
    if (matches('Журнал действий код запроса поддержка') &&
        widget.rights.hasPermission(PermissionKey.actionLogRead)) {
      yield _Result.page(
        'Журнал действий',
        'Поиск по коду запроса',
        Icons.assignment_outlined,
        const ActionLogListScreen(),
      );
    }
    if (matches('Журнал инцидентов аварии обращения ГИС') &&
        widget.rights.hasPermission(PermissionKey.incidentRead)) {
      yield _Result.page(
        'Журнал инцидентов',
        'Заявки и аварии',
        Icons.article_outlined,
        const IncidentListScreen(),
      );
    }
    if (matches('Профиль')) {
      yield _Result.page(
        'Профиль',
        'Учётная запись',
        Icons.person_outline,
        const ProfileScreen(),
      );
    }
    if (matches('Отчёты по инцидентам') &&
        widget.rights.hasPermission(PermissionKey.reportRead)) {
      yield _Result.page(
        'Отчёты по инцидентам',
        'Отчёты',
        Icons.assessment_outlined,
        OfflineGuard(
          feature: 'Отчёты по инцидентам',
          child: IncidentReportsScreen(onFocusSegment: widget.onFocusSegment),
        ),
      );
    }
    for (final category in widget.categories) {
      if (matches(category.title)) {
        yield _Result.page(
          category.title,
          category.shortSummary,
          category.icon,
          SettingsScreen(standaloneCategoryId: category.id),
        );
      }
    }
    for (final match in searchSettingsCatalog(widget.categories, query)) {
      final entry = match.entry;
      if (entry.isDestructive) continue;
      // For switches and service actions, navigate to the section.
      // Never execute onTap from a text match.
      final navigate = entry.navigation;
      if (navigate != null) {
        yield _Result(entry.title, match.breadcrumb, entry.icon, navigate);
        continue;
      }
      yield _Result.page(
        entry.title,
        match.breadcrumb,
        entry.icon,
        entry.id == 'accountant_help'
            ? const AccountantHelpScreen()
            : SettingsScreen(
                standaloneCategoryId: match.category.id,
                highlightedEntryId: entry.id,
              ),
      );
    }
  }

  _Result _house(SavedLocationResponse house) => _Result(
    house.name,
    'Дом',
    Icons.home_work_outlined,
    (_) => widget.onHouse(house),
    target: ('saved_location', house.id),
  );

  Iterable<_Result> _local(
    String query,
    MapDataState data,
    Set<String> sources,
  ) sync* {
    if (sources.contains('incident')) {
      final exact = int.tryParse(query.replaceFirst(RegExp(r'^№\s*'), ''));
      final textSearch = IncidentTextSearch(query);
      final incidents = data.incidents;
      for (final i in [
        if (exact != null) ...incidents.where((i) => i.id == exact),
        ...incidents
            .where((i) => i.id != exact && textSearch.matches(i))
            .take(6),
      ]) {
        yield _Result.page(
          '№${i.id} · ${i.title ?? i.gisAppealNumber ?? "Инцидент"}',
          i.journalStatusTitle ?? 'Инцидент',
          Icons.warning_amber_rounded,
          IncidentDetailScreen(incidentId: i.id),
          target: ('incident', i.id),
        );
      }
    }
    if (sources.contains('boiler_house')) {
      final found = data.boilerHouses.where(
        (b) =>
            '${b.id}' == query ||
            normalizeSettingsQuery(
              '${b.address} ${b.siteNumber ?? ""}',
            ).contains(query),
      );
      for (final b in found.take(6)) {
        yield _Result(
          b.address,
          'Котельная №${b.id}',
          Icons.whatshot_outlined,
          (_) => widget.onBoiler(b),
          target: ('boiler_house', b.id),
        );
      }
    }
    if (sources.contains('saved_location') && !_remoteHouses(data)) {
      for (final house in AddressSearchQuery(
        query,
      ).houses(data.locations).take(6)) {
        yield _house(house);
      }
    }
  }

  Iterable<_Result> _accounts(Map row) sync* {
    final id = row['id'] as int;
    final number = row['account_number']?.toString() ?? '#$id';
    final fio = row['fio']?.toString();
    final address = accountAddress(
      row['location_name']?.toString(),
      row['address']?.toString(),
    );
    final description = [?fio, if (address.isNotEmpty) address].join(' · ');
    final title = 'ЛС $number';
    if (id <= 0) {
      // Не подменяем локальный идентификатор поиском по номеру ЛС.
      yield _Result(
        '$title · Ожидает синхронизации',
        description,
        Icons.cloud_upload_outlined,
        (host) => ScaffoldMessenger.of(host).showSnackBar(
          const SnackBar(
            content: Text(
              'Касса станет доступна после подтверждения ЛС сервером. Повторите поиск после синхронизации.',
            ),
          ),
        ),
        target: ('account', id),
      );
      return;
    }
    yield _Result.page(
      '$title · Касса',
      description,
      Icons.point_of_sale,
      PaymentDocumentsScreen(accountId: id, accountNumber: number, fio: fio),
      target: ('account', id),
    );
    yield _Result.page(
      '$title · Карточка',
      description,
      Icons.badge_outlined,
      AccountDetailsScreen.fromRow(
        accountId: id,
        accountTitle: title,
        row: row,
      ),
      target: ('account', id),
    );
    yield _Result.page(
      '$title · Досье 360°',
      description,
      Icons.person_search_outlined,
      AccountDossier360Screen(accountId: id, accountTitle: title),
      target: ('account', id),
    );
  }

  Set<String> get _sources {
    final can = widget.rights.hasPermission;
    return {
      if (can(PermissionKey.incidentRead)) 'incident',
      if (widget.hasRso && can(PermissionKey.boilerHouseRead)) 'boiler_house',
      if (can(PermissionKey.savedLocationRead)) 'saved_location',
      if (can(PermissionKey.accountRead)) 'account',
      if (can(PermissionKey.meterRead)) 'meter',
      if (canSearchAdvances(widget.advances)) 'advance',
    };
  }

  bool _remoteHouses(MapDataState map) =>
      map.directory != null || map.locations.isEmpty;

  // A committed hint can beat the next Drift frame. Local searches follow
  // that frame too, without repeating a large-directory request.
  void _mapChanged(MapDataState? old, MapDataState next) {
    if (old == null) return;
    final updated = {
      if (old.boilerHouses != next.boilerHouses) 'boiler_house',
      if (old.incidents != next.incidents) 'incident',
      if (_remoteHouses(old) != _remoteHouses(next) ||
          !_remoteHouses(next) && old.locations != next.locations)
        'saved_location',
    };
    for (final source in updated) {
      _waiting.remove(source);
    }
    _queue(updated);
  }

  bool _relevant(RealtimeDomainEvent event) =>
      _current &&
      normalizeSettingsQuery(_query).isNotEmpty &&
      (event.organizationId == null || event.organizationId == _org);

  static const _mapSources = {'saved_location', 'boiler_house', 'incident'};

  bool get _fromServer =>
      _sources.contains('saved_location') &&
      _map != null &&
      _remoteHouses(ref.read(mapDataProvider));

  // A priority hint precedes replication. Only a map update or the local
  // commit makes these rows safe to use again. An ordinary publish emits
  // both streams in the same turn, with the commit first.
  void _committed(RealtimeDomainEvent event) {
    if (!_relevant(event)) return;
    if (_mapSources.contains(event.entityType)) _trackDeletion(event);
    scheduleMicrotask(() {
      if (!_relevant(event)) return;
      final updated = <String>{};
      for (final source in _mapSources.where(event.matchesEntity)) {
        if (source == 'saved_location' && _fromServer) continue;
        final pending = _waiting[source];
        if (pending == null ||
            identical(pending, event) ||
            event.isSystemReload) {
          _waiting.remove(source);
          updated.add(source);
        }
      }
      _queue(updated);
    });
  }

  void _trackDeletion(RealtimeDomainEvent event) {
    if (event.action != RealtimeAction.delete &&
        event.action != RealtimeAction.create &&
        event.action != RealtimeAction.restore) {
      return;
    }
    final type = event.entityType;
    if (_sources.contains(type)) {
      final ids = {
        ?event.entityIdInt,
        ?int.tryParse(event.entityId ?? ''),
        for (final id in event.affectedIds ?? const []) ?int.tryParse('$id'),
      };
      if (event.action == RealtimeAction.delete) {
        _deleted.addAll(ids.map((id) => (type, id)));
        if (_results.any((r) => _deleted.contains(r.target))) {
          setState(
            () => _replace(type, _results.where((r) => r.target?.$1 == type)),
          );
        }
      } else {
        for (final id in ids) {
          _deleted.remove((type, id));
        }
      }
    }
  }

  void _changed(RealtimeDomainEvent event) {
    if (!_relevant(event)) return;
    _trackDeletion(event);
    final matches = event.matchesEntity;
    final remote = _fromServer;
    for (final source in _mapSources.intersection(_sources)) {
      if (matches(source) && !(source == 'saved_location' && remote)) {
        _waiting[source] = event;
      }
    }
    _queue({
      for (final source in _sources.difference(_mapSources))
        if (matches(source)) source,
      if (remote && (matches('saved_location') || matches('account')))
        'saved_location',
      if (matches('saved_location') ||
          matches('account_phone') ||
          matches('resident'))
        'account',
      if (matches('saved_location') ||
          matches('account') ||
          const {
            'meter_value',
            'meter_reading',
            'meter_settings',
            'meter_gis_batch',
          }.any(matches))
        'meter',
    });
  }

  void _search(String raw, {bool resetScroll = true}) {
    _query = raw;
    _timer?.cancel();
    _timer = null;
    _dirty.clear();
    _cancelAll();
    final query = normalizeSettingsQuery(raw);
    if (resetScroll && _list.hasClients) _list.jumpTo(0);
    setState(() {
      _selected = 0;
      _missing.clear();
      _results
        ..clear()
        ..addAll(_menu(query));
      if (query.isEmpty) {
        _waiting.clear();
        _map?.close();
        _map = null;
        return;
      }
      _dirty.addAll(_sources);
      _schedule(typing: true);
    });
  }

  void _queue(Set<String> changed) {
    if (!_current || normalizeSettingsQuery(_query).isEmpty) return;
    for (final source in changed.intersection(_sources)) {
      // Supersede the initial search once. During a live refresh, merge
      // any further hints into a single trailing request.
      if (!_refreshing.contains(source)) _requests.remove(source)?.cancel();
      _dirty.add(source);
    }
    _schedule();
  }

  void _schedule({bool typing = false}) {
    if (_dirty.difference(_refreshing).isEmpty ||
        _timer != null ||
        _route?.isCurrent != true) {
      return;
    }
    _timer = Timer(Duration(milliseconds: typing ? 220 : 90), () {
      _timer = null;
      if (!_current || _route?.isCurrent != true) return;
      final changed = _dirty.intersection(_sources).difference(_refreshing);
      _dirty.removeAll(changed);
      final query = normalizeSettingsQuery(_query);
      final raw = _query.trim();
      setState(() {
        if (changed.any(_mapSources.contains)) {
          _map ??= ref.listenManual(mapDataProvider, _mapChanged);
          final data = ref.read(mapDataProvider);
          final local = _local(query, data, changed).toList();
          for (final type in const [
            'incident',
            'boiler_house',
            'saved_location',
          ]) {
            if (!changed.contains(type)) continue;
            if (type == 'saved_location' && _remoteHouses(data)) {
              // A hint during initial typing predates the map subscription.
              // This GET is authoritative and does not wait for Drift.
              _waiting.remove(type);
              _lookup(
                type,
                'дома',
                '/locations/',
                {'q': raw, 'off_balance': 'exclude'},
                (row) => [
                  _house(
                    SavedLocationResponse.fromJson(
                      Map<String, dynamic>.from(row),
                    ),
                  ),
                ],
                !typing,
              );
            } else {
              _replace(type, local.where((r) => r.target?.$1 == type));
            }
          }
        }
        if (changed.contains('advance') && _canQueryAdvances(query)) {
          if (!typing) _refreshing.add('advance');
          _advanceLookup(query);
        }
        if (changed.contains('account')) {
          _lookup(
            'account',
            'ЛС',
            '/accounts/',
            {'search': raw},
            _accounts,
            !typing,
          );
        }
        if (changed.contains('meter')) {
          _lookup(
            'meter',
            'ПУ',
            '/meters/',
            {'q': raw},
            (row) => [
              _Result.page(
                'ПУ № ${row['serial_number']}',
                row['location_name']?.toString() ?? 'Прибор учёта',
                Icons.speed,
                MeterDetailScreen(meterId: row['id'] as int),
                target: ('meter', row['id'] as int),
              ),
            ],
            !typing,
          );
        }
      });
    });
  }

  // Replacing a source preserves both the position of other sources and
  // keyboard focus on the same action (an account has three destinations).
  void _replace(String source, Iterable<_Result> rows) {
    final selected = _selected >= 0
        ? _results.elementAtOrNull(_selected)
        : null;
    final seen = <((String, int)?, IconData)>{};
    final hits = rows
        .where(
          (r) => !_deleted.contains(r.target) && seen.add((r.target, r.icon)),
        )
        .toList();
    final first = _results.indexWhere((r) => r.target?.$1 == source);
    _results.removeWhere((r) => r.target?.$1 == source);
    _results.insertAll(first < 0 ? _results.length : first, hits);
    if (selected != null) {
      _selected = _results.indexWhere(
        (r) =>
            identical(r, selected) ||
            selected.target != null &&
                r.target == selected.target &&
                r.icon == selected.icon,
      );
    }
  }

  bool _accept(String source, CancelToken token) =>
      !token.isCancelled &&
      _current &&
      _route?.isCurrent == true &&
      _sources.contains(source) &&
      identical(_requests[source], token);

  void _finish(String source, CancelToken token) {
    if (!_accept(source, token)) return;
    setState(() {
      _requests.remove(source);
      _refreshing.remove(source);
      _schedule();
    });
  }

  // The advance assistant treats seven consecutive digits (including common
  // separators) as private. Keep account numbers out of this parallel search
  // while preserving its exact purchase-number exception.
  static final _privateNumber = RegExp(r'\d(?:[\s().+/-]*\d){6}');
  static final _purchaseNumber = RegExp(r'^(?:№\s*)?(?:зп-)?\d{4}-\d{6}$');

  bool _canQueryAdvances(String query) =>
      query.length <= 120 &&
      (query.length >= 3 || int.tryParse(query) != null) &&
      (!_privateNumber.hasMatch(query) || _purchaseNumber.hasMatch(query));

  Future<void> _advanceLookup(String query) async {
    const source = 'advance';
    final token = _requests[source] = CancelToken();
    try {
      final data = await ref.read(advanceApiProvider).post('/assist/query', {
        'mode': 'search',
        'text': query,
        'limit': 6,
      });
      if (!_accept(source, token)) return;
      if (data['organization_id'] != _org) {
        _replace(source, const []);
        return;
      }
      if (_dirty.contains(source)) return;
      final rows = (data['items'] as List).whereType<Map>();
      setState(() {
        _missing.remove(source);
        _replace(source, [
          for (final row in rows)
            if (row['purchase_id'] case final int id when id > 0)
              _Result(
                row['title'],
                'Подотчёт · ${row['hint']}',
                Icons.request_quote_outlined,
                (host) => Navigator.pushNamed(
                  host,
                  '$advancePath/$id',
                  arguments: {'organization_id': _org},
                ),
                target: (source, id),
              ),
        ]);
      });
    } catch (error) {
      if (!_accept(source, token)) return;
      _replace(source, const []);
      if (error is AdvanceException && error.statusCode == 422) return;
      _missing[source] = 'подотчёт';
    } finally {
      _finish(source, token);
    }
  }

  Future<void> _lookup(
    String source,
    String name,
    String path,
    Map<String, dynamic> filter,
    Iterable<_Result> Function(Map) parse,
    bool live,
  ) async {
    if (live) _refreshing.add(source);
    final token = _requests[source] = CancelToken();
    try {
      final response = await ref
          .read(dioProvider)
          .get(
            path,
            queryParameters: {...filter, 'limit': 6},
            options: live && !ref.read(isOfflineProvider)
                ? Options(extra: const {offlineBypassExtraKey: true})
                : null,
            cancelToken: token,
          );
      if (!_accept(source, token) || _dirty.contains(source)) return;
      final data = response.data;
      final rows = (data is Map ? data['items'] : data) as List;
      final hits = rows.whereType<Map>().take(6).expand(parse).toList();
      setState(() {
        _missing.remove(source);
        _replace(source, hits);
      });
    } catch (_) {
      if (_accept(source, token)) {
        _missing[source] = name;
        _replace(source, const []);
      }
    } finally {
      _finish(source, token);
    }
  }

  double get _extent => 30 + MediaQuery.textScalerOf(context).scale(38);

  void _choose(int index, [_Result? tapped]) {
    if (!_current ||
        _route?.isCurrent != true ||
        index < 0 ||
        index >= _results.length) {
      return;
    }
    final row = _results[index];
    if (tapped != null && !identical(tapped, row)) return;
    final source = row.target?.$1;
    if (source != null && !_sources.contains(source) ||
        _deleted.contains(row.target) ||
        _waiting[source]?.affectsId(row.target!.$2) == true ||
        _dirty.contains(source) ||
        _requests.containsKey(source)) {
      return;
    }
    Navigator.of(context).pop(row.open);
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (event is KeyDownEvent) Navigator.maybePop(context);
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (event is KeyDownEvent) _choose(_selected);
    } else if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      if (_results.isNotEmpty) {
        setState(
          () => _selected =
              (_selected < 0 && key == LogicalKeyboardKey.arrowUp
                  ? -1
                  : _selected + (key == LogicalKeyboardKey.arrowUp ? -1 : 1)) %
              _results.length,
        );
        if (_list.hasClients) {
          final position = _list.position;
          final start = _selected * _extent;
          final end = start + _extent - position.viewportDimension;
          if (start < position.pixels || end > position.pixels) {
            _list.jumpTo(
              (start < position.pixels ? start : end).clamp(
                0,
                position.maxScrollExtent,
              ),
            );
          }
        }
      }
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      clipBehavior: Clip.antiAlias,
      constraints: const BoxConstraints(maxWidth: 620, maxHeight: 540),
      child: LayoutBuilder(
        builder: (context, box) => Column(
          children: [
            TextField(
              key: const Key('operator_search'),
              autofocus: true,
              focusNode: _focus,
              onChanged: _search,
              onSubmitted: (_) => _choose(_selected),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: 'Раздел, ЛС, адрес, ПУ, инцидент',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: 'Закрыть (Esc)',
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.close),
                ),
              ),
            ),
            if (_pending)
              const LinearProgressIndicator(minHeight: 2)
            else
              const Divider(height: 2),
            if (_missing.isNotEmpty && box.maxHeight > 160)
              Text(
                'Недоступны · ${_missing.values.join(", ")}',
                style: TextStyle(color: colors.error),
              ),
            Expanded(
              child: _results.isEmpty
                  ? Center(child: Text(_pending ? 'Поиск…' : 'Совпадений нет'))
                  : ListView.builder(
                      controller: _list,
                      itemExtent: _extent,
                      itemCount: _results.length,
                      itemBuilder: (_, i) {
                        final item = _results[i];
                        return Semantics(
                          selected: i == _selected,
                          liveRegion: i == _selected,
                          child: ListTile(
                            selected: i == _selected,
                            selectedTileColor: colors.secondaryContainer,
                            selectedColor: colors.onSecondaryContainer,
                            leading: Icon(item.icon),
                            title: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              item.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => _choose(i, item),
                          ),
                        );
                      },
                    ),
            ),
            if (box.maxHeight > 280 && box.maxWidth >= 420) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Ctrl / ⌘ + K или /   ·   ↑ ↓ выбор   ·   Enter открыть   ·   Esc закрыть\n'
                  'Ctrl / ⌘ + Enter — провести в кассе или сохранить ведомость',
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
