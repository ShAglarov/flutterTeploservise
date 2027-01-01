import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/finance_vault.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

typedef _Json = Map<String, dynamic>;

class _Vault implements FinanceVault {
  final data = <String, _Json>{};
  bool locked = false;
  @override
  Future<void> clear() async => data.clear();
  @override
  Future<void> remove(String key) async {
    data.remove(key);
  }

  @override
  Future<List<String>> keys(String prefix) async =>
      data.keys.where((k) => k.startsWith(prefix)).toList();
  @override
  Future<_Json?> read(String key) async => jsonDecode(jsonEncode(data[key]));
  @override
  Future<void> write(String key, _Json value) async {
    if (locked) throw StateError('Locked');
    data[key] = jsonDecode(jsonEncode(value));
  }
}

class _Server {
  final _Vault vault = _Vault();
  final requests = <RequestOptions>[];
  int? failure;
  Completer<void>? delayed;
  final started = Completer<void>();
  int? failWrite;
  String? marker;
  String cursor = 'one';
  int org = 1;
  int checked = 0;
  int get writes => requests.where((r) => r.method != 'GET').length;
  FinanceApi open({bool offline = false, bool read = true, bool edit = true}) {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) async {
            if (delayed != null && o.path.endsWith('/journal/overview')) {
              if (!started.isCompleted) started.complete();
              await delayed!.future;
            }
            requests.add(o);
            final poll = o.path.endsWith('/changes');
            final code = poll
                ? null
                : o.method == 'GET'
                ? failure
                : failWrite;
            if (code != null) {
              if (marker != null) o.extra[marker!] = true;
              h.reject(
                DioException(
                  requestOptions: o,
                  type: DioExceptionType.badResponse,
                  response: Response(requestOptions: o, statusCode: code),
                ),
              );
              return;
            }
            h.resolve(
              Response(
                requestOptions: o,
                statusCode: 200,
                data: poll
                    ? {
                        'revision': cursor,
                        'changed':
                            o.queryParameters['since'] != null &&
                            cursor != o.queryParameters['since'],
                      }
                    : o.path.endsWith('/payroll/payments') && o.method == 'GET'
                    ? [
                        {'id': 42, 'status': 'paid', 'entry_id': 12},
                      ]
                    : o.path.endsWith('/context')
                    ? {
                        'organization_id': org,
                        'enabled': true,
                        'permissions': ['finance.read', 'finance.post'],
                      }
                    : {'id': 12, 'entry_id': 12},
              ),
            );
          },
        ),
      );
    final api = FinanceApi(dio)
      ..enableOffline(
        vault,
        org: 1,
        offline: offline,
        canRead: () => read,
        canEdit: () => edit,
        checkRights: () async {
          checked++;
        },
      );
    addTearDown(api.close);
    return api;
  }
}

const _payload = {'request_id': 'stable', 'account_id': 9, 'amount_cents': 500};
final _saved = throwsA(
  isA<FinanceOfflineException>().having((e) => e.saved, 'saved', true),
);
final _unsaved = throwsA(
  isA<FinanceOfflineException>().having((e) => e.saved, 'saved', false),
);
Future<void> _draft(_Server server) async {
  final api = server.open(offline: true);
  await expectLater(api.post('/journal/manual', _payload), _saved);
  api.close();
}

Future<void> _send(
  WidgetTester t,
  _Server server, {
  VoidCallback? onChange,
}) async {
  final api = server.open();
  if (onChange != null) financeSyncFor(api)!.changes.listen((_) => onChange());
  final first = api.get('/tasks');
  await t.pump(const Duration(milliseconds: 10));
  await first;
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            permissions: {'finance.read': true},
          ),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => financeSyncFor(api)!.openQueue(context),
              child: const Text('Очередь'),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('Очередь'));
  await t.pumpAndSettle();
  expect(server.writes, 0);
  await t.tap(find.text('Отправить'));
  await t.pumpAndSettle();
  expect(server.writes, 0);
  await t.tap(find.text('Подтвердить отправку'));
  await t.pumpAndSettle();
  api.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'После проводки обзор до записи не выдаётся даже после перезапуска',
    () async {
      final s = _Server();
      final api = s.open();
      const dates = {'from_date': '2026-03-01', 'to_date': '2026-03-31'};
      await api.get('/journal/overview', query: dates);
      var events = 0;
      financeSyncFor(api)!.changes.listen((_) => events++);
      await api.post('/journal/manual', _payload);
      await Future<void>.delayed(Duration.zero);
      api.close();
      final restarted = s.open(offline: true);
      await expectLater(
        restarted.get('/journal/overview', query: dates),
        _unsaved,
      );
      expect(events, 1);
    },
  );

  test('Настройки меняют контекст и текущую дату правил, каталог независим',
      () async {
    final s = _Server();
    final api = s.open();
    const search = {'q': 'труба'};
    await api.get('/context');
    await api.get('/policy');
    await api.get('/purchases/catalog', query: search);
    await api.put('/settings', {'timezone': 'Europe/Moscow', 'enabled': false});
    api.close();
    final offline = s.open(offline: true);
    await expectLater(offline.get('/context'), _unsaved);
    await expectLater(offline.get('/policy'), _unsaved);
    expect((await offline.get('/purchases/catalog', query: search))['id'], 12);
    offline.close();

    final next = s.open();
    await next.get('/context');
    await next.get('/policy');
    await next.post('/purchases/catalog', {'name': 'Труба'});
    next.close();
    final local = s.open(offline: true);
    await expectLater(local.get('/purchases/catalog', query: search), _unsaved);
    expect((await local.get('/context'))['organization_id'], 1);
    expect((await local.get('/policy'))['id'], 12);
  });

  test('Передача договоров отменяет прежние итоги по бухгалтерам', () async {
    final s = _Server();
    final api = s.open();
    await api.get('/payroll/accountants');
    await api.post('/payroll/reassign', {'from_id': 1, 'to_id': 2});
    api.close();
    final offline = s.open(offline: true);
    await expectLater(offline.get('/payroll/accountants'), _unsaved);
  });

  test('Восстановленная выплата обновляет ревизию только один раз', () async {
    final s = _Server();
    final first = s.open();
    await first.get('/journal/overview');
    s.failWrite = 504;
    const payload = {'request_key': 'original'};
    await expectLater(
      first.post('/payroll/payments/42/action', payload),
      throwsA(isA<DioException>()),
    );
    first.close();
    final restored = s.open();
    var events = 0;
    financeSyncFor(restored)!.changes.listen((_) => events++);
    await restored.getFresh('/payroll/payments', query: payload);
    await Future<void>.delayed(Duration.zero);
    expect(events, 1);
    restored.close();
    await expectLater(s.open(offline: true).get('/journal/overview'), _unsaved);
    final next = s.open();
    financeSyncFor(next)!.changes.listen((_) => events++);
    await next.getFresh('/payroll/payments', query: payload);
    await Future<void>.delayed(Duration.zero);
    expect(events, 1);
    expect(s.writes, 1);
  });

  test(
    'Поздний GET не возвращает на диск итог до подтверждения POST',
    () async {
      final s = _Server()..delayed = Completer<void>();
      final api = s.open();
      final pending = api.get('/journal/overview');
      await s.started.future;
      await api.post('/journal/manual', _payload);
      s.delayed!.complete();
      await expectLater(pending, _unsaved);
      api.close();
      await expectLater(
        s.open(offline: true).get('/journal/overview'),
        _unsaved,
      );
    },
  );

  test(
    'Потерянный ответ проверяется исходным ключом, пустой ответ не подтверждает',
    () async {
      final s = _Server();
      final api = s.open();
      await api.get('/journal/overview');
      var events = 0;
      financeSyncFor(api)!.changes.listen((_) => events++);
      s.failWrite = 504;
      await expectLater(
        api.post('/journal/manual', _payload),
        throwsA(isA<DioException>()),
      );
      s.failure = 404;
      await expectLater(
        api.getFresh('/journal/results/stable'),
        throwsA(isA<DioException>()),
      );
      expect(events, 0);
      s.failure = null;
      await api.getFresh('/journal/results/stable');
      await api.getFresh('/journal/results/stable');
      await Future<void>.delayed(Duration.zero);
      expect(events, 1);
      expect(s.writes, 1);
      api.close();
      await expectLater(
        s.open(offline: true).get('/journal/overview'),
        _unsaved,
      );
    },
  );

  testWidgets(
    'Панель отображает только дату текущей выборки и сохраняет её до GET',
    (t) async {
      final s = _Server();
      final api = s.open();
      const path = '/journal/entries';
      const a = {'offset': 0, 'limit': 50};
      const b = {'limit': 50, 'offset': 50};
      final initial = api.get(path, query: a);
      await t.pump(const Duration(milliseconds: 10));
      await initial;
      s.failure = 503;
      final copy = api.get(path, query: a);
      await t.pump(const Duration(milliseconds: 10));
      await copy;
      s.failure = null;
      final next = api.get(path, query: b);
      await t.pump(const Duration(milliseconds: 10));
      await next;
      final sync = financeSyncFor(api)!;
      final keyA = financeReadKey(path, query: {'limit': 50, 'offset': 0});
      final keyB = financeReadKey(path, query: b);
      expect(sync.snapshotFor([keyA]), isNotNull);
      expect(sync.snapshotFor([keyB]), isNull);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                FinanceSyncBar(api: api, keys: [keyA]),
                FinanceSyncBar(api: api, keys: [keyB]),
              ],
            ),
          ),
        ),
      );
      expect(find.textContaining('Сохранённые данные'), findsOneWidget);
      final check = api.getFresh('/journal/results/earlier');
      await t.pump(const Duration(milliseconds: 10));
      await check;
      expect(sync.snapshotFor([keyA]), isNotNull);
      final fresh = api.get(path, query: a);
      await t.pump(const Duration(milliseconds: 10));
      await fresh;
      await t.pump();
      expect(find.textContaining('Сохранённые данные'), findsNothing);
      api.close();
    },
  );

  testWidgets(
    'Подтверждённая отложенная проводка снимает итог, не затрагивая справочник',
    (t) async {
      final s = _Server();
      final first = s.open();
      final reads = Future.wait([
        first.get('/journal/overview'),
        first.get('/context'),
      ]);
      await t.pump(const Duration(milliseconds: 10));
      await reads;
      first.close();
      await _draft(s);
      var events = 0;
      await _send(t, s, onChange: () => events++);
      expect(events, 1);
      final local = s.open(offline: true);
      await expectLater(local.get('/journal/overview'), _unsaved);
      expect((await local.get('/context'))['organization_id'], 1);
      local.close();
    },
  );

  test(
    'Private snapshots survive restart only for identical query within 24 hours',
    () async {
      final s = _Server();
      final api = s.open();
      await api.get('/journal/entries', query: {'b': 1, 'a': 2});
      api.close();
      final local = s.open(offline: true);
      final cached = await local.get(
        '/journal/entries',
        query: {'a': 2, 'b': 1},
      );
      expect(cached['id'], 12);
      expect(financeSyncFor(local)!.snapshotTime, isNotNull);
      await expectLater(
        local.get('/journal/entries', query: {'a': 1}),
        _unsaved,
      );
      s.vault.data.values.single['time'] = '2000-01-01T10:00:00Z';
      await expectLater(
        local.get('/journal/entries', query: {'a': 2, 'b': 1}),
        _unsaved,
      );
      expect(
        s.requests.where((r) => r.path.endsWith('/entries')),
        hasLength(1),
      );
    },
  );
  test(
    'Offline grants block snapshots and queued writes independently',
    () async {
      final s = _Server();
      final first = s.open();
      await first.get('/context');
      first.close();
      final ro = s.open(offline: true, edit: false);
      expect((await ro.get('/context'))['organization_id'], 1);
      await expectLater(ro.post('/journal/manual', _payload), _unsaved);
      await expectLater(
        financeSyncFor(ro)!.saveDraft('local', _payload),
        _unsaved,
      );
      expect(financeSyncFor(ro)!.pending, 0);
      ro.close();
      final blocked = s.open(offline: true, read: false);
      await expectLater(blocked.get('/context'), _unsaved);
    },
  );
  test(
    'Reading a previous purchase cannot replace a live payment check',
    () async {
      final s = _Server();
      final first = s.open();
      await first.get('/purchases/12');
      first.close();
      final offline = s.open(offline: true);
      expect((await offline.get('/purchases/12'))['id'], 12);
      await expectLater(offline.getFresh('/purchases/12'), _unsaved);
      offline.close();
      s.failure = 503;
      await expectLater(
        s.open().getFresh('/purchases/12'),
        throwsA(isA<DioException>()),
      );
    },
  );
  test(
    'Pilot controls cannot read stale data or save a confirmation to retry',
    () async {
      final s = _Server();
      final live = s.open();
      const paths = [
        '/calendar',
        '/journal/periods/preview',
        '/journal/transfers/cash-balance',
        '/cash-desks/routing',
        '/journal/periods/close',
        '/bank/day',
        '/annual/bundles',
        '/activity/versions',
        '/tasks/obligations/1/link',
        '/payroll/contracts/2/obligations',
        '/payroll/obligations/1/payments',
        '/purchases/budgets',
        '/reports/rso/1',
      ];
      for (final path in paths) {
        await live.get(path);
      }
      expect(s.vault.data, isEmpty);
      live.close();
      final offline = s.open(offline: true);
      for (final path in paths) {
        await expectLater(offline.get(path), _unsaved);
        await expectLater(offline.post(path, _payload), _unsaved);
      }
      await expectLater(offline.put('/cash-desks/routing', _payload), _unsaved);
      expect(financeSyncFor(offline)!.pending, 0);
      expect(s.writes, 0);
      offline.close();
    },
  );
  test('Offline copies can never attest a payment or export', () async {
    final s = _Server();
    final api = s.open();
    await api.get('/journal/results/id');
    await api.get('/payroll/payments', query: {'request_key': 'id'});
    expect(s.vault.data, isEmpty);
    api.close();
    final local = s.open(offline: true);
    await expectLater(local.bytes('/annual/export'), _unsaved);
    await expectLater(local.get('/journal/results/id'), _unsaved);
    await expectLater(local.post('/annual/check', _payload), _unsaved);
    expect(s.writes, 0);
  });
  test(
    'Saved once before transport, no automatic replay and no false success on storage failure',
    () async {
      final s = _Server();
      final api = s.open(offline: true);
      for (var i = 0; i < 2; i++) {
        await expectLater(api.post('/journal/manual', _payload), _saved);
      }
      expect(financeSyncFor(api)!.pending, 1);
      expect(s.requests, isEmpty);
      s.vault.locked = true;
      await expectLater(
        api.post('/journal/manual', {'request_id': 'another'}),
        _unsaved,
      );
      api.close();
      await s.open().get('/tasks');
      expect(s.writes, 0);
    },
  );
  test('Response lost after transport is never enqueued', () async {
    final s = _Server()..failWrite = 504;
    final api = s.open();
    await expectLater(
      api.post('/journal/manual', _payload),
      throwsA(isA<DioException>()),
    );
    expect(s.writes, 1);
    expect(s.vault.data, isEmpty);
  });
  test('A refused finance context hides and erases snapshots', () async {
    final s = _Server();
    final api = s.open();
    await api.get('/context');
    expect(s.vault.data, isNotEmpty);
    s.failure = 403;
    await expectLater(api.get('/context'), throwsA(anything));
    expect(financeSyncFor(api)!.denied, isTrue);
    expect(s.vault.data, isEmpty);
    await expectLater(api.get('/context'), throwsA(anything));
  });
  test(
    'A token refresh without replay preserves local drafts and does not retry POST',
    () async {
      final s = _Server()
        ..failWrite = 401
        ..marker = authRefreshNoReplayExtraKey;
      await _draft(s);
      final api = s.open();
      await expectLater(api.post('/journal/manual', _payload), _unsaved);
      expect(s.writes, 1);
      expect(financeSyncFor(api)!.denied, isFalse);
      expect(s.vault.data, hasLength(1));
    },
  );
  test('Refresh outage permits a previously authorized local read', () async {
    final s = _Server();
    final api = s.open();
    await api.get('/context');
    s.failure = 401;
    s.marker = authRefreshOfflineExtraKey;
    expect((await api.get('/context'))['organization_id'], 1);
    expect(financeSyncFor(api)!.denied, isFalse);
    expect(financeSyncFor(api)!.offline, isTrue);
  });
  testWidgets(
    'Same cursor after a failed screen fetch exits fallback and refreshes the screen',
    (t) async {
      final s = _Server();
      final api = s.open();
      final initial = api.get('/context');
      await t.pump(const Duration(milliseconds: 10));
      await initial;
      s.failure = 503;
      final broken = api.get('/context');
      await t.pump(const Duration(milliseconds: 10));
      await broken;
      final sync = financeSyncFor(api)!;
      expect(sync.offline, isTrue);
      s.failure = null;
      var updates = 0;
      sync.changes.listen((_) {
        updates++;
      });
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(milliseconds: 10));
      expect(updates, 1);
      expect(sync.offline, isFalse);
      expect(sync.snapshotTime, isNotNull);
      final read = api.get('/context');
      await t.pump(const Duration(milliseconds: 10));
      await read;
      expect(sync.snapshotTime, isNull);
      s.cursor = 'two';
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(milliseconds: 10));
      expect(updates, 2);
      expect(s.checked, 2);
      api.close();
    },
  );
  testWidgets(
    'Only a confirmed command can be sent with its original idempotency key',
    (t) async {
      final s = _Server();
      await _draft(s);
      final key = s.vault.data.values.single['requestKey'];
      await _send(t, s);
      expect(s.writes, 1);
      final post = s.requests.singleWhere((r) => r.method == 'POST');
      expect(post.headers['Idempotency-Key'], key);
      expect(post.data, _payload);
      expect(await s.vault.keys('draft/'), isEmpty);
    },
  );
  testWidgets('A different organization can never receive the stored command', (
    t,
  ) async {
    final s = _Server()..org = 2;
    await _draft(s);
    await _send(t, s);
    expect(s.writes, 0);
    expect(await s.vault.keys('draft/'), hasLength(1));
  });
  for (final failure in [409, 504]) {
    testWidgets('Queue blocks repeat submission after $failure', (t) async {
      final s = _Server()..failWrite = failure;
      await _draft(s);
      var events = 0;
      await _send(t, s, onChange: () => events++);
      expect(events, 0);
      expect(s.writes, 1);
      final item = s.vault.data[(await s.vault.keys('draft/')).single]!;
      expect(item['status'], failure == 409 ? 'conflict' : 'unknown');
      expect(find.text('Отправить'), findsNothing);
    });
  }
}
