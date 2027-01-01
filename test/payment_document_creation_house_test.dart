import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart'
    show OfflineOutboxDb;
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/widgets/house_selection_dialog.dart';

import 'support/action_rights.dart';

class _Local extends Fake implements SyncRepository {}

class _Queued extends Fake implements OfflineOutboxDb {}

class _Outbox extends Fake implements OfflineOutboxRepository {
  final documents = <Map<String, dynamic>>[];

  @override
  Future<OfflineOutboxDb> enqueue({
    required int organizationId,
    required int userId,
    String? idempotencyKey,
    required String operationType,
    required String title,
    required String endpoint,
    String method = 'POST',
    required Map<String, dynamic> payload,
    DateTime? clientCreatedAt,
    int? docId,
    double? amount,
    String? accountNumber,
  }) async {
    expect((organizationId, userId), (1, 2));
    expect((method, endpoint), ('POST', _docPath));
    expect(operationType, OutboxOperationType.cashierCreateDocument);
    documents.add(payload);
    return _Queued();
  }
}

const _old = 'Лесная, 1';
const _new = 'Сиреневая, 2';
const _hidden = 'Архивная, 3';
const _empty = 'Тихая, 4';
const _docPath = '/payment-documents/';

class _Fixture {
  final outbox = _Outbox();
  late final ActionRights rights;
  final calls = <RequestOptions>[];
  Iterable<RequestOptions> get writes => calls.where((r) => r.method == 'POST');
  Iterable<RequestOptions> get accounts =>
      calls.where((r) => r.path == '/accounts/');
  bool failAccounts = false;
  int? lastPageHouse;
  Completer<void>? holdFirst;
  bool created = false;

  Future<Object> reply(RequestOptions request) async {
    final params = request.queryParameters;
    switch (request.path) {
      case '/payment-documents/locations':
        return [
          {'id': 1, 'name': _old},
          if (created) {'id': 2, 'name': _new},
        ];
      case '/locations/':
        final q = params['q'] as String? ?? '';
        return [
          for (final house in [(1, _old), (2, _new), (3, _hidden), (4, _empty)])
            if (house.$2.contains(q) &&
                (house.$1 != 3 || params['off_balance'] != 'exclude'))
              {
                'id': house.$1,
                'name': house.$2,
                'latitude': 43,
                'longitude': 47,
                'created_at': '2026-01-01',
                'is_off_balance': house.$1 == 3,
              },
        ];
      case '/locations/count':
        return {'count': 3, 'house_kind_counts': {}};
      case '/accounts/':
        final house = params['location_id'] as int;
        if (lastPageHouse != null) {
          final start = params['skip'] as int;
          final count = start == 0 ? 1000 : 1;
          return [
            for (var i = 1; i <= count; i++)
              {
                'id': start + i,
                'location_id': start == 0 ? house : lastPageHouse,
                'account_number': 'ЛС-${start + i}',
              },
          ];
        }
        if (house == 1) await holdFirst?.future;
        if (failAccounts) {
          throw DioException(
            requestOptions: request,
            type: DioExceptionType.connectionError,
          );
        }
        return [
          if (house != 4)
            {
              'id': 100 + house,
              'location_id': house,
              'account_number': 'ЛС-0$house',
            },
        ];
      case _docPath:
        if (request.method == 'POST') {
          created = true;
          return {};
        }
        return {'items': [], 'total': 0};
      case '/payment-documents/periods':
        return ['2026-10-01'];
      default:
        return {};
    }
  }

  Future<void> open(
    WidgetTester t, {
    bool directory = true,
    bool narrow = false,
    bool offline = false,
  }) async {
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) async {
          calls.add(request);
          try {
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: await reply(request),
              ),
            );
          } on DioException catch (e) {
            handler.reject(e);
          }
        },
      ),
    );
    final bus = RealtimeEventBus();
    addTearDown(bus.dispose);
    rights = ActionRights({
      PermissionKey.accountCreate,
      PermissionKey.accountRead,
      if (directory) PermissionKey.savedLocationRead,
    });
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = narrow ? const Size(360, 740) : const Size(1100, 900);
    addTearDown(t.view.reset);
    if (narrow) {
      t.platformDispatcher.textScaleFactorTestValue = 1.25;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    }
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          locationServiceProvider.overrideWithValue(
            LocationService(dio, _Local()),
          ),
          permissionStateProvider.overrideWith(() => rights),
          realtimeEventBusProvider.overrideWithValue(bus),
          isOfflineProvider.overrideWithValue(offline),
          canEditOfflineProvider.overrideWithValue(offline),
          offlineOutboxRepositoryProvider.overrideWithValue(outbox),
          outboxActorScopeProvider.overrideWithValue(
            const OutboxActorScope(organizationId: 1, userId: 2),
          ),
          outboxSummaryProvider.overrideWith(
            (_) => Stream.value(const OutboxSummary()),
          ),
          outboxSyncActivityProvider.overrideWith((_) => const Stream.empty()),
          outboxActiveItemsProvider.overrideWith((_) => Stream.value(const [])),
          serverReachabilityProvider.overrideWithBuild(
            (_, _) => ServerReachability.reachable,
          ),
        ],
        child: const MaterialApp(home: PaymentDocumentsScreen()),
      ),
    );
    await t.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

final _create = find.byTooltip('Создать платёжный документ');
final _house = find.byKey(const Key('create_document_house'));
final _account = find.byType(DropdownButtonFormField<int>);
final _submit = find.text('Создать');

void main() {
  late _Fixture f;
  setUp(() => f = _Fixture());

  testWidgets(
    'Первый ПД другого дома доступен при непустом фильтре документов',
    (t) async {
      await f.open(t);
      await _tap(t, find.text('Период'));
      await _tap(t, find.text('Октябрь 2026').last);
      await _tap(t, find.text('Дом'));
      expect(find.text(_new), findsNothing);
      expect(f.calls.where((r) => r.path == '/locations/'), isEmpty);
      await _tap(t, find.text(_old));
      await _tap(t, _create);
      expect(f.accounts.single.queryParameters['location_id'], 1);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(_old),
        ),
        findsOneWidget,
      );
      await _tap(t, _account.last);
      await _tap(t, find.text('ЛС-01').last);
      await _tap(
        t,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(_old),
        ),
      );
      expect(
        find.text(_new),
        findsOneWidget,
        reason: 'Доступен активный дом без ПД',
      );
      expect(find.byType(HouseSelectionDialog), findsOneWidget);
      expect(find.text(_hidden), findsNothing);
      await t.enterText(
        find.descendant(
          of: find.byType(HouseSelectionDialog),
          matching: find.byType(TextField),
        ),
        'Сиреневая',
      );
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      final rows = f.calls.where((r) => r.path == '/locations/');
      expect(rows.last.queryParameters['q'], 'Сиреневая');
      expect(
        rows.every((r) => r.queryParameters['off_balance'] == 'exclude'),
        isTrue,
      );
      await _tap(t, find.text(_new).last);
      expect(f.accounts.last.queryParameters['location_id'], 2);
      expect(f.accounts.last.queryParameters['off_balance'], 'exclude');
      expect(find.text('ЛС-01'), findsNothing);
      await _tap(t, _submit);
      expect(f.writes, isEmpty);
      await _tap(t, _account);
      await _tap(t, find.text('ЛС-02').last);
      await _tap(t, _submit);
      expect(f.writes.single.path, _docPath);
      expect(f.writes.single.data, {
        'account_id': 102,
        'period_date': '2026-10-01',
      });
      expect(
        f.calls
            .lastWhere((r) => r.path == _docPath && r.method == 'GET')
            .queryParameters['location_id'],
        1,
      );
      await _tap(t, find.text(_old));
      expect(find.text(_new), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Ошибка загрузки ЛС, повтор и дом без счетов на узком экране', (
    t,
  ) async {
    f.failAccounts = true;
    await f.open(t, narrow: true);
    await _tap(t, _create);
    await _tap(t, _house);
    await _tap(t, find.text(_new).last);
    expect(
      find.textContaining('Не удалось загрузить лицевые счета'),
      findsOneWidget,
    );
    expect(find.textContaining('Нет подключения к интернету'), findsOneWidget);
    expect(find.textContaining('нет доступных лицевых'), findsNothing);
    expect(_account, findsNothing);
    f.failAccounts = false;
    await _tap(t, find.text('Повторить').last);
    expect(f.accounts.map((e) => e.queryParameters['location_id']), [2, 2]);
    await _tap(t, _account);
    await _tap(t, find.text('ЛС-02').last);
    await _tap(t, _house);
    await _tap(t, find.text(_empty).last);
    expect(find.textContaining('нет доступных лицевых'), findsOneWidget);
    expect(_account, findsNothing);
    await _tap(t, _submit);
    expect(f.writes, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('Чужой ЛС на второй странице блокирует выбор до повтора', (
    t,
  ) async {
    f.lastPageHouse = 1;
    await f.open(t);
    await _tap(t, _create);
    await _tap(t, _house);
    await _tap(t, find.text(_new).last);
    expect(_account, findsNothing);
    expect(
      find.textContaining('Не удалось загрузить лицевые счета'),
      findsOneWidget,
    );
    f.lastPageHouse = 2;
    await _tap(t, find.text('Повторить'));
    expect(f.accounts.map((e) => e.queryParameters['skip']), [
      0,
      1000,
      0,
      1000,
    ]);
    final dropdown = t.widget<DropdownButton<int>>(
      find.byType(DropdownButton<int>),
    );
    expect(dropdown.items, hasLength(1001));
    expect(dropdown.items!.last.value, 1001);
    expect(f.writes, isEmpty);
  });

  testWidgets('Запоздалый ответ ЛС прежнего дома не меняет выбор', (t) async {
    f.holdFirst = Completer<void>();
    await f.open(t);
    await _tap(t, _create);
    await _tap(t, _house);
    // Пока крутится индикатор загрузки ЛС, ждём только анимации диалога.
    for (final target in [find.text(_old).last, _house]) {
      await t.tap(target);
      await t.pump();
      await t.pump(const Duration(milliseconds: 550));
      await t.pump();
    }
    expect(f.accounts.single.queryParameters['location_id'], 1);
    await t.tap(find.text(_new).last);
    await t.pumpAndSettle();
    await _tap(t, _account);
    await _tap(t, find.text('ЛС-02').last);
    f.holdFirst!.complete();
    await t.pumpAndSettle();
    await _tap(t, _submit);
    expect(f.writes.single.data['account_id'], 102);
  });

  testWidgets('Без права на справочник доступны только дома из ПД', (t) async {
    await f.open(t, directory: false);
    await _tap(t, _create);
    expect(
      find.textContaining('нужен доступ к справочнику домов'),
      findsOneWidget,
    );
    await _tap(t, _house);
    expect(find.text(_new), findsNothing);
    expect(f.calls.where((r) => r.path == '/locations/'), isEmpty);
    await _tap(t, find.text(_old).last);
    await _tap(t, _account);
    await _tap(t, find.text('ЛС-01').last);
    await _tap(t, _submit);
    expect(f.writes.single.data['account_id'], 101);
  });

  testWidgets('После отзыва прав ответ на прежний запрос ЛС не открывается', (
    t,
  ) async {
    f.holdFirst = Completer<void>();
    await f.open(t);
    await _tap(t, _create);
    await _tap(t, _house);
    await t.tap(find.text(_old).last);
    await t.pump();
    await t.pump(const Duration(milliseconds: 550));
    await t.pump();
    expect(f.accounts.single.queryParameters['location_id'], 1);
    f.rights.change({});
    f.holdFirst!.complete();
    await t.pumpAndSettle();
    expect(_account, findsNothing);
    expect(find.textContaining('Доступ изменился'), findsOneWidget);
    await _tap(t, _submit);
    expect(f.writes, isEmpty);
    expect(f.outbox.documents, isEmpty);
  });

  testWidgets('В офлайне первый ПД сохраняется только в очередь', (t) async {
    await f.open(t, offline: true);
    await _tap(t, _create);
    await _tap(t, _house);
    await _tap(t, find.text(_new).last);
    await _tap(t, _account);
    await _tap(t, find.text('ЛС-02').last);
    await _tap(t, _submit);
    expect(f.outbox.documents.single['account_id'], 102);
    expect(f.writes, isEmpty);
    expect(find.textContaining('после синхронизации'), findsOneWidget);
  });
}
