import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/tasks.dart';
import 'package:teploservice_flutter/finance/advances/tasks_push.dart';
import 'package:teploservice_flutter/finance/finance_vault.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/mobile_push_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/windows_notification_service.dart';

typedef _Map = Map<String, dynamic>;

const _ticket = '0123456789abcdef0123456789abcdef';
const _session = (user: 8, organization: 17, generation: 1);
const _push = <String, dynamic>{
  'ticket': _ticket,
  'event_id': 'advance-$_ticket',
  'organization_id': 17,
  'recipient_ids': [8],
  'type': advancePushType,
};
const _task = <String, dynamic>{
  'id': 'key-5',
  'purchase_id': 5,
  'title': 'Сдать авансовый отчёт',
  'urgent': false,
  'section': 'expense',
  'phase': 'overdue',
  'due_on': '2026-12-28',
};
const _policy = PermissionSnapshot(
  isLoaded: true,
  permissions: {'advance.buy': true},
);

class _Local implements FinanceVault {
  final entries = <String, _Map>{};
  @override
  Future<_Map?> read(String key) async => entries[key];
  @override
  Future<void> write(String key, _Map value) async {
    entries[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    entries.remove(key);
  }

  @override
  Future<void> clear() async {
    entries.clear();
  }

  @override
  Future<List<String>> keys(String prefix) async =>
      entries.keys.where((key) => key.startsWith(prefix)).toList();
}

class _Api extends AdvanceApi {
  _Api() : super(Dio());
  final paths = <RouteSettings>[];
  final checks = <String>[];
  final commands = <(String, _Map)>[];
  bool fail = false;
  bool enabled = false;
  int? denial;
  int owner = 8;
  List<_Map> items = [
    _task,
    {
      ..._task,
      'id': 'announcement',
      'title': 'Расчёт завершён',
      'phase': 'news',
      'purchase_id': 6,
      'due_on': null,
    },
  ];

  @override
  Future<dynamic> get(String path, {_Map? query}) async {
    expect(path, '/tasks/inbox');
    if (fail || denial != null) {
      throw AdvanceException('private data', statusCode: denial);
    }
    final key = query?['check'];
    if (key != null) checks.add(key);
    return {
      'organization_id': 17,
      'owner_id': owner,
      'today': '2026-12-30',
      'settings': <String, dynamic>{
        'push_enabled': enabled,
        'start': '09:00',
        'end': '18:00',
      },
      'reminder_days': 1,
      'escalation_days': 2,
      'items': items.where((item) => key == null || key == item['id']).toList(),
    };
  }

  AdvanceScope scope({int? purchase}) => AdvanceScope(
    api: this,
    contextData: const {
      'organization_id': 17,
      'user_id': 8,
      'rights': ['advance.buy'],
    },
    purchase: purchase == null ? null : {'id': purchase, 'version': 1},
    refresh: () async {},
    open: (_) async {},
    upload: (_) async => null,
    command: (action, body, {requestId, purchaseId, version}) async {
      commands.add((action, body));
      if (fail) throw const AdvanceException('private data');
      enabled = body['push_enabled'] == true;
      return {'result': body};
    },
  );
}

Future<_Api> _open(
  WidgetTester t, {
  bool narrow = false,
  int? purchase,
  _Local? vault,
}) async {
  final api = _Api();
  addTearDown(api.close);
  t.view.physicalSize = Size(narrow ? 320 : 480, 840);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: narrow ? ThemeData.dark() : ThemeData.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(narrow ? 1.8 : 1)),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: TasksSection(
            scope: api.scope(purchase: purchase),
            draftVault: vault ?? _Local(),
          ),
        ),
      ),
      onGenerateRoute: (settings) {
        api.paths.add(settings);
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) =>
              Scaffold(appBar: AppBar(), body: const Text('Источник')),
        );
      },
    ),
  );
  await t.pumpAndSettle();
  return api;
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    '№119. Возврат к черновику расписания без фонового включения push',
    (t) async {
      final vault = _Local();
      final api = await _open(t, vault: vault);
      await _tap(t, find.text('Мои уведомления'));
      await _tap(t, find.byType(Switch));
      expect(vault.entries.keys, ['ui/tasks/settings']);
      expect(api.commands, isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
      final restored = await _open(t, vault: vault);
      await _tap(t, find.text('Мои уведомления'));
      await _tap(t, find.text('Восстановить'));
      expect(find.text('С 09:00'), findsOneWidget);
      expect(restored.commands, isEmpty);
      await _tap(t, find.text('Сохранить'));
      expect(restored.commands.single.$1, 'tasks.settings');
      expect(vault.entries, isEmpty);
      await _tap(t, find.text('Мои уведомления'));
      await _tap(t, find.byType(Switch));
      await _tap(t, find.text('Отмена'));
      expect(vault.entries, isEmpty);
      expect(restored.commands, hasLength(1));
    },
  );

  testWidgets(
    '№119. Сервер проверяет версию, возврат обновляет список без движения',
    (t) async {
      final api = await _open(t);
      await _tap(t, find.text('Просрочено · 1'));
      expect(find.textContaining('28.12.2026'), findsOneWidget);
      await _tap(t, find.text('Сдать авансовый отчёт'));
      expect(api.checks, ['key-5']);
      expect(api.paths.single.name, '/finance/advances/5');
      expect(api.paths.single.arguments, {'section': 'expense'});
      api.items.removeAt(0);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('Нет задач с нарушенным сроком.'), findsOneWidget);
      await _tap(t, find.text('Обновления · 1'));
      expect(find.text('Расчёт завершён'), findsOneWidget);
      expect(api.commands, isEmpty);
    },
  );

  testWidgets(
    '№119. Устаревший источник, смена сотрудника и запрет перехода без сети',
    (t) async {
      final api = await _open(t);
      api.items = [
        {..._task, 'id': 'key-6'},
      ];
      await _tap(t, find.text('Сдать авансовый отчёт'));
      expect(api.paths, isEmpty);
      api.fail = true;
      await _tap(t, find.text('Сдать авансовый отчёт'));
      expect(find.textContaining('последний список'), findsOneWidget);
      expect(find.textContaining('private'), findsNothing);
      api.fail = false;
      api.owner = 9;
      await _tap(t, find.byTooltip('Обновить задачи'));
      expect(find.text('Сдать авансовый отчёт'), findsNothing);
      expect(api.paths, isEmpty);
      expect(api.commands, isEmpty);
    },
  );

  testWidgets(
    '№119. Отзыв роли удаляет карточку, фильтр ограничен текущей заявкой',
    (t) async {
      final api = await _open(t, purchase: 5);
      expect(find.text('Обновления · 0'), findsOneWidget);
      expect(find.text('Мои уведомления'), findsNothing);
      api.denial = 403;
      await _tap(t, find.text('Сдать авансовый отчёт'));
      expect(find.text('Сдать авансовый отчёт'), findsNothing);
      expect(find.textContaining('Доступ изменился'), findsOneWidget);
      expect(api.paths, isEmpty);
    },
  );

  testWidgets(
    '№119. Узкий экран, крупный шрифт и ручное сохранение уведомлений после сбоя',
    (t) async {
      final api = await _open(t, narrow: true);
      await _tap(t, find.text('Мои уведомления'));
      await _tap(t, find.byType(Switch));
      expect(find.text('С 09:00'), findsOneWidget);
      api.fail = true;
      await _tap(t, find.text('Сохранить'));
      expect(find.textContaining('Не удалось подтвердить'), findsOneWidget);
      expect(api.enabled, isFalse);
      api.fail = false;
      await _tap(t, find.byTooltip('Обновить задачи'));
      expect(api.commands, hasLength(1));
      expect(find.text('С 09:00'), findsOneWidget);
      await _tap(t, find.text('Сохранить'));
      expect(api.enabled, isTrue);
      expect(api.commands.last.$1, 'tasks.settings');
      expect(api.commands.last.$2, {
        'push_enabled': true,
        'start': '09:00',
        'end': '18:00',
      });
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    '№119. Android и iPhone проверяют адресата, при смене сеанса ссылка гаснет',
    (t) async {
      final fcm = {
        ..._push,
        'organization_id': '17',
        'recipient_ids': '[8]',
        'route': '/hidden',
        'amount': 140,
      };
      for (final data in [_push, fcm]) {
        expect(acceptsForegroundPush(data, _session), isTrue);
        expect(advanceEnvelope(data, user: 8, organization: 17), _push);
      }
      for (final bad in [
        {'organization_id': 18},
        {
          'recipient_ids': [8, 7],
        },
        {'event_id': 'broken'},
        {'ticket': 'x'},
      ]) {
        expect(acceptsForegroundPush({..._push, ...bad}, _session), isFalse);
      }
      bool current = true;
      int checks = 0;
      Future<RouteSettings?> go({bool enabled = true, bool expire = false}) =>
          checkedAdvanceDestination(
            fcm,
            user: 8,
            organization: 17,
            current: () => current,
            refresh: () async => enabled,
            check: (key) async {
              ++checks;
              expect(key, _ticket);
              if (expire) current = false;
              return {
                'available': true,
                'section': 'records',
                'record_id': 12,
                'organization_id': 17,
                'owner_id': 8,
              };
            },
          );
      expect(await go(enabled: false), isNull);
      expect(checks, 0);
      final target = await go();
      expect(target?.name, '/finance/advances');
      expect(target?.arguments, {'section': 'records', 'record_id': 12});
      expect(await go(expire: true), isNull);
      expect(
        advanceTaskRoute({'section': '../../pay', 'purchase_id': 7}),
        isNull,
      );
    },
  );

  testWidgets(
    '№119. Windows показывает одну нейтральную подсказку на одно событие',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final service = WindowsNotificationService(
        register: (_) async => WindowsDelivery.live,
      );
      final gate = BackgroundProcessGate(
        initialMode: BackgroundProcessMode.active,
      );
      final stream = StreamController<_Map>.broadcast();
      final opened = <_Map>[];
      service.start(
        session: _session,
        profile: 'tasks-test',
        current: () => true,
        isForeground: () => true,
        hasUk: () => true,
        gate: gate,
        messages: stream.stream,
        permissions: () async => _policy,
        onOpen: opened.add,
      );
      final msg = {
        'type': 'desktop_notification',
        'recipient_ids': [8],
        'organization_id': 17,
        'data': _push,
        'title': 'Фамилия',
        'body': '1200 ₽',
      };
      stream.add(msg);
      await t.pump();
      final banner = service.banner.value;
      expect(banner?.body, advancePushBody);
      expect(banner?.title, 'Pulse');
      stream.add(msg);
      await t.pump();
      expect(identical(service.banner.value, banner), isTrue);
      banner!.open!();
      expect(opened.single, _push);
      service.dispose();
      gate.dispose();
      await stream.close();
      await t.pump();
    },
  );
}
