import 'package:drift/drift.dart' show ApplyInterceptor, QueryExecutor, QueryInterceptor, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';

class _RoundTrips extends QueryInterceptor {
  int reads = 0;
  int deletes = 0;
  @override
  Future<List<Map<String, Object?>>> runSelect(QueryExecutor executor, String statement, List<Object?> args) {
    reads++;
    return executor.runSelect(statement, args);
  }

  @override
  Future<int> runDelete(QueryExecutor executor, String statement, List<Object?> args) {
    deletes++;
    return executor.runDelete(statement, args);
  }

  void reset() {
    reads = 0;
    deletes = 0;
  }
}

IncidentResponse _incident(int id, {String? uuid, int? last}) => IncidentResponse.fromJson({
  'id': id,
  'local_uuid': uuid ?? 'incident-$id',
  'title': 'Инцидент $id',
  'affected_house_ids': [1],
  'photos': [],
  if (last != null)
    'last_comment': {
      'id': last,
      'incident_id': id,
      'text': 'Комментарий $last',
      'created_at': '2027-01-01T10:00:00Z',
    },
});

void main() {
  late AppDatabase db;
  late SyncRepository repo;
  late _RoundTrips trips;
  setUp(() async {
    trips = _RoundTrips();
    db = AppDatabase.forTesting(NativeDatabase.memory().interceptWith(trips));
    repo = SyncRepository(db);
    await db.customSelect('SELECT 1').get();
    trips.reset();
  });
  tearDown(() => db.close());
  test('Обновление снимка не ждёт отдельного ответа Drift на каждый UUID и комментарий', () async {
    await repo.upsertIncidents([_incident(42, last: 3042), _incident(501, uuid: 'incident-43')]);
    await repo.enqueueChange(entityType: 'incident', entityId: 45, actionType: 'update', payload: {});
    await db
        .into(db.incidentComments)
        .insert(
          IncidentCommentsCompanion.insert(
            id: 'local',
            backendId: const Value(-4),
            incidentId: const Value(42),
            createdAt: DateTime.utc(2027),
            commentText: 'Черновик',
          ),
        );
    trips.reset();
    await repo.upsertIncidents([
      for (int i = 1; i <= 480; i++) _incident(i, last: 1000 + i),
    ], reconcileLastComments: true);
    expect(trips.reads, lessThan(16));
    expect(trips.deletes, lessThan(16));
    final ids = (await db.select(db.incidents).get()).map((r) => r.backendId);
    expect(ids, hasLength(479));
    expect(ids, contains(43));
    expect(ids, isNot(contains(501)));
    expect(ids, isNot(contains(45)));
    final comments = await (db.select(db.incidentComments)..where((t) => t.incidentId.equals(42))).get();
    expect(comments.map((r) => r.backendId), unorderedEquals([-4, 1042]));
  });
  test('Сверка удалённых инцидентов пакетная, сохраняет локальные изменения и сообщения', () async {
    await repo.upsertIncidents([_incident(-1), for (int i = 1; i <= 480; i++) _incident(i, last: 1000 + i)]);
    await db
        .into(db.incidentComments)
        .insert(
          IncidentCommentsCompanion.insert(
            id: 'local',
            backendId: const Value(-3),
            incidentId: const Value(47),
            createdAt: DateTime.utc(2027),
            commentText: 'Черновик',
          ),
        );
    await repo.enqueueChange(entityType: 'incident', entityId: 42, actionType: 'update', payload: {});
    final previous = repo.snapshotVersion('incident_comment:47');
    trips.reset();
    await repo.reconcileIncidents([12]);
    expect(trips.deletes, lessThan(16));
    expect((await db.select(db.incidents).get()).map((r) => r.backendId), unorderedEquals([-1, 12, 42]));
    expect(
      (await db.select(db.affectedHouses).get()).map((r) => r.incidentId),
      unorderedEquals([-1, 12, 42]),
    );
    expect(
      (await db.select(db.incidentComments).get()).map((r) => r.backendId),
      unorderedEquals([-3, 1012, 1042]),
    );
    expect(repo.snapshotVersion('incident_comment:47'), greaterThan(previous));
  });
}
