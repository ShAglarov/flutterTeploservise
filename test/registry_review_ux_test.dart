import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/management_registry_screen.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';

import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';

const _prefix = fixture.prefix;
const _company = 'ООО «Учебная управляющая компания»';
const _file = 'Сведения об организациях.docx';
const _reason = 'Не указано количество домов';
const _source = 'Открыть загрузку № 2';
const _issue = {
  'id': 2000172,
  'category': 'Сводка',
  'status': 'open',
  'territory': 'Дербентский район',
  'source': 'docx',
  'batch': 2,
  'row': 366,
  'can_open_batch': true,
  'filename': _file,
  'published_at': '2026-12-26T19:57:00Z',
  'company_id': 7,
  'company_name': _company,
  'details': {'inn': '0000000000'},
  'message': 'В сводке отсутствуют все три счётчика домов',
  'summary': {'licensed': null, 'temporary': null, 'total': null, 'area': 530},
};

FakeAdapter _api({
  List<String> roles = fixture.operator,
  RegistryData row = _issue,
}) => fixture.fixture(roles: roles)
  ..on(
    'GET',
    '$_prefix/issues',
    (_) => FakeReply(200, {
      ...fixture.page(row),
      'category_counts': {'Сводка': 1},
      'source_counts': {'docx': 1},
      'status_counts': {'open': 1, 'resolved': 0, 'deferred': 0},
    }),
  )
  ..on(
    'GET',
    '$_prefix/imports/2/preview',
    (_) => FakeReply(200, {
      ...fixture.batch,
      'filename': _file,
      'source': 'docx',
      'status': 'published',
    }),
  );

Future<void> _open(WidgetTester t, FakeAdapter api, double width) async {
  await fixture.mount(t, api, width: width, readHouses: false);
  await fixture.tap(t, 'На проверке');
}

void main() {
  testWidgets(
    'Сверка показывает только выбранную строку Word по явному запросу',
    (t) async {
      final api = _api()
        ..on(
          'GET',
          '$_prefix/imports/2/rows',
          (request) => FakeReply(
            200,
            fixture.page({
              'row': 366,
              'territory': 'Дербентский район',
              'values': {
                'C': _company,
                'D': '0000000000',
                'F': 'скрытый контакт',
                'G': 0,
                'H': '',
                'I': '',
                'J': '530',
              },
            }),
          ),
        );
      await _open(t, api, 702);
      await fixture.tap(t, _company);
      expect(api.requests.any((r) => r.uri.path.endsWith('/rows')), isFalse);
      await fixture.tap(t, 'Сверить со строкой 366');
      final request = api.requests.singleWhere(
        (r) => r.uri.path.endsWith('/rows'),
      );
      expect(request.queryParameters['row_number'], 366);
      expect(request.queryParameters['sheet'], 'Дербентский район');
      expect(find.text('Строка 366 в Word'), findsOneWidget);
      expect(find.text('Не заполнено', findRichText: true), findsNWidgets(2));
      expect(find.text('0', findRichText: true), findsOneWidget);
      expect(
        find.textContaining('скрытый контакт', findRichText: true),
        findsNothing,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Без допуска к оригиналам можно открыть загрузку, но не её строку',
    (t) async {
      final api = _api(roles: ['gji', 'publish', 'curate']);
      await _open(t, api, 702);
      await fixture.tap(t, _company);
      expect(find.text(_source), findsOneWidget);
      expect(find.text('Сверить со строкой 366'), findsNothing);
      expect(api.requests.any((r) => r.uri.path.endsWith('/rows')), isFalse);
    },
  );

  testWidgets('Список показывает УК, причину проверки и строку документа ГЖИ', (
    t,
  ) async {
    final api = _api();
    await _open(t, api, 702);
    expect(find.textContaining('Вопрос №'), findsNothing);
    expect(find.textContaining(_reason), findsOneWidget);
    expect(find.textContaining('Реестр организаций ГЖИ'), findsWidgets);
    expect(find.textContaining('Строка 366'), findsOneWidget);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.textContaining(_company), findsOneWidget);
    await t.tap(find.textContaining(_company));
    await t.pumpAndSettle();
    expect(find.text('Что проверить'), findsOneWidget);
    expect(find.text('Как поступить'), findsOneWidget);
    expect(find.text('Нет данных', findRichText: true), findsNWidgets(3));
    expect(find.text('Открыть дом'), findsNothing);
    expect(api.calls, isNot(contains('GET $_prefix/imports/2/preview')));
    await fixture.tap(t, _source);
    expect(api.calls, contains('GET $_prefix/imports/2/preview'));
    expect(find.text(_file), findsWidgets);
    expect(api.requests.every((r) => r.method == 'GET'), isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('Широкая карточка сохраняет ноль и исходный итог сводки', (
    t,
  ) async {
    final api = _api(
      row: {
        ..._issue,
        'message': 'Сумма двух граф не совпадает с общим количеством домов',
        'summary': {'licensed': 0, 'temporary': 14, 'total': 18, 'area': 530},
      },
    );
    await _open(t, api, 1200);
    expect(find.text('Что проверить'), findsOneWidget);
    expect(find.textContaining('0 + 14 = 14'), findsWidgets);
    for (final count in ['0', '14', '18']) {
      expect(find.text(count, findRichText: true), findsWidgets);
    }
    expect(find.text('Взять в работу'), findsOneWidget);
    expect(find.text('Закрыть с пояснением'), findsOneWidget);
    expect(find.byType(Checkbox), findsNothing);
    expect(api.requests.every((r) => r.method == 'GET'), isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('На телефоне можно узнать причину проверки и выбрать источник', (
    t,
  ) async {
    final api = _api();
    await _open(t, api, 390);
    await t.tap(find.byTooltip('Как разбирать'));
    await t.pumpAndSettle();
    expect(find.text('Откуда взялись записи'), findsOneWidget);
    expect(find.text('Почему записей так много'), findsOneWidget);
    expect(find.textContaining('без отправки запроса'), findsOneWidget);
    await fixture.tap(t, 'Понятно');
    await t.tap(find.byTooltip('Источник данных'));
    await t.pumpAndSettle();
    await t.tap(
      find.widgetWithText(
        CheckedPopupMenuItem<String>,
        'Реестр организаций ГЖИ · 1',
      ),
    );
    await t.pumpAndSettle();
    final query = api.requests.lastWhere(
      (r) => r.uri.path == '$_prefix/issues',
    );
    expect(query.queryParameters['source'], 'docx');
    expect(query.queryParameters['offset'], 0);
    expect(find.textContaining(_company), findsOneWidget);
    expect(api.requests.every((r) => r.method == 'GET'), isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Причина у дома ведёт к лицензии, отмена выбора сохраняет источник',
    (t) async {
      const address = 'Дербент, ул. Лазурная, 14';
      const message = 'Проверьте дату и основание прекращения лицензии';
      const dependent = {
        'id': 1001045,
        'source': 'gji',
        'category': 'Адрес',
        'status': 'open',
        'batch': 1,
        'row': 4957,
        'address': address,
        'company_name': 'Учебная УК',
        'details': {'number': 'Л-100'},
        'message': 'Необходимо проверить лицензию',
        'license_issue': {
          'row': 4776,
          'message': message,
          'affected_count': 181,
        },
      };
      final api = _api()
        ..on('GET', '$_prefix/issues', (request) {
          final word = request.queryParameters['source'] == 'docx';
          final total = word ? 11 : 1490;
          return FakeReply(200, {
            'revision': 8,
            'total': total,
            'source_counts': {'gji': 1479, 'docx': 11},
            'status_counts': {'open': total, 'resolved': 0, 'deferred': 0},
            'items': [if (!word) dependent, _issue],
          });
        });
      await _open(t, api, 702);
      expect(find.textContaining(message), findsOneWidget);
      expect(find.textContaining('4776'), findsOneWidget);
      expect(find.textContaining('4957'), findsOneWidget);
      await fixture.tap(t, address);
      expect(find.textContaining('181'), findsWidgets);
      expect(find.textContaining('4776'), findsWidgets);
      expect(find.textContaining(message), findsWidgets);
      await t.pageBack();
      await t.pumpAndSettle();
      const filter = 'Реестр организаций ГЖИ · 11';
      await fixture.tap(t, filter);
      final query = api.requests.lastWhere(
        (r) => r.uri.path == '$_prefix/issues',
      );
      expect(query.queryParameters['source'], 'docx');
      expect(find.text(address), findsNothing);
      await t.tap(find.byTooltip('Выбрать несколько'));
      await t.pumpAndSettle();
      await t.tap(find.byType(Checkbox));
      await t.pumpAndSettle();
      expect(t.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
      await t.tap(find.byTooltip('Отменить выбор'));
      await t.pumpAndSettle();
      expect(find.byType(Checkbox), findsNothing);
      expect(
        t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, filter)).selected,
        isTrue,
      );
      expect(find.textContaining(_company), findsOneWidget);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'На 320 px действия доступны прокруткой и исчезают при отзыве прав',
    (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final api = _api();
      await _open(t, api, 320);
      final scope = ProviderScope.containerOf(
        t.element(find.byType(ManagementRegistryScreen)),
      );
      final title = find.textContaining(_company);
      await t.ensureVisible(title);
      await t.pumpAndSettle();
      await t.tap(title);
      await t.pumpAndSettle();
      expect(find.text('Что проверить'), findsOneWidget);
      final action = find.text('Закрыть с пояснением');
      await t.scrollUntilVisible(
        action,
        180,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .last,
      );
      await t.pumpAndSettle();
      expect(action.hitTestable(), findsOneWidget);
      api.on(
        'GET',
        '$_prefix/me',
        (_) => const FakeReply(200, {
          'can_write': false,
          'actions': [],
          'territories': [],
          'version': 4,
        }),
      );
      scope.invalidate(registryAccessProvider);
      await t.pumpAndSettle();
      expect(find.text('Доступ изменился'), findsOneWidget);
      expect(action, findsNothing);
      expect(find.text(_source), findsNothing);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Оператор без права разбора находит УК без доступа к чужой загрузке',
    (t) async {
      final api = _api(
        roles: ['gji', 'publish'],
        row: {..._issue, 'can_open_batch': false, 'filename': null},
      );
      await _open(t, api, 1200);
      await t.enterText(find.byType(TextField), 'Учебная');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      final request = api.requests.lastWhere(
        (r) => r.uri.path == '$_prefix/issues',
      );
      expect(request.queryParameters['q'], 'Учебная');
      expect(find.textContaining(_company), findsWidgets);
      expect(find.text('Что проверить'), findsOneWidget);
      expect(find.byTooltip('Выбрать несколько'), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
      for (final button in [
        _source,
        'Взять в работу',
        'Закрыть с пояснением',
        'Нужны документы',
      ]) {
        expect(find.text(button), findsNothing);
      }
      expect(api.calls.any((r) => r.contains('/imports/')), isFalse);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    },
  );
}
