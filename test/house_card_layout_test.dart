import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/house_detail/house_incidents_card.dart';
import 'package:teploservice_flutter/widgets/house_detail/house_info_card.dart';

void main() {
  final house = SavedLocationResponse.fromJson({
    'id': 42,
    'name': 'Мира, 19',
    'latitude': 42.98,
    'longitude': 47.5,
    'created_at': '2026-03-01T10:00:00Z',
    'rooms': 64,
    'nonliving_count': 3,
    'total_area': 4350.25,
  });

  testWidgets('Карточка различает квартиры и нежилые помещения', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: HouseInfoCard(location: house)),
        ),
      ),
    );
    expect(find.text('Квартир'), findsOneWidget);
    expect(find.text('64'), findsOneWidget);
    expect(find.text('Нежилых помещений'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.textContaining('4350'), findsOneWidget);
  });

  testWidgets('Ссылка на журнал инцидентов помещается на узком экране', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var opened = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [usersProvider.overrideWithValue(const AsyncData([]))],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: HouseIncidentsCard(
                location: house,
                incidents: [IncidentResponse(id: 1)],
                onOpenJournal: () => opened = true,
              ),
            ),
          ),
        ),
      ),
    );
    final link = find.text('Открыть в журнале инцидентов');
    await tester.ensureVisible(link);
    await tester.tap(link);
    expect(opened, isTrue);
  });
}
