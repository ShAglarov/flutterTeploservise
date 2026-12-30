import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/permission_key.dart';
import '../services/base_api_service.dart';
import 'session_action_guard.dart';
import '../services/realtime_event_bus.dart';
import '../utils/app_theme.dart';
import '../utils/ru_phone_formatter.dart';
import 'create_user_sheet.dart';
import 'ios_ui.dart';
import 'live_conflict_guard.dart';
import '../utils/directory_search.dart';
import '../widgets/document_house_options.dart';

/// Открывает форму создания или редактирования жильца в едином iOS 27.2.1 стиле
/// (полностью идентичном [CreateUserSheet] / [EditUserSheet]).
/// Возвращает данные сохранённого жильца или `null` при отмене.
Future<Map<String, dynamic>?> showResidentFormSheet(
  BuildContext context, {
  Map<String, dynamic>? existing,
}) {
  return showModalBottomSheet<Map<String, dynamic>?>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => ResidentFormSheet(existing: existing),
  );
}

class ResidentFormSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic>? existing;

  const ResidentFormSheet({super.key, this.existing});

  bool get isNew => existing == null;

  @override
  ConsumerState<ResidentFormSheet> createState() => _ResidentFormSheetState();
}

class _ResidentFormSheetState extends ConsumerState<ResidentFormSheet>
    with SessionActionGuard<ResidentFormSheet> {
  String get _writeKey => widget.isNew ? PermissionKey.residentCreate : PermissionKey.residentUpdate;
  final _formKey = GlobalKey<FormState>();
  final _scrollCtrl = ScrollController();
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _emailCtrl;
  final _passwordCtrl = TextEditingController();
  late final TextEditingController _lastNameCtrl;
  late final TextEditingController _firstNameCtrl;
  late final TextEditingController _middleNameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _apartmentCtrl;
  late final TextEditingController _accountCtrl;
  late final TextEditingController _notesCtrl;

  List<Map<String, dynamic>> _locations = [];
  List<String> _apartments = [];
  Map<String, String> _aptAccountMap = {};
  int? _selectedLocationId;
  String? _selectedLocationName;
  String? _selectedApartment;
  bool _loadingLocations = true;
  bool _loadingApartments = false;
  bool _manualAddress = false;

  bool _obscurePassword = true;
  bool _isSaving = false;
  bool _submittedOnce = false;
  String? _errorMessage;

  late bool _promiseToPay;
  DateTime? _promiseDate;
  LiveConflictController? _conflictCtrl;
  bool _suppressDirty = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _usernameCtrl = TextEditingController(text: e?['username']?.toString() ?? '');
    _emailCtrl = TextEditingController(text: e?['email']?.toString() ?? '');
    _lastNameCtrl = TextEditingController(text: e?['last_name']?.toString() ?? '');
    _firstNameCtrl = TextEditingController(text: e?['first_name']?.toString() ?? '');
    _middleNameCtrl = TextEditingController(text: e?['middle_name']?.toString() ?? '');
    _phoneCtrl = TextEditingController(
      text: formatRuPhoneDisplay(e?['phone_number']?.toString()),
    );
    _addressCtrl = TextEditingController(text: e?['address']?.toString() ?? '');
    _apartmentCtrl = TextEditingController(text: e?['apartment']?.toString() ?? '');
    _accountCtrl = TextEditingController(text: e?['account_number']?.toString() ?? '');
    _notesCtrl = TextEditingController(text: e?['notes']?.toString() ?? '');

    _promiseToPay = e?['promise_to_pay'] == true;
    final rawPromiseDate = e?['promise_date']?.toString();
    if (rawPromiseDate != null && rawPromiseDate.isNotEmpty) {
      _promiseDate = DateTime.tryParse(rawPromiseDate);
    }

    if (e != null && e['id'] != null) {
      final ctrlMap = <String, TextEditingController>{
        'username': _usernameCtrl,
        'email': _emailCtrl,
        'last_name': _lastNameCtrl,
        'first_name': _firstNameCtrl,
        'middle_name': _middleNameCtrl,
        'phone_number': _phoneCtrl,
        'address': _addressCtrl,
        'apartment': _apartmentCtrl,
        'account_number': _accountCtrl,
        'notes': _notesCtrl,
      };
      _conflictCtrl = LiveConflictController(
        entityType: 'resident',
        entityId: e['id'],
        initialVersion: e['updated_at']?.toString(),
        readCurrentValues: () => {
          for (final entry in ctrlMap.entries)
            entry.key: entry.key == 'phone_number'
                ? (normalizeRuPhoneForApi(entry.value.text) ?? '')
                : entry.value.text.trim(),
          'promise_to_pay': _promiseToPay,
          'promise_date': _formattedPromiseDateIso,
        },
        onSilentPatchCleanField: (field, val) {
          if (!mounted) return;
          _suppressDirty = true;
          try {
            final ctrl = ctrlMap[field];
            if (ctrl != null) {
              final raw = (val ?? '').toString();
              ctrl.text =
                  field == 'phone_number' ? formatRuPhoneDisplay(raw) : raw;
            } else if (field == 'promise_to_pay' && val is bool) {
              setState(() => _promiseToPay = val);
            } else if (field == 'promise_date') {
              setState(() => _promiseDate = val != null ? DateTime.tryParse('$val') : null);
            }
          } finally {
            _suppressDirty = false;
          }
        },
        onAcceptServerData: (data) {
          if (!mounted) return;
          _suppressDirty = true;
          try {
            for (final entry in ctrlMap.entries) {
              if (data.containsKey(entry.key)) {
                final raw = (data[entry.key] ?? '').toString();
                entry.value.text = entry.key == 'phone_number'
                    ? formatRuPhoneDisplay(raw)
                    : raw;
              }
            }
            setState(() {
              if (data['promise_to_pay'] is bool) {
                _promiseToPay = data['promise_to_pay'] as bool;
              }
              if (data.containsKey('promise_date')) {
                _promiseDate = data['promise_date'] != null
                    ? DateTime.tryParse('${data['promise_date']}')
                    : null;
              }
            });
          } finally {
            _suppressDirty = false;
          }
        },
      )..attach(ref.read(realtimeEventBusProvider), ref: ref);

      for (final entry in ctrlMap.entries) {
        entry.value.addListener(() {
          if (!_suppressDirty) _conflictCtrl?.markDirty(entry.key);
        });
      }
    }

    _passwordCtrl.addListener(() {
      if (mounted) setState(() {});
    });
    _loadLocations();
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _conflictCtrl?.dispose();
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _lastNameCtrl.dispose();
    _firstNameCtrl.dispose();
    _middleNameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _apartmentCtrl.dispose();
    _accountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLocations() async {
    try {
      final dio = ref.read(dioProvider);
      _locations = await DocumentHouseOptions.firstPage(dio);
      if (!mounted) return;
      if (_locations.isNotEmpty) {
        final currentAddr = _addressCtrl.text.trim();
        if (currentAddr.isNotEmpty) {
          final candidates = _locations.length == DocumentHouseOptions.pageSize
              ? await DocumentHouseOptions.firstPage(dio, query: currentAddr)
              : _locations;
          if (!mounted) return;
          Map<String, dynamic>? matched;
          for (final loc in candidates) {
            final name = (loc['name'] ?? '').toString().trim();
            if (name.isEmpty) continue;
            if (currentAddr.toLowerCase() == name.toLowerCase() ||
                currentAddr.toLowerCase().contains(name.toLowerCase()) ||
                name.toLowerCase().contains(currentAddr.toLowerCase())) {
              matched = loc;
              break;
            }
          }
          if (matched != null) {
            _selectedLocationId = matched['id'] as int?;
            _selectedLocationName = matched['name']?.toString();
            if (_selectedLocationId != null) {
              await _loadApartments(_selectedLocationId!, preserveCurrent: true);
            }
          } else {
            // Адрес был введён вручную и отсутствует в списке домов — сразу показываем ручной режим.
            _manualAddress = true;
          }
        }
      }
    } catch (_) {
      // Если список домов недоступен, пользователь может ввести адрес вручную.
    }
    if (mounted) setState(() => _loadingLocations = false);
  }

  Future<void> _loadApartments(
    int locationId, {
    bool preserveCurrent = false,
  }) async {
    if (mounted) {
      setState(() {
        _loadingApartments = true;
        _apartments = [];
        _aptAccountMap = {};
        if (!preserveCurrent) _selectedApartment = null;
      });
    }
    try {
      final dio = ref.read(dioProvider);
      final resp = await dio.get('/payment-documents/', queryParameters: {
        'location_id': locationId,
        'limit': 1000,
        'sort_by': 'apartment',
        'sort_order': 'asc',
      });
      if (resp.statusCode == 200) {
        final raw = resp.data;
        final docs = raw is Map
            ? (raw['items'] as List? ?? const [])
            : (raw is List ? raw : const []);
        final aptSet = <String>{};
        final aptAccMap = <String, String>{};
        for (final d in docs) {
          if (d is! Map) continue;
          final addr = (d['address'] ?? '').toString();
          final accNum = (d['account_number'] ?? '').toString().trim();
          final match = RegExp(r'кв\.\s*(\S+)').firstMatch(addr);
          if (match != null) {
            final apt = match.group(1)!.replaceAll(RegExp(r'[,;]+$'), '');
            if (apt.isNotEmpty) {
              aptSet.add(apt);
              if (accNum.isNotEmpty) aptAccMap[apt] = accNum;
            }
          }
        }
        _apartments = aptSet.toList()
          ..sort((a, b) {
            final na = int.tryParse(a) ?? 0;
            final nb = int.tryParse(b) ?? 0;
            if (na != 0 && nb != 0) return na.compareTo(nb);
            return a.compareTo(b);
          });
        _aptAccountMap = aptAccMap;
        if (preserveCurrent) {
          final currentApt = _apartmentCtrl.text.trim();
          if (currentApt.isNotEmpty && _apartments.contains(currentApt)) {
            _selectedApartment = currentApt;
          }
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loadingApartments = false);
  }

  Future<void> _pickHouse() async {
    if (_locations.isEmpty) {
      setState(() => _manualAddress = true);
      return;
    }
    final picked = await pickDocumentHouse(
      context, ref.read(dioProvider), _locations,
      selectedId: _selectedLocationId, title: 'Выберите дом',
    );
    if (picked != null && mounted) {
      final id = picked['id'] as int?;
      final name = picked['name']?.toString() ?? '';
      setState(() {
        _selectedLocationId = id;
        _selectedLocationName = name;
        _selectedApartment = null;
      });
      _addressCtrl.text = name;
      if (id != null) {
        await _loadApartments(id);
      }
    }
  }

  Future<void> _pickApartment() async {
    if (_apartments.isEmpty) return;
    final picked = await _showSearchablePickerSheet<String>(
      context: context,
      title: 'Выберите квартиру',
      subtitle: _selectedLocationName,
      icon: Icons.door_front_door_rounded,
      searchHint: 'Номер квартиры или Л/С...',
      items: _apartments,
      labelOf: (apt) => 'кв. $apt',
      subtitleOf: (apt) {
        final acc = _aptAccountMap[apt];
        return (acc != null && acc.isNotEmpty) ? 'Л/С: $acc' : null;
      },
      searchTargetOf: (apt) => '$apt ${_aptAccountMap[apt] ?? ''}',
      isSelected: (apt) => apt == _selectedApartment,
    );
    if (picked != null && mounted) {
      setState(() => _selectedApartment = picked);
      _apartmentCtrl.text = picked;
      final acc = _aptAccountMap[picked];
      if (acc != null && acc.isNotEmpty) {
        _accountCtrl.text = acc;
      }
    }
  }

  void _generatePassword() {
    final pwd = generateStrongPassword();
    _passwordCtrl.text = pwd;
    setState(() => _obscurePassword = false);
  }

  Future<void> _copyPassword() async {
    final pwd = _passwordCtrl.text;
    if (pwd.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: pwd));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Пароль скопирован в буфер обмена'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _pickPromiseDate() async {
    final now = DateTime.now();
    final initial = _promiseDate ?? now.add(const Duration(days: 7));
    final firstDate = initial.isBefore(now) ? initial : now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _promiseDate = picked);
    }
  }

  String? get _formattedPromiseDateIso {
    if (_promiseDate == null) return null;
    final d = _promiseDate!;
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  String get _formattedPromiseDateDisplay {
    if (_promiseDate == null) return 'Выберите дату';
    final d = _promiseDate!;
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  }

  Future<void> _submit() async {
    if (_isSaving || !mayAct(_writeKey)) return;
    if (widget.isNew && _promiseToPay && !mayAct(PermissionKey.residentUpdate)) return;
    if (_conflictCtrl != null && !_conflictCtrl!.canSave) return;
    setState(() {
      _submittedOnce = true;
      _errorMessage = null;
    });
    if (!_formKey.currentState!.validate()) return;

    final dio = ref.read(dioProvider);
    final username = _usernameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final phoneNormalized = normalizeRuPhoneForApi(_phoneCtrl.text) ?? '';
    final promiseDateIso = _promiseToPay ? _formattedPromiseDateIso : null;

    setState(() => _isSaving = true);
    try {
      Map<String, dynamic> saved;
      if (widget.isNew) {
        final resp = await dio.post('/residents', data: {
          'username': username,
          'email': email,
          'password': _passwordCtrl.text,
          'last_name': _lastNameCtrl.text.trim(),
          'first_name': _firstNameCtrl.text.trim(),
          'middle_name': _middleNameCtrl.text.trim(),
          'phone_number': phoneNormalized,
          'address': _addressCtrl.text.trim(),
          'apartment': _apartmentCtrl.text.trim(),
          'account_number': _accountCtrl.text.trim(),
          'notes': _notesCtrl.text.trim(),
        });
        saved = resp.data is Map
            ? Map<String, dynamic>.from(resp.data as Map)
            : {'username': username};

        // POST /residents не принимает promise_to_pay — сохраняем следом через PUT.
        final newId = saved['id'];
        if (_promiseToPay && newId != null) {
          if (!mayAct(PermissionKey.residentUpdate)) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('Жилец создан. Недостаточно прав для записи обещания оплаты.'),
              ));
              Navigator.pop(context, saved);
            }
            return;
          }
          final putResp = await dio.put('/residents/$newId', data: {
            'promise_to_pay': true,
            'promise_date': ?promiseDateIso,
          });
          if (putResp.data is Map) {
            saved = Map<String, dynamic>.from(putResp.data as Map);
          }
        }
      } else {
        final existing = widget.existing!;
        final payload = <String, dynamic>{
          if (username != (existing['username']?.toString() ?? ''))
            'username': username,
          if (email != (existing['email']?.toString() ?? '')) 'email': email,
          'last_name': _lastNameCtrl.text.trim(),
          'first_name': _firstNameCtrl.text.trim(),
          'middle_name': _middleNameCtrl.text.trim(),
          'phone_number': phoneNormalized,
          'address': _addressCtrl.text.trim(),
          'apartment': _apartmentCtrl.text.trim(),
          'account_number': _accountCtrl.text.trim(),
          'notes': _notesCtrl.text.trim(),
          'promise_to_pay': _promiseToPay,
          'promise_date': ?promiseDateIso,
        };
        final headers = _conflictCtrl?.buildConcurrencyHeaders() ?? const {};
        final resp = await dio.put(
          '/residents/${existing['id']}',
          data: payload,
          options: headers.isNotEmpty ? Options(headers: headers) : null,
        );
        saved = resp.data is Map
            ? Map<String, dynamic>.from(resp.data as Map)
            : {'id': existing['id'], 'username': username};
      }

      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (_conflictCtrl?.handleHttpConflict(e) == true) {
        if (mounted) setState(() => _isSaving = false);
        return;
      }
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = formatRegisterError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = media.size.width < 420;
    final bottomInset = media.viewInsets.bottom;

    final isNew = widget.isNew;
    final rights = watchActionRights();
    final canSave = rights.allowsAction(_writeKey) &&
        (!isNew || !_promiseToPay || rights.allowsAction(PermissionKey.residentUpdate));
    final existingUsername = widget.existing?['username']?.toString() ?? '';
    final title = isNew ? 'Новый жилец' : 'Редактировать жильца';
    final subtitle = isNew
        ? 'Учётная запись для личного кабинета'
        : (existingUsername.isNotEmpty ? '@$existingUsername' : null);

    // Высококонтрастная палитра для обеих тем.
    final sheetBg = theme.scaffoldBackgroundColor;
    final cardBg =
        isDark ? AppTheme.effectiveDarkSurface : Colors.white;
    final cardBorder =
        isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final dividerColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final hintInk =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    final linkAccent =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);
    final submitBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
    final closeBg =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final handleColor =
        isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8);

    final hPad = isNarrow ? 12.0 : 16.0;

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 640,
          maxHeight: media.size.height * 0.92,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppTheme.sheetCornerRadius),
            ),
            border: Border(
              top: BorderSide(color: cardBorder, width: 1),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Шапка с переносимыми заголовком и подзаголовком.
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 6),
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: handleColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, 2, hPad - 4, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        IosSquircleIcon(
                          icon: isNew
                              ? Icons.person_add_alt_1_rounded
                              : Icons.manage_accounts_rounded,
                          color: submitBg,
                          size: 36,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                softWrap: true,
                                style: TextStyle(
                                  color: titleInk,
                                  fontSize: isNarrow ? 16.5 : 17.5,
                                  fontWeight: FontWeight.w700,
                                  height: 1.22,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              if (!isNarrow &&
                                  subtitle != null &&
                                  subtitle.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  subtitle,
                                  softWrap: true,
                                  style: TextStyle(
                                    color: secondaryInk,
                                    fontSize: 12.5,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          onPressed:
                              _isSaving ? null : () => Navigator.pop(context),
                          tooltip: _isSaving
                              ? 'Подождите завершения'
                              : 'Закрыть',
                          style: IconButton.styleFrom(
                            backgroundColor: closeBg,
                            foregroundColor: titleInk,
                            minimumSize: const Size(40, 40),
                            tapTargetSize: MaterialTapTargetSize.padded,
                          ),
                          icon: const Icon(Icons.close_rounded, size: 20),
                        ),
                      ],
                    ),
                    if (isNarrow &&
                        subtitle != null &&
                        subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text(
                          subtitle,
                          softWrap: true,
                          style: TextStyle(
                            color: secondaryInk,
                            fontSize: 12.5,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Divider(height: 1, color: dividerColor),
              Flexible(
                child: Form(
                  key: _formKey,
                  autovalidateMode: _submittedOnce
                      ? AutovalidateMode.onUserInteraction
                      : AutovalidateMode.disabled,
                  child: Scrollbar(
                    controller: _scrollCtrl,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      controller: _scrollCtrl,
                      padding: EdgeInsets.fromLTRB(
                        hPad,
                        12,
                        hPad + 4,
                        16,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_conflictCtrl != null)
                            LiveConflictBanner(
                              controller: _conflictCtrl!,
                              entityLabel: 'Карточка жильца',
                              onCloseDeleted: () =>
                                  Navigator.of(context).pop(),
                            ),
                          if (_errorMessage != null)
                            IosFormErrorBanner(message: _errorMessage!),

                          // Section 1: Credentials
                          _ResidentSectionLabel(
                            'УЧЁТНЫЕ ДАННЫЕ',
                            color: secondaryInk,
                          ),
                          const SizedBox(height: 6),
                          _ResidentFormCard(
                            backgroundColor: cardBg,
                            borderColor: cardBorder,
                            children: [
                              _ResidentFormInput(
                                controller: _usernameCtrl,
                                label: 'Логин *',
                                hint: 'например, petrov_kv12',
                                icon: Icons.alternate_email,
                                textInputAction: TextInputAction.next,
                                autocapitalize: false,
                                validator: validateFormUsername,
                                textColor: titleInk,
                                labelColor: secondaryInk,
                                floatingLabelColor: linkAccent,
                                hintColor: hintInk,
                                iconColor: secondaryInk,
                                focusColor: linkAccent,
                              ),
                              _ResidentFormDivider(color: dividerColor),
                              _ResidentFormInput(
                                controller: _emailCtrl,
                                label: 'Email *',
                                hint: 'resident@mail.ru',
                                icon: Icons.mail_outline,
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                autocapitalize: false,
                                validator: validateFormEmail,
                                textColor: titleInk,
                                labelColor: secondaryInk,
                                floatingLabelColor: linkAccent,
                                hintColor: hintInk,
                                iconColor: secondaryInk,
                                focusColor: linkAccent,
                              ),
                              if (isNew) ...[
                                _ResidentFormDivider(color: dividerColor),
                                IosPasswordFieldBlock(
                                  controller: _passwordCtrl,
                                  obscure: _obscurePassword,
                                  isSaving: _isSaving,
                                  onToggleObscure: () => setState(
                                      () => _obscurePassword = !_obscurePassword),
                                  onGenerate: _generatePassword,
                                  onCopy: _copyPassword,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Section 2: Personal info
                          _ResidentSectionLabel(
                            'ЛИЧНЫЕ ДАННЫЕ',
                            color: secondaryInk,
                            trailingHint: isNew ? 'необязательно' : null,
                            hintColor: hintInk,
                          ),
                          const SizedBox(height: 6),
                          _ResidentFormCard(
                            backgroundColor: cardBg,
                            borderColor: cardBorder,
                            children: [
                              LayoutBuilder(
                                builder: (ctx, constraints) {
                                  final stackNameFields =
                                      constraints.maxWidth < 340 * textScale;
                                  final lastNameField = _ResidentFormInput(
                                    controller: _lastNameCtrl,
                                    label: 'Фамилия',
                                    icon: Icons.badge_outlined,
                                    keyboardType: TextInputType.name,
                                    textInputAction: TextInputAction.next,
                                    textColor: titleInk,
                                    labelColor: secondaryInk,
                                    floatingLabelColor: linkAccent,
                                    hintColor: hintInk,
                                    iconColor: secondaryInk,
                                    focusColor: linkAccent,
                                  );
                                  final firstNameField = _ResidentFormInput(
                                    controller: _firstNameCtrl,
                                    label: 'Имя',
                                    icon: stackNameFields
                                        ? Icons.person_outline
                                        : null,
                                    keyboardType: TextInputType.name,
                                    textInputAction: TextInputAction.next,
                                    textColor: titleInk,
                                    labelColor: secondaryInk,
                                    floatingLabelColor: linkAccent,
                                    hintColor: hintInk,
                                    iconColor: secondaryInk,
                                    focusColor: linkAccent,
                                  );
                                  if (stackNameFields) {
                                    return Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        lastNameField,
                                        _ResidentFormDivider(
                                            color: dividerColor),
                                        firstNameField,
                                      ],
                                    );
                                  }
                                  return IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(child: lastNameField),
                                        VerticalDivider(
                                          width: 1,
                                          color: dividerColor,
                                        ),
                                        Expanded(child: firstNameField),
                                      ],
                                    ),
                                  );
                                },
                              ),
                              _ResidentFormDivider(color: dividerColor),
                              _ResidentFormInput(
                                controller: _middleNameCtrl,
                                label: 'Отчество',
                                icon: Icons.person_outline,
                                keyboardType: TextInputType.name,
                                textInputAction: TextInputAction.next,
                                textColor: titleInk,
                                labelColor: secondaryInk,
                                floatingLabelColor: linkAccent,
                                hintColor: hintInk,
                                iconColor: secondaryInk,
                                focusColor: linkAccent,
                              ),
                              _ResidentFormDivider(color: dividerColor),
                              _ResidentFormInput(
                                controller: _phoneCtrl,
                                label: 'Телефон',
                                hint: '+7 (999) 123-45-67',
                                icon: Icons.phone_outlined,
                                keyboardType: TextInputType.phone,
                                textInputAction: TextInputAction.next,
                                autocapitalize: false,
                                inputFormatters: const [RuPhoneInputFormatter()],
                                validator: validateRuPhoneOptional,
                                textColor: titleInk,
                                labelColor: secondaryInk,
                                floatingLabelColor: linkAccent,
                                hintColor: hintInk,
                                iconColor: secondaryInk,
                                focusColor: linkAccent,
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Section 3: Address & Account
                          _ResidentSectionLabel(
                            'АДРЕС И ЛИЦЕВОЙ СЧЁТ',
                            color: secondaryInk,
                            trailing: InkWell(
                              onTap: _isSaving
                                  ? null
                                  : () => setState(
                                      () => _manualAddress = !_manualAddress),
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 4),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _manualAddress
                                          ? Icons.list_rounded
                                          : Icons.edit_outlined,
                                      size: 15,
                                      color: linkAccent,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        _manualAddress
                                            ? 'Выбрать из списка'
                                            : 'Ввести вручную',
                                        softWrap: true,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: linkAccent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          _ResidentFormCard(
                            backgroundColor: cardBg,
                            borderColor: cardBorder,
                            children: [
                              if (_manualAddress) ...[
                                _ResidentFormInput(
                                  controller: _addressCtrl,
                                  label: 'Адрес',
                                  hint: 'ул. Ленина, д. 10',
                                  icon: Icons.home_outlined,
                                  textInputAction: TextInputAction.next,
                                  textColor: titleInk,
                                  labelColor: secondaryInk,
                                  floatingLabelColor: linkAccent,
                                  hintColor: hintInk,
                                  iconColor: secondaryInk,
                                  focusColor: linkAccent,
                                ),
                                _ResidentFormDivider(color: dividerColor),
                                _ResidentFormInput(
                                  controller: _apartmentCtrl,
                                  label: 'Квартира',
                                  hint: 'например, 15',
                                  icon: Icons.door_front_door_outlined,
                                  textInputAction: TextInputAction.next,
                                  autocapitalize: false,
                                  textColor: titleInk,
                                  labelColor: secondaryInk,
                                  floatingLabelColor: linkAccent,
                                  hintColor: hintInk,
                                  iconColor: secondaryInk,
                                  focusColor: linkAccent,
                                ),
                              ] else ...[
                                _buildPickerRow(
                                  context,
                                  icon: Icons.home_outlined,
                                  label: 'Дом',
                                  value: _selectedLocationName ??
                                      (_addressCtrl.text.trim().isNotEmpty
                                          ? _addressCtrl.text.trim()
                                          : null),
                                  placeholder: _loadingLocations
                                      ? 'Загрузка списка домов...'
                                      : (_locations.isEmpty
                                          ? 'Нет домов — нажмите для ручного ввода'
                                          : 'Выберите дом'),
                                  loading: _loadingLocations,
                                  onTap: _isSaving || _loadingLocations
                                      ? null
                                      : _pickHouse,
                                  titleInk: titleInk,
                                  secondaryInk: secondaryInk,
                                  hintInk: hintInk,
                                ),
                                _ResidentFormDivider(color: dividerColor),
                                if (_loadingApartments)
                                  _buildPickerRow(
                                    context,
                                    icon: Icons.door_front_door_outlined,
                                    label: 'Квартира',
                                    value: null,
                                    placeholder: 'Загрузка квартир...',
                                    loading: true,
                                    onTap: null,
                                    titleInk: titleInk,
                                    secondaryInk: secondaryInk,
                                    hintInk: hintInk,
                                  )
                                else if (_apartments.isNotEmpty)
                                  _buildPickerRow(
                                    context,
                                    icon: Icons.door_front_door_outlined,
                                    label: 'Квартира',
                                    value: _selectedApartment != null
                                        ? 'кв. $_selectedApartment'
                                        : (_apartmentCtrl.text.trim().isNotEmpty
                                            ? 'кв. ${_apartmentCtrl.text.trim()}'
                                            : null),
                                    placeholder: 'Выберите квартиру',
                                    loading: false,
                                    onTap: _isSaving ? null : _pickApartment,
                                    titleInk: titleInk,
                                    secondaryInk: secondaryInk,
                                    hintInk: hintInk,
                                  )
                                else
                                  _ResidentFormInput(
                                    controller: _apartmentCtrl,
                                    label: 'Квартира',
                                    hint: 'например, 15',
                                    icon: Icons.door_front_door_outlined,
                                    textInputAction: TextInputAction.next,
                                    autocapitalize: false,
                                    textColor: titleInk,
                                    labelColor: secondaryInk,
                                    floatingLabelColor: linkAccent,
                                    hintColor: hintInk,
                                    iconColor: secondaryInk,
                                    focusColor: linkAccent,
                                  ),
                              ],
                              _ResidentFormDivider(color: dividerColor),
                              _ResidentFormInput(
                                controller: _accountCtrl,
                                label: 'Лицевой счёт',
                                hint: 'например, 00103500100',
                                icon: Icons.receipt_long_outlined,
                                textInputAction: TextInputAction.next,
                                autocapitalize: false,
                                textColor: titleInk,
                                labelColor: secondaryInk,
                                floatingLabelColor: linkAccent,
                                hintColor: hintInk,
                                iconColor: secondaryInk,
                                focusColor: linkAccent,
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Section 4: Payment promise & notes
                          _ResidentSectionLabel(
                            'ОПЛАТА И ЗАМЕТКИ',
                            color: secondaryInk,
                          ),
                          const SizedBox(height: 6),
                          _ResidentFormCard(
                            backgroundColor: cardBg,
                            borderColor: cardBorder,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 10),
                                child: Row(
                                  children: [
                                    IosSquircleIcon(
                                      icon: Icons.handshake_outlined,
                                      color: _promiseToPay
                                          ? AppTheme.orange(context)
                                          : hintInk,
                                      size: 34,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Обещание оплатить',
                                            softWrap: true,
                                            style: TextStyle(
                                              color: titleInk,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _promiseToPay &&
                                                    _promiseDate != null
                                                ? 'Оплата обещана до $_formattedPromiseDateDisplay'
                                                : 'Отметка о договорённости по оплате',
                                            softWrap: true,
                                            style: TextStyle(
                                              color: secondaryInk,
                                              fontSize: 12.5,
                                              height: 1.3,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Switch.adaptive(
                                      value: _promiseToPay,
                                      activeThumbColor: AppTheme.orange(context),
                                      onChanged: _isSaving || (!_promiseToPay &&
                                              !rights.allowsAction(PermissionKey.residentUpdate))
                                          ? null
                                          : (v) => setState(
                                              () => _promiseToPay = v),
                                    ),
                                  ],
                                ),
                              ),
                              if (_promiseToPay) ...[
                                _ResidentFormDivider(color: dividerColor),
                                InkWell(
                                  onTap: _isSaving ? null : _pickPromiseDate,
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        12, 10, 12, 10),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.calendar_today_rounded,
                                          size: 19,
                                          color: secondaryInk,
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'До какого числа',
                                                softWrap: true,
                                                style: TextStyle(
                                                  color: secondaryInk,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                _formattedPromiseDateDisplay,
                                                softWrap: true,
                                                style: TextStyle(
                                                  color: _promiseDate != null
                                                      ? titleInk
                                                      : hintInk,
                                                  fontSize: 15,
                                                  fontWeight:
                                                      _promiseDate != null
                                                          ? FontWeight.w500
                                                          : FontWeight.w400,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (_promiseDate != null)
                                          IconButton(
                                            icon: Icon(
                                              Icons.close_rounded,
                                              size: 18,
                                              color: secondaryInk,
                                            ),
                                            tooltip: 'Сбросить дату',
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: _isSaving
                                                ? null
                                                : () => setState(
                                                    () => _promiseDate = null),
                                          )
                                        else
                                          Icon(
                                            Icons.chevron_right_rounded,
                                            size: 20,
                                            color: secondaryInk,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                              _ResidentFormDivider(color: dividerColor),
                              _ResidentFormInput(
                                controller: _notesCtrl,
                                label: 'Заметки',
                                icon: Icons.notes_outlined,
                                keyboardType: TextInputType.multiline,
                                maxLines: 2,
                                textColor: titleInk,
                                labelColor: secondaryInk,
                                floatingLabelColor: linkAccent,
                                hintColor: hintInk,
                                iconColor: secondaryInk,
                                focusColor: linkAccent,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.fromLTRB(
                  hPad,
                  10,
                  hPad,
                  12 + bottomInset,
                ),
                decoration: BoxDecoration(
                  color: sheetBg,
                  border: Border(top: BorderSide(color: dividerColor)),
                ),
                child: SafeArea(
                  top: false,
                  child: FilledButton.icon(
                    onPressed: _isSaving || !canSave ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: submitBg,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_rounded, size: 20),
                    label: Text(
                      _isSaving
                          ? (isNew ? 'Создание...' : 'Сохранение...')
                          : (isNew ? 'Создать жильца' : 'Сохранить изменения'),
                      textAlign: TextAlign.center,
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPickerRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String? value,
    required String placeholder,
    required bool loading,
    required VoidCallback? onTap,
    required Color titleInk,
    required Color secondaryInk,
    required Color hintInk,
  }) {
    final hasValue = value != null && value.isNotEmpty;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        child: Row(
          children: [
            Icon(icon, size: 19, color: secondaryInk),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    softWrap: true,
                    style: TextStyle(
                      color: secondaryInk,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hasValue ? value : placeholder,
                    softWrap: true,
                    style: TextStyle(
                      color: hasValue ? titleInk : hintInk,
                      fontSize: 15,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (loading)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Icon(
                Icons.unfold_more_rounded,
                size: 20,
                color: secondaryInk,
              ),
          ],
        ),
      ),
    );
  }
}

class _ResidentSectionLabel extends StatelessWidget {
  final String text;
  final Color color;
  final String? trailingHint;
  final Color? hintColor;
  final Widget? trailing;

  const _ResidentSectionLabel(
    this.text, {
    required this.color,
    this.trailingHint,
    this.hintColor,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final titleWidget = Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 2),
      child: Text(
        text,
        softWrap: true,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
          color: color,
        ),
      ),
    );
    if (trailing == null && trailingHint == null) return titleWidget;
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          titleWidget,
          if (trailing != null)
            trailing!
          else if (trailingHint != null)
            Text(
              trailingHint!,
              softWrap: true,
              style: TextStyle(
                fontSize: 12,
                color: hintColor ?? color,
              ),
            ),
        ],
      ),
    );
  }
}

class _ResidentFormCard extends StatelessWidget {
  final Color backgroundColor;
  final Color borderColor;
  final List<Widget> children;

  const _ResidentFormCard({
    required this.backgroundColor,
    required this.borderColor,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

class _ResidentFormDivider extends StatelessWidget {
  final Color color;

  const _ResidentFormDivider({required this.color});

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      indent: 44,
      endIndent: 14,
      color: color,
    );
  }
}

/// Текстовое поле формы жильца с нерамочной (не-outline) декорацией:
/// плавающая подпись остаётся строго внутри границ поля и карточки
/// и не обрезается по верхнему краю.
class _ResidentFormInput extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final IconData? icon;
  final TextInputType keyboardType;
  final TextInputAction? textInputAction;
  final bool autocapitalize;
  final int maxLines;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String?)? validator;
  final Color textColor;
  final Color labelColor;
  final Color floatingLabelColor;
  final Color hintColor;
  final Color iconColor;
  final Color focusColor;

  const _ResidentFormInput({
    required this.controller,
    required this.label,
    this.hint,
    this.icon,
    this.keyboardType = TextInputType.text,
    this.textInputAction,
    this.autocapitalize = true,
    this.maxLines = 1,
    this.inputFormatters,
    this.validator,
    required this.textColor,
    required this.labelColor,
    required this.floatingLabelColor,
    required this.hintColor,
    required this.iconColor,
    required this.focusColor,
  });

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      maxLines: maxLines,
      autocorrect: autocapitalize,
      textCapitalization:
          autocapitalize ? TextCapitalization.words : TextCapitalization.none,
      inputFormatters: inputFormatters,
      style: TextStyle(color: textColor, fontSize: 15),
      validator: validator,
      decoration: InputDecoration(
        filled: false,
        labelText: label,
        hintText: hint,
        hintStyle: TextStyle(color: hintColor, fontSize: 14),
        labelStyle: TextStyle(color: labelColor, fontSize: 14),
        floatingLabelStyle: TextStyle(
          color: floatingLabelColor,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        prefixIcon: icon != null
            ? Icon(icon, size: 19, color: iconColor)
            : null,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: focusColor, width: 1.5),
        ),
        errorBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: errorColor, width: 1.2),
        ),
        focusedErrorBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: errorColor, width: 1.5),
        ),
        contentPadding: EdgeInsets.fromLTRB(
          icon != null ? 8 : 14,
          10,
          14,
          10,
        ),
        errorStyle: const TextStyle(fontSize: 11.5),
        errorMaxLines: 2,
      ),
    );
  }
}

/// Универсальный iOS-пикер с поиском для выбора дома или квартиры.
Future<T?> _showSearchablePickerSheet<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  required IconData icon,
  required String searchHint,
  required List<T> items,
  required String Function(T) labelOf,
  String? Function(T)? subtitleOf,
  String Function(T)? searchTargetOf,
  required bool Function(T) isSelected,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _SearchablePickerSheet<T>(
      title: title,
      subtitle: subtitle,
      icon: icon,
      searchHint: searchHint,
      items: items,
      labelOf: labelOf,
      subtitleOf: subtitleOf,
      searchTargetOf: searchTargetOf,
      isSelected: isSelected,
    ),
  );
}

class _SearchablePickerSheet<T> extends StatefulWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final String searchHint;
  final List<T> items;
  final String Function(T) labelOf;
  final String? Function(T)? subtitleOf;
  final String Function(T)? searchTargetOf;
  final bool Function(T) isSelected;

  const _SearchablePickerSheet({
    required this.title,
    this.subtitle,
    required this.icon,
    required this.searchHint,
    required this.items,
    required this.labelOf,
    this.subtitleOf,
    this.searchTargetOf,
    required this.isSelected,
  });

  @override
  State<_SearchablePickerSheet<T>> createState() =>
      _SearchablePickerSheetState<T>();
}

class _SearchablePickerSheetState<T> extends State<_SearchablePickerSheet<T>> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchCtrl.text.trim().toLowerCase();
    final search = AddressSearchQuery(query, identifierMinLength: 1);
    final filtered = query.isEmpty
        ? widget.items
        : widget.items.where((item) {
            final target =
                (widget.searchTargetOf?.call(item) ?? widget.labelOf(item))
                    .toLowerCase();
            return target.contains(query) || search.matches(widget.labelOf(item));
          }).toList();

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = AppTheme.accent(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 640,
          maxHeight: MediaQuery.of(context).size.height * 0.78,
        ),
        child: Container(
          padding: EdgeInsets.only(bottom: bottomInset),
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppTheme.sheetCornerRadius),
            ),
            border: Border(
              top: BorderSide(color: AppTheme.glassBorder(context), width: 0.9),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IosSheetHeader(
                title: widget.title,
                subtitle: widget.subtitle,
                icon: widget.icon,
                iconColor: accent,
                onClose: () => Navigator.pop(context),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: IosSearchBar(
                  controller: _searchCtrl,
                  hintText: widget.searchHint,
                  onChanged: (_) => setState(() {}),
                  onClear: () => setState(() {}),
                ),
              ),
              Flexible(
                child: filtered.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Ничего не найдено',
                          style: TextStyle(color: cs.onSurface.withAlpha(130)),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, indent: 16),
                        itemBuilder: (_, i) {
                          final item = filtered[i];
                          final selected = widget.isSelected(item);
                          final sub = widget.subtitleOf?.call(item);
                          return ListTile(
                            title: Text(
                              widget.labelOf(item),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                            subtitle: sub != null
                                ? Text(
                                    sub,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurface.withAlpha(135),
                                    ),
                                  )
                                : null,
                            trailing: selected
                                ? Icon(Icons.check_rounded, color: accent)
                                : null,
                            onTap: () => Navigator.pop(context, item),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
