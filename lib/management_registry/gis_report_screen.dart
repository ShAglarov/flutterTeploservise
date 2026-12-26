import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../services/file_export_helper.dart';
import '../services/location_service.dart';
import '../services/permission_service.dart';
import '../services/realtime_event_bus.dart';
import '../services/tenant_service.dart';
import '../utils/app_theme.dart';
import '../utils/network_errors.dart';
import '../widgets/ios_ui.dart';
import 'management_registry_screen.dart';
import 'map_link_dialog.dart';
import 'map_navigation.dart';
import 'map_registry.dart';
import 'registry_service.dart';

const _basisLabels = {
  'license_registry': 'Реестр лицензий',
  'competition': 'По результатам конкурса',
  'temporary_order': 'Временное управление',
};
const _resultLabels = {
  'issues': 'Не размещены',
  'missing': 'Нет УО',
  'mismatch': 'Другая УО',
  'match': 'Совпадают',
  'unchecked': 'Без сверки',
};
const _workLabels = {
  'unconfirmed': 'Без подтверждения',
  'needs_link': 'Сопоставить дом',
  'needs_assignment': 'Проверить управление',
};
const _linkFilters = {
  'ambiguous': 'Несколько вариантов',
  'unmatched': 'Адрес не найден',
  'conflict': 'Конфликт адресов',
  'changed': 'Адрес изменился',
  'unlinked': 'Связь снята',
};
const _flag = 'не размещен в ГИС ЖКХ';

final registryGisReportProvider = FutureProvider.autoDispose<RegistryData>((
  ref,
) {
  final service = ref.watch(registryServiceProvider);
  ref.listen(isOfflineProvider, (wasOffline, offline) {
    if (wasOffline == true && !offline && ref.mounted) ref.invalidateSelf();
  });
  if (ref.read(isOfflineProvider)) {
    return Future.error(StateError('Нет связи с сервером'));
  }
  void refresh() {
    if (ref.mounted && !ref.read(isOfflineProvider)) ref.invalidateSelf();
  }

  // Missed events are possible with a sleeping tab or a disconnected socket.
  final poll = Timer.periodic(const Duration(minutes: 5), (_) => refresh());
  ref.onDispose(poll.cancel);
  final updates = ref
      .watch(realtimeEventBusProvider)
      .onEntitiesCoalesced(
        {'saved_location', 'management_company', 'system'},
        readsFromServer: true,
        window: const Duration(milliseconds: 400),
      )
      .listen((_) => refresh());
  ref.onDispose(updates.cancel);
  // A fixed-term order can end without a new import or a network event.
  final now = DateTime.now().toUtc().add(const Duration(hours: 3));
  final midnight = DateTime.utc(now.year, now.month, now.day + 1);
  final timer = Timer(
    midnight.difference(now) + const Duration(seconds: 1),
    refresh,
  );
  ref.onDispose(timer.cancel);
  return service.get('/gis-report');
});

String _text(Object? value, [String empty = '']) {
  final s = value?.toString().trim() ?? '';
  return s.isEmpty ? empty : s;
}

String _day(Object? value) {
  final iso = _text(value);
  return RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(iso)
      ? iso.substring(0, 10).split('-').reversed.join('.')
      : iso;
}

String _normalize(String value) => value
    .toLowerCase()
    .replaceAll('ё', 'е')
    .replaceAll(RegExp(r'[^а-яa-z0-9]+'), ' ')
    .trim();

String _status(RegistryData row) => switch (row['status']) {
  'missing' => 'missing',
  'mismatch' => 'mismatch',
  'match' => 'match',
  _ => 'unchecked',
};

bool _issue(RegistryData row) =>
    const {'missing', 'mismatch'}.contains(_status(row));

// Address matching, an active management decision and the GIS comparison
// are independent. In particular a GIS snapshot can be missing for a house
// whose organization is fully confirmed.
bool _linked(RegistryData row) =>
    row['house_id'] is int &&
    const {null, 'manual', 'matched'}.contains(row['link_status']);

bool _confirmed(RegistryData row) =>
    _linked(row) &&
    (row.containsKey('registry_status')
        ? row['registry_status'] == 'confirmed'
        : row['company_id'] is int && _basisLabels.containsKey(row['basis']));

String _linkLabel(RegistryData row) => switch (row['link_status']) {
  'manual' => 'Сопоставлен вручную',
  'ambiguous' => 'Несколько похожих адресов',
  'unmatched' => 'Адрес не найден в реестре',
  'conflict' => 'Конфликт адресов',
  'changed' => 'Адрес изменился',
  'unlinked' => 'Связь снята',
  _ => _linked(row) ? 'Адрес сопоставлен' : 'Адрес не сопоставлен',
};

String _assignmentLabel(RegistryData row) => !_linked(row)
    ? 'Сначала сопоставьте дом'
    : switch (row['registry_status']) {
        'conflict' => 'Спорное назначение УО',
        'basis_review' => 'Проверьте основание',
        _ =>
          _confirmed(row)
              ? 'Управление подтверждено'
              : 'Управление не подтверждено',
      };

String _reason(RegistryData row) => _text(row['reason'], switch (_status(row)) {
  'missing' => 'В ГИС ЖКХ не указана управляющая организация',
  'mismatch' => 'В ГИС ЖКХ указана другая управляющая организация',
  'match' => 'УО совпадает с ГИС ЖКХ',
  _ => 'Сверка не выполнена',
});

String _basis(RegistryData row) =>
    _basisLabels[row['basis']] ?? 'Основание не подтверждено';

/// Group only by the expected organization. A conflicting GIS value may
/// appear in several groups but must never become the owner of the issue.
class GisCompanyGroup {
  GisCompanyGroup(this.id, RegistryData row)
    : name = _text(row['company_name'], 'Без подтверждённой УО'),
      inn = _text(row['expected_inn']);

  final String id, name, inn;
  final List<RegistryData> visible = [];
  int total = 0, missing = 0, mismatch = 0;
  int get issues => missing + mismatch;

  void add(RegistryData row, bool show) {
    total++;
    if (_status(row) == 'missing') missing++;
    if (_status(row) == 'mismatch') mismatch++;
    if (show) visible.add(row);
  }
}

/// Counts reflect the address / company / basis filters, before the result
/// selection. Users can switch between issue types without losing the totals.
class GisReportSelection {
  GisReportSelection(
    Iterable<RegistryData> rows, {
    String query = '',
    String basis = 'all',
    String status = 'all',
  }) {
    final terms = _normalize(
      query,
    ).split(' ').where((s) => s.isNotEmpty).toList();
    final index = <String, GisCompanyGroup>{};
    for (final row in rows) {
      if (basis != 'all' && row['basis'] != basis) continue;
      if (terms.isNotEmpty) {
        final haystack = _normalize(
          [
            row['address'],
            row['company_name'],
            row['expected_inn'],
            row['expected_ogrn'],
            row['gis_company_name'],
            row['gis_inn'],
            row['gis_ogrn'],
            row['number'],
          ].whereType<Object>().join(' '),
        );
        if (!terms.every(haystack.contains)) continue;
      }
      final result = _status(row);
      total++;
      final hasLink = _linked(row), hasDecision = _confirmed(row);
      final link = hasLink
          ? null
          : _linkFilters.containsKey(row['link_status'])
          ? row['link_status'] as String
          : 'unmatched';
      if (link != null) linkCounts[link] = linkCounts[link]! + 1;
      if (hasLink) linked++;
      if (hasDecision) confirmed++;
      counts[result] = counts[result]! + 1;
      if (_issue(row)) counts['issues'] = counts['issues']! + 1;
      final key = row['company_id'] != null
          ? 'id-${row['company_id']}'
          : _text(row['expected_inn']).isNotEmpty
          ? 'inn-${row['expected_inn']}'
          : 'name-${_text(row['company_name'])}';
      final group = index.putIfAbsent(key, () => GisCompanyGroup(key, row));
      group.add(
        row,
        status == 'all' ||
            status == result ||
            status == link ||
            status == 'needs_link' && !hasLink ||
            status == 'needs_assignment' && hasLink && !hasDecision ||
            status == 'unconfirmed' && !hasDecision ||
            status == 'issues' && _issue(row),
      );
    }
    groups.addAll(index.values.where((g) => g.visible.isNotEmpty));
    groups.sort((a, b) {
      final order = b.issues.compareTo(a.issues);
      return order != 0 ? order : a.name.compareTo(b.name);
    });
    for (final group in groups) {
      group.visible.sort(
        (a, b) => _text(a['address']).compareTo(_text(b['address'])),
      );
      shown += group.visible.length;
    }
  }

  final counts = {for (final key in _resultLabels.keys) key: 0};
  final linkCounts = {for (final key in _linkFilters.keys) key: 0};
  final groups = <GisCompanyGroup>[];
  int total = 0, shown = 0, linked = 0, confirmed = 0;
  Map<String, int> get workCounts => {
    'unconfirmed': total - confirmed,
    'needs_link': total - linked,
    'needs_assignment': linked - confirmed,
  };
  int get checked => total - counts['unchecked']!;
  List<RegistryData> get rows => [for (final g in groups) ...g.visible];
}

final _formula = RegExp(
  r'^[\s\u0000-\u001F\u007F\u200B-\u200F\uFEFF]*[=+@\-＝＋＠－]',
);
String _cell(Object? value) {
  var text = _text(value).replaceAll(RegExp(r'[\r\n\t\x00]+'), ' ');
  if (_formula.hasMatch(text)) text = "'$text";
  return '"${text.replaceAll('"', '""')}"';
}

/// Russian Excel accepts UTF-8 BOM and semicolon-delimited CSV. Quote every
/// column and neutralize formula prefixes even after invisible characters.
Uint8List registryGisCsv(
  ({List<RegistryData> rows, String date, int revision}) input,
) {
  final out = StringBuffer('\uFEFF');
  void line(List<Object?> values) =>
      out.write('${values.map(_cell).join(';')}\r\n');
  line([
    'УО по документам',
    'ИНН по документам',
    'ОГРН по документам',
    'Адрес МКД',
    'Основание',
    'Номер документа или лицензии',
    'УО в выгрузке ГИС ЖКХ',
    'ИНН по ГИС ЖКХ',
    'ОГРН по ГИС ЖКХ',
    'Дата сведений ГИС ЖКХ',
    'Дата загрузки ГИС ЖКХ',
    'Результат',
    'Отметка',
    'Причина',
    'Дата сверки',
    'Версия реестра',
    'ID дома на карте',
    'ID дома в реестре',
    'Сопоставление адреса',
    'Подтверждение управления',
  ]);
  for (final r in input.rows) {
    line([
      r['company_name'],
      r['expected_inn'],
      r['expected_ogrn'],
      r['address'],
      _basis(r),
      r['number'],
      r['gis_company_name'],
      r['gis_inn'],
      r['gis_ogrn'],
      _day(r['gis_date']),
      _day(r['gis_imported_on']),
      _resultLabels[_status(r)],
      _issue(r) ? _flag : '',
      _reason(r),
      _day(input.date),
      input.revision,
      r['location_id'],
      r['house_id'],
      _linkLabel(r),
      _assignmentLabel(r),
    ]);
  }
  return utf8.encode(out.toString());
}

bool _canRead(PermissionSnapshot rights) =>
    rights.hasPermission(PermissionKey.savedLocationRead) &&
    rights.hasPermission(PermissionKey.managementCompanyRead);

bool _canExport(PermissionSnapshot rights) =>
    _canRead(rights) &&
    rights.hasPermission(PermissionKey.dataExport) &&
    rights.hasPermission(PermissionKey.managementCompanyExport);

Color _color(BuildContext context, String result) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  // The accent colors are meant for fills. Give labels enough contrast
  // against the tinted cards in both themes.
  Color ink(Color accent) => Color.lerp(
    accent,
    colors.onSurface,
    theme.brightness == Brightness.dark ? .16 : .46,
  )!;
  return switch (result) {
    'match' => ink(AppTheme.green(context)),
    'missing' => ink(AppTheme.orange(context)),
    'mismatch' => colors.tertiary,
    'issues' => colors.error,
    _ => colors.onSurfaceVariant,
  };
}

IconData _resultIcon(String result) => switch (result) {
  'missing' => Icons.business_outlined,
  'mismatch' => Icons.compare_arrows_rounded,
  'match' => Icons.check_circle_outline_rounded,
  'issues' => Icons.report_problem_outlined,
  _ => Icons.help_outline_rounded,
};

class RegistryGisReportScreen extends ConsumerWidget {
  const RegistryGisReportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(permissionStateProvider);
    final allowed = _canRead(rights);
    final offline = ref.watch(isOfflineProvider);
    final report = allowed ? ref.watch(registryGisReportProvider) : null;
    void reload() => ref.invalidate(registryGisReportProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Сверка с ГИС ЖКХ'),
        actions: [
          if (allowed && !offline)
            IconButton(
              tooltip: 'Обновить сверку',
              onPressed: reload,
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
      body: IosAdaptiveBody(
        maxWidth: 1180,
        child: allowed && offline && report?.hasValue != true
            ? const Center(
                child: Text('Нет связи. Сверка обновится при подключении.'),
              )
            : report == null
            ? const Center(
                child: Text(
                  'Нужны права на просмотр домов и управляющих компаний.',
                ),
              )
            : report.when(
                skipLoadingOnRefresh: true,
                data: (data) => _Report(
                  key: ObjectKey(ref.watch(registryServiceProvider)),
                  data: data,
                  canExport:
                      !offline && _canExport(rights) && !report.isLoading,
                  canLink:
                      rights.hasPermission(PermissionKey.savedLocationUpdate) &&
                      !report.isLoading &&
                      !offline,
                ),
                loading: () =>
                    const Center(child: CircularProgressIndicator.adaptive()),
                error: (e, _) => Center(
                  child: SingleChildScrollView(
                    child: IosEmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: 'Не удалось получить сверку',
                      subtitle: humanizeError(e),
                      action: OutlinedButton(
                        onPressed: reload,
                        child: const Text('Повторить'),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _Report extends ConsumerStatefulWidget {
  const _Report({
    required this.data,
    required this.canExport,
    required this.canLink,
    super.key,
  });
  final RegistryData data;
  final bool canExport, canLink;
  @override
  ConsumerState<_Report> createState() => _ReportState();
}

class _ReportState extends ConsumerState<_Report> with WidgetsBindingObserver {
  final _search = TextEditingController();
  final _expanded = <String>{};
  String _statusFilter = 'issues', _basisFilter = 'all';
  bool _exporting = false, _showChecks = false;
  int? _linking;
  late GisReportSelection _selection;
  List<RegistryData> get _items =>
      (widget.data['items'] as List).cast<RegistryData>();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!_items.any(_issue)) _statusFilter = 'all';
    _select();
  }

  @override
  void didUpdateWidget(_Report oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.data, oldWidget.data)) _select();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted &&
        state == AppLifecycleState.resumed &&
        !ref.read(isOfflineProvider)) {
      ref.invalidate(registryGisReportProvider);
    }
  }

  void _select() {
    _selection = GisReportSelection(
      _items,
      query: _search.text,
      basis: _basisFilter,
      status: _statusFilter,
    );
  }

  void _filter({String? status, String? basis}) => setState(() {
    _basisFilter = basis ?? _basisFilter;
    _statusFilter = status ?? _statusFilter;
    _select();
    if (_workLabels.containsKey(_statusFilter) ||
        _linkFilters.containsKey(_statusFilter)) {
      _expanded.addAll(_selection.groups.map((group) => group.id));
    }
  });

  Future<void> _export() async {
    if (_exporting || !widget.canExport || _selection.shown == 0) return;
    final session = TenantService.sessionGeneration;
    final report = widget.data;
    final selection = _selection;
    final date = _text(report['date']);
    final version = report['revision'] as int;
    setState(() => _exporting = true);
    try {
      final bytes = await compute(registryGisCsv, (
        rows: selection.rows,
        date: date,
        revision: version,
      ));
      if (!mounted ||
          !widget.canExport ||
          session != TenantService.sessionGeneration ||
          !identical(report, widget.data) ||
          !identical(selection, _selection) ||
          !_canExport(ref.read(permissionStateProvider))) {
        return;
      }
      await FileExportHelper.exportBytes(
        bytes: bytes,
        fileName: 'Сверка с ГИС ЖКХ $date вер. $version.csv',
        mimeType: 'text/csv;charset=utf-8',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось сохранить CSV.')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selection = _selection;
    final offline = ref.watch(isOfflineProvider);
    final entries = <Object>[
      for (final g in selection.groups) ...[
        g,
        if (_expanded.contains(g.id)) ...g.visible,
      ],
    ];
    return RefreshIndicator(
      onRefresh: () async {
        if (offline) return;
        try {
          ref.invalidate(registryGisReportProvider);
          await ref.read(registryGisReportProvider.future);
        } catch (_) {
          // The parent renders the server error and retry action.
        }
      },
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 48),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: entries.isEmpty ? 2 : entries.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) return _summary(context, offline);
          if (entries.isEmpty) {
            return IosEmptyState(
              icon: Icons.fact_check_outlined,
              title: _items.isEmpty
                  ? 'Нет домов для сверки'
                  : selection.total > 0 &&
                        selection.checked == 0 &&
                        _statusFilter == 'issues'
                  ? 'Эти дома ещё не проверены'
                  : selection.total > 0 && _statusFilter == 'issues'
                  ? 'Среди проверенных домов расхождений нет'
                  : 'Нет домов с такими условиями',
              subtitle: _items.isEmpty
                  ? 'В этом отчёте учитываются МКД вашей организации.'
                  : selection.total > 0
                  ? 'Посмотрите другие результаты с теми же условиями поиска.'
                  : 'Измените запрос или выберите другое основание.',
              action: _items.isEmpty
                  ? null
                  : OutlinedButton(
                      onPressed: selection.total > 0
                          ? () => _filter(status: 'all')
                          : _clear,
                      child: Text(
                        selection.total > 0
                            ? 'Показать все результаты'
                            : 'Сбросить фильтры',
                      ),
                    ),
            );
          }
          final entry = entries[index - 1];
          if (entry is GisCompanyGroup) return _group(context, entry);
          return _house(context, entry as RegistryData);
        },
      ),
    );
  }

  void _clear() {
    _search.clear();
    _filter(status: 'all', basis: 'all');
  }

  Widget _summary(BuildContext context, bool offline) {
    final theme = Theme.of(context);
    final dates =
        _items
            .map((r) => _text(r['gis_date']))
            .where((v) => v.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final period = switch (dates.length) {
      0 => 'Дата выгрузки ГИС не указана',
      1 => 'Сведения ГИС на ${_day(dates.first)}',
      _ => 'Сведения ГИС с ${_day(dates.first)} по ${_day(dates.last)}',
    };
    final compact = MediaQuery.sizeOf(context).width < 620;
    final showChecks = !compact || _showChecks;
    final selected =
        _resultLabels[_statusFilter] ??
        _workLabels[_statusFilter] ??
        _linkFilters[_statusFilter] ??
        'Все результаты';
    final allOpen = _selection.groups.every((g) => _expanded.contains(g.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (offline)
          Text(
            'Нет связи. Показаны последние сведения. После подключения отчёт обновится.',
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        Text(
          'Только дома вашей организации',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Сравниваем управляющую организацию по документам с выгрузкой ГИС ЖКХ.',
        ),
        const SizedBox(height: 2),
        Text(
          'Сверка на ${_day(widget.data['date'])} · Реестр № ${widget.data['revision']}\n$period',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 12),
        IosGlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Проверено ${_selection.checked} из ${_selection.total} МКД',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    ChoiceChip(
                      label: const Text('Все результаты'),
                      selected: _statusFilter == 'all',
                      onSelected: (_) => _filter(status: 'all'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, box) {
                  final scaled =
                      MediaQuery.textScalerOf(context).scale(13) / 13;
                  final cols = box.maxWidth > 735 * scaled
                      ? 5
                      : box.maxWidth < 210 * scaled
                      ? 1
                      : 2;
                  final width = (box.maxWidth - 8 * (cols - 1)) / cols;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in _resultLabels.entries)
                        SizedBox(
                          width: item.key == 'issues' && cols == 2
                              ? box.maxWidth
                              : width,
                          child: _metric(context, item.key, item.value),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              Text(
                _statusFilter == 'unchecked'
                    ? 'Сверка невозможна без адреса, подтверждённой УО или данных ГИС. Откройте дом, чтобы узнать причину.'
                    : '«Не размещены» — в выгрузке нет УО или её данные расходятся с документами. На портале сведения могли измениться.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, box) {
                  final search = IosSearchBar(
                    key: const Key('gis-query'),
                    controller: _search,
                    hintText: 'Адрес, УО или ИНН',
                    onChanged: (_) => _filter(),
                  );
                  final basis = DropdownButtonFormField<String>(
                    key: ValueKey('gis-basis-$_basisFilter'),
                    initialValue: _basisFilter,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Основание',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      for (final item in {
                        'all': 'Все основания',
                        ..._basisLabels,
                      }.entries)
                        DropdownMenuItem(
                          value: item.key,
                          child: Text(
                            item.value,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => _filter(basis: value),
                  );
                  return box.maxWidth >= 640
                      ? Row(
                          children: [
                            Expanded(child: search),
                            const SizedBox(width: 14),
                            SizedBox(width: 300, child: basis),
                          ],
                        )
                      : Column(
                          children: [search, const SizedBox(height: 14), basis],
                        );
                },
              ),
              const SizedBox(height: 14),
              if (compact)
                TextButton.icon(
                  key: const Key('gis-checks-toggle'),
                  icon: Icon(
                    showChecks ? Icons.expand_less : Icons.expand_more,
                  ),
                  label: Text(
                    showChecks
                        ? 'Скрыть фильтры по реестру'
                        : 'Адрес и управление · требуют проверки ${_selection.total - _selection.confirmed}',
                  ),
                  onPressed: () => setState(() => _showChecks = !showChecks),
                ),
              if (showChecks) ...[
                if (!compact) const Divider(height: 12),
                Text(
                  'Адрес и основание управления',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Адресов сопоставлено ${_selection.linked} · Управление подтверждено ${_selection.confirmed}',
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final item in _workLabels.entries)
                      ChoiceChip(
                        key: Key('gis-filter-${item.key}'),
                        label: Text(
                          '${item.value} · ${_selection.workCounts[item.key]}',
                        ),
                        selected: _statusFilter == item.key,
                        showCheckmark: false,
                        onSelected: (on) =>
                            _filter(status: on ? item.key : 'all'),
                      ),
                  ],
                ),
                if (_selection.linked < _selection.total ||
                    _linkFilters.containsKey(_statusFilter)) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Почему адрес не сопоставлен',
                    style: theme.textTheme.titleSmall,
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final item in _linkFilters.entries)
                        if (_selection.linkCounts[item.key]! > 0 ||
                            _statusFilter == item.key)
                          ChoiceChip(
                            key: Key('gis-filter-${item.key}'),
                            label: Text(
                              '${item.value} · ${_selection.linkCounts[item.key]}',
                            ),
                            selected: _statusFilter == item.key,
                            showCheckmark: false,
                            onSelected: (on) =>
                                _filter(status: on ? item.key : 'all'),
                          ),
                    ],
                  ),
                ],

                if (_selection.confirmed < _selection.total)
                  Text(
                    'Дома без подтверждённого адреса или УО входят в «Без сверки».',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 4,
          spacing: 10,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Дома по УО из документов',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text('$selected · МКД в выборке ${_selection.shown}'),
              ],
            ),
            if (_selection.groups.isNotEmpty)
              TextButton.icon(
                key: const Key('gis-toggle-houses'),
                icon: Icon(allOpen ? Icons.unfold_less : Icons.unfold_more),
                label: Text(allOpen ? 'Свернуть дома' : 'Показать дома'),
                onPressed: () => setState(() {
                  final keys = _selection.groups.map((g) => g.id);
                  if (allOpen) {
                    _expanded.removeAll(keys);
                  } else {
                    _expanded.addAll(keys);
                  }
                }),
              ),
            if (widget.canExport)
              OutlinedButton.icon(
                key: const Key('gis-export'),
                onPressed: _exporting || _selection.shown == 0 ? null : _export,
                icon: const Icon(Icons.download_outlined, size: 19),
                label: Text(
                  _exporting ? 'Готовим файл…' : 'Выгрузить выборку в CSV',
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _metric(BuildContext context, String key, String title) {
    final color = _color(context, key);
    final active = _statusFilter == key;
    final count = _selection.counts[key]!;
    return Semantics(
      selected: active,
      button: true,
      child: Material(
        color: color.withAlpha(active ? 29 : 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: color.withAlpha(active ? 175 : 0),
            width: 1.4,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('gis-filter-$key'),
          onTap: () => _filter(status: active ? 'all' : key),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '$count',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 24,
                              color: color,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Icon(
                      active ? Icons.check_circle : _resultIcon(key),
                      color: color,
                      size: 18,
                    ),
                  ],
                ),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _group(BuildContext context, GisCompanyGroup group) {
    final open = _expanded.contains(group.id);
    final theme = Theme.of(context);
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          group.name,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          [
            if (group.inn.isNotEmpty) 'ИНН ${group.inn}',
            'Всего МКД ${group.total}',
            'В выборке ${group.visible.length}',
          ].join(' · '),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    final totals = Wrap(
      spacing: 10,
      runSpacing: 6,
      children: [
        for (final item in {
          'missing': group.missing,
          'mismatch': group.mismatch,
          'issues': group.issues,
        }.entries)
          Text(
            '${_resultLabels[item.key]} ${item.value}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: item.key == 'issues'
                  ? FontWeight.w700
                  : FontWeight.w500,
              color: item.value > 0
                  ? _color(context, item.key)
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
    return IosGlassCard(
      key: Key('gis-group-${group.id}'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      onTap: () => setState(() {
        if (!_expanded.remove(group.id)) _expanded.add(group.id);
      }),
      child: Row(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => group.issues == 0
                  ? title
                  : box.maxWidth > 750
                  ? Row(
                      children: [
                        Expanded(child: title),
                        const SizedBox(width: 12),
                        Flexible(child: totals),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [title, const SizedBox(height: 10), totals],
                    ),
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            open ? Icons.expand_less : Icons.expand_more,
            color: AppTheme.accent(context),
          ),
        ],
      ),
    );
  }

  Future<void> _openHouse(int houseId) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ManagementRegistryScreen(houseId: houseId),
      ),
    );
    if (mounted) ref.invalidate(registryGisReportProvider);
  }

  Future<void> _link(RegistryData row) async {
    if (_linking != null || !widget.canLink) return;
    final id = row['location_id'] as int;
    final generation = TenantService.sessionGeneration;
    final report = widget.data;
    setState(() => _linking = id);
    void message(String text) => ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(text)));
    bool valid() => mounted && generation == TenantService.sessionGeneration;
    try {
      final location = await ref
          .read(locationServiceProvider)
          .getSavedLocation(id, requireServer: true);
      if (!mounted || !valid() || !widget.canLink) return;
      if (location.id != id || !identical(report, widget.data)) {
        message('Сведения обновились. Проверьте адрес и повторите выбор.');
        return;
      }
      final saved = await chooseRegistryLink(
        context,
        ref,
        location,
        row['house_id'] as int?,
      );
      if (!valid() || !saved) return;
      reloadRegistryMap(ref);
      ref.invalidate(registryGisReportProvider);
      message('Связь обновлена. Сверка будет пересчитана.');
    } catch (e) {
      if (valid()) message(humanizeError(e));
    } finally {
      if (mounted) setState(() => _linking = null);
    }
  }

  String _nextStep(RegistryData row) => switch (_status(row)) {
    'missing' => 'Проверьте на портале, появилась ли УО из документа.',
    'mismatch' => 'Сверьте ИНН и ОГРН, затем проверьте основание управления.',
    'match' => '',
    _ when !_linked(row) =>
      widget.canLink
          ? 'Сначала сопоставьте дом с адресом в реестре.'
          : 'Попросите редактора карты проверить связь с домом в реестре.',
    _ when !_confirmed(row) =>
      'Откройте историю и проверьте срок действия документа.',
    _ when row['gis_source'] == 'none' =>
      'Для сравнения нужна выгрузка ГИС ЖКХ по этому дому.',
    _ => 'Проверьте реквизиты УО и дату выгрузки ГИС ЖКХ.',
  };

  Widget _house(BuildContext context, RegistryData row) {
    final theme = Theme.of(context);
    final status = _status(row);
    final tone = _color(context, status);
    final nextStep = _nextStep(row);
    final date = _day(row['gis_date']);
    final uploaded = _day(row['gis_imported_on']);
    final number = _text(row['number']);
    final expected = _organization(
      context,
      'По документам',
      row['company_name'],
      row['expected_inn'],
      row['expected_ogrn'],
      [
        _basis(row),
        if (number.isNotEmpty) number.startsWith('№') ? number : '№ $number',
      ].join(' · '),
    );
    final actual = _organization(
      context,
      'Выгрузка ГИС ЖКХ',
      row['gis_company_name'],
      row['gis_inn'],
      row['gis_ogrn'],
      [
        if (row['gis_source'] != 'none')
          date.isEmpty ? 'Дата сведений не указана' : 'Сведения на $date',
        if (uploaded.isNotEmpty) 'Загружено $uploaded',
        if (const {'legacy', 'legacy_snapshot'}.contains(row['gis_source']))
          'По прежней привязке дома',
      ].join(' · '),
      empty: row['gis_source'] == 'none' ? 'Нет выгрузки' : 'Не указана',
    );
    return IosGlassCard(
      key: ValueKey('gis-location-${row['location_id']}'),
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(left: 10, top: 6),
      tintColor: tone,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _text(row['address'], 'Адрес не указан'),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tone.withAlpha(20),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_resultIcon(status), size: 17, color: tone),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _issue(row)
                              ? _resultLabels[status]!
                              : status == 'match'
                              ? 'УО совпадает с ГИС ЖКХ'
                              : 'Сверка не выполнена',
                          style: TextStyle(
                            color: tone,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_issue(row)) Text(_flag, style: TextStyle(color: tone)),
            ],
          ),
          const SizedBox(height: 6),
          if (_issue(row) || _text(row['reason']).isNotEmpty)
            Text(_reason(row), style: theme.textTheme.bodyMedium),
          Text(
            [
              _linkLabel(row),
              if (_linked(row)) _assignmentLabel(row),
            ].join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const Divider(height: 22),
          LayoutBuilder(
            builder: (context, box) => box.maxWidth >= 560
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: expected),
                      const SizedBox(width: 18),
                      Expanded(child: actual),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [expected, const SizedBox(height: 10), actual],
                  ),
          ),
          if (nextStep.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.arrow_forward_rounded, size: 18, color: tone),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(nextStep, style: theme.textTheme.bodyMedium),
                ),
              ],
            ),
          ],
          Wrap(
            spacing: 8,
            children: [
              if (widget.canLink && row['location_id'] is int)
                TextButton.icon(
                  key: Key("gis-link-${row['location_id']}"),
                  onPressed: _linking != null ? null : () => _link(row),
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: Text(
                    _linking == row['location_id']
                        ? 'Открываем…'
                        : _linked(row)
                        ? 'Проверить привязку'
                        : 'Сопоставить дом',
                  ),
                ),
              if (_linked(row))
                TextButton.icon(
                  onPressed: () => _openHouse(row['house_id'] as int),
                  icon: const Icon(Icons.history_rounded, size: 18),
                  label: Text(
                    _confirmed(row)
                        ? 'Основание и история'
                        : 'Проверить управление',
                  ),
                ),
              if (row['location_id'] is int)
                TextButton.icon(
                  onPressed: () => openRegistryLocation(
                    this.context,
                    ref,
                    row['location_id'] as int,
                  ),
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('Открыть на карте'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _organization(
    BuildContext context,
    String title,
    Object? name,
    Object? inn,
    Object? ogrn,
    String caption, {
    String empty = 'Не указана',
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          _text(name, empty),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        if (_text(inn).isNotEmpty) Text('ИНН $inn'),
        if (_text(ogrn).isNotEmpty) Text('ОГРН $ogrn'),
        if (caption.isNotEmpty) Text(caption, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
