import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:teploservice_flutter/models/heating_network_models.dart';
import 'package:teploservice_flutter/services/heating_network_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/widgets/heating_network/network_node_sheet.dart';
import 'support/action_rights.dart';

class _Local extends Fake implements HeatingNetworkService {
  @override
  Future<List<HeatingNetworkPhotoModel>> listNodePhotos(
    int nodeId, {
    NetworkDocumentType? documentType,
  }) async => [];
}

void main() {
  const node = NetworkNodeModel(
    backendId: 7,
    localUuid: 'node',
    nodeType: NetworkNodeType.heatChamber,
    name: 'ТК-17',
    latitude: 42.98,
    longitude: 47.51,
    updatedAt: '2027-01-01T10:00:00Z',
  );
  for (final scenario in [
    'отмена и подтверждение',
    'отзыв права',
    'удаление коллегой',
    'нет доступа',
    'участки на узле',
    'правка коллегой',
    'без маркировки',
  ]) {
    testWidgets('Удаление узла · $scenario', (t) async {
      final unnamed = scenario == 'без маркировки';
      t.view.physicalSize = Size(unnamed ? 320 : 390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final rights = ActionRights({
        if (scenario == 'нет доступа')
          PermissionKey.heatingNetworkRead
        else
          PermissionKey.heatingNetworkWrite,
      });
      final bus = RealtimeEventBus();
      addTearDown(bus.dispose);
      var deletes = 0;
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            permissionStateProvider.overrideWith(() => rights),
            heatingNetworkServiceProvider.overrideWithValue(_Local()),
            realtimeEventBusProvider.overrideWithValue(bus),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showModalBottomSheet<NetworkNodeSheetResult>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => NetworkNodeSheet(
                      node: unnamed ? node.copyWith(name: '') : node,
                      adjacentSegments: [
                        if (scenario == 'участки на узле')
                          const PipeSegmentModel(
                            localUuid: 's',
                            startNodeLocalUuid: 'node',
                            endNodeLocalUuid: 'end',
                            coordinates: [
                              LatLng(42.98, 47.51),
                              LatLng(42.99, 47.51),
                            ],
                            calculatedLengthM: 1110,
                          ),
                      ],
                      canWrite: true,
                      onDelete: () => deletes++,
                    ),
                  ),
                  child: const Text('Открыть'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Открыть'));
      await t.pumpAndSettle();
      final name = find.byType(TextField).first;
      await t.enterText(name, 'Мой черновик');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();

      final icon = find.byTooltip('Удалить узел');
      final label = find.text('Удалить узел?');
      final sheet = find.byType(NetworkNodeSheet);
      await t.tap(icon);
      expect(deletes, 0);
      if (scenario == 'отмена и подтверждение') {
        t
            .widget<IconButton>(
              find
                  .widgetWithIcon(IconButton, Icons.delete_outline_rounded)
                  .first,
            )
            .onPressed!();
      }
      await t.pumpAndSettle();
      if (scenario == 'нет доступа' || scenario == 'участки на узле') {
        expect(label, findsNothing);
        expect(
          find.textContaining(
            scenario == 'нет доступа' ? 'Нет права удалять' : 'Узел связан',
          ),
          findsOneWidget,
        );
        expect(find.text('Мой черновик'), findsOneWidget);
        return;
      }
      expect(label, findsOneWidget);
      if (unnamed) {
        expect(
          find.textContaining('Узел «ТК · 42.98000, 47.51000»'),
          findsOneWidget,
        );
        await t.tap(find.text('Отмена'));
        await t.pumpAndSettle();
        expect(deletes, 0);
        expect(find.text('Мой черновик'), findsOneWidget);
        expect(t.takeException(), isNull);
        return;
      }
      expect(find.textContaining('Узел «ТК-17»'), findsOneWidget);
      if (scenario == 'отмена и подтверждение') {
        await t.tap(find.text('Отмена'));
        await t.pumpAndSettle();
        expect(sheet, findsOneWidget);
        expect(find.text('Мой черновик'), findsOneWidget);
        await t.tap(icon);
        await t.pumpAndSettle();
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(deletes, 0);
        expect(find.text('Мой черновик'), findsOneWidget);
        await t.tap(icon);
        await t.pumpAndSettle();
      } else if (scenario == 'отзыв права') {
        rights.change({PermissionKey.heatingNetworkRead});
      } else {
        final edit = scenario == 'правка коллегой';
        bus.publish(
          RealtimeDomainEvent(
            entityType: 'network_node',
            action: edit ? RealtimeAction.update : RealtimeAction.delete,
            rawAction: edit ? 'update' : 'delete',
            entityData: edit
                ? {
                    'id': 7,
                    'updated_at': '2027-01-01T10:01:00Z',
                    'notes': 'Изменение',
                  }
                : null,
            entityId: '7',
            entityIdInt: 7,
            receivedAt: DateTime.now(),
          ),
        );
        await t.pumpAndSettle();
      }
      final confirm = find.widgetWithText(FilledButton, 'Удалить узел');
      final button = t.widget<FilledButton>(confirm);
      await t.tap(confirm);
      if (scenario == 'отмена и подтверждение') button.onPressed!();
      await t.pumpAndSettle();
      if (scenario == 'отмена и подтверждение') {
        expect(deletes, 1);
        expect(sheet, findsNothing);
        expect(find.text('Открыть'), findsOneWidget);
      } else {
        expect(deletes, 0);
        expect(sheet, findsOneWidget);
        expect(find.text('Мой черновик'), findsOneWidget);
        expect(
          find.textContaining(
            scenario == 'отзыв права' ? 'Нет права удалять' : 'Узел изменился',
          ),
          findsOneWidget,
        );
      }
      expect(t.takeException(), isNull);
    });
  }
}
