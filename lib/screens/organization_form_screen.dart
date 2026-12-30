import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/organization_models.dart';
import '../services/realtime_event_bus.dart';
import '../services/organization_service.dart';
import '../services/registry_access_service.dart';
import '../services/tenant_service.dart';
import '../services/user_service.dart' show currentUserProvider;
import '../utils/app_theme.dart';
import '../widgets/ios_ui.dart';
import '../widgets/live_conflict_guard.dart';
import '../widgets/organization_function_selector.dart';
import 'registry_access_screen.dart';

/// Создание организации (с первым администратором) или правка существующей.
///
/// Офлайн-очереди здесь нет намеренно: организацию заводит суперадмин,
/// сервер создаёт её вместе с админом и его правами одной транзакцией.
/// Локально такое не воспроизвести, поэтому форма требует сети.
class OrganizationFormScreen extends ConsumerStatefulWidget {
  /// null — создание; иначе правка.
  final OrganizationResponse? organization;

  const OrganizationFormScreen({super.key, this.organization});

  @override
  ConsumerState<OrganizationFormScreen> createState() =>
      _OrganizationFormScreenState();
}

class _OrganizationFormScreenState
    extends ConsumerState<OrganizationFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _innController;
  late final TextEditingController _ogrnController;
  late final TextEditingController _requisitesController;

  final _adminUsernameController = TextEditingController();
  final _adminPasswordController = TextEditingController();
  final _adminEmailController = TextEditingController();
  final _adminFullNameController = TextEditingController();

  late final List<TextEditingController> _allControllers;
  final ValueNotifier<bool> _dirtyNotifier = ValueNotifier<bool>(false);
  String _initialSnapshot = '';

  bool _isSaving = false;
  bool _isActive = true;
  OrganizationFunction _organizationFunction = OrganizationFunction.both;
  bool _obscurePassword = true;
  LiveConflictController? _conflictCtrl;
  bool _suppressDirty = false;

  bool get _isEditing => widget.organization != null;

  @override
  void initState() {
    super.initState();
    final o = widget.organization;
    _nameController = TextEditingController(text: o?.name ?? '');
    _innController = TextEditingController(text: o?.inn ?? '');
    _ogrnController = TextEditingController(text: o?.ogrn ?? '');
    _requisitesController = TextEditingController(text: o?.requisites ?? '');
    _isActive = o?.isActive ?? true;
    _organizationFunction = o?.organizationFunction ?? OrganizationFunction.both;

    _allControllers = [
      _nameController,
      _innController,
      _ogrnController,
      _requisitesController,
      _adminFullNameController,
      _adminUsernameController,
      _adminEmailController,
      _adminPasswordController,
    ];
    for (final controller in _allControllers) {
      controller.addListener(_syncDirtyState);
    }
    _initialSnapshot = _snapshot();

    if (o != null) {
      _conflictCtrl = LiveConflictController(
        entityType: 'organization',
        entityId: o.id,
        initialVersion: o.updatedAt,
        onSilentPatchCleanField: _applyCleanField,
        onAcceptServerData: _applyServerData,
        readCurrentValues: () => {
          'name': _nameController.text,
          'inn': _innController.text,
          'ogrn': _ogrnController.text,
          'requisites': _requisitesController.text,
          'organization_function': _organizationFunction.apiValue,
          'is_active': _isActive,
        },
      )..attach(ref.read(realtimeEventBusProvider), ref: ref);
      _conflictCtrl!.addListener(_onConflictChanged);

      _nameController.addListener(() {
        if (!_suppressDirty) _conflictCtrl?.markDirty('name');
      });
      _innController.addListener(() {
        if (!_suppressDirty) _conflictCtrl?.markDirty('inn');
      });
      _ogrnController.addListener(() {
        if (!_suppressDirty) _conflictCtrl?.markDirty('ogrn');
      });
      _requisitesController.addListener(() {
        if (!_suppressDirty) _conflictCtrl?.markDirty('requisites');
      });
    }
  }

  void _onConflictChanged() {
    if (mounted) setState(() {});
  }

  void _applyCleanField(String field, dynamic value) {
    if (!mounted) return;
    _suppressDirty = true;
    try {
      switch (field) {
        case 'name':
          _nameController.text = value?.toString() ?? '';
          break;
        case 'inn':
          _innController.text = value?.toString() ?? '';
          break;
        case 'ogrn':
          _ogrnController.text = value?.toString() ?? '';
          break;
        case 'requisites':
          _requisitesController.text = value?.toString() ?? '';
          break;
        case 'organization_function':
          if (value != null) {
            setState(() {
              _organizationFunction = OrganizationFunction.fromApi(value);
            });
          }
          break;
        case 'is_active':
          if (value is bool) setState(() => _isActive = value);
          break;
      }
      _initialSnapshot = _snapshot();
      _syncDirtyState();
    } finally {
      _suppressDirty = false;
    }
  }

  void _applyServerData(Map<String, dynamic> data) {
    for (final entry in data.entries) {
      _applyCleanField(entry.key, entry.value);
    }
  }

  @override
  void dispose() {
    _conflictCtrl?.removeListener(_onConflictChanged);
    _conflictCtrl?.dispose();
    for (final controller in _allControllers) {
      controller.removeListener(_syncDirtyState);
    }
    _dirtyNotifier.dispose();
    _nameController.dispose();
    _innController.dispose();
    _ogrnController.dispose();
    _requisitesController.dispose();
    _adminUsernameController.dispose();
    _adminPasswordController.dispose();
    _adminEmailController.dispose();
    _adminFullNameController.dispose();
    super.dispose();
  }

  String _snapshot() => [
        _nameController.text,
        _innController.text,
        _ogrnController.text,
        _requisitesController.text,
        _organizationFunction.apiValue,
        '$_isActive',
        _adminFullNameController.text,
        _adminUsernameController.text,
        _adminEmailController.text,
        _adminPasswordController.text,
      ].join('\u0001');

  bool get _isDirty => _snapshot() != _initialSnapshot;

  void _syncDirtyState() {
    final dirty = _isDirty;
    if (_dirtyNotifier.value != dirty) {
      _dirtyNotifier.value = dirty;
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_isDirty) return true;
    return showIosConfirmDialog(
      context,
      title: 'Выйти без сохранения?',
      message: _isEditing
          ? 'Изменения организации не сохранятся.'
          : 'Введённые данные организации и администратора будут потеряны.',
      cancelLabel: 'Продолжить правку',
      confirmLabel: 'Выйти',
      isDestructive: true,
      barrierDismissible: false,
      icon: Icons.warning_amber_rounded,
    );
  }

  Future<void> _copyToClipboard(String label, String text) async {
    final value = text.trim();
    if (value.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label скопирован: $value'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _generatePassword() {
    const upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    const lower = 'abcdefghijkmnopqrstuvwxyz';
    const digits = '23456789';
    const special = '!@#%&*';
    const all = '$upper$lower$digits$special';
    final rng = Random.secure();
    final chars = <String>[
      upper[rng.nextInt(upper.length)],
      upper[rng.nextInt(upper.length)],
      lower[rng.nextInt(lower.length)],
      lower[rng.nextInt(lower.length)],
      digits[rng.nextInt(digits.length)],
      digits[rng.nextInt(digits.length)],
      special[rng.nextInt(special.length)],
      for (int i = 0; i < 5; i++) all[rng.nextInt(all.length)],
    ]..shuffle(rng);

    _adminPasswordController.text = chars.join();
    setState(() => _obscurePassword = false);
    _syncDirtyState();
  }

  Future<void> _copyAdminCredentials() async {
    final login = _adminUsernameController.text.trim();
    final password = _adminPasswordController.text;
    if (login.isEmpty && password.isEmpty) return;

    final parts = <String>[
      if (login.isNotEmpty) 'Логин: $login',
      if (password.isNotEmpty) 'Пароль: $password',
    ];
    await Clipboard.setData(ClipboardData(text: parts.join('\n')));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Логин и пароль скопированы в буфер обмена'),
        backgroundColor: AppTheme.green(context),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// Сервер отдаёт в `detail` машинные коды (`username_already_taken`).
  /// Показывать их пользователю нельзя — переводим в понятный текст,
  /// особенно для 409: занятый логин самая частая причина отказа, и надо
  /// объяснить, что логин уникален на всю систему, а не только внутри УК.
  static const _messages = <String, String>{
    'username_already_taken':
        'Логин уже занят. Он уникален для всей системы — выберите другой.',
    'email_already_taken': 'Этот email уже используется.',
    'superadmin_required': 'Нужны права суперадмина.',
    'organization_not_found': 'Организация не найдена.',
    'organization_inactive': 'Организация отключена.',
  };

  String _errorText(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      final detail = data is Map ? data['detail'] : null;
      final code = detail?.toString();

      if (code != null && _messages.containsKey(code)) return _messages[code]!;

      switch (e.response?.statusCode) {
        case 409:
          return 'Логин или email уже заняты.';
        case 403:
          return 'Нужны права суперадмина.';
        case 422:
          return 'Проверьте заполнение полей.';
      }
      if (code != null && code.isNotEmpty) return code;
      return e.message ?? 'Ошибка сети';
    }
    return e.toString();
  }

  Future<void> _save() async {
    if (_conflictCtrl != null && !_conflictCtrl!.canSave) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    try {
      final service = ref.read(organizationServiceProvider);
      final String message;

      if (_isEditing) {
        final function = ref.read(currentOrganizationFunctionProvider.notifier);
        final scope = function.scope;
        final updated = await service.update(
          widget.organization!.id,
          OrganizationUpdate(
            name: _nameController.text.trim(),
            inn: _innController.text.trim(),
            ogrn: _ogrnController.text.trim(),
            requisites: _requisitesController.text.trim(),
            organizationFunction: _organizationFunction,
            isActive: _isActive,
          ),
          ifUnmodifiedSince: _conflictCtrl?.baseVersion,
        );
        if (!mounted || scope.generation != TenantService.sessionGeneration ||
            updated.id != widget.organization!.id) {
          return;
        }
        _conflictCtrl?.resetDirty(newBaseVersion: updated.updatedAt);
        var warning = false;
        if (updated.id == scope.org) {
          final result = await function.publish(updated.organizationFunction, expected: scope);
          if (!mounted || scope.generation != TenantService.sessionGeneration) return;
          if (result != FunctionPublication.stale) ref.invalidate(currentUserProvider);
          warning = result == FunctionPublication.notSaved;
        }
        message = warning
            ? 'Организация обновлена. $organizationFunctionSaveWarning'
            : 'Организация обновлена';
      } else {
        await service.create(
          OrganizationCreate(
            name: _nameController.text.trim(),
            inn: _innController.text.trim(),
            ogrn: _ogrnController.text.trim(),
            requisites: _requisitesController.text.trim(),
            organizationFunction: _organizationFunction,
            adminUsername: _adminUsernameController.text.trim(),
            adminPassword: _adminPasswordController.text,
            adminEmail: _adminEmailController.text.trim(),
            adminFullName: _adminFullNameController.text.trim(),
          ),
        );
        message = 'Организация создана. Админ может войти со своим логином.';
      }

      if (mounted) {
        final green = AppTheme.green(context);
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context, true);
        messenger.showSnackBar(
          SnackBar(content: Text(message), backgroundColor: green),
        );
      }
    } catch (e) {
      if (_conflictCtrl != null && _conflictCtrl!.handleHttpConflict(e)) {
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_errorText(e)),
            backgroundColor: AppTheme.red(context),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Color _secondaryTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFD1D1D6) : const Color(0xFF42424A);
  }

  Color _hintTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFAEAEB2) : const Color(0xFF5A5A63);
  }

  Color _readableGreen(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? AppTheme.green(context) : const Color(0xFF146C2E);
  }

  Color _readableOrange(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? AppTheme.orange(context) : const Color(0xFFB25000);
  }

  Color _readableFunctionColor(
    BuildContext context,
    OrganizationFunction fn,
  ) {
    return switch (fn) {
      OrganizationFunction.uk => AppTheme.accent(context),
      OrganizationFunction.rso => _readableOrange(context),
      OrganizationFunction.both => _readableGreen(context),
    };
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accent = AppTheme.accent(context);
    final screenSize = MediaQuery.sizeOf(context);
    final screenWidth = screenSize.width;
    final shortHeight = screenSize.height < 420;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final titleScale = textScale.clamp(1.0, 1.34);
    final isCompactHeader = screenWidth < 460 || textScale > 1.15;
    final stackSaveInBottom = !shortHeight &&
        ((screenWidth < 380 && textScale > 1.15) ||
            (screenWidth < 480 && textScale >= 1.4));
    final canPop = Navigator.canPop(context);
    final isWideCreate = !_isEditing && screenWidth >= 960;

    final saveButton = FilledButton(
      onPressed: (_isSaving ||
              (_conflictCtrl != null && !_conflictCtrl!.canSave))
          ? null
          : _save,
      style: FilledButton.styleFrom(
        minimumSize: Size(
          stackSaveInBottom ? double.infinity : (isCompactHeader ? 0 : 88),
          stackSaveInBottom ? 40 : 36,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: isCompactHeader ? 14 : 16,
          vertical: shortHeight ? 4 : 8,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(stackSaveInBottom ? 14 : 18),
        ),
      ),
      child: _isSaving
          ? Builder(
              builder: (ctx) => SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: IconTheme.of(ctx).color ?? cs.onPrimary,
                ),
              ),
            )
          : Text(_isEditing ? 'Сохранить' : 'Создать'),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _isSaving) return;
        final navigator = Navigator.of(context);
        if (await _confirmLeave()) navigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: !isCompactHeader,
          titleSpacing: isCompactHeader ? (canPop ? 4 : 16) : null,
          toolbarHeight: stackSaveInBottom
              ? (44 * titleScale + 24).clamp(72.0, 88.0)
              : (shortHeight
                  ? (_isEditing ? 72.0 : 56.0)
                  : (isCompactHeader
                      ? (textScale > 1.15
                          ? (38 * titleScale + 22).clamp(72.0, 84.0)
                          : (canPop || _isEditing
                              ? kToolbarHeight + 8
                              : null))
                      : null)),
          title: Padding(
            padding: EdgeInsets.only(
              right: stackSaveInBottom ? 8 : (isCompactHeader ? 12 : 8),
            ),
            child: ValueListenableBuilder<bool>(
              valueListenable: _dirtyNotifier,
              builder: (context, isDirty, _) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: isCompactHeader
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.center,
                  children: [
                    Text(
                      _isEditing
                          ? 'Редактировать организацию'
                          : 'Новая организация',
                      maxLines: isCompactHeader ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: isCompactHeader
                          ? const TextStyle(height: 1.15)
                          : null,
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: isDirty
                          ? Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: accent,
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
                                        color: accent,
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
            ),
          ),
          actions: stackSaveInBottom
              ? null
              : [
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: saveButton,
                  ),
                ],
          bottom: stackSaveInBottom
              ? PreferredSize(
                  preferredSize: Size.fromHeight(
                    (44 + (textScale - 1.0) * 24).clamp(48.0, 76.0),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: saveButton,
                  ),
                )
              : null,
        ),
        body: Form(
          key: _formKey,
          child: IosAdaptiveBody(
            maxWidth: isWideCreate ? 1040 : 740,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
              children: [
                if (_conflictCtrl != null)
                  LiveConflictBanner(
                    controller: _conflictCtrl!,
                    entityLabel: 'Организация',
                  ),
                _buildHeroCard(context),
                if (_isEditing && TenantService.isSuperadmin) ...[
                  const SizedBox(height: 16),
                  _registryAccess(),
                ],
                const SizedBox(height: 20),
                if (isWideCreate)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            _buildMainInfoSection(context),
                            const SizedBox(height: 20),
                            _buildFunctionSection(context),
                          ],
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(child: _buildFirstAdminSection(context)),
                    ],
                  )
                else ...[
                  _buildMainInfoSection(context),
                  const SizedBox(height: 20),
                  _buildFunctionSection(context),
                  if (_isEditing) ...[
                    const SizedBox(height: 20),
                    _buildStatusSection(context),
                  ],
                  if (!_isEditing) ...[
                    const SizedBox(height: 20),
                    _buildFirstAdminSection(context),
                  ],
                ],
                const SizedBox(height: 24),
                _buildBottomSaveButton(context, isWideCreate: isWideCreate),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _registryAccess() {
    final id = widget.organization!.id;
    final states = ref.watch(registryAccessSummaryProvider);
    final label = states.when(
      data: (items) => registryStatusLabel(items['$id'] ?? 'revoked'),
      error: (_, _) => 'Откройте для проверки доступа',
      loading: () => 'Проверяем права…',
    );
    return IosGlassCard(
      child: ListTile(
        leading: const Icon(Icons.admin_panel_settings_outlined),
        title: const Text('Доступ к реестру УК'),
        subtitle: Text(label),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: _isSaving ? null : () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => RegistryAccessScreen(organizationId: id),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroCard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final green = AppTheme.green(context);
    final orange = AppTheme.orange(context);
    final secondaryColor = _secondaryTextColor(context);
    final readableGreen = _readableGreen(context);
    final readableOrange = _readableOrange(context);
    final fnPillColor = _readableFunctionColor(context, _organizationFunction);
    final compactHero = MediaQuery.sizeOf(context).width < 420 ||
        MediaQuery.textScalerOf(context).scale(1.0) > 1.15;

    final heroColor = _isEditing
        ? (_isActive ? green : orange)
        : accent;

    final metaWidget = _isEditing
        ? Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              IosStatusPill(
                label: _isActive ? 'Активна' : 'Отключена',
                color: _isActive ? readableGreen : readableOrange,
                showDot: true,
              ),
              IosStatusPill(
                label: _organizationFunction.shortLabel,
                color: fnPillColor,
                icon: organizationFunctionIcon(
                  _organizationFunction,
                ),
              ),
              IosStatusPill(
                label: '${widget.organization!.usersCount} сотр.',
                color: secondaryColor,
                icon: Icons.people_outline_rounded,
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IosStatusPill(
                label: _organizationFunction.shortLabel,
                color: fnPillColor,
                icon: organizationFunctionIcon(
                  _organizationFunction,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Новая компания + первый администратор',
                style: TextStyle(
                  color: secondaryColor,
                  fontSize: 13,
                  height: 1.32,
                ),
              ),
            ],
          );

    return IosGlassCard(
      padding: EdgeInsets.all(compactHero ? 14 : 16),
      tintColor: _isEditing && !_isActive ? orange : null,
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: _nameController,
        builder: (context, value, _) {
          final liveName = value.text.trim();
          final displayName = liveName.isNotEmpty
              ? liveName
              : (_isEditing ? 'Без названия' : 'Новая организация');
          final titleWidget = Text(
            displayName,
            style: TextStyle(
              color: liveName.isNotEmpty
                  ? cs.onSurface
                  : (isDark
                      ? const Color(0xFFE5E5EA)
                      : const Color(0xFF2C2C32)),
              fontSize: compactHero ? 16.5 : 17,
              height: 1.22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.25,
            ),
          );

          if (compactHero) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IosSquircleIcon(
                      icon: Icons.apartment_rounded,
                      color: heroColor,
                      size: 36,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: titleWidget),
                  ],
                ),
                const SizedBox(height: 10),
                metaWidget,
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IosSquircleIcon(
                icon: Icons.apartment_rounded,
                color: heroColor,
                size: 42,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleWidget,
                    const SizedBox(height: 6),
                    metaWidget,
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMainInfoSection(BuildContext context) {
    final accent = AppTheme.accent(context);
    final hintStyle = TextStyle(color: _hintTextColor(context));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IosSectionHeader('Основные сведения'),
        IosGlassCard(
          child: Column(
            children: [
              _IosGroupedFieldRow(
                icon: Icons.apartment_rounded,
                iconColor: accent,
                label: 'Название',
                requiredField: true,
                child: TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.sentences,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) => (v == null || v.trim().length < 2)
                      ? 'Минимум 2 символа'
                      : null,
                  decoration: InputDecoration(
                    hintText: 'ООО «Теплосервис»',
                    hintStyle: hintStyle,
                  ),
                ),
              ),
              _hairlineDivider(context),
              _IosGroupedFieldRow(
                icon: Icons.tag_rounded,
                iconColor: AppTheme.systemIndigo,
                label: 'ИНН',
                trailing: _buildCopyPill(
                  controller: _innController,
                  label: 'ИНН',
                ),
                child: TextFormField(
                  controller: _innController,
                  keyboardType: TextInputType.number,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(12),
                  ],
                  validator: (v) {
                    final s = v?.trim() ?? '';
                    if (s.isEmpty) return null;
                    if (s.length > 12) return 'Не больше 12 цифр';
                    if (int.tryParse(s) == null) return 'Только цифры';
                    return null;
                  },
                  decoration: InputDecoration(
                    hintText: '10 или 12 цифр',
                    hintStyle: hintStyle,
                  ),
                ),
              ),
              _hairlineDivider(context),
              _IosGroupedFieldRow(
                icon: Icons.numbers_rounded,
                iconColor: AppTheme.systemMint,
                label: 'ОГРН',
                trailing: _buildCopyPill(
                  controller: _ogrnController,
                  label: 'ОГРН',
                ),
                child: TextFormField(
                  controller: _ogrnController,
                  keyboardType: TextInputType.number,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(15),
                  ],
                  validator: (v) {
                    final s = v?.trim() ?? '';
                    if (s.isEmpty) return null;
                    if (s.length > 15) return 'Не больше 15 цифр';
                    if (int.tryParse(s) == null) return 'Только цифры';
                    return null;
                  },
                  decoration: InputDecoration(
                    hintText: '13 или 15 цифр',
                    hintStyle: hintStyle,
                  ),
                ),
              ),
              _hairlineDivider(context),
              _IosGroupedFieldRow(
                icon: Icons.account_balance_rounded,
                iconColor: AppTheme.systemPurple,
                label: 'Реквизиты',
                child: TextFormField(
                  controller: _requisitesController,
                  minLines: 3,
                  maxLines: 5,
                  keyboardType: TextInputType.multiline,
                  decoration: InputDecoration(
                    hintText: 'Банк, р/с, адрес — для квитанций',
                    hintStyle: hintStyle,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 14,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFunctionSection(BuildContext context) {
    final secondaryColor = _secondaryTextColor(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IosSectionHeader('Функция организации'),
        IosGlassCard(
          padding: const EdgeInsets.all(12),
          child: OrganizationFunctionSelector(
            value: _organizationFunction,
            introColor: secondaryColor,
            descriptionColor: secondaryColor,
            descriptionFontSize: 13.0,
            colorResolver: _readableFunctionColor,
            onChanged: (fn) {
              setState(() => _organizationFunction = fn);
              _conflictCtrl?.markDirty('organization_function');
              _syncDirtyState();
            },
          ),
        ),
      ],
    );
  }

  Widget _buildStatusSection(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final green = AppTheme.green(context);
    final orange = AppTheme.orange(context);
    final red = AppTheme.red(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IosSectionHeader('Статус'),
        IosGlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              IosSquircleIcon(
                icon: _isActive
                    ? Icons.verified_user_rounded
                    : Icons.block_rounded,
                color: _isActive ? green : orange,
                size: 32,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Организация активна',
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _isActive
                          ? 'Сотрудники могут входить в систему'
                          : 'Вход заблокирован для всех сотрудников этой организации',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.32,
                        color: _isActive
                            ? _secondaryTextColor(context)
                            : _readableOrange(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch.adaptive(
                value: _isActive,
                activeTrackColor: green,
                onChanged: (v) {
                  setState(() => _isActive = v);
                  _conflictCtrl?.markDirty('is_active');
                  _syncDirtyState();
                },
              ),
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          child: !_isActive
              ? Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: IosGlassCard(
                    tintColor: red,
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        IosSquircleIcon(
                          icon: Icons.warning_amber_rounded,
                          color: red,
                          size: 32,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Сотрудники организации не смогут войти в систему, '
                            'пока организация отключена.',
                            style: TextStyle(
                              color: red,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _buildFirstAdminSection(BuildContext context) {
    final accent = AppTheme.accent(context);
    final orange = AppTheme.orange(context);
    final compact = MediaQuery.sizeOf(context).width < 420 ||
        MediaQuery.textScalerOf(context).scale(1.0) > 1.15;
    final hintStyle = TextStyle(
      color: _hintTextColor(context),
      fontSize: compact ? 13 : null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IosSectionHeader('Первый администратор'),
        IosGlassCard(
          child: Column(
            children: [
              _IosGroupedFieldRow(
                icon: Icons.person_rounded,
                iconColor: AppTheme.systemIndigo,
                label: 'ФИО',
                child: TextFormField(
                  controller: _adminFullNameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    hintText: 'Иванов Иван Иванович',
                    hintStyle: hintStyle,
                    hintMaxLines: 2,
                  ),
                ),
              ),
              _hairlineDivider(context),
              _IosGroupedFieldRow(
                icon: Icons.account_circle_rounded,
                iconColor: accent,
                label: 'Логин',
                requiredField: true,
                child: TextFormField(
                  controller: _adminUsernameController,
                  autocorrect: false,
                  enableSuggestions: false,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) => (v == null || v.trim().length < 3)
                      ? 'Минимум 3 символа'
                      : null,
                  decoration: InputDecoration(
                    hintText: 'admin_teplo',
                    hintStyle: hintStyle,
                    hintMaxLines: 2,
                  ),
                ),
              ),
              _hairlineDivider(context),
              _IosGroupedFieldRow(
                icon: Icons.mail_rounded,
                iconColor: AppTheme.systemTeal,
                label: 'Email',
                requiredField: true,
                child: TextFormField(
                  controller: _adminEmailController,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) {
                    final s = v?.trim() ?? '';
                    if (s.isEmpty) return 'Укажите email';
                    if (!s.contains('@') || !s.contains('.')) {
                      return 'Некорректный email';
                    }
                    return null;
                  },
                  decoration: InputDecoration(
                    hintText: 'admin@teploservice.ru',
                    hintStyle: hintStyle,
                    hintMaxLines: 2,
                    contentPadding: compact
                        ? const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          )
                        : null,
                  ),
                ),
              ),
              _hairlineDivider(context),
              _IosGroupedFieldRow(
                icon: Icons.lock_rounded,
                iconColor: orange,
                label: 'Пароль',
                requiredField: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      controller: _adminPasswordController,
                      obscureText: _obscurePassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      validator: (v) => (v == null || v.length < 8)
                          ? 'Минимум 8 символов'
                          : null,
                      decoration: InputDecoration(
                        hintText: 'Минимум 8 символов',
                        hintStyle: hintStyle,
                        hintMaxLines: 2,
                        contentPadding: compact
                            ? const EdgeInsets.fromLTRB(12, 12, 4, 12)
                            : null,
                        suffixIconConstraints: compact
                            ? const BoxConstraints(minWidth: 40, minHeight: 40)
                            : null,
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword
                              ? 'Показать пароль'
                              : 'Скрыть пароль',
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    AnimatedBuilder(
                      animation: Listenable.merge([
                        _adminUsernameController,
                        _adminPasswordController,
                      ]),
                      builder: (context, _) {
                        final canCopy =
                            _adminUsernameController.text.trim().isNotEmpty ||
                                _adminPasswordController.text.isNotEmpty;
                        return Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _IosCompactActionChip(
                              icon: Icons.auto_awesome_rounded,
                              label: 'Сгенерировать',
                              color: accent,
                              onTap: _generatePassword,
                            ),
                            _IosCompactActionChip(
                              icon: Icons.copy_rounded,
                              label: 'Скопировать логин и пароль',
                              color: _readableGreen(context),
                              onTap: canCopy ? _copyAdminCredentials : null,
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            'Администратор получит полный набор прав и дальше сам создаст '
            'остальных сотрудников. Логин уникален для всей системы — '
            'по нему определяется организация при входе.',
            style: TextStyle(
              color: _secondaryTextColor(context),
              fontSize: 13,
              height: 1.38,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCopyPill({
    required TextEditingController controller,
    required String label,
  }) {
    final accent = AppTheme.accent(context);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        if (value.text.trim().isEmpty) return const SizedBox.shrink();
        return _IosCompactActionChip(
          icon: Icons.copy_rounded,
          label: 'Копировать',
          color: accent,
          onTap: () => _copyToClipboard(label, value.text),
        );
      },
    );
  }

  Widget _buildBottomSaveButton(
    BuildContext context, {
    required bool isWideCreate,
  }) {
    final cs = Theme.of(context).colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 420 ||
        MediaQuery.textScalerOf(context).scale(1.0) > 1.15;
    final button = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: 50,
        minWidth: isWideCreate ? 320 : double.infinity,
        maxWidth: isWideCreate ? 320 : double.infinity,
      ),
      child: FilledButton.icon(
        onPressed: (_isSaving ||
                (_conflictCtrl != null && !_conflictCtrl!.canSave))
            ? null
            : _save,
        style: FilledButton.styleFrom(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 14 : 20,
            vertical: 12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        icon: _isSaving
            ? Builder(
                builder: (ctx) => SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: IconTheme.of(ctx).color ?? cs.onPrimary,
                  ),
                ),
              )
            : Icon(
                _isEditing
                    ? Icons.check_rounded
                    : Icons.add_business_rounded,
                size: 20,
              ),
        label: Text(
          _isEditing ? 'Сохранить' : 'Создать организацию',
          textAlign: TextAlign.center,
        ),
      ),
    );

    if (isWideCreate) {
      return Align(alignment: Alignment.centerRight, child: button);
    }
    return button;
  }

  Widget _hairlineDivider(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 420 ||
        MediaQuery.textScalerOf(context).scale(1.0) > 1.15;
    return Divider(
      height: 0.75,
      thickness: 0.75,
      color: AppTheme.glassBorder(context),
      indent: compact ? 14 : 56,
      endIndent: 14,
    );
  }
}

/// Строка ввода внутри Inset Grouped секции: squircle-иконка, чёткая подпись
/// (с опциональным действием справа) и поле ввода с радиусом 14.
class _IosGroupedFieldRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final bool requiredField;
  final Widget? trailing;
  final Widget child;

  const _IosGroupedFieldRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.child,
    this.requiredField = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final red = AppTheme.red(context);
    final labelColor =
        isDark ? cs.onSurface.withAlpha(225) : const Color(0xFF2C2C32);
    final compact = MediaQuery.sizeOf(context).width < 420 ||
        MediaQuery.textScalerOf(context).scale(1.0) > 1.15;

    final labelWidget = RichText(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: labelColor,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        children: [
          if (requiredField)
            TextSpan(
              text: ' *',
              style: TextStyle(
                color: red,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );

    if (compact) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                IosSquircleIcon(
                  icon: icon,
                  color: iconColor,
                  size: 26,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      labelWidget,
                      ?trailing,
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: IosSquircleIcon(
              icon: icon,
              color: iconColor,
              size: 30,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: labelWidget),
                    if (trailing != null) ...[
                      const SizedBox(width: 8),
                      trailing!,
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                child,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Компактная стеклянная капсула-кнопка для быстрых действий в форме
/// (генерация пароля, копирование реквизитов).
class _IosCompactActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  const _IosCompactActionChip({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enabled = onTap != null;
    final effectiveColor = enabled
        ? color
        : (isDark ? const Color(0xFF9E9EA8) : const Color(0xFF5C5C66));

    return Semantics(
      button: true,
      enabled: enabled,
      child: Material(
        color: enabled
            ? color.withAlpha(isDark ? 34 : 20)
            : AppTheme.subtleFill(context),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: enabled
                    ? color.withAlpha(isDark ? 80 : 55)
                    : AppTheme.glassBorder(context),
                width: 0.75,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(icon, size: 14, color: effectiveColor),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: effectiveColor,
                      fontSize: 12,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
