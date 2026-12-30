import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_guide.dart';
import 'package:teploservice_flutter/finance/finance_policy.dart';
import 'package:teploservice_flutter/finance/finance_setup.dart';
import 'package:teploservice_flutter/finance/year_reports.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

class _Api extends FinanceApi {
  _Api() : super(Dio());

  final changes = <Map<String, dynamic>>[];
  final opens = <RouteSettings>[];
  String zone = 'Europe/Moscow';

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    return switch (path) {
      '/context' => {'timezone': zone, 'enabled': true},
      '/policy' => {'versions': [], 'active': null, 'today': '2026-03-05'},
      '/readiness' => {
        'ready': true,
        'timezone': zone,
        'checked_on': '2026-03-05',
        'date_from': '2026-03-01',
        'date_to': '2026-03-05',
        'checks': [
          {'status': 'ok', 'title': 'Касса', 'detail': 'Сверка завершена'},
          {'status': 'warning', 'title': 'Банк', 'detail': 'Проверьте выписку'},
        ],
        'accounts': [
          {
            'id': 42,
            'name': 'Расчётный счёт',
            'current_cents': 1234567,
            'expected_cents': 1234567,
            'difference_cents': 0,
          },
        ],
      },
      _ => throw StateError(path),
    };
  }

  @override
  Future<dynamic> put(String path, [Object? data]) async {
    final values = data as Map<String, dynamic>;
    changes.add(values);
    if (path == '/settings') zone = values['timezone'];
    return values;
  }
}

Future<_Api> _open(
  WidgetTester t,
  Widget page, {
  bool dark = false,
  double scale = 1.8,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(320, 568);
  addTearDown(t.view.reset);
  final api = _Api();
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) => const PermissionSnapshot(
            isLoaded: true,
            permissions: {'finance.read': true, 'finance.manage': true},
          ),
        ),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: page,
        onGenerateRoute: (settings) {
          api.opens.add(settings);
          return MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Следующий экран')),
          );
        },
      ),
    ),
  );
  await t.pumpAndSettle();
  return api;
}

Future<void> _tap(WidgetTester t, String label) async {
  final target = find.text(label);
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Три самостоятельных годовых отчёта, помощь и точные названия прав',
    (t) async {
      final api = await _open(
        t,
        const YearReports(canManage: false, canExport: false),
      );
      await _tap(t, 'Как это работает');
      expect(api.opens, isEmpty);
      await t.tap(find.byTooltip('Закрыть подсказку'));
      await t.pumpAndSettle();
      expect(find.textContaining('«Настройка касс и счетов»'), findsOneWidget);
      expect(find.textContaining('«Права доступа»'), findsOneWidget);
      expect(find.textContaining('«Выгрузка отчётов»'), findsOneWidget);
      for (final entry in const {
        'Бухгалтерская отчётность': '/finance/annual',
        'Финансово-хозяйственная деятельность': '/finance/activity',
        'Отчёт об управлении домом': '/finance/building-year',
      }.entries) {
        await _tap(t, entry.key);
        expect(api.opens.last.name, entry.value);
        Navigator.of(t.element(find.text('Следующий экран'))).pop();
        await t.pumpAndSettle();
      }
      expect(api.opens, hasLength(3));
      expect(api.changes, isEmpty);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Смена города подставляет пояс в форму и требует подтверждения', (
    t,
  ) async {
    final api = await _open(t, const FinanceSetup(), dark: true, scale: 1.5);
    expect(find.text('Pulse AI'), findsNothing);
    await t.enterText(find.byType(TextField), '');
    await t.pumpAndSettle();
    expect(find.textContaining('Выберите город или введите'), findsOneWidget);
    expect(
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Сохранить настройки'),
          )
          .onPressed,
      isNull,
    );
    await _tap(t, 'Выбрать по городу');
    expect(find.text('Выберите часовой пояс'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Калининград'),
      100,
      scrollable: find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await _tap(t, 'Калининград');
    expect(find.text('Europe/Kaliningrad'), findsOneWidget);
    await _tap(t, 'Сохранить настройки');
    await _tap(t, 'Отмена');
    expect(api.changes, isEmpty);
    await _tap(t, 'Сохранить настройки');
    await _tap(t, 'Применить');
    expect(api.changes.single, {
      'timezone': 'Europe/Kaliningrad',
      'enabled': true,
    });
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Проверка учёта сохраняет предупреждение и передаёт в Pulse AI даты отчёта',
    (t) async {
      final api = await _open(
        t,
        const FinanceSetup(readiness: true),
        dark: true,
      );
      expect(find.text('Есть предупреждения'), findsOneWidget);
      expect(find.textContaining('Предупреждений — 1'), findsOneWidget);
      await _tap(t, 'Только ошибки и предупреждения');
      expect(find.text('Сверка завершена'), findsNothing);
      expect(find.text('Проверьте выписку'), findsOneWidget);
      await _tap(t, 'Показать все проверки');
      expect(find.text('Сверка завершена'), findsOneWidget);
      await t.scrollUntilVisible(find.text('Расчётный счёт'), 120);
      await _tap(t, 'Расчётный счёт');
      await _tap(t, 'Открыть операции счёта');
      expect(api.opens.single.name, '/finance/journal');
      expect(api.opens.single.arguments, 42);
      Navigator.of(t.element(find.text('Следующий экран'))).pop();
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.text('Pulse AI'), -160);
      await _tap(t, 'Pulse AI');
      expect(api.opens.last.name, FinanceInsightRequest.route);
      final request = api.opens.last.arguments as FinanceInsightRequest;
      expect(request.topic, 'reports');
      expect(request.from, DateTime(2026, 3));
      expect(request.to, DateTime(2026, 3, 5));
      expect(api.changes, isEmpty);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'В новой редакции виден прогресс, первое незаполненное поле и дата',
    (t) async {
      final api = await _open(t, const FinancePolicy());
      expect(find.text('Применять с 05.03.2026'), findsOneWidget);
      expect(find.textContaining('Заполнено 0 из 5'), findsOneWidget);
      await _tap(t, 'Утвердить редакцию');
      expect(find.text('Заполните решение'), findsNWidgets(5));
      expect(
        find.text('1. Использование средств').hitTestable(),
        findsOneWidget,
      );
      await t.enterText(
        find.byType(TextFormField).first,
        'Целевые поступления',
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Заполнено 1 из 5'), findsOneWidget);
      expect(find.text('Заполните решение'), findsNWidgets(4));
      expect(api.changes, isEmpty);
      expect(t.takeException(), isNull);
    },
  );
}
