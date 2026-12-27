import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../services/permission_service.dart';
import 'map_registry.dart';
import 'registry_service.dart';

bool _allowed(PermissionSnapshot p) =>
    readsRegistryMap(p) && p.hasPermission(PermissionKey.savedLocationUpdate);

/// Choose values for the local map. No regional publishing grant is required.
Future<bool> showHouseMergeDialog(
  BuildContext context,
  int locationId, {
  int? peerId,
}) async {
  final scope = ProviderScope.containerOf(context, listen: false);
  if (locationId <= 0 ||
      !_allowed(scope.read(permissionStateProvider)) ||
      scope.read(isOfflineProvider)) {
    return false;
  }
  final service = scope.read(registryServiceProvider);
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _MergeDialog(service, locationId, peerId),
  );
  return result == true &&
      context.mounted &&
      identical(scope.read(registryServiceProvider), service);
}

typedef _Source = ({
  int id,
  String address,
  String number,
  String? cadastre,
  String company,
  String? basis,
  String document,
});

String _management(_Source source) {
  final label = switch (source.basis) {
    'license_registry' => 'Лицензия',
    'competition' => 'Конкурс · протокол',
    'temporary_order' => 'Временное управление · постановление',
    'association' => 'Решение собственников · протокол',
    _ => null,
  };
  return [
    if (source.company.isNotEmpty) source.company,
    if (label != null)
      [label, if (source.document.isNotEmpty) '№ ${source.document}'].join(' '),
  ].join(' · ');
}

typedef _Field = ({String key, String label, List values});
int? _singleValueIndex(_Field field) {
  final [first, second] = field.values;
  if ((first == null) == (second == null)) return null;
  return first == null ? 1 : 0;
}

typedef _Change = ({
  String key,
  String label,
  Object? previous,
  Object? current,
});

class _Preview {
  _Preview(RegistryData data, int locationId, int? peerId)
    : warning = data['warning'] as String? ?? '',
      undoOnly = data['undo_only'] == true,
      token = data['token'] as String,
      sources = [
        for (final card in data['cards'] as List)
          (
            id: card['id'] as int,
            address: card['name'] as String,
            number: card['gis_number'] as String,
            cadastre: card['cadastre'] as String?,
            company: (card['company_name'] as String? ?? '').trim(),
            basis: card['basis'] as String?,
            document: (card['number']?.toString() ?? '').replaceFirst(
              RegExp(r'^№\s*'),
              '',
            ),
          ),
      ],
      fields = [
        for (final f in data['fields'] as List)
          (
            key: f['key'] as String,
            label: f['label'] as String,
            values: f['values'] as List,
          ),
      ],
      changes = [
        for (final f in data['previous_fields'] as List? ?? const [])
          (
            key: f['key'] as String,
            label: f['label'] as String,
            previous: f['previous'],
            current: f['current'] as Object?,
          ),
      ],
      merged = data['merged'] as RegistryData? {
    final ids = sources.map((s) => s.id).toSet();
    if (token.isEmpty ||
        sources.length != 2 ||
        ids.length != 2 ||
        !ids.contains(locationId) ||
        (peerId != null && (locationId == peerId || !ids.contains(peerId))) ||
        (undoOnly && merged == null) ||
        sources.any(
          (s) => s.id <= 0 || s.address.isEmpty || s.number.isEmpty,
        ) ||
        fields.any((f) => f.values.length != 2 || f.key.isEmpty) ||
        fields.map((f) => f.key).toSet().length != fields.length ||
        (changes.isNotEmpty && merged == null) ||
        (merged != null &&
            (!ids.contains(merged!['primary_id']) ||
                !ids.contains(merged!['other_id']) ||
                merged!['primary_id'] == merged!['other_id']))) {
      throw const FormatException();
    }
    if (merged == null) return;
    final primary = sources.firstWhere((s) => s.id == merged!['primary_id']);
    final other = sources.firstWhere((s) => s.id != primary.id);
    review =
        changes.isNotEmpty ||
        merged!['needs_review'] == true ||
        primary.address != merged!['primary_address'] ||
        primary.number != merged!['primary_number'] ||
        other.address != merged!['other_address'] ||
        other.number != merged!['other_number'];
    for (final f in fields) {
      final index = sources.indexWhere(
        (s) => s.id == merged!['choices']?[f.key],
      );
      if (index < 0 ||
          merged!['values']?.containsKey(f.key) != true ||
          merged!['values']?[f.key] != f.values[index]) {
        review = true;
      } else {
        previous[f.key] = sources[index].id;
      }
    }
  }

  final String token, warning;
  final bool undoOnly;
  final List<_Source> sources;
  final List<_Field> fields;
  final List<_Change> changes;
  final RegistryData? merged;
  final previous = <String, int>{};
  bool review = false;
}

final _decimal = NumberFormat.decimalPattern('ru_RU')
  ..maximumFractionDigits = 12;

String _display(Object? value, String key) {
  if (value == null) {
    return key == 'coordinates' ? 'Без точки на карте' : 'Нет данных';
  }
  if (value is bool) return value ? 'Да' : 'Нет';
  if (value is num && !key.contains('year') && !key.startsWith('gis_')) {
    return _decimal.format(value);
  }
  final text = value.toString();
  if (key == 'stove_type') {
    return const {
          'gas': 'Газовые',
          'electric': 'Электрические',
          'mixed': 'Смешанные',
        }[text] ??
        text;
  }
  if (key == 'housing_type') {
    return const {
          'privatized': 'Приватизированное',
          'municipal': 'Муниципальное',
          'departmental': 'Ведомственное',
        }[text] ??
        text;
  }
  final date = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
  return date == null ? text : '${date[3]}.${date[2]}.${date[1]}';
}

class _MergeDialog extends ConsumerStatefulWidget {
  const _MergeDialog(this.service, this.locationId, this.peerId);
  final int? peerId;
  final RegistryService service;
  final int locationId;

  @override
  ConsumerState<_MergeDialog> createState() => _MergeDialogState();
}

class _MergeDialogState extends ConsumerState<_MergeDialog> {
  final _scroll = ScrollController();
  _Preview? preview;
  String? error;
  int? primary;
  final choices = <String, int>{};
  final _targets = <String, GlobalKey>{};
  GlobalKey _target(String key) => _targets.putIfAbsent(key, () => GlobalKey());

  void _jump(String key) {
    final ctx = _target(key).currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.02,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
    );
  }

  bool saving = false;
  bool acceptChanges = false;
  bool confirmSameHouse = false;
  bool confirmCadastre = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool get active =>
      mounted &&
      identical(ref.read(registryServiceProvider), widget.service) &&
      _allowed(ref.read(permissionStateProvider)) &&
      !ref.read(isOfflineProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!active) return;
    setState(() {
      error = null;
      preview = null;
      primary = null;
      choices.clear();
      acceptChanges = false;
      confirmSameHouse = false;
      confirmCadastre = false;
    });
    try {
      final data = await widget.service.houseMergePreview(
        widget.locationId,
        peerId: widget.peerId,
      );
      if (!mounted) return;
      final next = _Preview(data, widget.locationId, widget.peerId);
      setState(() {
        preview = next;
        // A re-import can change the value even if its source ID is unchanged.
        if (!next.review) primary = next.merged?['primary_id'];
        for (final field in next.fields) {
          final single = _singleValueIndex(field);
          final saved = next.previous[field.key];
          if (saved != null && (!next.review || single != null)) {
            // An explicit choice of the empty source is a real choice, too.
            choices[field.key] = saved;
          } else if (single != null &&
              next.merged?['choices']?[field.key] == null) {
            choices[field.key] = next.sources[single].id;
          }
        }
      });
    } catch (e) {
      if (mounted) _failed(e);
    }
  }

  void _failed(Object e) {
    final response = e is DioException ? e.response : null;
    final data = response?.data;
    final detail = data is Map ? data['detail'] : null;
    setState(() {
      preview = null;
      saving = false;
      error = switch (response?.statusCode) {
        409 || 422
            when detail is String && RegExp('[А-Яа-я]').hasMatch(detail) =>
          detail,
        409 =>
          'Карточки изменились. Обновите данные и выберите значения заново.',
        401 || 403 => 'Доступ к карточкам изменился. Проверьте свои права.',
        404 => 'Пара карточек больше недоступна. Проверьте привязку дома.',
        _ =>
          'Не удалось проверить данные дома. Обновите их и проверьте результат.',
      };
    });
  }

  bool _ready(_Preview p) =>
      primary != null &&
      !p.undoOnly &&
      (widget.peerId == null ||
          (confirmSameHouse && (p.warning.isEmpty || confirmCadastre))) &&
      p.fields.every((f) => choices.containsKey(f.key)) &&
      (p.changes.isEmpty || acceptChanges) &&
      (p.review ||
          primary != p.merged?['primary_id'] ||
          !mapEquals(choices, p.previous));

  Future<void> _save(_Preview p, {bool undo = false}) async {
    if (saving || !active || preview != p) return;
    if (undo) {
      if (p.merged == null) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          insetPadding: const EdgeInsets.all(14),
          title: const Text('Отменить объединение?'),
          content: const SingleChildScrollView(
            child: Text(
              'На вашей карте снова будут две отдельные карточки со своими данными. '
              'Выбор значений для общей карточки будет отменён.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Оставить как есть'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Разделить карточки'),
            ),
          ],
        ),
      );
      if (ok != true || !active || preview != p || saving) return;
    } else if (!_ready(p)) {
      return;
    }
    setState(() => saving = true);
    try {
      await widget.service.saveHouseMerge(
        widget.locationId,
        token: p.token,
        peerId: widget.peerId,
        confirmSameHouse: confirmSameHouse,
        confirmCadastre: confirmCadastre,
        primaryId: undo ? p.merged!['primary_id'] : primary!,
        choices: undo ? const {} : Map.of(choices),
        undo: undo,
      );
      if (!mounted) return;
      if (!identical(widget.service, ref.read(registryServiceProvider))) {
        Navigator.pop(context, false);
        return;
      }
      refreshRegistry(ref);
      reloadRegistryMap(ref);
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _failed(e);
    }
  }

  Widget _options(_Preview p, [_Field? field]) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cadastreInk = Color.lerp(
      colors.onSurface,
      colors.onSurfaceVariant,
      0.18,
    );
    Widget option(int index) {
      final source = p.sources[index];
      final value = field?.values[index];
      final label = field == null
          ? source.address
          : value == null && field.key != 'coordinates'
          ? 'Оставить пустым'
          : _display(value, field.key);
      final selected =
          (field == null ? primary : choices[field.key]) == source.id;
      final radius = BorderRadius.circular(14);
      return Semantics(
        button: true,
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: Material(
          color: selected
              ? colors.primary.withValues(alpha: .10)
              : colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: InkWell(
            key: ValueKey('merge-${field?.key ?? 'primary'}-${source.id}'),
            borderRadius: radius,
            onTap: saving || p.undoOnly
                ? null
                : () => setState(() {
                    if (field == null) {
                      primary = source.id;
                    } else {
                      choices[field.key] = source.id;
                    }
                  }),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      color: selected
                          ? colors.primary
                          : colors.onSurfaceVariant,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: selected
                                ? colors.primary.withAlpha(isDark ? 36 : 20)
                                : colors.onSurface.withAlpha(isDark ? 20 : 12),
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(
                              color: selected
                                  ? colors.primary.withAlpha(isDark ? 130 : 90)
                                  : colors.outlineVariant.withAlpha(
                                      isDark ? 140 : 185,
                                    ),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            child: Text(
                              'ГИС № ${source.number}',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface,
                                height: 1.25,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (field == null && _management(source).isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              _management(source),
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        if (field == null &&
                            source.cadastre?.isNotEmpty == true) ...[
                          const SizedBox(height: 5),
                          Text(
                            'Кадастр · ${source.cadastre}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: cadastreInk,
                              height: 1.3,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (_, box) {
        if (box.maxWidth < 490 ||
            MediaQuery.textScalerOf(context).scale(14) > 18) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [option(0), const SizedBox(height: 8), option(1)],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: option(0)),
              const SizedBox(width: 10),
              Expanded(child: option(1)),
            ],
          ),
        );
      },
    );
  }

  Widget _noteBox(String text, {required IconData icon, bool accent = false}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final iconColor = accent
        ? colors.primary
        : Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.25)!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: accent
            ? colors.primary.withAlpha(isDark ? 28 : 15)
            : (isDark
                  ? colors.surfaceContainerHigh
                  : colors.surfaceContainerLow),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: accent
              ? colors.primary.withAlpha(isDark ? 115 : 75)
              : colors.outlineVariant.withAlpha(isDark ? 150 : 195),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 17, color: iconColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                fontWeight: accent ? FontWeight.w500 : FontWeight.w400,
                color: colors.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summary(_Preview p) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final card = p.sources.where((s) => s.id == primary).firstOrNull;
    final manager = card == null || _management(card).isNotEmpty
        ? card
        : p.sources.where((s) => _management(s).isNotEmpty).firstOrNull;
    Widget row(String key, String title, String value, _Source source) =>
        InkWell(
          key: ValueKey('merge-summary-$key'),
          onTap: saving ? null : () => _jump(key),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        value,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'ГИС № ${source.number}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.edit_outlined, size: 18, color: colors.primary),
              ],
            ),
          ),
        );
    return Container(
      key: _target('summary'),
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: .06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.primary.withValues(alpha: .24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Что будет в карточке дома', style: theme.textTheme.titleMedium),
          if (card == null)
            const Text(
              'Выберите основную запись, чтобы увидеть адрес и управление.',
            )
          else ...[
            row('primary', 'Адрес и лицевые счета', card.address, card),
            if (manager != null)
              Text(
                'Управление по записи ГИС № ${manager.number}\n${_management(manager)}',
              )
            else
              const Text('В этих записях нет подтверждённого управления.'),
          ],
          for (final field in p.fields)
            if (choices[field.key] case final int id) ...[
              const Divider(height: 1),
              row(
                field.key,
                field.label,
                _display(
                  field.values[p.sources.indexWhere((s) => s.id == id)],
                  field.key,
                ),
                p.sources.firstWhere((s) => s.id == id),
              ),
            ],
          if (p.fields.length != choices.length)
            Text(
              'Осталось выбрать значений · ${p.fields.length - choices.length}',
            ),
          const SizedBox(height: 8),
          _noteBox(
            'Обе исходные записи сохранятся. Лицевые счета, документы и привязки к реестру останутся у своих записей.',
            icon: Icons.shield_outlined,
          ),
        ],
      ),
    );
  }

  Widget _content(_Preview p) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final old = p.merged;
    Widget heading(String text, {String? target}) => Padding(
      key: target == null ? null : _target(target),
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    Widget prior(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text('Ранее выбрано · $text', style: theme.textTheme.bodySmall),
    );
    final isDark = theme.brightness == Brightness.dark;
    final hasOptional = p.fields.any(
      (field) => _singleValueIndex(field) != null,
    );
    final warning = p.warning;
    return Scrollbar(
      controller: _scroll,
      thumbVisibility: true,
      thickness: 4,
      radius: const Radius.circular(4),
      child: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.only(right: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!p.undoOnly)
              Text(
                p.review
                    ? 'Данные изменились. Сверьте обе записи и снова выберите основную.'
                    : old == null
                    ? 'В вашей организации будет одна карточка дома. Вы можете взять данные из обеих записей ГИС ЖКХ.'
                    : 'В вашей организации одна карточка. Можно изменить выбор или вернуть две карточки.',
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.38),
              ),
            if (old != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: saving ? null : () => _save(p, undo: true),
                  icon: const Icon(Icons.undo_rounded),
                  label: const Text('Отменить объединение'),
                ),
              ),
            if (widget.peerId != null && !p.undoOnly) ...[
              const SizedBox(height: 8),
              _noteBox(
                'Объединение действует только на вашей карте. Привязки к реестру и сведения об УК останутся у исходных записей.',
                icon: Icons.info_outline_rounded,
                accent: true,
              ),
            ],
            if (warning.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: theme.colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        warning,
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            heading(
              p.undoOnly ? 'Исходные записи' : 'Основная запись ГИС ЖКХ',
              target: 'primary',
            ),
            if (!p.undoOnly)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'Она определяет адрес, номер ГИС и список лицевых счетов. Если управление подтверждено только в другой записи, покажем его и укажем источник.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Color.lerp(
                      colors.onSurface,
                      colors.onSurfaceVariant,
                      0.22,
                    ),
                  ),
                ),
              ),
            if (p.review && old?['primary_address'] != null)
              prior(old!['primary_address']),
            _options(p),
            if (p.fields.isNotEmpty && !p.undoOnly) ...[
              const Divider(height: 26),
              Text(
                'Какие данные оставить',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Для каждого поля выберите запись с верными данными.'
                '${hasOptional ? ' Если заполнена одна запись, можно взять её значение или оставить поле пустым.' : ''}',
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.38),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < p.fields.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                Container(
                  key: _target(p.fields[i].key),
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? colors.surfaceContainerHigh
                        : colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: colors.outlineVariant.withAlpha(
                        isDark ? 120 : 170,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        p.fields[i].label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (p.review && old?['choices']?[p.fields[i].key] != null)
                        prior(
                          _display(
                            old!['values']?[p.fields[i].key],
                            p.fields[i].key,
                          ),
                        ),
                      _options(p, p.fields[i]),
                    ],
                  ),
                ),
              ],
            ],
            if (p.changes.isNotEmpty) ...[
              const Divider(height: 26),
              Text(
                'Проверьте изменения',
                key: _target('changes'),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'В новых данных ГИС ЖКХ прежнего значения больше нет. '
                'Чтобы сохранить прежние сведения, закройте окно без сохранения.',
              ),
              for (final change in p.changes) ...[
                heading(change.label),
                prior(_display(change.previous, change.key)),
                if (change.current == null)
                  Text(
                    'В обеих записях нет данных. Поле будет очищено.',
                    style: TextStyle(color: colors.error),
                  )
                else
                  Text(
                    'После сохранения · ${_display(change.current, change.key)}',
                  ),
              ],
              CheckboxListTile(
                key: const ValueKey('merge-accept-changes'),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                value: acceptChanges,
                onChanged: saving
                    ? null
                    : (v) => setState(() => acceptChanges = v == true),
                title: Text(
                  p.changes.any((f) => f.current == null)
                      ? 'Подтверждаю изменения и очистку указанных полей'
                      : 'Подтверждаю замену значений',
                ),
              ),
            ],
            if (!p.undoOnly) _summary(p),
            if (widget.peerId != null && !p.undoOnly) ...[
              const SizedBox(height: 8),
              if (p.warning.isNotEmpty)
                CheckboxListTile(
                  key: const ValueKey('merge-confirm-cadastre'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'Я сверил документы и проверил разные кадастровые номера',
                  ),
                  value: confirmCadastre,
                  onChanged: saving
                      ? null
                      : (v) => setState(() => confirmCadastre = v == true),
                ),
              CheckboxListTile(
                key: const ValueKey('merge-confirm-same'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Подтверждаю, что это один и тот же дом'),
                value: confirmSameHouse,
                onChanged: saving
                    ? null
                    : (v) => setState(() => confirmSameHouse = v == true),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allowed =
        identical(ref.watch(registryServiceProvider), widget.service) &&
        _allowed(ref.watch(permissionStateProvider)) &&
        !ref.watch(isOfflineProvider);
    final p = allowed ? preview : null;
    final message = allowed
        ? error
        : 'Проверьте подключение, организацию и свои права.';

    final missing = p?.fields
        .where((f) => !choices.containsKey(f.key))
        .firstOrNull;
    final (destination, prompt) = switch (p) {
      null => ('', ''),
      _ when primary == null => ('primary', 'Выберите основную запись'),
      _ when missing != null => (
        missing.key,
        'Выбрано ${choices.length} из ${p.fields.length} · К следующему',
      ),
      _ when p.changes.isNotEmpty && !acceptChanges => (
        'changes',
        'Проверьте изменения',
      ),
      _
          when widget.peerId != null &&
              (!confirmSameHouse || p.warning.isNotEmpty && !confirmCadastre) =>
        ('summary', 'Проверить итог и подтвердить'),
      _ => ('summary', 'Проверить итог'),
    };
    return PopScope(
      canPop: !saving,
      child: Dialog(
        insetPadding: const EdgeInsets.all(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640, maxHeight: 730),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        p?.merged == null
                            ? 'Объединить карточки'
                            : 'Данные одного дома',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      onPressed: saving ? null : () => Navigator.pop(context),
                      tooltip: 'Закрыть',
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                if (p != null) ...[
                  Flexible(child: _content(p)),
                  const Divider(height: 16),
                  if (!p.undoOnly)
                    TextButton.icon(
                      key: const ValueKey('merge-next'),
                      style: TextButton.styleFrom(
                        foregroundColor: Color.lerp(
                          Theme.of(context).colorScheme.onSurface,
                          Theme.of(context).colorScheme.onSurfaceVariant,
                          0.22,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      icon: Icon(
                        destination == 'summary'
                            ? Icons.fact_check_outlined
                            : Icons.arrow_downward_rounded,
                        size: 18,
                      ),
                      label: Text(prompt, textAlign: TextAlign.center),
                      onPressed: saving ? null : () => _jump(destination),
                    ),
                  if (!p.undoOnly)
                    FilledButton(
                      onPressed: !saving && _ready(p) ? () => _save(p) : null,
                      child: Text(
                        saving
                            ? 'Сохраняем…'
                            : p.merged == null
                            ? 'Объединить'
                            : 'Сохранить изменения',
                      ),
                    ),
                ] else if (message != null) ...[
                  Flexible(child: SingleChildScrollView(child: Text(message))),
                  if (allowed)
                    FilledButton(
                      onPressed: _load,
                      child: const Text('Обновить данные'),
                    ),
                ] else ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: 12),
                  const Text('Сравниваем записи ГИС ЖКХ…'),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
