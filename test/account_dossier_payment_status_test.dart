import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/screens/account_dossier_360_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';

import 'offline/fake_adapter.dart';
import 'support/action_rights.dart';

const _good = 'Исправный плательщик';
const _unknown = 'Недостаточно данных для оценки';
const _advance = 'Переплата (аванс)';

Map<String, dynamic> _payment({
  double charged = 0,
  double paid = 0,
  double recalc = 0,
  double debt = 0,
  double rate = 100,
  String code = 'good',
  String label = _good,
}) => {
  'status_code': code,
  'status_label': label,
  'current_debt': debt,
  'total_charged_12m': charged,
  'total_paid_12m': paid,
  'collection_rate_12m': rate,
  'months_analyzed': 1,
  'months_with_payment_12m': paid > 0 ? 1 : 0,
  if (paid > 0) ...{
    'last_payment_date': '2027-01-01',
    'last_payment_amount': paid,
  },
  'monthly_history': [
    {
      'period_label': 'Январь 2027',
      'debt_start': 0,
      'charged': charged,
      'paid': paid,
      'recalc': recalc,
      'debt_end': debt,
    },
  ],
};

Future<void> _open(WidgetTester t, Map<String, dynamic> payment) async {
  t.view.physicalSize = const Size(360, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final transport = FakeAdapter()
    ..on(
      'GET',
      '/api/v1/accounts/1/dossier-360',
      (_) => FakeReply(200, {
        'account': {'id': 1, 'account_number': 'TEST-1'},
        'payment_discipline': payment,
      }),
    );
  final dio = fakeDio(transport);
  addTearDown(dio.close);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        permissionStateProvider.overrideWith(
          () => ActionRights({PermissionKey.accountRead}),
        ),
      ],
      child: const MaterialApp(home: AccountDossier360Screen(accountId: 1)),
    ),
  );
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

void _check(String label, String totals, [String? percent]) {
  final header = find.byKey(const Key('dossier360_hero_card'));
  final card = find.byKey(const Key('dossier360_payments_card'));
  for (final block in [header, card]) {
    expect(
      find.descendant(of: block, matching: find.text(label)),
      findsOneWidget,
    );
    if (percent == null) {
      expect(
        find.descendant(of: block, matching: find.textContaining('%')),
        findsNothing,
      );
    }
  }
  expect(
    find.descendant(of: header, matching: find.text(percent ?? '—')),
    findsOneWidget,
  );
  expect(
    find.descendant(of: card, matching: find.text(totals)),
    findsOneWidget,
  );
}

void main() {
  testWidgets(
    'Пустой ПД не даёт оценку плательщика и процент. После оплаты появляется доля',
    (t) async {
      final data = _payment();
      await _open(t, data);
      _check(_unknown, '0,00 ₽ / 0,00 ₽');
      expect(find.text(_good), findsNothing);
      expect(find.text('Оплат не найдено'), findsOneWidget);
      data.addAll(_payment(charged: 0.02, paid: 0.01, debt: 0.01, rate: 50));
      await t.tap(find.byTooltip('Обновить'));
      await t.pumpAndSettle();
      _check(_good, '0,02 ₽ / 0,01 ₽ (50.0%)', '50%');
      expect(find.textContaining('01.01.2027 — 0,01 ₽'), findsOneWidget);
    },
  );

  testWidgets('В пустом досье нет фиктивной доли ни в шапке, ни в расчёте', (
    t,
  ) async {
    await _open(t, _payment());
    final labels = t
        .widgetList<Text>(find.byType(Text))
        .map((w) => w.data ?? '');
    expect(labels.where((s) => s.contains('%') || s == _good), isEmpty);
  });

  testWidgets('Новый счёт без истории не показывает даже нулевой процент', (
    t,
  ) async {
    const status = 'Нет данных по начислениям';
    await _open(t, {
      'status_code': 'no_data',
      'status_label': status,
      'monthly_history': [],
      'collection_rate_12m': 0,
    });
    _check(status, '0,00 ₽ / 0,00 ₽');
  });

  testWidgets(
    'Льготный перерасчёт полностью закрыл начисление, статус сохраняется',
    (t) async {
      await _open(t, _payment(charged: 10.01, recalc: -10.01));
      _check(_good, '10,01 ₽ / 0,00 ₽');
    },
  );

  testWidgets('При авансе без начислений видны и статус, и сумма', (t) async {
    await _open(
      t,
      _payment(paid: 7.01, debt: -7.01, code: 'overpaid', label: _advance),
    );
    _check(_advance, '0,00 ₽ / 7,01 ₽');
    expect(find.text('−7,01 ₽'), findsWidgets);
  });

  testWidgets('Копейка после перерасчёта оставляет процент сервера', (t) async {
    await _open(t, _payment(charged: 10.01, recalc: -10, paid: 0.01));
    _check(_good, '10,01 ₽ / 0,01 ₽ (100.0%)', '100%');
  });

  testWidgets('Одна неоплаченная копейка означает реальную нулевую долю', (
    t,
  ) async {
    await _open(t, _payment(charged: 0.01, debt: 0.01, rate: 0));
    _check(_good, '0,01 ₽ / 0,00 ₽ (0.0%)', '0%');
  });

  testWidgets('Перерасчёт больше начислений не даёт процента', (t) async {
    await _open(t, _payment(charged: 0.01, recalc: -0.02, debt: -0.01));
    _check(_good, '0,01 ₽ / 0,00 ₽');
  });

  testWidgets(
    'Положительный перерасчёт создаёт базу даже при нулевом начислении',
    (t) async {
      await _open(t, _payment(recalc: 0.02, paid: 0.01, debt: 0.01, rate: 50));
      _check(_good, '0,00 ₽ / 0,01 ₽ (50.0%)', '50%');
    },
  );

  testWidgets(
    'Учтены ровно 12 периодов, включая дробные суммы и не включая 13-й',
    (t) async {
      final data = _payment(charged: 0.30, recalc: -0.10);
      final rows = data['monthly_history'] as List<Map<String, Object>>;
      rows.addAll(List.generate(10, (i) => {'id': i + 2}));
      rows.add({'recalc': -0.20});
      rows.add({'recalc': 0.01});
      data['months_analyzed'] = 12;
      await _open(t, data);
      _check(_good, '0,30 ₽ / 0,00 ₽');
    },
  );

  testWidgets('Старый долг не исчезает при отсутствии новых начислений', (
    t,
  ) async {
    const status = 'Хронический неплательщик';
    await _open(
      t,
      _payment(code: 'chronic_debtor', label: status, debt: 100.01, rate: 0),
    );
    _check(status, '0,00 ₽ / 0,00 ₽');
    expect(find.text('100,01 ₽'), findsWidgets);
  });
}
