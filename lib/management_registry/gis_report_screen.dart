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
import 'gis_manual_dialog.dart';
import 'gis_placement.dart';
import 'gis_placement_dialog.dart';
import 'management_registry_screen.dart';
import 'map_link_dialog.dart';
import 'map_navigation.dart';
import 'map_registry.dart';
import 'registry_service.dart';

const _basisLabels = registryBasisLabels;
const _associations = 'ТСЖ, ТСН и кооперативы из ГИС';
const _unconfirmedLabel = 'УК в ГИС без действующего основания';
const _resultLabels = {
  'issues': gisIssuesLabel,
  'missing': 'Нет УО',
  'mismatch': 'Другая УО',
  'match': 'Совпадают',
  'unchecked': 'Без сверки',
};
const _registryResults = {
  'issues': gisIssuesLabel,
  'match': 'УК совпадает',
  'unchecked': 'Без сверки',
};
const _reasons = {
  'absent': 'Нет дома в выгрузке',
  'missing': 'Нет УК',
  'mismatch': 'Другая УК',
};
const _workLabels = {
  'unconfirmed': 'Без подтверждения',
  'needs_link': 'Сопоставить дом',
  'needs_assignment': 'Проверить управление',
};
const _linkFilters = {
  'ambiguous': 'Несколько вариантов',
  'unmatched': 'Адрес не найден',
  'conflict': 'Спорная привязка',
  'changed': 'Адрес изменился',
  'unlinked': 'Связь снята',
};
const _possibleFilter = 'possible_gis_match';
// Placement concerns the house itself. Company comparisons never decide it.
const _placementFilters = {
  'placement_placed': 'Размещены',
  'placement_absent': 'Не размещены',
  'placement_unknown': 'Не проверены',
  'placement_manual': 'Статус указан вручную',
};
const _localFilters = {
  'gis_missing': 'В ГИС не указана УК',
  'gis_mismatch': 'В ГИС другая УК',
  'gis_other_record': 'УК в другой записи',
  'gis_manual': 'Уточнено вручную',
};

const _quickKeys = {..._localFilters, ..._placementFilters};

bool _placementCard(RegistryData row) =>
    row['location_id'] is int && row['can_set_gis_placement'] == true;

bool _manual(RegistryData row) => row['gis_source'] == 'manual';

bool _manualAbsent(RegistryData row) =>
    gisPlacementManual(row) && gisPlacement(row) == 'absent';

const _manualAbsenceLabel = 'Дом не размещён';

// An empty company field in a verified record is independent of whether the
// address is linked or management has been confirmed. Never infer it from null.
bool _emptyCompany(RegistryData row) =>
    (_manual(row) || row['other_record_kind'] != 'identified') &&
    _text(row['gis_company_name']).isEmpty &&
    _text(row['gis_inn']).isEmpty &&
    _text(row['gis_ogrn']).isEmpty &&
    (_status(row) == 'missing' ||
        (row['gis_missing'] == true &&
            _status(row) == 'unchecked' &&
            !registryGisPossible(row) &&
            !const {'none', 'invalid'}.contains(row['gis_source'])));

String _originalResult(RegistryData row) {
  final original = row['gis_original'];
  if (original is! RegistryData) return 'Нет исходных сведений';
  if (original['status'] == 'absent') return 'Дом отсутствует в выгрузке';
  if (_emptyCompany(original)) return 'УК не указана';
  if (original['gis_source'] == 'none') return 'Нет выгрузки';
  return _text(original['gis_company_name'], 'Нет подтверждённых данных');
}

const _newExport =
    'После уточнения загружены новые данные. Сверьте их с ГИС ЖКХ.';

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

bool _gisAssociation(RegistryData row) => gisAssociationOnly(row);

String _status(RegistryData row) => switch (row['status']) {
  'absent' => 'absent',
  _ when _gisAssociation(row) => 'unchecked',
  gisUnconfirmedStatus => gisUnconfirmedStatus,
  'missing' => 'missing',
  'mismatch' => 'mismatch',
  'match' => 'match',
  _ => 'unchecked',
};

bool _issue(RegistryData row) => _reasons.containsKey(_status(row));

// Address matching, an active management decision and the GIS comparison
// are independent. In particular a GIS snapshot can be missing for a house
// whose organization is fully confirmed.
bool _linked(RegistryData row) =>
    row['location_id'] is int &&
    row['house_id'] is int &&
    const {null, 'manual', 'matched'}.contains(row['link_status']);

bool _confirmed(RegistryData row) =>
    !_gisAssociation(row) &&
    !registryGisUnconfirmed(row) &&
    row['house_id'] is int &&
    (row.containsKey('registry_status')
        ? row['registry_status'] == 'confirmed'
        : row['company_id'] is int && _basisLabels.containsKey(row['basis']));

String _linkLabel(RegistryData row) => switch (row['link_status']) {
  _ when RegistryGisCard.reviewedHouseId(row) != null => 'Отдельная запись ГИС',
  _ when _gisAssociation(row) && !_linked(row) => 'По адресу из ГИС ЖКХ',
  'manual' => 'Сопоставлен вручную',
  'ambiguous' => 'Несколько похожих адресов',
  'unmatched' when row['house_id'] == null => 'Адрес не найден в реестре',
  'conflict' => 'Спорная привязка',
  'changed' => 'Адрес изменился',
  'unlinked' => 'Связь снята',
  _ when row['location_id'] == null => 'Нет связи с домом на карте',
  _ => _linked(row) ? 'Адрес сопоставлен' : 'Адрес не сопоставлен',
};

String _assignmentLabel(RegistryData row) =>
    _gisAssociation(row) || RegistryGisCard.reviewedHouseId(row) != null
    ? 'Управление по данным ГИС ЖКХ'
    : registryGisUnconfirmed(row)
    ? 'В реестре нет действующего назначения'
    : RegistryGisCard.addressOnly(row)
    ? RegistryGisCard.assignmentReason(row)
    : row['link_status'] == 'conflict'
    ? 'Нужно проверить привязку'
    : !_linked(row) && !_confirmed(row)
    ? 'Сначала сопоставьте дом'
    : switch (row['registry_status']) {
        'conflict' => 'Спорное назначение УО',
        'basis_review' => 'Проверьте основание',
        _ =>
          _confirmed(row)
              ? 'Управление подтверждено'
              : 'Управление не подтверждено',
      };

String _reason(RegistryData row) {
  if (_gisAssociation(row) && _status(row) != 'absent') {
    return 'Для товарищества или кооператива сверка с реестром лицензий не требуется.';
  }
  return _text(row['reason'], switch (_status(row)) {
    _ when registryGisPossible(row) =>
      'Проверьте, относятся ли две записи ГИС ЖКХ к одному дому.',
    gisUnconfirmedStatus => gisUnconfirmedReason,
    'absent' => 'Дом не найден в выгрузке ГИС ЖКХ вашей организации',
    'missing' => 'В ГИС ЖКХ не указана управляющая организация',
    'mismatch' => 'В ГИС ЖКХ указана другая управляющая организация',
    'match' => 'УО совпадает с ГИС ЖКХ',
    _ => 'Сверка не выполнена',
  });
}

String _basis(RegistryData row) => _gisAssociation(row)
    ? 'По данным ГИС ЖКХ'
    : _basisLabels[row['basis']] ?? 'Основание не подтверждено';

// Only map rows without a current appointment may use the GIS observation. A
// discrepancy always belongs to the company appointed by the documents.
bool _gisOnly(RegistryData row) =>
    !_confirmed(row) &&
    const {'unchecked', gisUnconfirmedStatus}.contains(_status(row)) &&
    _text(row['gis_company_name']).isNotEmpty;

class GisCompanyGroup {
  GisCompanyGroup(this.id, RegistryData row)
    : byGis = _gisOnly(row),
      name = _gisOnly(row)
          ? _text(row['gis_company_name'])
          : _text(row['company_name'], 'Без подтверждённой УО'),
      inn = _text(_gisOnly(row) ? row['gis_inn'] : row['expected_inn']);

  final String id, name, inn;
  final bool byGis;
  final List<RegistryData> visible = [];
  int total = 0, absent = 0, missing = 0, mismatch = 0, matched = 0;
  int get issues => absent + missing + mismatch;
  int unconfirmed = 0;
  int get unchecked => total - issues - matched - unconfirmed;

  void add(RegistryData row, bool show) {
    total++;
    if (_status(row) == 'absent') absent++;
    if (_status(row) == 'match') matched++;
    if (registryGisUnconfirmed(row)) unconfirmed++;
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
    final terms = _terms(query);
    final index = <String, GisCompanyGroup>{};
    for (final row in rows) {
      if (basis != 'all' && row['basis'] != basis) continue;
      if (!_matches(row, terms)) continue;
      final result = _status(row);
      total++;
      final hasLink = _linked(row), hasDecision = _confirmed(row);
      final association = _gisAssociation(row);
      if (association) associations++;
      final needsReview =
          !association &&
          result != gisUnconfirmedStatus &&
          RegistryGisCard.reviewedHouseId(row) == null;
      final link = hasLink || !needsReview
          ? null
          : _linkFilters.containsKey(row['link_status'])
          ? row['link_status'] as String
          : 'unmatched';
      if (link != null) linkCounts[link] = linkCounts[link]! + 1;
      if (hasLink) linked++;
      if (!hasDecision && needsReview) _unconfirmed++;
      if (hasLink && !hasDecision && needsReview) _needsAssignment++;
      if (hasDecision) confirmed++;
      counts[result] = (counts[result] ?? 0) + 1;
      if (registryGisPossible(row)) possible++;
      if (_issue(row)) counts['issues'] = counts['issues']! + 1;
      final key = _gisOnly(row)
          ? 'gis-${row['gis_ogrn']}-${row['gis_inn']}-${_normalize(_text(row['gis_company_name']))}'
          : row['company_id'] != null
          ? 'id-${row['company_id']}'
          : _text(row['expected_inn']).isNotEmpty
          ? 'inn-${row['expected_inn']}'
          : 'name-${_text(row['company_name'])}';
      final group = index.putIfAbsent(key, () => GisCompanyGroup(key, row));
      group.add(
        row,
        status == 'all' ||
            status == result ||
            _localMatch(row, status) ||
            status == _possibleFilter && registryGisPossible(row) ||
            status == link ||
            status == 'gis_association' && association ||
            status == 'needs_link' && link != null ||
            status == 'needs_assignment' &&
                hasLink &&
                !hasDecision &&
                needsReview ||
            status == 'unconfirmed' && !hasDecision && needsReview ||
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
  int _needsAssignment = 0, _unconfirmed = 0, associations = 0, possible = 0;
  Map<String, int> get workCounts => {
    'unconfirmed': _unconfirmed,
    'needs_link': linkCounts.values.fold(0, (a, b) => a + b),
    'needs_assignment': _needsAssignment,
  };
  int get checked => total - counts['unchecked']!;
  List<RegistryData> get rows => [for (final g in groups) ...g.visible];
}

List<String> _terms(String query) =>
    _normalize(query).split(' ').where((s) => s.isNotEmpty).toList();

bool _matches(RegistryData row, List<String> terms) {
  if (terms.isEmpty) return true;
  final text = _normalize(
    [
      row['address'],
      row['company_name'],
      row['expected_inn'],
      row['expected_ogrn'],
      row['gis_company_name'],
      row['gis_number'],
      ...?row['merge_numbers'] as List?,
      ...?row['merge_addresses'] as List?,
      row['possible_gis_number'],
      row['possible_gis_name'],
      row['possible_gis_ogrn'],
      row['possible_gis_address'],
      if (registryGisRecordLabel(row) != null) ...[
        row['other_gis_number'],
        row['other_gis_name'],
        row['other_gis_ogrn'],
        row['other_gis_address'],
      ],
      row['gis_inn'],
      row['gis_ogrn'],
      row['number'],
    ].whereType<Object>().join(' '),
  );
  return terms.every(text.contains);
}

bool _localMatch(RegistryData row, String filter) =>
    row['location_id'] is int &&
    switch (filter) {
      'gis_missing' => _emptyCompany(row),
      'gis_mismatch' => _status(row) == 'mismatch',
      'gis_manual' => _manual(row),
      'placement_manual' => _placementCard(row) && gisPlacementManual(row),
      'placement_placed' || 'placement_absent' || 'placement_unknown' =>
        _placementCard(row) && filter == 'placement_${gisPlacement(row)}',
      'gis_other_record' => registryGisRecordLabel(row) != null,
      _ => false,
    };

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
    'УО в ГИС ЖКХ по данным сверки',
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
    'Территория',
    'Начало управления',
    'Номер дома в ГИС ЖКХ',
    'Похожая запись · номер ГИС ЖКХ',
    'Похожая запись · адрес',
    'Похожая запись · УК по ГИС ЖКХ',
    'Похожая запись · ОГРН УК',
    'Источник сведений об УК в ГИС ЖКХ',
    'Ручное уточнение',
    'УО в исходной выгрузке ГИС ЖКХ',
    'ИНН в исходной выгрузке',
    'ОГРН в исходной выгрузке',
    'Дата исходной выгрузки',
    'Дата загрузки исходной выгрузки',
    'Проверка новых сведений',
    'Размещение дома в ГИС ЖКХ',
    'Источник статуса размещения',
    'Дата статуса размещения',
  ]);
  for (final r in input.rows) {
    final recordLabel = registryGisRecordLabel(r);
    final identified =
        recordLabel != null && r['other_record_kind'] == 'identified';
    final raw = r['gis_placement_original'] as RegistryData? ?? r;
    // The management observation keeps its import at the top level, even
    // when the placement flag suppresses its display in the report.
    final original = _manual(raw) ? r['gis_original'] as RegistryData? : raw;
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
      _manualAbsent(r)
          ? _manualAbsenceLabel
          : _gisAssociation(r)
          ? 'По данным ГИС ЖКХ'
          : RegistryGisCard.reviewedHouseId(r) != null
          ? RegistryGisCard.reviewLabel
          : registryGisPossible(r)
          ? gisPossibleLabel
          : registryGisUnconfirmed(r)
          ? gisUnconfirmedLabel
          : _reasons[_status(r)] ?? _registryResults[_status(r)],
      recordLabel != null && !identified
          ? recordLabel
          : _emptyCompany(r)
          ? gisIssueLabels['missing']
          : _issue(r)
          ? gisIssueLabels[_status(r)]
          : registryGisPossible(r)
          ? 'Требуется сравнить записи'
          : registryGisUnconfirmed(r)
          ? (_manual(r)
                ? 'УК указана в ГИС ЖКХ'
                : 'УК указана в выгрузке ГИС ЖКХ')
          : _status(r) == 'match'
          ? 'размещен в ГИС ЖКХ'
          : '',
      recordLabel == null
          ? _reason(r)
          : {r['other_record_note'], _reason(r)}.join(' '),
      _day(input.date),
      input.revision,
      r['location_id'],
      r['house_id'],
      _linkLabel(r),
      _assignmentLabel(r),
      r['territory'],
      _day(r['start']),
      r['gis_number'],
      recordLabel == null ? r['possible_gis_number'] : r['other_gis_number'],
      recordLabel == null ? r['possible_gis_address'] : r['other_gis_address'],
      recordLabel == null ? r['possible_gis_name'] : r['other_gis_name'],
      recordLabel == null ? r['possible_gis_ogrn'] : r['other_gis_ogrn'],
      switch (r['gis_source']) {
        _ when _manualAbsent(r) => 'Дом не размещён по ручной проверке',
        _ when identified => 'Вторая запись дома в ГИС ЖКХ',
        'manual' => 'Уточнено вручную',
        'none' => 'Нет выгрузки',
        'invalid' => 'Требуется проверка',
        'legacy' || 'legacy_snapshot' => 'Архивная выгрузка ГИС ЖКХ',
        _ => 'Выгрузка ГИС ЖКХ',
      },
      if (_manual(r))
        r['manual_action'] == 'missing' ? 'УК не указана' : 'УК указана'
      else
        '',
      identified
          ? 'УК не указана'
          : _manual(raw)
          ? _originalResult(r)
          : original?['gis_company_name'],
      identified ? '' : original?['gis_inn'],
      identified ? '' : original?['gis_ogrn'],
      _day(original?['gis_date']),
      _day(original?['gis_imported_on']),
      if (r['manual_updated_export'] == true ||
          r['gis_placement_new_export'] == true)
        _newExport
      else
        '',
      gisPlacementLabel(r),
      switch (r['gis_placement_source']) {
        'manual' => 'Уточнено вручную',
        'export' => 'Выгрузка ГИС ЖКХ',
        'snapshot' => 'Данные ГИС ЖКХ',
        'company' => 'По ручной проверке организации',
        _ => 'Нет сведений',
      },
      _day(r['gis_placement_date']),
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
    'missing' || gisUnconfirmedStatus => ink(AppTheme.orange(context)),
    'mismatch' => colors.tertiary,
    'issues' || 'absent' => colors.error,
    _ => colors.onSurfaceVariant,
  };
}

IconData _resultIcon(String result) => switch (result) {
  gisUnconfirmedStatus => Icons.warning_amber_rounded,
  'absent' => Icons.location_off_outlined,
  'missing' => Icons.business_outlined,
  'mismatch' => Icons.compare_arrows_rounded,
  'match' => Icons.check_circle_outline_rounded,
  'issues' => Icons.report_problem_outlined,
  _ => Icons.help_outline_rounded,
};

class RegistryGisReportScreen extends ConsumerWidget {
  const RegistryGisReportScreen({super.key, this.territory});

  final String? territory;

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
                  territory: territory,
                  canExport:
                      !offline && _canExport(rights) && !report.isLoading,
                  canLink:
                      rights.hasPermission(PermissionKey.savedLocationUpdate) &&
                      !report.isLoading &&
                      !offline,
                ),
                loading: () => const Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator.adaptive(),
                        SizedBox(height: 18),
                        Text(
                          'Сверяем дома и управляющие организации',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Сравниваем действующие записи реестра с вашей выгрузкой ГИС ЖКХ. При первом открытии это может занять несколько десятков секунд.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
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
    required this.territory,
    required this.canExport,
    required this.canLink,
    super.key,
  });
  final RegistryData data;
  final String? territory;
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
  late List<RegistryData> _items;
  late List<RegistryData> _localItems;
  late Map<String, int> _localCounts;
  bool _originalMap = false;
  String _originalBasis = 'all';
  bool get _quick => _quickKeys.containsKey(_statusFilter);
  bool get _byPlacement => _placementFilters.containsKey(_statusFilter);
  late List<RegistryData> _unconfirmedItems;
  late int _unconfirmedCount;
  late List<String> _territories;
  late String _territory;
  bool _map = false;
  bool get _hasRegistry => widget.data['registry_items'] is List;
  bool get _registry => _hasRegistry && !_map;
  bool get _showUnconfirmed => _statusFilter == gisUnconfirmedStatus;
  String _issueName(String key) => key == 'absent' && _items.any(_manualAbsent)
      ? _manualAbsenceLabel
      : _reasons[key]!;

  void _scope({bool reset = false}) {
    // The registry scope lists active assignments only. These observations
    // belong to the tenant's map, including when opened from the registry.
    final mapRows = (widget.data['items'] as List? ?? const [])
        .cast<RegistryData>();
    _localItems = mapRows
        .where((r) => _territory.isEmpty || r['territory'] == _territory)
        .toList();
    _unconfirmedItems = _localItems.where(registryGisUnconfirmed).toList();
    final rows = (widget.data[_registry ? 'registry_items' : 'items'] as List)
        .cast<RegistryData>();
    final hasCity =
        _registry ||
        _hasRegistry && rows.any((r) => _text(r['territory']).isNotEmpty);
    final cities = <String>{
      if (hasCity) ...[_territory, for (final r in rows) _text(r['territory'])],
      if (_registry)
        for (final r in mapRows) _text(r['territory']),
    }..remove('');
    _territories = cities.toList()..sort();
    _items = !_registry
        ? _localItems
        : _territory.isNotEmpty
        ? rows.where((r) => r['territory'] == _territory).toList()
        : rows;
    if (reset) {
      _statusFilter = !_hasRegistry && _items.any(_issue) ? 'issues' : 'all';
      _expanded.clear();
    }
    _select();
  }

  void _switchScope(bool map) {
    if (_map == map) return;
    setState(() {
      _map = map;
      _scope(reset: true);
    });
  }

  void _changeCity(String? value) {
    if (value == null || value == _territory) return;
    setState(() {
      _territory = value;
      _scope(reset: !_showUnconfirmed && !_quick);
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _territory = _text(widget.territory);
    _scope(reset: true);
  }

  @override
  void didUpdateWidget(_Report oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.data, oldWidget.data)) {
      _scope(reset: (oldWidget.data['registry_items'] is List) != _hasRegistry);
    }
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
    final terms = _terms(_search.text);
    _localCounts = {for (final key in _quickKeys.keys) key: 0};
    for (final row in _localItems) {
      if (!_matches(row, terms)) continue;
      for (final key in _quickKeys.keys) {
        if (_localMatch(row, key)) {
          _localCounts[key] = _localCounts[key]! + 1;
        }
      }
    }
    _selection = GisReportSelection(
      _items,
      query: _search.text,
      basis: _basisFilter,
      status: _statusFilter,
    );
    _unconfirmedCount = _search.text.trim().isEmpty
        ? _unconfirmedItems.length
        : GisReportSelection(_unconfirmedItems, query: _search.text).shown;
    if (_showUnconfirmed || _quick) {
      _expanded.addAll(_selection.groups.map((group) => group.id));
    }
  }

  void _quickFilter(String key) => setState(() {
    if (!_quick) {
      _originalMap = _map;
      _originalBasis = _basisFilter;
    }
    final clear = _statusFilter == key;
    _map = clear ? _originalMap : true;
    _basisFilter = clear ? _originalBasis : 'all';
    _statusFilter = clear ? 'all' : key;
    _expanded.clear();
    _scope();
  });

  void _toggleUnconfirmed() => setState(() {
    final enabled = !_showUnconfirmed;
    if (enabled) {
      _map = true;
      _basisFilter = 'all';
    }
    _statusFilter = enabled ? gisUnconfirmedStatus : 'all';
    _expanded.clear();
    _scope();
  });

  void _filter({String? status, String? basis}) => setState(() {
    _basisFilter = basis ?? _basisFilter;
    _statusFilter = status ?? _statusFilter;
    _select();
    if (_statusFilter == _possibleFilter ||
        _workLabels.containsKey(_statusFilter) ||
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
        fileName:
            'Сверка с ГИС ЖКХ ${_registry ? 'по реестру' : 'по карте'} $date вер. $version.csv',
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
                  ? _territory.isNotEmpty && _territories.isNotEmpty
                        ? 'В выбранной территории нет домов. Выберите другой город или район.'
                        : _registry
                        ? 'В общем реестре пока нет домов с подтверждённым управлением.'
                        : 'В этом отчёте учитываются МКД вашей организации.'
                  : selection.total > 0
                  ? 'Посмотрите другие результаты с теми же условиями поиска.'
                  : 'Измените запрос или выберите другое основание.',
              action: _items.isEmpty
                  ? _territory.isNotEmpty && _territories.isNotEmpty
                        ? OutlinedButton(
                            onPressed: () => _changeCity(''),
                            child: const Text('Показать все города'),
                          )
                        : null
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

  Widget _scopeControls(BuildContext context) {
    final mode = IosSegmentedControl<bool>(
      key: const Key('gis-scope'),
      segments: const {false: 'По реестру УК', true: 'Дома на карте'},
      selected: _map,
      onChanged: _switchScope,
    );
    if (_territories.isEmpty) return mode;
    final city = DropdownButtonFormField<String>(
      key: ValueKey('gis-territory-$_territory'),
      initialValue: _territory,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Город или район',
        prefixIcon: Icon(Icons.location_on_outlined, size: 19),
        border: OutlineInputBorder(),
        isDense: true,
      ),
      menuMaxHeight: MediaQuery.sizeOf(context).height * .65,
      items: [
        const DropdownMenuItem(value: '', child: Text('Все города')),
        for (final value in _territories)
          DropdownMenuItem(
            value: value,
            child: Text(value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: _changeCity,
    );
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth >= 570
          ? Row(
              children: [
                Expanded(child: mode),
                const SizedBox(width: 14),
                SizedBox(width: 260, child: city),
              ],
            )
          : Column(children: [mode, const SizedBox(height: 12), city]),
    );
  }

  Widget _placementFilter(BuildContext context) {
    final total =
        _localCounts['placement_placed']! +
        _localCounts['placement_absent']! +
        _localCounts['placement_unknown']!;
    final selected = _byPlacement ? _statusFilter : 'all';
    return DropdownButtonFormField<String>(
      key: ValueKey('gis-placement-filter-$selected'),
      initialValue: selected,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Размещение домов в ГИС ЖКХ',
        prefixIcon: Icon(Icons.apartment_rounded, size: 19),
        border: OutlineInputBorder(),
        isDense: true,
      ),
      items: [
        DropdownMenuItem(
          value: 'all',
          child: Text('Все статусы · $total', overflow: TextOverflow.ellipsis),
        ),
        for (final item in _placementFilters.entries)
          DropdownMenuItem(
            value: item.key,
            child: Text(
              '${item.value} · ${_localCounts[item.key]}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (key) {
        if (key == null || key == selected) return;
        if (key == 'all') {
          _filter(status: 'all');
        } else {
          _quickFilter(key);
        }
      },
    );
  }

  Widget _quickChoices(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final selectedFill = isDark
        ? const Color(0xFF1A6ED8)
        : const Color(0xFF0062CC);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_byPlacement || _localItems.any(_placementCard)) ...[
          _placementFilter(context),
          const SizedBox(height: 10),
        ],
        Text(
          'УК в ГИС ЖКХ · дома на карте вашей организации',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final item in _localFilters.entries)
              Builder(
                builder: (context) {
                  final selected = _statusFilter == item.key;
                  return ChoiceChip(
                    key: Key('gis-quick-${item.key}'),
                    label: Text('${item.value} · ${_localCounts[item.key]}'),
                    selected: selected,
                    showCheckmark: true,
                    checkmarkColor: Colors.white,
                    selectedColor: selectedFill,
                    backgroundColor: isDark
                        ? cs.surfaceContainerHigh
                        : Colors.white,
                    side: BorderSide(
                      color: selected
                          ? selectedFill
                          : cs.outlineVariant.withAlpha(isDark ? 175 : 210),
                      width: selected ? 1.5 : 1,
                    ),
                    labelStyle: theme.textTheme.labelLarge?.copyWith(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? Colors.white : cs.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    onSelected: (_) => _quickFilter(item.key),
                  );
                },
              ),
            if (_quick)
              TextButton.icon(
                key: const Key('gis-quick-reset'),
                onPressed: () => _quickFilter(_statusFilter),
                icon: const Icon(Icons.close, size: 18),
                label: const Text('Снять фильтр'),
              ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _exportAction() => OutlinedButton.icon(
    key: const Key('gis-export'),
    onPressed: _exporting || _selection.shown == 0 ? null : _export,
    icon: const Icon(Icons.download_outlined, size: 19),
    label: Text(_exporting ? 'Готовим файл…' : 'Выгрузить выборку в CSV'),
  );

  // The quick lists span all local MKD cards, even when today's registry
  // has no active appointment. Hide the unrelated registry metrics here.
  Widget _quickSummary(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(switch (_statusFilter) {
          'placement_placed' =>
            'Дом есть в ГИС ЖКХ. Кто им управляет, проверяется отдельно.',
          'placement_absent' =>
            'Дома, которых нет в полной выгрузке, и дома с ручной отметкой «Не размещён». Пустое поле УК сюда не относится.',
          'placement_unknown' =>
            'Недостаточно данных о самом доме. Проверьте адрес на портале ГИС ЖКХ.',
          'placement_manual' =>
            'Статус дома указан вручную в вашей организации. Его можно изменить или вернуться к данным выгрузки.',
          'gis_missing' =>
            'В записи ГИС нет УК. Сюда входят и дома без действующего назначения. Отсутствующие в выгрузке дома учитываются отдельно.',
          'gis_other_record' =>
            'Если подтверждён один дом, УК уже учтена. Для похожих адресов проверьте обе записи на портале. '
                '${widget.canLink ? 'Чтобы отметить результат, нажмите «Уточнить УК в ГИС».' : 'Уточнить УК может редактор домов.'}',
          'gis_mismatch' =>
            'Сравните действующую УК по документам с организацией, указанной в ГИС ЖКХ.',
          _ =>
            'Здесь собраны ручные уточнения. Их можно изменить или вернуться к данным выгрузки.',
        }, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 10),
        IosSearchBar(
          key: const Key('gis-query'),
          controller: _search,
          hintText: 'Адрес, № ГИС, УК или ИНН',
          hintColor: Color.lerp(
            theme.colorScheme.onSurface,
            theme.colorScheme.onSurfaceVariant,
            0.4,
          ),
          onChanged: (_) => _filter(),
        ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(
              'Карточек · ${_selection.shown}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (widget.canExport) _exportAction(),
          ],
        ),
      ],
    );
  }

  Widget _summary(BuildContext context, bool offline) {
    final theme = Theme.of(context);
    final header = <Widget>[
      if (offline)
        Text(
          'Нет связи. Показаны последние сведения. После подключения отчёт обновится.',
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.error,
          ),
        ),
      if (_hasRegistry) ...[
        _scopeControls(context),
        const SizedBox(height: 10),
      ],
      if (_hasRegistry ||
          _quick ||
          _localItems.any(_placementCard) ||
          _localCounts['gis_manual']! > 0 ||
          _localCounts['gis_other_record']! > 0 ||
          _localItems.any((r) => r.containsKey('gis_missing')))
        _quickChoices(context),
    ];
    if (_quick) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [...header, _quickSummary(context)],
      );
    }
    // Older GIS observations on unrelated cards must not date a filtered export.
    final visible = _selection.shown > 0 ? _selection.rows : _items;
    final datedRows = visible
        .where((r) => !_manual(r))
        .map((r) => _text(r['gis_date']))
        .where((v) => v.isNotEmpty)
        .toList();
    final dates = datedRows.toSet().toList()..sort();
    final fullImports =
        visible
            .where((r) => r['gis_source'] == 'export')
            .map((r) => _text(r['gis_imported_on']))
            .where((v) => v.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final uploaded = switch (fullImports.length) {
      0 => '',
      1 => 'Полная выгрузка МКД загружена ${_day(fullImports.first)}',
      _ =>
        'Полные выгрузки МКД загружены с ${_day(fullImports.first)} по ${_day(fullImports.last)}',
    };
    final range = switch (dates.length) {
      0 when uploaded.isNotEmpty => uploaded,
      0 => 'Дата выгрузки ГИС не указана',
      1 => 'Сведения ГИС на ${_day(dates.first)}',
      _ => 'Сведения ГИС с ${_day(dates.first)} по ${_day(dates.last)}',
    };
    final period = visible.isNotEmpty && visible.every(_manual)
        ? 'Сведения ГИС ЖКХ уточнены вручную'
        : datedRows.isNotEmpty && datedRows.length < visible.length
        ? '$range · дата известна для ${datedRows.length} из ${visible.length} домов'
        : range;
    final compact = MediaQuery.sizeOf(context).width < 620;
    final hideChecks = compact || _hasRegistry;
    final showChecks =
        !_showUnconfirmed && !_registry && (!hideChecks || _showChecks);
    final results = _hasRegistry ? _registryResults : _resultLabels;
    final selected =
        (_statusFilter == _possibleFilter ? gisPossibleLabel : null) ??
        results[_statusFilter] ??
        (_reasons.containsKey(_statusFilter)
            ? _issueName(_statusFilter)
            : null) ??
        _workLabels[_statusFilter] ??
        _linkFilters[_statusFilter] ??
        (_showUnconfirmed
            ? _unconfirmedLabel
            : _statusFilter == 'gis_association'
            ? _associations
            : 'Все результаты');
    final allOpen = _selection.groups.every((g) => _expanded.contains(g.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...header,
        if (!_registry && !_hasRegistry) ...[
          Text(
            'Только дома вашей организации',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
        ],
        if (!_showUnconfirmed)
          Text(
            _registry
                ? compact
                      ? 'Сверяем действующие назначения с вашей выгрузкой ГИС ЖКХ.'
                      : 'Сверяем дома по лицензиям, конкурсам и временному управлению, а также дома товариществ и кооперативов с вашей выгрузкой ГИС ЖКХ.'
                : 'Сверяем УК по документам с выгрузкой ГИС ЖКХ и ручными уточнениями вашей организации.',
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
        if (_hasRegistry || _unconfirmedCount > 0 || _showUnconfirmed) ...[
          Semantics(
            selected: _showUnconfirmed,
            child: FilledButton.tonalIcon(
              key: const Key('gis-filter-gis_unconfirmed'),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.orange(
                  context,
                ).withAlpha(_showUnconfirmed ? 46 : 20),
                foregroundColor: theme.colorScheme.onSurface,
                side: BorderSide(
                  color: AppTheme.orange(
                    context,
                  ).withAlpha(_showUnconfirmed ? 190 : 90),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
              ),
              icon: Icon(
                _showUnconfirmed
                    ? Icons.check_circle
                    : _unconfirmedCount == 0
                    ? Icons.fact_check_outlined
                    : Icons.warning_amber_rounded,
              ),
              label: Text('$_unconfirmedLabel · $_unconfirmedCount'),
              onPressed: _toggleUnconfirmed,
            ),
          ),
          if (_showUnconfirmed)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Список по данным ГИС ЖКХ вашей организации. В реестре нет действующего назначения по лицензии, конкурсу или постановлению о временном управлении. Сверьте даты и документы.',
              ),
            ),
          const SizedBox(height: 10),
        ],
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
                      _showUnconfirmed
                          ? 'Домов ${_selection.shown} · УК ${_selection.groups.length}'
                          : 'Проверено ${_selection.checked} из ${_selection.total} МКД',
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
              if (!_showUnconfirmed)
                LayoutBuilder(
                  builder: (context, box) {
                    final scaled =
                        MediaQuery.textScalerOf(context).scale(13) / 13;
                    final cols = _hasRegistry && box.maxWidth > 335 * scaled
                        ? 3
                        : box.maxWidth > 735 * scaled
                        ? results.length
                        : box.maxWidth < 210 * scaled
                        ? 1
                        : 2;
                    final width = (box.maxWidth - 8 * (cols - 1)) / cols;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final item in results.entries)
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
              if (!_showUnconfirmed &&
                  _hasRegistry &&
                  (_selection.counts['issues']! > 0 ||
                      _reasons.containsKey(_statusFilter))) ...[
                const SizedBox(height: 12),
                Text('В чём расхождение', style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final item in _reasons.entries)
                      ChoiceChip(
                        key: Key('gis-filter-${item.key}'),
                        label: Text(
                          '${_issueName(item.key)} · ${_selection.counts[item.key] ?? 0}',
                        ),
                        selected: _statusFilter == item.key,
                        showCheckmark: false,
                        onSelected: (on) =>
                            _filter(status: on ? item.key : 'issues'),
                      ),
                  ],
                ),
              ],
              if (!_showUnconfirmed &&
                  (_selection.possible > 0 ||
                      _statusFilter == _possibleFilter)) ...[
                const SizedBox(height: 10),
                Builder(
                  builder: (context) {
                    final active = _statusFilter == _possibleFilter;
                    final accent = AppTheme.accent(context);
                    final isDark =
                        Theme.of(context).brightness == Brightness.dark;
                    final ink = isDark
                        ? const Color(0xFF9CD1FF)
                        : const Color(0xFF0055B8);
                    return Semantics(
                      selected: active,
                      child: OutlinedButton.icon(
                        key: const Key('gis-filter-possible_gis_match'),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: active
                              ? accent.withAlpha(isDark ? 48 : 26)
                              : null,
                          foregroundColor: active ? ink : null,
                          side: BorderSide(
                            color: active
                                ? accent.withAlpha(isDark ? 195 : 170)
                                : theme.colorScheme.outlineVariant,
                            width: active ? 1.5 : 1,
                          ),
                          textStyle: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: active
                                ? FontWeight.w700
                                : FontWeight.w600,
                          ),
                        ),
                        icon: Icon(
                          active
                              ? Icons.check_circle
                              : Icons.compare_arrows_rounded,
                        ),
                        label: Text(
                          'УК в другой записи ГИС · ${_selection.possible}',
                        ),
                        onPressed: () =>
                            _filter(status: active ? 'all' : _possibleFilter),
                      ),
                    );
                  },
                ),
              ],
              const SizedBox(height: 10),
              if (!_showUnconfirmed)
                Text(
                  _statusFilter == _possibleFilter
                      ? 'До подтверждения связи эти дома остаются в группе «Без сверки».'
                      : _statusFilter == 'unchecked'
                      ? 'Сверка невозможна без адреса, подтверждённой УО или данных ГИС. Откройте дом, чтобы узнать причину.'
                      : 'Сравниваем организации по документам и в ГИС ЖКХ. Дом может быть размещён, даже если УК не указана или отличается.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 13,
                    color: Color.lerp(
                      theme.colorScheme.onSurface,
                      theme.colorScheme.onSurfaceVariant,
                      0.22,
                    ),
                    height: 1.4,
                  ),
                ),
              if (!_showUnconfirmed &&
                  !_registry &&
                  (_selection.associations > 0 ||
                      _statusFilter == 'gis_association')) ...[
                const SizedBox(height: 10),
                Builder(
                  builder: (context) {
                    final active = _statusFilter == 'gis_association';
                    final accent = AppTheme.accent(context);
                    final isDark =
                        Theme.of(context).brightness == Brightness.dark;
                    final ink = isDark
                        ? const Color(0xFF9CD1FF)
                        : const Color(0xFF0055B8);
                    return Semantics(
                      selected: active,
                      child: OutlinedButton.icon(
                        key: const Key('gis-filter-gis_association'),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: active
                              ? accent.withAlpha(isDark ? 48 : 26)
                              : null,
                          foregroundColor: active ? ink : null,
                          side: BorderSide(
                            color: active
                                ? accent.withAlpha(isDark ? 195 : 170)
                                : theme.colorScheme.outlineVariant,
                            width: active ? 1.5 : 1,
                          ),
                          textStyle: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: active
                                ? FontWeight.w700
                                : FontWeight.w600,
                          ),
                        ),
                        icon: Icon(
                          active ? Icons.check_circle : Icons.groups_outlined,
                        ),
                        label: Text(
                          '$_associations · ${_selection.associations}',
                        ),
                        onPressed: () =>
                            _filter(status: active ? 'all' : 'gis_association'),
                      ),
                    );
                  },
                ),
                if (_statusFilter == 'gis_association')
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Для товариществ и кооперативов сверка с реестром лицензий не требуется. Статус размещения виден в карточке дома.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        color: Color.lerp(
                          theme.colorScheme.onSurface,
                          theme.colorScheme.onSurfaceVariant,
                          0.22,
                        ),
                        height: 1.4,
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, box) {
                  final search = IosSearchBar(
                    key: const Key('gis-query'),
                    controller: _search,
                    hintText: 'Адрес, УК или ИНН',
                    hintColor: Color.lerp(
                      theme.colorScheme.onSurface,
                      theme.colorScheme.onSurfaceVariant,
                      0.45,
                    ),
                    onChanged: (_) => _filter(),
                  );
                  if (_showUnconfirmed) return search;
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
              if (!_registry) const SizedBox(height: 14),
              if (hideChecks &&
                  !_showUnconfirmed &&
                  !_registry &&
                  (!_hasRegistry ||
                      _selection.workCounts['unconfirmed']! > 0 ||
                      showChecks))
                TextButton.icon(
                  key: const Key('gis-checks-toggle'),
                  icon: Icon(
                    showChecks ? Icons.expand_less : Icons.expand_more,
                  ),
                  label: Text(
                    showChecks
                        ? 'Скрыть фильтры по реестру'
                        : 'Адрес и управление · требуют проверки ${_selection.workCounts['unconfirmed']}',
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
                if (_selection.workCounts['needs_link']! > 0 ||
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

                if (_selection.workCounts['unconfirmed']! > 0)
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
          runSpacing: 8,
          spacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _showUnconfirmed
                      ? 'УК по данным ГИС ЖКХ · ${_selection.groups.length}'
                      : _registry
                      ? 'УК по документам · ${_selection.groups.length}'
                      : 'Дома по управляющим организациям',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text('$selected · МКД в выборке ${_selection.shown}'),
              ],
            ),
            if (_selection.groups.isNotEmpty || widget.canExport)
              Wrap(
                spacing: compact ? 6 : 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (_selection.groups.isNotEmpty)
                    TextButton.icon(
                      key: const Key('gis-toggle-houses'),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 6 : 12,
                          vertical: compact ? 8 : 10,
                        ),
                        minimumSize: const Size(0, 40),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: compact
                            ? const VisualDensity(horizontal: -2)
                            : null,
                        textStyle: theme.textTheme.labelLarge?.copyWith(
                          fontSize: compact ? 13 : 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      icon: Icon(
                        allOpen ? Icons.unfold_less : Icons.unfold_more,
                        size: compact ? 16 : 18,
                      ),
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
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 9 : 14,
                          vertical: compact ? 8 : 10,
                        ),
                        minimumSize: const Size(0, 40),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: compact
                            ? const VisualDensity(horizontal: -2)
                            : null,
                        textStyle: theme.textTheme.labelLarge?.copyWith(
                          fontSize: compact ? 13 : 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: _exporting || _selection.shown == 0
                          ? null
                          : _export,
                      icon: Icon(
                        Icons.download_outlined,
                        size: compact ? 16 : 17,
                      ),
                      label: Text(
                        _exporting
                            ? 'Готовим файл…'
                            : 'Выгрузить выборку в CSV',
                      ),
                    ),
                ],
              ),
          ],
        ),
      ],
    );
  }

  Widget _metric(BuildContext context, String key, String title) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final semanticColor = _color(context, key);
    final active = _statusFilter == key;
    final count = _selection.counts[key] ?? 0;
    final mutedZero = count == 0 && !active;
    final ink = mutedZero
        ? Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.55)!
        : key == 'unchecked' && !active
        ? Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.18)!
        : semanticColor;
    final fill = mutedZero
        ? cs.onSurface.withAlpha(isDark ? 12 : 8)
        : semanticColor.withAlpha(
            active ? (isDark ? 42 : 28) : (isDark ? 24 : 14),
          );
    final border = active
        ? semanticColor.withAlpha(isDark ? 200 : 185)
        : mutedZero
        ? cs.outlineVariant.withAlpha(isDark ? 80 : 115)
        : semanticColor.withAlpha(isDark ? 90 : 65);
    return Semantics(
      selected: active,
      button: true,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: border, width: active ? 1.5 : 1),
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
                              color: ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Icon(
                      active ? Icons.check_circle : _resultIcon(key),
                      color: ink,
                      size: 18,
                    ),
                  ],
                ),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: mutedZero
                        ? Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.35)
                        : cs.onSurface,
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
            if (group.byGis) 'По данным ГИС ЖКХ',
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
    final summary = _hasRegistry ? _registryResults : _resultLabels;
    final totals = Wrap(
      spacing: 10,
      runSpacing: 6,
      children: [
        for (final item in {
          if (_hasRegistry) ...{
            'match': group.matched,
            'unchecked': group.unchecked,
          } else ...{
            if (group.absent > 0) 'absent': group.absent,
            'missing': group.missing,
            'mismatch': group.mismatch,
          },
          'issues': group.issues,
        }.entries)
          Text(
            '${summary[item.key] ?? _issueName(item.key)} ${item.value}',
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
              builder: (context, box) =>
                  _quick || group.byGis || !_hasRegistry && group.issues == 0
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

  Future<void> _editGis(int locationId, {RegistryData? placement}) async {
    if (!widget.canLink || _linking != null || ref.read(isOfflineProvider)) {
      return;
    }
    final generation = TenantService.sessionGeneration;
    final service = ref.read(registryServiceProvider);
    final saved = await (placement == null
        ? showGisManualDialog(context, locationId)
        : showGisPlacementDialog(context, locationId, placement));
    if (!saved ||
        !mounted ||
        generation != TenantService.sessionGeneration ||
        !identical(service, ref.read(registryServiceProvider))) {
      return;
    }
    reloadRegistryMap(ref);
    ref.invalidate(registryGisReportProvider);
    ref.invalidate(registryPageProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Сведения сохранены. Обновляем сверку и карту.'),
      ),
    );
  }

  String _nextStep(RegistryData row) => switch (_status(row)) {
    _
        when row['manual_updated_export'] == true ||
            row['gis_placement_new_export'] == true =>
      _newExport,
    _ when _manualAbsent(row) => '',
    _ when RegistryGisCard.reviewedHouseId(row) != null => '',
    _ when registryGisPossible(row) || registryGisRecordLabel(row) != null =>
      '',
    _ when RegistryGisCandidate.available(row) => '',
    gisUnconfirmedStatus =>
      'Сверьте дату выгрузки ГИС ЖКХ и историю управления домом.',
    _ when _gisAssociation(row) || RegistryGisCard.addressOnly(row) => '',
    _ when row['link_status'] == 'conflict' =>
      widget.canLink
          ? 'Сверьте полный номер дома и идентификаторы перед изменением связи.'
          : 'Попросите редактора карты проверить связь с домом в реестре.',
    'absent' =>
      'Проверьте адрес на портале и уточните у УК, разместила ли она дом.',
    'missing' => 'Проверьте на портале, появилась ли УО из документа.',
    'mismatch' => 'Сверьте ИНН и ОГРН, затем проверьте основание управления.',
    'match' => '',
    _ when _registry && row['location_id'] == null => '',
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

  Widget _placementStatus(BuildContext context, RegistryData row) {
    final theme = Theme.of(context);
    final status = gisPlacement(row);
    final source = gisPlacementSource(row);
    final tone = _color(context, status == 'placed' ? 'match' : status);
    return Wrap(
      spacing: 10,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              switch (status) {
                'placed' => Icons.check_circle_outline_rounded,
                'absent' => Icons.location_off_outlined,
                _ => Icons.help_outline_rounded,
              },
              size: 18,
              color: tone,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                gisPlacementLabel(row),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: tone,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        if (source.isNotEmpty) Text(source, style: theme.textTheme.bodySmall),
        if (widget.canLink && _placementCard(row))
          TextButton.icon(
            key: Key("gis-placement-edit-${row['location_id']}"),
            onPressed: _linking == null
                ? () => _editGis(row['location_id'] as int, placement: row)
                : null,
            icon: const Icon(Icons.edit_outlined, size: 17),
            label: const Text('Изменить статус дома'),
          ),
      ],
    );
  }

  Widget _house(BuildContext context, RegistryData row) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final status = _status(row);
    final recordLabel = registryGisRecordLabel(row);
    final identified =
        recordLabel != null && row['other_record_kind'] == 'identified';
    final pending = recordLabel != null && !identified;
    final tone = pending ? theme.colorScheme.primary : _color(context, status);
    final nextStep = _nextStep(row);
    final updatedExport =
        row['manual_updated_export'] == true ||
        row['gis_placement_new_export'] == true;
    final association = _gisAssociation(row);
    final manualAbsent = _manualAbsent(row);
    final hasPlacement = row.containsKey('gis_placement');
    final addressOnly = !association && RegistryGisCard.addressOnly(row);
    final reviewedHouse = RegistryGisCard.reviewedHouseId(row);
    final possible = registryGisPossible(row);
    final unconfirmed = registryGisUnconfirmed(row);
    final conflict =
        !_gisAssociation(row) &&
        (row['link_status'] == 'conflict' ||
            RegistryGisCandidate.available(row));
    final date = _day(row['gis_date']);
    final uploaded = _day(row['gis_imported_on']);
    final manual = _manual(row);
    final originalDate = _day(row['gis_original']?['gis_imported_on']);
    final number = _text(row['number']);
    final gisNumber = !possible && _text(row['gis_number']).isNotEmpty
        ? '№ ГИС ${_text(row['gis_number'])}'
        : '';
    final expected = _organization(
      context,
      'По документам',
      row['company_name'],
      row['expected_inn'],
      row['expected_ogrn'],
      [
        _basis(row),
        if (number.isNotEmpty) number.startsWith('№') ? number : '№ $number',
        if (_day(row['start']).isNotEmpty) 'с ${_day(row['start'])}',
      ].join(' · '),
    );
    final actual = _organization(
      context,
      association && hasPlacement
          ? 'По данным ГИС ЖКХ'
          : manual
          ? 'В ГИС ЖКХ · уточнено вручную'
          : identified
          ? 'УК из записи ГИС № ${row['other_gis_number']}'
          : 'Выгрузка ГИС ЖКХ',
      row['gis_company_name'],
      row['gis_inn'],
      row['gis_ogrn'],
      manual
          ? ''
          : [
              if (gisNumber.isNotEmpty)
                identified
                    ? 'В своей записи № ${row['gis_number']} поле УК пустое'
                    : gisNumber,
              if (date.isNotEmpty ||
                  uploaded.isEmpty &&
                      row['gis_source'] != 'none' &&
                      row['location_id'] != null)
                date.isEmpty ? 'Дата сведений не указана' : 'Сведения на $date',
              if (uploaded.isNotEmpty) 'Загружено $uploaded',
              if (const {
                'legacy',
                'legacy_snapshot',
              }.contains(row['gis_source']))
                'По прежней привязке дома',
            ].join(' · '),
      badge: manual ? gisNumber : '',
      inlineMeta: manual && date.isNotEmpty ? 'Уточнено $date' : '',
      metaLines: manual
          ? [
              'В выгрузке${originalDate.isEmpty ? '' : ' от $originalDate'} — ${_originalResult(row)}',
              if (const {
                'legacy',
                'legacy_snapshot',
              }.contains(row['gis_source']))
                'По прежней привязке дома',
            ]
          : const [],
      empty: switch (status) {
        'absent' => 'Дом отсутствует в выгрузке',
        _ when _emptyCompany(row) => 'УК не указана',
        'unchecked' when row['location_id'] == null =>
          'Нет подтверждённых данных',
        _ => row['gis_source'] == 'none' ? 'Нет выгрузки' : 'Не указана',
      },
    );
    return IosGlassCard(
      key: _registry
          ? ValueKey('gis-house-${row['house_id']}')
          : ValueKey('gis-location-${row['location_id']}'),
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
          if (row['merge_numbers'] case final List numbers) ...[
            Text(
              'Один дом · ГИС № ${numbers.join(' и № ')}\n'
              'Сверка и уточнения по записи № ${row['merge_source_number']}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
          ],
          if (hasPlacement) ...[
            _placementStatus(context, row),
            const SizedBox(height: 6),
          ],
          if (!hasPlacement || !association && status != 'absent')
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
                        Icon(
                          association
                              ? Icons.groups_outlined
                              : pending
                              ? Icons.compare_arrows
                              : _resultIcon(status),
                          size: 17,
                          color: tone,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            recordLabel != null &&
                                    !unconfirmed &&
                                    status != 'mismatch'
                                ? recordLabel
                                : _gisAssociation(row)
                                ? 'По данным ГИС ЖКХ'
                                : reviewedHouse != null
                                ? RegistryGisCard.reviewLabel
                                : possible
                                ? gisPossibleLabel
                                : _emptyCompany(row)
                                ? gisIssueLabels['missing']!
                                : _issue(row)
                                ? gisIssueLabels[status]!
                                : unconfirmed
                                ? gisUnconfirmedLabel
                                : addressOnly
                                ? RegistryGisCard.addressLabel(row)
                                : conflict
                                ? 'Нужно проверить привязку'
                                : _hasRegistry
                                ? _reasons[status] ??
                                      (status == 'match'
                                          ? 'УК совпадает с документами'
                                          : 'Без сверки')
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
              ],
            ),
          const SizedBox(height: 6),
          if (recordLabel != null) ...[
            Text(row['other_record_note'], style: theme.textTheme.bodyMedium),
            if (pending && _text(row['other_gis_address']).isNotEmpty)
              Text(
                'Адрес второй записи · ${row['other_gis_address']}',
                style: theme.textTheme.bodySmall,
              ),
          ],
          if (addressOnly)
            Text(
              RegistryGisCard.assignmentReason(row),
              style: theme.textTheme.bodyMedium,
            )
          else if (!pending &&
              !manualAbsent &&
              _reason(row) != row['other_record_note'] &&
              (possible ||
                  unconfirmed ||
                  _issue(row) ||
                  _gisAssociation(row) ||
                  _text(row['reason']).isNotEmpty))
            Text(
              possible
                  ? RegistryPossibleGisMatch.explanation(row)
                  : _reason(row),
              style: theme.textTheme.bodyMedium,
            ),
          if (!association &&
              !manualAbsent &&
              (RegistryGisCandidate.available(row) ||
                  row['same_house_confirmed'] == true))
            RegistryGisCandidate(row),
          if (unconfirmed && _linked(row))
            Text(
              RegistryGisCard.addressLabel(row),
              style: theme.textTheme.bodySmall,
            )
          else if (!association &&
              !manualAbsent &&
              !addressOnly &&
              !conflict &&
              !unconfirmed)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                [
                  _linkLabel(row),
                  if (_linked(row) || _confirmed(row)) _assignmentLabel(row),
                ].join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12.5,
                  height: 1.35,
                  color: Color.lerp(
                    theme.colorScheme.onSurface,
                    theme.colorScheme.onSurfaceVariant,
                    0.28,
                  ),
                ),
              ),
            ),
          if (!manualAbsent || _confirmed(row)) const Divider(height: 22),
          if (manualAbsent) ...[
            if (_confirmed(row)) expected,
          ] else if (possible) ...[
            expected,
            RegistryPossibleGisMatch(row, reportStyle: true),
          ] else if (_gisOnly(row) || addressOnly || conflict || unconfirmed)
            actual
          else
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
            if (updatedExport)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color:
                      (isDark
                              ? const Color(0xFFFFB74D)
                              : const Color(0xFFD97706))
                          .withAlpha(isDark ? 36 : 22),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color:
                        (isDark
                                ? const Color(0xFFFFB74D)
                                : const Color(0xFFD97706))
                            .withAlpha(isDark ? 150 : 125),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: isDark
                            ? const Color(0xFFFFD180)
                            : const Color(0xFFB45309),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        nextStep,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.36,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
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
          SizedBox(height: updatedExport ? 10 : 6),
          Wrap(
            spacing: 8,
            children: [
              if (widget.canLink &&
                  row['location_id'] is int &&
                  !manualAbsent &&
                  association)
                TextButton.icon(
                  key: Key("gis-edit-${row['location_id']}"),
                  onPressed: _linking == null
                      ? () => _editGis(row['location_id'] as int)
                      : null,
                  icon: const Icon(Icons.groups_outlined, size: 18),
                  label: const Text('Изменить организацию'),
                )
              else if (widget.canLink &&
                  row['location_id'] is int &&
                  !manualAbsent)
                FilledButton.tonalIcon(
                  key: Key("gis-edit-${row['location_id']}"),
                  onPressed: _linking == null
                      ? () => _editGis(row['location_id'] as int)
                      : null,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(RegistryGisCard.companyAction(row)),
                ),
              if (widget.canLink &&
                  !possible &&
                  !manualAbsent &&
                  row['location_id'] is int &&
                  !association)
                TextButton.icon(
                  key: Key("gis-link-${row['location_id']}"),
                  onPressed: _linking != null ? null : () => _link(row),
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: Text(
                    _linking == row['location_id']
                        ? 'Открываем…'
                        : _linked(row) || reviewedHouse != null
                        ? RegistryGisCard.linkAction(row)
                        : conflict
                        ? 'Проверить привязку'
                        : 'Сопоставить дом',
                  ),
                ),
              if (reviewedHouse != null)
                TextButton.icon(
                  onPressed: () => _openHouse(reviewedHouse),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('Открыть дом в реестре'),
                )
              else if (!association && row['house_id'] is int)
                TextButton.icon(
                  key: Key("gis-open-house-${row['house_id']}"),
                  onPressed: () => _openHouse(row['house_id'] as int),
                  icon: const Icon(Icons.history_rounded, size: 18),
                  label: Text(
                    _registry
                        ? 'Карточка дома в реестре'
                        : addressOnly || unconfirmed
                        ? 'История управления'
                        : _confirmed(row)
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
    String badge = '',
    String inlineMeta = '',
    List<String> metaLines = const [],
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final labelInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.22);
    final metaInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.22);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: labelInk,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          _text(name, empty),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            height: 1.35,
          ),
        ),
        if (_text(inn).isNotEmpty)
          Text(
            'ИНН $inn',
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.35,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        if (_text(ogrn).isNotEmpty)
          Text(
            'ОГРН $ogrn',
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.35,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        if (badge.isNotEmpty || inlineMeta.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (badge.isNotEmpty)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: cs.onSurface.withAlpha(isDark ? 20 : 12),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: cs.outlineVariant.withAlpha(isDark ? 145 : 190),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface,
                          height: 1.25,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                if (inlineMeta.isNotEmpty)
                  Text(
                    inlineMeta,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: metaInk,
                      height: 1.3,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
        for (final line in metaLines)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              line,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12.5,
                color: metaInk,
                height: 1.35,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        if (caption.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              caption,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12.5,
                color: metaInk,
                height: 1.35,
              ),
            ),
          ),
      ],
    );
  }
}
