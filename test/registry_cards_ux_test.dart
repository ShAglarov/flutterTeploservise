import 'package:flutter_test/flutter_test.dart';

import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';

const _prefix = fixture.prefix;
const _address = 'Улица Примерная, дом 18';

FakeAdapter _house(
  Map<String, dynamic> fields, {
  List<String> roles = const [],
}) {
  final house = {
    'id': 11,
    'address': _address,
    'territory': 'Дербент',
    'revision': 8,
    'location_ids': [5],
    ...fields,
  };
  return fixture.fixture(roles: roles)
    ..on('GET', '$_prefix/houses', (_) => FakeReply(200, fixture.page(house)))
    ..on('GET', '$_prefix/houses/11', (_) => FakeReply(200, house));
}

void main() {
  testWidgets(
    'Вкладки остаются видимыми в середине списка, история сгруппирована по версии',
    (t) async {
      final company = {
        ...fixture.company,
        'history': [
          for (var i = 1; i <= 11; i++)
            {
              'revision': 8,
              'description': 'Управление домом',
              'house_id': i,
              'address': 'Улица Садовая, ${i.toString().padLeft(2, '0')}',
              'period_status': 'current',
              'basis': 'competition',
              'created_at': '2026-03-01',
              'source': 'admin',
            },
        ],
        'counts': {'total': 12, 'competition': 12, 'mine': 1},
      };
      final api = fixture.fixture()
        ..on('GET', '$_prefix/organizations/7', (_) => FakeReply(200, company))
        ..on(
          'GET',
          '$_prefix/houses',
          (_) => FakeReply(200, {
            'total': 12,
            'items': [
              for (var i = 1; i <= 12; i++)
                {
                  ...fixture.house,
                  'id': i,
                  'address': 'Улица Садовая, $i',
                  'location_ids': [if (i == 1) 3],
                  'basis': 'competition',
                },
            ],
          }),
        );
      await fixture.mount(t, api, width: 390);
      await fixture.tap(t, 'Организации');
      await fixture.tap(t, 'Учебная УК');
      expect(find.text('12 домов · 1 на моей карте'), findsOneWidget);
      expect(find.text('На моей карте'), findsOneWidget);
      expect(find.text('Не связан с картой'), findsNWidgets(11));
      await fixture.tap(t, 'По всей республике');
      expect(
        find.textContaining('Сверка с ГИС ЖКХ проводится отдельно'),
        findsOneWidget,
      );
      await fixture.tap(t, 'По всей республике');
      await t.drag(find.text('Улица Садовая, 1'), const Offset(0, -510));
      await t.pumpAndSettle();
      expect(find.text('Учебная УК').hitTestable(), findsNothing);
      for (final section in ['Дома', 'Лицензии', 'Реквизиты', 'История']) {
        expect(find.text(section).hitTestable(), findsOneWidget);
      }
      await t.tap(find.text('История'));
      await t.pumpAndSettle();
      expect(find.text('Управление домом'), findsNothing);
      expect(find.text('Что изменилось в реестре'), findsNothing);
      expect(find.text('Все · 11'), findsOneWidget);
      expect(find.text('Управляет'), findsNWidgets(10));
      final next = find.byTooltip('Вперёд на страницу');
      await t.ensureVisible(next);
      await t.pumpAndSettle();
      await t.tap(next);
      await t.pumpAndSettle();
      expect(find.text('Улица Садовая, 11'), findsOneWidget);
      expect(find.textContaining('Карточка дома №'), findsNothing);
      expect(find.text('Управляет'), findsOneWidget);
      await fixture.tap(t, 'Обновления реестра');
      expect(find.text('Что изменилось в реестре'), findsOneWidget);
      await fixture.tap(t, 'Изменения по домам · 11');
      expect(find.text('Улица Садовая, 01'), findsOneWidget);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Будущий период отделён от назначения на дату просмотра', (
    t,
  ) async {
    final api = _house({
      'status': 'unknown',
      'future': true,
      'selected_period': {
        'company_name': 'Будущая УК',
        'basis': 'competition',
        'start': '2030-07-14',
      },
    });
    await fixture.mount(t, api, width: 320, readHouses: false);
    expect(find.text('Нет подтверждения'), findsOneWidget);
    expect(find.text('Есть будущее назначение'), findsOneWidget);
    expect(
      find.textContaining('Период по фильтру · Будущая УК'),
      findsOneWidget,
    );
    expect(find.text('На карте'), findsNothing);
    expect(find.byTooltip('Открыть карточку дома'), findsOneWidget);
    await fixture.tap(t, _address);
    expect(find.textContaining('Начало будущего управления'), findsOneWidget);
    expect(find.text('Подтверждено'), findsNothing);
    expect(find.byTooltip('Открыть карточку организации'), findsNothing);
    expect(find.text('Изменить управление'), findsNothing);
    expect(find.text('Моя карта'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Спор двух УК не превращает выбранный документ в назначение', (
    t,
  ) async {
    final api = _house({
      'status': 'conflict',
      'selected_period': {
        'company_name': 'Один из претендентов',
        'basis': 'temporary_order',
      },
    }, roles: fixture.operator);
    await fixture.mount(t, api);
    expect(find.text('В источниках указаны разные УК'), findsOneWidget);
    expect(find.textContaining('разные УК на один период'), findsOneWidget);
    expect(find.textContaining('Один из претендентов'), findsNothing);
    expect(find.text('Подтверждено'), findsNothing);
    expect(find.byTooltip('Открыть карточку организации'), findsNothing);
    expect(find.text('Разобрать расхождение'), findsOneWidget);
    expect(api.requests.every((r) => r.method == 'GET'), isTrue);
  });

  testWidgets(
    'При споре оснований известна УК, редактирование требует куратора',
    (t) async {
      final api = _house(
        {
          'status': 'basis_review',
          'company_id': 7,
          'company_name': 'Учебная УК',
          'in_registry': true,
        },
        roles: ['admin', 'publish'],
      );
      await fixture.mount(t, api, width: 320);
      expect(find.text('Основание уточняется'), findsOneWidget);
      expect(find.text('Есть в реестре'), findsOneWidget);
      expect(find.text('Подтверждено'), findsNothing);
      await fixture.tap(t, _address);
      expect(find.textContaining('одну УК и разные основания'), findsOneWidget);
      expect(find.text('Изменить управление'), findsNothing);
      expect(find.byTooltip('Открыть карточку организации'), findsOneWidget);
      await fixture.tap(t, 'Учебная УК');
      expect(find.text('Дома в управлении'), findsOneWidget);
      await fixture.tap(t, 'Реквизиты');
      expect(find.text('Изменить реквизиты'), findsNothing);
      expect(find.byTooltip('Изменить реквизиты'), findsNothing);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Обновление источника не снимает подтверждение автоматически', (
    t,
  ) async {
    final api = _house({...fixture.house, 'missing': true});
    await fixture.mount(t, api, width: 390);
    expect(find.text('Нет повторного подтверждения'), findsOneWidget);
    expect(find.text('Подтверждено'), findsOneWidget);
    expect(find.text('Реестр лицензий'), findsOneWidget);
    expect(find.text('На карте'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Период прежней УК и результат отбора отделены от действующих домов',
    (t) async {
      final api = fixture.fixture()
        ..on(
          'GET',
          '$_prefix/organizations/7',
          (_) => FakeReply(200, {
            ...fixture.company,
            'counts': {'total': 14},
          }),
        )
        ..on('GET', '$_prefix/houses', (request) {
          final excluded = request.queryParameters['status'] == 'excluded';
          return FakeReply(
            200,
            fixture.page(
              !excluded
                  ? fixture.house
                  : {
                      ...fixture.house,
                      'company_id': 9,
                      'company_name': 'Текущая УК',
                      'selected_period': {
                        'company_id': 7,
                        'basis': 'competition',
                        'start': '2024-01-01',
                        'end': '2026-03-17',
                      },
                    },
            ),
          );
        });
      await fixture.mount(t, api);
      await fixture.tap(t, 'Организации');
      await fixture.openCompanyHouseFilters(t);
      await fixture.tap(t, 'Действующие дома');
      await fixture.tap(t, 'Исключённые дома');
      expect(find.text('По всей республике'), findsOneWidget);
      expect(find.text('14 домов'), findsOneWidget);
      expect(find.text('Все города · 1 дом'), findsOneWidget);
      expect(find.text('Завершённое управление'), findsOneWidget);
      expect(find.text('с 01.01.2024 по 16.03.2026'), findsOneWidget);
      expect(
        find.text('На дату просмотра — Текущая УК · Реестр лицензий'),
        findsOneWidget,
      );
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'На телефоне сначала показаны дома, даже если у организации 8 лицензий',
    (t) async {
      final company = {
        ...fixture.company,
        'licenses': [
          for (int i = 1; i <= 8; i++)
            {'number': 'Л-$i', 'status': 'Без отметки о прекращении'},
        ],
        'counts': {'total': 4, 'mine': 1, 'competition': 3, 'basis_review': 1},
      };
      final api = fixture.fixture()
        ..on(
          'GET',
          '$_prefix/organizations',
          (_) => FakeReply(200, fixture.page(company)),
        )
        ..on('GET', '$_prefix/organizations/7', (_) => FakeReply(200, company));
      await fixture.mount(t, api, width: 320, readHouses: false);
      await fixture.tap(t, 'Организации');
      expect(find.text('Домов · 4'), findsOneWidget);
      expect(find.text('Основание уточняется · 1'), findsOneWidget);
      expect(find.text('На карте · 1'), findsNothing);
      await fixture.tap(t, 'Учебная УК');
      expect(find.text('Дома в управлении').hitTestable(), findsOneWidget);
      expect(find.text('№ Л-1'), findsNothing);
      expect(find.text('На моей карте'), findsNothing);
      await fixture.tap(t, 'Лицензии');
      expect(find.text('Лицензии организации · 8'), findsOneWidget);
      expect(find.text('№ Л-8'), findsOneWidget);
      expect(find.text('Дома в управлении').hitTestable(), findsNothing);
      await fixture.tap(t, 'Дома');
      expect(find.text('Дома в управлении').hitTestable(), findsOneWidget);
      expect(find.text('Действующие дома'), findsNothing);
      await fixture.tap(t, fixture.house['address'] as String);
      expect(find.text(fixture.note), findsOneWidget);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    },
  );
}
