import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_calendar.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      'finance.read': true,
      'payroll.read': true,
      'purchase.read': true,
    },
  );
  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

class _Api extends FinanceApi {
  _Api() : super(Dio());
  final calls = <int>[];
  @override
  Future<dynamic> getFresh(String path, {Map<String, dynamic>? query}) async {
    expect(path, '/calendar');
    calls.add(query!['days']);
    return <String, dynamic>{
      'available_cents': 15350000,
      'closing_cents': -650000,
      'scenario_cents': 350000,
      'first_shortage': '2026-03-08',
      'through': calls.last == 7 ? '2026-03-08' : '2026-03-31',
      'preliminary': true,
      'limited': false,
      'unopened': 0,
      'balance_cents': 20350000,
      'restricted_cents': 3000000,
      'reserved_cents': 2000000,
      'incoming_cents': 1000000,
      'expenses_cents': 16000000,
      'overdue_incoming_cents': 0,
      'bank_checks': [
        <String, dynamic>{'name': 'Банк', 'missing_days': 1},
      ],
      'timeline': [
        <String, dynamic>{
          'day': '2026-03-08',
          'closing_cents': -650000,
          'scenario_cents': 350000,
          'items': [
            <String, dynamic>{
              'kind': 'rso',
              'title': 'Отопление',
              'source_id': 42,
              'due_on': '2026-03-08',
              'amount_cents': 12000000,
              'covered_cents': 0,
            },
          ],
        },
      ],
    };
  }
}

void main() {
  testWidgets(
    '№65 и №71. Горизонт и сценарий меняют только прогноз, отзыв права убирает данные',
    (tester) async {
      tester.view.physicalSize = const Size(340, 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _Api();
      final container = ProviderContainer(
        overrides: [
          financeApiProvider.overrideWithValue(api),
          permissionStateProvider.overrideWith(_Rights.new),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: FinanceCalendar()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(formatMoney(15350000)), findsOneWidget);
      expect(find.text(formatMoney(-650000)), findsOneWidget);
      expect(find.textContaining('Первая нехватка'), findsOneWidget);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(find.text(formatMoney(350000)), findsOneWidget);
      expect(api.calls, [7]);
      await tester.tap(find.text('30 дней'));
      await tester.pumpAndSettle();
      expect(api.calls, [7, 30]);
      expect(find.textContaining('31.03.2026'), findsOneWidget);
      (container.read(permissionStateProvider.notifier) as _Rights).revoke();
      await tester.pumpAndSettle();
      expect(find.text(formatMoney(350000)), findsNothing);
      expect(find.text('Нет доступа к прогнозу'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
