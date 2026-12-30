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
          onRequest: (o, h) {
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

Future<void> _send(WidgetTester t, _Server server) async {
  final api = server.open();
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
      await _send(t, s);
      expect(s.writes, 1);
      final item = s.vault.data[(await s.vault.keys('draft/')).single]!;
      expect(item['status'], failure == 409 ? 'conflict' : 'unknown');
      expect(find.text('Отправить'), findsNothing);
    });
  }
}
