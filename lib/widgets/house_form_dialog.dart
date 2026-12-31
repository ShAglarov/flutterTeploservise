import '../management_registry/house_management.dart';
import '../management_registry/map_registry.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import '../models/gis_details_models.dart';
import '../models/location_models.dart';
import '../models/management_company_models.dart';
import '../models/permission_key.dart';
import 'house_action_access.dart';
import '../models/user_role.dart';
import '../services/gis_details_service.dart';
import '../services/location_service.dart';
import '../services/permission_service.dart';
import '../services/realtime_event_bus.dart';
import '../services/tenant_service.dart';
import '../services/user_service.dart';
import '../services/base_api_service.dart';
import '../utils/app_theme.dart';
import '../utils/billing_read_scope.dart';
import '../utils/building_form_data.dart';
import '../utils/error_message_mapper.dart';
import '../utils/gis_validators.dart';
import '../utils/gis_dictionaries.dart';
import '../utils/realtime_screen_mixin.dart';
import '../providers/offline_edit_permission.dart';
import '../screens/gis_params_screen.dart';
import '../screens/house_structure_screen.dart';
import 'controlled_dialog.dart';
import 'house_document_upload_dialog.dart';
import 'house_selection_dialog.dart';
import 'management_company_selection_dialog.dart';
import 'house_works_screen.dart';
import 'house_work_plans_screen.dart';
import 'house_work_reports_screen.dart';
import 'ios_ui.dart';
import 'live_conflict_guard.dart';
import '../repositories/sync_repository.dart';
import '../providers/connectivity_provider.dart';
import '../utils/offline_write.dart';

final houseDocumentPickerProvider = Provider<Future<PlatformFile?> Function()>((_) {
  return () async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'doc', 'docx', 'jpg', 'jpeg', 'png', 'xls', 'xlsx'],
      withData: kIsWeb,
    );
    return result?.files.firstOrNull;
  };
});

class HouseFormDialog extends ConsumerStatefulWidget {
  final LatLng position;
  final int boilerHouseId;
  final SavedLocationResponse? initialLocation;
  final Map<String, dynamic>? initialAdditionalData;
  final int? initialFloors;
  final HouseBuildingKind? initialHouseKind;
  final bool pickHouseKindOnOpen;
  final bool showEditConfirmation;

  const HouseFormDialog({
    super.key,
    required this.position,
    required this.boilerHouseId,
    this.initialLocation,
    this.initialAdditionalData,
    this.initialFloors,
    this.initialHouseKind,
    this.pickHouseKindOnOpen = false,
    this.showEditConfirmation = false,
  });

  @override
  ConsumerState<HouseFormDialog> createState() => _HouseFormDialogState();
}

class _HouseFormDialogState extends ConsumerState<HouseFormDialog>
    with RealtimeScreenMixin<HouseFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _addressKey = GlobalKey();
  LiveConflictController? _conflictCtrl;
  Map<String, dynamic> _baselineValues = const {};
  /// Снимок полей на момент открытия — см. `_snapshot`.
  String _initialSnapshot = '';
  /// Реактивный флаг наличия несохранённых правок — обновляет шапку без
  /// перерисовки всей формы на каждое нажатие клавиши.
  final ValueNotifier<bool> _dirtyNotifier = ValueNotifier<bool>(false);
  late final List<TextEditingController> _allControllers;
  bool _lastHasGisIssues = false;
  late final TextEditingController _nameController;
  late final TextEditingController _notesController;
  Map<String, dynamic>? _houseData;
  late final TextEditingController _floorsController;
  late final TextEditingController _residentsController;
  late final TextEditingController _areaController;
  late final TextEditingController _yearController;
  late final TextEditingController _roomsController;
  late final TextEditingController _latController;
  late final TextEditingController _lngController;
  late final TextEditingController _fiasHouseController;
  late final TextEditingController _fiasAOController;
  late final TextEditingController _cadastralController;
  late final TextEditingController _commissioningDateController;
  late final TextEditingController _entrancesController;
  // Нежилые помещения: в поле «Квартир» они не входят.
  late final TextEditingController _nonlivingCountController;
  late final TextEditingController _nonlivingAreaController;
  late final TextEditingController _heatLoadHeatingController;
  late final TextEditingController _heatLoadDhwController;
  String? _stoveType;
  String? _housingType;
  late HouseBuildingKind _selectedHouseKind;
  String? _registryNumber;
  HouseBuildingKind _storedHouseKind = HouseBuildingKind.unknown;
  bool get _clearHouseKind =>
      _selectedHouseKind == HouseBuildingKind.unknown &&
      _storedHouseKind != HouseBuildingKind.unknown;

  // ─── ГИС ЖКХ: лист «Характеристики МКД» шаблона импорта сведений о МКД ───
  late final TextEditingController _gisOktmoController;
  late final TextEditingController _gisStateController;
  late final TextEditingController _gisLifecycleController;
  late final TextEditingController _gisUndergroundController;
  late final TextEditingController _gisTimezoneController;
  late final TextEditingController _gisHostelTypeController;
  // Трёхзначные: null — «не указано», портал отличает это от «Нет».
  bool? _gisCulturalHeritage;
  bool? _gisFederalProperty;
  bool? _gisMunicipalProperty;
  String? _gisStatus;
  
  bool _providesHeating = false;
  bool _providesHotWater = false;
  bool _isOffBalance = false;
  bool _isSaving = false;
  int _activeTab = 0; // 0 = Основное, 1 = ГИС ЖКХ, 2 = Файлы и работы
  String? _selectedSiteManager;
  String? _selectedManagementCompanyId;
  bool _localCompanyChanged = false;
  String? _selectedManagementCompanyName;
  List<Map<String, dynamic>> _documents = [];
  bool _isUploadingDoc = false;
  late final _documentScope = ref.read(billingReadScopeProvider);
  bool get _documentAccess => mounted &&
      _documentScope == ref.read(billingReadScopeProvider);
  int _documentsRequest = 0;
  bool _documentsLoaded = false;
  bool _documentsLoading = false;
  bool _documentsFailed = false;
  String? _documentChange;
  int? _deletingDocument;


  // «Копировать из» → запоминаем источник для переноса ЛС после сохранения.
  SavedLocationResponse? _copySource;
  int? get _copySourceId => _copySource?.id;
  String? get _copySourceVersion => _copySource?.updatedAt ?? _copySource?.createdAt;

  String get _writePermission =>
      widget.initialLocation == null && _copySource == null
          ? PermissionKey.savedLocationCreate
          : PermissionKey.savedLocationUpdate;

  bool _canCopy(HouseActions actions, PermissionSnapshot rights) =>
      actions.manage && rights.allowsAction(PermissionKey.savedLocationRead) &&
      (widget.initialLocation == null || actions.delete);

  bool _canSave(HouseActions actions, PermissionSnapshot rights) {
    if (_copySource != null) return _canCopy(actions, rights);
    return widget.initialLocation == null ? actions.create : actions.edit;
  }

  bool get _maySave => _documentAccess &&
      _canSave(ref.read(houseActionsProvider), ref.read(permissionStateProvider));
  bool get _mayCopy => _documentAccess &&
      _canCopy(ref.read(houseActionsProvider), ref.read(permissionStateProvider));

  bool get _mayUploadDocument => _documentAccess && ref.read(houseActionsProvider).edit;
  bool get _mayDeleteDocument => _documentAccess && ref.read(canDeleteHouseDocumentProvider);

  static String _notesOf(Map<String, dynamic>? data) {
    final notes = data?['notes'];
    return notes is String ? notes : '';
  }

  /// Сводка заполненности разделов «Сведения для ГИС ЖКХ».
  ///
  /// Считается на сервере: каталог параметров живёт там, и считать
  /// заполненность на клиенте значило бы повторять подсчёт в двух
  /// местах. null в результате — сводка недоступна, карточка работает
  /// без счётчиков.
  Future<GisHouseSummary?>? _gisSummary;

  /// Что уже размещено в доме: подъезды, помещения, площади.
  ///
  /// «Подъездов», «Квартир», «Нежилых помещений» и «Площадь нежилых»
  /// приложение умеет посчитать само — по заведённым подъездам и
  /// лицевым счетам. Руками там появлялись и опечатки, и расхождения с
  /// выгрузкой: портал сверяет количество помещений с их списком.
  /// Поля остаются редактируемыми: пока помещения не заведены, число
  /// приходится вписывать руками.
  Map<String, dynamic>? _computed;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialLocation;
    _nameController = TextEditingController(text: initial?.name ?? '');
    _houseData = initial?.additionalData ?? widget.initialAdditionalData;
    _notesController = TextEditingController(text: _notesOf(_houseData));
    _floorsController = TextEditingController(text: (initial?.floors ?? widget.initialFloors)?.toString() ?? '');
    _residentsController = TextEditingController(text: initial?.residentsCount?.toString() ?? '');
    _areaController = TextEditingController(text: initial?.totalArea?.toString() ?? '');
    _yearController = TextEditingController(text: initial?.yearBuilt?.toString() ?? '');
    _roomsController = TextEditingController(text: initial?.rooms?.toString() ?? '');
    _latController = TextEditingController(text: initial != null ? initial.latitude.toStringAsFixed(12) : widget.position.latitude.toStringAsFixed(12));
    _lngController = TextEditingController(text: initial != null ? initial.longitude.toStringAsFixed(12) : widget.position.longitude.toStringAsFixed(12));
    _fiasHouseController = TextEditingController(text: initial?.fiasHouseGuid ?? '');
    _fiasAOController = TextEditingController(text: initial?.fiasAOGuid ?? '');
    _cadastralController = TextEditingController(text: initial?.cadastralNumber ?? '');
    _commissioningDateController = TextEditingController(text: initial?.commissioningDate ?? '');
    _entrancesController = TextEditingController(text: initial?.entrancesCount?.toString() ?? '');
    _nonlivingCountController =
        TextEditingController(text: initial?.nonlivingCount?.toString() ?? '');
    _nonlivingAreaController =
        TextEditingController(text: initial?.nonlivingArea?.toString() ?? '');
    _heatLoadHeatingController =
        TextEditingController(text: initial?.heatLoadHeatingGcalH?.toString() ?? '');
    _heatLoadDhwController =
        TextEditingController(text: initial?.heatLoadDhwGcalH?.toString() ?? '');
    _gisOktmoController = TextEditingController(text: initial?.gisOktmo ?? '');
    _gisStateController = TextEditingController(text: initial?.gisState ?? '');
    _gisLifecycleController = TextEditingController(text: initial?.gisLifecycleStage ?? '');
    _gisUndergroundController =
        TextEditingController(text: initial?.undergroundFloors?.toString() ?? '');
    _gisTimezoneController = TextEditingController(text: initial?.gisTimezone ?? '');
    _gisHostelTypeController = TextEditingController(text: initial?.gisHostelType ?? '');
    _gisCulturalHeritage = initial?.gisCulturalHeritage;
    _gisFederalProperty = initial?.gisFederalProperty;
    _gisMunicipalProperty = initial?.gisMunicipalProperty;
    _gisStatus = initial?.gisStatus;
    _stoveType = initial?.stoveType;
    _housingType = initial?.housingType;
    _registryNumber = initial?.gisUniqueNumber;
    _storedHouseKind = HouseBuildingKind.fromGis(initial?.gisHouseKind);
    _selectedHouseKind = widget.initialHouseKind ?? _storedHouseKind;
    if (widget.pickHouseKindOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedHouseKind == HouseBuildingKind.unknown) {
          _pickHouseKind();
        }
      });
    }
    // Счётчик «заполнено N из M» в заголовке секции ГИС должен
    // меняться сразу при вводе. Пикеры вызывают setState сами, а поля
    // с клавиатуры — нет, поэтому слушаем их контроллеры.
    for (final controller in [_gisOktmoController, _gisUndergroundController]) {
      controller.addListener(_onGisFieldChanged);
    }
    for (final controller in [_fiasHouseController, _fiasAOController]) {
      controller.addListener(_onFiasFieldChanged);
    }
    _allControllers = [
      _nameController,
      _notesController,
      _floorsController,
      _residentsController,
      _areaController,
      _yearController,
      _roomsController,
      _latController,
      _lngController,
      _fiasHouseController,
      _fiasAOController,
      _cadastralController,
      _commissioningDateController,
      _entrancesController,
      _nonlivingCountController,
      _nonlivingAreaController,
      _heatLoadHeatingController,
      _heatLoadDhwController,
      _gisOktmoController,
      _gisStateController,
      _gisLifecycleController,
      _gisUndergroundController,
      _gisTimezoneController,
      _gisHostelTypeController,
    ];
    for (final controller in _allControllers) {
      controller.addListener(_syncDirtyState);
    }
    _providesHeating = initial?.providesHeating ?? false;
    _providesHotWater = initial?.providesHotWater ?? false;
    _isOffBalance = initial?.isOffBalance ?? false;
    _selectedManagementCompanyId = initial?.managementCompanyId;
    _selectedManagementCompanyName = initial?.managementCompanyName;
    // Снимок всех полей сразу после заполнения — с ним сравниваем при
    // выходе, чтобы не спрашивать подтверждение, когда ничего не менялось.
    _initialSnapshot = _snapshot();
    _lastHasGisIssues = _computeHasGisIssues();
    if (initial != null) {
      _baselineValues = _readCurrentValuesRaw();
      _conflictCtrl = LiveConflictController(
        entityType: 'saved_location',
        entityId: initial.id,
        initialVersion: initial.updatedAt ?? initial.createdAt,
        readCurrentValues: _readCurrentAndSyncDirty,
        onSilentPatchCleanField: _applySilentPatchField,
        onAcceptServerData: _applyFullServerData,
      )..attach(ref.read(realtimeEventBusProvider), ref: ref, initialValues: _baselineValues);
      _loadDocuments(initial.id);
      _loadComputed(initial.id);
      // ref.read в initState допустим: провайдер здесь только читается.
      _gisSummary = ref
          .read(gisDetailsServiceProvider)
          .getHouseSummary(initial.id)
          .then<GisHouseSummary?>((value) => value)
          .catchError((_) => null);
      subscribeRealtime(
        {'house_document'},
        onEvents: (_) => _loadDocuments(initial.id),
        where: (e) =>
            e.action == RealtimeAction.reload ||
            e.locationId == initial.id ||
            e.parentId == initial.id,
      );
      subscribeRealtime(
        {'gis_entrance', 'gis_lift', 'gis_parameter'},
        onEvents: (_) {
          _reloadGisSummary();
          _loadComputed(initial.id);
        },
        where: (e) =>
            e.action == RealtimeAction.reload ||
            e.locationId == initial.id ||
            e.parentId == initial.id,
      );
    }
  }

  Map<String, dynamic> _readCurrentValuesRaw() => {
        'name': _nameController.text,
        'additional_data': _withNotes(_houseData),
        'floors': int.tryParse(_floorsController.text),
        'residents_count': int.tryParse(_residentsController.text),
        'total_area': parseGisDecimal(_areaController.text),
        'year_built': int.tryParse(_yearController.text),
        'rooms': int.tryParse(_roomsController.text),
        'latitude': parseGisDecimal(_latController.text),
        'longitude': parseGisDecimal(_lngController.text),
        'fias_house_guid': _textOrNull(_fiasHouseController),
        'fias_ao_guid': _textOrNull(_fiasAOController),
        'cadastral_number': _textOrNull(_cadastralController),
        'commissioning_date': _textOrNull(_commissioningDateController),
        'entrances_count': int.tryParse(_entrancesController.text),
        'nonliving_count': int.tryParse(_nonlivingCountController.text),
        'nonliving_area': double.tryParse(_nonlivingAreaController.text.replaceAll(',', '.')),
        'heat_load_heating_gcal_h':
            double.tryParse(_heatLoadHeatingController.text.replaceAll(',', '.')),
        'heat_load_dhw_gcal_h':
            double.tryParse(_heatLoadDhwController.text.replaceAll(',', '.')),
        'gis_oktmo': _textOrNull(_gisOktmoController),
        'gis_house_kind': _selectedHouseKind.gisCode,
        'gis_state': _textOrNull(_gisStateController),
        'gis_lifecycle_stage': _textOrNull(_gisLifecycleController),
        'underground_floors': int.tryParse(_gisUndergroundController.text),
        'gis_timezone': _textOrNull(_gisTimezoneController),
        'gis_hostel_type': _textOrNull(_gisHostelTypeController),
        'gis_cultural_heritage': _gisCulturalHeritage,
        'gis_federal_property': _gisFederalProperty,
        'gis_municipal_property': _gisMunicipalProperty,
        'gis_status': _gisStatus,
        'stove_type': _stoveType,
        'housing_type': _housingType,
        'provides_heating': _providesHeating,
        'provides_hot_water': _providesHotWater,
        'is_off_balance': _isOffBalance,
        'management_company_id': _selectedManagementCompanyId,
      };

  static bool _valsEq(dynamic a, dynamic b) {
    if (a == b) return true;
    if (a == null || b == null) return false;
    return a.toString().trim() == b.toString().trim();
  }

  Map<String, dynamic> _readCurrentAndSyncDirty() {
    final current = _readCurrentValuesRaw();
    final ctrl = _conflictCtrl;
    if (ctrl != null) {
      for (final entry in current.entries) {
        if (!_valsEq(entry.value, _baselineValues[entry.key])) {
          ctrl.markDirty(entry.key);
        } else if (entry.key == 'additional_data') {
          ctrl.markClean(entry.key);
        }
      }
    }
    return current;
  }

  void _applySilentPatchField(String key, dynamic val) {
    if (!mounted) return;
    if (key == 'additional_data' && _copySource != null) return;
    final wasCleanForm = !_isDirty;
    void setText(TextEditingController c, dynamic v) {
      c.text = v == null ? '' : v.toString();
    }
    setState(() {
      switch (key) {
        case 'name':
          setText(_nameController, val);
          break;
        case 'additional_data':
          _houseData = val is Map ? Map<String, dynamic>.from(val) : null;
          final notes = _notesOf(_houseData);
          if (notes != _notesController.text) _notesController.text = notes;
          break;
        case 'floors':
          setText(_floorsController, val);
          break;
        case 'residents_count':
          setText(_residentsController, val);
          break;
        case 'total_area':
          setText(_areaController, val);
          break;
        case 'year_built':
          setText(_yearController, val);
          break;
        case 'rooms':
          setText(_roomsController, val);
          break;
        case 'latitude':
          final d = val is num ? val.toDouble() : double.tryParse('${val ?? ''}');
          if (d != null) _latController.text = d.toStringAsFixed(12);
          break;
        case 'longitude':
          final d = val is num ? val.toDouble() : double.tryParse('${val ?? ''}');
          if (d != null) _lngController.text = d.toStringAsFixed(12);
          break;
        case 'fias_house_guid':
          setText(_fiasHouseController, val);
          break;
        case 'fias_ao_guid':
          setText(_fiasAOController, val);
          break;
        case 'cadastral_number':
          setText(_cadastralController, val);
          break;
        case 'commissioning_date':
          setText(_commissioningDateController, val);
          break;
        case 'entrances_count':
          setText(_entrancesController, val);
          break;
        case 'nonliving_count':
          setText(_nonlivingCountController, val);
          break;
        case 'nonliving_area':
          setText(_nonlivingAreaController, val);
          break;
        case 'heat_load_heating_gcal_h':
          setText(_heatLoadHeatingController, val);
          break;
        case 'heat_load_dhw_gcal_h':
          setText(_heatLoadDhwController, val);
          break;
        case 'gis_oktmo':
          setText(_gisOktmoController, val);
          break;
        case 'gis_house_kind':
          _storedHouseKind = HouseBuildingKind.fromGis(val);
          _selectedHouseKind = _storedHouseKind;
          break;
        case 'gis_state':
          setText(_gisStateController, val);
          break;
        case 'gis_lifecycle_stage':
          setText(_gisLifecycleController, val);
          break;
        case 'underground_floors':
          setText(_gisUndergroundController, val);
          break;
        case 'gis_timezone':
          setText(_gisTimezoneController, val);
          break;
        case 'gis_hostel_type':
          setText(_gisHostelTypeController, val);
          break;
        case 'gis_cultural_heritage':
          _gisCulturalHeritage = val is bool ? val : null;
          break;
        case 'gis_federal_property':
          _gisFederalProperty = val is bool ? val : null;
          break;
        case 'gis_municipal_property':
          _gisMunicipalProperty = val is bool ? val : null;
          break;
        case 'gis_status':
          _gisStatus = val?.toString();
          break;
        case 'stove_type':
          _stoveType = val?.toString();
          break;
        case 'housing_type':
          _housingType = val?.toString();
          break;
        case 'provides_heating':
          if (val is bool) _providesHeating = val;
          break;
        case 'provides_hot_water':
          if (val is bool) _providesHotWater = val;
          break;
        case 'is_off_balance':
          if (val is bool) _isOffBalance = val;
          break;
        case 'management_company_id':
          _selectedManagementCompanyId = val?.toString();
          break;
        case 'management_company_name':
          _selectedManagementCompanyName = val?.toString();
          break;
      }
      _baselineValues[key] = _readCurrentValuesRaw()[key];
      if (wasCleanForm) {
        _initialSnapshot = _snapshot();
        _syncDirtyState();
      }
    });
  }

  void _applyFullServerData(Map<String, dynamic> data) {
    for (final entry in data.entries) {
      _applySilentPatchField(entry.key, entry.value);
    }
    _baselineValues = _readCurrentValuesRaw();
    _initialSnapshot = _snapshot();
    _syncDirtyState();
  }

  DateTime? _parseCommissioningDate(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    final iso = DateTime.tryParse(text);
    if (iso != null) return iso;
    final dot = RegExp(r'^(\d{1,2})\.(\d{1,2})\.(\d{4})$').firstMatch(text);
    if (dot != null) {
      final d = int.tryParse(dot.group(1)!);
      final m = int.tryParse(dot.group(2)!);
      final y = int.tryParse(dot.group(3)!);
      if (d != null && m != null && y != null) {
        final dt = DateTime(y, m, d);
        if (dt.year == y && dt.month == m && dt.day == d) return dt;
      }
    }
    return null;
  }

  int? _commissioningYear(String raw) => _parseCommissioningDate(raw)?.year;

  // В SavedLocationCreate диапазон года постройки уже, чем у года ввода в ГИС.
  static const _minYearBuilt = 1800;
  static const _maxYearBuilt = 2100;

  static String? _yearBuiltError(String raw) {
    if (raw.trim().isEmpty) return null;
    final year = int.tryParse(raw);
    if (year == null || year < _minYearBuilt || year > _maxYearBuilt) {
      return 'От $_minYearBuilt до $_maxYearBuilt';
    }
    return null;
  }

  static String? _coordinateError(String? raw, int limit) {
    final value = parseGisDecimal(raw);
    return value == null || !value.isFinite || value.abs() > limit
        ? 'Укажите число от −$limit до $limit'
        : null;
  }

  static String? _heatLoadError(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final value = parseGisDecimal(raw);
    return value == null || !value.isFinite || value < 0
        ? 'Укажите число не меньше нуля'
        : null;
  }

  static String? _floorsError(String? raw) {
    final error = gisIntError(raw, maxDigits: 3);
    if (error != null || raw == null || raw.trim().isEmpty) return error;
    return int.tryParse(raw) == 0 ? 'Минимум 1 этаж' : null;
  }

  Future<({bool cleared, int? year})?> _showYearBuiltPicker({
    required int? currentYear,
    required bool canClear,
    int? fallbackYear,
  }) {
    final nowYear = DateTime.now().year.clamp(_minYearBuilt, _maxYearBuilt);
    final seedYear = (currentYear != null &&
            currentYear >= _minYearBuilt &&
            currentYear <= _maxYearBuilt)
        ? currentYear
        : ((fallbackYear != null &&
                fallbackYear >= _minYearBuilt &&
                fallbackYear <= _maxYearBuilt)
            ? fallbackYear
            : nowYear);

    return showDialog<({bool cleared, int? year})>(
      context: context,
      builder: (dialogCtx) {
        final dialogTheme = Theme.of(dialogCtx);
        final media = MediaQuery.sizeOf(dialogCtx);
        final pickerHeight = (media.height * 0.45).clamp(120.0, 280.0);
        final pickerWidth = (media.width - 72).clamp(220.0, 320.0);

        return Theme(
          data: dialogTheme.copyWith(
            colorScheme: dialogTheme.colorScheme.copyWith(
              primary: AppTheme.accent(dialogCtx),
            ),
          ),
          child: AlertDialog(
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            title: Text(
              'Год постройки',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: dialogTheme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            content: SizedBox(
              width: pickerWidth,
              height: pickerHeight,
              child: YearPicker(
                firstDate: DateTime(_minYearBuilt),
                lastDate: DateTime(_maxYearBuilt),
                currentDate: DateTime(nowYear),
                selectedDate: DateTime(seedYear),
                onChanged: (date) => Navigator.of(dialogCtx).pop(
                  (cleared: false, year: date.year),
                ),
              ),
            ),
            actions: [
              if (canClear)
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(
                    (cleared: true, year: null),
                  ),
                  child: const Text('Очистить'),
                ),
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Отмена'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickYearBuilt([FormFieldState<String>? field]) async {
    final raw = _yearController.text.trim();
    final result = await _showYearBuiltPicker(
      currentYear: int.tryParse(raw),
      canClear: raw.isNotEmpty,
      fallbackYear: _commissioningYear(_commissioningDateController.text),
    );
    if (!mounted || result == null) return;
    final nextText = result.cleared ? '' : '${result.year}';
    setState(() {
      _yearController.text = nextText;
    });
    field?.didChange(nextText);
  }

  Future<void> _pickCommissioningDate() async {
    final firstDate = DateTime(1900);
    final lastDate = DateTime(2100);
    DateTime initialDate = _parseCommissioningDate(
          _commissioningDateController.text,
        ) ??
        DateTime.now();
    if (initialDate.isBefore(firstDate)) initialDate = firstDate;
    if (initialDate.isAfter(lastDate)) initialDate = lastDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      locale: const Locale('ru'),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
              primary: AppTheme.accent(context),
            ),
          ),
          child: child!,
        );
      },
    );
    if (mounted && picked != null) {
      setState(() {
        _commissioningDateController.text = '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
    }
  }

  Widget _buildOperationDateHint({required bool isCompact}) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        _yearController,
        _commissioningDateController,
      ]),
      builder: (context, _) {
        final builtYear = int.tryParse(_yearController.text.trim());
        final commRaw = _commissioningDateController.text.trim();
        final commYear = _commissioningYear(commRaw);
        if (builtYear == null || commYear == null || commYear >= builtYear) {
          return const SizedBox.shrink();
        }
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final cs = Theme.of(context).colorScheme;
        final orange = AppTheme.orange(context);
        final iconColor =
            isDark ? const Color(0xFFFFB340) : const Color(0xFFB25000);
        final displayDate = _formatIsoDate(commRaw);

        return Padding(
          padding: EdgeInsets.fromLTRB(isCompact ? 12 : 54, 2, 12, 10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: orange.withAlpha(isDark ? 34 : 22),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: orange.withAlpha(isDark ? 110 : 95),
                width: 0.75,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: iconColor,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Проверьте даты: ввод в эксплуатацию ($displayDate) раньше года постройки ($builtYear).',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Числа по размещённому. Ошибку глушим: подсказки не критичны.
  Future<void> _loadComputed(int locationId) async {
    try {
      final response = await ref
          .read(dioProvider)
          .get('/locations/$locationId/computed-stats');
      if (!mounted) return;
      setState(() => _computed = (response.data as Map).cast<String, dynamic>());
    } catch (_) {
      // подсказок не будет
    }
  }

  /// Строка «по размещённым: N» с подстановкой по нажатию.
  ///
  /// Не подставляем молча: у дома, где помещения ещё не заведены, ноль
  /// затёр бы введённое оператором. Решение остаётся за ним.
  Widget _computedHint(String key, TextEditingController controller,
      {String? unit}) {
    final value = _computed?[key];
    if (value == null) return const SizedBox.shrink();
    final text = value is num
        ? (value % 1 == 0 ? value.toInt().toString() : value.toString())
        : value.toString();
    if (text.isEmpty || text == '0') return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final accent = AppTheme.accent(context);
    final accentText = isDark ? const Color(0xFF54A8FF) : accent;
    final green = AppTheme.green(context);
    final greenText = isDark ? green : const Color(0xFF1B7F3A);

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, textValue, _) {
        final same = textValue.text.trim() == text;
        return LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 420;
            final labelText = same
                ? 'Совпадает с размещённым ($text${unit ?? ''})'
                : 'По размещённым: $text${unit ?? ''}';
            final stackAction =
                !same && (constraints.maxWidth < 330 || labelText.length > 24);
            final applyButton = same
                ? null
                : Material(
                    color: accent.withAlpha(isDark ? 42 : 22),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setState(() => controller.text = text),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: accent.withAlpha(isDark ? 90 : 65),
                            width: 0.75,
                          ),
                        ),
                        child: Text(
                          'Подставить $text',
                          style: TextStyle(
                            color: accentText,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  );

            final labelRow = Row(
              children: [
                Icon(
                  same ? Icons.check_circle_rounded : Icons.calculate_rounded,
                  size: 15,
                  color: same ? greenText : accentText,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    labelText,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.25,
                      fontWeight: same ? FontWeight.w600 : FontWeight.w500,
                      color: same ? greenText : cs.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (applyButton != null && !stackAction) ...[
                  const SizedBox(width: 8),
                  applyButton,
                ],
              ],
            );

            return Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 12 : 54,
                0,
                compact ? 12 : 14,
                10,
              ),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: same
                      ? green.withAlpha(isDark ? 24 : 16)
                      : AppTheme.subtleFill(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: same
                        ? green.withAlpha(isDark ? 65 : 48)
                        : AppTheme.glassBorder(context),
                    width: 0.75,
                  ),
                ),
                child: stackAction && applyButton != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          labelRow,
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerRight,
                            child: applyButton,
                          ),
                        ],
                      )
                    : labelRow,
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _copyCoordinates() async {
    final lat = _latController.text.trim();
    final lng = _lngController.text.trim();
    if (lat.isEmpty || lng.isEmpty) return;
    final coords = '$lat, $lng';
    await Clipboard.setData(ClipboardData(text: coords));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Координаты скопированы: $coords'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _loadDocuments(int locationId, {String? change}) async {
    if (!_documentAccess || locationId != widget.initialLocation?.id) return;
    final request = ++_documentsRequest;
    bool current() => _documentAccess && request == _documentsRequest &&
        locationId == widget.initialLocation?.id;
    setState(() {
      _documentsLoading = true;
      _documentsFailed = false;
      if (change != null) _documentChange = change;
    });
    try {
      final resp = await _documentScope.dio.get('/house-documents/by-location/$locationId');
      if (!current()) return;
      final rows = List<Map<String, dynamic>>.from(resp.data as List);
      setState(() {
        _documents = rows;
        _documentsLoaded = true;
        _documentsLoading = false;
        _documentChange = null;
      });
    } catch (_) {
      if (!current()) return;
      setState(() {
        _documentsLoading = false;
        _documentsFailed = true;
      });
    }
  }

  Widget _documentStatus() {
    final refresh = _documentsLoaded || _documentChange != null;
    final message = _documentsLoading
        ? (refresh ? 'Обновляем список документов…' : 'Загружаем документы…')
        : (refresh ? 'Не удалось обновить список документов' : 'Не удалось загрузить список документов');
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(children: [
        if (_documentChange != null) Text(_documentChange!, textAlign: TextAlign.center),
        Text(message, textAlign: TextAlign.center),
        if (_documentsFailed)
          TextButton.icon(
            onPressed: () => _loadDocuments(widget.initialLocation!.id),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Обновить список'),
          ),
      ]),
    );
  }

  Future<void> _uploadDocument() async {
    if (!_mayUploadDocument || _isUploadingDoc) return;
    final locationId = widget.initialLocation?.id;
    if (locationId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Сначала сохраните дом, затем загрузите документ'),
          backgroundColor: AppTheme.orange(context),
        ),
      );
      return;
    }

    final file = await ref.read(houseDocumentPickerProvider)();
    if (file == null || !mounted || !_mayUploadDocument || locationId != widget.initialLocation?.id) return;
    if (file.bytes == null && (kIsWeb || file.path == null)) return;

    final dio = ref.read(dioProvider);
    final meta = await showHouseDocumentUploadDialog(
      context,
      dio,
      initialTitle: file.name,
    );
    if (meta == null || !_mayUploadDocument || locationId != widget.initialLocation?.id) return;

    setState(() => _isUploadingDoc = true);

    try {
      final formMap = <String, dynamic>{
        'location_id': locationId,
        'document_type': meta['document_type'] ?? 'other',
        'title': meta['title'] ?? file.name,
        'file': file.bytes != null
            ? MultipartFile.fromBytes(file.bytes!, filename: file.name)
            : await MultipartFile.fromFile(file.path!, filename: file.name),
      };
      if ((meta['description'] ?? '').isNotEmpty) {
        formMap['description'] = meta['description'];
      }
      if (!_mayUploadDocument || locationId != widget.initialLocation?.id) return;
      final formData = FormData.fromMap(formMap);
      final saved = await dio.post('/house-documents/upload', data: formData);
      if (mounted && _documentAccess && locationId == widget.initialLocation?.id) {
        final message = saved.extra['offline_queued'] == true
            ? 'Документ сохранён и будет отправлен при появлении связи'
            : 'Документ загружен';
        _loadDocuments(locationId, change: message);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: AppTheme.green(context),
          ),
        );
      }
    } catch (e) {
      if (mounted && _documentAccess) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorMessageMapper.map(e)),
            backgroundColor: AppTheme.red(context),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingDoc = false);
    }
  }

  Future<void> _confirmAndDeleteDocument(Map<String, dynamic> doc) async {
    final docId = doc['id'];
    if (docId is! int || !_mayDeleteDocument || _deletingDocument != null) return;
    final docName = (doc['title'] ?? doc['filename'] ?? 'Документ').toString();
    final confirmed = await showIosConfirmDialog(
      context,
      title: 'Удалить документ?',
      message: 'Документ «$docName» будет удалён без возможности восстановления.',
      cancelLabel: 'Отмена',
      confirmLabel: 'Удалить',
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !_mayDeleteDocument || _deletingDocument != null ||
        !_documents.any((row) => row['id'] == docId)) {
      return;
    }
    await _deleteDocument(docId);
  }

  Future<void> _deleteDocument(int docId) async {
    final locId = widget.initialLocation?.id;
    if (locId == null || !_mayDeleteDocument) return;
    setState(() => _deletingDocument = docId);
    try {
      final result = await _documentScope.dio.delete('/house-documents/$docId');
      if (mounted && _documentAccess && locId == widget.initialLocation?.id) {
        final message = result.extra['offline_queued'] == true
            ? 'Удаление будет отправлено при появлении связи'
            : 'Документ удалён';
        // Never offer a second DELETE when only the follow-up GET failed.
        _documents = _documents.where((row) => row['id'] != docId).toList();
        _loadDocuments(locId, change: message);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: AppTheme.green(context),
          ),
        );
      }
    } catch (e) {
      if (mounted && _documentAccess) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorMessageMapper.map(e)),
            backgroundColor: AppTheme.red(context),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _deletingDocument = null);
    }
  }

  @override
  void dispose() {
    _conflictCtrl?.dispose();
    for (final controller in [_gisOktmoController, _gisUndergroundController]) {
      controller.removeListener(_onGisFieldChanged);
    }
    for (final controller in [_fiasHouseController, _fiasAOController]) {
      controller.removeListener(_onFiasFieldChanged);
    }
    for (final controller in _allControllers) {
      controller.removeListener(_syncDirtyState);
    }
    _dirtyNotifier.dispose();
    _nameController.dispose();
    _notesController.dispose();
    _floorsController.dispose();
    _residentsController.dispose();
    _areaController.dispose();
    _yearController.dispose();
    _roomsController.dispose();
    _latController.dispose();
    _lngController.dispose();
    _fiasHouseController.dispose();
    _fiasAOController.dispose();
    _cadastralController.dispose();
    _gisOktmoController.dispose();
    _gisStateController.dispose();
    _gisLifecycleController.dispose();
    _gisUndergroundController.dispose();
    _gisTimezoneController.dispose();
    _gisHostelTypeController.dispose();
    _commissioningDateController.dispose();
    // _entrancesController не освобождался — утечка, видная только при
    // многократном открытии карточки. Заодно и новые поля.
    _entrancesController.dispose();
    _nonlivingCountController.dispose();
    _nonlivingAreaController.dispose();
    _heatLoadHeatingController.dispose();
    _heatLoadDhwController.dispose();
    super.dispose();
  }

  void _showField(int tab, BuildContext field) {
    if (_activeTab != tab) setState(() => _activeTab = tab);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && field.mounted) {
        Scrollable.ensureVisible(field, alignment: 0.3);
      }
    });
  }

  Future<SavedLocationResponse?> _createHouse(SavedLocationCreate location) async {
    if (!_maySave) return null;
    final service = ref.read(locationServiceProvider);
    try {
      return await service.createSavedLocation(location);
    } on DioException catch (error) {
      final data = error.response?.data;
      final detail = data is Map ? data['detail'] : null;
      if (error.response?.statusCode != 400 ||
          detail is! Map ||
          detail['code'] != 'location_unassigned') {
        rethrow;
      }
      if (!mounted || !_maySave) return null;
      final offBalance = ref.read(currentOrganizationFunctionProvider).isRsoOnly &&
          location.boilerHouseId == null;
      final reason = ErrorMessageMapper.map(error);
      setState(() => _isSaving = false);
      final confirmed = await showIosConfirmDialog(
        context,
        title: 'Сохранить дом без привязки?',
        message: offBalance
            ? '$reason\n\nБез котельной дом попадёт в раздел «Снятые с баланса».'
            : reason,
        cancelLabel: 'Уточнить адрес',
        confirmLabel: 'Сохранить без привязки',
        barrierDismissible: false,
      );
      if (!mounted || !_maySave) return null;
      if (!confirmed) {
        _showField(0, _addressKey.currentContext!);
        return null;
      }
      // Подтверждение относится только к текущей попытке и её данным.
      setState(() => _isSaving = true);
      return service.createSavedLocation(location, allowUnassigned: true);
    }
  }

  Future<void> _save() async {
    if (!mounted || _isSaving) return;
    if (!_maySave) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Нет прав на сохранение дома')),
      );
      return;
    }
    final invalid = _formKey.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      final first = invalid.first;
      final input = first.widget;
      final gis = input is TextFormField && [
        _fiasHouseController,
        _fiasAOController,
        _gisOktmoController,
        _gisUndergroundController,
      ].contains(input.controller);
      _showField(gis ? 1 : 0, first.context);
      return;
    }

    final source = widget.initialLocation;
    final target = _copySource;
    bool current() => _maySave && source?.id == widget.initialLocation?.id &&
        target?.id == _copySourceId;
    if (source != null && target != null) {
      // Подтверждение объединения относится к конкретной паре записей.
      final confirmed = await showIosConfirmDialog(
        context,
        title: 'Объединить дома?',
        message: 'Счета и тарифы дома «${source.name}» (№ ${source.id}) '
            'перейдут в «${target.name}» (№ ${target.id}). '
            'Исходный дом № ${source.id} будет удалён.',
        confirmLabel: 'Объединить',
        isDestructive: true,
        icon: Icons.warning_amber_rounded,
      );
      if (!confirmed || !current()) return;
    }
    setState(() => _isSaving = true);

    try {
      final isEditing = widget.initialLocation != null;
      final latitude = parseGisDecimal(_latController.text)!;
      final longitude = parseGisDecimal(_lngController.text)!;
      final legacySelection = _localCompanyChanged &&
          !isLocalCompany(_selectedManagementCompanyId ?? '') &&
          ref.read(permissionStateProvider).allowsAction(PermissionKey.managementCompanyRead) &&
          (ref.read(registryMapProvider)?.revision ?? 0) == 0
          ? _selectedManagementCompanyId : null;
      final mergedAdditionalData = _buildMergedAdditionalData();
      dynamic result;

      if (source != null && target != null) {
        // EDIT + «Копировать из»: MERGE.
        // source = текущий дом (будет удалён)
        // target = дом из справочника (останется)
        // Сначала обновляем target данными из формы,
        // затем merge переносит ЛС/тарифы и удаляет source.
        final update = SavedLocationUpdate(
          clearHouseKind: _clearHouseKind,
          name: _nameController.text,
          latitude: latitude,
          longitude: longitude,
          boilerHouseId: widget.boilerHouseId == 0 ? null : widget.boilerHouseId,
          floors: int.tryParse(_floorsController.text),
          residentsCount: int.tryParse(_residentsController.text),
          totalArea: parseGisDecimal(_areaController.text),
          yearBuilt: int.tryParse(_yearController.text),
          rooms: int.tryParse(_roomsController.text),
          providesHeating: _providesHeating,
          providesHotWater: _providesHotWater,
          heatLoadHeatingGcalH:
              double.tryParse(_heatLoadHeatingController.text.replaceAll(',', '.')),
          heatLoadDhwGcalH:
              double.tryParse(_heatLoadDhwController.text.replaceAll(',', '.')),
          fiasHouseGuid: _fiasHouseController.text.isNotEmpty ? _fiasHouseController.text : null,
          fiasAOGuid: _fiasAOController.text.isNotEmpty ? _fiasAOController.text : null,
          managementCompanyId: legacySelection,
          cadastralNumber: _cadastralController.text.isNotEmpty ? _cadastralController.text : null,
          commissioningDate: _commissioningDateController.text.isNotEmpty ? _commissioningDateController.text : null,
          stoveType: _stoveType,
          housingType: _housingType,
          entrancesCount: int.tryParse(_entrancesController.text),
          nonlivingCount: int.tryParse(_nonlivingCountController.text),
          nonlivingArea: double.tryParse(
              _nonlivingAreaController.text.replaceAll(',', '.')),
          gisOktmo: _textOrNull(_gisOktmoController),
          gisState: _textOrNull(_gisStateController),
          gisLifecycleStage: _textOrNull(_gisLifecycleController),
          undergroundFloors: int.tryParse(_gisUndergroundController.text),
          gisTimezone: _textOrNull(_gisTimezoneController),
          gisCulturalHeritage: _gisCulturalHeritage,
          gisFederalProperty: _gisFederalProperty,
          gisMunicipalProperty: _gisMunicipalProperty,
          gisHostelType: _textOrNull(_gisHostelTypeController),
          gisStatus: _gisStatus,
          gisHouseKind: _selectedHouseKind.gisCode,
          additionalData: mergedAdditionalData,
        );
        // Обновляем target (дом справочника) данными из формы.
        await ref.read(locationServiceProvider).updateSavedLocation(
          target.id, update,
          ifUnmodifiedSince: _copySourceVersion,
        );
        if (!current()) {
          if (mounted && _documentAccess) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Адрес обновлён. Объединение отменено, проверьте доступ и подключение.'),
            ));
          }
          return;
        }
        // Merge: переносим ЛС/тарифы из source в target, удаляем source.
        final mergeResult = await ref.read(locationServiceProvider).mergeLocations(
          sourceId: source.id,
          targetId: target.id,
          deviceId: 'merge-${DateTime.now().millisecondsSinceEpoch}',
        );
        if (!current()) return;
        // Возвращаем target как результат — карта покажет его.
        result = await ref.read(locationServiceProvider).getSavedLocation(target.id);

        if (mounted) {
          final moved = mergeResult['accounts_moved'] ?? 0;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Дома объединены. ЛС: $moved, старый дом удалён.',
              ),
              backgroundColor: AppTheme.green(context),
              duration: const Duration(seconds: 4),
            ),
          );
        }
      } else if (isEditing) {
        final update = SavedLocationUpdate(
          clearHouseKind: _clearHouseKind,
          name: _nameController.text,
          latitude: latitude,
          longitude: longitude,
          boilerHouseId: widget.boilerHouseId == 0 ? null : widget.boilerHouseId,
          floors: int.tryParse(_floorsController.text),
          residentsCount: int.tryParse(_residentsController.text),
          totalArea: parseGisDecimal(_areaController.text),
          yearBuilt: int.tryParse(_yearController.text),
          rooms: int.tryParse(_roomsController.text),
          providesHeating: _providesHeating,
          providesHotWater: _providesHotWater,
          heatLoadHeatingGcalH:
              double.tryParse(_heatLoadHeatingController.text.replaceAll(',', '.')),
          heatLoadDhwGcalH:
              double.tryParse(_heatLoadDhwController.text.replaceAll(',', '.')),
          fiasHouseGuid: _fiasHouseController.text.isNotEmpty ? _fiasHouseController.text : null,
          fiasAOGuid: _fiasAOController.text.isNotEmpty ? _fiasAOController.text : null,
          managementCompanyId: legacySelection,
          cadastralNumber: _cadastralController.text.isNotEmpty ? _cadastralController.text : null,
          commissioningDate: _commissioningDateController.text.isNotEmpty ? _commissioningDateController.text : null,
          stoveType: _stoveType,
          housingType: _housingType,
          entrancesCount: int.tryParse(_entrancesController.text),
          nonlivingCount: int.tryParse(_nonlivingCountController.text),
          nonlivingArea: double.tryParse(
              _nonlivingAreaController.text.replaceAll(',', '.')),
          gisOktmo: _textOrNull(_gisOktmoController),
          gisState: _textOrNull(_gisStateController),
          gisLifecycleStage: _textOrNull(_gisLifecycleController),
          undergroundFloors: int.tryParse(_gisUndergroundController.text),
          gisTimezone: _textOrNull(_gisTimezoneController),
          gisCulturalHeritage: _gisCulturalHeritage,
          gisFederalProperty: _gisFederalProperty,
          gisMunicipalProperty: _gisMunicipalProperty,
          gisHostelType: _textOrNull(_gisHostelTypeController),
          gisStatus: _gisStatus,
          gisHouseKind: _selectedHouseKind.gisCode,
          additionalData: mergedAdditionalData,
          isOffBalance: _isOffBalance != (widget.initialLocation?.isOffBalance ?? false)
              ? _isOffBalance
              : null,
        );
        final outcome = await offlineAwareWrite(
          preferQueue: true,
          isOffline: ref.read(isOfflineProvider),
          canEditOffline: ref.read(canEditOfflineProvider),
          online: () async => result = await ref
              .read(locationServiceProvider)
              .updateSavedLocation(
                widget.initialLocation!.id,
                update,
                ifUnmodifiedSince: _conflictCtrl?.baseVersion,
              ),
          offline: () async {
            if (!_maySave) throw const OfflineWriteNotPermitted();
            result = await _saveEditOffline(update);
          },
        );
        // Локальная правка и подтверждённая возвращают один тип дома.
        // Только здесь известен результат отправки, в том числе при наличии сети.
        if (mounted && _documentAccess) {
          if (outcome == WriteOutcome.queued) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: const Text(offlineSavedMessage), backgroundColor: AppTheme.orange(context)),
            );
          } else if (widget.showEditConfirmation) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Дом успешно обновлен')),
            );
          }
        }
      } else if (_copySourceId != null) {
        // «Копировать из» — НЕ создаём новый дом, а привязываем
        // существующий к котельной. Тот же ID, те же ЛС и тарифы.
        // Обновляем boiler_house_id + координаты с карты + изменённые поля.
        final update = SavedLocationUpdate(
          clearHouseKind: _clearHouseKind,
          name: _nameController.text,
          latitude: latitude,
          longitude: longitude,
          boilerHouseId: widget.boilerHouseId == 0 ? null : widget.boilerHouseId,
          floors: int.tryParse(_floorsController.text),
          residentsCount: int.tryParse(_residentsController.text),
          totalArea: parseGisDecimal(_areaController.text),
          yearBuilt: int.tryParse(_yearController.text),
          rooms: int.tryParse(_roomsController.text),
          providesHeating: _providesHeating,
          providesHotWater: _providesHotWater,
          heatLoadHeatingGcalH:
              double.tryParse(_heatLoadHeatingController.text.replaceAll(',', '.')),
          heatLoadDhwGcalH:
              double.tryParse(_heatLoadDhwController.text.replaceAll(',', '.')),
          fiasHouseGuid: _fiasHouseController.text.isNotEmpty ? _fiasHouseController.text : null,
          fiasAOGuid: _fiasAOController.text.isNotEmpty ? _fiasAOController.text : null,
          managementCompanyId: legacySelection,
          cadastralNumber: _cadastralController.text.isNotEmpty ? _cadastralController.text : null,
          commissioningDate: _commissioningDateController.text.isNotEmpty ? _commissioningDateController.text : null,
          stoveType: _stoveType,
          housingType: _housingType,
          entrancesCount: int.tryParse(_entrancesController.text),
          nonlivingCount: int.tryParse(_nonlivingCountController.text),
          nonlivingArea: double.tryParse(
              _nonlivingAreaController.text.replaceAll(',', '.')),
          gisOktmo: _textOrNull(_gisOktmoController),
          gisState: _textOrNull(_gisStateController),
          gisLifecycleStage: _textOrNull(_gisLifecycleController),
          undergroundFloors: int.tryParse(_gisUndergroundController.text),
          gisTimezone: _textOrNull(_gisTimezoneController),
          gisCulturalHeritage: _gisCulturalHeritage,
          gisFederalProperty: _gisFederalProperty,
          gisMunicipalProperty: _gisMunicipalProperty,
          gisHostelType: _textOrNull(_gisHostelTypeController),
          gisStatus: _gisStatus,
          gisHouseKind: _selectedHouseKind.gisCode,
          additionalData: mergedAdditionalData,
        );
        result = await ref.read(locationServiceProvider).updateSavedLocation(
          _copySourceId!, update,
          ifUnmodifiedSince: _copySourceVersion,
        );
      } else {
        final location = SavedLocationCreate(
          name: _nameController.text.trim(),
          latitude: latitude,
          longitude: longitude,
          boilerHouseId: widget.boilerHouseId == 0 ? null : widget.boilerHouseId,
          floors: int.tryParse(_floorsController.text),
          residentsCount: int.tryParse(_residentsController.text),
          totalArea: parseGisDecimal(_areaController.text),
          yearBuilt: int.tryParse(_yearController.text),
          rooms: int.tryParse(_roomsController.text),
          providesHeating: _providesHeating,
          providesHotWater: _providesHotWater,
          heatLoadHeatingGcalH:
              double.tryParse(_heatLoadHeatingController.text.replaceAll(',', '.')),
          heatLoadDhwGcalH:
              double.tryParse(_heatLoadDhwController.text.replaceAll(',', '.')),
          fiasHouseGuid: _fiasHouseController.text.isNotEmpty ? _fiasHouseController.text : null,
          fiasAOGuid: _fiasAOController.text.isNotEmpty ? _fiasAOController.text : null,
          managementCompanyId: legacySelection,
          cadastralNumber: _cadastralController.text.isNotEmpty ? _cadastralController.text : null,
          commissioningDate: _commissioningDateController.text.isNotEmpty ? _commissioningDateController.text : null,
          stoveType: _stoveType,
          housingType: _housingType,
          entrancesCount: int.tryParse(_entrancesController.text),
          nonlivingCount: int.tryParse(_nonlivingCountController.text),
          nonlivingArea: double.tryParse(
              _nonlivingAreaController.text.replaceAll(',', '.')),
          gisOktmo: _textOrNull(_gisOktmoController),
          gisState: _textOrNull(_gisStateController),
          gisLifecycleStage: _textOrNull(_gisLifecycleController),
          undergroundFloors: int.tryParse(_gisUndergroundController.text),
          gisTimezone: _textOrNull(_gisTimezoneController),
          gisCulturalHeritage: _gisCulturalHeritage,
          gisFederalProperty: _gisFederalProperty,
          gisMunicipalProperty: _gisMunicipalProperty,
          gisHostelType: _textOrNull(_gisHostelTypeController),
          gisStatus: _gisStatus,
          gisHouseKind: _selectedHouseKind.gisCode,
          additionalData: mergedAdditionalData,
          isOffBalance: _isOffBalance ? true : null,
        );
        result = await _createHouse(location);
        if (result == null) return;
      }

      if (mounted && _documentAccess) {
        Navigator.of(context).pop(result);
      }
    } catch (e) {
      if (!_documentAccess) return;
      if (_conflictCtrl?.handleHttpConflict(e) == true) {
        return;
      }
      if (mounted) {
        // На карте SnackBar скрыт за формой. Завершаем сохранение сразу,
        // чтобы индикатор загрузки не крутился за сообщением.
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            scrollable: true,
            title: const Text('Не удалось сохранить дом'),
            content: Text(houseActionError(e)),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Вернуться к форме'),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  /// OFFLINE: правка дома в очередь + сразу в локальную БД, чтобы карта и
  /// карточка показывали новое. Возвращает дом с применённой правкой.
  Future<SavedLocationResponse> _saveEditOffline(SavedLocationUpdate update) async {
    final initial = widget.initialLocation!;
    final syncRepo = ref.read(syncRepositoryProvider);
    final payload = update.toJson();
    final merged = {
      ...initial.toJson(),
      ...payload,
      'photos': initial.photos?.map((photo) => photo.toJson()).toList(),
      'accounts': initial.accounts?.map((account) => account.toJson()).toList(),
    };
    // В ответе сервера id УК — строка, в правке — число.
    final mc = merged['management_company_id'];
    if (mc != null && mc is! String) merged['management_company_id'] = '$mc';
    final local = SavedLocationResponse.fromJson(merged);
    await syncRepo.saveLocationEditOffline(
      local: local,
      payload: payload,
      baseVersion: _conflictCtrl?.baseVersion ?? initial.updatedAt,
    );
    return local;
  }

  Future<void> _selectManagementCompany() async {
    final session = TenantService.sessionGeneration;
    bool available() => mounted && session == TenantService.sessionGeneration &&
        (ref.read(registryMapProvider)?.revision ?? 0) == 0 &&
        ref.read(permissionStateProvider).allowsAction(PermissionKey.managementCompanyRead);
    if (!available()) return;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => const ManagementCompanySelectionDialog(),
    );

    if (result == null || !available()) return;
    final id = result['id']?.toString().trim() ?? '';
    if (id.isEmpty || isLocalCompany(id)) return;
    setState(() {
      _localCompanyChanged = true;
      _selectedManagementCompanyId = id;
      _selectedManagementCompanyName = result['name']?.toString();
    });
  }

  Future<void> _selectFromDatabase() async {
    if (_isSaving || !_mayCopy) return;
    // Показываем только справочник (дома без котельной).
    // «Копировать из» = «из справочника в объект котельной».
    final result = await showDialog<SavedLocationResponse>(
      context: context,
      builder: (context) => const HouseSelectionDialog(unassignedOnly: true),
    );

    if (result == null || !_mayCopy || _isSaving || result.id == widget.initialLocation?.id) return;

    setState(() {
      // Привязываем существующий адрес, сохраняя его ID и лицевые счета.
      _copySource = result;
      _houseData = result.additionalData;
      _notesController.text = _notesOf(_houseData);
      _registryNumber = result.gisUniqueNumber;
      _storedHouseKind = resolveHouseBuildingKind(result);
      _selectedHouseKind = _storedHouseKind;
      _nameController.text = result.name;
      _areaController.text = result.totalArea?.toString() ?? '';
      _floorsController.text = result.floors?.toString() ?? '';
      _yearController.text = result.yearBuilt?.toString() ?? '';
      _roomsController.text = result.rooms?.toString() ?? '';
      _residentsController.text = result.residentsCount?.toString() ?? '';
      _providesHeating = result.providesHeating ?? false;
      _providesHotWater = result.providesHotWater ?? false;
      // Только предварительный показ. При привязке сервер сам снимает
      // автоматическое ограничение, остальные причины остаются.
      _isOffBalance = houseBalance(
        isRsoOnly: ref.read(currentOrganizationFunctionProvider).isRsoOnly,
        boilerHouseId: widget.boilerHouseId,
        isOffBalance: result.isOffBalance,
        manual: result.offBalanceManual,
        reason: result.offBalanceReason,
        since: result.offBalanceSince,
      ).off;
      _selectedManagementCompanyId = result.managementCompanyId;
      _selectedManagementCompanyName = result.managementCompanyName;
      _entrancesController.text = result.entrancesCount?.toString() ?? '';
      _nonlivingCountController.text = result.nonlivingCount?.toString() ?? '';
      _nonlivingAreaController.text = result.nonlivingArea?.toString() ?? '';
      _heatLoadHeatingController.text = result.heatLoadHeatingGcalH?.toString() ?? '';
      _heatLoadDhwController.text = result.heatLoadDhwGcalH?.toString() ?? '';
      _stoveType = result.stoveType;
      _housingType = result.housingType;
      _commissioningDateController.text = result.commissioningDate ?? '';

      // ФИАС, кадастровый, ОКТМО — копируем
      _fiasHouseController.text = result.fiasHouseGuid ?? '';
      _fiasAOController.text = result.fiasAOGuid ?? '';
      _cadastralController.text = result.cadastralNumber ?? '';
      _gisOktmoController.text = result.gisOktmo ?? '';
      _gisTimezoneController.text = result.gisTimezone ?? '';

      // ГИС-характеристики
      _gisStateController.text = result.gisState ?? '';
      _gisLifecycleController.text = result.gisLifecycleStage ?? '';
      _gisUndergroundController.text = result.undergroundFloors?.toString() ?? '';
      _gisHostelTypeController.text = result.gisHostelType ?? '';
      _gisCulturalHeritage = result.gisCulturalHeritage;
      _gisFederalProperty = result.gisFederalProperty;
      _gisMunicipalProperty = result.gisMunicipalProperty;

      // Координаты НЕ копируем — берём точку долгого нажатия на карте.
      // У всех домов из ГИС координаты одинаковые (в шаблонах ГИС
      // координат нет), и копирование сложило бы их в одну точку.
      // Оставляем те, что уже стоят (из widget.position).
    });

    if (!mounted) return;

    if (result.accountsCount != null && result.accountsCount! > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Данные скопированы. У дома ${result.accountsCount} ЛС — '
            'дом будет привязан к котельной после сохранения.',
          ),
          duration: const Duration(seconds: 5),
          backgroundColor: AppTheme.orange(context),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Данные скопированы из справочника. Координаты взяты '
            'из точки на карте.',
          ),
          duration: Duration(seconds: 4),
        ),
      );
    }
  }

  /// Состояние всех полей одной строкой — для сравнения при выходе.
  ///
  /// Строкой, а не поэлементно: полей больше тридцати, и перечислять их
  /// в проверке пришлось бы дважды — в снимке и в сравнении.
  String _snapshot() => [
        _nameController.text,
        _notesController.text,
        _floorsController.text,
        _residentsController.text,
        _areaController.text,
        _yearController.text,
        _roomsController.text,
        _latController.text,
        _lngController.text,
        _fiasHouseController.text,
        _fiasAOController.text,
        _cadastralController.text,
        _commissioningDateController.text,
        _entrancesController.text,
        _nonlivingCountController.text,
        _nonlivingAreaController.text,
        _heatLoadHeatingController.text,
        _heatLoadDhwController.text,
        _gisOktmoController.text,
        _gisStateController.text,
        _gisLifecycleController.text,
        _gisUndergroundController.text,
        _gisTimezoneController.text,
        _gisHostelTypeController.text,
        '$_gisCulturalHeritage',
        '$_gisFederalProperty',
        '$_gisMunicipalProperty',
        '$_gisStatus',
        '$_stoveType',
        '$_housingType',
        _selectedHouseKind.additionalDataKey,
        '$_providesHeating',
        '$_providesHotWater',
        '$_isOffBalance',
        '$_selectedManagementCompanyId',
      ].join('\u0001');

  Map<String, dynamic>? _withNotes(Map<String, dynamic>? data) {
    final text = _notesController.text;
    final previous = _notesOf(data);
    if (text == previous || (previous.isEmpty && text.trim().isEmpty)) {
      return data;
    }
    // При отсутствии ключа старый текст сохраняется на сервере.
    // Явная пустая строка означает, что пользователь очистил поле.
    return {...?data, 'notes': text.trim()};
  }

  Map<String, dynamic>? _buildMergedAdditionalData() {
    final initial = _copySource ?? widget.initialLocation;
    final merged = buildingDataForForm(
      initialData: _houseData,
      serverData: _copySource == null ? _conflictCtrl?.lastServerData : null,
      incoming: widget.initialAdditionalData,
      initialCenter: initial == null ? null : LatLng(initial.latitude, initial.longitude),
      latitude: double.tryParse(_latController.text.trim().replaceAll(',', '.')),
      longitude: double.tryParse(_lngController.text.trim().replaceAll(',', '.')),
      initialFloors: initial?.floors ?? widget.initialFloors,
      floors: int.tryParse(_floorsController.text),
    );
    if (_selectedHouseKind != HouseBuildingKind.unknown) {
      merged[kHouseBuildingKindKey] = _selectedHouseKind.additionalDataKey;
    } else if (_clearHouseKind || widget.initialAdditionalData != null) {
      merged.remove(kHouseBuildingKindKey);
    }

    // Пустой объект удаляет последний ключ при явном сбросе типа.
    return _withNotes(merged.isEmpty && !_clearHouseKind ? null : merged);
  }

  Widget _buildHouseKindRow() => _buildActionRow(
    switch (_selectedHouseKind) {
      HouseBuildingKind.mkd => Icons.apartment_rounded,
      HouseBuildingKind.privateHouse => Icons.cottage_rounded,
      HouseBuildingKind.block => Icons.holiday_village_rounded,
      HouseBuildingKind.unknown => Icons.home_outlined,
    },
    AppTheme.accent(context),
    'Тип дома',
    _selectedHouseKind.label,
    isEmpty: _selectedHouseKind == HouseBuildingKind.unknown,
    onTap: _pickHouseKind,
  );

  Future<void> _pickHouseKind() async {
    final code = await _pickOne(
      title: 'Тип дома',
      current: _selectedHouseKind.gisCode ?? '',
      emptyLabel: HouseBuildingKind.unknown.label,
      options: [
        for (final kind in HouseBuildingKind.values)
          if (kind.gisCode != null) _Option(kind.gisCode!, kind.label),
      ],
    );
    if (!mounted || code == null) return;
    setState(() => _selectedHouseKind = HouseBuildingKind.fromGis(code));
    _syncDirtyState();
  }

  /// Есть ли несохранённые изменения.
  bool get _isDirty => _snapshot() != _initialSnapshot;

  void _syncDirtyState() {
    final dirty = _isDirty;
    if (_dirtyNotifier.value != dirty) {
      _dirtyNotifier.value = dirty;
    }
  }

  bool _computeHasGisIssues() =>
      gisGuidError(_fiasHouseController.text) != null ||
      gisGuidError(_fiasAOController.text) != null ||
      gisOktmoError(_gisOktmoController.text) != null ||
      gisIntError(_gisUndergroundController.text, maxDigits: 2) != null;

  void _onFiasFieldChanged() {
    final hasIssues = _computeHasGisIssues();
    if (hasIssues != _lastHasGisIssues) {
      _lastHasGisIssues = hasIssues;
      if (mounted) setState(() {});
    }
  }

  /// Подтверждение выхода, если что-то введено или изменено.
  Future<bool> _confirmLeave() async {
    if (!_isDirty) return true;
    final isEdit = widget.initialLocation != null;
    return showIosConfirmDialog(
      context,
      title: 'Выйти без сохранения?',
      message: isEdit
          ? 'Изменения дома не сохранятся.'
          : 'Дом не будет добавлен.',
      cancelLabel: 'Продолжить правку',
      confirmLabel: 'Выйти',
      isDestructive: true,
      barrierDismissible: false,
      icon: Icons.warning_amber_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    return PopScope(
      // Тап по фону и кнопка «назад» больше не выбрасывают введённое
      // молча: раньше случайное касание мимо карточки закрывало форму
      // вместе со всеми правками.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        // Navigator берём ДО await: после него этот context может быть
        // уже не действителен, а проверка `mounted` относится к State,
        // а не к нему.
        final navigator = Navigator.of(context);
        if (await _confirmLeave()) navigator.pop();
      },
      child: _buildDialog(context, screenHeight),
    );
  }

  Widget _buildDialog(BuildContext context, double screenHeight) {
    final accent = AppTheme.accent(context);
    final accentText = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF54A8FF)
        : accent;
    final orange = AppTheme.orange(context);
    final green = AppTheme.green(context);
    final red = AppTheme.red(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompact = screenWidth < 480;
    final isVeryNarrow = screenWidth < 400;
    final isNarrow320 = screenWidth < 360;
    final tabPadding = EdgeInsets.fromLTRB(
      isNarrow320 ? 10 : (isCompact ? 12 : 20),
      4,
      isNarrow320 ? 10 : (isCompact ? 12 : 20),
      36,
    );
    final hasGisIssues = _computeHasGisIssues();
    final mode = ref.watch(currentOrganizationFunctionProvider);
    final hasRso = mode.hasRso;
    final needsBoiler = mode.isRsoOnly && widget.boilerHouseId == 0 && widget.initialLocation == null;
    final perms = ref.watch(permissionStateProvider);
    final sameSession = ref.watch(billingReadScopeProvider) == _documentScope;
    final actions = sameSession ? ref.watch(houseActionsProvider) : noHouseActions;
    final canChooseHouse = (!hasRso || widget.boilerHouseId != 0) && _canCopy(actions, perms);
    final assigning = hasRso && _copySourceId != null;

    return IosDialogShell(
      maxWidth: 740,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 16,
        vertical: isCompact ? 12 : 24,
      ),
      child: Column(
        children: [
          _buildHeader(isCompact: isCompact, isNarrow: isNarrow320, canSave: _canSave(actions, perms)),
          Padding(
            padding: EdgeInsets.fromLTRB(
              isNarrow320 ? 10 : (isCompact ? 12 : 16),
              0,
              isNarrow320 ? 10 : (isCompact ? 12 : 16),
              12,
            ),
            child: IosSegmentedControl<int>(
              segments: {
                0: 'Основное',
                1: hasGisIssues
                    ? 'ГИС · ошибка'
                    : 'ГИС ($_gisFilledCount/$_gisTotalCount)',
                2: sameSession && _documents.isNotEmpty
                    ? 'Файлы (${_documents.length})'
                    : (isVeryNarrow ? 'Файлы' : 'Файлы и работы'),
              },
              selected: _activeTab,
              onChanged: (tab) => setState(() => _activeTab = tab),
            ),
          ),
          Divider(height: 0.75, thickness: 0.75, color: AppTheme.glassBorder(context)),
          if (_conflictCtrl != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: LiveConflictBanner(
                controller: _conflictCtrl!,
                entityLabel: 'Карточка дома',
                onCloseDeleted: () => Navigator.of(context).pop(),
              ),
            ),
          Expanded(
            child: Form(
              key: _formKey,
              child: IndexedStack(
                index: _activeTab,
                children: [
                  // ═══ ВКЛАДКА 0: ОСНОВНОЕ ═══
                  SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: tabPadding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _SectionHeader('Основная информация'),
                        _buildSection([
                          _buildInputRow(
                            Icons.apartment_rounded,
                            accent,
                            'Название / адрес',
                            _nameController,
                            key: _addressKey,
                            validator: (v) => (v ?? '').trim().isEmpty
                                ? 'Укажите название или адрес дома'
                                : null,
                            hint: 'ул. Ленина, д. 1',
                            stacked: true,
                            maxLines: 2,
                            textCapitalization: TextCapitalization.sentences,
                          ),
                          if (canChooseHouse) ...[
                            _buildDivider(),
                            _buildActionRow(
                              Icons.copy_rounded,
                              AppTheme.systemIndigo,
                              'Копировать из базы',
                              _copySourceId != null ? 'Выбран источник' : 'Выбрать дом',
                              isEmpty: _copySourceId == null,
                              onTap: _selectFromDatabase,
                            ),
                          ],
                          if (perms.hasPermission(_writePermission)) ...[
                            _buildDivider(),
                            _buildNotesField(),
                          ],
                        ]),

                        const _SectionHeader('Услуги и управление'),
                        _buildSection([
                          if (hasRso) ...[
                            _buildSwitchRow(Icons.water_drop_rounded, accent, 'Поставляется ГВС', _providesHotWater, (v) => setState(() => _providesHotWater = v)),
                            _buildDivider(),
                            _buildSwitchRow(Icons.local_fire_department_rounded, orange, 'Поставляется отопление', _providesHeating, (v) => setState(() => _providesHeating = v)),
                            _buildDivider(),
                            _buildInputRow(
                              Icons.whatshot_rounded,
                              orange,
                              'Нагрузка отопления, Гкал/ч',
                              _heatLoadHeatingController,
                              validator: _heatLoadError,
                              hint: '—',
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            ),
                            _buildDivider(),
                            _buildInputRow(
                              Icons.hot_tub_rounded,
                              accent,
                              'Нагрузка ГВС, Гкал/ч',
                              _heatLoadDhwController,
                              validator: _heatLoadError,
                              hint: '—',
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            ),
                            _buildDivider(),
                          ],
                          _buildSwitchRow(
                            Icons.domain_disabled_rounded,
                            orange,
                            'Дом снят с баланса',
                            needsBoiler || _isOffBalance,
                            needsBoiler || assigning ? null : (v) => setState(() => _isOffBalance = v),
                            subtitle: needsBoiler
                                ? 'Без котельной дом попадёт в «Снятые с баланса». Там можно назначить котельную.'
                                : assigning
                                    ? _isOffBalance
                                        ? 'Дом останется снятым с баланса после привязки.'
                                        : 'После привязки дом будет на балансе.'
                                    : 'Исключить из главного экрана, ПД, ЛС, отчётов и ГИС ЖКХ',
                          ),
                          _buildDivider(),
                          if (widget.initialLocation case final location?)
                            HouseManagement(location, collapsible: false)
                          else if ((ref.watch(registryMapProvider)?.revision ?? 0) > 0)
                            const Padding(
                              padding: EdgeInsets.all(14),
                              child: Text('Управляющая организация определится по адресу из общего реестра. После сохранения проверьте привязку в карточке.'),
                            )
                          else if (ref.watch(permissionStateProvider).allowsAction(PermissionKey.managementCompanyRead))
                            _buildActionRow(
                              Icons.business_center_rounded,
                              green,
                              'Локальная УК / УО',
                              _selectedManagementCompanyName ?? 'Не выбрано',
                              isEmpty: _selectedManagementCompanyName == null,
                              onTap: _selectManagementCompany,
                            ),
                          _buildDivider(),
                          _buildManagerDropdown(),
                        ]),

                        const _SectionHeader('Характеристики'),
                        _buildSection([
                          _buildHouseKindRow(),
                          if (_registryNumber?.trim().isNotEmpty == true) ...[
                            _buildDivider(),
                            _buildActionRow(Icons.tag_rounded, AppTheme.systemMint,
                                'Номер дома в ГИС', _registryNumber!),
                          ],
                          _buildDivider(),
                          _buildInputRow(Icons.square_foot_rounded, accent, 'Площадь, м²', _areaController,
                              hint: '—',
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: const [GisDecimalFormatter()],
                              validator: gisDecimalError),
                          if (_computed != null &&
                              (_computed!['living_area'] as num? ?? 0) > 0)
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                  isCompact ? 14 : 54, 0, 14, 10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 7),
                                decoration: BoxDecoration(
                                  color: AppTheme.subtleFill(context),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppTheme.glassBorder(context),
                                    width: 0.75,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.info_outline_rounded,
                                      size: 15,
                                      color: accentText,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Площадь помещений по счетам: жилых '
                                        '${_computed!['living_area']} м², нежилых '
                                        '${_computed!['nonliving_area']} м². Общая '
                                        'площадь здания больше — в неё входит общее '
                                        'имущество.',
                                        style: TextStyle(
                                          fontSize: 12,
                                          height: 1.35,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          _buildDivider(),
                          _buildInputRow(Icons.layers_rounded, AppTheme.systemIndigo, 'Этажей', _floorsController,
                              hint: '—', keyboardType: TextInputType.number,
                              inputFormatters: gisIntFormatters(3),
                              validator: _floorsError),
                          _buildDivider(),
                          _buildInputRow(Icons.meeting_room_rounded, AppTheme.systemIndigo,
                              'Подъездов', _entrancesController,
                              hint: '—', keyboardType: TextInputType.number,
                              inputFormatters: gisIntFormatters(3),
                              validator: (v) => gisIntError(v, maxDigits: 3)),
                          _computedHint('entrances', _entrancesController),
                          _buildDivider(),
                          _buildInputRow(Icons.door_front_door_rounded, orange, 'Квартир', _roomsController,
                              hint: '—', keyboardType: TextInputType.number,
                              inputFormatters: gisIntFormatters(gisMaxIntDigits),
                              validator: gisIntError),
                          _computedHint('living_count', _roomsController),
                          _buildDivider(),
                          _buildInputRow(Icons.people_rounded, accent, 'Жильцов', _residentsController,
                              hint: '—', keyboardType: TextInputType.number,
                              inputFormatters: gisIntFormatters(gisMaxIntDigits),
                              validator: gisIntError),
                          _buildDivider(),
                          _buildInputRow(Icons.storefront_rounded, AppTheme.systemPink, 'Нежилых помещений', _nonlivingCountController,
                              hint: '—', keyboardType: TextInputType.number,
                              inputFormatters: gisIntFormatters(gisMaxIntDigits),
                              validator: gisIntError),
                          _computedHint('nonliving_count', _nonlivingCountController),
                          _buildDivider(),
                          _buildInputRow(Icons.square_foot_rounded, AppTheme.systemPink, 'Площадь нежилых, м²', _nonlivingAreaController,
                              hint: '—',
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: const [GisDecimalFormatter()],
                              validator: gisDecimalError),
                          _computedHint('nonliving_area', _nonlivingAreaController, unit: ' м²'),
                        ]),

                        const _SectionHeader('Эксплуатация и оснащение'),
                        _buildSection([
                          FormField<String>(
                            initialValue: _yearController.text,
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            validator: (_) => _yearBuiltError(_yearController.text),
                            builder: (field) {
                              final yearText = _yearController.text.trim();
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _buildActionRow(
                                    Icons.calendar_month_rounded,
                                    AppTheme.systemMint,
                                    'Год постройки',
                                    yearText.isNotEmpty
                                        ? yearText
                                        : 'Не указан',
                                    isEmpty: yearText.isEmpty,
                                    onTap: () => _pickYearBuilt(field),
                                  ),
                                  if (field.errorText != null)
                                    Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        isCompact ? 14 : 54,
                                        0,
                                        14,
                                        8,
                                      ),
                                      child: Text(
                                        field.errorText!,
                                        style: TextStyle(
                                          color: cs.error,
                                          fontSize: 12,
                                          height: 1.3,
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                          _buildDivider(),
                          _buildActionRow(
                            Icons.event_available_rounded,
                            green,
                            'Ввод в эксплуатацию',
                            _commissioningDateController.text.isNotEmpty
                                ? _formatIsoDate(_commissioningDateController.text)
                                : 'Не указан',
                            isEmpty: _commissioningDateController.text.isEmpty,
                            onTap: _pickCommissioningDate,
                          ),
                          _buildOperationDateHint(isCompact: isCompact),
                          _buildDivider(),
                          _buildActionRow(
                            Icons.local_fire_department_rounded,
                            orange,
                            'Тип плит',
                            _stoveLabel(_stoveType) ?? 'Не указан',
                            isEmpty: _stoveLabel(_stoveType) == null,
                            onTap: () async {
                              final result = await _pickOne(
                                title: 'Тип плит',
                                current: _stoveType ?? '',
                                emptyLabel: 'Не указан',
                                options: const [
                                  _Option('gas', 'Газовые'),
                                  _Option('electric', 'Электрические'),
                                  _Option('mixed', 'Смешанные'),
                                ],
                              );
                              if (mounted && result != null) {
                                setState(() =>
                                    _stoveType = result.isEmpty ? null : result);
                              }
                            },
                          ),
                          _buildDivider(),
                          _buildActionRow(
                            Icons.home_rounded,
                            AppTheme.systemPurple,
                            'Тип жилья',
                            _housingLabel(_housingType) ?? 'Не указан',
                            isEmpty: _housingLabel(_housingType) == null,
                            onTap: () async {
                              final result = await _pickOne(
                                title: 'Тип жилья',
                                current: _housingType ?? '',
                                emptyLabel: 'Не указан',
                                options: const [
                                  _Option('privatized', 'Приватизированное'),
                                  _Option('municipal', 'Муниципальное'),
                                  _Option('departmental', 'Ведомственное'),
                                ],
                              );
                              if (mounted && result != null) {
                                setState(() =>
                                    _housingType = result.isEmpty ? null : result);
                              }
                            },
                          ),
                        ]),

                        _SectionHeader(
                          'Координаты',
                          trailing: Material(
                            color: accent.withAlpha(isDark ? 34 : 18),
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: _copyCoordinates,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 11, vertical: 6),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: accent.withAlpha(isDark ? 78 : 50),
                                    width: 0.75,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.copy_rounded,
                                        size: 13.5, color: accentText),
                                    const SizedBox(width: 5),
                                    Text(
                                      'Копировать',
                                      style: TextStyle(
                                        color: accentText,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        _buildSection([
                          _buildInputRow(
                            Icons.navigation_rounded,
                            red,
                            'Широта',
                            _latController,
                            validator: (v) => _coordinateError(v, 90),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            monospace: true,
                            stackOnNarrow: true,
                          ),
                          _buildDivider(),
                          _buildInputRow(
                            Icons.navigation_rounded,
                            red,
                            'Долгота',
                            _lngController,
                            validator: (v) => _coordinateError(v, 180),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            monospace: true,
                            stackOnNarrow: true,
                            textInputAction: TextInputAction.done,
                          ),
                        ]),
                      ],
                    ),
                  ),

                  // ═══ ВКЛАДКА 1: ГИС ЖКХ ═══
                  SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: tabPadding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _SectionHeader('ФИАС и кадастр'),
                        _buildSection([
                          _buildInputRow(
                            Icons.description_rounded,
                            AppTheme.systemPurple,
                            'ФИАС дом',
                            _fiasHouseController,
                            hint: '0a1b2c3d-4e5f-...',
                            validator: gisGuidError,
                            stacked: true,
                            monospace: true,
                          ),
                          _buildDivider(),
                          _buildInputRow(
                            Icons.description_rounded,
                            accent,
                            'ФИАС адр. объект',
                            _fiasAOController,
                            hint: '0a1b2c3d-4e5f-...',
                            validator: gisGuidError,
                            stacked: true,
                            monospace: true,
                          ),
                          _buildDivider(),
                          _buildInputRow(
                            Icons.pin_rounded,
                            AppTheme.systemMint,
                            'Кадастровый номер',
                            _cadastralController,
                            hint: '05:40:... или «отсутствует»',
                            stacked: true,
                            monospace: true,
                          ),
                        ]),

                        _SectionHeader('Характеристики МКД для ГИС ЖКХ',
                            filled: _gisFilledCount, total: _gisTotalCount),
                        _buildSection([
                          _buildInputRow(Icons.tag_rounded, AppTheme.systemMint, 'ОКТМО',
                              _gisOktmoController, hint: '—',
                              keyboardType: TextInputType.number,
                              inputFormatters: gisIntFormatters(11),
                              validator: gisOktmoError,
                              stackOnNarrow: true),
                          _buildDivider(),
                          _buildGisPicker(
                            Icons.health_and_safety_rounded, green, 'Состояние',
                            _gisStateController.text,
                            gisStates,
                            (v) => setState(() => _gisStateController.text = v ?? ''),
                          ),
                          _buildDivider(),
                          _buildGisPicker(
                            Icons.timeline_rounded, accent, 'Стадия жизненного цикла',
                            _gisLifecycleController.text,
                            gisLifecycleStages,
                            (v) => setState(() => _gisLifecycleController.text = v ?? ''),
                          ),
                          _buildDivider(),
                          _buildInputRow(Icons.stairs_rounded, AppTheme.systemIndigo,
                              'Подземных этажей', _gisUndergroundController,
                              hint: '—', keyboardType: TextInputType.number,
                              inputFormatters: gisIntFormatters(2),
                              validator: (v) => gisIntError(v, maxDigits: 2),
                              textInputAction: TextInputAction.done),
                          _buildDivider(),
                          _buildTimezonePicker(),
                          _buildDivider(),
                          _buildTristateRow(Icons.account_balance_rounded, orange,
                              'Культурное наследие', _gisCulturalHeritage,
                              (v) => setState(() => _gisCulturalHeritage = v)),
                          _buildDivider(),
                          _buildTristateRow(Icons.flag_rounded, AppTheme.systemIndigo,
                              'Собственность субъекта РФ', _gisFederalProperty,
                              (v) => setState(() => _gisFederalProperty = v)),
                          _buildDivider(),
                          _buildTristateRow(Icons.location_city_rounded, AppTheme.systemTeal,
                              'Муниципальная собственность', _gisMunicipalProperty,
                              (v) => setState(() => _gisMunicipalProperty = v)),
                          _buildDivider(),
                          _buildGisPicker(
                            Icons.apartment_rounded, orange, 'Тип общежития',
                            _gisHostelTypeController.text,
                            gisHostelTypes,
                            (v) => setState(() => _gisHostelTypeController.text = v ?? ''),
                            emptyLabel: 'Не общежитие',
                          ),
                          if (_gisStatus != null && _gisStatus!.isNotEmpty) ...[
                            _buildDivider(),
                            _buildActionRow(Icons.cloud_done_rounded, AppTheme.systemTeal,
                                'Статус в ГИС', _gisStatus!),
                          ],
                        ]),

                        const _SectionHeader('Сведения для ГИС ЖКХ'),
                        if (widget.initialLocation?.id == null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: Row(
                              children: [
                                Icon(Icons.info_outline_rounded,
                                    size: 15,
                                    color: cs.onSurfaceVariant),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Доступно после сохранения дома',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        _buildGisDetailsSection(),
                      ],
                    ),
                  ),

                  // ═══ ВКЛАДКА 2: ДОКУМЕНТЫ И РАБОТЫ ═══
                  SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: tabPadding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SectionHeader(
                          'Документы дома',
                          trailing: sameSession && _documents.isNotEmpty
                              ? IosStatusPill(
                                  label: '${_documents.length}',
                                  color: accentText,
                                )
                              : null,
                        ),
                        _buildSection([
                          if (actions.edit) Padding(
                            padding: const EdgeInsets.all(12),
                            child: SizedBox(
                              width: double.infinity,
                              child: FilledButton.tonalIcon(
                                onPressed: !sameSession || _isUploadingDoc ||
                                        widget.initialLocation == null
                                    ? null
                                    : _uploadDocument,
                                style: FilledButton.styleFrom(
                                  backgroundColor:
                                      accent.withAlpha(isDark ? 48 : 22),
                                  foregroundColor: accentText,
                                  disabledBackgroundColor:
                                      AppTheme.subtleFill(context),
                                  disabledForegroundColor:
                                      cs.onSurfaceVariant,
                                  minimumSize: const Size(0, 44),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                        AppTheme.fieldCornerRadius),
                                    side: BorderSide(
                                      color: widget.initialLocation == null
                                          ? AppTheme.glassBorder(context)
                                          : accent.withAlpha(isDark ? 84 : 54),
                                      width: 0.75,
                                    ),
                                  ),
                                  textStyle: Theme.of(context)
                                      .textTheme
                                      .labelLarge
                                      ?.copyWith(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                                icon: _isUploadingDoc
                                    ? SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: accentText,
                                        ),
                                      )
                                    : const Icon(Icons.upload_file_rounded,
                                        size: 19),
                                label: Text(
                                  _isUploadingDoc
                                      ? 'Загрузка документа...'
                                      : 'Загрузить документ',
                                ),
                              ),
                            ),
                          ),
                          if (!sameSession)
                            const Text('Сеанс изменился. Откройте дом заново.')
                          else if (_documentsLoading || _documentsFailed)
                            _documentStatus(),
                          if (sameSession && _documents.isNotEmpty) ...[
                            Divider(
                              color: AppTheme.glassBorder(context),
                              height: 0.75,
                              thickness: 0.75,
                              indent: 14,
                              endIndent: 14,
                            ),
                            for (int i = 0; i < _documents.length; i++) ...[
                              _buildDocumentRow(_documents[i]),
                              if (i < _documents.length - 1) _buildDivider(),
                            ],
                          ] else if (sameSession && _documentsLoaded &&
                              !_documentsLoading && !_documentsFailed) ...[
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(12, 0, 12, 12),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 18),
                                decoration: BoxDecoration(
                                  color: AppTheme.subtleFill(context),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppTheme.glassBorder(context),
                                    width: 0.75,
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const IosSquircleIcon(
                                      icon: Icons.folder_open_rounded,
                                      color: AppTheme.systemIndigo,
                                      size: 40,
                                      iconSize: 22,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'Документов пока нет',
                                      style: TextStyle(
                                        color: cs.onSurface,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Загрузите техпаспорт, схемы или акты в формате PDF, DOC, XLS или изображений.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: cs.onSurfaceVariant,
                                        fontSize: 12.5,
                                        height: 1.35,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ] else if (widget.initialLocation == null) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.info_outline_rounded,
                                    size: 16,
                                    color: cs.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Документы и работы по дому можно добавить сразу после сохранения дома.',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        height: 1.35,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ]),

                        if (widget.initialLocation?.id != null) ...[
                          const _SectionHeader('Работы и услуги (ГИС ЖКХ)'),
                          _buildSection([
                            _buildLinkRow(
                              Icons.checklist_rounded,
                              AppTheme.systemPurple,
                              'Перечень работ и услуг',
                              'Состав работ и услуг по содержанию дома',
                              _openWorks,
                            ),
                            _buildDivider(),
                            _buildLinkRow(
                              Icons.calendar_month_rounded,
                              AppTheme.systemIndigo,
                              'Планирование работ и услуг',
                              'Годовой план и сроки выполнения',
                              _openWorkPlans,
                            ),
                            _buildDivider(),
                            _buildLinkRow(
                              Icons.assignment_turned_in_rounded,
                              AppTheme.systemMint,
                              'Фиксация работ и услуг',
                              'Акты и фактическое выполнение',
                              _openWorkReports,
                            ),
                          ]),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader({required bool isCompact, required bool isNarrow, required bool canSave}) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final accentText = isDark ? const Color(0xFF54A8FF) : accent;

    final closeBtn = IosCircleIconButton(
      icon: Icons.close_rounded,
      tooltip: 'Закрыть',
      size: isNarrow ? 32 : 36,
      iconSize: isNarrow ? 18 : 19,
      onPressed: () => Navigator.maybePop(context),
    );

    final titleBlock = ValueListenableBuilder<bool>(
      valueListenable: _dirtyNotifier,
      builder: (context, isDirtyValue, child) {
        final dirty = _isDirty;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final short = constraints.maxWidth < MediaQuery.textScalerOf(context).scale(154);
                return Text(
                  widget.initialLocation == null
                      ? 'Новый дом'
                      : short ? 'Правка дома' : 'Редактировать дом',
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: isNarrow ? 15 : (isCompact ? 16 : 17),
                    height: isNarrow ? 1.15 : 1.2,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.25,
                  ),
                );
              },
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              child: dirty
                  ? Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: accentText,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              'Есть изменения',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: accentText,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        );
      },
    );

    final saveBtnStyle = FilledButton.styleFrom(
      minimumSize: Size(isNarrow ? 0 : (isCompact ? 88 : 104), isNarrow ? 38 : 40),
      padding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 12 : (isCompact ? 14 : 18),
        vertical: 8,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
        fontSize: isNarrow ? 14 : 15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
      ),
    );

    final Widget saveBtn = _isSaving
        ? SizedBox(
            width: isNarrow ? 88 : (isCompact ? 88 : 104),
            height: isNarrow ? 38 : 40,
            child: const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        : !canSave ? const SizedBox.shrink()
        : (_conflictCtrl == null
            ? FilledButton(
                onPressed: _save,
                style: saveBtnStyle,
                child: const Text('Сохранить'),
              )
            : ListenableBuilder(
                listenable: _conflictCtrl!,
                builder: (context, _) => FilledButton(
                  onPressed: _conflictCtrl!.canSave &&
                          !_conflictCtrl!.conflictingFields
                              .containsKey('additional_data')
                      ? _save
                      : null,
                  style: saveBtnStyle,
                  child: const Text('Сохранить'),
                ),
              ));

    if (!isCompact) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Align(alignment: Alignment.centerLeft, child: closeBtn),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 120),
              child: titleBlock,
            ),
            Align(alignment: Alignment.centerRight, child: saveBtn),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        isNarrow ? 10 : 12,
        12,
        isNarrow ? 10 : 12,
        10,
      ),
      child: Row(
        children: [
          closeBtn,
          SizedBox(width: isNarrow ? 6 : 8),
          Expanded(child: titleBlock),
          SizedBox(width: isNarrow ? 6 : 8),
          saveBtn,
        ],
      ),
    );
  }

  /// Пустое поле → null: для ГИС «не заполнено» и «пустая строка» разные
  /// вещи, портал на пустой строке в коде ОКТМО ругается.
  String? _textOrNull(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  /// Выбор значения из справочника ГИС.
  ///
  /// Показываем диалогом, а не DropdownButton: некоторые значения длинные
  /// («Капитальный ремонт без отселения»), и в узкой строке формы они
  /// обрезались бы до неузнаваемости.
  /// Перерисовать счётчик в заголовке секции ГИС.
  void _onGisFieldChanged() {
    if (mounted) setState(() {});
  }

  /// Сколько полей секции ГИС заполнено. По нему заголовок показывает
  /// «заполнено N из M»: полей много, и без счётчика непонятно, что
  /// осталось дозаполнить перед выгрузкой в портал.
  int get _gisTotalCount => 9;

  int get _gisFilledCount {
    var filled = 0;
    if (_gisOktmoController.text.trim().isNotEmpty) filled++;
    if (_gisStateController.text.trim().isNotEmpty) filled++;
    if (_gisLifecycleController.text.trim().isNotEmpty) filled++;
    if (_gisUndergroundController.text.trim().isNotEmpty) filled++;
    if (_gisTimezoneController.text.trim().isNotEmpty) filled++;
    if (_gisCulturalHeritage != null) filled++;
    if (_gisFederalProperty != null) filled++;
    if (_gisMunicipalProperty != null) filled++;
    if (_gisHostelTypeController.text.trim().isNotEmpty) filled++;
    return filled;
  }

  /// Четыре раздела сведений для ГИС со счётчиками заполненности.
  ///
  /// Счётчики приходят одним запросом с сервера: пока он не ответил,
  /// строки показываются без них — раздел должен открываться сразу, а
  /// не ждать сводку.
  Widget _buildGisDetailsSection() {
    return FutureBuilder<GisHouseSummary?>(
      future: _gisSummary,
      builder: (context, snapshot) {
        final summary = snapshot.data;
        final accent = AppTheme.accent(context);
        final orange = AppTheme.orange(context);
        return _buildSection([
          _buildLinkRow(
            Icons.door_front_door_rounded,
            AppTheme.systemIndigo,
            'Подъезды и лифты',
            'Номера подъездов, этажность и лифты дома',
            _openStructure,
            badge: summary == null
                ? null
                : 'Подъездов: ${summary.entrances} · лифтов: ${summary.lifts}',
            warning: summary != null && summary.liftsWithoutEntrance > 0
                ? 'Лифтов без подъезда: ${summary.liftsWithoutEntrance}'
                : null,
          ),
          _buildDivider(),
          _buildLinkRow(
            Icons.info_outline_rounded,
            accent,
            'Информация о доме',
            'Износ, общие площади и паркинг (ГИС)',
            () => _openParams('house_info', 'Информация о доме'),
            badge: _progressLabel(summary, 'house_info'),
            complete: _isComplete(summary, 'house_info'),
          ),
          _buildDivider(),
          _buildLinkRow(
            Icons.foundation_rounded,
            orange,
            'Конструктивные элементы',
            'Фундамент, стены, крыша и окна',
            () => _openParams('house_structure', 'Конструктивные элементы'),
            badge: _progressLabel(summary, 'house_structure'),
            complete: _isComplete(summary, 'house_structure'),
          ),
          _buildDivider(),
          _buildLinkRow(
            Icons.plumbing_rounded,
            AppTheme.systemTeal,
            'Внутридомовые сети',
            'Отопление, ГВС, ХВС, газ и электричество',
            () => _openParams('house_networks', 'Внутридомовые сети'),
            badge: _progressLabel(summary, 'house_networks'),
            complete: _isComplete(summary, 'house_networks'),
          ),
        ]);
      },
    );
  }

  String? _progressLabel(GisHouseSummary? summary, String groupKey) {
    final group = summary?.group(groupKey);
    if (group == null) return null;
    return 'Заполнено ${group.filled} из ${group.total}';
  }

  bool _isComplete(GisHouseSummary? summary, String groupKey) =>
      summary?.group(groupKey)?.complete ?? false;

  /// Переход на отдельный экран: название, пояснение и стрелка.
  ///
  /// Отдельно от `_buildActionRow`, потому что здесь нет «значения» —
  /// раньше пояснение писалось в колонку значения, где его обрезало и
  /// красило бледным, как незаполненное поле.
  ///
  /// У нового дома переход недоступен: экранам нужен его id. Строка при
  /// этом остаётся видимой (приглушённой), чтобы было понятно, что
  /// раздел существует.
  /// [badge] — счётчик заполненности раздела, [warning] — то, что
  /// портал не примет (например, лифт без подъезда). Оба необязательны:
  /// пока сводка не пришла, строка выглядит как раньше.
  Widget _buildLinkRow(
    IconData icon,
    Color iconColor,
    String label,
    String description,
    VoidCallback onTap, {
    String? badge,
    String? warning,
    bool complete = false,
  }) {
    final enabled = widget.initialLocation?.id != null;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final greenPill = isDark ? AppTheme.green(context) : const Color(0xFF1B7F3A);
    final warningColor =
        isDark ? AppTheme.orange(context) : const Color(0xFFB25900);

    return InkWell(
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              IosSquircleIcon(icon: icon, color: iconColor, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12.5,
                        height: 1.3,
                      ),
                    ),
                    if (badge != null) ...[
                      const SizedBox(height: 6),
                      IosStatusPill(
                        label: badge,
                        color: complete ? greenPill : scheme.onSurfaceVariant,
                        icon: complete ? Icons.check_rounded : null,
                      ),
                    ],
                    if (warning != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Icon(
                                Icons.warning_amber_rounded,
                                size: 14,
                                color: warningColor,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                warning,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: warningColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Название типа плит или null, если не задан.
  String? _stoveLabel(String? code) => const {
        'gas': 'Газовые',
        'electric': 'Электрические',
        'mixed': 'Смешанные',
      }[code];

  String? _housingLabel(String? code) => const {
        'privatized': 'Приватизированное',
        'municipal': 'Муниципальное',
        'departmental': 'Ведомственное',
      }[code];

  /// «2020-05-14» → «14.05.2020»: ISO-дата в поле ввода неудобна.
  String _formatIsoDate(String iso) {
    final parts = iso.split('T').first.split('-');
    if (parts.length != 3) return iso;
    return '${parts[2].padLeft(2, '0')}.${parts[1].padLeft(2, '0')}.${parts[0]}';
  }

  /// Выбор одного значения из списка с отметкой текущего.
  ///
  /// Вместо SimpleDialog — лист снизу: в справочниках ГИС до 22
  /// значений («Состояние», «Часовая зона»), в диалоге они не
  /// помещались на экран телефона и список нельзя было прокрутить.
  /// [allowCustom] добавляет пункт «Свой вариант»: справочник в
  /// приложении — копия из шаблона на сервере, и если портал добавил
  /// значение в новой версии, без ручного ввода оператор был бы заперт.
  Future<String?> _pickOne({
    required String title,
    required String current,
    required List<_Option> options,
    String emptyLabel = 'Не указано',
    bool allowCustom = false,
  }) {
    final accent = AppTheme.accent(context);
    final unknown = current.isNotEmpty &&
        !options.any((o) => o.value == current);
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: options.length > 6 ? 0.72 : 0.48,
        maxChildSize: 0.9,
        builder: (_, controller) => Column(
          children: [
            IosSheetHeader(
              title: title,
              onClose: () => Navigator.pop(ctx),
            ),
            Expanded(
              child: ListView(
                controller: controller,
                padding: EdgeInsets.fromLTRB(
                  14,
                  10,
                  14,
                  24 + MediaQuery.paddingOf(ctx).bottom,
                ),
                children: [
                  IosGroupedSection(
                    dividerIndent: 16,
                    children: [
                      ListTile(
                        title: Text(emptyLabel,
                            style: const TextStyle(fontStyle: FontStyle.italic)),
                        trailing: current.isEmpty
                            ? Icon(Icons.check_rounded, color: accent)
                            : null,
                        onTap: () => Navigator.pop(ctx, ''),
                      ),
                      if (unknown)
                        ListTile(
                          title: Text(current, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: const Text(
                            'значение вне справочника шаблона',
                            style: TextStyle(fontSize: 11.5),
                          ),
                          trailing: Icon(Icons.check_rounded, color: accent),
                          onTap: () => Navigator.pop(ctx, current),
                        ),
                      for (final option in options)
                        ListTile(
                          title: Text(
                            option.label,
                            style: TextStyle(
                              fontWeight: option.value == current
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                          subtitle: option.hint == null ? null : Text(option.hint!),
                          trailing: option.value == current
                              ? Icon(Icons.check_rounded, color: accent)
                              : null,
                          onTap: () => Navigator.pop(ctx, option.value),
                        ),
                      if (allowCustom)
                        ListTile(
                          leading: IosSquircleIcon(icon: Icons.edit_rounded, color: accent, size: 28),
                          title: const Text('Свой вариант (ввести вручную)…'),
                          trailing: Icon(Icons.chevron_right_rounded,
                              size: 18, color: Theme.of(ctx).colorScheme.onSurface.withAlpha(90)),
                          onTap: () => Navigator.pop(ctx, _customSentinel),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Признак «оператор выбрал ручной ввод».
  ///
  /// Отдельная строка-метка, а не null: null означает «закрыл лист без
  /// выбора», и спутать это было бы ошибкой — поле сбрасывалось бы.
  static const _customSentinel = '\u0000custom';

  /// Диалог ручного ввода значения справочника.
  Future<String?> _promptCustomValue(String title, String current) async {
    final controller = TextEditingController(text: current);
    return showControlledDialog<String>(
        controllers: [controller],
        context: context,
        builder: (ctx) {
          final cs = Theme.of(ctx).colorScheme;
          final accent = AppTheme.accent(ctx);
          return IosDialogShell(
            maxWidth: 440,
            child: SingleChildScrollView(
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IosSquircleIcon(
                        icon: Icons.edit_rounded,
                        color: accent,
                        size: 32,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: cs.onSurface,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.25,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IosCircleIconButton(
                        icon: Icons.close_rounded,
                        tooltip: 'Закрыть',
                        size: 32,
                        iconSize: 18,
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) =>
                        Navigator.pop(ctx, controller.text.trim()),
                    decoration: InputDecoration(
                      labelText: 'Своё значение',
                      hintText: 'Введите точное значение',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(
                            AppTheme.fieldCornerRadius),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(
                            AppTheme.fieldCornerRadius),
                        borderSide: BorderSide(
                          color: AppTheme.glassBorder(ctx),
                          width: 0.9,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(
                            AppTheme.fieldCornerRadius),
                        borderSide: BorderSide(color: accent, width: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 15,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Портал сверяет текст дословно — проверьте формулировку в описании полей.',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                  AppTheme.fieldCornerRadius),
                            ),
                          ),
                          child: const Text('Отмена'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: () =>
                              Navigator.pop(ctx, controller.text.trim()),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                  AppTheme.fieldCornerRadius),
                            ),
                          ),
                          child: const Text('Применить'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
    );
  }

  Widget _buildGisPicker(
    IconData icon,
    Color iconColor,
    String label,
    String current,
    List<String> options,
    ValueChanged<String?> onChanged, {
    String emptyLabel = 'Не указано',
  }) {
    return _buildActionRow(
      icon,
      iconColor,
      label,
      current.isEmpty ? emptyLabel : current,
      isEmpty: current.isEmpty,
      onTap: () async {
        final result = await _pickOne(
          title: label,
          current: current,
          emptyLabel: emptyLabel,
          options: [for (final o in options) _Option(o, o)],
          allowCustom: true,
        );
        if (!mounted || result == null) return;
        if (result == _customSentinel) {
          final custom = await _promptCustomValue(label, current);
          // Пустую строку трактуем как «снять значение», null — как
          // «оператор отменил ввод», и тогда поле не меняется.
          if (mounted && custom != null) onChanged(custom);
          return;
        }
        onChanged(result);
      },
    );
  }

  /// Часовая зона: выбираем по городу, храним идентификатор Olson.
  ///
  /// В файл для портала сервер пишет ГОРОД: колонка J «Часовая зона по
  /// Olson» ограничена списком `Olson!$C$1:$C$21` — это города, и
  /// «Europe/Moscow» портал отвергает. Храним всё равно идентификатор:
  /// он однозначен, а города в справочнике портала могут переименовать.
  Widget _buildTimezonePicker() {
    final current = _gisTimezoneController.text;
    final match = gisTimezones.where((z) => z.id == current).firstOrNull;
    return _buildActionRow(
      Icons.schedule_rounded,
      AppTheme.systemPurple,
      'Часовая зона',
      match?.city ?? (current.isEmpty ? 'Не указано' : current),
      // Идентификатор Olson показываем подписью: в значение он не
      // влезал, а оператору полезно видеть, что уйдёт в портал.
      subtitle: match?.id,
      isEmpty: current.isEmpty,
      onTap: () async {
        final result = await _pickOne(
          title: 'Часовая зона по Olson',
          current: current,
          options: [
            for (final z in gisTimezones) _Option(z.id, z.city, hint: z.id),
          ],
        );
        if (mounted && result != null) {
          setState(() => _gisTimezoneController.text = result);
        }
      },
    );
  }

  /// Переключатель на три состояния: не указано / Да / Нет.
  ///
  /// Сегментами, а не диалогом: это самый частый ввод в секции ГИС
  /// (культурное наследие, собственность субъекта, муниципальная), и
  /// лишнее окно на каждое поле только мешало.
  Widget _buildTristateRow(
    IconData icon,
    Color iconColor,
    String label,
    bool? value,
    ValueChanged<bool?> onChanged,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final control = IosSegmentedControl<String>(
      segments: const {'null': '—', 'yes': 'Да', 'no': 'Нет'},
      selected: value == null ? 'null' : (value ? 'yes' : 'no'),
      onChanged: (picked) =>
          onChanged(picked == 'null' ? null : picked == 'yes'),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < 420;
        if (stacked) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IosSquircleIcon(icon: icon, color: iconColor, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(left: 40),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: control,
                  ),
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              IosSquircleIcon(icon: icon, color: iconColor, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: scheme.onSurface, fontSize: 15),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(width: 156, child: control),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSection(List<Widget> children) {
    return IosGlassCard(
      child: Column(children: children),
    );
  }

  Widget _buildNotesField() {
    return _HouseNotesField(
      controller: _notesController,
      enabled: !_isSaving,
    );
  }

  /// Строка ввода карточки дома.
  ///
  /// `inputFormatters` и `validator` — не украшение: поля этой карточки
  /// уходят в шаблон ГИС как есть, а портал отклоняет строку целиком и
  /// отвечает кодом без имени поля. Правила — в `utils/gis_validators`,
  /// по «Описание полей шаблона импорта сведений о МКД».
  Widget _buildInputRow(
    IconData icon,
    Color iconColor,
    String label,
    TextEditingController controller, {
    Key? key,
    String? hint,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
    bool stacked = false,
    bool stackOnNarrow = false,
    bool monospace = false,
    int maxLines = 1,
    TextInputAction textInputAction = TextInputAction.next,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    return _IosFormInputRow(
      key: key,
      icon: icon,
      iconColor: iconColor,
      label: label,
      controller: controller,
      hint: hint,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      validator: validator,
      stacked: stacked,
      stackOnNarrow: stackOnNarrow,
      monospace: monospace,
      maxLines: maxLines,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
    );
  }

  /// Подъезды и лифты дома — отдельный экран.
  ///
  /// Год и этажность дома передаются, чтобы экран мог предупредить о
  /// годе подъезда меньше года дома (портал отклоняет такую строку,
  /// SRV004047) и подставить этажность новому подъезду.
  Future<void> _openWorks() async {
    final id = widget.initialLocation?.id;
    if (id == null) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => HouseWorksScreen(
        locationId: id,
        houseName: widget.initialLocation?.name ?? 'Дом',
      ),
    ));
  }

  Future<void> _openWorkPlans() async {
    final id = widget.initialLocation?.id;
    if (id == null) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => HouseWorkPlansScreen(
        locationId: id,
        houseName: widget.initialLocation?.name ?? 'Дом',
      ),
    ));
  }

  Future<void> _openWorkReports() async {
    final id = widget.initialLocation?.id;
    if (id == null) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => HouseWorkReportsScreen(
        locationId: id,
        houseName: widget.initialLocation?.name ?? 'Дом',
      ),
    ));
  }

  Future<void> _openStructure() async {
    final id = widget.initialLocation?.id;
    if (id == null) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => HouseStructureScreen(
        locationId: id,
        houseName: widget.initialLocation?.name ?? 'Дом',
        houseFloors: int.tryParse(_floorsController.text.trim()),
        houseYearBuilt: int.tryParse(_yearController.text.trim()),
      ),
    ));
    _reloadGisSummary();
  }

  /// Расширенные сведения ГИС: форма строится по каталогу с сервера.
  Future<void> _openParams(String groupKey, String title) async {
    final id = widget.initialLocation?.id;
    if (id == null) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => GisParamsScreen(
        groupKey: groupKey,
        ownerType: 'house',
        ownerId: id,
        ownerTitle: widget.initialLocation?.name ?? title,
      ),
    ));
    // Счётчики на карточке должны отражать то, что оператор только что
    // заполнил, иначе кажется, что сохранение не сработало.
    _reloadGisSummary();
  }

  /// Перечитать сводку заполненности разделов ГИС.
  void _reloadGisSummary() {
    final id = widget.initialLocation?.id;
    if (id == null || !mounted) return;
    setState(() {
      _gisSummary = ref
          .read(gisDetailsServiceProvider)
          .getHouseSummary(id)
          .then<GisHouseSummary?>((value) => value)
          // Сводка — только подсказка. Если запрос не удался, карточка
          // обязана работать дальше, без счётчиков.
          .catchError((_) => null);
    });
  }

  /// Строка со значением, которое выбирают (не вводят с клавиатуры).
  ///
  /// ВАЖНО ПРО ЦВЕТ: раньше значение рисовалось
  /// `Colors.white.withValues(alpha: 0.5)`. На светлой теме это белый
  /// текст на белой карточке — выбранные «Состояние», «Тип плит»,
  /// «Часовая зона» и ещё десяток полей были не видны вообще. Цвет
  /// обязан идти от темы, поэтому здесь `colorScheme`.
  ///
  /// [isEmpty] — значение не заполнено: показываем его бледным и
  /// курсивом, чтобы «Не указано» нельзя было спутать с настоящим
  /// значением. [isLink] — строка открывает отдельный экран.
  Widget _buildActionRow(
    IconData icon,
    Color iconColor,
    String label,
    String value, {
    VoidCallback? onTap,
    bool isEmpty = false,
    bool isLink = false,
    String? subtitle,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onTap != null;

    return InkWell(
      onTap: onTap,
      child: Opacity(
        // Недоступная строка (например, до сохранения дома) видна, но
        // явно показывает, что нажать нельзя.
        opacity: enabled ? 1 : 0.45,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final useStacked = constraints.maxWidth < 310 ||
                (constraints.maxWidth < 380 && value.length > 16);
            final trailingChevron = enabled
                ? Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(
                      isLink
                          ? Icons.chevron_right_rounded
                          : Icons.unfold_more_rounded,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                : null;

            if (useStacked) {
              return Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    IosSquircleIcon(icon: icon, color: iconColor, size: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            label,
                            style: TextStyle(
                              color: scheme.onSurface,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w500,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            value,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isEmpty
                                  ? scheme.onSurfaceVariant
                                  : scheme.onSurface,
                              fontSize: 14,
                              height: 1.25,
                              fontWeight:
                                  isEmpty ? FontWeight.normal : FontWeight.w600,
                              fontStyle: isEmpty
                                  ? FontStyle.italic
                                  : FontStyle.normal,
                            ),
                          ),
                          if (subtitle != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                subtitle,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    ?trailingChevron,
                  ],
                ),
              );
            }

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  IosSquircleIcon(icon: icon, color: iconColor, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style:
                              TextStyle(color: scheme.onSurface, fontSize: 15),
                        ),
                        if (subtitle != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              subtitle,
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 4,
                    child: Text(
                      value,
                      textAlign: TextAlign.right,
                      // Длинные значения («Капитальный ремонт без отселения»,
                      // названия часовых зон) раньше ломали строку по ширине.
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isEmpty
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface,
                        fontSize: 14.5,
                        fontWeight:
                            isEmpty ? FontWeight.normal : FontWeight.w500,
                        fontStyle:
                            isEmpty ? FontStyle.italic : FontStyle.normal,
                      ),
                    ),
                  ),
                  ?trailingChevron,
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSwitchRow(
    IconData icon,
    Color iconColor,
    String label,
    bool value,
    ValueChanged<bool>? onChanged, {
    String? subtitle,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          IosSquircleIcon(icon: icon, color: iconColor, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(color: cs.onSurface, fontSize: 15.5),
                ),
                if (subtitle != null && subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildManagerDropdown() {
    return Consumer(
      builder: (context, ref, child) {
        final usersAsync = ref.watch(usersProvider);
        return usersAsync.when(
          data: (users) {
            final managers =
                users.where((u) => u.role == UserRole.manager).toList();
            final labels = <String>{
              for (final u in managers)
                u.formattedDisplayName.split(' • ').first,
            };
            final options = [
              for (final label in labels) _Option(label, label),
            ];
            return _buildActionRow(
              Icons.person_rounded,
              AppTheme.systemIndigo,
              'Начальник участка',
              _selectedSiteManager ?? 'Не выбран',
              isEmpty: _selectedSiteManager == null,
              onTap: () async {
                final result = await _pickOne(
                  title: 'Начальник участка',
                  current: _selectedSiteManager ?? '',
                  emptyLabel: 'Не выбран',
                  options: options,
                );
                if (mounted && result != null) {
                  setState(() =>
                      _selectedSiteManager = result.isEmpty ? null : result);
                }
              },
            );
          },
          loading: () => _buildActionRow(
            Icons.person_rounded,
            AppTheme.systemIndigo,
            'Начальник участка',
            'Загрузка...',
            isEmpty: true,
          ),
          error: (e, s) => const SizedBox.shrink(),
        );
      },
    );
  }

  Widget _buildDivider() {
    return Divider(
      color: AppTheme.glassBorder(context),
      height: 0.75,
      thickness: 0.75,
      indent: 54,
      endIndent: 14,
    );
  }

  Widget _buildDocumentRow(Map<String, dynamic> doc) {
    final cs = Theme.of(context).colorScheme;
    final red = AppTheme.red(context);
    final contentType = (doc['content_type'] ?? '').toString();
    final typeLabel = (doc['document_type_label'] ?? '').toString().trim();
    final sizeLabel = _formatFileSize(doc['file_size']);
    final subtitleParts = <String>[
      if (typeLabel.isNotEmpty) typeLabel,
      if (sizeLabel.isNotEmpty) sizeLabel,
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          IosSquircleIcon(
            icon: _getDocIcon(contentType),
            color: _getDocColor(context, contentType),
            size: 32,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (doc['title'] ?? doc['filename'] ?? 'Документ').toString(),
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitleParts.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitleParts.join(' · '),
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (ref.watch(canDeleteHouseDocumentProvider)) IosCircleIconButton(
            icon: Icons.delete_outline_rounded,
            iconColor: red,
            size: 32,
            iconSize: 17,
            tooltip: 'Удалить документ',
            onPressed: _deletingDocument == null ? () => _confirmAndDeleteDocument(doc) : null,
          ),
        ],
      ),
    );
  }

  IconData _getDocIcon(String contentType) {
    final ct = contentType.toLowerCase();
    if (ct.contains('pdf')) return Icons.picture_as_pdf_rounded;
    if (ct.contains('image')) return Icons.image_rounded;
    if (ct.contains('word') || ct.contains('doc')) {
      return Icons.description_rounded;
    }
    if (ct.contains('excel') || ct.contains('sheet')) {
      return Icons.table_chart_rounded;
    }
    return Icons.insert_drive_file_rounded;
  }

  Color _getDocColor(BuildContext context, String contentType) {
    final ct = contentType.toLowerCase();
    if (ct.contains('pdf')) return AppTheme.red(context);
    if (ct.contains('image')) return AppTheme.systemPurple;
    if (ct.contains('word') || ct.contains('doc')) {
      return AppTheme.accent(context);
    }
    if (ct.contains('excel') || ct.contains('sheet')) {
      return AppTheme.green(context);
    }
    return AppTheme.systemIndigo;
  }

  String _formatFileSize(dynamic bytes) {
    if (bytes == null) return '';
    final b = bytes is int ? bytes : int.tryParse(bytes.toString()) ?? 0;
    if (b < 1024) return '$b Б';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} КБ';
    return '${(b / (1024 * 1024)).toStringAsFixed(1)} МБ';
  }
}

class _HouseNotesField extends StatefulWidget {
  final TextEditingController controller;
  final bool enabled;

  const _HouseNotesField({
    required this.controller,
    required this.enabled,
  });

  @override
  State<_HouseNotesField> createState() => _HouseNotesFieldState();
}

class _HouseNotesFieldState extends State<_HouseNotesField> {
  late final FocusNode _focusNode;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  void _handleFocusChange() {
    if (_focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final accentText = isDark ? const Color(0xFF54A8FF) : accent;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.enabled ? _focusNode.requestFocus : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          color: _focused
              ? accent.withAlpha(isDark ? 18 : 10)
              : Colors.transparent,
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IosSquircleIcon(
                icon: Icons.notes_rounded,
                color: AppTheme.orange(context),
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Примечание',
                            style: TextStyle(
                              color: _focused ? accentText : cs.onSurface,
                              fontSize: 13.5,
                              fontWeight: _focused
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: widget.controller,
                          builder: (context, value, _) => value.text.isEmpty
                              ? const SizedBox.shrink()
                              : IconButton(
                                  tooltip: 'Очистить примечание',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 28,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.cancel_rounded,
                                    size: 18,
                                  ),
                                  color: cs.onSurfaceVariant,
                                  onPressed: widget.enabled
                                      ? widget.controller.clear
                                      : null,
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      padding: EdgeInsets.symmetric(
                        horizontal: _focused ? 10 : 0,
                        vertical: _focused ? 6 : 2,
                      ),
                      decoration: BoxDecoration(
                        color: _focused
                            ? AppTheme.subtleFill(context)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _focused
                              ? accent.withAlpha(isDark ? 175 : 155)
                              : Colors.transparent,
                          width: 1.2,
                        ),
                      ),
                      child: TextFormField(
                        key: const ValueKey('house-note'),
                        focusNode: _focusNode,
                        controller: widget.controller,
                        enabled: widget.enabled,
                        minLines: 1,
                        maxLines: 5,
                        scrollPadding: const EdgeInsets.only(bottom: 96),
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        textCapitalization: TextCapitalization.sentences,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.35,
                          color: cs.onSurface,
                        ),
                        decoration: InputDecoration(
                          filled: false,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          hintText: 'Добавьте примечание к дому',
                          hintStyle: TextStyle(
                            fontSize: 14.5,
                            color: cs.onSurfaceVariant
                                .withAlpha(isDark ? 185 : 175),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Строка текстового ввода в стиле iOS 27.2.1 Liquid Glass:
/// тап по любому месту строки фокусирует поле, в фокусе подсвечивается
/// стеклянная пилюля ввода с тонким акцентным контуром, а placeholder
/// чётко контрастирует с заполненным значением.
class _IosFormInputRow extends StatefulWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String?)? validator;
  final bool stacked;
  final bool stackOnNarrow;
  final bool monospace;
  final int maxLines;
  final TextInputAction textInputAction;
  final TextCapitalization textCapitalization;

  const _IosFormInputRow({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.validator,
    this.stacked = false,
    this.stackOnNarrow = false,
    this.monospace = false,
    this.maxLines = 1,
    this.textInputAction = TextInputAction.next,
    this.textCapitalization = TextCapitalization.none,
  });

  @override
  State<_IosFormInputRow> createState() => _IosFormInputRowState();
}

class _IosFormInputRowState extends State<_IosFormInputRow> {
  late final FocusNode _focusNode;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  void _handleFocusChange() {
    if (_focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accent = AppTheme.accent(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentText = isDark ? const Color(0xFF54A8FF) : accent;
    final errorColor = isDark ? AppTheme.red(context) : const Color(0xFFC62828);
    final isNumeric = widget.keyboardType == TextInputType.number ||
        widget.keyboardType?.index == TextInputType.number.index;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrowRow = constraints.maxWidth < 310;
        final needsWideField = widget.stackOnNarrow || widget.keyboardType?.decimal == true;
        final useStacked = widget.stacked ||
            (needsWideField && constraints.maxWidth < 330 * MediaQuery.textScalerOf(context).scale(15) / 15);
        final hPad = isNarrowRow ? 12.0 : 14.0;
        final iconGap = isNarrowRow ? 10.0 : 12.0;

        final fieldDecoration = InputDecoration(
          filled: false,
          hintText: widget.hint,
          hintStyle: TextStyle(
            color: cs.onSurfaceVariant.withAlpha(isDark ? 185 : 175),
            fontSize: widget.monospace ? 13.5 : 14.5,
            fontFamily: widget.monospace ? 'monospace' : null,
            fontWeight: FontWeight.w400,
          ),
          isDense: true,
          contentPadding: EdgeInsets.zero,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          errorStyle: TextStyle(
            fontSize: 12,
            height: 1.25,
            color: errorColor,
          ),
          errorMaxLines: 2,
        );

        final field = AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(
            horizontal: useStacked
                ? (_focused ? 10 : 0)
                : (_focused ? 8 : (isNarrowRow ? 4 : 8)),
            vertical: useStacked ? (_focused ? 6 : 2) : 6,
          ),
          decoration: BoxDecoration(
            color: _focused ? AppTheme.subtleFill(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _focused
                  ? accent.withAlpha(isDark ? 175 : 155)
                  : Colors.transparent,
              width: 1.2,
            ),
          ),
          child: TextFormField(
            focusNode: _focusNode,
            controller: widget.controller,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            textCapitalization: widget.textCapitalization,
            minLines: 1,
            maxLines: useStacked ? widget.maxLines : 1,
            scrollPadding: const EdgeInsets.only(bottom: 96),
            inputFormatters: widget.inputFormatters,
            validator: widget.validator,
            // Ошибку показываем сразу при вводе: иначе «1,23456» в
            // площади или семизначный ОКТМО всплывут только отказом
            // портала после загрузки файла.
            autovalidateMode: widget.validator == null
                ? AutovalidateMode.disabled
                : AutovalidateMode.onUserInteraction,
            textAlign: useStacked ? TextAlign.left : TextAlign.right,
            style: TextStyle(
              color: cs.onSurface,
              fontSize: widget.monospace ? 13.5 : 15.5,
              fontFamily: widget.monospace ? 'monospace' : null,
              fontWeight: widget.monospace ? FontWeight.w500 : FontWeight.w600,
              fontFeatures: (isNumeric || widget.monospace)
                  ? const [FontFeature.tabularFigures()]
                  : null,
            ),
            decoration: fieldDecoration,
          ),
        );

        if (useStacked) {
          return Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _focusNode.requestFocus,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                color: _focused
                    ? accent.withAlpha(isDark ? 18 : 10)
                    : Colors.transparent,
                padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IosSquircleIcon(
                      icon: widget.icon,
                      color: widget.iconColor,
                      size: 28,
                    ),
                    SizedBox(width: iconGap),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.label,
                            style: TextStyle(
                              color:
                                  _focused ? accentText : cs.onSurfaceVariant,
                              fontSize: 13,
                              fontWeight:
                                  _focused ? FontWeight.w600 : FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 3),
                          field,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _focusNode.requestFocus,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              color: _focused
                  ? accent.withAlpha(isDark ? 18 : 10)
                  : Colors.transparent,
              padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 7),
              child: Row(
                children: [
                  IosSquircleIcon(
                    icon: widget.icon,
                    color: widget.iconColor,
                    size: 28,
                  ),
                  SizedBox(width: iconGap),
                  Expanded(
                    flex: isNarrowRow ? 3 : 5,
                    child: Text(
                      widget.label,
                      style: TextStyle(
                        color: _focused ? accentText : cs.onSurface,
                        fontSize: 15,
                        height: 1.2,
                        fontWeight:
                            _focused ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(flex: isNarrowRow ? 2 : 3, child: field),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Вариант выбора: что уйдёт в базу (`value`) и что видит оператор.
class _Option {
  final String value;
  final String label;

  /// Пояснение под названием — например идентификатор Olson.
  final String? hint;

  const _Option(this.value, this.label, {this.hint});
}

class _SectionHeader extends StatelessWidget {
  final String title;

  /// Сколько полей секции заполнено — показывается справа.
  /// Нужно для секции ГИС: полей там много, и без счётчика непонятно,
  /// что ещё не заполнено перед выгрузкой в портал.
  final int? filled;
  final int? total;

  /// Произвольный правый элемент в заголовке секции (счётчик, кнопка и т.д.).
  final Widget? trailing;

  const _SectionHeader(
    this.title, {
    this.filled,
    this.total,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final showCounter = filled != null && total != null && total! > 0;
    final complete = showCounter && filled == total;
    final greenPill = isDark ? AppTheme.green(context) : const Color(0xFF1B7F3A);
    final Widget? accessory = showCounter
        ? IosStatusPill(
            label: 'заполнено $filled из $total',
            color: complete ? greenPill : scheme.onSurfaceVariant,
            icon: complete ? Icons.check_rounded : null,
          )
        : trailing;

    final titleWidget = Text(
      title.toUpperCase(),
      style: TextStyle(
        color: scheme.onSurfaceVariant,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.55,
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 20, 14, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stackAccessory =
              accessory != null && constraints.maxWidth < 310 && title.length > 16;
          if (stackAccessory) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                titleWidget,
                const SizedBox(height: 6),
                accessory,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: titleWidget),
              if (accessory != null) ...[
                const SizedBox(width: 8),
                accessory,
              ],
            ],
          );
        },
      ),
    );
  }
}
