import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';

/// До v24 кэш пересоздаётся. Обе очереди сохраняются по обе стороны этой границы.
void main() {
  test('Переход с v40 добавляет точные версии без потери объектов и очереди', () async {
    final dir = await Directory.systemTemp.createTemp('pulse_revision');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/old.sqlite');
    final old = AppDatabase.forTesting(NativeDatabase(file));
    try {
      await SyncRepository(old).enqueueChange(entityType: 'incident',
          entityId: 22, actionType: 'delete', payload: {});
      for (final table in ['boiler_houses', 'saved_locations']) {
        await old.customStatement('ALTER TABLE $table DROP COLUMN server_revision');
        await old.customStatement('INSERT INTO $table (backend_id) VALUES (9)');
      }
      await old.customStatement('PRAGMA user_version = 40');
    } finally {
      await old.close();
    }
    final db = AppDatabase.forTesting(NativeDatabase(file));
    addTearDown(db.close);
    expect((await db.select(db.pendingChanges).getSingle()).entityId, 22);
    final boiler = await db.select(db.boilerHouses).getSingle();
    final house = await db.select(db.savedLocations).getSingle();
    expect((boiler.backendId, boiler.serverRevision), (9, null));
    expect((house.backendId, house.serverRevision), (9, null));
  });

  test('очередь переживает обновление схемы и получает новые колонки', () async {
    final dir = await Directory.systemTemp.createTemp('teplo_migration');
    final file = File('${dir.path}/db.sqlite');

    // База «предыдущей версии»: очередь без last_error/last_attempt_at.
    final old = AppDatabase.forTesting(NativeDatabase(file));
    await old.customStatement('DROP TABLE offline_outbox');
    await old.customStatement('DROP TABLE pending_changes');
    await old.customStatement('''
      CREATE TABLE pending_changes (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        action_type TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        entity_id INTEGER NULL DEFAULT 0,
        entity_type TEXT NOT NULL,
        payload BLOB NULL,
        priority INTEGER NULL DEFAULT 1,
        retry_count INTEGER NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'pending'
      )
    ''');
    await old.customStatement("INSERT INTO pending_changes (action_type, created_at, entity_type) "
        "VALUES ('create', 1700000000, 'incident')");
    await old.customStatement('INSERT INTO incidents (backend_id) VALUES (1)');
    await old.customStatement('PRAGMA user_version = 19');
    await old.close();

    final db = AppDatabase.forTesting(NativeDatabase(file));
    final changes = await db.select(db.pendingChanges).get();
    expect(changes, hasLength(1), reason: 'неотправленная правка не должна пропасть');
    expect(changes.single.lastError, isNull);

    // Кэш пересоздан с актуальной схемой, а таблица offline_outbox создана и готова.
    expect(await db.select(db.incidents).get(), isEmpty);
    expect(await db.select(db.httpCacheEntries).get(), isEmpty);
    expect(await db.select(db.offlineOutbox).get(), isEmpty);
    await db.close();
    await dir.delete(recursive: true);
  });

  for (final version in [23, 24]) {
    test('v$version сохраняет обе непустые очереди и совместимость таблиц', () async {
      final dir = await Directory.systemTemp.createTemp('teplo_both_queues_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/db.sqlite');
      final old = AppDatabase.forTesting(NativeDatabase(file));
      late final PendingChangeDb change;
      late final OfflineOutboxDb payment;
      try {
        final changes = SyncRepository(old);
        final outbox = OfflineOutboxRepository(old);
        await changes.enqueueChange(
          entityType: 'account',
          entityId: -17,
          actionType: 'create',
          payload: {'location_id': 10, 'account_number': 'A17'},
        );
        final command = await outbox.enqueue(
          organizationId: 10,
          userId: 7,
          idempotencyKey: 'test-payment-$version',
          operationType: OutboxOperationType.cashierPayment,
          title: 'Учебный платёж',
          endpoint: '/payment-documents/42/pay',
          docId: 42,
          amount: 125.5,
          payload: {'paid_heating': 125.5},
        );
        await outbox.markPendingRetry(
          command.id,
          retryCount: 2,
          lastErrorRu: 'Нет связи',
          nextRetryAt: DateTime.utc(2026, 12, 1),
        );
        change = await old.select(old.pendingChanges).getSingle();
        payment = await old.select(old.offlineOutbox).getSingle();

        // Учебный файл воспроизводит границу стратегий и отсутствие колонки
        // версии ПД, добавленной в v35. Это не полный дамп старого приложения.
        await old.customStatement('ALTER TABLE payment_documents_local DROP COLUMN updated_at');
        await old.customStatement(
          'INSERT INTO payment_documents_local (backend_id, total_paid) VALUES (42, 10)',
        );
        await OfflineCacheStore(old).putRecords(OfflineCollections.paymentDocument, [
          const OfflineRecord('42', {'id': 42, 'total_paid': 25}),
        ]);
        await old.customStatement('PRAGMA user_version = $version');
      } finally {
        await old.close();
      }

      final db = AppDatabase.forTesting(NativeDatabase(file));
      addTearDown(db.close);
      // Сравниваем всю запись, включая BLOB, ключи повтора, владельца,
      // число попыток и дату следующей отправки.
      expect(await db.select(db.pendingChanges).getSingle(), change);
      expect(await db.select(db.offlineOutbox).getSingle(), payment);
      final cached = await OfflineCacheStore(db).getRecord(OfflineCollections.paymentDocument, '42');
      final legacy = await db.select(db.paymentDocumentsLocal).getSingleOrNull();
      if (version < 24) {
        expect(cached, isNull);
        expect(legacy, isNull);
      } else {
        expect(cached, containsPair('total_paid', 25));
        expect(legacy?.totalPaid, 10);
        expect(legacy?.updatedAt, isNull);
      }
    });
  }

  test('offline_outbox кассы переживает обновление схемы БД без потери платежей', () async {
    final dir = await Directory.systemTemp.createTemp('teplo_outbox_mig');
    final file = File('${dir.path}/db.sqlite');

    final v20 = AppDatabase.forTesting(NativeDatabase(file));
    await v20.customStatement('''
      INSERT INTO offline_outbox (
        organization_id, user_id, idempotency_key, operation_type, title,
        endpoint, method, payload_json, status, retry_count, client_created_at, updated_at
      ) VALUES (
        10, 7, 'tx-survive-001', 'cashier_payment', 'Оплата 1500 ₽',
        '/payment-documents/1/pay', 'POST', '{"paid_heating":1500}', 'pending', 0, 1700000000, 1700000000
      )
    ''');
    await v20.customStatement('PRAGMA user_version = 20');
    await v20.close();

    final upgraded = AppDatabase.forTesting(NativeDatabase(file));
    final items = await upgraded.select(upgraded.offlineOutbox).get();
    expect(items, hasLength(1), reason: 'очередь кассы не должна удаляться при миграции');
    expect(items.single.idempotencyKey, 'tx-survive-001');
    await upgraded.close();
    await dir.delete(recursive: true);
  });
}
