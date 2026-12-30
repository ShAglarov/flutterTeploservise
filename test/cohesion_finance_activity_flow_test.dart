import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/finance/destinations.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_home.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/finance_vault.dart';
import 'package:teploservice_flutter/finance/finance_widgets.dart';
import 'package:teploservice_flutter/finance/journal/screens.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

typedef _Row = Map<String, dynamic>;

const _homes = {42: 'Садовая', 19: 'Морская', 27: 'Новая'};
// Независимые контрольные числа. Деление и округление выполняет форма.
const _shares = {19: 33334, 27: 33333, 42: 33333};
const _today = '2026-01-03';
const _stamp = '2026-01-03T11:25:00Z';
const _company = 'Учебная УК';
const _opening = 100000;

_Row _flow(int amount) => {
  'gross_income_cents': 0,
  'income_cents': 0,
  'gross_expense_cents': amount,
  'expense_cents': amount,
  'refund_expense_cents': 0,
  'refund_income_cents': 0,
  'transfer_in_cents': 0,
  'transfer_out_cents': 0,
  'change_cents': -amount,
};

/// Подставной HTTP-контур на один расход. До поступления команды запись
/// отсутствует и в журнале, и в ФХД. Версия получает собственную копию JSON.
class _Server implements HttpClientAdapter {
  final calls = <RequestOptions>[];
  final versions = <_Row>[];
  final accepted = <String, _Row>{};
  bool loseReply = false;
  bool closed = true;
  int revision = 0;
  String reportStamp = _stamp;
  Completer<void>? reportReply;
  Completer<void>? pdf;
  final unexpected = <String>[];

  List<RequestOptions> requests(String path, {String method = 'GET'}) => calls
      .where((c) => c.path == '/finance$path' && c.method == method)
      .toList();
  _Row? get command => accepted.values.singleOrNull;
  int get amount => command?['amount_cents'] ?? 0;
  _Row get account => {
    'id': 3,
    'kind': 'cash',
    'name': 'Касса',
    'active': true,
    'balance_cents': _opening - amount,
    'available_cents': _opening - amount,
    'opening_cents': _opening,
    'restricted_cents': 0,
    'opening_date': '2025-01-01',
    'assignee_ids': [],
    'details': {},
  };
  List<_Row> get shares => [
    if (command != null)
      for (final id in (command!['house_rule']['house_ids'] as List))
        {'house_id': id, 'amount_cents': _shares[id]},
  ];

  _Row get entry => {
    ...command!,
    'id': 818,
    'account_name': 'Касса',
    'organization_name': _company,
    'delta_cents': -amount,
    'source': 'manual',
    'status': 'posted',
    'actor_name': 'Оператор',
    'balance_before_cents': _opening,
    'balance_after_cents': _opening - amount,
    'timezone': 'Europe/Moscow',
    'created_at': _stamp,
    'details': {'document': command!['document'], 'allocations': shares},
  };

  _Row get overview => {
    'organization_name': _company,
    'today': _today,
    'from_date': '2025-12-01',
    'to_date': _today,
    'timezone': 'Europe/Moscow',
    'updated_at': _stamp,
    'accounts': [account],
    'current': {
      'balance_cents': _opening - amount,
      'available_cents': _opening - amount,
      'restricted_cents': 0,
      'reserved_cents': 0,
      'transit_cents': 0,
      'unconfirmed_count': 0,
    },
    'period': {
      ..._flow(amount),
      'opening_cents': _opening,
      'closing_cents': _opening - amount,
      'started_cents': 0,
      'transfer_cents': 0,
      'incomes': [],
      'expenses': [
        if (command != null)
          {'category': command!['category'], 'amount_cents': amount},
      ],
    },
    'attention': {'transit_count': 0, 'unallocated_count': 0, 'bank_count': 0},
    'recent': [if (command != null) entry],
  };

  _Row report(int year) {
    final row = command;
    final included =
        row != null && DateTime.parse(row['occurred_on']).year == year;
    final spent = included ? amount : 0;
    final start = year == 2025 ? _opening : 0;
    return {
      'organization_id': 9,
      'organization_name': _company,
      'year': year,
      'today': _today,
      'generated_at': reportStamp,
      'from_date': '$year-01-01',
      'to_date': '$year-12-31',
      'snapshot': '$year-$spent-$closed',
      'latest_version': versions.where((v) => v['year'] == year).length,
      'has_movements': included,
      'complete': true,
      'warnings': [],
      'totals': _flow(spent),
      'reconciliation': {
        'opening_cents': start,
        'closing_cents': start - spent,
        'difference_cents': 0,
        'added_cents': 0,
      },
      'accrual_note': 'Учебные начисления',
      'directions': [
        if (included) {'label': 'УК', ..._flow(spent)},
      ],
      'categories': [
        if (included) {'label': row['category'], ..._flow(spent)},
      ],
      'months': [
        if (included) {'label': 'Декабрь', 'payroll_cents': 0, ..._flow(spent)},
      ],
      'periods': [
        {'id': 10, 'through': '$year-12-31', 'active': closed},
      ],
      'houses': [
        if (included)
          for (final share in shares)
            {
              'house_id': share['house_id'],
              'label': _homes[share['house_id']],
              'totals': _flow(share['amount_cents']),
              'receipt_maintenance': _flow(0),
              'directions': [],
              'services': [],
              'accruals': [],
            },
      ],
      'unallocated': _flow(0),
      'distributions': [
        if (included)
          {
            'method': row['house_rule']['method'],
            'rule_version': row['house_rule']['version'],
            'entry_id': entry['id'],
            'occurred_on': row['occurred_on'],
            'kind': row['kind'],
            'amount_cents': spent,
            'unallocated_cents': 0,
            'shares': shares,
          },
      ],
      'origins': [
        if (included)
          {
            'month': '2025-12',
            'source': 'Ручной ввод',
            'kind': 'Расход',
            'category': row['category'],
            'delta_cents': -spent,
            'entry_ids': [entry['id']],
          },
      ],
    };
  }

  _Row publish(String reason) {
    final frozen = report(2025);
    final version = <String, dynamic>{
      'id': 910 + versions.length,
      'version': versions.length + 1,
      'year': 2025,
      'organization_id': 9,
      'actor_id': 30,
      'created_at': _stamp,
      'reason': reason,
      'exceptions': [],
      'snapshot': frozen['snapshot'],
      'periods': frozen['periods'],
      'changes': [],
      'report': frozen,
    };
    versions.insert(0, version);
    return version;
  }

  ResponseBody _json(Object body, [int status = 200]) =>
      ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    if (stream != null) await stream.drain<void>();
    final query = options.queryParameters;
    final year = query['year'] as int? ?? 2025;
    final route = '${options.method} ${options.path}';
    switch (route) {
      case 'GET /finance/changes':
        return _json({
          'revision': '$revision',
          'changed': query['since'] != null && query['since'] != '$revision',
        });
      case 'GET /finance/context':
        return _json({
          'organization_id': 9,
          'enabled': true,
          'permissions': ['finance.read', 'finance.post'],
        });
      case 'GET /finance/journal/overview':
        return _json(overview);
      case 'GET /finance/journal/options':
        return _json({
          'today': _today,
          'staff': [],
          'both': false,
          'accounts': [account],
          'houses': [
            for (final home in _homes.entries)
              {'id': home.key, 'name': home.value},
          ],
        });
      case 'POST /finance/journal/manual':
        final body = options.data as _Row;
        final key = body['request_id'] as String;
        accepted.putIfAbsent(key, () => jsonDecode(jsonEncode(body)) as _Row);
        if (loseReply) return _json({}, 504);
        return _json({'entry_id': 818});
      case 'GET /finance/journal/entries/818':
        return _json(entry);
      case 'GET /finance/journal/entries':
        final date = command?['occurred_on'] as String?;
        final present =
            date != null &&
            date.compareTo(query['from_date']) >= 0 &&
            date.compareTo(query['to_date']) <= 0;
        final spent = present ? amount : 0;
        return _json({
          'items': [if (present) entry],
          'total': present ? 1 : 0,
          'accounts': [account],
          'today': _today,
          'snapshot': 73,
          'totals': {'in_cents': 0, 'out_cents': spent, ..._flow(spent)},
        });
      case 'GET /finance/activity':
        final reply = reportReply;
        if (reply != null) await reply.future;
        return _json(report(year));
      case 'GET /finance/activity/versions':
        return _json([
          for (final v in versions)
            if (v['year'] == year) {...v}..remove('report'),
        ]);
      case 'POST /finance/activity/versions':
        final body = options.data as _Row;
        if (body['expected_version'] != versions.length ||
            body['snapshot'] != report(2025)['snapshot']) {
          return _json({'detail': 'Данные изменились'}, 409);
        }
        return _json(publish(body['reason']));
    }
    if (options.method == 'GET' &&
        options.path.startsWith('/finance/journal/results/')) {
      final key = options.path.split('/').last;
      return accepted.containsKey(key)
          ? _json({'entry_id': 818, 'request_id': key})
          : _json({}, 404);
    }
    for (final v in versions) {
      final path = 'GET /finance/activity/versions/${v['id']}';
      if (route == path) return _json(v);
      if (route == '$path/compare') {
        return _json({
          'organization_id': 9,
          'year': v['year'],
          'version': v['version'],
          'snapshot': report(2025)['snapshot'],
          'changes': [
            {'label': 'Период открыт повторно', 'before': 1, 'after': 0},
          ],
        });
      }
      if (route == '$path/pdf') {
        if (pdf != null) await pdf!.future;
        return ResponseBody.fromBytes(
          utf8.encode('%PDF-1.7\n%version-${v['id']}'),
          200,
        );
      }
    }
    unexpected.add(route);
    return _json({}, 404);
  }

  @override
  void close({bool force = false}) {}
}

final _connection = NotifierProvider<_Offline, bool>(_Offline.new);

class _Offline extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      'finance.read': true,
      'finance.post': true,
      'finance.export': true,
      'finance.manage': true,
    },
  );

  @override
  Future<void> loadFromServer() async {}

  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

class _Flow extends NavigatorObserver {
  _Flow(this.t);
  final WidgetTester t;
  final server = _Server();
  final saves = <MethodCall>[];
  final rights = _Rights();
  late final ProviderContainer container;
  FinanceSync get sync => financeSyncFor(container.read(financeApiProvider))!;

  TransitionRoute<dynamic>? _top;
  TransitionRoute<dynamic>? _previous;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    _top = topRoute is TransitionRoute ? topRoute : null;
    _previous = previousTopRoute is TransitionRoute ? previousTopRoute : null;
  }

  // Уходящий экран может показывать индикатор до окончания перехода.
  bool get transitioning =>
      _top?.animation?.isAnimating == true ||
      _previous?.animation?.isAnimating == true;

  Future<void> run(Future<void> Function() steps) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(820, 1850);
    final folder = Directory.systemTemp.createTempSync('cohesion-f08-');
    const storage = MethodChannel('plugins.flutter.io/path_provider');
    const picker = MethodChannel('miguelruivo.flutter.plugins.filepicker');
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(storage, (_) async => folder.path);
    messenger.setMockMethodCallHandler(picker, (call) async {
      saves.add(call);
      return 'saved';
    });
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/api/v1'))
      ..httpClientAdapter = server;
    container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        currentOrganizationProvider.overrideWithBuild((_, _) => 9),
        currentOrganizationFunctionProvider.overrideWithBuild(
          (_, _) => OrganizationFunction.uk,
        ),
        offlineIdentityProvider.overrideWithBuild(
          (_, _) => (org: 9, user: 30, suffix: '_demo', folder: 'demo9'),
        ),
        isOfflineProvider.overrideWith((ref) => ref.watch(_connection)),
        canReadOfflineProvider.overrideWithValue(true),
        canEditOfflineProvider.overrideWithValue(true),
        permissionStateProvider.overrideWith(() => rights),
      ],
    );
    try {
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            navigatorObservers: [this],
            onGenerateRoute: financeRoute,
            home: const FinanceHome(initial: MoneyPage.overview),
          ),
        ),
      );
      await settle();
      await steps();
      checkCommand();
      expect(server.unexpected, isEmpty);
      expect(t.takeException(), isNull);
    } finally {
      if (server.pdf != null && !server.pdf!.isCompleted) {
        server.pdf!.complete();
      }
      try {
        await t.pumpWidget(const SizedBox.shrink());
        container.dispose();
        await t.pump();
        // Дождаться завершения записи в общее хранилище перед удалением каталога.
        bool drained = false;
        unawaited(
          FinanceVault.withSnapshots(() async {
            await FinanceVault(scope: 'test-sentinel').keys('');
          }).then((_) => drained = true),
        );
        await settle(() => drained);
      } finally {
        dio.close(force: true);
        messenger.setMockMethodCallHandler(storage, null);
        messenger.setMockMethodCallHandler(picker, null);
        folder.deleteSync(recursive: true);
        t.view.reset();
      }
    }
  }

  // Реальные файлы и compute завершаются вне часов виджета. Пока ждём
  // данные, пропускаем события ОС и обрабатываем готовые кадры, не запуская
  // новые live-опросы каждые 750 мс виртуального времени. Продвигаем
  // только смену маршрута и обычные анимации после загрузки.
  Future<void> settle([bool Function()? until]) async {
    final elapsed = Stopwatch()..start();
    var step = Duration.zero;
    var animated = Duration.zero;
    do {
      await t.pump(step);
      final error = t.takeException();
      if (error != null) throw error;
      final animatingUi = until == null && !loading;
      if (until?.call() ?? (animatingUi && !t.binding.hasScheduledFrame)) {
        return;
      }
      if ((transitioning || animatingUi) &&
          animated < const Duration(seconds: 2)) {
        step = const Duration(milliseconds: 80);
        animated += step;
        continue;
      }
      step = Duration.zero;
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
    } while (elapsed.elapsed < const Duration(seconds: 15));
    fail(
      'Ожидание экрана ${elapsed.elapsed}, анимации $animated, '
      'загрузка $loading, кадр ${t.binding.hasScheduledFrame}. $diagnostics',
    );
  }

  bool get loading =>
      find.byType(CircularProgressIndicator).evaluate().isNotEmpty ||
      find.byType(LinearProgressIndicator).evaluate().isNotEmpty;

  String get diagnostics =>
      '${server.unexpected} / ${server.calls.map((c) => c.path).toSet()} / ${t.widgetList<Text>(find.byType(Text)).map((w) => w.data).join(", ")}';

  Future<void> tap(Object label, {bool wait = true}) async {
    final matcher = label is Finder ? label : find.text(label as String);
    if (matcher.evaluate().isEmpty) fail('Нет кнопки $label. $diagnostics');
    final finder = matcher.first;
    await t.ensureVisible(finder);
    await t.pump();
    await t.tap(finder);
    if (wait) await settle();
  }

  void check(String label, int cents, {Finder? within}) {
    final row = within == null
        ? find.text(label)
        : find.descendant(of: within, matching: find.text(label));
    expect(row, findsOneWidget);
    final wrap = find.ancestor(of: row, matching: find.byType(Wrap)).first;
    expect(
      find.descendant(of: wrap, matching: find.text(formatMoney(cents))),
      findsOneWidget,
      reason: label,
    );
  }

  Future<void> expense() async {
    check('Расходы', 0);
    check('На конец', 100000);
    await tap(find.byTooltip('Новая операция'));
    await tap('Прочий расход');
    await tap(find.textContaining('Дата факта ·'));
    await tap(find.byTooltip('Previous month'));
    await tap('10');
    await tap('OK');
    for (final item in {
      'amount': '1 000',
      'counterparty': 'Подрядчик',
      'document': 'Акт № 5',
      'description': 'Общая услуга',
      'reason': 'Работы по договору',
    }.entries) {
      final field = find.byKey(ValueKey(item.key));
      await t.ensureVisible(field);
      await t.enterText(field, item.value);
    }
    await tap('Требует распределения');
    await tap('Управление домами');
    await tap('Поровну между домами');
    for (final name in _homes.values) {
      await tap(name);
    }
    await tap('Проверить');
    for (final pair in _shares.entries) {
      expect(
        find.text(
          '${_homes[pair.key]} (№ ${pair.key}) · ${formatMoney(pair.value)}',
        ),
        findsOneWidget,
      );
    }
    expect(find.text('Не распределено · ${formatMoney(0)}'), findsOneWidget);
    expect(server.requests('/journal/manual', method: 'POST'), isEmpty);
    expect(server.accepted, isEmpty);
  }

  String checkCommand() {
    final body =
        server.requests('/journal/manual', method: 'POST').single.data as _Row;
    expect(body['request_id'], isNotEmpty);
    expect(body['kind'], 'expense');
    expect(body['direction'], 'uk');
    expect(body['category'], 'Прочие расходы');
    expect(body['amount_cents'], 100000);
    expect(body['account_id'], 3);
    expect(body['occurred_on'], '2025-12-10');
    expect(body['house_rule'], {
      'method': 'equal',
      'version': 1,
      'house_ids': [19, 27, 42],
    });
    expect(body.containsKey('house_id'), isFalse);
    expect(server.accepted, hasLength(1));
    return body['request_id'];
  }

  Future<void> back() async {
    await t.pageBack();
    await settle();
  }

  Future<void> openEntry(String button) async {
    await tap(button, wait: false);
    // Заголовок с номером виден ещё до загрузки самой записи.
    await settle(
      () =>
          find.text('Операция № 818').evaluate().isNotEmpty &&
          find.text('Дом № ${_shares.keys.first}').evaluate().isNotEmpty,
    );
    await settle();
  }

  Future<void> confirmInterrupted() async {
    server.loseReply = true;
    await tap('Провести операцию');
    final key = checkCommand();
    expect(find.text('Нет подтверждения'), findsOneWidget);
    expect(sync.pending, 0);
    // Только штатный live-опрос восстанавливает связь.
    await t.pump(const Duration(seconds: 1));
    await settle();
    expect(sync.offline, isFalse);
    await openEntry('Проверить результат');
    expect(server.requests('/journal/results/$key'), hasLength(1));
    expect(find.text('Операция № 818'), findsOneWidget);
    for (final share in _shares.entries) {
      check('Дом № ${share.key}', share.value);
    }
    await back();
    check('Расходы', 100000);
    check('На конец', 0);
    await tap(find.byTooltip('Новая операция'));
    await tap('Проверить результат по номеру');
    await t.enterText(find.byType(TextField).first, key);
    await openEntry('Проверить');
    expect(server.requests('/journal/results/$key'), hasLength(2));
    expect(find.text('Операция № 818'), findsOneWidget);
    await back();
    expect(checkCommand(), key);
    check('Расходы', 100000);
    check('На конец', 0);
  }

  Future<void> activity() async {
    await tap('Ещё');
    await tap('Годовые отчёты');
    await tap(find.byKey(const ValueKey('year-activity')));
    expect(server.requests('/activity').first.queryParameters, isEmpty);
    check('Выплаты', 100000);
    check('На начало периода', 100000);
    check('На конец периода', 0);
  }

  Future<void> yearAndJournal() async {
    await tap(find.byTooltip('Предыдущий год'));
    expect(server.requests('/activity').last.queryParameters, {'year': 2024});
    expect(find.text('За период нет движений.'), findsOneWidget);
    check('Выплаты', 0);
    await journal(2024);
    await tap(find.byTooltip('Следующий год'));
    expect(server.requests('/activity').last.queryParameters, {'year': 2025});
    expect(find.text('За период нет движений.'), findsNothing);
    check('Выплаты', 100000);
    await tap('Доли общих операций');
    check('Расход № 818 · 10.12.2025', 100000);
    for (final share in _shares.entries) {
      check('${_homes[share.key]} (№ ${share.key})', share.value);
    }
    check('Не распределено', 0);
    await tap('Доли общих операций');
    await tap('Проводки по источникам');
    check('2025-12 · Ручной ввод · Расход', -100000);
    expect(find.text('Прочие расходы · № 818'), findsOneWidget);
    await tap('Проводки по источникам');
    for (final section in {
      'Месяцы': 'Декабрь',
      'Статьи': 'Прочие расходы',
      'Направления': 'УК',
    }.entries) {
      await tap(section.key);
      expect(find.text(section.value), findsOneWidget);
      check('Выплаты', 100000);
    }
    await tap('Дома');
    for (final share in _shares.entries) {
      final title = find.text(_homes[share.key]!);
      await t.scrollUntilVisible(
        title,
        350,
        scrollable: find.byType(Scrollable).first,
      );
      final card = find
          .ancestor(of: title, matching: find.byType(FinancePanel))
          .first;
      await settle();
      expect(
        find.descendant(of: card, matching: find.text(_homes[share.key]!)),
        findsOneWidget,
      );
      check('Выплаты', share.value, within: card);
    }
    await tap('Итоги');
    await journal(2025);
    check('Выплаты', 100000);
  }

  Future<void> journal(int year) async {
    if (find.text('Проверить данные').evaluate().isNotEmpty) {
      await tap('Проверить данные');
    }
    final start = server.requests('/journal/entries').length;
    await tap('Журнал операций');
    final query = server.requests('/journal/entries')[start].queryParameters;
    expect(query['from_date'], '$year-01-01');
    expect(query['to_date'], '$year-12-31');
    if (year == 2024) {
      expect(find.text('Операций по этим условиям нет'), findsOneWidget);
      expect(find.textContaining('Прочие расходы'), findsNothing);
    } else {
      expect(find.textContaining('Прочие расходы'), findsWidgets);
    }
    // Предыдущий отчёт виден и во время перезагрузки. Задерживаем ответ
    // до закрытия маршрута и отличаем новый снимок по времени формирования.
    final before = server.requests('/activity').length;
    final route = ModalRoute.of(t.element(find.byType(JournalScreen)))!;
    var closed = false;
    unawaited(route.completed.then((_) => closed = true));
    final reply = server.reportReply = Completer<void>();
    final time = year == 2024 ? '11:26' : '11:27';
    final updated = find.text(
      'Сформирован 03.01.2026 в $time по времени организации.',
    );
    try {
      await t.pageBack();
      await settle(() => closed);
      await settle(() => server.requests('/activity').length > before);
      expect(server.requests('/activity').last.queryParameters, {'year': year});
      expect(updated, findsNothing);
    } finally {
      server.reportStamp = '2026-01-03T$time:00Z';
      server.reportReply = null;
      reply.complete();
    }
    await settle(
      () =>
          updated.evaluate().isNotEmpty &&
          find.byType(LinearProgressIndicator).evaluate().isEmpty,
    );
    expect(updated, findsOneWidget);
    expect(find.text('Предпросмотр за $year год'), findsOneWidget);
    expect(server.requests('/activity').length, greaterThan(before));
    expect(server.requests('/activity').last.queryParameters, {'year': year});
    check('Выплаты', year == 2024 ? 0 : 100000);
  }

  Future<void> archive() async {
    await tap('Версии отчёта · 0');
    await tap('Зафиксировать версию');
    const reason = 'Годовой отчёт УК';
    await t.enterText(find.byType(TextField).first, reason);
    server.publish('Другой сотрудник');
    server.revision++;
    await t.pump(const Duration(seconds: 1));
    await settle(
      () => find.textContaining('Сверьте новый расчёт').evaluate().isNotEmpty,
    );
    await tap('Подтвердить выпуск');
    expect(server.requests('/activity/versions', method: 'POST'), isEmpty);
    await tap('Принять новый расчёт');
    await tap('Подтвердить выпуск');
    await settle(() => find.text('Версия № 2').evaluate().isNotEmpty);
    final body =
        server.requests('/activity/versions', method: 'POST').single.data
            as _Row;
    expect(body['request_id'], isNotEmpty);
    expect(body['year'], 2025);
    expect(body['reason'], reason);
    expect(body['snapshot'], '2025-100000-true');
    expect(body['expected_version'], 1);
    expect(find.text('Версия № 2 сохранена за 2025 год.'), findsOneWidget);
    server.closed = false;
    server.revision++;
    await t.pump(const Duration(seconds: 1));
    const reopened = '№ 10 · Открыто повторно по 31.12.2025';
    await settle(() => find.text(reopened).evaluate().isNotEmpty);
    await tap('Версия № 2');
    expect(server.requests('/activity/versions/911'), hasLength(1));
    expect(find.text('Архив · 2025 год · версия № 2'), findsOneWidget);
    final archived = find
        .ancestor(
          of: find.text('Архив · 2025 год · версия № 2'),
          matching: find.byType(Column),
        )
        .first;
    check('Выплаты', 100000, within: archived);
    expect(
      find.descendant(of: archived, matching: find.text(reopened)),
      findsNothing,
    );
    expect(find.text(reopened), findsOneWidget);
    expect(
      find.descendant(
        of: archived,
        matching: find.text('№ 10 · Закрыто по 31.12.2025'),
      ),
      findsOneWidget,
    );
    await tap('Сравнить с текущим расчётом');
    await tap('С текущим расчётом · 1');
    expect(find.textContaining('Период открыт повторно'), findsOneWidget);
    expect(server.requests('/activity/versions/911/compare'), hasLength(1));
  }

  Future<void> pdf() async {
    const button = 'Сохранить архивный PDF';
    const path = '/activity/versions/911/pdf';
    await tap(button);
    expect(server.requests(path).single.queryParameters, isEmpty);
    expect(server.requests('/activity/export/pdf'), isEmpty);
    expect(saves.single.arguments['fileName'], 'ФХД_9_2025_v2.pdf');
    expect(
      saves.single.arguments['bytes'],
      utf8.encode('%PDF-1.7\n%version-911'),
    );
    expect(find.text('Архивный PDF версии № 2 сохранён.'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await settle();
    container.read(_connection.notifier).set(true);
    await settle();
    expect(sync.offline, isTrue);
    await tap(button);
    expect(server.requests(path), hasLength(1));
    expect(saves, hasLength(1));
    container.read(_connection.notifier).set(false);
    await settle();
    server.pdf = Completer<void>();
    await tap(button, wait: false);
    await settle(() => server.requests(path).length == 2);
    container.read(currentOrganizationProvider.notifier).set(10);
    await t.pump();
    server.pdf!.complete();
    await settle();
    expect(find.textContaining('Раздел недоступен'), findsOneWidget);
    expect(find.textContaining('Архив · 2025'), findsNothing);
    expect(find.text(button), findsNothing);
    expect(saves, hasLength(1));
  }

  Future<void> draft() async {
    container.read(_connection.notifier).set(true);
    await settle();
    expect(sync.offline, isTrue);
    await tap('Сохранить на проверку');
    await settle(
      () => sync.pending == 1 && find.text('Готово').evaluate().isNotEmpty,
    );
    await tap('Готово');
    final previous = sync;
    container.invalidate(financeApiProvider);
    await settle(
      () => sync.pending == 1 && find.text('На конец').evaluate().isNotEmpty,
    );
    expect(identical(previous, sync), isFalse);
    expect(find.textContaining('Без сети'), findsWidgets);
    expect(sync.snapshotFor(['/journal/overview']), isNotNull);
    check('Расходы', 0);
    check('На конец', 100000);
    container.read(_connection.notifier).set(false);
    await settle(
      () => !sync.offline && sync.snapshotFor(['/journal/overview']) == null,
    );
    await settle();
    expect(sync.offline, isFalse);
    expect(sync.snapshotFor(['/journal/overview']), isNull);
    await tap('На проверке · 1');
    await tap('Отправить');
    expect(server.requests('/journal/manual', method: 'POST'), isEmpty);
    expect(server.accepted, isEmpty);
    await tap('Подтвердить отправку');
    await settle(
      () =>
          sync.pending == 0 &&
          find.text('Операция отправлена.').evaluate().isNotEmpty,
    );
    checkCommand();
    expect(server.requests('/context'), hasLength(1));
    await back();
    check('Расходы', 100000);
    check('На конец', 0);
  }

  Future<void> denied() async {
    await tap('Версии отчёта · 1');
    await tap('Версия № 1');
    expect(find.text('Архив · 2025 год · версия № 1'), findsOneWidget);
    server.pdf = Completer<void>();
    await tap('Сохранить архивный PDF', wait: false);
    await settle(
      () => server.requests('/activity/versions/910/pdf').isNotEmpty,
    );
    rights.revoke();
    await t.pump();
    server.pdf!.complete();
    await settle();
    expect(find.textContaining('Раздел недоступен'), findsOneWidget);
    expect(find.textContaining('Архив · 2025'), findsNothing);
    expect(find.text('Сохранить архивный PDF'), findsNothing);
    expect(saves, isEmpty);
  }
}

void main() {
  // У FinanceVault общая цепочка файловых операций в одном изоляте.
  // Обе независимые сессии работают в одной зоне часов виджетов.
  testWidgets(
    'F08 · Расход до и после обрыва связи, журнал, годовая ФХД и архив',
    (t) async {
      final offline = _Flow(t);
      await offline.run(() async {
        await offline.expense();
        await offline.draft();
        offline.server.publish('Учебный отчёт');
        await offline.activity();
        await offline.denied();
      });
      final online = _Flow(t);
      await online.run(() async {
        await online.expense();
        await online.confirmInterrupted();
        await online.activity();
        await online.yearAndJournal();
        await online.archive();
        await online.pdf();
      });
    },
  );
}
