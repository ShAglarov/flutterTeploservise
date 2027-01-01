import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:teploservice_flutter/models/heating_network_models.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/heating_network_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/widgets/heating_network/network_node_sheet.dart';
import 'package:teploservice_flutter/widgets/heating_network/pipe_segment_sheet.dart';

class _Local extends Fake implements SyncRepository, HeatingNetworkService {
  String? name = 'Учебная линия';
  String version = '2027-01-01T10:00:00.123400Z';

  PipeSegmentModel get pipe => PipeSegmentModel(
    backendId: 41,
    localUuid: 'pipe',
    name: name,
    updatedAt: version,
    startNodeLocalUuid: 'x',
    endNodeLocalUuid: 'y',
    coordinates: const [LatLng(42.97, 47.49), LatLng(42.9735, 47.49)],
    calculatedLengthM: 391.16,
  );
  NetworkNodeModel get node => NetworkNodeModel(
    backendId: 41,
    localUuid: 'x',
    name: name,
    updatedAt: version,
    nodeType: NetworkNodeType.heatChamber,
    latitude: 42.97,
    longitude: 47.49,
  );
  @override
  Future<List<PipeSegmentModel>> getActivePipeSegments() async => [pipe];
  @override
  Future<List<NetworkNodeModel>> getActiveNetworkNodes() async => [node];
  @override
  Future<List<HeatingNetworkPhotoModel>> listSegmentPhotos(int id) async =>
      const [];
  @override
  Future<List<HeatingNetworkPhotoModel>> listNodePhotos(
    int id, {
    NetworkDocumentType? documentType,
  }) async => const [];
}

void main() {
  for (final pipe in [false, true]) {
    final kind = pipe ? 'pipe_segment' : 'network_node';
    for (final editing in [false, true]) {
      testWidgets(
        '$kind. Очистка названия на другом устройстве, черновик=$editing',
        (t) async {
          t.view.physicalSize = const Size(540, 1420);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          final data = _Local();
          await t.pumpWidget(
            ProviderScope(
              overrides: [
                syncRepositoryProvider.overrideWithValue(data),
                heatingNetworkServiceProvider.overrideWithValue(data),
              ],
              child: MaterialApp(
                home: Scaffold(
                  body: pipe
                      ? PipeSegmentSheet(
                          segment: data.pipe,
                          canWrite: editing,
                          initialInspections: const [],
                          initialHeatLoad: const SegmentHeatLoadModel(
                            segmentId: 41,
                            localUuid: 'pipe',
                          ),
                        )
                      : NetworkNodeSheet(node: data.node, canWrite: editing),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          final scope = ProviderScope.containerOf(
            t.element(find.byType(Scaffold)),
            listen: false,
          );
          final input = find.byWidgetPredicate(
            (w) => w is TextField && w.controller?.text == data.name,
          );
          final controller = t.widget<TextField>(input).controller!;
          if (editing) await t.enterText(input, 'Черновик');
          Future<void> change(String? name, String version) async {
            data.name = name;
            data.version = version;
            scope
                .read(realtimeEventBusProvider)
                .publish(
                  RealtimeDomainEvent(
                    entityType: kind,
                    action: RealtimeAction.reload,
                    rawAction: 'reload',
                    changes: const {'point_reload': true},
                    affectedIds: const [41],
                    receivedAt: DateTime.now(),
                  ),
                );
            await t.pump();
            await t.pump(const Duration(milliseconds: 300));
            await t.pumpAndSettle();
          }

          await change(null, '2027-01-01T10:00:00.123401Z');
          expect(controller.text, editing ? 'Черновик' : '');
          expect(
            find.text('Принять с сервера'),
            editing ? findsOneWidget : findsNothing,
          );
          await change(null, '2027-01-01T10:00:00.123401Z');
          expect(controller.text, editing ? 'Черновик' : '');
          await change('Новое имя', '2027-01-01T10:00:00.123402Z');
          expect(controller.text, editing ? 'Черновик' : 'Новое имя');
        },
      );
    }
  }
}
