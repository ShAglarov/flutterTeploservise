import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/destinations.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_guide.dart';
import 'package:teploservice_flutter/finance/finance_home.dart';
import 'package:teploservice_flutter/finance/finance_links.dart';
import 'package:teploservice_flutter/models/ai_analytics.dart';
import 'package:teploservice_flutter/providers/ai_analytics_provider.dart';
import 'package:teploservice_flutter/screens/ai_analytics_screen.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

const _confirm = Key('finance-confirm-ai');
const _guide = Scaffold(
  body: SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.all(14),
      child: FinanceGuide(
        topic: 'annual',
        year: 2025,
        title: 'Проверка годового отчёта',
        hint: 'Начните со сверки актива и пассива.',
        steps: ['Выберите год.', 'Откройте баланс и проверьте суммы.'],
      ),
    ),
  ),
);
const _tools = FinanceHome(initial: MoneyPage.tools);

class _Session {
  final calls = <RequestOptions>[];
  late ProviderContainer container;
  bool allowed = true;
}

Future<_Session> _show(
  WidgetTester t, {
  Widget home = _guide,
  Set<String> grants = const {
    'finance.read',
    'scope.all_objects',
    'report.read',
  },
  OrganizationFunction function = OrganizationFunction.uk,
  bool offline = false,
  bool dark = false,
  double scale = 1,
  Size size = const Size(390, 844),
  Map<String, dynamic> updates = const {},
  int status = 200,
  Completer<void>? wait,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final session = _Session();
  final dio = Dio();
  addTearDown(dio.close);
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        session.calls.add(options);
        if (options.path.endsWith('/ai-verification')) {
          handler.resolve(
            Response(requestOptions: options, data: {'state': 'idle'}),
          );
          return;
        }
        final generate = options.path.endsWith('/generate');
        if (generate && wait != null) await wait.future;
        final data = generate
            ? <String, dynamic>{
                'provider': 'google_chromium',
                'style': 'analysis',
                'warnings': <String>[],
                'analysis_available': true,
                'text': 'Проверьте две строки баланса.',
              }
            : <String, dynamic>{
                'title': 'Бухгалтерская отчётность',
                'period': '01.01.2025 – 31.12.2025',
                'prepared_at': '2026-01-03T10:40:00Z',
                'organization_function': function.apiValue,
                'metrics': {'Актив': '1 250 тыс. ₽', 'Пассив': '1 250 тыс. ₽'},
                'notes': ['Актив и пассив совпадают.'],
                'has_data': true,
                'snapshot': 'only-the-opaque-snapshot',
                ...updates,
              };
        if (generate && status != 200) {
          handler.reject(
            DioException.badResponse(
              statusCode: status,
              requestOptions: options,
              response: Response(requestOptions: options, statusCode: status),
            ),
          );
          return;
        }
        handler.resolve(
          Response(requestOptions: options, data: data, statusCode: 200),
        );
      },
    ),
  );
  final container = ProviderContainer(
    overrides: [
      tenantSessionProvider.overrideWithValue(3),
      currentOrganizationProvider.overrideWithBuild((_, _) => 1),
      currentOrganizationFunctionProvider.overrideWithBuild((_, _) => function),
      permissionStateProvider.overrideWithBuild(
        (_, _) => PermissionSnapshot(
          isLoaded: true,
          permissions: {
            if (session.allowed)
              for (final key in grants) key: true,
          },
        ),
      ),
      aiCatalogProvider.overrideWith(
        (_) async => AiAnalyticsCatalog.fromJson({
          'organization_function': function.apiValue,
          'today': '2026-04-04',
          'reports': <Map<String, dynamic>>[],
        }),
      ),
      isOfflineProvider.overrideWithValue(offline),
      dioProvider.overrideWithValue(dio),
      financeApiProvider.overrideWithValue(FinanceApi(dio)),
    ],
  );
  session.container = container;
  addTearDown(container.dispose);
  await t.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        onGenerateRoute: financeRoute,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await t.pumpAndSettle();
  return session;
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  test(
    '12 тем различают права, роль администратора сама ничего не открывает',
    () {
      expect(FinanceAnalysisMenu.topics.length, 12);
      final access = PermissionSnapshot(
        isAdmin: true,
        isLoaded: true,
        permissions: {for (final k in PermissionKey.financeKeys) k: true},
      );
      for (final topic in FinanceAnalysisMenu.topics.keys) {
        expect(FinanceInsightRequest(topic).allowed(access), isTrue);
        expect(
          FinanceInsightRequest(
            topic,
          ).allowed(const PermissionSnapshot(isLoaded: true, isAdmin: true)),
          isFalse,
        );
      }
      expect(const FinanceInsightRequest('unknown').allowed(access), isFalse);
    },
  );
  for (final mode in [OrganizationFunction.uk, OrganizationFunction.both]) {
    testWidgets('Справка отдельно, одна явная отправка снимка • ${mode.name}', (
      t,
    ) async {
      final s = await _show(
        t,
        function: mode,
        dark: mode.hasRso,
        scale: 1.55,
        size: const Size(320, 568),
      );
      await _tap(t, find.byKey(const Key('finance-help-annual')));
      expect(find.text('Выберите год.'), findsOneWidget);
      await _tap(t, find.byTooltip('Закрыть подсказку'));
      expect(s.calls, isEmpty);
      await _tap(t, find.byKey(const Key('finance-ai-annual')));
      expect(s.calls.single.path, '/ai-reports/finance/preview');
      expect(s.calls.single.data, {
        'topic': 'annual',
        'date_from': '2025-01-01',
        'date_to': '2025-12-31',
      });
      expect(find.text('Актив и пассив совпадают.'), findsOneWidget);
      final send = find.byKey(_confirm);
      await t.ensureVisible(send);
      await t.pumpAndSettle();
      final button = t.widget<FilledButton>(send);
      button.onPressed!();
      button.onPressed!();
      await t.pumpAndSettle();
      expect(s.calls.length, 2);
      expect(s.calls.last.path, '/ai-reports/finance/generate');
      expect(s.calls.last.data, {'snapshot': 'only-the-opaque-snapshot'});
      expect(s.calls.last.headers['X-AI-Wait'], 'manual');
      for (final req in s.calls) {
        expect(req.followRedirects, isFalse);
        for (final key in [
          httpOnlyExtraKey,
          offlineNoStoreExtraKey,
          offlineSkipFallbackExtraKey,
          retrySkipExtraKey,
          skipAuthReplayExtraKey,
        ]) {
          expect(req.extra[key], isTrue, reason: key);
        }
      }
      expect(find.text('Разбор Pulse AI'), findsOneWidget);
      expect(find.byKey(_confirm), findsNothing);
      expect(t.takeException(), isNull);
      s.container.read(currentOrganizationProvider.notifier).set(2);
      await t.pumpAndSettle();
      expect(find.textContaining('Раздел недоступен'), findsOneWidget);
      expect(find.text('Разбор Pulse AI'), findsNothing);
      expect(find.text('Актив'), findsNothing);
    });
  }
  testWidgets('Отзыв права удаляет сводку и блокирует повторную отправку', (
    t,
  ) async {
    final s = await _show(t);
    await _tap(t, find.text('Pulse AI'));
    expect(find.text('Актив'), findsOneWidget);
    s.allowed = false;
    s.container.invalidate(permissionStateProvider);
    await t.pumpAndSettle();
    expect(find.text('Актив'), findsNothing);
    expect(find.byKey(_confirm), findsNothing);
    expect(s.calls.length, 1);
  });
  testWidgets('Устаревший снимок нельзя автоматически отправить снова', (
    t,
  ) async {
    final s = await _show(t, status: 409);
    await _tap(t, find.text('Pulse AI'));
    await _tap(t, find.byKey(_confirm));
    expect(find.textContaining('Обновите сводку'), findsOneWidget);
    expect(find.byKey(_confirm), findsNothing);
    expect(find.text('Актив'), findsNothing);
    await _tap(t, find.text('Загрузить сводку'));
    expect(s.calls.where((o) => o.path.endsWith('/generate')), hasLength(1));
    expect(find.byKey(_confirm), findsOneWidget);
  });
  testWidgets('Без прав ИИ доступны показатели и понятная причина', (t) async {
    final s = await _show(
      t,
      grants: {'finance.read'},
      updates: {'unavailable': 'Попросите доступ к отчётам.', 'snapshot': null},
    );
    await _tap(t, find.text('Pulse AI'));
    expect(find.text('Актив'), findsOneWidget);
    expect(find.text('Попросите доступ к отчётам.'), findsOneWidget);
    expect(find.byKey(_confirm), findsNothing);
    expect(s.calls.length, 1);
  });
  testWidgets('Отменённое ожидание не показывает поздний результат', (t) async {
    final wait = Completer<void>();
    final s = await _show(t, wait: wait);
    await _tap(t, find.text('Pulse AI'));
    await t.ensureVisible(find.byKey(_confirm));
    await t.pumpAndSettle();
    await t.tap(find.byKey(_confirm));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 100));
    expect(s.calls.last.path, endsWith('/generate'));
    await t.tap(find.text('Остановить ожидание'));
    wait.complete();
    await t.pumpAndSettle();
    expect(find.text('Разбор Pulse AI'), findsNothing);
    expect(find.byKey(_confirm), findsNothing);
    expect(s.calls.length, 2);
  });
  testWidgets('Офлайн доступна справка, аналитика не ставится в очередь', (
    t,
  ) async {
    final s = await _show(t, offline: true);
    await _tap(t, find.text('Как это работает'));
    await _tap(t, find.byTooltip('Закрыть подсказку'));
    await _tap(t, find.text('Pulse AI'));
    expect(find.textContaining('нужен интернет'), findsOneWidget);
    expect(s.calls, isEmpty);
  });
  testWidgets('У кассира нет аналитики штата и отчётности', (t) async {
    final s = await _show(
      t,
      grants: {'finance.cashier'},
      home: const Scaffold(),
    );
    final nav = Navigator.of(t.element(find.byType(Scaffold)));
    nav.pushNamed('/finance/analysis');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('finance-topic-receipts')), findsOneWidget);
    expect(find.byKey(const Key('finance-topic-annual')), findsNothing);
    nav.pushNamed(
      '/finance/insights',
      arguments: const FinanceInsightRequest('payroll'),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Раздел недоступен'), findsOneWidget);
    expect(s.calls, isEmpty);
  });
  testWidgets(
    'Разделы в «Ещё» открываются по отдельности, аналитика без запросов до выбора',
    (t) async {
      final s = await _show(
        t,
        home: _tools,
        grants: PermissionKey.financeKeys,
        dark: true,
      );
      await _tap(t, find.text('Финансы в Pulse AI'));
      expect(s.calls, isEmpty);
      await _tap(t, find.byKey(const Key('finance-topic-overview')));
      expect(s.calls.single.data, {'topic': 'overview'});
      expect(find.text('Изменить период'), findsOneWidget);
      expect(find.byKey(const Key('finance-open-source')), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Из общего каталога ИИ доступны только разрешённые сводки текущей УК',
    (t) async {
      final s = await _show(
        t,
        home: const AiAnalyticsScreen(),
        grants: {'finance.read', 'report.read'},
      );
      await _tap(t, find.text('Финансы в Pulse AI'));
      expect(find.byKey(const Key('finance-topic-overview')), findsOneWidget);
      expect(find.byKey(const Key('finance-topic-payroll')), findsNothing);
      expect(s.calls, isEmpty);
    },
  );
  testWidgets('Анализ из отчёта сохраняет точные даты без клиентских сумм', (
    t,
  ) async {
    final s = await _show(t, home: const Scaffold());
    Navigator.of(t.element(find.byType(Scaffold))).pushNamed(
      '/finance/insights',
      arguments: FinanceInsightRequest(
        'reports',
        from: DateTime(2025, 9, 1),
        to: DateTime(2025, 9, 30),
      ),
    );
    await t.pumpAndSettle();
    expect(s.calls.single.data, {
      'topic': 'reports',
      'date_from': '2025-09-01',
      'date_to': '2025-09-30',
    });
    expect(find.textContaining('Отбор по дому'), findsOneWidget);
    expect(find.byKey(const Key('finance-open-source')), findsNothing);
  });
  testWidgets('Перевыбор года обновляет только локальную сводку', (t) async {
    final s = await _show(t, size: const Size(320, 568));
    await _tap(t, find.text('Pulse AI'));
    await _tap(t, find.text('Выбрать год'));
    await _tap(t, find.text('2025').last);
    expect(s.calls.length, 2);
    expect(s.calls.last.data, {
      'topic': 'annual',
      'date_from': '2025-01-01',
      'date_to': '2025-12-31',
    });
    expect(s.calls.last.path, endsWith('/preview'));
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'Узкий экран с крупным шрифтом не обрезает переходы к задачам и в банк',
    (t) async {
      final s = await _show(
        t,
        home: _tools,
        size: const Size(320, 568),
        scale: 1.75,
        grants: PermissionKey.financeKeys,
      );
      for (final item in ['Задачи', 'Банк и сверка', 'Настройки закупок']) {
        await t.ensureVisible(find.text(item));
        await t.pumpAndSettle();
        expect(find.text(item).hitTestable(), findsOneWidget);
      }
      expect(s.calls, isEmpty);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('РСО без УК не может открыть обзор даже по маршруту', (t) async {
    final s = await _show(
      t,
      home: const Scaffold(),
      function: OrganizationFunction.rso,
    );
    Navigator.of(t.element(find.byType(Scaffold))).pushNamed(
      '/finance/insights',
      arguments: const FinanceInsightRequest('overview'),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Раздел недоступен'), findsOneWidget);
    expect(s.calls, isEmpty);
  });
}
