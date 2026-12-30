import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_guide.dart';
import 'package:teploservice_flutter/finance/finance_vault.dart';
import 'package:teploservice_flutter/finance/tasks/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

const _row = <String, dynamic>{
  'id': 'purchase-8-approve-4',
  'owner_id': 2,
  'source': 'purchase',
  'source_id': 8,
  'title': 'Заявление № 8',
  'action': 'Открыть заявление',
  'note': 'Нужно решение',
  'due_on': '2026-03-31',
  'urgent': true,
};

class _Drafts implements FinanceVault {
  final entries = <String, Map<String, dynamic>>{};
  @override
  Future<void> clear() async => entries.clear();
  @override
  Future<void> remove(String key) async => entries.remove(key);
  @override
  Future<List<String>> keys(String prefix) async =>
      entries.keys.where((key) => key.startsWith(prefix)).toList();
  @override
  Future<Map<String, dynamic>?> read(String key) async => entries[key];
  @override
  Future<void> write(String key, Map<String, dynamic> value) async =>
      entries[key] = value;
}

class _Api extends FinanceApi {
  _Api() : super(Dio());

  final visits = <RouteSettings>[];
  final reads = <String>[];
  final writes = <String>[];
  bool closed = false;
  Map<String, dynamic> schedule = {
    'start': '09:00',
    'end': '18:00',
    'summary_at': '10:00',
    'days': [1],
    'enabled': true,
    'push_enabled': false,
  };

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    reads.add(query?['check'] ?? path);
    if (path == '/receipts/operation/72') return {'payment_id': 42};
    if (path == '/receipts/operation/71') {
      final options = RequestOptions(path: path);
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.badResponse,
        response: Response(requestOptions: options, statusCode: 404),
      );
    }
    expect(path, '/tasks');
    final count = closed ? 0 : 1;
    return {
      'organization_id': 1,
      'owner_id': 2,
      'today': '2026-04-01',
      'timezone': 'Europe/Moscow',
      'checked_at': '2026-04-01T11:10:00+03:00',
      'settings': schedule,
      'in_hours': true,
      'daily': true,
      'reminder': null,
      'summary': {'total': count, 'overdue': count, 'today': 0, 'tomorrow': 0},
      'items': [if (!closed) _row],
      'decision': closed ? 'Заявление уже согласовано' : null,
    };
  }

  @override
  Future<dynamic> put(String path, [Object? data]) async {
    expect(path, '/tasks/settings');
    writes.add(path);
    schedule = data as Map<String, dynamic>;
    return schedule;
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async =>
      fail('Неожиданный POST $path');
}

Future<_Api> _open(
  WidgetTester tester, {
  bool dark = false,
  double scale = 1,
  double width = 390,
  bool reconcile = true,
  _Drafts? drafts,
}) async {
  final api = _Api();
  addTearDown(api.close);
  if (drafts != null) {
    api.enableOffline(
      drafts,
      org: 1,
      offline: true,
      canRead: () => true,
      canEdit: () => true,
      checkRights: () async {},
    );
  }
  tester.view.physicalSize = Size(width, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            permissions: {
              'purchase.approve': true,
              'finance.reconcile': reconcile,
            },
            isLoaded: true,
          ),
        ),
      ],
      child: MaterialApp(
        theme: (dark ? AppTheme.darkTheme : AppTheme.lightTheme).copyWith(
          platform: TargetPlatform.iOS,
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const FinanceTasksScreen(),
        onGenerateRoute: (settings) {
          api.visits.add(settings);
          return MaterialPageRoute<void>(
            builder: (_) =>
                Scaffold(appBar: AppBar(), body: const Text('Документ')),
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label);
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      300,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Справка объясняет возврат. Pulse AI получает только тему по явному нажатию',
    (tester) async {
      final api = await _open(tester);
      final guide = tester.widget<FinanceGuide>(find.byType(FinanceGuide));
      expect(guide.topic, 'tasks');
      expect(guide.steps, hasLength(4));
      await _tap(tester, 'Как это работает');
      expect(find.textContaining('вернитесь назад'), findsOneWidget);
      await tester.tap(find.byTooltip('Закрыть подсказку'));
      await tester.pumpAndSettle();
      expect(api.visits, isEmpty);
      await _tap(tester, 'Pulse AI');
      final visit = api.visits.single;
      expect(visit.name, FinanceInsightRequest.route);
      final request = visit.arguments as FinanceInsightRequest;
      expect(request.topic, 'tasks');
      expect(request.year, isNull);
      expect(api.reads, ['/tasks']);
      expect(api.writes, isEmpty);
    },
  );

  testWidgets(
    'Узкий экран, крупный шрифт. Срок, пустой фильтр, возврат к задаче и обновление',
    (tester) async {
      final api = await _open(
        tester,
        width: 320,
        dark: true,
        scale: 1.9,
        reconcile: false,
      );
      expect(find.text('Найти оплату'), findsNothing);
      await _tap(tester, 'Сегодня · 0');
      await _tap(tester, 'Показать все задачи');
      expect(find.text('Просрочено · 31.03.2026'), findsOneWidget);
      await _tap(tester, 'Открыть заявление');
      expect(api.visits.single.name, '/finance/purchase');
      expect(api.visits.single.arguments, 8);
      api.closed = true;
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(api.reads, ['/tasks', _row['id'], '/tasks']);
      expect(find.text('Открытых задач нет'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Поиск показывает, где взять номер, и открывает только подтверждённую оплату',
    (tester) async {
      final api = await _open(tester, width: 320, scale: 1.85);
      await _tap(tester, 'Найти оплату');
      expect(find.textContaining('Движениях кассы'), findsOneWidget);
      final field = find.byType(TextField);
      await tester.ensureVisible(field);
      await tester.enterText(field, '0');
      await tester.pumpAndSettle();
      expect(find.textContaining('Укажите целый номер'), findsOneWidget);
      await _tap(tester, 'Проверить');
      expect(api.reads, ['/tasks']);
      await tester.enterText(field, '72');
      await tester.pumpAndSettle();
      await _tap(tester, 'Проверить');
      expect(api.reads.last, '/receipts/operation/72');
      expect(api.visits.single.arguments, 42);
      expect(api.writes, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'На узком экране каналы разделены, рабочие дни проверяются до записи',
    (tester) async {
      final api = await _open(tester, width: 320, scale: 1.85, dark: true);
      await _tap(tester, 'Напоминания');
      final switches = find.byType(SwitchListTile);
      expect(switches, findsNWidgets(2));
      expect(
        tester.getRect(switches.first).bottom,
        lessThan(tester.getRect(switches.last).top),
      );
      await _tap(tester, 'Напоминать в приложении');
      expect(tester.widget<SwitchListTile>(switches.last).onChanged, isNull);
      await _tap(tester, 'Пн');
      expect(find.textContaining('хотя бы один рабочий день'), findsOneWidget);
      await _tap(tester, 'Сохранить');
      expect(api.writes, isEmpty);
      await _tap(tester, 'Вт');
      await _tap(tester, 'Сохранить');
      expect(api.writes, ['/tasks/settings']);
      expect(api.schedule['days'], [2]);
      expect(api.schedule['enabled'], isFalse);
      expect(api.schedule['push_enabled'], isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Проверка устаревшей задачи возвращает к результату без перехода и повторной записи',
    (tester) async {
      final api = await _open(tester, width: 320, scale: 1.8);
      api.closed = true;
      await _tap(tester, 'Открыть заявление');
      expect(
        find.text('Заявление уже согласовано').hitTestable(),
        findsOneWidget,
      );
      expect(api.visits, isEmpty);
      expect(api.writes, isEmpty);
    },
  );

  testWidgets('Отмена выбора времени сохраняет исходную сводку без запроса', (
    tester,
  ) async {
    final api = await _open(tester, width: 320, scale: 1.75);
    await _tap(tester, 'Напоминания');
    await _tap(tester, 'Сводка за день · 10:00');
    expect(find.byType(TimePickerDialog), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(TimePickerDialog),
        matching: find.text('Отмена'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Сводка за день · 10:00'), findsOneWidget);
    await _tap(tester, 'Отмена');
    expect(api.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Черновик можно оставить или явно удалить, расписание сервера не меняется',
    (tester) async {
      final drafts = _Drafts();
      final api = await _open(tester, drafts: drafts);
      await _tap(tester, 'Напоминания');
      await _tap(tester, 'Сб');
      await _tap(tester, 'Сохранить черновик');
      expect(drafts.entries.values.single['days'], [1, 6]);
      await _tap(tester, 'Проверить черновик расписания');
      await _tap(tester, 'Удалить черновик');
      await _tap(tester, 'Оставить');
      expect(drafts.entries, isNotEmpty);
      await _tap(tester, 'Удалить черновик');
      await _tap(tester, 'Удалить');
      expect(drafts.entries, isEmpty);
      expect(api.writes, isEmpty);
      expect(api.schedule['days'], [1]);
    },
  );

  testWidgets(
    'Если номер не найден, поиск доступен повторно без потери очереди',
    (tester) async {
      final api = await _open(tester);
      await _tap(tester, 'Найти оплату');
      await tester.enterText(find.byType(TextField), '71');
      await tester.pumpAndSettle();
      await _tap(tester, 'Проверить');
      expect(
        find.textContaining('Оплата не найдена').hitTestable(),
        findsOneWidget,
      );
      expect(find.text('Просрочено · 1'), findsOneWidget);
      expect(api.visits, isEmpty);
      await _tap(tester, 'Найти оплату');
      await tester.enterText(find.byType(TextField), '72');
      await tester.pumpAndSettle();
      await _tap(tester, 'Проверить');
      expect(api.visits.single.arguments, 42);
      expect(api.writes, isEmpty);
    },
  );
}
