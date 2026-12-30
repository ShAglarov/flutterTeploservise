import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/announcement_audience.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/announcement_editor_screen.dart';
import 'package:teploservice_flutter/screens/web_modules.dart' as web;
import 'package:teploservice_flutter/screens/whatsapp_broadcast_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/whatsapp_broadcast_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

import 'cohesion_announcement_houses.dart';
import 'offline/fake_adapter.dart';

const _root = '/api/v1/whatsapp';
const _preview = '$_root/campaigns/preview';
const _campaign = '$_root/campaigns';
const _recipients = '$_root/recipients';
final _houses = AnnouncementAudience.fromTarget(
  'location',
  locationIds: [11, 12, 11],
  accountId: null,
)!;

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.scopeAllObjects: true,
      PermissionKey.announcementRead: true,
      PermissionKey.announcementCreate: true,
    },
  );
  void limitHouses() => state = state.copyWith(
    permissions: {...state.permissions, PermissionKey.scopeAllObjects: false},
  );
  void revoke() => state = state.copyWith(
    permissions: {PermissionKey.announcementRead: true},
  );
}

Map<String, dynamic> _row(int id, int house, {bool unsubscribed = false}) => {
  'account_id': id,
  'location_id': house,
  'has_phone': true,
  'phone': '+7000000${id.toString().padLeft(4, '0')}',
  'wa_unsubscribed': unsubscribed,
};

FakeReply _page(int total, List<Map<String, dynamic>> items) =>
    FakeReply(200, {'total': total, 'items': items, 'with_phone_count': total});

class _Server {
  final api = FakeAdapter();
  final rights = _Rights();
  final _pending = <RequestOptions>{};
  late final Dio dio = fakeDio(api);
  final pages = <(int?, int)>[];
  final previews = <Map>[];
  final launches = <Map>[];
  final expected = List.generate(252, (i) => i + 1);
  bool historyReady = false;
  bool badSample = false;
  Completer<void>? delayed;
  FakeReply? lastHouse;
  FakeReply? secondPage;

  _Server() {
    void get(String path, Object data) =>
        api.on('GET', path, (_) => FakeReply(200, data));
    get('/api/v1/locations/', []);
    get('/api/v1/boiler-houses/', []);
    get('$_root/session/status', {'status': 'ready', 'org_id': '1'});
    get('$_root/bot/settings', {});
    get('$_root/monthly-report', {
      'month': '2026-04',
      'summary': {'not_sent_count': 1, 'total_with_phone': 1},
      'not_sent_account_ids': [999],
      'items': [],
    });
    const receipt = {
      'id': 55,
      'title': 'Подтверждённая кампания',
      'status': 'queued',
      'total_count': 252,
      'campaign_purpose': 'announcement',
    };
    api.on(
      'GET',
      _campaign,
      (_) => FakeReply(200, {
        'items': [
          if (historyReady) {...receipt, 'status': 'completed'},
        ],
      }),
    );
    api.on('GET', _recipients, (r) {
      final house = r.queryParameters['location_id'] as int?;
      final skip = r.queryParameters['skip'] as int;
      pages.add((house, skip));
      if (house == 12) {
        return lastHouse ??
            _page(2, [_row(252, 12), _row(254, 12, unsubscribed: true)]);
      }
      if (house != 11) {
        return _page(3, [_row(999, 13), _row(8, 11), _row(10, 12)]);
      }
      if (skip == 0) {
        return _page(251, [for (var i = 1; i <= 250; i++) _row(i, 11)]);
      }
      return secondPage ?? _page(251, [_row(250, 11), _row(251, 11)]);
    });
    api.on('POST', _preview, (r) {
      previews.add(r.data as Map);
      final ids = (r.data as Map)['account_ids'] as List?;
      return FakeReply(200, {
        'active_recipients': ids?.length ?? 3,
        'total_recipients': ids?.length ?? 3,
        'preview_token': 'verified',
        'samples': [
          {
            'account_id': badSample ? 999 : ids?.first ?? 999,
            'rendered_message': 'Уведомление',
          },
        ],
      });
    });
    api.on('POST', _campaign, (r) {
      launches.add(r.data as Map);
      return const FakeReply(201, receipt);
    });
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          _pending.add(r);
          h.next(r);
        },
        onError: (e, h) {
          _pending.remove(e.requestOptions);
          h.next(e);
        },
        onResponse: (r, h) async {
          _pending.remove(r.requestOptions);
          if (r.requestOptions.uri.path == _preview && delayed != null) {
            await delayed!.future;
          }
          h.next(r);
        },
      ),
    );
  }

  Future<void> open(WidgetTester t, Widget home) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 1100);
    addTearDown(t.view.reset);
    addTearDown(dio.close);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          permissionStateProvider.overrideWith(() => rights),
          isOfflineProvider.overrideWithValue(false),
          locationServiceProvider.overrideWithValue(AnnouncementHouses()),
        ],
        child: MaterialApp(theme: AppTheme.lightTheme, home: home),
      ),
    );
    await settle(t);
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await settle(t);
    await t.tap(f);
    await settle(t);
  }

  Future<void> event(WidgetTester t, String entity) async {
    final container = ProviderScope.containerOf(
      t.element(find.byType(WhatsappBroadcastScreen)),
      listen: false,
    );
    container
        .read(realtimeEventBusProvider)
        .publish(
          RealtimeDomainEvent(
            entityType: entity,
            action: RealtimeAction.update,
            rawAction: 'update',
            receivedAt: DateTime.now(),
          ),
        );
    await t.pump();
    await settle(t);
  }

  Future<void> settle(WidgetTester t) async {
    if (kIsWeb) {
      // In Chrome, reading Dio's response stream can resume on the browser
      // event loop. Flutter's simulated clock alone never yields to that loop.
      final end = t.binding.clock.fromNowBy(const Duration(seconds: 15));
      do {
        await t.pump(const Duration(milliseconds: 100));
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        await t.pump();
        if (t.binding.clock.now().isAfter(end)) {
          fail(
            'Не завершились кадры или запросы: ${_pending.map((r) => r.path)}',
          );
        }
      } while (t.binding.hasScheduledFrame || _pending.isNotEmpty);
    }
    await t.pumpAndSettle();
  }
}

Finder _key(String k) => find.byKey(Key(k));
bool _launchable(WidgetTester t) =>
    t.widget<FilledButton>(_key('wa_launch_campaign_btn')).onPressed != null;

void main() {
  for (final deferred in [false, true]) {
    testWidgets(
      'Дома 11 и 12, 252 доступных ЛС, одна рассылка, вход ${deferred ? "Web" : "из редактора"}',
      (t) async {
        final srv = _Server();
        if (deferred) {
          await srv.open(
            t,
            web.WhatsappBroadcastScreen(
              announcementAudience: _houses,
              initialTitle: 'Ремонт',
              initialMessage: '*Ремонт*\n\nУведомление',
            ),
          );
        } else {
          await srv.open(
            t,
            const AnnouncementEditorScreen(initialTargetType: 'location'),
          );
          await srv.tap(t, find.text('Выбрать дома...'));
          for (final id in [11, 12]) {
            await srv.tap(t, find.text('Мира, $id'));
          }
          await srv.tap(t, find.text('Выбрать (2)'));
          await t.enterText(find.byType(TextFormField).first, 'Ремонт');
          await t.enterText(find.byType(TextFormField).last, 'Уведомление');
          await srv.tap(t, _key('announcement_editor_whatsapp_btn'));
        }
        expect(find.text('Объявление · 2 дома'), findsOneWidget);
        expect(srv.api.calls.where((c) => c.startsWith('POST')), isEmpty);
        expect(srv.pages, [(11, 0), (11, 250), (12, 0)]);
        for (final req in srv.api.requests.where(
          (r) => r.uri.path == _recipients,
        )) {
          expect(req.extra[offlineBypassExtraKey], true);
          expect(req.queryParameters['limit'], 250);
        }
        await srv.tap(t, _key('wa_send_safe_btn'));
        expect(srv.previews.single['account_ids'], srv.expected);
        expect(srv.previews.single['campaign_purpose'], 'announcement');
        expect(
          srv.previews.single['message_template'],
          '*Ремонт*\n\nУведомление',
        );
        expect(srv.launches, isEmpty);
        expect(_launchable(t), true);
        await srv.tap(t, _key('wa_launch_campaign_btn'));
        expect(srv.launches.single['account_ids'], srv.expected);
        expect(srv.launches.single['preview_token'], 'verified');
        expect(srv.api.calls.any((r) => r.contains('/announcements')), false);
        expect(find.text('Подтверждённая кампания'), findsOneWidget);
        expect(find.text('В очереди'), findsOneWidget);
        srv.historyReady = true;
        await srv.event(t, 'whatsapp_campaign');
        expect(find.text('Завершена'), findsOneWidget);
        expect(find.text('В очереди'), findsNothing);
        expect(srv.launches, hasLength(1));
        await srv.tap(t, find.text('По месяцам'));
        expect(_key('wa_monthly_send_missing_btn'), findsNothing);
        await srv.tap(t, find.text('Рассылки (1)'));
        expect(find.text('Подтверждённая кампания'), findsOneWidget);
      },
    );
  }

  testWidgets('Изменение дома после предпросмотра блокирует старый запуск', (
    t,
  ) async {
    final srv = _Server();
    await srv.open(t, WhatsappBroadcastScreen(announcementAudience: _houses));
    await srv.tap(t, _key('wa_send_safe_btn'));
    expect(_launchable(t), true);
    srv.lastHouse = _page(1, [_row(999, 13)]);
    await srv.event(t, 'account');
    expect(_launchable(t), false);
    expect(srv.launches, isEmpty);
    Navigator.of(t.element(_key('wa_launch_campaign_btn'))).pop();
    await srv.settle(t);
    expect(_key('wa_send_safe_btn'), findsNothing);
  });
  testWidgets('Адресат все дома остаётся явным при входе из редактора', (
    t,
  ) async {
    final srv = _Server();
    await srv.open(t, const AnnouncementEditorScreen());
    await srv.tap(t, _key('announcement_editor_whatsapp_btn'));
    expect(find.text('Объявление · Все дома'), findsOneWidget);
    expect(srv.pages, [(null, 0)]);
    expect(srv.launches, isEmpty);
    await srv.tap(t, _key('wa_send_safe_btn'));
    expect(srv.previews.single.containsKey('account_ids'), false);
    expect(srv.launches, isEmpty);
  });

  for (final scenario in [
    'обрыв',
    'дом 13',
    'неизвестный дом',
    'нет данных',
    'дубль без полного набора',
    'изменение total',
  ]) {
    testWidgets('Рассылка заблокирована при ошибке списка — $scenario', (
      t,
    ) async {
      final srv = _Server();
      switch (scenario) {
        case 'обрыв':
          srv.secondPage = const FakeReply.offline();
        case 'дом 13':
          srv.lastHouse = _page(1, [_row(999, 13)]);
        case 'неизвестный дом':
          srv.lastHouse = _page(1, [_row(252, 12)..remove('location_id')]);
        case 'нет данных':
          srv.lastHouse = _page(0, []);
        case 'дубль без полного набора':
          srv.secondPage = _page(251, [_row(250, 11)]);
        case 'изменение total':
          srv.secondPage = _page(252, [_row(251, 11), _row(252, 11)]);
      }
      await srv.open(t, WhatsappBroadcastScreen(announcementAudience: _houses));
      expect(_key('wa_send_safe_btn'), findsNothing);
      expect(_key('wa_send_disabled_btn'), findsOneWidget);
      expect(srv.previews, isEmpty);
      expect(srv.launches, isEmpty);
    });
  }
  testWidgets('Пустой выбор домов не открывает всех абонентов', (t) async {
    final srv = _Server();
    await srv.open(
      t,
      const AnnouncementEditorScreen(initialTargetType: 'location'),
    );
    await srv.tap(t, _key('announcement_editor_whatsapp_btn'));
    expect(find.byType(WhatsappBroadcastScreen), findsNothing);
    expect(srv.api.calls, isEmpty);
  });
  testWidgets(
    'Один ЛС, снятие выделения и повторный отбор не расширяют аудиторию',
    (t) async {
      final srv = _Server();
      final selected = AnnouncementAudience.fromTarget(
        'account',
        locationIds: [],
        accountId: 8,
      )!;
      await srv.open(
        t,
        WhatsappBroadcastScreen(announcementAudience: selected),
      );
      expect(_key('wa_check_999'), findsNothing);
      await srv.tap(t, _key('wa_check_8'));
      expect(_key('wa_send_safe_btn'), findsNothing);
      await srv.tap(t, _key('wa_check_8'));
      await srv.tap(t, _key('wa_send_safe_btn'));
      expect(srv.previews.single['account_ids'], [8]);
      await srv.tap(t, _key('wa_launch_campaign_btn'));
      expect(srv.launches.single['account_ids'], [8]);
    },
  );
  testWidgets(
    'Снятие права при ожидании предпросмотра блокирует поздний ответ',
    (t) async {
      final srv = _Server()..delayed = Completer<void>();
      await srv.open(t, WhatsappBroadcastScreen(announcementAudience: _houses));
      await t.tap(_key('wa_send_safe_btn'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(srv.previews.single['account_ids'], srv.expected);
      srv.rights.revoke();
      srv.delayed!.complete();
      await srv.settle(t);
      expect(_launchable(t), false);
      expect(srv.launches, isEmpty);
    },
  );
  testWidgets(
    'Смена области полномочий требует повторного выбора без расширения аудитории',
    (t) async {
      final srv = _Server();
      await srv.open(t, WhatsappBroadcastScreen(announcementAudience: _houses));
      await srv.tap(t, _key('wa_check_1'));
      await srv.tap(t, _key('wa_send_safe_btn'));
      expect(srv.previews.single['account_ids'], srv.expected.skip(1).toList());
      expect(_launchable(t), true);
      srv.lastHouse = const FakeReply(403, {
        'detail': 'Дом больше не доступен',
      });
      srv.rights.limitHouses();
      await srv.settle(t);
      expect(_launchable(t), false);
      Navigator.of(t.element(_key('wa_launch_campaign_btn'))).pop();
      await srv.settle(t);
      expect(_key('wa_send_safe_btn'), findsNothing);
      expect(srv.pages.last, (12, 0));
      expect(srv.launches, isEmpty);
    },
  );
  testWidgets('ЛС за пределами выбранных домов в ответе предпросмотра', (
    t,
  ) async {
    final srv = _Server()..badSample = true;
    await srv.open(t, WhatsappBroadcastScreen(announcementAudience: _houses));
    await srv.tap(t, _key('wa_send_safe_btn'));
    expect(_launchable(t), false);
    expect(srv.launches, isEmpty);
  });
  test(
    'Явный пустой список и некорректный ID не сериализуются как все',
    () async {
      final srv = _Server();
      addTearDown(srv.dio.close);
      final service = WhatsappBroadcastService(srv.dio);
      for (final ids in [
        <int>[],
        [0],
        [1, -1],
      ]) {
        await expectLater(
          service.previewCampaign(messageTemplate: 'Текст', accountIds: ids),
          throwsArgumentError,
        );
        await expectLater(
          service.createCampaign(
            messageTemplate: 'Текст',
            title: 'Тема',
            accountIds: ids,
          ),
          throwsArgumentError,
        );
      }
      expect(srv.api.requests, isEmpty);
    },
  );
}
