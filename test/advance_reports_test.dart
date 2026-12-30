import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/reports.dart';
import 'package:teploservice_flutter/finance/finance_api.dart' show formatMoney;

typedef _Json = Map<String, dynamic>;

class _Api extends AdvanceApi {
  _Api() : super(Dio());
  final requests = <_Json>[];
  final downloads = <_Json>[];
  int filterCalls = 0;
  bool revoked = false;
  bool invalid = false;
  Completer<void>? wait;

  @override
  Future<dynamic> get(String path, {_Json? query}) async {
    if (path == '/reports/filters') {
      filterCalls++;
      return <String, dynamic>{
        'registers': {
          'balances': 'Открытые авансы на дату',
          'requests': 'Заявки и решения',
        },
        'basis': {'movement': 'По датам реестров', 'issue': 'По выдаче'},
        'people': [
          <String, dynamic>{'id': 12, 'name': 'Мастер'},
        ],
        'houses': <_Json>[],
        'departments': ['Сервис'],
        'statuses': {'approved': 'Согласована'},
        'today': '2025-01-06',
        'can_export': true,
      };
    }
    expect(path, '/reports/table');
    requests.add(query!);
    if (wait != null) await wait!.future;
    if (invalid) {
      throw const AdvanceException(
        'Состав реестра изменился.',
        statusCode: 409,
      );
    }
    final first = query['offset'] == 0;
    final totals = <String, dynamic>{
      'due_to_org_cents': 120000,
      'due_to_employee_cents': 3000,
    };
    return <String, dynamic>{
      'organization': 'УК Лес',
      'period': 'На 31.12.2024',
      'selection': 'По датам реестров',
      'offset': query['offset'],
      'fingerprint': 'verified',
      'registers': [
        <String, dynamic>{
          'key': 'balances',
          'name': 'Открытые авансы на дату',
          'count': 21,
          'total_count': 26,
          'columns': [
            <String, dynamic>{
              'key': 'due_to_org_cents',
              'label': 'К возврату',
              'kind': 'money',
            },
            <String, dynamic>{
              'key': 'due_to_employee_cents',
              'label': 'К возмещению',
              'kind': 'money',
            },
            <String, dynamic>{'key': 'due', 'label': 'Срок', 'kind': 'date'},
          ],
          'total': totals,
          'filtered': totals,
          'rows': [
            <String, dynamic>{
              ...totals,
              'purchase_id': 5,
              'number': first ? '00001' : '00021',
              'due': '2025-01-03',
              'buyer': 'Техник',
            },
          ],
          'groups': [
            <String, dynamic>{
              ...totals,
              'scope': 'Подразделение',
              'name': 'Участок',
            },
          ],
        },
      ],
    };
  }

  @override
  Future<void> save(String path, String filename, {_Json? query}) async {
    expect(path, '/reports/xlsx');
    expect(filename.endsWith('.xlsx'), isTrue);
    if (revoked) throw const AdvanceException('Нет права', statusCode: 403);
    downloads.add(query!);
  }
}

Widget _screen(
  _Api api, {
  bool export = true,
  bool account = true,
  int? id,
  ValueChanged<int>? open,
}) {
  final scope = AdvanceScope(
    api: api,
    contextData: {
      'today': '2025-01-06',
      'organization_id': 7,
      'user_id': 1,
      'rights': [if (export) 'advance.export', if (account) 'advance.account'],
    },
    purchase: id == null ? null : {'id': id, 'version': 3},
    open: (v) async => open?.call(v),
    refresh: () async {},
    upload: (_) async => null,
    command: (_, _, {requestId, purchaseId, version}) async =>
        throw StateError('Чтение не изменяет данные'),
  );
  return MaterialApp(
    theme: ThemeData.dark(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(1.55)),
      child: child!,
    ),
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: ReportsSection(scope: scope),
      ),
    ),
  );
}

Future<void> _tap(WidgetTester t, String label) async {
  final f = find.text(label).first;
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    '№114 Реестр, итоги, фильтр и Excel всех строк при крупном шрифте',
    (t) async {
      final api = _Api();
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 800);
      addTearDown(t.view.reset);
      await t.pumpWidget(_screen(api));
      await t.pumpAndSettle();
      expect(find.text('Строк по отбору — 21 из 26'), findsOneWidget);
      expect(find.text(formatMoney(120000)), findsOneWidget);
      expect(find.text(formatMoney(3000)), findsOneWidget);
      await _tap(t, 'Отборы');
      await _tap(t, 'Получатель');
      await _tap(t, 'Мастер');
      expect(find.text('Строк по отбору — 21 из 26'), findsNothing);
      await _tap(t, 'Скачать Excel');
      expect(api.downloads, isEmpty);
      await _tap(t, 'Показать');
      expect(api.requests.last['buyer_id'], 12);
      await _tap(t, 'Далее');
      expect(api.requests.last['offset'], 20);
      expect(api.requests.last['fingerprint'], 'verified');
      await _tap(t, 'Скачать Excel');
      expect(api.downloads.single['offset'], 0);
      expect(api.downloads.single['fingerprint'], 'verified');
      expect(api.downloads.single['buyer_id'], 12);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('№114 Экспорт без доступа к источнику и отзыв прав', (t) async {
    final api = _Api();
    await t.pumpWidget(_screen(api, account: false));
    await t.pumpAndSettle();
    expect(api.filterCalls, 0);
    await t.pumpWidget(_screen(api, export: false));
    await t.pumpAndSettle();
    expect(find.text('Скачать Excel'), findsNothing);
    expect(find.text('00001 · Техник'), findsOneWidget);
    await t.pumpWidget(_screen(api));
    await t.pumpAndSettle();
    api.revoked = true;
    await _tap(t, 'Скачать Excel');
    expect(find.text('00001 · Техник'), findsNothing);
    expect(find.textContaining('Доступ изменился'), findsOneWidget);
    expect(api.downloads, isEmpty);
  });

  testWidgets('№117 Срез на дату, открытие заявки и защита версии', (t) async {
    final api = _Api();
    int? opened;
    await t.pumpWidget(_screen(api, open: (v) => opened = v));
    await t.pumpAndSettle();
    expect(api.requests.single['from_date'], '2025-01-01');
    expect(api.requests.single['to_date'], '2025-01-06');
    await _tap(t, 'На конец прошлого года');
    await _tap(t, 'Показать');
    expect(api.requests.last['from_date'], '2024-01-01');
    expect(api.requests.last['to_date'], '2024-12-31');
    await _tap(t, '00001 · Техник');
    expect(find.text('03.01.2025'), findsOneWidget);
    await _tap(t, 'Открыть заявку');
    expect(opened, 5);
    await _tap(t, 'По сотрудникам и подразделениям');
    expect(find.text('Подразделение · Участок'), findsOneWidget);
    api.invalid = true;
    await _tap(t, 'Далее');
    expect(find.textContaining('Состав реестра изменился'), findsOneWidget);
    expect(find.text('00001 · Техник'), findsNothing);
    await t.pumpWidget(_screen(api, id: 5));
    await t.pumpAndSettle();
    expect(api.requests.last['purchase_id'], 5);
    expect(api.requests.last.containsKey('from_date'), isFalse);
  });

  testWidgets('№114 Запоздалый результат не остаётся в другой организации', (
    t,
  ) async {
    final first = _Api()..wait = Completer<void>();
    await t.pumpWidget(_screen(first));
    await t.pump();
    expect(first.requests, hasLength(1));
    await t.pumpWidget(_screen(_Api(), account: false));
    first.wait!.complete();
    await t.pumpAndSettle();
    expect(find.text('УК Лес'), findsNothing);
    expect(find.text('Скачать Excel'), findsNothing);
  });
}
