import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/finance_vault.dart';
import 'package:teploservice_flutter/finance/finance_vault_memory.dart';
import 'package:teploservice_flutter/finance/receipts/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

class _Vault extends VaultStore implements FinanceVault {
  _Vault() : super(UniqueKey().toString());
}

void main() {
  for (final pending in ['poll', 'read', 'both', 'none']) {
    for (final width in [390.0, 1280.0]) {
      testWidgets('Проверка оплаты после возврата на экран — $pending / $width', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final held = Completer<void>();
        final pollHeld = pending == 'poll' || pending == 'both';
        final readHeld = pending == 'read' || pending == 'both';
        final vault = _Vault();
        final calls = <RequestOptions>[];
        var revision = 'one';
        var rights = 0;
        var blockedPoll = false;
        var blockedRead = false;
        final api =
            FinanceApi(
              Dio()
                ..interceptors.add(
                  InterceptorsWrapper(
                    onRequest: (request, handler) async {
                      final query = request.queryParameters;
                      calls.add(request);
                      final poll = request.path == '/finance/changes';
                      final review = query['review'] == true;
                      final version = revision;
                      final waiting =
                          poll &&
                          pollHeld &&
                          !blockedPoll &&
                          query['wait'] == 20;
                      final reading = review && readHeld && !blockedRead;
                      if (waiting || reading) {
                        if (waiting) blockedPoll = true;
                        if (reading) blockedRead = true;
                        await Future.any<void>([
                          held.future,
                          request.cancelToken!.whenCancel.then((_) {}),
                        ]);
                        if (request.cancelToken!.isCancelled) {
                          handler.reject(request.cancelToken!.cancelError!);
                          return;
                        }
                      }
                      final paid = version == 'two';
                      handler.resolve(
                        Response(
                          requestOptions: request,
                          statusCode: 200,
                          data: poll
                              ? {
                                  'revision': version,
                                  'changed':
                                      query['since'] != null &&
                                      version != query['since'],
                                }
                              : [
                                  if (!review || !paid)
                                    <String, dynamic>{
                                      'id': 22,
                                      'method': 'cashier',
                                      'status': paid ? 'posted' : 'pending',
                                      'amount_cents': 700,
                                      'account_number': '65099',
                                      'payment_date': '2027-01-01',
                                      'needs_review': !paid,
                                    },
                                ],
                        ),
                      );
                    },
                  ),
                ),
            )..enableOffline(
              vault,
              org: 1,
              offline: false,
              checkRights: () async {
                rights++;
              },
            );
        addTearDown(vault.clear);
        addTearDown(api.close);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              financeApiProvider.overrideWithValue(api),
              permissionStateProvider.overrideWithBuild(
                (_, _) => PermissionSnapshot(
                  permissions: {'finance.correct': true},
                  isLoaded: true,
                ),
              ),
            ],
            child: const MaterialApp(home: CashShiftsScreen()),
          ),
        );
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.text('Только на сверке'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(blockedPoll, pollHeld);
        expect(blockedRead, readHeld);
        if (!readHeld) expect(find.textContaining('65099'), findsOneWidget);
        final lifecycle = tester.binding.handleAppLifecycleStateChanged;
        lifecycle(AppLifecycleState.inactive);
        lifecycle(AppLifecycleState.hidden);
        lifecycle(AppLifecycleState.paused);
        revision = 'two';
        await tester.pump(const Duration(seconds: 1));
        final reads = calls.length;
        // The real server can still be waiting on the old long poll.
        // Confirm recovery before letting the old response through.
        lifecycle(AppLifecycleState.hidden);
        lifecycle(AppLifecycleState.inactive);
        lifecycle(AppLifecycleState.resumed);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 100));
        final fast = find.text('Нет оплат на сверке').evaluate().length;
        await tester.pump(const Duration(seconds: 9));
        final done = find.text('Нет оплат на сверке').evaluate().length;
        final requests = calls
            .skip(reads)
            .where((q) => q.path.endsWith('/payments'))
            .length;
        final polls = calls
            .skip(reads)
            .where((q) => q.path.endsWith('/changes'))
            .length;
        debugPrint(
          'PROBE pending=$pending width=$width recovered=$done requests=$requests polls=$polls rights=$rights',
        );
        held.complete();
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('Нет оплат на сверке'), findsOneWidget);
        expect(find.textContaining('65099'), findsNothing);
        expect(
          tester.widget<FilterChip>(find.byType(FilterChip)).selected,
          isTrue,
        );
        expect(calls.map((r) => r.method), everyElement('GET'));
        expect(financeSyncFor(api)!.offline, isFalse);
        api.close();
        expect(fast, 1);
        expect(done, 1);
        expect(requests, 1);
        expect(
          calls
              .where((r) => r.path.endsWith('/receipts/payments'))
              .last
              .queryParameters,
          {'review': true, 'offset': 0, 'limit': 100},
        );
        expect(rights, 1);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  testWidgets(
    'Возврат в приложение сохраняет черновик и не повторяет отправку',
    (tester) async {
      final vault = _Vault();
      final offline = FinanceApi(Dio())
        ..enableOffline(vault, org: 1, offline: true, checkRights: () async {});
      addTearDown(vault.clear);
      addTearDown(offline.close);
      await expectLater(
        offline.post('/journal/manual', {
          'request_id': 'draft',
          'amount_cents': 700,
        }),
        throwsA(
          isA<FinanceOfflineException>().having((e) => e.saved, 'saved', true),
        ),
      );
      expect(financeSyncFor(offline)!.pending, 1);
      offline.close();

      final started = Completer<void>();
      final finish = Completer<void>();
      final writes = <RequestOptions>[];
      final api = FinanceApi(
        Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (request, handler) async {
                if (request.method == 'POST') {
                  writes.add(request);
                  if (!started.isCompleted) started.complete();
                  await finish.future;
                }
                handler.resolve(
                  Response(
                    requestOptions: request,
                    statusCode: 200,
                    data: request.path.endsWith('/changes')
                        ? {'revision': 'one', 'changed': false}
                        : {'entry_id': 45},
                  ),
                );
              },
            ),
          ),
      )..enableOffline(vault, org: 1, offline: false, checkRights: () async {});
      addTearDown(api.close);
      final result = api.post('/journal/manual', {
        'request_id': 'online',
        'amount_cents': 901,
      });
      await tester.pump(const Duration(milliseconds: 50));
      expect(started.isCompleted, isTrue);
      final sync = financeSyncFor(api)!;
      final lifecycle = tester.binding.handleAppLifecycleStateChanged;
      for (var i = 0; i < 2; i++) {
        lifecycle(AppLifecycleState.inactive);
        lifecycle(AppLifecycleState.hidden);
        lifecycle(AppLifecycleState.paused);
        await tester.pump(const Duration(seconds: 1));
        lifecycle(AppLifecycleState.hidden);
        lifecycle(AppLifecycleState.inactive);
        lifecycle(AppLifecycleState.resumed);
        await tester.pump(const Duration(milliseconds: 250));
        expect(sync.pending, 1);
        expect(sync.offline, isFalse);
      }
      expect(writes.single.cancelToken!.isCancelled, isFalse);
      finish.complete();
      await tester.pump(const Duration(milliseconds: 250));
      expect(await result, {'entry_id': 45});
      expect(writes.single.data, {'request_id': 'online', 'amount_cents': 901});
      expect(sync.pending, 1);
      final draft = await vault.read((await vault.keys('draft/')).single);
      expect(draft?['status'], 'draft');
      expect(draft?['data'], {'request_id': 'draft', 'amount_cents': 700});
      api.close();
    },
  );
}
