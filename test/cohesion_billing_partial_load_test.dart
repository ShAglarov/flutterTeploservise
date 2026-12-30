import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/screens/benefits_screen.dart';
import 'package:teploservice_flutter/screens/receipt_generation_screen.dart';
import 'package:teploservice_flutter/screens/subsidies_screen.dart';
import 'package:teploservice_flutter/screens/tariffs_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart' show offlineCacheExtraKey;
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/print_service.dart';
import 'package:teploservice_flutter/utils/web_print.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

const _periods = '/payment-documents/periods';
const _orgs = '/org-requisites/';
const _templates = '/receipts/templates';
const _houses = '/locations/';
const _stats = '/subsidies/stats';
const _pdf = '/receipts/by-account/765';
const _subsidy = {'resident': 'Иванов', 'id': 5, 'amount_total': 450};
const _lookups = {
  _templates: 'Шаблоны',
  _houses: 'Дома',
  _orgs: 'Реквизиты',
  _periods: 'Периоды',
};

class _Api {
  final bus = RealtimeEventBus();
  final requests = <RequestOptions>[];
  final printed = <List<int>>[];
  final cached = <String>{};
  final reply = <String, Object>{
    '/benefits/': [
      {'id': 5, 'category_label': 'Начислена льгота', 'discount_percent': 10},
    ],
    '/benefits/categories': [
      {'code': 'veteran', 'label': 'Ветеран'},
    ],
    '/tariffs/': [
      {'id': 5, 'location_name': 'Мира 3', 'service': 'heating',
       'effective_from': '2026-01-01', 'rate': 25.0, 'is_active': true, 'unit': 'fixed'},
    ],
    '/extra-services/': {'items': []},
    '/subsidies/': {'items': [_subsidy], 'total': 1},
    '/subsidies/sources': {'budget': 'Бюджет'},
    '/subsidies/statuses': {'assigned': 'Назначена'},
    _stats: {'total_count': 1, 'total_amount': 450},
    _houses: [{'id': 5, 'name': 'Мира 3'}],
    _templates: [{'key': 'standard', 'label': 'Полная'}],
    _orgs: [{'id': 12, 'org_name': 'УК Весна'}],
    _periods: ['2026-05-01'],
    '/receipts/stats': {'total_accounts': 5, 'total_debt': 200},
    '/receipts/batch-data': {'items': [{'account_number': '765'}]},
  };

  List<RequestOptions> calls(String path) =>
      requests.where((r) => r.path == path).toList();

  void event(String type, [Map<String, dynamic>? row]) {
    bus.publish(RealtimeDomainEvent.fromActionMap({
      'entity_type': type,
      'entity_id': '5',
      'action_type': row == null ? 'reload' : 'update',
      'entity_data': ?row,
    }));
  }

  Future<void> start(WidgetTester t, Widget screen) async {
    SharedPreferences.setMockInitialValues({});
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    addTearDown(bus.dispose);
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (r, handler) async {
      requests.add(r);
      final result = reply[r.path];
      final value = result is Future<Object> ? await result : result;
      if (value == null || value == false) {
        handler.reject(DioException(requestOptions: r, type: DioExceptionType.connectionError));
      } else {
        handler.resolve(Response(
          requestOptions: r,
          data: value,
          statusCode: 200,
          extra: {if (cached.contains(r.path)) offlineCacheExtraKey: true},
        ));
      }
    }));
    await t.pumpWidget(ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        printServiceProvider.overrideWithValue(PrintService(
          isWebOverride: true,
          isDesktopOverride: false,
          webPrinter: ({required bytes, required fileName}) async {
            printed.add(bytes);
            return WebPrintOutcome.printed;
          },
        )),
        realtimeEventBusProvider.overrideWithValue(bus),
        permissionStateProvider.overrideWithBuild((_, _) => const PermissionSnapshot(
          isLoaded: true,
          permissions: {PermissionKey.accountRead: true, PermissionKey.accountCreate: true},
        )),
      ],
      child: MaterialApp(home: screen),
    ));
    await t.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> _account(WidgetTester t) async {
  await _tap(t, find.text('По Л/С'));
  await t.enterText(find.byKey(const Key('receipts_account_field')), '765');
  await _tap(t, find.text('Показать'));
}

void main() {
  for (final (screen, path, entity, label) in const [
    (SubsidiesScreen(), '/subsidies/', 'subsidy', 'Иванов'),
    (BenefitsScreen(), '/benefits/', 'benefit', 'Начислена льгота'),
    (TariffsScreen(), '/tariffs/', 'tariff', 'Мира 3'),
  ]) {
    testWidgets('3.07 $entity успешный фоновый ответ снимает первую ошибку', (t) async {
      final api = _Api();
      final rows = api.reply[path]!;
      api.reply[path] = false;
      await api.start(t, screen);
      expect(find.text('Ошибка загрузки'), findsOneWidget);
      api.reply[path] = rows;
      api.event(entity);
      await t.pumpAndSettle();
      expect(api.calls(path), hasLength(2));
      expect(find.text('Ошибка загрузки'), findsNothing);
      expect(find.textContaining(label), findsOneWidget);
    });
  }

  testWidgets('3.07 Сводка видна при отказе списка, повтор читает только первую страницу', (t) async {
    final api = _Api();
    final rows = api.reply['/subsidies/']!;
    api.reply['/subsidies/'] = false;
    await api.start(t, const SubsidiesScreen());
    expect(find.text('Ошибка загрузки'), findsOneWidget);
    expect(find.text('450.00 ₽'), findsOneWidget);
    api.reply['/subsidies/'] = rows;
    final start = api.requests.length;
    await _tap(t, find.text('Повторить'));
    expect(api.requests.skip(start).map((r) => r.path), ['/subsidies/']);
    expect(find.text('Иванов'), findsOneWidget);
    expect(find.text('450.00 ₽'), findsNWidgets(2));
  });

  testWidgets('3.07 Строки не ждут сводку. После события сводка помечена устаревшей до успешного повтора', (t) async {
    final api = _Api();
    final pending = Completer<Object>();
    api.reply[_stats] = pending.future;
    await api.start(t, const SubsidiesScreen());
    expect(find.text('Иванов'), findsOneWidget);
    expect(find.text('Обновляем сводку…'), findsOneWidget);
    pending.complete(false);
    await t.pumpAndSettle();
    expect(find.text('Сводка недоступна'), findsOneWidget);
    api.reply[_stats] = {'total_count': 1, 'total_amount': 450};
    await _tap(t, find.byTooltip('Обновить сводку'));
    expect(find.text('450.00 ₽'), findsWidgets);
    api.reply[_stats] = false;
    api.event('subsidy', {..._subsidy, 'resident': 'Крылов', 'amount_total': 600});
    await t.pumpAndSettle();
    expect(find.text('Крылов'), findsOneWidget);
    expect(find.text('Сводка устарела'), findsOneWidget);
    expect(find.text('450.00 ₽'), findsOneWidget);
    api.reply[_stats] = {'total_count': 1, 'total_amount': 600};
    await _tap(t, find.byTooltip('Обновить сводку'));
    expect(find.text('Сводка устарела'), findsNothing);
    expect(find.text('450.00 ₽'), findsNothing);
    expect(api.calls('/subsidies/'), hasLength(1));
    expect(api.calls(_stats), hasLength(4));
  });

  testWidgets('3.07 Сохранённая копия сводки помечена до получения свежих итогов', (t) async {
    final api = _Api()..cached.add(_stats);
    await api.start(t, const SubsidiesScreen());
    expect(find.text('Сводка с устройства'), findsOneWidget);
    expect(find.text('Иванов'), findsOneWidget);
    api.cached.clear();
    await _tap(t, find.byTooltip('Обновить сводку'));
    expect(find.text('Сводка с устройства'), findsNothing);
    expect(api.calls('/subsidies/'), hasLength(1));
  });

  testWidgets('3.07 Поздняя сводка не перебивает данные следующего события', (t) async {
    final api = _Api();
    final old = Completer<Object>();
    api.reply[_stats] = old.future;
    await api.start(t, const SubsidiesScreen());
    api.reply[_stats] = {'total_count': 2, 'total_amount': 890};
    api.event('subsidy', {..._subsidy, 'resident': 'Крылов'});
    await t.pumpAndSettle();
    expect(find.text('890.00 ₽'), findsOneWidget);
    old.complete({'total_count': 1, 'total_amount': 120});
    await t.pumpAndSettle();
    expect(find.text('120.00 ₽'), findsNothing);
    expect(find.text('890.00 ₽'), findsOneWidget);
  });

  for (final entry in _lookups.entries) {
    final path = entry.key;
    final label = entry.value;
    testWidgets('3.07 $label — задержка, отказ и повтор только нужного справочника', (t) async {
      final api = _Api();
      final data = api.reply[path]!;
      final delayed = Completer<Object>();
      api.reply[path] = delayed.future;
      await api.start(t, const ReceiptGenerationScreen());
      expect(find.text('$label · загрузка…'), findsOneWidget);
      expect(find.byKey(const Key('receipts_tpl_standard')), findsOneWidget);
      delayed.complete(false);
      await t.pumpAndSettle();
      expect(find.text('$label · не удалось загрузить'), findsOneWidget);
      if (path == _templates) {
        await _tap(t, find.text('Подробная'));
        for (final name in ['Подробная', 'Банковская', 'ЕПД', 'Компактная']) {
          expect(find.text(name), findsWidgets);
        }
        await _tap(t, find.text('Банковская').last);
      }
      api.reply[path] = data;
      await _tap(t, find.byTooltip('Обновить · $label'));
      expect(find.text('$label · не удалось загрузить'), findsNothing);
      for (final lookup in _lookups.keys) {
        expect(api.calls(lookup), hasLength(lookup == path ? 2 : 1));
      }
      if (path == _templates) {
        expect(find.byKey(const Key('receipts_tpl_bank')), findsOneWidget);
      }
      await _account(t);
      await _tap(t, find.byKey(const Key('receipts_download_pdf_btn')));
      expect(api.calls(_pdf).single.queryParameters, containsPair('period', '2026-05'));
      expect(api.calls(_pdf).single.queryParameters, containsPair('org_id', 12));
    });
  }

  for (final path in [_periods, _orgs]) {
    testWidgets('3.07 При задержке $path повтор не отправляет PDF, старый ответ отбрасывается', (t) async {
      final api = _Api();
      final pending = Completer<Object>();
      final valid = api.reply[path]!;
      api.reply[path] = pending.future;
      await api.start(t, const ReceiptGenerationScreen());
      await _account(t);
      final download = find.byKey(const Key('receipts_download_pdf_btn'));
      await _tap(t, download);
      expect(api.calls(_pdf), isEmpty);
      api.reply[path] = valid;
      await _tap(t, find.text('Повторить загрузку'));
      expect(api.calls(_pdf), isEmpty);
      expect(api.calls(path), hasLength(2));
      pending.complete(path == _orgs ? [{'id': 99, 'org_name': 'Старая УК'}] : ['2020-01-01']);
      await t.pumpAndSettle();
      await _tap(t, download);
      final params = api.calls(_pdf).single.queryParameters;
      expect(params['org_id'], 12);
      expect(params['period'], '2026-05');
    });

    testWidgets('3.07 При отказе $path печать требует явного согласия и сохраняет второй параметр', (t) async {
      final api = _Api()..reply[path] = false;
      await api.start(t, const ReceiptGenerationScreen());
      await _account(t);
      final print = find.byKey(const Key('receipts_print_btn'));
      await _tap(t, print);
      expect(api.calls(_pdf), isEmpty);
      await _tap(t, find.text('Отмена'));
      expect(api.calls(_pdf), isEmpty);
      await _tap(t, print);
      await _tap(t, find.text('Использовать параметры сервера'));
      final params = api.calls(_pdf).single.queryParameters;
      if (path == _orgs) {
        expect(params.containsKey('org_id'), isFalse);
        expect(params['period'], '2026-05');
      } else {
        expect(params.containsKey('period'), isFalse);
        expect(params['org_id'], 12);
      }
    });
  }

  testWidgets('3.07 Ручной выбор дома, периода и получателя сохранён в PDF', (t) async {
    final api = _Api()
      ..reply[_periods] = ['2026-05-01', '2026-04-01']
      ..reply[_orgs] = [
        {'id': 12, 'org_name': 'УК Весна'},
        {'id': 18, 'org_name': 'УК Север'},
      ];
    await api.start(t, const ReceiptGenerationScreen());
    await _tap(t, find.byKey(const Key('receipts_period_2026-05-01')));
    await _tap(t, find.text('Апрель 2026').last);
    await _tap(t, find.byKey(const Key('receipts_org_12')));
    await _tap(t, find.text('УК Север').last);
    await _tap(t, find.byKey(const Key('receipts_select_house_btn')));
    await _tap(t, find.text('Мира 3'));
    await _tap(t, find.byKey(const Key('receipts_download_pdf_btn')));
    final params = api.calls('/receipts/by-location/5').single.queryParameters;
    expect(params['org_id'], 18);
    expect(params['period'], '2026-04');
  });

  testWidgets('3.07 Обновление реквизитов не запрашивает промежуточный предпросмотр без получателя', (t) async {
    final api = _Api();
    await api.start(t, const ReceiptGenerationScreen());
    await _account(t);
    const preview = '/receipts/batch-data';
    expect(api.calls(preview), hasLength(1));
    final delayed = Completer<Object>();
    api.reply[_orgs] = delayed.future;
    api.event('org_requisites');
    await t.pumpAndSettle();
    expect(api.calls(_orgs), hasLength(2));
    api.event('account');
    await t.pumpAndSettle();
    expect(api.calls(preview), hasLength(1));
    delayed.complete([{'id': 12, 'org_name': 'УК Весна 2'}]);
    await t.pumpAndSettle();
    expect(api.calls(preview), hasLength(2));
    expect(api.calls(preview).map((r) => r.queryParameters['org_id']), [12, 12]);
  });

  testWidgets('3.07 Пустые справочники требуют согласия. Обновление аннулирует старое согласие', (t) async {
    final api = _Api()..reply[_periods] = []..reply[_orgs] = [];
    await api.start(t, const ReceiptGenerationScreen());
    expect(find.text('Реквизиты · список пуст'), findsOneWidget);
    expect(find.text('Периоды · список пуст'), findsOneWidget);
    await _account(t);
    await _tap(t, find.byKey(const Key('receipts_download_pdf_btn')));
    expect(api.calls(_pdf), isEmpty);
    api.reply[_orgs] = [{'id': 20, 'org_name': 'Новая УК'}];
    api.event('org_requisites');
    await t.pumpAndSettle();
    await _tap(t, find.text('Использовать параметры сервера'));
    expect(api.calls(_pdf), isEmpty);
    expect(find.byKey(const Key('receipts_org_20')), findsOneWidget);
  });

  testWidgets('3.07 Сбой домов и шаблонов не закрывает печать по ЛС', (t) async {
    final api = _Api()
      ..reply[_houses] = false
      ..reply[_templates] = false
      ..reply[_pdf] = [37, 80, 68, 70];
    await api.start(t, const ReceiptGenerationScreen());
    await _account(t);
    await _tap(t, find.byKey(const Key('receipts_print_btn')));
    expect(api.calls(_pdf).single.queryParameters['template'], 'standard');
    expect(api.printed.single, [37, 80, 68, 70]);
    expect(api.calls(_houses), hasLength(1));
  });

  testWidgets('3.07 Смена организации при загрузке не показывает данные прежнего сотрудника', (t) async {
    final api = _Api();
    final pending = Completer<Object>();
    api.reply[_orgs] = pending.future;
    await api.start(t, const ReceiptGenerationScreen());
    final container = ProviderScope.containerOf(t.element(find.byType(ReceiptGenerationScreen)), listen: false);
    container.read(currentOrganizationProvider.notifier).set(88);
    pending.complete([{'id': 2, 'org_name': 'Старая УК'}]);
    await t.pumpAndSettle();
    expect(find.text('Старая УК'), findsNothing);
    expect(find.byKey(const Key('receipts_print_btn')), findsNothing);
  });
}
