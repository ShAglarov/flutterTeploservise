/// Динамическая форма создания и редактирования прибора учёта (ИПУ / ОДПУ).
///
/// Адаптирует поля по правилам ГИС ЖКХ (§5.3):
/// - вид ПУ (`individual`, `collective`, `common_flat`, `room`) меняет привязку
///   к дому/ЛС/комнатам, дату опломбирования, телеметрию и датчики ОДПУ;
/// - электроэнергия открывает тарифность (1–3) и коэффициент трансформации;
/// - `auto_calc_volume` скрывает базовые показания;
/// - ЕИ фильтруются строго по таблице КР2ЕИ для каждого ресурса;
/// - поддерживает доп. ресурсы, ЛС, комнаты, связи ПУ, GIS-lock и мини-валидацию.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/meter_models.dart';
import '../../providers/meter_providers.dart';
import '../../services/meter_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/meter_number.dart';
import '../../utils/realtime_screen_mixin.dart';
import '../../services/realtime_event_bus.dart';
import '../field_label_fit.dart';
import '../house_selection_dialog.dart';
import '../live_conflict_guard.dart';
import 'meter_help_sheet.dart';
import '../../utils/directory_search.dart';

/// Допустимые ЕИ ОКЕИ по коммунальным ресурсам (точное зеркало скрытого листа КР2ЕИ).
const Map<String, List<({String code, String label})>> kMeterUnitsByResource = {
  'cold_water': [
    (code: '113', label: 'Кубический метр (м³)'),
    (code: '112', label: 'Литр (л)'),
  ],
  'hot_water': [
    (code: '113', label: 'Кубический метр (м³)'),
    (code: '112', label: 'Литр (л)'),
  ],
  'electricity': [
    (code: '245', label: 'Киловатт-час (кВт·ч)'),
  ],
  'gas': [
    (code: '113', label: 'Кубический метр (м³)'),
  ],
  'heat': [
    (code: '233', label: 'Гигакалория (Гкал)'),
    (code: 'A056', label: 'Гигаджоуль (ГДж)'),
    (code: '271', label: 'Джоуль (Дж)'),
    (code: '245', label: 'Киловатт-час (кВт·ч)'),
    (code: '246', label: 'Мегаватт-час (МВт·ч)'),
    (code: 'A058', label: 'Мегаджоуль (МДж)'),
  ],
  'wastewater': [
    (code: '113', label: 'Кубический метр (м³)'),
    (code: '112', label: 'Литр (л)'),
  ],
};

Future<MeterModel?> showMeterFormSheet(
  BuildContext context, {
  MeterModel? existing,
  int? defaultLocationId,
  int? defaultAccountId,
  String? defaultMeterKind,
}) {
  return showModalBottomSheet<MeterModel>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppTheme.sheetCornerRadius),
      ),
    ),
    builder: (sheetCtx) {
      final m = MediaQuery.of(sheetCtx);
      final usableH = m.size.height - m.viewInsets.bottom;
      return FractionallySizedBox(
        heightFactor: usableH < 320 || m.size.height < 420 ? 1.0 : 0.92,
        child: MeterFormSheet(
          existing: existing,
          defaultLocationId: defaultLocationId,
          defaultAccountId: defaultAccountId,
          defaultMeterKind: defaultMeterKind,
        ),
      );
    },
  );
}

class MeterFormSheet extends ConsumerStatefulWidget {
  final MeterModel? existing;
  final int? defaultLocationId;
  final int? defaultAccountId;
  final String? defaultMeterKind;

  const MeterFormSheet({
    super.key,
    this.existing,
    this.defaultLocationId,
    this.defaultAccountId,
    this.defaultMeterKind,
  });

  @override
  ConsumerState<MeterFormSheet> createState() => _MeterFormSheetState();
}

class _ResourceDraft {
  String resource;
  String unitCode;
  final TextEditingController baseT1;
  final TextEditingController baseT2;
  final TextEditingController baseT3;
  DateTime? baseDate;

  _ResourceDraft({
    required this.resource,
    String? unitCode,
    String? baseT1,
    String? baseT2,
    String? baseT3,
    this.baseDate,
  })  : unitCode = unitCode ?? _defaultUnitFor(resource),
        baseT1 = TextEditingController(text: baseT1 ?? ''),
        baseT2 = TextEditingController(text: baseT2 ?? ''),
        baseT3 = TextEditingController(text: baseT3 ?? '');

  static String _defaultUnitFor(String resource) {
    final list = kMeterUnitsByResource[resource];
    if (list != null && list.isNotEmpty) return list.first.code;
    return '113';
  }

  void dispose() {
    baseT1.dispose();
    baseT2.dispose();
    baseT3.dispose();
  }
}

class _RoomDraft {
  final TextEditingController number;
  final TextEditingController gisUniqueNumber;

  _RoomDraft({String? number, String? gisUniqueNumber})
      : number = TextEditingController(text: number ?? ''),
        gisUniqueNumber = TextEditingController(text: gisUniqueNumber ?? '');

  void dispose() {
    number.dispose();
    gisUniqueNumber.dispose();
  }
}

class _LinkDraft {
  final TextEditingController gisMeterNumber;

  _LinkDraft({String? gisMeterNumber})
      : gisMeterNumber = TextEditingController(text: gisMeterNumber ?? '');

  void dispose() => gisMeterNumber.dispose();
}

class _MeterFormSheetState extends ConsumerState<MeterFormSheet>
    with RealtimeScreenMixin<MeterFormSheet> {
  int _meterRequest = 0;
  int _locationsRequest = 0;
  int _accountsRequest = 0;
  MeterModel? _existing;
  LiveConflictController? _conflict;
  bool _checking = false;
  bool _failedRefresh = false;
  late String _meterKind;
  int? _locationId;
  final List<int> _accountIds = [];
  final Map<int, String> _accountLabels = {};
  List<Map<String, dynamic>> _locations = const [];
  List<Map<String, dynamic>> _locationAccounts = const [];
  bool _loadingRefs = false;
  bool _locationsFailed = false;
  bool _loadingAccounts = false;
  bool _accountsFailed = false;

  bool get _hasLocation =>
      _locationId != null && _locations.any((row) => row['id'] == _locationId);

  bool get _canPickAccount =>
      !_loadingRefs && !_locationsFailed && _hasLocation &&
      !_loadingAccounts && !_accountsFailed && _locationAccounts.isNotEmpty;

  late final TextEditingController _serialCtrl;
  late final TextEditingController _brandCtrl;
  late final TextEditingController _modelCtrl;
  late final TextEditingController _gisNumCtrl;
  late final TextEditingController _coeffCtrl;
  late final TextEditingController _digitsCtrl;
  late final TextEditingController _intervalCtrl;
  late final TextEditingController _remoteInfoCtrl;
  late final TextEditingController _tempInfoCtrl;
  late final TextEditingController _pressureInfoCtrl;
  late final TextEditingController _notesCtrl;

  int _tariffCount = 1;
  bool _autoCalcVolume = false;
  bool _remoteReading = false;
  bool _multiMeterVolume = false;
  String? _installPlace;
  bool _hasTempSensor = false;
  bool _hasPressureSensor = false;
  bool _confirmGisKeyChange = false;

  DateTime? _installDate;
  DateTime? _commissioningDate;
  DateTime? _lastVerificationDate;
  DateTime? _factorySealDate;

  final List<_ResourceDraft> _resources = [];
  final List<_RoomDraft> _rooms = [];
  final List<_LinkDraft> _links = [];

  bool _submitting = false;
  String? _error;

  bool get _isEdit => _existing != null;
  bool get _isOdpu => _meterKind == 'collective';
  bool get _isRoom => _meterKind == 'room';
  bool get _hasElectricity =>
      _resources.any((r) => r.resource == 'electricity');

  bool get _gisKeyModified {
    final ex = _existing;
    if (ex == null || !ex.gisReadingsLocked) return false;
    final oldResources = ex.resources.map((r) => r.resource).toSet();
    final newResources = _resources.map((r) => r.resource).toSet();
    final resourcesChanged = oldResources.length != newResources.length ||
        !oldResources.containsAll(newResources);
    return ex.serialNumber != _serialCtrl.text.trim() ||
        ex.meterKind != _meterKind ||
        resourcesChanged;
  }

  @override
  void initState() {
    super.initState();
    _existing = widget.existing;
    final ex = _existing;
    _meterKind = ex?.meterKind ?? widget.defaultMeterKind ?? 'individual';
    _locationId = ex?.locationId ?? widget.defaultLocationId;
    _tariffCount = ex?.tariffCount ?? 1;
    _autoCalcVolume = ex?.autoCalcVolume ?? false;
    _remoteReading = ex?.remoteReading ?? false;
    _multiMeterVolume = ex?.multiMeterVolume ?? false;
    _installPlace = switch (ex?.installPlace) {
      'inlet' || 'outlet' => ex!.installPlace,
      'supply' => 'inlet',
      'return' => 'outlet',
      _ => null,
    };
    _hasTempSensor = ex?.hasTempSensor ?? false;
    _hasPressureSensor = ex?.hasPressureSensor ?? false;

    _serialCtrl = TextEditingController(text: ex?.serialNumber ?? '');
    _brandCtrl = TextEditingController(text: ex?.brand ?? '');
    _modelCtrl = TextEditingController(text: ex?.model ?? '');
    _gisNumCtrl = TextEditingController(text: ex?.gisMeterNumber ?? '');
    _coeffCtrl = TextEditingController(text: ex?.transformationCoeff ?? '');
    _digitsCtrl = TextEditingController(
      text: ex?.digitCapacity?.toString() ?? '',
    );
    _intervalCtrl = TextEditingController(
      text: ex?.verificationIntervalYears?.toString() ?? '6',
    );
    _remoteInfoCtrl = TextEditingController(text: ex?.remoteSystemInfo ?? '');
    _tempInfoCtrl = TextEditingController(text: ex?.tempSensorInfo ?? '');
    _pressureInfoCtrl =
        TextEditingController(text: ex?.pressureSensorInfo ?? '');
    _notesCtrl = TextEditingController(text: ex?.notes ?? '');

    _installDate = _parseIso(ex?.installDate);
    _commissioningDate = _parseIso(ex?.commissioningDate) ?? DateTime.now();
    _lastVerificationDate = _parseIso(ex?.lastVerificationDate);
    _factorySealDate = _parseIso(ex?.factorySealDate);

    if (ex != null && ex.resources.isNotEmpty) {
      for (final r in ex.resources) {
        _resources.add(_ResourceDraft(
          resource: r.resource,
          unitCode: r.effectiveUnitCode ?? r.unitCode,
          baseT1: r.baseValueT1,
          baseT2: r.baseValueT2,
          baseT3: r.baseValueT3,
          baseDate: _parseIso(r.baseReadingDate),
        ));
      }
    } else {
      _resources.add(_ResourceDraft(resource: 'cold_water'));
    }

    if (ex != null) {
      for (final a in ex.accounts) {
        _accountIds.add(a.accountId);
        _accountLabels[a.accountId] = _formatAccountLabel(
          number: a.accountNumber,
          fio: a.fio,
          apt: a.apartment,
          id: a.accountId,
        );
      }
      for (final rm in ex.rooms) {
        _rooms.add(_RoomDraft(
          number: rm.roomNumber,
          gisUniqueNumber: rm.gisRoomUniqueNumber,
        ));
      }
      for (final lk in ex.links) {
        _links.add(_LinkDraft(gisMeterNumber: lk.linkedGisMeterNumber));
      }
    } else if (widget.defaultAccountId != null) {
      _accountIds.add(widget.defaultAccountId!);
      _accountLabels[widget.defaultAccountId!] =
          'Л/С #${widget.defaultAccountId}';
    }

    for (final c in [
      _serialCtrl,
      _brandCtrl,
      _modelCtrl,
      _remoteInfoCtrl,
      _tempInfoCtrl,
      _pressureInfoCtrl,
    ]) {
      c.addListener(_refreshState);
    }

    if (ex != null) {
      _conflict = LiveConflictController(
        entityType: 'meter',
        entityId: ex.id,
        initialVersion: ex.updatedAt,
        detectChanges: true,
        readCurrentValues: _readDraft,
        onCleanPatch: _patchDraft,
      )..addListener(_refreshState);
      _conflict!.resetDirty();
      subscribeRealtime(
        const {'meter'},
        where: (e) => affectsMeter(e, ex.id),
        readsFromServer: true,
        onEvents: (events) {
          final removed = events.where((e) => e.entityType == 'meter' &&
              e.action == RealtimeAction.delete && e.affectsId(ex.id)).firstOrNull;
          if (removed != null) {
            ++_meterRequest;
            _checking = false;
            _conflict!.handleRemoteEvent(removed);
          } else {
            _refreshMeter();
          }
        },
      );
    }
    subscribeRealtime(
      const {'account', 'saved_location', 'gis_room'},
      readsFromServer: true,
      onEvents: (events) {
        if (events.any((e) => e.matchesEntity('saved_location'))) {
          _loadReferences();
        } else if (_locationId != null) {
          _loadAccountsForLocation(_locationId!);
        }
      },
    );
    _loadReferences();
  }

  Map<String, TextEditingController> get _editors => {
    'serial_number': _serialCtrl,
    'brand': _brandCtrl,
    'model': _modelCtrl,
    'gis_meter_number': _gisNumCtrl,
    'transformation_coeff': _coeffCtrl,
    'digit_capacity': _digitsCtrl,
    'verification_interval_years': _intervalCtrl,
    'remote_system_info': _remoteInfoCtrl,
    'temp_sensor_info': _tempInfoCtrl,
    'pressure_sensor_info': _pressureInfoCtrl,
    'notes': _notesCtrl,
  };

  String? _iso(DateTime? date) => date == null ? null : MeterUiHelper.toIsoDate(date);

  Map<String, dynamic> _readDraft() => {
    for (final entry in _editors.entries) entry.key: entry.value.text.trim(),
    'meter_kind': _meterKind,
    'location_id': _locationId,
    'tariff_count': _tariffCount,
    'auto_calc_volume': _autoCalcVolume,
    'remote_reading': _remoteReading,
    'multi_meter_volume': _multiMeterVolume,
    'install_place': _installPlace,
    'has_temp_sensor': _hasTempSensor,
    'has_pressure_sensor': _hasPressureSensor,
    'install_date': _iso(_installDate),
    'commissioning_date': _iso(_commissioningDate),
    'last_verification_date': _iso(_lastVerificationDate),
    'factory_seal_date': _iso(_factorySealDate),
    'resources': [for (final r in _resources) [
      r.resource, r.unitCode, r.baseT1.text.trim(), r.baseT2.text.trim(),
      r.baseT3.text.trim(), _iso(r.baseDate),
    ]],
    'accounts': List<int>.of(_accountIds),
    'rooms': [for (final r in _rooms) [r.number.text.trim(), r.gisUniqueNumber.text.trim()]],
    'links': [for (final l in _links) l.gisMeterNumber.text.trim()],
  };

  Map<String, dynamic> _readMeter(MeterModel m) => {
    'serial_number': m.serialNumber,
    'brand': m.brand,
    'model': m.model,
    'gis_meter_number': m.gisMeterNumber,
    'transformation_coeff': m.transformationCoeff,
    'digit_capacity': m.digitCapacity,
    'remote_system_info': m.remoteSystemInfo,
    'temp_sensor_info': m.tempSensorInfo,
    'pressure_sensor_info': m.pressureSensorInfo,
    'notes': m.notes,
    'meter_kind': m.meterKind,
    'location_id': m.locationId,
    'tariff_count': m.tariffCount,
    'auto_calc_volume': m.autoCalcVolume,
    'remote_reading': m.remoteReading,
    'multi_meter_volume': m.multiMeterVolume,
    'has_temp_sensor': m.hasTempSensor,
    'has_pressure_sensor': m.hasPressureSensor,
    'install_date': m.installDate,
    'commissioning_date': m.commissioningDate,
    'last_verification_date': m.lastVerificationDate,
    'factory_seal_date': m.factorySealDate,
    'verification_interval_years': m.verificationIntervalYears ?? 6,
    'install_place': switch (m.installPlace) {
      'supply' => 'inlet', 'return' => 'outlet', _ => m.installPlace,
    },
    'resources': [for (final r in m.resources) [
      r.resource, r.effectiveUnitCode ?? r.unitCode ?? _ResourceDraft._defaultUnitFor(r.resource),
      r.baseValueT1, r.baseValueT2, r.baseValueT3, r.baseReadingDate,
    ]],
    'accounts': [for (final a in m.accounts) a.accountId],
    'rooms': [for (final r in m.rooms) [r.roomNumber, r.gisRoomUniqueNumber]],
    'links': [for (final l in m.links) l.linkedGisMeterNumber],
  };

  void _patchDraft(Map<String, dynamic> patch) {
    for (final entry in _editors.entries) {
      if (patch.containsKey(entry.key)) entry.value.text = patch[entry.key]?.toString() ?? '';
    }
    if (patch.containsKey('meter_kind')) _meterKind = patch['meter_kind'];
    if (patch.containsKey('location_id')) _locationId = patch['location_id'];
    if (patch.containsKey('tariff_count')) _tariffCount = patch['tariff_count'];
    if (patch.containsKey('auto_calc_volume')) _autoCalcVolume = patch['auto_calc_volume'];
    if (patch.containsKey('remote_reading')) _remoteReading = patch['remote_reading'];
    if (patch.containsKey('multi_meter_volume')) _multiMeterVolume = patch['multi_meter_volume'];
    if (patch.containsKey('install_place')) _installPlace = patch['install_place'];
    if (patch.containsKey('has_temp_sensor')) _hasTempSensor = patch['has_temp_sensor'];
    if (patch.containsKey('has_pressure_sensor')) _hasPressureSensor = patch['has_pressure_sensor'];
    if (patch.containsKey('install_date')) _installDate = _parseIso(patch['install_date']);
    if (patch.containsKey('commissioning_date')) _commissioningDate = _parseIso(patch['commissioning_date']);
    if (patch.containsKey('last_verification_date')) _lastVerificationDate = _parseIso(patch['last_verification_date']);
    if (patch.containsKey('factory_seal_date')) _factorySealDate = _parseIso(patch['factory_seal_date']);
    if (patch.containsKey('accounts')) {
      _accountIds..clear()..addAll((patch['accounts'] as List).cast<int>());
    }
    if (patch.containsKey('resources')) {
      for (final draft in _resources) { draft.dispose(); }
      _resources.clear();
      for (final row in patch['resources'] as List) {
        _resources.add(_ResourceDraft(resource: row[0], unitCode: row[1], baseT1: row[2],
          baseT2: row[3], baseT3: row[4], baseDate: _parseIso(row[5])));
      }
    }
    if (patch.containsKey('rooms')) {
      for (final room in _rooms) { room.dispose(); }
      _rooms.clear();
      for (final row in patch['rooms'] as List) {
        _rooms.add(_RoomDraft(number: row[0], gisUniqueNumber: row[1]));
      }
    }
    if (patch.containsKey('links')) {
      for (final link in _links) { link.dispose(); }
      _links.clear();
      for (final number in patch['links'] as List) {
        _links.add(_LinkDraft(gisMeterNumber: number));
      }
    }
    if ((patch.containsKey('location_id') || patch.containsKey('accounts')) && _locationId != null) {
      _loadAccountsForLocation(_locationId!);
    }
  }

  Future<void> _refreshMeter() async {
    final request = ++_meterRequest;
    final id = _existing!.id;
    setState(() => _checking = true);
    try {
      final fresh = await ref.read(meterServiceProvider).getMeter(id);
      if (!mounted || request != _meterRequest) return;
      _existing = fresh;
      _failedRefresh = false;
      _conflict!.applySnapshot(_readMeter(fresh), version: fresh.updatedAt);
    } catch (error) {
      if (!mounted || request != _meterRequest) return;
      final parsed = extractMeterError(error);
      if (parsed.statusCode == 404) {
        _conflict!.handleRemoteEvent(RealtimeDomainEvent.fromActionMap({
          'entity_type': 'meter', 'entity_id': id, 'action_type': 'delete',
        }));
      } else {
        _failedRefresh = true;
        _error = parsed.message;
      }
    } finally {
      if (mounted && request == _meterRequest) setState(() => _checking = false);
    }
  }

  DateTime? _parseIso(String? iso) =>
      iso != null && iso.isNotEmpty ? DateTime.tryParse(iso) : null;

  void _refreshState() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _conflict?.dispose();
    _serialCtrl.dispose();
    _brandCtrl.dispose();
    _modelCtrl.dispose();
    _gisNumCtrl.dispose();
    _coeffCtrl.dispose();
    _digitsCtrl.dispose();
    _intervalCtrl.dispose();
    _remoteInfoCtrl.dispose();
    _tempInfoCtrl.dispose();
    _pressureInfoCtrl.dispose();
    _notesCtrl.dispose();
    for (final r in _resources) {
      r.dispose();
    }
    for (final rm in _rooms) {
      rm.dispose();
    }
    for (final lk in _links) {
      lk.dispose();
    }
    super.dispose();
  }

  String _formatAccountLabel({
    String? number,
    String? fio,
    String? apt,
    required int id,
  }) {
    final parts = <String>[
      if (apt != null && apt.isNotEmpty) 'кв. $apt',
      if (number != null && number.isNotEmpty) 'Л/С $number' else 'Л/С #$id',
      if (fio != null && fio.isNotEmpty) fio,
    ];
    return parts.join(' · ');
  }

  void _selectLocation(int? id, {String? name}) {
    if (id == _locationId) return;
    setState(() {
      _locationId = id;
      if (name != null) {
        _locations = [..._locations.take(MeterService.locationMenuLimit)];
        if (!_locations.any((row) => row['id'] == id)) _locations.add({'id': id, 'name': name});
      }
      _accountIds.clear();
      _accountLabels.clear();
      ++_accountsRequest;
      _loadingAccounts = false;
      _accountsFailed = false;
      _locationAccounts = const [];
    });
    if (id != null) _loadAccountsForLocation(id);
  }

  Future<void> _loadReferences() async {
    final request = ++_locationsRequest;
    setState(() {
      _loadingRefs = true;
      _locationsFailed = false;
    });
    try {
      final locs = await ref.read(meterServiceProvider).pickerLocations([?_locationId]);
      if (!mounted || request != _locationsRequest) return;
      setState(() {
        _locations = locs;
        if (_locationId == null && locs.length == 1) {
          _locationId = (locs.first['id'] as num?)?.toInt();
        }
      });
      // Loading accounts must not block selecting a different house.
      if (_hasLocation) _loadAccountsForLocation(_locationId!);
    } catch (_) {
      if (mounted && request == _locationsRequest) {
        setState(() => _locationsFailed = true);
      }
    } finally {
      if (mounted && request == _locationsRequest) setState(() => _loadingRefs = false);
    }
  }

  Future<void> _loadAccountsForLocation(int locationId) async {
    final request = ++_accountsRequest;
    bool current() => mounted && request == _accountsRequest && locationId == _locationId;
    setState(() {
      _loadingAccounts = true;
      _accountsFailed = false;
    });
    try {
      final list = await ref.read(meterServiceProvider).listLocationAccounts(locationId);
      if (!current()) return;
      setState(() {
        _locationAccounts = list;
        for (final a in list) {
          final id = (a['id'] as num?)?.toInt();
          if (id != null && _accountIds.contains(id)) {
            _accountLabels[id] = _formatAccountLabel(
              number: a['account_number']?.toString(),
              fio: a['fio']?.toString(),
              apt: a['gis_premises_number']?.toString(),
              id: id,
            );
          }
        }
      });
    } catch (_) {
      if (current()) setState(() => _accountsFailed = true);
    } finally {
      if (current()) setState(() => _loadingAccounts = false);
    }
  }

  /// Встроенная клиентская мини-валидация готовности к выгрузке в ГИС ЖКХ.
  List<String> _gisReadinessWarnings() {
    final issues = <String>[];
    if (_locationId == null) issues.add('Не выбран дом (МКД/ЖД)');
    if (!_isOdpu && _accountIds.isEmpty) {
      issues.add('Не привязан лицевой счёт');
    }
    if (_isRoom && _rooms.isEmpty) {
      issues.add('Для комнатного ПУ укажите хотя бы одну комнату');
    }
    if (_serialCtrl.text.trim().isEmpty) issues.add('Пустой заводской номер');
    if (_brandCtrl.text.trim().isEmpty) issues.add('Пустая марка ПУ');
    if (_modelCtrl.text.trim().isEmpty) issues.add('Пустая модель ПУ');
    if (_commissioningDate == null) {
      issues.add('Не указана дата ввода в эксплуатацию');
    }
    if (_isOdpu && _factorySealDate == null) {
      issues.add('Для ОДПУ в ГИС требуется дата опломбирования изготовителем');
    }
    if (_remoteReading && _isOdpu && _remoteInfoCtrl.text.trim().isEmpty) {
      issues.add('Укажите сведения о системе удалённого сбора (телеметрии)');
    }
    if (_multiMeterVolume && (_installPlace == null || _installPlace!.isEmpty)) {
      issues.add('Выберите место установки при признаке «несколько ПУ»');
    }
    if (_isOdpu && _hasTempSensor && _tempInfoCtrl.text.trim().isEmpty) {
      issues.add('Укажите сведения о датчике температуры');
    }
    if (_isOdpu && _hasPressureSensor && _pressureInfoCtrl.text.trim().isEmpty) {
      issues.add('Укажите сведения о датчике давления');
    }
    if (!_autoCalcVolume) {
      for (final r in _resources) {
        if (r.baseT1.text.trim().isEmpty) {
          issues.add(
            'Нет базового показания для «${MeterUiHelper.resourceShortLabel(r.resource)}»',
          );
        }
      }
    }
    return issues;
  }

  Future<DateTime?> _pickDate(DateTime? initial) {
    return showDatePicker(
      context: context,
      initialDate: initial ?? DateTime.now(),
      firstDate: DateTime(1990),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
    );
  }

  Future<void> _pickAccountDialog() async {
    if (!_canPickAccount) return;
    final locationId = _locationId;

    var filtered = List<Map<String, dynamic>>.from(_locationAccounts);

    await showDialog<void>(
      context: context,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (dlgCtx, ss) => AlertDialog(
          title: const Text('Привязать лицевой счёт'),
          content: SizedBox(
            width: 400,
            height: 360,
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Поиск по кв., Л/С, ФИО…',
                    prefixIcon: Icon(Icons.search_rounded),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (q) {
                    final search = AddressSearchQuery(q, identifierMinLength: 1);
                    ss(() => filtered = search.accounts(_locationAccounts));
                  },
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(
                          child: Text(
                            'Ничего не найдено. Измените запрос.',
                            textAlign: TextAlign.center,
                          ),
                        )
                      : ListView.builder(
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final a = filtered[i];
                            final id = (a['id'] as num?)?.toInt();
                            if (id == null) return const SizedBox.shrink();
                            final selected = _accountIds.contains(id);
                            final label = _formatAccountLabel(
                              number: a['account_number']?.toString(),
                              fio: a['fio']?.toString(),
                              apt: a['gis_premises_number']?.toString(),
                              id: id,
                            );
                            return CheckboxListTile(
                              dense: true,
                              value: selected,
                              title: Text(label, style: const TextStyle(fontSize: 13)),
                              onChanged: (v) {
                                if (!mounted || locationId != _locationId ||
                                    !_canPickAccount ||
                                    !_locationAccounts.any((row) => row['id'] == id)) {
                                  Navigator.pop(dlgCtx);
                                  return;
                                }
                                ss(() {
                                  if (v == true) {
                                    if (!_accountIds.contains(id)) {
                                      _accountIds.add(id);
                                    }
                                    _accountLabels[id] = label;
                                  } else {
                                    _accountIds.remove(id);
                                  }
                                });
                                setState(() {});
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dlgCtx),
              child: const Text('Готово'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (_checking || _failedRefresh || _conflict?.hasWarning == true) return;
    final serial = _serialCtrl.text.trim();
    final brand = _brandCtrl.text.trim();
    final model = _modelCtrl.text.trim();
    if (serial.isEmpty || brand.isEmpty || model.isEmpty) {
      setState(() => _error = 'Заполните заводской номер, марку и модель ПУ');
      return;
    }
    if (_resources.isEmpty) {
      setState(() => _error = 'Добавьте хотя бы один коммунальный ресурс');
      return;
    }
    final seenResources = <String>{};
    for (final r in _resources) {
      if (!seenResources.add(r.resource)) {
        setState(
          () => _error =
              'Ресурс «${MeterUiHelper.resourceLabel(r.resource)}» указан дважды',
        );
        return;
      }
    }

    MeterNumber? coeff;
    if (_hasElectricity && _coeffCtrl.text.trim().isNotEmpty) {
      coeff = MeterNumber.tryParse(_coeffCtrl.text, maxFrac: 2);
      if (coeff == null || !coeff.isPositive) {
        setState(() => _error = 'Коэффициент трансформации должен быть > 0 (до 2 знаков)');
        return;
      }
    }

    int? digits;
    if (_digitsCtrl.text.trim().isNotEmpty) {
      digits = int.tryParse(_digitsCtrl.text.trim());
      if (digits == null || digits < 1 || digits > 15) {
        setState(() => _error = 'Разрядность должна быть от 1 до 15');
        return;
      }
    }

    int? interval;
    if (_intervalCtrl.text.trim().isNotEmpty) {
      interval = int.tryParse(_intervalCtrl.text.trim());
      if (interval == null || interval < 1 || interval > 20) {
        setState(() => _error = 'Межповерочный интервал должен быть от 1 до 20 лет');
        return;
      }
    }

    if (_gisKeyModified && !_confirmGisKeyChange) {
      setState(
        () => _error =
            'Подтвердите изменение ключевых реквизитов ПУ с переданными показаниями в ГИС',
      );
      return;
    }

    final resourcesPayload = <Map<String, dynamic>>[];
    for (int i = 0; i < _resources.length; i++) {
      final r = _resources[i];
      String? b1;
      String? b2;
      String? b3;
      if (!_autoCalcVolume) {
        if (r.baseT1.text.trim().isNotEmpty) {
          final p = MeterNumber.tryParse(r.baseT1.text);
          if (p == null) {
            setState(() => _error = 'Неверное базовое Т1 у «${MeterUiHelper.resourceShortLabel(r.resource)}»');
            return;
          }
          b1 = p.toApiString();
        }
        if (r.resource == 'electricity' && _tariffCount >= 2 && r.baseT2.text.trim().isNotEmpty) {
          final p = MeterNumber.tryParse(r.baseT2.text);
          if (p == null) {
            setState(() => _error = 'Неверное базовое Т2');
            return;
          }
          b2 = p.toApiString();
        }
        if (r.resource == 'electricity' && _tariffCount >= 3 && r.baseT3.text.trim().isNotEmpty) {
          final p = MeterNumber.tryParse(r.baseT3.text);
          if (p == null) {
            setState(() => _error = 'Неверное базовое Т3');
            return;
          }
          b3 = p.toApiString();
        }
      }
      resourcesPayload.add({
        'resource': r.resource,
        'unit_code': r.unitCode,
        'is_primary': i == 0,
        'sort_order': i,
        'base_value_t1': ?b1,
        'base_value_t2': ?b2,
        'base_value_t3': ?b3,
        if (!_autoCalcVolume && (r.baseDate != null || b1 != null))
          'base_reading_date': MeterUiHelper.toIsoDate(
            r.baseDate ?? _commissioningDate ?? DateTime.now(),
          ),
      });
    }

    final accountsPayload = _isOdpu
        ? const <Map<String, dynamic>>[]
        : [
            for (int i = 0; i < _accountIds.length; i++)
              {'account_id': _accountIds[i], 'is_primary': i == 0},
          ];

    final roomsPayload = _isRoom
        ? [
            for (int i = 0; i < _rooms.length; i++)
              if (_rooms[i].number.text.trim().isNotEmpty ||
                  _rooms[i].gisUniqueNumber.text.trim().isNotEmpty)
                {
                  if (_rooms[i].number.text.trim().isNotEmpty)
                    'room_number': _rooms[i].number.text.trim(),
                  if (_rooms[i].gisUniqueNumber.text.trim().isNotEmpty)
                    'gis_room_unique_number':
                        _rooms[i].gisUniqueNumber.text.trim(),
                  'is_primary': i == 0,
                },
          ]
        : const <Map<String, dynamic>>[];

    final linksPayload = _multiMeterVolume
        ? [
            for (int i = 0; i < _links.length; i++)
              if (_links[i].gisMeterNumber.text.trim().isNotEmpty)
                {
                  'linked_gis_meter_number':
                      _links[i].gisMeterNumber.text.trim(),
                  'is_primary': i == 0,
                },
          ]
        : const <Map<String, dynamic>>[];

    final payload = <String, dynamic>{
      'meter_kind': _meterKind,
      if (_isEdit || _locationId != null) 'location_id': _locationId,
      'serial_number': serial,
      'brand': brand,
      'model': model,
      if (_gisNumCtrl.text.trim().isNotEmpty)
        'gis_meter_number': _gisNumCtrl.text.trim(),
      'tariff_count': _hasElectricity ? _tariffCount : 1,
      if (_hasElectricity && coeff != null)
        'transformation_coeff': coeff.toApiString(),
      'digit_capacity': ?digits,
      'remote_reading': _remoteReading,
      if (_remoteReading && _remoteInfoCtrl.text.trim().isNotEmpty)
        'remote_system_info': _remoteInfoCtrl.text.trim(),
      'multi_meter_volume': _multiMeterVolume,
      if (_multiMeterVolume && _installPlace != null)
        'install_place': _installPlace,
      'has_temp_sensor': _isOdpu ? _hasTempSensor : false,
      if (_isOdpu && _hasTempSensor && _tempInfoCtrl.text.trim().isNotEmpty)
        'temp_sensor_info': _tempInfoCtrl.text.trim(),
      'has_pressure_sensor': _isOdpu ? _hasPressureSensor : false,
      if (_isOdpu &&
          _hasPressureSensor &&
          _pressureInfoCtrl.text.trim().isNotEmpty)
        'pressure_sensor_info': _pressureInfoCtrl.text.trim(),
      'auto_calc_volume': _autoCalcVolume,
      if (_installDate != null)
        'install_date': MeterUiHelper.toIsoDate(_installDate!),
      if (_commissioningDate != null)
        'commissioning_date': MeterUiHelper.toIsoDate(_commissioningDate!),
      if (_lastVerificationDate != null)
        'last_verification_date':
            MeterUiHelper.toIsoDate(_lastVerificationDate!),
      if (_isOdpu && _factorySealDate != null)
        'factory_seal_date': MeterUiHelper.toIsoDate(_factorySealDate!),
      'verification_interval_years': ?interval,
      if (_notesCtrl.text.trim().isNotEmpty) 'notes': _notesCtrl.text.trim(),
      'resources': resourcesPayload,
      'accounts': accountsPayload,
      'rooms': roomsPayload,
      'links': linksPayload,
      if (_isEdit && _confirmGisKeyChange) 'confirm_gis_key_change': true,
    };

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final service = ref.read(meterServiceProvider);
      final saved = _isEdit
          ? await service.updateMeter(
              _existing!.id,
              payload,
              ifUnmodifiedSince: _conflict?.baseVersion,
            )
          : await service.createMeter(payload);
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = extractMeterError(e).message;
        });
        if (_isEdit && extractMeterError(e).statusCode == 409) _refreshMeter();
      }
    }
  }


  Widget _buildHint(
    BuildContext context,
    String text, {
    TextAlign textAlign = TextAlign.start,
    EdgeInsetsGeometry padding = const EdgeInsets.only(top: 5, left: 2, right: 2),
  }) {
    return Padding(
      padding: padding,
      child: Text(
        text,
        textAlign: textAlign,
        softWrap: true,
        style: TextStyle(
          fontSize: 12,
          height: 1.38,
          color: AppTheme.secondaryText(context),
        ),
      ),
    );
  }

  Widget _buildSectionHeader({
    required Widget title,
    required Widget action,
  }) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        spacing: 10,
        runSpacing: 4,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [title, action],
      ),
    );
  }

  Widget _buildAdaptiveTextField({
    required BuildContext context,
    required double fieldWidth,
    required double horizontalInset,
    required TextStyle labelStyle,
    required TextStyle helperStyle,
    Key? fieldKey,
    required TextEditingController controller,
    required String label,
    String? hintText,
    String? helperText,
    TextInputType? keyboardType,
    int? minLines,
    int? maxLines = 1,
    bool? compactHeight,
    ValueChanged<String>? onChanged,
  }) {
    final cs = Theme.of(context).colorScheme;
    final media = MediaQuery.of(context);
    final isShortHeight = media.size.height < 420;
    final isCompact =
        compactHeight ?? ((media.size.height - media.viewInsets.bottom) < 250);
    final textScale = media.textScaler.scale(1.0).clamp(1.0, 1.5);
    final contentPadding = isShortHeight
        ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
        : null;
    final useExternal = !fieldLabelFits(
      context,
      label,
      fieldWidth,
      labelStyle: labelStyle,
      horizontalInset: contentPadding == null
          ? horizontalInset
          : fieldLabelInset(context, contentPadding: contentPadding),
    );
    final field = TextField(
      key: fieldKey,
      controller: controller,
      keyboardType: keyboardType,
      minLines: minLines,
      maxLines: maxLines,
      onChanged: onChanged,
      scrollPadding: EdgeInsets.fromLTRB(
        20,
        (useExternal ? 34.0 : (isCompact || isShortHeight ? 16.0 : 22.0)) *
            textScale,
        20,
        isCompact || isShortHeight ? 8.0 : 20.0,
      ),
      decoration: InputDecoration(
        labelText: useExternal ? null : label,
        labelStyle: labelStyle,
        hintText: hintText,
        hintStyle: TextStyle(
          color: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFFA8A8B2)
              : const Color(0xFF5A5A64),
        ),
        helperText: helperText,
        helperMaxLines: 6,
        helperStyle: helperStyle,
        border: const OutlineInputBorder(),
        isDense: true,
        contentPadding: contentPadding,
      ),
    );
    if (!useExternal) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          softWrap: true,
          style: TextStyle(
            fontSize: 13,
            height: 1.28,
            fontWeight: FontWeight.w600,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 5),
        field,
      ],
    );
  }

  Widget _buildAdaptiveDropdown<T>({
    required BuildContext context,
    required double fieldWidth,
    required double horizontalInset,
    required TextStyle labelStyle,
    required TextStyle helperStyle,
    Key? fieldKey,
    required T? value,
    required String label,
    String? helperText,
    Widget? suffixIcon,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    final cs = Theme.of(context).colorScheme;
    final useExternal = !fieldLabelFits(
      context,
      label,
      fieldWidth,
      labelStyle: labelStyle,
      horizontalInset: horizontalInset + 24 + (suffixIcon == null ? 0 : kMinInteractiveDimension),
    );
    final dropdown = DropdownButtonFormField<T>(
      key: fieldKey,
      isExpanded: true,
      initialValue: value,
      isDense: false,
      itemHeight: null,
      decoration: InputDecoration(
        labelText: useExternal ? null : label,
        labelStyle: labelStyle,
        helperText: helperText,
        helperMaxLines: 6,
        helperStyle: helperStyle,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: suffixIcon,
      ),
      items: items,
      onChanged: onChanged,
    );
    if (!useExternal) return dropdown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          softWrap: true,
          style: TextStyle(
            fontSize: 13,
            height: 1.28,
            fontWeight: FontWeight.w600,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 5),
        dropdown,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final secondary = AppTheme.secondaryText(context);
    final green = isDark ? const Color(0xFF4CD964) : const Color(0xFF147A38);
    final orange = isDark ? const Color(0xFFFFB340) : const Color(0xFF9A3412);
    final red = AppTheme.red(context);
    final readinessIssues = _gisReadinessWarnings();

    final media = MediaQuery.of(context);
    final keyboardOpen = media.viewInsets.bottom > 0;
    final textScale = media.textScaler.scale(1.0);
    final fieldHorizontalInset = fieldLabelInset(context);
    final fieldLabelStyle = TextStyle(
      fontSize: 14,
      letterSpacing: 0,
      color: secondary,
    );
    final helperStyle = TextStyle(
      fontSize: 12,
      height: 1.38,
      color: secondary,
    );
    final fieldGap = textScale >= 1.3 ? 14.0 : 10.0;
    final sectionGap = textScale >= 1.3 ? 16.0 : 12.0;
    final sheetTitle = _isEdit
        ? 'Редактирование ПУ № ${_existing!.serialNumber}'
        : 'Новый прибор учёта';
    const sheetTitleStyle = TextStyle(
      fontSize: 17,
      height: 1.24,
      fontWeight: FontWeight.w700,
    );
    final footerHintText = _isEdit
        ? 'Обновит паспорт счётчика в программе; для отправки изменений в ГИС ЖКХ используйте «Мастер обмена»'
        : 'Сохранит счётчик в реестре и привяжет к квартире/дому; начисления и чеки при этом не меняются';

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: LayoutBuilder(
        builder: (sheetCtx, sheetBox) {
          final availH = sheetBox.maxHeight.isFinite
              ? sheetBox.maxHeight
              : (media.size.height - media.viewInsets.bottom);
          final isUltraShort = availH < 250;
          final isShort = media.size.height < 460 || availH < 360;
          final compactFooter = isShort || keyboardOpen;
          final headerIconTheme = isUltraShort
              ? IconButtonThemeData(
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    minimumSize: const Size(44, 44),
                    padding: const EdgeInsets.all(8),
                  ),
                )
              : theme.iconButtonTheme;

          return Column(
            children: [
              // ── Шапка ──
              Padding(
                padding: EdgeInsets.fromLTRB(
                  18,
                  isUltraShort ? 0 : (isShort ? 8 : 12),
                  10,
                  isUltraShort ? 0 : (isShort ? 6 : 8),
                ),
                child: LayoutBuilder(
                  builder: (hCtx, hBox) {
                    final longestWord = sheetTitle
                        .split(RegExp(r'\s+'))
                        .reduce((a, b) => a.length >= b.length ? a : b);
                    final effectiveTitleStyle =
                        DefaultTextStyle.of(hCtx).style.merge(sheetTitleStyle);
                    final wp = TextPainter(
                      text: TextSpan(
                        text: longestWord,
                        style: effectiveTitleStyle,
                      ),
                      textDirection: Directionality.of(hCtx),
                      textScaler: MediaQuery.textScalerOf(hCtx),
                      maxLines: 1,
                    )..layout();
                    final splitHeader = wp.width > (hBox.maxWidth - 96);
                    wp.dispose();

                    final actions = IconButtonTheme(
                      data: headerIconTheme,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const MeterHelpButton(
                            initialSection: MeterHelpSection.meters,
                            compact: true,
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    );

                    if (splitHeader) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                            alignment: Alignment.centerRight,
                            child: actions,
                          ),
                          Padding(
                            padding: const EdgeInsets.only(right: 8, bottom: 2),
                            child: Text(sheetTitle, style: sheetTitleStyle),
                          ),
                        ],
                      );
                    }

                    return Row(
                      crossAxisAlignment: isUltraShort
                          ? CrossAxisAlignment.center
                          : CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(top: isUltraShort ? 0 : 6),
                            child: Text(
                              sheetTitle,
                              maxLines: isUltraShort ? 1 : null,
                              overflow: isUltraShort
                                  ? TextOverflow.ellipsis
                                  : null,
                              style: sheetTitleStyle,
                            ),
                          ),
                        ),
                        actions,
                      ],
                    );
                  },
                ),
              ),
              const Divider(height: 1),

          if (_conflict != null)
            LiveConflictBanner(
              controller: _conflict!,
              entityLabel: 'Прибор учёта',
              onCloseDeleted: () => Navigator.of(context).pop(),
            ),
          if (_checking) const LinearProgressIndicator(),
          if (_failedRefresh)
            TextButton(
              onPressed: _checking ? null : _refreshMeter,
              child: const Text('Повторить обновление прибора'),
            ),

          // ── Тело формы ──
          Expanded(
            child: LayoutBuilder(
              builder: (ctx, box) {
                final contentW = (box.maxWidth - 36).clamp(160.0, double.infinity);
                final halfW = (contentW - 10) / 2;
                final stackBrandModel =
                    halfW < 126 ||
                    !fieldLabelFits(
                      ctx,
                      'Марка *',
                      halfW,
                      labelStyle: fieldLabelStyle,
                      horizontalInset: fieldHorizontalInset,
                    ) ||
                    !fieldLabelFits(
                      ctx,
                      'Модель *',
                      halfW,
                      labelStyle: fieldLabelStyle,
                      horizontalInset: fieldHorizontalInset,
                    );
                final stackTopDates =
                    halfW < 138 ||
                    textScale >= 1.25 ||
                    !fieldLabelFits(
                      ctx,
                      'Дата установки',
                      halfW,
                      labelStyle: fieldLabelStyle,
                      horizontalInset: fieldHorizontalInset,
                    );
                final stackVerificationRow = contentW < 400 || textScale >= 1.15;
                final stackMpiDigits =
                    halfW < 126 ||
                    !fieldLabelFits(
                      ctx,
                      'МПИ (лет)',
                      halfW,
                      labelStyle: fieldLabelStyle,
                      horizontalInset: fieldHorizontalInset,
                    ) ||
                    !fieldLabelFits(
                      ctx,
                      'Разрядн.',
                      halfW,
                      labelStyle: fieldLabelStyle,
                      horizontalInset: fieldHorizontalInset,
                    );

                final brandField = _buildAdaptiveTextField(
                  context: ctx,
                  fieldWidth: stackBrandModel ? contentW : halfW,
                  horizontalInset: fieldHorizontalInset,
                  labelStyle: fieldLabelStyle,
                  helperStyle: helperStyle,
                  fieldKey: const Key('meter_form_brand_field'),
                  controller: _brandCtrl,
                  label: 'Марка *',
                  hintText: 'Напр. Бетар',
                );
                final modelField = _buildAdaptiveTextField(
                  context: ctx,
                  fieldWidth: stackBrandModel ? contentW : halfW,
                  horizontalInset: fieldHorizontalInset,
                  labelStyle: fieldLabelStyle,
                  helperStyle: helperStyle,
                  fieldKey: const Key('meter_form_model_field'),
                  controller: _modelCtrl,
                  label: 'Модель *',
                  hintText: 'Напр. СХВ-15',
                );
                final commissioningTile = _dateTile(
                  context: ctx,
                  fieldWidth: stackTopDates ? contentW : halfW,
                  horizontalInset: fieldHorizontalInset,
                  labelStyle: fieldLabelStyle,
                  label: 'Дата ввода *',
                  value: _commissioningDate,
                  onTap: () async {
                    final d = await _pickDate(_commissioningDate);
                    if (mounted && d != null) {
                      setState(() => _commissioningDate = d);
                    }
                  },
                );
                final installTile = _dateTile(
                  context: ctx,
                  fieldWidth: stackTopDates ? contentW : halfW,
                  horizontalInset: fieldHorizontalInset,
                  labelStyle: fieldLabelStyle,
                  label: 'Дата установки',
                  value: _installDate,
                  onTap: () async {
                    final d = await _pickDate(_installDate);
                    if (mounted && d != null) setState(() => _installDate = d);
                  },
                );
                final lastVerificationTile = _dateTile(
                  context: ctx,
                  fieldWidth: stackVerificationRow
                      ? contentW
                      : (contentW - 221).clamp(120.0, double.infinity),
                  horizontalInset: fieldHorizontalInset,
                  labelStyle: fieldLabelStyle,
                  label: 'Последняя поверка',
                  value: _lastVerificationDate,
                  onTap: () async {
                    final d = await _pickDate(_lastVerificationDate);
                    if (mounted && d != null) {
                      setState(() => _lastVerificationDate = d);
                    }
                  },
                );
                final intervalField = _buildAdaptiveTextField(
                  context: ctx,
                  fieldWidth: stackVerificationRow
                      ? (stackMpiDigits ? contentW : halfW)
                      : 100,
                  horizontalInset: fieldHorizontalInset,
                  labelStyle: fieldLabelStyle,
                  helperStyle: helperStyle,
                  controller: _intervalCtrl,
                  keyboardType: TextInputType.number,
                  label: 'МПИ (лет)',
                );
                final digitsField = _buildAdaptiveTextField(
                  context: ctx,
                  fieldWidth: stackVerificationRow
                      ? (stackMpiDigits ? contentW : halfW)
                      : 105,
                  horizontalInset: fieldHorizontalInset,
                  labelStyle: fieldLabelStyle,
                  helperStyle: helperStyle,
                  controller: _digitsCtrl,
                  keyboardType: TextInputType.number,
                  label: 'Разрядн.',
                  hintText: '5–8',
                );

                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    18,
                    (14 * textScale).clamp(14.0, 22.0),
                    18,
                    24,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ── Баннер GIS-lock ──
                      if (_existing?.gisReadingsLocked == true) ...[
                        Container(
                          key: const Key('meter_form_gis_lock_banner'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.orange(context).withAlpha(24),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: orange.withAlpha(110)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.lock_outline_rounded,
                                    color: orange,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'По ПУ уже переданы показания в ГИС ЖКХ. Изменение заводского номера, вида ПУ или состава ресурсов может вызвать отказ/дубль в ГИС.',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        height: 1.35,
                                        fontWeight: FontWeight.w600,
                                        color: orange,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (_gisKeyModified)
                                CheckboxListTile(
                                  key: const Key('meter_form_gis_lock_confirm'),
                                  value: _confirmGisKeyChange,
                                  onChanged: (v) => setState(
                                    () => _confirmGisKeyChange = v ?? false,
                                  ),
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  title: const Text(
                                    'Подтверждаю изменение ключевых реквизитов ГИС',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // ── Вид ПУ ──
                      _buildAdaptiveDropdown<String>(
                        context: ctx,
                        fieldWidth: contentW,
                        horizontalInset: fieldHorizontalInset,
                        labelStyle: fieldLabelStyle,
                        helperStyle: helperStyle,
                        fieldKey: const Key('meter_form_kind_dropdown'),
                        value: _meterKind,
                        label: 'Вид прибора учёта *',
                        helperText:
                            'ИПУ — квартирный; ОДПУ — общедомовой; Общий/Комнатный — для коммунальной квартиры',
                        items: [
                          for (final k in MeterUiHelper.meterKindCodes)
                            DropdownMenuItem(
                              value: k,
                              child: Text(MeterUiHelper.meterKindLabel(k)),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _meterKind = v);
                        },
                      ),
                      SizedBox(height: sectionGap),

                      // ── Дом (МКД/ЖД) ──
                      if (_loadingRefs && _locations.isEmpty)
                        const Text('Загружаем дома…')
                      else if (!_loadingRefs && (_locationsFailed || _locations.isEmpty)) ...[
                        Text(_locationsFailed
                            ? 'Не удалось загрузить дома.'
                            : 'Нет доступных домов.'),
                        TextButton.icon(
                          onPressed: _loadReferences,
                          icon: const Icon(Icons.refresh),
                          label: Text(_locationsFailed ? 'Повторить' : 'Обновить список'),
                        ),
                      ],
                      if (_locations.length >= MeterService.locationMenuLimit)
                        HousePickerButton(
                          key: const Key('meter_form_location_dropdown'),
                          label: _locations
                                  .where((r) => r['id'] == _locationId)
                                  .firstOrNull?['name']
                                  ?.toString() ??
                              (_isOdpu ? 'Выбрать дом (МКД) *' : 'Выбрать дом'),
                          onSelected: (house) =>
                              _selectLocation(house.id, name: house.name),
                          onClear: _locationId == null
                              ? null
                              : () => _selectLocation(null),
                        )
                      else if (_locations.isNotEmpty)
                        _buildAdaptiveDropdown<int?>(
                          context: ctx,
                          fieldWidth: contentW,
                          horizontalInset: fieldHorizontalInset,
                          labelStyle: fieldLabelStyle,
                          helperStyle: helperStyle,
                          fieldKey: const Key('meter_form_location_dropdown'),
                          value: _locations.any(
                            (l) => (l['id'] as num?)?.toInt() == _locationId,
                          )
                              ? _locationId
                              : null,
                          label: _isOdpu ? 'Дом (МКД) *' : 'Дом',
                          helperText: _isOdpu
                              ? 'Обязательно для общедомового счётчика — по дому подставится уникальный номер из ГИС ЖКХ'
                              : 'Выберите дом, чтобы подобрать квартиру и лицевой счёт ниже',
                          suffixIcon: _loadingRefs
                              ? const Padding(
                                  padding: EdgeInsets.all(10),
                                  child: SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : null,
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('Не выбран'),
                            ),
                            for (final l in _locations)
                              if (l['id'] != null)
                                DropdownMenuItem<int?>(
                                  value: (l['id'] as num).toInt(),
                                  child: Text(
                                    l['name']?.toString() ?? 'Дом #${l['id']}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                          ],
                          onChanged: _selectLocation,
                        ),

                      // ── Лицевые счета (только для не-ОДПУ) ──
                      if (!_isOdpu) ...[
                        const SizedBox(height: 12),
                        Container(
                          key: const Key('meter_form_accounts_section'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.subtleFill(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionHeader(
                                title: const Text(
                                  'Лицевые счета (основной и доп. ЛС)',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.28,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                action: TextButton.icon(
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 6,
                                    ),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: _canPickAccount ? _pickAccountDialog : null,
                                  icon: const Icon(Icons.add_rounded, size: 16),
                                  label: const Text('Выбрать Л/С'),
                                ),
                              ),
                              if (!_loadingRefs && !_locationsFailed && _locations.isNotEmpty)
                                if (!_hasLocation)
                                  _buildHint(ctx, 'Сначала выберите дом.')
                                else if (_loadingAccounts)
                                  _buildHint(ctx, 'Загружаем лицевые счета…')
                                else if (_accountsFailed || _locationAccounts.isEmpty) ...[
                                  _buildHint(ctx, _accountsFailed
                                      ? 'Не удалось загрузить лицевые счета.'
                                      : 'В этом доме нет доступных лицевых счетов.'),
                                  TextButton.icon(
                                    onPressed: () => _loadAccountsForLocation(_locationId!),
                                    icon: const Icon(Icons.refresh),
                                    label: Text(_accountsFailed ? 'Повторить' : 'Обновить список'),
                                  ),
                                ] else
                                  _buildHint(
                                    ctx,
                                    'Нажмите «Выбрать Л/С», чтобы найти квартиру по номеру, ФИО или лицевому счёту — это свяжет счётчик с кассой и кабинетом жильца',
                                    padding: const EdgeInsets.only(top: 6, bottom: 6),
                                  ),
                              if (_accountIds.isEmpty)
                                Text(
                                  'Л/С не привязан',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: secondary,
                                  ),
                                )
                              else
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final id in _accountIds)
                                      InputChip(
                                        label: Text(
                                          _accountLabels[id] ?? 'Л/С #$id',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        onDeleted: () => setState(
                                          () => _accountIds.remove(id),
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ],

                      // ── Комнаты (только для комнатного ПУ) ──
                      if (_isRoom) ...[
                        const SizedBox(height: 12),
                        Container(
                          key: const Key('meter_form_rooms_section'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.subtleFill(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionHeader(
                                title: const Text(
                                  'Комнаты (для комнатного ПУ)',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                action: TextButton.icon(
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 6,
                                    ),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () =>
                                      setState(() => _rooms.add(_RoomDraft())),
                                  icon: const Icon(Icons.add_rounded, size: 16),
                                  label: const Text('Комната'),
                                ),
                              ),
                              _buildHint(
                                ctx,
                                'Укажите номер комнаты и её уникальный номер из ГИС ЖКХ (заполняется автоматически после загрузки «Экспорт объектов ЖФ»)',
                                padding: const EdgeInsets.only(top: 4, bottom: 8),
                              ),
                              for (int i = 0; i < _rooms.length; i++) ...[
                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildAdaptiveTextField(
                                        context: ctx,
                                        fieldWidth: (contentW - 72) / 3,
                                        horizontalInset: fieldHorizontalInset,
                                        labelStyle: fieldLabelStyle,
                                        helperStyle: helperStyle,
                                        controller: _rooms[i].number,
                                        label: '№ комнаты',
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      flex: 2,
                                      child: _buildAdaptiveTextField(
                                        context: ctx,
                                        fieldWidth: (contentW - 72) * 2 / 3,
                                        horizontalInset: fieldHorizontalInset,
                                        labelStyle: fieldLabelStyle,
                                        helperStyle: helperStyle,
                                        controller: _rooms[i].gisUniqueNumber,
                                        label: 'Уникальный № комнаты ГИС',
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () => setState(() {
                                        _rooms[i].dispose();
                                        _rooms.removeAt(i);
                                      }),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                              ],
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 12),

                      // ── Заводской номер, марка, модель, номер ГИС ──
                      _buildAdaptiveTextField(
                        context: ctx,
                        fieldWidth: contentW,
                        horizontalInset: fieldHorizontalInset,
                        labelStyle: fieldLabelStyle,
                        helperStyle: helperStyle,
                        fieldKey: const Key('meter_form_serial_field'),
                        controller: _serialCtrl,
                        label: 'Заводской номер *',
                        helperText:
                            'Точно как в паспорте прибора, без лишних пробелов',
                      ),
                      const SizedBox(height: 10),
                      if (stackBrandModel) ...[
                        brandField,
                        const SizedBox(height: 10),
                        modelField,
                      ] else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: brandField),
                            const SizedBox(width: 10),
                            Expanded(child: modelField),
                          ],
                        ),
                      _buildHint(
                        ctx,
                        'Марка (производитель) и модель из паспорта прибора — обязательны для выгрузки в ГИС ЖКХ',
                      ),
                      const SizedBox(height: 12),
                      _buildAdaptiveTextField(
                        context: ctx,
                        fieldWidth: contentW,
                        horizontalInset: fieldHorizontalInset,
                        labelStyle: fieldLabelStyle,
                        helperStyle: helperStyle,
                        controller: _gisNumCtrl,
                        label: 'Номер ПУ в ГИС ЖКХ (если уже размещён)',
                        helperText:
                            'Для нового счётчика оставьте пустым — заполнится сам после выгрузки в ГИС и загрузки ответа',
                      ),
                      const SizedBox(height: 12),

                      // ── Переключатель авторасчёта объёма ──
                      SwitchListTile(
                        key: const Key('meter_form_auto_calc_switch'),
                        value: _autoCalcVolume,
                        onChanged: (v) => setState(() => _autoCalcVolume = v),
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Объём ресурса определяется автоматически',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'Включайте только для приборов, сразу показывающих расход за месяц; для обычных счётчиков оставьте выключенным',
                            style: helperStyle,
                          ),
                        ),
                      ),

                      // ── Ресурсы и КР2ЕИ ──
                      const SizedBox(height: 8),
                      _buildSectionHeader(
                        title: const Text(
                          'Коммунальные ресурсы и ЕИ (КР2ЕИ)',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        action: TextButton.icon(
                          key: const Key('meter_form_add_resource_btn'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () {
                            final used = _resources.map((r) => r.resource).toSet();
                            final next = MeterUiHelper.resourceCodes.firstWhere(
                              (c) => !used.contains(c),
                              orElse: () => 'hot_water',
                            );
                            setState(
                              () => _resources.add(_ResourceDraft(resource: next)),
                            );
                          },
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Доп. ресурс'),
                        ),
                      ),
                      _buildHint(
                        ctx,
                        'Нажмите «Доп. ресурс», только если один прибор одновременно учитывает два ресурса (например, ГВС и тепло)',
                        padding: const EdgeInsets.only(top: 4, bottom: 8),
                      ),
                      for (int i = 0; i < _resources.length; i++)
                        _buildResourceCard(
                          ctx,
                          i,
                          cardWidth: contentW,
                          horizontalInset: fieldHorizontalInset,
                          labelStyle: fieldLabelStyle,
                          helperStyle: helperStyle,
                        ),

                      // ── Электроэнергия: тарифность и K_transf ──
                      if (_hasElectricity) ...[
                        const SizedBox(height: 10),
                        Container(
                          key: const Key('meter_form_electricity_section'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.subtleFill(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Параметры электроэнергии',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              SegmentedButton<int>(
                                segments: const [
                                  ButtonSegment(value: 1, label: Text('1 тариф')),
                                  ButtonSegment(value: 2, label: Text('2 тарифа')),
                                  ButtonSegment(value: 3, label: Text('3 тарифа')),
                                ],
                                selected: {_tariffCount},
                                onSelectionChanged: (s) =>
                                    setState(() => _tariffCount = s.first),
                              ),
                              _buildHint(
                                ctx,
                                'Сколько тарифов показывает электросчётчик на табло (1 — единый, 2 — день/ночь, 3 — пик/полупик/ночь)',
                              ),
                              const SizedBox(height: 10),
                              _buildAdaptiveTextField(
                                context: ctx,
                                fieldWidth: (contentW - 24).clamp(120.0, double.infinity),
                                horizontalInset: fieldHorizontalInset,
                                labelStyle: fieldLabelStyle,
                                helperStyle: helperStyle,
                                fieldKey: const Key('meter_form_coeff_field'),
                                controller: _coeffCtrl,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                label: 'Коэффициент трансформации (необяз.)',
                                hintText: 'Например, 40',
                                helperText:
                                    'Только если есть трансформатор тока; для обычной квартиры оставьте пустым',
                              ),
                            ],
                          ),
                        ),
                      ],

                      // ── Даты, поверка и разрядность ──
                      SizedBox(height: sectionGap),
                      if (stackTopDates) ...[
                        commissioningTile,
                        SizedBox(height: fieldGap),
                        installTile,
                      ] else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: commissioningTile),
                            const SizedBox(width: 8),
                            Expanded(child: installTile),
                          ],
                        ),
                      _buildHint(
                        ctx,
                        'Дата ввода — по акту ввода в эксплуатацию (обязательна для ГИС ЖКХ); дата установки — день монтажа, если отличается',
                        padding: EdgeInsets.only(top: 5, bottom: fieldGap),
                      ),
                      if (stackVerificationRow) ...[
                        lastVerificationTile,
                        SizedBox(height: fieldGap),
                        if (stackMpiDigits) ...[
                          intervalField,
                          SizedBox(height: fieldGap),
                          digitsField,
                        ] else
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: intervalField),
                              const SizedBox(width: 10),
                              Expanded(child: digitsField),
                            ],
                          ),
                      ] else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: lastVerificationTile),
                            const SizedBox(width: 8),
                            SizedBox(width: 100, child: intervalField),
                            const SizedBox(width: 8),
                            SizedBox(width: 105, child: digitsField),
                          ],
                        ),
                      _buildHint(
                        ctx,
                        'Последняя поверка + МПИ (сколько лет между поверками: напр. 6 для воды, 16 для э/э) рассчитают срок следующей поверки. Разрядность — число целых цифр до запятой на барабане (нужна при переходе через 0)',
                      ),

                      // ── Блок ОДПУ: опломбирование и датчики ──
                      if (_isOdpu) ...[
                        const SizedBox(height: 12),
                        Container(
                          key: const Key('meter_form_odpu_section'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.subtleFill(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Параметры общедомового ПУ (ОДПУ)',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              _dateTile(
                                context: ctx,
                                fieldWidth:
                                    (contentW - 24).clamp(120.0, double.infinity),
                                horizontalInset: fieldHorizontalInset,
                                labelStyle: fieldLabelStyle,
                                key: const Key('meter_form_factory_seal_field'),
                                label: 'Дата опломбирования изготовителем',
                                value: _factorySealDate,
                                onTap: () async {
                                  final d = await _pickDate(_factorySealDate);
                                  if (mounted && d != null) {
                                    setState(() => _factorySealDate = d);
                                  }
                                },
                              ),
                              _buildHint(
                                ctx,
                                'Обязательно для ОДПУ в ГИС ЖКХ — указана в заводском паспорте счётчика',
                              ),
                              SwitchListTile(
                                value: _hasTempSensor,
                                onChanged: (v) =>
                                    setState(() => _hasTempSensor = v),
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: const Text(
                                  'Датчики температуры',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  'Включите, если на общедомовом узле установлены датчики температуры',
                                  style: helperStyle,
                                ),
                              ),
                              if (_hasTempSensor) ...[
                                _buildAdaptiveTextField(
                                  context: ctx,
                                  fieldWidth: (contentW - 24)
                                      .clamp(120.0, double.infinity),
                                  horizontalInset: fieldHorizontalInset,
                                  labelStyle: fieldLabelStyle,
                                  helperStyle: helperStyle,
                                  controller: _tempInfoCtrl,
                                  label: 'Сведения о датчиках температуры',
                                  helperText:
                                      'Укажите марку или тип датчиков температуры',
                                ),
                                const SizedBox(height: 8),
                              ],
                              SwitchListTile(
                                value: _hasPressureSensor,
                                onChanged: (v) =>
                                    setState(() => _hasPressureSensor = v),
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: const Text(
                                  'Датчики давления',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  'Включите, если на узле учёта есть датчики давления',
                                  style: helperStyle,
                                ),
                              ),
                              if (_hasPressureSensor)
                                _buildAdaptiveTextField(
                                  context: ctx,
                                  fieldWidth: (contentW - 24)
                                      .clamp(120.0, double.infinity),
                                  horizontalInset: fieldHorizontalInset,
                                  labelStyle: fieldLabelStyle,
                                  helperStyle: helperStyle,
                                  controller: _pressureInfoCtrl,
                                  label: 'Сведения о датчиках давления',
                                  helperText:
                                      'Укажите марку или тип датчиков давления',
                                ),
                            ],
                          ),
                        ),
                      ],

                      // ── Несколько ПУ на одном ресурсе / подача-обратка / связи ПУ (M/N/O) ──
                      const SizedBox(height: 6),
                      SwitchListTile(
                        key: const Key('meter_form_multi_meter_switch'),
                        value: _multiMeterVolume,
                        onChanged: (v) => setState(() => _multiMeterVolume = v),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Объём определяется несколькими ПУ',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'Например, два счётчика на подающем и обратном трубопроводе',
                          style: helperStyle,
                        ),
                      ),
                      if (_multiMeterVolume) ...[
                        const SizedBox(height: 6),
                        _buildAdaptiveDropdown<String>(
                          context: ctx,
                          fieldWidth: contentW,
                          horizontalInset: fieldHorizontalInset,
                          labelStyle: fieldLabelStyle,
                          helperStyle: helperStyle,
                          fieldKey:
                              const Key('meter_form_install_place_dropdown'),
                          value: (_installPlace == 'inlet' ||
                                  _installPlace == 'outlet')
                              ? _installPlace
                              : null,
                          label: 'Место установки (подача/обратка)',
                          helperText:
                              'Обязательно для ГИС ЖКХ, если объём считается несколькими счётчиками',
                          items: const [
                            DropdownMenuItem(
                              value: 'inlet',
                              child: Text('На входе / на подающем трубопроводе'),
                            ),
                            DropdownMenuItem(
                              value: 'outlet',
                              child: Text('На выходе / на обратном трубопроводе'),
                            ),
                          ],
                          onChanged: (v) => setState(() => _installPlace = v),
                        ),
                        const SizedBox(height: 8),
                        _buildSectionHeader(
                          title: const Text(
                            'Связанные ПУ (номера ГИС)',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          action: TextButton.icon(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () =>
                                setState(() => _links.add(_LinkDraft())),
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Связь'),
                          ),
                        ),
                        _buildHint(
                          ctx,
                          'Нажмите «Связь» и впишите номер парного счётчика из ГИС ЖКХ (например, на обратном трубопроводе)',
                          padding: const EdgeInsets.only(top: 4, bottom: 8),
                        ),
                        for (int i = 0; i < _links.length; i++) ...[
                          Row(
                            children: [
                              Expanded(
                                child: _buildAdaptiveTextField(
                                  context: ctx,
                                  fieldWidth: (contentW - 48)
                                      .clamp(120.0, double.infinity),
                                  horizontalInset: fieldHorizontalInset,
                                  labelStyle: fieldLabelStyle,
                                  helperStyle: helperStyle,
                                  controller: _links[i].gisMeterNumber,
                                  label: 'Номер связанного ПУ в ГИС',
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                ),
                                onPressed: () => setState(() {
                                  _links[i].dispose();
                                  _links.removeAt(i);
                                }),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                        ],
                      ],

                      // ── Удалённый сбор показаний (телеметрия) ──
                      SwitchListTile(
                        value: _remoteReading,
                        onChanged: (v) => setState(() => _remoteReading = v),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Дистанционное снятие показаний (телеметрия)',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'Включите, если показания передаются автоматически по модему или системе АСКУЭ',
                          style: helperStyle,
                        ),
                      ),
                      if (_remoteReading) ...[
                        const SizedBox(height: 6),
                        _buildAdaptiveTextField(
                          context: ctx,
                          fieldWidth: contentW,
                          horizontalInset: fieldHorizontalInset,
                          labelStyle: fieldLabelStyle,
                          helperStyle: helperStyle,
                          controller: _remoteInfoCtrl,
                          label: 'Сведения о системе телеметрии *',
                          helperText:
                              'Укажите название или модель системы дистанционного сбора',
                        ),
                        const SizedBox(height: 10),
                      ],

                      const SizedBox(height: 6),
                      _buildAdaptiveTextField(
                        context: ctx,
                        fieldWidth: contentW,
                        horizontalInset: fieldHorizontalInset,
                        labelStyle: fieldLabelStyle,
                        helperStyle: helperStyle,
                        controller: _notesCtrl,
                        minLines: media.size.height < 420 ? 1 : null,
                        maxLines: 2,
                        compactHeight: isUltraShort,
                        label: 'Примечание',
                        helperText:
                            'Внутренняя заметка для сотрудников (в ГИС ЖКХ не выгружается)',
                      ),

                      // ── Мини-валидация готовности к ГИС ──
                      const SizedBox(height: 12),
                      Container(
                        key: const Key('meter_form_gis_readiness'),
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: (readinessIssues.isEmpty
                                  ? AppTheme.green(context)
                                  : AppTheme.orange(context))
                              .withAlpha(isDark ? 30 : 20),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: (readinessIssues.isEmpty ? green : orange)
                                .withAlpha(isDark ? 110 : 85),
                          ),
                        ),
                        child: readinessIssues.isEmpty
                            ? Row(
                                children: [
                                  Icon(
                                    Icons.cloud_done_rounded,
                                    color: green,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Готов к выгрузке в ГИС ЖКХ',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: green,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.info_outline_rounded,
                                        color: orange,
                                        size: 17,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          'Для выгрузки в ГИС ЖКХ нужно заполнить (${readinessIssues.length}):',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            height: 1.3,
                                            fontWeight: FontWeight.w700,
                                            color: orange,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  for (final msg in readinessIssues.take(4))
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 2),
                                      child: Text(
                                        '• $msg',
                                        style: TextStyle(
                                          fontSize: 12,
                                          height: 1.35,
                                          color: cs.onSurface,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                      ),

                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          style: TextStyle(
                            color: red,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],

                      if (compactFooter)
                        _buildHint(
                          ctx,
                          footerHintText,
                          textAlign: TextAlign.center,
                          padding: const EdgeInsets.only(top: 10),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),

          // ── Кнопка сохранения ──
          const Divider(height: 1),
          Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              isUltraShort ? 2 : (compactFooter ? 7 : 10),
              18,
              isUltraShort ? 2 : (compactFooter ? 8 : 14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  key: const Key('meter_form_submit_btn'),
                  onPressed: _submitting ||
                          _checking ||
                          _failedRefresh ||
                          _conflict?.hasWarning == true
                      ? null
                      : _submit,
                  icon: _submitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_rounded, size: 18),
                  label: Text(
                    _submitting
                        ? 'Сохранение…'
                        : (_isEdit ? 'Сохранить изменения' : 'Создать прибор учёта'),
                  ),
                  style: FilledButton.styleFrom(
                    tapTargetSize: isUltraShort
                        ? MaterialTapTargetSize.shrinkWrap
                        : null,
                    padding: isUltraShort
                        ? const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          )
                        : null,
                    minimumSize: Size.fromHeight(
                      isUltraShort ? 44 : (compactFooter ? 42 : 46),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                if (!compactFooter)
                  _buildHint(
                    context,
                    footerHintText,
                    textAlign: TextAlign.center,
                    padding: const EdgeInsets.only(top: 6, left: 2, right: 2),
                  ),
              ],
            ),
          ),
        ],
      );
        },
      ),
    );
  }

  Widget _buildResourceCard(
    BuildContext context,
    int idx, {
    required double cardWidth,
    required double horizontalInset,
    required TextStyle labelStyle,
    required TextStyle helperStyle,
  }) {
    final draft = _resources[idx];
    final allowedUnits =
        kMeterUnitsByResource[draft.resource] ?? kMeterUnitsByResource['cold_water']!;
    if (!allowedUnits.any((u) => u.code == draft.unitCode)) {
      draft.unitCode = allowedUnits.first.code;
    }

    final innerW = (cardWidth - 22 - (_resources.length > 1 ? 40 : 0))
        .clamp(120.0, double.infinity);
    final halfInnerW = (innerW - 8) / 2;
    final stackResourceUnit =
        halfInnerW < 155 || MediaQuery.textScalerOf(context).scale(1.0) >= 1.25;
    final stackBaseTariffs =
        (cardWidth - 22) < 340 || MediaQuery.textScalerOf(context).scale(1.0) >= 1.25;

    final resourceDropdown = _buildAdaptiveDropdown<String>(
      context: context,
      fieldWidth: stackResourceUnit ? innerW : halfInnerW,
      horizontalInset: horizontalInset,
      labelStyle: labelStyle,
      helperStyle: helperStyle,
      fieldKey: Key('meter_form_res_dropdown_$idx'),
      value: draft.resource,
      label: idx == 0 ? 'Основной ресурс *' : 'Доп. ресурс',
      items: [
        for (final code in MeterUiHelper.resourceCodes)
          DropdownMenuItem(
            value: code,
            child: Text(MeterUiHelper.resourceLabel(code)),
          ),
      ],
      onChanged: (v) {
        if (v != null) {
          setState(() {
            draft.resource = v;
            draft.unitCode = _ResourceDraft._defaultUnitFor(v);
            if (!_hasElectricity) _tariffCount = 1;
          });
        }
      },
    );

    final unitDropdown = _buildAdaptiveDropdown<String>(
      context: context,
      fieldWidth: stackResourceUnit ? innerW : halfInnerW,
      horizontalInset: horizontalInset,
      labelStyle: labelStyle,
      helperStyle: helperStyle,
      fieldKey: Key('meter_form_unit_dropdown_$idx'),
      value: draft.unitCode,
      label: 'Ед. изм. (КР2ЕИ)',
      items: [
        for (final u in allowedUnits)
          DropdownMenuItem(
            value: u.code,
            child: Text(u.label),
          ),
      ],
      onChanged: (v) {
        if (v != null) setState(() => draft.unitCode = v);
      },
    );

    final baseT1Field = _buildAdaptiveTextField(
      context: context,
      fieldWidth: stackBaseTariffs
          ? (cardWidth - 22)
          : (cardWidth - 22) / (draft.resource == 'electricity' ? _tariffCount : 1),
      horizontalInset: horizontalInset,
      labelStyle: labelStyle,
      helperStyle: helperStyle,
      controller: draft.baseT1,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => setState(() {}),
      label: draft.resource == 'electricity' && _tariffCount > 1
          ? 'Базовое Т1'
          : 'Базовое показание',
    );
    final baseT2Field = _buildAdaptiveTextField(
      context: context,
      fieldWidth: stackBaseTariffs
          ? (cardWidth - 22)
          : (cardWidth - 22) / _tariffCount,
      horizontalInset: horizontalInset,
      labelStyle: labelStyle,
      helperStyle: helperStyle,
      controller: draft.baseT2,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      label: 'Базовое Т2',
    );
    final baseT3Field = _buildAdaptiveTextField(
      context: context,
      fieldWidth: stackBaseTariffs
          ? (cardWidth - 22)
          : (cardWidth - 22) / _tariffCount,
      horizontalInset: horizontalInset,
      labelStyle: labelStyle,
      helperStyle: helperStyle,
      controller: draft.baseT3,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      label: 'Базовое Т3',
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.glassBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (stackResourceUnit) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: resourceDropdown),
                if (_resources.length > 1)
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    onPressed: () => setState(() {
                      _resources[idx].dispose();
                      _resources.removeAt(idx);
                    }),
                  ),
              ],
            ),
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(1.0) >= 1.3 ? 14 : 10,
            ),
            unitDropdown,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: resourceDropdown),
                const SizedBox(width: 8),
                Expanded(child: unitDropdown),
                if (_resources.length > 1)
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    onPressed: () => setState(() {
                      _resources[idx].dispose();
                      _resources.removeAt(idx);
                    }),
                  ),
              ],
            ),
          _buildHint(
            context,
            'Ед. изм. (КР2ЕИ) меняется, только если прибор действительно считает не в стандартных единицах (например, в литрах или ГДж)',
          ),
          if (!_autoCalcVolume) ...[
            const SizedBox(height: 10),
            if (stackBaseTariffs &&
                draft.resource == 'electricity' &&
                _tariffCount >= 2)
              Column(
                key: Key('meter_form_base_values_$idx'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  baseT1Field,
                  const SizedBox(height: 8),
                  baseT2Field,
                  if (_tariffCount >= 3) ...[
                    const SizedBox(height: 8),
                    baseT3Field,
                  ],
                ],
              )
            else
              Row(
                key: Key('meter_form_base_values_$idx'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: baseT1Field),
                  if (draft.resource == 'electricity' && _tariffCount >= 2) ...[
                    const SizedBox(width: 6),
                    Expanded(child: baseT2Field),
                  ],
                  if (draft.resource == 'electricity' && _tariffCount >= 3) ...[
                    const SizedBox(width: 6),
                    Expanded(child: baseT3Field),
                  ],
                ],
              ),
            _buildHint(
              context,
              'Стартовая цифра из акта ввода в эксплуатацию (от неё считается первый расход)',
            ),
          ],
        ],
      ),
    );
  }

  Widget _dateTile({
    required BuildContext context,
    required double fieldWidth,
    required double horizontalInset,
    required TextStyle labelStyle,
    Key? key,
    required String label,
    required DateTime? value,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    final secondary = AppTheme.secondaryText(context);
    final useExternal = !fieldLabelFits(
      context,
      label,
      fieldWidth,
      labelStyle: labelStyle,
      horizontalInset: horizontalInset,
    );
    final tile = InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: useExternal ? null : label,
          labelStyle: labelStyle,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        child: Row(
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 16,
              color: AppTheme.accent(context),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                value != null
                    ? MeterUiHelper.formatIsoDateRu(MeterUiHelper.toIsoDate(value))
                    : 'Не указана',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: value != null ? cs.onSurface : secondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (!useExternal) return tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          softWrap: true,
          style: TextStyle(
            fontSize: 13,
            height: 1.28,
            fontWeight: FontWeight.w600,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 5),
        tile,
      ],
    );
  }
}
