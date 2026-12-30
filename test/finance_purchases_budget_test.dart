import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/purchases/screens.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

typedef _Json = Map<String, dynamic>;
const _today = '2026-03-19';

class _Live extends FinanceSync {
  @override
  bool offline = false;
  @override
  bool denied = false;
  @override
  int get pending => 0;
  @override
  DateTime? get snapshotTime => null;
  @override
  Future<_Json?> readDraft(String key) async => null;
  @override
  Future<void> saveDraft(String key, _Json value) async =>
      fail('Unexpected draft');
  @override
  Future<void> deleteDraft(String key) async {}
  @override
  void openQueue(BuildContext context) {}
  @override
  void reconnect() {}
}

class _Api extends FinanceApi {
  _Api() : super(Dio());

  final rights = {'purchase.read': true, 'purchase.approve': true};
  final calls = <(String, _Json)>[];
  final _Json budget = {
    'id': 7,
    'version': 1,
    'house_id': 11,
    'house_name': 'Дом 18',
    'article': 'Лифты',
    'starts_on': '2026-01-01',
    'ends_on': '2026-12-31',
    'amount_cents': 3000000,
    'available_cents': 1400000,
    'spent_cents': 1600000,
    'net_cents': 1600000,
    'held_cents': 0,
    'refunded_cents': 0,
    'approver_name': 'Директор',
    'responsible_id': 12,
    'responsible_name': 'Инженер',
    'reason': 'Годовой план',
    'can_exceed': true,
    'history': [],
    'exceptions': [],
  };
  late final _Json order = {
    'id': 42,
    'incident_id': 81,
    'house_id': 11,
    'title': 'Кабель двигателя лифта',
    'address': 'Дом 18',
    'object_name': 'Лифт',
    'author_name': 'Инженер',
    'revision': 1,
    'version': 3,
    'status': 'submitted',
    'status_label': 'У директора',
    'today': _today,
    'needed_on': _today,
    'document_today': _today,
    'total_cents': 1800000,
    'actions': ['approve'],
    'decision': <String, dynamic>{},
    'budget_options': [
      {...budget, 'available_cents': 1200000},
    ],
    'items': <_Json>[
      {
        'kind': 'item',
        'name': 'Кабель',
        'unit': 'м',
        'quantity_milli': 1000,
        'price_cents': 1800000,
      },
    ],
  };

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async =>
      switch (path) {
        '/context' => <String, dynamic>{
          'permissions': rights.keys.toList(),
          'today': _today,
        },
        '/purchases/budgets' => <String, dynamic>{
          'today': _today,
          'houses': [
            {'id': 11, 'name': 'Дом 18'},
          ],
          'people': [
            {'id': 12, 'name': 'Инженер'},
          ],
          'budgets': [
            {...budget},
          ],
        },
        '/purchases/42' => order,
        '/accounts' => <_Json>[
          {'id': 3, 'name': 'Банк', 'kind': 'bank', 'active': true},
        ],
        '/purchases/staff' => <_Json>[
          {'id': 12, 'name': 'Инженер', 'can_buy': true},
        ],
        _ => throw StateError(path),
      };

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    calls.add((path, data as _Json));
    return switch (path) {
      '/purchases/budgets' => <String, dynamic>{'id': 8, 'version': 2},
      '/purchases/42/approve' => {...order, 'version': 4},
      _ => throw StateError(path),
    };
  }
}

Future<void> _show(
  WidgetTester tester,
  _Api api, {
  bool settings = false,
  double scale = 1.8,
}) async {
  tester.view.physicalSize = const Size(320, 680);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (settings) {
    api.rights
      ..clear()
      ..['finance.manage'] = true;
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        isOfflineProvider.overrideWithValue(false),
        currentOrganizationFunctionProvider.overrideWithBuild(
          (_, _) => OrganizationFunction.uk,
        ),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(permissions: api.rights, isLoaded: true),
        ),
      ],
      child: MaterialApp(
        theme: settings ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: settings
            ? const PurchaseSettingsScreen()
            : const PurchasesScreen(purchaseId: 42),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _tap(WidgetTester tester, String label) async {
  final primary = find.widgetWithText(FilledButton, label);
  final target = primary.evaluate().isNotEmpty
      ? primary
      : find.text(label).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('3.02 Новый бюджет проверяет копейки до отправки', (tester) async {
    final api = _Api();
    await _show(tester, api, settings: true);
    await _tap(tester, 'Бюджеты домов');
    await _tap(tester, 'Утвердить бюджет');
    await _tap(tester, 'Дом');
    await _tap(tester, 'Дом 18');
    await _tap(tester, 'Ответственный');
    await _tap(tester, 'Инженер · № 12');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, 'Покраска');
    await tester.enterText(fields.last, 'Утверждено');
    final amount = fields.at(1);
    await tester.enterText(amount, '1,234');
    await tester.pumpAndSettle();
    final error = find.text('Укажите рубли и до двух знаков копеек');
    expect(error, findsOneWidget);
    await _tap(tester, 'Утвердить бюджет');
    expect(error, findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('Проверьте выделенные суммы.'),
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.liveRegion == true,
        ),
      ),
      findsWidgets,
    );
    expect(api.calls, isEmpty);
    await tester.enterText(amount, '1,23');
    await tester.pumpAndSettle();
    expect(error, findsNothing);
    await _tap(tester, 'Утвердить бюджет');
    expect(api.calls.single.$2['amount_cents'], 123);
  });

  testWidgets('3.02 Минимум новой версии включает расход и резерв', (tester) async {
    final api = _Api();
    await _show(tester, api, settings: true);
    await _tap(tester, 'Бюджеты домов');
    await tester.drag(find.byType(ListView), const Offset(0, -490));
    await tester.pumpAndSettle();
    await _tap(tester, 'Изменить бюджет');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.last, 'Обновление суммы');
    await tester.enterText(fields.first, '15999,99');
    await tester.pumpAndSettle();
    expect(find.textContaining('Минимум'), findsOneWidget);
    await _tap(tester, 'Утвердить новую версию');
    expect(api.calls, isEmpty);
    await tester.enterText(fields.first, '32000,01');
    await _tap(tester, 'Утвердить новую версию');
    expect(api.calls.single.$2['amount_cents'], 3200001);
  });

  testWidgets('3.02 Ровно сумма резерва и расхода допустима', (tester) async {
    final api = _Api();
    api.budget['held_cents'] = 1;
    api.budget['available_cents'] = 1399999;
    await _show(tester, api, settings: true);
    await _tap(tester, 'Бюджеты домов');
    await tester.drag(find.byType(ListView), const Offset(0, -490));
    await tester.pumpAndSettle();
    await _tap(tester, 'Изменить бюджет');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.last, 'Включён резерв');
    await tester.enterText(fields.first, '16000');
    await _tap(tester, 'Утвердить новую версию');
    expect(api.calls, isEmpty);
    expect(find.text('Минимум ${formatMoney(1600001)}'), findsOneWidget);
    await tester.enterText(fields.first, '16000,01');
    await _tap(tester, 'Утвердить новую версию');
    expect(api.calls.single.$2['amount_cents'], 1600001);
  });

  testWidgets('test_acceptance_68_budget_balance_and_version', (tester) async {
    final api = _Api();
    await _show(tester, api, settings: true);
    await _tap(tester, 'Бюджеты домов');
    await tester.drag(find.byType(ListView), const Offset(0, -490));
    await tester.pumpAndSettle();
    expect(find.text('Свободно · ${formatMoney(1400000)}'), findsOneWidget);
    expect(
      find.text('Чистый расход · ${formatMoney(1600000)}'),
      findsOneWidget,
    );
    await _tap(tester, 'Изменить бюджет');
    await tester.enterText(find.byType(TextFormField).first, '32000,01');
    await tester.enterText(find.byType(TextFormField).last, 'Корректировка');
    await _tap(tester, 'Утвердить новую версию');
    expect(api.calls.single.$1, '/purchases/budgets');
    final body = api.calls.single.$2;
    expect(body['previous_id'], 7);
    expect(body['version'], 1);
    expect(body['amount_cents'], 3200001);
    expect(body['request_id'], isNotEmpty);
  });

  testWidgets('test_acceptance_68_stale_version_keeps_input', (tester) async {
    final api = _Api();
    final live = _Live();
    addTearDown(live.dispose);
    bindFinanceSync(api, live);
    await _show(tester, api, settings: true, scale: 1.2);
    await _tap(tester, 'Бюджеты домов');
    await _tap(tester, 'Изменить бюджет');
    await tester.enterText(
      find.byType(TextFormField).last,
      'Черновик изменений',
    );
    live.offline = true;
    live.changed();
    await tester.pumpAndSettle();
    await _tap(tester, 'Утвердить новую версию');
    expect(api.calls, isEmpty);
    live.offline = false;
    api.budget['version'] = 2;
    live.changed();
    await tester.pumpAndSettle();
    expect(find.textContaining('Бюджет изменился'), findsOneWidget);
    expect(find.text('Черновик изменений'), findsOneWidget);
    await _tap(tester, 'Утвердить новую версию');
    expect(api.calls, isEmpty);
  });

  testWidgets('test_acceptance_68_separate_overrun_decision', (tester) async {
    final api = _Api();
    await _show(tester, api, scale: 1.3);
    await _tap(tester, 'Согласовать и поручить');
    expect(
      find.text('Превышение бюджета · ${formatMoney(600000)}'),
      findsOneWidget,
    );
    await _tap(tester, 'Исполнитель');
    await _tap(tester, 'Инженер № 12');
    await _tap(tester, 'Прямая оплата из кассы');
    await _tap(tester, 'Отсрочка поставщика');
    await _tap(tester, 'Источник оплаты');
    await _tap(tester, 'Банк № 3');
    await _tap(tester, 'Рассмотреть превышение');
    await _tap(tester, 'Аварийные работы');
    await tester.enterText(find.byType(TextFormField), 'Ремонт до осмотра');
    await _tap(tester, 'Разрешить превышение');
    expect(
      find.text('Назначьте дату разбора аварийной закупки.'),
      findsOneWidget,
    );
    expect(api.calls, isEmpty);
    await _tap(tester, 'Аварийные работы');
    await _tap(tester, 'Разрешить превышение');
    expect(find.text('Изменить решение'), findsOneWidget);
    expect(api.calls, isEmpty);
    await _tap(tester, 'Согласовать и поручить');
    expect(api.calls.single.$1, '/purchases/42/approve');
    expect(api.calls.single.$2['budgets'], [
      {
        'budget_id': 7,
        'version': 1,
        'exception': {
          'confirmed': true,
          'reason': 'Ремонт до осмотра',
          'excess_cents': 600000,
          'kind': 'exception',
        },
      },
    ]);
  });

  testWidgets('test_acceptance_68_deputy_cannot_exceed', (tester) async {
    final api = _Api();
    api.order['budget_options'].single['can_exceed'] = false;
    await _show(tester, api);
    await _tap(tester, 'Согласовать и поручить');
    expect(
      find.text('Превышение бюджета · ${formatMoney(600000)}'),
      findsOneWidget,
    );
    expect(find.text('Рассмотреть превышение'), findsNothing);
    expect(
      find.textContaining('Передайте заявление генеральному директору'),
      findsOneWidget,
    );
    expect(api.calls, isEmpty);
  });

  testWidgets('test_acceptance_68_recheck_overrun_on_other_approval', (
    tester,
  ) async {
    final api = _Api();
    final live = _Live();
    addTearDown(live.dispose);
    bindFinanceSync(api, live);
    await _show(tester, api);
    await _tap(tester, 'Согласовать и поручить');
    await _tap(tester, 'Рассмотреть превышение');
    await tester.enterText(find.byType(TextFormField), 'Ремонт до осмотра');
    live.changed();
    await tester.pumpAndSettle();
    expect(find.textContaining('остаток бюджета изменились'), findsNothing);
    api.order['budget_options'] = [
      {...api.budget, 'available_cents': 1400000},
    ];
    live.changed();
    await tester.pumpAndSettle();
    expect(find.textContaining('остаток бюджета изменились'), findsOneWidget);
    expect(find.text('Ремонт до осмотра'), findsOneWidget);
    await _tap(tester, 'Разрешить превышение');
    expect(find.text('Отдельное решение'), findsOneWidget);
    expect(api.calls, isEmpty);
  });

  testWidgets('test_acceptance_69_savings_release_and_net_after_refund', (
    tester,
  ) async {
    final api = _Api();
    api.order.addAll({
      'status': 'purchased',
      'status_label': 'Куплено',
      'actions': <String>[],
      'total_cents': 1900000,
      'limit_cents': 2000000,
      'reserved_cents': 2000000,
      'active_reserve_cents': 0,
      'released_reserve_cents': 150000,
      'actual_cents': 1850000,
      'refunded_cents': 200000,
      'decision': <String, dynamic>{
        'method': 'direct',
        'actor_name': 'Директор',
        'buyer_name': 'Инженер',
        'date': _today,
        'deadline': _today,
        'limit_cents': 2000000,
        'revision': 1,
      },
      'actual': <String, dynamic>{
        'occurred_on': _today,
        'supplier': 'Снабжение',
        'reference': 'Чек',
      },
    });
    await _show(tester, api);
    expect(find.text('Экономия ${formatMoney(50000)}'), findsOneWidget);
    expect(
      find.text('Высвобождено из резерва · ${formatMoney(150000)}'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Возвращено ${formatMoney(200000)} · чистый расход ${formatMoney(1650000)}',
      ),
      findsOneWidget,
    );
  });
}
