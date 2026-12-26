import 'dart:async';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
import 'gis_report_screen.dart';
import 'map_navigation.dart';
import 'registry_service.dart';

part 'registry_common.dart';
part 'registry_cards.dart';
part 'registry_edits.dart';
part 'registry_imports.dart';
part 'registry_address_check.dart';
part 'registry_history.dart';
part 'registry_curation.dart';
part 'registry_monitor.dart';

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
       _reviewRequest = null,
       _knownAt = null,
       _importId = null,
       _issueId = null,
       _asOf = null;
  const ManagementRegistryScreen._detail({
    this.houseId,
    int? companyId,
    int? importId,
    _ReviewRequest? reviewRequest,
    int? issueId,
    String? asOf,
    String? knownAt,
  }) : _companyId = companyId,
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
  final String? _asOf, _knownAt;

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
  Timer? debounce, refresh;
  String q = '';
  String? asOf, knownAt, basis, status, territory, legalForm;
  String sort = 'address';
  int days = 30;
  String category = '', issueState = 'open';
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
    if (section == _Section.issues && category.isNotEmpty) category,
    if (section == _Section.issues && issueState != 'open')
      _issueStates[issueState]!,
    if (section.directory && knownAt != null)
      'Было известно на ${_date(knownAt)}',
    if (mine && local) 'На моей карте',
    ?territory,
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
    search.dispose();
    super.dispose();
  }

  void change(_Section value) {
    debounce?.cancel();
    setState(() {
      section = value;
      chosenIssues.clear();
      if (!states.containsKey(status)) status = null;
      selected = null;
      offset = 0;
      q = '';
      search.clear();
      if (!value.directory) {
        basis = status = territory = null;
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

  Future<void> filters() async {
    if (section == _Section.issues) {
      final result = await _dialog<(String, String)>(
        context,
        _IssueFilters(category, issueState),
      );
      if (mounted && result != null) {
        setState(() {
          category = result.$1;
          issueState = result.$2;
          offset = 0;
          chosenIssues.clear();
          selected = null;
        });
      }
      return;
    }
    var city = territory ?? '', b = basis, s = status, m = mine;
    var form = legalForm ?? '', order = sort, knowledge = knownAt;
    var window = days;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Отбор записей'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    initialValue: city,
                    onChanged: (v) => city = v,
                    decoration: const InputDecoration(
                      labelText: 'Город или муниципалитет',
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
                    CheckboxListTile(
                      value: m,
                      onChanged: (v) => update(() => m = v == true),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('На моей карте'),
                    ),
                  _day(
                    context,
                    'Было известно на конец дня',
                    knowledge,
                    (v) => update(() => knowledge = v),
                    clear: true,
                  ),
                  Text(
                    'Оставьте поле пустым, чтобы учитывать все последующие исправления. Дата управления задаётся календарём реестра.',
                    style: _muted(context),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Сбросить'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Применить'),
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        territory = result && city.trim().isNotEmpty ? city.trim() : null;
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
      'status': issueState,
    },
    if (section.directory) ...{
      if (mine && local) 'mine': true,
      'basis': ?basis,
      'territory': ?territory,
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
      await _exportHouses(
        context,
        ref,
        filters,
        activeFilters,
        () => setState(() => exporting = true),
      );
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
    final canCompare =
        permissions.hasPermission(PermissionKey.savedLocationRead) &&
        permissions.hasPermission(PermissionKey.managementCompanyRead);
    final access = ref.watch(registryAccessProvider);
    final snapshot = ref.watch(registryRevisionProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          directId == null
              ? 'Управляющие компании'
              : switch (section) {
                  _Section.houses => 'Дом в реестре',
                  _Section.organizations => 'Управляющая организация',
                  _ => 'Загрузка',
                },
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        actions: [
          if (section.directory && directId == null)
            IconButton(
              icon: const Icon(Icons.calendar_today_outlined),
              tooltip: 'Показать на дату',
              onPressed: () async {
                final value = await _chooseDate(context, asOf);
                if (mounted && value != null) {
                  setState(() {
                    asOf = value == _today() ? null : value;
                    offset = 0;
                    selected = null;
                  });
                }
              },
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
                        id: directId!,
                        reviewRequest: widget.screen._reviewRequest,
                        rights: rights,
                        asOf: asOf,
                        knownAt: section.directory ? knownAt : null,
                        editInitially: widget.screen.editInitially,
                        issueId: widget.screen._issueId,
                      );
                    }
                    final version = snapshot.value;
                    final src = _map(version?['sources']);
                    final date = asOf == null ? 'На сегодня' : _date(asOf);
                    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
                    final header = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!typing)
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                const SizedBox(width: 4),
                                for (final item in tabs)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 4),
                                    child: TextButton.icon(
                                      style: TextButton.styleFrom(
                                        backgroundColor: item == section
                                            ? AppTheme.accent(
                                                context,
                                              ).withAlpha(25)
                                            : null,
                                        foregroundColor: item == section
                                            ? _accentText(context)
                                            : Theme.of(
                                                context,
                                              ).colorScheme.onSurfaceVariant,
                                      ),
                                      onPressed: () => change(item),
                                      icon: Icon(item.icon, size: 18),
                                      label: Text(item.title),
                                    ),
                                  ),
                                if (canCompare)
                                  TextButton.icon(
                                    onPressed: () => Navigator.push<void>(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const RegistryGisReportScreen(),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.compare_arrows_rounded,
                                      size: 19,
                                    ),
                                    label: const Text('Сверка с ГИС ЖКХ'),
                                  ),
                                TextButton.icon(
                                  onPressed: () => _dialog<void>(
                                    context,
                                    const _RevisionHistory(),
                                  ),
                                  icon: const Icon(
                                    Icons.history_rounded,
                                    size: 19,
                                  ),
                                  label: const Text('История версий'),
                                ),
                                const _DeadlineButton(),
                                if (rights.allows('curate')) ...[
                                  TextButton.icon(
                                    onPressed: () => _dialog<void>(
                                      context,
                                      _FeedbackBoard(rights),
                                    ),
                                    icon: const Icon(
                                      Icons.forum_outlined,
                                      size: 19,
                                    ),
                                    label: const Text('Обращения'),
                                  ),
                                  TextButton.icon(
                                    onPressed: () => _dialog<void>(
                                      context,
                                      const _QualityBoard(),
                                    ),
                                    icon: const Icon(
                                      Icons.analytics_outlined,
                                      size: 19,
                                    ),
                                    label: const Text('Качество данных'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        Padding(
                          key: const ValueKey('registry-query'),
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: IosSearchBar(
                                  controller: search,
                                  onChanged: setQuery,
                                  onClear: () => setQuery(''),
                                  onSubmitted: () => setQuery(search.text),
                                  hintText: switch (section) {
                                    _Section.houses => 'Адрес или название УК',
                                    _Section.organizations =>
                                      'УК, ИНН или лицензия',
                                    _Section.imports => 'Файл или территория',
                                    _Section.issues => 'Вопрос, адрес или ИНН',
                                  },
                                ),
                              ),
                              if (section.directory ||
                                  section == _Section.issues)
                                IconButton(
                                  tooltip: 'Фильтры',
                                  onPressed: filters,
                                  icon: Badge(
                                    isLabelVisible: activeFilters.isNotEmpty,
                                    label: Text('${activeFilters.length}'),
                                    child: const Icon(Icons.tune_rounded),
                                  ),
                                ),
                              if (section == _Section.houses &&
                                  _canExport(permissions))
                                IconButton(
                                  tooltip: 'Выгрузить дома в Excel',
                                  onPressed: exporting ? null : export,
                                  icon: exporting
                                      ? const SizedBox.square(
                                          dimension: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.file_download_outlined,
                                        ),
                                ),
                            ],
                          ),
                        ),
                        if (!typing &&
                            section == _Section.organizations &&
                            rights.canEditCompanies &&
                            asOf == null &&
                            knownAt == null &&
                            version?['revision'] is int)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Tooltip(
                              message: 'Добавить УО',
                              child: FilledButton.icon(
                                onPressed: () => _editCompany(
                                  context,
                                  rights,
                                  null,
                                  version!['revision'],
                                ),
                                icon: const Icon(Icons.add_business_outlined),
                                label: const Text('Добавить УО'),
                              ),
                            ),
                          ),
                        if (!typing &&
                            section == _Section.imports &&
                            rights.canUpload)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: FilledButton.icon(
                              onPressed: () async {
                                final id = await _startUpload(context, rights);
                                if (id != null && context.mounted) {
                                  _open(context, importId: id);
                                }
                              },
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('Загрузить файл'),
                            ),
                          ),
                        if (!typing)
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              child: Row(
                                children: [
                                  if (section.directory) ...[
                                    InkWell(
                                      onTap: asOf == null
                                          ? null
                                          : () => setState(() {
                                              asOf = null;
                                              offset = 0;
                                              selected = null;
                                            }),
                                      child: _badge(
                                        date + (asOf == null ? '' : '  ✕'),
                                        AppTheme.accent(context),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  if (activeFilters.isNotEmpty)
                                    Text(
                                      '${activeFilters.join(' · ')}  ·  ',
                                      style: TextStyle(
                                        color: _accentText(context),
                                        fontSize: 12,
                                      ),
                                    ),
                                  Text(
                                    [
                                      'Общий реестр Республики Дагестан',
                                      rights.canWrite
                                          ? 'Оператор'
                                          : 'Только чтение',
                                      if (snapshot.hasError)
                                        'Нет сведений о версии'
                                      else if (version != null)
                                        'Версия ${version['revision']}',
                                      if (version?['updated_at'] != null)
                                        'Обновлено ${_publicationTime(version?['updated_at'])}',
                                      if (rights.allows('curate') &&
                                          version?['open_issues'] != null)
                                        'На проверке · ${version?['open_issues']}',
                                      for (final key in src.keys)
                                        if (src[key] != null)
                                          '${_source(key)} ${_date(src[key])}',
                                    ].join('  ·  '),
                                    style: _muted(context),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                    return LayoutBuilder(
                      builder: (context, box) {
                        final wide = box.maxWidth >= 940;
                        return Padding(
                          padding: EdgeInsets.fromLTRB(
                            wide ? 20 : 10,
                            0,
                            wide ? 20 : 10,
                            10,
                          ),
                          child: Column(
                            children: [
                              if (box.maxHeight > 310 || typing) header,
                              Expanded(
                                child: _results(
                                  rights,
                                  wide,
                                  _integer(version?['revision']),
                                ),
                              ),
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

  Widget _results(RegistryAccess rights, bool wide, int? revision) {
    final request = registryRequest(section.route, {
      'limit': limit,
      'offset': offset,
      ..._parameters(q),
    });
    return _Load(
      request: request,
      builder: (response) {
        final rows = _items(response['items']);
        final total = _integer(response['total']) ?? rows.length;
        if (rows.isEmpty) {
          return _empty(
            q.isNotEmpty || activeFilters.isNotEmpty
                ? 'Совпадений нет'
                : switch (section) {
                    _Section.houses => 'Домов пока нет',
                    _Section.organizations => 'Организаций пока нет',
                    _Section.imports => 'Загрузок пока нет',
                    _Section.issues => 'Открытых вопросов нет',
                  },
            q.isNotEmpty || activeFilters.isNotEmpty
                ? 'Попробуйте другой запрос или сбросьте фильтры.'
                : section == _Section.imports
                ? 'Выберите источник и файл для предварительной проверки.'
                : 'Результаты появятся после обновления реестра.',
            action: offset == 0
                ? null
                : TextButton(
                    onPressed: () => setState(() => offset = 0),
                    child: const Text('К началу'),
                  ),
          );
        }
        final item = rows.firstWhere(
          (r) => r['id'] == selected,
          orElse: () => rows.first,
        );
        final current = _integer(response['revision']) ?? revision;
        final categories = _map(response['category_counts']);
        final stages = _map(response['status_counts']);
        final curate =
            section == _Section.issues &&
            current != null &&
            rights.canPublish &&
            rights.allows('curate');
        final group = [
          if (curate && chosenRevision == current)
            for (final r in rows)
              if (chosenIssues.contains(r['id']) && _canGroup(r, rights)) r,
        ];
        final list = IosGlassCard(
          child: Column(
            children: [
              if (section == _Section.issues &&
                  (categories.isNotEmpty || stages.isNotEmpty) &&
                  MediaQuery.viewInsetsOf(context).bottom == 0 &&
                  MediaQuery.sizeOf(context).height >= 540)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final entry in [
                        ...stages.entries,
                        ...categories.entries,
                      ])
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: ChoiceChip(
                            label: Text(
                              '${_issueStates[entry.key] ?? entry.key} · ${entry.value}',
                            ),
                            selected:
                                issueState == entry.key ||
                                category == entry.key,
                            onSelected: (v) => setState(() {
                              if (_issueStates.containsKey(entry.key)) {
                                issueState = v ? entry.key : 'all';
                              } else {
                                category = v ? entry.key : '';
                              }
                              offset = 0;
                              selected = null;
                              chosenIssues.clear();
                            }),
                          ),
                        ),
                    ],
                  ),
                ),
              if (group.isNotEmpty)
                _GroupAction(
                  rows: group,
                  rights: rights,
                  revision: current!,
                  clear: () => setState(chosenIssues.clear),
                ),
              _Pager(
                total: total,
                offset: offset,
                limit: limit,
                onPage: (next) => setState(() {
                  offset = next;
                  selected = null;
                  chosenIssues.clear();
                }),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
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
                            houseId: section == _Section.houses ? id : null,
                            companyId: section == _Section.organizations
                                ? id
                                : null,
                            importId: section == _Section.imports ? id : null,
                            asOf: section.directory ? asOf : null,
                            knownAt: section.directory ? knownAt : null,
                          );
                        }
                      },
                    );
                    if (!curate || !_canGroup(row, rights)) return card;
                    final homogeneous =
                        group.isEmpty || _groupOf(group.first) == _groupOf(row);
                    return Row(
                      children: [
                        Tooltip(
                          message: homogeneous
                              ? 'Выбрать вопрос № $id'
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
        if (!wide) return list;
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
                      key: ValueKey((section, item['id'], asOf, knownAt)),
                      section: section,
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
