import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/purchases/documents.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

class _Local extends FinanceSync {
  final drafts = <String, Map<String, dynamic>>{};
  bool failSave = false;
  @override
  bool offline = true;
  @override
  bool denied = false;
  @override
  DateTime? get snapshotTime => null;
  @override
  int get pending => 0;

  void signal() {
    notifyListeners();
    changed();
  }

  @override
  void reconnect() {
    offline = false;
    signal();
  }

  @override
  void openQueue(BuildContext context) => fail('Файл попал в общую очередь');

  @override
  Future<Map<String, dynamic>?> readDraft(String key) async => drafts[key];

  @override
  Future<void> saveDraft(String key, Map<String, dynamic> value) async {
    if (failSave) throw StateError('storage unavailable');
    drafts[key] = jsonDecode(jsonEncode(value));
  }

  @override
  Future<void> deleteDraft(String key) async {
    drafts.remove(key);
  }
}

class _Api extends FinanceApi {
  _Api() : super(Dio());

  final sync = _Local();
  final version = ValueNotifier(7);
  final uploads = <FormData>[];
  int reads = 0;
  int reloads = 0;
  int? serverVersion;

  Map<String, dynamic> order(int number) => {
    'id': 42,
    'version': number,
    'status': 'approved',
    'revision': 1,
    'document_today': '2026-03-19',
    'documents': <Map<String, dynamic>>[],
    'upload_kinds': ['act', 'receipt'],
    'can_build_act': true,
  };

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    expect(path, '/purchases/42');
    reads++;
    return order(serverVersion ?? version.value);
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    expect(sync.offline || sync.denied, isFalse);
    expect(path, '/purchases/42/documents');
    uploads.add(data as FormData);
    return {'id': 45, 'version': version.value + 1};
  }
}

const _upload = 'Загрузить документ';
const _save = 'Сохранить черновик на устройстве';

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<_Api> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(640, 1650);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = _Api();
  bindFinanceSync(api, api.sync);
  const channel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
  final messenger = tester.binding.defaultBinaryMessenger;
  final image = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );
  final pdf = Uint8List.fromList(utf8.encode('%PDF-1.6'));
  messenger.setMockMethodCallHandler(
    channel,
    (_) async => [
      {'name': 'акт.png', 'size': image.length, 'bytes': image},
      {'name': 'лист.pdf', 'size': pdf.length, 'bytes': pdf},
    ],
  );
  addTearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    api.version.dispose();
    api.sync.dispose();
    api.close();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) => const PermissionSnapshot(
            isLoaded: true,
            permissions: {'purchase.documents': true},
          ),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              ValueListenableBuilder<int>(
                valueListenable: api.version,
                builder: (_, version, _) => PurchaseDocuments(
                  purchase: api.order(version),
                  onChanged: () async {
                    api.reloads++;
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await _tap(tester, _upload);
  await tester.enterText(find.byType(TextField).first, 'А-42');
  await _tap(tester, 'Выбрать файлы');
  await tester.tap(find.byTooltip('Повернуть снимок'));
  await tester.pumpAndSettle();
  return api;
}

void main() {
  testWidgets(
    'Черновик переносит фото, поворот и PDF только после ручной отправки',
    (tester) async {
      final api = await _open(tester);
      expect(find.text('Без сети'), findsOneWidget);
      expect(api.sync.drafts, isEmpty);
      await _tap(tester, _save);
      expect(api.sync.drafts.keys.single, startsWith('ui/purchases/'));
      expect(api.sync.drafts.values.single['number'], 'А-42');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _tap(tester, _upload);
      expect(find.text('А-42'), findsOneWidget);
      expect(find.text('1. акт.png'), findsOneWidget);
      expect(find.text('2. лист.pdf'), findsOneWidget);
      api.sync.reconnect();
      await tester.pumpAndSettle();
      expect(api.reads, 0);
      expect(api.uploads, isEmpty);
      await _tap(tester, _upload);
      expect(api.reads, 1);
      expect(api.reloads, 1);
      expect(api.sync.drafts, isEmpty);
      expect(Map.fromEntries(api.uploads.single.fields)['rotations'], '90,0');
      expect(api.uploads.single.files.map((f) => f.value.filename), [
        'акт.png',
        'лист.pdf',
      ]);
    },
  );

  testWidgets(
    'Событие без новой версии не вызывает GET, изменение сохраняет форму',
    (tester) async {
      final api = await _open(tester);
      api.sync.reconnect();
      await tester.pumpAndSettle();
      expect(find.textContaining('Закупка изменилась'), findsNothing);
      api.version.value++;
      api.sync.signal();
      await tester.pumpAndSettle();
      expect(find.textContaining('Закупка изменилась'), findsOneWidget);
      expect(find.text('А-42'), findsOneWidget);
      expect(find.text('2. лист.pdf'), findsOneWidget);
      expect(api.reads, 0);
      expect(api.reloads, 0);
      await _tap(tester, 'Проверить изменения');
      await _tap(tester, 'Продолжить подготовку');
      expect(api.uploads, isEmpty);
      await _tap(tester, _upload);
      expect(Map.fromEntries(api.uploads.single.fields)['version'], '8');
    },
  );

  testWidgets('Проверка версии на сервере защищает пропущенное событие', (
    tester,
  ) async {
    final api = await _open(tester);
    await _tap(tester, _save);
    api.serverVersion = 8;
    api.sync.reconnect();
    await tester.pumpAndSettle();
    await _tap(tester, _upload);
    expect(api.uploads, isEmpty);
    expect(api.sync.drafts, isNotEmpty);
    expect(find.text('Проверить изменения'), findsOneWidget);
    api.sync.denied = true;
    api.sync.signal();
    await tester.pumpAndSettle();
    expect(find.text('1. акт.png'), findsNothing);
    expect(find.text(_save), findsNothing);
  });

  testWidgets(
    'Сбой локального сохранения виден, выбранные файлы доступны для повтора',
    (tester) async {
      final api = await _open(tester);
      api.sync.failSave = true;
      await _tap(tester, _save);
      expect(
        find.textContaining('Не удалось сохранить черновик'),
        findsOneWidget,
      );
      expect(find.text('1. акт.png'), findsOneWidget);
      expect(api.sync.drafts, isEmpty);
      api.sync.failSave = false;
      await _tap(tester, _save);
      await _tap(tester, 'Удалить локальный черновик');
      expect(api.sync.drafts, isEmpty);
      expect(api.uploads, isEmpty);
    },
  );
}
