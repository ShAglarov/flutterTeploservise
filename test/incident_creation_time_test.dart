import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/models/telemetry_models.dart';
import 'package:teploservice_flutter/providers/boiler_digital_twin_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_form_controller.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/boiler_house_service.dart';
import 'package:teploservice_flutter/services/comment_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/incident_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/management_company_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/offline_write.dart';

import 'offline/fake_adapter.dart';

class _Overview extends TelemetryOverviewNotifier {
  @override
  Map<int, TelemetryOverviewModel> build() => const {};
  @override
  Future<void> refresh() async {}
}

class _Summary extends IncidentVerificationsSummaryNotifier {
  @override
  Map<int, IncidentTelemetryVerificationSummaryModel> build() => const {};
  @override
  Future<void> refresh() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const post = '/api/v1/incidents/';
  late SyncRepository repo;
  late SyncWorker worker;
  late FakeAdapter server;
  late ProviderContainer container;
  final provider = incidentFormControllerProvider(null);
  final created = DateTime.parse('2023-01-03T08:03:00+03:00');
  final planned = DateTime.parse('2040-01-01T00:01:00+03:00');
  final past = DateTime.parse('2022-12-31T23:59:00+03:00');

  IncidentFormController open({bool queue = false, bool offline = false}) {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    repo = SyncRepository(db);
    server = FakeAdapter()
      ..on(
        'POST',
        post,
        (_) => const FakeReply(201, {
          'id': 42,
          'status': 'open',
          'created_at': '2024-02-01T09:00:00Z',
        }),
      );
    final dio = fakeDio(server);
    addTearDown(dio.close);
    final service = IncidentService(dio, repo, DeviceIdService(SecureStorageService()));
    worker = SyncWorker(
      repository: repo,
      incidentService: service,
      boilerHouseService: BoilerHouseService(dio, repo),
      locationService: LocationService(dio, repo),
      mcService: ManagementCompanyService(dio),
      commentService: CommentService(dio),
      cacheStore: OfflineCacheStore(db),
      dio: dio,
      isServerUnreachable: () => false,
    );
    addTearDown(worker.dispose);
    container = ProviderContainer(
      overrides: [
        currentOrganizationFunctionProvider.overrideWithBuild((_, _) => OrganizationFunction.uk),
        syncRepositoryProvider.overrideWithValue(repo),
        incidentServiceProvider.overrideWithValue(service),
        isOfflineProvider.overrideWithValue(offline),
        permissionStateProvider.overrideWithBuild(
          (_, _) => const PermissionSnapshot(
            isLoaded: true,
            permissions: {PermissionKey.incidentCreate: true},
          ),
        ),
        writeAccessProvider.overrideWithValue(true),
        canEditOfflineProvider.overrideWithValue(queue),
        telemetryOverviewProvider.overrideWith(_Overview.new),
        incidentVerificationsSummaryProvider.overrideWith(_Summary.new),
      ],
    );
    addTearDown(container.dispose);
    container.listen(provider, (_, _) {});
    return container.read(provider.notifier)..updateTitle('Проверка сроков');
  }

  test('Обычный инцидент без изменения дат не получает плановый старт', () async {
    final controller = open();
    final initial = container.read(provider);
    expect(initial.startedAt, isNull);
    expect(await controller.saveWithOutcome(), WriteOutcome.sent);
    final data = server.requests.single.data;
    expect(data, containsPair('start_explicit', false));
    expect(data, containsPair('started_at', null));
    expect(data['created_at'], initial.createdAt.toUtc().toIso8601String());
    expect(data['finished_at'], isNull);
    expect(data['auto_resolve_on_finish'], isFalse);
  });

  for (final (label, queue, offline) in [
    ('напрямую', false, false),
    ('онлайн через очередь', true, false),
    ('без сети', true, true),
  ]) {
    for (final (mode, start) in [('сразу', null), ('по плану', planned), ('задним числом', past)]) {
      test('Создание $label, $mode — выбор начала доходит до POST в UTC', () async {
        final controller = open(queue: queue, offline: offline)..updateCreatedAt(created);
        if (start != null) controller.updateStartedAt(start);
        controller.updateFinishedAt(planned.add(const Duration(hours: 2)));
        controller.updateAutoResolveOnFinish(true);
        final outcome = await controller.saveWithOutcome();
        expect(
          outcome,
          queue ? WriteOutcome.queued : WriteOutcome.sent,
          reason: container.read(provider).errorMessage,
        );
        if (queue) {
          expect(server.requests, isEmpty);
          final row = (await repo.getPendingChanges()).single;
          final payload = SyncRepository.decodePayload(row);
          expect(payload, containsPair('start_explicit', start != null));
          expect(payload, containsPair('started_at', start?.toIso8601String()));
          final local = (await repo.watchIncidentById(row.entityId!).first)!;
          expect(DateTime.parse(local.startedAt!).toUtc(), start ?? created);
          expect(local.isScheduledLocal, start == planned);
          expect(await worker.syncPending(), 1);
          expect(await repo.getPendingChanges(), isEmpty);
        }
        expect(server.calls, ['POST $post']);
        final data = server.requests.single.data;
        expect(data, containsPair('start_explicit', start != null));
        expect(data, containsPair('started_at', start?.toIso8601String()));
        expect(data['created_at'], '2023-01-03T05:03:00.000Z');
        expect(data['finished_at'], '2039-12-31T23:01:00.000Z');
        expect(data['auto_resolve_on_finish'], isTrue);
      });
    }
  }

  test('Будущая дата создания не планирует обычный инцидент в Drift', () async {
    final controller = open(queue: true, offline: true)..updateCreatedAt(planned);
    final now = DateTime.now();
    expect(await controller.saveWithOutcome(), WriteOutcome.queued);
    final row = (await repo.getPendingChanges()).single;
    final local = (await repo.watchIncidentById(row.entityId!).first)!;
    expect(local.isActiveNow, isTrue);
    // Drift округляет момент до целой секунды.
    final start = DateTime.parse(local.startedAt!);
    expect(start.isBefore(now.subtract(const Duration(seconds: 1))), isFalse);
    expect(start.isAfter(DateTime.now()), isFalse);
    expect(await worker.syncPending(), 1);
    expect(server.requests.single.data, containsPair('started_at', null));
    expect(server.requests.single.data, containsPair('start_explicit', false));
  });

  test('Отстающие часы получателя не переносят обычный инцидент в план', () async {
    open();
    final server = DateTime.now().toUtc().add(const Duration(seconds: 45));
    await repo.upsertIncidents([
      for (final (id, start) in [
        (11, null),
        (12, server.subtract(const Duration(seconds: 3))),
        (13, server.add(const Duration(minutes: 2))),
      ])
        IncidentResponse.fromJson({
          'id': id,
          'created_at': server.toIso8601String(),
          'started_at': start?.toIso8601String(),
          'status': 'open',
          'is_scheduled': id == 13,
        }),
    ]);
    for (final id in [11, 12, 13]) {
      final item = (await repo.watchIncidentById(id).first)!;
      expect(item.isScheduledLocal, id == 13, reason: 'Инцидент $id');
      expect(item.isActiveNow, id != 13);
    }
  });

  test('Новая дата в черновике не теряется даже на границе следующей минуты', () async {
    final controller = open(queue: true, offline: true)
      ..updateCreatedAt(planned.subtract(const Duration(milliseconds: 25)));
    expect(await controller.saveWithOutcome(), WriteOutcome.queued);
    final id = (await repo.getPendingChanges()).single.entityId!;
    await repo.updateIncidentOffline(IncidentUpdate(id: id, startedAt: planned.toIso8601String()));
    await repo.updateIncidentOffline(IncidentUpdate(id: id, title: 'Плановая проверка'));
    expect((await repo.watchIncidentById(id).first)!.isScheduledLocal, isTrue);
    expect(await worker.syncPending(), 1);
    expect(server.requests.single.data, containsPair('start_explicit', true));
    expect(server.requests.single.data['started_at'], '2039-12-31T21:01:00.000Z');
  });

  test('Старая отложенная команда сохраняет первоначальный набор полей', () async {
    open(queue: true, offline: true);
    await repo.saveIncidentOffline(
      create: IncidentCreate(
        title: 'Старая форма',
        createdAt: created.toIso8601String(),
        startedAt: created.toIso8601String(),
      ),
    );
    expect(await worker.syncPending(), 1);
    final data = server.requests.single.data;
    expect(data, isNot(contains('start_explicit')));
    expect(data['started_at'], created.toIso8601String());
  });
}
