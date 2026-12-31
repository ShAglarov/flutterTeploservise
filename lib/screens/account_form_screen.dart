import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/location_models.dart';
import '../models/permission_key.dart';
import '../models/whatsapp_broadcast_models.dart';
import '../services/base_api_service.dart';
import '../services/gis_details_service.dart';
import '../services/location_service.dart';
import '../services/tenant_service.dart';
import '../services/whatsapp_broadcast_service.dart';
import '../repositories/offline_accounts.dart';
import '../providers/confirmed_account_id_provider.dart';
import '../providers/connectivity_provider.dart';
import '../providers/offline_edit_permission.dart';
import '../utils/offline_write.dart';
import '../services/permission_service.dart';
import '../services/realtime_event_bus.dart';
import '../services/request_trace.dart';
import '../utils/app_theme.dart';
import '../utils/error_message_mapper.dart';
import '../utils/gis_dictionaries.dart';
import '../utils/gis_validators.dart';
import '../utils/money_format.dart' show formatRubForUi;
import '../utils/realtime_screen_mixin.dart';
import '../utils/ru_phone_formatter.dart';
import '../widgets/account_phone_dialog.dart';
import '../widgets/ios_ui.dart';
import '../widgets/live_conflict_guard.dart';
import '../widgets/property_note.dart';
import 'account_details_screen.dart';
import 'resource_rules_screen.dart';
import 'account_dossier_360_screen.dart';
import 'account_gis_screen.dart';
import 'accountant_help_screen.dart';
import 'announcement_editor_screen.dart';
import 'cashier_detail_screen.dart';
import 'resident_dossier_screen.dart';
import '../utils/gis_registry.dart';

/// Создание и правка лицевого счёта вручную.
///
/// До этого счета можно было только импортировать шаблоном. Поля ГИС
/// живут на отдельном экране (`account_gis_screen.dart`) — здесь то, что
/// нужно для обычной работы: кто, где, какая площадь.
class AccountFormScreen extends ConsumerStatefulWidget {
  /// null — создание нового счёта.
  final AccountResponse? account;

  /// Дом, к которому привязывается новый счёт.
  final int locationId;
  final String? locationName;

  const AccountFormScreen({
    super.key,
    this.account,
    required this.locationId,
    this.locationName,
  });

  @override
  ConsumerState<AccountFormScreen> createState() => _AccountFormScreenState();
}

class _AccountFormScreenState extends ConsumerState<AccountFormScreen>
    with RealtimeScreenMixin<AccountFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fieldFocus = <TextEditingController, FocusNode>{};
  bool _showErrors = false;
  late final OfflineAccounts _accounts;
  final _session = TenantService.sessionGeneration;

  late final TextEditingController _number;
  late final TextEditingController _fio;
  late final TextEditingController _address;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _area;
  late final TextEditingController _livingArea;
  late final TextEditingController _heatedArea;
  late final TextEditingController _residents;
  late final TextEditingController _rooms;
  late final TextEditingController _jku;
  late final TextEditingController _els;
  late final TextEditingController _cadastral;
  late final TextEditingController _serviceType;
  late final TextEditingController _premisesNumber;
  late final TextEditingController _entranceNumber;

  /// Номера подъездов дома из листа «Подъезды» шаблона МКД.
  ///
  /// Подсказка, а не справочник: портал принимает строку («1а»), и у дома
  /// подъезды могут быть ещё не заведены — тогда поле просто вводится
  /// руками.
  List<String> _houseEntrances = const [];

  String? _status;
  // Справочные поля ГИС — выбором, а не вводом: портал сверяет текст
  // дословно, и опечатка в «ЛС УО» приводит к отказу файла.
  String? _accountType;
  String? _premisesType;
  String? _docType;
  bool _saving = false;

  /// Дополнительные услуги счёта (автостоянка, видеонаблюдение).
  List<Map<String, dynamic>> _extraServices = [];
  bool _extraLoading = false;
  List<Map<String, dynamic>> _possibleOtherResidents = const [];

  /// Дополнительные контактные телефоны (мать, отец, брат, родственники и т.д.).
  List<AccountPhoneItem> _extraPhones = [];
  bool _extraPhonesLoading = false;
  LiveConflictController? _conflictCtrl;
  int _entrancesRequest = 0;
  int _servicesRequest = 0;
  int _phonesRequest = 0;
  bool _suppressDirty = false;

  int? _confirmedId;

  // Правки сохраняются по исходной модели. Смежным экранам и серверным
  // операциям передаём только подтверждённый ID в той же сессии.
  bool get _sameOwner => mounted &&
      _session == TenantService.sessionGeneration &&
      identical(_accounts, ref.read(offlineAccountsProvider));

  int? get _serverId => _sameOwner &&
      ref.read(permissionStateProvider).hasPermission(PermissionKey.accountRead)
      ? _confirmedId
      : null;

  bool get _isEditing => widget.account != null;

  String _fieldText(String field, String raw) {
    if (field == 'phone') return formatRuPhoneDisplay(raw);
    if (field == 'account_number' && raw == 'ACC-${widget.account?.id}') return '';
    return raw;
  }

  static const _statuses = ['Активный', 'Закрыт', 'Приостановлен'];

  @override
  void initState() {
    super.initState();
    _accounts = ref.read(offlineAccountsProvider);
    final a = widget.account;
    _number = TextEditingController(text: a?.premiseTitle == null ? a?.accountNumber : null);
    _fio = TextEditingController(text: a?.fio ?? '');
    _address = TextEditingController(text: a?.address ?? '');
    _phone = TextEditingController(text: formatRuPhoneDisplay(a?.phone));
    _email = TextEditingController(text: a?.email ?? '');
    _area = TextEditingController(text: _num(a?.area));
    _livingArea = TextEditingController(text: _num(a?.livingArea));
    _heatedArea = TextEditingController(text: _num(a?.heatedArea));
    _residents = TextEditingController(text: a?.residentsCount?.toString() ?? '');
    _rooms = TextEditingController(text: a?.roomsCount?.toString() ?? '');
    _jku = TextEditingController(text: a?.jkuIdentifier ?? '');
    _els = TextEditingController(text: a?.gisEls ?? '');
    _cadastral = TextEditingController(text: a?.cadastralNumber ?? '');
    _serviceType = TextEditingController(text: a?.serviceType ?? '');
    _premisesNumber = TextEditingController(text: a?.gisPremisesNumber ?? '');
    _entranceNumber = TextEditingController(text: a?.gisEntranceNumber ?? '');
    _loadEntrances();
    final status = a?.status;
    _status = (status != null && _statuses.contains(status)) ? status : null;
    _accountType = gisAccountTypes.contains(a?.gisAccountType)
        ? a!.gisAccountType
        : null;
    _premisesType = normalizeGisPremisesType(a?.gisPremisesType);
    _docType = gisDocumentTypes.contains(a?.gisDocType) ? a!.gisDocType : null;
    if (a != null) {
      final ctrlMap = <String, TextEditingController>{
        'account_number': _number,
        'fio': _fio,
        'address': _address,
        'phone': _phone,
        'email': _email,
        'area': _area,
        'living_area': _livingArea,
        'heated_area': _heatedArea,
        'residents_count': _residents,
        'rooms_count': _rooms,
        'jku_identifier': _jku,
        'gis_els': _els,
        'cadastral_number': _cadastral,
        'service_type': _serviceType,
        'gis_premises_number': _premisesNumber,
        'gis_entrance_number': _entranceNumber,
      };
      _conflictCtrl = LiveConflictController(
        entityType: 'account',
        entityId: a.id,
        initialVersion: a.updatedAt,
        readCurrentValues: () => {
          for (final e in ctrlMap.entries) e.key: e.value.text.trim(),
          'status': _status,
          'gis_account_type': _accountType,
          'gis_premises_type': _premisesType,
          'gis_doc_type': _docType,
        },
        onSilentPatchCleanField: (field, val) {
          if (field == 'status') _status = _statuses.contains(val) ? val?.toString() : null;
          if (field == 'gis_account_type') _accountType = gisAccountTypes.contains(val) ? val?.toString() : null;
          if (field == 'gis_premises_type') _premisesType = normalizeGisPremisesType(val?.toString());
          if (field == 'gis_doc_type') _docType = gisDocumentTypes.contains(val) ? val?.toString() : null;
          final ctrl = ctrlMap[field];
          if (ctrl != null) {
            _suppressDirty = true;
            final raw = (val ?? '').toString();
            ctrl.text = _fieldText(field, raw);
            _suppressDirty = false;
          }
        },
        onAcceptServerData: (data) {
          _suppressDirty = true;
          for (final e in ctrlMap.entries) {
            if (data.containsKey(e.key)) {
              final raw = (data[e.key] ?? '').toString();
              e.value.text = _fieldText(e.key, raw);
            }
          }
          _suppressDirty = false;
          if (mounted) setState(() {});
        },
      )..attach(ref.read(realtimeEventBusProvider), ref: ref);

      for (final e in ctrlMap.entries) {
        e.value.addListener(() {
          if (!_suppressDirty) _conflictCtrl?.markDirty(e.key);
        });
      }
      _conflictCtrl!.addListener(() { if (mounted) setState(() {}); });
    }
    subscribeRealtime(
      const {'gis_entrance'},
      where: (e) => e.locationId == null || e.locationId == (a?.locationId ?? widget.locationId),
      readsFromServer: true,
      onEvents: (_) => _loadEntrances(),
    );
    if (a == null) return;
    if (a.id > 0) {
      _attachServerAccount(a.id);
    } else if (a.id < 0) {
      ref.listenManual(confirmedAccountIdProvider(a.id), (_, next) {
        final id = next.asData?.value;
        if (id == null || _confirmedId != null || !_sameOwner) return;
        _attachServerAccount(id);
      }, fireImmediately: true);
    }
  }

  void _attachServerAccount(int id) {
    _confirmedId = id;
    subscribeRealtime(
      const {'extra_service', 'account_extra_service', 'extra_service_subscriber'},
      readsFromServer: true,
      onEvents: (_) => _loadExtraServices(silent: true),
    );
    subscribeRealtime(
      const {'account', 'resident', 'resident_profile', 'gis_appeal', 'incident'},
      where: (e) {
        if (e.entityType == 'account') return e.affectsId(id);
        final owner = e.entityData?['account_id'] ?? (e.parentType == 'account' ? e.parentId : null);
        return owner == null || owner.toString() == id.toString();
      },
      readsFromServer: true,
      onEvents: (_) => _loadExtraPhones(silent: true),
    );
    ref.listenManual(
      permissionStateProvider.select((p) => p.hasPermission(PermissionKey.accountRead)),
      (_, allowed) {
        if (!allowed) {
          ++_servicesRequest;
          ++_phonesRequest;
          return;
        }
        _loadExtraServices();
        _loadExtraPhones();
      },
      fireImmediately: true,
    );
  }

  /// Подъезды дома — для подсказки и выбора в поле «Подъезд».
  ///
  /// Ошибку глушим: без списка поле остаётся обычным вводом, а падать
  /// форме из-за необязательной подсказки незачем.
  Future<void> _loadEntrances() async {
    final request = ++_entrancesRequest;
    final locationId = widget.account?.locationId ?? widget.locationId;
    try {
      final items =
          await ref.read(gisDetailsServiceProvider).getEntrances(locationId);
      final numbers = items
          .map((e) => e.number.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (mounted && request == _entrancesRequest) setState(() => _houseEntrances = numbers);
    } catch (_) {
      // подсказки не будет
    }
  }

  /// Площадь без хвоста «.0»: в поле ввода он только мешает.
  String _num(double? v) {
    if (v == null) return '';
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
  }

  @override
  void dispose() {
    _conflictCtrl?.dispose();
    for (final node in _fieldFocus.values) {
      node.dispose();
    }
    for (final c in [
      _number, _fio, _address, _phone, _email, _area, _livingArea,
      _heatedArea, _residents, _rooms, _jku, _els, _cadastral, _serviceType,
      _premisesNumber, _entranceNumber,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _t(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  double? _d(TextEditingController c) {
    final s = c.text.trim();
    if (s.isEmpty) return null;
    return double.tryParse(s.replaceAll(',', '.'));
  }

  int? _i(TextEditingController c) {
    final s = c.text.trim();
    return s.isEmpty ? null : int.tryParse(s);
  }

  Future<void> _save() async {
    if (_conflictCtrl?.hasWarning == true) return;
    final errors = _formKey.currentState!.validateGranularly();
    if (errors.isNotEmpty) {
      if (!_showErrors) setState(() => _showErrors = true);
      final first = errors.first;
      final field = first.widget;
      if (field is TextFormField) _fieldFocus[field.controller]?.requestFocus();
      // Сначала Flutter прокручивает к каретке. Затем показываем всё
      // поле вместе с подсказкой под ним, в том числе при крупном шрифте.
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !first.mounted || !first.hasError) return;
      await Scrollable.ensureVisible(
        first.context,
        alignment: 0.35,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final service = ref.read(locationServiceProvider);
      void ensureCurrent() {
        if (!_sameOwner) {
          throw StateError('Сеанс изменился. Откройте лицевые счета заново.');
        }
        final key = _isEditing ? PermissionKey.accountUpdate : PermissionKey.accountCreate;
        if (!ref.read(permissionStateProvider).hasPermission(key)) {
          throw StateError('Нет права на запись лицевого счёта.');
        }
      }
      ensureCurrent();
      final WriteOutcome outcome;

      if (_isEditing) {
        // AccountUpdate сериализуется с includeIfNull: false — поля ГИС,
        // которых нет на этом экране, не затираются.
        final previous = widget.account!;
        final update = AccountUpdate(
          clearedFields: {
            if (_t(_jku) == null && previous.jkuIdentifier != null) 'jku_identifier',
            if (_t(_els) == null && previous.gisEls != null) 'gis_els',
            if (_t(_entranceNumber) == null && previous.gisEntranceNumber != null)
              'gis_entrance_number',
            if (_t(_premisesNumber) == null && previous.gisPremisesNumber != null)
              'gis_premises_number',
            if (_accountType == null && gisAccountTypes.contains(previous.gisAccountType))
              'gis_account_type',
            if (_premisesType == null && normalizeGisPremisesType(previous.gisPremisesType) != null)
              'gis_premises_type',
            if (!gisTenantAllowed(_accountType)) 'gis_is_tenant',
            if (_docType == null && gisDocumentTypes.contains(previous.gisDocType))
              ...['gis_doc_type', 'gis_doc_series', 'gis_doc_number', 'gis_doc_date'],
          },
          accountNumber: _t(_number),
          fio: _t(_fio),
          address: _t(_address),
          phone: normalizeRuPhoneForApi(_phone.text),
          email: _t(_email),
          area: _d(_area),
          livingArea: _d(_livingArea),
          heatedArea: _d(_heatedArea),
          residentsCount: _i(_residents),
          roomsCount: _i(_rooms),
          jkuIdentifier: _t(_jku) == previous.jkuIdentifier
              ? null : _t(_jku)?.toUpperCase(),
          gisEls: _t(_els),
          cadastralNumber: _t(_cadastral),
          serviceType: _t(_serviceType),
          status: _status,
          gisAccountType: _accountType,
          gisPremisesType: _premisesType,
          gisDocType: _docType,
          gisPremisesNumber: _t(_premisesNumber),
          gisEntranceNumber: _t(_entranceNumber),
        );
        // OFFLINE: без сети правка ложится в очередь и сразу видна в списке.
        outcome = await offlineAwareWrite(
          preferQueue: true,
          isOffline: ref.read(isOfflineProvider),
          canEditOffline: ref.read(canEditOfflineProvider),
          online: () async {
            final target = await _accounts.onlineTarget(previous.id, _conflictCtrl?.baseVersion);
            ensureCurrent();
            await service.updateAccount(target.id, update, ifUnmodifiedSince: target.version);
          },
          offline: () => _accounts.update(previous.id, update,
              baseVersion: _conflictCtrl?.baseVersion, original: previous.toJson()),
        );
      } else {
        final create = AccountCreate(
          locationId: widget.locationId,
          accountNumber: _number.text.trim(),
          fio: _t(_fio),
          address: _t(_address),
          phone: normalizeRuPhoneForApi(_phone.text),
          email: _t(_email),
          area: _d(_area),
          jkuIdentifier: _t(_jku)?.toUpperCase(),
          gisAccountType: _accountType ?? gisAccountTypes.first,
          serviceType: _t(_serviceType),
          status: _status,
          cadastralNumber: _t(_cadastral),
          roomsCount: _i(_rooms),
          // Тип, номер помещения и подъезд уходят уже при создании:
          // по ним строятся листы «Жилые/Нежилые помещения» шаблона МКД.
          gisPremisesType: _premisesType,
          gisPremisesNumber: _t(_premisesNumber),
          gisEntranceNumber: _t(_entranceNumber),
        );
        outcome = await offlineAwareWrite(
          preferQueue: true,
          isOffline: ref.read(isOfflineProvider),
          canEditOffline: ref.read(canEditOfflineProvider),
          online: () => service.createAccount(create),
          offline: () => _accounts.create(create, locationName: widget.locationName),
        );
      }

      if (outcome == WriteOutcome.queued && mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(offlineSavedMessage),
          backgroundColor: Colors.orange,
        ));
        return;
      }

      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_isEditing ? 'Лицевой счёт обновлён' : 'Лицевой счёт создан'),
          backgroundColor: AppTheme.successGreen,
        ));
      }
    } catch (e) {
      if (_conflictCtrl?.handleHttpConflict(e) == true) {
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_errorText(e)),
          backgroundColor: AppTheme.errorRed,
          duration: const Duration(seconds: 5),
        ));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _errorText(Object e) {
    if (e is StateError) return e.message;
    final serverMessage = serverErrorWithReference(e);
    if (serverMessage != null) return serverMessage;
    if (e is OfflineWriteNotPermitted) return offlineNotPermittedMessage;
    if (e is DioException) {
      final data = e.response?.data;
      String? detail;
      if (data is Map) detail = data['detail']?.toString();
      if (detail != null && detail.startsWith('permission_denied')) {
        return _isEditing
            ? 'Нет права на изменение лицевых счетов'
            : 'Нет права на создание лицевых счетов';
      }
      if (e.response?.statusCode == 409 ||
          (detail != null && detail.toLowerCase().contains('unique'))) {
        return 'Лицевой счёт с таким номером уже есть в этой организации';
      }
      return detail ?? e.message ?? 'Ошибка сети';
    }
    return e.toString();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final perms = ref.watch(permissionStateProvider);
    final serverId = _serverId;
    final premiseTitle = widget.account?.premiseTitle;
    final source = widget.account?.registrySourceLabel;
    final canSave = _isEditing
        ? perms.hasPermission(PermissionKey.accountUpdate) && _conflictCtrl?.hasWarning != true
        : perms.hasPermission(PermissionKey.accountCreate);

    final theme = Theme.of(context);
    final screenW = MediaQuery.sizeOf(context).width;
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    final hasBack = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final showSaveAction = _saving || canSave;
    final titleText = _isEditing ? 'Лицевой счёт' : 'Новый лицевой счёт';
    final titleStyle = theme.appBarTheme.titleTextStyle ??
        TextStyle(
          color: cs.onSurface,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        );
    final saveTextStyle = (theme.filledButtonTheme.style?.textStyle?.resolve({}) ??
            const TextStyle(fontSize: 15))
        .copyWith(fontWeight: FontWeight.w600);

    Size measureText(
      String text,
      TextStyle style, {
      int maxLines = 1,
      double maxWidth = double.infinity,
    }) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: textDirection,
        textScaler: textScaler,
        maxLines: maxLines,
      );
      try {
        painter.layout(maxWidth: maxWidth);
        return painter.size;
      } finally {
        painter.dispose();
      }
    }

    final singleLineTitleW = measureText(titleText, titleStyle).width;
    final saveTextSize = showSaveAction
        ? measureText('Сохранить', saveTextStyle)
        : Size.zero;

    final leadingW = hasBack ? 56.0 : 16.0;
    final helpW = _saving ? 0.0 : 48.0;
    final inlineSaveW = _saving ? 60.0 : (saveTextSize.width + 44.0);
    final inlineAvailW =
        screenW - leadingW - helpW - (showSaveAction ? inlineSaveW : 16.0) - 16.0;
    final compactHeader = showSaveAction && singleLineTitleW > inlineAvailW;

    final centeredActionsW =
        helpW + (!compactHeader && showSaveAction ? inlineSaveW : 4.0);
    final centeredSideW =
        leadingW > centeredActionsW ? leadingW : centeredActionsW;
    final canCenterTitle = !compactHeader &&
        screenW >= 640 &&
        singleLineTitleW <= screenW - 2 * centeredSideW - 16.0;

    final titleMaxW = (compactHeader
            ? screenW - leadingW - helpW - 12.0
            : (canCenterTitle
                ? screenW - 2 * centeredSideW - 16.0
                : inlineAvailW))
        .clamp(120.0, screenW);
    final titleHeight =
        measureText(titleText, titleStyle, maxLines: 3, maxWidth: titleMaxW)
            .height;
    final neededToolbarH = (titleHeight + 16.0).ceilToDouble();
    final toolbarHeight =
        neededToolbarH > kToolbarHeight ? neededToolbarH : kToolbarHeight;

    final saveBtnHeight = (saveTextSize.height + 18.0) > 40.0
        ? (saveTextSize.height + 18.0).ceilToDouble()
        : 40.0;
    final bottomActionHeight = saveBtnHeight + 10.0;

    return Scaffold(
      appBar: AppBar(
        centerTitle: canCenterTitle ? true : false,
        titleSpacing: canCenterTitle ? null : (hasBack ? 0 : 16),
        toolbarHeight: toolbarHeight,
        title: Text(
          titleText,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (!_saving) const AccountantHelpButton(AccountantTopic.account),
          if (!compactHeader) ...[
            if (_saving)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Center(
                  child: SizedBox(
                      width: 20, height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                ),
              )
            else if (canSave)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilledButton(
                  onPressed: _save,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                  child: const Text('Сохранить', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
          ] else
            const SizedBox(width: 4),
        ],
        bottom: compactHeader
            ? PreferredSize(
                preferredSize: Size.fromHeight(bottomActionHeight),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: SizedBox(
                    width: double.infinity,
                    height: saveBtnHeight,
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      style: FilledButton.styleFrom(
                        minimumSize: Size.fromHeight(saveBtnHeight),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      child: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Сохранить',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                    ),
                  ),
                ),
              )
            : null,
      ),
      body: Form(
        key: _formKey,
        autovalidateMode: _showErrors ? AutovalidateMode.always : AutovalidateMode.disabled,
        child: Center(
          child: IosAdaptiveBody(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              // Form проверяет только смонтированные поля. Все разделы
              // короткой формы нужны и при сохранении из верхней панели.
              children: [Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (widget.locationName != null) _buildHouseBadge(cs),
            if (premiseTitle != null)
              Text(premiseTitle, style: Theme.of(context).textTheme.titleMedium),
            if (source != null)
              Text(source, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
            PropertyNote(widget.account?.notes),

            if (serverId != null) ...[
              const SizedBox(height: 8),
              IosGlassCard(
                child: Column(
                  children: [
                    IosNavTile(
                      key: const Key('account_form_dossier_360_tile'),
                      icon: Icons.person_search_rounded,
                      iconColor: AppTheme.systemPurple,
                      title: 'Полное досье 360° (жалобы, оплаты, действия)',
                      subtitle:
                          'Обращения ГИС ЖКХ с текстом жалоб, как платит за услуги, история',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AccountDossier360Screen(
                            accountId: serverId,
                            accountTitle:
                                premiseTitle ?? 'Л/С ${widget.account!.accountNumber}',
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 1, indent: 56),
                    IosNavTile(
                      icon: Icons.badge_rounded,
                      iconColor: AppTheme.accent(context),
                      title: 'Досье и документы жильца',
                      subtitle: 'Анкета собственника, паспорт, ЕГРН, СНИЛС, сканы',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ResidentDossierScreen(
                            accountId: serverId,
                            accountTitle: premiseTitle ?? 'ЛС ${widget.account!.accountNumber}',
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 1, indent: 56),
                    IosNavTile(
                      icon: Icons.campaign_rounded,
                      iconColor: AppTheme.orange(context),
                      title: 'Отправить объявление этому жильцу',
                      subtitle: 'Персональное полноэкранное уведомление в приложение',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AnnouncementEditorScreen(
                            initialTargetType: 'account',
                            initialAccountId: serverId,
                            initialAccountLabel:
                                premiseTitle ?? 'ЛС ${widget.account!.accountNumber}${widget.account!.fio != null ? ' · ${widget.account!.fio}' : ''}',
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_conflictCtrl != null)
              LiveConflictBanner(
                controller: _conflictCtrl!,
                entityLabel: 'Лицевой счёт',
                onCloseDeleted: () => Navigator.of(context).pop(false),
              ),

            // ─── Основное ───
            _header('Основное'),
            _card([
              _field(_number, 'Номер лицевого счёта',
                  icon: Icons.pin, iconColor: Colors.blue,
                  hint: premiseTitle == null ? '00102900170' : 'Номер не присвоен',
                  required: premiseTitle == null,
                  stackOnNarrow: true,
                  help: 'Уникален внутри организации',
                  validator: (v) => premiseTitle == null && (v == null || v.trim().isEmpty)
                      ? 'Укажите номер счёта'
                      : null),
              _divider(),
              _field(_fio, 'ФИО владельца',
                  icon: Icons.person_outline, iconColor: Colors.indigo,
                  stackOnNarrow: true,
                  hint: 'Иванова Мария Петровна'),
              if (_possibleOtherResidents.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: Container(
                    key: const Key('account_form_other_residents_banner'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.orange(context).withAlpha(22),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.orange(context).withAlpha(90),
                        width: 0.7,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.person_add_alt_1_rounded,
                              size: 16,
                              color: AppTheme.orange(context),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Возможно проживает другой человек (из ГИС ЖКХ):',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.orange(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        for (final item in _possibleOtherResidents)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              '• ${item['fio'] ?? ''}'
                              '${item['phone'] != null && item['phone'].toString().isNotEmpty ? ' · ${formatRuPhoneDisplay(item['phone'].toString())}' : ''}'
                              ' (обращений: ${item['appeals_count'] ?? 1})',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              _divider(),
              _field(_address, 'Адрес помещения',
                  icon: Icons.place_outlined, iconColor: Colors.red,
                  hint: 'ул. Ленина, д. 27, кв. 1', maxLines: 2,
                  stackOnNarrow: true,
                  help: 'Если указать «кв. N», номер помещения '
                      'подставится в выгрузку ГИС автоматически'),
              _divider(),
              _buildStatusRow(cs),
              _divider(),
              _buildServiceRow(cs),
            ]),

            // ─── Контакты ───
            _header('Контакты'),
            _card([
              _field(_phone, 'Основной телефон',
                  icon: Icons.phone_outlined, iconColor: Colors.green,
                  hint: '+7 (999) 123-45-67',
                  stackOnNarrow: true,
                  keyboard: TextInputType.phone,
                  inputFormatters: const [RuPhoneInputFormatter()],
                  validator: validateRuPhoneOptional),
              if (serverId != null) ...[
                _divider(),
                _buildExtraPhonesBlock(cs, canSave: canSave),
              ],
              _divider(),
              _field(_email, 'Email',
                  icon: Icons.alternate_email, iconColor: Colors.teal,
                  hint: 'mail@example.ru',
                  stackOnNarrow: true,
                  keyboard: TextInputType.emailAddress,
                  validator: (v) {
                    final s = v?.trim() ?? '';
                    if (s.isEmpty) return null;
                    return (s.contains('@') && s.contains('.'))
                        ? null
                        : 'Некорректный email';
                  }),
            ]),

            // ─── Площади ───
            _header('Площади и проживающие'),
            _card([
              _field(_area, 'Общая площадь',
                  required: gisAccountAreaError(null, _accountType) != null,
                  stackOnNarrow: true,
                  validator: (v) => gisAccountAreaError(v, _accountType),
                  icon: Icons.square_foot, iconColor: Colors.blue,
                  suffix: 'м²', number: true),
              _divider(),
              _field(_rooms, 'Комнат',
                  icon: Icons.meeting_room_outlined, iconColor: Colors.orange,
                  number: true),
              // Жилая и отапливаемая площадь, проживающие есть только в
              // AccountUpdate: при создании сервер их не принимает.
              if (_isEditing) ...[
                _divider(),
                _field(_livingArea, 'Жилая площадь',
                    icon: Icons.bed_outlined, iconColor: Colors.purple,
                    suffix: 'м²', number: true),
                _divider(),
                _field(_heatedArea, 'Отапливаемая площадь',
                    icon: Icons.thermostat, iconColor: Colors.deepOrange,
                    suffix: 'м²', number: true),
                _divider(),
                _field(_residents, 'Проживающих',
                    icon: Icons.people_outline, iconColor: Colors.brown,
                    number: true),
              ],
            ]),
            if (!_isEditing)
              _hint('Жилую и отапливаемую площадь, количество проживающих '
                  'можно будет заполнить сразу после создания счёта.'),

            // ─── ГИС ЖКХ ───
            _header('Данные для ГИС ЖКХ',
                filled: _gisFilledCount, total: _gisTotalCount),
            _card([
              _buildPickerRow(
                Icons.badge_outlined, Colors.deepPurple,
                'Тип лицевого счёта', _accountType, gisAccountTypes,
                (v) => setState(() { _accountType = v; _conflictCtrl?.markDirty('gis_account_type'); }),
                help: 'Для управляющей организации — «ЛС УО»',
              ),
              _divider(),
              _buildPickerRow(
                Icons.door_front_door_outlined, Colors.brown,
                'Тип помещения', _premisesType, gisPremisesTypes,
                (v) => setState(() { _premisesType = v; _conflictCtrl?.markDirty('gis_premises_type'); }),
              ),
              _divider(),
              // «Подъезд» — колонка C листа «Жилые помещения» шаблона
              // импорта сведений о МКД. Если подъезды дома заведены,
              // выбираем номер из них: портал связывает помещение с
              // подъездом ДОСЛОВНО по номеру, и «1 подъезд» вместо «1»
              // ломает связь. Пусто = помещение с отдельным входом.
              if (_entranceOptions.isNotEmpty)
                _buildPickerRow(
                  Icons.meeting_room_outlined, Colors.teal,
                  'Подъезд', _t(_entranceNumber), _entranceOptions,
                  (v) => setState(() => _entranceNumber.text = v ?? ''),
                  help: 'Из подъездов дома. Пусто — отдельный вход',
                )
              else
                _field(_entranceNumber, 'Подъезд',
                    icon: Icons.meeting_room_outlined, iconColor: Colors.teal,
                    hint: '1',
                    help: 'Подъезды дома не заведены — впишите номер'),
              _divider(),
              _field(_premisesNumber, 'Номер помещения',
                  icon: Icons.tag, iconColor: Colors.cyan, hint: '12',
                  help: 'По нему портал связывает счёт с квартирой'),
              if (_isEditing) ...[
                _divider(),
                _buildPickerRow(
                  Icons.description_outlined, Colors.blueGrey,
                  'Вид документа', _docType, gisDocumentTypes,
                  (v) => setState(() { _docType = v; _conflictCtrl?.markDirty('gis_doc_type'); }),
                ),
              ],
            ]),

            // ─── Идентификаторы ───
            _header('Идентификаторы'),
            _card([
              _field(_jku, 'Идентификатор ЖКУ',
                  validator: (v) => _isEditing && _t(_jku) == widget.account?.jkuIdentifier
                      ? null : gisJkuError(v),
                  icon: Icons.qr_code_2, iconColor: Colors.purple,
                  hint: '80РС558347-01',
                  stackOnNarrow: true,
                  help: 'Присваивает портал ГИС. Можно оставить пустым'),
              if (_isEditing) ...[
                _divider(),
                _field(_els, 'Единый лицевой счёт (ЕЛС)',
                    icon: Icons.account_balance_outlined,
                    iconColor: Colors.indigo,
                    stackOnNarrow: true),
              ],
              _divider(),
              _field(_cadastral, 'Кадастровый номер',
                  icon: Icons.map_outlined, iconColor: Colors.green,
                  hint: '05:40:000123:456',
                  stackOnNarrow: true,
                  help: 'Помещения, а не дома'),
            ]),

            // ─── Переходы на отдельные экраны ───
            if (_isEditing) ...[
              _header('Ещё сведения'),
              _card([
                _buildLinkRow(
                  Icons.account_balance,
                  Colors.deepPurple,
                  'Все поля ГИС ЖКХ',
                  'СНИЛС, документ, доля, привязка к ЕГРП',
                  _openGis,
                ),
                _divider(),
                _buildLinkRow(
                  Icons.meeting_room,
                  Colors.teal,
                  'Комнаты и основания',
                  'комнаты коммуналки, договоры найма и ТКО',
                  _openDetails,
                ),
                if (serverId != null) ...[
                  _divider(),
                  _buildLinkRow(
                    Icons.add_business_outlined,
                    Colors.indigo,
                    'Дополнительные услуги',
                    _extraSubtitle,
                    _openExtraServices,
                  ),
                  _divider(),
                  _buildLinkRow(
                    Icons.calculate_outlined,
                    Colors.blue,
                    'Режимы и расчёт начислений',
                    'формулы по услугам, нормативы, показания',
                    () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => ResourceRulesScreen(
                        accountId: serverId, accountTitle: 'ЛС ${_number.text}',
                      ),
                    )),
                  ),
                ],
                if (perms.hasPermission(PermissionKey.accountRead)) ...[
                  _divider(),
                  _buildLinkRow(
                    Icons.receipt_long_outlined,
                    Colors.green,
                    'Платёжные документы',
                    'история начислений и оплат по счёту',
                    _openPaymentHistory,
                  ),
                ],
              ]),
            ] else
              _hint('Комнаты, основания договоров и остальные поля ГИС ЖКХ '
                  'станут доступны после создания счёта.'),

            const SizedBox(height: 22),
            if (canSave)
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: Icon(_isEditing ? Icons.check : Icons.add),
                  label: Text(_isEditing ? 'Сохранить' : 'Создать счёт'),
                ),
              )
            else
              _hint(_isEditing
                  ? 'Нет права на изменение лицевых счетов'
                  : 'Нет права на создание лицевых счетов'),
              ])],
            ),
          ),
        ),
      ),
    );
  }

  Color _placeholderTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFB4B4BC) : const Color(0xFF52525B);
  }

  Color _readableGreen(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFF4CD964) : const Color(0xFF1B7A34);
  }

  Color _readableOrange(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFFFB85C) : const Color(0xFF9A4E00);
  }

  /// Плашка с домом: оператор должен видеть, куда попадёт счёт.
  Widget _buildHouseBadge(ColorScheme cs) => IosGlassCard(
        tintColor: AppTheme.accent(context),
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            IosSquircleIcon(
              icon: Icons.home_rounded,
              color: AppTheme.accent(context),
              size: 34,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Дом',
                      style: TextStyle(
                          fontSize: 12, color: AppTheme.secondaryText(context))),
                  Text(widget.locationName!,
                      style: const TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ],
        ),
      );

  /// Статус счёта.
  ///
  /// Списком, а не сегментами: «Приостановлен» в три сегмента по
  /// ширине телефона не влезает, а обрезать название статуса нельзя.
  /// Текущее значение подсвечено цветом — видно без чтения.
  Widget _buildStatusRow(ColorScheme cs) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final placeholderColor = _placeholderTextColor(context);
    final color = switch (_status) {
      'Активный' => _readableGreen(context),
      'Закрыт' => AppTheme.red(context),
      'Приостановлен' => _readableOrange(context),
      _ => placeholderColor,
    };
    Future<void> pickStatus() async {
      final picked = await _pickOne(
        title: 'Статус счёта',
        current: _status ?? '',
        emptyLabel: 'Не указан',
        options: [for (final s in _statuses) _Option(s, s)],
      );
      if (!mounted || picked == null) return;
      setState(() => _status = picked.isEmpty ? null : picked);
      _conflictCtrl?.markDirty('status');
    }

    if (MediaQuery.sizeOf(context).width < 380 ||
        MediaQuery.textScalerOf(context).scale(14) >= 18) {
      return _buildValueRow(
        Icons.toggle_on_outlined, Colors.amber, 'Статус', _status ?? 'Не указан',
        isEmpty: _status == null,
        onTap: pickStatus,
      );
    }
    return InkWell(
      onTap: pickStatus,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            _iconChip(Icons.toggle_on_outlined, Colors.amber),
            const SizedBox(width: 12),
            Expanded(
              child: Text('Статус',
                  style: TextStyle(fontSize: 15, color: cs.onSurface)),
            ),
            const SizedBox(width: 8),
            if (_status != null)
              IosStatusPill(label: _status!, color: color, showDot: true)
            else
              Text('Не указан',
                  style: TextStyle(
                      fontSize: 14,
                      fontStyle: FontStyle.italic,
                      color: placeholderColor)),
            const SizedBox(width: 4),
            Icon(Icons.unfold_more,
                size: 18, color: cs.onSurface.withAlpha(isDark ? 155 : 145)),
          ],
        ),
      ),
    );
  }

  /// Тип услуги — выбором из списка услуг приложения.
  ///
  /// Было свободное поле: оператор писал «отопление», «Отопл.», и
  /// значения не сходились между счетами.
  Widget _buildServiceRow(ColorScheme cs) {
    final current = _serviceType.text.trim();
    return _buildValueRow(
      Icons.local_fire_department_outlined,
      Colors.deepOrange,
      'Тип услуги',
      current.isEmpty ? 'Не указан' : current,
      isEmpty: current.isEmpty,
      onTap: () async {
        final picked = await _pickOne(
          title: 'Тип услуги',
          current: current,
          emptyLabel: 'Не указан',
          options: _serviceOptions,
        );
        if (picked != null) {
          setState(() => _serviceType.text = picked);
        }
      },
    );
  }

  void _openGis() {
    final model = widget.account;
    if (model == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AccountGisScreen(account: model)),
    );
  }

  /// Подпись строки «Дополнительные услуги» в карточке: что подключено.
  String get _extraSubtitle {
    if (_extraLoading) return 'загрузка…';
    final active = _extraServices
        .where((item) => item['subscribed'] == true)
        .map((item) => item['name'] as String)
        .toList();
    if (active.isEmpty) return 'автостоянка, видеонаблюдение — не подключены';
    return active.join(', ');
  }

  /// Подключение дополнительных услуг этому счёту.
  ///
  /// Начисление по ним идёт ТОЛЬКО подключённым: автостоянка есть у
  /// части квартир дома. Касса показывает подключённые услуги в
  /// карточке документа и принимает по ним оплату.
  Future<void> _openExtraServices() async {
    final id = _serverId;
    if (id == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (_) => _AccountExtraServicesSheet(accountId: id),
    );
    await _loadExtraServices();
  }

  Future<void> _loadExtraServices({bool silent = false}) async {
    if (!mounted) return;
    final request = ++_servicesRequest;
    final id = _serverId;
    if (id == null) return;
    if (!silent) setState(() => _extraLoading = true);
    try {
      final resp = await ref
          .read(dioProvider)
          .get('/extra-services/accounts/$id');
      final items = (resp.data['items'] as List?) ?? [];
      if (_serverId != id || request != _servicesRequest) return;
      setState(() {
        _extraServices = items.cast<Map<String, dynamic>>();
        _extraLoading = false;
      });
    } catch (_) {
      if (_serverId != id || request != _servicesRequest) return;
      setState(() => _extraLoading = false);
    }
  }

  Future<void> _loadExtraPhones({bool silent = false}) async {
    if (!mounted) return;
    final request = ++_phonesRequest;
    final id = _serverId;
    if (id == null) return;
    if (!silent) setState(() => _extraPhonesLoading = true);
    try {
      final resp = await ref.read(dioProvider).get('/accounts/$id/phones');
      final data = resp.data;
      final rawItems = data is Map ? (data['items'] as List? ?? const []) : const [];
      final list = rawItems
          .whereType<Map>()
          .map((e) => AccountPhoneItem.fromJson(e.cast<String, dynamic>()))
          .toList();
      final otherRes = data is Map
          ? ((data['possible_other_residents'] as List?) ?? const [])
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
          : const <Map<String, dynamic>>[];
      final serverUpdatedAt =
          data is Map ? data['updated_at']?.toString() : null;
      if (_serverId != id || request != _phonesRequest) return;
      if (!silent && _conflictCtrl?.isDirty == false && _conflictCtrl?.baseVersion == null) {
        _conflictCtrl?.setBaseVersion(serverUpdatedAt);
      }
      setState(() {
        _extraPhones = list;
        _possibleOtherResidents = otherRes;
        _extraPhonesLoading = false;
      });
    } catch (_) {
      if (_serverId != id || request != _phonesRequest) return;
      setState(() => _extraPhonesLoading = false);
    }
  }

  Future<void> _addOrEditExtraPhone([AccountPhoneItem? existing]) async {
    final id = _serverId;
    if (id == null) return;
    final saved = await showAccountExtraPhoneEditorDialog(
      context: context,
      ref: ref,
      accountId: id,
      existing: existing,
    );
    if (saved != null && _serverId == id) {
      if (saved.isPrimary) {
        _suppressDirty = true;
        _phone.text = formatRuPhoneDisplay(saved.phone);
        _suppressDirty = false;
        _conflictCtrl?.markClean('phone');
      }
      await _loadExtraPhones();
    }
  }

  Future<void> _deleteExtraPhone(AccountPhoneItem item) async {
    final id = _serverId;
    if (id == null) return;
    try {
      final resp = await ref
          .read(whatsappBroadcastServiceProvider)
          .deleteAccountExtraPhone(id, item.id);
      if (_serverId != id) return;
      if (resp['primary_phone_cleared'] == true) {
        _suppressDirty = true;
        _phone.text = '';
        _suppressDirty = false;
        _conflictCtrl?.markClean('phone');
      }
      final updatedAt = resp['updated_at']?.toString();
      if (updatedAt != null && updatedAt.isNotEmpty) {
        _conflictCtrl?.setBaseVersion(updatedAt);
      }
      setState(() {
        _extraPhones = _extraPhones.where((e) => e.id != item.id).toList();
      });
    } catch (e) {
      if (!mounted || _serverId != id) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Не удалось удалить номер: ${_errorText(e)}'),
        backgroundColor: AppTheme.errorRed,
      ));
    }
  }

  Widget _buildExtraPhonesBlock(ColorScheme cs, {required bool canSave}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _iconChip(Icons.contact_phone_outlined, Colors.teal),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Дополнительные номера (${_extraPhones.length})',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                    if (!_extraPhones.any((ep) => ep.isGisImport))
                      Text(
                        'Мать, отец, брат, родственники, квартирант',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.secondaryText(context),
                        ),
                      ),
                  ],
                ),
              ),
              if (canSave)
                TextButton.icon(
                  key: const Key('account_form_add_extra_phone_btn'),
                  onPressed: () => _addOrEditExtraPhone(),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Добавить', style: TextStyle(fontSize: 12.5)),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  ),
                ),
            ],
          ),
          if (_extraPhonesLoading)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(minHeight: 2),
            )
          else if (_extraPhones.isNotEmpty) ...[
            if (_extraPhones.any((ep) => ep.isGisCandidate))
              Text(gisApplicantPhoneHint, style: Theme.of(context).textTheme.bodySmall),
            if (_extraPhones.any((ep) => ep.isGisOwnerMatch))
              Text(gisOwnerMatchHint, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            for (final ep in _extraPhones)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withAlpha(105),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: cs.onSurface.withAlpha(22), width: 0.7),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  ep.displayTitle,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  overflow: ep.isGisImport ? TextOverflow.visible : TextOverflow.ellipsis,
                                ),
                              ),
                              if (ep.isPrimary) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.green(context).withAlpha(28),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    'Основной',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.green(context),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          Text(
                            ep.phoneDisplay ?? ep.phone,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: cs.onSurface.withAlpha(195),
                            ),
                          ),
                          if (ep.gisWhatsappStatus case final status?)
                            Text(status, style: Theme.of(context).textTheme.labelMedium),
                          if (ep.note != null && ep.note!.trim().isNotEmpty)
                            Text(
                              ep.note!,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.secondaryText(context),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (canSave) ...[
                      IconButton(
                        tooltip: 'Изменить',
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _addOrEditExtraPhone(ep),
                      ),
                      IconButton(
                        tooltip: 'Удалить',
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: AppTheme.red(context),
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _deleteExtraPhone(ep),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _openPaymentHistory() async {
    final model = widget.account;
    if (model == null) return;
    bool sameAccount() =>
        _sameOwner && widget.account?.id == model.id &&
        ref.read(permissionStateProvider).hasPermission(PermissionKey.accountRead);
    if (!sameAccount()) return;
    Future<Response> readDocuments() async {
      final id = await _accounts.resolveId(model.id);
      if (!sameAccount() || id == null || id <= 0) {
        throw const FormatException('Проверьте лицевой счёт.');
      }
      final response = await ref.read(dioProvider).get('/payment-documents/by-account/$id');
      if (response.data is! List) throw const FormatException();
      return response;
    }

    // Размер листа меняется при повороте и открытии клавиатуры.
    // Новый запрос нужен только после явного повтора.
    Future<Response>? request;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.72,
        child: Consumer(builder: (_, scope, _) {
          if (!scope.watch(permissionStateProvider).hasPermission(PermissionKey.accountRead) ||
              scope.watch(tenantSessionProvider) != _session || !sameAccount()) {
            request = null;
            return const Center(child: Text('Лицевой счёт недоступен'));
          }
          return StatefulBuilder(builder: (ctx, update) => FutureBuilder<Response>(
            future: request ??= readDocuments(),
            builder: (ctx, snap) {
              return Column(
                children: [
                  IosSheetHeader(
                    title: 'Платёжные документы',
                    subtitle: model.premiseTitle ?? 'Л/С ${model.accountNumber}',
                    icon: Icons.receipt_long_rounded,
                    iconColor: AppTheme.green(ctx),
                    onClose: () => Navigator.pop(ctx),
                  ),
                  Expanded(
                    child: snap.connectionState == ConnectionState.waiting
                        ? const Center(child: CircularProgressIndicator())
                        : snap.hasError
                            ? SingleChildScrollView(child: IosEmptyState(
                                icon: Icons.error_outline_rounded,
                                iconColor: AppTheme.red(ctx),
                                title: 'Не удалось загрузить документы',
                                subtitle: ErrorMessageMapper.map(snap.error!),
                                action: TextButton.icon(
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Повторить загрузку'),
                                  onPressed: () {
                                    if (sameAccount() && snap.connectionState == ConnectionState.done) {
                                      update(() => request = null);
                                    }
                                  },
                                ),
                              ))
                            : Builder(builder: (_) {
                                final docs = (snap.data?.data as List? ?? [])
                                    .whereType<Map>()
                                    .map((e) => Map<String, dynamic>.from(e))
                                    .toList();
                                if (docs.isEmpty) {
                                  return IosEmptyState(
                                    icon: Icons.receipt_long_rounded,
                                    iconColor: AppTheme.green(ctx),
                                    title: 'Платёжных документов нет',
                                    subtitle: 'По этому лицевому счёту ещё не было начислений',
                                  );
                                }
                                return ListView.separated(
                                  padding: const EdgeInsets.all(14),
                                  itemCount: docs.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                                  itemBuilder: (_, i) {
                                    final d = docs[i];
                                    final id = d['id'] as int?;
                                    final period = d['period_date']?.toString() ?? '—';
                                    final charged = (d['total_charged'] as num?)?.toDouble() ?? 0;
                                    final paid = (d['total_paid'] as num?)?.toDouble() ?? 0;
                                    final debt = (d['total_debt_end'] as num?)?.toDouble() ?? 0;
                                    final color = debt > 0 ? AppTheme.red(ctx) : AppTheme.green(ctx);
                                    return IosGlassCard(
                                      child: ListTile(
                                        dense: true,
                                        leading: IosSquircleIcon(
                                          icon: debt > 0 ? Icons.warning_amber_rounded : Icons.check_rounded,
                                          color: color,
                                          size: 32,
                                        ),
                                        title: Text(period, style: const TextStyle(fontWeight: FontWeight.w600)),
                                        subtitle: Text(
                                          'Начислено: ${formatRubForUi(charged, trimZeroCents: true)} · Оплачено: ${formatRubForUi(paid, trimZeroCents: true)}',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        trailing: Text(
                                          formatRubForUi(debt, trimZeroCents: true),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: color,
                                          ),
                                        ),
                                        onTap: id == null
                                            ? null
                                            : () {
                                                if (!sameAccount() || ModalRoute.isCurrentOf(ctx) != true) return;
                                                Navigator.pop(ctx);
                                                Navigator.of(context).push(
                                                  MaterialPageRoute(
                                                    builder: (_) => CashierDetailScreen(docId: id),
                                                  ),
                                                );
                                              },
                                      ),
                                    );
                                  },
                                );
                              }),
                  ),
                ],
              );
            },
          ));
        }),
      ),
    );
  }

  void _openDetails() {
    final model = widget.account;
    if (model == null) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AccountDetailsScreen(
        accountId: model.id,
        accountTitle: model.premiseTitle ?? 'ЛС ${model.accountNumber}',
        accountNumber: model.accountNumber,
        premisesType: _premisesType,
      ),
    ));
  }

  /// Услуги приложения. Коды те же, что в начислениях и отчётах.
  static const _serviceOptions = <_Option>[
    _Option('Отопление', 'Отопление'),
    _Option('Горячая вода', 'Горячая вода'),
    _Option('Техобслуживание', 'Техобслуживание'),
    _Option('ТБО', 'ТБО'),
    _Option('ОДН Электричество', 'ОДН Электричество'),
    _Option('ОДН Вода', 'ОДН Вода'),
  ];

  int get _gisTotalCount => _isEditing ? 5 : 4;

  /// Сколько полей секции ГИС заполнено — для счётчика в заголовке.
  int get _gisFilledCount {
    var filled = 0;
    if (_accountType != null) filled++;
    if (_premisesType != null) filled++;
    if (_premisesNumber.text.trim().isNotEmpty) filled++;
    if (_entranceNumber.text.trim().isNotEmpty) filled++;
    if (_isEditing && _docType != null) filled++;
    return filled;
  }

  /// Варианты выбора подъезда.
  ///
  /// К подъездам дома добавляем уже сохранённый номер, если его в списке
  /// нет: иначе значение счёта («1а» при подъездах 1..4) пропало бы из
  /// поля и оператор решил бы, что подъезд не заполнен.
  List<String> get _entranceOptions {
    final current = _entranceNumber.text.trim();
    if (_houseEntrances.isEmpty) return const [];
    if (current.isEmpty || _houseEntrances.contains(current)) {
      return _houseEntrances;
    }
    return [..._houseEntrances, current];
  }

  Widget _header(String text, {int? filled, int? total}) {
    final secondaryColor = AppTheme.secondaryText(context);
    final showCounter = filled != null && total != null && total > 0;
    final complete = showCounter && filled == total;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
                color: secondaryColor,
              ),
            ),
          ),
          if (showCounter)
            IosStatusPill(
              label: complete ? '✓ заполнено' : '$filled из $total',
              color: complete ? _readableGreen(context) : secondaryColor,
            ),
        ],
      ),
    );
  }

  /// Секция-карточка: группирует поля, как в карточке дома.
  Widget _card(List<Widget> children) => IosGlassCard(
        child: Column(children: children),
      );

  Widget _divider() => Divider(
        height: 0.75,
        thickness: 0.75,
        indent: 56,
        endIndent: 16,
        color: Theme.of(context).colorScheme.onSurface.withAlpha(16),
      );

  Widget _hint(String text) {
    final secondaryColor = AppTheme.secondaryText(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.info_outline_rounded,
              size: 15,
              color: secondaryColor,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.38,
                color: secondaryColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconChip(IconData icon, Color color) => IosSquircleIcon(
        icon: icon,
        color: color,
        size: 30,
      );

  /// Строка «название — значение», которое выбирают нажатием.
  ///
  /// Цвет значения — из темы. В карточке дома такой же код был прибит
  /// к `Colors.white`, и на светлой теме значения были не видны;
  /// повторять эту ошибку здесь нельзя.
  Widget _buildValueRow(
    IconData icon,
    Color iconColor,
    String label,
    String value, {
    required VoidCallback onTap,
    bool isEmpty = false,
    String? help,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryColor = AppTheme.secondaryText(context);
    final placeholderColor = _placeholderTextColor(context);
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14.0;
    final stackRow =
        MediaQuery.sizeOf(context).width < 380 && textScale >= 1.35;

    final valueText = Text(
      value,
      textAlign: stackRow ? TextAlign.left : TextAlign.right,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 14,
        color: isEmpty ? placeholderColor : cs.onSurface,
        fontWeight: isEmpty ? FontWeight.normal : FontWeight.w500,
        fontStyle: isEmpty ? FontStyle.italic : FontStyle.normal,
      ),
    );

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: stackRow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: help == null
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.start,
                    children: [
                      _iconChip(icon, iconColor),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(label,
                                style: TextStyle(
                                    fontSize: 15, color: cs.onSurface)),
                            if (help != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(help,
                                    style: TextStyle(
                                        fontSize: 12.5,
                                        height: 1.35,
                                        color: secondaryColor)),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.unfold_more,
                          size: 18,
                          color: cs.onSurface.withAlpha(isDark ? 155 : 145)),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 42, top: 6),
                    child: valueText,
                  ),
                ],
              )
            : Row(
                children: [
                  _iconChip(icon, iconColor),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(label,
                            style: TextStyle(fontSize: 15, color: cs.onSurface)),
                        if (help != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(help,
                                style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.35,
                                    color: secondaryColor)),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: valueText,
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.unfold_more,
                      size: 18,
                      color: cs.onSurface.withAlpha(isDark ? 155 : 145)),
                ],
              ),
      ),
    );
  }

  /// Выбор значения ГИС из справочника.
  Widget _buildPickerRow(
    IconData icon,
    Color iconColor,
    String label,
    String? value,
    List<String> options,
    ValueChanged<String?> onChanged, {
    String? help,
  }) =>
      _buildValueRow(
        icon,
        iconColor,
        label,
        value ?? 'Не указан',
        isEmpty: value == null,
        help: help,
        onTap: () async {
          final picked = await _pickOne(
            title: label,
            current: value ?? '',
            emptyLabel: 'Не указан',
            options: [for (final o in options) _Option(o, o)],
          );
          if (picked != null) onChanged(picked.isEmpty ? null : picked);
        },
      );

  /// Переход на отдельный экран.
  Widget _buildLinkRow(
    IconData icon,
    Color iconColor,
    String label,
    String description,
    VoidCallback onTap,
  ) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            _iconChip(icon, iconColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label,
                      style: TextStyle(fontSize: 15, color: cs.onSurface)),
                  const SizedBox(height: 3),
                  Text(description,
                      style: TextStyle(
                          fontSize: 12.5,
                          height: 1.3,
                          color: AppTheme.secondaryText(context))),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                size: 20, color: cs.onSurface.withAlpha(isDark ? 130 : 120)),
          ],
        ),
      ),
    );
  }

  /// Выбор одного значения листом снизу, с отметкой текущего.
  ///
  /// Вместо DropdownButtonFormField: у «Вида документа» 21 значение,
  /// и в выпадающем списке они не читались — текст был 12.5 пункта и
  /// обрезался по ширине строки.
  Future<String?> _pickOne({
    required String title,
    required String current,
    required List<_Option> options,
    String emptyLabel = 'Не указано',
  }) {
    final accent = AppTheme.accent(context);
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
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
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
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
                          trailing: option.value == current
                              ? Icon(Icons.check_rounded, color: accent)
                              : null,
                          onTap: () => Navigator.pop(ctx, option.value),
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
  /// Поле ввода строкой: иконка, название, значение справа.
  ///
  /// Единый вид с полями выбора. Раньше часть полей была рамками
  /// `OutlineInputBorder`, часть — выпадающими списками с текстом 12.5
  /// пункта, и экран выглядел набором разнородных элементов.
  Widget _field(
    TextEditingController controller,
    String label, {
    required IconData icon,
    required Color iconColor,
    String? hint,
    String? help,
    String? suffix,
    int maxLines = 1,
    bool number = false,
    bool required = false,
    bool stackOnNarrow = false,
    TextInputType? keyboard,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
  }) {
    final cs = Theme.of(context).colorScheme;
    final secondaryColor = AppTheme.secondaryText(context);
    final placeholderColor = _placeholderTextColor(context);
    final screenW = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14.0;
    final stacked =
        (stackOnNarrow && screenW < 520) || (screenW < 400 && textScale >= 1.35);
    final labelBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            text: label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: cs.onSurface,
            ),
            children: [
              // Обязательное поле — звёздочкой цветом ошибки:
              // так заметнее, чем «*» внутри названия.
              if (required)
                TextSpan(
                  text: ' *',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: cs.error,
                  ),
                ),
            ],
          ),
        ),
        if (help != null)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(help,
                style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: secondaryColor)),
          ),
      ],
    );
    final inputField = TextFormField(
      controller: controller,
      focusNode: _fieldFocus.putIfAbsent(controller, FocusNode.new),
      maxLines: maxLines,
      textAlign: stacked ? TextAlign.left : TextAlign.right,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : keyboard,
      inputFormatters: inputFormatters,
      style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: cs.onSurface),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 14, color: placeholderColor),
        suffixText: suffix,
        suffixStyle: TextStyle(fontSize: 13.5, color: secondaryColor),
        isDense: true,
        contentPadding: stacked
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 11)
            : const EdgeInsets.symmetric(vertical: 10),
        border: stacked ? null : InputBorder.none,
        errorMaxLines: 5,
        errorStyle: const TextStyle(fontSize: 12, height: 1.25),
      ),
      onChanged: (_) {
        // Счётчик «заполнено N из M» должен меняться сразу.
        if (controller == _premisesNumber ||
            controller == _entranceNumber) {
          setState(() {});
        }
      },
      validator: validator ??
          (number
              ? (v) {
                  final s = v?.trim() ?? '';
                  if (s.isEmpty) return null;
                  return double.tryParse(s.replaceAll(',', '.')) == null
                      ? 'Нужно число'
                      : null;
                }
              : null),
    );
    if (stacked) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: help == null
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                _iconChip(icon, iconColor),
                const SizedBox(width: 12),
                Expanded(child: labelBlock),
              ],
            ),
            SizedBox(height: help == null ? 8 : 10),
            inputField,
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _iconChip(icon, iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: labelBlock,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: inputField,
          ),
        ],
      ),
    );
  }
}

/// Вариант выбора: что уйдёт в базу и что видит оператор.
class _Option {
  final String value;
  final String label;

  const _Option(this.value, this.label);
}


/// Подключение дополнительных услуг конкретному лицевому счёту.
///
/// Услуги заводятся в справочнике («Настройки → Дополнительные
/// услуги»), здесь только переключатель «начислять / не начислять»
/// этому счёту. Отключение не удаляет историю: долг по прошлым
/// периодам остаётся, и касса продолжает показывать услугу, пока он не
/// закрыт.
class _AccountExtraServicesSheet extends ConsumerStatefulWidget {
  const _AccountExtraServicesSheet({required this.accountId});

  final int accountId;

  @override
  ConsumerState<_AccountExtraServicesSheet> createState() =>
      _AccountExtraServicesSheetState();
}

class _AccountExtraServicesSheetState
    extends ConsumerState<_AccountExtraServicesSheet>
    with RealtimeScreenMixin<_AccountExtraServicesSheet> {
  int _request = 0;
  List<Map<String, dynamic>> _catalog = [];
  Map<String, Map<String, dynamic>> _mine = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    subscribeRealtime(
      const {'extra_service', 'account_extra_service', 'extra_service_subscriber'},
      readsFromServer: true,
      onEvents: (_) => _load(silent: true),
    );
  }

  Future<void> _load({bool silent = false}) async {
    if (!mounted) return;
    final request = ++_request;
    setState(() {
      if (!silent) _loading = true;
      _error = null;
    });
    try {
      final dio = ref.read(dioProvider);
      final results = await Future.wait([
        dio.get('/extra-services/', queryParameters: {'active_only': true}),
        dio.get('/extra-services/accounts/${widget.accountId}'),
      ]);
      final all = ((results[0].data['items'] as List?) ?? [])
          .cast<Map<String, dynamic>>();
      final mine = ((results[1].data['items'] as List?) ?? [])
          .cast<Map<String, dynamic>>();
      if (!mounted || request != _request) return;
      setState(() {
        _catalog = all;
        _mine = {for (final item in mine) item['code'] as String: item};
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        if (!silent || _catalog.isEmpty) _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _toggle(Map<String, dynamic> service, bool connect) async {
    final dio = ref.read(dioProvider);
    try {
      if (connect) {
        await dio.post(
          '/extra-services/${service['id']}/subscribers',
          data: {
            'account_ids': [widget.accountId],
          },
        );
      } else {
        await dio.delete(
          '/extra-services/${service['id']}/subscribers/${widget.accountId}',
        );
      }
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$e'),
        backgroundColor: AppTheme.red(context),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IosSheetHeader(
            title: 'Дополнительные услуги',
            subtitle: 'Тариф задаётся на экране «Тарифы»',
            icon: Icons.add_business_rounded,
            iconColor: Colors.indigo,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  IosEmptyState(
                    icon: Icons.error_outline_rounded,
                    iconColor: AppTheme.red(context),
                    title: 'Ошибка загрузки',
                    subtitle: _error!,
                  )
                else if (_catalog.isEmpty)
                  const IosEmptyState(
                    icon: Icons.add_business_rounded,
                    iconColor: Colors.indigo,
                    title: 'Справочник пуст',
                    subtitle: 'Заведите услугу в «Настройки → Дополнительные услуги».',
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 420),
                    child: SingleChildScrollView(
                      child: IosGroupedSection(
                        dividerIndent: 16,
                        children: [
                          for (final service in _catalog)
                            Builder(builder: (_) {
                              final mine = _mine[service['code']];
                              final connected = mine?['subscribed'] == true;
                              final rate = (service['tariff_rate'] as num?)?.toDouble();
                              return SwitchListTile.adaptive(
                                value: connected,
                                onChanged: (v) => _toggle(service, v),
                                title: Text(service['name'] ?? service['code']),
                                subtitle: Text(
                                  rate != null
                                      ? 'Тариф ${rate.toStringAsFixed(2)} ₽'
                                      : 'Тариф не задан — начисления не будет',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: rate != null ? null : AppTheme.orange(context),
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
