import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:teploservice_flutter/models/heating_network_models.dart';
import 'package:teploservice_flutter/widgets/heating_network/pipe_segment_sheet.dart';

import 'package:teploservice_flutter/services/heating_network_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';

class _LocalNetwork extends Fake implements HeatingNetworkService {
  @override
  Future<List<HeatingNetworkPhotoModel>> listSegmentPhotos(
    int segmentId,
  ) async => const [];
}

final lengthField = find.byKey(const ValueKey('segment_manual_length_field'));
final saveButton = find.byKey(const ValueKey('pipe_sheet_save_btn'));

Future<PipeSegmentModel? Function()> openSegment(
  WidgetTester tester, {
  double manual = 391.23,
  bool live = false,
  bool canWrite = true,
  int? installYear,
  int? overhaulYear,
}) async {
  tester.view.physicalSize = const Size(540, 1420);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final segment = PipeSegmentModel(
    backendId: live ? 41 : null,
    localUuid: 'precision',
    name: 'Учебная трасса',
    startNodeLocalUuid: 'start',
    endNodeLocalUuid: 'end',
    coordinates: const [LatLng(42.97, 47.49), LatLng(42.9735, 47.49)],
    calculatedLengthM: 391.16,
    manualLengthM: manual,
    installYear: installYear,
    overhaulYear: overhaulYear,
    dnSupplyMm: 150,
    material: PipeMaterial.steelWelded,
    insulationType: InsulationType.ppuPe,
    hasCasing: true,
    casingLengthM: 12.36,
    casingDiameterMm: 230,
  );
  PipeSegmentModel? saved;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        heatingNetworkServiceProvider.overrideWithValue(_LocalNetwork()),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final result =
                    await showModalBottomSheet<PipeSegmentSheetResult>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => PipeSegmentSheet(
                        segment: segment,
                        canWrite: canWrite,
                        initialInspections: const [],
                        initialHeatLoad: const SegmentHeatLoadModel(
                          segmentId: 41,
                          localUuid: 'precision',
                        ),
                      ),
                    );
                saved = result?.savedSegment;
              },
              child: const Text('Паспорт'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Паспорт'));
  await tester.pumpAndSettle();
  return () => saved;
}

Future<void> save(WidgetTester tester) async {
  await tester.tap(saveButton);
  await tester.pumpAndSettle();
}

Future<void> publishRename(
  WidgetTester tester, {
  bool changeLength = true,
}) async {
  final scope = ProviderScope.containerOf(
    tester.element(find.byType(PipeSegmentSheet)),
    listen: false,
  );
  scope
      .read(realtimeEventBusProvider)
      .publish(
        RealtimeDomainEvent(
          entityType: 'pipe_segment',
          entityId: '41',
          entityIdInt: 41,
          action: RealtimeAction.update,
          rawAction: 'update',
          receivedAt: DateTime.now(),
          entityData: {
            'name': 'Трасса В',
            if (changeLength) 'manual_length_m': 391.23,
          },
        ),
      );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Паспорт участка. Очистка года прокладки сохраняется', (
    tester,
  ) async {
    final result = await openSegment(
      tester,
      installYear: 1997,
      overhaulYear: 2016,
    );
    final field = find.byKey(const ValueKey('pipe_install_year_field'));
    await tester.scrollUntilVisible(
      field,
      360,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Очистить'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    await save(tester);
    final saved = result()!;
    expect(saved.installYear, isNull);
    expect(saved.overhaulYear, 2016);
  });

  testWidgets(
    'Паспорт для чтения обновляет заголовок, поле и длину при изменении с другого устройства',
    (tester) async {
      await openSegment(tester, manual: 391.2, live: true, canWrite: false);
      await publishRename(tester);
      final fields = tester.widgetList<TextField>(find.byType(TextField));
      expect(fields.map((f) => f.controller?.text), contains('Трасса В'));
      expect(tester.widget<TextField>(lengthField).controller!.text, '391.23');
      expect(find.textContaining('782.46 м'), findsWidgets);
      expect(
        find.byWidgetPredicate((w) => w is Text && w.data == 'Трасса В'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'Переименование с другого устройства не затирает введённую длину',
    (tester) async {
      final result = await openSegment(tester, live: true);
      await tester.enterText(lengthField, '415,02');
      await publishRename(tester, changeLength: false);
      expect(tester.widget<TextField>(lengthField).controller!.text, '415,02');
      await save(tester);
      expect(result()!.name, 'Трасса В');
      expect(result()!.manualLengthM, 415.02);
    },
  );

  testWidgets('Переименование сохраняет сотые метра в команде и парную длину', (
    tester,
  ) async {
    final result = await openSegment(tester);
    final name = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          w.decoration?.labelText?.startsWith('Обозначение участка') == true,
    );
    await tester.enterText(name, 'Учебная трасса Б');
    await tester.pumpAndSettle();
    await save(tester);
    final pipe = result()!;
    expect(pipe.name, 'Учебная трасса Б');
    expect(pipe.toBatchJson()['manual_length_m'], 391.23);
    expect(pipe.singlePipeLengthM, 782.46);
  });
  testWidgets('Футляр не округляется при повторном сохранении', (tester) async {
    final result = await openSegment(tester);
    await save(tester);
    expect(result()!.toBatchJson()['casing_length_m'], 12.36);
  });
  testWidgets('Неизменённое серверное значение точнее сантиметра не меняется', (
    tester,
  ) async {
    final result = await openSegment(tester, manual: 391.237);
    await save(tester);
    expect(result()!.toBatchJson()['manual_length_m'], 391.237);
  });
  testWidgets('Поправка +1 м сохраняет сантиметры после десятичной запятой', (
    tester,
  ) async {
    final result = await openSegment(tester);
    await tester.enterText(lengthField, '219,05');
    await tester.pumpAndSettle();
    final plus = find.byKey(const ValueKey('segment_len_plus_1_btn'));
    await tester.ensureVisible(plus);
    await tester.pumpAndSettle();
    await tester.tap(plus);
    await tester.pumpAndSettle();
    await save(tester);
    expect(result()!.manualLengthM, 220.05);
  });
  for (final value in ['NaN', '0,004']) {
    testWidgets(
      'Значение $value не превращается в недопустимую длину команды',
      (tester) async {
        final result = await openSegment(tester);
        await tester.enterText(lengthField, value);
        await tester.pumpAndSettle();
        await save(tester);
        expect(result(), isNull);
        expect(
          tester.widget<TextField>(lengthField).decoration!.errorText,
          isNotNull,
        );
      },
    );
  }
}
