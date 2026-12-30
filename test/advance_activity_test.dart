import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/finance/advances/activity.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/finance_api.dart' show formatMoney;
import 'package:teploservice_flutter/finance/finance_vault.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';

class _Service extends AdvanceApi {
  _Service() : super(Dio());
  final gets = <(String, AdvanceJson)>[];
  final commands = <(String, AdvanceJson, int?, int?)>[];
  final uploaded = <String>[];
  final opened = <int>[];
  Completer<void>? wait;
  bool fail = false;
  bool foreign = false;
  int version = 5;
  int installed = 0;
  bool received = true;
  bool offline = false;
  List<String> rights = ['advance.material'];
  late StateSetter update;

  AdvanceJson get lot => {
    'name': 'Лампа',
    'unit': 'шт.',
    'report_id': 8,
    'row_index': 0,
    'report_number': 'АО-8',
    'house_id': 14,
    'date': '2026-09-10',
    'last_date': '2026-09-10',
    'purchased_qty': 4,
    'purchased_cents': 112000,
    'installed_qty': installed,
    'installed_cents': installed * 28000,
    'remaining_qty': 4 - installed,
    'remaining_cents': (4 - installed) * 28000,
    'pending_qty': received ? 0 : 4,
    'pending_cents': received ? 0 : 112000,
    'holders': [
      if (received)
        {
          'user_id': 3,
          'qty': 4 - installed,
          'amount_cents': (4 - installed) * 28000,
        },
    ],
  };
  @override
  Future<dynamic> get(String path, {AdvanceJson? query}) async {
    gets.add((path, query!));
    switch (path) {
      case '/activity/works':
        return [
          {'id': 84, 'label': 'Свет в подъезде'},
        ];
      case '/activity/recipients':
        return [
          {'id': 6, 'label': 'Сменщик'},
        ];
      case '/activity/summary':
        final totals = {
          'purchased_cents': 112000,
          'used_cents': 84000,
          'installed_cents': 84000,
          'remaining_cents': 28000,
        };
        return {
          'year': query['year'],
          'organization_id': foreign ? 2 : 1,
          'as_of': '2026-09-20',
          'totals': totals,
          'houses': [
            {...totals, 'label': 'Летняя, 1', 'house_id': 14},
          ],
          'rows': [
            {
              ...lot,
              ...totals,
              'remaining_qty': 1,
              'purchase_id': 12,
              'number': 'З-12',
            },
          ],
        };
      default:
        throw StateError('Неизвестный путь $path');
    }
  }

  AdvanceScope scope({bool summary = false}) => AdvanceScope(
    api: this,
    contextData: {
      'user_id': 3,
      'organization_id': 1,
      'today': '2026-09-20',
      'rights': rights,
      'offline': offline,
      'houses': [
        {'id': 14, 'name': 'Летняя, 1'},
      ],
    },
    purchase: summary
        ? null
        : {
            'id': 12,
            'organization_id': 1,
            'version': version,
            'status': 'purchased',
            'panels': {
              'activity': {
                'purchase_id': 12,
                'rows': [lot],
                'purchased_cents': 112000,
                'remaining_cents': (4 - installed) * 28000,
                'returned_cents': 0,
                'used_cents': installed * 28000,
                'open': true,
              },
            },
          },
    refresh: () async {},
    open: (id) async {
      opened.add(id);
    },
    upload: (kind) async {
      uploaded.add(kind);
      return uploaded.length;
    },
    command: (action, body, {requestId, purchaseId, version}) async {
      commands.add((action, body, purchaseId, version));
      if (wait != null) await wait!.future;
      if (fail) throw const AdvanceException('Сервер не подтвердил операцию.');
      final n = int.parse(body['qty']);
      update(() {
        if (action == 'activity.install') installed += n;
        if (action == 'activity.receive') received = true;
        this.version++;
      });
      return {
        'result': {
          'kind': action.split('.').last,
          'row_index': 0,
          'report_id': 8,
          'qty': n,
          'amount_cents': 28000 * n,
        },
        'replayed': false,
      };
    },
  );

  Future<void> show(
    WidgetTester t, {
    bool summary = false,
    bool narrow = false,
  }) async {
    if (narrow) {
      await t.binding.setSurfaceSize(const Size(320, 680));
      addTearDown(() => t.binding.setSurfaceSize(null));
    }
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          offlineIdentityProvider.overrideWithBuild(
            (_, _) => (org: 1, user: 3, suffix: '_test', folder: 'server'),
          ),
          dioProvider.overrideWithValue(
            Dio(BaseOptions(baseUrl: 'https://test.invalid')),
          ),
        ],
        child: MaterialApp(
          theme: narrow ? ThemeData.dark() : ThemeData.light(),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(narrow ? 2 : 1)),
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: StatefulBuilder(
                    builder: (context, set) {
                      update = set;
                      return ActivitySection(scope: scope(summary: summary));
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester t, String label, {bool settle = true}) async {
  final f = find.text(label);
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  if (settle) {
    await t.pumpAndSettle();
  } else {
    await t.pump();
  }
}

Future<void> _fill(WidgetTester t, String qty) async {
  await t.enterText(find.byType(TextField).at(0), qty);
  await t.enterText(find.byType(TextField).at(1), 'Подъезд 2');
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Локальный черновик не затирает ввод и не восстанавливается после смены версии',
    (t) async {
      final root = Directory.systemTemp.createTempSync('advance-activity-');
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async => root.path);
      FlutterSecureStorage.setMockInitialValues({});
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        root.deleteSync(recursive: true);
      });
      final api = _Service()..offline = true;
      await api.show(t);
      Future<void> disk(String text) async {
        final button = find.text(text);
        await t.ensureVisible(button);
        await t.pump();
        await t.runAsync(() async {
          await t.tap(button);
          // All FinanceVault operations run in one FIFO, including from a fresh session.
          await FinanceVault(scope: 'test-completion').keys('');
        });
        await t.pumpAndSettle();
      }

      await _tap(t, 'Установить');
      await _fill(t, '2');
      await disk('В черновик');
      expect(find.textContaining('Черновик сохранён'), findsOneWidget);
      await _tap(t, 'Отмена');
      await _tap(t, 'Установить');
      await disk('Восстановить');
      expect(find.text('Подъезд 2'), findsOneWidget);
      await t.enterText(find.byType(TextField).at(1), 'Другой подъезд');
      await disk('Восстановить');
      expect(find.text('Другой подъезд'), findsOneWidget);
      expect(find.textContaining('В форме есть ввод'), findsOneWidget);
      await _tap(t, 'Отмена');
      api.update(() {
        api.version++;
      });
      await t.pumpAndSettle();
      await _tap(t, 'Установить');
      await disk('Восстановить');
      expect(find.textContaining('Устаревший черновик'), findsOneWidget);
      expect(find.text('Подъезд 2'), findsNothing);
      await disk('Удалить черновик');
      expect(find.textContaining('Черновик удалён'), findsOneWidget);
      expect(api.commands, isEmpty);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    '№108 Четыре лампы, установка трёх по работе дома, остаток 280 ₽',
    (t) async {
      final api = _Service()..received = false;
      await api.show(t);
      expect(find.text('Установить'), findsNothing);
      await _tap(t, 'Получить');
      await _fill(t, '4');
      await _tap(t, 'Подтвердить');
      expect(api.commands.single.$1, 'activity.receive');
      await _tap(t, 'Установить');
      await _fill(t, '3');
      expect(find.text(formatMoney(84000)), findsOneWidget);
      expect(find.text('1 шт. · ${formatMoney(28000)}'), findsOneWidget);
      await _tap(t, 'Выбрать работу');
      expect(api.gets.single.$2, {
        'purchase_id': 12,
        'report_id': 8,
        'row_index': 0,
        'date': '2026-09-20',
      });
      await _tap(t, 'Свет в подъезде · №84');
      await _tap(t, 'Фото до');
      await _tap(t, 'Фото после');
      await _tap(t, 'Подтвердить');
      final (action, body, id, version) = api.commands.last;
      expect((action, id, version), ('activity.install', 12, 6));
      expect(body, {
        'report_id': 8,
        'row_index': 0,
        'qty': '3',
        'place': 'Подъезд 2',
        'date': '2026-09-20',
        'work_id': 84,
        'before_file_id': 1,
        'after_file_id': 2,
      });
      expect(api.uploaded, ['material', 'material']);
      expect(api.commands, hasLength(2));
      expect(
        find.text('Установлено · 3 шт. · ${formatMoney(84000)}'),
        findsOneWidget,
      );
      expect(find.text('1 шт. · ${formatMoney(28000)}'), findsNWidgets(2));
      expect(find.text('Передать'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Узкий экран, крупный шрифт, защита ввода при новой версии и ошибке сети',
    (t) async {
      final api = _Service()..fail = true;
      await api.show(t, narrow: true);
      await _tap(t, 'Установить');
      await _fill(t, '5');
      await _tap(t, 'Подтвердить');
      expect(api.commands, isEmpty);
      await _fill(t, '3');
      api.update(() {
        api.version++;
      });
      await t.pumpAndSettle();
      expect(find.textContaining('Заявка изменилась'), findsOneWidget);
      expect(find.text('Подъезд 2'), findsOneWidget);
      await _tap(t, 'Подтвердить');
      expect(api.commands, isEmpty);
      await _tap(t, 'Остаток проверен');
      await _tap(t, 'Подтвердить');
      expect(api.commands.single.$4, 6);
      expect(find.text('Сервер не подтвердил операцию.'), findsOneWidget);
      expect(find.text('Подъезд 2'), findsOneWidget);
      expect(find.textContaining('Установлено ·'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Передача только выбранному ответственному и защита от повторного нажатия',
    (t) async {
      final api = _Service()..wait = Completer<void>();
      await api.show(t);
      await _tap(t, 'Передать');
      await _fill(t, '2');
      await _tap(t, 'Подтвердить');
      expect(api.commands, isEmpty);
      await _tap(t, 'Выбрать получателя');
      await _tap(t, 'Сменщик · №6');
      await _tap(t, 'Подтвердить', settle: false);
      await _tap(t, 'Подтвердить', settle: false);
      expect(api.commands.single.$2['to_id'], 6);
      expect(api.commands.single.$1, 'activity.transfer');
      api.wait!.complete();
      await t.pumpAndSettle();
      expect(api.commands, hasLength(1));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Без сети нет подтверждения, при отзыве прав форма закрывается', (
    t,
  ) async {
    final api = _Service()..offline = true;
    await api.show(t);
    await _tap(t, 'Списать');
    await _fill(t, '1');
    await t.enterText(find.byType(TextField).at(2), 'Брак');
    await _tap(t, 'Подтвердить');
    expect(api.commands, isEmpty);
    expect(find.text('В черновик'), findsOneWidget);
    api.update(() {
      api.rights = ['advance.read'];
    });
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Списать'), findsNothing);
    expect(find.text('Лампа'), findsOneWidget);
    api.update(() {
      api.rights = ['advance.cash'];
    });
    await t.pumpAndSettle();
    expect(find.text('Лампа'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Год и дом передаются в сводку, открывается исходная заявка, чужая сводка скрыта',
    (t) async {
      final api = _Service();
      await api.show(t, summary: true, narrow: true);
      expect(api.gets.single.$2, {'year': 2026});
      await _tap(t, '2025');
      await _tap(t, 'Все объекты');
      final house = find.widgetWithText(ListTile, 'Летняя, 1');
      await t.ensureVisible(house);
      await t.pump();
      await t.tap(house);
      await t.pumpAndSettle();
      expect(api.gets.last.$2, {'year': 2025, 'house_id': 14});
      await _tap(t, 'Расшифровка по закупкам');
      await _tap(t, 'Заявка З-12');
      expect(api.opened, [12]);
      api.foreign = true;
      await _tap(t, '2025 · обновить');
      expect(find.textContaining('Сводка не соответствует'), findsOneWidget);
      expect(find.text('Заявка З-12'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
