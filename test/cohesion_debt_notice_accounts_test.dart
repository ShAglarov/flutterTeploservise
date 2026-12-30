import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/repositories/offline_accounts.dart';
import 'package:teploservice_flutter/screens/debt_notices_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/list_revalidation.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';

typedef _Row = Map<String, dynamic>;

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.accountRead: true,
      PermissionKey.accountCreate: true,
    },
  );

  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

_Row _row(int id, {String? name, int? number}) => {
  'id': id,
  'fio': name ?? 'Житель $id',
  'account_number': '${number ?? 1000 + id}',
};

const _label = 'Орлов (ЛС: 101)';
const _changed = 'Смирнов (ЛС: 209)';

class _Owner extends OfflineIdentityNotifier {
  @override
  OfflineIdentity build() => (org: 8, user: 7, folder: 'test8_7', suffix: '_7');

  void switchUser() => state = (org: 8, user: 9, folder: 'test8_9', suffix: '_9');
}

class _Local extends Fake implements OfflineAccounts {
  final changes = StreamController<Set<int>>.broadcast();
  final affected = <Set<int>>[];
  _Row? overlay;
  int? permanent;

  @override
  Stream<Set<int>> watchChanges() => changes.stream;

  @override
  Future<int?> resolveId(int id) async => id < 0 ? permanent ?? id : id;

  @override
  Future<List<_Row>> mergePage(List<_Row> rows, {
    int? locationId,
    String search = '',
    Set<int> changedIds = const {},
  }) async {
    affected.add(changedIds);
    final row = overlay;
    if (row == null) return rows;
    return [row, ...rows.where((r) => r['id'] != row['id'])];
  }
}

class _Directory implements HttpClientAdapter {
  final bus = RealtimeEventBus();
  final rights = _Rights();
  final owner = _Owner();
  _Local? local;
  final requests = <RequestOptions>[];
  List<_Row> rows = [_row(1, name: 'Орлов', number: 101)];
  Future<ResponseBody> Function(RequestOptions)? onAccounts;
  Future<ResponseBody> Function(int)? onDetail;
  Completer<void>? documents;
  _Row? created;

  void update(int id, {bool delete = false}) {
    bus.publish(RealtimeDomainEvent(
      entityType: 'account',
      action: delete ? RealtimeAction.delete : RealtimeAction.update,
      rawAction: delete ? 'delete' : 'update',
      entityId: '$id',
      entityIdInt: id,
      receivedAt: DateTime.now(),
    ));
  }

  ResponseBody reply(Object? body, [int code = 200]) => ResponseBody.fromString(
    jsonEncode(body), code,
    headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
  );

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (options.path == '/accounts/') {
      if (onAccounts != null) return onAccounts!(options);
      return reply(rows);
    }
    if (options.path.startsWith('/accounts/')) {
      final id = int.parse(options.path.split('/').last);
      if (onDetail != null) return onDetail!(id);
      final match = rows.where((row) => row['id'] == id).firstOrNull;
      return reply(match, match == null ? 404 : 200);
    }
    if (options.path == '/payment-documents/') {
      await documents?.future;
      return reply({
        'items': [
          {
            'account_id': options.queryParameters['account_id'],
            'period_date': '2026-02-01',
            'debt_heating_end': 85,
            'debt_maintenance_end': -20,
            'debt_extra_end': 10.75,
          },
        ],
      });
    }
    if (options.method == 'POST' && options.path == '/debt-notices/') {
      created = _Row.from(options.data as Map);
      return reply({'id': 42}, 201);
    }
    return reply([]);
  }

  @override
  void close({bool force = false}) {}

  Future<void> open(WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    addTearDown(bus.dispose);
    final dio = Dio(BaseOptions(baseUrl: 'https://test.local'))..httpClientAdapter = this;
    await t.pumpWidget(ProviderScope(
      overrides: [
        if (local != null) ...[
          offlineIdentityProvider.overrideWith(() => owner),
          offlineAccountsProvider.overrideWithValue(local!),
        ],
        dioProvider.overrideWithValue(dio),
        realtimeEventBusProvider.overrideWithValue(bus),
        permissionStateProvider.overrideWith(() => rights),
      ],
      child: const MaterialApp(home: DebtNoticesScreen()),
    ));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Создать'));
    await t.pumpAndSettle();
    await t.tap(find.text('Выберите ЛС'));
    await t.pumpAndSettle();
  }

  Future<void> submit(WidgetTester t, int id) async {
    expect(find.text('Выбор ЛС'), findsNothing);
    expect(find.text(_changed), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField).first).controller!.text, '75.75');
    await t.tap(find.text('Создать'));
    await t.pumpAndSettle();
    expect(created?['account_id'], id);
    expect(created?['period_to'], '2026-02-01');
    expect(created?['debt_amount'], 75.75);
  }
}

void main() {
  testWidgets('2.04 Открытый выбор обновляет короткий список и сохраняет запрос', (t) async {
    final api = _Directory();
    await api.open(t);
    expect(find.text(_label), findsOneWidget);
    api.rows = [_row(1, name: 'Соколов', number: 205)];
    api.update(1);
    await t.pumpAndSettle();
    expect(find.text(_label), findsNothing);
    expect(find.text('Соколов (ЛС: 205)'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'Смирнов');
    await t.pumpAndSettle();
    expect(find.text('Соколов (ЛС: 205)'), findsNothing);
    api.rows = [_row(1, name: 'Смирнов', number: 209)];
    api.update(1);
    await t.pumpAndSettle();
    expect(find.text('Смирнов'), findsOneWidget);
    await t.tap(find.text(_changed));
    await t.pumpAndSettle();
    await api.submit(t, 1);
  });

  testWidgets('2.04 Изменение ЛС во время загрузки ПД сохраняет сумму и меняет подпись', (t) async {
    final api = _Directory()..documents = Completer<void>();
    await api.open(t);
    await t.tap(find.text(_label));
    await t.pump();
    await t.pump(const Duration(milliseconds: 5));
    expect(api.requests.last.path, '/payment-documents/');
    api.rows = [_row(1, name: 'Смирнов', number: 209)];
    api.update(1);
    await t.pump();
    api.documents!.complete();
    await t.pumpAndSettle();
    await api.submit(t, 1);
  });

  for (final remote in [false, true]) {
    final path = remote ? '/accounts/1' : '/payment-documents/';
    testWidgets('2.04 Маршрут поверх выбора во время GET $path не блокирует повторную попытку', (t) async {
      final pending = Completer<void>();
      final account = _row(1, name: 'Смирнов', number: 209);
      final api = _Directory()..rows = [account, if (remote) for (var i = 2; i <= 200; i++) _row(i)];
      if (remote) {
        api.onDetail = (id) async {
          await pending.future;
          return api.reply(account);
        };
      } else {
        api.documents = pending;
      }
      await api.open(t);
      await t.tap(find.text(_changed));
      await t.pump();
      await t.pump(const Duration(milliseconds: 20));
      expect(api.requests.last.path, path);

      final navigator = Navigator.of(t.element(find.text('Выбор ЛС')));
      final overlay = navigator.push<void>(MaterialPageRoute(
        builder: (_) => const Scaffold(body: Text('Входящее уведомление')),
      ));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      pending.complete();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Входящее уведомление'), findsOneWidget);
      navigator.pop();
      await overlay;
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Выбор ЛС'), findsOneWidget);
      expect(t.widget<ListTile>(find.widgetWithText(ListTile, _changed)).onTap, isNotNull);
      await t.tap(find.text(_changed));
      await t.pumpAndSettle();
      expect(api.requests.where((r) => r.path == path), hasLength(2));
      await api.submit(t, 1);
    });
  }

  testWidgets('2.04 ПД первой попытки не снимает блокировку нового выбора того же ЛС', (t) async {
    final first = Completer<void>();
    final second = Completer<void>();
    final api = _Directory()..documents = first..rows = [_row(1, name: 'Смирнов', number: 209)];
    await api.open(t);
    await t.tap(find.text(_changed));
    await t.pump();
    await t.pump(const Duration(milliseconds: 5));
    expect(api.requests.last.path, '/payment-documents/');
    await t.enterText(find.byType(TextField).last, 'Смир');
    await t.pumpAndSettle();
    api.documents = second;
    await t.tap(find.text(_changed));
    await t.pump();
    await t.pump(const Duration(milliseconds: 5));
    expect(api.requests.where((r) => r.path == '/payment-documents/'), hasLength(2));
    first.complete();
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    expect(t.widget<ListTile>(find.widgetWithText(ListTile, _changed)).onTap, isNull);
    second.complete();
    await t.pumpAndSettle();
    await api.submit(t, 1);
  });

  testWidgets('2.04 Удаление ЛС во время загрузки ПД предлагает выбрать другой', (t) async {
    final api = _Directory()..documents = Completer<void>();
    await api.open(t);
    await t.tap(find.text(_label));
    await t.pump();
    await t.pump(const Duration(milliseconds: 5));
    expect(api.requests.last.path, '/payment-documents/');
    api.rows = [_row(2, name: 'Смирнов', number: 209)];
    api.update(1, delete: true);
    await t.pump();
    api.documents!.complete();
    await t.pumpAndSettle();
    expect(find.text('Выбор ЛС'), findsOneWidget);
    expect(find.textContaining('Выберите другой'), findsOneWidget);
    expect(find.text(_label), findsNothing);
    await t.tap(find.text(_changed));
    await t.pumpAndSettle();
    await api.submit(t, 2);
  });

  testWidgets('2.04 Опоздавшая первая страница не меняет открытый список и следующий выбор', (t) async {
    final api = _Directory();
    await api.open(t);
    final old = Completer<ResponseBody>();
    api.onAccounts = (_) => old.future;
    api.update(1);
    await t.pump();
    await t.pump(const Duration(milliseconds: 5));
    expect(api.requests.where((r) => r.path == '/accounts/'), hasLength(2));
    api.onAccounts = null;
    api.rows = [_row(1, name: 'Смирнов', number: 209)];
    api.update(1);
    await t.pumpAndSettle();
    old.complete(api.reply([_row(1, name: 'Устаревший')]));
    await t.pumpAndSettle();
    expect(find.text(_changed), findsOneWidget);
    expect(find.textContaining('Устаревший'), findsNothing);
    await t.tap(find.text(_changed));
    await t.pumpAndSettle();
    await t.tap(find.text(_changed));
    await t.pumpAndSettle();
    expect(find.text('Выбор ЛС'), findsOneWidget);
    expect(find.text(_changed), findsWidgets);
    expect(api.requests.where((r) => r.path == '/accounts/'), hasLength(3));
  });

  testWidgets('2.04 Поиск свыше 200 ЛС повторяется после события, устаревшие ответы отброшены', (t) async {
    final api = _Directory();
    final pending = Completer<ResponseBody>();
    final queries = <String>[];
    final current = _row(255, name: 'Смирнов', number: 209);
    api.rows = [for (var i = 1; i < 255; ++i) _row(i), current];
    api.onAccounts = (request) async {
      final query = request.queryParameters['search'] as String?;
      if (query == null) return api.reply(api.rows.take(200).toList());
      queries.add(query);
      if (queries.length == 1) return pending.future;
      return api.reply([current]);
    };
    await api.open(t);
    await t.enterText(find.byType(TextField).last, 'Смир');
    await t.pump(const Duration(milliseconds: 320));
    expect(queries, ['Смир']);
    api.rows[0] = _row(1, name: 'Новый абонент', number: 708);
    api.update(255);
    await t.pumpAndSettle();
    expect(queries, ['Смир', 'Смир']);
    pending.complete(api.reply([_row(255, name: 'Смирнова', number: 701)]));
    await t.pumpAndSettle();
    expect(find.text('Смир'), findsOneWidget);
    expect(find.textContaining('Смирнова'), findsNothing);
    expect(find.text(_changed), findsOneWidget);
    await t.tap(find.byTooltip('Очистить'));
    await t.pumpAndSettle();
    expect(find.text('Новый абонент (ЛС: 708)'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'Смир');
    await t.pump(const Duration(milliseconds: 320));
    await t.pumpAndSettle();
    await t.tap(find.text(_changed));
    await t.pumpAndSettle();
    expect(api.requests.where((r) => r.path == '/accounts/255'), hasLength(1));
    await api.submit(t, 255);
  });

  testWidgets('2.04 Смещение до удаления дублей и сброс старой догрузки при изменении ЛС', (t) async {
    final api = _Directory();
    final pending = Completer<ResponseBody>();
    final skips = <int>[];
    api.rows = [for (var i = 1; i <= 420; ++i) _row(i)];
    api.onAccounts = (request) async {
      final skip = request.queryParameters['skip'] as int? ?? 0;
      skips.add(skip);
      if (skip == 400) return pending.future;
      final data = api.rows.skip(skip).take(200).toList();
      if (skip == 200) data[0] = api.rows[199];
      return api.reply(data);
    };
    await api.open(t);
    final list = find.descendant(of: find.byType(AlertDialog).last, matching: find.byType(ListView));
    Future<void> more() async {
      final scroll = t.state<ScrollableState>(find.descendant(
        of: list, matching: find.byType(Scrollable),
      ).first);
      scroll.position.jumpTo(scroll.position.maxScrollExtent);
      await t.pumpAndSettle();
      await t.tap(find.text('Показать ещё ЛС'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 5));
    }
    await more();
    await t.pumpAndSettle();
    expect(find.text('Загружено ЛС: 399'), findsOneWidget);
    await more();
    expect(skips, [0, 200, 400]);
    api.rows[0] = _row(1, name: 'Смирнов', number: 209);
    api.update(1);
    await t.pumpAndSettle();
    pending.complete(api.reply([_row(500, name: 'Просроченная строка')]));
    await t.pumpAndSettle();
    expect(skips, [0, 200, 400, 0]);
    expect(find.text('Загружено ЛС: 200'), findsOneWidget);
    expect(find.text(_changed), findsOneWidget);
  });

  testWidgets('2.04 При отзыве прав ответ ПД не возвращает ЛС в форму', (t) async {
    final api = _Directory()..documents = Completer<void>();
    await api.open(t);
    await t.tap(find.text(_label));
    await t.pump();
    await t.pump(const Duration(milliseconds: 5));
    expect(api.requests.last.path, '/payment-documents/');
    api.rights.revoke();
    await t.pump();
    api.documents!.complete();
    await t.pumpAndSettle();
    expect(find.text('Выбор ЛС'), findsOneWidget);
    expect(find.textContaining('Доступ изменился'), findsOneWidget);
    expect(find.text(_label), findsNothing);
    expect(api.created, isNull);
  });

  testWidgets('2.04 При новом событии перепроверяет даже запоздавший ответ по ID', (t) async {
    final api = _Directory();
    final pending = Completer<ResponseBody>();
    final all = [for (var i = 1; i <= 201; ++i) _row(i)];
    final account = _row(222, name: 'Орлов', number: 101);
    api.onAccounts = (request) async => api.reply(request.queryParameters['search'] == null
        ? all.take(200).toList()
        : [account]);
    final ids = <int>[];
    api.onDetail = (id) async {
      ids.add(id);
      if (ids.length == 1) return pending.future;
      return api.reply(_row(id, name: 'Смирнов', number: 209));
    };
    await api.open(t);
    await t.enterText(find.byType(TextField).last, 'Орлов');
    await t.pump(const Duration(milliseconds: 320));
    await t.pumpAndSettle();
    await t.tap(find.text(_label));
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    expect(ids, [222]);
    api.update(222);
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    pending.complete(api.reply(account));
    await t.pumpAndSettle();
    expect(ids, [222, 222]);
    await api.submit(t, 222);
  });

  testWidgets('2.04 После обрыва поиск можно повторить без потери текста', (t) async {
    final api = _Directory();
    await api.open(t);
    await t.enterText(find.byType(TextField).last, 'Смир');
    api.onAccounts = (_) async => api.reply({}, 503);
    api.update(1);
    await t.pumpAndSettle();
    expect(find.text('Смир'), findsOneWidget);
    expect(find.text(_label), findsNothing);
    api.onAccounts = null;
    api.rows = [_row(1, name: 'Смирнов', number: 209)];
    await t.tap(find.textContaining('Не удалось загрузить ЛС'));
    await t.pumpAndSettle();
    expect(find.text('Смир'), findsOneWidget);
    expect(find.text(_changed), findsOneWidget);
  });

  testWidgets('2.04 Подтверждённое удаление вне первой страницы не подставляет ЛС', (t) async {
    final api = _Directory()..documents = Completer<void>();
    final account = _row(225, name: 'Орлов', number: 101);
    api.rows = [for (var i = 1; i <= 200; ++i) _row(i)];
    var deleted = false;
    api.onAccounts = (request) async {
      if (request.queryParameters['search'] == null) return api.reply(api.rows);
      return api.reply([if (!deleted) account]);
    };
    await api.open(t);
    await t.enterText(find.byType(TextField).last, 'Орлов');
    await t.pump(const Duration(milliseconds: 320));
    await t.pumpAndSettle();
    await t.tap(find.text(_label));
    await t.pump();
    await t.pump(const Duration(milliseconds: 10));
    expect(api.requests.last.path, '/payment-documents/');
    deleted = true;
    api.update(225);
    await t.pump();
    api.documents!.complete();
    await t.pumpAndSettle();
    expect(find.text('Выбор ЛС'), findsOneWidget);
    expect(find.textContaining('Выберите другой'), findsOneWidget);
    expect(api.requests.where((r) => r.path == '/accounts/225'), hasLength(1));
    expect(find.text(_label), findsNothing);
    expect(api.created, isNull);
  });

  testWidgets('2.04 Временный ID без подтверждения не передаётся в запросы по ЛС', (t) async {
    final api = _Directory()..rows = [_row(-5, name: 'Орлов', number: 101)];
    await api.open(t);
    await t.tap(find.text(_label));
    await t.pumpAndSettle();
    expect(find.text('Выбор ЛС'), findsOneWidget);
    expect(api.requests.where((r) => r.path == '/payment-documents/'), isEmpty);
    expect(api.requests.where((r) => r.path == '/accounts/-5'), isEmpty);
    expect(api.created, isNull);
  });

  testWidgets('2.04 ПД прежнего выбора не перебивает новый запрос', (t) async {
    final older = Completer<void>();
    final api = _Directory()
      ..documents = older
      ..rows = [_row(1, name: 'Орлов', number: 101), _row(2, name: 'Смирнов', number: 209)];
    await api.open(t);
    await t.tap(find.text(_label));
    await t.pump();
    await t.pump(const Duration(milliseconds: 5));
    expect(api.requests.last.path, '/payment-documents/');
    await t.enterText(find.byType(TextField).last, 'Смирнов');
    await t.pumpAndSettle();
    api.documents = null;
    await t.tap(find.text(_changed));
    await t.pumpAndSettle();
    older.complete();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await api.submit(t, 2);
  });

  testWidgets('2.04 Локальное изменение и замена временного ЛС видны без закрытия выбора', (t) async {
    final local = _Local()..overlay = _row(-7, name: 'Орлов', number: 101);
    addTearDown(local.changes.close);
    final api = _Directory()..rows = []..local = local;
    await api.open(t);
    await t.tap(find.text(_label));
    await t.pumpAndSettle();
    expect(find.textContaining('ещё не синхронизирован'), findsOneWidget);
    expect(api.requests.where((r) => r.path == '/payment-documents/'), isEmpty);
    local.overlay = _row(321, name: 'Смирнов', number: 209);
    local.permanent = 321;
    local.changes.add({-7, 321});
    await t.pumpAndSettle();
    expect(local.affected.last, {-7, 321});
    expect(find.textContaining('ещё не синхронизирован'), findsNothing);
    expect(find.text(_label), findsNothing);
    expect(find.text(_changed), findsOneWidget);
    await t.tap(find.text(_changed));
    await t.pumpAndSettle();
    expect(api.requests.last.queryParameters['account_id'], 321);
    await api.submit(t, 321);
  });

  testWidgets('2.04 После смены оператора старый диалог не получает чужие ЛС', (t) async {
    final local = _Local();
    addTearDown(local.changes.close);
    final api = _Directory()..local = local..documents = Completer<void>();
    await api.open(t);
    await t.tap(find.text(_label));
    await t.pump();
    await t.pump(const Duration(milliseconds: 5));
    expect(api.requests.last.path, '/payment-documents/');
    api.rows = [_row(1, name: 'Смирнов', number: 209)];
    api.owner.switchUser();
    await t.pump();
    api.documents!.complete();
    await t.pumpAndSettle();
    expect(find.textContaining('Доступ изменился'), findsOneWidget);
    expect(find.text(_label), findsNothing);
    expect(find.text(_changed), findsNothing);
    expect(api.created, isNull);
  });

  testWidgets('2.04 Фоновый GET обновляет первую страницу только своей версии', (t) async {
    final api = _Directory();
    final updates = <ListRevalidation>[];
    api.onAccounts = (request) async {
      final subscription = ListRevalidation.of(request)!;
      subscription.start(() => true);
      updates.add(subscription);
      return api.reply(api.rows);
    };
    void publish(int index, String name) {
      updates[index].publish(Response(
        requestOptions: RequestOptions(path: '/accounts/'),
        data: [_row(1, name: name, number: 209)], statusCode: 200,
      ));
    }
    await api.open(t);
    expect(updates, hasLength(1));
    publish(0, 'Смирнов');
    await t.pumpAndSettle();
    expect(find.text(_changed), findsOneWidget);
    expect(updates, hasLength(1));
    api.update(1);
    await t.pumpAndSettle();
    api.update(1);
    await t.pumpAndSettle();
    expect(updates, hasLength(3));
    expect(updates[1].cancelled, isTrue);
    publish(2, 'Смирнов');
    publish(1, 'Устаревший');
    await t.pumpAndSettle();
    expect(find.textContaining('Устаревший'), findsNothing);
    expect(find.text(_changed), findsOneWidget);
  });

  testWidgets('2.04 Временный ID сменился до нажатия, запрос ПД использует подтверждённый', (t) async {
    final local = _Local()..overlay = _row(-7, name: 'Орлов', number: 101);
    addTearDown(local.changes.close);
    final api = _Directory()..rows = []..local = local;
    await api.open(t);
    api.rows = [_row(321, name: 'Смирнов', number: 209)];
    local.permanent = 321;
    local.overlay = api.rows.first;
    await t.tap(find.text(_label));
    await t.pumpAndSettle();
    final documents = api.requests.where((r) => r.path == '/payment-documents/').single;
    expect(documents.queryParameters['account_id'], 321);
    expect(api.requests.where((r) => r.path == '/accounts/321'), hasLength(1));
    await api.submit(t, 321);
  });
}
