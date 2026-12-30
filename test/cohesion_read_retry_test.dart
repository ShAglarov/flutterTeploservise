import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/account_form_screen.dart';
import 'package:teploservice_flutter/screens/subsidies_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/utils/error_message_mapper.dart';

import 'support/account_premises.dart';

void main() {
  const documents = '/payment-documents/by-account/42';
  const subsidies = '/subsidies/';
  late List<RequestOptions> requests;
  bool unavailable = true;

  Future<void> start(WidgetTester t, Widget page) async {
    SharedPreferences.setMockInitialValues({});
    requests = [];
    unavailable = true;
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, handler) {
          requests.add(r);
          if (unavailable && (r.path == documents || r.path == subsidies)) {
            handler.reject(
              DioException(
                requestOptions: r,
                type: DioExceptionType.connectionError,
                message: 'SocketException: https://example.invalid',
              ),
            );
            return;
          }
          final offset = r.queryParameters['skip'] ?? 0;
          final data = switch (r.path) {
            subsidies => {
              'items': [
                {
                  'resident': 'Житель $offset',
                  'id': 42 + (offset as int),
                  'account_number': '007',
                },
              ],
              'total': 2,
            },
            '/subsidies/sources' ||
            '/subsidies/statuses' ||
            '/subsidies/stats' => <String, dynamic>{},
            _ => <Map<String, dynamic>>[],
          };
          handler.resolve(
            Response(requestOptions: r, statusCode: 200, data: data),
          );
        },
      ),
    );
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(540, 920);
    addTearDown(t.view.reset);
    final scope = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        dioProvider.overrideWithValue(dio),
        isOfflineProvider.overrideWithValue(false),
        permissionStateProvider.overrideWithBuild(
          (_, _) => const PermissionSnapshot(
            isLoaded: true,
            permissions: {
              PermissionKey.accountRead: true,
              PermissionKey.accountUpdate: true,
            },
          ),
        ),
      ],
    );
    addTearDown(scope.dispose);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: scope,
        child: MaterialApp(home: page),
      ),
    );
    await t.pumpAndSettle();
  }

  void checkError() {
    expect(find.textContaining('DioException'), findsNothing);
    expect(find.textContaining('example.invalid'), findsNothing);
    expect(find.text(ErrorMessageMapper.noInternet), findsOneWidget);
    expect(requests.every((r) => r.method == 'GET'), isTrue);
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets(
    '3.08. Сбой и перестроение листа ЛС не повторяют чтение до нажатия',
    (t) async {
      final account = AccountResponse.fromJson(
        PremisesApi('Жилое помещение').account,
      );
      await start(t, AccountFormScreen(account: account, locationId: 1));
      final link = find.text('Платёжные документы');
      await t.scrollUntilVisible(
        link,
        490,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tap(t, link);
      checkError();
      t.view.physicalSize = const Size(920, 540);
      await t.pumpAndSettle();
      checkError();
      expect(requests.where((r) => r.path == documents), hasLength(1));
      unavailable = false;
      final beforeRetry = requests.length;
      await tap(t, find.text('Повторить загрузку'));
      expect(requests.skip(beforeRetry).map((r) => r.path), [documents]);
      expect(find.text('Платёжных документов нет'), findsOneWidget);
      expect(requests.where((r) => r.path == documents), hasLength(2));
      expect(requests.every((r) => r.method == 'GET'), isTrue);
    },
  );

  testWidgets(
    '3.08. Первая и следующая страницы субсидий повторяют только нужный GET',
    (t) async {
      await start(t, const SubsidiesScreen());
      checkError();
      unavailable = false;
      final beforeRetry = requests.length;
      await tap(t, find.text('Повторить'));
      expect(requests.skip(beforeRetry).map((r) => r.path), [subsidies]);
      expect(find.text('Житель 0'), findsOneWidget);
      unavailable = true;
      final more = find.byKey(const Key('subsidies_load_more_btn'));
      await tap(t, more);
      checkError();
      expect(find.text('Житель 0'), findsOneWidget);
      unavailable = false;
      final beforeMore = requests.length;
      await tap(t, more);
      expect(requests.skip(beforeMore).map((r) => r.path), [subsidies]);
      expect(find.text('Житель 1'), findsOneWidget);
      expect(find.text(ErrorMessageMapper.noInternet), findsNothing);
      expect(
        requests
            .where((r) => r.path == subsidies)
            .map((r) => r.queryParameters['skip']),
        [0, 0, 1, 1],
      );
      expect(requests.every((r) => r.method == 'GET'), isTrue);
    },
  );
}
