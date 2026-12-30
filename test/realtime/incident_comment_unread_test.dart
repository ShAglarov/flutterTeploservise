import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';

class _Identity extends OfflineIdentityNotifier {
  @override
  OfflineIdentity build() => (org: 1, user: 7, folder: 'test', suffix: '_u7');
}

class _Device extends Fake implements DeviceIdService {
  @override
  Future<String> getDeviceId() async => 'phone';
}

void main() {
  late ProviderContainer container;
  late DataSyncService sync;

  setUp(() async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    container = ProviderContainer(
      overrides: [
        permissionStateProvider.overrideWithBuild(
          (_, _) => const PermissionSnapshot(isLoaded: true, permissions: {
            PermissionKey.incidentRead: true,
            PermissionKey.incidentCommentRead: true,
          }),
        ),
        databaseProvider.overrideWithValue(db),
        deviceIdServiceProvider.overrideWithValue(_Device()),
        offlineIdentityProvider.overrideWith(_Identity.new),
        // Сессия восстановлена, но запрос /users/me ещё не завершён.
        currentUserIdProvider.overrideWithValue(null),
      ],
    );
    addTearDown(container.dispose);
    await container.read(syncRepositoryProvider).upsertIncidents([
      IncidentResponse(
        id: 45,
        title: 'Проверка чата',
        severity: 'high',
        status: IncidentStatus.open,
        createdAt: '2026-12-01T10:00:00Z',
      ),
    ]);
    sync = container.read(dataSyncServiceProvider);
    await sync.start();
  });

  Future<void> receive(
    int id,
    Map<String, dynamic> fields, {
    bool edit = false,
  }) async {
    final applied = await sync.processAction({
      'id': edit ? id + 100 : id,
      'device_id': 'desktop',
      'entity_type': 'incident_comment',
      'action_type': edit ? 'update' : 'create',
      'entity_id': '$id',
      'entity_data': {
        'id': id,
        'incident_id': 45,
        'created_at': '2026-12-01T10:05:00Z',
        'text': 'Сообщение $id',
        ...fields,
      },
    });
    expect(applied, isTrue);
  }

  test(
    'Свой комментарий с другого устройства появляется в чате без счётчика',
    () async {
      await receive(1, {'user_id': 7});
      final incident = await container
          .read(syncRepositoryProvider)
          .watchIncidentById(45)
          .first;
      expect(incident?.lastComment?.text, 'Сообщение 1');
      expect(container.read(unreadCountsProvider), isEmpty);
      await receive(2, {'user_id': 8});
      await receive(2, {'user_id': 8});
      await receive(3, {'user_id': 7});
      expect(container.read(unreadCountsProvider), {45: 1});
    },
  );

  test(
    'Входящие из WhatsApp и от жильца учитываются, правки и служебные сообщения нет',
    () async {
      await receive(1, {'client_message_id': 'wa:incoming'});
      expect(container.read(unreadCountsProvider), {45: 1});
      await receive(2, {'resident_id': 7});
      await receive(3, {'is_system_message': true, 'user_id': 8});
      await receive(4, {});
      await receive(2, {'resident_id': 7}, edit: true);
      expect(container.read(unreadCountsProvider), {45: 2});
    },
  );
}
