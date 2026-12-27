import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'registry_gis_report_test.dart' as fixture;

void main() {
  testWidgets('На телефоне сверку УО видно раньше фильтров адресов', (t) async {
    final api = await fixture.launch(
      t,
      [
        fixture.house(1, 'competition', 'mismatch'),
        {
          ...fixture.house(2, 'temporary_order', 'unchecked'),
          'house_id': null,
          'company_id': null,
          'company_name': null,
          'link_status': 'ambiguous',
        },
      ],
      width: 320,
      export: false,
    );
    final details = find.byKey(const Key('gis-checks-toggle'));
    final ambiguous = find.byKey(const Key('gis-filter-ambiguous'));
    expect(find.textContaining('по документам с выгрузкой'), findsOneWidget);
    expect(ambiguous, findsNothing);
    expect(
      t.getTopLeft(find.byKey(const Key('gis-filter-issues'))).dy,
      lessThan(t.getTopLeft(details).dy),
    );
    await fixture.tap(t, details);
    await fixture.tap(t, ambiguous);
    await fixture.tap(t, details);
    expect(ambiguous, findsNothing);
    expect(
      find.textContaining('Несколько вариантов · МКД в выборке 1'),
      findsOneWidget,
    );
    await t.ensureVisible(find.byKey(const Key('gis-location-2')));
    await t.pumpAndSettle();
    expect(find.textContaining('Попросите редактора карты'), findsOneWidget);
    expect(find.byKey(const Key('gis-link-2')), findsNothing);
    expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
    expect(api.requests, hasLength(1));
    expect(t.takeException(), isNull);
  });

  testWidgets('Дома раскрываются по выборке с разными рекомендациями', (
    t,
  ) async {
    await fixture.launch(t, [
      fixture.house(1, 'competition', 'missing'),
      fixture.house(2, 'temporary_order', 'mismatch', group: 2),
      {
        ...fixture.house(3, 'license_registry', 'unchecked', group: 3),
        'gis_source': 'none',
        'gis_date': null,
      },
    ]);
    t.view.physicalSize = const Size(1024, 2400);
    await t.pumpAndSettle();
    final toggle = find.byKey(const Key('gis-toggle-houses'));
    await fixture.tap(t, toggle);
    expect(find.textContaining('Проверьте на портале'), findsOneWidget);
    expect(find.textContaining('Сверьте ИНН и ОГРН'), findsOneWidget);
    expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
    expect(find.text('В ГИС не указана УК'), findsOneWidget);
    expect(find.text('В ГИС указана другая УК'), findsOneWidget);
    expect(find.byKey(const Key('gis-location-3')), findsNothing);
    await fixture.tap(t, toggle);
    expect(find.byKey(const Key('gis-location-1')), findsNothing);
    await fixture.tap(t, find.byKey(const Key('gis-filter-unchecked')));
    await fixture.tap(t, toggle);
    expect(find.text('Нет выгрузки'), findsOneWidget);
    expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Показ остальных результатов сохраняет поиск по организации', (
    t,
  ) async {
    await fixture.launch(t, [
      fixture.house(1, 'license_registry', 'missing'),
      fixture.house(2, 'temporary_order', 'match', group: 2),
    ]);
    await t.enterText(find.byType(TextField).first, '0500000002');
    await t.pumpAndSettle();
    await fixture.tap(t, find.text('Показать все результаты'));
    expect(find.byKey(const Key('gis-group-id-1')), findsNothing);
    expect(find.byKey(const Key('gis-group-id-2')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
