import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/heating_network_service.dart';
import 'package:teploservice_flutter/models/heating_network_models.dart';
import 'package:teploservice_flutter/widgets/heating_network/network_node_sheet.dart';
import 'offline/fake_adapter.dart';
import 'pipe_segment_precision_test.dart' as form;

void main() {
  testWidgets('Очистка названий и года доходит через Drift в пакет теплосети', (
    t,
  ) async {
    final pipeResult = await form.openSegment(
      t,
      installYear: 1997,
      overhaulYear: 2016,
    );
    await t.enterText(find.widgetWithText(TextField, 'Учебная трасса'), '');
    final field = find.byKey(const ValueKey('pipe_install_year_field'));
    await t.scrollUntilVisible(
      field,
      360,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(field);
    await t.pumpAndSettle();
    await t.tap(find.text('Очистить'));
    await t.pumpAndSettle();
    await form.save(t);
    final pipe = pipeResult()!;
    const node = NetworkNodeModel(
      localUuid: 'start',
      nodeType: NetworkNodeType.heatChamber,
      latitude: 42.97,
      longitude: 47.49,
      name: 'ТК-1',
    );
    NetworkNodeSheetResult? result;
    await t.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showModalBottomSheet<NetworkNodeSheetResult>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) =>
                        const NetworkNodeSheet(node: node, canWrite: true),
                  );
                },
                child: const Text('ТК'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('ТК'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'ТК-1'), '');
    await t.tap(find.text('Сохранить'));
    await t.pumpAndSettle();
    final saved = result!.savedNode;
    await t.runAsync(() async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = SyncRepository(db);
      const base = '2027-01-01T10:00:00.123400Z';
      final before = node.copyWith(backendId: 1, updatedAt: base);
      final oldPipe = pipe.copyWith(
        backendId: 3,
        updatedAt: base,
        name: 'Учебная трасса',
        installYear: 1997,
      );
      await repo.upsertServerNetworkGraph(
        [
          before,
          before.copyWith(localUuid: 'end', backendId: 2, latitude: 42.9735),
        ],
        [oldPipe],
      );
      await repo.saveLocalNetworkMutation(
        upsertNodes: [saved.copyWith(backendId: 1, updatedAt: base)],
        upsertSegments: [pipe.copyWith(backendId: 3, updatedAt: base)],
      );
      final pending = await repo.getPendingHeatingNetworkChanges();
      final server = FakeAdapter()
        ..on(
          'POST',
          '/api/v1/heating-network/batch-sync',
          (_) => const FakeReply(200, {}),
        );
      final dio = fakeDio(server);
      addTearDown(dio.close);
      await HeatingNetworkService(dio, repo).batchSync(
        nodes: pending.pendingNodes,
        segments: pending.pendingSegments,
      );
      final body = server.requests.last.data as Map;
      final segment = body['segments'].single as Map;
      expect(segment['install_year'], isNull);
      expect(segment['overhaul_year'], 2016);
      expect(segment['name'], isNull);
      expect(body['nodes'].single['name'], isNull);
      expect(pending.pendingNodes.single.name, isNull);
      expect(pending.pendingSegments.single.name, isNull);
    });
  });
}
