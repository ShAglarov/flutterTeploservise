import 'dart:async';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/house_directory_providers.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/request_priority.dart';
import 'package:teploservice_flutter/widgets/paged_house_list.dart';

class _LocationPages extends Fake implements LocationService {
  final calls = <(int?, int, int, String)>[];
  final blocked = <(CancelToken, Completer<List<SavedLocationResponse>>)>[];
  bool blockNext = false;

  @override
  Future<List<SavedLocationResponse>> mapHousePage({
    CancelToken? cancelToken,
    HouseBuildingKind? houseKind,
    required int? boilerHouseId,
    bool assignedOnly = false,
    required String query,
    required int skip,
    required int afterId,
    required int limit,
  }) async {
    calls.add((boilerHouseId, skip, afterId, query));
    if (blockNext) {
      blockNext = false;
      final result = Completer<List<SavedLocationResponse>>();
      blocked.add((cancelToken!, result));
      return result.future;
    }
    return List.generate(query.isEmpty ? limit : 1, (i) {
      final id = query.isEmpty ? afterId + i + 1 : 92715;
      return SavedLocationResponse(
        id: id,
        name: 'Дом $id',
        latitude: 0,
        longitude: 0,
        createdAt: '',
      );
    });
  }
}

void main() {
  testWidgets('Сигнал карты отменяет старую страницу до её запоздалого ответа', (t) async {
    final service = _LocationPages()..blockNext = true;
    final container = ProviderContainer(overrides: [locationServiceProvider.overrideWithValue(service)]);
    addTearDown(container.dispose);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                PagedHouseList(
                  boilerHouseId: 7,
                  query: '',
                  itemBuilder: (_, house) => ListTile(title: Text(house.name)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump(Duration.zero);
    final stale = service.blocked.single;
    final bus = container.read(realtimeEventBusProvider);
    service.blockNext = true;
    for (var i = 0; i < 10; i++) {
      bus.publishForRemoteReaders(RealtimeDomainEvent(
        entityType: 'saved_location',
        action: RealtimeAction.reload,
        rawAction: 'reload',
        affectedIds: const [8],
        changes: const {'point_reload': true},
        receivedAt: DateTime.now(),
      ));
    }
    await t.pump();
    await t.pump(const Duration(milliseconds: 15));
    stale.$2.complete([
      SavedLocationResponse(id: 8, name: 'Снятый дом', latitude: 0, longitude: 0, createdAt: ''),
    ]);
    await t.pump();
    expect(find.text('Снятый дом'), findsNothing);
    expect(stale.$1.isCancelled, isTrue);
    expect(service.calls, hasLength(2));
    var resumed = false;
    unawaited(container.read(requestPriorityProvider).yieldToCommands().then((_) {
      resumed = true;
    }));
    await t.pump();
    expect(resumed, isFalse);

    final overtaken = service.blocked.last;
    service.blockNext = true;
    for (var i = 0; i < 3; i++) {
      bus.publishForRemoteReaders(RealtimeDomainEvent(
        entityType: 'saved_location',
        action: RealtimeAction.delete,
        rawAction: 'delete',
        entityIdInt: 8,
        receivedAt: DateTime.now(),
      ));
      await t.pump();
      await t.pump(const Duration(milliseconds: 15));
    }
    expect(overtaken.$1.isCancelled, isTrue);
    expect(resumed, isTrue);
    expect(service.calls, hasLength(2));
    await t.pump(const Duration(milliseconds: 60));
    expect(service.calls, hasLength(3));
    service.blocked.last.$2.complete([]);
    await t.pumpAndSettle();
    overtaken.$2.complete([
      SavedLocationResponse(id: 8, name: 'Снятый дом', latitude: 0, longitude: 0, createdAt: ''),
    ]);
    await t.pumpAndSettle();
    expect(find.text('Снятый дом'), findsNothing);
    expect(find.text('Дома не найдены'), findsOneWidget);
    expect(service.calls, hasLength(3));
  });

  testWidgets('Серия обновлений не продлевает показ устаревших домов и не дублирует GET', (t) async {
    final service = _LocationPages();
    final container = ProviderContainer(
      overrides: [
        locationServiceProvider.overrideWithValue(service),
        canFetchHousesProvider.overrideWithValue(true),
      ],
    );
    addTearDown(container.dispose);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                PagedHouseList(
                  boilerHouseId: 7,
                  query: '',
                  keepRowsDuringRefresh: true,
                  itemBuilder: (_, house) => ListTile(title: Text(house.name)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final bus = container.read(realtimeEventBusProvider);
    Future<void> change() async {
      service.blockNext = true;
      for (var i = 0; i < 10; i++) {
        bus.publishForRemoteReaders(RealtimeDomainEvent(
          entityType: 'saved_location',
          action: RealtimeAction.update,
          rawAction: 'update',
          entityIdInt: 1,
          receivedAt: DateTime.now(),
        ));
      }
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(Duration.zero);
    }
    await change();
    await t.pump(const Duration(milliseconds: 1800));
    expect(find.text('Дом 1'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await change();
    expect(service.blocked.first.$1.isCancelled, isTrue);
    service.blocked.first.$2.complete([]);
    await t.pump();
    expect(find.text('Дом 1'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1200));
    expect(find.text('Дом 1'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    service.blocked.last.$2.complete([]);
    await t.pumpAndSettle();
    expect(find.text('Дома не найдены'), findsOneWidget);
    expect(service.calls, List.filled(3, (7, 0, 0, '')));

    bus.publish(RealtimeDomainEvent(
      entityType: 'saved_location',
      action: RealtimeAction.create,
      rawAction: 'create',
      receivedAt: DateTime.now(),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    await t.pumpAndSettle();
    expect(find.text('Дом 1'), findsOneWidget);
    await change();
    service.blocked.last.$2.completeError(StateError('Нет ответа'));
    await t.pumpAndSettle();
    expect(find.text('Дом 1'), findsNothing);
    expect(find.text('Не удалось получить список домов.'), findsOneWidget);
    expect(service.calls, List.filled(5, (7, 0, 0, '')));
  });

  testWidgets('Пустая локальная страница заменяется при появлении сети', (
    t,
  ) async {
    final service = _LocationPages()..blockNext = true;
    var offline = true;
    final container = ProviderContainer(
      overrides: [
        locationServiceProvider.overrideWithValue(service),
        isOfflineProvider.overrideWith((_) => offline),
        permissionStateProvider.overrideWithBuild(
          (_, _) => const PermissionSnapshot(
            isLoaded: true,
            permissions: {'saved_location.read': true},
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                PagedHouseList(
                  boilerHouseId: null,
                  query: '',
                  itemBuilder: (_, house) => ListTile(title: Text(house.name)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump(Duration.zero);
    service.blocked.single.$2.complete([]);
    await t.pumpAndSettle();
    expect(find.text('Дома не найдены'), findsOneWidget);
    offline = false;
    container.invalidate(isOfflineProvider);
    await t.pumpAndSettle();
    expect(find.text('Дом 1'), findsOneWidget);
    expect(service.calls, hasLength(2));
  });

  for (final scenario in ['новый адрес', 'ручной повтор', 'тайм-аут']) {
    testWidgets('Зависшая выдача домов — $scenario', (t) async {
      final service = _LocationPages()..blockNext = true;
      final query = ValueNotifier('Красноярская 37');
      addTearDown(query.dispose);
      await t.pumpWidget(
        ProviderScope(
          overrides: [locationServiceProvider.overrideWithValue(service)],
          child: MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder<String>(
                valueListenable: query,
                builder: (_, q, _) => CustomScrollView(
                  slivers: [
                    PagedHouseList(
                      boilerHouseId: 7,
                      query: q,
                      itemBuilder: (_, house) => Text(house.name),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 310));
      final (token, lateResponse) = service.blocked.single;
      if (scenario == 'новый адрес') {
        query.value = 'Абубакарова 10';
        await t.pump();
        await t.pump(const Duration(milliseconds: 310));
      } else {
        await t.pump(const Duration(seconds: 6));
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(
          find.text('Поиск занимает больше времени, чем обычно.'),
          findsOneWidget,
        );
        if (scenario == 'тайм-аут') {
          await t.pump(const Duration(seconds: 18));
          expect(token.isCancelled, isTrue);
          expect(
            find.text('Не удалось получить список домов.'),
            findsOneWidget,
          );
        }
        await t.tap(find.text('Повторить загрузку домов'));
      }
      expect(token.isCancelled, isTrue);
      await t.pumpAndSettle();
      expect(service.calls.last, (7, 0, 0, query.value));
      expect(service.calls, hasLength(2));
      lateResponse.complete([]);
      await t.pumpAndSettle();
      expect(find.text('Дом 92715'), findsOneWidget);
      expect(find.text('Дома не найдены'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Прокрутка и поиск по странице домов не загружают все адреса', (
    t,
  ) async {
    final service = _LocationPages();
    final query = ValueNotifier('');
    addTearDown(query.dispose);
    await t.pumpWidget(
      ProviderScope(
        overrides: [locationServiceProvider.overrideWithValue(service)],
        child: MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<String>(
              valueListenable: query,
              builder: (_, q, _) => CustomScrollView(
                slivers: [
                  PagedHouseList(
                    boilerHouseId: 7,
                    query: q,
                    itemBuilder: (_, house) =>
                        ListTile(title: Text(house.name)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(service.calls, [(7, 0, 0, '')]);
    expect(find.text('Дом 1'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Дом 101'), 700);
    await t.pumpAndSettle();
    expect(service.calls.last, (7, 100, 100, ''));
    query.value = 'неполный';
    await t.pump();
    query.value = 'ФИАС';
    await t.pump();
    await t.pump(const Duration(milliseconds: 320));
    await t.pumpAndSettle();
    expect(service.calls, [
      (7, 0, 0, ''),
      (7, 100, 100, ''),
      (7, 0, 0, 'ФИАС'),
    ]);
    expect(find.text('Дом 92715'), findsOneWidget);
  });
}
