import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_identity.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

class _CountingRepository extends SyncRepository {
  _CountingRepository(super.db);

  int subscriptions = 0;
  final builds = <List<int>>[];

  @override
  Stream<List<IncidentResponse>> watchAllIncidents({
    bool includeComments = true,
  }) {
    subscriptions++;
    return super.watchAllIncidents(includeComments: includeComments).map((
      rows,
    ) {
      builds.add(rows.map((row) => row.id).toList());
      return rows;
    });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    '2.06 Карточка по временному ID переживает подтверждение POST',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = SyncRepository(db);
      final temp = await repo.saveIncidentOffline(
        create: IncidentCreate(title: 'Порыв'),
      );
      final change = (await repo.getPendingChanges()).single;
      final card = repo.watchIncidentById(temp);
      expect((await card.first)?.id, temp);
      await repo.acknowledgeIncident(
        change,
        IncidentResponse(id: 500, title: 'Порыв'),
      );
      expect((await repo.watchIncidentById(temp).first)?.id, 500);
    },
  );

  for (final eventFirst in [true, false]) {
    for (final uuid in [true, false]) {
      test(
        '2.06 Карта, журнал, карточка: событие до POST=$eventFirst, общий UUID=$uuid',
        () async {
          final db = AppDatabase.forTesting(NativeDatabase.memory());
          final repo = _CountingRepository(db);
          final c = ProviderContainer(
            overrides: [
              databaseProvider.overrideWithValue(db),
              syncRepositoryProvider.overrideWithValue(repo),
              offlineIdentityProvider.overrideWithBuild(
                (_, _) => (org: 10, user: 7, suffix: '_test', folder: 'test'),
              ),
              currentOrganizationFunctionProvider.overrideWithBuild(
                (_, _) => OrganizationFunction.uk,
              ),
              isOfflineProvider.overrideWithValue(true),
              permissionStateProvider.overrideWithBuild(
                (_, _) => const PermissionSnapshot(
                  isLoaded: true,
                  permissions: {
                    PermissionKey.incidentRead: true,
                    PermissionKey.incidentCommentRead: true,
                  },
                ),
              ),
            ],
          );
          addTearDown(() async {
            c.dispose();
            await db.close();
          });
          final temp = await repo.saveIncidentOffline(
            create: IncidentCreate(title: 'Порыв'),
          );
          final change = (await repo.getPendingChanges()).single;
          final localUuid =
              SyncRepository.decodePayload(change)['local_uuid'] as String;
          final event = IncidentResponse(
            id: 500,
            title: 'Порыв',
            localUUID: uuid ? localUuid : null,
          );
          final mapReady = Completer<void>();
          final mapUpdated = Completer<void>();
          final journalUpdated = Completer<void>();
          final idUpdated = Completer<void>();
          final cardUpdated = Completer<void>();
          final cardEvents = <int?>[];
          final card = repo.watchIncidentById(temp).listen((row) {
            cardEvents.add(row?.id);
            if (row?.id == 500 && !cardUpdated.isCompleted) {
              cardUpdated.complete();
            }
          });
          addTearDown(card.cancel);
          c.listen(resolvedIncidentIdProvider(temp), (_, id) {
            if (id == 500 && !idUpdated.isCompleted) idUpdated.complete();
          });
          c.listen(mapDataProvider, (_, state) {
            if (state.incidents.length != 1) return;
            final row = state.incidents.single;
            expect(row.lastComment, isNull);
            if (row.id == temp && !mapReady.isCompleted) mapReady.complete();
            if (row.id == 500 && !mapUpdated.isCompleted) mapUpdated.complete();
          });
          await mapReady.future;
          // A late second subscriber must reuse the first emission.
          c.listen(allIncidentsProvider, (_, next) {
            final rows = next.asData?.value;
            if (rows?.length == 1 &&
                rows!.single.id == 500 &&
                rows.single.lastComment?.id == 77 &&
                !journalUpdated.isCompleted) {
              journalUpdated.complete();
            }
          });
          expect((await c.read(allIncidentsProvider.future)).single.id, temp);
          expect(repo.subscriptions, 1);
          expect(repo.builds, [
            [temp],
          ]);
          if (eventFirst) {
            await repo.upsertIncidents([event]);
            await repo.upsertIncidents([event]);
            final ids = (await db.select(db.incidents).get()).map(
              (r) => r.backendId,
            );
            expect(ids, unorderedEquals([temp, if (!uuid) 500]));
            expect(await repo.resolveIncidentId(temp), temp);
          }
          await repo.acknowledgeIncident(
            change,
            IncidentResponse(id: 500, title: 'Порыв'),
          );
          await Future.wait([
            cardUpdated.future,
            mapUpdated.future,
            idUpdated.future,
          ]);
          if (!eventFirst || uuid) {
            expect(
              repo.builds,
              [
                [temp],
                [500],
              ],
              reason:
                  'One shared list rebuild for the entire acknowledgement transaction',
            );
          }
          final before = repo.builds.length;
          await repo.upsertIncidents([event]);
          await repo.upsertIncidents([event]);
          await repo.saveConfirmedComment(
            IncidentComment(
              id: 77,
              incidentId: 500,
              text: 'На месте',
              createdAt: '2026-11-02T10:00:00Z',
            ),
          );
          await journalUpdated.future;
          expect(cardEvents, isNot(contains(null)));
          expect(c.read(mapDataProvider).incidents.single.id, 500);
          expect(c.read(allIncidentsProvider).requireValue.single.id, 500);
          expect(c.read(resolvedIncidentIdProvider(temp)), 500);
          expect(repo.subscriptions, 1);
          expect(repo.builds.length, greaterThan(before));
          if (uuid) {
            expect(repo.builds.every((rows) => rows.length == 1), isTrue);
          }
          expect((await db.select(db.incidents).getSingle()).backendId, 500);
          expect(
            (await db.select(db.incidentComments).getSingle()).incidentId,
            500,
          );
        },
      );
    }
  }
}
