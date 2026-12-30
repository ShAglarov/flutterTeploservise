import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../providers/offline_edit_permission.dart';
import '../services/permission_service.dart';
import '../services/server_reachability_service.dart';
import '../services/tenant_service.dart';
import '../services/user_cache_service.dart';
import '../services/user_service.dart';

enum BillingCreation {
  allowed,
  denied,
  offline,
  expired;

  bool get allowedNow => this == allowed;

  static const offlineReason =
      'Для создания без сети нужно право автономной записи';

  Widget? get notice => this == offline
      ? const SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.all(12),
            child: Text(offlineReason, textAlign: TextAlign.center),
          ),
        )
      : null;
}

final billingCreationAccessProvider = Provider.autoDispose<BillingCreation>((
  ref,
) {
  if (!ref
      .watch(permissionStateProvider)
      .allowsAction(PermissionKey.accountCreate)) {
    return BillingCreation.denied;
  }
  // При автономном входе профиль может быть ещё только в локальном кэше.
  // Без подходящего кэша или при пока ещё reachable запуск currentUserProvider
  // привёл бы к GET /users/me и повторам ради отображения одной кнопки.
  if (ref.watch(isOfflineProvider) && !ref.exists(currentUserProvider)) {
    if (!UserCacheService.canUseOfflineRead(cachedOfflineUserForOwner(ref)) ||
        ref.watch(serverReachabilityProvider) == ServerReachability.reachable) {
      return BillingCreation.offline;
    }
  }
  return ref.watch(writeAccessProvider)
      ? BillingCreation.allowed
      : BillingCreation.offline;
});

/// Диалог живёт на отдельном маршруте и сам следит за отзывом полномочий.
/// Правка существующей записи сохраняет свои правила и проверку версии.
mixin BillingCreationGuard<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  final _session = TenantService.sessionGeneration;
  late final int? _organization;

  @override
  void initState() {
    super.initState();
    _organization = ref.read(currentOrganizationProvider);
  }

  bool get billingSessionCurrent =>
      mounted &&
      _session == TenantService.sessionGeneration &&
      _organization == ref.read(currentOrganizationProvider);

  BillingCreation watchCreation(WidgetRef ui) {
    if (ui.watch(tenantSessionProvider) != _session ||
        ui.watch(currentOrganizationProvider) != _organization) {
      return BillingCreation.expired;
    }
    return ui.watch(billingCreationAccessProvider);
  }

  bool get mayCreateBilling =>
      billingSessionCurrent &&
      ref.read(billingCreationAccessProvider).allowedNow;

  Widget guardCreationForm(bool creating, Widget form) {
    if (!creating) return form;
    return Consumer(
      builder: (ctx, ui, _) {
        final access = watchCreation(ui);
        if (access.allowedNow) return form;
        return AlertDialog(
          title: const Text('Создание недоступно'),
          content: Text(switch (access) {
            BillingCreation.offline => BillingCreation.offlineReason,
            BillingCreation.expired =>
              'Сеанс изменился. Откройте раздел заново.',
            _ => 'Нет права на создание записи',
          }),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Закрыть'),
            ),
          ],
        );
      },
    );
  }
}
