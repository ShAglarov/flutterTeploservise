import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/connection_native.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/finance/receipts/payment_sources.dart';
import 'package:teploservice_flutter/models/cashier_detail_models.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/cashier_detail/cashier_operation_panel.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/offline_cache_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/request_priority.dart';
import 'package:teploservice_flutter/services/write_receipt.dart';

import 'fake_adapter.dart';

const _account = OfflineCollections.account;
const _old = {'watermark': 'old', 'count': 1};
const _actor = OutboxActorScope(organizationId: 7, userId: 2);

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.savedLocationCreate: true,
      PermissionKey.savedLocationRead: true,
    },
  );
}

Map<String, dynamic> _row(int id, {int house = 15}) => {
  'id': id,
  'location_id': house,
};
OfflineRecord _record(int id, {int house = 15}) =>
    OfflineRecord('$id', _row(id, house: house), parentId: house);

class _Store extends OfflineCacheStore {
  _Store(super.db) : super(organizationId: 7);
  final events = <String>[];
  bool failRevision = false;

  @override
  Future<bool> saveIfCurrent(
    String path,
    Object token,
    Future<void> Function() save,
  ) {
    events.add('publish');
    return super.saveIfCurrent(path, token, save);
  }

  @override
  Future<void> saveRevision(String section, Map info) async {
    await super.saveRevision(section, info);
    if (failRevision) throw StateError('revision failed');
  }
}

// Start an independent save at the final handoff, without a timer or
// pausing the writer. A single bootstrap page has two priority checks.
class _Priority extends RequestPriority {
  int checks = 0;
  void Function()? beforePublish;
  @override
  Future<void> yieldToCommands({Duration? maxWait}) {
    if (++checks == 2) beforePublish?.call();
    return super.yieldToCommands(maxWait: maxWait);
  }
}

void main() {
  for (final native in [false, true]) {
    group(native ? 'native WAL' : 'memory', () {
      late _Store store;
      late _Priority priority;
      late AppDatabase db;
      late OfflineOutboxRepository outbox;
      late SyncRepository repo;
      late FakeAdapter server;
      late Dio dio;
      late OfflineCacheService cache;
      late int length;

      setUp(() async {
        final dir = native
            ? await Directory.systemTemp.createTemp('pulse_accounts_')
            : null;
        if (dir != null) addTearDown(() => dir.delete(recursive: true));
        db = AppDatabase.forTesting(
          dir == null
              ? NativeDatabase.memory()
              : openNativeCache(File('${dir.path}/test.db')),
        );
        addTearDown(db.close);
        priority = _Priority();
        addTearDown(priority.dispose);
        store = _Store(db);
        await store.ensureOwner(2);
        repo = SyncRepository(db);
        outbox = OfflineOutboxRepository(db);
        server = FakeAdapter();
        dio = fakeDio(server);
        addTearDown(dio.close);
        cache = OfflineCacheService(
          dio: dio,
          priority: priority,
          store: store,
          repository: repo,
          hasPermission: (_) => true,
          refreshProfile: () async {},
        );
        addTearDown(cache.dispose);
        length = 1001;
        server.on('GET', '/api/v1/sync/bootstrap', (request) {
          final cursor = request.queryParameters['cursor'] as int;
          final end = (cursor + 1000).clamp(0, length);
          return FakeReply(200, {
            'section': 'accounts',
            'items': [for (int i = cursor + 1; i <= end; i++) _row(i)],
            'next_cursor': end,
            'has_more': end < length,
          });
        });
      });

      Future<Set<String>> refresh({int? expected}) =>
          cache.refreshKnownCollections(
            {_account},
            installed: {_account},
            manifest: {
              'accounts': {'watermark': 'new', 'count': expected ?? length},
            },
          );

      Future<void> cleanStage() async {
        expect(
          await db.transaction(
            () => db
                .customSelect(
                  "SELECT name FROM sqlite_temp_master WHERE name GLOB 'accounts_*'",
                )
                .get(),
          ),
          isEmpty,
        );
        expect(
          await db
              .customSelect(
                "SELECT 1 FROM cached_records WHERE collection LIKE 'stage:%'",
              )
              .get(),
          isEmpty,
        );
      }

      test(
        'Дом резервирует квитанцию и отправляется до публикации ЛС',
        () async {
          length = 1000;
          final container = ProviderContainer(
            overrides: [
              requestPriorityProvider.overrideWithValue(priority),
              dioProvider.overrideWithValue(dio),
              syncRepositoryProvider.overrideWithValue(repo),
              isOfflineProvider.overrideWithValue(false),
              permissionStateProvider.overrideWith(_Rights.new),
            ],
          );
          addTearDown(container.dispose);
          final service = container.read(locationServiceProvider);
          Future<List<OfflineOutboxDb>> pending() =>
              outbox.getUnsyncedForOrganization(7, userId: 2);
          dio.interceptors.addAll([
            WriteReceiptInterceptor(
              repository: () => outbox,
              actor: () => _actor,
              online: () => true,
              allowReplay: () => true,
            ),
            InterceptorsWrapper(
              onRequest: (request, handler) async {
                if (request.method == 'POST') {
                  final receipt = (await pending()).single;
                  expect(receipt.status, OutboxStatus.syncing);
                  expect(
                    receipt.idempotencyKey,
                    request.headers['Idempotency-Key'],
                  );
                  store.events.add('receipt');
                }
                handler.next(request);
              },
            ),
          ]);
          server.on('POST', '/api/v1/locations/', (request) {
            store.events.add('send');
            return FakeReply(201, {
              ...request.data as Map,
              'id': 99,
              'created_at': '2027-01-01T00:00:00Z',
            });
          });
          late Future<SavedLocationResponse> house;
          priority.beforePublish = () {
            house = service.createSavedLocation(
              SavedLocationCreate(
                name: 'Тест',
                latitude: 42,
                longitude: 47,
                boilerHouseId: 17,
              ),
            );
          };
          await refresh();
          expect((await house).boilerHouseId, 17);
          expect(
            (await repo.watchAllLocations(forMap: true).first).single.id,
            99,
          );
          expect(await pending(), isEmpty);
          expect(store.events, ['receipt', 'send', 'publish']);
          expect(
            await store.matchesRevision('accounts', {
              'watermark': 'new',
              'count': length,
            }),
            isTrue,
          );
          await cleanStage();
        },
      );

      if (!native) {
        for (final (allowOffline, lostReply) in [
          (true, false),
          (false, false),
          (true, true),
        ]) {
          testWidgets(
            'Начисление до публикации ЛС, офлайн-доступ $allowOffline, обрыв $lostReply',
            (tester) async {
              length = 1000;
              final details = CashierDocumentDetails.fromJson({
                'id': 77,
                'account_id': 10,
                'account_number': 'test',
                'period_date': '2026-09-01',
                'updated_at': '2026-09-01T10:00:00Z',
                'services': [
                  {
                    'key': 'heating',
                    'label': 'Отопление',
                    'charged': 100,
                    'debt_end': 100,
                  },
                ],
                'totals': {'debt_end': 100, 'charged': 100},
              });
              const path = '/api/v1/payment-documents/77';
              server.on(
                'POST',
                '$path/preview-operation',
                (_) => const FakeReply(200, {
                  'operation': 'charge',
                  'doc_id': 77,
                  'can_apply': true,
                  'totals_diff': {'new_debt_end': 112.34},
                }),
              );
              server.on('POST', '$path/charge', (request) {
                store.events.add('send');
                if (lostReply) return const FakeReply.offline();
                return const FakeReply(200, {
                  'updated_at': '2026-09-01T10:01:00Z',
                });
              });
              OfflineOutboxDb? ticket;
              dio.interceptors.addAll([
                WriteReceiptInterceptor(
                  repository: () => outbox,
                  actor: () => _actor,
                  online: () => true,
                  allowReplay: () => allowOffline,
                ),
                InterceptorsWrapper(
                  onRequest: (request, handler) async {
                    if (request.path.endsWith('/charge')) {
                      ticket = (await outbox.getUnsyncedForOrganization(
                        7,
                        userId: 2,
                      )).singleOrNull;
                      store.events.add('receipt');
                    }
                    handler.next(request);
                  },
                ),
              ]);
              var updates = 0;
              await tester.pumpWidget(
                ProviderScope(
                  overrides: [
                    dioProvider.overrideWithValue(dio),
                    requestPriorityProvider.overrideWithValue(priority),
                    isOfflineProvider.overrideWithValue(false),
                    canEditOfflineProvider.overrideWithValue(allowOffline),
                    outboxActorScopeProvider.overrideWithValue(_actor),
                    offlineOutboxRepositoryProvider.overrideWithValue(outbox),
                    cashierFinanceEnabledProvider.overrideWithValue(false),
                  ],
                  child: MaterialApp(
                    home: Scaffold(
                      body: SingleChildScrollView(
                        child: CashierOperationPanel(
                          details: details,
                          initialMode: CashierPanelMode.charge,
                          canCreate: true,
                          canUpdate: true,
                          onOperationSuccess: () {
                            updates++;
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              );
              await tester.enterText(
                find.byKey(const Key('cashier_charge_amount_field')),
                '12,34',
              );
              await tester.pump(const Duration(milliseconds: 380));
              await tester.pumpAndSettle();
              final submit = tester
                  .widget<FilledButton>(
                    find.byKey(const Key('cashier_sheet_submit_btn')),
                  )
                  .onPressed!;
              priority.beforePublish = () {
                submit();
                submit(); // The second tap must not enqueue another command.
              };
              final pending = refresh();
              await tester.pump();
              await tester.pumpAndSettle();
              await pending;
              expect(updates, 1);
              final sent = server.requests.singleWhere(
                (r) => r.path.endsWith('/charge'),
              );
              expect(sent.data['amount'], 12.34);
              expect(sent.headers['If-Unmodified-Since'], details.updatedAt);
              expect(ticket?.status, OutboxStatus.syncing);
              expect(
                ticket?.operationType,
                allowOffline
                    ? OutboxOperationType.cashierCharge
                    : OutboxOperationType.foreground,
              );
              expect(ticket?.idempotencyKey, sent.data['client_tx_id']);
              expect(ticket?.idempotencyKey, sent.headers['Idempotency-Key']);
              final waiting = await outbox.getUnsyncedForOrganization(
                7,
                userId: 2,
              );
              if (lostReply) {
                expect(waiting.single.id, ticket!.id);
                expect(waiting.single.status, OutboxStatus.pending);
                expect(
                  waiting.single.idempotencyKey,
                  sent.data['client_tx_id'],
                );
                expect(
                  find.text('Начисление ожидает подтверждения сервера'),
                  findsOneWidget,
                );
              } else {
                expect(waiting, isEmpty);
              }
              expect(store.events, ['receipt', 'send', 'publish']);
              await cleanStage();
            },
          );
        }
      }

      test(
        'Страницы не изменяют активный снимок, публикация меняет только отличающиеся ЛС',
        () async {
          await store.putRecords(_account, [
            for (int i = 1; i <= 1000; i++) _record(i, house: i == 2 ? 10 : 15),
            _record(2222),
          ]);
          await db.customStatement(
            "UPDATE cached_records SET saved_at=42 WHERE collection='account'",
          );
          // The second page has not arrived yet. Local changes still target
          // the complete old snapshot, including accounts about to disappear.
          var oldVisible = false;
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (request, handler) async {
                if (request.queryParameters['cursor'] == 1000) {
                  oldVisible =
                      (await store.getRecord(_account, '2'))?['location_id'] ==
                          10 &&
                      await store.getRecord(_account, '1001') == null &&
                      await store.getRecord(_account, '2222') != null;
                }
                handler.next(request);
              },
            ),
          );
          await refresh();
          expect(oldVisible, isTrue);
          expect(await store.getRecord(_account, '2222'), isNull);
          expect(await store.getRecord(_account, '1001'), _row(1001));
          expect(await store.getRecords(_account, parentId: 10), isEmpty);
          expect(
            await store.getRecords(_account, parentId: 15),
            hasLength(length),
          );
          final unchanged = await db
              .customSelect(
                "SELECT COUNT(*) AS n FROM cached_records WHERE collection='account' AND saved_at=42",
              )
              .getSingle();
          expect(unchanged.read<int>('n'), 999);
          expect(
            await store.matchesRevision('accounts', {
              'watermark': 'new',
              'count': length,
            }),
            isTrue,
          );
          expect(await store.warmedAt('accounts'), isNotNull);
          await cleanStage();
        },
      );

      test(
        'Защищены локальное создание, правки и удаления из обеих очередей',
        () async {
          await store.putRecords(_account, [
            _record(-1),
            _record(2, house: 12),
            _record(5, house: 13),
            _record(2000),
            _record(2001),
            _record(2002),
          ]);
          for (final id in [2, 3, 2000]) {
            await repo.enqueueChange(
              entityType: _account,
              entityId: id,
              actionType: id == 3 ? 'delete' : 'update',
              payload: {},
            );
          }
          for (final id in [4, 5, 2001]) {
            await outbox.enqueue(
              organizationId: 7,
              userId: 2,
              docId: id,
              operationType: 'mutation:$_account',
              title: 'Тест',
              endpoint: '/accounts/$id',
              method: id == 4 ? 'DELETE' : 'PUT',
              payload: {},
            );
          }
          await refresh();
          expect(await store.getRecord(_account, '-1'), _row(-1));
          expect(await store.getRecord(_account, '2'), _row(2, house: 12));
          expect(await store.getRecord(_account, '5'), _row(5, house: 13));
          for (final id in [3, 4, 2002]) {
            expect(await store.getRecord(_account, '$id'), isNull);
          }
          for (final id in [1, 1001, 2000, 2001]) {
            expect(await store.getRecord(_account, '$id'), _row(id));
          }
          expect(await repo.pendingIds(_account), {2, 3, 2000});
          expect(await store.pendingMutationIds(_account), {4, 5, 2001});
          await cleanStage();
        },
      );

      for (final reason in [
        'отмена',
        'новое событие',
        'неполный ответ',
        'сбой сохранения версии',
      ]) {
        test('$reason — откат снимка, версии и времени обновления', () async {
          await store.putRecords(_account, [_record(2, house: 10)]);
          await store.saveRevision('accounts', _old);
          store.failRevision = reason == 'сбой сохранения версии';
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (request, handler) async {
                if (request.queryParameters['cursor'] == 1000) {
                  if (reason == 'новое событие') {
                    await store.invalidateHttpByPathPrefix('/accounts');
                  }
                  if (reason == 'отмена') cache.cancel();
                }
                handler.next(request);
              },
            ),
          );
          await expectLater(
            refresh(expected: reason == 'неполный ответ' ? length + 1 : length),
            throwsA(isA<StateError>()),
          );
          expect(await store.getRecord(_account, '2'), _row(2, house: 10));
          expect(await store.matchesRevision('accounts', _old), isTrue);
          expect(await store.warmedAt('accounts'), isNull);
          await cleanStage();
        });
      }

      test(
        'Отзыв доступа на второй странице удаляет прежние данные и временный снимок',
        () async {
          await store.putRecords(_account, [_record(2, house: 10)]);
          await store.saveRevision('accounts', _old);
          await store.markWarmed('accounts');
          final page = server.routes['GET /api/v1/sync/bootstrap']!;
          server.on(
            'GET',
            '/api/v1/sync/bootstrap',
            (request) => request.queryParameters['cursor'] == 0
                ? page(request)
                : const FakeReply(403),
          );
          await expectLater(
            refresh(),
            throwsA(
              isA<DioException>().having(
                (e) => e.response?.statusCode,
                'status',
                403,
              ),
            ),
          );
          expect(await store.hasCollection(_account), isFalse);
          expect(await store.matchesRevision('accounts', _old), isFalse);
          await cleanStage();
        },
      );
    });
  }
}
