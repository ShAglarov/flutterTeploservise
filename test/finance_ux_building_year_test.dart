import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/building_year/screens.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_guide.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

class _ReportApi extends FinanceApi {
  _ReportApi() : super(Dio());

  bool disconnected = false;
  bool empty = false;
  int reads = 0, writes = 0;
  FinanceInsightRequest? request;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    reads++;
    if (disconnected) throw const FormatException();
    if (path == '/building-year/houses') {
      return {
        'year': 2026,
        'houses': [
          if (!empty)
            {
              'id': 42,
              'name': 'Махачкала, ул. Солнечная, д. 254, корпус Б',
              'verified_kind': true,
            },
        ],
      };
    }
    return {
      'house_id': 42,
      'year': int.parse(path.split('/').last),
      'version': 1,
      'versions': [
        {'version': 1, 'created_at': '2026-03-20T00:00:00Z', 'actor_id': 7},
      ],
      'form': {
        'address': 'Учебный дом',
        'maintenance': [],
        'repairs': [
          {'name': 'Окраска двери', 'cost': '1000.00'},
          {'name': 'Ремонт кровли', 'cost': '7000.00'},
        ],
        'owners': <String, dynamic>{},
        'tenants': <String, dynamic>{},
      },
      'work_records': [
        {'month': 7, 'work_code': 'Покраска стен', 'fact_total_cost': '50.00'},
      ],
      'checks': {
        'warnings': ['Сверьте сальдо ремонта.'],
        'missing': ['Площадь помещений', 'Остаток на ремонт на 31 декабря'],
        'maintenance': <String, dynamic>{},
        'payments': <String, dynamic>{},
        'costs': [],
      },
    };
  }

  @override
  Future<dynamic> put(String path, [Object? data]) async {
    writes++;
    final request = RequestOptions(path: path);
    throw DioException.badResponse(
      statusCode: 422,
      requestOptions: request,
      response: Response(
        statusCode: 422,
        requestOptions: request,
        data: {
          'detail': [
            {
              'loc': ['body', 'form', 'repairs', 1, 'cost'],
            },
          ],
        },
      ),
    );
  }
}

Future<void> _open(
  WidgetTester tester,
  _ReportApi api, {
  Size size = const Size(390, 844),
  double scale = 1,
  bool manage = true,
  bool light = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(api.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            permissions: {
              'finance.read': true,
              'finance.manage': manage,
              'finance.export': manage,
            },
            isLoaded: true,
          ),
        ),
      ],
      child: MaterialApp(
        theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const BuildingYearScreen(),
        onGenerateRoute: (settings) {
          expect(settings.name, FinanceInsightRequest.route);
          api.request = settings.arguments as FinanceInsightRequest;
          return MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Сводка')),
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Отдельные подсказка и Pulse AI переходят к сводке за выбранный год',
    (t) async {
      final api = _ReportApi();
      await _open(t, api, manage: false);
      await _tap(t, find.text('Как это работает'));
      expect(find.textContaining('«Выгрузка отчётов»'), findsOneWidget);
      expect(find.textContaining('Адреса и черновики'), findsOneWidget);
      expect(api.request, isNull);
      await _tap(t, find.byTooltip('Закрыть подсказку'));
      await _tap(t, find.byType(DropdownButton<int>).at(1));
      await _tap(t, find.text('2026').last);
      await _tap(t, find.text('Pulse AI'));
      expect(api.request?.year, 2026);
      expect(api.request?.topic, 'building_year');
      expect(api.request?.houseId, 42);
      expect(api.request?.houseLabel, contains('Солнечная'));
      expect(api.request?.reportVersion, 1);
      expect(api.writes, 0);
      expect(api.reads, 3);
    },
  );

  testWidgets(
    'Навигация по разделам и переход к ошибке ввода во второй строке',
    (t) async {
      final api = _ReportApi();
      await _open(t, api);
      await _tap(t, find.byTooltip('Разделы отчёта'));
      await _tap(t, find.text('3. Управление домом').last);
      final field = find.byType(TextFormField).first;
      expect(field.hitTestable(), findsOneWidget);
      await t.enterText(field, '1320,87');
      await t.pumpAndSettle();
      await _tap(t, find.text('Сохранить версию'));
      expect(api.writes, 1);
      expect(find.text('1320,87'), findsOneWidget);
      final correction = find.textContaining('например 1250,50');
      expect(correction, findsOneWidget);
      expect(correction.hitTestable(), findsOneWidget);
      expect(find.text('7000.00').hitTestable(), findsOneWidget);
      await t.enterText(
        find.widgetWithText(TextFormField, '7000.00'),
        '1250,50',
      );
      await t.pumpAndSettle();
      expect(correction, findsNothing);
      expect(find.text('1000.00'), findsOneWidget);
    },
  );

  testWidgets(
    'При ошибке загрузки можно повторить и разобраться с пустым списком',
    (t) async {
      final api = _ReportApi()..disconnected = true;
      await _open(t, api, light: true);
      expect(find.text('Pulse AI'), findsNothing);
      api.disconnected = false;
      api.empty = true;
      await _tap(t, find.text('Повторить загрузку'));
      expect(find.textContaining('карточки домов'), findsOneWidget);
      expect(api.reads, 2);
      expect(api.writes, 0);
    },
  );

  for (final size in [const Size(320, 640), const Size(568, 320)]) {
    testWidgets(
      'Крупный шрифт, независимые действия и отмена удаления строки при $size',
      (t) async {
        final api = _ReportApi();
        await _open(
          t,
          api,
          size: size,
          scale: 1.75,
          light: size.width > size.height,
        );
        expect(t.takeException(), isNull);
        await _tap(t, find.text('Как это работает'));
        await _tap(t, find.byTooltip('Закрыть подсказку'));
        await _tap(t, find.text('2. Текущий ремонт'));
        await _tap(t, find.text('Убрать строку').last);
        await _tap(t, find.text('Оставить'));
        expect(find.text('Ремонт кровли'), findsOneWidget);
        await _tap(t, find.text('Дом и управляющая организация'));
        await _tap(t, find.text('5. Начисления и поступления'));
        expect(find.text('Сохранить версию'), findsOneWidget);
        expect(find.text('Скачать PDF'), findsOneWidget);
        expect(api.writes, 0);
        expect(t.takeException(), isNull);
      },
    );
  }
}
