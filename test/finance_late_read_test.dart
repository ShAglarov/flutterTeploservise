import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/finance_vault.dart';
import 'package:teploservice_flutter/finance/finance_vault_memory.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

class _Vault extends VaultStore implements FinanceVault {
  _Vault() : super('late-read');
}

const _summary = '/cash-desks/summary';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FinanceApi api;
  late FinanceSync sync;
  late _Vault vault;
  late Completer<void> started;
  late Completer<int?> fail;
  late int checks;

  setUp(() {
    started = Completer<void>();
    fail = Completer<int?>();
    vault = _Vault();
    checks = 0;
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) async {
          final poll = r.path == '/finance/changes';
          if (!poll && !started.isCompleted) {
            started.complete();
            final code = await fail.future;
            h.reject(
              DioException(
                requestOptions: r,
                type: code == null
                    ? DioExceptionType.connectionError
                    : DioExceptionType.badResponse,
                response: code == null
                    ? null
                    : Response(requestOptions: r, statusCode: code),
              ),
            );
            return;
          }
          h.resolve(
            Response(
              requestOptions: r,
              statusCode: 200,
              data: poll
                  ? {'revision': 'one', 'changed': false}
                  : {'bank_income_cents': 320001},
            ),
          );
        },
      ),
    );
    api = FinanceApi(dio)
      ..enableOffline(
        vault,
        org: 1,
        offline: false,
        checkRights: () async {
          checks++;
        },
      );
    sync = financeSyncFor(api)!;
    addTearDown(() async {
      api.close();
      dio.close();
      await vault.clear();
    });
  });

  for (final reconnect in [true, false]) {
    test(
      'Запоздалый обрыв не переводит свежую сводку в офлайн, переподключение $reconnect',
      () async {
        final old = api.get(_summary);
        await started.future;
        if (reconnect) {
          final next = sync.changes.first;
          sync.reconnect();
          await next;
        }
        expect((await api.get(_summary))['bank_income_cents'], 320001);
        expect(sync.offline, isFalse);
        fail.complete(null);
        await expectLater(old, throwsA(isA<FinanceReadInvalidated>()));
        expect(sync.offline, isFalse);
        expect(sync.snapshotTime, isNull);
        expect(sync.pending, 0);
      },
    );
  }

  final sessionChanged = throwsA(
    predicate<Object>(
      (e) => financeError(e).contains('Сеанс или права изменились'),
    ),
  );
  for (final code in [401, 403]) {
    test('Поздний $code на запрос контекста блокирует текущий сеанс', () async {
      final old = api.get('/context');
      await started.future;
      await api.get('/context');
      expect(await vault.keys('get/'), hasLength(1));
      fail.complete(code);
      await expectLater(old, sessionChanged);
      expect(sync.denied, isTrue);
      expect(checks, 1);
      expect(await vault.keys('get/'), isEmpty);
    });
  }

  test('Отказ в доступе к сводке требует перепроверки прав', () async {
    final old = api.get(_summary);
    await started.future;
    await api.get(_summary);
    fail.complete(403);
    await expectLater(
      old,
      throwsA(
        isA<DioException>().having((e) => e.response?.statusCode, 'код', 403),
      ),
    );
    expect(checks, 1);
    expect(sync.offline, isFalse);
    expect(sync.snapshotTime, isNull);
  });

  test(
    'Ответ прошлого сеанса не сбрасывает права после нового входа',
    () async {
      SharedPreferences.setMockInitialValues({});
      final old = api.get(_summary);
      await started.future;
      await TenantService.setOrganization(2);
      addTearDown(() => TenantService.setOrganization(null));
      fail.complete(401);
      await expectLater(old, sessionChanged);
      expect(checks, 0);
      expect(sync.denied, isFalse);
      expect(sync.offline, isFalse);
    },
  );
}
