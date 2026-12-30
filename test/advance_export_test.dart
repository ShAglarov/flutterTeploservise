import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/export.dart';

class _Transport extends Fake implements AdvanceApi {
  final sends = <(String, AdvanceJson)>[];
  final saves = <(String, String)>[];
  final jobs = <AdvanceJson>[];
  Completer<AdvanceJson>? pending;
  bool revoked = false;
  bool incomplete = true;

  AdvanceJson get inventory => {
    'fingerprint': 'verified',
    'complete': !incomplete,
    'count': 1,
    'documents': [
      {
        'title': 'Сводный приказ',
        'signature': 'Подписан',
        'format': 'pdf',
        'purchase_ids': [7, 9],
      },
    ],
    'open_ids': [7],
    'estimated_bytes': 40000,
    'missing': [if (incomplete) 'Заявка 7 · Чек — нет оригинала'],
  };

  @override
  Future<dynamic> get(String path, {AdvanceJson? query}) async {
    expect(path, '/export/jobs');
    if (revoked) throw const AdvanceException('secret', statusCode: 403);
    return {'jobs': jobs};
  }

  @override
  Future<dynamic> post(String path, AdvanceJson data) async {
    sends.add((path, data));
    if (path == '/export/preview') return pending?.future ?? inventory;
    if (path == '/export/jobs') {
      jobs.add({
        'id': 'mine',
        'status': 'queued',
        'progress': 0,
        'selection': data,
        'created_at': '2026-03-21T11:00:00Z',
        'complete': !incomplete,
      });
    } else {
      expect(path, '/export/jobs/mine/cancel');
      jobs.single['status'] = 'cancelled';
    }
    return jobs.single;
  }

  @override
  Future<void> save(String path, String filename, {AdvanceJson? query}) async {
    if (revoked) throw const AdvanceException('private data', statusCode: 404);
    saves.add((path, filename));
  }
}

Widget _screen(
  _Transport api, {
  int? id,
  int org = 1,
  bool allow = true,
  double scale = 1,
}) {
  final scope = AdvanceScope(
    api: api,
    contextData: {
      'organization_id': org,
      'user_id': 3,
      'today': '2026-03-21',
      'rights': ['advance.account', if (allow) 'advance.export'],
    },
    purchase: id == null ? null : {'id': id, 'version': 5},
    refresh: () async => fail('Export cannot change the purchase'),
    command: (action, data, {requestId, purchaseId, version}) async =>
        fail(action),
    open: (id) async => fail('Unexpected navigation'),
    upload: (kind) async => fail('Unexpected file upload'),
  );
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ExportSection(scope: scope),
        ),
      ),
    ),
  );
}

Future<void> _tap(WidgetTester tester, String label) async {
  final item = find.text(label);
  await tester.ensureVisible(item);
  await tester.pumpAndSettle();
  await tester.tap(item);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    '№115 Период, отбор, форматы и подтверждение неполного ZIP на узком экране',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _Transport();
      await tester.pumpWidget(_screen(api, scale: 1.65));
      await tester.pumpAndSettle();
      await _tap(tester, 'Выдача');
      await _tap(tester, 'DOCX');
      await _tap(tester, 'Проверить комплект');
      expect(api.sends.single.$1, '/export/preview');
      expect(api.sends.single.$2, {
        'from_date': '2026-03-01',
        'to_date': '2026-03-21',
        'basis': 'issue',
        'formats': ['pdf', 'docx'],
      });
      expect(find.textContaining('нет оригинала'), findsOneWidget);
      expect(find.text('Собрать ZIP'), findsNothing);
      await _tap(tester, 'Состав комплекта');
      expect(find.textContaining('Сводный приказ'), findsOneWidget);
      expect(find.textContaining('заявки 7, 9'), findsOneWidget);
      await _tap(tester, 'Собрать неполный пакет');
      expect(api.sends.last.$2['allow_incomplete'], isTrue);
      expect(api.sends.last.$2['fingerprint'], 'verified');
      expect(find.text('В очереди'), findsOneWidget);
      await _tap(tester, 'Отменить сборку');
      expect(find.text('Сборка отменена'), findsOneWidget);
      await _tap(tester, 'Собрать заново');
      expect(api.sends.last.$1, '/export/preview');
      expect(api.sends.last.$2, api.sends.first.$2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('№115 Комплект одной заявки, прогресс и защищённое скачивание', (
    tester,
  ) async {
    final api = _Transport()..incomplete = false;
    await tester.pumpWidget(_screen(api, id: 7));
    await tester.pumpAndSettle();
    expect(find.text('Выгрузить за период'), findsNothing);
    await _tap(tester, 'Проверить комплект');
    expect(api.sends.single.$2, {
      'purchase_id': 7,
      'formats': ['pdf'],
    });
    await _tap(tester, 'Собрать ZIP');
    expect(api.sends.last.$2['allow_incomplete'], isFalse);
    api.jobs.single.addAll({'status': 'building', 'progress': 78});
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Сборка · 78%'), findsOneWidget);
    api.jobs.single.addAll({
      'status': 'ready',
      'size': 35000,
      'sha256': '9091',
      'expires_at': '2026-03-22T11:30:00Z',
    });
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.textContaining('Доступен до'), findsOneWidget);
    await _tap(tester, 'Скачать ZIP');
    expect(api.saves.single, ('/export/jobs/mine/download', 'Pulse.zip'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('№116 Смена организации сбрасывает опись и запоздалый ответ', (
    tester,
  ) async {
    final api = _Transport()..pending = Completer<AdvanceJson>();
    await tester.pumpWidget(_screen(api, id: 7));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Проверить комплект'));
    await tester.pump();
    await tester.pumpWidget(_screen(api, org: 2, id: 7));
    api.pending!.complete(api.inventory);
    await tester.pumpAndSettle();
    expect(find.textContaining('нет оригинала'), findsNothing);
    expect(find.text('Собрать неполный пакет'), findsNothing);
    await tester.pumpWidget(_screen(api, org: 2, id: 7, allow: false));
    expect(find.text('Скачать комплект'), findsNothing);
    expect(api.sends, hasLength(1));
  });

  testWidgets('№116 Отозванная ссылка убирает метаданные и не сохраняет ZIP', (
    tester,
  ) async {
    final api = _Transport();
    api.jobs.add({
      'id': 'old',
      'status': 'ready',
      'sha256': 'private hash',
      'size': 2000,
      'selection': {
        'purchase_id': 7,
        'formats': ['pdf'],
      },
    });
    await tester.pumpWidget(_screen(api, id: 7));
    await tester.pumpAndSettle();
    await _tap(tester, 'SHA-256');
    expect(find.text('private hash'), findsOneWidget);
    api.revoked = true;
    await _tap(tester, 'Скачать ZIP');
    expect(api.saves, isEmpty);
    expect(find.text('Скачать ZIP'), findsNothing);
    expect(find.textContaining('private'), findsNothing);
    expect(find.textContaining('истёк срок'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
