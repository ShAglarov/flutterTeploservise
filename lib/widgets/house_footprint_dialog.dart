import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../models/location_directory.dart';
import '../models/location_models.dart';
import '../providers/connectivity_provider.dart';
import '../services/boiler_house_service.dart';
import '../utils/heating_network_geometry.dart';

/// Состав фиксируется при открытии. Новые дома и смена организации не
/// расширяют список, который пользователь подтвердил перед запуском.
class HouseFootprintDialog extends ConsumerStatefulWidget {
  const HouseFootprintDialog({super.key, required this.houses});

  final List<SavedLocationResponse> houses;

  @override
  ConsumerState<HouseFootprintDialog> createState() =>
      _HouseFootprintDialogState();
}

class _HouseFootprintDialogState extends ConsumerState<HouseFootprintDialog> {
  final _missing = <FootprintRequest>[];
  final _osm = <FootprintRequest>[];
  late final BoilerHouseService _service;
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
        if (!identical(_service, ref.read(boilerHouseServiceProvider))) {
          error = 'Сеанс изменился. Подбор остановлен.';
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
    final ready = !_running && _outcome == null;
    final skipped = _processed - _found - _missed;
    return PopScope(
      canPop: !_running,
      child: AlertDialog(
        title: const Text('3D-контуры домов'),
        scrollable: true,
        content: SizedBox(
          width: 380,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (ready) ...[
                const Text(
                  'Подобрать и сохранить контуры из OpenStreetMap для домов организации с координатами. Фильтры карты не учитываются.',
                ),
                const SizedBox(height: 12),
                if (_hasOffBalance)
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Включить снятые с баланса'),
                    value: _includeOffBalance,
                    onChanged: (value) => setState(() {
                      _includeOffBalance = value;
                      _selectHouses();
                      if (_osm.isEmpty) _refreshOsm = false;
                    }),
                  ),
                Text('Без контура — ${_missing.length}'),
                if (_osm.isNotEmpty)
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Обновить также контуры из OpenStreetMap (${_osm.length})',
                    ),
                    value: _refreshOsm,
                    onChanged: (value) => setState(() => _refreshOsm = value),
                  ),
                const SizedBox(height: 12),
                const Text(
                  'Ручные контуры и контуры без отметки об источнике останутся как есть. Изменить их можно в карточке дома.',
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
        actions: [
          if (_running)
            TextButton(
              onPressed: _stopping
                  ? null
                  : () => setState(() => _stopping = true),
              child: const Text('Остановить'),
            )
          else
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                ready && (_osm.isNotEmpty || _total > 0) ? 'Отмена' : 'Закрыть',
              ),
            ),
          if (ready && (_osm.isNotEmpty || _total > 0))
            FilledButton(
              onPressed: _total > 0 ? _start : null,
              child: Text('Подобрать ($_total)'),
            ),
        ],
      ),
    );
  }
}
