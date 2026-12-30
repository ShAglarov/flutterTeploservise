import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_guide.dart';
import 'package:teploservice_flutter/finance/purchases/incident_block.dart';
import 'package:teploservice_flutter/finance/purchases/screens.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

import 'cohesion_finance_assertions.dart';

typedef _Json = Map<String, dynamic>;
const _today = '2026-03-19';

class _Api extends FinanceApi {
  _Api() : super(Dio());
  final rights = {
    'purchase.read': true,
    'purchase.create': true,
    'purchase.documents': true,
    'purchase.buy': true,
    'incident.read': true,
    'incident.update': true,
  };
  final _Json order = {
    'id': 42,
    'incident_id': 81,
    'title': 'Кабель двигателя лифта',
    'address': 'Улица Энергетиков, дом 18',
    'object_name': 'Лифт во втором подъезде',
    'author_name': 'Дежурный инженер',
    'revision': 1,
    'version': 3,
    'status': 'approved',
    'status_label': 'Поручено',
    'today': _today,
    'needed_on': _today,
    'document_today': _today,
    'supplier': 'Производитель',
    'limit_cents': 125000,
    'total_cents': 125000,
    'actions': <String>['buy'],
    'has_act': true,
    'decision': <String, dynamic>{
      'actor_name': 'Директор',
      'buyer_name': 'Инженер',
      'date': _today,
      'deadline': _today,
      'limit_cents': 125000,
      'revision': 1,
      'method': 'direct',
      'account_name': 'Касса участка',
    },
    'documents': <_Json>[],
    'upload_kinds': ['act', 'receipt'],
    'items': <_Json>[
      {
        'kind': 'item',
        'name': 'Кабель',
        'unit': 'м',
        'quantity_milli': 1000,
        'price_cents': 125000,
      },
    ],
  };
  int writes = 0;
  FinanceInsightRequest? request;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async =>
      switch (path) {
        '/context' => <String, dynamic>{
          'permissions': rights.keys.toList(),
          'today': _today,
        },
        '/purchases' => [order],
        '/purchases/42' => order,
        '/purchases/incident/81' => <String, dynamic>{
          'id': 81,
          'title': 'Ремонт лифта',
          'houses': <_Json>[
            {'id': 11, 'name': 'Дом 18'},
            {'id': 12, 'name': 'Дом 19'},
          ],
          'objects': [],
        },
        '/purchases/incidents/81/completion' => {
          'orders': [order],
          'blocked': false,
        },
        '/purchases/42/controllers' => <_Json>[
          {'id': 71, 'name': 'Николай Громов', 'position': 'Бухгалтер'},
        ],
        '/accounts' => <_Json>[
          {'id': 3, 'name': 'Касса участка', 'kind': 'cash', 'active': true},
        ],
        '/purchases/staff' => <_Json>[
          {'id': 12, 'name': 'Инженер по эксплуатации', 'can_buy': true},
        ],
        '/purchases/cash-purposes' => <_Json>[],
        _ => throw StateError(path),
      };

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    writes++;
    throw StateError(path);
  }
}

Future<void> _show(
  WidgetTester tester,
  _Api api, {
  Widget home = const PurchasesScreen(purchaseId: 42),
  bool dark = false,
  double scale = 1.8,
}) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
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
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: home,
        onGenerateRoute: (settings) {
          if (settings.name != FinanceInsightRequest.route) return null;
          api.request = settings.arguments as FinanceInsightRequest;
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) =>
                Scaffold(appBar: AppBar(), body: const Text('Анализ закупок')),
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _tap(WidgetTester tester, String text) async {
  final target = find.text(text);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('3.05 · согласование закупки на 320 px при 150%', (tester) async {
    final api = _Api();
    api.order.addAll({
      'status': 'submitted',
      'status_label': 'На согласовании',
      'actions': ['approve', 'return', 'reject'],
      'decision': <String, dynamic>{},
    });
    await _show(tester, api, scale: 1.5);
    await _tap(tester, 'К действиям');
    await expectWrappedAction(tester, 'Согласовать и поручить');
    expect(api.writes, 0);
  });

  testWidgets('Справка и Pulse AI открываются в очереди без потери поиска', (
    tester,
  ) async {
    final api = _Api();
    await _show(tester, api, home: const PurchasesScreen(), dark: true);
    await tester.enterText(find.byType(TextField), 'Кабель');
    await tester.pumpAndSettle();
    await _tap(tester, 'Как это работает');
    expect(find.textContaining('Переключатель «Куплено»'), findsOneWidget);
    await tester.tap(find.byTooltip('Закрыть подсказку'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Pulse AI');
    expect(api.request?.topic, 'purchases');
    expect(find.text('Анализ закупок'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Кабель'), findsOneWidget);
    expect(api.writes, 0);
  });

  testWidgets(
    'Нулевой результат поиска сбрасывается, скрытые действия недоступны',
    (tester) async {
      final api = _Api();
      api.rights.remove('purchase.read');
      api.rights.remove('purchase.create');
      await _show(tester, api, home: const PurchasesScreen(), scale: 1.55);
      expect(find.text('Pulse AI'), findsNothing);
      expect(find.text('Добавить закупку'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Водомер');
      await tester.pumpAndSettle();
      await _tap(tester, 'Сбросить фильтры');
      expect(find.text('Водомер'), findsNothing);
      expect(find.textContaining('Кабель двигателя'), findsOneWidget);
    },
  );

  testWidgets('Из карточки к покупке одним переходом, без списания', (
    tester,
  ) async {
    final api = _Api();
    await _show(tester, api, scale: 2);
    await _tap(tester, 'К покупке');
    expect(find.text('Куплено').hitTestable(), findsOneWidget);
    await _tap(tester, 'Куплено');
    expect(find.textContaining('цену одной единицы'), findsOneWidget);
    expect(find.text('Подтверждающий документ'), findsOneWidget);
    expect(
      tester
          .renderObject<RenderParagraph>(find.text('Подтверждающий документ'))
          .didExceedMaxLines,
      isFalse,
    );
    expect(api.writes, 0);
  });

  testWidgets('Документы на узком экране ведут к подписанному акту', (
    tester,
  ) async {
    final api = _Api();
    api.order.addAll({
      'has_act': false,
      'actions': <String>[],
      'can_build_act': true,
    });
    await _show(tester, api, dark: true);
    await _tap(tester, 'К подписанному акту');
    expect(find.text('Закрытые документы').hitTestable(), findsOneWidget);
    await _tap(tester, 'Загрузить документ');
    expect(find.textContaining('Пустая форма не подойдёт'), findsOneWidget);
    await _tap(tester, 'Подписанный акт');
    final receipt = find.text('Документ об оплате').last;
    await tester.ensureVisible(receipt);
    await tester.tap(receipt);
    await tester.pumpAndSettle();
    expect(find.textContaining('на чеке видны'), findsOneWidget);
    expect(api.writes, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Кнопка проверки сметы не согласует закупку', (tester) async {
    final api = _Api();
    api.order.addAll({
      'status': 'submitted',
      'status_label': 'На согласовании',
      'actions': ['approve', 'return', 'reject'],
      'decision': <String, dynamic>{},
    });
    await _show(tester, api, dark: true);
    await _tap(tester, 'Сверить смету');
    expect(find.textContaining('Смета ·').hitTestable(), findsOneWidget);
    await _tap(tester, 'К действиям');
    await _tap(tester, 'Согласовать и поручить');
    expect(find.textContaining('Сотрудник получит поручение'), findsOneWidget);
    expect(api.writes, 0);
  });

  testWidgets(
    'Для загруженного акта предлагается проверка с числом открытых файлов',
    (tester) async {
      final api = _Api();
      api.order.addAll({
        'actions': <String>[],
        'has_act': false,
        'documents': <_Json>[
          {
            'id': 7,
            'kind': 'act',
            'number': 'А-77',
            'dated_on': _today,
            'current': true,
            'actor_name': 'Инженер',
            'version': 2,
            'revision': 1,
            'reason': '',
            'pages': <_Json>[
              for (int i = 1; i <= 2; i++)
                {'mime': 'image/png', 'name': 'Лист $i.png', 'rotation': 0},
            ],
          },
        ],
      });
      await _show(tester, api);
      expect(find.textContaining('Откройте все файлы акта'), findsOneWidget);
      await _tap(tester, 'К подписанному акту');
      expect(find.text('Просмотрено файлов · 0 из 2'), findsOneWidget);
      final verify = find.widgetWithText(FilledButton, 'Проверить акт');
      expect(tester.widget<FilledButton>(verify).onPressed, isNull);
      expect(api.writes, 0);
    },
  );

  testWidgets('Выдача под отчёт объясняет сумму и документ до подтверждения', (
    tester,
  ) async {
    final api = _Api();
    api.order['actions'] = ['issue'];
    api.order['decision']['method'] = 'advance';
    await _show(tester, api);
    await _tap(tester, 'К выдаче');
    await _tap(tester, 'Выдать под отчёт');
    expect(find.textContaining('Лимит поручения'), findsOneWidget);
    expect(find.textContaining('расходным документом'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 275);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(TextFormField).last);
    expect(tester.takeException(), isNull);
    expect(api.writes, 0);
  });

  testWidgets('Открытие заявления сохраняет черновик до явной отправки', (
    tester,
  ) async {
    final api = _Api();
    api.order.addAll({
      'actions': ['submit', 'edit'],
      'status': 'draft',
      'status_label': 'Черновик',
      'preview': 'Заявление по инциденту',
      'decision': <String, dynamic>{},
      'recipient_name': 'Директор',
      'revision': 0,
    });
    await _show(tester, api);
    await _tap(tester, 'Проверить заявление');
    expect(find.text('Предпросмотр заявления').hitTestable(), findsOneWidget);
    await _tap(tester, 'К действиям');
    await _tap(tester, 'Отправить на согласование');
    expect(find.text('Получатель · Директор'), findsOneWidget);
    expect(api.writes, 0);
  });

  testWidgets(
    'Черновик для двух домов показывает сумму долей, доставка выделена отдельно',
    (tester) async {
      final api = _Api();
      await _show(
        tester,
        api,
        home: const PurchasesScreen(incidentId: 81, create: true),
      );
      await _tap(tester, 'Основной дом');
      await tester.tap(find.text('Дом 18').last);
      await tester.pumpAndSettle();
      await _tap(tester, 'Разделить расходы между домами');
      expect(
        tester
            .renderObject<RenderParagraph>(
              find.text('Предлагаемый источник оплаты'),
            )
            .didExceedMaxLines,
        isFalse,
      );
      await tester.enterText(find.byKey(const ValueKey('share-11')), '40');
      await tester.pumpAndSettle();
      expect(find.textContaining('Распределено 40%'), findsOneWidget);
      await _tap(tester, 'Добавить позицию');
      expect(find.textContaining('впишите название вручную'), findsOneWidget);
      await _tap(tester, 'Товар или услуга');
      await tester.tap(find.text('Дополнительные затраты').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Сумма прибавится'), findsOneWidget);
      expect(api.writes, 0);
    },
  );

  testWidgets(
    'Перед закрытием решения разделены, контроль требует явного подтверждения',
    (tester) async {
      final api = _Api();
      api.order.addAll({
        'actions': ['control', 'revoke'],
        'unresolved': true,
      });
      await _show(
        tester,
        api,
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () => reviewIncidentPurchases(context, ref, 81),
              child: const Text('Завершить работы'),
            ),
          ),
        ),
      );
      await _tap(tester, 'Завершить работы');
      final first = tester.getRect(
        find.widgetWithText(OutlinedButton, 'Передать на контроль'),
      );
      final second = tester.getRect(
        find.widgetWithText(OutlinedButton, 'Отозвать поручение'),
      );
      expect(first.bottom, lessThan(second.top));
      await _tap(tester, 'Передать на контроль');
      expect(find.text('Ответственный за контроль'), findsOneWidget);
      expect(
        tester
            .renderObject<RenderParagraph>(
              find.text('Ответственный за контроль'),
            )
            .didExceedMaxLines,
        isFalse,
      );
      expect(api.writes, 0);
    },
  );
}
