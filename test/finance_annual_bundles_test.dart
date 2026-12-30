import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/annual/screens.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/year_reports.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

typedef _Json = Map<String, dynamic>;
const _root = '/annual/bundles';
const _date = '2026-03-26T14:00:00Z';
const _who = {'actor_id': 9, 'created_at': _date};
const _period = {'id': 12, 'through': '2025-12-31', ..._who};
const _account = {
  'id': 73,
  'version': 4,
  'mode': 'full',
  'status': 'prepared',
  ..._who,
};
const _totals = {'income_cents': 51000, 'expense_cents': 12345};
const _shared = {
  'unallocated_cents': 1234,
  'rules': [
    {
      'entry_id': 567,
      'occurred_on': '2025-12-03',
      'method': 'equal',
      'rule_version': 3,
      'shares': [
        {'house_id': 14, 'amount_cents': 5001},
      ],
      'unallocated_cents': 0,
    },
  ],
  'sources': [
    {
      'month': '2025-12',
      'source': 'Банк',
      'kind': 'Расход',
      'delta_cents': -12345,
    },
  ],
};
const _fresh = {
  'house_ids': [],
  'periods': false,
  'accounting': false,
  'activity': false,
  'roster': false,
};
const _houses = [
  {
    'house_id': 14,
    'address': 'Садовая, дом 1',
    'managed': true,
    'versions': [
      {'version': 2, 'created_at': _date, 'missing': 0, 'warnings': 0},
    ],
  },
];
_Json _record(int id) => {
  'organization_id': 7,
  'year': 2025,
  'id': id,
  'version': id,
  'reason': 'Причина $id',
  'status': 'released',
  'previous_id': id == 1 ? null : id - 1,
  ..._who,
  'selection': {
    'houses': [],
    'account_id': 73,
    'register_source': 'Регистр № $id',
  },
  'gaps': [],
  'events': [],
  'periods': [_period],
  'ready': 1,
  'managed': 1,
  'omitted': [],
  'questions': '',
  'account': {
    ..._account,
    'revision': '4/2023',
    'register_source': 'Регистр № $id',
    'period': '2025 год',
    'rows': [
      {
        'code': '1600',
        'label': 'Актив',
        'amounts_cents': [800000000],
        'columns': ['31.12.2025'],
      },
    ],
  },
  'activity': {
    'id': null,
    'version': id,
    'from_date': '2025-01-01',
    'to_date': '2025-12-31',
    'totals': _totals,
    'months': [],
    'accrued_cents': 15000,
    'warnings': [],
    'exceptions': [],
    ..._who,
  },
  'distribution': _shared,
  'houses': [
    {
      'house_id': 14,
      'address': 'Садовая, дом 1',
      'version': 2,
      ..._who,
      'ready': true,
      'from_date': '2025-01-01',
      'to_date': '2025-12-31',
      'document': 'Договор № 5',
      'expense_cents': 12345,
      'common_cents': 5001,
      'repair_cents': 900,
      'gaps': [],
      'notices': [],
      'works': [],
    },
  ],
  'changes': [
    {
      'source': 'activity',
      'unit': 'cents',
      'label': 'Декабрь · поступило',
      'before': 100,
      'after': 155,
    },
  ],
};

class _Api extends FinanceApi {
  _Api() : super(Dio());
  String token = 'v1';
  final logs = <String>[];
  final posts = <_Json>[];
  final downloads = <(String, int?)>[];
  bool revoke = false;
  int latest = 2;

  @override
  Future<dynamic> get(String path, {_Json? query}) async {
    logs.add(path);
    if (revoke) {
      final request = RequestOptions(path: path);
      throw DioException(
        requestOptions: request,
        response: Response(requestOptions: request, statusCode: 403),
      );
    }
    if (path == _root) {
      return {
        'organization_id': 7,
        'year': 2025,
        'today': '2026-04-04',
        'base_id': latest,
        'token': token,
        'function': 'both',
        'accounts': [_account],
        'activities': [],
        'houses': _houses,
        'history': [for (int i = latest; i > 0; i--) _record(i)],
        'freshness': {..._fresh, 'activity': token != 'v1'},
        'warnings': [],
        'periods': [_period],
        'activity_totals': _totals,
        'distribution': _shared,
      };
    }
    if (path.endsWith('/current')) return {..._fresh, 'periods': true};
    if (path.endsWith('/compare')) {
      return {
        'before': _record(1),
        'after': _record(3),
        'changes': _record(3)['changes'],
      };
    }
    return _record(int.parse(path.split('/').last));
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    posts.add(data as _Json);
    if (path.endsWith('/events')) {
      return [
        {...data, ..._who},
      ];
    }
    return {..._record(++latest), 'status': data['status']};
  }

  @override
  Future<Uint8List> bytes(String path, {_Json? query}) async {
    downloads.add((path, query?['house_id'] as int?));
    throw DioException(requestOptions: RequestOptions(path: path));
  }
}

class _Sync extends FinanceSync {
  _Sync(_Api api) {
    bindFinanceSync(api, this);
    addTearDown(dispose);
  }
  final storage = <String, _Json>{};
  bool failWrites = false;
  int attempts = 0;
  @override
  bool offline = false;
  @override
  bool denied = false;
  @override
  int get pending => 0;
  @override
  DateTime? get snapshotTime => null;
  @override
  Future<void> saveDraft(String key, _Json data) async {
    attempts++;
    if (failWrites) throw StateError('Ошибка записи');
    storage[key] = data;
  }

  @override
  Future<_Json?> readDraft(String key) async => storage[key];
  @override
  Future<void> deleteDraft(String key) async {
    storage.remove(key);
  }

  @override
  void openQueue(BuildContext context) {}
  @override
  void reconnect() {
    offline = false;
    notifyListeners();
    changed();
  }
}

Future<void> _mount(
  WidgetTester tester,
  _Api api, {
  bool compact = false,
  double? scale,
  bool manage = true,
  bool export = true,
  bool read = true,
  OrganizationFunction mode = OrganizationFunction.both,
  bool landing = false,
}) async {
  tester.view.physicalSize = compact
      ? const Size(320, 640)
      : const Size(940, 920);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        currentOrganizationProvider.overrideWithBuild((_, _) => 7),
        currentOrganizationFunctionProvider.overrideWithBuild((_, _) => mode),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            isAdmin: true,
            permissions: {
              'finance.read': read,
              'finance.manage': manage,
              'finance.export': export,
            },
          ),
        ),
      ],
      child: MaterialApp(
        theme: compact ? ThemeData.dark() : ThemeData.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale ?? (compact ? 1.8 : 1))),
          child: child!,
        ),
        home: landing
            ? YearReports(canManage: manage, canExport: export)
            : const AnnualBundleScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _show(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    final list = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    tester.state<ScrollableState>(list).position.jumpTo(0);
    await tester.pumpAndSettle();
    if (target.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        target,
        160,
        scrollable: list,
        maxScrolls: 60,
      );
    }
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label);
  await _show(tester, target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String hint, String value) async {
  final target = find.widgetWithText(TextFormField, hint);
  await _show(tester, target);
  await tester.enterText(target, value);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('3.05 · выйти без сохранения можно только один раз', (
    tester,
  ) async {
    final api = _Api();
    final live = _Sync(api)..failWrites = true;
    await _mount(tester, api, landing: true);
    await _tap(tester, 'Общий комплект за год');
    await _type(tester, 'Например, исправление акта декабря', 'Правки');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final exit = find.widgetWithText(FilledButton, 'Выйти без сохранения');
    final accept = tester.widget<FilledButton>(exit).onPressed!;
    accept();
    accept();
    await tester.pumpAndSettle();
    expect(find.byType(AnnualBundleScreen), findsNothing);
    expect(find.byType(YearReports), findsOneWidget);
    expect(live.storage, isEmpty);
    expect(api.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('3.05 · отмена и смена УК в годовом комплекте', (
    tester,
  ) async {
    final api = _Api();
    final live = _Sync(api)
      ..offline = true
      ..failWrites = true;
    await _mount(tester, api, compact: true, scale: 1.5);
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(AnnualBundleScreen)),
      listen: false,
    );
    await _type(tester, 'Например, исправление акта декабря', 'Правка комплекта');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final exit = find.widgetWithText(FilledButton, 'Выйти без сохранения');
    expect(exit.hitTestable(), findsOneWidget);
    expect(live.attempts, isPositive);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(find.text('Правка комплекта'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final stale = tester.widget<FilledButton>(exit).onPressed!;
    scope.read(currentOrganizationProvider.notifier).set(8);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Правка комплекта'), findsNothing);
    stale();
    await tester.pumpAndSettle();
    expect(find.byType(AnnualBundleScreen), findsOneWidget);
    expect(live.storage, isEmpty);
    expect(api.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '72 · год, дом, реальное обновление, сохранение выбора и новая версия',
    (tester) async {
      final api = _Api();
      final live = _Sync(api);
      await _mount(tester, api, landing: true);
      await _tap(tester, 'Общий комплект за год');
      await _type(tester, 'Регистры, номер и дата', 'ОСВ за год');
      await _tap(tester, 'Садовая, дом 1');
      await _tap(tester, 'Управляли весь год');
      await _type(tester, 'Договор или решение, номер и дата', 'Договор № 2');
      await _type(
        tester,
        'Например, исправление акта декабря',
        'Изменён декабрь',
      );
      api.token = 'v2';
      live.changed();
      await tester.pumpAndSettle();
      await _tap(tester, 'Сверить и продолжить');
      await _tap(tester, 'Принять после сверки');
      await _tap(tester, 'Выпустить комплект');
      await _tap(tester, 'Зафиксировать выпуск');
      final body = api.posts.single;
      expect(body['token'], 'v2');
      expect(body['reason'], 'Изменён декабрь');
      expect(body['account_id'], 73);
      expect(body['register_source'], 'ОСВ за год');
      expect(body['houses'], [
        {
          'house_id': 14,
          'version': 2,
          'document': 'Договор № 2',
          'from_date': '2025-01-01',
          'to_date': '2025-12-31',
        },
      ]);
      expect(live.storage, isEmpty);
      await _tap(tester, 'Показать строки');
      expect(find.text('1,00 ₽ → 1,55 ₽'), findsOneWidget);
      expect(api.logs.length, lessThan(10));
    },
  );

  testWidgets('72 · офлайн-выбор сохраняется и восстанавливается по решению', (
    tester,
  ) async {
    final api = _Api();
    final live = _Sync(api)..offline = true;
    await _mount(tester, api);
    await _type(
      tester,
      'Например, исправление акта декабря',
      'Документ в работе',
    );
    await _tap(tester, 'Сохранить на устройстве');
    expect(api.posts, isEmpty);
    expect(live.storage.keys, ['ui/annual/bundle/7/2025']);
    await tester.pumpWidget(const SizedBox.shrink());
    await _mount(tester, api);
    await _tap(tester, 'Восстановить состав');
    await _show(tester, find.text('Документ в работе'));
    expect(find.text('Выпустить комплект'), findsNothing);
    live.reconnect();
    await tester.pumpAndSettle();
    await _tap(tester, 'Сохранить черновик комплекта');
    expect(api.posts.single['reason'], 'Документ в работе');
    expect(api.posts.single['status'], 'draft');
  });

  testWidgets(
    '73 · архивные PDF и Excel одной версии, доли домов и крупный шрифт',
    (tester) async {
      final api = _Api();
      await _mount(tester, api, compact: true, mode: OrganizationFunction.uk);
      await _tap(tester, 'Другие версии · 1');
      await _tap(tester, 'Версия 1 · Выпущен');
      await _tap(tester, 'PDF бухгалтерии');
      await _tap(tester, 'Скачать Excel');
      await _tap(tester, 'PDF ФХД');
      await _show(tester, find.textContaining('доля общих расходов · 50,01'));
      await _tap(tester, 'PDF дома № 14');
      expect(api.downloads, [
        ('$_root/1/files/account/pdf', null),
        ('$_root/1/files/account/xlsx', null),
        ('$_root/1/files/activity/pdf', null),
        ('$_root/1/files/house/pdf', 14),
      ]);
      expect(api.posts, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('73 · только чтение, отзыв прав и запрет для РСО', (
    tester,
  ) async {
    final api = _Api();
    final live = _Sync(api);
    await _mount(tester, api, mode: OrganizationFunction.rso);
    expect(api.logs, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await _mount(tester, api, manage: false, export: false);
    await _tap(tester, 'Версия 2 · Выпущен');
    expect(find.text('Скачать Excel'), findsNothing);
    expect(find.text('Использовать состав версии'), findsNothing);
    api.revoke = true;
    live.changed();
    await tester.pumpAndSettle();
    expect(find.textContaining('Недостаточно прав'), findsOneWidget);
    expect(find.text('Причина 2'), findsNothing);
    expect(api.downloads, isEmpty);
  });

  testWidgets(
    '72 · возврат к старому составу сохраняет архив и требует нового основания',
    (tester) async {
      final api = _Api();
      await _mount(tester, api);
      await _tap(tester, 'Другие версии · 1');
      await _tap(tester, 'Версия 1 · Выпущен');
      await _tap(tester, 'Использовать состав версии');
      await _tap(tester, 'Взять за основу');
      await _show(tester, find.text('Регистр № 1'));
      await _tap(tester, 'Сохранить черновик комплекта');
      expect(api.posts, isEmpty);
      expect(find.text('Укажите причину создания версии.'), findsOneWidget);
      await _type(
        tester,
        'Например, исправление акта декабря',
        'Восстановление',
      );
      await _tap(tester, 'Сохранить черновик комплекта');
      expect(api.posts.single['base_id'], 2);
      expect(api.posts.single['register_source'], 'Регистр № 1');
    },
  );
  testWidgets(
    '73 · правило проводки, скачивание и ручная отметка подписи раздельны',
    (tester) async {
      final api = _Api();
      await _mount(tester, api);
      await _tap(tester, 'Версия 2 · Выпущен');
      await _tap(tester, 'Распределение расходов');
      expect(find.text('Поровну · версия правила 3'), findsOneWidget);
      expect(find.text('Дом № 14 · 50,01 ₽'), findsOneWidget);
      await _tap(tester, 'Отметить подписание');
      await _tap(tester, 'Отмена');
      expect(api.posts, isEmpty);
      await _tap(tester, 'Отметить подписание');
      await tester.enterText(
        find.widgetWithText(TextField, 'Номер и дата документа'),
        'Акт 17',
      );
      await tester.pumpAndSettle();
      await _tap(tester, 'Записать отметку');
      expect(api.posts.single['event'], 'signed');
      expect(api.posts.single['reference'], 'Акт 17');
      expect(find.text('Отметить передачу'), findsOneWidget);
      expect(api.downloads, isEmpty);
    },
  );
}
