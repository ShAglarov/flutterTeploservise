import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/receipts/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

typedef _Row = Map<String, dynamic>;
const _path = '/receipts/payments/22';
const _edit = 'Распределить по направлениям';
const _save = 'Сохранить распределение';
const _payment = <String, dynamic>{
  'id': 22,
  'version': 1,
  'channel': 'manual',
  'method': 'cashier',
  'status': 'posted',
  'account_number': 'Л-054',
  'amount_cents': 300000,
  'payment_date': '2026-04-04',
  'advance_cents': 0,
  'payment_document_id': 131,
  'entry_id': 102,
  'can_allocate': true,
  'allowed_directions': ['uk', 'rso'],
};

class _Sync extends FinanceSync {
  @override
  bool offline = false;
  @override
  bool denied = false;
  @override
  DateTime? snapshotTime;
  @override
  int pending = 0;
  bool failSave = false;
  final drafts = <String, _Row>{};
  int opened = 0;

  void network(bool disconnected) {
    offline = disconnected;
    notifyListeners();
    changed();
  }

  @override
  void reconnect() => network(false);
  @override
  void openQueue(BuildContext context) => opened++;
  @override
  Future<_Row?> readDraft(String key) async => drafts[key];
  @override
  Future<void> deleteDraft(String key) async => drafts.remove(key);
  @override
  Future<void> saveDraft(String key, _Row value) async {
    if (failSave) throw StateError('Storage full');
    drafts[key] = value;
  }
}

class _Api extends FinanceApi {
  _Api() : super(Dio()) {
    bindFinanceSync(this, sync);
  }
  final sync = _Sync();
  _Row row = {..._payment};
  final reads = <String>[];
  final filters = <_Row>[];
  final posts = <(String, Object?)>[];
  Completer<_Row>? slow;
  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    reads.add(path);
    if (query != null) filters.add(query);
    if (path == _path) {
      final result = slow;
      slow = null;
      return result == null ? {...row} : await result.future;
    }
    if (path == '/receipts/payments') {
      return [
        {...row},
      ];
    }
    if (path == '/context') return {'today': '2026-04-07'};
    throw StateError(path);
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    posts.add((path, data));
    return row;
  }
}

Future<void> _show(
  WidgetTester tester,
  _Api api, {
  bool list = false,
  double width = 560,
}) async {
  tester.view.physicalSize = Size(width, 1240);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(api.sync.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            permissions: {
              'finance.correct': true,
              'finance.read': !list,
              'finance.reconcile': !list,
              'finance.cashier': !list,
            },
            isLoaded: true,
          ),
        ),
      ],
      child: MaterialApp(
        home: list
            ? const CashShiftsScreen()
            : const CashReceiptScreen(paymentId: 22),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, String label) async {
  final target = find.text(label);
  await t.ensureVisible(target);
  await t.tap(target);
  await t.pumpAndSettle();
}

final _uk = find.byKey(const ValueKey('receipt-direction-uk'));
final _reason = find.byKey(const ValueKey('receipt-allocation-reason'));
bool _enabled(WidgetTester t, String label) =>
    t
        .widget<FilledButton>(find.widgetWithText(FilledButton, label))
        .onPressed !=
    null;

Future<void> _fill(WidgetTester t) async {
  await _tap(t, _edit);
  await t.enterText(_uk, '3000');
  await t.enterText(_reason, 'По договору');
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Карточка чека показывает кассира, кассу и аппарат только для наличных',
    (t) async {
      final api = _Api();
      api.row.addAll({
        'cashier_name': 'Первый кассир',
        'account_name': 'Окно 1',
        'cash_register': 'ККТ-1',
      });
      await _show(t, api, width: 320);
      expect(find.text('Кассир · Первый кассир'), findsOneWidget);
      expect(find.text('Касса · Окно 1'), findsOneWidget);
      expect(find.text('Аппарат · ККТ-1'), findsOneWidget);
      // Даже прежний сервер мог прислать авторство банковской записи.
      api.row.addAll({
        'method': 'bank',
        'status': 'bank',
        'account_name': 'Банк 2',
      });
      api.sync.changed();
      await t.pumpAndSettle();
      expect(find.text('Счёт · Банк 2'), findsOneWidget);
      expect(find.textContaining('Первый кассир'), findsNothing);
      expect(find.textContaining('ККТ-1'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Снимок без отключения сети не разрешает отправку', (t) async {
    final api = _Api();
    api.sync.snapshotTime = DateTime(2026, 4, 7);
    await _show(t, api);
    await _fill(t);
    expect(_enabled(t, _save), isFalse);
    expect(find.text('По договору'), findsOneWidget);
    expect(api.posts, isEmpty);
  });

  testWidgets('Перед отправкой сверяем права даже без сигнала об изменении', (
    t,
  ) async {
    final api = _Api();
    await _show(t, api);
    await _fill(t);
    await _tap(t, _save);
    api.row['can_allocate'] = false;
    await _tap(t, 'Подтвердить');
    expect(api.posts, isEmpty);
    expect(find.textContaining('Оплата изменилась'), findsOneWidget);
    expect(find.text('По договору'), findsOneWidget);
  });

  testWidgets(
    'События во время загрузки догоняются без потери карточки и без цикла',
    (t) async {
      final api = _Api();
      await _show(t, api);
      expect(api.reads, [_path]);
      final slow = api.slow = Completer<_Row>();
      api.sync.changed();
      await t.pump();
      expect(find.text(formatMoney(300000)), findsNWidgets(2));
      expect(api.reads.length, 2);
      api.row['amount_cents'] = 320000;
      api.sync.changed();
      api.sync.changed();
      await t.pump();
      slow.complete({..._payment, 'amount_cents': 310000});
      await t.pumpAndSettle();
      expect(api.reads, [_path, _path, _path]);
      expect(find.text(formatMoney(320000)), findsNWidgets(2));
      await t.pump(const Duration(seconds: 2));
      expect(api.reads.length, 3);
      await t.pumpWidget(const SizedBox());
      api.sync.changed();
      await t.pump();
      expect(api.reads.length, 3);
    },
  );

  testWidgets('Фильтр сверки остаётся после обновления и возврата из оплаты', (
    t,
  ) async {
    final api = _Api();
    await _show(t, api, list: true);
    await _tap(t, 'Только на сверке');
    api.row['account_number'] = 'Л-055';
    api.sync.changed();
    await t.pumpAndSettle();
    expect(api.filters.last['review'], true);
    expect(find.textContaining('Л-055'), findsOneWidget);
    await _tap(t, 'Касса · № 22');
    final before = api.filters.length;
    api.row['account_number'] = 'Л-056';
    api.sync.changed();
    await t.pumpAndSettle();
    expect(find.textContaining('Л-056'), findsOneWidget);
    expect(api.filters.length, before);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(api.filters.last, {'review': true, 'offset': 0, 'limit': 100});
    expect(find.textContaining('Л-056'), findsOneWidget);
    expect(api.filters.length, before + 1);
  });

  testWidgets(
    'Живое обновление сохраняет поля и предупреждает только о новой версии',
    (t) async {
      final api = _Api();
      api.sync.pending = 1;
      await _show(t, api);
      await _fill(t);
      expect(find.byType(FinanceSyncBar), findsOneWidget);
      api.sync.changed();
      await t.pumpAndSettle();
      expect(find.textContaining('Оплата изменилась'), findsNothing);
      expect(_enabled(t, _save), isTrue);
      api.row['version'] = 2;
      api.sync.changed();
      await t.pumpAndSettle();
      expect(find.textContaining('Оплата изменилась'), findsOneWidget);
      expect(t.widget<TextField>(_uk).controller!.text, '3000');
      expect(t.widget<TextField>(_reason).controller!.text, 'По договору');
      expect(_enabled(t, _save), isFalse);
      expect(api.posts, isEmpty);
    },
  );

  testWidgets(
    'Чужая правка во время подтверждения не отправляет устаревшие доли',
    (t) async {
      final api = _Api();
      await _show(t, api);
      await _fill(t);
      await _tap(t, _save);
      api.row['can_allocate'] = false;
      api.sync.changed();
      await t.pumpAndSettle();
      await _tap(t, 'Подтвердить');
      expect(api.posts, isEmpty);
      expect(find.textContaining('Оплата изменилась'), findsOneWidget);
      expect(find.text('По договору'), findsOneWidget);
    },
  );

  testWidgets(
    'Узкий экран и явный черновик, подключение не отправляет оплату',
    (t) async {
      final api = _Api();
      api.sync
        ..offline = true
        ..pending = 2;
      await _show(t, api, width: 320);
      expect(find.byType(FinanceSyncBar), findsOneWidget);
      expect(find.textContaining('Без сети'), findsOneWidget);
      await _tap(t, 'На проверке · 2');
      expect(api.sync.opened, 1);
      await _fill(t);
      expect(_enabled(t, _save), isFalse);
      api.sync.failSave = true;
      await _tap(t, 'Сохранить черновик');
      expect(find.textContaining('Ошибка работы с черновиком'), findsOneWidget);
      api.sync.failSave = false;
      await _tap(t, 'Сохранить черновик');
      expect(api.sync.drafts.keys.single, 'ui/receipts/payment/22/directions');
      await t.pageBack();
      await t.pumpAndSettle();
      await _tap(t, _edit);
      await _tap(t, 'Восстановить черновик');
      expect(t.widget<TextField>(_reason).controller!.text, 'По договору');
      api.sync.network(false);
      await t.pumpAndSettle();
      expect(_enabled(t, _save), isTrue);
      expect(api.posts, isEmpty);
      await _tap(t, _save);
      await _tap(t, 'Подтвердить');
      expect(api.posts.single.$1, '$_path/directions');
      expect(api.sync.drafts, isEmpty);
    },
  );

  testWidgets('Сверка сохраняет причину при изменении решения на сервере', (
    t,
  ) async {
    final api = _Api();
    api.row.addAll({
      'status': 'pending',
      'can_review': true,
      'needs_review': true,
      'can_post': false,
    });
    await _show(t, api);
    await _tap(t, 'Разобрать расхождение');
    await _tap(t, 'Закрыть без движения денег');
    await t.enterText(find.byType(TextField), 'Ранее сверено');
    api.row['needs_review'] = false;
    api.sync.changed();
    await t.pumpAndSettle();
    expect(find.text('Ранее сверено'), findsOneWidget);
    expect(find.textContaining('Оплата изменилась'), findsOneWidget);
    expect(_enabled(t, 'Завершить сверку'), isFalse);
  });

  testWidgets('После отзыва доступа суммы и черновики не видны', (t) async {
    final api = _Api();
    await _show(t, api);
    await _fill(t);
    api.sync.denied = true;
    api.sync.network(false);
    await t.pumpAndSettle();
    expect(find.textContaining('Доступ изменился'), findsOneWidget);
    expect(find.text('По договору'), findsNothing);
    expect(find.text(formatMoney(300000)), findsNothing);
    expect(api.posts, isEmpty);
  });

  testWidgets(
    'Сверка банка в другом сеансе блокирует форму без потери реквизитов',
    (t) async {
      final api = _Api();
      api.row.addAll({
        'method': 'bank',
        'status': 'bank',
        'entry_id': null,
        'candidate_id': 88,
        'candidate_status': 'pending',
        'bank_name': 'Банк УК',
        'can_attach_bank_proof': true,
      });
      api.sync.offline = true;
      await _show(t, api);
      await _tap(t, 'Приложить подтверждение зачисления');
      await t.enterText(find.byType(TextField).first, 'К-102');
      await t.enterText(find.byType(TextField).last, 'Получатель УК');
      await _tap(t, 'Сохранить черновик');
      expect(api.sync.drafts.values.single.keys.toSet(), {
        'version',
        'number',
        'recipient',
        'day',
      });
      api.row.addAll({
        'candidate_status': 'matched',
        'can_attach_bank_proof': false,
      });
      api.sync.network(false);
      await t.pumpAndSettle();
      expect(find.text('К-102'), findsOneWidget);
      expect(find.text('Получатель УК'), findsOneWidget);
      expect(find.textContaining('Оплата изменилась'), findsOneWidget);
      expect(_enabled(t, 'Передать на сверку'), isFalse);
      expect(api.posts, isEmpty);
    },
  );

  testWidgets('Потеря сети после открытия подтверждения не вызывает POST', (
    t,
  ) async {
    final api = _Api();
    await _show(t, api);
    await _fill(t);
    await _tap(t, _save);
    api.sync.network(true);
    await t.pumpAndSettle();
    await _tap(t, 'Подтвердить');
    expect(api.posts, isEmpty);
    expect(find.text('По договору'), findsOneWidget);
    expect(_enabled(t, _save), isFalse);
    api.sync.network(false);
    await t.pumpAndSettle();
    expect(api.posts, isEmpty);
  });
}
