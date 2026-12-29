import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/activity/screens.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

typedef _Json = Map<String, dynamic>;

const _flow = {
  'gross_income_cents': 100000,
  'gross_expense_cents': 20002,
  'refund_income_cents': 503,
  'refund_expense_cents': 2,
  'income_cents': 99497,
  'expense_cents': 20000,
  'transfer_in_cents': 3000,
  'transfer_out_cents': 3000,
  'change_cents': 79497,
};
const _zero = {
  'gross_income_cents': 0,
  'gross_expense_cents': 0,
  'refund_income_cents': 0,
  'refund_expense_cents': 0,
  'income_cents': 0,
  'expense_cents': 0,
  'transfer_in_cents': 0,
  'transfer_out_cents': 0,
  'change_cents': 0,
};
final _house = {
  ..._flow,
  'gross_expense_cents': 8002,
  'refund_expense_cents': 0,
  'expense_cents': 8002,
  'change_cents': 91495,
};
final _directions = [
  {..._house, 'label': 'УК'},
  {..._zero, 'label': 'РСО'},
];
final _pdf = Uint8List.fromList('%PDF-1.7'.codeUnits);

_Json _response(int org, int year) => {
  'organization_id': org,
  'organization_name': 'Учебная УК $org',
  'inn': '0000000000',
  'year': year,
  'today': '2028-03-01',
  'from_date': '$year-01-01',
  'to_date': year == 2028 ? '2028-03-01' : '$year-12-31',
  'generated_at': '2028-03-01T00:05:00+05:00',
  'snapshot': 'v$year',
  'totals': _flow,
  'has_movements': true,
  'directions': _directions,
  'categories': [
    {..._house, 'label': 'Материалы'},
    {
      ..._zero,
      'label': 'Оплата труда',
      'gross_expense_cents': 12000,
      'refund_expense_cents': 2,
      'expense_cents': 11998,
      'change_cents': -11998,
    },
  ],
  'months': [
    {
      ..._flow,
      'label': 'Январь',
      'gross_expense_cents': 19000,
      'expense_cents': 19000,
      'refund_expense_cents': 0,
      'change_cents': 80497,
      'payroll_cents': 12000,
    },
    {
      ..._zero,
      'label': 'Февраль',
      'gross_expense_cents': 1002,
      'expense_cents': 1000,
      'refund_expense_cents': 2,
      'change_cents': -1000,
      'payroll_cents': -2,
    },
  ],
  'houses': [
    {
      'label': 'Дом 1',
      'house_id': 1,
      'receipt_maintenance': _zero,
      'accruals': [
        {
          'direction': 'uk',
          'months': 8,
          'management_cents': 28000,
          'maintenance_cents': 50000,
          'repair_cents': 4000,
          'odn_cents': 0,
          'utilities_cents': 0,
          'extra_cents': 0,
          'recalc_cents': -979,
          'total_cents': 81021,
        },
      ],
      'directions': _directions,
      'totals': _house,
      'services': [
        {..._house, 'label': 'Содержание'},
      ],
      'accrued_cents': 81021,
    },
  ],
  'reconciliation': {
    'opening_cents': null,
    'closing_cents': null,
    'added_cents': 0,
    'difference_cents': null,
  },
  'complete': false,
  'warnings': ['Неизвестны начальные остатки.'],
  'accrual_note': 'С учётом перерасчётов.',
  'accrued_cents': 81021,
};

class _Api extends FinanceApi {
  _Api([this.org = 11]) : super(Dio());

  final int org;
  final queries = <_Json>[];
  final exports = <(String, _Json)>[];
  int? failure;
  Completer<Uint8List>? pending;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    expect(path, '/activity');
    queries.add(query!);
    return _response(org, query['year'] ?? 2027);
  }

  @override
  Future<Uint8List> bytes(String path, {Map<String, dynamic>? query}) async {
    exports.add((path, query!));
    if (failure != null) {
      final request = RequestOptions(path: path);
      throw DioException(
        requestOptions: request,
        response: Response(requestOptions: request, statusCode: failure),
      );
    }
    return pending?.future ?? _pdf;
  }
}

Future<void> _mount(
  WidgetTester tester,
  _Api api, {
  bool read = true,
  bool export = false,
  int org = 11,
  OrganizationFunction function = OrganizationFunction.both,
  double scale = 1,
  double width = 410,
}) async {
  tester.view.physicalSize = Size(width, 810);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentOrganizationProvider.overrideWithBuild((_, _) => org),
        currentOrganizationFunctionProvider.overrideWithBuild(
          (_, _) => function,
        ),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            isAdmin: true,
            permissions: {'finance.read': read, 'finance.export': export},
          ),
        ),
        financeApiProvider.overrideWithValue(api),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const ActivityReportScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

List<MethodCall> _saveCalls(WidgetTester tester) {
  const channel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
  final calls = <MethodCall>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    call,
  ) async {
    calls.add(call);
    return 'saved';
  });
  return calls;
}

void main() {
  testWidgets('Права на выгрузку и администратор не заменяют finance.read', (
    tester,
  ) async {
    final api = _Api();
    await _mount(tester, api, read: false, export: true);
    expect(api.queries, isEmpty);
    expect(find.textContaining('Нет доступа'), findsOneWidget);
  });

  testWidgets('Только РСО не запрашивает отчёт', (tester) async {
    final api = _Api();
    await _mount(tester, api, function: OrganizationFunction.rso, export: true);
    expect(api.queries, isEmpty);
    expect(find.text('Сохранить PDF'), findsNothing);
  });

  testWidgets(
    'Возвраты, переводы, начисления и неполная история без права выгрузки',
    (tester) async {
      final api = _Api();
      await _mount(tester, api, function: OrganizationFunction.uk);
      expect(api.queries.single, isEmpty);
      expect(find.text('Сохранить PDF'), findsNothing);
      expect(find.text('01.01.2027 – 31.12.2027'), findsOneWidget);
      expect(find.textContaining('Кассовый метод'), findsOneWidget);
      expect(find.text('Неполная кассовая история'), findsOneWidget);
      expect(find.text('Неизвестны начальные остатки.'), findsOneWidget);
      expect(find.text('Нет данных'), findsNWidgets(3));
      expect(find.text(formatMoney(99497)), findsOneWidget);
      expect(find.text(formatMoney(3000)), findsNWidgets(2));
      expect(find.text(formatMoney(81021)), findsOneWidget);
      expect(find.textContaining('01.03.2028 в 00:05'), findsOneWidget);
      await _tap(tester, 'Обороты и возвраты');
      expect(find.text(formatMoney(503)), findsOneWidget);
      expect(find.text(formatMoney(2)), findsOneWidget);
    },
  );

  testWidgets(
    'Направления, статьи, месяцы и дом с долями без отдельного остатка',
    (tester) async {
      final api = _Api();
      await _mount(tester, api, width: 1100);
      await _tap(tester, 'Направления');
      expect(find.text('УК'), findsOneWidget);
      expect(find.text('РСО'), findsOneWidget);
      await _tap(tester, 'Статьи');
      expect(find.text('Материалы'), findsOneWidget);
      await _tap(tester, 'Месяцы');
      expect(find.text('Январь'), findsOneWidget);
      await _tap(tester, 'Дома');
      expect(find.text('Дом 1'), findsOneWidget);
      expect(find.text(formatMoney(81021)), findsOneWidget);
      expect(find.text('На конец периода'), findsNothing);
      await _tap(tester, 'Начисления по видам услуг');
      expect(find.text('УК · месяцев с документами — 8'), findsOneWidget);
      expect(find.text(formatMoney(-979)), findsOneWidget);
      expect(find.text('Текущий ремонт'), findsOneWidget);
      await _tap(tester, 'Начисления по видам услуг');
      await _tap(tester, 'В том числе услуги УК');
      expect(find.text('Содержание'), findsOneWidget);
      await _tap(tester, 'Направления');
      expect(find.text('РСО'), findsOneWidget);
      expect(api.queries, hasLength(1));
    },
  );

  testWidgets(
    'Оплата труда только по организации, включая месяц с превышением возвратов',
    (tester) async {
      await _mount(tester, _Api(), width: 1100);
      const label = 'В том числе оплата труда по организации';
      expect(find.text(formatMoney(20000)), findsOneWidget);
      expect(find.text(label), findsNothing);
      await _tap(tester, 'Месяцы');
      expect(find.text(label), findsNWidgets(2));
      expect(find.text(formatMoney(12000)), findsOneWidget);
      expect(find.text(formatMoney(-2)), findsOneWidget);
      await _tap(tester, 'Статьи');
      expect(find.text('Оплата труда'), findsOneWidget);
      expect(find.text(formatMoney(11998)), findsOneWidget);
      expect(find.text(label), findsNothing);
      for (final section in ['Направления', 'Дома']) {
        await _tap(tester, section);
        expect(find.textContaining('Оплата труда входит'), findsOneWidget);
        expect(find.text(formatMoney(8002)), findsOneWidget);
        expect(find.text(label), findsNothing);
        expect(find.text(formatMoney(11998)), findsNothing);
        expect(find.text(formatMoney(12000)), findsNothing);
        expect(find.text(formatMoney(-2)), findsNothing);
      }
    },
  );

  testWidgets(
    'Смена года по дате УК и сохранение PDF с тем же годом и версией',
    (tester) async {
      final api = _Api();
      final calls = _saveCalls(tester);
      await _mount(tester, api, export: true);
      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();
      await _tap(tester, '2028 год');
      expect(api.queries.last, {'year': 2028});
      expect(find.text('01.01.2028 – 01.03.2028'), findsOneWidget);
      await _tap(tester, 'Сохранить PDF');
      expect(api.exports.single.$1, '/activity/export/pdf');
      expect(api.exports.single.$2, {'year': 2028, 'snapshot': 'v2028'});
      expect(calls.single.method, 'save');
      expect(calls.single.arguments['fileName'], 'ФХД_11_2028.pdf');
      expect(calls.single.arguments['bytes'], _pdf);
      expect(calls.single.arguments['allowedExtensions'], ['pdf']);
      expect(find.text('PDF сохранён.'), findsOneWidget);
    },
  );

  testWidgets('Конфликт требует обновить отчёт, запрет убирает итоги', (
    tester,
  ) async {
    final api = _Api()..failure = 409;
    await _mount(tester, api, export: true);
    await _tap(tester, 'Сохранить PDF');
    expect(find.textContaining('Данные изменились'), findsOneWidget);
    expect(find.text('Сохранить PDF'), findsNothing);
    await _tap(tester, 'Обновить');
    expect(api.queries.last, {'year': 2027});
    api.failure = 403;
    await _tap(tester, 'Сохранить PDF');
    expect(find.textContaining('Недостаточно прав'), findsOneWidget);
    expect(find.text('Учебная УК 11'), findsNothing);
  });

  testWidgets('Отчёт другой организации не отображается', (tester) async {
    await _mount(tester, _Api(12), export: true);
    expect(find.text('Учебная УК 12'), findsNothing);
    expect(find.text('Сохранить PDF'), findsNothing);
  });

  testWidgets('Смена сеанса отменяет сохранение и не переносит итоги', (
    tester,
  ) async {
    final api = _Api()..pending = Completer<Uint8List>();
    final calls = _saveCalls(tester);
    await _mount(tester, api, export: true);
    await tester.tap(find.text('Сохранить PDF'));
    await tester.pump();
    await tester.tap(find.text('Сохранить PDF'));
    await tester.pump();
    expect(api.exports, hasLength(1));
    ProviderScope.containerOf(
      tester.element(find.byType(ActivityReportScreen)),
      listen: false,
    ).read(currentOrganizationProvider.notifier).set(12);
    await _mount(tester, _Api(12), org: 12, export: true);
    api.pending!.complete(_pdf);
    await tester.pumpAndSettle();
    expect(find.text('Учебная УК 11'), findsNothing);
    expect(find.text('Учебная УК 12'), findsOneWidget);
    expect(calls, isEmpty);
  });

  testWidgets('Ошибочный ответ вместо PDF не передаётся для сохранения', (
    tester,
  ) async {
    final api = _Api()..pending = Completer<Uint8List>();
    api.pending!.complete(Uint8List.fromList('<html>'.codeUnits));
    final calls = _saveCalls(tester);
    await _mount(tester, api, export: true);
    await _tap(tester, 'Сохранить PDF');
    expect(calls, isEmpty);
    expect(find.textContaining('Не удалось получить данные'), findsOneWidget);
  });

  testWidgets('Узкий экран с крупным шрифтом', (tester) async {
    await _mount(tester, _Api(), export: true, width: 320, scale: 2);
    await _tap(tester, 'Дома');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
