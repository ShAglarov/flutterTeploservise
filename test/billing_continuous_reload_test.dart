import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/accounts_list_screen.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/money_format.dart';
import 'package:teploservice_flutter/widgets/ios_ui.dart';

const _interim = 'Промежуточные итоги · список обновляется';

void _expectStats(int generation) {
  void check(String label, double value) {
    final card = find.ancestor(
      of: find.text(label),
      matching: find.byType(IosGlassCard),
    );
    expect(
      find.descendant(of: card, matching: find.text(formatRubForUi(value))),
      findsOneWidget,
    );
  }

  expect(find.text('Обновляем итоги…'), findsNothing);
  check('Начислено', 1000.27);
  check('Оплачено', generation + 0.01);
  check('Общий долг', 1000.26 - generation);
}

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {PermissionKey.accountRead: true},
  );
  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

class _Link extends ServerReachabilityNotifier {
  _Link() : super(() async => false);
  @override
  ServerReachability build() => ServerReachability.reachable;
  void disconnect() => state = ServerReachability.unreachable;
}

class _Screen {
  _Screen(this.documents);
  final bool documents;
  String get endpoint => documents ? '/payment-documents/' : '/accounts/';
  final bus = RealtimeEventBus();
  final dio = Dio();
  final permissions = _Permissions();
  final link = _Link();
  Completer<void>? holdStats;
  Completer<void>? holdPage;
  int session = 1;
  int? denyStats;
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final requests = <RequestOptions>[];
  Iterable<RequestOptions> get lists =>
      requests.where((r) => r.path == endpoint);
  int generation = 0;
  int active = 0, peak = 0;
  int aggregate = 0;

  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(1280, 960);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(bus.dispose);
    addTearDown(dio.close);
    addTearDown(db.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) async {
          requests.add(request);
          final issued = generation;
          final row = {
            'id': 42,
            'account_id': 7,
            'account_number': 'TEST-7',
            'fio': 'Редакция $issued',
            'period_date': '2026-01-01',
            'location_id': 2,
            'total_paid': issued + 0.01,
            'total_charged': 1000.27,
            'total_debt_end': 1000.26 - issued,
          };
          Object data = [];
          if (request.path == endpoint) {
            final wait = holdPage;
            active++;
            if (active > peak) peak = active;
            if (issued > 0) {
              await Future<void>.delayed(const Duration(seconds: 1));
            }
            await wait?.future;
            active--;
            data = documents
                ? {
                    'items': [row],
                    'total': 1,
                  }
                : [row];
          } else if (request.path.endsWith('/statistics')) {
            if (issued > 0) {
              await Future<void>.delayed(const Duration(seconds: 1));
            }
            await holdStats?.future;
            aggregate++;
            if (denyStats == issued) {
              handler.reject(
                DioException(
                  requestOptions: request,
                  response: Response(requestOptions: request, statusCode: 403),
                  type: DioExceptionType.badResponse,
                ),
              );
              return;
            }
            data = {
              'total_paid': issued + 0.01,
              'total_charged': 1000.27,
              'total_debt': 1000.26 - issued,
            };
          }
          handler.resolve(
            Response(requestOptions: request, data: data, statusCode: 200),
          );
        },
      ),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          tenantSessionProvider.overrideWith((_) => session),
          dioProvider.overrideWithValue(dio),
          realtimeEventBusProvider.overrideWithValue(bus),
          permissionStateProvider.overrideWith(() => permissions),
          noNetworkInterfaceProvider.overrideWithValue(false),
          canReadOfflineProvider.overrideWithValue(true),
          canEditOfflineProvider.overrideWithValue(true),
          serverReachabilityProvider.overrideWith(() => link),
          outboxSummaryProvider.overrideWith(
            (_) => Stream.value(const OutboxSummary()),
          ),
          outboxActiveItemsProvider.overrideWith((_) => Stream.value(const [])),
          syncActivityProvider.overrideWith((_) => const Stream.empty()),
          outboxSyncActivityProvider.overrideWith((_) => const Stream.empty()),
        ],
        child: MaterialApp(
          home: documents
              ? const PaymentDocumentsScreen(accountId: 7)
              : const AccountsListScreen(),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Редакция 0'), findsOneWidget);
  }

  Future<void> signal(WidgetTester t) async {
    generation++;
    final type = documents ? 'payment_document' : 'account';
    bus.publishForRemoteReaders(
      RealtimeDomainEvent(
        entityType: type,
        entityId: '42',
        action: RealtimeAction.reload,
        rawAction: 'reload',
        changes: const {'point_reload': true},
        affectedIds: const [42],
        affectedScopes: [type],
        receivedAt: DateTime.now(),
      ),
    );
    await t.pump();
    await t.pump();
  }

  Future<void> burst(WidgetTester t, int count) async {
    for (var i = 0; i < count; i++) {
      await signal(t);
      await tick(t);
    }
  }

  Future<void> tick(WidgetTester t) async {
    await t.pump(const Duration(milliseconds: 500));
    await t.pump();
    await t.pump();
  }

  int visible(WidgetTester t) {
    final text = t.widget<Text>(find.textContaining('Редакция ').first);
    return int.parse(text.data!.split(' ').last);
  }
}

void main() {
  for (final documents in [true, false]) {
    final name = documents ? 'ПД' : 'ЛС';
    testWidgets(
      '$name — 24 уведомления за 12 секунд, каждый список грузится секунду',
      (t) async {
        final f = _Screen(documents);
        await f.open(t);
        final seen = <int>[];
        var totalsVisible = 0;
        final interimVersions = <int>{};
        for (var event = 1; event <= 24; event++) {
          await f.signal(t);
          await f.tick(t);
          seen.add(f.visible(t));
          if (documents &&
              seen.last > 0 &&
              find.text('Обновляем итоги…').evaluate().isEmpty &&
              find.text('Начислено').evaluate().isNotEmpty) {
            totalsVisible++;
            _expectStats(seen.last);
            expect(find.text(_interim), findsOneWidget);
            interimVersions.add(seen.last);
          }
        }
        for (var i = 0; i < 10; i++) {
          await f.tick(t);
        }
        expect(f.visible(t), 24);
        debugPrint(
          '$name · видимые редакции $seen · GET ${f.lists.length}, параллельно ${f.peak}',
        );
        expect(
          seen.toSet().length,
          greaterThan(4),
          reason: 'Показано в потоке: $seen, максимум GET: ${f.peak}',
        );
        expect(seen, orderedEquals([...seen]..sort()));
        expect(f.peak, 1);
        expect(f.lists.length, lessThanOrEqualTo(14));
        expect(
          f.lists.skip(1).every((r) => r.extra[offlineBypassExtraKey] == true),
          isTrue,
        );
        if (documents) {
          expect(
            f.lists.every((r) => r.queryParameters['account_id'] == 7),
            isTrue,
          );
          expect(totalsVisible, greaterThan(0));
          expect(interimVersions.length, greaterThan(2));
          expect(find.text(_interim), findsNothing);
          _expectStats(24);
          expect(f.aggregate, f.lists.length);
          expect(find.text('Обновляем итоги…'), findsNothing);
        }
        await t.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('$name — отзыв прав блокирует текущий ответ и повтор', (
      t,
    ) async {
      final f = _Screen(documents);
      await f.open(t);
      await f.signal(t);
      await f.signal(t);
      f.permissions.revoke();
      await t.pump();
      await f.signal(t);
      for (var i = 0; i < 6; i++) {
        await f.tick(t);
      }
      expect(f.lists, hasLength(2));
      expect(find.textContaining('Редакция '), findsNothing);
      expect(find.textContaining('Нет доступа'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('$name — после потери связи повтор может читать офлайн-копию', (
      t,
    ) async {
      final f = _Screen(documents);
      await f.open(t);
      await f.signal(t);
      await f.signal(t);
      f.link.disconnect();
      for (var i = 0; i < 10; i++) {
        await f.tick(t);
      }
      expect(f.lists, hasLength(3));
      expect(f.lists.elementAt(1).extra[offlineBypassExtraKey], isTrue);
      expect(f.lists.last.extra[offlineBypassExtraKey], isNot(true));
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('ПД — смена поиска опережает повтор и отбрасывает прежнее окно', (
    t,
  ) async {
    final f = _Screen(true);
    await f.open(t);
    await f.signal(t);
    await t.enterText(find.byType(TextField).first, 'TEST-7');
    await f.signal(t);
    await f.tick(t);
    expect(f.lists, hasLength(3));
    expect(f.lists.last.queryParameters['search'], 'TEST-7');
    expect(f.lists.last.extra[offlineBypassExtraKey], isTrue);
    await f.tick(t);
    expect(find.text('Редакция 1'), findsNothing);
    for (var i = 0; i < 5; i++) {
      await f.tick(t);
    }
    expect(f.visible(t), 2);
    expect(f.lists, hasLength(3));
    expect(f.requests.last.queryParameters['search'], 'TEST-7');
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('ПД — зависшая сводка не останавливает поступление новых строк', (
    t,
  ) async {
    final f = _Screen(true);
    await f.open(t);
    f.holdStats = Completer<void>();
    await f.signal(t);
    await f.signal(t);
    for (var i = 0; i < 10; i++) {
      await f.tick(t);
    }
    expect(f.visible(t), 2);
    expect(find.text('Обновляем итоги…'), findsOneWidget);
    f.holdStats!.complete();
    for (var i = 0; i < 4; i++) {
      await f.tick(t);
    }
    expect(find.text('Обновляем итоги…'), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('ПД — по одному сигналу во время каждой сверки, без пачек', (
    t,
  ) async {
    final f = _Screen(true);
    await f.open(t);
    await f.signal(t);
    final versions = <int>{};
    // Каждый следующий сигнал приходит строго один раз за окно. Первый GET
    // статистики идёт после списка, парный может стартовать вместе с ним.
    var notified = 0;
    for (var i = 0; i < 32; i++) {
      final count = f.requests
          .where((r) => r.path.endsWith('/statistics'))
          .length;
      if (count > 1 && count > notified && f.generation < 9) {
        notified = count;
        await f.signal(t);
      }
      await f.tick(t);
      if (find.text(_interim).evaluate().isNotEmpty) {
        _expectStats(f.visible(t));
        versions.add(f.visible(t));
      }
    }
    expect(f.generation, 9);
    expect(
      versions.length,
      greaterThan(2),
      reason: 'Промежуточные редакции $versions',
    );
    expect(f.peak, 1);
    expect(f.lists, hasLength(10));
    expect(f.aggregate, f.lists.length);
    expect(find.text(_interim), findsNothing);
    _expectStats(9);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('ПД — фильтр долга сразу скрывает итоги других документов', (
    t,
  ) async {
    final f = _Screen(true);
    await f.open(t);
    _expectStats(0);
    f.generation = 1;
    await t.tap(find.text('Должники'));
    await t.pump();
    expect(find.text('Общий долг'), findsNothing);
    expect(find.text('Редакция 0'), findsNothing);
    await t.pumpAndSettle();
    await f.tick(t);
    await f.tick(t);
    expect(f.visible(t), 1);
    _expectStats(1);
    await t.pumpWidget(const SizedBox.shrink());
  });

  for (final leave in ['поиск', 'права', 'сессия']) {
    testWidgets(
      'ПД — ранняя парная сводка не раскрывается после смены, $leave',
      (t) async {
        final f = _Screen(true);
        await f.open(t);
        await f.burst(t, 3);
        final page = f.holdPage = Completer<void>();
        await f.signal(t);
        for (var i = 0; i < 4; i++) {
          await f.tick(t);
        }
        expect(f.aggregate, 3);
        expect(f.visible(t), 1);
        expect(find.text('Обновляем итоги…'), findsOneWidget);
        expect(find.text(formatRubForUi(996.26)), findsNothing);
        f.holdPage = null;
        f.generation = 5;
        if (leave == 'поиск') {
          await t.enterText(find.byType(TextField).first, 'TEST-7');
        } else if (leave == 'права') {
          f.permissions.revoke();
        } else {
          final scope = ProviderScope.containerOf(
            t.element(find.byType(PaymentDocumentsScreen)),
          );
          f.session++;
          scope.invalidate(tenantSessionProvider);
        }
        await t.pump();
        page.complete();
        await t.pumpAndSettle();
        await f.tick(t);
        await f.tick(t);
        expect(find.text('Редакция 4'), findsNothing);
        expect(find.text(formatRubForUi(996.26)), findsNothing);
        expect(find.text(_interim), findsNothing);
        if (leave == 'поиск') {
          expect(f.visible(t), 5);
          _expectStats(5);
        } else {
          expect(find.textContaining('Нет доступа'), findsOneWidget);
          expect(find.text('Общий долг'), findsNothing);
          expect(f.lists, hasLength(3));
        }
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'ПД — отказ сводки сразу закрывает строки, пока второй ответ в пути',
    (t) async {
      final f = _Screen(true)..denyStats = 4;
      await f.open(t);
      await f.burst(t, 3);
      final page = f.holdPage = Completer<void>();
      await f.burst(t, 1);
      await f.tick(t);
      await f.tick(t);
      expect(f.aggregate, 3);
      expect(find.text('Общий долг'), findsNothing);
      expect(find.text('Не удалось загрузить документы'), findsOneWidget);
      expect(find.textContaining('Редакция '), findsNothing);
      page.complete();
      await t.pumpAndSettle();
      expect(find.textContaining('Редакция '), findsNothing);
      expect(find.text('Общий долг'), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'ПД — промежуточный долг скрыт после приёма более новой страницы',
    (t) async {
      final f = _Screen(true);
      await f.open(t);
      await f.burst(t, 6);
      expect(find.text(_interim), findsOneWidget);
      _expectStats(4);
      final stats = f.holdStats = Completer<void>();
      await f.tick(t);
      await f.tick(t);
      expect(f.visible(t), 6);
      expect(find.text(_interim), findsNothing);
      expect(find.text('Обновляем итоги…'), findsOneWidget);
      stats.complete();
      await t.pumpAndSettle();
      _expectStats(6);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'ПД — на узком экране промежуточный итог помечается до окончания потока',
    (t) async {
      final f = _Screen(true);
      await f.open(t);
      t.view.physicalSize = const Size(390, 844);
      await t.pumpAndSettle();
      await f.burst(t, 6);
      expect(find.text(_interim), findsOneWidget);
      expect(find.text(formatRubForUi(996.26)), findsWidgets);
      await f.tick(t);
      await f.tick(t);
      expect(find.text(_interim), findsNothing);
      expect(find.text(formatRubForUi(994.26)), findsWidgets);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
