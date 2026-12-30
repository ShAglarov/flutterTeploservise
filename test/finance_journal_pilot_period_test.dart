import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/journal/forms.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

import 'finance_journal_sync_support.dart';

typedef _Row = Map<String, dynamic>;
const _periods = '/journal/periods';

_Row _record(int id, String month) => {
  'id': id,
  'through': '2026-$month-28',
  'active': true,
  'created_at': '2026-$month-28T15:40:00Z',
  'actor_id': 7,
  'details': {
    'from': '2026-$month-01',
    'reason': 'Сверено',
    'accounts': [],
    'total_cents': 125,
  },
};

class _Rights extends PermissionStateNotifier {
  _Rights(this.read);
  final bool read;

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    version: 1,
    permissions: {
      'finance.read': read,
      'finance.close': true,
      'finance.reopen': true,
    },
  );
}

class _Api extends FinanceApi {
  _Api() : super(Dio());
  final sync = JournalTestSync();
  String revision = 'a' * 64;
  bool block = false;
  bool transit = false;
  bool payroll = false;
  bool stale = false;
  final queries = <String>[];
  final visits = <RouteSettings>[];
  final periods = <_Row>[];
  final writes = <(String, _Row)>[];

  @override
  Future<dynamic> get(String path, {_Row? query}) async {
    if (path == '/context') return {'today': '2026-03-31'};
    if (path == '/staff') {
      return [
        {'id': 7, 'name': 'Петрова'},
      ];
    }
    if (path == _periods) return periods;
    if (path != '$_periods/preview') throw StateError(path);
    queries.add(query!['through']);
    return <String, dynamic>{
      'through': query['through'],
      'from': '2026-03-01',
      'timezone': 'Europe/Moscow',
      'revision': revision,
      'ready': !block,
      'total_cents': payroll ? null : 125,
      'account_count': 2,
      'cash_count': 1,
      'shift_count': 2,
      'replaces_ids': [],
      'reviewed_shifts': [],
      'bank': [
        {
          'account_id': 4,
          'from': '2026-03-01',
          'through': query['through'],
          'matched': block ? 30 : 31,
          'required': 31,
          'last_checked_at': '2026-03-30T14:35:10Z',
        },
      ],
      'blockers': [
        if (block)
          {
            'code': 'bank_row',
            'target': 'bank',
            'day': '2026-03-31',
            'account_id': 4,
            'resource_id': 42,
            'difference_cents': -1,
            'message': 'Разберите строку банка № 42.',
          },
      ],
      'transfers': [
        if (payroll) {'kind': 'payroll'},
        if (transit)
          {
            'transfer_id': 5,
            'amount_cents': 12345,
            'occurred_on': '2026-03-30',
          },
      ],
    };
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    writes.add((path, data as _Row));
    if (stale) {
      block = true;
      final options = RequestOptions(path: path, method: 'POST');
      throw DioException(
        requestOptions: options,
        response: Response(
          requestOptions: options,
          statusCode: 409,
          data: {
            'detail': {'code': 'period_blocked', 'message': 'Проверьте банк.'},
          },
        ),
      );
    }
    return {'id': 55};
  }
}

Future<void> _open(
  WidgetTester t,
  _Api api, {
  bool read = true,
  bool small = false,
}) async {
  bindFinanceSync(api, api.sync);
  addTearDown(api.sync.dispose);
  if (small) {
    t.view.physicalSize = const Size(320, 680);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWith(() => _Rights(read)),
      ],
      child: MaterialApp(
        theme: small ? ThemeData.dark() : ThemeData.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(small ? 1.65 : 1)),
          child: child!,
        ),
        home: const PeriodsScreen(),
        onGenerateRoute: (settings) {
          api.visits.add(settings);
          return MaterialPageRoute<void>(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Вернуться'),
              ),
            ),
          );
        },
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, String label) async {
  final finder = find.text(label).first;
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

Future<void> _fill(WidgetTester t, String key, String value) async {
  final input = find.byKey(ValueKey(key));
  await t.ensureVisible(input);
  await t.enterText(input, value);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    '№63 · Копейка блокирует закрытие, возврат из банка повторяет проверку',
    (t) async {
      final api = _Api()..block = true;
      await _open(t, api, small: true);
      await _tap(t, 'Закрыть период');
      expect(api.queries.single, '2026-03-31');
      expect(find.textContaining('30 из 31'), findsOneWidget);
      expect(find.textContaining('0,01'), findsOneWidget);
      expect(find.text('Проверить'), findsNothing);
      await _fill(t, 'reason', 'Протокол № 3');
      await _tap(t, 'Сверить с банком');
      expect(api.visits.single.name, '/finance/bank');
      expect(api.visits.single.arguments, 42);
      api.block = false;
      await _tap(t, 'Вернуться');
      expect(api.queries.length, 2);
      expect(find.textContaining('31 из 31'), findsOneWidget);
      await _tap(t, 'Проверить');
      expect(find.text('Протокол № 3'), findsOneWidget);
      await _tap(t, 'Подтвердить');
      expect(api.writes.single.$1, '$_periods/close');
      expect(api.writes.single.$2['revision'], api.revision);
      expect(api.writes.single.$2['through'], '2026-03-31');
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('№63 · Нет перехода без прав, нет закрытия офлайн', (t) async {
    final api = _Api()..block = true;
    await _open(t, api, read: false);
    await _tap(t, 'Закрыть период');
    expect(find.textContaining('Разберите строку'), findsOneWidget);
    expect(find.text('Сверить с банком'), findsNothing);
    api.block = false;
    await _tap(t, 'Обновить проверку');
    await _fill(t, 'reason', 'Согласовано');
    api.sync.update(offline: true);
    await t.pumpAndSettle();
    expect(find.text('Проверить'), findsNothing);
    expect(find.textContaining('Чтобы проверить'), findsOneWidget);
    expect(api.writes, isEmpty);
  });

  testWidgets(
    '№63 · Изменение версии в реальном времени и отказ 409 сохраняют поля',
    (t) async {
      final api = _Api();
      await _open(t, api);
      await _tap(t, 'Закрыть период');
      await _fill(t, 'reason', 'Протокол от 31 марта');
      await _tap(t, 'Проверить');
      api.revision = 'b' * 64;
      api.sync.changed();
      await t.pumpAndSettle();
      expect(
        find.textContaining('Условия закрытия изменились'),
        findsOneWidget,
      );
      await _tap(t, 'Подтвердить');
      expect(api.writes, isEmpty);
      await _tap(t, 'Изменить');
      await _tap(t, 'Проверить');
      api.stale = true;
      await _tap(t, 'Подтвердить');
      expect(api.writes.single.$2['revision'], api.revision);
      expect(find.textContaining('Разберите строку банка'), findsOneWidget);
      expect(find.text('Протокол от 31 марта'), findsOneWidget);
      expect(find.text('Проверить'), findsNothing);
      expect(api.queries.length, 3);
    },
  );

  testWidgets(
    '№63 · Деньги в пути требуют основания, сотрудника и срока позже границы',
    (t) async {
      final api = _Api()..transit = true;
      await _open(t, api);
      await _tap(t, 'Закрыть период');
      await _fill(t, 'reason', 'Согласовано');
      await _tap(t, 'Проверить');
      expect(find.text('Сделайте выбор'), findsOneWidget);
      await _fill(t, 'carry_5', 'Вечерняя инкассация');
      await _tap(t, 'Выберите');
      await _tap(t, 'Петрова');
      await _tap(t, 'Проверить');
      expect(find.textContaining('после даты закрытия'), findsOneWidget);
      await _tap(t, 'Срок контроля · не задан');
      await _tap(t, 'OK');
      await _tap(t, 'Проверить');
      await _tap(t, 'Подтвердить');
      expect(api.writes.single.$2['carryovers'], [
        {
          'transfer_id': 5,
          'responsible_id': 7,
          'reason': 'Вечерняя инкассация',
          'due_date': '2026-04-01',
        },
      ]);
    },
  );

  testWidgets(
    '№63 · Цепочка открывается только с явным согласованием всех версий',
    (t) async {
      final api = _Api()
        ..periods.addAll([
          _record(5, '03'),
          _record(4, '02'),
          _record(1, '01'),
        ]);
      await _open(t, api);
      await _tap(t, '01.01.2026 — 28.01.2026');
      await _tap(t, 'Открыть с зависимыми периодами');
      expect(find.text('Проверить'), findsNothing);
      await _fill(t, 'reason', 'Поздний документ, решение директора');
      await _tap(t, 'Согласовано открытие всех перечисленных периодов');
      await _tap(t, 'Проверить');
      expect(find.textContaining('Также откроется итог'), findsNWidgets(2));
      await _tap(t, 'Подтвердить');
      expect(api.writes.single.$1, '$_periods/1/reopen');
      expect(api.writes.single.$2['dependent_period_ids'], [4, 5]);
    },
  );
  testWidgets(
    '№63 · Оплата труда в пути остаётся сводной без сумм и номеров выплат',
    (t) async {
      final api = _Api()..payroll = true;
      await _open(t, api);
      await _tap(t, 'Закрыть период');
      expect(find.text('Оплата труда в пути'), findsOneWidget);
      expect(find.textContaining('На конец ·'), findsNothing);
      expect(find.textContaining('Перевод №'), findsNothing);
      await _fill(t, 'reason', 'Согласовано');
      await _fill(t, 'carry_payroll', 'Зачисление в следующий банковский день');
      await _tap(t, 'Выберите');
      await _tap(t, 'Петрова');
      await _tap(t, 'Срок контроля · не задан');
      await _tap(t, 'OK');
      await _tap(t, 'Проверить');
      expect(
        find.textContaining('Оплата труда в пути · Петрова'),
        findsOneWidget,
      );
      await _tap(t, 'Подтвердить');
      expect(api.writes.single.$2['carryovers'], [
        {
          'kind': 'payroll',
          'responsible_id': 7,
          'reason': 'Зачисление в следующий банковский день',
          'due_date': '2026-04-01',
        },
      ]);
    },
  );

  testWidgets(
    '№63 · История пересчёта показывает заменённую версию, перенос и смену',
    (t) async {
      final api = _Api();
      final period = _record(8, '03');
      period['details']['control'] = {
        'checked_at': '2026-03-28T15:40:00Z',
        'timezone': 'Europe/Moscow',
        'account_count': 2,
        'cash_count': 1,
        'shift_count': 2,
        'replaces_ids': [3],
        'previous_period_id': 2,
        'bank': [],
        'reviewed_shifts': [
          {'shift_id': 23, 'reviewer_id': 7},
        ],
        'carryovers': [
          {
            'kind': 'payroll',
            'responsible_id': 7,
            'reason': 'Вечерний реестр',
            'due_date': '2026-04-01',
          },
        ],
      };
      api.periods.add(period);
      await _open(t, api, small: true);
      await _tap(t, '01.03.2026 — 28.03.2026');
      expect(find.text('Пересчёт итогов № 3'), findsOneWidget);
      expect(find.text('Контроль до 01.04.2026 · Петрова'), findsOneWidget);
      expect(find.text('Основание переноса · Вечерний реестр'), findsOneWidget);
      await _tap(t, 'Открыть смену');
      expect(api.visits.single.name, '/finance/shifts');
      expect(api.visits.single.arguments, 23);
      expect(t.takeException(), isNull);
    },
  );
}
