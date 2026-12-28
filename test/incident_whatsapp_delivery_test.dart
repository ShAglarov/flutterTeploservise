import 'dart:async';

import 'package:dio/dio.dart' show InterceptorsWrapper;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/incident_whatsapp_delivery.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import 'incident_whatsapp_test_binding.dart';
import 'offline/fake_adapter.dart';

const _path = '/api/v1/incidents/42/whatsapp/deliveries';
IncidentComment _comment(
  int id, {
  int incident = 42,
  String? status,
  bool system = false,
}) => IncidentComment(
  id: id,
  incidentId: incident,
  text: 'Тест',
  createdAt: '2026-01-01',
  localOutboxStatus: status,
  isSystemMessage: system,
);

void main() {
  installIncidentWhatsappTestBinding();
  late FakeAdapter api;
  late FakeReply reply;
  late Map<int, int> builds;
  final org = NotifierProvider<_Org, int>(_Org.new);
  setUp(() {
    builds = {};
    api = FakeAdapter();
    reply = const FakeReply(200, {'items': []});
    api.on('GET', _path, (_) => reply);
  });

  Future<void> open(
    WidgetTester tester,
    List<IncidentComment> comments, {
    bool read = true,
    bool offline = false,
    List<int>? visible,
  }) async {
    final dio = fakeDio(api);
    addTearDown(dio.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          currentOrganizationProvider.overrideWithBuild(
            (ref, _) => ref.watch(org),
          ),
          tenantSessionProvider.overrideWithValue(1),
          permissionStateProvider.overrideWithBuild(
            (_, _) => PermissionSnapshot(
              isLoaded: true,
              permissions: {
                PermissionKey.incidentRead: true,
                PermissionKey.incidentCommentRead: read,
              },
            ),
          ),
          isOfflineProvider.overrideWithValue(offline),
        ],
        child: MaterialApp(
          home: Column(
            children: [
              for (final index
                  in visible ?? List.generate(comments.length, (i) => i))
                Consumer(
                  builder: (_, ref, _) {
                    builds[index] = (builds[index] ?? 0) + 1;
                    final value = watchWhatsappDelivery(
                      ref,
                      42,
                      comments,
                      index,
                    );
                    return Text(
                      '$index:${value == null ? '-' : '${value.queued},${value.sent},${value.read}'}',
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'При добавлении сообщения отметка у соседней реплики не исчезает до ответа сервера',
    (tester) async {
      final rows = [_comment(3)];
      reply = const FakeReply(200, {
        'items': [
          {'comment_id': 3, 'sent': 1},
        ],
      });
      await open(tester, rows);
      expect(find.text('0:0,1,0'), findsOneWidget);
      final previous = tester.element(find.byType(Consumer).last);
      final client = ProviderScope.containerOf(
        previous,
        listen: false,
      ).read(dioProvider);
      final allowed = Completer<void>();
      client.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            await allowed.future;
            handler.next(options);
          },
        ),
      );
      reply = const FakeReply(200, {
        'items': [
          {'comment_id': 3, 'read': 1},
        ],
      });
      rows.add(_comment(4));
      previous.markNeedsBuild();
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('0:0,1,0'), findsOneWidget);
      allowed.complete();
      await tester.pumpAndSettle();
      expect(find.text('0:0,0,1'), findsOneWidget);
    },
  );

  testWidgets(
    'Один запрос на видимые реплики, без локальных сообщений и без офлайн-кэша',
    (tester) async {
      reply = const FakeReply(200, {
        'items': [
          {'comment_id': 3, 'queued': 1},
          {'comment_id': 7, 'sent': 2},
          {'comment_id': 12, 'read': 1},
        ],
      });
      await open(tester, [
        _comment(3),
        _comment(7),
        _comment(-3),
        _comment(12, incident: 43),
        _comment(5, status: 'failed_needs_review'),
        _comment(6, system: true),
      ]);
      final request = api.requests.single;
      expect(request.queryParameters['comment_ids'], '3,7');
      expect(request.headers['Cache-Control'], 'no-store');
      for (final flag in [
        offlineNoStoreExtraKey,
        offlineSkipFallbackExtraKey,
        retrySkipExtraKey,
        httpOnlyExtraKey,
      ]) {
        expect(request.extra[flag], isTrue);
      }
      expect(find.text('0:1,0,0'), findsOneWidget);
      expect(find.text('1:0,2,0'), findsOneWidget);
      expect(find.text('3:-'), findsOneWidget);
      final before = builds[1];
      reply = const FakeReply(200, {
        'items': [
          {'comment_id': 3, 'sent': 1},
          {'comment_id': 7, 'sent': 2},
        ],
      });
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(builds[1], before);
      expect(find.text('0:0,1,0'), findsOneWidget);
      reply = const FakeReply(200, {
        'items': [
          {'comment_id': 3, 'read': 1},
          {'comment_id': 7, 'read': 2},
        ],
      });
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text('0:0,0,1'), findsOneWidget);
      await tester.pump(const Duration(minutes: 1));
      expect(api.requests, hasLength(3));
    },
  );

  testWidgets('Нет запроса без права видеть комментарии', (tester) async {
    await open(tester, [_comment(1)], read: false);
    expect(api.requests, isEmpty);
  });

  testWidgets('Прочтения обновляют реплику до смены общего статуса группы', (
    tester,
  ) async {
    FakeReply result(int delivered, int read) => FakeReply(200, {
      'items': [
        {
          'comment_id': 1,
          if (read == 7)
            'read': 1
          else if (delivered == 7)
            'delivered': 1
          else
            'sent': 1,
          'group_progress': {'total': 7, 'delivered': delivered, 'read': read},
        },
      ],
    });
    reply = result(6, 1);
    await open(tester, [_comment(1)]);
    final before = builds[0]!;
    reply = result(6, 2);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(builds[0], greaterThan(before));
    expect(find.text('0:0,1,0'), findsOneWidget);
    final after = builds[0];
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(builds[0], after);
    reply = result(7, 2);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    reply = result(7, 7);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('0:0,0,1'), findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    expect(api.requests, hasLength(5));
  });

  test(
    'Счётчики группы отделены от чатов, ошибочные значения игнорируются',
    () {
      WhatsappDeliverySummary parse(Object? value) =>
          WhatsappDeliverySummary.fromJson({
            'sent': 1,
            'read': 1,
            'group_progress': value,
          });
      final valid = parse({'total': 7, 'delivered': 6, 'read': 2});
      expect(valid.total, 2);
      expect(valid.groupProgress, (total: 7, delivered: 6, read: 2));
      for (final data in [
        null,
        {},
        'invalid',
        {'total': 7, 'delivered': 6, 'read': -1},
        {'total': 7, 'delivered': 8, 'read': 0},
        {'total': 7, 'delivered': 6, 'read': 7},
        {'total': 0, 'delivered': 0, 'read': 0},
      ]) {
        expect(parse(data), const WhatsappDeliverySummary(sent: 1, read: 1));
      }
    },
  );

  testWidgets('Нет запроса в офлайне', (tester) async {
    await open(tester, [_comment(1)], offline: true);
    expect(api.requests, isEmpty);
  });

  testWidgets('История загружается постранично только для видимой части', (
    tester,
  ) async {
    await open(
      tester,
      List.generate(3000, (i) => _comment(i + 1)),
      visible: [0, 1, 2989, 2999],
    );
    expect(api.requests, hasLength(2));
    final ids = api.requests
        .map((r) => r.queryParameters['comment_ids'].toString().split(','))
        .toList();
    expect(ids.first, hasLength(60));
    expect(ids.last.last, '3000');
    await tester.pump(const Duration(minutes: 1));
    expect(api.requests, hasLength(2));
  });

  testWidgets(
    'При смене организации прошлый ответ исчезает, запросы прекращаются при выходе',
    (tester) async {
      reply = const FakeReply(200, {
        'items': [
          {'comment_id': 1, 'sent': 1},
        ],
      });
      await open(tester, [_comment(1)]);
      expect(find.text('0:0,1,0'), findsOneWidget);
      reply = const FakeReply(403);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(Column).first),
        listen: false,
      );
      container.read(org.notifier).change();
      await tester.pumpAndSettle();
      expect(find.text('0:-'), findsOneWidget);
      await tester.pump(const Duration(minutes: 1));
      expect(api.requests, hasLength(2));
    },
  );

  testWidgets(
    'Спящий чат не опрашивает сервер, возврат запрашивает актуальный статус',
    (tester) async {
      reply = const FakeReply(200, {
        'items': [
          {'comment_id': 1, 'sent': 1},
        ],
      });
      await open(tester, [_comment(1)]);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(minutes: 1));
      expect(api.requests, hasLength(1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(api.requests, hasLength(2));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(minutes: 1));
      expect(api.requests, hasLength(2));
    },
  );

  testWidgets('Неизвестный формат ответа не создаёт отметку и не ломает чат', (
    tester,
  ) async {
    reply = const FakeReply(200, {
      'items': [null],
    });
    await open(tester, [_comment(1)]);
    await tester.pump(const Duration(seconds: 30));
    expect(find.text('0:-'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(api.requests, hasLength(1));
  });
}

class _Org extends Notifier<int> {
  @override
  int build() => 1;
  void change() => state++;
}
