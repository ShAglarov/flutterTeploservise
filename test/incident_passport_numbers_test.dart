import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/equipment_models.dart';
import 'package:teploservice_flutter/services/equipment_service.dart';
import 'package:teploservice_flutter/widgets/equipment/incident_equipment_defect_picker.dart';
import 'package:teploservice_flutter/widgets/incident_card.dart';

const retired = BoilerEquipmentUnitModel(
  id: 1,
  localUuid: 'old',
  boilerHouseId: 42,
  unitType: 'boiler',
  boilerNumber: 1,
  name: 'Старый',
  status: 'decommissioned',
);
const replacement = BoilerEquipmentUnitModel(
  id: 2,
  localUuid: 'new',
  boilerHouseId: 42,
  unitType: 'boiler',
  boilerNumber: 2,
  name: 'Новый',
);
const summary = BoilerHouseEquipmentSummaryModel(
  boilerHouseId: 42,
  boilersTotal: 2,
  units: [retired, replacement],
);
Widget host(
  Widget child, {
  BoilerHouseEquipmentSummaryModel passports = summary,
}) => ProviderScope(
  overrides: [
    boilerHouseEquipmentSummaryProvider(
      42,
    ).overrideWith((_) async => passports),
  ],
  child: MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);
Widget card({List<int> inactive = const [], int? live}) => IncidentCard(
  title: 'Инцидент',
  location: 'Учебная',
  timestamp: '10:00',
  statusText: 'Активен',
  isStatusActive: true,
  affectedPopulationCount: 0,
  totalBoilersCount: 1,
  inactiveBoilerNumbers: inactive,
  liveBoilerHouseId: live,
);
void main() {
  test('Повтор номера не связывает прежнюю поломку с новым паспортом', () {
    const old = IncidentEquipmentUnitImpact(
      equipmentUnitId: 99,
      boilerNumber: 2,
    );
    const original = IncidentEquipmentUnitImpact(
      equipmentUnitId: 2,
      boilerNumber: 2,
    );
    expect(old.matchesUnit(replacement), isFalse);
    expect(original.matchesUnit(replacement), isTrue);
  });
  testWidgets('Неполная сводка оставляет количество без вымышленного номера', (
    t,
  ) async {
    await t.pumpWidget(
      host(
        card(live: 42),
        passports: const BoilerHouseEquipmentSummaryModel(
          boilerHouseId: 42,
          boilersTotal: 1,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Котлов: 1'), findsOneWidget);
    expect(find.text('Котёл 1'), findsNothing);
  });

  testWidgets(
    'В открытом журнале показываем №2, при отсутствии сводки не подставляем №1',
    (t) async {
      await t.pumpWidget(host(card(live: 42)));
      await t.pumpAndSettle();
      expect(find.text('Котёл 2'), findsOneWidget);
      expect(find.text('Котёл 1'), findsNothing);
    },
  );
  testWidgets(
    'Архив сохраняет явные номера без подстановки текущих агрегатов',
    (t) async {
      await t.pumpWidget(host(card(inactive: [7, 7, -1])));
      await t.pumpAndSettle();
      expect(find.text('Котёл 7'), findsOneWidget);
      expect(find.text('Котёл 2'), findsNothing);
      expect(find.text('Котёл 1'), findsNothing);
    },
  );
  test('Неполные, неоднозначные и чужие паспорта не порождают номера', () {
    const incomplete = BoilerHouseEquipmentSummaryModel(
      boilerHouseId: 42,
      boilersTotal: 8,
      units: [retired, replacement, replacement],
    );
    expect(incomplete.incidentBoilers(42), isEmpty);
    expect(summary.incidentBoilers(41), isEmpty);
    expect(summary.incidentBoilers(42).single.id, 2);
  });
  testWidgets(
    'Когда есть только количество, не создаём номер из порядкового индекса',
    (t) async {
      await t.pumpWidget(host(card()));
      await t.pumpAndSettle();
      expect(find.text('Котёл 1'), findsNothing);
    },
  );
  testWidgets(
    'Форма предлагает только действующий паспорт и сохраняет его ID',
    (t) async {
      int? selected;
      await t.pumpWidget(
        host(
          IncidentEquipmentDefectPicker(
            boilerHouseId: 42,
            totalBoilers: 1,
            inactiveBoilers: const {},
            supplyFullyStopped: false,
            unitImpacts: const [],
            defects: const [],
            onToggleUnitImpact:
                ({
                  unitId,
                  unitLocalUuid,
                  boilerNumber,
                  unitName,
                  unitType = 'boiler',
                  unitPowerMw,
                }) => selected = unitId,
            onRemoveUnitImpact: (_) {},
            onUnitModeChanged: (_, _, {unitPowerMw}) {},
            onUnitPowerLossChanged:
                (_, {percent, mw, gcalH, unitPowerMw, clear = false}) {},
            onUnitRootCauseChanged: (_, _) {},
            onAddDefect: (_) {},
            onUpdateDefect: (_, _) {},
            onRemoveDefect: (_) {},
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('incident_boiler_chip_1')),
        findsNothing,
      );
      await t.tap(find.byKey(const ValueKey('incident_boiler_chip_2')));
      expect(selected, 2);
    },
  );
}
