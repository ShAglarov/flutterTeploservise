import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/screens/account_details_screen.dart';
import 'package:teploservice_flutter/widgets/select_with_custom_input.dart';

const premisesGroups = {
  'Жилое помещение': 'living_info',
  'Нежилое помещение': 'nonliving_info',
};

/// Проверяем реальные запросы экрана ГИС на всех путях входа в ЛС.
class PremisesApi {
  PremisesApi(this.type);
  final String type;
  final requests = <RequestOptions>[];
  final details = <String, dynamic>{};
  bool cacheMiss = false;
  bool roomsUnavailable = false;
  Future<void>? waitForAccount;

  Map<String, dynamic> get account => {
    'id': 42,
    'account_number': '007',
    'created_at': '2026-01-01',
    'gis_premises_type': type,
    ...details,
  };

  Iterable<RequestOptions> get params =>
      requests.where((r) => r.path == '/gis/details/params');

  Iterable<RequestOptions> get lookups =>
      requests.where((r) => r.path.startsWith('/accounts/'));

  void attach(Dio dio) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, handler) async {
          if (!r.path.startsWith('/gis/details/') &&
              !RegExp(r'^/accounts/-?\d+$').hasMatch(r.path)) {
            handler.next(r);
            return;
          }
          requests.add(r);
          if (r.path == '/accounts/42') await waitForAccount;
          if ((cacheMiss && r.path == '/accounts/42') ||
              (roomsUnavailable && r.path == '/gis/details/rooms')) {
            handler.reject(
              DioException(
                requestOptions: r,
                type: DioExceptionType.connectionError,
              ),
            );
            return;
          }
          final data = switch (r.path) {
            '/accounts/42' => account,
            '/gis/details/catalog' => {
              'groups': [
                for (final key in premisesGroups.values)
                  {
                    'key': key,
                    'owner_type': 'premises',
                    'title': 'Помещение',
                    'params': [
                      {'name': 'Описание'},
                    ],
                  },
              ],
            },
            '/gis/details/params' when r.method == 'PUT' => {
              'params': r.data['params'],
            },
            _ => [],
          };
          handler.resolve(
            Response(requestOptions: r, statusCode: 200, data: data),
          );
        },
      ),
    );
  }

  Future<void> checkGroup(WidgetTester t, {required int reads}) async {
    expect(find.byType(AccountDetailsScreen), findsOneWidget);
    expect(params, isEmpty);
    await tapPremises(t, find.text('Расширенные сведения'));
    expect(lookups.map((r) => r.path), List.filled(reads, '/accounts/42'));
    final target = {
      'owner_id': 42,
      'owner_type': 'premises',
      'group_key': premisesGroups[type],
    };
    expect(params.single.method, 'GET');
    expect(params.single.queryParameters, target);
    await tapPremises(t, find.text('Прочее'));
    final input = find.descendant(
      of: find.byType(GisValueField),
      matching: find.byType(TextFormField),
    );
    await t.enterText(input, 'Помещение 7');
    await t.pumpAndSettle();
    await tapPremises(t, find.byType(FloatingActionButton));
    expect(params.map((r) => r.method), ['GET', 'PUT']);
    expect(params.last.data, {
      ...target,
      'params': [
        {'param_name': 'Описание', 'value': 'Помещение 7'},
      ],
    });
    expect(t.takeException(), isNull);
  }
}

Future<void> tapPremises(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}
