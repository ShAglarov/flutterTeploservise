import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../services/permission_service.dart';
import '../widgets/ios_ui.dart';
import 'map_registry.dart';
import 'registry_service.dart';

bool _allowed(PermissionSnapshot p) =>
    readsRegistryMap(p) && p.hasPermission(PermissionKey.savedLocationUpdate);

/// Records an observation in this organization only. The caller refreshes
/// the report and the map when the operation returns true.
Future<bool> showGisManualDialog(BuildContext context, int locationId) async {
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
    builder: (_) => _GisDialog(service, locationId),
  );
  return result == true &&
      context.mounted &&
      identical(scope.read(registryServiceProvider), service);
}

String _text(Object? value) => value?.toString().trim() ?? '';

String _date(Object? value, {bool time = false}) {
  final raw = _text(value);
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return '';
  if (!time || !raw.contains('T')) {
    return DateFormat('dd.MM.yyyy').format(parsed);
  }
  final moscow = parsed.toUtc().add(const Duration(hours: 3));
  return '${DateFormat('dd.MM.yyyy · HH:mm').format(moscow)} мск';
}

String _details(Object? inn, Object? ogrn) => [
  if (_text(inn).isNotEmpty) 'ИНН ${_text(inn)}',
  if (_text(ogrn).isNotEmpty) 'ОГРН ${_text(ogrn)}',
].join(' · ');

class _GisDialog extends ConsumerStatefulWidget {
  const _GisDialog(this.service, this.locationId);

  final RegistryService service;
  final int locationId;

  @override
  ConsumerState<_GisDialog> createState() => _GisDialogState();
}

enum _Action { company, missing, reset }

class _GisDialogState extends ConsumerState<_GisDialog> {
  RegistryData? preview;
  RegistryData? company;
  _Action? action;
  String? error;
  bool picking = false;
  bool saving = false;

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
      _clear();
    });
    try {
      final data = await widget.service.get(
        '/locations/${widget.locationId}/gis-manual',
      );
      if (!mounted) return;
      if (data['location_id'] != widget.locationId ||
          data['address'] is! String ||
          _text(data['address']).isEmpty ||
          _text(data['token']).isEmpty ||
          data['token'] is! String ||
          (data['manual'] != null && data['manual'] is! RegistryData)) {
        throw const FormatException();
      }
      setState(() => preview = data);
    } catch (e) {
      if (mounted) _failed(e);
    }
  }

  void _clear() {
    action = null;
    company = null;
    picking = false;
  }

  void _failed(Object e) {
    final status = e is DioException ? e.response?.statusCode : null;
    setState(() {
      error = switch (status) {
        401 ||
        403 => 'Доступ изменился. Проверьте права на редактирование домов.',
        404 => 'Эта карточка больше недоступна. Найдите дом заново.',
        409 => 'Данные изменились. Обновите их и проверьте выбор заново.',
        422 => 'Проверьте дом и выбранную организацию. Обновите данные.',
        _ =>
          saving
              ? 'Нет подтверждения от сервера. Обновите данные, чтобы проверить результат.'
              : 'Не удалось получить сведения. Проверьте подключение и повторите попытку.',
      };
      saving = false;
      preview = null;
      _clear();
    });
  }

  void _choose(_Action next, [RegistryData? selected]) {
    if (!active || saving) return;
    FocusScope.of(context).unfocus();
    setState(() {
      picking = false;
      action = next;
      company = selected;
    });
  }

  Future<void> _save() async {
    if (!active || saving || preview == null || action == null) return;
    setState(() => saving = true);
    try {
      await widget.service.saveGisManual(widget.locationId, {
        'token': preview!['token'],
        'action': action!.name,
        if (action == _Action.company) 'company_id': company!['id'],
      });
      if (mounted) Navigator.pop(context, active);
    } catch (e) {
      if (mounted) _failed(e);
    }
  }

  Widget _message(String label, String value, [String details = '']) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(value, style: theme.textTheme.titleSmall),
          if (details.isNotEmpty)
            Text(details, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }

  Widget _option(
    IconData icon,
    String title,
    VoidCallback onTap, [
    String detail = '',
  ]) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: colors.primary.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          dense: true,
          minLeadingWidth: 20,
          horizontalTitleGap: 10,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 3,
          ),
          leading: Icon(icon, color: colors.primary, size: 21),
          title: Text(title, style: Theme.of(context).textTheme.titleSmall),
          subtitle: detail.isEmpty ? null : Text(detail),
          trailing: const Icon(Icons.chevron_right, size: 18),
          onTap: onTap,
        ),
      ),
    );
  }

  Widget _body(RegistryData row) {
    final theme = Theme.of(context);
    final manual = row['manual'] as RegistryData?;
    final imported = _date(row['gis_imported_at']);
    final updated = _date(manual?['created_at'], time: true);
    final number = _text(row['gis_number']);
    final peer = _text(row['peer_gis_number']);
    final note = _text(row['other_record_note']);
    final assigned = _text(row['company_name']);
    final id = row['company_id'];
    final basis = registryBasisLabels[row['basis']];
    final hasCompany = assigned.isNotEmpty && id is int && id > 0;
    final otherId = row['other_company_id'];
    final otherName = _text(row['other_gis_name']);
    final otherNumber = _text(row['other_gis_number']);
    final canChooseOther =
        const {'candidate', 'identified'}.contains(row['other_record_kind']) &&
        peer.isEmpty &&
        note.isNotEmpty &&
        otherNumber.isNotEmpty &&
        number != otherNumber &&
        otherName.isNotEmpty &&
        otherId is int &&
        otherId > 0 &&
        otherId != id;
    final confirm = action != null;
    final reset = action == _Action.reset;
    String original(Object? name) {
      if (_text(name).isNotEmpty) return _text(name);
      if (row['gis_status'] == 'absent') return 'В выгрузке дом не найден';
      return switch (row['gis_source']) {
        'none' => 'Нет сведений из выгрузки',
        'invalid' => 'Данные требуют проверки',
        _ => 'УК не указана',
      };
    }

    return SingleChildScrollView(
      key: ValueKey(action),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(row['address'], style: theme.textTheme.titleSmall),
          if (number.isNotEmpty || peer.isNotEmpty)
            Text(
              [
                if (number.isNotEmpty) 'ГИС № $number',
                if (peer.isNotEmpty) 'ГИС № $peer',
              ].join(' · '),
              style: theme.textTheme.bodySmall,
            ),
          if (peer.isNotEmpty)
            const Text('Выбор действует для обеих записей этого дома.'),
          _message(
            [
              'По документам',
              if (hasCompany && basis != null) basis,
            ].join(' · '),
            assigned.isEmpty ? 'УК не подтверждена' : assigned,
            _details(row['company_inn'], row['company_ogrn']),
          ),
          if (!confirm || reset) ...[
            _message(
              [
                'Выгрузка ГИС ЖКХ',
                if (imported.isNotEmpty) imported,
                if (peer.isNotEmpty && number.isNotEmpty) '№ $number',
              ].join(' · '),
              original(row['gis_company_name']),
              _details(row['gis_inn'], row['gis_ogrn']),
            ),
            if (peer.isNotEmpty)
              _message(
                'Вторая запись ГИС № $peer',
                _text(row['peer_gis_company_name']).isEmpty
                    ? 'Нет сведений об УК'
                    : _text(row['peer_gis_company_name']),
              ),
          ],
          if (manual != null && !confirm)
            _message(
              ['Уточнено вручную', if (updated.isNotEmpty) updated].join(' · '),
              manual['action'] == 'missing'
                  ? 'УК не указана'
                  : _text(manual['company_name']),
              _details(manual['company_inn'], manual['company_ogrn']),
            ),
          if (note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    color: theme.colorScheme.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      [
                        note,
                        if (_text(row['other_gis_address']).isNotEmpty &&
                            row['other_record_kind'] != 'identified')
                          'Адрес второй записи · ${row['other_gis_address']}',
                      ].join('\n'),
                    ),
                  ),
                ],
              ),
            ),
          const Divider(height: 26),
          if (!confirm) ...[
            Text(
              'Что сейчас указано в ГИС ЖКХ?',
              style: theme.textTheme.titleMedium,
            ),
            if (hasCompany)
              _option(
                Icons.check_circle_outline,
                'Указана УК из документов',
                () => _choose(_Action.company, {
                  'id': id,
                  'name': assigned,
                  'inn': row['company_inn'],
                  'ogrn': row['company_ogrn'],
                }),
                assigned,
              ),
            if (canChooseOther)
              _option(
                Icons.content_copy_rounded,
                'Указана та же УК, что в записи № $otherNumber',
                () => _choose(_Action.company, {
                  'id': otherId,
                  'name': otherName,
                  'ogrn': row['other_gis_ogrn'],
                  'inn': row['other_gis_inn'],
                }),
                otherName,
              ),
            _option(
              Icons.search_rounded,
              hasCompany ? 'Выбрать другую УК' : 'Выбрать УК',
              () => setState(() => picking = true),
              'Поиск по названию или ИНН',
            ),
            _option(
              Icons.business_outlined,
              'В ГИС не указана УК',
              () => _choose(_Action.missing),
            ),
            if (manual != null)
              _option(
                Icons.undo_rounded,
                'Вернуть данные выгрузки',
                () => _choose(_Action.reset),
                'Снять ручное уточнение',
              ),
          ] else if (reset) ...[
            Text('Снять ручное уточнение?', style: theme.textTheme.titleMedium),
            const Text(
              'Приложение снова будет сверять дом по данным выгрузки.',
            ),
          ] else ...[
            Text('После сохранения', style: theme.textTheme.titleMedium),
            if (action == _Action.company) ...[
              _message(
                company!['archived'] == true
                    ? 'По ГИС ЖКХ · УК из архива'
                    : 'По ГИС ЖКХ',
                _text(company!['name']),
                _details(company!['inn'], company!['ogrn']),
              ),
              const SizedBox(height: 8),
              if (canChooseOther && company!['id'] == otherId)
                Text(
                  'Проверьте на портале, что эта УК указана и в записи № $number. Дома останутся раздельными.',
                ),
              Text(
                !hasCompany
                    ? 'УК из ГИС сохранится. Назначение по документам требует отдельной проверки.'
                    : company!['id'] == id
                    ? 'Сведения об УК совпадут.'
                    : 'В ГИС указана другая УК. Если дом перешёл к новой УК, оставьте здесь ту, которая ещё указана в ГИС.',
              ),
            ] else
              const Text('В ГИС не указана УК'),
            const SizedBox(height: 8),
            const Text(
              'Приложение будет использовать это уточнение даже после новой выгрузки, пока вы не измените или не отмените его.',
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Изменения видны только вашей организации. ГИС ЖКХ и общий реестр УК останутся без изменений.',
            style: theme.textTheme.bodySmall,
          ),
          if (confirm) ...[
            const SizedBox(height: 12),
            FilledButton(
              onPressed: saving ? null : _save,
              child: Text(
                saving
                    ? 'Сохраняем…'
                    : reset
                    ? 'Снять уточнение'
                    : 'Сохранить',
              ),
            ),
          ],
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
    final message = allowed
        ? error
        : 'Проверьте подключение, организацию и свои права.';
    final next = allowed && (picking || action != null);
    return PopScope(
      canPop: !saving,
      child: Dialog(
        insetPadding: const EdgeInsets.all(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (next)
                      IconButton(
                        tooltip: 'Назад',
                        onPressed: saving ? null : () => setState(_clear),
                        icon: const Icon(Icons.arrow_back),
                      ),
                    Expanded(
                      child: Text(
                        !next
                            ? 'УК в ГИС ЖКХ'
                            : picking
                            ? 'Выбор УК'
                            : 'Проверьте выбор',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Закрыть',
                      onPressed: saving ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Flexible(
                  child: message != null
                      ? SingleChildScrollView(
                          child: Column(
                            children: [
                              Text(message),
                              if (allowed)
                                TextButton(
                                  onPressed: _load,
                                  child: const Text('Обновить данные'),
                                ),
                            ],
                          ),
                        )
                      : preview == null
                      ? const LinearProgressIndicator()
                      : picking
                      ? _Search(
                          widget.service,
                          (item) => _choose(_Action.company, item),
                        )
                      : _body(preview!),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Search extends StatefulWidget {
  const _Search(this.service, this.choose);
  final RegistryService service;
  final ValueChanged<RegistryData> choose;

  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  static const _limit = 20;
  final controller = TextEditingController();
  Timer? timer;
  CancelToken? request;
  List<RegistryData>? items;
  int total = 0;
  bool failed = false;
  bool archived = false;

  @override
  void dispose() {
    timer?.cancel();
    request?.cancel();
    controller.dispose();
    super.dispose();
  }

  void _search(String text) {
    timer?.cancel();
    request?.cancel();
    setState(() {
      request = null;
      items = null;
      failed = false;
    });
    if (text.trim().isNotEmpty) {
      timer = Timer(const Duration(milliseconds: 320), _load);
    }
  }

  Future<void> _load() async {
    if (request != null) return;
    final token = request = CancelToken();
    setState(() => failed = false);
    try {
      final data = await widget.service.get(
        '/organizations',
        query: {
          'q': controller.text.trim(),
          if (archived) 'status': 'archived',
          'offset': items?.length ?? 0,
          'limit': _limit,
        },
        token: token,
      );
      if (!mounted || token.isCancelled) return;
      final rows = (data['items'] as List).cast<RegistryData>();
      setState(() {
        items = [...?items, ...rows];
        total = rows.isEmpty ? items!.length : data['total'] as int;
        request = null;
      });
    } catch (_) {
      if (!mounted || token.isCancelled) return;
      setState(() {
        failed = true;
        request = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        IosSearchBar(
          controller: controller,
          hintText: 'Название или ИНН',
          onChanged: _search,
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView(
            key: ValueKey((controller.text.trim(), archived)),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: FilterChip(
                  label: const Text('Искать в архиве'),
                  selected: archived,
                  onSelected: (value) {
                    archived = value;
                    _search(controller.text);
                  },
                ),
              ),
              if (controller.text.trim().isEmpty)
                const Text(
                  'Введите название или ИНН организации, которую видите в ГИС ЖКХ.',
                )
              else if (items?.isEmpty == true)
                const Text('УК не найдена. Проверьте название или ИНН.'),
              for (final item in items ?? const <RegistryData>[])
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 5),
                  title: Text(_text(item['name'])),
                  subtitle: Text(
                    [
                      _details(item['inn'], item['ogrn']),
                      if (item['merged_into'] != null) 'Объединена с другой УК',
                    ].join(' · '),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  enabled:
                      item['merged_into'] == null &&
                      item['id'] is int &&
                      item['id'] > 0 &&
                      _text(item['name']).isNotEmpty,
                  onTap: () => widget.choose(item),
                ),
              if (failed) ...[
                const Text('Не удалось получить список организаций.'),
                TextButton(
                  onPressed: _load,
                  child: const Text('Повторить поиск'),
                ),
              ] else if (controller.text.trim().isNotEmpty &&
                  (items == null || request != null))
                const LinearProgressIndicator()
              else if (items != null && items!.length < total)
                TextButton(onPressed: _load, child: const Text('Показать ещё')),
            ],
          ),
        ),
      ],
    );
  }
}
