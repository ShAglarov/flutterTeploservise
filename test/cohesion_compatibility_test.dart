import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';

// Обычный прогон проверяет перезапуск на трёх раздельных копиях.
// Для проверки двух версий передайте --dart-define=PULSE_COMPAT_FIXTURES=папка
// и --dart-define=PULSE_COMPAT_PHASE=этап. Используйте один экземпляр теста
// в обоих клиентах. В пустой папке выполните before прежним клиентом,
// after новым и return прежним. Копии SQLite сохраняются для сверки.
const _root = String.fromEnvironment('PULSE_COMPAT_FIXTURES');
const _phase = String.fromEnvironment('PULSE_COMPAT_PHASE');
const _profiles = [
  (url: 'https://one.invalid', org: 7, user: 11),
  (url: 'https://one.invalid', org: 7, user: 12),
  (url: 'https://two.invalid', org: 7, user: 11),
  (url: 'https://one.invalid', org: 8, user: 11),
];

Future<void> _open(
  File file,
  int org,
  int user,
  String owner, {
  int? append,
  required int expected,
}) async {
  final db = AppDatabase.forTesting(NativeDatabase(file));
  try {
    expect(
      db.schemaVersion,
      41,
      reason:
          'При смене схемы проверить поддерживаемую версию до открытия копии.',
    );
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.single, db.schemaVersion);
    final changes = SyncRepository(db);
    final queue = OfflineOutboxRepository(db);
    if (append != null) {
      final key = '$owner-$append';
      await changes.enqueueChange(
        entityType: 'incident',
        entityId: -append,
        actionType: 'create',
        payload: {
          'title': 'Учебная заявка $key',
          SyncRepository.idempotencyField: 'case-$key',
        },
      );
      await queue.enqueue(
        organizationId: org,
        userId: user,
        docId: 42,
        amount: 25.75,
        operationType: OutboxOperationType.cashierPayment,
        title: 'Пробный платёж',
        endpoint: '/cashier/payments',
        idempotencyKey: 'cash-$key',
        payload: {'amount': 25.75},
      );
    }
    final pending = await changes.getPendingChanges();
    final rows = await queue.getUnsyncedForOrganization(org, userId: user);
    expect(pending, hasLength(expected));
    expect(rows, hasLength(expected));
    for (var n = 1; n <= expected; n++) {
      final key = '$owner-$n';
      final incident = pending.singleWhere((change) => change.entityId == -n);
      final payment = rows.singleWhere(
        (row) => row.idempotencyKey == 'cash-$key',
      );
      expect(incident.syncStatus, 'pending');
      expect(incident.entityType, 'incident');
      expect(incident.actionType, 'create');
      expect(incident.retryCount, 0);
      expect(
        SyncRepository.decodePayload(incident),
        containsPair(SyncRepository.idempotencyField, 'case-$key'),
      );
      expect(
        SyncRepository.decodePayload(incident),
        containsPair('title', 'Учебная заявка $key'),
      );
      expect(payment.status, OutboxStatus.pending);
      expect(payment.userId, user);
      expect(payment.organizationId, org);
      expect(payment.operationType, OutboxOperationType.cashierPayment);
      expect(payment.endpoint, '/cashier/payments');
      expect(payment.docId, 42);
      expect(payment.amount, 25.75);
      expect(payment.retryCount, 0);
      expect(
        OfflineOutboxRepository.decodePayload(payment)['client_tx_id'],
        payment.idempotencyKey,
      );
    }
    final otherUser = user == 11 ? 12 : 11;
    final otherOrg = org == 7 ? 8 : 7;
    expect(
      await queue.getUnsyncedForOrganization(org, userId: otherUser),
      isEmpty,
    );
    expect(
      await queue.getUnsyncedForOrganization(otherOrg, userId: user),
      isEmpty,
    );
    expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    expect(
      (await db.customSelect('PRAGMA integrity_check').getSingle())
          .data
          .values
          .single,
      'ok',
    );
  } finally {
    await db.close();
  }
}

void main() {
  test(
    '4.09. Незавершённые заявки и оплаты после обновления и возврата, четыре изолированных профиля',
    () async {
      final external = _root.isNotEmpty;
      final path = external
          ? Directory(_root)
          : await Directory.systemTemp.createTemp('pulse_compat_');
      if (!external) addTearDown(() => path.delete(recursive: true));
      final phases = external ? [_phase] : ['before', 'after', 'return'];
      final seen = <String>{};
      final priorCopies = <File, Digest>{};
      for (final actor in _profiles) {
        final owner =
            '${OfflineIdentityNotifier.serverKey(actor.url)}_${actor.org}_${actor.user}';
        expect(seen.add(owner), isTrue);
        File copy(String part) => File('${path.path}/${owner}_$part.sqlite');
        for (final phase in phases) {
          expect(phase, anyOf('before', 'after', 'return'));
          final file = copy(phase);
          expect(
            await file.exists(),
            isFalse,
            reason: 'Снимки храним раздельно.',
          );
          await file.create(exclusive: true);
          if (phase != 'before') {
            final source = copy(phase == 'after' ? 'before' : 'after');
            final bytes = await source.readAsBytes();
            priorCopies[source] = sha256.convert(bytes);
            await file.writeAsBytes(bytes, flush: true);
            await _open(
              file,
              actor.org,
              actor.user,
              owner,
              expected: phase == 'after' ? 1 : 2,
            );
          }
          if (phase != 'return') {
            final n = phase == 'before' ? 1 : 2;
            await _open(
              file,
              actor.org,
              actor.user,
              owner,
              append: n,
              expected: n,
            );
            await _open(file, actor.org, actor.user, owner, expected: n);
          }
        }
      }
      for (final entry in priorCopies.entries) {
        expect(
          sha256.convert(await entry.key.readAsBytes()),
          entry.value,
          reason: 'Исходный снимок должен оставаться неизменным',
        );
      }
    },
  );
}
