import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/management_registry_screen.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';

import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';

const prefix = fixture.prefix;

Future<void> tap(WidgetTester t, String label) => fixture.tap(t, label);

void main() {
  testWidgets(
    'Передача другой УО требует отдельного акта о прекращении и новой версии',
    (t) async {
      final today = DateTime.now()
          .toUtc()
          .add(const Duration(hours: 3))
          .toIso8601String()
          .substring(0, 10);
      final original = {
        ...fixture.house,
        'fact_key': 'gji:old',
        'source': 'gji',
        'can_correct': false,
        'issuer': 'Прежний орган',
        'document_date': '2000-01-01',
        'document_url': 'https://gji.example.org/old',
        'start': '2000-01-01',
        'end': null,
      };
      const issue = {
        'id': 42,
        'source': 'gji',
        'house_id': 11,
        'message': 'Проверить передачу',
        'territory': 'Дербент',
        'details': {'overlap': true},
      };
      const next = {'id': 8, 'name': 'Новая УК', 'inn': '0000000001'};
      const actUrl = 'https://gji.example.org/end';
      final act = {
        'number': 'П-17',
        'issuer': 'ГЖИ',
        'document_date': today,
        'document_url': actUrl,
      };
      RegistryData row = {
        ...original,
        'history': [original],
        'issues': [issue],
      };
      final after = {
        ...fixture.house,
        'revision': 9,
        'status': 'unknown',
        'in_registry': false,
        'company_id': null,
        'company_name': null,
        'basis': null,
        'start': null,
        'end': null,
        'number': null,
        'document_date': null,
        'note': null,
        'issues': [],
        'history': [
          {...original, 'termination': act, 'end': today},
        ],
      };
      final api = fixture.fixture(roles: fixture.operator)
        ..on('GET', '$prefix/houses/11', (_) => FakeReply(200, row))
        ..on(
          'GET',
          '$prefix/issues',
          (_) => FakeReply(200, fixture.page(issue)),
        )
        ..on(
          'GET',
          '$prefix/organizations',
          (_) => FakeReply(200, fixture.page(next)),
        )
        ..on(
          'GET',
          '$prefix/version',
          (_) => FakeReply(200, {'revision': row['revision']}),
        )
        ..on('POST', '$prefix/houses/11/decisions', (r) {
          final decision = r.data['action'] == 'terminate'
              ? after
              : {
                  ...after,
                  'company_id': 8,
                  'company_name': next['name'],
                  'basis': 'competition',
                  'number': 'К-8',
                  'revision': 10,
                };
          if (r.data['preview'] == true) {
            return FakeReply(200, {
              ...decision,
              'revision': row['revision'],
              'preview': true,
            });
          }
          row = decision;
          return FakeReply(200, row);
        });
      final writes = api.requests.where((r) => r.method == 'POST');
      await fixture.mount(t, api);
      await t.tap(find.text('На проверке').first);
      await t.pumpAndSettle();
      await tap(t, 'Открыть дом');
      await tap(t, 'Изменить управление');
      expect(find.text('Решение по вопросу № 42'), findsOneWidget);
      await tap(t, 'Назначить управление');
      await tap(t, 'Сменить УО');
      await tap(t, 'Выбрать УО по названию или ИНН');
      await tap(t, 'Новая УК');
      expect(find.textContaining('Сроки пересекаются'), findsOneWidget);
      expect(find.text('Документ о прекращении'), findsNothing);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Проверить'),
            )
            .onPressed,
        isNull,
      );
      await tap(t, 'Оформить прекращение');
      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(4));
      expect(
        t
            .widgetList<TextFormField>(fields)
            .every((f) => f.controller!.text.isEmpty),
        isTrue,
      );
      await tap(t, 'Проверить');
      expect(writes, isEmpty);
      await t.enterText(fields.first, 'П-17');
      await t.enterText(fields.at(1), 'ГЖИ');
      await t.enterText(fields.at(2), actUrl);
      await t.enterText(fields.last, 'Внесено исключение дома');
      await tap(t, 'Дата акта о прекращении');
      await tap(t, 'OK');
      await tap(t, 'Первый день без управления');
      await tap(t, 'OK');
      await tap(t, 'Проверить');
      expect(find.text('Акт о прекращении'), findsWidgets);
      expect(
        find.textContaining('потребуется отдельное решение'),
        findsOneWidget,
      );
      expect(writes.single.data, {
        'preview': true,
        'action': 'terminate',
        'revision': 8,
        'grant_version': 3,
        'target_key': 'gji:old',
        'company_id': 7,
        'basis': 'license_registry',
        'start': today,
        ...act,
        'reason': 'Внесено исключение дома',
      });
      await tap(t, 'Опубликовать прекращение');
      expect(writes, hasLength(2));
      expect({...writes.last.data as Map, 'preview': true}, writes.first.data);
      expect(find.textContaining('№ П-17'), findsWidgets);
      await tap(t, 'Изменить управление');
      await tap(t, 'Выбрать УО по названию или ИНН');
      await tap(t, 'Новая УК');
      expect(find.textContaining('Сроки пересекаются'), findsNothing);
      await t.enterText(fields.first, 'К-8');
      await t.enterText(fields.at(1), 'Администрация города');
      await t.enterText(fields.last, 'Протокол о результатах конкурса');
      await tap(t, 'Дата документа');
      await tap(t, 'OK');
      await tap(t, 'Проверить');
      await tap(t, 'Опубликовать');
      expect(writes, hasLength(4));
      expect(writes.last.data, {
        'action': 'assign',
        'revision': 9,
        'grant_version': 3,
        'company_id': 8,
        'basis': 'competition',
        'number': 'К-8',
        'issuer': 'Администрация города',
        'document_date': today,
        'start': today,
        'reason': 'Протокол о результатах конкурса',
      });
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Администрация без допуска ГЖИ не завершает чужую лицензию', (
    t,
  ) async {
    final fact = {
      ...fixture.house,
      'fact_key': 'one',
      'end': null,
      'start': '2000-01-01',
    };
    final api = fixture.fixture(roles: ['admin', 'publish', 'curate'])
      ..on(
        'GET',
        '$prefix/houses/11',
        (_) => FakeReply(200, {
          ...fact,
          'history': [fact],
        }),
      );
    await fixture.mount(t, api, houseId: 11, edit: true, width: 390);
    await tap(t, 'Назначить управление');
    await tap(t, 'Сменить УО');
    expect(find.textContaining('с допуском к источнику «ГЖИ»'), findsOneWidget);
    expect(find.text('Оформить прекращение'), findsNothing);
    expect(find.text('Документ о прекращении'), findsNothing);
    expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Повтор включения ГЖИ не требует второй выписки, исправление номера требует HTTPS',
    (t) async {
      final fact = {...fixture.house, 'fact_key': 'one', 'source': 'gji'};
      final api = fixture.fixture(roles: fixture.operator)
        ..on(
          'GET',
          '$prefix/houses/11',
          (_) => FakeReply(200, {
            ...fact,
            'history': [fact],
          }),
        );
      await fixture.mount(t, api, houseId: 11, edit: true);
      final writes = api.requests.where((r) => r.method == 'POST');
      final fields = find.byType(TextFormField);
      expect(find.textContaining('уже подтверждено'), findsOneWidget);
      await t.enterText(fields.last, 'Период подтверждён');
      await tap(t, 'Проверить');
      expect(writes.single.data['preview'], true);
      expect(writes.single.data.containsKey('document_url'), isFalse);
      await tap(t, 'Назад');
      await tap(t, 'Назначить управление');
      await tap(t, 'Исправить ошибку');
      await t.enterText(fields.first, 'Л-110');
      await t.enterText(fields.last, 'Опечатка в номере');
      await tap(t, 'Проверить');
      expect(find.textContaining('Приложите ссылку HTTPS'), findsOneWidget);
      await t.enterText(fields.at(1), 'http://gji.example.org/extract');
      await tap(t, 'Проверить');
      expect(find.textContaining('Укажите ссылку HTTPS'), findsOneWidget);
      expect(writes, hasLength(1));
      await t.enterText(fields.at(1), fixture.extractUrl);
      await tap(t, 'Проверить');
      expect(writes, hasLength(2));
      expect(writes.last.data['action'], 'correct');
      expect(writes.last.data['document_url'], fixture.extractUrl);
      expect(writes.last.data['target_key'], 'one');
    },
  );

  testWidgets('Обращение читателя отправляет только текст, дом и версию', (
    t,
  ) async {
    final api = fixture.fixture()
      ..on(
        'POST',
        '$prefix/houses/11/feedback',
        (_) => const FakeReply(200, {'id': 9, 'status': 'open'}),
      );
    await fixture.mount(t, api, houseId: 11, width: 390);
    expect(find.text('Изменить управление'), findsNothing);
    await tap(t, 'Сообщить об ошибке');
    await tap(t, 'Отправить куратору');
    expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
    await t.enterText(
      find.byType(TextFormField).last,
      '  Проверьте номер лицензии.  ',
    );
    await tap(t, 'Отправить куратору');
    final message = api.requests.singleWhere((r) => r.method == 'POST');
    expect(message.uri.path, '$prefix/houses/11/feedback');
    expect(message.data, {
      'revision': 8,
      'message': 'Проверьте номер лицензии.',
    });
    expect(find.text('Обращение направлено куратору.'), findsOneWidget);
  });

  testWidgets(
    'Срок одного решения продлевается с первоначальными реквизитами',
    (t) async {
      final fact = {
        ...fixture.house,
        'end': '2026-03-22',
        'fact_key': 'one',
        'issuer': 'ГЖИ',
        'can_correct': true,
      };
      final row = {
        ...fact,
        'history': [fact],
      };
      final api = fixture.fixture(roles: fixture.operator)
        ..on('GET', '$prefix/houses/11', (_) => FakeReply(200, row))
        ..on(
          'POST',
          '$prefix/houses/11/decisions',
          (r) => FakeReply(200, {
            ...row,
            'preview': r.data['preview'] == true,
            'history': [
              {...fact, 'end': r.data['end']},
            ],
          }),
        );
      await fixture.mount(t, api, houseId: 11, edit: true);
      await tap(t, 'Назначить управление');
      await tap(t, 'Продлить');
      await t.enterText(
        find.byType(TextFormField).last,
        'Исправлены сроки по приказу.',
      );
      await tap(t, 'Проверить');
      expect(find.text('Укажите более поздний срок.'), findsOneWidget);
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      await tap(t, 'Последний день включительно · 21.03.2026');
      await tap(t, '28');
      await tap(t, 'OK');
      await tap(t, 'Проверить');
      expect(find.textContaining('Приложите ссылку HTTPS'), findsOneWidget);
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      await t.enterText(find.byType(TextFormField).at(1), fixture.extractUrl);
      await tap(t, 'Проверить');
      await tap(t, 'Опубликовать');
      final writes = api.requests.where((r) => r.method == 'POST');
      expect(writes, hasLength(2));
      expect(writes.first.data['preview'], isTrue);
      final body = writes.last.data;
      expect(body['action'], 'extend');
      expect(body['document_url'], fixture.extractUrl);
      expect(body['target_key'], 'one');
      expect(body['end'], '2026-03-29');
      for (final k in [
        'basis',
        'number',
        'issuer',
        'start',
        'document_date',
        'company_id',
      ]) {
        expect(body[k], fact[k]);
      }
    },
  );

  testWidgets(
    '409 показывает свежие сведения, требует нового решения и не повторяет публикацию',
    (t) async {
      var changed = false;
      final api = fixture.fixture(roles: fixture.operator)
        ..on(
          'GET',
          '$prefix/houses/11',
          (_) => FakeReply(
            200,
            changed
                ? {
                    ...fixture.house,
                    'revision': 9,
                    'company_name': 'Другой исполнитель',
                  }
                : fixture.house,
          ),
        )
        ..on('POST', '$prefix/houses/11/decisions', (r) {
          if (r.data['preview'] == true) {
            return FakeReply(200, {...fixture.house, 'preview': true});
          }
          changed = true;
          return const FakeReply(409, {'detail': 'Версия изменилась'});
        });
      await fixture.mount(t, api, houseId: 11, edit: true);
      await t.enterText(find.byType(TextFormField).at(1), fixture.extractUrl);
      await t.enterText(find.byType(TextFormField).last, 'Проверено.');
      await tap(t, 'Проверить');
      await tap(t, 'Опубликовать');
      expect(find.text('Версия реестра изменилась'), findsOneWidget);
      expect(find.textContaining('Другой исполнитель'), findsWidgets);
      await tap(t, 'Проверить заново');
      expect(find.text('Проверено.'), findsNothing);
      expect(
        api.requests.where(
          (r) => r.method == 'POST' && r.data['preview'] != true,
        ),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'Лицензия фильтрует конкретные дома, прошлые записи отделены от текущих',
    (t) async {
      final api = fixture.fixture(roles: fixture.operator)
        ..on(
          'GET',
          '$prefix/organizations/7',
          (_) => FakeReply(200, {
            ...fixture.company,
            'license_count': 2,
            'licenses': [
              {
                'number': 'Л-100',
                'events': [
                  {
                    'number': 'Приказ-1',
                    'type': 'Продление',
                    'date': '2026-02-01',
                  },
                ],
              },
              {'number': 'Л-200'},
            ],
            'history': [
              {
                'revision': 3,
                'description': 'Лицензия',
                'created_at': '2026-10-10',
              },
            ],
          }),
        );
      await fixture.mount(t, api);
      await tap(t, 'Организации');
      expect(fixture.companyHouseSearch, findsOneWidget);
      await tap(t, 'Лицензии');
      expect(find.textContaining('Продление'), findsNothing);
      await tap(t, '№ Л-100');
      expect(find.textContaining('Продление'), findsOneWidget);
      await tap(t, '№ Л-200');
      await tap(t, 'Показать дома этой лицензии');
      expect(
        api.requests.last.queryParameters,
        containsPair('license_number', 'Л-200'),
      );
      await fixture.openCompanyHouseFilters(t);
      await tap(t, 'Действующие дома');
      await tap(t, 'Исключённые дома');
      expect(
        api.requests.last.queryParameters,
        containsPair('status', 'excluded'),
      );
      expect(api.requests.last.queryParameters, containsPair('company_id', 7));
      expect(
        api.requests.last.queryParameters,
        containsPair('license_number', 'Л-200'),
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Срез осведомлённости сохраняется в подробностях и отключает публикацию',
    (t) async {
      final api = fixture.fixture(roles: fixture.operator);
      await fixture.mount(t, api);
      await t.tap(find.byTooltip('Фильтры'));
      await t.pumpAndSettle();
      await tap(t, 'Было известно на конец дня');
      await tap(t, '1');
      await tap(t, 'OK');
      await tap(t, 'Применить');
      final q = api.requests
          .lastWhere((r) => r.uri.path == '$prefix/houses')
          .queryParameters;
      expect(q['known_at'], endsWith('-01'));
      final detail = api.requests.lastWhere(
        (r) => r.uri.path == '$prefix/houses/11',
      );
      expect(detail.queryParameters['known_at'], q['known_at']);
      expect(find.text('Изменить управление'), findsNothing);
      expect(find.text('Сообщить об ошибке'), findsNothing);
      await tap(t, 'Учебная УК');
      final company = api.requests.lastWhere(
        (r) => r.uri.path == '$prefix/organizations/7',
      );
      expect(company.queryParameters['known_at'], q['known_at']);
      final houses = api.requests.lastWhere(
        (r) =>
            r.uri.path == '$prefix/houses' &&
            r.queryParameters['company_id'] == 7,
      );
      expect(houses.queryParameters['known_at'], q['known_at']);
      await tap(t, 'Реквизиты');
      expect(find.byTooltip('Изменить реквизиты'), findsNothing);
      expect(find.text('Изменить реквизиты'), findsNothing);
      expect(find.text('Архив и дубликаты'), findsNothing);
      expect(find.text('Строки из загруженных файлов'), findsNothing);
    },
  );

  testWidgets(
    'Просроченная фоновая задача заново проверяется по новой ревизии без повторной передачи файла',
    (t) async {
      var status = 'stale';
      final api = fixture.fixture(roles: fixture.operator)
        ..on(
          'GET',
          '$prefix/imports/2/preview',
          (_) => FakeReply(200, {
            ...fixture.batch,
            'status': status,
            'revision': 6,
            'can_retry': status == 'stale',
            'can_cancel': {'queued', 'review'}.contains(status),
            'stats': {'requires_confirmation': true},
          }),
        )
        ..on('POST', '$prefix/imports/2/retry', (r) {
          status = 'queued';
          return const FakeReply(200, {'status': 'queued'});
        });
      await fixture.mount(t, api);
      await tap(t, 'Загрузки');
      await tap(t, 'Повторить обработку');
      await tap(t, 'Запустить повторно');
      expect(find.textContaining('Сервер обрабатывает файл'), findsOneWidget);
      final post = api.requests.singleWhere((r) => r.method == 'POST');
      expect(post.data, {'revision': 8, 'grant_version': 3});
      expect(find.text('Опубликовать'), findsNothing);
      status = 'review';
      await t.pump(const Duration(seconds: 4));
      await t.pumpAndSettle();
      await tap(t, 'Опубликовать');
      expect(find.text('Число домов резко сократилось'), findsOneWidget);
      await tap(t, 'Охват проверен');
      expect(api.requests.where((r) => r.method == 'POST'), hasLength(1));
      await tap(t, 'Опубликовать');
      expect(
        api.requests
            .lastWhere((r) => r.method == 'POST')
            .data['confirm_reduction'],
        isTrue,
      );
    },
  );

  testWidgets('Отмена загрузки доступна только её автору до публикации', (
    t,
  ) async {
    var mine = false;
    final api = fixture.fixture(roles: fixture.operator)
      ..on(
        'GET',
        '$prefix/imports/2/preview',
        (_) => FakeReply(200, {...fixture.batch, 'can_cancel': mine}),
      )
      ..on(
        'POST',
        '$prefix/imports/2/cancel',
        (_) => const FakeReply(200, {'status': 'cancelled'}),
      );
    await fixture.mount(t, api);
    await tap(t, 'Загрузки');
    expect(find.text('Отменить загрузку'), findsNothing);
    mine = true;
    await t.tap(find.byTooltip('Обновить'));
    await t.pumpAndSettle();
    await tap(t, 'Отменить загрузку');
    await tap(t, 'Отменить загрузку');
    expect(
      api.requests.singleWhere((r) => r.method == 'POST').uri.path,
      '$prefix/imports/2/cancel',
    );
  });

  testWidgets(
    'Куратор откладывает вопрос, находит по категории и повторно открывает без назначения',
    (t) async {
      var state = 'open';
      final api = fixture.fixture(roles: fixture.operator)
        ..on(
          'GET',
          '$prefix/issues',
          (r) => FakeReply(200, {
            'revision': 8,
            'total': 1,
            'items': [
              {
                'id': 12,
                'source': 'admin',
                'message': 'Два разных документа',
                'status': state,
                'category': 'Лицензия',
                'age_days': 4,
                'territory': 'Дербент',
                'details': {'before': 'Л-100', 'after': 'Л-102'},
              },
            ],
            'category_counts': {'Лицензия': 1},
            'status_counts': {
              'open': state == 'open' ? 1 : 0,
              'deferred': state == 'deferred' ? 1 : 0,
            },
          }),
        )
        ..on('POST', '$prefix/issues/12/defer', (_) {
          state = 'deferred';
          return const FakeReply(200, {'revision': 8});
        })
        ..on('POST', '$prefix/issues/12/reopen', (_) {
          state = 'open';
          return const FakeReply(200, {'revision': 8});
        });
      await fixture.mount(t, api);
      await tap(t, 'На проверке');
      expect(find.text('Прежнее значение'), findsOneWidget);
      expect(find.text('Предложение источника'), findsOneWidget);
      await tap(t, 'Нужны документы');
      await t.enterText(find.byType(TextFormField).last, 'Нужна выписка ГЖИ');
      await tap(t, 'Проверить');
      await tap(t, 'Подтвердить');
      expect(find.byType(Checkbox), findsNothing);
      await t.tap(find.byTooltip('Фильтры'));
      await t.pumpAndSettle();
      await tap(t, 'Все типы');
      await tap(t, 'Сведения о лицензии · 1');
      await tap(t, 'Применить');
      await t.tap(find.byTooltip('Состояние проверки'));
      await t.pumpAndSettle();
      await t.tap(find.byType(CheckedPopupMenuItem<String>).at(1));
      await t.pumpAndSettle();
      expect(
        api.requests.last.queryParameters,
        containsPair('status', 'deferred'),
      );
      expect(
        api.requests.last.queryParameters,
        containsPair('category', 'Лицензия'),
      );
      await tap(t, 'Открыть повторно');
      await t.enterText(find.byType(TextFormField).last, 'Выписка получена');
      await tap(t, 'Проверить');
      await tap(t, 'Подтвердить');
      final writes = api.requests.where((r) => r.method == 'POST');
      expect(writes.map((r) => r.uri.path), [
        '$prefix/issues/12/defer',
        '$prefix/issues/12/reopen',
      ]);
      expect(writes.last.data, {
        'reason': 'Выписка получена',
        'revision': 8,
        'grant_version': 3,
      });
    },
  );

  testWidgets(
    'Отмена объединения УО доступна после сравнения и подтверждения',
    (t) async {
      final api = fixture.fixture(roles: fixture.operator)
        ..on(
          'GET',
          '$prefix/releases',
          (_) => const FakeReply(200, {
            'items': [
              {
                'revision': 5,
                'source': 'merge',
                'stats': {'company': 2},
                'created_at': '2026-12-01',
              },
            ],
            'total': 1,
          }),
        )
        ..on(
          'POST',
          '$prefix/releases/5/revert',
          (_) => const FakeReply(200, {
            'revision': 8,
            'stats': {'company': 2},
          }),
        );
      await fixture.mount(t, api);
      await tap(t, 'История версий');
      await tap(t, 'Проверить отмену версии 5');
      await t.enterText(
        find.byType(TextFormField).last,
        'Объединены разные карточки',
      );
      await tap(t, 'Проверить');
      final calls = api.requests.where((r) => r.method == 'POST');
      expect(calls.single.data['preview'], isTrue);
      await tap(t, 'Подтвердить');
      expect(calls.last.data, {
        'revision': 8,
        'grant_version': 3,
        'preview': false,
        'reason': 'Объединены разные карточки',
      });
    },
  );

  testWidgets('Полный срез и дополнение истории не совмещаются', (t) async {
    await fixture.mount(t, fixture.fixture(roles: fixture.operator));
    await tap(t, 'Загрузки');
    await tap(t, 'Загрузить файл');
    await tap(t, 'Полный срез');
    final toggle = find.widgetWithText(CheckboxListTile, 'Полный срез');
    expect(t.widget<CheckboxListTile>(toggle).value, true);
    await tap(t, 'Дополнить только историю');
    expect(t.widget<CheckboxListTile>(toggle).value, false);
    expect(t.widget<CheckboxListTile>(toggle).onChanged, isNull);
    await tap(t, 'Реестр лицензий ГЖИ · XLSX');
    await tap(t, 'Реестр организаций ГЖИ · DOCX');
    expect(find.text('Дополнить только историю'), findsNothing);
    expect(t.widget<CheckboxListTile>(toggle).onChanged, isNotNull);
  });

  testWidgets(
    'Куратор видит обращение, не копирует сведения карты, закрывает с обоснованием',
    (t) async {
      final api = fixture.fixture(roles: fixture.operator)
        ..on(
          'GET',
          '$prefix/feedback',
          (_) => FakeReply(
            200,
            fixture.page({
              'id': 4,
              'house_id': 11,
              'message': 'Проверить дату',
              'address': 'Улица, 1',
              'status': 'open',
            }),
          ),
        )
        ..on(
          'POST',
          '$prefix/feedback/4/resolve',
          (_) => const FakeReply(200, {'status': 'resolved'}),
        );
      await fixture.mount(t, api);
      await tap(t, 'Обращения');
      expect(find.text('Проверить дату'), findsOneWidget);
      await tap(t, 'Закрыть с пояснением');
      await t.enterText(find.byType(TextFormField).last, 'Сверено по лицензии');
      await tap(t, 'Проверить');
      await tap(t, 'Подтвердить');
      expect(api.requests.singleWhere((r) => r.method == 'POST').data, {
        'revision': 8,
        'grant_version': 3,
        'reason': 'Сверено по лицензии',
      });
    },
  );

  testWidgets(
    'Отзыв права во время сравнения не позволяет подтвердить готовый проект',
    (t) async {
      final api = fixture.fixture(roles: fixture.operator);
      await fixture.mount(t, api, houseId: 11, edit: true);
      await t.enterText(find.byType(TextFormField).at(1), fixture.extractUrl);
      await t.enterText(find.byType(TextFormField).last, 'Сверка');
      await tap(t, 'Проверить');
      expect(find.text('Опубликовать'), findsOneWidget);
      api.on(
        'GET',
        '$prefix/me',
        (_) => const FakeReply(200, {
          'can_write': false,
          'actions': [],
          'version': 4,
        }),
      );
      final scope = ProviderScope.containerOf(
        t.element(find.byType(ManagementRegistryScreen)),
      );
      scope.invalidate(registryAccessProvider);
      await t.pumpAndSettle();
      expect(find.text('Опубликовать'), findsNothing);
      expect(find.text('Сеанс изменён'), findsWidgets);
      expect(
        api.requests.singleWhere((r) => r.method == 'POST').data['preview'],
        isTrue,
      );
    },
  );

  testWidgets(
    'Загрузку другого оператора нельзя опубликовать, отменить или повторить',
    (t) async {
      final api = fixture.fixture(roles: fixture.operator)
        ..on(
          'GET',
          '$prefix/imports/2/preview',
          (_) => FakeReply(200, {
            ...fixture.batch,
            'can_cancel': false,
            'can_retry': false,
          }),
        );
      await fixture.mount(t, api);
      await tap(t, 'Загрузки');
      expect(find.textContaining('другой оператор'), findsOneWidget);
      for (final label in [
        'Опубликовать',
        'Отменить загрузку',
        'Повторить обработку',
      ]) {
        expect(find.text(label), findsNothing);
      }
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
    },
  );

  for (final merge in [true, false]) {
    testWidgets(
      'Архив и объединение · подтверждённая операция с УО, объединение $merge',
      (t) async {
        final route = '$prefix/organizations/7/${merge ? 'merge' : 'archive'}';
        final api = fixture.fixture(roles: fixture.operator)
          ..on('POST', route, (_) => const FakeReply(200, {'revision': 9}))
          ..on(
            'GET',
            '$prefix/organizations',
            (_) => FakeReply(200, {
              'revision': 8,
              'total': 3,
              'items': [
                fixture.company,
                {
                  ...fixture.company,
                  'id': 8,
                  'inn': '1111111111',
                  'name': 'Другой ИНН',
                },
                {...fixture.company, 'id': 9, 'name': 'Целевая УО'},
              ],
            }),
          );
        await fixture.mount(t, api);
        await tap(t, 'Организации');
        await tap(t, 'Реквизиты');
        await tap(t, 'Архив и дубликаты');
        await tap(t, merge ? 'Объединить дубликаты' : 'Перенести в архив');
        if (merge) {
          expect(
            t
                .widget<ListTile>(
                  find.widgetWithText(ListTile, 'Другой ИНН').last,
                )
                .enabled,
            isFalse,
          );
          expect(
            t
                .widget<ListTile>(
                  find.widgetWithText(ListTile, 'Учебная УК').last,
                )
                .enabled,
            isFalse,
          );
          await tap(t, 'Целевая УО');
        }
        await t.enterText(
          find.byType(TextFormField).last,
          'Внесено по данным реестра',
        );
        await tap(t, 'Проверить');
        expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
        if (merge) expect(find.textContaining('Целевая УО'), findsWidgets);
        await tap(t, 'Подтвердить');
        final req = api.requests.singleWhere((r) => r.method == 'POST');
        expect(req.uri.path, route);
        expect(req.data, {
          'revision': 8,
          'grant_version': 3,
          'reason': 'Внесено по данным реестра',
          if (merge) 'target_id': 9,
        });
      },
    );
  }

  testWidgets(
    'Реквизиты и история УО ведут к строкам и сравнению версий без потери поиска',
    (t) async {
      final api = fixture.fixture(roles: fixture.operator)
        ..on(
          'GET',
          '$prefix/organizations/7',
          (_) => FakeReply(200, {
            ...fixture.company,
            'history': [
              {
                'revision': 8,
                'description': 'Лицензия',
                'created_at': '2026-03-01',
              },
            ],
          }),
        )
        ..on(
          'GET',
          '$prefix/organizations/7/rows',
          (_) => FakeReply(
            200,
            fixture.page({
              'import_id': 2,
              'row': 4,
              'sheet': 'Обновленная',
              'values': {'A': 'Пример'},
              'filename': 'Учебный файл.xlsx',
            }),
          ),
        )
        ..on(
          'GET',
          '$prefix/diff',
          (_) => const FakeReply(200, {'items': [], 'total': 0}),
        );
      await fixture.mount(t, api);
      await tap(t, 'Организации');
      await tap(t, 'Реквизиты');
      await tap(t, 'Строки из загруженных файлов');
      expect(find.text('Учебный файл.xlsx'), findsOneWidget);
      await t.tap(find.byType(CloseButton).last);
      await t.pumpAndSettle();
      await tap(t, 'История');
      await tap(t, 'Что изменилось в реестре');
      final q = api.requests.last.queryParameters;
      expect(q['before'], 7);
      expect(q['after'], 8);
      expect(q['q'], fixture.company['inn']);
    },
  );

  testWidgets(
    'Изменения выбранных домов видит читатель, отметка ограничена показанной версией',
    (t) async {
      var enabled = false, explicit = true, read = false;
      final api = fixture.fixture()
        ..on(
          'GET',
          '$prefix/deadlines',
          (_) => const FakeReply(200, {'items': [], 'total': 0}),
        )
        ..on(
          'GET',
          '$prefix/subscriptions',
          (_) => FakeReply(200, {
            'enabled': enabled,
            'house_ids': explicit ? [11] : [],
            'days': [30, 7, 1],
            'unread_count': read ? 0 : 1,
          }),
        )
        ..on(
          'GET',
          '$prefix/subscriptions/changes',
          (_) => FakeReply(200, {
            'revision': 7,
            'total': read ? 0 : 1,
            'items': [
              if (!read)
                {
                  'id': 11,
                  'address': 'Лазурная, 14',
                  'company_name': 'Учебная УК',
                  'basis': 'competition',
                  'revision': 6,
                  'created_at': '2026-12-01T10:20:00Z',
                  'description': 'Уточнено основание',
                },
            ],
          }),
        )
        ..on('POST', '$prefix/subscriptions/read', (r) {
          read = true;
          return const FakeReply(200, {'revision': 7});
        });
      await fixture.mount(t, api);
      const title = 'Изменения выбранных домов';
      for (final on in [false, true]) {
        enabled = on;
        explicit = !on;
        await t.tap(find.byTooltip('Обновить'));
        await t.pumpAndSettle();
        await tap(t, 'Сроки и подписки');
        expect(find.text(title), findsNothing);
        await t.tap(find.byType(CloseButton).last);
        await t.pumpAndSettle();
      }
      expect(
        api.requests.where(
          (r) => r.uri.path == '$prefix/subscriptions/changes',
        ),
        isEmpty,
      );
      explicit = true;
      await t.tap(find.byTooltip('Обновить'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.textContaining('Новых изменений · 1'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Новых изменений · 1'));
      await t.pumpAndSettle();
      await tap(t, title);
      expect(find.text('Уточнено основание'), findsOneWidget);
      expect(
        find.textContaining('Учебная УК · По результатам конкурса'),
        findsOneWidget,
      );
      expect(api.requests.last.queryParameters, {'offset': 0, 'limit': 30});
      await tap(t, 'Отметить прочитанным');
      final write = api.requests.singleWhere((r) => r.method == 'POST');
      expect(write.uri.path, '$prefix/subscriptions/read');
      expect(write.data, {'revision': 7});
      expect(find.text('Отметить прочитанным'), findsNothing);
      expect(
        find.text('Новых изменений по выбранным домам нет.'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );
}
