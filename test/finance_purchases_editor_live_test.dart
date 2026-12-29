import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/purchases/screens.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

typedef _Json = Map<String, dynamic>;
const _rights = {'purchase.create': true, 'incident.read': true};
const _today = '2026-07-14';

class _FakeSync extends FinanceSync {
  @override
  bool offline = false;
  @override
  bool get denied => false;
  @override
  DateTime? get snapshotTime => null;
  @override
  int get pending => 0;
  @override
  Future<_Json?> readDraft(String key) async => null;
  @override
  Future<void> saveDraft(String key, _Json value) async {}
  @override
  Future<void> deleteDraft(String key) async {}
  @override
  void openQueue(BuildContext context) {}
  @override
  void reconnect() {}
}

class _Api extends FinanceApi {
  _Api() : super(Dio());
  int version = 5;
  final reads = <String>[];
  final writes = <String>[];

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    reads.add(path);
    switch (path) {
      case '/context':
        return <String, dynamic>{
          'organization_id': 7,
          'permissions': _rights.keys.toList(),
          'today': _today,
        };
      case '/purchases':
        return <_Json>[];
      case '/purchases/52':
        return <String, dynamic>{
          'id': 52,
          'version': version,
          'revision': 1,
          'incident_id': 418,
          'title': 'Трос',
          'reason': 'Замена',
          'author_name': 'Мастер',
          'address': 'Дом 1',
          'status': 'draft',
          'status_label': 'Черновик',
          'object_name': 'Лифт',
          'house_id': 1,
          'needed_on': _today,
          'direction': 'uk',
          'supplier': 'На выборе',
          'total_cents': 12500,
          'actions': ['edit'],
          'items': [
            <String, dynamic>{
              'name': 'Трос',
              'kind': 'item',
              'unit': 'м',
              'quantity_milli': 1000,
              'price_cents': 12500,
              'tax_included': true,
            },
          ],
        };
      case '/purchases/incident/418':
        return <String, dynamic>{
          'id': 418,
          'title': 'Ремонт',
          'closed': false,
          'both': false,
          'houses': [
            <String, dynamic>{'id': 1, 'name': 'Дом 1'},
          ],
          'objects': [],
        };
    }
    throw StateError(path);
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    writes.add(path);
    throw StateError(path);
  }

  @override
  Future<dynamic> put(String path, [Object? data]) async {
    writes.add(path);
    throw StateError(path);
  }
}

Future<void> _open(WidgetTester tester, _Api api, {int? incident}) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) =>
              const PermissionSnapshot(permissions: _rights, isLoaded: true),
        ),
        if (incident != null) ...[
          offlineIdentityProvider.overrideWithBuild(
            (_, _) => (org: 7, user: 12, suffix: '_test', folder: 'server'),
          ),
          allIncidentsProvider.overrideWith(
            (_) => Stream.value([
              IncidentResponse(
                id: incident,
                localUUID: '2c1f86af-1eb2-4338-ac09-88256ee1867d',
              ),
            ]),
          ),
        ],
      ],
      child: MaterialApp(
        home: Consumer(
          builder: (_, ref, _) {
            if (incident == null) return const PurchasesScreen(purchaseId: 52);
            if (!ref.watch(allIncidentsProvider).hasValue) {
              return const SizedBox.shrink();
            }
            return PurchasesScreen(incidentId: incident, create: true);
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String value) async {
  final field = find.widgetWithText(TextFormField, 'Обоснование и дополнения');
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Live · неизменная версия сохраняет ввод, новая блокирует перезапись',
    (tester) async {
      final api = _Api();
      final sync = _FakeSync();
      addTearDown(sync.dispose);
      bindFinanceSync(api, sync);
      await _open(tester, api);
      await _tap(tester, 'Исправить смету и обоснование');
      await _type(tester, 'Замена троса в подъезде');
      final button = find.widgetWithText(FilledButton, 'Составить заявление');
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.text('Замена троса в подъезде'), findsOneWidget);
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
      api.version++;
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Закупка изменилась'), findsOneWidget);
      expect(find.text('Замена троса в подъезде'), findsOneWidget);
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(api.writes, isEmpty);
    },
  );

  testWidgets(
    'Live · локальный инцидент сохраняет черновик до синхронизации, без автоотправки',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final api = _Api();
      final sync = _FakeSync()..offline = true;
      addTearDown(sync.dispose);
      bindFinanceSync(api, sync);
      await _open(tester, api, incident: -7);
      await _type(tester, 'Нужна новая запчасть');
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.textContaining('Инцидент ещё не синхронизирован'),
        findsOneWidget,
      );
      expect(api.reads.where((p) => p.contains('-7')), isEmpty);
      sync.offline = false;
      sync.changed();
      await tester.pumpAndSettle();
      final button = find.widgetWithText(FilledButton, 'Составить заявление');
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await _open(tester, api, incident: 418);
      expect(find.text('Нужна новая запчасть'), findsNothing);
      await _tap(tester, 'Восстановить');
      expect(find.text('Нужна новая запчасть'), findsOneWidget);
      expect(api.writes, isEmpty);
    },
  );
}
