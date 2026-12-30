import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/legacy.dart';

typedef _Map = Map<String, dynamic>;

class _Api extends AdvanceApi {
  _Api() : super(Dio());

  final reads = <(String, _Map)>[];
  final saves = <(String, String, _Map)>[];
  bool revoke = false;
  bool empty = false;
  bool bulk = true;
  Completer<void>? wait;

  @override
  Future<dynamic> get(String path, {_Map? query}) async {
    reads.add((path, query ?? {}));
    if (path == '/legacy/catalog') {
      return {
        'can_export': bulk,
        'sources': [
          if (!empty) {'key': 'gis', 'title': 'Ответы ГИС', 'linked': true},
          if (!empty)
            {'key': 'attachment', 'title': 'Вложения', 'linked': true},
        ],
      };
    }
    await wait?.future;
    return {
      'can_export': bulk,
      'items': [
        {
          'source': path.split('/').last,
          'id': 42,
          'incident_id': 9,
          'title': 'Крыша дома на Садовой',
          'number': '00052',
          'version': '2',
          'template': 1,
          'date': '2026-03-01',
          'status': 'На проверке',
          'missing': ['Исполнитель'],
          'originals': [
            if (path.endsWith('attachment'))
              {'page': 1, 'ext': 'png', 'ocr': true},
          ],
        },
      ],
    };
  }

  @override
  Future<void> save(String path, String filename, {_Map? query}) async {
    if (revoke) {
      throw const AdvanceException(
        'Внутренний путь /private/scan',
        statusCode: 403,
      );
    }
    saves.add((path, filename, query ?? {}));
  }
}

Widget _app(
  _Api api, {
  int org = 7,
  bool export = true,
  bool card = false,
  double scale = 1,
  ValueChanged<RouteSettings>? onRoute,
}) {
  final scope = AdvanceScope(
    api: api,
    contextData: {
      'organization_id': org,
      'user_id': 24,
      'rights': ['advance.records', if (export) 'advance.export'],
    },
    purchase: card ? {'id': 17, 'version': 3} : null,
    refresh: () async => fail('Unexpected change'),
    open: (_) async => fail('Unexpected navigation'),
    upload: (_) async => fail('No upload on read'),
    command: (_, _, {requestId, purchaseId, version}) async =>
        fail('No write on download'),
  );
  return MaterialApp(
    onGenerateRoute: (settings) {
      onRoute?.call(settings);
      return MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Письма')),
      );
    },
    home: Scaffold(
      body: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: SingleChildScrollView(child: LegacySection(scope: scope)),
        ),
      ),
    ),
  );
}

Future<void> _tap(WidgetTester tester, String title) async {
  final label = find.text(title);
  await tester.ensureVisible(label);
  await tester.pumpAndSettle();
  await tester.tap(label);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('№112 ГИС и выгрузка из карточки без записи или отправки', (
    tester,
  ) async {
    final api = _Api();
    RouteSettings? route;
    await tester.pumpWidget(_app(api, card: true, onRoute: (r) => route = r));
    await tester.pumpAndSettle();
    expect(api.reads.single.$2, {'purchase_id': 17});
    await _tap(tester, 'Ответы ГИС');
    expect(api.reads.last.$1, '/legacy/gis');
    expect(api.reads.last.$2, {'purchase_id': 17});
    expect(find.textContaining('00052'), findsOneWidget);
    await _tap(tester, 'Word');
    await _tap(tester, 'PDF');
    await _tap(tester, 'Комплект ZIP');
    expect(api.saves.map((s) => s.$1), [
      '/legacy/gis/42/docx',
      '/legacy/gis/42/pdf',
      '/legacy/gis/42/zip',
    ]);
    for (final saved in api.saves) {
      expect(saved.$3, {'purchase_id': 17});
      expect(saved.$2, isNot(contains('Садовой')));
      expect(saved.$2, isNot(contains('00052')));
    }
    await _tap(tester, 'Акты и письма по этому источнику');
    expect(route?.name, '/finance/advances/17');
    expect(route?.arguments, {
      'section': 'records',
      'organization_id': 7,
      'incident_id': 9,
    });
  });

  testWidgets('№112 Отзыв доступа скрывает сведения и внутренние ошибки', (
    tester,
  ) async {
    final api = _Api()..bulk = false;
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _tap(tester, 'Вложения');
    expect(find.text('Реестр Excel'), findsNothing);
    expect(find.text('Комплект ZIP'), findsNothing);
    api.revoke = true;
    await _tap(tester, 'Оригинал · PNG');
    expect(find.textContaining('Доступ изменился'), findsOneWidget);
    expect(find.textContaining('Садовой'), findsNothing);
    expect(find.textContaining('private'), findsNothing);
    expect(api.saves, isEmpty);
  });

  testWidgets('№112 Поздний ответ прежней организации не отображается', (
    tester,
  ) async {
    final api = _Api()..wait = Completer<void>();
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ответы ГИС'));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    api.empty = true;
    await tester.pumpWidget(_app(api, org: 8));
    api.wait!.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('Садовой'), findsNothing);
    expect(find.text('Нет доступных источников.'), findsOneWidget);
  });

  testWidgets(
    '№113 При крупном шрифте доступны опись, исходный файл и распознавание',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _Api();
      await tester.pumpWidget(_app(api, scale: 1.65));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'влож');
      await tester.pump();
      expect(find.text('Ответы ГИС'), findsNothing);
      await _tap(tester, 'Вложения');
      expect(find.textContaining('Исполнитель'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '42');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(api.reads.last.$2['ident'], 42);
      await _tap(tester, 'Реестр Excel');
      expect(api.saves.last.$3, {'ident': 42});
      await _tap(tester, 'Оригинал · PNG');
      expect(api.saves.last.$1, '/legacy/attachment/42/original');
      expect(api.saves.last.$2, endsWith('.png'));
      expect(api.saves.last.$3, {'page': 1});
      await _tap(tester, 'Распознать в Word');
      expect(api.saves.last.$2, endsWith('.docx'));
      expect(api.saves.last.$1, '/legacy/attachment/42/ocr');
      expect(tester.takeException(), isNull);
    },
  );
}
