import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/equipment_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/services/equipment_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/widgets/boiler_house/boiler_house_detail_sheet.dart';

class _Office extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {PermissionKey.boilerHouseRead: true},
  );
}

BoilerHouseResponse _house(int count) => BoilerHouseResponse(
  id: 12,
  address: 'Учебная',
  latitude: 42,
  longitude: 47,
  totalBoilersCount: count,
  createdAt: '2027-01-01T10:00:00Z',
);

class _Map extends MapData {
  @override
  MapDataState build() => MapDataState(boilerHouses: [_house(1)]);
  void receiveCount(int count) =>
      state = MapDataState(boilerHouses: [_house(count)]);
}

void main() {
  test('Сводка исключает только выведенные паспорта, включая последний', () {
    for (final n in [0, 1, 2, 3, 4]) {
      final summary = BoilerHouseEquipmentSummaryModel(
        boilerHouseId: 12,
        boilersTotal: 4,
        boilersByStatus: {'decommissioned': n, 'maintenance': 4 - n},
      );
      expect(summary.installedBoilerCount, 4 - n);
    }
  });

  testWidgets(
    'Счётчик котельной следует карточке, когда сводка включает выведенный паспорт',
    (t) async {
      final map = _Map();
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            mapDataProvider.overrideWith(() => map),
            boilerPhotosProvider(
              12,
            ).overrideWith((_) => Stream.value(const [])),
            permissionStateProvider.overrideWith(_Office.new),
            boilerHouseEquipmentSummaryProvider(12).overrideWith(
              (_) async => const BoilerHouseEquipmentSummaryModel(
                boilerHouseId: 12,
                boilersTotal: 2,
                boilersByStatus: {'decommissioned': 1, 'active': 1},
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: BoilerHouseDetailSheet(
                initialBoilerHouse: _house(1),
                onOpenHouse: (_) {},
                onEditBoilerHouse: (_) {},
                onDeleteBoilerHouse: (_) {},
                onShowNetworkOnMap: (_) {},
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      for (final count in [1, 0, 3]) {
        if (count != 1) {
          map.receiveCount(count);
          await t.pumpAndSettle();
        }
        final row = find
            .ancestor(of: find.text('Котлов'), matching: find.byType(Column))
            .first;
        expect(
          find.descendant(of: row, matching: find.text('$count')),
          findsOneWidget,
        );
      }
      await t.scrollUntilVisible(
        find.text('Количество котлов'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(find.text('3 шт.'), findsOneWidget);
    },
  );
}
