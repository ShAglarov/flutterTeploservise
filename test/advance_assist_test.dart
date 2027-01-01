import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/assist.dart';
import 'package:teploservice_flutter/finance/advances/assist_links.dart';
import 'package:teploservice_flutter/finance/advances/assist_navigation.dart';
import 'package:teploservice_flutter/finance/advances/assist_spotlight.dart';
import 'package:teploservice_flutter/finance/advances/hub.dart';
import 'package:teploservice_flutter/finance/destinations.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_home.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/screens/settings/settings_catalog.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

class _Local {
  final dio = Dio();
  late final api = AdvanceApi(dio);
  final requests = <RequestOptions>[];
  final opened = <int>[];
  int org = 7;
  List<String> rights = ['advance.buy'];
  bool offline = false;
  Completer<void>? delay;

  Map<String, dynamic> get context => {
    'organization_id': org,
    'user_id': 9,
    'rights': rights,
    'today': '2026-09-10',
  };

  _Local() {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) async {
          requests.add(request);
          if (request.path == advancePath && request.method == 'GET') {
            return handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'context': context,
                  'purchases': <Map<String, dynamic>>[],
                },
              ),
            );
          }
          if (request.path == '$advancePath/16' && request.method == 'GET') {
            return handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'id': 16,
                  'status': 'approved',
                  'version': 2,
                  'buyer_id': 9,
                  'author_id': 9,
                  'data': {'purpose': 'Освещение', 'total_cents': 120000},
                  'state': {'number': 'ЗП-2026-000016'},
                },
              ),
            );
          }
          if (request.path != '$advancePath/assist/query' ||
              request.method != 'POST') {
            fail('Unexpected financial operation ${request.path}');
          }
          if (offline) {
            return handler.reject(
              DioException(
                requestOptions: request,
                message: 'SECRET',
                type: DioExceptionType.connectionError,
              ),
            );
          }
          if (delay != null) await delay!.future;
          handler.resolve(
            Response(
              requestOptions: request,
              data: {
                'organization_id': org,
                'organization': 'РСО Тепло',
                'period': 'На 10.09.2026',
                'source': 'Журнал',
                'text': 'Остаток под отчётом — 80,01 ₽.',
                'total': 1,
                'items': [
                  {
                    'title': 'Заявка № 16',
                    'hint': 'Срок 09.09.2026',
                    'purchase_id': 16,
                  },
                ],
              },
            ),
          );
        },
      ),
    );
    addTearDown(api.close);
  }

  AdvanceScope scope({bool card = false}) => AdvanceScope(
    contextData: context,
    api: api,
    purchase: card ? {'id': 16, 'buyer_id': 9, 'version': 1} : null,
    refresh: () async {},
    open: (id) async => opened.add(id),
    command: (_, _, {purchaseId, version, requestId}) =>
        fail('Unexpected command'),
    upload: (_) => fail('Unexpected upload'),
  );
}

Future<void> _show(
  WidgetTester tester,
  _Local server, {
  bool card = false,
}) async {
  tester.view.physicalSize = const Size(320, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.7)),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: AssistSection(scope: server.scope(card: card)),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<ProviderContainer> _finance(
  WidgetTester tester,
  _Local server, {
  OrganizationFunction mode = OrganizationFunction.rso,
  Widget home = const Scaffold(),
}) async {
  final finance = FinanceApi(server.dio);
  addTearDown(finance.close);
  final container = ProviderContainer(
    overrides: [
      currentOrganizationProvider.overrideWithBuild((_, _) => 7),
      currentOrganizationFunctionProvider.overrideWithBuild((_, _) => mode),
      permissionStateProvider.overrideWithBuild(
        (_, _) => PermissionSnapshot(
          isLoaded: true,
          permissions: {
            'finance.read': true,
            for (final key in server.rights) key: true,
          },
        ),
      ),
      financeApiProvider.overrideWithValue(finance),
      advanceApiProvider.overrideWithValue(server.api),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(onGenerateRoute: financeRoute, home: home),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  test('№118 Оба поиска ведут в разрешённые разделы по всем синонимам', () {
    final group = advanceSearchGroup({
      'advance.buy',
      'advance.approve',
      'advance.records',
      'advance.account',
      'advance.cash',
      'advance.export',
    })!;
    final categories = [
      SettingsCategory(
        id: 'documents',
        title: 'Документы и оплаты',
        shortSummary: '',
        introDescription: '',
        icon: Icons.receipt_long,
        color: Colors.indigo,
        groupIndex: 0,
        subgroups: [group],
      ),
    ];
    expect(group.visibleEntries.map((e) => e.title), [
      advanceTitle,
      'Документы организации',
    ]);
    for (final term in [
      'под отчет',
      'подотчёт',
      'взять деньги',
      'хознужды',
      'лампочки',
      'служебка',
      'приказ',
      'АО-1',
      'авансовый',
      'ПКО',
      'РКО',
      'возврат',
      'акты',
      'письма',
      'архив',
      'выгрузка',
      'Pulse AI',
    ]) {
      final result = searchSettingsCatalog(categories, term);
      expect(result, isNotEmpty, reason: term);
      for (final match in result) {
        expect(match.entry.routeName, startsWith(advancePath));
        expect(match.entry.navigation, isNotNull);
        expect(match.entry.onTap, isNull);
      }
    }
    expect(advanceSearchGroup({}), isNull);
    final buyer = advanceSearchGroup({'advance.buy'})!;
    expect(buyer.entries.map((e) => e.id), isNot(contains('advance_export')));
    expect(buyer.entries.map((e) => e.id), isNot(contains('advance_records')));
    expect(buyer.entries.map((e) => e.id), isNot(contains('advance_issue')));
    expect(canUseAssist({'advance.export'}), isFalse);
  });

  test(
    '№118 РСО получает права с сервера, отвергает другую организацию и отзыв',
    () async {
      final server = _Local();
      final container = ProviderContainer(
        overrides: [
          currentOrganizationProvider.overrideWithBuild((_, _) => 7),
          currentOrganizationFunctionProvider.overrideWithBuild(
            (_, _) => OrganizationFunction.rso,
          ),
          permissionStateProvider.overrideWithBuild(
            (_, _) => const PermissionSnapshot(
              isLoaded: true,
              isAdmin: true,
              permissions: {'finance.read': true, 'advance.export': true},
            ),
          ),
          advanceApiProvider.overrideWithValue(server.api),
        ],
      );
      addTearDown(container.dispose);
      expect(await container.read(advanceMenuProvider.future), {'advance.buy'});
      expect(server.requests.single.queryParameters, {'context_only': true});
      server.org = 8;
      expect(await container.refresh(advanceMenuProvider.future), isEmpty);
      server.org = 7;
      server.rights = [];
      expect(await container.refresh(advanceMenuProvider.future), isEmpty);
    },
  );

  testWidgets('№119 Смета, источник и переход на узком экране без проводки', (
    tester,
  ) async {
    final server = _Local();
    await _show(tester, server, card: true);
    expect(find.text('Проект письма'), findsNothing);
    await _tap(tester, 'Сравнить суммы');
    expect(server.requests.single.data, {
      'mode': 'variance',
      'purchase_id': 16,
      'limit': 10,
      'offset': 0,
    });
    expect(find.textContaining('РСО Тепло · На 10.09.2026'), findsOneWidget);
    expect(find.textContaining('80,01 ₽'), findsOneWidget);
    expect(find.text('Источник — Журнал'), findsOneWidget);
    await _tap(tester, 'Заявка № 16');
    expect(server.opened, [16]);
    expect(server.requests, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '№119 Нет сети и смена подсказки сохраняют ввод без автоотправки',
    (tester) async {
      final server = _Local()..offline = true;
      await _show(tester, server);
      const draft = 'Замена четырёх ламп';
      await tester.enterText(find.byType(TextField), draft);
      await _tap(tester, 'Подготовить записку');
      expect(find.textContaining('Проверьте сеть'), findsOneWidget);
      expect(find.textContaining('SECRET'), findsNothing);
      expect(find.text(draft), findsOneWidget);
      server.offline = false;
      await _tap(tester, 'Просроченные отчёты');
      await _tap(tester, 'Служебная записка');
      expect(find.text(draft), findsOneWidget);
      expect(server.requests, hasLength(1));
      expect(server.requests.single.queryParameters, isEmpty);
      expect(server.requests.single.data['text'], draft);
      expect(server.requests.single.extra['offline_no_store'], isTrue);
      await _tap(tester, 'Подготовить записку');
      expect(server.requests, hasLength(2));
      expect(find.text('Проект для проверки'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('№119 Старый ответ не попадает в другой режим или организацию', (
    tester,
  ) async {
    final server = _Local()..delay = Completer<void>();
    await _show(tester, server, card: true);
    final button = find.text('Сравнить суммы');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump(const Duration(milliseconds: 300));
    final other = find.text('Похожие заявки');
    await tester.ensureVisible(other);
    await tester.tap(other);
    server.delay!.complete();
    await tester.pumpAndSettle();
    expect(server.requests, hasLength(1));
    expect(find.textContaining('80,01 ₽'), findsNothing);
    server.org = 8;
    await _tap(tester, 'Найти похожие заявки');
    expect(find.textContaining('80,01 ₽'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '№119 Spotlight передаёт только ярлыки и проверяет роль при открытии',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      const channel = MethodChannel('pulse/advance_search');
      final messenger = tester.binding.defaultBinaryMessenger;
      final published = <List>[];
      final routes = <String?>[];
      var target = 'advance_assist';
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'replace') published.add(call.arguments as List);
        if (call.method == 'take') return target;
        return null;
      });
      try {
        final server = _Local();
        Future<void> start() async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                currentOrganizationProvider.overrideWithBuild((_, _) => 7),
                permissionStateProvider.overrideWithBuild(
                  (_, _) => const PermissionSnapshot(
                    isLoaded: true,
                    permissions: {'advance.buy': true},
                  ),
                ),
                advanceApiProvider.overrideWithValue(server.api),
              ],
              child: MaterialApp(
                home: const Scaffold(body: AdvanceSpotlight()),
                onGenerateRoute: (settings) {
                  routes.add(settings.name);
                  return MaterialPageRoute<void>(
                    builder: (_) => const Scaffold(),
                  );
                },
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        await start();
        expect(routes, [advanceAssistantPath]);
        expect(published.last, isNotEmpty);
        for (final row in published.last.cast<Map>()) {
          expect(row.keys, unorderedEquals(['key', 'title', 'keywords']));
          expect(row['key'], isNot('advance_export'));
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        expect(published.last, isEmpty);
        target = 'advance_export';
        await start();
        expect(routes, [advanceAssistantPath]);
        await tester.pumpWidget(const SizedBox());
      } finally {
        messenger.setMockMethodCallHandler(channel, null);
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  test(
    '№119 Маршруты задач, инцидента и документов разбираются без команд',
    () {
      AdvanceTarget? parse(String suffix, [Object? arguments]) =>
          AdvanceTarget.parse(
            RouteSettings(name: '$advancePath$suffix', arguments: arguments),
          );
      final task = parse('/55', {'section': 'expense'});
      expect(task?.ids['purchase_id'], 55);
      expect(task?.section, 'expense');
      expect(parse('', {'incident_id': 8})?.ids['incident_id'], 8);
      expect(parse('?section=records&record_id=67&work_id=2')?.ids, {
        'work_id': 2,
        'record_id': 67,
      });
      expect(
        parse('', {'section': 'forms', 'purchase_id': 9})?.ids['purchase_id'],
        9,
      );
      expect(parse('/10', {'purchase_id': 9}), isNull);
      expect(parse('', {'incident_id': true}), isNull);
      for (final broken in [
        '/0',
        '/-1',
        '/2147483648',
        '/3/command',
        '/../2',
        '?section=expense&section=cash',
        '?section=cash.execute',
        '?action=cash.issue',
        '?record_id=9',
        '/2?purchase_id=2',
        '/2#cash',
      ]) {
        expect(parse(broken), isNull, reason: broken);
      }
    },
  );

  testWidgets(
    '№118 РСО открывает подотчёт из финансов, прямой вход в журнал УК закрыт',
    (tester) async {
      final server = _Local();
      final container = await _finance(
        tester,
        server,
        home: const FinanceHome(),
      );
      expect(find.byType(AdvanceHub), findsOneWidget);
      expect(server.requests.every((r) => r.path == advancePath), isTrue);
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.pushNamed('/finance/journal');
      await tester.pumpAndSettle();
      expect(find.textContaining('Раздел недоступен'), findsOneWidget);
      nav.pop();
      await tester.pumpAndSettle();
      container.read(currentOrganizationProvider.notifier).set(8);
      await tester.pumpAndSettle();
      expect(find.byType(AdvanceHub), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('№118 УК открывает тот же подотчёт из нижней навигации', (
    tester,
  ) async {
    final server = _Local();
    await _finance(
      tester,
      server,
      mode: OrganizationFunction.uk,
      home: const FinanceHome(initial: MoneyPage.tools),
    );
    expect(server.requests, isEmpty);
    await tester.tap(find.byTooltip(advanceTitle));
    await tester.pumpAndSettle();
    expect(find.byType(AdvanceHub), findsOneWidget);
    expect(server.requests.every((r) => r.path == advancePath), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('№119 Глубокая ссылка повторно проверяет карточку и сеанс РСО', (
    tester,
  ) async {
    final server = _Local();
    final container = await _finance(tester, server);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.pushNamed('$advancePath/16?section=assist&organization_id=8');
    await tester.pumpAndSettle();
    expect(server.requests, isEmpty);
    expect(find.textContaining('Сеанс изменился'), findsOneWidget);
    nav.pop();
    await tester.pumpAndSettle();
    nav.pushNamed('$advancePath/16?section=assist&organization_id=7');
    await tester.pumpAndSettle();
    expect(server.requests.map((r) => r.path), [
      advancePath,
      '$advancePath/16',
    ]);
    expect(find.byType(AssistSection), findsOneWidget);
    expect(find.textContaining('ЗП-2026-000016'), findsWidgets);
    container.read(currentOrganizationProvider.notifier).set(9);
    await tester.pumpAndSettle();
    expect(find.byType(AssistSection), findsNothing);
    expect(find.textContaining('ЗП-2026-000016'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '№119 Сотрудник, дом или смена сохраняют контекст при выборе заявки',
    (tester) async {
      final server = _Local()..rights = ['advance.account'];
      await _finance(tester, server);
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      for (final name in ['buyer_id', 'shift_id', 'house_id']) {
        nav.pushNamed(advancePath, arguments: {name: 23});
        await tester.pumpAndSettle();
        expect(server.requests.last.data[name], 23);
        expect(find.text('Заявка № 16'), findsOneWidget);
        nav.pop();
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    },
  );
}
