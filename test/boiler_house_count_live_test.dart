import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/boiler_house_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/boiler_house_form_dialog.dart';

import 'offline/fake_adapter.dart';

void main() {
  for (final offline in [false, true]) {
    final mode = offline ? 'в очереди' : 'в запросе';
    testWidgets(
      'Списание последнего котла при правке адреса сохраняет 0 $mode',
      (t) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        final repo = SyncRepository(db);
        final bus = RealtimeEventBus();
        addTearDown(bus.dispose);
        const old = '2026-03-01T10:00:00Z';
        const current = '2026-03-01T10:01:00Z';
        final initial = BoilerHouseResponse(
          id: 7,
          address: 'Учебная',
          latitude: 42,
          longitude: 47,
          totalBoilersCount: 1,
          createdAt: old,
          updatedAt: old,
        );
        await t.runAsync(() => repo.upsertBoilerHouses([initial]));
        final server = FakeAdapter()
          ..on(
            'GET',
            '/api/v1/boiler-houses/7/photos/',
            (_) => const FakeReply(200, []),
          )
          ..on(
            'PUT',
            '/api/v1/boiler-houses/7',
            (r) => FakeReply(200, {
              ...initial.toJson(),
              ...r.data as Map<String, dynamic>,
            }),
          );
        final dio = fakeDio(server);
        addTearDown(dio.close);
        await t.pumpWidget(
          ProviderScope(
            overrides: [
              dioProvider.overrideWithValue(dio),
              usersProvider.overrideWithValue(const AsyncData([])),
              isOfflineProvider.overrideWithValue(offline),
              canEditOfflineProvider.overrideWithValue(true),
              syncRepositoryProvider.overrideWithValue(repo),
              realtimeEventBusProvider.overrideWithValue(bus),
              boilerHouseServiceProvider.overrideWithValue(
                BoilerHouseService(dio, repo),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showDialog(
                      context: context,
                      builder: (_) => BoilerHouseFormDialog(
                        position: const LatLng(42, 47),
                        initialBoilerHouse: initial,
                      ),
                    ),
                    child: const Text('Открыть'),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('Открыть'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextFormField).first, 'Новый адрес');

        // Изменился только состав оборудования. Повтор старого снимка не
        // должен ни вернуть котёл, ни стереть введённый на устройстве адрес.
        for (final (version, count) in [(current, 0), (old, 1)]) {
          bus.publish(
            RealtimeDomainEvent.fromActionMap({
              'entity_type': 'boiler_house',
              'entity_id': '7',
              'action_type': 'update',
              'updated_at': version,
              'entity_data': {
                'address': initial.address,
                'total_boilers_count': count,
              },
            }),
          );
          await t.pumpAndSettle();
        }
        await t.tap(find.text('Сохранить'));
        await t.pumpAndSettle();
        expect(find.byType(BoilerHouseFormDialog), findsNothing);
        final queue = (await t.runAsync(repo.getPendingChanges))!;
        final writes = server.requests.where((r) => r.method != 'GET');
        if (offline) {
          expect(writes, isEmpty);
          final data = SyncRepository.decodePayload(queue.single);
          expect(data['name'], 'Новый адрес');
          expect(data['total_boilers_count'], 0);
          expect(data[SyncRepository.baseVersionField], current);
        } else {
          expect(queue, isEmpty);
          expect(writes.single.data['address'], 'Новый адрес');
          expect(writes.single.data['total_boilers_count'], 0);
          expect(writes.single.headers['If-Unmodified-Since'], current);
        }
      },
    );
  }
}
