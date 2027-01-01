import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/permission_key.dart';
import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../house_action_access.dart';

/// The map supplies the actual write. A standalone picker without a writer
/// can only return a value to its caller.
mixin NetworkSheetSave<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  late final _openedIn = ref.read(houseSessionProvider);
  // A new local draft may be created with write-only access. A card
  // opened from the network must disappear if its read grant is revoked.
  late final _openedWithRead = ref
      .read(permissionStateProvider)
      .hasPermission(PermissionKey.heatingNetworkRead);
  bool _saving = false;
  String? _saveError;

  static const _denied =
      'Нет права изменять теплосеть. Ввод останется в форме до её закрытия.';

  // Вложенный диалог находится в другом маршруте и сам следит за правами.
  bool watchNetworkEdit(WidgetRef dialog) =>
      _openedIn == dialog.watch(houseSessionProvider) &&
      _openedIn.session == TenantService.sessionGeneration &&
      dialog.watch(currentOrganizationFunctionProvider).hasRso &&
      _mayEdit(dialog.watch(permissionStateProvider));

  bool get canWriteNetworkNow =>
      _openedIn == ref.read(houseSessionProvider) &&
      _openedIn.session == TenantService.sessionGeneration &&
      ref.read(currentOrganizationFunctionProvider).hasRso &&
      _mayEdit(ref.read(permissionStateProvider));

  bool _mayEdit(PermissionSnapshot rights) =>
      (!_openedWithRead ||
          rights.hasPermission(PermissionKey.heatingNetworkRead)) &&
      rights.allowsAction(PermissionKey.heatingNetworkWrite);

  Widget networkSheet({
    required bool hasWriter,
    required bool canWrite,
    required Widget Function(bool editable, Widget notice) content,
  }) {
    if (!hasWriter) return content(canWrite, const SizedBox.shrink());
    final session = ref.watch(houseSessionProvider);
    final rights = ref.watch(permissionStateProvider);
    final hasNetwork = ref.watch(currentOrganizationFunctionProvider).hasRso;
    final editable = canWrite && _mayEdit(rights);
    if (_openedIn != session ||
        !hasNetwork ||
        (!editable &&
            !rights.hasPermission(PermissionKey.heatingNetworkRead))) {
      return Material(
        child: SafeArea(
          child: ListTile(
            title: const Text('Карточка теплосети недоступна'),
            trailing: TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Закрыть'),
            ),
          ),
        ),
      );
    }
    final message = canWrite && !editable ? _denied : _saveError;
    return PopScope(
      canPop: !_saving,
      child: AbsorbPointer(
        absorbing: _saving,
        child: content(
          editable,
          _saving
              ? const LinearProgressIndicator(
                  semanticsLabel: 'Сохраняем изменения',
                )
              : message == null
              ? const SizedBox.shrink()
              : Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: Text(
                      message,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  /// Keep controllers and the route alive until the local transaction succeeds.
  Future<void> saveNetworkSheet<M, R>({
    required M draft,
    required Future<M> Function(M)? save,
    required R Function(M) result,
  }) async {
    if (!mounted || _saving || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    if (save == null) {
      Navigator.pop(context, result(draft));
      return;
    }
    if (!canWriteNetworkNow) {
      setState(() => _saveError = null);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _saveError = null;
    });
    final M saved;
    try {
      saved = await save(draft);
    } catch (error) {
      if (!mounted) return;
      final text = switch (error) {
        StateError(
          message: 'Участок изменён или удалён. Откройте его заново.' ||
              'Узел изменён или удалён. Откройте его заново.' ||
              'Трасса изменилась на другом устройстве. Откройте участок заново.' ||
              'Не удалось выполнить врезку тройника в исходный участок',
        ) =>
          error.message,
        _ => 'Не удалось сохранить изменения. Проверьте данные и повторите.',
      };
      setState(() {
        _saving = false;
        _saveError = canWriteNetworkNow ? text : null;
      });
      return;
    }
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    final value = canWriteNetworkNow ? result(saved) : null;
    if (route.isCurrent) {
      Navigator.pop(context, value);
    } else {
      // A notification or another modal might now cover this sheet.
      Navigator.of(context).removeRoute(route, value);
    }
  }
}
