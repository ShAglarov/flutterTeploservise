import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/journal/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

class _ReadOnly extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: const {'finance.read': true},
  );
}

class _JournalApi extends FinanceApi {
  _JournalApi() : super(Dio());

  final queries = <Map<String, dynamic>>[];

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    expect(path, '/journal/entries');
    queries.add(query!);
    return {
      'today': '2027-01-01',
      'accounts': [],
      'items': [],
      'total': 0,
      'snapshot': 5,
      'totals': {
        'in_cents': 0,
        'out_cents': 0,
        'income_cents': 0,
        'expense_cents': 0,
        'refund_income_cents': 0,
        'refund_expense_cents': 0,
        'change_cents': 0,
      },
    };
  }
}

void main() {
  testWidgets(
    'Журнал объясняет возврат в другой смене и передаёт номер смены чека',
    (tester) async {
      tester.view.physicalSize = const Size(320, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _JournalApi();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            financeApiProvider.overrideWithValue(api),
            permissionStateProvider.overrideWith(_ReadOnly.new),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(1.7)),
              child: child!,
            ),
            home: const JournalScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final filters = find.text('Фильтры и поиск');
      await tester.ensureVisible(filters);
      await tester.tap(filters);
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('shift_id'));
      await tester.ensureVisible(field);
      expect(find.text('Связанная смена №'), findsOneWidget);
      final hint = find.textContaining('по смене приёма платежа');
      await tester.ensureVisible(hint);
      await tester.pumpAndSettle();
      expect(hint.hitTestable(), findsOneWidget);
      expect(find.textContaining('возвраты и исправления'), findsOneWidget);
      expect(find.textContaining('«Ещё» → «Смены и выдачи»'), findsOneWidget);
      await tester.ensureVisible(field);
      await tester.enterText(field, '17');
      await tester.tap(find.text('Применить'));
      await tester.pumpAndSettle();
      expect(api.queries.last['shift_id'], 17);
      expect(find.text('Связанная смена № 17'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
