import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/bank/screens.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

typedef _Json = Map<String, dynamic>;

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      'finance.read': true,
      'finance.post': true,
      'finance.reconcile': true,
    },
  );
}

class _Sync extends FinanceSync {
  @override
  bool offline = false;
  @override
  DateTime? get snapshotTime => null;
  @override
  bool get denied => false;
  @override
  int get pending => 0;
  _Json? saved;
  @override
  Future<_Json?> readDraft(String key) async => saved;
  @override
  Future<void> saveDraft(String key, _Json value) async => saved = value;
  @override
  Future<void> deleteDraft(String key) async => saved = null;
  @override
  void openQueue(BuildContext context) {}
  void disconnect() {
    offline = true;
    notifyListeners();
  }

  @override
  void reconnect() {
    offline = false;
    notifyListeners();
    changed();
  }
}

const _day = '2026-10-12';
const _gap = '2026-10-10';
const _missing = <String, dynamic>{'start': _gap, 'end': '2026-10-11'};

class _Bank {
  final sync = _Sync();
  String revision = 'a' * 64;
  bool recovered = false, paid = false;
  int missingCredits = 0;
  final requests = <RequestOptions>[];
  Iterable<RequestOptions> get writes =>
      requests.where((r) => r.method == 'POST');
  _Json get account => {
    'id': 42,
    'active': true,
    'name': 'Банк УК',
    'opening_date': _gap,
    'balance_cents': 11785000,
    'reconciled_on': _day,
    'coverage': <String, dynamic>{
      'complete': false,
      'missing_days': 2,
      'gaps': [_missing],
      'last_checked_at': '2026-10-12T10:27:00Z',
      'last_checked_on': _day,
    },
    'incoming_sync': <String, dynamic>{
      'stale': !recovered,
      'gaps': [if (!recovered) _missing],
      'last_success_at': '2026-10-09T08:13:00Z',
      'checked_at': '2026-10-12T10:05:00Z',
    },
  };
  _Json get row => {
    'id': 17,
    'account_id': 42,
    'occurred_on': _day,
    'amount_cents': 320001,
    'source': 'cashier',
    'status': paid ? 'matched' : 'pending',
    'remaining_cents': paid ? 0 : 320001,
    if (paid) 'entry_id': 70,
    'revision': 'r1',
    'account': account,
    'details': <String, dynamic>{
      'channel': 'bank_qr',
      'payer': 'Тестова И. И.',
      'payment_document_id': 11,
      'bank_reference': '000QR58',
      'reference': 'Зачисление по ГОСТ QR',
      'payment_id': 33,
    },
    if (paid)
      'related_candidates': [
        <String, dynamic>{'id': 18, 'entry_id': 70, 'source': 'statement'},
        <String, dynamic>{'id': 19, 'entry_id': 70, 'source': 'xls'},
      ],
  };
  _Json get day => {
    'revision': revision,
    'opening_cents': 10000000,
    'closing_cents': 11785000,
    'statement_cents': 1785000,
    'incoming_cents': 3000000,
    'outgoing_cents': 1215000,
    'commission_cents': 15000,
    'qr_count': 1,
    'qr_cents': 320001,
    'pending_count': missingCredits,
    'missing_credit_count': missingCredits,
    'check': <String, dynamic>{
      'status': 'matched',
      'full_statement': false,
      'actor_id': 6,
      'checked_at': '2026-10-12T10:27:00Z',
      'opening_cents': 10000000,
      'closing_cents': 11785000,
      'reason': 'Предварительное сравнение',
    },
  };
  Future<void> open(
    WidgetTester tester, {
    bool narrow = false,
    bool card = false,
  }) async {
    tester.view.physicalSize = narrow
        ? const Size(320, 700)
        : const Size(390, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(sync.dispose);
    if (narrow) {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          final result = switch (request.path) {
            '/finance/bank' => <String, dynamic>{
              'today': _day,
              'accounts': [account],
              'rows': [row],
              'total': 1,
            },
            '/finance/bank/17' => row,
            '/finance/bank/day' => day,
            _ => throw StateError(request.path),
          };
          handler.resolve(
            Response(requestOptions: request, data: result, statusCode: 200),
          );
        },
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentOrganizationProvider.overrideWithBuild((_, _) => 1),
          permissionStateProvider.overrideWith(_Rights.new),
          financeApiProvider.overrideWith((ref) {
            final api = FinanceApi(dio);
            bindFinanceSync(api, sync);
            ref.onDispose(api.close);
            return api;
          }),
        ],
        child: MaterialApp(
          theme: narrow ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: BankScreen(candidateId: card ? 17 : null),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester tester, String text) async {
  final target = find.text(text).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _input(WidgetTester tester, String label, String value) async {
  final target = find.widgetWithText(TextField, label);
  await tester.ensureVisible(target);
  await tester.enterText(target, value);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    '58 · номер, сумма и дата QR защищены, видны связанные источники',
    (tester) async {
      final bank = _Bank();
      await bank.open(tester, card: true);
      expect(find.textContaining('учтена в лицевом счёте'), findsOneWidget);
      expect(find.text('Платёж другому получателю'), findsNothing);
      expect(find.text('Исключить с пояснением'), findsNothing);
      expect(find.text('Платёжный документ № 11'), findsNothing);
      await _tap(tester, 'Новое движение');
      expect(find.text('Номер банка — 000QR58'), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'Номер операции банка'),
        findsNothing,
      );
      expect(find.widgetWithText(TextField, 'Сумма зачисления'), findsNothing);
      expect(find.text('Исполнено 12.10.2026'), findsOneWidget);
      bank.paid = true;
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _tap(tester, 'Связанные строки');
      expect(find.text('Выписка № 18 · журнал № 70'), findsOneWidget);
      expect(find.text('Реестр № 19 · журнал № 70'), findsOneWidget);
      expect(find.text('Новое движение'), findsNothing);
      expect(bank.writes, isEmpty);
    },
  );

  testWidgets(
    '62 · раздельные обороты и комиссия, черновик и защита от устаревшей сверки',
    (tester) async {
      final bank = _Bank();
      await bank.open(tester);
      await _tap(tester, 'Проверить пропуск');
      expect(
        bank.requests
            .where((r) => r.path.endsWith('/day'))
            .last
            .queryParameters['day'],
        _gap,
      );
      expect(find.text('Сверены только остатки'), findsOneWidget);
      expect(find.text('День сверён'), findsNothing);
      expect(find.text('Комиссии в журнале'), findsOneWidget);
      expect(find.text(formatMoney(15000)), findsOneWidget);
      expect(find.text('Входящие QR'), findsOneWidget);
      await _tap(tester, 'Сверить по выписке');
      await _input(tester, 'По выписке на начало', '100000');
      await _input(tester, 'По выписке на конец', '117850');
      await _input(tester, 'Поступления по выписке', '30000');
      await _input(tester, 'Списания по выписке', '12000');
      expect(find.text(formatMoney(-15000)), findsOneWidget);
      await _input(tester, 'Списания по выписке', '12150');
      await _input(tester, 'Основание и пояснение разницы', 'Выписка банка');
      bank.sync.disconnect();
      await tester.pumpAndSettle();
      await _tap(tester, 'Сохранить черновик');
      expect(bank.sync.saved!['outgoing'], '12150');
      expect(bank.sync.saved!['incoming'], '30000');
      bank.revision = 'b' * 64;
      bank.sync.reconnect();
      await tester.pumpAndSettle();
      expect(bank.writes, isEmpty);
      await _tap(tester, 'Сохранить сверку');
      expect(bank.writes, isEmpty);
      await _tap(tester, 'Суммы перепроверены');
      await _tap(tester, 'Сохранить сверку');
      expect(bank.writes.single.data, {
        'account_id': 42,
        'day': _gap,
        'opening_cents': 10000000,
        'closing_cents': 11785000,
        'incoming_cents': 3000000,
        'outgoing_cents': 1215000,
        'revision': bank.revision,
        'reason': 'Выписка банка',
      });
    },
  );

  testWidgets(
    '64 · после восстановления QR пропуски полной выписки остаются, 320 × 700',
    (tester) async {
      final bank = _Bank();
      bank.missingCredits = 1;
      await bank.open(tester, narrow: true);
      await _tap(tester, 'Остаток и сверка');
      expect(find.text('Выписка неполная'), findsOneWidget);
      expect(find.text('09.10.2026, 08:13 UTC'), findsOneWidget);
      expect(find.textContaining('Нет свежей проверки QR'), findsOneWidget);
      bank.recovered = true;
      bank.sync.changed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Нет свежей проверки QR'), findsNothing);
      expect(find.text('10.10.2026 – 11.10.2026'), findsOneWidget);
      expect(find.text('Выписка неполная'), findsOneWidget);
      await _tap(tester, 'Проверить пропуск');
      expect(find.text('День сверён'), findsNothing);
      expect(find.textContaining('без строки выписки — 1'), findsOneWidget);
      expect(find.textContaining('Спорный перевод'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(bank.writes, isEmpty);
    },
  );
}
