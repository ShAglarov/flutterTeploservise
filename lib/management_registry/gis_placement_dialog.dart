import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../services/permission_service.dart';
import 'gis_placement.dart';
import 'map_registry.dart';
import 'registry_service.dart';

bool _allowed(PermissionSnapshot rights) =>
    readsRegistryMap(rights) &&
    rights.hasPermission(PermissionKey.savedLocationUpdate);

/// One local GIS card, independent of the management company and its basis.
/// Only ask the caller to refresh if the original session still owns the map.
Future<bool> showGisPlacementDialog(
  BuildContext context,
  int locationId,
  RegistryData gis,
) async {
  final scope = ProviderScope.containerOf(context, listen: false);
  if (locationId <= 0 ||
      gis['can_set_gis_placement'] == false ||
      (gis['location_id'] != null && gis['location_id'] != locationId) ||
      !_allowed(scope.read(permissionStateProvider)) ||
      scope.read(isOfflineProvider)) {
    return false;
  }
  final service = scope.read(registryServiceProvider);
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PlacementDialog(service, locationId, gis),
  );
  return saved == true &&
      context.mounted &&
      identical(scope.read(registryServiceProvider), service);
}

enum _Choice {
  placed('Дом размещён', 'Карточка есть, даже если в ней не указана УК.'),
  absent('Дом не размещён', 'На портале нет карточки этого дома.'),
  reset('По данным выгрузки', 'Снять ручную отметку о размещении.');

  const _Choice(this.label, this.hint);
  final String label;
  final String hint;
}

class _PlacementDialog extends ConsumerStatefulWidget {
  const _PlacementDialog(this.service, this.locationId, this.gis);

  final RegistryService service;
  final int locationId;
  final RegistryData gis;

  @override
  ConsumerState<_PlacementDialog> createState() => _PlacementDialogState();
}

class _PlacementDialogState extends ConsumerState<_PlacementDialog> {
  RegistryData? _row;
  String? _error;
  _Choice? _choice;
  bool _saving = false;

  bool get _active =>
      mounted &&
      identical(ref.read(registryServiceProvider), widget.service) &&
      _allowed(ref.read(permissionStateProvider)) &&
      !ref.read(isOfflineProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _validate(RegistryData row) {
    final manual = row['manual'];
    if (row['location_id'] != widget.locationId ||
        row['address'] is! String ||
        (row['address'] as String).trim().isEmpty ||
        row['token'] is! String ||
        (row['token'] as String).trim().isEmpty ||
        !row.containsKey('manual') ||
        (manual != null &&
            (manual is! RegistryData ||
                !const {'placed', 'absent'}.contains(manual['action'])))) {
      throw const FormatException();
    }
  }

  Future<void> _load() async {
    if (!_active || _saving) return;
    setState(() => _error = null);
    try {
      final row = await widget.service.get(
        '/locations/${widget.locationId}/gis-placement',
      );
      _validate(row);
      if (mounted) setState(() => _row = row);
    } catch (e) {
      if (mounted) _failed(e);
    }
  }

  Future<void> _save() async {
    final row = _row;
    final choice = _choice;
    if (!_active || _saving || row == null || choice == null) return;
    setState(() => _saving = true);
    try {
      final saved = await widget.service.saveGisPlacement(widget.locationId, {
        'token': row['token'],
        'action': choice.name,
      });
      _validate(saved);
      if (saved['manual']?['action'] !=
          (choice == _Choice.reset ? null : choice.name)) {
        throw const FormatException();
      }
      if (mounted) Navigator.pop(context, _active);
    } catch (e) {
      if (mounted) _failed(e);
    }
  }

  void _failed(Object error) {
    final status = error is DioException ? error.response?.statusCode : null;
    setState(() {
      _error = switch (status) {
        401 || 403 => 'Проверьте права на редактирование домов.',
        404 || 405 => 'Сервер не поддерживает отметку или дом недоступен.',
        409 => 'Сведения изменились. Обновите данные и выберите статус заново.',
        422 => 'Проверьте, что выбрана карточка многоквартирного дома.',
        _ when _saving =>
          'Сервер не подтвердил сохранение. Обновите данные, чтобы проверить результат.',
        _ => 'Не удалось получить сведения. Проверьте подключение.',
      };
      _saving = false;
      _row = null;
      _choice = null;
    });
  }

  Widget _body(RegistryData row) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final manual = row['manual'] as RegistryData?;
    final gis = widget.gis;
    final number =
        (row.containsKey('gis_number') ? row['gis_number'] : gis['gis_number'])
            ?.toString()
            .trim() ??
        '';
    // Never present a stale manual decision as an automatic result after reset.
    final automatic =
        manual == null &&
        gis['gis_placement_source'] != 'manual' &&
        (gis['gis_number'] == null || gis['gis_number'] == number);
    final display = automatic
        ? gis
        : <String, dynamic>{'gis_placement': manual?['action'] ?? 'unknown'};
    final (icon, ink) = switch (gisPlacement(display)) {
      'placed' => (
        Icons.check_circle_outline_rounded,
        theme.brightness == Brightness.dark
            ? const Color(0xFF64DDB4)
            : const Color(0xFF00674B),
      ),
      'absent' => (Icons.remove_circle_outline, colors.error),
      _ => (Icons.help_outline, colors.onSurfaceVariant),
    };
    final date = DateTime.tryParse(manual?['created_at']?.toString() ?? '');
    final source = manual == null
        ? gisPlacementSource(display)
        : [
            'Уточнено вручную',
            if (date != null)
              '${DateFormat("dd.MM.yyyy · HH:mm").format(date.toUtc().add(const Duration(hours: 3)))} мск',
          ].join(' · ');
    final hintStyle = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
      height: 1.35,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(row['address'], style: theme.textTheme.titleSmall),
        if (number.isNotEmpty) Text('ГИС № $number', style: hintStyle),
        const SizedBox(height: 10),
        DecoratedBox(
          decoration: BoxDecoration(
            color: ink.withValues(alpha: .09),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 18, color: ink),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        gisPlacementLabel(display),
                        style: theme.textTheme.titleSmall?.copyWith(color: ink),
                      ),
                    ),
                  ],
                ),
                if (source.isNotEmpty) Text(source, style: hintStyle),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text('Что вы увидели на портале?', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        RadioGroup<_Choice>(
          groupValue: _choice,
          onChanged: (choice) {
            if (!_saving && _active) setState(() => _choice = choice);
          },
          child: Column(
            spacing: 6,
            children: [
              for (final choice in _Choice.values)
                if (choice != _Choice.reset || manual != null)
                  Material(
                    color: _choice == choice
                        ? colors.primary.withValues(alpha: .09)
                        : Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: _choice == choice
                            ? colors.primary
                            : colors.outlineVariant,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: RadioListTile<_Choice>(
                      value: choice,
                      enabled: !_saving,
                      horizontalTitleGap: 4,
                      contentPadding: const EdgeInsets.only(left: 2, right: 12),
                      minVerticalPadding: 8,
                      title: Text(
                        choice.label,
                        style: theme.textTheme.titleSmall,
                      ),
                      subtitle: Text(choice.hint, style: hintStyle),
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Отметка действует только в вашей организации. УК, общий реестр, выгрузка и данные на портале останутся без изменений.',
          style: hintStyle,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final allowed =
        identical(ref.watch(registryServiceProvider), widget.service) &&
        _allowed(ref.watch(permissionStateProvider)) &&
        !ref.watch(isOfflineProvider);
    final message = allowed
        ? _error
        : 'Проверьте подключение, организацию и свои права.';
    return PopScope(
      canPop: !_saving,
      child: Dialog(
        insetPadding: const EdgeInsets.all(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480, maxHeight: 710),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Дом в ГИС ЖКХ',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Закрыть',
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Flexible(
                  child: SingleChildScrollView(
                    child: message != null
                        ? Column(
                            children: [
                              Text(message),
                              if (allowed)
                                TextButton(
                                  onPressed: _load,
                                  child: const Text('Обновить данные'),
                                ),
                            ],
                          )
                        : _row == null
                        ? const LinearProgressIndicator()
                        : _body(_row!),
                  ),
                ),
                if (allowed && _row != null) ...[
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _choice != null && !_saving ? _save : null,
                    child: Text(
                      _saving
                          ? 'Сохраняем…'
                          : _choice == _Choice.reset
                          ? 'Снять отметку'
                          : 'Сохранить',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
