import 'package:dio/dio.dart';

import 'offline_mutation_router.dart';
import 'queue_authorization.dart';
import 'tenant_service.dart';
import 'write_receipt.dart';

/// Между нажатием и передачей запроса возможны резервирование квитанции
/// и обновление токена. Обе отправки должны относиться к исходному сеансу.
Future<void> postBillingCreation(
  Dio dio,
  String path, {
  required Map<String, dynamic> data,
  required bool Function() permitted,
}) async {
  final session = TenantService.sessionGeneration;
  bool current() => session == TenantService.sessionGeneration && permitted();
  if (!current()) throw StateError('Создание записи недоступно');
  try {
    await guardDelivery(
      dio,
      null,
      () => dio.post(
        path,
        data: data,
        options: Options(extra: {billingCreationSessionKey: session}),
      ),
      permission: current,
    );
  } on DioException catch (error) {
    // Только подтверждённая локальная отмена до передачи в адаптер.
    // При обрыве связи результат по-прежнему проверяется по квитанции.
    if (deliveryPaused(error)) {
      await WriteReceiptInterceptor.confirm(error.requestOptions);
    }
    rethrow;
  }
}
