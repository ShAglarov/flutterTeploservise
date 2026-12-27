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
  final _scroll = ScrollController();
  RegistryData? preview;
  RegistryData? company;
  _Action? action;
  String? error;
  bool picking = false;
  bool saving = false;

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

  Widget _message(
    String label,
    String value, {
    String details = '',
    IconData? icon,
    bool accent = false,
    String? badge,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accentInk = isDark
        ? const Color(0xFF9CD1FF)
        : const Color(0xFF0055B8);
    final labelInk = accent
        ? accentInk
        : Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.2)!;
    final detailInk = Color.lerp(
      colors.onSurface,
      colors.onSurfaceVariant,
      0.22,
    );
    final labelStyle = TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
      color: labelInk,
      height: 1.28,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final badgeAccent = isDark
        ? const Color(0xFFFFB74D)
        : const Color(0xFFD97706);
    final badgeInk = isDark
        ? const Color(0xFFFFD180)
        : const Color(0xFF9A3412);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 7),
      decoration: BoxDecoration(
        color: accent
            ? colors.primary.withAlpha(isDark ? 32 : 16)
            : (isDark
                  ? colors.surfaceContainerHigh
                  : colors.onSurface.withAlpha(8)),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: accent
              ? colors.primary.withAlpha(isDark ? 130 : 95)
              : colors.outlineVariant.withAlpha(isDark ? 155 : 210),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (badge == null || badge.isEmpty)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (icon != null) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(icon, size: 15, color: labelInk),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(child: Text(label, style: labelStyle)),
              ],
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (icon != null) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(icon, size: 15, color: labelInk),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(child: Text(label, style: labelStyle)),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: badgeAccent.withAlpha(isDark ? 42 : 28),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: badgeAccent.withAlpha(isDark ? 150 : 120),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.archive_outlined, size: 13, color: badgeInk),
                      const SizedBox(width: 4),
                      Text(
                        badge,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                          color: badgeInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
              height: 1.3,
            ),
          ),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 1),
            Text(
              details,
              style: TextStyle(
                fontSize: 12.5,
                color: detailInk,
                height: 1.28,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _confirmNotice(
    String text, {
    required IconData icon,
    required Color accent,
    required Color ink,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: accent.withAlpha(isDark ? 34 : 20),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: accent.withAlpha(isDark ? 135 : 105)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: ink),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                height: 1.36,
                fontWeight: FontWeight.w500,
                color: colors.onSurface,
              ),
            ),
          ),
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
    final subInk = Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.25);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        color: colors.primary.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(13),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          dense: true,
          visualDensity: const VisualDensity(vertical: -1),
          minLeadingWidth: 20,
          horizontalTitleGap: 10,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 1,
          ),
          leading: Icon(icon, color: colors.primary, size: 20),
          title: Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          subtitle: detail.isEmpty
              ? null
              : Text(
                  detail,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: subInk,
                    height: 1.28,
                  ),
                ),
          trailing: Icon(Icons.chevron_right, size: 18, color: subInk),
          onTap: onTap,
        ),
      ),
    );
  }

  Widget _body(RegistryData row) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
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

    return Scrollbar(
      controller: _scroll,
      thumbVisibility: true,
      thickness: 4,
      radius: const Radius.circular(4),
      child: SingleChildScrollView(
        key: ValueKey(action),
        controller: _scroll,
        padding: const EdgeInsets.only(right: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              row['address'],
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
                height: 1.3,
              ),
            ),
            if (number.isNotEmpty || peer.isNotEmpty) ...[
              const SizedBox(height: 5),
              Align(
                alignment: Alignment.centerLeft,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.onSurface.withAlpha(isDark ? 20 : 12),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(
                      color: colors.outlineVariant.withAlpha(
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
                      [
                        if (number.isNotEmpty) 'ГИС № $number',
                        if (peer.isNotEmpty) 'ГИС № $peer',
                      ].join(' · '),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (peer.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Выбор действует для обеих записей этого дома.',
                style: TextStyle(
                  fontSize: 13,
                  color: Color.lerp(
                    colors.onSurface,
                    colors.onSurfaceVariant,
                    0.2,
                  ),
                ),
              ),
            ],
            _message(
              [
                'По документам',
                if (hasCompany && basis != null) basis,
              ].join(' · '),
              assigned.isEmpty ? 'УК не подтверждена' : assigned,
              details: _details(row['company_inn'], row['company_ogrn']),
              icon: Icons.description_outlined,
            ),
            if (!confirm || reset) ...[
              _message(
                [
                  'Выгрузка ГИС ЖКХ',
                  if (imported.isNotEmpty) imported,
                  if (peer.isNotEmpty && number.isNotEmpty) '№ $number',
                ].join(' · '),
                original(row['gis_company_name']),
                details: _details(row['gis_inn'], row['gis_ogrn']),
                icon: Icons.cloud_download_outlined,
              ),
              if (peer.isNotEmpty)
                _message(
                  'Вторая запись ГИС № $peer',
                  _text(row['peer_gis_company_name']).isEmpty
                      ? 'Нет сведений об УК'
                      : _text(row['peer_gis_company_name']),
                  icon: Icons.link_rounded,
                ),
            ],
            if (manual != null && !confirm)
              _message(
                [
                  'Уточнено вручную',
                  if (updated.isNotEmpty) updated,
                ].join(' · '),
                manual['action'] == 'missing'
                    ? 'УК не указана'
                    : _text(manual['company_name']),
                details: _details(manual['company_inn'], manual['company_ogrn']),
                icon: Icons.edit_outlined,
                accent: true,
              ),
            if (note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.info_outline_rounded,
                        color: colors.primary,
                        size: 17,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        [
                          note,
                          if (_text(row['other_gis_address']).isNotEmpty &&
                              row['other_record_kind'] != 'identified')
                            'Адрес второй записи · ${row['other_gis_address']}',
                        ].join('\n'),
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.34,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const Divider(height: 16),
            if (!confirm) ...[
              Text(
                'Что сейчас указано в ГИС ЖКХ?',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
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
              Text(
                'Снять ручное уточнение?',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              _confirmNotice(
                'Приложение снова будет сверять дом по данным выгрузки.',
                icon: Icons.undo_rounded,
                accent: isDark
                    ? const Color(0xFFFFB74D)
                    : const Color(0xFFD97706),
                ink: isDark
                    ? const Color(0xFFFFD180)
                    : const Color(0xFFB45309),
              ),
            ] else ...[
              Text(
                'После сохранения',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (action == _Action.company) ...[
                _message(
                  'По ГИС ЖКХ',
                  _text(company!['name']),
                  details: _details(company!['inn'], company!['ogrn']),
                  icon: Icons.edit_outlined,
                  accent: true,
                  badge: company!['archived'] == true ? 'УК из архива' : null,
                ),
                const SizedBox(height: 8),
                if (canChooseOther && company!['id'] == otherId)
                  Text(
                    'Проверьте на портале, что эта УК указана и в записи № $number. Дома останутся раздельными.',
                  ),
                if (!hasCompany)
                  _confirmNotice(
                    'УК из ГИС сохранится. Назначение по документам требует отдельной проверки.',
                    icon: Icons.warning_amber_rounded,
                    accent: isDark
                        ? const Color(0xFFFFB74D)
                        : const Color(0xFFD97706),
                    ink: isDark
                        ? const Color(0xFFFFD180)
                        : const Color(0xFFB45309),
                  )
                else if (company!['id'] == id)
                  _confirmNotice(
                    'Сведения об УК совпадут.',
                    icon: Icons.check_circle_outline_rounded,
                    accent: isDark
                        ? const Color(0xFF4ADE80)
                        : const Color(0xFF15803D),
                    ink: isDark
                        ? const Color(0xFF86EFAC)
                        : const Color(0xFF15803D),
                  )
                else
                  _confirmNotice(
                    'В ГИС указана другая УК. Если дом перешёл к новой УК, оставьте здесь ту, которая ещё указана в ГИС.',
                    icon: Icons.compare_arrows_rounded,
                    accent: isDark
                        ? const Color(0xFFFFB74D)
                        : const Color(0xFFD97706),
                    ink: isDark
                        ? const Color(0xFFFFD180)
                        : const Color(0xFFB45309),
                  ),
              ] else
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withAlpha(isDark ? 32 : 16),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: colors.primary.withAlpha(isDark ? 130 : 95),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.business_outlined,
                          size: 18,
                          color: isDark
                              ? const Color(0xFF9CD1FF)
                              : const Color(0xFF0055B8),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'В ГИС не указана УК',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.push_pin_outlined,
                        size: 17,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Приложение будет использовать это уточнение даже после новой выгрузки, пока вы не измените или не отмените его.',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.38,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? colors.surfaceContainerHighest.withAlpha(175)
                    : colors.onSurface.withAlpha(13),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: colors.outlineVariant.withAlpha(isDark ? 190 : 230),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.shield_outlined,
                      size: 17,
                      color: colors.onSurface.withAlpha(205),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Изменения видны только вашей организации. ГИС ЖКХ и общий реестр УК останутся без изменений.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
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
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 780),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 6, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Row(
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
                ),
                Flexible(
                  child: message != null
                      ? SingleChildScrollView(
                          padding: const EdgeInsets.only(right: 10),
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
                      ? const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: LinearProgressIndicator(),
                        )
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

  Widget _resultCard(RegistryData item, ColorScheme colors, bool isDark) {
    final inn = _text(item['inn']);
    final ogrn = _text(item['ogrn']);
    final merged = item['merged_into'] != null;
    final enabled =
        !merged &&
        item['id'] is int &&
        item['id'] > 0 &&
        _text(item['name']).isNotEmpty;
    final metaInk = enabled
        ? Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.18)
        : colors.onSurface.withAlpha(125);
    final metaStyle = TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w500,
      height: 1.3,
      color: metaInk,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final hasMeta = inn.isNotEmpty || ogrn.isNotEmpty || merged;
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Material(
        color: enabled
            ? (isDark
                  ? colors.surfaceContainerHigh
                  : colors.onSurface.withAlpha(8))
            : (isDark
                  ? colors.surfaceContainerLow
                  : colors.onSurface.withAlpha(4)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
          side: BorderSide(
            color: colors.outlineVariant.withAlpha(
              enabled ? (isDark ? 155 : 210) : (isDark ? 95 : 130),
            ),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          dense: true,
          minVerticalPadding: 6,
          horizontalTitleGap: 8,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 3,
          ),
          title: Text(
            _text(item['name']),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.3,
              color: enabled
                  ? colors.onSurface
                  : colors.onSurface.withAlpha(140),
            ),
          ),
          subtitle: !hasMeta
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 2,
                    children: [
                      if (inn.isNotEmpty) Text('ИНН $inn', style: metaStyle),
                      if (ogrn.isNotEmpty) Text('ОГРН $ogrn', style: metaStyle),
                      if (merged)
                        Text(
                          'Объединена с другой УК',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            height: 1.3,
                            color: Color.lerp(
                              colors.onSurface,
                              colors.onSurfaceVariant,
                              0.3,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
          trailing: enabled
              ? Icon(
                  Icons.chevron_right,
                  size: 19,
                  color: Color.lerp(
                    colors.onSurface,
                    colors.onSurfaceVariant,
                    0.25,
                  ),
                )
              : null,
          enabled: enabled,
          onTap: () => widget.choose(item),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final query = controller.text.trim();
    final noteInk = Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.2);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: IosSearchBar(
            controller: controller,
            hintText: 'Название или ИНН',
            onChanged: _search,
          ),
        ),
        const SizedBox(height: 8),
        Flexible(
          child: _SearchResultsScroll(
            key: ValueKey((query, archived)),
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
              if (query.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Введите название или ИНН организации, которую видите в ГИС ЖКХ.',
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.38,
                      color: noteInk,
                    ),
                  ),
                )
              else if (items?.isEmpty == true)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'УК не найдена. Проверьте название или ИНН.',
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.38,
                      color: noteInk,
                    ),
                  ),
                ),
              for (final item in items ?? const <RegistryData>[])
                _resultCard(item, colors, isDark),
              if (failed) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Не удалось получить список организаций.',
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.38,
                      color: colors.onSurface,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _load,
                  child: const Text('Повторить поиск'),
                ),
              ] else if (query.isNotEmpty && (items == null || request != null))
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: LinearProgressIndicator(),
                )
              else if (items != null && items!.length < total)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: TextButton(
                    onPressed: _load,
                    child: const Text('Показать ещё'),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SearchResultsScroll extends StatefulWidget {
  const _SearchResultsScroll({super.key, required this.children});

  final List<Widget> children;

  @override
  State<_SearchResultsScroll> createState() => _SearchResultsScrollState();
}

class _SearchResultsScrollState extends State<_SearchResultsScroll> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scrollbar(
      controller: _scroll,
      thumbVisibility: true,
      thickness: 4,
      radius: const Radius.circular(4),
      child: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.only(right: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: widget.children,
        ),
      ),
    );
  }
}
