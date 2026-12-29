import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/purchases/documents.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

class _Api extends FinanceApi {
  _Api() : super(Dio());

  final calls = <String>[];
  final bodies = <Object?>[];
  int reloads = 0;
  bool failFirst = false;

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    calls.add(path);
    bodies.add(data);
    if (failFirst && bodies.length == 1) {
      throw DioException(
        requestOptions: RequestOptions(path: path, method: 'POST'),
      );
    }
    return {'id': 42};
  }

  @override
  Future<Uint8List> bytes(String path, {Map<String, dynamic>? query}) async {
    calls.add(path);
    return _png;
  }
}

Map<String, dynamic> _act(int id, {bool current = true}) => {
  'id': id,
  'kind': 'act',
  'current': current,
  'version': id,
  'number': 'А-$id',
  'revision': 1,
  'actor_name': 'Мастер',
  'reason': id == 1 ? '' : 'Смазана печать',
  'dated_on': '2026-03-19',
  'pages': [
    for (final n in [1, 2])
      {'name': 'акт-$n.png', 'mime': 'image/png', 'rotation': 0},
  ],
};

Future<void> _build(
  WidgetTester tester,
  _Api api, {
  bool access = true,
  bool attached = true,
  bool customized = false,
}) async {
  tester.view.physicalSize = const Size(540, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            permissions: {'purchase.documents': access},
          ),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: PurchaseDocuments(
              purchase: {
                'id': 52,
                'status': 'approved',
                'version': 7,
                'revision': 1,
                'document_today': '2026-03-19',
                'can_build_act': !attached,
                if (customized)
                  'decision': {
                    'act_template': {'title': 'Задание на закупку'},
                  },
                'upload_kinds': ['act', 'receipt', if (customized) 'repair'],
                'documents': [
                  if (customized)
                    <String, dynamic>{
                      ..._act(3),
                      'kind': 'act_form',
                      'status': 'form',
                      'act_title': 'Задание на закупку',
                    },
                  if (customized)
                    <String, dynamic>{
                      ..._act(4),
                      'kind': 'statement',
                      'status': 'copy',
                      'in_decision': true,
                    },
                  if (attached) ...[_act(2), _act(1, current: false)],
                ],
              },
              onChanged: () async {
                api.reloads++;
              },
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Показывает форму организации, копии и подтверждение ремонта', (
    tester,
  ) async {
    final api = _Api();
    await _build(tester, api, customized: true);
    expect(find.text('Задание на закупку № А-3'), findsOneWidget);
    expect(find.textContaining('Форма для подписания ·'), findsOneWidget);
    expect(find.textContaining('При согласовании'), findsOneWidget);
    expect(find.textContaining('Копия ·'), findsNWidgets(2));
    await _tap(tester, find.text('Предыдущие версии (1)'));
    expect(find.textContaining('Копия ·'), findsNWidgets(3));
    await _tap(tester, find.text('Загрузить документ'));
    expect(find.textContaining('«Задание на закупку»'), findsOneWidget);
    await _tap(tester, find.text('Подписанный акт'));
    await _tap(tester, find.text('Акт выполненных работ').last);
    expect(
      find.textContaining('подтверждение выполненного ремонта'),
      findsOneWidget,
    );
    expect(api.calls, isEmpty);
  });

  testWidgets('Нет прав на файлы — закрыты и документы, и печать', (
    tester,
  ) async {
    final api = _Api();
    await _build(tester, api, access: false);
    expect(find.text('Закрытые документы'), findsNothing);
    expect(find.textContaining('печать заявления'), findsNothing);
    expect(api.calls, isEmpty);
  });

  testWidgets(
    'Проверка акта требует просмотра всех листов и отдельного подтверждения',
    (tester) async {
      final api = _Api();
      await _build(tester, api);
      expect(find.textContaining('А-1'), findsNothing);
      await _tap(tester, find.text('Предыдущие версии (1)'));
      expect(find.textContaining('А-1'), findsOneWidget);
      for (final n in [1, 2]) {
        expect(find.textContaining('Откройте каждый файл'), findsOneWidget);
        await _tap(tester, find.text('$n. акт-$n.png'));
        expect(find.byTooltip('Скачать'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('Откройте каждый файл'), findsNothing);
      await _tap(tester, find.text('Проверить акт'));
      await _tap(tester, find.text('Назад'));
      expect(api.bodies, isEmpty);
      await _tap(tester, find.text('Проверить акт'));
      await _tap(tester, find.text('Подтвердить акт'));
      expect(api.calls, [
        '/purchases/52/documents/2/pages/1',
        '/purchases/52/documents/2/pages/2',
        '/purchases/52/documents/2/verify',
      ]);
      expect(api.bodies.single, {'version': 7, 'matches_order': true});
      expect(api.reloads, 1);
    },
  );

  testWidgets(
    'Отмена выбора, поворот, перестановка и повтор сохраняют поля и листы',
    (tester) async {
      final api = _Api()..failFirst = true;
      await _build(tester, api, attached: false);
      const channel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
      final messenger = tester.binding.defaultBinaryMessenger;
      var picked = false;
      messenger.setMockMethodCallHandler(channel, (_) async {
        if (picked) return null;
        picked = true;
        return [
          for (final n in [1, 2, 3])
            {'name': '$n.png', 'size': _png.length, 'bytes': _png},
        ];
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      expect(find.text('Составить акт для печати'), findsOneWidget);
      await _tap(tester, find.text('Загрузить документ'));
      await tester.enterText(find.byType(TextField).first, 'А-25');
      await _tap(tester, find.text('Выбрать файлы'));
      await _tap(tester, find.text('Выбрать файлы'));
      await _tap(tester, find.byTooltip('Повернуть снимок').first);
      await _tap(tester, find.byTooltip('Переместить ниже').first);
      await _tap(tester, find.byTooltip('Убрать из загрузки').last);
      await _tap(tester, find.text('Загрузить документ'));
      expect(find.text('А-25'), findsOneWidget);
      expect(api.reloads, 0);
      await _tap(tester, find.text('Загрузить документ'));
      expect(api.reloads, 1);
      expect(api.calls, ['/purchases/52/documents', '/purchases/52/documents']);
      expect(identical(api.bodies.first, api.bodies.last), isFalse);
      for (final form in api.bodies.cast<FormData>()) {
        expect(Map.fromEntries(form.fields), {
          'version': '7',
          'kind': 'act',
          'number': 'А-25',
          'dated_on': '2026-03-19',
          'rotations': '0,90',
        });
        expect(form.files.map((file) => file.value.filename), [
          '2.png',
          '1.png',
        ]);
      }
    },
  );
}
