import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../models/location_directory.dart';
import '../models/location_models.dart';
import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../services/boiler_house_service.dart';
import '../services/permission_service.dart';
import '../services/tenant_service.dart';
import '../utils/heating_network_geometry.dart';

/// Пакетный подбор доступен только из тестового входа MapScreenState.
/// Список фиксируется при открытии, права проверяются перед каждой группой.
class HouseFootprintDialog extends ConsumerStatefulWidget {
  const HouseFootprintDialog({super.key, required this.houses});

  final List<SavedLocationResponse> houses;

  static bool canRun(PermissionSnapshot permissions) =>
      permissions.hasPermission(PermissionKey.savedLocationRead) &&
      permissions.allowsAction(PermissionKey.savedLocationUpdate);

  @override
  ConsumerState<HouseFootprintDialog> createState() =>
      _HouseFootprintDialogState();
}

class _HouseFootprintDialogState extends ConsumerState<HouseFootprintDialog> {
  final _scrollCtrl = ScrollController();
  final _missing = <FootprintRequest>[];
  final _osm = <FootprintRequest>[];
  late final BoilerHouseService _service;
  final _session = TenantService.sessionGeneration;
  bool _refreshOsm = false;
  bool _includeOffBalance = false;
  bool _hasOffBalance = false;
  bool _running = false;
  bool _stopping = false;
  int _processed = 0;
  int _found = 0;
  int _missed = 0;
  String? _outcome;

  int get _total => _missing.length + (_refreshOsm ? _osm.length : 0);

  @override
  void initState() {
    super.initState();
    _service = ref.read(boilerHouseServiceProvider);
    _selectHouses();
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _selectHouses() {
    _missing.clear();
    _osm.clear();
    for (final house in widget.houses) {
      final lat = house.latitude, lon = house.longitude;
      if (house.id <= 0 ||
          !lat.isFinite ||
          !lon.isFinite ||
          lat.abs() > 90 ||
          lon.abs() > 180 ||
          !hasHouseCoordinates(lat, lon)) {
        continue;
      }
      final data = house.additionalData;
      final hasPolygon = data?[kBoilerBuildingPolygonKey] != null;
      if (hasPolygon && !isOsmBuildingFootprint(data)) continue;
      if (house.isOffBalance == true) {
        _hasOffBalance = true;
        if (!_includeOffBalance) continue;
      }
      (hasPolygon ? _osm : _missing).add(
        FootprintRequest(
          isHouse: true,
          id: house.id,
          point: LatLng(lat, lon),
          address: house.name,
        ),
      );
    }
  }

  Future<void> _start() async {
    if (_running || _total == 0) return;
    setState(() => _running = true);
    // Соседние дома используют одну загрузку квартала OSM. Ограничиваем
    // пакет, чтобы укладываться в лимит сервера и быстро реагировать на стоп.
    final items = [..._missing, if (_refreshOsm) ..._osm]
      ..sort((a, b) => a.point.latitude.compareTo(b.point.latitude));
    const batchSize = 12;
    String? error;
    try {
      while (mounted && !_stopping && _processed < items.length) {
        if (_session != TenantService.sessionGeneration ||
            !identical(_service, ref.read(boilerHouseServiceProvider))) {
          error = 'Сеанс изменился. Подбор остановлен.';
          break;
        }
        if (!HouseFootprintDialog.canRun(ref.read(permissionStateProvider))) {
          error = 'Нет прав на изменение домов. Подбор остановлен.';
          break;
        }
        if (ref.read(isOfflineProvider)) {
          error = 'Нет связи с сервером. Подбор остановлен.';
          break;
        }
        final batch = items.sublist(
          _processed,
          (_processed + batchSize).clamp(0, items.length),
        );
        final results = await _service.detectBuildingFootprintsBatch(
          batch,
          refreshOsm: _refreshOsm,
        );
        if (!mounted) return;
        setState(() {
          _processed += batch.length;
          for (final result in results.values) {
            if (result.found) {
              _found++;
            } else {
              _missed++;
            }
          }
        });
      }
    } catch (e) {
      debugPrint('Ошибка подбора 3D-контуров домов: $e');
      error =
          'Не удалось продолжить подбор. Проверьте подключение и права на изменение домов.';
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      _outcome =
          error ??
          (_processed == _total ? 'Подбор завершён' : 'Подбор остановлен');
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isCompact = screenWidth < 460;
    final stackActions = isCompact && textScale > 1.15;

    final titleInk = isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final bodyInk = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);
    final secondaryInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final sectionBg =
        isDark ? const Color(0xFF23293A) : const Color(0xFFF4F6FA);
    final sectionBorder =
        isDark ? const Color(0xFF3B4660) : const Color(0xFFCBD5E1);
    final warnBg = isDark ? const Color(0xFF362812) : const Color(0xFFFEF3C7);
    final warnBorder =
        isDark ? const Color(0xFFB45309) : const Color(0xFFF59E0B);
    final warnInk = isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E);
    final countBg = isDark ? const Color(0xFF1A2942) : const Color(0xFFEAF3FF);
    final countBorder =
        isDark ? const Color(0xFF3B82F6) : const Color(0xFF93C5FD);
    final countInk = isDark ? const Color(0xFFBAE6FD) : const Color(0xFF004799);
    final accentInk =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF005FCC);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF005FCC);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final ready = !_running && _outcome == null;
    final skipped = _processed - _found - _missed;
    final showStartAction = ready && (_osm.isNotEmpty || _total > 0);

    Widget buildSwitchCard({
      required String title,
      required bool value,
      required ValueChanged<bool> onChanged,
    }) {
      final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: sectionBorder),
      );
      final titleStyle = baseLabel.copyWith(
        color: titleInk,
        fontSize: isCompact ? 13.5 : 14,
        fontWeight: FontWeight.w600,
        height: 1.3,
      );
      if (!isCompact) {
        return Material(
          color: sectionBg,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: SwitchListTile.adaptive(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 4,
            ),
            title: Text(title, softWrap: true, style: titleStyle),
            value: value,
            onChanged: onChanged,
          ),
        );
      }
      return Semantics(
        container: true,
        toggled: value,
        enabled: true,
        child: Material(
          color: sectionBg,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onChanged(!value),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(title, softWrap: true, style: titleStyle),
                  ),
                  const SizedBox(width: 8),
                  ExcludeSemantics(
                    child: Switch.adaptive(
                      value: value,
                      onChanged: onChanged,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final secondaryAction = _running
        ? TextButton(
            onPressed: _stopping ? null : () => setState(() => _stopping = true),
            style: TextButton.styleFrom(
              foregroundColor: accentInk,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: isCompact ? BorderSide(color: sectionBorder) : BorderSide.none,
              ),
              textStyle: baseLabel.copyWith(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text('Остановить'),
          )
        : TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
              foregroundColor: accentInk,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: isCompact ? BorderSide(color: sectionBorder) : BorderSide.none,
              ),
              textStyle: baseLabel.copyWith(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text(showStartAction ? 'Отмена' : 'Закрыть'),
          );

    final startButton = showStartAction
        ? FilledButton(
            onPressed: _total > 0 ? _start : null,
            style: FilledButton.styleFrom(
              backgroundColor: primaryBtnBg,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              textStyle: baseLabel.copyWith(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text('Подобрать ($_total)'),
          )
        : null;

    return PopScope(
      canPop: !_running,
      child: AlertDialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: isCompact ? 12 : 24,
          vertical: isCompact ? 12 : 24,
        ),
        titlePadding: EdgeInsets.fromLTRB(
          isCompact ? 16 : 24,
          isCompact ? 16 : 20,
          isCompact ? 16 : 24,
          8,
        ),
        contentPadding: EdgeInsets.fromLTRB(
          isCompact ? 16 : 24,
          4,
          isCompact ? 12 : 20,
          10,
        ),
        actionsPadding: EdgeInsets.fromLTRB(
          isCompact ? 16 : 24,
          0,
          isCompact ? 16 : 24,
          14,
        ),
        title: Text(
          '3D-контуры домов',
          softWrap: true,
          style: (theme.textTheme.titleLarge ?? baseLabel).copyWith(
            color: titleInk,
            fontSize: isCompact ? 18 : 20,
            fontWeight: FontWeight.w700,
            height: 1.24,
          ),
        ),
        content: SizedBox(
          width: 400,
          child: Scrollbar(
            controller: _scrollCtrl,
            thumbVisibility: isCompact,
            child: SingleChildScrollView(
              controller: _scrollCtrl,
              padding: EdgeInsets.only(
                top: 4,
                right: isCompact ? 8 : 6,
                bottom: 4,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (ready) ...[
                    Text(
                      'Подобрать и сохранить контуры из OpenStreetMap для домов организации с координатами.',
                      softWrap: true,
                      style: baseBody.copyWith(
                        color: bodyInk,
                        fontSize: 13.5,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: warnBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: warnBorder),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.warning_amber_rounded,
                              size: 17,
                              color: warnInk,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Фильтры карты не учитываются.',
                              softWrap: true,
                              style: baseLabel.copyWith(
                                color: warnInk,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                height: 1.32,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_hasOffBalance) ...[
                      buildSwitchCard(
                        title: 'Включить снятые с баланса',
                        value: _includeOffBalance,
                        onChanged: (value) => setState(() {
                          _includeOffBalance = value;
                          _selectHouses();
                          if (_osm.isEmpty) _refreshOsm = false;
                        }),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: countBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: countBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.layers_outlined,
                            size: 18,
                            color: countInk,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Без контура — ${_missing.length}',
                              softWrap: true,
                              style: baseLabel.copyWith(
                                color: countInk,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                height: 1.28,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_osm.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      buildSwitchCard(
                        title:
                            'Обновить также контуры из OpenStreetMap (${_osm.length})',
                        value: _refreshOsm,
                        onChanged: (value) =>
                            setState(() => _refreshOsm = value),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: sectionBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: sectionBorder),
                      ),
                      child: Text(
                        'Ручные контуры и контуры без отметки об источнике останутся как есть. Изменить их можно в карточке дома.',
                        softWrap: true,
                        style: baseBodySmall.copyWith(
                          color: secondaryInk,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ] else ...[
                    Text(
                      _outcome ??
                          (_stopping
                              ? 'Завершаем текущую группу домов…'
                              : 'Идёт подбор…'),
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(value: _processed / _total),
                    const SizedBox(height: 12),
                    Text('Обработано $_processed из $_total'),
                    Text('Найдено — $_found'),
                    Text('Нет контура в OpenStreetMap — $_missed'),
                    if (skipped > 0)
                      Text('Пропущено или не удалось проверить — $skipped'),
                    if (_processed < _total && !_running)
                      const Text('Уже сохранённые контуры останутся на карте.'),
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Divider(height: 1, color: sectionBorder),
                const SizedBox(height: 10),
                if (startButton == null)
                  if (isCompact)
                    secondaryAction
                  else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [secondaryAction],
                    )
                else if (stackActions) ...[
                  secondaryAction,
                  const SizedBox(height: 8),
                  startButton,
                ] else if (isCompact)
                  Row(
                    children: [
                      Expanded(flex: 2, child: secondaryAction),
                      const SizedBox(width: 8),
                      Expanded(flex: 3, child: startButton),
                    ],
                  )
                else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      secondaryAction,
                      const SizedBox(width: 10),
                      startButton,
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
