import 'package:dio/dio.dart';

import '../models/permission_key.dart';
import '../utils/network_errors.dart' show wsCommandSentKey;
import 'queue_authorization.dart';
import 'tenant_service.dart';
import 'write_receipt.dart';

// Keep this list aligned with /locations. A photo and a house have
// different rights, even when their URLs start with the same house ID.
String? houseWritePermission(String method, String path) {
  if (!path.startsWith('/locations')) return null;
  final parts = path.split('/').where((part) => part.isNotEmpty).toList();
  return switch ((method, parts)) {
    ('POST', ['locations']) || ('POST', ['locations', 'batch-create']) => PermissionKey.savedLocationCreate,
    ('DELETE', ['locations', final id]) when int.tryParse(id) != null => PermissionKey.savedLocationDelete,
    ('POST', ['locations', 'bulk-delete' || 'dedupe' || 'delete-unlinked' || 'merge']) =>
      PermissionKey.savedLocationDelete,
    ('PUT', ['locations', final id]) when int.tryParse(id) != null => PermissionKey.savedLocationUpdate,
    ('POST', ['locations', 'bulk-update']) ||
    ('POST', ['locations', 'off-balance', 'detect']) ||
    ('POST', ['locations', _, 'off-balance' || 'transfer-accounts' || 'detect-building-footprint']) ||
    ('PATCH', ['locations', _, 'boiler-house']) => PermissionKey.savedLocationUpdate,
    _ => null,
  };
}

DioException houseWriteDenied(RequestOptions request, String permission) {
  final message = switch (permission) {
    PermissionKey.savedLocationDelete => 'Нет права на удаление домов',
    PermissionKey.savedLocationCreate => 'Нет права на добавление домов',
    _ => 'Нет права на изменение домов',
  };
  return DioException(
    requestOptions: request,
    type: DioExceptionType.badResponse,
    message: message,
    response: Response(requestOptions: request, statusCode: 403, data: {'detail': message}),
  );
}

/// Check again after local reservation and when retrying after token refresh.
/// Only a proven cancellation before sending releases the reserved operation.
Future<Response<dynamic>> sendHouseWrite(
  Dio dio,
  String method,
  String path, {
  required bool Function(String)? permitted,
  Object? data,
  Map<String, dynamic>? queryParameters,
  Options? options,
}) async {
  final permission = houseWritePermission(method, path);
  if (permission == null) throw StateError('Неизвестная операция с домом');
  final generation = TenantService.sessionGeneration;
  bool current() => generation == TenantService.sessionGeneration && (permitted?.call(permission) ?? true);
  if (!current()) throw houseWriteDenied(RequestOptions(path: path, method: method), permission);
  try {
    return await guardDelivery(
      dio,
      null,
      () => dio.request(
        path,
        data: data,
        queryParameters: queryParameters,
        options: (options ?? Options()).copyWith(method: method),
      ),
      permission: permitted == null ? null : current,
    );
  } on DioException catch (error) {
    if (deliveryPaused(error) && error.requestOptions.extra[wsCommandSentKey] != true) {
      await WriteReceiptInterceptor.confirm(error.requestOptions);
      if (!current()) throw houseWriteDenied(error.requestOptions, permission);
    }
    rethrow;
  }
}
