import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/management_company_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/screens/management_company_detail_screen.dart';
import 'package:teploservice_flutter/services/management_company_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';

class _Read extends Fake implements ManagementCompanyService {
  final reads = <Completer<ManagementCompanyResponse>>[];
  @override
  Future<ManagementCompanyResponse> getManagementCompany(String id) {
    expect(id, 'A');
    final read = Completer<ManagementCompanyResponse>();
    reads.add(read);
    return read.future;
  }
}

ManagementCompanyResponse _row(String name) => ManagementCompanyResponse(
  id: 'A',
  name: name,
  locationUUIDs: const [],
  createdAt: '2026-01-01',
);

DioException _missing() {
  final request = RequestOptions(path: '/management-companies/A');
  return DioException.badResponse(
    statusCode: 404,
    requestOptions: request,
    response: Response(requestOptions: request, statusCode: 404),
  );
}

void main() {
  for (final via404 in [false, true]) {
    testWidgets(
      'Изолированная карточка УК игнорирует запоздалый GET и закрывается по удалению, 404 = $via404',
      (t) async {
        final api = _Read();
        final bus = RealtimeEventBus();
        addTearDown(bus.dispose);
        final key = GlobalKey<NavigatorState>();
        await t.pumpWidget(
          ProviderScope(
            overrides: [
              realtimeEventBusProvider.overrideWithValue(bus),
              managementCompanyServiceProvider.overrideWithValue(api),
              permissionStateProvider.overrideWithBuild(
                (_, _) => const PermissionSnapshot(
                  isLoaded: true,
                  permissions: {PermissionKey.managementCompanyRead: true},
                ),
              ),
            ],
            child: MaterialApp(
              navigatorKey: key,
              home: const Scaffold(body: Text('Список')),
            ),
          ),
        );
        unawaited(
          key.currentState!.push(
            MaterialPageRoute<void>(
              builder: (_) => ManagementCompanyDetailScreen(
                company: _row('Первоначальная'),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(api.reads, hasLength(1));
        expect(find.byTooltip('Редактировать'), findsNothing);
        void reload() => bus.publishForRemoteReaders(
          RealtimeDomainEvent(
            entityType: 'management_company',
            entityId: 'A',
            action: RealtimeAction.reload,
            rawAction: 'reload',
            receivedAt: DateTime.now(),
          ),
        );
        reload();
        await t.pump(Duration.zero);
        expect(api.reads, hasLength(2));
        api.reads.last.complete(_row('Правка'));
        await t.pumpAndSettle();
        if (via404) {
          api.reads.first.completeError(_missing());
        } else {
          api.reads.first.complete(_row('Запоздалая'));
        }
        await t.pumpAndSettle();
        expect(find.text('Правка'), findsWidgets);
        expect(find.text('Запоздалая'), findsNothing);
        if (via404) {
          reload();
          await t.pump(Duration.zero);
          expect(api.reads, hasLength(3));
          api.reads.last.completeError(_missing());
        } else {
          bus.publish(
            RealtimeDomainEvent(
              entityType: 'management_company',
              entityId: 'A',
              action: RealtimeAction.delete,
              rawAction: 'delete',
              receivedAt: DateTime.now(),
            ),
          );
        }
        await t.pumpAndSettle();
        expect(find.text('Список'), findsOneWidget);
        expect(
          find.byType(ManagementCompanyDetailScreen, skipOffstage: false),
          findsNothing,
        );
      },
    );
  }
}
