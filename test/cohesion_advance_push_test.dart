import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/form_status.dart';
import 'package:teploservice_flutter/finance/advances/hub.dart';
import 'package:teploservice_flutter/finance/advances/tasks_push.dart';
import 'package:teploservice_flutter/finance/finance_home.dart';
import 'package:teploservice_flutter/services/notification_routes.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

class _Api extends AdvanceApi {
  _Api() : super(Dio());

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path == '') {
      return {
        'context': {
          'organization_id': 3,
          'user_id': 17,
          'rights': ['advance.cash'],
          'today': '2026-12-30',
        },
        'purchases': [],
      };
    }
    return {
      'id': int.parse(path.substring(1)),
      'version': 4,
      'buyer_id': 5,
      'author_id': 5,
      'status': 'approved',
      'account_id': 30,
      'limit_cents': 120000,
      'panels': {
        'cash': {
          'accounts': [
            {
              'account_id': 30,
              'name': 'Учебная касса',
              'shift_status': 'mine',
              'available_cents': 120000,
              'policy': {'mode': 'external'},
            },
          ],
          'issue_cents': 120000,
        },
      },
      'state': {
        'method': 'cash',
        'ready': true,
        'issued_cents': 0,
        'reserved_cents': 120000,
      },
    };
  }
}

class _App {
  final key = GlobalKey<NavigatorState>();
  final routes = NotificationRoutes();
  NavigatorState get nav => key.currentState!;

  Future<void> start(WidgetTester tester) async {
    final api = _Api();
    addTearDown(api.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          advanceApiProvider.overrideWithValue(api),
          currentOrganizationProvider.overrideWithBuild((_, _) => 3),
        ],
        child: MaterialApp(
          navigatorKey: key,
          home: const Scaffold(body: Text('Карта')),
        ),
      ),
    );
  }

  Route<void> cash(int id) {
    final settings = advanceTaskRoute({'section': 'cash', 'purchase_id': id})!;
    final route = financeRoute(settings)! as Route<void>;
    unawaited(routes.open(nav, route, event: 'advance-$id'));
    return route;
  }

  Route<void> other() {
    final route = MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/another'),
      builder: (_) => const Scaffold(body: Text('Другое уведомление')),
    );
    unawaited(routes.open(nav, route));
    return route;
  }

  Future<void> edit(WidgetTester tester, String number) async {
    await tester.pumpAndSettle();
    final button = find.textContaining('Подготовить РКО');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    final field = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == 'Номер ордера',
    );
    await tester.ensureVisible(field);
    await tester.enterText(field, number);
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'РКО · повтор, другое уведомление и возврат к введённому номеру',
    (tester) async {
      final app = _App();
      await app.start(tester);
      final first = app.cash(9);
      await app.edit(tester, 'УК-781');
      expect((first.settings as AdvanceTaskSettings).hasUnfinishedForm, isTrue);
      expect(app.cash(9).isActive, isFalse);
      await tester.pumpAndSettle();
      expect(find.text('УК-781'), findsOneWidget);
      expect(find.byType(AdvanceHub, skipOffstage: false), findsOneWidget);
      app.other();
      await tester.pumpAndSettle();
      expect(first.isActive, isTrue);
      expect(find.text('Другое уведомление'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('УК-781'), findsOneWidget);
      expect(app.cash(9).isActive, isFalse);
      // Closing the actual inner form makes the route replaceable again.
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(
        (first.settings as AdvanceTaskSettings).hasUnfinishedForm,
        isFalse,
      );
      app.other();
      await tester.pumpAndSettle();
      expect(first.isActive, isFalse);
      app.nav.pop();
      await tester.pumpAndSettle();
      expect(find.text('Карта'), findsOneWidget);
    },
  );

  testWidgets('Два ордера · очищаем все маршруты и event_id при смене сеанса', (
    tester,
  ) async {
    final app = _App();
    await app.start(tester);
    final first = app.cash(9);
    await app.edit(tester, 'Первый');
    final second = app.cash(10);
    await app.edit(tester, 'Второй');
    expect(first.isActive, isTrue);
    expect(second.isCurrent, isTrue);
    expect(app.cash(9).isActive, isFalse);
    app.routes.reset();
    final fresh = app.cash(9);
    await tester.pumpAndSettle();
    expect(first.isActive, isFalse);
    expect(second.isActive, isFalse);
    expect(fresh.isCurrent, isTrue);
    expect(find.text('Первый', skipOffstage: false), findsNothing);
    expect(find.text('Второй', skipOffstage: false), findsNothing);
    expect(app.cash(9).isActive, isFalse);
  });

  testWidgets(
    'Без ввода прежняя страница заменяется, повтор текущей не дублируется',
    (tester) async {
      final app = _App();
      await app.start(tester);
      final first = app.cash(9);
      await app.edit(tester, '');
      app.other();
      await tester.pumpAndSettle();
      expect(first.isActive, isFalse);
      expect(app.other().isActive, isFalse);
      app.nav.pop();
      await tester.pumpAndSettle();
      expect(find.text('Карта'), findsOneWidget);
    },
  );
}
