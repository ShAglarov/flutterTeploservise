import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/bank/screens.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_guide.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

import 'cohesion_finance_assertions.dart';

class _Permissions extends PermissionStateNotifier {
  _Permissions(this.edit);
  final bool edit;

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      'finance.read': true,
      if (edit) ...{
        'finance.reconcile': true,
        'finance.post': true,
        'finance.correct': true,
      },
    },
  );
}

const _day = '2026-07-14';
const _account = <String, dynamic>{
  'id': 42,
  'active': true,
  'name': 'Расчётный счёт УК',
  'opening_date': '2026-05-01',
  'balance_cents': 500000,
  'available_cents': 350000,
};
const _row = <String, dynamic>{
  'id': 71,
  'account_id': 42,
  'source': 'statement',
  'status': 'conflict',
  'occurred_on': _day,
  'amount_cents': 123500,
  'remaining_cents': 123500,
  'revision': 'statement-r1',
  'details': <String, dynamic>{
    'reference': '00057',
    'payer': 'Ирина Волкова',
    'purpose': 'Плата за содержание жилья',
  },
};
const _entry = <String, dynamic>{
  'id': 112,
  'source': 'bank',
  'account_kind': 'bank',
  'account_id': 42,
  'delta_cents': 125000,
  'available_cents': 125000,
  'occurred_on': _day,
  'category': 'Оплата услуг',
  'reasons': ['Номер банка', 'Дата'],
};

Future<List<RequestOptions>> _start(
  WidgetTester tester, {
  bool narrow = false,
  double narrowScale = 1.7,
  bool edit = true,
  bool detail = false,
  bool hasEntry = true,
  bool withProofs = false,
}) async {
  tester.view.physicalSize = narrow
      ? const Size(320, 700)
      : const Size(390, 1050);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (narrow) {
    tester.platformDispatcher.textScaleFactorTestValue = narrowScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  final requests = <RequestOptions>[];
  final dio = Dio();
  addTearDown(dio.close);
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (request, handler) {
        requests.add(request);
        final data = switch (request.path) {
          '/finance/bank' => <String, dynamic>{
            'today': _day,
            'accounts': [_account],
            'rows': [_row],
            'total': 1,
            'issues': [
              <String, dynamic>{
                'id': 9,
                'candidate_id': 71,
                'account_id': 42,
                'created_at': _day,
                'status': 'open',
                'kind': 'duplicate',
                'description': 'Дважды указан номер банка 00057.',
              },
              <String, dynamic>{
                'id': 8,
                'account_id': 42,
                'created_at': _day,
                'status': 'resolved',
                'kind': 'invalid_row',
                'description': 'Неверная дата.',
                'reason': 'Уточнили дату.',
              },
            ],
          },
          '/finance/bank/71' => <String, dynamic>{
            ..._row,
            'account': _account,
            'entries': [if (hasEntry) _entry],
            if (withProofs)
              'candidates': [
                {..._row, 'id': 72, 'source': 'xls', 'status': 'pending'},
                {..._row, 'id': 73, 'source': 'cashier', 'status': 'pending'},
              ],
          },
          _ => throw StateError('Неожиданный запрос ${request.path}'),
        };
        handler.resolve(
          Response(requestOptions: request, data: data, statusCode: 200),
        );
      },
    ),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentOrganizationProvider.overrideWithBuild((_, _) => 1),
        permissionStateProvider.overrideWith(() => _Permissions(edit)),
        financeApiProvider.overrideWith((ref) {
          final api = FinanceApi(dio);
          ref.onDispose(api.close);
          return api;
        }),
      ],
      child: MaterialApp(
        theme: narrow ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: BankScreen(candidateId: detail ? 71 : null),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return requests;
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _fee(WidgetTester tester, String value) async {
  final target = find.widgetWithText(TextField, 'Удержанная комиссия');
  await tester.ensureVisible(target);
  await tester.enterText(target, value);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('3.05 · меню банка на 320 px при 150%', (tester) async {
    final requests = await _start(tester, narrow: true, narrowScale: 1.5);
    await tester.tap(find.byTooltip('Добавить выписку'));
    await tester.pumpAndSettle();
    await expectWrappedAction(tester, 'Загрузить выписку CSV');
    expect(requests.every((r) => r.method == 'GET'), isTrue);
  });

  testWidgets('Четыре самостоятельных действия видны без боковой прокрутки', (
    tester,
  ) async {
    final requests = await _start(tester);
    final labels = ['Операции', 'Версии реестров', 'Расхождения', 'Сверка дня'];
    for (final label in labels) {
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
    await _tap(tester, 'Версии реестров');
    expect(find.textContaining('Здесь появятся версии'), findsOneWidget);
    await _tap(tester, 'Операции');
    expect(find.text('Как сверить выписку'), findsOneWidget);
    expect(requests.every((r) => r.method == 'GET'), isTrue);
  });

  testWidgets('При крупном шрифте меню сохраняет все разделы банка', (
    tester,
  ) async {
    await _start(tester, narrow: true);
    await tester.tap(find.byTooltip('Разделы банка'));
    await tester.pumpAndSettle();
    final section = find.widgetWithText(
      CheckedPopupMenuItem<int>,
      'Расхождения',
    );
    expect(section.hitTestable(), findsOneWidget);
    await tester.tap(section);
    await tester.pumpAndSettle();
    expect(find.text('Возможный повтор № 9'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Отбор выписки сохраняет счёт и введённый номер', (tester) async {
    final requests = await _start(tester);
    final guide = tester.widget<FinanceGuide>(find.byType(FinanceGuide));
    expect(guide.topic, 'bank');
    expect(guide.steps, hasLength(4));
    await _tap(tester, 'Все счета');
    await _tap(tester, 'Расчётный счёт УК');
    await tester.enterText(
      find.widgetWithText(TextField, 'Номер, контрагент, ЛС'),
      ' 00057 ',
    );
    await _tap(tester, 'Из выписки');
    expect(requests.last.queryParameters, containsPair('source', 'statement'));
    await _tap(tester, 'Ждут сверки');
    expect(requests.last.queryParameters, {
      'account_id': 42,
      'q': '00057',
      'source': 'statement',
      'status': 'pending',
      'offset': 0,
      'limit': 50,
    });
    expect(requests.every((r) => r.method == 'GET'), isTrue);
  });

  testWidgets(
    'Повтор и ручная проверка не закрывают расхождение при просмотре',
    (tester) async {
      final requests = await _start(tester);
      await _tap(tester, 'Расхождения');
      expect(find.text('Возможный повтор № 9'), findsOneWidget);
      expect(find.text('Требует проверки'), findsOneWidget);
      expect(find.text('Решение — Уточнили дату.'), findsOneWidget);
      await _tap(tester, 'Только открытые');
      expect(find.text('Решение — Уточнили дату.'), findsNothing);
      expect(find.text('Показать все'), findsOneWidget);
      await _tap(tester, 'Закрыть с пояснением');
      expect(
        find.textContaining('Закроется только расхождение'),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _tap(tester, 'Операция № 71');
      expect(find.textContaining('Возможный повтор.'), findsOneWidget);
      expect(find.text('Останется в движении'), findsOneWidget);
      expect(requests.every((r) => r.method == 'GET'), isTrue);
    },
  );

  testWidgets('При связи журнал изменит только новая комиссия', (tester) async {
    final requests = await _start(tester, detail: true);
    await _tap(tester, 'Связать с движением');
    expect(find.text('Остаток счёта не изменится'), findsOneWidget);
    expect(find.textContaining('Основная сумма уже учтена'), findsOneWidget);
    await _fee(tester, '15');
    expect(
      find.text('Спишется только комиссия · ${formatMoney(1500)}'),
      findsOneWidget,
    );
    expect(find.text(formatMoney(498500)), findsOneWidget);
    await _fee(tester, '15,501');
    expect(find.text('После подтверждения'), findsNothing);
    expect(find.text('Проверьте суммы перед подтверждением'), findsOneWidget);
    expect(requests.every((r) => r.method == 'GET'), isTrue);
  });

  testWidgets('320 px, тёмная тема, текст 170% — справка, остатки и просмотр', (
    tester,
  ) async {
    final requests = await _start(tester, narrow: true, edit: false);
    await _tap(tester, 'Как это работает');
    expect(find.textContaining('Если движение уже есть'), findsOneWidget);
    await tester.tap(find.byTooltip('Закрыть подсказку'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Остаток и сверка');
    expect(find.text('Доступно к расходованию'), findsOneWidget);
    await _tap(tester, 'Остаток и сверка');
    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pumpAndSettle();
    await _tap(tester, 'Ирина Волкова');
    expect(find.byTooltip('Добавить выписку'), findsNothing);
    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.textContaining('Возможный повтор.'), findsOneWidget);
    expect(find.text('Связать с движением'), findsNothing);
    expect(find.text('Новое движение'), findsNothing);
    expect(tester.takeException(), isNull);
    expect(requests.every((r) => r.method == 'GET'), isTrue);
  });

  testWidgets('320 px, текст 170% — пояснение и итог нового зачисления', (
    tester,
  ) async {
    final requests = await _start(
      tester,
      narrow: true,
      detail: true,
      hasEntry: false,
    );
    await tester.dragUntilVisible(
      find.text('Новое движение'),
      find.byType(ListView).first,
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Нужна ручная проверка'), findsOneWidget);
    await _tap(tester, 'Новое движение');
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    await _fee(tester, '15');
    expect(find.text('Счёт +${formatMoney(123500)}'), findsOneWidget);
    expect(find.textContaining('отдельными записями'), findsOneWidget);
    expect(find.text(formatMoney(623500)), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(requests.every((r) => r.method == 'GET'), isTrue);
  });

  testWidgets('Два источника одного платежа выводятся раздельно', (
    tester,
  ) async {
    final requests = await _start(
      tester,
      detail: true,
      withProofs: true,
      hasEntry: false,
    );
    await tester.dragUntilVisible(
      find.text('Включить строку № 72'),
      find.byType(ListView).first,
      const Offset(0, -250),
    );
    await _tap(tester, 'Включить строку № 72');
    await tester.dragUntilVisible(
      find.text('Включить строку № 73'),
      find.byType(ListView).first,
      const Offset(0, -250),
    );
    await _tap(tester, 'Включить строку № 73');
    await tester.drag(find.byType(ListView).first, const Offset(0, 350));
    await tester.pumpAndSettle();
    expect(find.text('Кассир · выбрано'), findsOneWidget);
    expect(find.text('Реестр · выбрано'), findsOneWidget);
    expect(find.textContaining('не складываются'), findsOneWidget);
    expect(find.text(formatMoney(247000)), findsNothing);
    expect(requests.every((r) => r.method == 'GET'), isTrue);
  });

  testWidgets('320 px, текст 170% — меню выписки и пример CSV без отправки', (
    tester,
  ) async {
    final requests = await _start(tester, narrow: true);
    expect(find.text('Выписка'), findsOneWidget);
    await tester.tap(find.byTooltip('Добавить выписку'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Загрузить выписку CSV');
    await _tap(tester, 'Пример файла CSV');
    expect(find.textContaining('Дата;Номер;Сумма'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(requests.every((r) => r.method == 'GET'), isTrue);
  });
}
