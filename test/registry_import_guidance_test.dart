import 'package:flutter_test/flutter_test.dart';

import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';

const _check = {
  'ready': true,
  'token': 'revision',
  'session_id': 'current',
  'can_open': true,
  'total': 2100,
  'matched': 2097,
  'manual': 1,
  'disputed': 2,
};

Future<FakeAdapter> _open(
  WidgetTester tester,
  Map<String, dynamic> preview, {
  double width = 1200,
  List<String> roles = fixture.operator,
}) async {
  final row = {...fixture.batch, 'address_check': _check, ...preview};
  const path = '${fixture.prefix}/imports';
  final api = fixture.fixture(roles: roles)
    ..on('GET', path, (_) => FakeReply(200, fixture.page(row)))
    ..on('GET', '$path/2/preview', (_) => FakeReply(200, row));
  await fixture.mount(tester, api, width: width);
  await fixture.tap(tester, 'Загрузки');
  if (width < 940) await fixture.tap(tester, 'Пример.xlsx');
  return api;
}

void main() {
  testWidgets(
    'С телефона можно перейти к назначениям без раскрытия параметров файла',
    (t) async {
      final api = await _open(t, {
        'status': 'addresses',
        'author': 'Автор проверки',
      }, width: 390);
      expect(find.text('Автор проверки'), findsNothing);
      expect(find.textContaining('без публикации'), findsOneWidget);
      final next = find.text('Перейти к назначениям');
      final details = find.text('Сведения о загрузке');
      expect(t.getTopLeft(next).dy, lessThan(t.getTopLeft(details).dy));
      await t.ensureVisible(next);
      await t.pumpAndSettle();
      expect(next.hitTestable(), findsOneWidget);
      expect(find.text('Опубликовать'), findsNothing);
      await fixture.tap(t, 'Сведения о загрузке');
      expect(find.text('Автор проверки'), findsOneWidget);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    },
  );

  for (final status in ['failed', 'stale', 'cancelled']) {
    testWidgets('Старая сверка не показывает этап публикации · $status', (
      t,
    ) async {
      final api = await _open(t, {'status': status, 'can_retry': true});
      expect(find.text('Повторить обработку').hitTestable(), findsOneWidget);
      expect(find.textContaining('этот же файл'), findsOneWidget);
      for (final label in [
        '3. Публикация и ГИС ЖКХ',
        'Итог сверки адресов',
        'Перейти к назначениям',
        'Опубликовать',
      ]) {
        expect(find.text(label), findsNothing);
      }
      await fixture.tap(t, 'Повторить обработку');
      expect(
        find.textContaining('Черновые решения сбросятся.'),
        findsOneWidget,
      );
      await fixture.tap(t, 'Назад');
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
    });
  }

  testWidgets('В сводке сначала итоги и риски, затем детали по запросу', (
    t,
  ) async {
    final api = await _open(t, {
      'stats': {
        'houses': 2100,
        'issues': 2,
        'changes': 5,
        'licenses': 12,
        'absent': 6,
        'requires_confirmation': true,
      },
      'warnings': ['Проверьте границы территории'],
    });
    expect(find.text('Пропали из среза'), findsOneWidget);
    expect(find.text('Проверьте границы территории'), findsOneWidget);
    final warning = find.textContaining('Резкое сокращение');
    final publish = find.text('Опубликовать');
    expect(t.getTopLeft(warning).dy, lessThan(t.getTopLeft(publish).dy));
    expect(find.text('Лицензий'), findsNothing);
    await fixture.tap(t, 'Подробные показатели');
    expect(find.text('Лицензий'), findsOneWidget);
    expect(api.requests.every((r) => r.method == 'GET'), isTrue);
  });

  testWidgets('ГЖИ с допуском на сверку видит ограничение публикации', (
    t,
  ) async {
    await _open(t, {}, roles: ['gji']);
    expect(find.text('Опубликовать'), findsNothing);
    expect(find.textContaining('С текущими правами'), findsOneWidget);
    expect(find.text('Сравнить · 1'), findsOneWidget);
    expect(find.text('Вернуться к сверке адресов'), findsOneWidget);
  });
}
