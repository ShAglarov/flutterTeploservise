import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../models/location_models.dart';
import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../providers/offline_edit_permission.dart';
import '../services/location_service.dart';
import '../services/permission_service.dart';
import '../services/tenant_service.dart';
import '../utils/error_message_mapper.dart';
import '../utils/offline_write.dart';
import 'ios_ui.dart';

final houseSessionProvider = Provider.autoDispose((ref) => (
  session: ref.watch(tenantSessionProvider),
  org: ref.watch(currentOrganizationProvider),
  owner: ref.watch(offlineIdentityProvider),
));

/// Только правка существующего дома может быть отложена без ответа сервера.
typedef HouseActions = ({bool create, bool edit, bool manage, bool delete});

const noHouseActions = (create: false, edit: false, manage: false, delete: false);

final canManageHouseProvider = Provider<bool>((ref) =>
    !ref.watch(isOfflineProvider) &&
    ref.watch(permissionStateProvider).allowsAction(PermissionKey.savedLocationUpdate));

final houseActionsProvider = Provider<HouseActions>((ref) {
  final rights = ref.watch(permissionStateProvider);
  final online = !ref.watch(isOfflineProvider);
  final update = rights.allowsAction(PermissionKey.savedLocationUpdate);
  return (
    create: online && rights.allowsAction(PermissionKey.savedLocationCreate),
    edit: update && ref.watch(writeAccessProvider),
    manage: ref.watch(canManageHouseProvider),
    delete: online && rights.allowsAction(PermissionKey.savedLocationDelete),
  );
});

// Очередь офлайн-команд поддерживает удаление отдельного документа.
final canDeleteHouseDocumentProvider = Provider<bool>((ref) =>
    ref.watch(permissionStateProvider).allowsAction(PermissionKey.savedLocationDelete) &&
    ref.watch(writeAccessProvider));

String houseActionError(Object error) {
  if (error is DioException && error.response?.statusCode == 403) {
    return 'Недостаточно прав для этого действия с домом.';
  }
  if (error is Exception && error.toString().startsWith('Exception: ')) {
    return ErrorMessageMapper.map(error.toString().substring('Exception: '.length));
  }
  return ErrorMessageMapper.map(error);
}

// Текущий API возвращает текст detail, массовое удаление — reason.
// Ни произвольный конфликт, ни устаревшие счётчики карточки не разрешают force.
final _linkedRecords = RegExp(
  r'^(?:лицевых счетов|тарифов|инцидентов|документов|участков теплосети): [1-9][0-9]*$',
);

bool hasLinkedHouseRecords(Object? reason) =>
    reason is String && reason.split(', ').every(_linkedRecords.hasMatch);

String? _linkedHouseReason(DioException error, String name) {
  final data = error.response?.data;
  if (error.response?.statusCode != 409 || data is! Map) return null;
  if (data['code'] == 'conflict') return null;
  final detail = data['detail'];
  final prefix = 'Дом «$name» нельзя удалить: с ним связаны ';
  if (detail is! String || !detail.startsWith(prefix)) return null;
  final reason = detail.substring(prefix.length).split('. ').first;
  return hasLinkedHouseRecords(reason) ? reason : null;
}

/// После обычного подтверждения в карточке или списке. Повторный запрос
/// допустим лишь при том же входе и актуальном разрешении удаления.
Future<bool> deleteConfirmedHouse(
  BuildContext context,
  LocationService service,
  SavedLocationResponse house, {
  required bool Function() canDelete,
}) async {
  if (!canDelete()) return false;
  final version = deletionVersion(house.updatedAt ?? house.createdAt);
  if (version == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Обновите карточку дома перед удалением.')),
    );
    return false;
  }
  try {
    await service.deleteSavedLocation(house.id, ifUnmodifiedSince: version);
  } on DioException catch (error) {
    if (error.response?.statusCode != 409) rethrow;
    if (!context.mounted || !canDelete()) return false;
    final reason = _linkedHouseReason(error, house.name);
    if (reason == null) rethrow;
    final force = await showIosConfirmDialog(
      context,
      title: 'Удалить «${house.name}» вместе с данными?',
      message: 'С домом связаны: $reason.\n\n'
          'Все связанные данные, включая лицевые счета, начисления и оплаты, '
          'будут удалены безвозвратно.',
      confirmLabel: 'Удалить всё',
      isDestructive: true,
      icon: Icons.warning_amber_rounded,
    );
    if (!force || !context.mounted || !canDelete()) return false;
    await service.deleteSavedLocation(house.id, force: true, ifUnmodifiedSince: version);
  }
  return true;
}
