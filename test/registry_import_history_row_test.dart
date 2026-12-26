import 'package:flutter_test/flutter_test.dart';

import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';

void main() {
  for (final width in [320.0, 1280.0]) {
    testWidgets('Журнал различает одноимённые загрузки на ширине $width', (
      t,
    ) async {
      const path = '${fixture.prefix}/imports';
      final latest = {
        ...fixture.batch,
        'created_at': '2026-12-09T22:15:00Z',
        'source': 'admin',
        'admin_validation': {'blocked': true},
      };
      final earlier = {
        ...fixture.batch,
        'id': 1,
        'as_of': '2026-11-30',
        'status': 'reverted',
      };
      final api = fixture.fixture(roles: fixture.operator)
        ..on(
          'GET',
          path,
          (_) => FakeReply(200, {
            'items': [latest, earlier],
            'total': 2,
          }),
        )
        ..on('GET', '$path/2/preview', (_) => FakeReply(200, latest))
        ..on('GET', '$path/1/preview', (_) => FakeReply(200, earlier));
      await fixture.mount(t, api, width: width);
      await fixture.tap(t, 'Загрузки');
      expect(
        find.text('Пример.xlsx').evaluate().length,
        greaterThanOrEqualTo(2),
      );
      expect(find.text('Загрузка № 2'), findsWidgets);
      expect(find.text('Исправьте файл ОМС'), findsWidgets);
      expect(find.text('Сведения на 08.12.2026'), findsWidgets);
      expect(find.text('Загружено 10.12.2026 · 01:15 мск'), findsWidgets);
      expect(find.text('Выпуск отменён'), findsOneWidget);
      await fixture.tap(t, 'Загрузка № 1');
      expect(api.requests.any((r) => r.uri.path == '$path/1/preview'), isTrue);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    });
  }
}
