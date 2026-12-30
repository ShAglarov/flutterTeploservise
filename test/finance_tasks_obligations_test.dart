import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/tasks/obligations.dart';
import 'package:teploservice_flutter/finance/tasks/screens.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

typedef _Map = Map<String, dynamic>;
const _root = '/tasks/obligations';

class _Api extends FinanceApi {
  _Api() : super(Dio());
  bool rso = false;
  String? checked;
  final reads = <String>[];
  final paths = <RouteSettings>[];
  final writes = <(String, _Map)>[];
  final _Map item = {
    'id': 8,
    'version': 1,
    'recipient': 'Арендодатель',
    'contract': 'А-15',
    'document': 'Счёт 205',
    'basis': 'Аренда офиса',
    'owner_id': 9,
    'kind': 'obligation',
    'amount_cents': 1000000,
    'remaining_cents': 1000000,
    'paid_cents': 0,
    'cancelled': false,
    'due_on': '2026-04-04',
    'remind_days': 3,
    'links': <_Map>[],
    'history': <_Map>[
      {
        'version': 1,
        'action': 'create',
        'due_on': '2026-04-04',
        'owner_id': 9,
        'actor_id': 9,
        'created_at': '2026-04-01T10:00:00',
        'reason': '',
      },
    ],
  };
  final _Map context = {
    'today': '2026-04-01',
    'actor_id': 9,
    'organization_id': 1,
    'can_manage': true,
    'owners': <_Map>[
      {'id': 9, 'name': 'Бухгалтер'},
    ],
  };

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    reads.add(path);
    if (path == '/tasks') {
      checked = query?['check'];
      return {
        ...context,
        'owner_id': 9,
        'timezone': 'Europe/Moscow',
        'checked_at': '2026-04-01T11:00:00',
        'summary': {'total': 1, 'overdue': 0, 'today': 0, 'tomorrow': 0},
        'settings': {'enabled': false},
        'items': <_Map>[
          {
            'id': rso ? 'rso-8-review2-4' : 'obligation-8-check-1',
            'source': rso ? 'rso' : 'obligation',
            'source_id': 8,
            'owner_id': 9,
            'due_on': '2026-04-04',
            'title': rso ? 'Сверка с РСО № 8 · задача 2' : 'Обязательство № 8',
            'action': rso ? 'Открыть сверку с РСО' : 'Сверить оплату',
            'note': 'Сопоставьте с движением в журнале',
          },
        ],
      };
    }
    if (path == _root) {
      return {
        ...context,
        'items': <_Map>[
          {...item},
        ],
      };
    }
    if (path == '$_root/8') return {...context, ...item};
    if (path == '$_root/8/entries') {
      return {
        'version': item['version'],
        'items': <_Map>[
          {
            'entry_id': 74,
            'occurred_on': '2026-04-01',
            'amount_cents': 500000,
            'available_cents': 120001,
            'category': 'Аренда',
            'document': 'Поручение № 7',
          },
        ],
      };
    }
    fail(path);
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    final body = data as _Map;
    writes.add((path, body));
    if (path.endsWith('/change')) item['due_on'] = body['due_on'];
    if (path.endsWith('/link')) {
      item['paid_cents'] = body['amount_cents'];
      item['remaining_cents'] = 1000000 - (body['amount_cents'] as int);
      item['links'] = <_Map>[
        {
          'id': 2,
          'entry_id': 74,
          'occurred_on': '2026-04-01',
          'paid_cents': body['amount_cents'],
          'amount_cents': body['amount_cents'],
          'candidate_ids': [22],
        },
      ];
    }
    item['version']++;
    return {...item};
  }
}

class _Sync extends FinanceSync {
  @override
  bool offline = false;
  @override
  bool denied = false;
  @override
  int get pending => 0;
  @override
  DateTime? get snapshotTime => null;
  final drafts = <String, _Map>{};
  @override
  Future<_Map?> readDraft(String key) async => drafts[key];
  @override
  Future<void> saveDraft(String key, _Map value) async => drafts[key] = value;
  @override
  Future<void> deleteDraft(String key) async => drafts.remove(key);
  @override
  void reconnect() {
    offline = false;
    notifyListeners();
    changed();
  }

  void revoke() {
    denied = true;
    notifyListeners();
    changed();
  }

  @override
  void openQueue(BuildContext context) => fail('Не нужно открывать очередь');
}

Future<_Api> _open(
  WidgetTester t, {
  Widget home = const ObligationsScreen(),
  bool read = true,
  bool manage = true,
  bool narrow = false,
  bool incoming = false,
  bool rso = false,
  _Sync? sync,
  OrganizationFunction mode = OrganizationFunction.both,
}) async {
  final api = _Api()..rso = rso;
  if (incoming) api.item['kind'] = 'incoming';
  addTearDown(api.close);
  if (sync != null) {
    bindFinanceSync(api, sync);
    addTearDown(sync.dispose);
  }
  t.view.physicalSize = Size(narrow ? 320 : 445, 830);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      key: ObjectKey(api),
      overrides: [
        currentOrganizationFunctionProvider.overrideWithBuild((_, _) => mode),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            permissions: {
              'finance.read': read,
              'finance.manage': manage,
              'finance.reconcile': rso,
            },
            isLoaded: true,
          ),
        ),
        financeApiProvider.overrideWithValue(api),
      ],
      child: MaterialApp(
        theme: narrow ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(narrow ? 1.8 : 1)),
          child: child!,
        ),
        home: home,
        onGenerateRoute: (settings) {
          api.paths.add(settings);
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => settings.name == '/finance/obligations'
                ? const ObligationsScreen()
                : Scaffold(
                    appBar: AppBar(),
                    body: Text('Источник ${settings.arguments}'),
                  ),
          );
        },
      ),
    ),
  );
  await t.pumpAndSettle();
  return api;
}

Future<void> _tap(WidgetTester t, String label) async {
  final target = find.text(label);
  if (target.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      target,
      300,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await t.ensureVisible(target.last);
  await t.pumpAndSettle();
  await t.tap(target.last);
  await t.pumpAndSettle();
}

Future<void> _fill(WidgetTester t, String key, String value) async {
  final target = find.byKey(ValueKey('obligation-$key'));
  await t.ensureVisible(target);
  await t.enterText(target, value);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    '№71. Перенос срока на восьмой день с указанием причины и версии',
    (t) async {
      final api = await _open(
        t,
        home: const ObligationsScreen(obligationId: 8),
        incoming: true,
      );
      expect(find.text('Поступление'), findsOneWidget);
      expect(find.textContaining('₽ ₽'), findsNothing);
      await _tap(t, 'Срок и ответственный');
      await _tap(t, 'Срок · 04.04.2026');
      await _tap(t, '9');
      await _tap(t, 'Готово');
      await _fill(t, 'reason', 'Изменение графика');
      await _tap(t, 'Сохранить');
      final (path, body) = api.writes.single;
      expect(path, '$_root/8/change');
      expect(body['due_on'], '2026-04-09');
      expect(body['version'], 1);
      expect(body['owner_id'], 9);
      expect(body['request_id'], isNotEmpty);
      expect(find.textContaining('09.04.2026'), findsWidgets);
      await _tap(t, 'Платёжный календарь');
      expect(api.paths.last.name, '/finance/calendar');
    },
  );

  testWidgets(
    'Вход из задач, защита суммы, частичный зачёт и открытие источника',
    (t) async {
      final api = await _open(t, home: const FinanceTasksScreen());
      await _tap(t, 'Сверить оплату');
      expect(api.paths.single.arguments, 8);
      expect(api.reads.take(3), ['/tasks', '/tasks', '$_root/8']);
      await _tap(t, 'Связать с движением');
      await _tap(t, 'Движение № 74 · 01.04.2026');
      await _fill(t, 'amount', '1200,02');
      await _tap(t, 'Подтвердить связь');
      expect(find.text('Сумма больше доступного остатка'), findsOneWidget);
      expect(api.writes, isEmpty);
      await _fill(t, 'amount', '1200,01');
      await _tap(t, 'Подтвердить связь');
      expect(api.writes.single.$1, '$_root/8/link');
      expect(api.writes.single.$2['amount_cents'], 120001);
      expect(api.writes.single.$2['entry_id'], 74);
      await _tap(t, 'Движение № 74');
      expect(api.paths.last.name, '/finance/entry');
      expect(api.paths.last.arguments, 74);
    },
  );

  testWidgets(
    'Создание поступления без сети, ручное подтверждение после подключения',
    (t) async {
      final sync = _Sync()..offline = true;
      final api = await _open(t, mode: OrganizationFunction.uk, sync: sync);
      await _tap(t, 'Поступление');
      for (final (key, value) in [
        ('recipient', 'Плательщик'),
        ('contract', 'А-18'),
        ('document', 'Акт 1'),
        ('basis', 'Аренда'),
        ('amount', '10000,00'),
      ]) {
        await _fill(t, key, value);
      }
      await _tap(t, 'Сохранить черновик');
      final draft = sync.drafts.values.single;
      expect(draft['amount_cents'], 1000000);
      sync.reconnect();
      await t.pumpAndSettle();
      expect(api.writes, isEmpty);
      await _tap(t, 'Черновик · Поступление');
      await _tap(t, 'Сохранить');
      expect(api.writes.single.$1, _root);
      expect(api.writes.single.$2['kind'], 'incoming');
      expect(api.writes.single.$2['request_id'], draft['request_id']);
      expect(sync.drafts, isEmpty);
    },
  );

  testWidgets(
    'РСО и менеджер без чтения не получают данных. Читатель не меняет документ',
    (t) async {
      expect((await _open(t, mode: OrganizationFunction.rso)).reads, isEmpty);
      expect((await _open(t, read: false)).reads, isEmpty);
      final api = await _open(t, manage: false, narrow: true);
      expect(find.text('Поступление'), findsNothing);
      await _tap(t, 'Открыть запись  ›');
      expect(find.text('Подтвердить связь'), findsNothing);
      expect(find.text('Срок и ответственный'), findsNothing);
      expect(api.writes, isEmpty);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Живое обновление формы сохраняет ввод, чужая версия и отзыв прав блокируют запись',
    (t) async {
      final sync = _Sync();
      final api = await _open(
        t,
        sync: sync,
        home: const ObligationsScreen(obligationId: 8),
      );
      await _tap(t, 'Срок и ответственный');
      await _fill(t, 'reason', 'Новая дата');
      api.item['version'] = 7;
      sync.changed();
      await t.pumpAndSettle();
      expect(find.text('Новая дата'), findsOneWidget);
      await _tap(t, 'Сохранить');
      expect(find.textContaining('новую версию'), findsOneWidget);
      expect(api.writes, isEmpty);
      sync.revoke();
      await t.pumpAndSettle();
      expect(find.text('Новая дата'), findsNothing);
      expect(find.textContaining('Доступ изменился'), findsOneWidget);
    },
  );

  testWidgets('На узком экране форма расхода сохраняет ровно одну копейку', (
    t,
  ) async {
    final api = await _open(t, narrow: true, mode: OrganizationFunction.uk);
    await _tap(t, 'Обязательство');
    for (final (key, value) in [
      ('recipient', 'Арендодатель'),
      ('contract', 'Д-9'),
      ('document', 'Акт 9'),
      ('basis', 'Аренда'),
      ('amount', '0,01'),
    ]) {
      await _fill(t, key, value);
    }
    await _tap(t, 'Сохранить');
    expect(api.writes.single.$2['amount_cents'], 1);
    expect(api.writes.single.$2['kind'], 'obligation');
    expect(t.takeException(), isNull);
  });

  testWidgets(
    '№67. Сверка РСО открывает счёт после проверки версии и права чтения',
    (t) async {
      final api = await _open(
        t,
        home: const FinanceTasksScreen(),
        rso: true,
        manage: false,
      );
      await _tap(t, 'Открыть сверку с РСО');
      expect(api.checked, 'rso-8-review2-4');
      expect(api.paths.single.name, '/finance/rso');
      expect(api.paths.single.arguments, 8);
      final revoked = await _open(
        t,
        home: const FinanceTasksScreen(),
        rso: true,
        read: false,
      );
      await _tap(t, 'Открыть сверку с РСО');
      expect(revoked.paths, isEmpty);
      expect(find.textContaining('Доступ к сверке изменился'), findsOneWidget);
    },
  );
}
