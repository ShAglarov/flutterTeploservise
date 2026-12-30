import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/legal_case_service.dart';
import 'package:teploservice_flutter/services/receipt_reconcile_service.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/utils/offline_write.dart';

import 'offline/fake_adapter.dart';

void main() {
  const version = '2026-03-05T05:33:12.123456+03:00';
  const account = '/api/v1/legal-cases/account/42';
  const item = '/api/v1/receipt-reconcile/items/42';

  test(
    'Тип ответа и заголовки отложенной записи независимы от проверки версии',
    () async {
      await asOfflineReplay(() async {
        final options = conditionalWriteOptions(
          version,
          responseType: ResponseType.bytes,
        );
        expect(options.responseType, ResponseType.bytes);
        expect(options.headers, {'If-Unmodified-Since': version});
        expect(
          offlineWriteOptions(
            idempotencyKey: 'key',
            ifUnmodifiedSince: version,
          )?.headers,
          {
            'If-Unmodified-Since': version,
            'Idempotency-Key': 'key',
            'X-Offline-Write': '1',
          },
        );
      });
    },
  );

  for (final stamp in [null, '', '   ', version]) {
    test(
      'Условная запись с версией «$stamp» сохраняет 409 и таймауты',
      () async {
        final adapter = FakeAdapter();
        final dio = fakeDio(adapter);
        addTearDown(() => dio.close(force: true));
        final legal = LegalCaseService(dio);
        final receipts = ReceiptReconcileService(dio);
        final writes = <String, Future<Object> Function()>{
          'PUT $account': () => legal.updateAccountLegalCase(42, {
            'note': 'x',
          }, ifUnmodifiedSince: stamp),
          'POST $account/new-cycle': () =>
              legal.startNewCycle(42, ifUnmodifiedSince: stamp),
          'POST $account/decision-file': () => legal.uploadDecisionFile(
            42,
            bytes: Uint8List.fromList([1, 2]),
            filename: 'decision.pdf',
            ifUnmodifiedSince: stamp,
          ),
          'DELETE $account/decision-file': () =>
              legal.deleteDecisionFile(42, ifUnmodifiedSince: stamp),
          'POST $item/apply': () =>
              receipts.applyItem(42, ifUnmodifiedSince: stamp),
          'POST $item/undo': () =>
              receipts.undoItem(42, ifUnmodifiedSince: stamp),
        };

        for (final entry in writes.entries) {
          adapter.routes[entry.key] = (_) =>
              const FakeReply(409, {'detail': 'conflict'});
          await expectLater(
            entry.value(),
            throwsA(
              isA<DioException>()
                  .having((e) => e.response?.statusCode, 'status', 409)
                  .having(
                    (e) => e.response?.data['detail'],
                    'detail',
                    'conflict',
                  ),
            ),
            reason: entry.key,
          );
          final request = adapter.requests.last;
          if (stamp == version) {
            expect(request.headers['If-Unmodified-Since'], version);
          } else {
            expect(request.headers, isNot(contains('If-Unmodified-Since')));
          }
          expect(request.headers, isNot(contains('Idempotency-Key')));
          expect(request.headers, isNot(contains('X-Offline-Write')));
          expect(RetryInterceptor.canRetryRequest(request), isFalse);
          if (entry.key == 'POST $account/decision-file') {
            expect(request.data, isA<FormData>());
            expect(request.sendTimeout, const Duration(seconds: 120));
            expect(request.receiveTimeout, const Duration(seconds: 90));
          }
          if (entry.key.startsWith('POST $item/')) {
            expect(request.receiveTimeout, const Duration(seconds: 90));
          }
        }
        expect(adapter.calls, writes.keys.toList());
      },
    );
  }
}
