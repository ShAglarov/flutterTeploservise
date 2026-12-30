import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/theme_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/announcement_editor_screen.dart';
import 'package:teploservice_flutter/screens/announcements_management_screen.dart';
import 'package:teploservice_flutter/screens/debt_notices_screen.dart';
import 'package:teploservice_flutter/screens/settings_screen.dart';
import 'package:teploservice_flutter/screens/whatsapp_broadcast_screen.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/offline_mutation_router.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/queue_authorization.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

import 'offline/fake_adapter.dart';

const _announcements = '/api/v1/announcements';
const _collection = OfflineCollections.residentAnnouncement;
const _wa = '/api/v1/whatsapp';
const _campaigns = '$_wa/campaigns';
const _preview = '$_campaigns/preview';
const _title = 'Учебное объявление';
const _message = 'Плановая проверка';
const _rights = PermissionSnapshot(
  isLoaded: true,
  permissions: {
    PermissionKey.scopeAllObjects: true,
    PermissionKey.announcementRead: true,
    PermissionKey.announcementCreate: true,
    PermissionKey.announcementUpdate: true,
    PermissionKey.accountRead: true,
    PermissionKey.accountCreate: true,
    PermissionKey.savedLocationRead: true,
  },
);

List<Map<String, dynamic>> get _houses => [
  for (final house in [11, 12, 13])
    {
      'id': house,
      'name': 'Учебный дом $house',
      'latitude': 0.0,
      'longitude': 0.0,
      'created_at': '2026-01-01T00:00:00Z',
    },
];

Map<String, dynamic> _resident(int id, int house, {bool optedOut = false}) => {
  'account_id': id,
  'location_id': house,
  'has_phone': true,
  'phone': '+70000000$id',
  'wa_unsubscribed': optedOut,
  if (optedOut)
    'extra_phones': [
      {'id': 42, 'phone': '+70000000042', 'wa_unsubscribed': true},
    ],
};

Finder _key(String key) => find.byKey(Key(key));

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

// Each login owns a separate database and transport. Screens, repositories,
// projection, queue subscriptions and replay all use their production code.
class _Profile {
  final int user;
  bool offline;
  PermissionSnapshot permissions = _rights;
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final api = FakeAdapter();
  late final identity = (
    org: 7,
    user: user,
    suffix: '_f06_$user',
    folder: 'f06_$user',
  );
  late final queue = OfflineOutboxRepository(db);
  late final store = OfflineCacheStore(
    db,
    organizationId: 7,
    identity: identity,
  );
  OutboxSyncService get worker => container.read(outboxSyncServiceProvider);
  late ProviderContainer container;
  final residents = {
    11: _resident(211, 11),
    12: _resident(212, 12),
    13: _resident(213, 13),
  };
  final published = <Map<String, dynamic>>[];
  final campaign = <String, dynamic>{
    'id': 55,
    'title': 'Учебная кампания',
    'status': 'queued',
    'total_count': 2,
    'campaign_purpose': 'announcement',
  };
  bool accepted = false;
  bool conflict = false;
  List<int> previewSamples = [211, 212];

  _Profile(this.user, {this.offline = false}) {
    addTearDown(db.close);
    void get(String path, Object data) =>
        api.on('GET', path, (_) => FakeReply(200, data));
    get('/api/v1/users/work-location', {'enabled': false, 'active': false});
    get('$_wa/pulse/reviews/summary', {});
    get('/api/v1/locations/', _houses);
    get('/api/v1/locations/count', {'count': 3});
    get('/api/v1/boiler-houses/', []);
    get(_announcements, {'items': published});
    api.on('POST', _announcements, (r) {
      published.add({
        ...Map<String, dynamic>.from(r.data as Map),
        'id': 57,
        'target_summary': 'Учебные дома 11 и 12',
      });
      return const FakeReply(201, {'id': 57, 'status': 'created'});
    });
    get('$_wa/session/status', {'status': 'ready', 'org_id': '7'});
    get('$_wa/bot/settings', {});
    api.on('GET', '$_wa/recipients', (r) {
      final house = r.queryParameters['location_id'];
      final rows = house == null
          ? residents.values.toList()
          : [residents[house]];
      return FakeReply(200, {
        'total': rows.length,
        'with_phone_count': rows.length,
        'items': rows,
      });
    });
    api.on(
      'POST',
      _preview,
      (r) => FakeReply(200, {
        'active_recipients': previewSamples.length,
        'total_recipients': previewSamples.length,
        'preview_token': 'review-${posts(_preview).length}',
        'samples': [
          for (final id in previewSamples)
            {'account_id': id, 'rendered_message': _message},
        ],
      }),
    );
    api.on('POST', _campaigns, (r) {
      if (conflict) {
        return const FakeReply(409, {'detail': 'Состав получателей изменился'});
      }
      accepted = true;
      return FakeReply(201, campaign);
    });
    api.on(
      'GET',
      _campaigns,
      (r) => FakeReply(200, {
        'items': [if (accepted) campaign],
      }),
    );
    api.on(
      'GET',
      '$_campaigns/55',
      (r) => FakeReply(200, {
        ...campaign,
        'recipients': [
          for (final id in [211, 212])
            {
              'id': id,
              'campaign_id': 55,
              'account_id': id,
              'status': 'sent',
              'fio': 'Учебный ЛС $id',
              'rendered_message': _message,
            },
        ],
      }),
    );
    api.on(
      'GET',
      '$_wa/monthly-report',
      (r) => FakeReply(200, {
        'month': r.queryParameters['month'],
        'summary': {
          'total_with_phone': 3,
          'sent_accounts_count': 2,
          'not_sent_count': 1,
        },
        'not_sent_account_ids': [213],
        'items': [
          for (final id in [211, 212])
            {'account_id': id, 'month_status': 'sent', 'sent_count': 1},
          {'account_id': 213, 'month_status': 'not_sent', 'sent_count': 0},
        ],
      }),
    );
  }

  List<RequestOptions> posts(String path) => api.requests
      .where((r) => r.method == 'POST' && r.uri.path == path)
      .toList();
  Iterable<String> get writes => api.calls.where((c) => !c.startsWith('GET '));
  Iterable<Object?> get houseQueries => api.requests
      .where((r) => r.uri.path == '$_wa/recipients')
      .map((r) => r.queryParameters['location_id']);

  Future<void> mount(WidgetTester t, {bool debts = false}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 1100);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          databaseProvider.overrideWithValue(db),
          dioProvider.overrideWith((ref) {
            final dio = fakeDio(api);
            ref.onDispose(dio.close);
            dio.interceptors.addAll([
              OfflineMutationInterceptor.fromRef(ref),
              OfflineCacheInterceptor(
                () => store,
                () => offline,
                requireListOwner: true,
              ),
            ]);
            return dio;
          }),
          currentOrganizationProvider.overrideWithBuild((_, _) => 7),
          currentUserProvider.overrideWith(
            (_) async => APIUserResponse(
              id: user,
              organizationId: 7,
              username: 'test',
              email: '',
              role: UserRole.manager,
              createdAt: '',
              canEditOffline: true,
            ),
          ),
          offlineIdentityProvider.overrideWithBuild((_, _) => identity),
          offlineCacheStoreProvider.overrideWithValue(store),
          offlineOutboxRepositoryProvider.overrideWithValue(queue),
          canEditOfflineProvider.overrideWithValue(true),
          queueAuthorizationProvider.overrideWith(
            (ref) => QueueAuthorization(
              gate: ref.watch(backgroundProcessGateProvider),
              isCurrent: () =>
                  !offline && ref.read(offlineIdentityProvider) == identity,
              verified: () => permissions.isLoaded,
              refresh: () async => permissions.isLoaded,
            ),
          ),
          isOfflineProvider.overrideWith((_) => offline),
          permissionStateProvider.overrideWithBuild((_, _) => permissions),
          themeControllerProvider.overrideWithBuild(
            (_, _) => ThemePreference.light,
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: debts
              ? const DebtNoticesScreen()
              : const SettingsScreen(standaloneCategoryId: 'people_orgs'),
        ),
      ),
    );
    await t.pumpAndSettle();
    container = ProviderScope.containerOf(
      t.element(find.byType(MaterialApp)),
      listen: false,
    );
    if (!debts) await _tap(t, find.text('Объявления жильцам'));
  }

  Future<void> edit(WidgetTester t, List<int> selected) async {
    await mount(t);
    expect(find.byType(AnnouncementsManagementScreen), findsOneWidget);
    await _tap(t, find.text('Создать'));
    expect(find.byType(AnnouncementEditorScreen), findsOneWidget);
    await _tap(t, find.text('Дома'));
    await _tap(t, find.text('Выбрать дома...'));
    expect(find.text('Учебный дом 13'), findsOneWidget);
    for (final id in selected) {
      await _tap(t, find.text('Учебный дом $id'));
    }
    await _tap(t, find.text('Выбрать (${selected.length})'));
    await t.enterText(find.byType(TextFormField).first, _title);
    await t.enterText(find.byType(TextFormField).last, _message);
    await t.pumpAndSettle();
    expect(writes, isEmpty);
  }

  Future<void> queuePublication(WidgetTester t) async {
    await SyncRepository(db).upsertSavedLocations(
      _houses.map(SavedLocationResponse.fromJson).toList(),
    );
    await store.markWarmed('announcements');
    await edit(t, [11, 12]);
    await _tap(t, find.text('Опубликовать').first);
    expect(api.calls, isEmpty);
    expect(find.text('Ожидает подтверждения'), findsOneWidget);
  }

  Future<int> reconnect(WidgetTester t) async {
    offline = false;
    container.invalidate(isOfflineProvider);
    final sync = worker.syncNow();
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    final result = await sync;
    await t.pumpAndSettle();
    return result;
  }

  Future<void> transfer(
    WidgetTester t, {
    List<int> selected = const [11, 12],
  }) async {
    await edit(t, selected);
    await _tap(t, _key('announcement_editor_whatsapp_btn'));
    expect(find.byType(WhatsappBroadcastScreen), findsOneWidget);
    expect(houseQueries, selected);
    expect(writes, isEmpty);
    expect(_key('wa_check_213'), findsNothing);
  }
}

void _scenario(String name, WidgetTesterCallback test) {
  testWidgets('F06. $name', (t) async {
    try {
      await test(t);
    } finally {
      await t.pumpWidget(const SizedBox.shrink());
      // Drift releases cancelled query streams on the next tick.
      await t.pump(const Duration(milliseconds: 1));
    }
  });
}

Future<void> _showInComposer(WidgetTester t, Finder f) async {
  final list = find.descendant(
    of: find.byType(DraggableScrollableSheet),
    matching: find.byType(ListView),
  );
  final controller = t.widget<ListView>(list).controller!;
  for (var i = 0; i < 30 && f.evaluate().isEmpty; i++) {
    controller.jumpTo(
      (controller.offset + 300).clamp(0, controller.position.maxScrollExtent),
    );
    await t.pump();
  }
  expect(f, findsOneWidget);
}

bool _canLaunch(WidgetTester t) =>
    t.widget<FilledButton>(_key('wa_launch_campaign_btn')).onPressed != null;

void _assertAudience(RequestOptions request, List<int> ids) {
  expect(request.data['account_ids'], unorderedEquals(ids));
  expect(request.data['campaign_purpose'], 'announcement');
  expect(request.data['message_template'], '*$_title*\n\n$_message');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  _scenario(
    'Два дома без сети, смена профиля и подтверждение одной публикации',
    (t) async {
      final a = _Profile(9, offline: true);
      await a.queuePublication(t);
      expect(
        find.text('Сохранено на устройстве. Ожидает подтверждения'),
        findsOneWidget,
      );
      expect(find.text('2 дома'), findsOneWidget);
      expect(find.text('Все дома'), findsNothing);
      expect(find.text('Редактировать'), findsNothing);
      final op = (await a.queue.getUnsyncedForOrganization(
        7,
        userId: 9,
      )).single;
      expect(op.id, 1);
      expect(op.status, OutboxStatus.pending);
      expect(op.docId, isNegative);
      expect(_key('announcement_${op.docId}'), findsOneWidget);
      final local = (await a.store.getRecord(_collection, '${op.docId}'))!;
      expect(local['target_location_ids'], [11, 12]);
      expect(local['_local_pending'], true);
      final payload = OfflineOutboxRepository.decodePayload(op);
      expect(payload['projection']['target_location_ids'], [11, 12]);

      // Distinct in-memory executors, never a shared SQLite file.
      final previous = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
      final _Profile b;
      try {
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        b = _Profile(10);
      } finally {
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = previous;
      }
      await b.mount(t);
      expect(find.text(_title), findsNothing);
      expect(find.text('Ожидает подтверждения'), findsNothing);
      expect(await b.worker.syncNow(), 0);
      expect(b.writes, isEmpty);
      expect(await b.store.getRecord(_collection, '${op.docId}'), isNull);
      await a.mount(t);
      expect(find.text(_title), findsOneWidget);
      expect(find.text('Ожидает подтверждения'), findsOneWidget);
      expect(await a.reconnect(t), 1);
      expect(await a.worker.syncNow(), 0);
      expect(
        a.api.calls.where((c) => c == 'GET $_announcements'),
        hasLength(1),
      );
      expect(a.writes, ['POST $_announcements']);
      final request = a.posts(_announcements).single;
      expect(request.headers['Idempotency-Key'], op.idempotencyKey);
      expect(request.data['target_type'], 'location');
      expect(request.data['target_location_ids'], [11, 12]);
      final receipt = (await a.queue.getById(op.id))!;
      expect(receipt.status, OutboxStatus.synced);
      expect(receipt.docId, 57);
      expect(await a.store.getRecord(_collection, '${op.docId}'), isNull);
      final confirmed = (await a.store.getRecord(_collection, '57'))!;
      expect(confirmed['_local_pending'], isNull);
      expect(confirmed['target_location_ids'], [11, 12]);
      expect(_key('announcement_57'), findsOneWidget);
      expect(_key('announcement_${op.docId}'), findsNothing);
      expect(find.text(_title), findsOneWidget);
      expect(find.text('Учебные дома 11 и 12'), findsOneWidget);
      expect(find.text('Ожидает подтверждения'), findsNothing);
      expect(find.text('Редактировать'), findsOneWidget);

      // Reopen the confirmed record, not another draft with the same title.
      await _tap(t, find.text('Редактировать'));
      await _tap(t, _key('announcement_editor_whatsapp_btn'));
      expect(a.houseQueries, [11, 12]);
      expect(a.writes, ['POST $_announcements']);
      await _tap(t, _key('wa_send_safe_btn'));
      _assertAudience(a.posts(_preview).single, [211, 212]);
      expect(a.writes, ['POST $_announcements', 'POST $_preview']);
    },
  );

  for (final revoke in [false, true]) {
    _scenario(
      'Проверка очереди при отказе. ${revoke ? "Отзыв права" : "Ответ 422"}',
      (t) async {
        final p = _Profile(9, offline: true);
        await p.queuePublication(t);
        const reason = 'Дом исключён из списка обслуживания';
        if (revoke) {
          p.permissions = _rights.copyWith(
            permissions: {
              ..._rights.permissions,
              PermissionKey.announcementCreate: false,
            },
          );
          p.container.invalidate(permissionStateProvider);
          await t.pumpAndSettle();
        } else {
          p.api.on(
            'POST',
            _announcements,
            (_) => const FakeReply(422, {'detail': reason}),
          );
        }
        expect(await p.reconnect(t), 0);
        final op = (await p.queue.getUnsyncedForOrganization(
          7,
          userId: 9,
        )).single;
        expect(op.status, OutboxStatus.failedNeedsReview);
        expect(op.lastErrorRu, contains(revoke ? 'права доступа' : reason));
        expect(op.docId, isNegative);
        expect(find.text('Требует проверки'), findsOneWidget);
        expect(find.text(op.lastErrorRu!), findsOneWidget);
        expect(find.text('2 дома'), findsOneWidget);
        expect(find.text('Ожидает подтверждения'), findsNothing);
        expect(await p.worker.syncNow(), 0);
        expect(p.writes, [if (!revoke) 'POST $_announcements']);
      },
    );
  }

  _scenario('Один ЛС в двух домах с разными отписками блокирует перенос', (
    t,
  ) async {
    final p = _Profile(9);
    p.residents[11] = _resident(211, 11, optedOut: true);
    p.residents[12] = _resident(211, 12);
    await p.transfer(t);
    expect(_key('wa_send_disabled_btn'), findsOneWidget);
    expect(_key('wa_send_safe_btn'), findsNothing);
    expect(p.writes, isEmpty);
  });

  _scenario('Перекрытие страниц с изменившейся отпиской блокирует перенос', (
    t,
  ) async {
    final p = _Profile(9);
    p.api.on(
      'GET',
      '$_wa/recipients',
      (r) => FakeReply(200, {
        'total': 3,
        'items': r.queryParameters['skip'] == 0
            ? [_resident(211, 11), _resident(221, 11, optedOut: true)]
            : [_resident(221, 11), _resident(231, 11)],
      }),
    );
    await p.edit(t, [11]);
    await _tap(t, _key('announcement_editor_whatsapp_btn'));
    expect(p.houseQueries, [11, 11]);
    expect(_key('wa_send_safe_btn'), findsNothing);
    expect(_key('wa_send_disabled_btn'), findsOneWidget);
    expect(p.writes, isEmpty);
  });

  for (final oneHouse in [true, false]) {
    _scenario(
      oneHouse
          ? 'Один дом без расширения до организации'
          : 'Два дома, оба номера второго ЛС отписаны',
      (t) async {
        final p = _Profile(9)..previewSamples = [211];
        p.campaign['total_count'] = 1;
        if (!oneHouse) p.residents[12] = _resident(212, 12, optedOut: true);
        await p.transfer(t, selected: oneHouse ? [11] : [11, 12]);
        expect(t.widget<Checkbox>(_key('wa_check_211')).value, true);
        if (oneHouse) {
          expect(_key('wa_check_212'), findsNothing);
        } else {
          expect(t.widget<Checkbox>(_key('wa_check_212')).onChanged, isNull);
        }
        await _tap(t, _key('wa_send_safe_btn'));
        expect(p.writes, ['POST $_preview']);
        _assertAudience(p.posts(_preview).single, [211]);
        await _tap(t, _key('wa_launch_campaign_btn'));
        expect(p.writes, ['POST $_preview', 'POST $_campaigns']);
        _assertAudience(p.posts(_campaigns).single, [211]);
      },
    );
  }

  _scenario(
    'Одинаковое количество, подмена ЛС в предпросмотре блокирует запуск',
    (t) async {
      final p = _Profile(9)..previewSamples = [211, 213];
      await p.transfer(t);
      await _tap(t, _key('wa_send_safe_btn'));
      _assertAudience(p.posts(_preview).single, [211, 212]);
      expect(_canLaunch(t), false);
      await _showInComposer(t, find.textContaining('вне выбранной аудитории'));
      expect(p.writes, ['POST $_preview']);
    },
  );

  _scenario('Чужой дом в ответе. Перенос заблокирован до нового выбора', (
    t,
  ) async {
    final p = _Profile(9);
    p.residents[12] = _resident(213, 13);
    await p.transfer(t);
    expect(_key('wa_send_disabled_btn'), findsOneWidget);
    expect(_key('wa_send_safe_btn'), findsNothing);
    expect(_key('wa_send_instant_btn'), findsNothing);
    expect(_key('wa_launch_campaign_btn'), findsNothing);
    expect(p.writes, isEmpty);

    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(AnnouncementEditorScreen), findsOneWidget);
    await _tap(t, find.text('Выбрано домов: 2 (изменить)'));
    await _tap(t, find.text('Учебный дом 12').hitTestable());
    await _tap(t, find.text('Выбрать (1)'));
    await _tap(t, _key('announcement_editor_whatsapp_btn'));
    expect(p.houseQueries, [11, 12, 11]);
    expect(p.writes, isEmpty);
    p.previewSamples = [211];
    await _tap(t, _key('wa_send_safe_btn'));
    _assertAudience(p.posts(_preview).single, [211]);
    expect(_canLaunch(t), true);
    expect(p.writes, ['POST $_preview']);
  });

  _scenario('Обрыв сети после предпросмотра не ставит кампанию в очередь', (
    t,
  ) async {
    final p = _Profile(9);
    await p.transfer(t);
    await _tap(t, _key('wa_send_safe_btn'));
    expect(_canLaunch(t), true);
    p.offline = true;
    p.container.invalidate(isOfflineProvider);
    await t.pumpAndSettle();
    expect(_canLaunch(t), false);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(_key('wa_send_safe_btn'), findsNothing);
    expect(p.writes, ['POST $_preview']);
    expect(await p.queue.getUnsyncedForOrganization(7, userId: 9), isEmpty);
  });

  for (final change in ['подмена ЛС', 'отписка', 'смена профиля']) {
    _scenario('Повторная проверка после 409 при изменении данных ($change)', (
      t,
    ) async {
      final p = _Profile(9)..conflict = true;
      await p.transfer(t);
      await _tap(t, _key('wa_send_safe_btn'));
      expect(_canLaunch(t), true);
      if (change == 'подмена ЛС') {
        p.residents[12] = _resident(222, 12);
      } else if (change == 'отписка') {
        p.residents[12] = _resident(212, 12, optedOut: true);
      } else {
        p.api.on('POST', _campaigns, (r) {
          p.container.read(offlineIdentityProvider.notifier).clear();
          return const FakeReply(409);
        });
      }
      await _tap(t, _key('wa_launch_campaign_btn'));
      expect(_canLaunch(t), false);
      await _showInComposer(t, _key('wa_refresh_preview'));
      await _tap(t, _key('wa_refresh_preview'));
      expect(_canLaunch(t), false);
      expect(p.writes, ['POST $_preview', 'POST $_campaigns']);
    });
  }

  _scenario(
    'Новый сигнал во время сверки после 409 не возвращает устаревший выбор',
    (t) async {
      final p = _Profile(9)..conflict = true;
      await p.transfer(t);
      await _tap(t, _key('wa_send_safe_btn'));
      final delayed = Completer<void>();
      var intercepted = false;
      p.container
          .read(dioProvider)
          .interceptors
          .add(
            InterceptorsWrapper(
              onResponse: (response, handler) async {
                final r = response.requestOptions;
                if (!intercepted &&
                    r.uri.path == '$_wa/recipients' &&
                    r.queryParameters['location_id'] == 12) {
                  intercepted = true;
                  await delayed.future;
                }
                handler.next(response);
              },
            ),
          );
      await t.tap(_key('wa_launch_campaign_btn'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(intercepted, true);
      p.container
          .read(realtimeEventBusProvider)
          .publish(
            RealtimeDomainEvent(
              entityType: 'account',
              action: RealtimeAction.update,
              rawAction: 'update',
              receivedAt: t.binding.clock.now(),
            ),
          );
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(p.houseQueries, [11, 12, 11, 12, 11, 12]);
      delayed.complete();
      await t.pumpAndSettle();
      await _showInComposer(t, _key('wa_refresh_preview'));
      await _tap(t, _key('wa_refresh_preview'));
      expect(_canLaunch(t), false);
      expect(p.writes, ['POST $_preview', 'POST $_campaigns']);
    },
  );

  _scenario('Два дома, 409, повторная проверка, запуск, история и отчёт', (
    t,
  ) async {
    final p = _Profile(9)..conflict = true;
    await p.transfer(t);
    expect(find.text('Объявление · 2 дома'), findsOneWidget);
    await _tap(t, _key('wa_send_safe_btn'));
    expect(p.writes, ['POST $_preview']);
    _assertAudience(p.posts(_preview).single, [211, 212]);
    expect(_canLaunch(t), true);
    await _tap(t, _key('wa_launch_campaign_btn'));
    expect(_canLaunch(t), false);
    expect(p.accepted, false);
    final first = p.posts(_campaigns).single;
    _assertAudience(first, [211, 212]);
    expect(first.data['preview_token'], 'review-1');
    await t.pump(const Duration(seconds: 1));
    expect(p.writes, ['POST $_preview', 'POST $_campaigns']);
    p.conflict = false;
    await _showInComposer(t, _key('wa_refresh_preview'));
    await _tap(t, _key('wa_refresh_preview'));
    expect(_canLaunch(t), true);
    expect(p.posts(_campaigns), hasLength(1));
    _assertAudience(p.posts(_preview).last, [211, 212]);
    await _tap(t, _key('wa_launch_campaign_btn'));
    final second = p.posts(_campaigns).last;
    _assertAudience(second, [211, 212]);
    expect(second.data['preview_token'], 'review-2');
    expect(
      second.data['account_ids'],
      unorderedEquals(p.posts(_preview).last.data['account_ids'] as List),
    );
    expect(find.text('В очереди'), findsOneWidget);
    expect(find.text('Учебная кампания'), findsOneWidget);

    p.campaign.addAll({'status': 'completed', 'sent_count': 2});
    p.container
        .read(realtimeEventBusProvider)
        .publish(
          RealtimeDomainEvent(
            entityType: 'whatsapp_campaign',
            action: RealtimeAction.update,
            rawAction: 'update',
            receivedAt: t.binding.clock.now(),
          ),
        );
    await t.pump();
    await t.pumpAndSettle();
    expect(find.text('Завершена'), findsOneWidget);
    expect(find.text('В очереди'), findsNothing);
    await _tap(t, find.text('Учебная кампания'));
    expect(p.api.calls.where((c) => c == 'GET $_campaigns/55'), hasLength(1));
    expect(find.text('Учебный ЛС 211'), findsOneWidget);
    expect(find.text('Учебный ЛС 212'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await _tap(t, find.text('По месяцам'));
    expect(_key('wa_kpi_sent'), findsOneWidget);
    expect(_key('wa_monthly_row_211'), findsOneWidget);
    expect(_key('wa_monthly_row_212'), findsOneWidget);
    // The global report includes an unserved house. It must not be possible
    // to start a new campaign to it under this editor's restricted selection.
    expect(_key('wa_monthly_send_missing_btn'), findsNothing);
    expect(
      p.api.calls.where((c) => c == 'GET $_wa/monthly-report'),
      hasLength(1),
    );
    final onlineCalls = p.api.calls.length;
    expect(p.houseQueries, [11, 12, 11, 12, 11, 12]);
    p.offline = true;
    p.container.invalidate(isOfflineProvider);
    await t.pumpAndSettle();
    await _tap(t, find.text('Рассылки (1)'));
    await _tap(t, find.text('Учебная кампания'));
    expect(find.text('Учебный ЛС 211'), findsOneWidget);
    expect(find.text('Учебный ЛС 212'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await _tap(t, find.text('По месяцам'));
    expect(_key('wa_monthly_row_211'), findsOneWidget);
    expect(_key('wa_monthly_row_212'), findsOneWidget);
    expect(_key('wa_monthly_send_missing_btn'), findsNothing);
    expect(p.api.calls, hasLength(onlineCalls));
    expect(p.writes, [
      'POST $_preview',
      'POST $_campaigns',
      'POST $_preview',
      'POST $_campaigns',
    ]);
    expect(await p.queue.getUnsyncedForOrganization(7, userId: 9), isEmpty);
  });

  for (final state in ['доступ', 'отзыв права', 'выход']) {
    _scenario('Вход из уведомлений без повторной публикации, $state', (
      t,
    ) async {
      final p = _Profile(9);
      const send = '/api/v1/debt-notices/mass-send-announcements';
      p.api.on(
        'GET',
        '/api/v1/debt-notices/',
        (_) => const FakeReply(200, [
          {
            'id': 101,
            'account_id': 211,
            'status': 'draft',
            'notice_type': 'pretrial',
            'debt_amount': 100,
            'period_to': '2026-01-01',
          },
        ]),
      );
      p.api.on(
        'POST',
        send,
        (_) => const FakeReply(200, {
          'sent_count': 1,
          'announcement_ids': [88],
        }),
      );
      await p.mount(t, debts: true);
      await _tap(t, _key('debt_notices_mass_send_ann_btn'));
      expect(p.writes, isEmpty);
      await _tap(t, _key('mass_ann_submit_btn'));
      expect(p.posts(send).single.data['notice_ids'], [101]);
      expect(find.text('Объявления'), findsOneWidget);
      if (state == 'выход') {
        p.container.read(offlineIdentityProvider.notifier).clear();
        await t.pumpAndSettle();
      } else if (state == 'отзыв права') {
        p.permissions = _rights.copyWith(
          permissions: {
            ..._rights.permissions,
            PermissionKey.announcementRead: false,
          },
        );
        p.container.invalidate(permissionStateProvider);
        await t.pumpAndSettle();
      }
      await _tap(t, find.text('Объявления'));
      expect(
        find.byType(AnnouncementsManagementScreen),
        state == 'доступ' ? findsOneWidget : findsNothing,
      );
      expect(
        p.api.calls.where((c) => c == 'GET $_announcements'),
        hasLength(state == 'доступ' ? 1 : 0),
      );
      expect(p.writes, ['POST $send']);
    });
  }
}
