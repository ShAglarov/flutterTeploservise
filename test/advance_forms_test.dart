import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/forms.dart';

const _memo = <String, dynamic>{
  'kind': 'memo',
  'ref': '',
  'title': 'Служебная записка',
  'filename': 'memo-19',
  'group': 'Основание',
  'missing': ['Руководитель', 'Срок отчёта'],
  'can_archive': true,
  'can_revise': true,
};
const _rko = <String, dynamic>{
  'kind': 'rko',
  'ref': 'op-3',
  'title': 'Расходный кассовый ордер № 3',
  'group': 'Деньги',
  'filename': 'rko-19',
  'missing': [],
};

class _Api extends AdvanceApi {
  _Api() : super(Dio());
  bool offline = false;
  final saves = <(String, String, AdvanceJson?)>[];
  final operations = <(String, AdvanceJson, int?)>[];
  int? selected;
  final uploads = <String>[];
  final requests = <String>[];

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    requests.add(path);
    if (offline) throw StateError('SocketException: debug');
    return switch (path) {
      '' => {
        'purchases': [
          {
            'id': 19,
            'data': {'purpose': 'Освещение'},
            'state': {'number': 'ЗП-7'},
          },
        ],
      },
      '/forms/19/list' => {
        'version': 8,
        'forms': [_memo, _rko],
        'versions': [
          {
            'kind': 'memo',
            'ref': '',
            'version': 1,
            'source_version': 5,
            'date': '2026-12-30',
            'fmt': 'docx',
            'actor_name': 'Соколов',
            'file_id': 37,
            'template': 1,
          },
        ],
      },
      '/forms/19/compare'
          when query?['file_id'] == 58 && query?['base_id'] == 37 =>
        {
          'count': 1,
          'sha256': 'file-hash',
          'changes': [
            {'before': 'Два дня', 'after': 'Пять дней'},
          ],
        },
      _ => throw StateError(path),
    };
  }

  @override
  Future<void> save(
    String path,
    String filename, {
    Map<String, dynamic>? query,
  }) async {
    saves.add((path, filename, query));
  }

  Widget view({
    String? kind,
    String? ref,
    bool hub = false,
    double scale = 1,
  }) => ProviderScope(
    child: MaterialApp(
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: SingleChildScrollView(
            child: FormsSection(
              kind: kind,
              ref: ref,
              scope: AdvanceScope(
                api: this,
                contextData: const {
                  'rights': ['advance.create'],
                  'organization_id': 1,
                  'user_id': 2,
                },
                purchase: hub ? null : const {'id': 19, 'version': 7},
                refresh: () async {},
                open: (id) async {
                  selected = id;
                },
                upload: (k) async {
                  uploads.add(k);
                  return 58;
                },
                command:
                    (action, body, {requestId, purchaseId, version}) async {
                      operations.add((action, body, version));
                      return {};
                    },
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _tap(WidgetTester tester, String text) async {
  final target = find.text(text);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('№113 печать выбранного РКО без команды на узком экране', (
    tester,
  ) async {
    final api = _Api();
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(api.view(kind: 'rko', ref: 'op-3', scale: 1.55));
    await tester.pumpAndSettle();
    expect(find.text('Служебная записка'), findsNothing);
    expect(find.text('В архив Word'), findsNothing);
    expect(find.text('Просмотр и печать'), findsOneWidget);
    await _tap(tester, 'PDF');
    await _tap(tester, 'Word');
    expect(api.saves.map((x) => x.$1), [
      '/forms/19/rko/pdf',
      '/forms/19/rko/docx',
    ]);
    expect(api.saves.last.$2, 'rko-19.docx');
    expect(api.saves.first.$3, {'ref': 'op-3'});
    expect(api.operations, isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets('№113 архивная версия и проверка изменений Word до сохранения', (
    tester,
  ) async {
    final api = _Api();
    await tester.pumpWidget(api.view(kind: 'memo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Руководитель, Срок отчёта'), findsOneWidget);
    await _tap(tester, '№ 1  DOCX  2026-12-30');
    expect(api.saves.single.$1, '/forms/19/archive/37');
    await _tap(tester, 'Сравнить изменённый Word');
    expect(api.uploads, ['form']);
    expect(find.text('Было — Два дня'), findsOneWidget);
    expect(find.text('Стало — Пять дней'), findsOneWidget);
    final submit = find.widgetWithText(
      FilledButton,
      'Сохранить новую редакцию',
    );
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'По согласованию');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await _tap(tester, 'Сохранить новую редакцию');
    final op = api.operations.single;
    expect(op.$1, 'forms.revise');
    expect(op.$2, {
      'base_id': 37,
      'file_id': 58,
      'kind': 'memo',
      'ref': '',
      'fmt': 'docx',
      'reason': 'По согласованию',
      'checked': true,
      'sha256': 'file-hash',
    });
    expect(op.$3, 8);
    await _tap(tester, 'В архив PDF');
    expect(api.operations.last.$1, 'forms.archive');
    expect(api.operations.last.$2, {'kind': 'memo', 'ref': '', 'fmt': 'pdf'});
  });
  testWidgets('№113 после сбоя повторно загружается доступный каталог', (
    tester,
  ) async {
    final api = _Api()..offline = true;
    await tester.pumpWidget(api.view(hub: true));
    await tester.pumpAndSettle();
    expect(find.textContaining('SocketException'), findsNothing);
    api.offline = false;
    await _tap(tester, 'Повторить');
    await _tap(tester, 'Освещение');
    expect(api.selected, 19);
    expect(api.operations, isEmpty);
  });
}
