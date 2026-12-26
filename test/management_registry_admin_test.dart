import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';

import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';

const prefix = fixture.prefix;
const path = '$prefix/imports/admin-template';
const source = 'Конкурсы и постановления · XLSX';
const download = 'Скачать шаблон ОМС';
const note = 'Не заполнен номер документа';
const extra = 'Не указана дата проверки';
const stage = 'Перейти к назначениям';
const bytes = [80, 75, 3, 4, 0, 1, 2];

Future<void> tap(WidgetTester t, String label) => fixture.tap(t, label);

class _Template extends FakeAdapter {
  _Template() {
    routes.addAll(fixture.fixture(roles: ['admin'], areas: ['Дербент']).routes);
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    if (options.uri.path != path) return super.fetch(options, stream, cancel);
    requests.add(options);
    return ResponseBody.fromBytes(
      bytes,
      200,
      headers: {
        Headers.contentTypeHeader: [RegistryService.xlsxType],
      },
    );
  }
}

FakeAdapter preview(String status) {
  final row = {
    ...fixture.batch,
    'source': 'admin',
    'status': status,
    'territory': 'Дербент',
    'admin_validation': {
      'blocked': true,
      'invalid_rows': 4,
      'total_rows': 17,
      'errors': [
        for (final n in [2, 3, 4])
          {'sheet': 'Конкурс', 'row': n, 'message': note},
        {'sheet': 'Временное управление', 'row': 15, 'message': extra},
      ],
    },
    if (status == 'addresses')
      'address_check': {'ready': true, 'token': 'demo', 'total': 17},
  };
  return fixture.fixture(roles: fixture.operator)
    ..on('GET', '$prefix/imports', (_) => FakeReply(200, fixture.page(row)))
    ..on('GET', '$prefix/imports/2/preview', (_) => FakeReply(200, row));
}

void main() {
  testWidgets(
    'ОМС без публикации скачивает шаблон с территориальным допуском на мобильном',
    (t) async {
      final api = _Template();
      final dir = Directory.systemTemp.createTempSync(
        'registry_template_test_',
      );
      addTearDown(() => dir.deleteSync(recursive: true));
      final messenger = t.binding.defaultBinaryMessenger;
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      const share = MethodChannel('dev.fluttercommunity.plus/share');
      final result = Completer<Map>();
      messenger.setMockMethodCallHandler(paths, (c) async => dir.path);
      messenger.setMockMethodCallHandler(share, (c) async {
        result.complete(c.arguments as Map);
        return 'done';
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(paths, null);
        messenger.setMockMethodCallHandler(share, null);
      });
      await fixture.mount(t, api, width: 320);
      await tap(t, 'Загрузки');
      await tap(t, 'Загрузить файл');
      expect(find.text(source), findsOneWidget);
      expect(find.text(download), findsOneWidget);
      await t.ensureVisible(find.text(download));
      await t.pumpAndSettle();
      await t.tap(find.text(download));
      // Flush real file I/O between frames without invoking a system share UI.
      for (int i = 0; i < 100 && !result.isCompleted; i++) {
        await t.pump(const Duration(milliseconds: 16));
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 3)),
        );
      }
      await t.pumpAndSettle();
      expect(result.isCompleted, isTrue);
      final file = await result.future;
      expect(file['mimeTypes'], [RegistryService.xlsxType]);
      final saved = File((file['paths'] as List).single as String);
      expect(saved.uri.pathSegments.last, 'registry_oms.xlsx');
      expect(saved.readAsBytesSync(), bytes);
      final request = api.requests.singleWhere((r) => r.uri.path == path);
      expect(request.method, 'GET');
      expect(request.queryParameters, isEmpty);
      expect(request.extra[offlineNoStoreExtraKey], true);
      expect(request.extra[offlineSkipFallbackExtraKey], true);
      expect(request.responseType, ResponseType.bytes);
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      await tap(t, 'Как заполнить шаблон');
      expect(
        find.textContaining(
          'Временное управление продолжается до явного прекращения',
        ),
        findsOneWidget,
      );
      for (final value in [
        'для нового инн',
        'по включительно',
        'продлить',
        'инструкция',
        'примеры',
      ]) {
        expect(
          find.byWidgetPredicate(
            (w) => w is Text && (w.data ?? '').toLowerCase().contains(value),
          ),
          findsWidgets,
        );
      }
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'ОМС в выборе источника показывает ошибку вместо скачивания JSON',
    (t) async {
      final api = fixture.fixture(roles: fixture.operator)
        ..on('GET', path, (_) => const FakeReply(200, {'detail': 'не книга'}));
      await fixture.mount(t, api);
      await tap(t, 'Загрузки');
      await tap(t, 'Загрузить файл');
      expect(find.text(download), findsNothing);
      await tap(t, 'Реестр лицензий ГЖИ · XLSX');
      await tap(t, source);
      await tap(t, download);
      expect(
        find.textContaining('Сервер не вернул книгу Excel.'),
        findsOneWidget,
      );
      await tap(t, source);
      await tap(t, 'Реестр организаций ГЖИ · DOCX');
      expect(
        find.textContaining('Сервер не вернул книгу Excel.'),
        findsNothing,
      );
      expect(find.text(download), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'У ГЖИ без допуска ОМС нет шаблона, сервис отклоняет вызов до GET',
    (t) async {
      final api = fixture.fixture(roles: ['gji', 'publish', 'originals']);
      await fixture.mount(t, api);
      await tap(t, 'Загрузки');
      await tap(t, 'Загрузить файл');
      await tap(t, 'Реестр лицензий ГЖИ · XLSX');
      expect(find.text(source), findsNothing);
      expect(find.text(download), findsNothing);
      final dio = fakeDio(api);
      addTearDown(dio.close);
      final service = RegistryService(dio);
      final access = RegistryAccess.fromJson({
        'can_write': true,
        'actions': ['gji', 'publish', 'originals'],
      });
      expect(() => service.adminTemplate(access), throwsStateError);
      expect(api.requests.any((r) => r.uri.path == path), isFalse);
    },
  );

  testWidgets(
    '403 при скачивании шаблона ОМС обновляет допуск и закрывает доступ',
    (t) async {
      final api = fixture.fixture(roles: ['admin'])
        ..on('GET', path, (_) => const FakeReply(403));
      await fixture.mount(t, api);
      await tap(t, 'Загрузки');
      await tap(t, 'Загрузить файл');
      api.on(
        'GET',
        '$prefix/me',
        (_) => const FakeReply(200, {
          'can_write': false,
          'actions': [],
          'version': 4,
        }),
      );
      await tap(t, download);
      expect(find.text('Сеанс изменён'), findsOneWidget);
      expect(find.text(download), findsNothing);
      expect(api.requests.where((r) => r.uri.path == path), hasLength(1));
    },
  );

  for (final status in ['addresses', 'review']) {
    testWidgets(
      'ОМС показывает ошибки листа до публикации и даёт загрузить исправленный файл · $status',
      (t) async {
        final api = preview(status);
        await fixture.mount(t, api);
        await tap(t, 'Загрузки');
        expect(find.text('Строк с ошибками · 4 из 17'), findsOneWidget);
        expect(find.text('Конкурс · Строка 2'), findsOneWidget);
        expect(find.text(note), findsNWidgets(3));
        expect(find.text(stage), findsNothing);
        expect(find.text('Опубликовать'), findsNothing);
        await tap(t, 'Найти ошибку · 4');
        await t.enterText(find.byType(TextField).last, 'Временное');
        await t.pumpAndSettle();
        expect(find.text('Найдено 1 из 4'), findsOneWidget);
        expect(find.text(extra), findsOneWidget);
        expect(find.text('Временное управление · Строка 15'), findsOneWidget);
        await t.tap(find.byType(CloseButton).last);
        await t.pumpAndSettle();
        await tap(t, 'Загрузить исправленный файл');
        expect(find.text(source), findsOneWidget);
        expect(find.text(download), findsOneWidget);
        expect(find.text('Дата сведений · 08.12.2026'), findsOneWidget);
        expect(find.text('Дербент'), findsWidgets);
        expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
        expect(t.takeException(), isNull);
      },
    );
  }

  for (final docx in [true, false]) {
    testWidgets('Повторная загрузка ГЖИ с новой проверкой, Word $docx', (
      t,
    ) async {
      final api = fixture.fixture(roles: fixture.operator);
      const input = MethodChannel('miguelruivo.flutter.plugins.filepicker');
      final messenger = t.binding.defaultBinaryMessenger;
      final name = docx ? 'УК.docx' : 'Лицензии 08.12.2026г..xlsx';
      messenger.setMockMethodCallHandler(
        input,
        (call) async => [
          {
            'name': name,
            'size': bytes.length,
            'bytes': Uint8List.fromList(bytes),
          },
        ],
      );
      addTearDown(() => messenger.setMockMethodCallHandler(input, null));
      final checked = {
        ...fixture.batch,
        'source': docx ? 'docx' : 'gji',
        'id': 4,
        'changes': [],
        'issues': [],
        'stats': {'changes': 0, 'issues': 0},
        'registry_unchanged': true,
      };
      api.on('POST', '$prefix/imports', (_) => FakeReply(200, checked));
      api.on(
        'GET',
        '$prefix/imports/4/preview',
        (_) => FakeReply(200, checked),
      );
      await fixture.mount(t, api);
      await tap(t, 'Загрузки');
      await tap(t, 'Загрузить файл');
      if (docx) {
        await tap(t, 'Реестр лицензий ГЖИ · XLSX');
        await tap(t, 'Реестр организаций ГЖИ · DOCX');
      }
      await tap(t, 'Выбрать файл .${docx ? 'docx' : 'xlsx'} до 32 МБ');
      if (!docx) await tap(t, 'Взять дату из имени файла · 08.12.2026');
      await tap(t, 'Полный срез');
      await tap(t, 'Новая сверка для повторного файла');
      expect(
        find.textContaining('учтём ручные привязки вашей организации'),
        docx ? findsNothing : findsOneWidget,
      );
      expect(
        find.textContaining('Черновые решения сбросятся.'),
        docx ? findsNothing : findsOneWidget,
      );
      await tap(t, 'Предпросмотр');
      final body =
          api.requests.singleWhere((r) => r.method == 'POST').data as FormData;
      expect(Map.fromEntries(body.fields), {
        'source': docx ? 'docx' : 'gji',
        if (!docx) 'as_of': '2026-12-08',
        'background': 'true',
        'full': 'true',
        'recheck': 'true',
        'grant_version': '3',
      });
      expect(body.files.single.value.filename, name);
      await tap(t, 'Завершить проверку');
      expect(find.text('Завершить проверку?'), findsOneWidget);
      expect(api.requests.where((r) => r.method == 'POST'), hasLength(1));
    });
  }

  testWidgets(
    'Исправленный файл ОМС отправляется на новую проверку, после которой доступна сверка',
    (t) async {
      final api = preview('addresses');
      const input = MethodChannel('miguelruivo.flutter.plugins.filepicker');
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        input,
        (call) async => [
          {
            'name': 'registry_oms.xlsx',
            'size': bytes.length,
            'bytes': Uint8List.fromList(bytes),
          },
        ],
      );
      addTearDown(() => messenger.setMockMethodCallHandler(input, null));
      final corrected = {
        ...fixture.batch,
        'id': 3,
        'source': 'admin',
        'status': 'addresses',
        'admin_validation': {
          'blocked': false,
          'errors': [],
          'total_rows': 17,
          'invalid_rows': 0,
        },
        'address_check': {'ready': true, 'token': 'demo', 'total': 17},
      };
      api.on('POST', '$prefix/imports', (_) => FakeReply(200, corrected));
      api.on(
        'GET',
        '$prefix/imports/3/preview',
        (_) => FakeReply(200, corrected),
      );
      await fixture.mount(t, api);
      await tap(t, 'Загрузки');
      await tap(t, 'Загрузить исправленный файл');
      await tap(t, 'Выбрать файл .xlsx до 32 МБ');
      await tap(t, 'Предпросмотр');
      final body =
          api.requests.singleWhere((r) => r.method == 'POST').data as FormData;
      expect(Map.fromEntries(body.fields), {
        'source': 'admin',
        'as_of': '2026-12-08',
        'territory': 'Дербент',
        'background': 'true',
        'full': 'false',
        'grant_version': '3',
      });
      expect(body.files.single.value.filename, 'registry_oms.xlsx');
      expect(find.text('Ошибки заполнения ОМС'), findsNothing);
      expect(find.text(stage), findsOneWidget);
      expect(find.text('Опубликовать'), findsNothing);
    },
  );
}
