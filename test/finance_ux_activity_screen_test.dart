import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/activity/screens.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_guide.dart';
import 'package:teploservice_flutter/finance/finance_home.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

import 'finance_activity_screen_test.dart' show FakeSync;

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

class _Api extends FinanceApi {
  _Api() : super(Dio());

  final years = <int?>[];
  final journal = <Map<String, dynamic>>[];
  final routes = <RouteSettings>[];
  final exports = <Map<String, dynamic>>[];
  int? missing;
  bool incomplete = false;
  int mismatches = 0;
  String snapshot = 'one';

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path == '/journal/entries') {
      journal.add(query!);
      throw StateError('Запрос журнала получен');
    }
    expect(path, '/activity');
    years.add(query?['year']);
    final year = years.last ?? 2027;
    if (missing == year) {
      throw DioException(requestOptions: RequestOptions(path: path));
    }
    return <String, dynamic>{
      'organization_id': 11,
      'organization_name': 'Учебная управляющая компания',
      'year': year,
      'today': '2028-03-20',
      'from_date': '$year-01-01',
      'to_date': year == 2028 ? '2028-03-20' : '$year-12-31',
      'generated_at': '2028-03-20T10:00:00+05:00',
      'snapshot': snapshot,
      'totals': _zero,
      'has_movements': false,
      'directions': [],
      'categories': [],
      'months': [],
      'houses': [
        for (final (id, label) in [(1, 'Берёзовая, 12'), (2, 'Сосновая, 14')])
          {
            'house_id': id,
            'label': label,
            'totals': _zero,
            'receipt_maintenance': _zero,
            'directions': [],
            'services': [],
            'accruals': [],
            'accrued_cents': incomplete ? null : id * 100,
          },
      ],
      'reconciliation': {
        'opening_cents': incomplete ? null : 0,
        'closing_cents': incomplete ? null : 0,
        'added_cents': 0,
        'mismatches': mismatches,
        'difference_cents': incomplete ? null : 0,
      },
      'complete': !incomplete,
      'warnings': [
        if (incomplete) ...['Нет остатка.', 'Нет выписки.'],
      ],
      'accrued_cents': incomplete ? null : 300,
      'accrual_note': 'Учебные начисления.',
    };
  }

  @override
  Future<Uint8List> bytes(String path, {Map<String, dynamic>? query}) async {
    expect(path, '/activity/export/pdf');
    exports.add(query!);
    return Uint8List.fromList('%PDF-1.7'.codeUnits);
  }
}

Future<void> _open(
  WidgetTester tester,
  _Api api, {
  bool dark = false,
  bool export = true,
  bool narrow = false,
}) async {
  tester.view.physicalSize = narrow
      ? const Size(320, 640)
      : const Size(430, 880);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentOrganizationProvider.overrideWithBuild((_, _) => 11),
        currentOrganizationFunctionProvider.overrideWithBuild(
          (_, _) => OrganizationFunction.uk,
        ),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            permissions: {'finance.read': true, 'finance.export': export},
          ),
        ),
        financeApiProvider.overrideWithValue(api),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(narrow ? 2 : 1)),
          child: child!,
        ),
        onGenerateRoute: (settings) {
          api.routes.add(settings);
          if (settings.name == '/finance/journal') {
            return financeRoute(settings);
          }
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) =>
                Scaffold(appBar: AppBar(), body: const Text('Источник')),
          );
        },
        home: const ActivityReportScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('2.12. Из ФХД за 2024 год открывается журнал за полный год', (
    tester,
  ) async {
    final api = _Api();
    await _open(tester, api);
    for (var i = 0; i < 3; i++) {
      await _tap(tester, find.byTooltip('Предыдущий год'));
    }
    await _tap(tester, find.text('Проверить данные'));
    await _tap(tester, find.text('Журнал операций'));
    expect(api.journal.first['from_date'], '2024-01-01');
    expect(api.journal.first['to_date'], '2024-12-31');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(api.years.last, 2024);
    expect(find.text('Предпросмотр за 2024 год'), findsOneWidget);
  });
  testWidgets(
    'Год меняется стрелками в пределах даты УК. Pulse AI получает только тему и год',
    (tester) async {
      final api = _Api();
      await _open(tester, api);
      expect(find.text('Полная кассовая история'), findsOneWidget);
      expect(find.text('Предпросмотр за 2027 год'), findsOneWidget);
      await _tap(tester, find.byTooltip('Следующий год'));
      expect(find.text('Текущий год. Итоги предварительные.'), findsOneWidget);
      expect(find.text('01.01.2028 – 20.03.2028'), findsOneWidget);
      final next = tester.widget<IconButton>(
        find.byWidgetPredicate(
          (w) => w is IconButton && w.tooltip == 'Следующий год',
        ),
      );
      expect(next.onPressed, isNull);
      await _tap(tester, find.byKey(const ValueKey('finance-ai-activity')));
      final route = api.routes.single;
      expect(route.name, FinanceInsightRequest.route);
      final request = route.arguments! as FinanceInsightRequest;
      expect(request.topic, 'activity');
      expect(request.year, 2028);
      expect(request.from, isNull);
      expect(request.to, isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _tap(tester, find.byTooltip('Предыдущий год'));
      expect(api.years, [null, 2028, 2027]);
      expect(find.textContaining('предварительные'), findsNothing);
    },
  );

  testWidgets(
    'Проверка ведёт к источникам и учитывает расхождения при нулевой общей разнице',
    (tester) async {
      final api = _Api()..incomplete = true;
      final sync = FakeSync(api);
      await _open(tester, api, export: false);
      expect(find.textContaining('нужно право выгрузки'), findsOneWidget);
      expect(find.text('Сохранить PDF'), findsNothing);
      expect(find.text('Нет выписки.'), findsNothing);
      await _tap(tester, find.text('Проверить данные'));
      expect(find.text('Нет выписки.'), findsOneWidget);
      expect(
        find.textContaining('Пропуски не считаются нулями'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Проверьте платёжные документы'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Кассы и счета'));
      expect(api.routes.last.name, '/finance/accounts');
      api.incomplete = false;
      api.mismatches = 2;
      sync.changed();
      await tester.pumpAndSettle();
      expect(api.years, [null]);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(api.years, [null, 2027]);
      expect(find.text('Есть расхождения по счетам.'), findsOneWidget);
      expect(find.textContaining('общий остаток совпал'), findsNothing);
      expect(find.text('Свернуть проверку'), findsOneWidget);
      await _tap(tester, find.text('Журнал операций'));
      expect(api.routes.last.name, '/finance/journal');
      api.mismatches = 0;
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(api.years, [null, 2027, 2027]);
      expect(find.textContaining('общий остаток совпал'), findsOneWidget);
      expect(
        find.textContaining('Нет движений. Проверьте год'),
        findsOneWidget,
      );
      expect(api.exports, isEmpty);
    },
  );

  testWidgets(
    'Повтор после промаха офлайн запрашивает нужный год, экспорт заблокирован',
    (tester) async {
      final api = _Api()..missing = 2026;
      FakeSync(api).offline = true;
      await _open(tester, api);
      await _tap(tester, find.byTooltip('Предыдущий год'));
      expect(find.textContaining('Показан 2027 год'), findsOneWidget);
      expect(find.textContaining('ранее открытый год'), findsOneWidget);
      api.missing = null;
      await _tap(tester, find.text('Повторить за 2026 год'));
      expect(api.years, [null, 2026, 2026]);
      expect(find.text('Предпросмотр за 2026 год'), findsOneWidget);
      expect(
        find.textContaining('Для сохранения PDF подключитесь'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Сохранить PDF'));
      expect(api.exports, isEmpty);
    },
  );

  testWidgets(
    'Фильтр домов сохраняется при обновлении, PDF включает весь год, устаревание видно',
    (tester) async {
      const channel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => 'saved');
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final api = _Api();
      final sync = FakeSync(api);
      await _open(tester, api);
      expect(
        find.textContaining('Подпись и публикация выполняются отдельно'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Дома'));
      await tester.enterText(find.byType(TextField), 'СОСН');
      await tester.pumpAndSettle();
      expect(find.text('Берёзовая, 12'), findsNothing);
      expect(find.text('Сосновая, 14'), findsOneWidget);
      expect(
        find.text('Поиск действует только в предпросмотре.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Сохранить PDF'));
      expect(api.exports.single, {'year': 2027, 'snapshot': 'one'});
      expect(
        find.textContaining('подпишите перед публикацией'),
        findsOneWidget,
      );
      api.snapshot = 'two';
      sync.changed();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('После выгрузки данные изменились'),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'СОСН',
      );
      await tester.enterText(find.byType(TextField), 'Нет такого адреса');
      await tester.pumpAndSettle();
      expect(find.textContaining('Дом не найден'), findsOneWidget);
      await _tap(tester, find.byTooltip('Очистить поиск'));
      expect(find.text('Берёзовая, 12'), findsOneWidget);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      '320 × 640, шрифт 200%, проверка и справка, тёмная тема — $dark',
      (tester) async {
        final api = _Api()..incomplete = true;
        final sync = FakeSync(api);
        await _open(tester, api, dark: dark, narrow: true);
        await _tap(tester, find.byType(DropdownButton<int>));
        await _tap(tester, find.text('2028 год').last);
        expect(find.text('01.01.2028 – 20.03.2028'), findsOneWidget);
        await _tap(tester, find.text('Проверить данные'));
        await _tap(tester, find.byKey(const ValueKey('finance-help-activity')));
        expect(
          find.textContaining('не отправляет отчёт в ГИС ЖКХ'),
          findsOneWidget,
        );
        sync.changed();
        await tester.pumpAndSettle();
        expect(api.years, [null, 2028]);
        await _tap(tester, find.byTooltip('Закрыть подсказку'));
        expect(api.years, [null, 2028, 2028]);
        expect(find.text('Свернуть проверку'), findsOneWidget);
        await _tap(tester, find.text('Дома'));
        await tester.ensureVisible(find.byType(TextField));
        await tester.enterText(find.byType(TextField), 'Бер');
        await tester.pumpAndSettle();
        expect(find.text('Берёзовая, 12'), findsOneWidget);
        await _tap(tester, find.text('Статьи'));
        expect(find.textContaining('За период нет данных'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
