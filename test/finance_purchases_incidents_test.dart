import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/finance/purchases/incident_block.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

class FakeSync extends FinanceSync {
  @override
  bool offline = false;
  @override
  bool denied = false;
  @override
  DateTime? snapshotTime;
  @override
  int get pending => 0;
  @override
  Future<Map<String, dynamic>?> readDraft(String key) async => null;
  @override
  Future<void> saveDraft(String key, Map<String, dynamic> value) async {}
  @override
  Future<void> deleteDraft(String key) async {}
  @override
  void openQueue(BuildContext context) {}
  @override
  void reconnect() {}
}

class _Api extends FinanceApi {
  _Api() : super(Dio());

  final calls = <String>[];
  final bodies = <Object?>[];
  bool hidden = false;
  bool networkError = false;
  bool stale = false;
  final candidates = [
    {'id': 12, 'name': 'Пётр Коровин', 'position': 'Бухгалтер'},
    {'id': 7, 'name': 'Лидия Зимина', 'position': 'Бухгалтер'},
  ];
  final rows = <Map<String, dynamic>>[
    {
      'incident_id': 418,
      'id': 52,
      'title': 'Блок управления',
      'status': 'purchased',
      'status_label': 'Куплено',
      'actual_cents': 1850000,
      'occurred_on': '2025-03-15',
      'buyer_name': 'Мастер',
      'version': 4,
      'unresolved': false,
    },
    {
      'incident_id': 418,
      'id': 53,
      'title': 'Монтаж',
      'status': 'approved',
      'status_label': 'Поручено',
      'limit_cents': 2000000,
      'has_act': false,
      'account_name': 'Касса участка',
      'version': 5,
      'unresolved': true,
      'actions': ['control', 'revoke'],
    },
  ];

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    calls.add(path);
    if (path == '/purchases/incidents/418/completion') {
      if (networkError) {
        throw DioException.connectionError(
          requestOptions: RequestOptions(path: path),
          reason: 'нет связи',
        );
      }
      return {'orders': rows, 'blocked': hidden};
    }
    if (path == '/purchases/53/controllers') return candidates;
    expect(path, '/purchases');
    expect(query, {'incident_id': 418});
    return rows;
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    calls.add(path);
    bodies.add(data);
    if (stale && path == '/purchases/incidents/418/completion') {
      hidden = true;
      final request = RequestOptions(path: path);
      throw DioException(
        requestOptions: request,
        response: Response(requestOptions: request, statusCode: 409),
      );
    }
    if (path == '/purchases/53/control') {
      rows.last.addAll({
        'control_id': 7,
        'control_name': 'Лидия Зимина',
        'version': 6,
      });
    }
    return {};
  }
}

Future<void> _build(
  WidgetTester tester,
  _Api api, {
  bool access = true,
  bool offline = false,
  int id = 418,
  bool closed = false,
  List<IncidentResponse> local = const [],
  OrganizationFunction kind = OrganizationFunction.uk,
  ValueChanged<bool>? completion,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        allIncidentsProvider.overrideWith((_) => Stream.value(local)),
        currentOrganizationFunctionProvider.overrideWithBuild((_, _) => kind),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            permissions: {
              'purchase.create': access,
              'incident.update': true,
              'incident.read': true,
            },
            isLoaded: true,
          ),
        ),
        isOfflineProvider.overrideWithValue(offline),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Consumer(
              builder: (context, ref, _) => Column(
                children: [
                  IncidentPurchaseBlock(
                    incidentId: id,
                    closed: closed,
                    refreshToken: 0,
                    onComplete: () => completion?.call(true),
                  ),
                  FilledButton(
                    onPressed: () async {
                      final close = await reviewIncidentPurchases(
                        context,
                        ref,
                        id,
                      );
                      completion?.call(close);
                    },
                    child: const Text('Проверить'),
                  ),
                  TextButton(
                    onPressed: () async {
                      final remove = await canDeleteIncidentWithPurchases(
                        context,
                        ref,
                        id,
                      );
                      completion?.call(remove);
                    },
                    child: const Text('Удалить'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Показывает каждую закупку и ничего не списывает', (
    tester,
  ) async {
    final api = _Api();
    await _build(tester, api);
    expect(find.textContaining('Блок управления'), findsOneWidget);
    expect(find.textContaining('Монтаж'), findsOneWidget);
    expect(find.textContaining(formatMoney(1850000)), findsOneWidget);
    expect(find.textContaining('Нужен акт'), findsOneWidget);
    expect(find.textContaining('15.03.2025'), findsOneWidget);
    expect(find.textContaining('Касса участка'), findsOneWidget);
    expect(find.text('Добавить закупку'), findsOneWidget);
    expect(find.text('Проверить поручения'), findsOneWidget);
    expect(find.text('Завершить инцидент'), findsNothing);
    expect(api.calls, ['/purchases']);
  });

  testWidgets('В архиве можно просмотреть закупку, добавить новую нельзя', (
    tester,
  ) async {
    final api = _Api();
    await _build(tester, api, closed: true);
    expect(find.textContaining('в архиве инцидента'), findsOneWidget);
    expect(find.textContaining('Блок управления'), findsOneWidget);
    expect(find.text('Добавить закупку'), findsNothing);
    expect(find.text('Завершить инцидент'), findsNothing);
  });

  for (final (label, access, kind, id, offline) in [
    ('без полномочий', false, OrganizationFunction.uk, 418, false),
    ('для РСО', true, OrganizationFunction.rso, 418, false),
    ('без синхронизации', true, OrganizationFunction.both, -418, false),
    ('для РСО без связи', true, OrganizationFunction.rso, 418, true),
  ]) {
    testWidgets('Не запрашивает финансы при закрытии $label', (tester) async {
      final api = _Api();
      bool? close;
      await _build(
        tester,
        api,
        access: access,
        kind: kind,
        id: id,
        offline: offline,
        completion: (done) => close = done,
      );
      await tester.tap(find.text('Проверить'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Блок управления'), findsNothing);
      expect(find.text('Добавить закупку'), findsNothing);
      expect(api.calls, isEmpty);
      expect(close, true);
    });
  }

  for (final offline in [true, false]) {
    testWidgets(
      'Нет связи до проверки (offline=$offline) · только явное аварийное завершение',
      (tester) async {
        final api = _Api()..networkError = true;
        bool? close;
        await _build(
          tester,
          api,
          kind: OrganizationFunction.both,
          offline: offline,
          completion: (done) => close = done,
        );
        await tester.tap(find.text('Проверить'));
        await tester.pumpAndSettle();
        expect(close, isNull);
        expect(
          find.textContaining('деньги и резервы сохранятся'),
          findsOneWidget,
        );
        expect(find.text('Завершить без проверки'), findsNothing);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Завершить инцидент'),
          ),
          findsNothing,
        );
        await tester.tap(find.text('Продолжить работы'));
        await tester.pumpAndSettle();
        expect(close, false);
        await tester.tap(find.text('Проверить'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Завершить аварийно'));
        await tester.pumpAndSettle();
        expect(close, true);
        if (offline) expect(api.calls, isEmpty);
        expect(api.bodies, isEmpty);
      },
    );
  }

  testWidgets(
    'Скрытые поручения не раскрываются и мешают обычному завершению',
    (tester) async {
      final api = _Api()
        ..rows.clear()
        ..hidden = true;
      bool? close;
      await _build(tester, api, completion: (done) => close = done);
      await tester.tap(find.text('Проверить'));
      await tester.pumpAndSettle();
      expect(find.textContaining('вне вашего доступа'), findsOneWidget);
      expect(find.text('Завершить инцидент'), findsNothing);
      expect(find.text('Передать на контроль'), findsNothing);
      expect(find.text('Итог работ'), findsNothing);
      expect(find.textContaining('Монтаж'), findsNothing);
      await tester.tap(find.text('Аварийное завершение'));
      await tester.pumpAndSettle();
      expect(close, isNull);
      await tester.tap(find.text('Завершить аварийно'));
      await tester.pumpAndSettle();
      expect(close, true);
      expect(api.bodies, isEmpty);
    },
  );

  testWidgets('После конфликта закрытие недоступно до новой проверки', (
    tester,
  ) async {
    final api = _Api()
      ..rows.removeLast()
      ..stale = true;
    bool? close;
    await _build(tester, api, completion: (done) => close = done);
    await tester.tap(find.text('Проверить'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Проверили');
    final finish = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Завершить инцидент'),
    );
    await tester.tap(finish);
    await tester.pumpAndSettle();
    expect(finish, findsNothing);
    await tester.ensureVisible(find.text('Проверить заново'));
    await tester.tap(find.text('Проверить заново'));
    await tester.pumpAndSettle();
    expect(find.textContaining('вне вашего доступа'), findsOneWidget);
    expect(finish, findsNothing);
    expect(close, isNull);
    expect(api.bodies, hasLength(1));
  });

  testWidgets('Для ремонта без закупок нет обязательных полей', (tester) async {
    final api = _Api()..rows.clear();
    bool? close;
    await _build(tester, api, completion: (done) => close = done);
    expect(find.text('Для ремонта требуется оборудование?'), findsOneWidget);
    await tester.tap(find.text('Проверить'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(close, true);
    expect(api.bodies, isEmpty);
  });

  testWidgets('Перед завершением требует решения и приватный итог работ', (
    tester,
  ) async {
    final api = _Api();
    bool? close;
    await _build(tester, api, completion: (done) => close = done);
    Future<void> tap(String label) async {
      final button = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(label),
      );
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Проверить'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Завершить инцидент'),
      ),
      findsNothing,
    );
    expect(api.bodies, isEmpty);
    await tap('Передать на контроль');
    await tap('Подтвердить «Передать на контроль»');
    expect(api.bodies, isEmpty);
    expect(find.text('Укажите причину решения'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).first,
      'Ждём ответ поставщика',
    );
    await tap('Подтвердить «Передать на контроль»');
    expect(api.bodies, isEmpty);
    expect(find.text('Выберите ответственного за контроль'), findsOneWidget);
    expect(api.calls.last, '/purchases/53/controllers');
    await tap('Ответственный за контроль');
    await tester.tap(find.textContaining('Лидия Зимина').last);
    await tester.pumpAndSettle();
    await tap('Подтвердить «Передать на контроль»');
    expect(api.bodies.single, {
      'version': 5,
      'reason': 'Ждём ответ поставщика',
      'control_id': 7,
    });
    expect(
      find.text('На отдельном контроле · Лидия Зимина · № 7'),
      findsOneWidget,
    );
    await tap('Завершить инцидент');
    expect(find.text('Укажите итог работ'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Проверили работу дверей');
    await tap('Завершить инцидент');
    expect(api.calls.last, '/purchases/incidents/418/completion');
    expect(api.bodies.last, {
      'summary': 'Проверили работу дверей',
      'versions': {'52': 4, '53': 6},
    });
    expect(close, true);
  });

  testWidgets('Отмена оставляет инцидент и поручения без изменений', (
    tester,
  ) async {
    final api = _Api();
    bool? close;
    await _build(tester, api, completion: (done) => close = done);
    await tester.tap(find.text('Проверить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Продолжить работы'));
    await tester.pumpAndSettle();
    expect(close, false);
    expect(api.bodies, isEmpty);
  });

  testWidgets('Проверка защищает архив перед локальной очередью удаления', (
    tester,
  ) async {
    final api = _Api();
    bool? remove;
    await _build(tester, api, completion: (done) => remove = done);
    await tester.ensureVisible(find.text('Удалить'));
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(remove, false);
    expect(find.textContaining('Сохраните инцидент в архиве'), findsOneWidget);
    expect(api.bodies, isEmpty);
  });

  testWidgets('Смена организации скрывает карточку и диалог', (tester) async {
    final api = _Api();
    bool? close;
    await _build(tester, api, completion: (done) => close = done);
    await tester.tap(find.text('Проверить'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(IncidentPurchaseBlock)),
    );
    container
        .read(currentOrganizationFunctionProvider.notifier)
        .set(OrganizationFunction.rso);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('Блок управления'), findsNothing);
    expect(close, false);
    expect(api.bodies, isEmpty);
  });

  testWidgets(
    'Сигнал обновляет только текущий инцидент и убирает отозванный доступ',
    (tester) async {
      final api = _Api();
      final sync = FakeSync();
      addTearDown(sync.dispose);
      bindFinanceSync(api, sync);
      await _build(tester, api);
      expect(api.calls, ['/purchases']);
      api.rows.last['title'] = 'Монтаж после согласования';
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Монтаж после согласования'), findsOneWidget);
      expect(api.calls, ['/purchases', '/purchases']);
      sync.denied = true;
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Монтаж'), findsNothing);
      expect(find.text('Добавить закупку'), findsNothing);
      expect(api.calls, hasLength(2));
    },
  );

  for (final deviceOffline in [true, false]) {
    testWidgets('Снимок не разрешает завершение, режим сети $deviceOffline', (
      tester,
    ) async {
      final api = _Api()..rows.removeLast();
      final sync = FakeSync()
        ..offline = deviceOffline
        ..snapshotTime = DateTime(2026, 12, 1, 12);
      addTearDown(sync.dispose);
      bindFinanceSync(api, sync);
      bool? close;
      await _build(
        tester,
        api,
        offline: deviceOffline,
        completion: (done) => close = done,
      );
      expect(find.byType(FinanceSyncBar), findsOneWidget);
      expect(find.textContaining('Блок управления'), findsOneWidget);
      expect(find.text('Добавить закупку'), findsOneWidget);
      expect(find.text('Завершить инцидент'), findsNothing);
      await tester.ensureVisible(find.text('Проверить'));
      await tester.tap(find.text('Проверить'));
      await tester.pumpAndSettle();
      expect(find.text('Завершить аварийно'), findsOneWidget);
      expect(close, isNull);
      await tester.tap(find.text('Продолжить работы'));
      await tester.pumpAndSettle();
      expect(close, false);
      expect(api.calls, ['/purchases']);
      expect(api.bodies, isEmpty);
    });
  }

  for (final hasUuid in [true, false]) {
    testWidgets('Черновик для локального инцидента при наличии UUID $hasUuid', (
      tester,
    ) async {
      final api = _Api();
      final sync = FakeSync()..offline = true;
      addTearDown(sync.dispose);
      bindFinanceSync(api, sync);
      await _build(
        tester,
        api,
        id: -418,
        offline: true,
        local: [
          IncidentResponse(
            id: -418,
            localUUID: hasUuid ? '192ba7bc-7d59-4298-a857-e4d540a3eea2' : null,
          ),
        ],
      );
      expect(
        find.text('Добавить закупку'),
        hasUuid ? findsOneWidget : findsNothing,
      );
      expect(
        find.textContaining('Закупки доступны после синхронизации'),
        hasUuid ? findsNothing : findsOneWidget,
      );
      expect(api.calls, isEmpty);
    });
  }

  testWidgets(
    'Проверка сохраняет введённый итог, новая версия требует подтверждения',
    (tester) async {
      final api = _Api()..rows.removeLast();
      final sync = FakeSync();
      addTearDown(sync.dispose);
      bindFinanceSync(api, sync);
      await _build(tester, api);
      await tester.tap(find.text('Проверить'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Проверили двери');
      api.rows.single['local_time'] = '10:25';
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.text('Проверить заново'), findsNothing);
      api.rows.single['version'] = 5;
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.text('Проверили двери'), findsOneWidget);
      expect(find.textContaining('Закупки изменились'), findsOneWidget);
      final finish = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Завершить инцидент'),
      );
      expect(finish, findsNothing);
      expect(api.bodies, isEmpty);
      await tester.ensureVisible(find.text('Проверить заново'));
      await tester.tap(find.text('Проверить заново'));
      await tester.pumpAndSettle();
      expect(find.text('Проверили двери'), findsOneWidget);
      await tester.tap(finish);
      await tester.pumpAndSettle();
      expect(api.bodies.single, {
        'summary': 'Проверили двери',
        'versions': {'52': 5},
      });
    },
  );

  testWidgets(
    'Сигнал сохраняет выбор и причину, при отзыве прав сбрасывает только адресата',
    (tester) async {
      final api = _Api();
      final sync = FakeSync();
      addTearDown(sync.dispose);
      bindFinanceSync(api, sync);
      await _build(tester, api);
      Future<void> tap(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('Проверить');
      await tap('Передать на контроль');
      await tester.enterText(
        find.byType(TextField).first,
        'Ждём ответ поставщика',
      );
      await tap('Ответственный за контроль');
      await tester.tap(find.textContaining('Лидия Зимина').last);
      await tester.pumpAndSettle();
      api.candidates.add({
        'id': 42,
        'name': 'Егор Васин',
        'position': 'Бухгалтер',
      });
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.text('Ждём ответ поставщика'), findsOneWidget);
      expect(find.textContaining('Лидия Зимина'), findsOneWidget);
      api.candidates.removeWhere((person) => person['id'] == 7);
      sync.changed();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Полномочия сотрудника изменились'),
        findsOneWidget,
      );
      expect(find.textContaining('Лидия Зимина'), findsNothing);
      expect(find.text('Ждём ответ поставщика'), findsOneWidget);
      await tap('Подтвердить «Передать на контроль»');
      expect(find.text('Выберите ответственного за контроль'), findsOneWidget);
      expect(
        api.calls.where((p) => p == '/purchases/53/controllers'),
        hasLength(3),
      );
      expect(api.bodies, isEmpty);
    },
  );
}
