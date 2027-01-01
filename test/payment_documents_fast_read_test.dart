import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/cashier_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';

import 'offline/fake_adapter.dart';

const _path = '/payment-documents/';
const _stats = '/payment-documents/statistics';
const _collection = OfflineCollections.paymentDocument;

class _Store extends OfflineCacheStore {
  _Store(super.db);
  void Function()? afterHttpWrite;

  @override
  Future<void> putHttp(
    String key,
    String path,
    String body,
    int statusCode,
  ) async {
    await super.putHttp(key, path, body, statusCode);
    afterHttpWrite?.call();
  }
}

class _Fixture {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  late final store = _Store(db);
  final adapter = FakeAdapter();
  late final dio = fakeDio(adapter);
  bool allowed = true, offline = false, uncertain = false, active = true;
  int session = 1, revision = 1;
  bool empty = false;
  final locked = Completer<void>();
  final release = Completer<void>();
  Future<void>? transaction;

  _Fixture({bool autoClose = true}) {
    adapter.on(
      'GET',
      '/api/v1$_path',
      (_) => FakeReply(200, {
        'items': [
          if (!empty)
            {
              'id': 42,
              'account_id': 7,
              'account_number': 'TEST-7',
              'period_date': '2026-01-01',
              'total_paid': revision,
              'updated_at': '2026-01-0${revision}T00:00:00Z',
            },
        ],
        'total': empty ? 0 : 1,
      }),
    );
    adapter.on(
      'GET',
      '/api/v1$_stats',
      (_) => FakeReply(200, {'total_paid': revision}),
    );
    for (final suffix in ['periods', 'locations']) {
      adapter.on(
        'GET',
        '/api/v1$_path$suffix',
        (_) => const FakeReply(200, []),
      );
    }
    dio.interceptors.add(
      OfflineCacheInterceptor(
        () => store,
        () => offline,
        isUncertain: () => uncertain,
        sessionKey: () => session,
        canRead: (_) => allowed,
        isActive: () => active,
      ),
    );
    if (autoClose) addTearDown(close);
  }

  Future<void> close() async {
    await unlock();
    dio.close(force: true);
    await db.close();
  }

  Future<void> lock() {
    transaction = db.transaction(() async {
      await db.customSelect('SELECT 1').get();
      locked.complete();
      await release.future;
    });
    return locked.future;
  }

  Future<void> unlock() async {
    if (!release.isCompleted) release.complete();
    await transaction;
    // Barrier after the writes already waiting for Drift.
    await db.transaction(() async {});
  }

  Future<Response<dynamic>> read([String path = _path, int skip = 0]) => dio
      .get(
        path,
        queryParameters: {'account_id': 7, if (path == _path) 'skip': skip},
        options: Options(extra: const {paymentWindowReadKey: true}),
      )
      .timeout(const Duration(seconds: 3));

  Future<Map<String, dynamic>?> cached(Response<dynamic> response) async {
    final entry = await store.getHttp(
      OfflineCacheInterceptor.cacheKey(response.requestOptions),
    );
    return entry == null
        ? null
        : jsonDecode(entry.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>?> get document =>
      store.getRecord(_collection, '42');
}

void main() {
  const card = '/payment-documents/42/details';
  void serveCard(_Fixture f) {
    f.adapter.on('GET', '/api/v1$card', (_) => FakeReply(200, {
      'id': 42,
      'account_id': 7,
      'period_date': '2027-01-01',
      'updated_at': '2027-01-01T08:20:00Z',
      'services': [],
      'totals': {'paid': 26.13, 'debt_end': 336.68},
    }));
  }

  for (final uncertain in [false, true]) {
    test('Касса показывает новый долг до конца импорта, проверка сети $uncertain', () async {
      final f = _Fixture()..uncertain = uncertain;
      serveCard(f);
      final service = CashierService(f.dio);
      await f.lock();
      final result = await service.getDetails(42).timeout(const Duration(seconds: 2));
      expect(result.servedFromCache, isFalse);
      expect(result.details.totals.debtEnd, 336.68);
      expect(result.details.totals.paid, 26.13);
      expect(f.release.isCompleted, isFalse);
      await f.unlock();
      f.offline = true;
      final cached = await service.getDetails(42);
      expect(cached.servedFromCache, isTrue);
      expect(cached.details.totals.debtEnd, 336.68);
      expect(f.adapter.calls, hasLength(1));
    });
  }

  for (final change in ['права', 'сессия', 'сервер', 'WS', 'новая карточка']) {
    test('Карточка ПД не сохраняет устаревшие данные — $change', () async {
      final f = _Fixture();
      serveCard(f);
      await f.lock();
      final res = await f.read(card);
      Future<void>? invalidation;
      switch (change) {
        case 'права':
          f.allowed = false;
        case 'сессия':
          f.session++;
        case 'сервер':
          f.active = false;
        case 'WS':
          invalidation = f.store.invalidateHttpByPathPrefix('/payment-documents');
        case 'новая карточка':
          f.adapter.on('GET', '/api/v1$card', (_) => const FakeReply(200, {'id': 42, 'account_id': 7, 'totals': {'paid': 43}}));
          final latest = await f.read(card);
          latest.data['totals']['paid'] = 9999;
      }
      await f.unlock();
      await invalidation;
      final copy = await f.cached(res);
      if (change == 'новая карточка') {
        expect(copy?['totals']['paid'], 43);
      } else {
        expect(copy, isNull);
      }
    });
  }

  testWidgets(
    'ПД и сводка видны во время транзакции импорта, в том числе после WS',
    (t) async {
      final f = _Fixture(autoClose: false)..empty = true;
      final bus = RealtimeEventBus();
      addTearDown(bus.dispose);
      t.view.physicalSize = const Size(1280, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await f.lock();
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(f.db),
            offlineCacheStoreProvider.overrideWithValue(f.store),
            dioProvider.overrideWithValue(f.dio),
            realtimeEventBusProvider.overrideWithValue(bus),
            permissionStateProvider.overrideWithBuild(
              (_, _) => const PermissionSnapshot(
                permissions: {PermissionKey.accountRead: true},
                isLoaded: true,
              ),
            ),
            serverReachabilityProvider.overrideWithBuild(
              (_, _) => ServerReachability.reachable,
            ),
            outboxSummaryProvider.overrideWith(
              (_) => Stream.value(const OutboxSummary()),
            ),
            outboxActiveItemsProvider.overrideWith(
              (_) => Stream.value(const []),
            ),
            outboxSyncActivityProvider.overrideWith(
              (_) => const Stream.empty(),
            ),
          ],
          child: const MaterialApp(home: PaymentDocumentsScreen(accountId: 7)),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 350));
      await t.pump();
      expect(find.text('Документы не найдены'), findsOneWidget);
      expect(find.text('Начислено'), findsOneWidget);
      final statistics = Completer<void>();
      f.dio.interceptors.add(InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (options.path == _stats) await statistics.future;
          handler.next(options);
        },
      ));
      f.empty = false;
      bus.publish(
        RealtimeDomainEvent(
          entityType: 'payment_document',
          entityId: '42',
          action: RealtimeAction.create,
          rawAction: 'create',
          receivedAt: DateTime.now(),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 350));
      await t.pump();
      await t.pump();
      expect(find.text('Документы не найдены'), findsNothing);
      expect(find.textContaining('TEST-7'), findsWidgets);
      expect(find.text('Обновляем итоги…'), findsOneWidget);
      statistics.complete();
      // Dio passes the resumed request through the remaining interceptors.
      for (var frame = 0; frame < 10 && find.text('Обновляем итоги…').evaluate().isNotEmpty; frame++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(find.text('Обновляем итоги…'), findsNothing);
      expect(find.text('Начислено'), findsOneWidget);
      expect(f.adapter.calls.where((v) => v.endsWith(_stats)), hasLength(2));
      expect(f.release.isCompleted, isFalse);
      await f.unlock();
      await t.pumpAndSettle();
      expect((await f.document)?['account_id'], 7);
      await t.pumpWidget(const SizedBox.shrink());
      await f.close();
    },
  );

  test(
    'Занятый Drift не задерживает сеть, снимок неизменяем, без сети читается из копии',
    () async {
      final f = _Fixture()..uncertain = true;
      await f.lock();
      final list = await f.read();
      final statistics = await f.read(_stats);
      list.data['items'][0]['total_paid'] = 9999;
      statistics.data['total_paid'] = 9999;
      expect(f.release.isCompleted, isFalse);
      await f.unlock();
      expect((await f.cached(list))?['items'][0]['total_paid'], 1);
      expect((await f.cached(statistics))?['total_paid'], 1);
      expect((await f.document)?['total_paid'], 1);
      f.offline = true;
      final copy = await f.read();
      expect(copy.extra[offlineCacheExtraKey], true);
      expect(copy.data['items'][0]['total_paid'], 1);
      expect(f.adapter.calls, hasLength(2));
    },
  );

  for (final change in ['права', 'сессия', 'сервер', 'WS']) {
    test(
      'Отложенная запись отменяется при изменении контекста — $change',
      () async {
        final f = _Fixture();
        await f.lock();
        final list = await f.read();
        final stats = await f.read(_stats);
        Future<void>? invalidation;
        switch (change) {
          case 'права':
            f.allowed = false;
          case 'сессия':
            f.session++;
          case 'сервер':
            f.active = false;
          case 'WS':
            invalidation = f.store.invalidateHttpByPathPrefix(
              '/payment-documents',
            );
        }
        await f.unlock();
        await invalidation;
        expect(await f.cached(list), isNull);
        expect(await f.cached(stats), isNull);
        expect(await f.document, isNull);
      },
    );
  }

  test('Отзыв прав внутри транзакции откатывает и JSON, и записи ПД', () async {
    final f = _Fixture();
    f.store.afterHttpWrite = () => f.allowed = false;
    final page = await f.read();
    await f.unlock();
    expect(f.allowed, isFalse);
    expect(await f.cached(page), isNull);
    expect(await f.document, isNull);
  });

  test(
    'При потере связи во время восстановления доступен прошлый снимок',
    () async {
      final f = _Fixture();
      await f.read();
      await f.unlock();
      f.uncertain = true;
      f.adapter.on('GET', '/api/v1$_path', (_) => const FakeReply.offline());
      final copy = await f.read();
      expect(copy.extra[offlineCacheExtraKey], isTrue);
      expect(copy.data['items'][0]['total_paid'], 1);
      expect(f.adapter.calls, hasLength(2));
    },
  );

  test(
    'Отзыв прав при сетевом запросе блокирует и показ, и сохранение',
    () async {
      final f = _Fixture();
      f.dio.interceptors.insert(
        0,
        InterceptorsWrapper(
          onResponse: (response, handler) {
            f.allowed = false;
            handler.next(response);
          },
        ),
      );
      await expectLater(
        f.read(),
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'cancel',
            DioExceptionType.cancel,
          ),
        ),
      );
      expect(await f.document, isNull);
    },
  );

  test(
    'Поздний ответ с тем же ключом и другая страница не возвращают старую версию',
    () async {
      final f = _Fixture();
      final held = Completer<void>(), ready = Completer<void>();
      f.dio.interceptors.insert(
        0,
        InterceptorsWrapper(
          onResponse: (response, handler) async {
            if (!ready.isCompleted) {
              ready.complete();
              await held.future;
            }
            handler.next(response);
          },
        ),
      );
      final first = f.read();
      await ready.future;
      f.revision = 2;
      final second = await f.read();
      await f.unlock();
      held.complete();
      await first;
      f.revision = 1;
      await f.read(_path, 100);
      await f.unlock();
      expect((await f.cached(second))?['items'][0]['total_paid'], 2);
      expect((await f.document)?['total_paid'], 2);
    },
  );

  test('Поздний GET не перезаписывает локальный черновик', () async {
    final f = _Fixture();
    await f.store.putRecords(_collection, [
      const OfflineRecord('42', {
        'id': 42,
        'account_id': 7,
        '_local_pending': true,
      }, parentId: 7),
    ]);
    final list = await f.read();
    await f.unlock();
    expect((await f.document)?['_local_pending'], isTrue);
    expect(await f.cached(list), isNull);
  });

  test('Другие GET и обычный запрос ПД по-прежнему ждут кэша', () async {
    final f = _Fixture();
    await f.lock();
    var finished = 0;
    final ordinary = f.dio.get(_path).then((_) => finished++);
    final periods = f.read('${_path}periods').then((_) => finished++);
    await f.dio.get(
      _stats,
      options: Options(
        extra: const {paymentWindowReadKey: true, offlineBypassExtraKey: true},
      ),
    );
    expect(f.adapter.calls, hasLength(3));
    expect(finished, 0);
    await f.unlock();
    await Future.wait([ordinary, periods]);
    expect(finished, 2);
  });
}
