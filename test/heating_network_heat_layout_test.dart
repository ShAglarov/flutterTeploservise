import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:teploservice_flutter/models/heating_network_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/heating_network_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/widgets/heating_network/pipe_segment_sheet.dart';

import 'support/action_rights.dart';

class _Network extends Fake implements HeatingNetworkService {
  final first = Completer<NetworkLoadsAnalyticsModel>();

  @override
  Future<List<HeatingNetworkPhotoModel>> listSegmentPhotos(
    int segmentId,
  ) async => [];

  @override
  Future<NetworkLoadsAnalyticsModel> getNetworkHeatLoads({
    int? boilerHouseId,
    bool onlyBottlenecks = false,
  }) => first.isCompleted
      ? Future.value(const NetworkLoadsAnalyticsModel())
      : first.future;
}

void main() {
  const segment = PipeSegmentModel(
    backendId: 7,
    localUuid: 's',
    startNodeLocalUuid: 'a',
    endNodeLocalUuid: 'b',
    coordinates: [LatLng(42.98, 47.50), LatLng(42.981, 47.50)],
    calculatedLengthM: 111,
  );

  for (final previous in [false, true]) {
    testWidgets(
      'Загрузка и исчезновение нагрузки не смещают кнопки и шаблоны (предыдущий участок: $previous)',
      (t) async {
        t.view.physicalSize = const Size(390, 870);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final api = _Network();
        PipeSegmentSheetResult? saved;
        await t.pumpWidget(
          ProviderScope(
            overrides: [
              heatingNetworkServiceProvider.overrideWithValue(api),
              isOfflineProvider.overrideWithValue(false),
              permissionStateProvider.overrideWith(
                () => ActionRights({PermissionKey.heatingNetworkWrite}),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () async {
                      saved =
                          await showModalBottomSheet<PipeSegmentSheetResult>(
                            context: context,
                            isScrollControlled: true,
                            builder: (_) => PipeSegmentSheet(
                              segment: segment,
                              previousTemplate: previous ? segment : null,
                              canWrite: true,
                              initialInspections: const [],
                              onEditVertices: () =>
                                  fail('Открылась правка углов'),
                              onStartScissors: () => fail('Начался разрез'),
                              onDelete: () =>
                                  fail('Удаление вместо выбора шаблона'),
                            ),
                          );
                    },
                    child: const Text('Открыть'),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('Открыть'));
        await t.pumpAndSettle();
        final preset = find.byKey(const Key('preset_trunk_200'));
        final load = find.byKey(const Key('segment_heat_load_card'));
        final controls = [
          find.text('Удалить'),
          find.text('Правка углов'),
          find.text('Ножницы (Разрез)'),
          if (previous) find.text('Заполнить как предыдущий участок'),
          preset,
        ];
        expect(preset.hitTestable(), findsOneWidget);
        expect(load, findsNothing);
        final positions = controls.map(t.getRect).toList();
        final tap = t.getCenter(preset);
        api.first.complete(
          const NetworkLoadsAnalyticsModel(
            segments: [
              SegmentHeatLoadModel(
                segmentId: 7,
                localUuid: 's',
                totalLoadGcalH: 1.75,
              ),
            ],
          ),
        );
        await t.pumpAndSettle();
        expect(load, findsOneWidget);
        expect(controls.map(t.getRect), positions);

        final scope = ProviderScope.containerOf(
          t.element(find.byType(PipeSegmentSheet)),
          listen: false,
        );
        scope
            .read(realtimeEventBusProvider)
            .publish(
              RealtimeDomainEvent(
                entityType: 'saved_location',
                action: RealtimeAction.update,
                rawAction: 'update',
                entityId: '4',
                entityIdInt: 4,
                receivedAt: DateTime.now(),
              ),
            );
        await t.pump();
        await t.pumpAndSettle();
        expect(load, findsNothing);
        expect(find.byKey(const Key('segment_load_retry')), findsOneWidget);
        expect(controls.map(t.getRect), positions);

        await t.tapAt(tap);
        await t.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        await t.tap(find.byKey(const Key('pipe_sheet_save_btn')));
        await t.pumpAndSettle();
        expect(saved?.savedSegment.dnSupplyMm, 200);
      },
    );
  }
}
