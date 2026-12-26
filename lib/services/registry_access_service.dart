import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import 'base_api_service.dart';
import 'offline_cache_interceptor.dart';
import 'retry_interceptor.dart';
import 'tenant_service.dart';

const registryActionLabels = {
  'gji': 'ГЖИ',
  'admin': 'Администрация',
  'publish': 'Публикация',
  'details': 'Реквизиты УО',
  'curate': 'Разбор споров',
  'revert': 'Отмена выпуска',
  'originals': 'Исходные файлы',
};

String registryStatusLabel(String status) => switch (status) {
  'active' => 'Может редактировать',
  'suspended' => 'Приостановлено',
  _ => 'Только просмотр',
};

final registryAccessServiceProvider = Provider.autoDispose((ref) {
  ref.watch(offlineIdentityProvider);
  return RegistryAccessService(ref.watch(dioProvider));
});

final registryAccessSummaryProvider =
    FutureProvider.autoDispose<Map<String, String>>((ref) async {
      ref.watch(offlineIdentityProvider);
      if (!TenantService.isSuperadmin) return const {};
      return ref.watch(registryAccessServiceProvider).summary();
    });

/// Grant changes and identities must never enter the device cache or outbox.
class RegistryAccessService {
  RegistryAccessService(this._dio);
  final Dio _dio;

  Options get _online => Options(
    extra: const {
      offlineNoStoreExtraKey: true,
      offlineSkipFallbackExtraKey: true,
      retrySkipExtraKey: true,
    },
  );

  Future<Map<String, String>> summary() async {
    final result = await _dio.get<Map<String, dynamic>>(
      '/organizations/registry-access/summary',
      options: _online,
    );
    return result.data!.cast<String, String>();
  }

  Future<Map<String, dynamic>> read(int id) async {
    final result = await _dio.get<Map<String, dynamic>>(
      '/organizations/$id/registry-access',
      options: _online,
    );
    return result.data!;
  }

  Future<Map<String, dynamic>> change(int id, Map<String, dynamic> body) async {
    final result = await _dio.put<Map<String, dynamic>>(
      '/organizations/$id/registry-access',
      options: _online,
      data: body,
    );
    return result.data!;
  }
}

String registryAccessError(Object error) {
  final response = error is DioException ? error.response : null;
  final data = response?.data;
  final code = data is Map ? data['detail'] : null;
  return switch (code) {
    'registry_access_changed' =>
      'Другой суперадмин изменил допуск. Обновите данные и проверьте условия ещё раз.',
    'organization_inactive' => 'Сначала активируйте организацию.',
    'registry_grant_expired' => 'Укажите дату не раньше сегодняшней.',
    'registry_invalid_operator' =>
      'Состав сотрудников изменился. Обновите данные.',
    'registry_details_require_region' =>
      'Изменять реквизиты УО можно только с допуском на всю республику.',
    'registry_invalid_territories' =>
      'Территория сотрудника выходит за пределы допуска организации.',
    _ when response?.statusCode == 403 =>
      'Управлять доступом может только суперадмин.',
    _ when response?.statusCode == 422 =>
      'Проверьте выбранные действия, сотрудников и территории.',
    _ =>
      'Не удалось получить подтверждение от сервера. Проверьте соединение и обновите данные.',
  };
}
