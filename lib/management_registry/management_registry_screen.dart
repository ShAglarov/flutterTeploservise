import 'dart:async';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/offline_identity.dart';
import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../screens/address_compare_screen.dart'
    if (dart.library.js_interop) '../screens/web_modules.dart'
    show AddressCompareScreen;
import '../services/file_export_helper.dart';
import '../services/permission_service.dart';
import '../utils/app_theme.dart';
import '../utils/network_errors.dart';
import '../widgets/ios_ui.dart';
import 'gis_manual_dialog.dart';
import 'gis_placement.dart';
import 'gis_placement_dialog.dart';
import 'gis_report_screen.dart';
import 'house_duplicates_screen.dart';
import 'map_link_dialog.dart' show confirmPossibleRegistryLink;
import 'map_navigation.dart';
import 'map_registry.dart'
    show
        gisUnconfirmedLabel,
        gisUnconfirmedReason,
        registryGisUnconfirmed,
        gisIssueLabels,
        gisPossibleLabel,
        registryGisPossible,
        registryGisRecordLabel,
        reloadRegistryMap;
import 'registry_service.dart';

part 'registry_common.dart';
part 'registry_cards.dart';
part 'gis_placement_card.dart';
part 'registry_company_card.dart';
part 'registry_company_history.dart';
part 'registry_edits.dart';
part 'registry_imports.dart';
part 'registry_address_check.dart';
part 'registry_history.dart';
part 'registry_curation.dart';
part 'registry_review.dart';
part 'registry_monitor.dart';
part 'registry_workspace.dart';
part 'registry_city.dart';

enum _Section {
  houses('Дома', Icons.apartment_rounded),
  organizations('Организации', Icons.business_rounded),
  imports('Загрузки', Icons.upload_file_rounded),
  issues('На проверке', Icons.fact_check_outlined);

  const _Section(this.title, this.icon);
  final String title;
  final IconData icon;
  String get route => '/$name';
  bool get directory => this == houses || this == organizations;
}

/// Only current imports owned by this operator can be resumed from history.
/// A normal comparison or a closed import remains available for viewing.
Future<int?> registryImportForComparison(
  WidgetRef ref,
  String sessionId,
) async {
  if (sessionId.isEmpty || ref.read(isOfflineProvider)) return null;
  try {
    final service = ref.read(registryServiceProvider);
    final data = await service.get(
      '/imports/for-comparison',
      query: {'session_id': sessionId},
    );
    return ref.context.mounted && ref.read(registryServiceProvider) == service
        ? _integer(data['id'])
        : null;
  } catch (_) {
    return null;
  }
}

class _ReviewRequest {
  _ReviewRequest(this.session, this.service);
  final String session;
  final RegistryService service;
  bool handled = false;
}

Future<void> continueRegistryComparison(
  BuildContext context,
  WidgetRef ref,
  String sessionId,
  int importId,
) async {
  final request = _ReviewRequest(sessionId, ref.read(registryServiceProvider));
  ref.invalidate(
    registryPageProvider(registryRequest('/imports/$importId/preview')),
  );
  await Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => ManagementRegistryScreen._detail(
        importId: importId,
        reviewRequest: request,
      ),
    ),
  );
}

class ManagementRegistryScreen extends ConsumerWidget {
  const ManagementRegistryScreen({
    super.key,
    this.houseId,
    int? companyId,
    this.editInitially = false,
  }) : _companyId = companyId,
       _territory = null,
       _territoryOwner = null,
       _reviewRequest = null,
       _knownAt = null,
       _importId = null,
       _issueId = null,
       _asOf = null;
  const ManagementRegistryScreen._detail({
    this.houseId,
    String? territory,
    RegistryService? territoryOwner,
    int? companyId,
    int? importId,
    _ReviewRequest? reviewRequest,
    int? issueId,
    String? asOf,
    String? knownAt,
  }) : _companyId = companyId,
       _territory = territory,
       _territoryOwner = territoryOwner,
       _reviewRequest = reviewRequest,
       _importId = importId,
       _issueId = issueId,
       _asOf = asOf,
       _knownAt = knownAt,
       editInitially = false;

  final int? houseId;
  final _ReviewRequest? _reviewRequest;
  final bool editInitially;
  final int? _companyId, _importId, _issueId;
  final String? _asOf, _knownAt, _territory;
  final RegistryService? _territoryOwner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(registryServiceProvider);
    return _Workspace(key: ObjectKey(service), screen: this);
  }
}

class _Workspace extends ConsumerStatefulWidget {
  const _Workspace({super.key, required this.screen});
  final ManagementRegistryScreen screen;
  @override
  ConsumerState<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends ConsumerState<_Workspace>
    with WidgetsBindingObserver {
  late _Section section;
  final search = TextEditingController();
  final searchFocus = FocusNode();
  Timer? debounce, refresh;
  String q = '';
  String? asOf, knownAt, basis, status, territory, legalForm;
  String? _cityKey;
  bool _restoringCity = false;
  String sort = 'address';
  int days = 30;
  String category = '', issueState = 'open', issueSource = '';
  bool selectingIssues = false;
  bool exporting = false;
  final chosenIssues = <int>{};
  int? chosenRevision;
  Map<String, String> get states =>
      section == _Section.organizations ? _companyStates : _houseStates;
  int? selected;
  bool mine = false;
  int offset = 0;
  bool get local => ref
      .read(permissionStateProvider)
      .hasPermission(PermissionKey.savedLocationRead);
  static const limit = 40;
  int? get directId =>
      widget.screen.houseId ??
      widget.screen._companyId ??
      widget.screen._importId;
  List<String> get activeFilters => [
    if (section == _Section.issues && category.isNotEmpty)
      _reviewCategories[category] ?? category,
    if (section == _Section.issues && issueSource.isNotEmpty)
      _reviewSource(issueSource),
    if (section == _Section.issues && issueState != 'open')
      _issueStates[issueState]!,
    if (section.directory && knownAt != null)
      'Было известно на ${_date(knownAt)}',
    if (mine && local) 'На моей карте',
    ?states[status],
    if (section == _Section.houses && status == 'expiring')
      'Ближайшие дни · $days',
    ?_bases[basis],
    if (section == _Section.organizations && legalForm != null) legalForm!,
    if (section == _Section.houses && sort != 'address') _sortNames[sort]!,
  ];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    section = widget.screen._companyId != null
        ? _Section.organizations
        : widget.screen._importId != null
        ? _Section.imports
        : _Section.houses;
    asOf = widget.screen._asOf;
    knownAt = widget.screen._knownAt;
    if (widget.screen._territoryOwner == ref.read(registryServiceProvider)) {
      territory = widget.screen._territory;
    }
    final identity = ref.read(offlineIdentityProvider);
    if (directId == null && identity.user != null) {
      _cityKey = 'management_registry_city_v1_${identity.folder}';
      _restoringCity = true;
      unawaited(_restoreCity(_cityKey!));
    }
    refresh = Timer.periodic(const Duration(seconds: 45), (_) {
      if (mounted &&
          ModalRoute.of(context)?.isCurrent == true &&
          !ref.read(isOfflineProvider)) {
        ref.invalidate(registryAccessProvider);
        ref.invalidate(registryRevisionProvider);
        if (directId == null) {
          ref.invalidate(registryPageProvider(_dueRequest));
          ref.invalidate(_subscriptions);
        }
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        mounted &&
        ModalRoute.of(context)?.isCurrent == true &&
        !ref.read(isOfflineProvider)) {
      refreshRegistry(ref);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    refresh?.cancel();
    debounce?.cancel();
    searchFocus.dispose();
    search.dispose();
    super.dispose();
  }

  void change(_Section value) {
    if (section == value) return;
    searchFocus.unfocus();
    debounce?.cancel();
    setState(() {
      section = value;
      selectingIssues = false;
      chosenIssues.clear();
      if (!states.containsKey(status)) status = null;
      selected = null;
      offset = 0;
      q = '';
      search.clear();
      if (!value.directory) {
        basis = status = null;
        legalForm = null;
        sort = 'address';
        mine = false;
      }
    });
  }

  void setQuery(String value) {
    debounce?.cancel();
    setState(() {});
    debounce = Timer(const Duration(milliseconds: 330), () {
      if (mounted) {
        setState(() {
          q = value.trim();
          chosenIssues.clear();
          selected = null;
          offset = 0;
        });
      }
    });
  }

  void _startOver({
    _Section? destination,
    bool onlyMine = false,
    bool keepSearch = false,
  }) {
    debounce?.cancel();
    if (!keepSearch) search.clear();
    setState(() {
      section = destination ?? section;
      q = search.text.trim();
      category = '';
      issueState = 'open';
      issueSource = '';
      selectingIssues = false;
      basis = status = legalForm = knownAt = asOf = null;
      sort = 'address';
      days = 30;
      mine = onlyMine && local;
      chosenIssues.clear();
      selected = chosenRevision = null;
      offset = 0;
    });
  }

  Future<void> _restoreCity(String key) async {
    String? saved;
    try {
      final prefs = await SharedPreferences.getInstance();
      saved = prefs.getString(key)?.trim();
    } catch (_) {
      // The registry can still be used with browser storage disabled.
      if (mounted) _toast(context, 'Не удалось прочитать сохранённый город.');
    }
    if (!mounted) return;
    setState(() {
      territory = saved == null || saved.isEmpty ? null : saved;
      _restoringCity = false;
    });
  }

  Future<void> _chooseCity() async {
    searchFocus.unfocus();
    final service = ref.read(registryServiceProvider);
    final choice = await _dialog<String>(
      context,
      _RegistryCityPicker(current: territory),
    );
    // A dismissed dialog has no result. Only the explicit "all" option clears the city.
    if (!mounted ||
        choice == null ||
        (territory ?? '') == choice ||
        ref.read(registryServiceProvider) != service) {
      return;
    }
    final key = _cityKey;
    setState(() {
      territory = choice.isEmpty ? null : choice;
      offset = 0;
      selected = null;
    });
    if (key == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = choice.isEmpty
          ? await prefs.remove(key)
          : await prefs.setString(key, choice);
      if (!saved) throw StateError('City preference was not saved');
    } catch (_) {
      if (mounted) {
        _toast(
          context,
          'Город выбран, но сохранить его для следующего входа не удалось.',
        );
      }
    }
  }

  void _toggleMap() {
    if (!local) return;
    setState(() {
      mine = !mine;
      selected = null;
      offset = 0;
    });
  }

  void _showGis() {
    if (!local) return;
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => RegistryGisReportScreen(territory: territory),
      ),
    );
  }

  Future<void> _guide(RegistryAccess rights) async {
    searchFocus.unfocus();
    final service = ref.read(registryServiceProvider);
    final task = await _dialog<_RegistryTask>(
      context,
      _RegistryGuide(rights: rights),
    );
    if (!mounted ||
        task == null ||
        ref.read(registryServiceProvider) != service ||
        !rights.sameGrant(ref.read(registryAccessProvider).value)) {
      return;
    }
    switch (task) {
      case _RegistryTask.gis:
        _showGis();
      case _RegistryTask.imports:
        if (rights.canImport) _startOver(destination: _Section.imports);
      case _RegistryTask.issues:
        if (rights.canImport || rights.allows('curate')) {
          _startOver(destination: _Section.issues);
        }
      case _RegistryTask.map:
        if (local) _startOver(destination: _Section.houses, onlyMine: true);
      case _RegistryTask.houses:
      case _RegistryTask.companies:
        _startOver(
          destination: task == _RegistryTask.houses
              ? _Section.houses
              : _Section.organizations,
        );
        searchFocus.requestFocus();
    }
  }

  Future<void> _dateFilter() async {
    final value = await _chooseDate(context, asOf);
    if (mounted && value != null) {
      setState(() {
        asOf = value == _today() ? null : value;
        offset = 0;
        selected = null;
      });
    }
  }

  Future<void> filters() async {
    if (section == _Section.issues) {
      final data = ref.read(registryPageProvider(_listRequest)).value;
      final result = await _dialog<(String, String, String)>(
        context,
        _IssueFilters(
          category,
          issueState,
          issueSource,
          _map(data?['category_counts']),
          _map(data?['source_counts']),
        ),
      );
      if (mounted && result != null) {
        setState(() {
          category = result.$1;
          issueState = result.$2;
          issueSource = result.$3;
          selectingIssues = false;
          offset = 0;
          chosenIssues.clear();
          selected = null;
        });
      }
      return;
    }
    var b = basis, s = status, m = mine;
    var form = legalForm ?? '', order = sort, knowledge = knownAt;
    var window = days;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, update) {
          final theme = Theme.of(context);
          final cs = theme.colorScheme;
          final scale = MediaQuery.textScalerOf(context).scale(1);
          final compact = MediaQuery.sizeOf(context).width < 420 * scale;
          final noteInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.16)!;
          final noteStyle = TextStyle(
            fontSize: 13,
            height: 1.4,
            color: noteInk,
          );
          final textActionStyle = ButtonStyle(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            minimumSize: const WidgetStatePropertyAll(Size(0, 42)),
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(
                horizontal: compact ? 10 : 12,
                vertical: 10,
              ),
            ),
          );
          final primaryActionStyle = ButtonStyle(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            minimumSize: const WidgetStatePropertyAll(Size(0, 42)),
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(
                horizontal: compact ? 14 : 16,
                vertical: 10,
              ),
            ),
          );
          return Dialog(
            insetPadding: EdgeInsets.symmetric(
              horizontal: compact ? 12 : 24,
              vertical: compact ? 12 : 20,
            ),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      compact ? 16 : 24,
                      compact ? 14 : 20,
                      compact ? 16 : 24,
                      compact ? 10 : 14,
                    ),
                    child: const Text(
                      'Отбор записей',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  Flexible(
                    child: _DialogScrollArea(
                      padding: EdgeInsets.fromLTRB(
                        compact ? 16 : 24,
                        compact ? 4 : 8,
                        compact ? 14 : 24,
                        compact ? 12 : 16,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (territory != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                'Город или район · $territory. Сброс фильтров сохранит этот выбор.',
                                style: noteStyle.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          _dropdown('Основание', b ?? '', {
                            '': 'Все основания',
                            ..._bases,
                          }, (v) => update(() => b = v)),
                          _dropdown('Состояние', s ?? '', {
                            '': 'Все состояния',
                            ...states,
                          }, (v) => update(() => s = v)),
                          if (section == _Section.houses && s == 'expiring')
                            _dropdown(
                              'До окончания',
                              '$window',
                              const {
                                '1': '1 день',
                                '7': '7 дней',
                                '30': '30 дней',
                                '90': '90 дней',
                              },
                              (v) => update(() => window = int.parse(v)),
                            ),
                          if (section == _Section.organizations)
                            TextFormField(
                              initialValue: form,
                              onChanged: (v) => form = v,
                              decoration: const InputDecoration(
                                labelText: 'Правовая форма',
                                hintText: 'Например, ООО или ТСЖ',
                              ),
                            )
                          else
                            _dropdown(
                              'Сортировка',
                              order,
                              _sortNames,
                              (v) => update(() => order = v),
                            ),
                          if (local)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: CheckboxListTile(
                                value: m,
                                onChanged: (v) => update(() => m = v == true),
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  'На моей карте',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: cs.onSurface,
                                  ),
                                ),
                                subtitle: Text(
                                  'Только дома, связанные с картой вашей организации',
                                  style: noteStyle,
                                ),
                              ),
                            ),
                          _day(
                            context,
                            'Было известно на конец дня',
                            knowledge,
                            (v) => update(() => knowledge = v),
                            clear: true,
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              'Выберите дату, чтобы увидеть сведения без более поздних исправлений. Кто управлял домом в конкретный день, можно посмотреть через календарь над списком.',
                              style: noteStyle,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      compact ? 12 : 18,
                      compact ? 8 : 10,
                      compact ? 12 : 18,
                      compact ? 10 : 12,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        TextButton(
                          style: textActionStyle,
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Отмена'),
                        ),
                        TextButton(
                          style: textActionStyle,
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Сбросить'),
                        ),
                        FilledButton(
                          style: primaryActionStyle,
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Применить'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (result != null && mounted) {
      setState(() {
        status = result && states.containsKey(s) ? s : null;
        basis = result && _bases.containsKey(b) ? b : null;
        mine = result && m;
        legalForm = result && form.trim().isNotEmpty ? form.trim() : null;
        knownAt = result ? knowledge : null;
        days = result ? window : 30;
        sort = result ? order : 'address';
        offset = 0;
        selected = null;
      });
    }
  }

  RegistryData _parameters(String query) => {
    if (query.isNotEmpty) 'q': query,
    if (section == _Section.issues) ...{
      if (category.isNotEmpty) 'category': category,
      if (issueSource.isNotEmpty) 'source': issueSource,
      'status': issueState,
    },
    if (section.directory) ...{
      if (mine && local) 'mine': true,
      'basis': ?basis,
      'territory': ?territory,
      if (territory != null) 'territory_exact': true,
      'status': ?status,
      if (section == _Section.houses && status == 'expiring') 'days': days,
      'as_of': ?asOf,
      'known_at': ?knownAt,
      if (section == _Section.organizations && legalForm != null)
        'legal_form': legalForm,
      if (section == _Section.houses) 'sort': sort,
    },
  };

  Future<void> export() async {
    if (exporting) return;
    final filters = _parameters(search.text.trim());
    filters['as_of'] ??=
        ref.read(registryRevisionProvider).value?['date'] ?? _today();
    try {
      await _exportHouses(context, ref, filters, [
        ?territory,
        ...activeFilters,
      ], () => setState(() => exporting = true));
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final offline = ref.watch(isOfflineProvider);
    final permissions = ref.watch(permissionStateProvider);
    if (!permissions.hasPermission(PermissionKey.managementCompanyRead)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Управляющие компании')),
        body: permissions.isLoaded
            ? _empty('Доступ ограничен', 'У вас нет права на просмотр реестра.')
            : _busy(),
      );
    }
    final access = ref.watch(registryAccessProvider);
    final snapshot = ref.watch(registryRevisionProvider);
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: Navigator.canPop(context) ? 2 : 14,
        toolbarHeight:
            MediaQuery.textScalerOf(context).scale(14) > 16 &&
                (MediaQuery.sizeOf(context).height >= 420 ||
                    MediaQuery.textScalerOf(context).scale(14) > 19)
            ? (directId != null && section == _Section.organizations ? 78 : 72)
            : 60,
        title: LayoutBuilder(
          builder: (context, box) {
            final compact = box.maxWidth < 260;
            final twoLineDetail =
                compact && directId != null && section == _Section.organizations;
            final version = snapshot.value;
            final subtitle = [
              if (!compact) 'Общий реестр Дагестана',
              if (access.value case final rights?)
                rights.canWrite ? 'Оператор' : 'Только чтение',
              if (asOf != null && section.directory)
                'На ${_date(asOf)}'
              else if (snapshot.hasError)
                'Версия недоступна'
              else if (version?['updated_at'] != null && box.maxWidth > 595)
                'Обновлено ${_publicationTime(version?['updated_at'])}',
            ].join('  ·  ');
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  directId == null
                      ? 'Управляющие компании'
                      : switch (section) {
                          _Section.houses => 'Дом в реестре',
                          _Section.organizations => 'Управляющая организация',
                          _ => 'Загрузка',
                        },
                  maxLines: compact ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: twoLineDetail
                        ? 15.5
                        : compact
                        ? 16
                        : 19,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
                if (subtitle.isNotEmpty &&
                    (!compact || box.maxWidth >= 200) &&
                    MediaQuery.textScalerOf(context).scale(14) < 21)
                  Padding(
                    padding: EdgeInsets.only(top: twoLineDetail ? 2 : 3),
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _muted(context).copyWith(
                        fontSize: 12,
                        height: twoLineDetail ? 1.2 : null,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        actions: [
          if (directId == null &&
              !offline &&
              access.hasValue &&
              !access.hasError)
            if (MediaQuery.sizeOf(context).width >= 630 &&
                MediaQuery.textScalerOf(context).scale(14) < 19)
              TextButton.icon(
                onPressed: () => _guide(access.requireValue),
                icon: const Icon(Icons.help_outline_rounded, size: 19),
                label: const Text('Как пользоваться'),
              )
            else
              IconButton(
                icon: const Icon(Icons.help_outline_rounded),
                tooltip: 'Как пользоваться',
                onPressed: () => _guide(access.requireValue),
              ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Обновить',
            onPressed: () => refreshRegistry(ref),
          ),
        ],
      ),
      body: SafeArea(
        child: IosAdaptiveBody(
          maxWidth: 1450,
          child: offline
              ? _empty(
                  'Для работы с реестром нужна связь',
                  'Последние полученные сведения доступны на вашей карте.',
                  icon: Icons.cloud_off_rounded,
                )
              : access.when(
                  loading: _busy,
                  error: (e, _) => _error(e, () => refreshRegistry(ref)),
                  data: (rights) {
                    final tabs = [
                      _Section.houses,
                      _Section.organizations,
                      if (rights.canImport) _Section.imports,
                      if (rights.canImport || rights.allows('curate'))
                        _Section.issues,
                    ];
                    if (!tabs.contains(section)) {
                      return _empty(
                        'Доступ изменился',
                        'Операции с источниками недоступны.',
                        action: TextButton(
                          onPressed: () {
                            if (directId != null) {
                              Navigator.maybePop(context);
                            } else {
                              change(_Section.houses);
                            }
                          },
                          child: const Text('Назад'),
                        ),
                      );
                    }
                    if (directId != null) {
                      return _Detail(
                        section: section,
                        territory: territory,
                        id: directId!,
                        reviewRequest: widget.screen._reviewRequest,
                        rights: rights,
                        asOf: asOf,
                        knownAt: section.directory ? knownAt : null,
                        editInitially: widget.screen.editInitially,
                        issueId: widget.screen._issueId,
                      );
                    }
                    if (_restoringCity) return _busy();
                    final version = snapshot.value;
                    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
                    return LayoutBuilder(
                      builder: (context, box) {
                        final wide = box.maxWidth >= 940;
                        final shortBody = box.maxHeight < 405;
                        final revision = _integer(version?['revision']);
                        // Leave at least one result visible when enlarged text wraps the toolbar.
                        final keepForList = shortBody
                            ? 110.0
                            : section == _Section.issues
                            ? 250.0
                            : 155.0;
                        final headerHeight = (box.maxHeight - keepForList)
                            .clamp(box.maxHeight * .42, box.maxHeight * .72);
                        return Padding(
                          padding: EdgeInsets.fromLTRB(
                            wide ? 20 : 10,
                            0,
                            wide ? 20 : 10,
                            8,
                          ),
                          child: Column(
                            children: [
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: headerHeight,
                                ),
                                child: _ScrollableHeaderArea(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (!typing)
                                        _navigation(tabs, rights, version),
                                      if (!typing && section.directory)
                                        _CityBar(
                                          current: territory,
                                          onPressed: _chooseCity,
                                          hint: shortBody
                                              ? null
                                              : _hint(
                                                  context,
                                                  rights,
                                                  version,
                                                  wide,
                                                ),
                                        )
                                      else if (!typing &&
                                          (box.maxHeight >= 600 ||
                                              section == _Section.issues))
                                        _hint(context, rights, version, wide),
                                      _toolbar(
                                        permissions,
                                        rights,
                                        revision,
                                        typing: typing,
                                        compactVertical: shortBody,
                                      ),
                                      if (!typing &&
                                          (activeFilters.length >
                                                  (mine && local ? 1 : 0) ||
                                              (section.directory &&
                                                  asOf != null)))
                                        _selection(context),
                                    ],
                                  ),
                                ),
                              ),
                              Expanded(child: _results(rights, wide, revision)),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ),
    );
  }

  Widget _navigation(
    List<_Section> tabs,
    RegistryAccess rights,
    RegistryData? version,
  ) => _RegistryNavigation(
    tabs: tabs,
    current: section,
    onSelect: change,
    issueCount: rights.allows('curate')
        ? _integer(version?['open_issues'])
        : null,
    tools: [
      if (local)
        TextButton.icon(
          onPressed: _showGis,
          icon: const Icon(Icons.compare_arrows_rounded, size: 19),
          label: const Text('Сверка с ГИС ЖКХ'),
        ),
      if (local)
        TextButton.icon(
          onPressed: () => Navigator.push<void>(
            context,
            MaterialPageRoute(builder: (_) => const HouseDuplicatesScreen()),
          ),
          icon: const Icon(Icons.content_copy_rounded, size: 18),
          label: const Text('Дубли домов'),
        ),
      TextButton.icon(
        onPressed: () => _dialog<void>(context, const _RevisionHistory()),
        icon: const Icon(Icons.history_rounded, size: 19),
        label: const Text('История версий'),
      ),
      const _DeadlineButton(),
      if (rights.allows('curate')) ...[
        TextButton.icon(
          onPressed: () => _dialog<void>(context, _FeedbackBoard(rights)),
          icon: const Icon(Icons.forum_outlined, size: 19),
          label: const Text('Обращения'),
        ),
        TextButton.icon(
          onPressed: () => _dialog<void>(context, const _QualityBoard()),
          icon: const Icon(Icons.analytics_outlined, size: 19),
          label: const Text('Качество данных'),
        ),
      ],
    ],
  );

  Widget _hint(
    BuildContext context,
    RegistryAccess rights,
    RegistryData? version,
    bool wide,
  ) {
    final historical = section.directory && (asOf != null || knownAt != null);
    if (section == _Section.issues) return _reviewIntro(context);
    final hint = historical
        ? 'Вы смотрите архив. Вернитесь к текущим данным, чтобы увидеть последние изменения.'
        : switch (section) {
            _Section.houses when mine && local =>
              'Только дома, связанные с картой вашей организации.',
            _Section.houses =>
              'Найдите адрес, чтобы узнать, кто управляет домом и на каком основании.',
            _Section.organizations when mine && local =>
              'Организации, которые управляют домами с вашей карты.',
            _Section.organizations =>
              'Откройте организацию, чтобы увидеть её дома, лицензии и контакты.',
            _Section.imports when rights.canUpload =>
              'Выберите новый файл или откройте начатую загрузку, чтобы продолжить проверку.',
            _Section.imports =>
              'Откройте загрузку, чтобы посмотреть результат проверки файла.',
            _Section.issues => '',
          };
    return Padding(
      padding: EdgeInsets.fromLTRB(5, wide ? 12 : 4, 5, 3),
      child: Row(
        children: [
          Icon(
            historical ? Icons.history_rounded : section.icon,
            color: _accentText(context),
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(hint, style: _muted(context).copyWith(fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _toolbar(
    PermissionSnapshot permissions,
    RegistryAccess rights,
    int? revision, {
    required bool typing,
    bool compactVertical = false,
  }) {
    final showScope = local && section.directory;
    final canExport = section == _Section.houses && _canExport(permissions);
    final canAdd =
        section == _Section.organizations &&
        rights.canEditCompanies &&
        asOf == null &&
        knownAt == null &&
        revision != null;
    final canUpload = section == _Section.imports && rights.canUpload;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final compactPad = compactVertical || scale > 1.35;
    return Padding(
      key: const ValueKey('registry-query'),
      padding: EdgeInsets.symmetric(vertical: compactPad ? 3 : 7),
      child: LayoutBuilder(
        builder: (context, box) {
          final space = box.maxWidth / scale;
          final labels =
              space >=
              (canAdd
                  ? 805
                  : section == _Section.issues
                  ? 580
                  : 690);
          final inlineAction = space >= (canAdd ? 655 : 530);
          final small = space < 460;
          final action = canAdd
              ? Tooltip(
                  message: 'Добавить УО',
                  child: FilledButton.icon(
                    onPressed: () =>
                        _editCompany(context, rights, null, revision),
                    icon: const Icon(Icons.add_business_outlined, size: 18),
                    label: const Text('Добавить УО'),
                  ),
                )
              : canUpload
              ? FilledButton.icon(
                  onPressed: () async {
                    final id = await _startUpload(context, rights);
                    if (id != null && context.mounted) {
                      _open(context, importId: id);
                    }
                  },
                  icon: const Icon(Icons.upload_file_rounded, size: 18),
                  label: const Text('Загрузить файл'),
                )
              : null;
          final date = Tooltip(
            message: 'Показать на дату',
            child: TextButton.icon(
              style: compactPad
                  ? TextButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.standard,
                    )
                  : null,
              onPressed: _dateFilter,
              icon: const Icon(Icons.calendar_today_outlined, size: 16),
              label: Text(asOf == null ? 'Сегодня' : _date(asOf)),
            ),
          );
          final map = Semantics(
            toggled: mine,
            child: Tooltip(
              message: mine
                  ? 'Вернуться ко всей республике'
                  : 'Показать только связанные с моей картой',
              child: TextButton.icon(
                key: const ValueKey('registry-map-scope'),
                style: TextButton.styleFrom(
                  minimumSize: compactPad ? const Size(0, 40) : null,
                  tapTargetSize: compactPad
                      ? MaterialTapTargetSize.shrinkWrap
                      : null,
                  visualDensity: compactPad ? VisualDensity.standard : null,
                  backgroundColor: mine
                      ? AppTheme.accent(context).withAlpha(30)
                      : null,
                  foregroundColor: mine
                      ? _accentText(context)
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                onPressed: _toggleMap,
                icon: Icon(
                  mine ? Icons.check_rounded : Icons.map_outlined,
                  size: 18,
                ),
                label: const Text('Моя карта'),
              ),
            ),
          );
          final filterIcon = Badge(
            isLabelVisible: activeFilters.isNotEmpty,
            label: Text('${activeFilters.length}'),
            child: const Icon(Icons.tune_rounded, size: 21),
          );
          final download = exporting
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.file_download_outlined, size: 21);
          final controls = <Widget>[
            if (section.directory || section == _Section.issues)
              if (labels)
                Tooltip(
                  message: 'Фильтры',
                  child: TextButton.icon(
                    onPressed: filters,
                    icon: filterIcon,
                    label: const Text('Фильтры'),
                  ),
                )
              else
                IconButton(
                  tooltip: 'Фильтры',
                  constraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 40,
                  ),
                  visualDensity: VisualDensity.standard,
                  onPressed: filters,
                  icon: filterIcon,
                ),
            if (canExport)
              if (labels)
                Tooltip(
                  message: 'Выгрузить дома в Excel',
                  child: TextButton.icon(
                    onPressed: exporting ? null : export,
                    icon: download,
                    label: const Text('Excel'),
                  ),
                )
              else
                IconButton(
                  tooltip: 'Выгрузить дома в Excel',
                  constraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 40,
                  ),
                  visualDensity: VisualDensity.standard,
                  onPressed: exporting ? null : export,
                  icon: download,
                ),
          ];
          final searchFullRow =
              !inlineAction &&
              controls.isNotEmpty &&
              (controls.length > 1 ? space < 260 : space < 190);
          final secondary = [
            if (showScope) map,
            if (searchFullRow) ...controls,
            if (section.directory) date,
            ?action,
          ];
          final searchHint = switch (section) {
            _Section.houses =>
              small || (space >= 530 && space < 805)
                  ? 'Адрес или УК'
                  : 'Адрес, название УК или ИНН',
            _Section.organizations =>
              small ? 'УК или ИНН' : 'УК, ИНН или лицензия',
            _Section.imports =>
              small ? 'Найти файл' : 'Файл или территория',
            _Section.issues =>
              small ? 'УК или адрес' : 'УК, адрес, ИНН, лицензия или строка',
          };
          final searchField = scale > 1.35
              ? _buildLargeRegistrySearch(context, searchHint)
              : IosSearchBar(
                  controller: search,
                  focusNode: searchFocus,
                  height: compactVertical ? 40 : 44,
                  onChanged: setQuery,
                  onSubmitted: () => setQuery(search.text),
                  hintColor: Theme.of(context).colorScheme.onSurfaceVariant,
                  hintText: searchHint,
                );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(child: searchField),
                  if (inlineAction && !typing) ...[
                    const SizedBox(width: 8),
                    if (showScope) map,
                    if (section.directory) date,
                  ],
                  if (!searchFullRow) ...controls,
                  if (inlineAction && action != null && !typing) action,
                ],
              ),
              if (!typing && !inlineAction && secondary.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(
                    top: action != null ? (compactVertical ? 6 : 10) : 4,
                  ),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: secondary,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLargeRegistrySearch(BuildContext context, String hintText) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final hintColor = cs.onSurfaceVariant;
    final hasText = search.text.isNotEmpty;
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      decoration: BoxDecoration(
        color: isDark ? cs.surface : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppTheme.glassBorder(context),
          width: 0.8,
        ),
        boxShadow: AppTheme.cardShadow(context),
      ),
      child: TextField(
        controller: search,
        focusNode: searchFocus,
        onChanged: setQuery,
        onSubmitted: (_) => setQuery(search.text),
        textInputAction: TextInputAction.search,
        textAlignVertical: TextAlignVertical.center,
        style: TextStyle(color: cs.onSurface, fontSize: 14),
        decoration: InputDecoration(
          filled: false,
          hintText: hintText,
          hintMaxLines: 2,
          hintStyle: TextStyle(color: hintColor, fontSize: 14, height: 1.2),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: hintColor,
            size: 19,
          ),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 38,
            minHeight: 42,
          ),
          suffixIcon: hasText
              ? IconButton(
                  tooltip: 'Очистить',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 38,
                    minHeight: 42,
                  ),
                  icon: Icon(
                    Icons.cancel_rounded,
                    color: hintColor,
                    size: 18,
                  ),
                  onPressed: () {
                    search.clear();
                    setQuery('');
                  },
                )
              : null,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.fromLTRB(0, 10, 12, 10),
          isDense: true,
        ),
      ),
    );
  }

  Widget _selection(BuildContext context) {
    final history = section.directory && (asOf != null || knownAt != null);
    final description = [
      if (section.directory && asOf != null) 'Управление на ${_date(asOf)}',
      ...activeFilters,
    ].join(' · ');
    return Container(
      padding: const EdgeInsets.only(left: 12, right: 4),
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: _accentText(context).withAlpha(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Tooltip(
              message: description,
              child: Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _muted(context).copyWith(color: _accentText(context)),
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              if (!history) {
                _startOver(keepSearch: true);
                return;
              }
              setState(() {
                asOf = knownAt = null;
                selected = null;
                offset = 0;
              });
            },
            child: Text(history ? 'На сегодня' : 'Сбросить'),
          ),
        ],
      ),
    );
  }

  RegistryRequest get _listRequest => registryRequest(section.route, {
    'limit': limit,
    'offset': offset,
    ..._parameters(q),
  });

  void _reviewBy({String? source, String? status}) => setState(() {
    issueSource = source ?? issueSource;
    issueState = status ?? issueState;
    offset = 0;
    selected = null;
    selectingIssues = false;
    chosenIssues.clear();
  });

  Widget _results(RegistryAccess rights, bool wide, int? revision) {
    final request = _listRequest;
    return _Load(
      request: request,
      builder: (response) {
        final rows = _items(response['items']);
        final total = _integer(response['total']) ?? rows.length;
        if (rows.isEmpty && (section != _Section.issues || offset > 0)) {
          final inCity = section.directory && territory != null;
          final filtered =
              q.isNotEmpty ||
              activeFilters.isNotEmpty ||
              (section.directory && asOf != null);
          return _empty(
            filtered || inCity
                ? 'Совпадений нет'
                : switch (section) {
                    _Section.houses => 'Домов пока нет',
                    _Section.organizations => 'Организаций пока нет',
                    _Section.imports => 'Загрузок пока нет',
                    _Section.issues => 'Нет открытых замечаний',
                  },
            inCity
                ? (mine && local
                      ? 'На вашей карте нет подходящих записей для «$territory». Снимите ограничение «Моя карта» или выберите другой город.'
                      : filtered
                      ? 'Для «$territory» таких записей нет. Измените запрос или выберите другой город.'
                      : 'Для «$territory» пока нет записей. Выберите другой город или все города.')
                : filtered
                ? (mine && local && section.directory
                      ? 'Среди домов вашей карты таких записей нет. Попробуйте поиск по всей республике.'
                      : 'Попробуйте более короткий запрос или снимите ограничения.')
                : switch (section) {
                    _Section.imports when rights.canUpload =>
                      'Нажмите «Загрузить файл». Сначала вы увидите результат проверки.',
                    _Section.imports =>
                      'Здесь появятся доступные вам загрузки и результаты их проверки.',
                    _Section.issues =>
                      'Закрытые замечания можно найти через фильтры.',
                    _ => 'Записи появятся после публикации реестра.',
                  },
            icon: filtered || inCity ? Icons.search_off_rounded : section.icon,
            action: offset > 0
                ? TextButton(
                    onPressed: () => setState(() => offset = 0),
                    child: const Text('К началу'),
                  )
                : filtered
                ? OutlinedButton(
                    onPressed: mine && local ? _toggleMap : () => _startOver(),
                    child: Text(
                      mine && local
                          ? (inCity
                                ? 'Снять ограничение «Моя карта»'
                                : 'Вся республика')
                          : 'Сбросить поиск и фильтры',
                    ),
                  )
                : inCity
                ? OutlinedButton(
                    onPressed: _chooseCity,
                    child: const Text('Выбрать другой город'),
                  )
                : null,
          );
        }
        final item = rows.isEmpty
            ? <String, dynamic>{}
            : rows.firstWhere(
                (r) => r['id'] == selected,
                orElse: () => rows.first,
              );
        final current = _integer(response['revision']) ?? revision;
        final sources = _map(response['source_counts']);
        final stages = _map(response['status_counts']);
        final curate =
            section == _Section.issues &&
            current != null &&
            rights.canPublish &&
            rights.allows('curate');
        final group = [
          if (curate && selectingIssues && chosenRevision == current)
            for (final r in rows)
              if (chosenIssues.contains(r['id']) && _canGroup(r, rights)) r,
        ];
        final bar =
            section == _Section.issues &&
            MediaQuery.viewInsetsOf(context).bottom == 0 &&
            MediaQuery.sizeOf(context).height >= 440;
        final pager = rows.isEmpty
            ? null
            : _Pager(
                total: total,
                offset: offset,
                limit: limit,
                label: section == _Section.issues ? 'Замечаний' : section.title,
                onPage: (next) => setState(() {
                  offset = next;
                  selected = null;
                  chosenIssues.clear();
                }),
              );
        final list = IosGlassCard(
          child: Column(
            children: [
              if (bar)
                _ReviewFiltersBar(
                  pager: pager,
                  sources: sources,
                  stages: stages,
                  status: issueState,
                  source: issueSource,
                  selectSource: (v) => _reviewBy(source: v),
                  selectStatus: (v) => _reviewBy(status: v),
                  selecting: selectingIssues,
                  onGroup:
                      curate &&
                          (selectingIssues ||
                              rows.any((r) => _canGroup(r, rights)))
                      ? () => setState(() {
                          chosenIssues.clear();
                          selectingIssues = !selectingIssues;
                        })
                      : null,
                ),
              if (group.isNotEmpty)
                _GroupAction(
                  rows: group,
                  rights: rights,
                  revision: current!,
                  clear: () => setState(() {
                    chosenIssues.clear();
                    selectingIssues = false;
                  }),
                ),
              if (!bar && pager != null) pager,
              const Divider(height: 1),
              Expanded(
                child: rows.isEmpty
                    ? _empty(
                        q.isEmpty &&
                                category.isEmpty &&
                                issueSource.isEmpty &&
                                issueState == 'open'
                            ? 'Нет открытых замечаний'
                            : 'Нет замечаний по этим условиям',
                        'Выберите другой источник или состояние проверки.',
                        action: OutlinedButton(
                          onPressed: () => _startOver(),
                          child: const Text('Сбросить поиск и фильтры'),
                        ),
                      )
                    : ListView.separated(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        key: PageStorageKey(request),
                        itemCount: rows.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, indent: 16),
                        itemBuilder: (context, index) {
                          final row = rows[index];
                          final id = _integer(row['id'])!;
                          final card = _RegistryRow(
                            territory: section == _Section.organizations
                                ? territory
                                : null,
                            canSeeLocal: local,
                            section: section,
                            row: row,
                            selected: wide && item['id'] == id,
                            onTap: () {
                              if (wide) {
                                setState(() => selected = id);
                                return;
                              }
                              if (section == _Section.issues) {
                                _issuePage(context, row, rights, current);
                              } else {
                                _open(
                                  context,
                                  houseId: section == _Section.houses
                                      ? id
                                      : null,
                                  companyId: section == _Section.organizations
                                      ? id
                                      : null,
                                  importId: section == _Section.imports
                                      ? id
                                      : null,
                                  territory: section.directory
                                      ? territory
                                      : null,
                                  asOf: section.directory ? asOf : null,
                                  knownAt: section.directory ? knownAt : null,
                                );
                              }
                            },
                          );
                          if (!curate ||
                              !selectingIssues ||
                              !_canGroup(row, rights)) {
                            return card;
                          }
                          final homogeneous =
                              group.isEmpty ||
                              _groupOf(group.first) == _groupOf(row);
                          return Row(
                            children: [
                              Tooltip(
                                message: homogeneous
                                    ? 'Выбрать замечание № $id'
                                    : 'Выберите ту же категорию, источник и территорию',
                                child: Checkbox(
                                  value:
                                      chosenRevision == current &&
                                      chosenIssues.contains(id),
                                  onChanged: !homogeneous
                                      ? null
                                      : (v) => setState(() {
                                          if (chosenRevision != current) {
                                            chosenIssues.clear();
                                          }
                                          chosenRevision = current;
                                          if (v == true) {
                                            chosenIssues.add(id);
                                          } else {
                                            chosenIssues.remove(id);
                                          }
                                        }),
                                ),
                              ),
                              Expanded(child: card),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        );
        if (!wide || rows.isEmpty) return list;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 5, child: list),
            const SizedBox(width: 16),
            Expanded(
              flex: 6,
              child: section == _Section.issues
                  ? _IssueCard(
                      key: ValueKey(item['id']),
                      issue: item,
                      rights: rights,
                      revision: current,
                    )
                  : _Detail(
                      key: ValueKey((
                        section,
                        item['id'],
                        asOf,
                        knownAt,
                        territory,
                      )),
                      section: section,
                      territory: section.directory ? territory : null,
                      id: item['id'],
                      rights: rights,
                      asOf: section.directory ? asOf : null,
                      knownAt: section.directory ? knownAt : null,
                    ),
            ),
          ],
        );
      },
    );
  }
}
