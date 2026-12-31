import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/offline_accounts.dart';
import 'package:teploservice_flutter/screens/account_form_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

import 'offline/fake_adapter.dart';

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {PermissionKey.accountCreate: true},
  );
}

class _Accounts extends Fake implements OfflineAccounts {}

Future<FakeAdapter> _open(WidgetTester t, {double scale = 1.0}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(320, 640);
  addTearDown(t.view.reset);
  final api = FakeAdapter()
    ..on(
      'GET',
      '/api/v1/gis/details/entrances',
      (_) => const FakeReply(200, []),
    )
    ..on(
      'POST',
      '/api/v1/accounts/',
      (r) => FakeReply(201, {
        ...r.data as Map<String, dynamic>,
        'id': 42,
        'created_at': '2026-01-01',
      }),
    );
  final dio = fakeDio(api);
  addTearDown(dio.close);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        isOfflineProvider.overrideWithValue(false),
        canEditOfflineProvider.overrideWithValue(false),
        offlineAccountsProvider.overrideWithValue(_Accounts()),
        permissionStateProvider.overrideWith(_Permissions.new),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const SizedBox.shrink(),
      ),
    ),
  );
  t
      .state<NavigatorState>(find.byType(Navigator))
      .push(
        MaterialPageRoute<bool>(
          builder: (_) => const AccountFormScreen(locationId: 7),
        ),
      );
  await t.pumpAndSettle();
  return api;
}

void main() {
  final save = find.text('Сохранить').first;
  final number = find.byType(TextField).first;
  final area = find
      .byWidgetPredicate(
        (w) => w is TextField && w.decoration?.suffixText == 'м²',
      )
      .first;
  const error = 'Для ЛС УО укажите общую площадь больше нуля';
  testWidgets(
    'Верхняя кнопка показывает скрытую площадь и сохраняет введённый номер',
    (t) async {
      final api = await _open(t, scale: 1.6);
      await t.enterText(number, '007');
      t.view.viewInsets = const FakeViewPadding(bottom: 220);
      await t.pumpAndSettle();
      expect(area.hitTestable(), findsNothing);
      await t.tap(save);
      await t.pumpAndSettle();
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      expect(find.text('Общая площадь *'), findsOneWidget);
      expect(area.hitTestable(), findsOneWidget);
      expect(t.widget<TextField>(area).focusNode!.hasFocus, isTrue);
      expect(t.widget<TextField>(number).controller!.text, '007');
      expect(t.getRect(find.text(error)).bottom, lessThanOrEqualTo(420));
      expect(
        t.getRect(find.text(error)).top,
        greaterThan(t.getRect(save).bottom),
      );
      expect(t.takeException(), isNull);
      await t.enterText(area, '48,5');
      await t.pumpAndSettle();
      expect(find.text(error), findsNothing);
      await t.tap(save);
      await t.pumpAndSettle();
      final body = api.requests.singleWhere((r) => r.method == 'POST').data;
      expect(body['account_number'], '007');
      expect(body['area'], 48.5);
      expect(find.byType(AccountFormScreen), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Кнопка внизу возвращает к первой ошибке, у ЛС РСО площадь необязательна',
    (t) async {
      final api = await _open(t);
      await t.ensureVisible(find.text('Создать счёт'));
      await t.pumpAndSettle();
      await t.tap(find.text('Создать счёт'));
      await t.pumpAndSettle();
      expect(find.text('Укажите номер счёта').hitTestable(), findsOneWidget);
      expect(t.widget<TextField>(number).focusNode!.hasFocus, isTrue);
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      await t.enterText(number, '010');
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Тип лицевого счёта'));
      await t.pumpAndSettle();
      await t.tap(find.text('Тип лицевого счёта'));
      await t.pumpAndSettle();
      await t.tap(find.text('ЛС РСО'));
      await t.pumpAndSettle();
      expect(find.text('Общая площадь *'), findsNothing);
      expect(find.text(error), findsNothing);
      await t.tap(save);
      await t.pumpAndSettle();
      final body = api.requests.singleWhere((r) => r.method == 'POST').data;
      expect(body['gis_account_type'], 'ЛС РСО');
      expect(body['area'], isNull);
      expect(t.takeException(), isNull);
    },
  );
}
