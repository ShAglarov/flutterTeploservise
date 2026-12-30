import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:teploservice_flutter/finance/advances/annual.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';

class _Client extends AdvanceApi {
  _Client() : super(Dio());
  final calls = <String>[];
  final downloads = <String>[];
  int org = 7;
  bool revoked = false;
  bool working = true;
  Completer<AdvanceJson>? pending;
  int balance = 120000;
  AdvanceJson report(int year, String day) => {
    'organization_id': org,
    'year': year,
    'as_of': day,
    'archive_access': true,
    'totals': {
      'issued_cents': 120000,
      'returned_cents': 0,
      'reimbursed_cents': 0,
      'accepted_cents': 0,
      'cash_out_cents': 120000,
      'cash_in_cents': 0,
      'opening_to_org_cents': 0,
      'opening_to_employee_cents': 0,
      'due_to_org_cents': balance,
      'due_to_employee_cents': 2000,
      'open_count': 1,
    },
    'rows': [
      {
        'purchase_id': 17,
        'number': '00017',
        'buyer_id': 5,
        'due': '2026-01-05',
        'overdue_days': 0,
        'open': true,
        'issues': [],
        'disputed_cents': 0,
        'balance_cents': balance,
        'due_to_org_cents': balance,
        'due_to_employee_cents': 0,
        'opening_cents': 0,
        'issued_cents': 120000,
        'returned_cents': 0,
        'reimbursed_cents': 0,
        'accepted_cents': 0,
        'documents': [
          {
            'number': '00009',
            'kind': 'order',
            'status': 'signed',
            'date': '2025-12-30',
          },
        ],
        'movements': [
          {
            'number': '0040',
            'kind': 'issue',
            'amount_cents': 120000,
            'date': '2025-12-31',
          },
        ],
      },
    ],
    'blockers': [],
  };

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    calls.add('$path ${query?['as_of']}');
    if (pending case final Completer<AdvanceJson> barrier) {
      pending = null;
      return barrier.future;
    }
    if (!working) throw const AdvanceException('Нет подключения к серверу');
    if (path == '/annual/statement') {
      return report(query!['year'], query['as_of']);
    }
    if (path == '/annual/archive') {
      return {
        'organization_id': org,
        'year': query!['year'],
        'versions': [
          {
            'id': 81,
            'version': 3,
            'as_of': '2026-06-03',
            'status': 'released',
            'created_at': '2026-06-04T10:00:00Z',
          },
        ],
      };
    }
    expect(path, '/annual/archive/81');
    return {
      ...report(2026, '2026-06-03'),
      'can_export': true,
      'bundle': {
        'id': 81,
        'version': 3,
        'actor_id': 6,
        'created_at': '2026-06-04T10:00:00Z',
        'status': 'released',
        'marks': ['signed'],
      },
    };
  }

  @override
  Future<void> save(
    String path,
    String filename, {
    Map<String, dynamic>? query,
  }) async {
    if (revoked) {
      throw const AdvanceException('Доступ отозван', statusCode: 403);
    }
    downloads.add('$path $filename');
  }
}

Widget _screen(
  _Client api, {
  int org = 7,
  int? id,
  List<String> rights = const ['advance.account', 'advance.export'],
  double scale = 1,
  ValueChanged<int>? open,
}) {
  final scope = AdvanceScope(
    api: api,
    contextData: {
      'today': '2026-06-03',
      'organization_id': org,
      'user_id': 5,
      'rights': rights,
    },
    purchase: id == null ? null : {'id': id, 'version': 2},
    refresh: () async {},
    open: (n) async => open?.call(n),
    upload: (_) async => null,
    command: (_, body, {requestId, purchaseId, version}) async =>
        throw StateError('Чтение не проводит операции'),
  );
  return MaterialApp(
    theme: ThemeData.dark(),
    home: Scaffold(
      body: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: SingleChildScrollView(child: AnnualSection(scope: scope)),
      ),
    ),
  );
}

Future<void> _tap(WidgetTester tester, String text) async {
  final finder = find.text(text);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    '№117 Годовой срез, движения и переход к исходной карточке при крупном шрифте',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _Client();
      int? opened;
      await tester.pumpWidget(
        _screen(api, scale: 1.75, open: (id) => opened = id),
      );
      await tester.pumpAndSettle();
      expect(api.calls.single, '/annual/statement 2026-06-03');
      await _tap(tester, '2026 год ▾');
      await _tap(tester, '2025 год');
      expect(api.calls.last, '/annual/statement 2025-12-31');
      expect(find.text('Остатки на 31.12.2025'), findsOneWidget);
      expect(find.text('1 200,00 ₽'), findsWidgets);
      expect(find.text('20,00 ₽'), findsOneWidget);
      await _tap(tester, 'С начала года');
      expect(find.text('Выдано из кассы'), findsOneWidget);
      await _tap(tester, 'Расчёт и документы');
      expect(find.textContaining('Основание № 00009'), findsOneWidget);
      expect(find.textContaining('Выдача № 0040'), findsOneWidget);
      await _tap(tester, 'Текущая карточка');
      expect(opened, 17);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '№117 Историческая дата остаётся при обновлении, карточка отбирается отдельно',
    (tester) async {
      final api = _Client();
      await tester.pumpWidget(_screen(api, id: 17));
      await tester.pumpAndSettle();
      expect(find.text('Архив версий'), findsNothing);
      expect(find.text('Заявка № 00017'), findsOneWidget);
      await _tap(tester, '2026 год ▾');
      await _tap(tester, '2025 год');
      api.balance = 8000;
      await tester.pumpWidget(_screen(api, id: 17));
      await tester.pumpAndSettle();
      expect(api.calls.last, '/annual/statement 2025-12-31');
      expect(find.text('80,00 ₽'), findsOneWidget);
      await tester.pumpWidget(_screen(api, id: 18));
      await tester.pumpAndSettle();
      expect(find.text('Заявка № 00017'), findsNothing);
      expect(
        find.text('На выбранную дату операций подотчёта нет.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    '№120 Файлы запрашиваются по сохранённой версии, отзыв права убирает содержимое',
    (tester) async {
      final api = _Client();
      await tester.pumpWidget(_screen(api));
      await tester.pumpAndSettle();
      await _tap(tester, 'Архив версий');
      await _tap(tester, 'Открыть версию 3');
      expect(find.text('Есть отметка о подписании'), findsOneWidget);
      for (final title in ['PDF', 'Excel', 'Word']) {
        await _tap(tester, 'Скачать $title');
      }
      expect(api.downloads, [
        for (final ext in ['pdf', 'xlsx', 'docx'])
          '/annual/archive/81/files/$ext Подотчёт_2026_версия_3.$ext',
      ]);
      api.revoked = true;
      await _tap(tester, 'Скачать Excel');
      expect(api.downloads.length, 3);
      expect(find.text('Доступ отозван'), findsOneWidget);
      expect(find.text('Заявка № 00017'), findsNothing);
      expect(find.text('Скачать PDF'), findsNothing);
    },
  );

  testWidgets(
    '№120 Не показывать чужой поздний ответ, повтор при потере сети и отказ мастеру',
    (tester) async {
      final api = _Client();
      final pending = Completer<AdvanceJson>();
      api.pending = pending;
      final old = api.report(2026, '2026-06-03');
      await tester.pumpWidget(_screen(api));
      api.org = 9;
      api.working = false;
      await tester.pumpWidget(_screen(api, org: 9));
      await tester.pumpAndSettle();
      pending.complete(old);
      await tester.pumpAndSettle();
      expect(find.text('Нет подключения к серверу'), findsOneWidget);
      expect(find.text('Заявка № 00017'), findsNothing);
      api.working = true;
      await _tap(tester, 'Обновить');
      expect(find.text('Заявка № 00017'), findsOneWidget);
      final count = api.calls.length;
      await tester.pumpWidget(
        _screen(api, org: 9, rights: ['advance.buy', 'advance.export']),
      );
      await tester.pumpAndSettle();
      expect(api.calls.length, count);
      expect(find.text('Заявка № 00017'), findsNothing);
    },
  );
}
