import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/annual/screens.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_guide.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

typedef _Json = Map<String, dynamic>;

class _AnnualApi extends FinanceApi {
  _AnnualApi() : super(Dio());

  final posts = <_Json>[];
  final downloads = <String>[];
  Uint8List? workbook;
  List<String> issues = [];
  _Json suggested = {};

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    expect(path, '/annual');
    final year = query?['year'] as int? ?? 2025;
    return {
      'organization_id': 3,
      'today': '2026-03-01',
      'year': year,
      'mode': 'full',
      'capital': true,
      'cashflow': true,
      'defaults': {'name': 'Учебная управляющая организация'},
      'history': [],
      'fields': [
        for (final (key, label, group) in [
          ('name', 'Наименование', 'Организация'),
          ('inn', 'ИНН', 'Организация'),
          ('signed_on', 'Дата подписания', 'Подпись'),
          ('policy', 'Учётная политика', 'Пояснения'),
          ('complete', 'Полнота данных', 'Условия подготовки'),
        ])
          {
            'key': key,
            'label': label,
            'group': group,
            'required': true,
            'limit': key == 'policy' ? 10000 : 100,
            'options': key == 'complete' ? ['Да', 'Нет'] : [],
          },
      ],
      'sections': [
        for (final (key, name, number, codes) in [
          (
            'balance',
            'Бухгалтерский баланс',
            '0710001',
            ['1150', '1600', '1700'],
          ),
          (
            'results',
            'Отчёт о финансовых результатах',
            '0710002',
            ['2110', '2120'],
          ),
          ('capital', 'Отчёт об изменениях капитала', '0710004', ['3300']),
          (
            'cashflow',
            'Отчёт о движении денежных средств',
            '0710005',
            ['4500'],
          ),
        ])
          {
            'key': key,
            'title': name,
            'number': number,
            'columns': ['31.12.$year', '31.12.${year - 1}'],
            'rows': [
              for (final code in codes)
                {
                  'key': code,
                  'label': 'Показатель $code',
                  'group': 'Показатели',
                  'total': code == '1600',
                  'codes': [code],
                  'negative': code == '2120',
                },
            ],
          },
      ],
    };
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    posts.add(data as _Json);
    if (path == '/annual/check') {
      return {'issues': issues, 'suggested': suggested};
    }
    expect(path, '/annual/versions');
    return {
      'report': data,
      'issues': issues,
      'id': 42,
      'version': 1,
      'created_at': '2026-02-13T10:00:00Z',
    };
  }

  @override
  Future<Uint8List> bytes(String path, {Map<String, dynamic>? query}) async {
    downloads.add(path);
    if (path.endsWith('/xlsx') && workbook != null) return workbook!;
    throw DioException(requestOptions: RequestOptions(path: path));
  }
}

Future<_AnnualApi> _open(
  WidgetTester tester, {
  bool dark = false,
  bool compact = false,
}) async {
  tester.view.physicalSize = compact
      ? const Size(320, 568)
      : const Size(1000, 980);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = _AnnualApi();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        currentOrganizationProvider.overrideWithBuild((_, _) => 3),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            isAdmin: true,
            permissions: {
              'finance.read': true,
              'finance.manage': true,
              'finance.export': true,
            },
          ),
        ),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(compact ? 2 : 1)),
          child: child!,
        ),
        home: const AnnualReportScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

Future<void> _reveal(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      140,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String title) async {
  final target = find.text(title);
  await _reveal(tester, target);
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _write(WidgetTester tester, String key, String value) async {
  final target = find.byKey(ValueKey(key));
  await _reveal(tester, target);
  await tester.enterText(target, value);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Переход от реквизитов и пояснений к оставшимся замечаниям и сверке баланса',
    (tester) async {
      final api = await _open(tester);
      await _tap(tester, 'К незаполненному полю');
      expect(find.byKey(const ValueKey('inn')).hitTestable(), findsOneWidget);
      await _write(tester, 'inn', '123');
      api.issues = [
        'Заполните поле «Дата подписания».',
        'Заполните поле «Учётная политика».',
        'На 31.12.2025 актив (1600) не равен пассиву (1700).',
      ];
      await _tap(tester, 'Проверить');
      await _tap(tester, 'К полю');
      expect(
        find.byKey(const ValueKey('signed_on')).hitTestable(),
        findsOneWidget,
      );
      await _write(tester, 'signed_on', '2026-01-21');
      await _tap(tester, 'К результатам проверки');
      expect(find.textContaining('прошлые замечания'), findsOneWidget);
      expect(find.text('Сохранить подготовленную версию'), findsNothing);
      await _tap(tester, 'К пояснению');
      await _write(tester, 'policy', 'Пример заполнения');
      await _tap(tester, 'Проверка');
      expect(find.text('К строке 1600'), findsOneWidget);
      await _tap(tester, 'К строке 1700');
      expect(find.byKey(const ValueKey('amount-1150-0')), findsNothing);
      await _write(tester, 'amount-1700-0', '75');
      await tester.tap(find.byTooltip('Показать все строки'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('amount-1150-0')), findsOneWidget);
      await _write(tester, 'amount-1600-0', '75');
      api.issues = [];
      await _tap(tester, 'Проверить');
      final payload = api.posts.last;
      expect(payload['fields']['signed_on'], '2026-01-21');
      expect(payload['fields']['policy'], 'Пример заполнения');
      expect(payload['fields']['inn'], '123');
      expect(payload['amounts']['1700'], [75, null]);
      expect(payload['amounts']['1600'], [75, null]);
      expect(find.text('Сохранить подготовленную версию'), findsOneWidget);
    },
  );

  testWidgets(
    'В предварительном расчёте только пустые ячейки, после правки результат устарел',
    (tester) async {
      final api = await _open(tester);
      await _tap(tester, 'Бухгалтерский баланс');
      await _write(tester, 'amount-1600-0', '52');
      api.issues = ['Строка 1600, 31.12.2024. Заполните итог 44.'];
      api.suggested = {
        '1600': [99, 44],
      };
      await _tap(tester, 'Проверить');
      expect(find.textContaining('31.12.2024 → 44 тыс. руб.'), findsOneWidget);
      expect(find.textContaining('→ 99'), findsNothing);
      await _tap(tester, 'Заполнить пустые итоги');
      expect(find.text('Заполнить пустые итоги'), findsNothing);
      expect(find.text('Повторите проверку'), findsOneWidget);
      await _tap(tester, 'К строке 1600');
      expect(find.text('52'), findsOneWidget);
      expect(find.text('44'), findsOneWidget);
    },
  );

  testWidgets(
    'Ошибка локального ввода возвращает из другой формы к строке, без отправки',
    (tester) async {
      final api = await _open(tester);
      await _tap(tester, 'Результаты');
      await _write(tester, 'amount-2120-0', '-');
      await _tap(tester, 'Комплект');
      await _tap(tester, 'Проверить');
      expect(api.posts, isEmpty);
      await _tap(tester, 'К строке 2120');
      expect(find.text('-'), findsOneWidget);
      await _write(tester, 'amount-2120-0', '-12');
      await _tap(tester, 'Проверить');
      expect(api.posts.single['amounts']['2120'], [-12, null]);
    },
  );

  testWidgets(
    'Длинная проверка возвращает к замечанию, новая начинается сверху',
    (tester) async {
      final api = await _open(tester);
      api.issues = [
        for (int i = 0; i < 30; i++) 'Уточните реквизиты. Пункт $i.',
        'Строка 1700. Уточните сумму.',
      ];
      await _tap(tester, 'Проверить');
      await _tap(tester, 'К строке 1700');
      await _write(tester, 'amount-1700-0', '55');
      await _tap(tester, 'К результатам проверки');
      expect(find.text('К строке 1700').hitTestable(), findsOneWidget);
      api.issues = [];
      await _tap(tester, 'Проверить');
      expect(find.text('Замечаний нет').hitTestable(), findsOneWidget);
      expect(api.posts.last['amounts']['1700'], [55, null]);
    },
  );

  testWidgets(
    'Небольшой экран, клавиатура и отмена смены формы сохраняют ввод',
    (tester) async {
      final api = await _open(tester, compact: true);
      await _tap(tester, 'К незаполненному полю');
      await _write(tester, 'inn', '12345');
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      expect(find.text('Сохранить черновик'), findsNothing);
      await tester.tap(find.byTooltip('Скрыть клавиатуру'));
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await _tap(tester, 'Упрощённая');
      expect(find.text('Сменить форму?'), findsOneWidget);
      await _tap(tester, 'Отмена');
      await _tap(tester, 'Сохранить черновик');
      expect(api.posts.single['mode'], 'full');
      expect(api.posts.single['fields']['inn'], '12345');
    },
  );

  for (final draft in [true, false]) {
    testWidgets(
      'Скачать Excel из истории и комплекта, ${draft ? 'черновик' : 'подготовленная версия'}',
      (tester) async {
        final api = await _open(tester);
        final data = Uint8List.fromList([80, 75, 3, 4, 12, 0, 0, 0]);
        api.workbook = data;
        const picker = MethodChannel('miguelruivo.flutter.plugins.filepicker');
        final messenger = tester.binding.defaultBinaryMessenger;
        final saves = <MethodCall>[];
        messenger.setMockMethodCallHandler(picker, (call) async {
          saves.add(call);
          return saves.length == 1 ? null : 'saved.xlsx';
        });
        addTearDown(() => messenger.setMockMethodCallHandler(picker, null));
        expect(find.text('Скачать Excel'), findsNothing);
        if (draft) {
          await _tap(tester, 'Сохранить черновик');
        } else {
          await _tap(tester, 'Проверить');
          await _tap(tester, 'Сохранить подготовленную версию');
        }
        final postCount = api.posts.length;
        expect(
          find.textContaining('Правки в ней не меняют версию'),
          findsOneWidget,
        );
        await _tap(tester, 'Скачать Excel');
        expect(find.textContaining('Копия сохранена'), findsNothing);
        await _tap(tester, 'Комплект');
        await _tap(tester, 'Скачать Excel');
        expect(find.textContaining('Откройте её в Excel'), findsOneWidget);
        expect(
          api.downloads,
          List.filled(2, '/annual/versions/42/export/xlsx'),
        );
        expect(saves, hasLength(2));
        for (final call in saves) {
          expect(call.method, 'save');
          expect(
            call.arguments['fileName'],
            'Отчётность_2025_v1${draft ? '_черновик' : ''}.xlsx',
          );
          expect(call.arguments['bytes'], data);
          expect(call.arguments['allowedExtensions'], ['xlsx']);
        }
        await _write(tester, 'inn', '123');
        expect(find.text('Скачать Excel'), findsNothing);
        expect(find.textContaining('Чтобы скачать Excel'), findsOneWidget);
        expect(api.posts, hasLength(postCount));
      },
    );
  }

  for (final dark in [false, true]) {
    testWidgets(
      'Pulse 320×568, шрифт 200%, ${dark ? 'тёмная' : 'светлая'} тема, год, справка, импорт, история',
      (tester) async {
        final api = await _open(tester, compact: true, dark: dark);
        await tester.tap(find.byTooltip('Отчётный год'));
        await tester.pumpAndSettle();
        await _tap(tester, '2026');
        final guide = tester.widget<FinanceGuide>(find.byType(FinanceGuide));
        expect(guide.year, 2026);
        expect(guide.topic, 'annual');
        expect(find.byKey(const ValueKey('finance-ai-annual')), findsOneWidget);
        await _tap(tester, 'Как это работает');
        expect(find.textContaining('регистров бухучёта'), findsOneWidget);
        await tester.tap(find.byTooltip('Закрыть подсказку'));
        await tester.pumpAndSettle();
        await _tap(tester, 'Баланс');
        await _tap(tester, 'Вставить таблицу');
        await _write(tester, 'csv', '1150;10;20');
        await _tap(tester, 'Показать изменения');
        await _reveal(tester, find.textContaining('Станет'));
        expect(find.textContaining('Было   —'), findsOneWidget);
        expect(find.textContaining('Станет   10'), findsOneWidget);
        await _tap(tester, 'Применить изменения');
        await _tap(tester, 'Сохранить черновик');
        expect(api.posts.single['year'], 2026);
        expect(api.posts.single['amounts']['1150'], [10, 20]);
        await _tap(tester, 'XLSX');
        expect(api.downloads, ['/annual/versions/42/export/xlsx']);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
