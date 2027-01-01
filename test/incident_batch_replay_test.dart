import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/incident_service.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/utils/offline_write.dart';

import 'offline/fake_adapter.dart';

class _Device extends Fake implements DeviceIdService {}

void main() {
  const path = '/api/v1/incidents/batch-create';
  final batch = [IncidentCreate(title: 'Один'), IncidentCreate(title: 'Два')];
  late AppDatabase db;
  late Dio dio;
  late FakeAdapter server;
  late IncidentService service;
  late SyncRepository repo;
  late Map<String, String> commits;
  late bool drop;
  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = SyncRepository(db);
    server = FakeAdapter();
    dio = fakeDio(server);
    service = IncidentService(dio, repo, _Device());
    commits = {};
    drop = true;
    server.on('POST', path, (request) {
      final key = request.headers['Idempotency-Key'] as String;
      final body = jsonEncode(request.data);
      if (commits.putIfAbsent(key, () => body) != body) {
        return const FakeReply(422);
      }
      if (drop) {
        drop = false;
        return const FakeReply.offline();
      }
      return FakeReply(201, [
        for (final (i, row) in (request.data as List).indexed)
          {
            'id': commits.keys.toList().indexOf(key) * 2 + i + 1,
            'title': row['title'],
            'status': 'open',
            'created_at': '2026-01-01T00:00:00Z',
          },
      ]);
    });
  });
  tearDown(() async {
    dio.close();
    await db.close();
  });

  test(
    'Потерянный ответ, явный повтор и повтор из очереди не дублируют строки',
    () async {
      const key = 'ddf95d7f-58b0-430c-abee-0637288c0944';
      Future<List<IncidentResponse>> send() =>
          service.batchCreateIncidents(batch, idempotencyKey: key);
      await expectLater(send(), throwsA(isA<DioException>()));
      expect(await db.select(db.incidents).get(), isEmpty);
      final version = repo.snapshotVersion('incident');
      expect((await send()).map((e) => e.id), [1, 2]);
      expect(repo.snapshotVersion('incident'), isNot(version));
      expect((await asOfflineReplay(send)).map((e) => e.id), [1, 2]);
      expect(server.requests, hasLength(3));
      expect(server.requests.first.headers['X-Offline-Write'], isNull);
      expect(server.requests.last.headers['X-Offline-Write'], '1');
      expect(commits.keys, [key]);
      for (final row in server.requests.first.data as List) {
        expect(row, isNot(contains('status')));
        expect(row, isNot(contains('affected_house_ids')));
      }
      await expectLater(
        service.batchCreateIncidents(
          batch.reversed.toList(),
          idempotencyKey: key,
        ),
        throwsA(
          isA<DioException>().having((e) => e.response?.statusCode, 'код', 422),
        ),
      );
      final rows = await db.select(db.incidents).get();
      expect(rows.map((e) => e.backendId), unorderedEquals([1, 2]));
      expect(rows.map((e) => e.type), unorderedEquals(['Один', 'Два']));
    },
  );

  test(
    'Автоматический повтор сохраняет ключ, новая пачка получает другой',
    () async {
      dio.interceptors.add(RetryInterceptor(dio: dio, delayFn: (_) async {}));
      await service.batchCreateIncidents(batch);
      expect(server.requests, hasLength(2));
      expect(commits.keys.single, isNotEmpty);
      expect(await db.select(db.incidents).get(), hasLength(2));
      await service.batchCreateIncidents(batch);
      expect(commits, hasLength(2));
      expect(await db.select(db.incidents).get(), hasLength(4));
    },
  );
}
