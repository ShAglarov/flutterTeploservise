import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/account_form_screen.dart';
import 'package:teploservice_flutter/screens/debt_notices_screen.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/screens/whatsapp_broadcast_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';
import 'package:teploservice_flutter/utils/debt_range.dart';

class _Local {
  final requests = <RequestOptions>[];
  List<RequestOptions> get docs => _path('/payment-documents/');
  List<RequestOptions> get recipients => _path('/whatsapp/recipients');
  List<RequestOptions> get mass => _path('/debt-notices/mass-create');
  List<RequestOptions> _path(String path) =>
      requests.where((r) => r.path == path).toList();

  Future<void> show(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(1280, 960);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final bus = RealtimeEventBus();
    addTearDown(bus.dispose);
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          requests.add(r);
          final data = switch (r.path) {
            '/payment-documents/by-account/7' => [
              {
                'id': 42,
                'period_date': '2026-03-01',
                'total_charged': 200.76,
                'total_paid': 100.01,
                'total_debt_end': 100.75,
              },
            ],
            '/accounts/7/phones' ||
            '/extra-services/accounts/7' => {'items': []},
            '/payment-documents/statistics' => {
              'count': 0,
              'total_charged': 0,
              'total_paid': 0,
              'total_debt': 0,
            },
            '/debt-notices/mass-create' => {'created': 0},
            '/whatsapp/session/status' => {
              'org_id': '1',
              'status': 'disconnected',
              'has_saved_session': false,
            },
            '/whatsapp/recipients' ||
            '/whatsapp/campaigns' ||
            '/payment-documents/' => {
              'items': [],
              'total': 0,
              'with_phone_count': 0,
              'debtors_count': 0,
              'total_debt': 0.0,
            },
            _ => r.path.startsWith('/whatsapp/') ? {} : [],
          };
          h.resolve(Response(requestOptions: r, statusCode: 200, data: data));
        },
      ),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          isOfflineProvider.overrideWithValue(false),
          realtimeEventBusProvider.overrideWithValue(bus),
          serverReachabilityProvider.overrideWith(
            () => ServerReachabilityNotifier(() async => true),
          ),
          outboxSummaryProvider.overrideWith(
            (_) => Stream.value(const OutboxSummary()),
          ),
          outboxActiveItemsProvider.overrideWith((_) => Stream.value(const [])),
          outboxSyncActivityProvider.overrideWith((_) => const Stream.empty()),
          permissionStateProvider.overrideWithBuild(
            (_, _) => const PermissionSnapshot(
              isLoaded: true,
              permissions: {
                'account.read': true,
                'account.create': true,
                'account.update': true,
                'announcement.read': true,
                'announcement.create': true,
              },
            ),
          ),
        ],
        child: MaterialApp(theme: AppTheme.lightTheme, home: page),
      ),
    );
    await t.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

void main() {
  test(
    '3.02 Точные суммы сохраняют копейки и не меняют направление операции',
    () {
      for (final cents in [
        0,
        1,
        9,
        10,
        99,
        100,
        123,
        10075,
        9007199254740991,
      ]) {
        expect(parseMoney(formatMoneyInput(cents)), cents);
        expect(
          parseMoney(formatMoneyInput(-cents, trimZeroCents: true)),
          cents,
        );
      }
      expect(formatDebtRubles(100.75), '100,75');
      expect(parseDebtRubles('1 000,75'), 1000.75);
      expect(parseDebtRubles('90 071 992 547 409,91'), isNull);
      expect(DebtRange('', ' ').invalid, isFalse);
      expect(DebtRange('0', '0,00').invalid, isFalse);
      expect(DebtRange('0,02', '0.01').reversed, isTrue);
      expect(DebtRange('0', '1,234').upperError, isNotNull);
      expect(moneyInputError('', optional: true, maxCents: 100), isNull);
      expect(moneyInputError('0', optional: true, maxCents: 100), isNotNull);
      expect(moneyInputError('0', allowZero: true, maxCents: 100), isNull);
      expect(moneyInputError('1,01', maxCents: 100), isNotNull);
    },
  );

  testWidgets(
    '3.02 ПД сохраняют копейки при повторном применении и проверяют обе границы',
    (t) async {
      final api = _Local();
      await api.show(t, const PaymentDocumentsScreen());
      final apply = find.text('Применить');
      Finder field(String label) => find.widgetWithText(TextField, label);
      final low = field('От (₽)');
      final high = field('До (₽)');
      await _tap(t, find.text('Сумма долга'));
      await t.enterText(low, '100,75');
      await _tap(t, apply);
      expect(api.docs.last.queryParameters['min_debt'], 100.75);
      expect(api.docs.last.queryParameters.containsKey('max_debt'), false);
      await _tap(t, find.textContaining('100,75').first);
      expect(t.widget<TextField>(low).controller?.text, '100,75');
      await _tap(t, apply);
      expect(api.docs.last.queryParameters['min_debt'], 100.75);
      await _tap(t, find.textContaining('100,75').first);
      final count = api.docs.length;
      await t.enterText(low, '200');
      await t.enterText(high, '100');
      await _tap(t, apply);
      expect(api.docs.length, count);
      expect(find.text('Диапазон долга'), findsOneWidget);
      expect(t.widget<TextField>(high).decoration?.errorText, isNotNull);
      await t.enterText(low, '1,234');
      await _tap(t, apply);
      expect(api.docs.length, count);
      expect(
        t.widget<TextField>(low).decoration?.errorText,
        DebtRange.amountError,
      );
      await t.enterText(low, '');
      await t.enterText(high, '100.75');
      await _tap(t, apply);
      expect(api.docs.last.queryParameters.containsKey('min_debt'), false);
      expect(api.docs.last.queryParameters['max_debt'], 100.75);
      await _tap(t, find.text('до 100,75 ₽'));
      await t.enterText(high, '100,755');
      await _tap(t, apply);
      expect(api.docs.length, count + 1);
      expect(
        t.widget<TextField>(high).decoration?.errorText,
        DebtRange.amountError,
      );
      await _tap(t, find.widgetWithText(TextButton, 'Сбросить'));
      expect(api.docs.last.queryParameters.containsKey('min_debt'), false);
      expect(api.docs.last.queryParameters.containsKey('max_debt'), false);
    },
  );

  testWidgets(
    '3.02 WhatsApp не расширяет аудиторию при ошибке ввода или обратных границах',
    (t) async {
      final api = _Local();
      await api.show(t, const WhatsappBroadcastScreen());
      final low = find.byKey(const Key('wa_debt_min_input'));
      final high = find.byKey(const Key('wa_debt_max_input'));
      Future<void> edit(String a, String b) async {
        await t.enterText(low, a);
        await t.enterText(high, b);
        await t.pump(const Duration(milliseconds: 400));
        await t.pumpAndSettle();
      }

      await edit('100,75', '');
      expect(api.recipients.last.queryParameters['debt_min'], 100.75);
      expect(
        api.recipients.last.queryParameters.containsKey('debt_max'),
        false,
      );
      final count = api.recipients.length;
      await edit('200', '100');
      expect(api.recipients.length, count);
      expect(find.byKey(const Key('wa_swap_debt_bounds_btn')), findsOneWidget);
      for (final value in ['1,234', 'abc', '-2', 'NaN']) {
        await edit(value, '');
        expect(api.recipients.length, count, reason: value);
        expect(
          t.widget<TextField>(low).decoration?.errorText,
          DebtRange.amountError,
        );
        expect(find.byKey(const Key('wa_swap_debt_bounds_btn')), findsNothing);
      }
      await edit('', '100.755');
      expect(api.recipients.length, count);
      expect(
        t.widget<TextField>(high).decoration?.errorText,
        DebtRange.amountError,
      );
      await edit('', '100.75');
      expect(
        api.recipients.last.queryParameters.containsKey('debt_min'),
        false,
      );
      expect(api.recipients.last.queryParameters['debt_max'], 100.75);
      await edit('200,01', '100.75');
      await _tap(t, find.byKey(const Key('wa_swap_debt_bounds_btn')));
      expect(api.recipients.last.queryParameters['debt_min'], 100.75);
      expect(api.recipients.last.queryParameters['debt_max'], 200.01);
    },
  );

  testWidgets('3.02 Уведомления требуют порог и передают ноль явно', (t) async {
    final api = _Local();
    await api.show(t, const DebtNoticesScreen());
    for (final value in ['100,75', '100.75', '0']) {
      await _tap(t, find.byTooltip('Массовое формирование'));
      final amount = find.widgetWithText(TextField, 'Мин. долг (₽)');
      final count = api.mass.length;
      for (final invalid in ['', '1,234', '1 0', '-1']) {
        await t.enterText(amount, invalid);
        await _tap(t, find.text('Сформировать'));
        expect(api.mass.length, count, reason: invalid);
        expect(
          t.widget<TextField>(amount).decoration?.errorText,
          DebtRange.amountError,
        );
      }
      await t.enterText(amount, value);
      await _tap(t, find.text('Сформировать'));
      expect(api.mass.length, count + 1);
      expect(api.mass.last.data['min_debt'], value == '0' ? 0 : 100.75);
      expect(api.mass.last.data.containsKey('max_debt'), false);
    }
  });

  testWidgets(
    '3.02 История документов ЛС сохраняет начисление, оплату и остаток до копейки',
    (t) async {
      final api = _Local();
      await api.show(
        t,
        AccountFormScreen(
          locationId: 1,
          account: AccountResponse(
            id: 7,
            accountNumber: '007',
            createdAt: '2026-01-01T00:00:00Z',
          ),
        ),
      );
      await t.dragUntilVisible(
        find.text('Платёжные документы'),
        find.byType(ListView).first,
        const Offset(0, -510),
      );
      await _tap(t, find.text('Платёжные документы'));
      expect(find.textContaining('200,76'), findsOneWidget);
      expect(find.textContaining('100,01'), findsOneWidget);
      expect(find.textContaining('100,75'), findsOneWidget);
    },
  );
}
