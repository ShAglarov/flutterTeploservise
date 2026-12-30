import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/records.dart';

class _LocalDocuments extends AdvanceApi {
  _LocalDocuments() : super(Dio());
  final reads = <(String, AdvanceJson?)>[];
  final downloads = <(String, String, AdvanceJson?)>[];
  final commands = <(String, AdvanceJson)>[];
  final uploads = <String>[];
  AdvanceJson record = {
    'id': 9,
    'version': 4,
    'number': '2026-001',
    'date': '2026-10-04',
    'type': 'incoming',
    'direction': 'incoming',
    'kind': 'letter',
    'title': 'Входящее обращение',
    'subject': 'Свет в подъезде',
    'text': 'Проверьте освещение.',
    'status': 'registered',
    'status_label': 'Сформировано',
    'actions': ['resolve'],
    'versions': [
      {'version': 4, 'actor_id': 3, 'action': 'register', 'date': '2026-10-04'},
    ],
    'due_date': '2026-10-16',
    'controlled': true,
    'sender': 'Собственник',
  };

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    reads.add((path, query));
    if (path == '/records') {
      return {
        'items': [record],
      };
    }
    if (path == '/records/sources') {
      return <String, dynamic>{
        'can_house': true,
        'can_incident': true,
        'organization': 'УК Садовая',
        'author': 'Мастер',
        'incidents': <AdvanceJson>[],
        'works': <AdvanceJson>[
          {
            'work_id': 8,
            'name': 'Монтаж светильников',
            'qty': '2.5',
            'amount_cents': 30864,
            'price': '123.4550',
            'year': 2026,
            'month': 9,
          },
        ],
      };
    }
    if (path == '/records/9') return record;
    throw StateError('Unexpected read');
  }

  @override
  Future<void> save(
    String path,
    String filename, {
    Map<String, dynamic>? query,
  }) async {
    downloads.add((path, filename, query));
  }

  AdvanceScope scope({bool allowed = true}) => AdvanceScope(
    api: this,
    contextData: {
      'today': '2026-10-05',
      'organization_id': 1,
      'user_id': 3,
      'rights': [if (allowed) 'advance.records', 'advance.approve'],
      'people': <AdvanceJson>[
        {'id': 7, 'name': 'Ирина Волкова'},
      ],
      'houses': <AdvanceJson>[
        {'id': 6, 'name': 'Садовая, 17'},
      ],
    },
    refresh: () async {},
    open: (_) async {},
    upload: (kind) async {
      uploads.add(kind);
      return 62;
    },
    command: (action, body, {requestId, purchaseId, version}) async {
      commands.add((action, body));
      return {
        'result': {'record_id': 9},
        'purchase': null,
      };
    },
  );
}

Future<void> _show(
  WidgetTester t,
  _LocalDocuments api, {
  int? id,
  bool allowed = true,
  bool work = false,
}) async {
  t.view.physicalSize = const Size(340, 750);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(api.close);
  await t.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(1.25)),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: RecordsSection(
            scope: api.scope(allowed: allowed),
            recordId: id,
            houseId: work ? 6 : null,
            workId: work ? 8 : null,
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, String label) async {
  final target = find.text(label).last;
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    '№109 Акт из строки дома сохраняет фактическую дату, ссылку и единицу без назначения цены',
    (t) async {
      final api = _LocalDocuments();
      await _show(t, api, work: true);
      expect(api.reads.first.$2, {'house_id': 6, 'work_id': 8});
      await _tap(t, 'Оформить акт');
      expect(find.text('Монтаж светильников'), findsOneWidget);
      expect(find.textContaining('308,64 ₽'), findsOneWidget);
      expect(find.text('Садовая, 17'), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('8-date')), '2026-09-11');
      await t.enterText(find.byKey(const ValueKey('8-unit')), 'шт.');
      await _tap(t, 'Сохранить черновик');
      final (action, data) = api.commands.single;
      expect(action, 'records.create');
      expect(data['type'], 'act');
      expect(data['house_id'], 6);
      expect(data['lines'], [
        {'work_id': 8, 'date': '2026-09-11', 'unit': 'шт.', 'qty': '2.5'},
      ]);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    '№110 Получение нельзя подтвердить без приложения, акт не получает чужой подписи',
    (t) async {
      final api = _LocalDocuments();
      api.record.addAll({
        'kind': 'act',
        'type': 'act',
        'direction': 'act',
        'title': 'Акт работ',
        'procedure': '761',
        'status': 'sent',
        'status_label': 'Отправлено',
        'actions': ['receive', 'dispute'],
        'sent_on': '2026-10-04',
        'due_date': null,
      });
      await _show(t, api, id: 9);
      expect(find.text('Зафиксировать отсутствие ответа'), findsNothing);
      await _tap(t, 'Подтвердить получение');
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Подтвердить'),
            )
            .onPressed,
        isNull,
      );
      await _tap(t, 'Приложить доказательство');
      expect(api.uploads, ['record']);
      await _tap(t, 'Подтвердить');
      expect(api.commands.single.$1, 'records.receive');
      expect(api.commands.single.$2, {
        'record_id': 9,
        'version': 4,
        'file_id': 62,
        'date': '2026-10-05',
      });
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    '№111 Из контроля руководитель назначает исполнителя и срок ответа',
    (t) async {
      final api = _LocalDocuments();
      await _show(t, api);
      await _tap(t, 'На контроле');
      await _tap(t, 'Свет в подъезде');
      expect(find.text('Отправитель — Собственник'), findsOneWidget);
      await _tap(t, 'Дать поручение');
      await t.tap(find.byType(DropdownButton<int>));
      await t.pumpAndSettle();
      await _tap(t, 'Ирина Волкова');
      await t.enterText(find.byType(TextFormField).first, 'Запросить акт');
      await _tap(t, 'Подтвердить');
      final (action, data) = api.commands.single;
      expect(action, 'records.resolve');
      expect(data, {
        'record_id': 9,
        'version': 4,
        'due_date': '2026-10-16',
        'executor_id': 7,
        'resolution': 'Запросить акт',
      });
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    '№111 Служебное письмо директору создаётся без финансовой заявки',
    (t) async {
      final api = _LocalDocuments();
      await _show(t, api);
      await _tap(t, 'Новый документ');
      await _tap(t, 'Служебное письмо директору');
      await t.enterText(find.byKey(const ValueKey('subject')), 'Поручение');
      await t.enterText(find.byKey(const ValueKey('recipient')), 'Директор');
      await t.enterText(
        find.byKey(const ValueKey('text')),
        'Прошу проверить сроки.',
      );
      await _tap(t, 'Сохранить черновик');
      final (_, data) = api.commands.single;
      expect(data['type'], 'director');
      expect(data['sender'], 'Мастер');
      expect(data['recipient'], 'Директор');
      expect(data['text'], 'Прошу проверить сроки.');
      expect(data.containsKey('purchase_id'), isFalse);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    '№112 Word, PDF и шаблон ответа ГИС запрашивают только открытую редакцию',
    (t) async {
      final api = _LocalDocuments();
      api.record.addAll({
        'type': 'gis',
        'title': 'Ответ ГИС ЖКХ',
        'can_gis': true,
        'direction': 'outgoing',
        'actions': ['send'],
        'status': 'signed',
        'status_label': 'Подписано',
      });
      await _show(t, api, id: 9);
      for (final label in ['Word', 'PDF', 'Файл ГИС']) {
        await _tap(t, label);
      }
      expect(api.commands, isEmpty);
      expect(api.downloads.map((d) => d.$1), [
        '/records/9/print',
        '/records/9/print',
        '/records/9/gis',
      ]);
      expect(api.downloads.map((d) => d.$3), [
        {'version': 4, 'fmt': 'docx'},
        {'version': 4, 'fmt': 'pdf'},
        {'version': 4},
      ]);
      expect(api.downloads.last.$2, 'GIS-9-v4.xlsx');
      expect(find.text('Подписано'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    '№112 Без права переписки прямой вход не запрашивает метаданные',
    (t) async {
      final api = _LocalDocuments();
      await _show(t, api, id: 9, allowed: false);
      expect(api.reads, isEmpty);
      expect(find.text('Входящее обращение'), findsNothing);
    },
  );
}
