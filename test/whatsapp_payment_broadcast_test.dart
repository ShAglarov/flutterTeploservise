import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/screens/whatsapp_broadcast_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

import 'offline/fake_adapter.dart';

const _root = '/api/v1/whatsapp';
const _gis = 'allow_gis_owner_match_without_consent';

class _Permissions extends PermissionStateNotifier {
  final bool issue;
  _Permissions(this.issue);

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.announcementRead: true,
      PermissionKey.announcementCreate: true,
      PermissionKey.accountCreate: issue,
    },
  );
}

class _FakeBankCampaigns {
  final adapter = FakeAdapter();
  final previews = <Map<String, dynamic>>[];
  final launches = <Map<String, dynamic>>[];
  bool connected = true;
  bool empty = false;
  bool oldServer = false;
  bool changed = false;

  _FakeBankCampaigns() {
    adapter.on(
      'GET',
      '$_root/session/status',
      (_) => const FakeReply(200, {'org_id': '1', 'status': 'ready'}),
    );
    adapter.on(
      'GET',
      '$_root/campaigns',
      (_) => const FakeReply(200, {'items': [], 'total': 0}),
    );
    adapter.on(
      'GET',
      '$_root/bot/settings',
      (_) => const FakeReply(200, {_gis: true, 'gis_policy_version': 4}),
    );
    adapter.on(
      'GET',
      '$_root/recipients',
      (_) => const FakeReply(200, {
        _gis: true,
        'gis_policy_version': 4,
        // The server previews the full filter even when a single row is loaded.
        'total': 67,
        'with_phone_count': 67,
        'opted_in_count': 67,
        'items': [
          {
            'account_id': 7,
            'account_number': '7007',
            'has_phone': true,
            'phone': '+70000000007',
            'wa_opted_in': true,
            'debt_amount': 1350.5,
          },
        ],
      }),
    );
    adapter.on('POST', '$_root/campaigns/preview', (request) {
      final data = Map<String, dynamic>.from(request.data as Map);
      previews.add(data);
      final payment = data['campaign_purpose'] == 'payment_qr';
      if (payment && !connected) {
        return const FakeReply(409, {
          'detail': 'Подключите банковскую выписку для приёма платежей.',
        });
      }
      final selected = data.containsKey('account_ids');
      final count = empty
          ? 0
          : selected
          ? 1
          : 63;
      return FakeReply(200, {
        'campaign_purpose': oldServer ? 'debt' : data['campaign_purpose'],
        'effective_send_mode': data['send_mode'],
        'preview_token': 'checked-${previews.length}',
        'gis_policy_version': 4,
        _gis: data[_gis] ?? true,
        'total_recipients': count,
        'active_recipients': count,
        'opted_in_count': count,
        'total_debt': 1350.5 * count,
        if (payment && count > 1)
          'schedule_estimate': {
            'estimated_days': 6,
            'estimated_duration_minutes': 8000,
          },
        if (!selected)
          'payment_excluded': {'no_debt': 2, 'contact': 1, 'review': 1},
        'samples': [
          if (!empty)
            {
              'account_id': 7,
              'account_number': '7007',
              'phone': '+70000000007',
              'debt_amount': 1350.5,
              'wa_opted_in': true,
              'rendered_message':
                  'Здравствуйте! Просим оплатить услуги.\nОтопление — 1 000,00 ₽\nГорячая вода — 350,50 ₽\nК оплате — 1 350,50 ₽.',
            },
        ],
      });
    });
    adapter.on('POST', '$_root/campaigns', (request) {
      final data = Map<String, dynamic>.from(request.data as Map);
      launches.add(data);
      if (changed) {
        return const FakeReply(409, {'detail': 'Изменилась сумма долга.'});
      }
      return FakeReply(200, {
        'id': 42,
        'status': 'queued',
        'title': data['title'],
        'campaign_purpose': data['campaign_purpose'],
      });
    });
  }

  Future<void> open(
    WidgetTester tester, {
    double width = 1280,
    bool issue = true,
  }) async {
    tester.view.physicalSize = Size(width, width < 500 ? 844 : 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final dio = fakeDio(adapter);
    addTearDown(() => dio.close(force: true));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          permissionStateProvider.overrideWith(() => _Permissions(issue)),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const WhatsappBroadcastScreen(
            initialMessage: 'Сохранённый текст',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

Finder _by(String key) => find.byKey(Key(key));

Future<void> _tap(WidgetTester tester, String key) async {
  final field = _by(key);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pumpAndSettle();
}

Future<void> _openPayments(WidgetTester tester) async {
  expect(_by('wa_request_payment_btn'), findsNothing);
  await _tap(tester, 'wa_send_safe_btn');
  await _tap(tester, 'wa_purpose_payment');
  expect(_by('wa_payment_link'), findsNothing);
  expect(find.text('QR-код и ссылка в одном сообщении'), findsOneWidget);
}

void _verify(Map<String, dynamic> body) {
  expect(body['campaign_purpose'], 'payment_qr');
  expect(body['delay_min_sec'], 25 * 60);
  expect(body['delay_max_sec'], 65 * 60);
  expect(body['daily_limit'], 20);
  expect(body['batch_size_min'], 5);
  expect(body['batch_size_max'], 8);
  expect(body['batch_pause_min_sec'], 40 * 60);
  expect(body['batch_pause_max_sec'], 90 * 60);
  expect(body['work_start_hour'], 9);
  expect(body['work_end_hour'], 19);
  expect(body['message_template'], 'Оплата ЖКУ');
  expect(body.containsKey('greeting_template'), false);
  expect(body['only_debtors'], true);
  expect(body[_gis], false);
  expect(body['include_extra_phones'], false);
  expect(body['send_mode'], 'two_step');
  expect(body['expected_gis_policy_version'], 4);
  expect(body.containsKey('period_date'), false);
}

void main() {
  testWidgets(
    'QR uses every page of the filter and always asks for confirmation',
    (tester) async {
      final server = _FakeBankCampaigns();
      await server.open(tester, width: 390);
      await _openPayments(tester);
      final body = server.previews.last;
      _verify(body);
      expect(
        find.textContaining(
          'Паузы 25–65 мин · до 20 в сутки · 09:00–19:00 МСК',
        ),
        findsWidgets,
      );
      expect(find.textContaining('Срок рассылки ≈ 6 дн.'), findsWidgets);
      expect(body.containsKey('account_ids'), false);
      expect(find.textContaining('платёж на проверке — 1'), findsWidgets);
      expect(find.textContaining('Горячая вода'), findsWidgets);
      expect(find.textContaining('Получателей — 63'), findsWidgets);
      expect(find.textContaining('Сохранённый текст'), findsNothing);
      expect(_by('wa_include_extra_phones_switch'), findsNothing);
      await _tap(tester, 'wa_launch_campaign_btn');
      expect(server.launches, isEmpty);
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(server.launches, isEmpty);
      await _tap(tester, 'wa_launch_campaign_btn');
      await _tap(tester, 'wa_payment_confirm');
      final sent = server.launches.single;
      _verify(sent);
      expect(sent.containsKey('account_ids'), false);
      expect(sent['preview_token'], 'checked-2');
      for (final request in server.adapter.requests.where(
        (r) => r.method == 'POST' && r.data['campaign_purpose'] == 'payment_qr',
      )) {
        expect(request.extra[offlineBypassExtraKey], true);
        expect(request.extra[offlineSkipFallbackExtraKey], true);
        expect(request.extra[retrySkipExtraKey], true);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('QR and link use one safe campaign for the selected account', (
    tester,
  ) async {
    final server = _FakeBankCampaigns();
    await server.open(tester);
    await _tap(tester, 'wa_select_all_switch');
    await _tap(tester, 'wa_check_7');
    await _openPayments(tester);
    _verify(server.previews.last);
    expect(server.previews.last['account_ids'], [7]);
    expect(find.textContaining('до 7 дней'), findsOneWidget);
    await _tap(tester, 'wa_launch_campaign_btn');
    await _tap(tester, 'wa_payment_confirm');
    _verify(server.launches.single);
    expect(server.launches.single['account_ids'], [7]);
    expect(server.launches.single['preview_token'], 'checked-2');
  });

  testWidgets(
    'Changing purpose preserves ordinary draft and does not send instantly',
    (tester) async {
      final server = _FakeBankCampaigns();
      await server.open(tester);
      await _openPayments(tester);
      _verify(server.previews.last);
      await _tap(tester, 'wa_purpose_debt');
      expect(server.previews.last['send_mode'], 'two_step');
      expect(server.previews.last['message_template'], 'Сохранённый текст');
      expect(server.previews.last['include_extra_phones'], true);
      expect(server.previews.last.containsKey(_gis), false);
      expect(server.launches, isEmpty);
    },
  );

  testWidgets(
    'Missing bank, debtless audience, stale preview and server without QR block launch',
    (tester) async {
      final server = _FakeBankCampaigns()..connected = false;
      await server.open(tester);
      await _openPayments(tester);
      void blocked() {
        expect(
          tester.widget<FilledButton>(_by('wa_launch_campaign_btn')).onPressed,
          isNull,
        );
      }

      blocked();
      expect(
        find.textContaining('Подключите банковскую выписку'),
        findsOneWidget,
      );
      server.connected = true;
      server.oldServer = true;
      await _tap(tester, 'wa_payment_retry');
      blocked();
      server.oldServer = false;
      server.empty = true;
      await _tap(tester, 'wa_payment_retry');
      blocked();
      expect(
        find.text('Нет получателей с подтверждённым долгом'),
        findsOneWidget,
      );
      expect(server.launches, isEmpty);
      server.empty = false;
      server.changed = true;
      final sheet = find.descendant(
        of: find.byType(DraggableScrollableSheet),
        matching: find.byType(ListView),
      );
      tester.widget<ListView>(sheet).controller!.jumpTo(0);
      await tester.pumpAndSettle();
      await _tap(tester, 'wa_purpose_debt');
      await _tap(tester, 'wa_purpose_payment');
      await _tap(tester, 'wa_launch_campaign_btn');
      await _tap(tester, 'wa_payment_confirm');
      blocked();
      expect(find.textContaining('Изменилась сумма долга.'), findsOneWidget);
    },
  );

  testWidgets('Instant composer has no payment purpose on phone or desktop', (
    tester,
  ) async {
    final server = _FakeBankCampaigns();
    await server.open(tester);
    await _tap(tester, 'wa_send_instant_btn');
    expect(_by('wa_purpose_payment'), findsNothing);
    expect(_by('wa_purpose_debt'), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(_by('wa_purpose_payment'), findsNothing);
    expect(_by('wa_purpose_debt'), findsOneWidget);
    expect(server.previews.single['send_mode'], 'instant');
    expect(server.launches, isEmpty);
  });

  testWidgets('No account.create means no way to enter payment messaging', (
    tester,
  ) async {
    final server = _FakeBankCampaigns();
    await server.open(tester, issue: false);
    expect(_by('wa_request_payment_btn'), findsNothing);
    await _tap(tester, 'wa_send_safe_btn');
    expect(_by('wa_purpose_payment'), findsNothing);
  });
}
