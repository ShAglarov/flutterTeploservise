import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/providers/meter_providers.dart';
import 'package:teploservice_flutter/services/meter_service.dart';
import 'package:teploservice_flutter/widgets/meters/meter_form_sheet.dart';

typedef _Rows = List<Map<String, dynamic>>;

class _Directory extends MeterService {
  _Directory() : super(Dio());
  final homes = <Completer<_Rows>>[];
  final accounts = <int, Completer<_Rows>>{};

  @override
  Future<_Rows> pickerLocations(Iterable<int> ids, {bool bulk = false}) {
    homes.add(Completer<_Rows>());
    return homes.last.future;
  }

  @override
  Future<_Rows> listLocationAccounts(int locationId) {
    final request = Completer<_Rows>();
    accounts[locationId] = request;
    return request.future;
  }
}

Future<_Directory> _open(WidgetTester tester, {int? id}) async {
  tester.view.physicalSize = const Size(390, 950);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final service = _Directory();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [meterServiceProvider.overrideWithValue(service)],
      child: MaterialApp(
        home: Scaffold(body: MeterFormSheet(defaultLocationId: id)),
      ),
    ),
  );
  await tester.pump();
  return service;
}

bool _enabled(WidgetTester tester) => tester
    .widget<TextButton>(
      find.ancestor(
        of: find.text('Выбрать Л/С'),
        matching: find.byWidgetPredicate((w) => w is TextButton),
      ),
    )
    .enabled;

const _home = {'id': 1, 'name': 'Учебный дом'};
const _account = {'id': 7, 'account_number': '700'};

void main() {
  testWidgets('Пока нет справочника или выбора дома, подбор ЛС недоступен', (
    tester,
  ) async {
    final service = await _open(tester);
    expect(_enabled(tester), isFalse);
    expect(find.text('Загружаем дома…'), findsOneWidget);
    service.homes.single.complete([
      _home,
      {'id': 2, 'name': 'Б'},
    ]);
    await tester.pumpAndSettle();
    expect(_enabled(tester), isFalse);
    expect(find.text('Сначала выберите дом.'), findsOneWidget);
    expect(service.accounts, isEmpty);
  });

  testWidgets('Ошибки загрузки и отсутствие данных различаются, есть повтор', (
    tester,
  ) async {
    final service = await _open(tester);
    service.homes.single.completeError(Exception('private'));
    await tester.pumpAndSettle();
    expect(find.textContaining('private'), findsNothing);
    expect(find.text('Не удалось загрузить дома.'), findsOneWidget);
    await tester.tap(find.text('Повторить'));
    await tester.pump();
    service.homes.last.complete([]);
    await tester.pumpAndSettle();
    expect(find.text('Нет доступных домов.'), findsOneWidget);
    await tester.tap(find.text('Обновить список'));
    await tester.pump();
    service.homes.last.complete([_home]);
    await tester.pumpAndSettle();
    expect(_enabled(tester), isFalse);
    expect(find.text('Загружаем лицевые счета…'), findsOneWidget);
    service.accounts[1]!.completeError(Exception('private'));
    await tester.pumpAndSettle();
    expect(find.text('Не удалось загрузить лицевые счета.'), findsOneWidget);
    await tester.tap(find.text('Повторить'));
    await tester.pump();
    service.accounts[1]!.complete([]);
    await tester.pumpAndSettle();
    expect(
      find.text('В этом доме нет доступных лицевых счетов.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Обновить список'));
    await tester.pump();
    service.accounts[1]!.complete([_account]);
    await tester.pumpAndSettle();
    expect(_enabled(tester), isTrue);
    await tester.tap(find.text('Выбрать Л/С'));
    await tester.pumpAndSettle();
    expect(find.text('Л/С 700'), findsOneWidget);
  });

  testWidgets('Запоздалая ошибка прежнего дома не блокирует новый ЛС', (
    tester,
  ) async {
    final service = await _open(tester, id: 1);
    service.homes.single.complete([
      _home,
      {'id': 2, 'name': 'Б'},
    ]);
    await tester.pumpAndSettle();
    expect(_enabled(tester), isFalse);
    await tester.tap(find.byKey(const Key('meter_form_location_dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Б').last);
    await tester.pumpAndSettle();
    service.accounts[2]!.complete([_account]);
    await tester.pumpAndSettle();
    expect(_enabled(tester), isTrue);
    service.accounts[1]!.completeError(Exception('late'));
    await tester.pumpAndSettle();
    expect(_enabled(tester), isTrue);
    expect(find.textContaining('Не удалось'), findsNothing);
    await tester.tap(find.text('Выбрать Л/С'));
    await tester.pumpAndSettle();
    expect(find.text('Л/С 700'), findsOneWidget);
  });
}
