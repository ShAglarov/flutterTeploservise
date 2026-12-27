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

typedef _Source = ({int id, String address, String number, String? cadastre});
typedef _Field = ({String key, String label, List values});
typedef _Change = ({
  String key,
  String label,
  Object previous,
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
            previous: f['previous'] as Object,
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
      if (index < 0 || merged!['values']?[f.key] != f.values[index]) {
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
  if (value is bool) return value ? 'Да' : 'Нет';
  if (value is num && !key.contains('year')) return _decimal.format(value);
  final text = value?.toString() ?? '';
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
  _Preview? preview;
  String? error;
  int? primary;
  final choices = <String, int>{};
  bool saving = false;
  bool acceptChanges = false;
  bool confirmSameHouse = false;
  bool confirmCadastre = false;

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
        if (!next.review) {
          primary = next.merged?['primary_id'];
          choices.addAll(next.previous);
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
    Widget option(int index) {
      final source = p.sources[index];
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
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: selected ? colors.primary : colors.onSurfaceVariant,
                    size: 21,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          field == null
                              ? source.address
                              : _display(field.values[index], field.key),
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'ГИС № ${source.number}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        if (field == null &&
                            source.cadastre?.isNotEmpty == true)
                          Text(
                            'Кадастр · ${source.cadastre}',
                            style: theme.textTheme.bodySmall,
                          ),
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
            children: [option(0), const SizedBox(height: 8), option(1)],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: option(0)),
            const SizedBox(width: 10),
            Expanded(child: option(1)),
          ],
        );
      },
    );
  }

  Widget _content(_Preview p) {
    final theme = Theme.of(context);
    final old = p.merged;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(text, style: theme.textTheme.titleSmall),
    );
    Widget prior(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text('Ранее выбрано · $text', style: theme.textTheme.bodySmall),
    );
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            p.review
                ? 'Данные изменились. Сверьте обе записи и выберите адрес и значения заново.'
                : old == null
                ? 'Выберите адрес и данные для одной карточки дома на карте вашей организации.'
                : 'На карте вашей организации одна карточка. Можно изменить выбор или вернуть две карточки.',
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
          if (widget.peerId != null) ...[
            const SizedBox(height: 8),
            const Text(
              'Объединение действует только на вашей карте. Привязки к реестру и сведения об УК останутся у исходных записей.',
            ),
            if (p.warning.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  p.warning,
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
          heading('Основной адрес'),
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('Отсюда возьмём адрес и положение дома на карте.'),
          ),
          if (p.review && old?['primary_address'] != null)
            prior(old!['primary_address']),
          _options(p),
          if (widget.peerId != null && !p.undoOnly) ...[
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
          if (p.fields.isNotEmpty) ...[
            const Divider(height: 26),
            Text(
              'Какие значения показывать',
              style: theme.textTheme.titleMedium,
            ),
            for (final field in p.fields) ...[
              heading(field.label),
              if (p.review &&
                  old?['choices']?[field.key] != null &&
                  old?['values']?[field.key] != null)
                prior(_display(old!['values'][field.key], field.key)),
              _options(p, field),
            ],
          ],
          if (p.changes.isNotEmpty) ...[
            const Divider(height: 26),
            Text('Проверьте изменения', style: theme.textTheme.titleMedium),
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
                  style: TextStyle(color: theme.colorScheme.error),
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
          const SizedBox(height: 16),
          Text(
            'Пустые поля дополним из второй записи. Обе исходные карточки сохранятся. '
            'Лицевые счета и документы останутся у своих записей.',
            style: theme.textTheme.bodySmall,
          ),
        ],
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
    final remaining = p == null ? 0 : p.fields.length - choices.length;
    final confirmNeeded =
        p != null &&
        (p.changes.isNotEmpty && !acceptChanges ||
            widget.peerId != null &&
                (!confirmSameHouse ||
                    p.warning.isNotEmpty && !confirmCadastre));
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
                  const Divider(height: 20),
                  if (!p.undoOnly &&
                      (primary == null || remaining > 0 || confirmNeeded))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        primary == null
                            ? 'Выберите основной адрес'
                            : remaining > 0
                            ? 'Выбрано значений · ${choices.length} из ${p.fields.length}'
                            : 'Подтвердите изменения выше',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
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
