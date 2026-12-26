import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/management_registry_screen.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';

import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';

const prefix = fixture.prefix;
const homes = '$prefix/houses';

Future<void> guide(WidgetTester t) async {
  final label = find.text('Как пользоваться');
  await t.tap(
    label.evaluate().isNotEmpty ? label : find.byTooltip('Как пользоваться'),
  );
  await t.pumpAndSettle();
  expect(find.text('Что вы хотите сделать?'), findsOneWidget);
}

void main() {
  testWidgets(
    'Город сохраняется при смене вкладки, очистке фильтров и поиске с карты',
    (t) async {
      final api = fixture.fixture(roles: fixture.operator)
        ..on(
          'GET',
          '$prefix/version',
          (_) => const FakeReply(200, {
            'revision': 8,
            'territory_options': [
              {'name': 'Дербент', 'kind': 'city', 'count': 100},
              {'name': 'Каспийск', 'kind': 'city', 'count': 80},
            ],
          }),
        )
        ..on(
          'GET',
          homes,
          (_) => const FakeReply(200, {
            'total': 100,
            'items': [fixture.house],
          }),
        );
      await fixture.mount(t, api, width: 715);
      await t.tap(find.byTooltip('Вперёд на страницу'));
      await t.pumpAndSettle();
      await fixture.tap(t, 'Все города');
      await fixture.tap(t, 'Дербент');
      Map<String, dynamic> params(String route) => api.requests
          .lastWhere((r) => r.uri.path == '$prefix/$route')
          .queryParameters;
      expect(params('houses')['offset'], 0);
      expect(params('houses')['territory'], 'Дербент');
      await fixture.tap(t, 'Организации');
      expect(params('organizations')['territory'], 'Дербент');
      await fixture.tap(t, 'Загрузки');
      expect(params('imports').containsKey('territory'), isFalse);
      await fixture.tap(t, 'Дома');
      await fixture.tap(t, 'Моя карта');
      await t.tap(find.byTooltip('Фильтры'));
      await t.pumpAndSettle();
      await fixture.tap(t, 'Сбросить');
      expect(params('houses')['territory'], 'Дербент');
      expect(params('houses').containsKey('mine'), isFalse);
      await guide(t);
      await fixture.tap(t, 'Показать дома моей карты');
      expect(params('houses')['mine'], true);
      expect(params('houses')['territory'], 'Дербент');
      await t.tap(find.byKey(const ValueKey('registry-city')));
      await t.pumpAndSettle();
      await fixture.tap(t, 'Каспийск');
      expect(params('houses')['territory'], 'Каспийск');
      expect(params('houses')['mine'], true);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
    },
  );

  testWidgets(
    'Пустой городской список позволяет изменить город, отмена сохраняет выбор',
    (t) async {
      final api = fixture.fixture()
        ..on(
          'GET',
          '$prefix/version',
          (_) => const FakeReply(200, {
            'revision': 8,
            'territory_options': [
              {'name': 'Дербент', 'kind': 'city', 'count': 1},
            ],
          }),
        )
        ..on(
          'GET',
          homes,
          (r) => r.queryParameters.containsKey('territory')
              ? const FakeReply(200, {'total': 0, 'items': []})
              : FakeReply(200, fixture.page(fixture.house)),
        );
      await fixture.mount(t, api, width: 390);
      await fixture.tap(t, 'Все города');
      await fixture.tap(t, 'Дербент');
      await fixture.tap(t, 'Выбрать другой город');
      await t.tap(find.byType(CloseButton).last);
      await t.pumpAndSettle();
      expect(find.text('Дербент'), findsOneWidget);
      await fixture.tap(t, 'Выбрать другой город');
      await fixture.tap(t, 'Все города');
      expect(find.text('ул. Лазурная, 14'), findsOneWidget);
    },
  );

  testWidgets(
    'Читатель без карты видит только доступные задачи и может найти УК',
    (t) async {
      final api = fixture.fixture();
      await fixture.mount(t, api, width: 390, readHouses: false);
      expect(find.textContaining('Только чтение'), findsOneWidget);
      expect(find.text('Моя карта'), findsNothing);
      await guide(t);
      for (final name in [
        'Показать дома моей карты',
        'Сравнить УК с ГИС ЖКХ',
        'Загрузить реестр или продолжить сверку',
        'Разобрать вопросы по реестру',
      ]) {
        expect(find.text(name), findsNothing);
      }
      await fixture.tap(t, 'Посмотреть дома компании');
      expect(find.byTooltip('Добавить УО'), findsNothing);
      expect(
        t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
        isTrue,
      );
      await t.enterText(find.byType(TextField), 'Учебная');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      expect(
        api.requests
            .lastWhere((r) => r.uri.path == '$prefix/organizations')
            .queryParameters['q'],
        'Учебная',
      );
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
    },
  );

  testWidgets(
    'С карты можно расширить поиск на всю республику, сохранив запрос',
    (t) async {
      final api = fixture.fixture()
        ..on(
          'GET',
          homes,
          (r) => r.queryParameters['mine'] == true
              ? const FakeReply(200, {'items': [], 'total': 0})
              : FakeReply(200, fixture.page(fixture.house)),
        );
      await fixture.mount(t, api, width: 390);
      await guide(t);
      await fixture.tap(t, 'Показать дома моей карты');
      expect(find.text('Вся республика'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'Лазурная');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      final selected = api.requests.lastWhere((r) => r.uri.path == homes);
      expect(selected.queryParameters['mine'], true);
      expect(selected.queryParameters['q'], 'Лазурная');
      await fixture.tap(t, 'Вся республика');
      final all = api.requests.lastWhere((r) => r.uri.path == homes);
      expect(all.queryParameters.containsKey('mine'), isFalse);
      expect(all.queryParameters['q'], 'Лазурная');
      expect(find.text('ул. Лазурная, 14'), findsOneWidget);
      await fixture.tap(t, 'Моя карта');
      expect(find.text('Вся республика'), findsOneWidget);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
    },
  );

  testWidgets('Поиск без результатов сбрасывается одной кнопкой', (t) async {
    final api = fixture.fixture()
      ..on(
        'GET',
        homes,
        (r) => r.queryParameters.containsKey('q')
            ? const FakeReply(200, {'items': [], 'total': 0})
            : FakeReply(200, fixture.page(fixture.house)),
      );
    await fixture.mount(t, api, width: 320);
    await t.enterText(find.byType(TextField), 'Другая улица');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await fixture.tap(t, 'Сбросить поиск и фильтры');
    expect(find.text('Другая улица'), findsNothing);
    expect(find.text('ул. Лазурная, 14'), findsOneWidget);
  });

  testWidgets(
    'Подсказка переводит оператора к журналу, сама ничего не публикует',
    (t) async {
      final api = fixture.fixture(roles: fixture.operator);
      await fixture.mount(t, api);
      await guide(t);
      expect(find.textContaining('суперадминистратор'), findsOneWidget);
      await fixture.tap(t, 'Загрузить реестр или продолжить сверку');
      expect(find.text('Загрузить файл'), findsOneWidget);
      expect(find.text('Пример.xlsx'), findsWidgets);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
    },
  );

  testWidgets(
    'Отзыв права при открытой подсказке закрывает действия оператора',
    (t) async {
      final api = fixture.fixture(roles: fixture.operator);
      await fixture.mount(t, api, width: 390);
      final scope = ProviderScope.containerOf(
        t.element(find.byType(ManagementRegistryScreen)),
      );
      await guide(t);
      expect(
        find.text('Загрузить реестр или продолжить сверку'),
        findsOneWidget,
      );
      api.on(
        'GET',
        '$prefix/me',
        (_) => const FakeReply(200, {
          'can_write': false,
          'actions': [],
          'territories': [],
          'version': 4,
        }),
      );
      scope.invalidate(registryAccessProvider);
      await t.pumpAndSettle();
      expect(find.text('Загрузить реестр или продолжить сверку'), findsNothing);
      expect(find.text('Загрузки'), findsNothing);
      expect(api.requests.any((r) => r.uri.path == '$prefix/imports'), isFalse);
    },
  );

  testWidgets('Переход по номеру проверяет диапазон и сохраняет карту', (
    t,
  ) async {
    final api = fixture.fixture()
      ..on(
        'GET',
        homes,
        (r) => const FakeReply(200, {
          'items': [fixture.house],
          'total': 5147,
        }),
      );
    await fixture.mount(t, api, width: 320);
    await fixture.tap(t, 'Моя карта');
    await t.tap(find.byTooltip('Перейти на страницу'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), '130');
    await fixture.tap(t, 'Перейти');
    expect(find.text('Введите число от 1 до 129'), findsOneWidget);
    await t.enterText(find.byType(TextFormField), '129');
    await fixture.tap(t, 'Перейти');
    final last = api.requests.lastWhere((r) => r.uri.path == homes);
    expect(last.queryParameters['mine'], true);
    expect(last.queryParameters['offset'], 5120);
    expect(find.text('5121–5147 из 5147'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
