import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../services/base_api_service.dart';
import '../services/permission_service.dart';
import '../services/offline_cache_interceptor.dart';
import '../services/realtime_transport.dart' show httpOnlyExtraKey;
import '../services/retry_interceptor.dart';
import '../services/realtime_event_bus.dart';
import '../services/tenant_service.dart';
import '../utils/app_theme.dart';
import '../utils/realtime_screen_mixin.dart';
import '../widgets/ios_ui.dart';
import '../widgets/session_action_guard.dart';
import 'employee_access.dart';

// Матрицу и журнал нельзя получать из локального кэша. Команда с уже
// использованной версией при повторной отправке станет конфликтом.
Options _permissionsOptions({bool write = false}) => Options(
  headers: const {'Cache-Control': 'no-store'},
  extra: {
    httpOnlyExtraKey: true,
    offlineBypassExtraKey: true,
    offlineNoStoreExtraKey: true,
    offlineSkipFallbackExtraKey: true,
    if (write) retrySkipExtraKey: true,
  },
);

dynamic _fresh(Response<dynamic> response) {
  if (response.statusCode != 200 || response.extra[offlineCacheExtraKey] == true) {
    throw const FormatException();
  }
  return response.data;
}

bool _denied(Object error) =>
    error is DioException && const {401, 403, 404}.contains(error.response?.statusCode);

String _serverError(Object error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['detail'] is String) return data['detail'] as String;
  }
  return 'Не удалось проверить ответ сервера. Попробуйте ещё раз.';
}

/// Изменение матрицы требует user.manage_permissions независимо от роли.
///
/// API:
///   GET  /permissions/registry     — каталог ключей
///   GET  /permissions/{user_id}    — текущие права
///   PUT  /permissions/{user_id}    — дельта-обновление
///   POST /permissions/{user_id}/reset — сброс к пресету роли
class PermissionEditorScreen extends ConsumerStatefulWidget {
  final int userId;
  final String userName;

  const PermissionEditorScreen({super.key, required this.userId, required this.userName});

  @override
  ConsumerState<PermissionEditorScreen> createState() => _PermissionEditorScreenState();
}

class _PermissionEditorScreenState extends ConsumerState<PermissionEditorScreen>
    with RealtimeScreenMixin<PermissionEditorScreen>, SessionActionGuard<PermissionEditorScreen> {
  late final Object _session = ref.read(employeeSessionProvider);
  bool _deleted = false;
  bool _refreshPending = false;
  bool _searching = false;
  String _query = '';
  String _reason = '';
  bool _expired = false;
  bool _unavailable = false;
  String? _notice;
  int? _version;
  Route<dynamic>? _overlay;

  bool get _sameSession =>
      mounted && !_expired && identical(_session, ref.read(employeeSessionProvider));
  bool get _canManage => _sameSession && !_deleted && mayAct(PermissionKey.userManagePermissions);
  bool get _online => _canManage && !ref.read(isOfflineProvider);
  bool get _ready => _online && !_isLoading && !_isSaving && _error == null;

  bool _current(int request, Dio dio) =>
      _online && request == _request && identical(dio, ref.read(dioProvider));

  WidgetBuilder _track(WidgetBuilder builder) {
    final target = widget.userId;
    return (ctx) {
      final route = ModalRoute.of(ctx);
      if (!_online || target != widget.userId) {
        _closeRoute(route);
        return const SizedBox.shrink();
      }
      _overlay = route;
      return builder(ctx);
    };
  }

  void _hideOverlay() {
    final route = _overlay;
    _overlay = null;
    _closeRoute(route);
  }

  static void _closeRoute(Route<dynamic>? route) {
    if (route == null || !route.isActive) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive && !route.isFirst) route.navigator?.removeRoute(route);
    });
  }

  void _clear() {
    ++_request;
    _hideOverlay();
    _isSaving = false;
    _isLoading = false;
    _refreshPending = false;
    _version = null;
    _values = {};
    _originalValues = {};
    _sections = [];
    _registry = null;
    _roleName = null;
    _roleKey = null;
    _isAdmin = false;
    _query = '';
    _reason = '';
    _unavailable = false;
    _searching = false;
    _error = null;
    _notice = null;
  }

  @override
  void didUpdateWidget(PermissionEditorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId) {
      _clear();
      _deleted = false;
      _load();
    }
  }

  @override
  void dispose() {
    _hideOverlay();
    super.dispose();
  }

  bool _isLoading = true;
  int _request = 0;
  List<_RegistryItem>? _registry;
  bool _isSaving = false;
  String? _error;
  String? _roleName;
  String? _roleKey;

  /// Цель — пользователь с ролью «Администратор».
  bool _isAdmin = false;

  /// Редактируем свои собственные права — предупреждаем отдельно: снятое
  /// подействует на редактирующего немедленно.
  bool get _isSelf => ref.read(employeeActorProvider) == widget.userId;

  /// Все ключи из registry, группированные по категории.
  List<_PermissionSection> _sections = [];

  /// Текущие значения тумблеров.
  Map<String, bool> _values = {};

  /// Оригинальные значения (для определения дельты).
  Map<String, bool> _originalValues = {};

  bool get _hasChanges => !mapEquals(_values, _originalValues);

  @override
  void initState() {
    super.initState();
    _load();
    subscribeRealtime(
      {'user_permission', 'user'},
      readsFromServer: true,
      onEvents: (events) {
        if (!_canManage) return;
        if (events.any(
          (e) =>
              e.entityType == 'user' &&
              e.action == RealtimeAction.delete &&
              e.affectsId(widget.userId),
        )) {
          _clear();
          _deleted = true;
          final route = ModalRoute.of(context);
          if (route != null && !route.isFirst && route.isActive) {
            Navigator.of(context).removeRoute(route);
          } else {
            setState(() {
              _isLoading = false;
              _error = 'Пользователь удалён';
            });
          }
          return;
        }
        if (_isSaving) {
          _refreshPending = true;
        } else {
          if (events.any((e) => e.isSystemReload)) _registry = null;
          _load(silent: true, mergeDirty: true);
        }
      },
      where: (e) {
        if (e.isBulkReload) return true;
        if (e.entityType == 'user') {
          return !const {'login', 'logout'}.contains(e.rawAction) && e.affectsId(widget.userId);
        }
        final user =
            e.entityData?['target_user_id'] ??
            e.changes?['target_user_id'] ??
            (e.parentType == 'user' ? e.parentId : null);
        return user != null
            ? user.toString() == widget.userId.toString()
            : e.affectsId(widget.userId);
      },
    );
  }

  // ─── Load ───

  Future<void> _load({bool silent = false, bool mergeDirty = false, bool conflict = false}) async {
    if (!_online) return;
    final request = ++_request;
    final dio = ref.read(dioProvider);
    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final registryItems =
          _registry ??
          ((_fresh(await dio.get('/permissions/registry', options: _permissionsOptions()))['items'])
                  as List)
              .where((e) => e['legacy_only'] != true && !PermissionKey.legacyOnly.contains(e['key']))
              .map(
                (e) => _RegistryItem(
                  key: e['key'] as String,
                  description: e['description'] as String,
                  category: e['category'] as String,
                ),
              )
              .toList();
      if (!_current(request, dio)) return;
      if (registryItems.isEmpty ||
          registryItems.map((e) => e.key).toSet().length != registryItems.length) {
        throw const FormatException();
      }
      _registry = registryItems;
      final data = _fresh(
        await dio.get('/permissions/${widget.userId}', options: _permissionsOptions()),
      );
      if (!_current(request, dio)) return;
      _accept(data, registryItems, mergeDirty: mergeDirty);
      if (conflict) {
        setState(
          () => _notice = _hasChanges
              ? 'Права уже изменены. Ваши правки не отправлены. Сверьте их и сохраните ещё раз.'
              : 'Права уже изменены. Проверьте актуальные значения.',
        );
      }
    } catch (e) {
      if (!_current(request, dio)) return;
      _failure(e, loading: !silent || _sections.isEmpty);
    }
  }

  void _failure(Object error, {bool loading = false}) {
    if (_denied(error)) {
      setState(() {
        _clear();
        _unavailable = true;
        _error = 'Нет доступа или сотрудник больше не найден.';
      });
      return;
    }
    setState(() {
      _isLoading = false;
      if (loading) {
        _error = _serverError(error);
      } else {
        _notice = _serverError(error);
      }
    });
  }

  void _accept(dynamic data, List<_RegistryItem> registryItems, {bool mergeDirty = false}) {
    final permData = data as Map<String, dynamic>;
    final version = permData['version'] as int?;
    final org = ref.read(employeeOrganizationProvider);
    if ((permData.containsKey('user_id') && permData['user_id'] != widget.userId) ||
        (permData.containsKey('organization_id') && permData['organization_id'] != org) ||
        (version != null && version < 1) ||
        (_version != null && (version == null || version < _version!))) {
      throw const FormatException();
    }
    final rawPerms = Map<String, bool>.from(permData['permissions'] as Map)
      ..removeWhere((key, _) => PermissionKey.legacyOnly.contains(key));
    final roleName = (permData['role_display_name'] ?? permData['role']) as String?;
    final isAdmin = permData['is_admin'] == true;
    final grouped = <String, List<_RegistryItem>>{};
    for (final item in registryItems) {
      // Отсутствие advance.* означает наследование, явный false его отключает.
      if (!PermissionKey.advanceKeys.contains(item.key)) {
        rawPerms.putIfAbsent(item.key, () => false);
      }
      grouped.putIfAbsent(item.category, () => []).add(item);
    }

    final sections = grouped.entries.map((e) {
      final items =
          e.value
              .map(
                (r) => _PermissionItem(
                  key: r.key,
                  title: _localizedAction(r.key),
                  description: r.description,
                ),
              )
              .toList()
            ..sort((a, b) => a.title.compareTo(b.title));

      return _PermissionSection(
        category: e.key,
        title: _localizedCategory(e.key),
        icon: _categoryIcon(e.key),
        items: items,
      );
    }).toList()..sort((a, b) => a.title.compareTo(b.title));

    final nextValues = Map<String, bool>.from(rawPerms);
    final known = registryItems.map((e) => e.key).toSet();
    if (mergeDirty && _hasChanges) {
      for (final entry in _delta.entries) {
        if (known.contains(entry.key)) nextValues[entry.key] = entry.value;
      }
    }

    setState(() {
      _unavailable = false;
      _version = version;
      _sections = sections;
      _values = nextValues;
      _originalValues = rawPerms;
      _roleName = roleName ?? _roleName;
      _roleKey = permData['role'] as String? ?? _roleKey;
      _isAdmin = isAdmin;
      _error = null;
      _isLoading = false;
      if (!_hasChanges) _reason = '';
      _notice = mergeDirty && _hasChanges
          ? 'Права обновлены. Ваши правки ещё не отправлены. Проверьте их перед сохранением.'
          : null;
    });
  }

  Map<String, bool> get _delta => {
    for (final item in _values.entries)
      if (_originalValues[item.key] != item.value &&
          (ref.read(currentOrganizationFunctionProvider).hasUk ||
              !PermissionKey.financeKeys.contains(item.key)))
        item.key: item.value,
  };

  Future<void> _writeFailed(Object error, int request, Dio dio) async {
    if (!_current(request, dio)) return;
    if (error is DioException && error.response?.statusCode == 409) {
      _refreshPending = false;
      _registry = null;
      setState(() => _isSaving = false);
      await _load(mergeDirty: true, conflict: true);
    } else {
      _failure(error);
    }
  }

  void _finish(int request, Dio dio) {
    if (!_current(request, dio)) return;
    setState(() => _isSaving = false);
    if (_refreshPending) {
      _refreshPending = false;
      _registry = null;
      _load(silent: true, mergeDirty: true);
    }
  }

  // ─── Save ───

  Future<void> _save() async {
    if (!_ready) return;
    final delta = _delta;
    if (delta.isEmpty || (_isSelf && delta[PermissionKey.userManagePermissions] == false)) return;
    final request = ++_request;
    final dio = ref.read(dioProvider);
    setState(() => _isSaving = true);
    try {
      String? reason;
      if (delta.keys.any(PermissionKey.financialAssignments.contains)) {
        String draft = _reason;
        reason = await showDialog<String>(
          context: context,
          builder: _track(
            (ctx) => StatefulBuilder(
              builder: (ctx, refresh) => AlertDialog(
                title: const Text('Изменение финансовых прав'),
                content: SingleChildScrollView(
                  child: TextFormField(
                    initialValue: draft,
                    autofocus: true,
                    minLines: 2,
                    maxLines: 5,
                    maxLength: 500,
                    decoration: const InputDecoration(labelText: 'Основание изменения'),
                    onChanged: (value) => refresh(() => draft = value.trim()),
                  ),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
                  FilledButton(
                    onPressed: draft.length >= 3 ? () => Navigator.pop(ctx, draft) : null,
                    child: const Text('Применить права'),
                  ),
                ],
              ),
            ),
          ),
        );
        if (!_current(request, dio)) return;
        _reason = reason ?? '';
        if (reason == null || _refreshPending) return;
      }

      final data = _fresh(
        await dio.put(
          '/permissions/${widget.userId}',
          data: {'permissions': delta, 'reason': ?reason, 'expected_version': ?_version},
          options: _permissionsOptions(write: true),
        ),
      );
      if (!_current(request, dio)) return;
      if (data is! Map ||
          data['permissions'] is! Map ||
          delta.entries.any((entry) => data['permissions'][entry.key] != entry.value)) {
        throw const FormatException();
      }
      _accept(data, _registry!);
      if (_isSelf) {
        await ref.read(permissionStateProvider.notifier).verifyAfterChange();
        if (!_current(request, dio)) return;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: const Text('Права обновлены'), backgroundColor: AppTheme.green(context)),
      );
      final route = ModalRoute.of(context);
      if (route != null && !route.isFirst && route.isCurrent) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      await _writeFailed(e, request, dio);
    } finally {
      _finish(request, dio);
    }
  }

  // ─── Reset ───

  Future<void> _resetToPreset() async {
    if (!_ready) return;
    final request = ++_request;
    final original = _originalValues;
    final dio = ref.read(dioProvider);
    // Соответствует LEGACY_ROLE_MAPPING сервера при сбросе без role_key.
    final presetKey = switch (_roleKey) {
      'OBSERVER' => 'OFFICE_WORKER',
      'GUEST' => 'OPERATOR',
      _ => _roleKey,
    };
    setState(() => _isSaving = true);
    try {
      final response = await dio.get('/permissions/presets', options: _permissionsOptions());
      if (!mounted || !_current(request, dio) || _refreshPending) return;
      final preset = (_fresh(response) as List)
          .whereType<Map>()
          .where((p) => presetKey != null && p['role_key'] == presetKey)
          .firstOrNull;
      final permissions = preset?['permissions'];
      if (permissions is! Map || permissions.isEmpty || permissions.values.any((v) => v is! bool)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось проверить пресет роли. Права не изменены.')),
        );
        return;
      }
      final target = Map<String, bool>.from(permissions)
        ..removeWhere((key, _) => PermissionKey.legacyOnly.contains(key));
      for (final key in PermissionKey.financialAssignments) {
        if (original.containsKey(key)) {
          target[key] = original[key]!;
        } else {
          target.remove(key);
        }
      }
      final keys = {...original.keys, ...target.keys}.toList()..sort();
      final changes = keys.where((k) => (original[k] ?? false) != (target[k] ?? false));
      final role = preset?['display_name'] ?? presetKey;
      final selfLock = _isSelf && target[PermissionKey.userManagePermissions] != true;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: _track(
          (ctx) => AlertDialog(
            scrollable: true,
            title: const Text('Сбросить права доступа?'),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.userName, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('Роль: $_roleName'),
                Text('Пресет: $role'),
                if (ref.read(currentOrganizationFunctionProvider).hasUk)
                  const Text('Сохранённые права на финансы, закупки и выплаты останутся прежними.'),
                const Text('Назначения по подотчёту сохранятся.'),
                const SizedBox(height: 12),
                if (changes.isEmpty)
                  const Text('Сохранённые права уже соответствуют пресету.')
                else ...[
                  const Text('Изменения вступят в силу сразу.'),
                  for (final enabled in [false, true])
                    if (changes.any((k) => (target[k] ?? false) == enabled)) ...[
                      const SizedBox(height: 12),
                      Text(
                        enabled ? 'Будет разрешено' : 'Будет запрещено',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      for (final key in changes)
                        if ((target[key] ?? false) == enabled)
                          Text(
                            '• ${_localizedCategory(key.split('.').first)} — ${_localizedAction(key)}',
                          ),
                    ],
                ],
                if (selfLock)
                  const Text(
                    'Этот сброс снимет у вас право управления доступом. Выберите права вручную.',
                  ),
                if (_hasChanges) ...[
                  const SizedBox(height: 12),
                  const Text('Несохранённые правки будут потеряны.'),
                ],
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
              if (!selfLock && (changes.isNotEmpty || _hasChanges))
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.red(ctx)),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(changes.isEmpty ? 'Отменить правки' : 'Сбросить права'),
                ),
            ],
          ),
        ),
      );
      if (confirmed != true || !_current(request, dio) || _refreshPending) return;
      if (changes.isEmpty) {
        setState(() {
          _values = Map.of(original);
          _reason = '';
          _notice = null;
        });
        return;
      }
      final data = _fresh(
        await dio.post(
          '/permissions/${widget.userId}/reset',
          data: {'expected_version': ?_version},
          options: _permissionsOptions(write: true),
        ),
      );
      if (!_current(request, dio)) return;
      if (data is Map && data.containsKey('permissions')) {
        _accept(data, _registry!);
      } else {
        // Старые серверы подтверждали сброс без матрицы.
        setState(() => _isSaving = false);
        await _load();
        if (!_current(request + 1, dio)) return;
      }
      if (_online && _isSelf) {
        await ref.read(permissionStateProvider.notifier).verifyAfterChange();
      }
    } catch (e) {
      await _writeFailed(e, request, dio);
    } finally {
      _finish(request, dio);
    }
  }

  // ─── Audit log (GET /permissions/audit) ───

  Future<void> _showAuditLog() async {
    if (!_ready) return;
    final target = widget.userId;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.sheetCornerRadius)),
      ),
      builder: _track(
        (ctx) => _PermissionAuditSheet(
          userId: widget.userId,
          userName: widget.userName,
          localizeAction: _localizedAction,
          onDenied: (error) {
            if (_online && target == widget.userId) _failure(error);
          },
        ),
      ),
    );
  }

  // ─── Role presets (GET /permissions/presets) ───

  Future<void> _showPresetsSheet() async {
    if (!_ready) return;
    final request = _request;
    final dio = ref.read(dioProvider);
    Future<dynamic> loadPresets() async {
      try {
        return _fresh(await dio.get('/permissions/presets', options: _permissionsOptions()));
      } catch (error) {
        if (_current(request, dio) && _denied(error)) _failure(error);
        rethrow;
      }
    }

    late final future = loadPresets();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.sheetCornerRadius)),
      ),
      builder: _track(
        (ctx) => SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.7,
          child: FutureBuilder<dynamic>(
            future: future,
            builder: (ctx, snap) {
              return Column(
                children: [
                  const IosSheetHeader(
                    title: 'Применить пресет роли',
                    icon: Icons.layers_rounded,
                    iconColor: AppTheme.systemIndigo,
                  ),
                  Expanded(
                    child: snap.connectionState == ConnectionState.waiting
                        ? const Center(child: CircularProgressIndicator())
                        : snap.hasError
                        ? Center(child: Text('Ошибка: ${_serverError(snap.error!)}'))
                        : Builder(
                            builder: (_) {
                              final presets = (snap.data is List ? snap.data as List : const [])
                                  .whereType<Map>()
                                  .map((e) => Map<String, dynamic>.from(e))
                                  .toList();
                              if (presets.isEmpty) {
                                return const Center(child: Text('Пресеты не найдены'));
                              }
                              return ListView.separated(
                                padding: const EdgeInsets.all(12),
                                itemCount: presets.length,
                                separatorBuilder: (_, _) => const Divider(height: 1),
                                itemBuilder: (_, i) {
                                  final p = presets[i];
                                  final perms =
                                      (p['permissions'] as Map?)?.map(
                                        (k, v) => MapEntry(k.toString(), v == true),
                                      ) ??
                                      <String, bool>{};
                                  perms.removeWhere(
                                    (key, _) =>
                                        PermissionKey.financialAssignments.contains(key) ||
                                        !_values.containsKey(key) ||
                                        (_isSelf && key == PermissionKey.userManagePermissions),
                                  );
                                  final enabledCount = perms.values.where((v) => v).length;
                                  final displayName =
                                      p['display_name']?.toString() ??
                                      p['role_key']?.toString() ??
                                      '';
                                  final desc = p['description']?.toString() ?? '';
                                  return ListTile(
                                    leading: CircleAvatar(
                                      backgroundColor: AppTheme.systemIndigo.withAlpha(25),
                                      child: const Icon(
                                        Icons.shield_outlined,
                                        color: AppTheme.systemIndigo,
                                        size: 20,
                                      ),
                                    ),
                                    title: Text(
                                      displayName,
                                      style: const TextStyle(fontWeight: FontWeight.w600),
                                    ),
                                    subtitle: Text(
                                      '${desc.isNotEmpty ? '$desc · ' : ''}Включено $enabledCount из ${perms.length}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      if (!_current(request, dio) || !_ready) return;
                                      setState(() {
                                        for (final entry in perms.entries) {
                                          if (_values.containsKey(entry.key)) {
                                            _values[entry.key] = entry.value;
                                          }
                                        }
                                      });
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Применён пресет «$displayName». Нажмите «Сохранить».',
                                          ),
                                          backgroundColor: AppTheme.systemIndigo,
                                        ),
                                      );
                                    },
                                  );
                                },
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ─── Build ───

  // Закрепляем имя, чтобы после прокрутки было видно, чьи права меняются.
  Widget _withIdentity(Widget child) {
    final offline = ref.watch(isOfflineProvider);
    final searching = _searching && !offline;
    final hasNotice = _notice != null && !offline;
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          // При открытой клавиатуре оставляем место для переключателей.
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: constraints.maxHeight * (searching || hasNotice ? .65 : .3),
            ),
            child: SingleChildScrollView(
              primary: false,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Сотрудник: ${widget.userName}',
                      key: const ValueKey('permission_employee'),
                      textAlign: TextAlign.center,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (searching)
                    TextFormField(
                      key: ValueKey('rights-query-${widget.userId}'),
                      initialValue: _query,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Название, описание или ключ',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (value) => setState(() => _query = value),
                    ),
                  if (hasNotice) Text(_notice!, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }

  Widget _savedPermissions() {
    final own = ref.watch(employeeActorProvider) == widget.userId;
    final snapshot = watchActionRights();
    // Не подставляем права вошедшего сотрудника для чужой карточки.
    // Для другого сотрудника можно показать лишь уже открытую матрицу.
    final rawSaved = own && snapshot.isLoaded
        ? snapshot.permissions
        : _canManage
        ? _originalValues
        : const <String, bool>{};
    final mode = ref.watch(currentOrganizationFunctionProvider);
    final hasUk = mode.hasUk;
    final saved = {
      ...rawSaved,
      for (final key in PermissionKey.effectiveAdvanceRights(rawSaved, mode.apiValue)) key: true,
    };
    final keys =
        saved.keys.where((key) => hasUk || !PermissionKey.financeKeys.contains(key)).toList()
          ..sort();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryColor = isDark ? const Color(0xFFD1D1D6) : const Color(0xFF44444C);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Scaffold(
      appBar: AppBar(title: const Text('Права доступа')),
      body: _withIdentity(
        Center(
          child: IosAdaptiveBody(
            child: keys.isEmpty
                ? LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: constraints.maxHeight),
                        child: IosEmptyState(
                          icon: Icons.cloud_off_rounded,
                          iconColor: AppTheme.orange(context),
                          title: 'Права сотрудника',
                          subtitle: 'Права сотрудника появятся после подключения к серверу.',
                          subtitleColor: secondaryColor,
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: keys.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return IosGlassCard(
                          tintColor: AppTheme.accent(context),
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 18,
                                color: isDark
                                    ? AppTheme.accent(context)
                                    : Color.lerp(AppTheme.accent(context), Colors.black, 0.35)!,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Сохранённые права доступны только для чтения. Изменить их можно после подключения.',
                                  style: TextStyle(fontSize: 13, height: 1.38, color: onSurface),
                                ),
                              ),
                            ],
                          ),
                        );
                      }
                      final key = keys[index - 1];
                      final allowed = saved[key] == true;
                      final allowedColor = isDark
                          ? AppTheme.green(context)
                          : Color.lerp(AppTheme.green(context), Colors.black, 0.42)!;
                      return ListTile(
                        leading: Icon(_categoryIcon(key.split('.').first), color: secondaryColor),
                        title: Text(
                          _localizedAction(key),
                          style: TextStyle(color: onSurface, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          _localizedCategory(key.split('.').first),
                          style: TextStyle(color: secondaryColor),
                        ),
                        trailing: Icon(
                          allowed ? Icons.check_circle_outline : Icons.remove_circle_outline,
                          color: allowed ? allowedColor : secondaryColor,
                          semanticLabel: allowed ? 'Разрешено' : 'Запрещено',
                        ),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canManage = watchActionRights().allowsAction(PermissionKey.userManagePermissions);
    final same = identical(_session, ref.watch(employeeSessionProvider));
    final offline = ref.watch(isOfflineProvider);
    ref.watch(employeeActorProvider);
    ref.listen(employeeSessionProvider, (_, _) => setState(_clear));
    ref.listen(employeeActorProvider, (previous, next) {
      if (previous != null && previous != next) {
        _expired = true;
        setState(_clear);
      }
    });
    ref.listen(dioProvider, (previous, next) {
      if (!identical(previous, next)) {
        _expired = true;
        setState(_clear);
      }
    });
    ref.listen(
      permissionStateProvider.select(
        (value) => value.allowsAction(PermissionKey.userManagePermissions),
      ),
      (_, allowed) {
        if (!allowed) {
          setState(_clear);
        } else {
          _load();
        }
      },
    );
    ref.listen(currentOrganizationFunctionProvider, (_, org) {
      setState(() {
        _hideOverlay();
        ++_request;
        _isSaving = false;
        _refreshPending = false;
        _reason = '';
        if (!org.hasUk) {
          for (final key in PermissionKey.financeKeys) {
            if (_originalValues.containsKey(key)) _values[key] = _originalValues[key]!;
          }
        }
      });
      _load(mergeDirty: true);
    });
    ref.listen(isOfflineProvider, (previous, offline) {
      if (offline) {
        _reason = '';
        _hideOverlay();
        ++_request;
        _isSaving = false;
        _refreshPending = false;
      } else if (previous == true) {
        _registry = null;
        _load(mergeDirty: true);
      }
    });
    if (_unavailable && !offline && same && !_expired && canManage) {
      return Scaffold(
        appBar: AppBar(title: const Text('Права')),
        body: _isLoading ? const Center(child: CircularProgressIndicator()) : _buildError(),
      );
    }
    if (!same || _expired || _deleted || (!canManage && (!offline || !_isSelf))) {
      return Scaffold(
        appBar: AppBar(title: const Text('Права')),
        body: Center(
          child: Text(_deleted ? 'Пользователь удалён' : 'Нет доступа к управлению правами'),
        ),
      );
    }
    return PopScope(
      canPop: !_isSaving && !_hasChanges,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _isSaving || !_hasChanges) return;
        final request = _request;
        final discard = await showIosConfirmDialog(
          context,
          title: 'Выйти без сохранения?',
          message: 'Несохранённые изменения прав будут потеряны.',
          cancelLabel: 'Продолжить правку',
          confirmLabel: 'Выйти',
          isDestructive: true,
        );
        if (discard && context.mounted && !_isSaving && request == _request && _canManage) {
          Navigator.of(context).pop();
        }
      },
      child: ref.watch(isOfflineProvider) ? _savedPermissions() : _editor(Theme.of(context)),
    );
  }

  Widget _editor(ThemeData theme) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        leadingWidth: 44,
        title: const FittedBox(fit: BoxFit.scaleDown, child: Text('Права')),
        actions: [
          IosCircleIconButton(
            icon: _searching ? Icons.close_rounded : Icons.search_rounded,
            tooltip: _searching ? 'Закрыть поиск' : 'Найти право',
            onPressed: !_ready
                ? null
                : () => setState(() {
                    _searching = !_searching;
                    _query = '';
                  }),
          ),
          const SizedBox(width: 6),
          IosCircleIconButton(
            icon: Icons.layers_outlined,
            tooltip: 'Пресеты ролей',
            onPressed: _ready ? _showPresetsSheet : null,
          ),
          const SizedBox(width: 6),
          IosCircleIconButton(
            icon: Icons.history_rounded,
            tooltip: 'Журнал изменений прав',
            onPressed: _ready ? _showAuditLog : null,
          ),
          if (_hasChanges) ...[
            const SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 105),
                child: FilledButton(
                  onPressed: _ready ? _save : null,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(_isSaving ? 'Подождите…' : 'Сохранить'),
                  ),
                ),
              ),
            ),
          ] else
            const SizedBox(width: 12),
        ],
      ),
      body: _withIdentity(
        _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? _buildError()
            : _buildContent(theme),
      ),
    );
  }

  Widget _buildError() {
    return SingleChildScrollView(
      child: IosEmptyState(
        icon: Icons.warning_amber_rounded,
        iconColor: AppTheme.orange(context),
        title: 'Не удалось загрузить права',
        subtitle: _error,
        action: FilledButton(
          onPressed: () => _load(mergeDirty: true),
          child: const Text('Повторить'),
        ),
      ),
    );
  }

  Widget _buildContent(ThemeData theme) {
    final accent = AppTheme.accent(context);
    final orange = AppTheme.orange(context);
    final mode = ref.watch(currentOrganizationFunctionProvider);
    final hasUk = mode.hasUk;
    final advances = PermissionKey.effectiveAdvanceRights(_values, mode.apiValue);
    final words = _query.toLowerCase().replaceAll('ё', 'е').split(RegExp(r'\s+'));
    final sections = <_PermissionSection, List<_PermissionItem>>{};
    for (final section in _sections) {
      for (final item in section.items) {
        if (!hasUk && PermissionKey.financeKeys.contains(item.key)) continue;
        final label = '${section.title} ${item.title} ${item.key} ${_description(item, hasUk)}'
            .toLowerCase()
            .replaceAll('ё', 'е');
        if (words.every(label.contains)) {
          (sections[section] ??= []).add(item);
        }
      }
    }

    return Align(
      alignment: Alignment.topCenter,
      child: IosAdaptiveBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
          children: [
            if (sections.isEmpty) const Text('Подходящих прав нет. Измените запрос.'),
            if (!_searching && _roleName != null) ...[
              IosGlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Как устроены права',
                      icon: Icon(Icons.help_outline_rounded, color: accent),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: _track(
                          (ctx) => AlertDialog(
                            title: const Text('Как устроены права'),
                            scrollable: true,
                            content: const Text(
                              'Просмотр сотрудников, изменение карточки и управление правами назначаются отдельно. '
                              'Доступ зависит от выбранных прав и режима организации.\n\n'
                              'Поиск находит название, описание или ключ. Сохранение отправляет только изменённые права. '
                              'Выбор пресета меняет черновик, а сброс применяет настройки текущей роли после подтверждения. '
                              'Финансовые права и подотчёт назначаются отдельно.\n\n'
                              'В истории могут остаться прежние права. Для переноса котельных и УК '
                              'используйте «Импорт данных». Синхронизация учитывает права каждого раздела.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Понятно'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Роль сотрудника', style: theme.textTheme.labelSmall),
                          Text(
                            _roleName!,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton(
                      onPressed: _isSaving ? null : _resetToPreset,
                      child: const Text('Сбросить', style: TextStyle(fontSize: 12.5)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            if (!_searching && (_isAdmin || _isSelf)) ...[
              IosGlassCard(
                tintColor: orange,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.warning_amber_rounded, size: 20, color: orange),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _isSelf
                            ? 'Это ваши права. Изменения действуют сразу. Право управления доступом себе снять нельзя.'
                            : 'Для администратора тоже действуют ограничения матрицы.',
                        style: theme.textTheme.bodySmall?.copyWith(height: 1.38),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
            ],

            // Permission sections
            for (final section in sections.keys) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
                child: Row(
                  children: [
                    Icon(section.icon, size: 16, color: accent),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        section.title.toUpperCase(),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.6,
                          color: theme.colorScheme.onSurface.withAlpha(145),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              IosGroupedSection(
                dividerIndent: 16,
                children: [
                  for (final item in sections[section]!)
                    SwitchListTile.adaptive(
                      key: ValueKey(item.key),
                      title: Text(
                        item.title,
                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500),
                      ),
                      subtitle: Text(
                        _description(item, hasUk),
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurface.withAlpha(135),
                        ),
                      ),
                      value: _values[item.key] ?? advances.contains(item.key),
                      activeThumbColor: Colors.white,
                      activeTrackColor: AppTheme.green(context),
                      onChanged:
                          _isSaving || (_isSelf && item.key == PermissionKey.userManagePermissions)
                          ? null
                          : (val) => setState(() {
                              if (PermissionKey.advanceKeys.contains(item.key) &&
                                  !_originalValues.containsKey(item.key)) {
                                _values.remove(item.key);
                                final inherited = PermissionKey.effectiveAdvanceRights(
                                  _values,
                                  mode.apiValue,
                                );
                                if (inherited.contains(item.key) == val) return;
                              }
                              _values[item.key] = val;
                              if (!_hasChanges) {
                                _notice = null;
                                _reason = '';
                              }
                            }),
                    ),
                ],
              ),
              const SizedBox(height: 18),
            ],
          ],
        ),
      ),
    );
  }

  // ─── Localization ───

  String _description(_PermissionItem item, bool hasUk) {
    if (item.key == PermissionKey.userUpdate) {
      return 'Изменять карточки сотрудников. Для изменения роли и записи без интернета нужно также управление правами.';
    }
    if (item.key == PermissionKey.userManagePermissions) {
      return 'Настраивать права и просматривать их историю. Для входа из списка сотрудников нужен просмотр пользователей. '
          'Изменять реквизиты организаций можно при наличии права «Лицевые счета → Просмотр».';
    }
    if (item.key == PermissionKey.accountCreate) {
      return '${item.description}. Включает выдачу и просмотр счетов по QR.';
    }
    if (item.key != PermissionKey.qrPaymentsReconcile) return item.description;
    if (_values[PermissionKey.accountCreate] != true) {
      return '${item.description}. Для доступа включите «Лицевые счета → Создание».';
    }
    if (hasUk && _values[PermissionKey.financeReconcile] == true) {
      return '${item.description}. Доступ также даёт право «Сверка с банком».';
    }
    return item.description;
  }

  static String _localizedCategory(String category) {
    return switch (category) {
      'advance' => 'Подотчёт и документы',
      'finance' => 'Доходы и расходы',
      'purchase' => 'Закупки по инцидентам',
      'payroll' => 'Зарплата и ГПХ',
      'boiler_house' => 'Котельные',
      'saved_location' => 'Адреса',
      'account' => 'Лицевые счета',
      'incident' => 'Инциденты',
      'incident_comment' => 'Комментарии',
      'photo' => 'Фотографии',
      'management_company' => 'Управляющие компании',
      'report' => 'Отчёты',
      'pulse_search' => 'Поиск по базе Pulse',
      'pulse_analytics' => 'Панели и уведомления Pulse',
      'operation_log' => 'Журнал работы',
      'resident' => 'Жильцы',
      'resident_dossier' => 'Досье и документы жильцов',
      'announcement' => 'Объявления жильцам',
      'legal_case' => 'Судебно-претензионная работа',
      'receipt_reconcile' => 'Сверка по чекам и диагностика',
      'qr_payments' => 'Платежи по QR',
      'meter' => 'Приборы учёта (ИПУ / ОДПУ)',
      'heating_network' => 'Тепловые сети (ГИС-трассы)',
      'equipment' => 'Оборудование',
      'user' => 'Пользователи',
      'action_log' => 'Журнал действий',
      'analytics' => 'Аналитика',
      'data' => 'Данные',
      'sync' => 'Синхронизация',
      'scope' => 'Видимость',
      _ => category.replaceAll('_', ' '),
    };
  }

  static IconData _categoryIcon(String category) {
    return switch (category) {
      'finance' => Icons.account_balance_wallet_outlined,
      'purchase' => Icons.shopping_cart_outlined,
      'advance' => Icons.receipt_long_outlined,
      'payroll' => Icons.payments_outlined,
      'boiler_house' => Icons.local_fire_department,
      'saved_location' => Icons.location_on,
      'account' => Icons.account_balance_wallet,
      'incident' => Icons.warning_amber,
      'incident_comment' => Icons.chat_bubble_outline,
      'photo' => Icons.photo_camera,
      'management_company' => Icons.business,
      'report' => Icons.description,
      'pulse_search' => Icons.search,
      'pulse_analytics' => Icons.dashboard_outlined,
      'operation_log' => Icons.list_alt,
      'resident' => Icons.groups_rounded,
      'resident_dossier' => Icons.badge_rounded,
      'announcement' => Icons.campaign_rounded,
      'legal_case' => Icons.gavel_rounded,
      'receipt_reconcile' => Icons.document_scanner_rounded,
      'qr_payments' => Icons.qr_code_rounded,
      'meter' => Icons.speed_rounded,
      'heating_network' => Icons.route_rounded,
      'equipment' => Icons.precision_manufacturing_outlined,
      'user' => Icons.people,
      'action_log' => Icons.history,
      'analytics' => Icons.bar_chart,
      'data' => Icons.swap_vert,
      'sync' => Icons.sync,
      'scope' => Icons.visibility,
      _ => Icons.settings,
    };
  }

  static String _localizedAction(String key) {
    const financialTitles = {
      PermissionKey.operationLogCreate: 'Ручной замер смены',
      PermissionKey.accountAssign: 'Связи домов с котельными и УК',
      PermissionKey.heatingNetworkWrite: 'Редактирование тепловых сетей',
      PermissionKey.equipmentWrite: 'Редактирование оборудования',
      PermissionKey.advanceCreate: 'Создание заявок',
      PermissionKey.advanceBuy: 'Покупки и свои отчёты',
      PermissionKey.advanceApprove: 'Согласование и подпись',
      PermissionKey.advanceCash: 'Кассир подотчёта',
      PermissionKey.advanceAccount: 'Проверка бухгалтером',
      PermissionKey.advanceBank: 'Банковские перечисления',
      PermissionKey.advanceRead: 'Аудит подотчёта',
      PermissionKey.advanceMaterial: 'Приёмка материалов',
      PermissionKey.advanceRecords: 'Акты и переписка',
      PermissionKey.advanceExport: 'Пакеты документов',
      PermissionKey.advanceManage: 'Правила и назначения',
      PermissionKey.qrPaymentsReconcile: 'Сверка переводов по QR',
      PermissionKey.financeRead: 'Журнал и остатки',
      PermissionKey.financeManage: 'Настройка касс и счетов',
      PermissionKey.financePost: 'Проведение операций',
      PermissionKey.financeCorrect: 'Исправления и возвраты',
      PermissionKey.financeExport: 'Выгрузка отчётов',
      PermissionKey.financeClose: 'Закрытие периодов',
      PermissionKey.financeReopen: 'Повторное открытие периода',
      PermissionKey.financeReconcile: 'Сверка с банком',
      PermissionKey.financeCashier: 'Кассовые смены',
      PermissionKey.purchaseRead: 'Просмотр закупок',
      PermissionKey.purchaseCreate: 'Создание заявлений',
      PermissionKey.purchaseApprove: 'Решение директора',
      PermissionKey.purchaseBuy: 'Подтверждение покупки',
      PermissionKey.purchaseDocuments: 'Документы закупки',
      PermissionKey.payrollRead: 'Просмотр расчётов',
      PermissionKey.payrollManage: 'Условия оплаты и начисления',
      PermissionKey.payrollPay: 'Выплаты сотрудникам',
      PermissionKey.payrollExport: 'Выгрузка ведомостей',
    };
    final title = financialTitles[key];
    if (title != null) return title;
    final action = key.split('.').last;
    return switch (action) {
      'read' => 'Просмотр',
      'create' => 'Создание',
      'update' => 'Редактирование',
      'delete' => 'Удаление',
      'export' => 'Экспорт',
      'import' => 'Импорт',
      'approve' => 'Утверждение',
      'verify' => 'Проверка и подтверждение',
      'upload_decision' => 'Загрузка файла решения суда',
      'scan' => 'Сканирование и распознавание',
      'apply' => 'Применение корректировок',
      'undo' => 'Откат корректировок',
      'write' => 'Управление приборами учёта',
      'readings' => 'Ввод показаний',
      'gis_exchange' => 'Обмен с ГИС ЖКХ',
      'settings' => 'Настройки модуля',
      'assign' => 'Назначение',
      'manage_permissions' => 'Управление правами',
      'all_objects' => 'Все объекты',
      'all_incidents' => 'Все инциденты',
      'manage' => 'Управление',
      'contacts' => 'Контактные данные',
      'documents' => 'Документы',
      'messages' => 'Сообщения',
      'identity' => 'Сведения об удостоверении личности',
      'audit' => 'Журнал действий',
      'external_raw' => 'Передача исходного текста в Google',
      'save' => 'Сохранение запросов',
      'share' => 'Общие запросы',
      'dashboard' => 'Панель показателей',
      'schedule' => 'Запуск по расписанию',
      'alerts' => 'Условия уведомлений',
      _ => action.replaceAll('_', ' '),
    };
  }
}

// ─── Data models ───

class _RegistryItem {
  final String key, description, category;
  _RegistryItem({required this.key, required this.description, required this.category});
}

class _PermissionSection {
  final String category, title;
  final IconData icon;
  final List<_PermissionItem> items;
  _PermissionSection({
    required this.category,
    required this.title,
    required this.icon,
    required this.items,
  });
}

class _PermissionItem {
  final String key, title, description;
  _PermissionItem({required this.key, required this.title, required this.description});
}

/// Живой журнал изменений прав доступа (`/permissions/audit`),
/// автоматически обновляется по WebSocket-событиям `user_permission`.
class _PermissionAuditSheet extends ConsumerStatefulWidget {
  final int userId;
  final String userName;
  final String Function(String key) localizeAction;
  final ValueChanged<Object> onDenied;

  const _PermissionAuditSheet({
    required this.userId,
    required this.userName,
    required this.localizeAction,
    required this.onDenied,
  });

  @override
  ConsumerState<_PermissionAuditSheet> createState() => _PermissionAuditSheetState();
}

class _PermissionAuditSheetState extends ConsumerState<_PermissionAuditSheet>
    with RealtimeScreenMixin<_PermissionAuditSheet> {
  late final Object _session = ref.read(employeeSessionProvider);

  bool get _allowed =>
      mounted &&
      identical(_session, ref.read(employeeSessionProvider)) &&
      ref.read(permissionStateProvider).allowsAction(PermissionKey.userManagePermissions) &&
      !ref.read(isOfflineProvider);

  bool _onlyThisUser = true;
  int _request = 0;
  List<Map<String, dynamic>> _rows = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    subscribeRealtime(
      {'user_permission'},
      readsFromServer: true,
      onEvents: (_) => _load(silent: true),
    );
  }

  Future<void> _load({bool silent = false}) async {
    if (!_allowed) return;
    final request = ++_request;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final resp = await ref
          .read(dioProvider)
          .get(
            '/permissions/audit',
            options: _permissionsOptions(),
            queryParameters: {if (_onlyThisUser) 'target_user_id': widget.userId, 'limit': 100},
          );
      if (!_allowed || request != _request) return;
      setState(() {
        _rows = (_fresh(resp) as List)
            .cast<Map<String, dynamic>>()
            .where((entry) => !_onlyThisUser || entry['target_user_id'] == widget.userId)
            .toList();
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!_allowed || request != _request) return;
      if (_denied(e)) widget.onDenied(e);
      if (!silent || _rows.isEmpty || _denied(e)) {
        setState(() {
          _rows = const [];
          _error = _serverError(e);
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!identical(_session, ref.watch(employeeSessionProvider)) ||
        !ref.watch(permissionStateProvider).allowsAction(PermissionKey.userManagePermissions) ||
        ref.watch(isOfflineProvider)) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.78,
      child: Column(
        children: [
          const IosSheetHeader(
            title: 'Журнал изменений прав',
            icon: Icons.history_rounded,
            iconColor: AppTheme.systemIndigo,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: IosSegmentedControl<bool>(
              segments: {true: widget.userName, false: 'Все пользователи'},
              selected: _onlyThisUser,
              onChanged: (v) {
                setState(() => _onlyThisUser = v);
                _load();
              },
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text('Ошибка: $_error'),
                    ),
                  )
                : _rows.isEmpty
                ? const Center(
                    child: Text('Изменений прав не найдено', style: TextStyle(color: Colors.grey)),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: _rows.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final e = _rows[i];
                      final key = e['permission_key']?.toString() ?? '';
                      final oldVal = e['old_value'] as bool?;
                      final newVal = e['new_value'] == true;
                      final admin = e['admin_username']?.toString() ?? '#${e['admin_user_id']}';
                      final target = e['target_username']?.toString() ?? '#${e['target_user_id']}';
                      final createdRaw = e['created_at']?.toString() ?? '';
                      final createdShort = createdRaw.length >= 16
                          ? createdRaw.substring(0, 16).replaceFirst('T', ' ')
                          : createdRaw;
                      final transition =
                          '${oldVal == null ? "—" : (oldVal ? "Вкл" : "Выкл")} → ${newVal ? "Вкл" : "Выкл"}';
                      final stateColor = newVal ? AppTheme.green(context) : AppTheme.red(context);
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          newVal ? Icons.check_circle_outline : Icons.block,
                          color: stateColor,
                          size: 20,
                        ),
                        title: Text(
                          '${widget.localizeAction(key)} ($key)',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '$admin → $target · $createdShort',
                          style: const TextStyle(fontSize: 11),
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            color: stateColor.withAlpha(25),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            transition,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: stateColor,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
