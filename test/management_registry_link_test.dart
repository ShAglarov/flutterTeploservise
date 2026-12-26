import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/map_link_dialog.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';

import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';

class _Permissions extends PermissionStateNotifier {
  final bool allow;
  _Permissions(this.allow);

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.savedLocationRead: true,
      PermissionKey.savedLocationUpdate: allow,
      PermissionKey.managementCompanyRead: true,
    },
  );
}

const _prefix = fixture.prefix;
const _route = '$_prefix/locations/5/registry-link';
const _reason = 'Сверены адрес и корпус';
const _addr = 'г. Дербент, ул. Садовая, д. 5';

void main() {
  late List<bool> results;
  Future<FakeAdapter> open(
    WidgetTester t, {
    bool allow = true,
    bool offline = false,
    int? current,
    RegistryData? result,
    List<String> roles = const [],
    List<String> areas = const [],
    bool small = false,
  }) async {
    results = [];
    final api = fixture.fixture(roles: roles, areas: areas)
      ..on(
        'GET',
        '$_prefix/houses',
        (_) => FakeReply(
          200,
          fixture.page(
            result ??
                {
                  ...fixture.house,
                  'location_ids': [if (current == fixture.house['id']) 5],
                },
          ),
        ),
      )
      ..on('POST', _route, (_) => const FakeReply(200, {'location_id': 5}))
      ..on(
        'POST',
        '$_prefix/houses',
        (_) => const FakeReply(200, {'id': 15, 'revision': 9}),
      )
      ..on(
        'GET',
        '$_prefix/houses/15',
        (_) => const FakeReply(200, {
          'id': 15,
          'territory': 'Дербент',
          'address': _addr,
          'revision': 9,
          'status': 'unknown',
        }),
      );
    final dio = fakeDio(api);
    addTearDown(dio.close);
    if (small) {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      addTearDown(t.view.reset);
    }
    final location = SavedLocationResponse(
      id: 5,
      name: 'Только местное название',
      latitude: 42,
      longitude: 49,
      createdAt: '2026-03-10',
      additionalData: {'secret': 'местная заметка'},
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          permissionStateProvider.overrideWith(() => _Permissions(allow)),
          isOfflineProvider.overrideWithValue(offline),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () async {
                  results.add(
                    await chooseRegistryLink(context, ref, location, current),
                  );
                },
                child: const Text('Выбор'),
              ),
            ),
          ),
        ),
      ),
    );
    await fixture.tap(t, 'Выбор');
    return api;
  }

  testWidgets(
    'Редактор карты без общего допуска ищет и подтверждает локальную связь',
    (t) async {
      final api = await open(t, small: true);
      expect(find.text('Добавить адрес в реестр'), findsNothing);
      expect(find.textContaining('Реестр лицензий'), findsOneWidget);
      expect(
        api.requests.where((r) => r.queryParameters.containsKey('q')),
        isEmpty,
      );
      expect(find.text('Похожие адреса'), findsOneWidget);
      expect(api.requests.last.queryParameters['location_id'], 5);
      await fixture.tap(t, 'Все дома');
      expect(
        api.requests.last.queryParameters.containsKey('location_id'),
        isFalse,
      );
      await t.enterText(find.byType(TextField), 'Лазурная');
      await t.pump();
      expect(find.text(fixture.house['address'] as String), findsNothing);
      t.view.viewInsets = const FakeViewPadding(bottom: 265);
      await t.pump(const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      expect(api.requests.last.queryParameters['q'], 'Лазурная');
      expect(
        api.requests.last.queryParameters.containsKey('location_id'),
        isFalse,
      );
      await fixture.tap(t, fixture.house['address'] as String);
      expect(find.byType(CheckboxListTile), findsNothing);
      await fixture.tap(t, 'Связать с домом');
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      await t.enterText(find.byType(TextFormField), _reason);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await fixture.tap(t, 'Связать с домом');
      final write = api.requests.singleWhere((r) => r.method == 'POST');
      expect(write.uri.path, _route);
      expect(write.data, {'house_id': 11, 'revision': 8, 'reason': _reason});
      expect(write.extra[offlineNoStoreExtraKey], true);
      expect(write.extra[offlineSkipFallbackExtraKey], true);
      expect(write.extra[retrySkipExtraKey], true);
      expect(results, [true]);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'После объединения видна одна актуальная связь без повторной записи',
    (t) async {
      const address = 'г. Махачкала, ул. Камалова, 4 «а»';
      final api = await open(
        t,
        small: true,
        current: 12,
        result: {
          'id': 18,
          'address': address,
          'location_ids': [5],
          'merged_count': 1,
          'match_reason': 'Совпадают код ФИАС и полный адрес',
          'status': 'unknown',
        },
      );
      expect(find.text('Найден один дом'), findsOneWidget);
      expect(find.byTooltip('Вперёд на страницу'), findsNothing);
      expect(find.byTooltip('Назад на страницу'), findsNothing);
      expect(find.textContaining('УК назначают отдельно'), findsOneWidget);
      expect(find.textContaining('уже связан с вашей картой'), findsOneWidget);
      expect(
        find.textContaining('Совпадают код ФИАС и полный адрес'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Варианты адреса объединены. История УК сохранена.',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('Действующая УК в реестре не указана'),
        findsOneWidget,
      );
      await fixture.tap(t, address);
      expect(find.text('Проверить связь'), findsNothing);
      await fixture.tap(t, 'Снять связь');
      expect(find.textContaining('Дом № 18 останется'), findsOneWidget);
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Снять связь можно без допуска к публикации', (t) async {
    final api = await open(t, current: 11);
    await fixture.tap(t, 'Снять связь');
    await t.enterText(find.byType(TextFormField), _reason);
    await fixture.tap(t, 'Подтвердить снятие');
    expect(api.requests.singleWhere((r) => r.method == 'POST').data, {
      'house_id': null,
      'revision': 8,
      'reason': _reason,
    });
    expect(results, [true]);
  });
  testWidgets('Даже оператору нужна возможность менять карту', (t) async {
    final api = await open(t, allow: false, roles: fixture.operator);
    expect(api.calls, isEmpty);
    expect(results, [false]);
  });
  testWidgets('Офлайн нет отложенных изменений', (t) async {
    final api = await open(t, offline: true);
    expect(api.calls, isEmpty);
    expect(results, [false]);
  });
  testWidgets('Без публикации доступны только локальные связи', (t) async {
    await open(t, roles: ['admin']);
    expect(find.text('Добавить адрес в реестр'), findsNothing);
    await fixture.tap(t, fixture.house['address'] as String);
    expect(find.byType(CheckboxListTile), findsNothing);
  });
  testWidgets('Чужую территорию можно привязать, но не редактировать', (
    t,
  ) async {
    await open(t, roles: fixture.operator, areas: ['Каспийск']);
    await fixture.tap(t, fixture.house['address'] as String);
    expect(find.byType(CheckboxListTile), findsNothing);
  });
  testWidgets(
    'Создание адреса, затем локальная привязка и решение подтверждаются отдельно',
    (t) async {
      final api = await open(
        t,
        roles: ['admin', 'publish'],
        areas: ['Дербент'],
      );
      await fixture.tap(t, 'Добавить адрес в реестр');
      expect(find.text('Администрация'), findsOneWidget);
      expect(find.text('Дербент'), findsOneWidget);
      expect(find.textContaining('Только местное'), findsNothing);
      expect(
        t
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        isEmpty,
      );
      await t.enterText(find.byType(TextFormField).first, _addr);
      await t.enterText(
        find.byType(TextFormField).last,
        'Сверено по постановлению',
      );
      await fixture.tap(t, 'Проверить адрес');
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      await fixture.tap(t, 'Опубликовать');
      final creation = api.requests.singleWhere((r) => r.method == 'POST');
      expect(creation.uri.path, '$_prefix/houses');
      expect(creation.data, {
        'address': _addr,
        'territory': 'Дербент',
        'source': 'admin',
        'revision': 8,
        'grant_version': 3,
        'reason': 'Сверено по постановлению',
      });
      expect(find.textContaining('Адрес опубликован'), findsOneWidget);
      expect(results, isEmpty);
      await t.enterText(find.byType(TextFormField), _reason);
      await fixture.tap(t, 'Открыть решение об управлении после привязки');
      await fixture.tap(t, 'Связать с домом');
      expect(api.requests.singleWhere((r) => r.uri.path == _route).data, {
        'house_id': 15,
        'revision': 9,
        'reason': _reason,
      });
      expect(find.text('Проверить'), findsOneWidget);
      await fixture.tap(t, 'Отмена');
      await t.pageBack();
      await t.pumpAndSettle();
      expect(results, [true]);
    },
  );
  testWidgets('Сессия изменена до подтверждения нового адреса', (t) async {
    final api = await open(t, roles: fixture.operator);
    await fixture.tap(t, 'Добавить адрес в реестр');
    final scope = ProviderScope.containerOf(t.element(find.byType(Dialog)));
    api.on(
      'GET',
      '$_prefix/me',
      (_) => const FakeReply(200, {
        'can_write': false,
        'actions': [],
        'version': 4,
      }),
    );
    scope.invalidate(registryAccessProvider);
    await t.pumpAndSettle();
    expect(find.text('Связь недоступна'), findsOneWidget);
    await fixture.tap(t, 'Закрыть');
    expect(results, [false]);
    expect(api.calls.where((v) => v.startsWith('POST')), isEmpty);
  });
  testWidgets('409 требует повторно выбрать адрес', (t) async {
    final api = await open(t);
    api.on('POST', _route, (_) => const FakeReply(409));
    await fixture.tap(t, fixture.house['address'] as String);
    await t.enterText(find.byType(TextFormField), _reason);
    await fixture.tap(t, 'Связать с домом');
    expect(find.textContaining('Повторите поиск'), findsOneWidget);
    expect(api.calls.where((v) => v.startsWith('POST')), hasLength(1));
    expect(results, isEmpty);
  });
}
