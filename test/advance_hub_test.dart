import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/case_screen.dart';
import 'package:teploservice_flutter/finance/advances/hub.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_vault.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/utils/constants.dart';

const _root = '/finance/advances';

class _Local implements HttpClientAdapter {
  _Local(this.reply);
  final FutureOr<ResponseBody> Function(RequestOptions) reply;
  final requests = <RequestOptions>[];
  late final api = AdvanceApi(Dio()..httpClientAdapter = this);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return reply(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object value, [int code = 200]) => ResponseBody.fromString(
  jsonEncode(value),
  code,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
  },
);

AdvanceJson _card(
  int id, {
  String status = 'approved',
  AdvanceJson? state,
  int buyer = 11,
  String? title,
}) => {
  'id': id,
  'version': 4,
  'buyer_id': buyer,
  'status': status,
  'limit_cents': 120000,
  'data': {
    'purpose': title ?? 'Четыре лампы',
    'method': 'cash',
    'buyer_name': 'Петров',
    'total_cents': 120000,
    'items': [
      {
        'name': 'Лампа светодиодная',
        'unit': 'шт.',
        'qty': 4,
        'amount_cents': 120000,
      },
    ],
  },
  'state': state ?? {},
};

AdvanceJson _context(List<String> rights) => {
  'user_id': 11,
  'organization_id': 4,
  'today': '2026-12-30',
  'rights': rights,
  'people': [],
  'accounts': [],
  'houses': [],
};

AdvanceScope _scope(
  AdvanceApi api,
  List<String> rights, {
  AdvanceJson? card,
  Future<void> Function(int)? open,
}) => AdvanceScope(
  api: api,
  contextData: _context(rights),
  purchase: card,
  refresh: () async {},
  open: open ?? (_) async {},
  command: api.command,
  upload: (kind) => api.upload(kind, purchaseId: card?['id']),
);

Widget _screen(Widget child, {double scale = 1}) => MaterialApp(
  home: Scaffold(
    body: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: child,
    ),
  ),
);

Future<ProviderContainer> _showHub(
  WidgetTester tester,
  _Local server,
  AdvanceHub hub, {
  double scale = 1,
}) async {
  final container = ProviderContainer(
    overrides: [advanceApiProvider.overrideWithValue(server.api)],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: tester.view.physicalSize / tester.view.devicePixelRatio,
            textScaler: TextScaler.linear(scale),
          ),
          child: hub,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets(
    '№80 Одновременная отправка одной заявки с потерей ответа проверяет один UUID',
    (tester) async {
      await tester.runAsync(() async {
        final server = _Local((options) {
          if (options.method == 'POST') {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.receiveTimeout,
            );
          }
          return _json({
            'result': {'id': 7},
            'purchase': _card(7, status: 'draft'),
            'replayed': true,
          });
        });
        final results = await Future.wait([
          server.api.command('purchases.create', {
            'purpose': 'Лампы',
            'items': [
              {'qty': 4, 'name': 'СД'},
            ],
          }),
          server.api.command('purchases.create', {
            'items': [
              {'name': 'СД', 'qty': 4},
            ],
            'purpose': 'Лампы',
          }),
        ]);
        expect(server.requests.map((r) => r.method), ['POST', 'GET']);
        final first = server.requests.first;
        expect(first.path, '$_root/command');
        expect(first.data['purchase_id'], null);
        expect(first.data['action'], 'purchases.create');
        final uid = first.data['request_id'];
        expect(
          uid,
          matches(
            RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
            ),
          ),
        );
        expect(server.requests.last.path, '$_root/requests/$uid');
        expect(first.extra[skipAuthReplayExtraKey], isTrue);
        expect(first.extra[retrySkipExtraKey], isTrue);
        expect(results.map((r) => r['purchase']['id']), [7, 7]);
        expect(results.map((r) => r['replayed']), [true, true]);
      });
    },
  );

  testWidgets(
    '№93 Кассир восстанавливает выдачу по прежнему ключу после недоступности проверки',
    (tester) async {
      await tester.runAsync(() async {
        var online = false;
        final server = _Local(
          (o) => online
              ? _json({
                  'result': {
                    'order': {'number': '2026-01'},
                  },
                  'purchase': _card(3),
                  'replayed': true,
                })
              : _json({}, 503),
        );
        final scope = _scope(server.api, ['advance.cash'], card: _card(3));
        Future<AdvanceJson> run() =>
            scope.command('cash.execute', {'order_id': 'cash-12'});
        await expectLater(run(), throwsA(isA<AdvanceException>()));
        expect(server.requests.map((r) => r.method), ['POST', 'GET']);
        online = true;
        final result = await run();
        expect(server.requests.map((r) => r.method), ['POST', 'GET', 'GET']);
        expect(server.requests[2].path, server.requests[1].path);
        expect(result['result']['order']['number'], '2026-01');
      });
    },
  );

  testWidgets(
    '№85 Карточка привязывает команду к показанной версии и не повторяет конфликт',
    (tester) async {
      await tester.runAsync(() async {
        final server = _Local(
          (o) => _json({'detail': 'Заявка уже изменена.'}, 409),
        );
        final scope = _scope(server.api, [
          'advance.approve',
        ], card: _card(3, status: 'submitted'));
        await expectLater(
          scope.command('purchases.approve', {'limit_cents': 120000}),
          throwsA(
            isA<AdvanceException>()
                .having((e) => e.statusCode, 'HTTP', 409)
                .having((e) => e.message, 'причина', 'Заявка уже изменена.'),
          ),
        );
        expect(server.requests.single.data['purchase_id'], 3);
        expect(server.requests.single.data['version'], 4);
        await expectLater(
          scope.command('purchases.approve', {}, purchaseId: 7),
          throwsA(isA<AdvanceException>()),
        );
        expect(server.requests, hasLength(1));
      });
    },
  );

  testWidgets(
    '№116 Смена сеанса блокирует выдачу файла и повтор по прежней ссылке',
    (tester) async {
      await tester.runAsync(() async {
        final started = Completer<void>();
        final sent = Completer<ResponseBody>();
        final server = _Local((o) {
          started.complete();
          return sent.future;
        });
        await expectLater(
          server.api.get('/../accounts'),
          throwsA(isA<AdvanceException>()),
        );
        await expectLater(
          server.api.get('https://example.invalid'),
          throwsA(isA<AdvanceException>()),
        );
        expect(server.requests, isEmpty);
        final waiting = expectLater(
          server.api.bytes('/files/13'),
          throwsA(isA<AdvanceException>()),
        );
        await started.future;
        server.api.close();
        sent.complete(ResponseBody.fromBytes([2, 4, 8], 200));
        await waiting;
        await expectLater(
          server.api.bytes('/files/13'),
          throwsA(isA<AdvanceException>()),
        );
        final req = server.requests.single;
        expect(req.path, '$_root/files/13');
        expect(req.extra[offlineNoStoreExtraKey], true);
        expect(req.extra[offlineSkipFallbackExtraKey], true);
        expect(req.followRedirects, false);
      });
    },
  );

  testWidgets(
    '№119 Неполный ответ и отсутствующий результат не подтверждают операцию',
    (tester) async {
      await tester.runAsync(() async {
        final server = _Local(
          (o) => o.method == 'POST' ? _json({'queued': true}) : _json({}, 404),
        );
        await expectLater(
          server.api.command('purchases.submit', {}, purchaseId: 9, version: 4),
          throwsA(isA<AdvanceException>()),
        );
        expect(server.requests.map((o) => o.method), ['POST', 'GET']);
      });
    },
  );

  testWidgets(
    '№99 Сводка разделяет принятую сумму и остаток до и после возврата',
    (tester) async {
      final state = <String, dynamic>{
        'issued_cents': 120000,
        'accepted_cents': 112000,
        'balance_cents': 8000,
        'final_report': true,
      };
      Future<void> show(String status) => tester.pumpWidget(
        _screen(
          SingleChildScrollView(
            child: AdvanceCaseSummary(
              view: AdvanceCaseView(
                _card(5, status: status, state: state),
                _context(['advance.buy']),
              ),
            ),
          ),
        ),
      );
      await show('approved');
      expect(find.text('Принято ${formatMoney(112000)}'), findsOneWidget);
      expect(
        find.textContaining('осталось вернуть ${formatMoney(8000)}'),
        findsOneWidget,
      );
      state.addAll({
        'balance_cents': 0,
        'returned_cents': 8000,
        'money_closed': true,
      });
      await show('purchased');
      expect(find.text('Возвращено ${formatMoney(8000)}'), findsOneWidget);
      expect(find.textContaining('осталось вернуть'), findsNothing);
      expect(find.text('Подотчёт закрыт'), findsOneWidget);
    },
  );

  testWidgets(
    '№101 Перерасход становится долгом только по утверждённому сальдо',
    (tester) async {
      final state = <String, dynamic>{
        'reports': [
          {'status': 'checked', 'amount_cents': 126000},
        ],
        'issued_cents': 120000,
        'balance_cents': 120000,
      };
      Future<void> show() => tester.pumpWidget(
        _screen(
          SingleChildScrollView(
            child: AdvanceCaseSummary(
              view: AdvanceCaseView(
                _card(4, state: state),
                _context(['advance.approve']),
              ),
            ),
          ),
        ),
      );
      await show();
      expect(find.textContaining('утвердить авансовый отчёт'), findsOneWidget);
      expect(find.textContaining('Долг организации'), findsNothing);
      state.addAll({
        'reports': [
          {'status': 'approved'},
        ],
        'accepted_cents': 126000,
        'balance_cents': -6000,
      });
      await show();
      expect(
        find.text('Долг организации ${formatMoney(6000)}'),
        findsOneWidget,
      );
      expect(find.textContaining('нужно возместить'), findsOneWidget);
    },
  );

  testWidgets(
    '№118 Поиск и личные фильтры на экране 320 точек с крупным шрифтом',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final client = _Local((o) => _json({}, 404));
      int? opened;
      final scope = _scope(
        client.api,
        ['advance.buy'],
        open: (id) async {
          opened = id;
        },
      );
      await tester.pumpWidget(
        _screen(
          AdvanceQueue(
            scope: scope,
            header: const Text('Подотчёт и закупки'),
            purchases: [
              _card(5, status: 'draft'),
              _card(
                6,
                title: 'Личная покупка',
                state: {'issued_cents': 300, 'report_due': '2026-12-27'},
              ),
            ],
          ),
          scale: 1.55,
        ),
      );
      expect(find.textContaining('Мои заявки'), findsOneWidget);
      expect(find.textContaining('К выдаче'), findsNothing);
      expect(find.textContaining('На согласовании'), findsNothing);
      expect(find.text('Просрочено · 1'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'личная');
      await tester.pumpAndSettle();
      expect(find.text('Четыре лампы'), findsNothing);
      await tester.ensureVisible(find.text('Личная покупка'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Личная покупка'));
      expect(opened, 6);
      expect(tester.takeException(), null);
    },
  );

  testWidgets(
    '№118 Директор видит раздельные очереди смет, приказов и проверенных отчётов',
    (tester) async {
      final client = _Local((o) => _json({}, 404));
      await tester.pumpWidget(
        _screen(
          AdvanceQueue(
            scope: _scope(client.api, ['advance.approve']),
            header: const Text('Подотчёт'),
            initial: 'approval',
            purchases: [
              _card(5, status: 'submitted'),
              _card(
                6,
                title: 'Подписание',
                state: {
                  'order': {'status': 'pending'},
                },
              ),
              _card(
                7,
                title: 'Отчёт на утверждение',
                state: {
                  'reports': [
                    {'status': 'checked'},
                  ],
                },
              ),
            ],
          ),
        ),
      );
      expect(find.text('На согласовании · 3'), findsOneWidget);
      await tester.tap(find.text('Авансовые отчёты · 1'));
      await tester.pumpAndSettle();
      expect(find.text('Отчёт на утверждение'), findsOneWidget);
      expect(find.text('Подписание'), findsNothing);
      await tester.tap(find.text('Приказы · 1'));
      await tester.pumpAndSettle();
      expect(find.text('Подписание'), findsOneWidget);
      expect(find.text('Отчёт на утверждение'), findsNothing);
    },
  );

  testWidgets(
    '№120 Сверка прежних закупок регистрирует отметку только после ввода основания',
    (tester) async {
      final server = _Local(
        (o) => o.method == 'GET'
            ? _json({
                'total_cents': 30000,
                'purchases': [
                  {
                    'id': 25,
                    'title': 'Стеллаж',
                    'reviewed': false,
                    'version': 9,
                    'advance_cents': 30000,
                  },
                ],
              })
            : _json({
                'result': {'legacy_id': 25},
                'purchase': null,
                'replayed': false,
              }),
      );
      Future<void> show(String right) async {
        await tester.pumpWidget(
          _screen(
            SingleChildScrollView(
              child: AdvanceArchive(scope: _scope(server.api, [right])),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show('advance.read');
      expect(find.textContaining('Стеллаж'), findsOneWidget);
      expect(find.text('Результат проверки'), findsNothing);
      await show('advance.account');
      await tester.tap(find.text('Результат проверки'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Проверено бухгалтером'));
      await tester.pumpAndSettle();
      expect(server.requests.every((r) => r.method == 'GET'), isTrue);
      await tester.enterText(find.byType(TextFormField), 'Сверено по РКО № 25');
      await tester.tap(find.text('Проверено бухгалтером'));
      await tester.pumpAndSettle();
      final applied = server.requests.where((r) => r.method == 'POST').single;
      expect(applied.data['action'], 'transition.review');
      expect(applied.data['purchase_id'], null);
      expect(applied.data['body'], {
        'legacy_id': 25,
        'legacy_version': 9,
        'reason': 'Сверено по РКО № 25',
      });
    },
  );
  testWidgets('№118 Кассир не может подменить получателя или смету в команде', (
    tester,
  ) async {
    final server = _Local((o) => _json({}, 404));
    final scope = _scope(server.api, [
      'advance.cash',
    ], card: _card(3, buyer: 7));
    for (final fields in [
      {'buyer_id': 11},
      {'recipient_id': 11},
      {'limit_cents': 5000000},
      {'items': []},
    ]) {
      await expectLater(
        scope.command('cash.prepare', fields),
        throwsA(isA<AdvanceException>()),
      );
    }
    expect(server.requests, isEmpty);
  });

  testWidgets(
    '№116 Идентификаторы другой организации или сотрудника отклоняются до выдачи данных',
    (tester) async {
      await tester.runAsync(() async {
        final server = _Local(
          (o) => _json({
            'context': _context(['advance.read']),
            'purchases': [_card(6)],
          }),
        );
        for (final owner in [(4, 14), (7, 11)]) {
          final api = AdvanceApi(
            Dio()..httpClientAdapter = server,
            organizationId: owner.$1,
            userId: owner.$2,
          );
          await expectLater(
            api.get(''),
            throwsA(
              isA<AdvanceException>().having(
                (e) => e.statusCode,
                'нет доступа',
                403,
              ),
            ),
          );
          api.close();
        }
        final wrong = _scope(
          server.api,
          ['advance.cash'],
          card: {..._card(8), 'organization_id': 12},
        );
        await expectLater(
          wrong.command('cash.execute', {}),
          throwsA(isA<AdvanceException>()),
        );
        expect(server.requests.map((r) => r.method), ['GET', 'GET']);
      });
    },
  );

  testWidgets(
    '№119 После обрыва и перезапуска команда проверяется по защищённой квитанции',
    (tester) async {
      await tester.runAsync(() async {
        final tmp = await Directory.systemTemp.createTemp('advance-hub-token-');
        const path = MethodChannel('plugins.flutter.io/path_provider');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(path, (call) async => tmp.path);
        FlutterSecureStorage.setMockInitialValues({});
        try {
          bool online = false;
          final server = _Local((o) {
            if (!online) {
              throw DioException(
                requestOptions: o,
                type: DioExceptionType.connectionError,
              );
            }
            return _json({
              'result': {'order_id': 'А-12'},
              'purchase': _card(35),
              'replayed': true,
            });
          });
          AdvanceApi connect() => AdvanceApi(
            Dio()..httpClientAdapter = server,
            receipts: FinanceVault(scope: 'оператор-5'),
          );
          final original = connect();
          const body = {'order_id': 'А-12'};
          await expectLater(
            original.command('cash.execute', body, purchaseId: 35, version: 3),
            throwsA(isA<AdvanceException>()),
          );
          original.close();
          final vault = FinanceVault(scope: 'оператор-5');
          final keys = await vault.keys('');
          final request = server.requests.first.data['request_id'];
          expect(await vault.read(keys.single), {'id': request});
          expect(await FinanceVault(scope: 'оператор-6').keys(''), isEmpty);
          online = true;
          final reopened = connect();
          final recovered = await reopened.command(
            'cash.execute',
            body,
            purchaseId: 35,
            version: 3,
          );
          expect(recovered['replayed'], true);
          expect(server.requests.map((r) => r.method), ['POST', 'GET', 'GET']);
          expect(server.requests.last.path, '$_root/requests/$request');
          expect(await vault.keys(''), isEmpty);
          reopened.close();
        } finally {
          messenger.setMockMethodCallHandler(path, null);
          await tmp.delete(recursive: true);
        }
      });
    },
  );

  testWidgets(
    '№82 История открывает исходную редакцию с причиной на широком экране',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 960));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final server = _Local(
        (o) => _json({
          'events': [
            {
              'action': 'purchases.return',
              'actor_name': 'Руководитель',
              'version': 2,
              'occurred_on': '2026-12-27',
              'purchase': {
                ..._card(3, status: 'returned', title: 'Прежняя смета'),
                'decision': {'reason': 'Уточните количество'},
              },
            },
          ],
        }),
      );
      await tester.pumpWidget(
        _screen(
          SingleChildScrollView(
            child: AdvanceArchive(
              scope: _scope(server.api, ['advance.read'], card: _card(3)),
            ),
          ),
          scale: 1.75,
        ),
      );
      await tester.pumpAndSettle();
      expect(server.requests.single.path, '$_root/history/3');
      await tester.tap(find.text('Версия 2 · 27.12.2026'));
      await tester.pumpAndSettle();
      expect(find.text('Прежняя смета'), findsOneWidget);
      expect(find.text('Уточните количество'), findsOneWidget);
      expect(find.textContaining('Лампа светодиодная'), findsOneWidget);
      expect(server.requests.single.method, 'GET');
      expect(tester.takeException(), null);
    },
  );
  testWidgets(
    '№104 Скан прикрепляется к конкретной заявке, отмена и неподходящий тип не отправляются',
    (tester) async {
      await tester.runAsync(() async {
        final tmp = await Directory.systemTemp.createTemp(
          'advance-hub-upload-',
        );
        const picker = MethodChannel('miguelruivo.flutter.plugins.filepicker');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        try {
          final file = File('${tmp.path}/чек.PNG');
          await file.writeAsBytes(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
            ),
          );
          bool cancel = false;
          messenger.setMockMethodCallHandler(
            picker,
            (call) async => cancel
                ? null
                : [
                    {
                      'name': 'чек.PNG',
                      'size': file.lengthSync(),
                      'path': file.path,
                    },
                  ],
          );
          final server = _Local((o) => _json({'id': 121, 'name': 'чек.png'}));
          final scope = _scope(server.api, ['advance.buy'], card: _card(55));
          expect(await scope.upload('receipt'), 121);
          await expectLater(
            scope.upload('form'),
            throwsA(isA<AdvanceException>()),
          );
          cancel = true;
          expect(await scope.upload('receipt'), isNull);
          final sent = server.requests.single;
          expect(sent.path, '$_root/files');
          final data = sent.data as FormData;
          expect(Map.fromEntries(data.fields), {
            'kind': 'receipt',
            'purchase_id': '55',
          });
          expect(data.files.single.value.contentType.toString(), 'image/png');
          expect(data.files.single.value.filename, 'чек.PNG');
          expect(data.files.single.value.length, file.lengthSync());
        } finally {
          messenger.setMockMethodCallHandler(picker, null);
          await tmp.delete(recursive: true);
        }
      });
    },
  );
  testWidgets('№118 Изоляция экрана при смене роли во время просмотра заявки', (
    tester,
  ) async {
    final server = _Local(
      (o) => switch (o.path) {
        _root => _json({
          'context': _context(['advance.buy']),
          'purchases': [_card(17, status: 'draft')],
        }),
        '$_root/17' => _json(_card(17, status: 'draft')),
        '$_root/history/17' => _json({'events': []}),
        _ => _json({}, 404),
      },
    );
    final container = await _showHub(tester, server, const AdvanceHub());
    await tester.ensureVisible(find.text('Четыре лампы'));
    await tester.tap(find.text('Четыре лампы'));
    await tester.pumpAndSettle();
    expect(server.requests.last.path, '$_root/17');
    expect(server.requests[1].queryParameters, {'context_only': true});
    expect(find.text('Касса и ордера'), findsNothing);
    final history = find.text('История заявки');
    await tester.ensureVisible(history);
    await tester.tap(history);
    await tester.pumpAndSettle();
    expect(server.requests.last.path, '$_root/history/17');
    final replacement = _Local((o) => _json({}, 403));
    container.updateOverrides([
      advanceApiProvider.overrideWithValue(replacement.api),
    ]);
    await tester.pumpAndSettle();
    expect(find.textContaining('доступ изменился'), findsOneWidget);
    expect(find.textContaining('лампы', skipOffstage: false), findsNothing);
    expect(replacement.requests, isEmpty);
  });

  testWidgets(
    '№118 Прямой вход в банк без права закрыт до запроса банковских данных',
    (tester) async {
      final server = _Local(
        (o) => _json({
          'context': _context(['advance.buy']),
          'purchases': [],
        }),
      );
      await _showHub(tester, server, const AdvanceHub(section: 'bank'));
      expect(find.text('Раздел недоступен'), findsOneWidget);
      expect(server.requests.single.path, _root);
    },
  );

  testWidgets(
    '№118 Банковской роли доступен ввод остатка через раздел счетов на узком экране',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final server = _Local(
        (o) => switch (o.path) {
          _root => _json({
            'context': _context(['advance.bank']),
            'purchases': [],
          }),
          '$_root/access/desk' => _json({'accounts': [], 'reviews': []}),
          _ => _json({}, 404),
        },
      );
      await _showHub(tester, server, const AdvanceHub(), scale: 1.55);
      final access = find.text('Кассы, счета и смены');
      await tester.ensureVisible(access);
      await tester.tap(access);
      await tester.pumpAndSettle();
      expect(server.requests.last.path, '$_root/access/desk');
      expect(find.textContaining('Нет доступных касс'), findsOneWidget);
      expect(find.text('Добавить кассу или счёт'), findsNothing);
      expect(tester.takeException(), null);
    },
  );

  testWidgets(
    '№119 Редактор открывается из инцидента после потери связи и сохраняет черновик без отправки',
    (tester) async {
      final folder = Directory.systemTemp.createTempSync('advance-hub-draft-');
      const storage = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(storage, (call) async => folder.path);
      FlutterSecureStorage.setMockInitialValues({});
      addTearDown(() {
        messenger.setMockMethodCallHandler(storage, null);
        folder.deleteSync(recursive: true);
      });
      final server = _Local((o) {
        if (o.path == _root) {
          return _json({
            'context': _context(['advance.create']),
            'purchases': [],
          });
        }
        throw DioException(
          requestOptions: o,
          type: DioExceptionType.connectionError,
        );
      });
      await _showHub(tester, server, const AdvanceHub(incidentId: 123));
      await tester.tap(find.text('Запросить деньги'));
      await tester.pumpAndSettle();
      expect(server.requests.last.queryParameters, {'incident_id': 123});
      final field = find.widgetWithText(TextFormField, 'Цель покупки');
      await tester.enterText(field, 'Запас светодиодных ламп');
      await tester.pumpAndSettle();
      final save = find.text('Сохранить на устройстве');
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(save);
        final vault = FinanceVault(
          scope: jsonEncode([
            'advance-purchases',
            AppConstants.baseUrl,
            4,
            11,
            ['advance.create'],
          ]),
        );
        final draft = await vault.read('ui/purchases/new/123');
        expect(draft?['body']['purpose'], 'Запас светодиодных ламп');
        expect(draft?['body']['incident_id'], 123);
      });
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Черновик сохранён на устройстве'),
        findsOneWidget,
      );
      expect(server.requests.every((r) => r.method == 'GET'), isTrue);
      expect(folder.listSync(recursive: true).whereType<File>(), isNotEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
