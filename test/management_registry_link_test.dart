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
    bool noSuggestions = false,
    bool assignAfterLink = false,
  }) async {
    results = [];
    final api = fixture.fixture(roles: roles, areas: areas)
      ..on(
        'GET',
        '$_prefix/houses',
        (request) =>
            noSuggestions && request.queryParameters['location_id'] != null
            ? const FakeReply(200, {'items': [], 'total': 0, 'revision': 8})
            : FakeReply(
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
                    await chooseRegistryLink(
                      context,
                      ref,
                      location,
                      current,
                      assignAfterLink: assignAfterLink,
                    ),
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
      expect(api.requests.last.queryParameters['link_from'], 5);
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
      expect(api.requests.last.queryParameters['link_from'], 5);
      expect(
        api.requests.last.queryParameters.containsKey('location_id'),
        isFalse,
      );
      await fixture.tap(t, fixture.house['address'] as String);
      expect(find.byType(CheckboxListTile), findsNothing);
      await fixture.tap(t, 'Связать дом');
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      await t.enterText(find.byType(TextFormField), _reason);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await fixture.tap(t, 'Связать дом');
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
  testWidgets(
    'Назначение уже есть. Подтверждение адреса не открывает новое решение',
    (t) async {
      final api = await open(
        t,
        roles: fixture.operator,
        assignAfterLink: true,
        small: true,
      );
      await fixture.tap(t, fixture.house['address'] as String);
      expect(find.text('На карте после привязки'), findsOneWidget);
      expect(find.text('Учебная УК'), findsOneWidget);
      expect(find.text('Лицензия № Л-100 от 10.03.2026'), findsOneWidget);
      expect(find.text('Управляет с 17.03.2026'), findsOneWidget);
      expect(
        find.textContaining('Новое назначение не требуется'),
        findsOneWidget,
      );
      expect(find.byType(CheckboxListTile), findsNothing);
      await fixture.tap(t, 'Подтверждаю, что это один дом');
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      await fixture.tap(t, 'Связать дом');
      final post = api.requests.singleWhere((r) => r.method == 'POST');
      expect(post.uri.path, _route);
      expect(post.data['reason'], contains('один и тот же дом'));
      expect(results, [true]);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Из пустых подсказок в общий поиск. При разных ФИАС можно только открыть найденный дом',
    (t) async {
      const street = 'Красноярская';
      const registryAddress = 'г. Махачкала, мкр. Оазис, ул. Красноярская, 37';
      const reason =
          'Разные коды ФИАС. К этому дому уже привязана другая карточка.';
      final api = await open(
        t,
        roles: fixture.operator,
        small: true,
        noSuggestions: true,
        result: {
          ...fixture.house,
          'address': registryAddress,
          'location_ids': [6],
          'linked_location_id': 6,
          'linked_gis_number': 'Xyx06488',
          'link_blocked_reason': reason,
        },
      );
      expect(find.text('Похожих адресов не найдено'), findsOneWidget);
      await fixture.tap(t, 'Искать по всем домам');
      await t.enterText(find.byType(TextField), street);
      await t.pump(const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      expect(api.requests.last.queryParameters['q'], street);
      expect(api.requests.last.queryParameters['link_from'], 5);
      expect(
        api.requests.last.queryParameters.containsKey('location_id'),
        isFalse,
      );
      expect(find.text(reason), findsOneWidget);
      expect(find.textContaining('Xyx06488'), findsOneWidget);
      expect(find.text('Добавить адрес в реестр'), findsNothing);
      await fixture.tap(t, registryAddress);
      expect(find.text('Проверить связь'), findsNothing);
      expect(find.text('Связать дом'), findsNothing);
      await fixture.tap(t, 'Открыть привязанный дом');
      expect(api.calls, contains('GET $_prefix/houses/11'));
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'При разных кодах только явный выбор «Это один дом» отправляет подтверждение',
    (t) async {
      const reason =
          'Коды ФИАС разные. Дом уже привязан к карточке ГИС № Xyx06488.';
      final api = await open(
        t,
        small: true,
        result: {
          ...fixture.house,
          'address': 'г. Махачкала, мкр. Оазис, ул. Красноярская, 37',
          'location_ids': [6],
          'linked_location_id': 6,
          'linked_gis_number': 'Xyx06488',
          'link_blocked_reason': reason,
          'can_confirm_same_house': true,
          'merged_count': 1,
        },
      );
      expect(find.text('Привязка недоступна'), findsNothing);
      expect(find.textContaining('Варианты адреса объединены'), findsNothing);
      await fixture.tap(t, 'Это один дом');
      expect(find.textContaining('Варианты адреса объединены'), findsNothing);
      expect(find.text(reason), findsOneWidget);
      expect(find.textContaining('сохранятся обе карточки'), findsOneWidget);
      expect(find.textContaining('Снять связь'), findsOneWidget);
      expect(find.text('Учебная УК'), findsOneWidget);
      expect(
        t.widget<TextFormField>(find.byType(TextFormField)).controller!.text,
        contains('одному дому'),
      );
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      const edited =
          'Подтверждаю один дом на ул. Красноярской, 37. В одном адресе пропущен микрорайон Оазис.';
      await t.enterText(find.byType(TextFormField), edited);
      await fixture.tap(t, 'Связать дом');
      final post = api.requests.singleWhere((r) => r.method == 'POST');
      expect(post.uri.path, _route);
      expect(post.data, {
        'revision': 8,
        'house_id': 11,
        'reason': edited,
        'confirm_same_house': true,
      });
      expect(results, [true]);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Сервер отклонил ручное подтверждение. Видны причина и введённое пояснение',
    (t) async {
      final api = await open(
        t,
        result: {
          ...fixture.house,
          'location_ids': [6],
          'linked_location_id': 6,
          'link_blocked_reason': 'Коды ФИАС разные.',
          'can_confirm_same_house': true,
        },
      );
      const message = 'Проверьте номер дома и литеру.';
      api.on('POST', _route, (_) => const FakeReply(422, {'detail': message}));
      await fixture.tap(t, 'Это один дом');
      await fixture.tap(t, 'Связать дом');
      expect(find.text(message), findsOneWidget);
      expect(
        t.widget<TextFormField>(find.byType(TextFormField)).controller!.text,
        contains('одному дому'),
      );
      expect(results, isEmpty);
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
  testWidgets('Подсказка при первой связи и причина отказа сервера', (t) async {
    final api = await open(t);
    const detail = 'Дом уже привязан вручную к другой карточке.';
    api.on('POST', _route, (_) => const FakeReply(409, {'detail': detail}));
    await fixture.tap(t, fixture.house['address'] as String);
    expect(find.text('Что вы проверили'), findsOneWidget);
    expect(
      find.text('Например, сверены улица, номер и корпус.'),
      findsOneWidget,
    );
    await fixture.tap(t, 'Связать дом');
    expect(find.text('Заполните поле'), findsOneWidget);
    expect(api.calls.where((v) => v.startsWith('POST')), isEmpty);
    await t.enterText(find.byType(TextFormField), _reason);
    await fixture.tap(t, 'Связать дом');
    expect(find.text(detail), findsOneWidget);
    expect(find.textContaining('Повторите поиск'), findsNothing);
    expect(results, isEmpty);
  });
  testWidgets('409 требует повторно выбрать адрес', (t) async {
    final api = await open(t);
    api.on('POST', _route, (_) => const FakeReply(409));
    await fixture.tap(t, fixture.house['address'] as String);
    await t.enterText(find.byType(TextFormField), _reason);
    await fixture.tap(t, 'Связать дом');
    expect(find.textContaining('Повторите поиск'), findsOneWidget);
    expect(api.calls.where((v) => v.startsWith('POST')), hasLength(1));
    expect(results, isEmpty);
  });
}
