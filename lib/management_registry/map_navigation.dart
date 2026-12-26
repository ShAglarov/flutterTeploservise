import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/location_models.dart';
import '../models/permission_key.dart';
import '../services/location_service.dart';
import '../services/permission_service.dart';
import '../services/tenant_service.dart';

/// The host map owns the camera and its navigation stack.
class RegistryMapTarget {
  bool Function(SavedLocationResponse)? show;
}

final registryMapTargetProvider = Provider((ref) => RegistryMapTarget());

Future<void> openRegistryLocation(
  BuildContext context,
  WidgetRef ref,
  int locationId,
) async {
  final generation = TenantService.sessionGeneration;
  final messenger = ScaffoldMessenger.of(context);
  bool allowed() =>
      context.mounted &&
      generation == TenantService.sessionGeneration &&
      ref
          .read(permissionStateProvider)
          .hasPermission(PermissionKey.savedLocationRead);
  if (!allowed()) return;
  try {
    final location = await ref
        .read(locationServiceProvider)
        .getSavedLocation(locationId, requireServer: true);
    if (!allowed()) return;
    if (ref.read(registryMapTargetProvider).show?.call(location) != true) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Карта недоступна. Завершите редактирование карты и повторите.',
          ),
        ),
      );
    }
  } catch (_) {
    if (allowed()) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Карточка недоступна. Проверьте подключение и привязку дома.',
          ),
        ),
      );
    }
  }
}
