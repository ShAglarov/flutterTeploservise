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
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/boiler_house_form_dialog.dart';

import 'offline/fake_adapter.dart';

void main() {
  for (final edit in [false, true]) {
    for (final offline in [false, true]) {
      final action = edit ? 'правка' : 'создание';
      final mode = offline ? 'без связи' : 'онлайн';
      testWidgets('Котельная · $action $mode требует непустого названия', (
        t,
      ) async {
        t.view.physicalSize = const Size(390, 844);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);

        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        final repo = SyncRepository(db);
        final initial = BoilerHouseResponse(
          id: 7,
          address: 'Учебная',
          latitude: 42,
          longitude: 47,
          createdAt: '2026-01-01',
        );
        if (edit) await t.runAsync(() => repo.upsertBoilerHouses([initial]));
        final server = FakeAdapter()
          ..on(
            'GET',
            '/api/v1/boiler-houses/7/photos/',
            (_) => const FakeReply(200, []),
          )
          ..on(
            edit ? 'PUT' : 'POST',
            edit ? '/api/v1/boiler-houses/7' : '/api/v1/boiler-houses/',
            (r) => FakeReply(200, {
              ...initial.toJson(),
              'address': r.data['address'],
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
                        initialBoilerHouse: edit ? initial : null,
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
        final field = find.byType(TextFormField).first;
        final error = find.text('Укажите название котельной');
        final writes = server.requests.where((r) => r.method != 'GET');
        expect(error, findsNothing);
        for (final value in ['', '   ', '\u00a0\u2003 ']) {
          // На новой форме первое сохранение выполняем без касания поля.
          if (edit || value.isNotEmpty) await t.enterText(field, value);
          await t.tap(find.text('Сохранить'));
          await t.pumpAndSettle();
          expect(writes, isEmpty);
          expect(await t.runAsync(repo.getPendingChanges), isEmpty);
          expect(find.byType(BoilerHouseFormDialog), findsOneWidget);
          expect(error, findsOneWidget);
        }

        const name = 'Учебная № 2';
        await t.enterText(field, '  $name  ');
        await t.pumpAndSettle();
        expect(error, findsNothing);
        await t.tap(find.text('Сохранить'));
        await t.pumpAndSettle();
        expect(find.byType(BoilerHouseFormDialog), findsNothing);
        final queue = (await t.runAsync(repo.getPendingChanges))!;
        if (offline) {
          expect(writes, isEmpty);
          expect(queue.single.actionType, edit ? 'update' : 'create');
          expect(SyncRepository.decodePayload(queue.single)['name'], name);
        } else {
          expect(queue, isEmpty);
          expect(writes.single.method, edit ? 'PUT' : 'POST');
          expect(writes.single.data['address'], name);
        }
      });
    }
  }
}
