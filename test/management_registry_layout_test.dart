import 'dart:io';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/management_registry/management_registry_screen.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/registry_access_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';
import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';

class _Permissions extends PermissionStateNotifier {
  _Permissions({this.canLink = false});
  final bool canLink;

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.managementCompanyRead: true,
      PermissionKey.savedLocationRead: true,
      PermissionKey.savedLocationUpdate: canLink,
      PermissionKey.managementCompanyExport: true,
      PermissionKey.dataExport: true,
    },
  );
}

const _output = String.fromEnvironment('REGISTRY_SCREENSHOT_DIR');
// Widget tests use Ahem whenever a platform-default font isn't specified.
// Keep Pulse typography and colors but resolve these slots to bundled Roboto.
ThemeData _theme(bool dark) {
  final app = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
  TextStyle? font(TextStyle? s) => s?.copyWith(fontFamily: 'Roboto');
  ButtonStyle? button(ButtonStyle? style) => style?.copyWith(
    textStyle: WidgetStateProperty.resolveWith(
      (states) => font(style.textStyle?.resolve(states)),
    ),
  );
  return app.copyWith(
    textTheme: app.textTheme.apply(fontFamily: 'Roboto'),
    appBarTheme: app.appBarTheme.copyWith(
      titleTextStyle: font(app.appBarTheme.titleTextStyle),
    ),
    chipTheme: app.chipTheme.copyWith(
      labelStyle: font(app.chipTheme.labelStyle ?? app.textTheme.labelLarge),
      secondaryLabelStyle: font(
        app.chipTheme.secondaryLabelStyle ?? app.textTheme.labelLarge,
      ),
    ),
    snackBarTheme: app.snackBarTheme.copyWith(
      contentTextStyle: font(
        app.snackBarTheme.contentTextStyle ?? app.textTheme.bodyMedium,
      ),
    ),
    dialogTheme: app.dialogTheme.copyWith(
      titleTextStyle: font(app.dialogTheme.titleTextStyle),
      contentTextStyle: font(app.dialogTheme.contentTextStyle),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: button(app.filledButtonTheme.style),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: button(app.outlinedButtonTheme.style),
    ),
    textButtonTheme: TextButtonThemeData(
      style: button(app.textButtonTheme.style),
    ),
  );
}

Future<void> _capture(WidgetTester t, GlobalKey key, String name) async {
  if (_output.isEmpty) return;
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        '$_output/$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

const _prefix = fixture.prefix;
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Roboto')
          ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Roboto-Bold.ttf')))
        .load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  Future<GlobalKey> open(
    WidgetTester t,
    Size size, {
    bool dark = false,
    double scale = 1,
    bool large = false,
    bool addresses = false,
    bool canLink = false,
    Widget home = const ManagementRegistryScreen(),
    void Function(FakeAdapter)? configure,
  }) async {
    final key = GlobalKey();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    final homes = [
      fixture.house,
      for (var i = 1; i < 12; i++)
        {
          ...fixture.house,
          'id': 11 + i,
          'address':
              '${['Дербент, ул. Садовая', 'Каспийск, ул. Волны', 'Махачкала, пр-т Светлый'][i % 3]}, ${i * 3}',
          'basis': [
            'license_registry',
            'competition',
            'temporary_order',
          ][i % 3],
          'company_name': ['Маяк Каспия', 'УК Дом у моря', 'Тихий двор'][i % 3],
          'location_ids': i % 2 == 0 ? [15 + i] : [],
          'in_registry': i % 3 == 0,
        },
    ];
    final api = fixture.fixture(roles: fixture.operator)
      ..on(
        'GET',
        '$_prefix/releases',
        (_) => FakeReply(200, {
          'total': 8,
          'items': [
            for (int i = 8; i > 0; i--)
              {
                'revision': i,
                'source': i.isEven ? 'gji' : 'admin',
                'created_at': '2026-03-1$i',
                'stats': {'fact': i * 2, 'house': i},
              },
          ],
        }),
      )
      ..on(
        'GET',
        '$_prefix/diff',
        (_) => FakeReply(
          200,
          fixture.page({
            'kind': 'fact',
            'action': 'updated',
            'label': 'Контрольный адрес',
            'before': {'company_name': 'Учебная УК'},
            'after': {'company_name': 'Вторая УК'},
          }),
        ),
      )
      ..on(
        'GET',
        '$_prefix/houses',
        (_) => FakeReply(200, {
          'items': homes,
          'total': homes.length,
          'revision': 8,
        }),
      );
    if (addresses) {
      final item = {
        ...fixture.batch,
        'status': 'addresses',
        'address_check': {
          'total': 1500,
          'matched': 1400,
          'manual': 10,
          'disputed': 8,
          'missing': 82,
          'blocked': 0,
          'ready': true,
          'token': 'проверка',
          'can_open': true,
          'session_id': 'учебная сессия',
        },
      };
      api.on(
        'GET',
        '$_prefix/imports',
        (_) => FakeReply(200, fixture.page(item)),
      );
      api.on('GET', '$_prefix/imports/2/preview', (_) => FakeReply(200, item));
    }
    if (large) {
      final changes = List.generate(
        20000,
        (i) => {
          'kind': 'house',
          'label': 'Учебная улица, $i',
          'row': i + 1,
          'action': 'new',
          'after': {'address': 'Учебная улица, $i'},
        },
      );
      api.on(
        'GET',
        '$_prefix/imports/2/preview',
        (_) => FakeReply(200, {
          ...fixture.batch,
          'changes': changes,
          'stats': {
            'rows': 20250,
            'changes': 20000,
            'houses': 19800,
            'issues': 8,
            'companies': 327,
            'licenses': 351,
            'sheets': {'Лист': 20250},
          },
        }),
      );
    }
    configure?.call(api);
    final dio = fakeDio(api)..transformer = SyncTransformer();
    addTearDown(dio.close);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          permissionStateProvider.overrideWith(
            () => _Permissions(canLink: canLink),
          ),
          isOfflineProvider.overrideWithValue(false),
        ],
        child: RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: _theme(dark),
            debugShowCheckedModeBanner: false,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: home,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return key;
  }

  for (final size in [
    const Size(320, 568),
    const Size(715, 870),
    const Size(1360, 950),
  ]) {
    testWidgets('Подсказки и быстрый переход к загрузке на $size', (t) async {
      final key = await open(t, size, scale: size.width < 450 ? 1.3 : 1);
      if (size.width < 450) {
        await t.tap(find.byTooltip('Как пользоваться'));
        await t.pumpAndSettle();
      } else {
        await fixture.tap(t, 'Как пользоваться');
      }
      final suffix = size.width.toInt();
      await _capture(t, key, 'registry_guide_$suffix');
      await fixture.tap(t, 'Загрузить реестр или продолжить сверку');
      await _capture(t, key, 'registry_uploads_$suffix');
      await fixture.tap(t, 'Загрузить файл');
      await _capture(t, key, 'registry_form_$suffix');
      expect(find.text('Реестр лицензий ГЖИ · XLSX'), findsWidgets);
      expect(t.takeException(), isNull);
    });
  }

  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(715, 872),
    const Size(1360, 950),
  ]) {
    testWidgets('Фильтр города, поиск и смена территории на $size', (t) async {
      final key = await open(
        t,
        size,
        scale: size.width == 320 ? 1.3 : 1,
        dark: size.width < 500,
        configure: (api) {
          api.on('GET', '$_prefix/houses', (request) {
            final area = request.queryParameters['territory'];
            return FakeReply(200, {
              'items': [
                for (var i = 1; i <= 12; i++)
                  {
                    ...fixture.house,
                    'id': 10 + i,
                    'territory': area ?? 'Дербент',
                    'address': '${area ?? "Дербент"}, ул. Лазурная, ${i + 13}',
                  },
              ],
              'total': area == 'Дербент' ? 12 : 42,
              'revision': 8,
            });
          });
          api.on(
            'GET',
            '$_prefix/version',
            (_) => const FakeReply(200, {
              'revision': 8,
              'territory_options': [
                {'kind': 'city', 'name': 'Буйнакск', 'count': 27},
                {'kind': 'city', 'name': 'Дербент', 'count': 12},
                {'kind': 'city', 'name': 'Каспийск', 'count': 30},
                {'kind': 'city', 'name': 'Махачкала', 'count': 316},
                {'kind': 'city', 'name': 'Южно-Сухокумск', 'count': 42},
                {'kind': 'district', 'name': 'Дербентский район', 'count': 5},
                {'kind': 'other', 'name': 'с. Джалган', 'count': 1},
              ],
            }),
          );
        },
      );
      final suffix = size.width.toInt();
      await fixture.tap(t, 'Все города');
      await _capture(t, key, 'city_picker_$suffix');
      expect(t.takeException(), isNull);
      await t.enterText(find.byType(TextField).last, 'дерб');
      if (size.width < 500) {
        t.view.viewInsets = const FakeViewPadding(bottom: 265);
      }
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('Каспийск'), findsNothing);
      await _capture(t, key, 'city_search_$suffix');
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await fixture.tap(t, 'Дербент');
      await _capture(t, key, 'city_chosen_$suffix');
      expect(find.text('Дербент, ул. Лазурная, 14'), findsWidgets);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('registry-city')),
          matching: find.text('Дербент'),
        ),
        findsOneWidget,
      );
      await t.tap(find.byKey(const ValueKey('registry-city')));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, 'южно сух');
      await t.pumpAndSettle();
      await fixture.tap(t, 'Южно-Сухокумск');
      expect(find.text('Южно-Сухокумск, ул. Лазурная, 14'), findsWidgets);
      expect(t.takeException(), isNull);
      expect(find.text('Южно-Сухокумск'), findsOneWidget);
    });
  }

  for (final size in [const Size(320, 568), const Size(740, 360)]) {
    testWidgets('Навигация по вкладкам с крупным шрифтом на $size', (t) async {
      final key = await open(t, size, scale: size.width == 320 ? 2 : 1.3);
      await _capture(t, key, 'registry_large_${size.width.toInt()}');
      expect(t.takeException(), isNull);
      await fixture.tap(t, 'Организации');
      expect(t.takeException(), isNull);
      await fixture.tap(t, 'Загрузки');
      expect(find.text('Загрузить файл'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
  for (final size in [const Size(320, 568), const Size(1280, 960)]) {
    testWidgets('Форма ОМС и выбор новой УО на $size', (t) async {
      final key = await open(t, size, scale: size.width < 450 ? 1.3 : 1);
      final suffix = size.width.toInt();
      await fixture.tap(t, 'Загрузки');
      await fixture.tap(t, 'Загрузить файл');
      await fixture.tap(t, 'Реестр лицензий ГЖИ · XLSX');
      await fixture.tap(t, 'Конкурсы и постановления · XLSX');
      expect(find.text('Скачать шаблон ОМС'), findsOneWidget);
      await _capture(t, key, 'flutter_oms_$suffix');
      await fixture.tap(t, 'Как заполнить шаблон');
      expect(find.textContaining('Для нового ИНН'), findsOneWidget);
      expect(t.takeException(), isNull);
      await fixture.tap(t, 'Отмена');
      await fixture.tap(t, 'Дома');
      if (size.width < 940) await fixture.tap(t, 'ул. Лазурная, 14');
      await fixture.tap(t, 'Изменить управление');
      await fixture.tap(t, 'Учебная УК');
      await _capture(t, key, 'flutter_uk_picker_$suffix');
      expect(find.text('Добавить УО'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, 'Учебная');
      t.view.viewInsets = const FakeViewPadding(bottom: 265);
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      expect(find.byTooltip('Добавить УО'), findsOneWidget);
      expect(t.takeException(), isNull);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await fixture.tap(t, 'Добавить УО');
      await _capture(t, key, 'flutter_uk_add_$suffix');
      expect(find.textContaining('УО появится в общем'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(768, 1024),
    const Size(1360, 950),
  ]) {
    testWidgets('Реестр на $size, выбор дома и ввод с клавиатурой', (t) async {
      final name = 'registry_${size.width.toInt()}';
      final key = await open(
        t,
        size,
        dark: size.width < 600,
        scale: size.width == 320 ? 1.3 : 1.0,
      );
      await _capture(t, key, name);
      await t.tap(find.byType(TextField));
      await t.pumpAndSettle();
      t.view.viewInsets = const FakeViewPadding(bottom: 265);
      await t.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(
        t
            .widget<EditableText>(find.byType(EditableText).first)
            .focusNode
            .hasFocus,
        isTrue,
      );
      await t.enterText(find.byType(TextField), 'Дом');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      expect(find.text('Дом'), findsOneWidget);
      await t.enterText(find.byType(TextField), '');
      FocusManager.instance.primaryFocus?.unfocus();
      t.view.resetViewInsets();
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      if (size.width < 940) await fixture.tap(t, 'ул. Лазурная, 14');
      await _capture(t, key, '${name}_house');
      await fixture.tap(t, 'Изменить управление');
      await _capture(t, key, '${name}_edit');
      await t.enterText(find.byType(TextFormField).at(1), fixture.extractUrl);
      final reason = find.byType(TextFormField).last;
      await t.ensureVisible(reason);
      await t.enterText(reason, 'Сверено с документом');
      t.view.viewInsets = const FakeViewPadding(bottom: 265);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await fixture.tap(t, 'Проверить');
      expect(find.text('Проверка решения'), findsOneWidget);
      await _capture(t, key, '${name}_confirm');
      expect(t.takeException(), isNull);
    });
  }
  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(1360, 950),
  ]) {
    testWidgets('Первый этап сверки адресов на $size', (t) async {
      final key = await open(
        t,
        size,
        scale: size.width == 320 ? 1.3 : 1,
        dark: size.width < 600,
        addresses: true,
      );
      await fixture.tap(t, 'Загрузки');
      if (size.width < 940) await fixture.tap(t, 'Пример.xlsx');
      await _capture(t, key, 'registry_check_${size.width.toInt()}');
      final proceed = find.text('Перейти к назначениям');
      if (proceed.evaluate().isEmpty) {
        await t.drag(find.text('1. Сверка адресов'), const Offset(0, -340));
        await t.pumpAndSettle();
      }
      await t.ensureVisible(proceed);
      await t.pumpAndSettle();
      expect(proceed.hitTestable(), findsOneWidget);
      await _capture(t, key, 'registry_actions_${size.width.toInt()}');
      expect(t.takeException(), isNull);
    });
  }
  for (final size in [const Size(320, 568), const Size(1360, 950)]) {
    testWidgets('История и сравнение версий на $size', (t) async {
      final key = await open(
        t,
        size,
        scale: size.width == 320 ? 1.3 : 1,
        dark: size.width < 600,
      );
      await fixture.tap(t, 'История версий');
      await _capture(t, key, 'registry_history_${size.width.toInt()}');
      await fixture.tap(t, 'Сравнить версии 7 и 8');
      await t.enterText(find.byType(TextField).last, 'Адрес');
      t.view.viewInsets = const FakeViewPadding(bottom: 265);
      await t.pump(const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      expect(find.text('Контрольный адрес'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('Исходные строки доступны с клавиатурой на маленьком экране', (
    t,
  ) async {
    await open(t, const Size(320, 568), scale: 1.3);
    await fixture.tap(t, 'Загрузки');
    await fixture.tap(t, 'Пример.xlsx');
    await fixture.tap(t, 'Исходные строки');
    await t.enterText(find.byType(TextField).last, 'Исходный');
    t.view.viewInsets = const FakeViewPadding(bottom: 265);
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
    expect(find.text('Исходный текст'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('Предпросмотр 20 000 изменений строит только видимые строки', (
    t,
  ) async {
    final key = await open(t, const Size(1360, 950), large: true);
    await fixture.tap(t, 'Загрузки');
    await _capture(t, key, 'registry_preview');
    await fixture.tap(t, 'Сравнить · 20000');
    expect(find.byType(ExpansionTile).evaluate().length, lessThan(45));
    await t.enterText(find.byType(TextField).last, 'улица, 19075');
    await t.pumpAndSettle();
    expect(find.text('Найдено 1 из 20000'), findsOneWidget);
    await fixture.tap(t, 'Учебная улица, 19075');
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Приёмка §20 · ручная пара возвращается в загрузку с новым подтверждением',
    (t) async {
      const sid = 'acceptance-demo';
      const matcher = '/api/v1/address-matcher/sessions/$sid';
      const target = 'г. Дербент, ул. Учебная, д. 17, корпус 2';
      const source = 'Дербент, улица Учебная, 17 к2';
      const revision = '2026-12-08T10:00:00Z';
      late FakeAdapter backend;
      bool picked = false, review = false;
      Map<String, dynamic> batch() => {
        ...fixture.batch,
        'filename': 'Учебный пример.xlsx',
        'status': review ? 'review' : 'addresses',
        'address_check': {
          'total': 3,
          'matched': 2,
          'manual': picked ? 1 : 0,
          'refined': 1,
          'disputed': 0,
          'missing': picked ? 0 : 1,
          'blocked': 0,
          'ready': true,
          'can_open': true,
          'session_id': sid,
          'token': picked ? 'after' : 'before',
        },
      };
      Map<String, dynamic> stats() => {
        'total': 3,
        'auto': 2,
        'manual': picked ? 1 : 0,
        'not_found': picked ? 0 : 1,
      };
      Map<String, dynamic> row() => {
        'row_index': 1,
        'raw_address': source,
        'original_row': {'Строка': 29},
        'updated_at': revision,
        'computed_status': 'NOT_FOUND',
        'effective_status': picked ? 'MANUAL' : 'NOT_FOUND',
        if (picked) 'effective_ref_raw': target,
        'top_candidates': [],
      };
      final key = await open(
        t,
        const Size(1350, 1100),
        canLink: true,
        configure: (api) {
          backend = api;
          api
            ..on(
              'GET',
              '$_prefix/imports',
              (_) => FakeReply(200, fixture.page(batch())),
            )
            ..on(
              'GET',
              '$_prefix/imports/2/preview',
              (_) => FakeReply(200, batch()),
            )
            ..on(
              'GET',
              '$matcher/status',
              (_) => FakeReply(200, {
                'session_id': sid,
                'status': 'completed',
                'source_meta': {
                  'management_registry': 'demo',
                  'label': 'Учебный пример.xlsx',
                },
                'reference_meta': {'label': 'Карта организации'},
                'stats': stats(),
              }),
            )
            ..on(
              'GET',
              '$matcher/rows',
              (_) => FakeReply(200, {
                'items': [if (!picked) row()],
                'total': picked ? 0 : 1,
              }),
            )
            ..on(
              'GET',
              '$matcher/reference-search',
              (_) => const FakeReply(200, {
                'items': [
                  {
                    'ref_index': 478,
                    'ref_raw': target,
                    'meta': {'location_id': 847},
                  },
                  {
                    'ref_index': 15,
                    'ref_raw': 'Дербент, Учебная, 17 к1',
                    'meta': {'location_id': 238},
                  },
                ],
                'total': 2,
              }),
            )
            ..on('PATCH', '$matcher/rows/1', (r) {
              picked = true;
              return FakeReply(200, {'item': row(), 'stats': stats()});
            })
            ..on('POST', '$_prefix/imports/2/confirm-addresses', (r) {
              if (r.data['token'] != 'after') return const FakeReply(409);
              review = true;
              return FakeReply(200, batch());
            });
        },
      );
      await fixture.tap(t, 'Загрузки');
      await fixture.tap(t, 'Открыть сравнение адресов');
      await t.ensureVisible(find.byTooltip('Редактировать'));
      await t.tap(find.byTooltip('Редактировать'));
      await t.pumpAndSettle();
      final query = find.byKey(const Key('address-reference-query'));
      await t.ensureVisible(query);
      await t.enterText(query, 'Учебная 17');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text(target));
      await t.pumpAndSettle();
      expect(find.text('Дом на карте № 847'), findsOneWidget);
      await _capture(t, key, 'flutter_manual_search');
      await fixture.tap(t, target);
      expect(find.text('Сопоставить адреса?'), findsOneWidget);
      expect(backend.requests.where((r) => r.method != 'GET'), isEmpty);
      await _capture(t, key, 'flutter_manual_confirmation');
      await fixture.tap(t, 'Сопоставить');
      final write = backend.requests.singleWhere((r) => r.method == 'PATCH');
      expect(write.headers['If-Unmodified-Since'], revision);
      expect(write.data['ref_index'], 478);
      expect(write.data['action'], 'PICK_REFERENCE');
      expect(write.data['apply_to_street'], false);
      await fixture.tap(t, 'Вернуться в реестр');
      expect(find.text('Опубликовать'), findsNothing);
      expect(find.text('Вручную'), findsOneWidget);
      if (find.byType(SnackBar).evaluate().isNotEmpty) {
        await t.drag(find.byType(SnackBar), const Offset(0, 130));
        await t.pumpAndSettle();
      }
      await _capture(t, key, 'flutter_manual_return');
      await fixture.tap(t, 'Перейти к назначениям');
      final next = backend.requests.singleWhere((r) => r.method == 'POST');
      expect(next.uri.path, '$_prefix/imports/2/confirm-addresses');
      expect(next.data, {'token': 'after', 'grant_version': 3, 'revision': 8});
      expect(
        backend.calls.where(
          (c) =>
              c.contains('/address-matcher/') && !c.contains('/sessions/$sid/'),
        ),
        isEmpty,
      );
      expect(find.text('Назначения УК'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Приёмка §19 · две причины, смена выгрузки без смены выпуска, пересчёт открытого отчёта',
    (t) async {
      var corrected = false;
      late FakeAdapter backend;
      const company = 'УК «Учебный пример»';
      final key = await open(
        t,
        const Size(1340, 1370),
        canLink: true,
        configure: (api) {
          backend = api;
          api.on(
            'GET',
            '$_prefix/gis-report',
            (_) => FakeReply(200, {
              'revision': 8,
              'date': '2026-12-26',
              'items': [
                for (var id = 1; id <= 12; id++)
                  {
                    'location_id': id,
                    'address': 'Дербент, ул. Учебная, д. $id',
                    if (id <= 10) 'house_id': id + 100,
                    'link_status': id == 12
                        ? 'unmatched'
                        : id > 10
                        ? 'ambiguous'
                        : id == 1
                        ? 'manual'
                        : 'matched',
                    'registry_status': id > 10
                        ? null
                        : id == 10
                        ? 'conflict'
                        : 'confirmed',
                    if (id < 10) ...{
                      'company_id': 7,
                      'company_name': company,
                      'expected_inn': '0500000001',
                      'basis': [
                        'competition',
                        'license_registry',
                        'temporary_order',
                      ][id % 3],
                      'number': 'Д-$id',
                    },
                    'gis_date': corrected ? '2026-12-24' : '2026-12-08',
                    'status': id >= 10
                        ? 'unchecked'
                        : corrected || id > 2
                        ? 'match'
                        : id == 1
                        ? 'mismatch'
                        : 'missing',
                    if (id <= 2 && !corrected)
                      'reason': id == 1
                          ? 'В выгрузке указан другой ИНН управляющей организации.'
                          : 'В ГИС ЖКХ не указана управляющая организация',
                    if (id >= 10)
                      'reason': id == 10
                          ? 'Несколько оснований и управляющих организаций.'
                          : id == 11
                          ? 'Найдены разные корпуса.'
                          : 'Среди адресов реестра нет точного совпадения.',
                    if (id > 2 || corrected) ...{
                      'gis_company_name': company,
                      'gis_inn': '0500000001',
                    } else if (id == 1) ...{
                      'gis_company_name': 'УК «Второй пример»',
                      'gis_inn': '0500000002',
                    },
                  },
              ],
            }),
          );
        },
      );
      final reportButton = find
          .widgetWithText(TextButton, 'Сверка с ГИС ЖКХ')
          .first;
      await t.ensureVisible(reportButton);
      await t.pumpAndSettle();
      await t.tap(reportButton);
      await t.pumpAndSettle();
      expect(backend.calls, contains('GET $_prefix/gis-report'));
      expect(find.text(company), findsOneWidget);
      await fixture.tap(t, company);
      expect(
        find.text('Адресов сопоставлено 10 · Управление подтверждено 9'),
        findsOneWidget,
      );
      expect(find.text('Проверено 9 из 12 МКД'), findsOneWidget);
      expect(find.text('Другая УО 1'), findsOneWidget);
      expect(find.text('Нет УО 1'), findsOneWidget);
      expect(find.text('Расхождения с ГИС ЖКХ 2'), findsOneWidget);
      expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
      expect(find.text('В ГИС указана другая УК'), findsOneWidget);
      expect(find.text('УК «Второй пример»'), findsOneWidget);
      expect(find.textContaining('другой ИНН'), findsOneWidget);
      await _capture(t, key, 'flutter_gis_discrepancies');
      expect(find.text('Только дома вашей организации'), findsOneWidget);
      await fixture.tap(t, 'Несколько вариантов · 1');
      expect(find.text('Дербент, ул. Учебная, д. 11'), findsOneWidget);
      expect(find.text('Дербент, ул. Учебная, д. 12'), findsNothing);
      expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
      await _capture(t, key, 'flutter_gis_ambiguous');
      await fixture.tap(t, 'Адрес не найден · 1');
      expect(find.text('Дербент, ул. Учебная, д. 12'), findsOneWidget);
      expect(find.text('Дербент, ул. Учебная, д. 11'), findsNothing);
      await fixture.tap(t, 'Расхождения с ГИС ЖКХ');
      corrected = true;
      ProviderScope.containerOf(t.element(find.text('Сверка с ГИС ЖКХ')))
          .read(realtimeEventBusProvider)
          .publishForRemoteReaders(
            RealtimeDomainEvent(
              entityType: 'saved_location',
              action: RealtimeAction.update,
              rawAction: 'update',
              receivedAt: DateTime.now(),
            ),
          );
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      await t.pumpAndSettle();
      expect(
        backend.calls.where((c) => c == 'GET $_prefix/gis-report'),
        hasLength(2),
      );
      expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
      expect(find.text('УК «Второй пример»'), findsNothing);
      expect(find.textContaining('Сведения ГИС на 24.12.2026'), findsOneWidget);
      expect(find.textContaining('Реестр № 8'), findsOneWidget);
      expect(find.text('Сопоставить дом · 2'), findsOneWidget);
      expect(find.text('Проверить управление · 1'), findsOneWidget);
      t.view.physicalSize = const Size(1340, 1650);
      await t.pumpAndSettle();
      await fixture.tap(t, 'Без подтверждения · 3');
      expect(find.textContaining('Несколько оснований'), findsWidgets);
      await _capture(t, key, 'flutter_gis_refreshed');
      expect(backend.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Завершение §7 · лицензия, исходная ячейка, пропущенная строка и распознанное значение',
    (t) async {
      late FakeAdapter backend;
      final key = await open(
        t,
        const Size(1210, 960),
        configure: (api) {
          backend = api;
          api.on(
            'GET',
            '$_prefix/imports/2/rows',
            (req) => FakeReply(200, {
              'total': req.queryParameters['skipped'] == true ? 1 : 2,
              'sheets': ['Обновленная', 'Архив'],
              'items': [
                {
                  'sheet': 'Обновленная',
                  'row': 17,
                  'license_number': 'Л-100',
                  'skipped': true,
                  'values': {
                    'A': 'Дербент, ул. Садовая, 14',
                    'B': 'УК «Учебный пример»',
                  },
                  'cells': {'A': 'A17', 'B': 'B17'},
                  'parsed': {
                    'facts': {
                      'address': 'г. Дербент, улица Садовая, дом 14',
                      'start': '2026-03-10',
                      'issues': ['Не указан номер акта'],
                    },
                  },
                },
                if (req.queryParameters['skipped'] != true)
                  {
                    'sheet': 'Обновленная',
                    'row': 18,
                    'license_number': 'Л-100',
                    'values': {'A': 'Дербент, ул. Садовая, 16'},
                  },
              ],
            }),
          );
        },
      );
      await fixture.tap(t, 'Загрузки');
      await fixture.tap(t, 'Исходные строки');
      await fixture.tap(t, 'По лицензиям');
      await fixture.tap(t, 'Только пропущенные');
      expect(
        backend.requests.last.queryParameters,
        containsPair('group', 'license'),
      );
      expect(
        backend.requests.last.queryParameters,
        containsPair('skipped', true),
      );
      await fixture.tap(t, 'Обновленная · строка 17 · Пропущена');
      expect(find.text('A17'), findsOneWidget);
      expect(find.text('г. Дербент, улица Садовая, дом 14'), findsOneWidget);
      await _capture(t, key, 'flutter_license_rows');
      await fixture.tap(t, 'Все строки лицензии № Л-100');
      expect(
        backend.requests.last.queryParameters,
        containsPair('license_number', 'Л-100'),
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Завершение §5 · исправление одного из одноимённых актов, серверное сравнение и отмена',
    (t) async {
      late FakeAdapter backend;
      const fact = {
        'company_id': 7,
        'company_name': 'Учебная УК',
        'basis': 'temporary_order',
        'number': 'В-12',
        'document_date': '2026-03-12',
        'start': '2026-03-17',
        'end': '2027-01-01',
        'issuer': 'Администрация Дербента',
        'source': 'admin',
        'fact_key': 'one',
        'can_correct': true,
      };
      final other = {
        ...fact,
        'fact_key': 'two',
        'issuer': 'Иной орган',
        'start': '2026-02-01',
        'end': '2026-03-17',
      };
      final row = {
        ...fixture.house,
        ...fact,
        'history': [fact, other],
      };
      final key = await open(
        t,
        const Size(1280, 1110),
        configure: (api) {
          backend = api;
          api.on('GET', '$_prefix/houses/11', (_) => FakeReply(200, row));
          api.on(
            'POST',
            '$_prefix/houses/11/decisions',
            (req) => FakeReply(200, {
              ...row,
              'preview': req.data['preview'] == true,
              'number': req.data['number'],
              'history': [
                {...fact, 'number': req.data['number']},
                other,
              ],
            }),
          );
        },
      );
      await fixture.tap(t, 'Изменить управление');
      await fixture.tap(t, 'Назначить управление');
      await fixture.tap(t, 'Исправить ошибку');
      await t.enterText(find.byType(TextFormField).first, 'В-12а');
      await t.enterText(
        find.byType(TextFormField).last,
        'Номер сверен с оригиналом постановления.',
      );
      await fixture.tap(t, 'Проверить');
      expect(find.text('Затронутые периоды'), findsOneWidget);
      expect(find.textContaining('В-12а'), findsWidgets);
      final commands = backend.requests.where((r) => r.method == 'POST');
      expect(commands.single.data['preview'], isTrue);
      expect(commands.single.data['action'], 'correct');
      expect(commands.single.data['target_key'], 'one');
      expect(commands.single.data['issuer'], 'Администрация Дербента');
      await _capture(t, key, 'flutter_decision_compare');
      await fixture.tap(t, 'Назад');
      await fixture.tap(t, 'Отмена');
      expect(commands, hasLength(1));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Завершение §10 · контрольный срок, срок по акту и отдельное напоминание',
    (t) async {
      late FakeAdapter backend;
      final key = await open(
        t,
        const Size(1240, 880),
        configure: (api) {
          backend = api;
          api.on(
            'GET',
            '$_prefix/deadlines',
            (_) => FakeReply(200, {
              'date': '2026-12-25',
              'total': 2,
              'revision': 8,
              'items': [
                {...fixture.house, 'days_left': 7, 'deadline': '2027-01-01'},
                {
                  ...fixture.house,
                  'id': 12,
                  'basis': 'temporary_order',
                  'address': 'ул. Учебная, 18',
                  'number': 'В-1',
                  'start': '2026-12-10',
                  'end': null,
                  'days_left': 30,
                  'deadline': '2027-01-24',
                  'end_condition':
                      'До выбора управляющей организации собственниками',
                },
              ],
            }),
          );
          api.on(
            'GET',
            '$_prefix/subscriptions',
            (_) => const FakeReply(200, {
              'enabled': true,
              'days': [30, 7, 1],
              'house_ids': [11, 12],
            }),
          );
          api.on(
            'POST',
            '$_prefix/subscriptions',
            (_) => const FakeReply(200, {'enabled': true}),
          );
        },
      );
      await fixture.tap(t, 'Сегодня по подписке · 2');
      expect(find.textContaining('Контроль · 24.01.2027'), findsOneWidget);
      expect(find.textContaining('Прекращение с · 01.01.2027'), findsOneWidget);
      await _capture(t, key, 'flutter_deadlines');
      await t.tap(find.byTooltip('Настроить уведомления'));
      await t.pumpAndSettle();
      await fixture.tap(t, 'В день события');
      await fixture.tap(t, 'Сохранить');
      final write = backend.requests.singleWhere((r) => r.method == 'POST');
      expect(write.uri.path, '$_prefix/subscriptions');
      expect(write.data, {
        'enabled': true,
        'days': [30, 7, 1, 0],
        'house_ids': [11, 12],
      });
      expect(t.takeException(), isNull);
    },
  );

  const firstReview = 'ООО «Морской квартал»';
  const licenseAddress = 'г. Дербент, ул. Лазурная, 14';
  void reviewFixture(FakeAdapter api) {
    const word = {
      'source': 'docx',
      'category': 'Сводка',
      'batch': 2,
      'filename': 'Реестр управляющих организаций Республики Дагестан.docx',
      'published_at': '2026-12-26T19:57:00Z',
      'can_open_batch': true,
      'status': 'open',
      'age_days': 1,
    };
    const excel = {
      'source': 'gji',
      'batch': 1,
      'filename': 'Реестр лицензий Республики Дагестан на 08.12.2026.xlsx',
      'published_at': '2026-12-26T19:55:00Z',
      'as_of': '2026-12-08',
      'can_open_batch': true,
      'status': 'open',
      'age_days': 1,
    };
    api.on(
      'GET',
      '$_prefix/version',
      (_) => const FakeReply(200, {'revision': 8, 'open_issues': 1490}),
    );
    api.on(
      'GET',
      '$_prefix/issues',
      (_) => FakeReply(200, {
        'revision': 8,
        'total': 1490,
        'source_counts': {'gji': 1479, 'docx': 11},
        'status_counts': {'open': 1490, 'resolved': 0, 'deferred': 0},
        'category_counts': {
          'Адрес': 1142,
          'Срок': 229,
          'Лицензия': 66,
          'Разные УК': 28,
          'Компания': 14,
          'Сводка': 11,
        },
        'items': [
          {
            ...word,
            'id': 2000172,
            'row': 366,
            'territory': 'Дербентский район',
            'company_id': 9,
            'company_name': firstReview,
            'details': {'inn': '0000000000'},
            'message': 'В сводке отсутствуют все три счётчика домов',
            'summary': {
              'licensed': null,
              'temporary': null,
              'total': null,
              'area': null,
            },
          },
          {
            ...word,
            'id': 2000171,
            'row': 361,
            'territory': 'Каспийск',
            'company_id': 10,
            'company_name': 'ООО «Светлый двор»',
            'details': {'inn': '0000000011'},
            'message': 'Текст вместо числа в графе J',
            'summary': {
              'licensed': 5,
              'temporary': 0,
              'total': 5,
              'area': null,
            },
          },
          {
            ...word,
            'id': 2000170,
            'row': 178,
            'territory': 'Махачкала',
            'company_id': 12,
            'company_name': 'МУП «Учебный микрорайон»',
            'details': {'inn': '0000000022'},
            'message': 'Сумма двух граф не совпадает с общим количеством домов',
            'summary': {
              'licensed': 12,
              'temporary': 12,
              'total': 12,
              'area': 27500,
            },
          },
          for (var i = 0; i < 37; i++)
            {
              ...excel,
              'id': 1001045 - i,
              'row': 4957 - i,
              'category': 'Адрес',
              'address': i == 0
                  ? licenseAddress
                  : 'г. Дербент, ул. Учебная, ${i + 1}',
              'territory': 'Дербент',
              'company_id': 7,
              'company_name': 'Учебная УК',
              'details': {'inn': '0000000033', 'number': 'Л-100'},
              'message': 'Необходимо проверить лицензию',
              'license_issue': {
                'id': 1000864,
                'row': 4776,
                'message': 'Проверьте дату и основание прекращения лицензии',
                'affected_count': 181,
              },
            },
        ],
      }),
    );
  }

  for (final size in [
    const Size(320, 568),
    const Size(702, 868),
    const Size(1360, 950),
  ]) {
    testWidgets('Проверки реестра, источник и причина на $size', (t) async {
      final key = await open(
        t,
        size,
        dark: size.width < 940,
        scale: size.width == 320 ? 1.3 : 1,
        configure: reviewFixture,
      );
      final suffix = size.width.toInt();
      await fixture.tap(t, 'На проверке');
      expect(find.textContaining(firstReview), findsWidgets);
      expect(find.textContaining('Вопрос №'), findsNothing);
      await _capture(t, key, 'registry_review_list_$suffix');
      // Wide screens already show row 366 alongside the list.
      if (size.width < 940) {
        await fixture.tap(t, firstReview);
        expect(
          find.textContaining('Не указано количество домов'),
          findsWidgets,
        );
      } else {
        await fixture.tap(t, licenseAddress);
        expect(find.textContaining('181'), findsWidgets);
      }
      expect(find.text('Что проверить'), findsOneWidget);
      await _capture(t, key, 'registry_review_detail_$suffix');
      expect(t.takeException(), isNull);
    });
  }

  const companyName = 'ООО «Учебная управляющая компания»';
  void companyFixture(FakeAdapter api) {
    final row = {
      ...fixture.company,
      'name': companyName,
      'aliases': ['УК «Учебный пример»'],
      'legal_form': 'ООО',
      'license_count': 1,
      'as_of': '2026-12-08',
      'dates': {'gji': '2026-12-08', 'docx': '2026-12-05'},
      'counts': {
        'total': 8,
        'license_registry': 5,
        'competition': 2,
        'temporary_order': 1,
        'mine': 3,
      },
      'address': 'Дербент, улица Учебная, д. 5',
      'licenses': [
        {
          'number': 'Л-100',
          'issued_on': '2023-02-01',
          'authority': 'Государственная жилищная инспекция Республики Дагестан',
          'status': 'Без отметки о прекращении',
          'events': [
            {
              'number': 'Л-100',
              'type': 'reissue',
              'date': '2024-01-10',
              'description': 'Приказ № 15',
            },
          ],
        },
      ],
      'history_as_of': '2026-12-27',
      'history': [
        for (var i = 0; i < 13; i++)
          {
            'revision': 8,
            'kind': 'fact',
            'house_id': 11 + i,
            'address': 'Дербент, ул. Лазурная, ${14 + i}',
            'territory_label': 'Дербент',
            'basis': i == 1
                ? 'temporary_order'
                : i == 2
                ? 'competition'
                : 'license_registry',
            'number': i == 1
                ? '134-П'
                : i == 2
                ? '21'
                : 'Л-100',
            'document_date': '2023-02-01',
            'start': '2023-03-15',
            'effective_end': i < 6 ? null : '2025-06-20',
            'period_status': i < 6 ? 'current' : 'ended',
            if (i == 6 || i == 7)
              'management_chain': [
                {
                  'company_id': 7,
                  'company_name': companyName,
                  'status': 'confirmed',
                  'start': '2023-03-15',
                  'end': '2025-06-20',
                  'basis': 'license_registry',
                  'number': 'Л-100',
                  'document_date': '2023-02-01',
                },
                if (i == 6) ...[
                  {
                    'company_id': 81,
                    'company_name': 'ООО «Маяк Каспия»',
                    'status': 'confirmed',
                    'start': '2025-06-20',
                    'end': '2026-03-01',
                    'basis': 'competition',
                    'number': '13',
                    'document_date': '2025-06-18',
                  },
                  {
                    'company_id': 85,
                    'company_name': 'ООО «Наш двор»',
                    'status': 'confirmed',
                    'start': '2026-03-01',
                    'basis': 'license_registry',
                    'number': 'Л-105',
                    'document_date': '2020-06-02',
                  },
                ] else ...[
                  {
                    'status': 'unknown',
                    'start': '2025-06-20',
                    'end': '2025-08-03',
                  },
                  {
                    'company_id': 82,
                    'company_name': 'ООО «Комфортная городская среда»',
                    'status': 'confirmed',
                    'start': '2025-08-03',
                    'basis': 'temporary_order',
                    'number': '24-П',
                    'document_date': '2025-08-02',
                    'prolonged': true,
                  },
                ],
              ],
            if (i >= 6)
              'successor': switch (i) {
                6 => {
                  'status': 'transfer',
                  'company_id': 81,
                  'company_name': 'ООО «Маяк Каспия»',
                  'start': '2025-06-20',
                },
                7 => {
                  'status': 'gap',
                  'company_id': 82,
                  'company_name': 'ООО «Комфортная городская среда»',
                  'start': '2025-08-03',
                },
                8 => {
                  'status': 'overlap',
                  'company_id': 83,
                  'company_name': 'ООО «Солнечный двор»',
                  'start': '2025-05-01',
                },
                9 => {'status': 'conflict', 'start': '2025-06-20'},
                _ => {'status': 'unknown'},
              },
            if (i == 10)
              'address_hint': {
                'house_id': 120,
                'company_name': 'ООО «Морской квартал»',
                'start': '2026-09-02',
              },
            'source': 'gji',
            'created_at': '2026-12-08',
          },
        {
          'revision': 8,
          'description': 'Обновлены реквизиты организации',
          'source': 'gji',
          'created_at': '2026-12-08',
        },
      ],
    };
    api.on(
      'GET',
      '$_prefix/organizations',
      (_) => FakeReply(200, fixture.page(row)),
    );
    api.on('GET', '$_prefix/organizations/7', (_) => FakeReply(200, row));
  }

  for (final size in [const Size(320, 568), const Size(702, 868)]) {
    testWidgets('Карточка УК в тёмной теме, дома и три раздела на $size', (
      t,
    ) async {
      final key = await open(
        t,
        size,
        dark: true,
        scale: size.width == 320 ? 1.3 : 1,
        configure: (api) {
          companyFixture(api);
          api.on(
            'GET',
            '$_prefix/version',
            (_) => const FakeReply(200, {
              'revision': 8,
              'territories': ['Дербент', 'Махачкала'],
            }),
          );
          api.on(
            'GET',
            '$_prefix/houses',
            (_) => FakeReply(200, {
              'items': [
                for (var i = 0; i < 6; i++)
                  {
                    ...fixture.house,
                    'id': 11 + i,
                    'address': 'ул. Лазурная, ${14 + i}',
                    'company_name': companyName,
                    'location_ids': i < 3 ? [5 + i] : [],
                    if (i == 1 || i == 2) ...{
                      'basis': i == 1 ? 'competition' : 'temporary_order',
                      'number': i == 1 ? '21' : '134-П',
                      'in_registry': false,
                    },
                  },
              ],
              'total': 6,
              'revision': 8,
            }),
          );
        },
      );
      final suffix = size.width.toInt();
      await fixture.tap(t, 'Организации');
      await fixture.tap(t, 'Все города');
      await fixture.tap(t, 'Дербент');
      await fixture.tap(t, companyName);
      expect(fixture.companyHouseSearch.hitTestable(), findsOneWidget);
      if (size.width == 702) {
        expect(find.text('ул. Лазурная, 14').hitTestable(), findsOneWidget);
      }
      await _capture(t, key, 'company_houses_$suffix');
      await fixture.tap(t, 'Лицензии');
      expect(find.textContaining('Переоформление'), findsOneWidget);
      await _capture(t, key, 'company_licenses_$suffix');
      await fixture.tap(t, 'Реквизиты');
      expect(find.text('Дербент, улица Учебная, д. 5'), findsOneWidget);
      await _capture(t, key, 'company_details_$suffix');
      await fixture.tap(t, 'История');
      expect(find.text('Управляет · 6'), findsOneWidget);
      expect(find.text('Завершено · 7'), findsOneWidget);
      expect(find.text('Дербент, ул. Лазурная, 14'), findsOneWidget);
      await _capture(t, key, 'company_history_$suffix');
      await fixture.tap(t, 'Завершено · 7');
      expect(find.text('Известна следующая УК · 2'), findsOneWidget);
      expect(find.text('Управление перешло к'), findsNWidgets(2));
      expect(find.text('Управляет сегодня'), findsNWidgets(2));
      expect(find.text('В реестре нет данных об УК'), findsOneWidget);
      expect(
        find.textContaining('Управляла с 20.06.2025 по 28.02.2026'),
        findsOneWidget,
      );
      expect(find.textContaining('С 01.03.2026 · Лицензия'), findsOneWidget);
      expect(
        find.textContaining('Временное управление продлено'),
        findsOneWidget,
      );
      expect(find.textContaining('Периоды пересекаются'), findsOneWidget);
      expect(find.textContaining('Переход не подтверждён'), findsOneWidget);
      expect(find.text('Следующая УК в реестре не указана'), findsNWidgets(2));
      await Scrollable.ensureVisible(
        t.element(find.text('Дербент, ул. Лазурная, 20')),
        alignment: .14,
      );
      await t.pumpAndSettle();
      await _capture(t, key, 'company_successors_$suffix');
      await fixture.tap(t, 'Обновления реестра');
      expect(find.text('Обновлены реквизиты организации'), findsOneWidget);
      await t.tap(find.byType(CloseButton).last);
      await t.pumpAndSettle();
      await fixture.tap(t, 'Дома');
      expect(fixture.companyHouseSearch.hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Завершение §4 · поиск УО, лицензия и список исключённых домов', (
    t,
  ) async {
    late FakeAdapter backend;
    final key = await open(
      t,
      const Size(1440, 1360),
      configure: (api) {
        backend = api;
        companyFixture(api);
        api.on(
          'GET',
          '$_prefix/houses',
          (r) => FakeReply(
            200,
            fixture.page(
              r.queryParameters['status'] != 'excluded'
                  ? fixture.house
                  : {
                      'id': 11,
                      'address': 'ул. Лазурная, 14',
                      'status': 'unknown',
                      'selected_period': {
                        'basis': 'license_registry',
                        'company_id': 7,
                        'number': 'Л-100',
                        'start': '2023-02-01',
                        'end': '2026-03-01',
                      },
                    },
            ),
          ),
        );
      },
    );
    await fixture.tap(t, 'Организации');
    expect(fixture.companyHouseSearch, findsOneWidget);
    final directorySearch = find.descendant(
      of: find.byKey(const ValueKey('registry-query')),
      matching: find.byType(TextField),
    );
    await t.enterText(directorySearch, 'Учебная');
    await t.pump(const Duration(milliseconds: 430));
    await t.pumpAndSettle();
    expect(
      backend.requests
          .lastWhere((r) => r.uri.path == '$_prefix/organizations')
          .queryParameters['q'],
      'Учебная',
    );
    await fixture.tap(t, 'Лицензии');
    expect(find.textContaining('Переоформление'), findsOneWidget);
    await fixture.tap(t, 'Показать дома этой лицензии');
    await fixture.openCompanyHouseFilters(t);
    await fixture.tap(t, 'Действующие дома');
    await fixture.tap(t, 'Исключённые дома');
    final q = backend.requests.last.queryParameters;
    expect(q['company_id'], 7);
    expect(q['status'], 'excluded');
    expect(q['license_number'], 'Л-100');
    expect(t.widget<TextField>(directorySearch).controller?.text, 'Учебная');
    await _capture(t, key, 'flutter_company_detail');
    expect(t.takeException(), isNull);
  });

  for (final sa in [true, false]) {
    testWidgets('Завершение §3 · допуск test, суперадмин $sa', (t) async {
      SharedPreferences.setMockInitialValues({});
      await TenantService.setOrganization(1, isSuperadmin: sa);
      addTearDown(TenantService.clear);
      late FakeAdapter backend;
      const path = '/api/v1/organizations/12/registry-access';
      const actions = ['gji', 'admin', 'publish', 'curate'];
      final key = await open(
        t,
        sa ? const Size(840, 1220) : const Size(390, 720),
        home: const RegistryAccessScreen(organizationId: 12),
        configure: (api) {
          backend = api;
          api.on(
            'GET',
            path,
            (_) => const FakeReply(200, {
              'organization_name': 'test',
              'organization_id': 12,
              'organization_active': true,
              'status': 'active',
              'effective_status': 'active',
              'version': 3,
              'actions': actions,
              'territories': [],
              'operators': [
                {
                  'user_id': 17,
                  'actions': actions,
                  'territories': [],
                  'active': true,
                },
              ],
              'employees': [
                {
                  'user_id': 17,
                  'name': 'Учебный оператор ГЖИ и администрации',
                  'username': 'office',
                },
              ],
              'history': [],
            }),
          );
        },
      );
      if (sa) {
        expect(backend.calls, ['GET $path']);
        expect(find.text('test'), findsOneWidget);
        expect(find.text('Отозвать допуск'), findsOneWidget);
        expect(
          t
              .widget<CheckboxListTile>(
                find.byKey(const Key('registry-operator-17')),
              )
              .value,
          true,
        );
        expect(find.text('ГЖИ'), findsNWidgets(2));
        expect(find.text('Публикация'), findsNWidgets(2));
      } else {
        expect(backend.requests, isEmpty);
        expect(find.text('Нужны права суперадмина'), findsOneWidget);
        expect(find.byKey(const Key('registry-grant-switch')), findsNothing);
      }
      await _capture(
        t,
        key,
        sa ? 'flutter_superadmin_test' : 'flutter_admin_denied',
      );
      expect(t.takeException(), isNull);
    });
  }
}
