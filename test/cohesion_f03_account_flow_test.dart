import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/location_models.dart'
    show AccountCreate;
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/offline_accounts.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/account_details_screen.dart';
import 'package:teploservice_flutter/screens/account_form_screen.dart';
import 'package:teploservice_flutter/screens/accounts_list_screen.dart';
import 'package:teploservice_flutter/screens/ai_analytics_screen.dart';
import 'package:teploservice_flutter/screens/charge_preview_screen.dart';
import 'package:teploservice_flutter/screens/command_palette.dart';
import 'package:teploservice_flutter/screens/debt_notices_screen.dart';
import 'package:teploservice_flutter/screens/month_readiness_screen.dart';
import 'package:teploservice_flutter/screens/off_balance_screen.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/queue_authorization.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/resource_billing_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/select_with_custom_input.dart';

import 'offline/fake_adapter.dart';
import 'support/account_premises.dart';
import 'support/pulse_query.dart';

const _owner = (org: 5, user: 42, suffix: '_f03', folder: 'f03');
const _version = '2026-02-01T10:00:00.123456Z';
const _other = '2026-02-02T10:00:00.123456Z';
const _type = 'Нежилое помещение';
const _initial = 'Тест первая версия';
const _edited = 'Тест новая версия';
const _row = {
  'id': 321,
  'location_id': 10,
  'account_number': '777',
  'fio': _initial,
  'gis_premises_type': _type,
  'area': 48.5,
  'created_at': _version,
  'updated_at': _version,
};
const _path = '/api/v1/accounts/';
const _item = '${_path}321';
const _rights = PermissionSnapshot(
  isLoaded: true,
  permissions: {
    PermissionKey.accountCreate: true,
    PermissionKey.meterRead: true,
    PermissionKey.accountRead: true,
    PermissionKey.accountUpdate: true,
    PermissionKey.accountDelete: true,
    PermissionKey.savedLocationUpdate: true,
    PermissionKey.scopeAllObjects: true,
    PermissionKey.pulseSearchRead: true,
  },
);

class _Access extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => _rights;

  void readAccount(bool allowed) {
    state = state.copyWith(
      permissions: {...state.permissions, PermissionKey.accountRead: allowed},
    );
  }
}

class _Link extends ServerReachabilityNotifier {
  _Link() : super(() async => false);
  @override
  ServerReachability build() => ServerReachability.reachable;
  void online(bool enabled) => state = enabled
      ? ServerReachability.reachable
      : ServerReachability.unreachable;
}

class _Api extends FakeAdapter {
  // Создаём в зоне тестового времени виджета при первом POST.
  late final release = Completer<void>();
  Map<String, dynamic>? visible;
  _Api() {
    on('GET', _path, (_) => FakeReply(200, [?visible]));
    on('POST', _path, (_) => const FakeReply(201, _row));
    on('GET', _item, (_) => FakeReply(200, visible));
    on('GET', '/api/v1/gis/details/entrances', (_) => const FakeReply(200, []));
    on('GET', '$_item/phones', (_) => const FakeReply(200, {'items': []}));
    on(
      'GET',
      '/api/v1/extra-services/accounts/321',
      (_) => const FakeReply(200, {'items': []}),
    );
    on('GET', '/api/v1/debt-notices/', (_) => const FakeReply(200, []));
    on(
      'GET',
      '/api/v1/payment-documents/',
      (_) => const FakeReply(200, {
        'items': [
          {
            'account_id': 321,
            'period_date': '2026-02-01',
            'debt_heating_end': 75.75,
          },
        ],
      }),
    );
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final response = await super.fetch(options, requestStream, cancelFuture);
    if (options.method == 'POST' && options.uri.path == _path) {
      await release.future;
    }
    return response;
  }

  Iterable<RequestOptions> get writes =>
      requests.where((r) => r.method != 'GET' && r.uri.path.startsWith(_path));
}

class _Flow {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final api = _Api();
  final link = _Link();
  final rights = _Access();
  final nav = GlobalKey<NavigatorState>();
  late final Dio dio = fakeDio(api)..transformer = SyncTransformer();
  late final ProviderContainer ref = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(db),
      mapDataProvider.overrideWithBuild((_, _) => MapDataState()),
      appUpdateVersionProvider.overrideWithValue(null),
      currentUserProvider.overrideWith(
        (_) async => APIUserResponse(
          id: _owner.user,
          username: 'operator',
          email: '',
          role: UserRole.operatorUser,
          organizationId: _owner.org,
          canEditOffline: true,
          createdAt: _version,
        ),
      ),
      dioProvider.overrideWithValue(dio),
      offlineIdentityProvider.overrideWithBuild((_, _) => _owner),
      currentOrganizationProvider.overrideWithBuild((_, _) => _owner.org),
      currentOrganizationFunctionProvider.overrideWithBuild(
        (_, _) => OrganizationFunction.both,
      ),
      permissionStateProvider.overrideWith(() => rights),
      noNetworkInterfaceProvider.overrideWithValue(false),
      serverReachabilityProvider.overrideWith(() => link),
      canReadOfflineProvider.overrideWithValue(true),
      canEditOfflineProvider.overrideWithValue(true),
      queueAuthorizationProvider.overrideWith(
        (ref) => QueueAuthorization(
          gate: ref.watch(backgroundProcessGateProvider),
          isCurrent: () =>
              ref.read(offlineIdentityProvider) == _owner &&
              !ref.read(isOfflineProvider),
          verified: () => ref.read(permissionStateProvider).isLoaded,
          refresh: () async => true,
        ),
      ),
    ],
  );
  OfflineCacheStore get store => ref.read(offlineCacheStoreProvider);
  SyncRepository get repo => ref.read(syncRepositoryProvider);
  SyncWorker get worker => ref.read(syncWorkerProvider);
  OfflineAccounts get accounts => ref.read(offlineAccountsProvider);

  Future<void> start() async {
    SharedPreferences.setMockInitialValues({});
    await store.ensureOwner(_owner.user);
    await store.markWarmed('accounts');
    dio.interceptors.add(
      OfflineCacheInterceptor(() => store, () => ref.read(isOfflineProvider)),
    );
  }

  Future<void> close() async {
    ref.dispose();
    dio.close();
    await db.close();
  }

  Future<void> show(WidgetTester t, Widget home) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1140, 1350);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: ref,
        child: MaterialApp(navigatorKey: nav, home: home),
      ),
    );
    await t.pumpAndSettle();
  }

  // Соседние разделы открываются поверх исходного диалога в том же
  // Navigator. Нажатиями проверяем штатные переходы внутри каждого раздела.
  Future<void> push(WidgetTester t, Widget page) async {
    unawaited(
      nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page)),
    );
    await t.pumpAndSettle();
  }

  Future<void> back(WidgetTester t) async {
    nav.currentState!.pop();
    await t.pumpAndSettle();
  }

  Future<void> openPicker(WidgetTester t) async {
    await show(t, const DebtNoticesScreen());
    await tapPremises(t, find.byTooltip('Создать'));
    await tapPremises(t, find.text('Выберите ЛС'));
    expect(find.text('Выбор ЛС'), findsOneWidget);
  }

  Future<PendingChangeDb> createOffline(WidgetTester t) async {
    link.online(false);
    await push(t, const AccountsListScreen(locationId: 10));
    await tapPremises(t, find.text('Лицевой счёт'));
    expect(find.byType(AccountFormScreen), findsOneWidget);
    Finder field(String label) => find.descendant(
      of: find
          .ancestor(of: find.textContaining(label), matching: find.byType(Row))
          .first,
      matching: find.byType(TextFormField),
    );
    await t.enterText(field('Номер лицевого счёта'), '777');
    await t.enterText(field('ФИО владельца'), _initial);
    await t.enterText(field('Общая площадь'), '48,5');
    await tapPremises(t, find.text('Тип помещения'));
    await tapPremises(t, find.text(_type));
    await tapPremises(t, find.text('Сохранить').first);
    expect(find.byType(AccountFormScreen), findsNothing);
    final pending = (await repo.getPendingChanges()).single;
    expect(pending.id, 1);
    expect(pending.actionType, 'create');
    expect(pending.entityId, isNegative);
    expect(pending.syncStatus, 'pending');
    expect(find.byKey(ValueKey('acc_${pending.entityId}')), findsOneWidget);
    final local = (await store.getRecords('account')).single;
    expect(local['gis_premises_type'], _type);
    expect(local['id'], pending.entityId);
    expect(api.writes, isEmpty);
    // Дождаться исчезновения сообщения о создании, чтобы оно не перекрывало
    // результат следующей попытки отмены.
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    return pending;
  }

  Future<void> removeDialog(WidgetTester t, int id) async {
    await t.drag(find.byKey(ValueKey('acc_$id')), const Offset(-990, 0));
    await t.pumpAndSettle();
    expect(find.text('Отменить создание лицевого счёта?'), findsOneWidget);
  }

  Future<void> checkClaim(WidgetTester t, PendingChangeDb create) async {
    await t.pumpAndSettle();
    final pending = await repo.getPendingChangeById(create.id);
    expect(pending?.syncStatus, 'syncing');
    final request = api.writes.single;
    expect(request.method, 'POST');
    expect(request.path, '/accounts/');
    expect(request.data['gis_premises_type'], _type);
    expect(request.data['account_number'], '777');
    expect(request.data['location_id'], 10);
    expect(request.data['fio'], _initial);
    expect(request.data['area'], 48.5);
    expect(
      request.headers['Idempotency-Key'],
      SyncRepository.decodePayload(create)[SyncRepository.idempotencyField],
    );
    expect(request.headers['Idempotency-Key'], isNotEmpty);
  }

  Future<void> accept(WidgetTester t, Future<int> result, int temp) async {
    api.visible = _row;
    api.release.complete();
    await t.pumpAndSettle();
    expect(await result, 1);
    expect(await accounts.resolveId(temp), 321);
    expect(await store.getRecord('account', '$temp'), isNull);
    expect((await store.getRecords('account')).single['id'], 321);
    expect(await repo.accountChanges().get(), isEmpty);
  }

  void checkRelatedReads() {
    expect(
      find.byKey(const Key('account_form_dossier_360_tile')),
      findsOneWidget,
    );
    for (final path in [
      '/accounts/321/phones',
      '/extra-services/accounts/321',
    ]) {
      expect(api.requests.where((r) => r.path == path).single.method, 'GET');
    }
  }

  int get pickerReads => api.requests
      .where(
        (r) =>
            r.method == 'GET' &&
            r.path == '/accounts/' &&
            r.queryParameters['limit'] == 200,
      )
      .length;

  void event(
    Map<String, dynamic> row, {
    RealtimeAction action = RealtimeAction.update,
  }) {
    ref
        .read(realtimeEventBusProvider)
        .publish(
          RealtimeDomainEvent(
            entityType: 'account',
            action: action,
            rawAction: action.name,
            entityId: '321',
            entityIdInt: 321,
            entityData: row,
            receivedAt: DateTime.utc(2026, 2, 2),
          ),
        );
  }
}

Future<void> _dispose(WidgetTester t) async {
  await t.pumpWidget(const SizedBox.shrink());
  await t.pump(Duration.zero);
  expect(t.takeException(), isNull);
}

enum _Path { form, gis, offBalance, charges, readiness, pulse, palette }

const _ref = {'account_id': 321, 'account_number': '777'};
const _record = {
  'title': 'ЛС 777',
  'ref': {'kind': 'accounts', 'id': 321},
  'fields': {'ЛС': '777'},
};

void _detailsEndpoints(_Api api) {
  void get(String path, Object data) =>
      api.on('GET', '/api/v1$path', (_) => FakeReply(200, data));
  get('/gis/details/catalog', {
    'groups': [
      for (final key in ['living_info', 'nonliving_info'])
        {
          'key': key,
          'owner_type': 'premises',
          'title': 'Помещение',
          'params': [
            {'name': 'Описание'},
          ],
        },
    ],
  });
  for (final dir in ['rooms', 'bases', 'params']) {
    get('/gis/details/$dir', const []);
  }
  api.on(
    'PUT',
    '/api/v1/gis/details/params',
    (r) => FakeReply(200, {'params': r.data['params']}),
  );
  get('/locations/off-balance/summary', {'accounts_count': 1, 'houses': []});
  api.on(
    'POST',
    '/api/v1/tariffs/mass-charge/preview',
    (_) => const FakeReply(200, {
      'revision':
          '19c0e42bf0a3875c39fe8dbc8811fc09ab41efd06d902cbe27878d06a530b2df',
      'errors': [_ref],
    }),
  );
  get('/payment-documents/month-readiness', {
    'period_date': '2026-02-01',
    'location_id': 10,
    'documents': 1,
    'active_accounts': 1,
    'meters_checked': true,
    'counts': {'error': 1, 'warning': 0},
    'totals': {
      'opening': '0',
      'charged': '1',
      'paid': '0',
      'recalc': '0',
      'closing': '1',
      'difference': '0',
    },
    'carry': {
      'before': '0',
      'after': '1',
      'create': 1,
      'update': 0,
      'imported': 0,
    },
    'houses': {'10': 'Дом'},
    'services': {},
    'balances': [],
    'volumes': [],
    'plants': [],
    'issues': [
      {
        ..._ref,
        'location_id': 10,
        'severity': 'error',
        'code': 'balance',
        'message': 'Сверка лицевого счёта',
      },
    ],
  });
  get('/ai-reports/catalog', {
    'today': '2026-02-20',
    'organization_function': 'both',
    'search_v2': true,
    'record_search': false,
    'reports': [],
  });
  get('/ai-reports/search/catalog', {
    'sources': [
      {'id': 'accounts', 'title': 'Лицевые счета'},
    ],
    'permissions': ['pulse_search.read'],
    'google_raw': false,
    'google_enabled': false,
    'can_manage': false,
  });
  get('/ai-reports/search/records/accounts/321', _record);
  api.on(
    'POST',
    '/api/v1/ai-reports/search/preview',
    (_) => const FakeReply(200, {
      'version': 2,
      'intent': 'lookup',
      'status': 'ok',
      'answer': 'Один счёт',
      'total': 1,
      'warnings': [],
      'groups': [
        {
          'entity': 'accounts',
          'title': 'Лицевые счета',
          'total': 1,
          'items': [_record],
        },
      ],
    }),
  );
}

Future<void> _openDetails(WidgetTester t, _Flow flow, _Path path) async {
  final month = DateTime(2026, 2);
  switch (path) {
    case _Path.form:
    case _Path.gis:
      final gis = path == _Path.gis;
      await tapPremises(
        t,
        gis
            ? find.byTooltip('Данные ГИС ЖКХ')
            : find.byKey(const Key('edit_account_321')),
      );
      final link = find.text(
        gis ? 'Комнаты, основания, параметры' : 'Комнаты и основания',
      );
      await t.scrollUntilVisible(
        link,
        490,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tapPremises(t, link);
    case _Path.offBalance:
      await flow.push(t, const OffBalanceScreen(initialTab: 'accounts'));
      expect(
        flow.api.requests
            .lastWhere((r) => r.path == '/accounts/')
            .queryParameters['off_balance'],
        'only',
      );
      await tapPremises(t, find.text('Л/С 777'));
    case _Path.charges:
      await flow.push(
        t,
        ChargePreviewScreen(
          selection: billingSelection(month: month, accountId: 321),
          scope: 'ЛС 777',
        ),
      );
      await tapPremises(t, find.text('Открыть ЛС'));
    case _Path.readiness:
      await flow.push(
        t,
        MonthReadinessScreen(month: month, locationId: 10, scope: 'Дом'),
      );
      await tapPremises(t, find.textContaining('Сверка лицевого счёта'));
    case _Path.pulse:
      await flow.push(t, const AiAnalyticsScreen());
      await tapPulse(t, find.text('Pulse AI'));
      await askPulse(t, 'Найди ЛС 777');
      await tapPulse(t, find.text('ЛС 777'));
      await tapPulse(t, find.text('Открыть полную карточку'));
      expect(
        flow.api.requests.where(
          (r) => r.path == '/ai-reports/search/records/accounts/321',
        ),
        hasLength(1),
      );
    case _Path.palette:
      flow.link.online(false);
      await t.pumpAndSettle();
      final before = flow.api.requests.length;
      final host = t.element(find.byType(AccountsListScreen));
      unawaited(
        showOperatorPalette(
          host,
          host as WidgetRef,
          onHouse: (_) {},
          onBoiler: (_) {},
          onFocusSegment: (_) {},
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('operator_search')), '777');
      await t.pump(const Duration(milliseconds: 260));
      await t.pumpAndSettle();
      await tapPremises(t, find.text('ЛС 777 · Карточка'));
      expect(flow.api.requests, hasLength(before));
      expect(
        (await flow.store.getRecords(
          'account',
        )).single.containsKey('premises_type'),
        isFalse,
      );
      flow.link.online(true);
      await t.pumpAndSettle();
  }
  expect(
    t.widget<AccountDetailsScreen>(find.byType(AccountDetailsScreen)).accountId,
    321,
  );
}

Future<void> _checkParams(WidgetTester t, _Flow flow, _Path path) async {
  final requests = flow.api.requests;
  final lookups = requests.where(
    (r) => r.path == '/accounts/321' && r.method == 'GET',
  );
  expect(lookups, isEmpty);
  await tapPremises(t, find.text('Расширенные сведения'));
  final missing = const {
    _Path.charges,
    _Path.readiness,
    _Path.pulse,
  }.contains(path);
  expect(lookups, hasLength(missing ? 1 : 0));
  const target = {
    'owner_type': 'premises',
    'owner_id': 321,
    'group_key': 'nonliving_info',
  };
  final params = requests.where((r) => r.path == '/gis/details/params');
  expect(params.single.method, 'GET');
  expect(params.single.queryParameters, target);
  await tapPremises(t, find.text('Прочее'));
  await t.enterText(
    find.descendant(
      of: find.byType(GisValueField),
      matching: find.byType(TextFormField),
    ),
    'Проверка',
  );
  await t.pumpAndSettle();
  await tapPremises(t, find.byType(FloatingActionButton));
  expect(params.map((r) => r.method), ['GET', 'PUT']);
  expect(params.last.data, {
    ...target,
    'params': [
      {'param_name': 'Описание', 'value': 'Проверка'},
    ],
  });
  expect(
    (await flow.store.getRecords('account')).single['gis_premises_type'],
    _type,
  );
  expect(await flow.repo.accountChanges().get(), isEmpty);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Flow flow;
  setUp(() async {
    flow = _Flow();
    await flow.start();
  });
  tearDown(() async {
    await flow.close();
    expect(
      flow.api.calls.where((key) => !flow.api.routes.containsKey(key)),
      isEmpty,
    );
    expect(
      flow.api.requests.where(
        (r) => r.uri.path.contains('debt-notices') && r.method != 'GET',
      ),
      isEmpty,
    );
  });

  for (final event in [RealtimeAction.create, RealtimeAction.reload]) {
    testWidgets('F03 ЛС УО остаётся одной карточкой при раннем ${event.name}', (
      t,
    ) async {
      const echoed = {
        'id': 321,
        'location_id': 10,
        'account_number': '777',
        'area': 48.5,
        'gis_account_type': 'ЛС УО',
        'updated_at': _version,
      };
      flow.api.on('POST', _path, (_) => const FakeReply(201, echoed));
      final temp = await flow.accounts.create(
        AccountCreate(
          locationId: 10,
          accountNumber: '777',
          area: 48.5,
          gisAccountType: 'ЛС УО',
        ),
      );
      await flow.show(t, const AccountsListScreen(locationId: 10));
      final sent = flow.worker.syncNow();
      await t.pumpAndSettle();
      expect(
        (await flow.repo.accountChanges(temp).get()).single.syncStatus,
        'syncing',
      );
      expect(find.byKey(ValueKey('acc_$temp')), findsOneWidget);
      flow.api.visible = echoed;
      flow.event(echoed, action: event);
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(find.text('Найдено: 1 из 1'), findsOneWidget);
      expect(find.byKey(ValueKey('acc_$temp')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc_321')), findsNothing);
      expect(await flow.accounts.resolveId(temp), temp);
      expect(await flow.store.getRecord('account', '$temp'), isNotNull);
      flow.api.release.complete();
      await t.pumpAndSettle();
      expect(await sent, 1);
      expect(await flow.accounts.resolveId(temp), 321);
      expect(find.byKey(ValueKey('acc_$temp')), findsNothing);
      expect(find.byKey(const ValueKey('acc_321')), findsOneWidget);
      expect(find.text('Найдено: 1 из 1'), findsOneWidget);
      expect(flow.api.writes.map((r) => r.method), ['POST']);
      await _dispose(t);
    });
  }

  for (final outcome in ['conflict', 'pending', 'timeout', 'other-id']) {
    testWidgets('F03 ранний ответ не задерживает другие ЛС, исход $outcome', (
      t,
    ) async {
      final temp = await flow.accounts.create(
        AccountCreate(locationId: 10, accountNumber: '777', area: 48.5),
      );
      final pending = (await flow.repo.getPendingChanges()).single;
      final sending = (await flow.repo.claimPending(
        pending.id,
        DateTime.utc(2026, 2),
      ))!;
      await flow.show(t, const AccountsListScreen(locationId: 10));
      flow.event(_row, action: RealtimeAction.create);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('acc_321')), findsNothing);
      flow.ref
          .read(realtimeEventBusProvider)
          .publish(
            RealtimeDomainEvent(
              entityType: 'account',
              action: RealtimeAction.create,
              rawAction: 'create',
              entityId: '722',
              entityIdInt: 722,
              entityData: {..._row, 'id': 722, 'account_number': '778'},
              receivedAt: DateTime.utc(2026, 2, 2),
            ),
          );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('acc_722')), findsOneWidget);
      expect(find.byKey(ValueKey('acc_$temp')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc_321')), findsNothing);
      expect(find.text('Найдено: 2 из 2'), findsOneWidget);
      if (outcome == 'timeout') {
        await t.pump(const Duration(seconds: 9));
      } else if (outcome == 'other-id') {
        await flow.accounts.accept(sending, {..._row, 'id': 999});
      } else {
        await flow.repo.updatePendingStatus(sending.id, outcome);
      }
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('acc_321')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc_722')), findsOneWidget);
      expect(
        find.byKey(ValueKey('acc_${outcome == 'other-id' ? 999 : temp}')),
        findsOneWidget,
      );
      expect(find.text('Найдено: 3 из 3'), findsOneWidget);
      if (outcome == 'conflict') {
        expect(find.byKey(Key('account_conflict_$temp')), findsOneWidget);
      }
      await _dispose(t);
    });
  }

  for (final claimed in [false, true]) {
    testWidgets(
      'F03 отмена создания при открытом выборе ЛС, захват = $claimed',
      (t) async {
        await flow.openPicker(t);
        final create = await flow.createOffline(t);
        final temp = create.entityId!;
        await flow.removeDialog(t, temp);
        flow.link.online(true);
        await t.pumpAndSettle();
        final sent = claimed ? flow.worker.syncNow() : null;
        if (sent != null) await flow.checkClaim(t, create);
        await tapPremises(
          t,
          find.widgetWithText(FilledButton, 'Отменить создание'),
        );
        expect(find.text('Лицевой счёт удалён'), findsNothing);
        if (sent == null) {
          expect(
            find.text(AccountDeleteResult.cancelled.message),
            findsOneWidget,
          );
          expect(await flow.worker.syncNow(), 0);
          expect(await flow.accounts.resolveId(temp), isNull);
          expect(await flow.store.getRecords('account'), isEmpty);
          expect(flow.api.writes, isEmpty);
        } else {
          expect(
            find.text(AccountDeleteResult.awaitingConfirmation.message),
            findsOneWidget,
          );
          expect(
            find.text(AccountDeleteResult.cancelled.message),
            findsNothing,
          );
          expect(
            (await flow.repo.accountChanges(temp).get()).single.syncStatus,
            'syncing',
          );
          // Событие может обогнать HTTP. Только ответ на наш POST связывает ID.
          flow.api.visible = _row;
          final before = flow.pickerReads;
          flow.event(_row, action: RealtimeAction.create);
          await t.pumpAndSettle();
          expect(flow.pickerReads, before + 1);
          expect(await flow.accounts.resolveId(temp), temp);
          expect(
            (await flow.repo.accountChanges(temp).get()).single.syncStatus,
            'syncing',
          );
          await flow.accept(t, sent, temp);
          expect(find.byKey(const ValueKey('acc_321')), findsOneWidget);
          expect(flow.api.writes.map((r) => r.method), ['POST']);
        }
        expect(await flow.repo.accountChanges().get(), isEmpty);
        expect(find.byKey(ValueKey('acc_$temp')), findsNothing);
        await flow.back(t);
        expect(find.text('Выбор ЛС'), findsOneWidget);
        expect(
          find.text('$_initial (ЛС: 777)'),
          claimed ? findsOneWidget : findsNothing,
        );
        await _dispose(t);
      },
    );
  }

  testWidgets(
    'F03 подтверждение после отзыва чтения ЛС не открывает смежные действия',
    (t) async {
      await flow.openPicker(t);
      final create = await flow.createOffline(t);
      flow.link.online(true);
      await t.pumpAndSettle();
      final sent = flow.worker.syncNow();
      await flow.checkClaim(t, create);
      await tapPremises(t, find.byKey(Key('edit_account_${create.entityId}')));
      flow.rights.readAccount(false);
      await t.pumpAndSettle();
      await flow.accept(t, sent, create.entityId!);
      expect(find.byType(AccountFormScreen), findsOneWidget);
      expect(
        flow.api.requests
            .where(
              (r) =>
                  r.path.endsWith('/phones') ||
                  r.path.startsWith('/extra-services/'),
            )
            .map((r) => r.path),
        isEmpty,
      );
      expect(
        find.byKey(const Key('account_form_dossier_360_tile')),
        findsNothing,
      );
      flow.rights.readAccount(true);
      await t.pumpAndSettle();
      flow.checkRelatedReads();
      await _dispose(t);
    },
  );

  testWidgets('F03 открытый выбор, сохранение с новым ID и конфликт версии', (
    t,
  ) async {
    await flow.openPicker(t);
    final dialog = t.element(find.text('Выбор ЛС'));
    final create = await flow.createOffline(t);
    final temp = create.entityId!;
    await flow.back(t);
    await tapPremises(t, find.text('$_initial (ЛС: 777)'));
    expect(find.textContaining('ещё не синхронизирован'), findsOneWidget);
    expect(
      flow.api.requests.where((r) => r.path == '/payment-documents/'),
      isEmpty,
    );

    await flow.push(t, const AccountsListScreen(locationId: 10));
    flow.link.online(true);
    await t.pumpAndSettle();
    final sent = flow.worker.syncNow();
    await flow.checkClaim(t, create);
    await tapPremises(t, find.byKey(Key('edit_account_$temp')));
    await t.enterText(find.widgetWithText(TextFormField, _initial), _edited);
    expect(
      find.byKey(const Key('account_form_dossier_360_tile')),
      findsNothing,
    );
    expect(
      flow.api.requests.where((r) => r.path.contains('/-')).map((r) => r.path),
      isEmpty,
    );
    await flow.accept(t, sent, temp);
    flow.checkRelatedReads();
    expect(find.text(_edited), findsOneWidget);
    await tapPremises(t, find.text('Сохранить').first);
    final edit = (await flow.repo.accountChanges().get()).single;
    expect(edit.id, 2);
    expect(edit.syncStatus, 'pending');
    expect(edit.entityId, 321);
    expect(edit.actionType, 'update');
    expect(
      SyncRepository.decodePayload(edit)[SyncRepository.baseVersionField],
      _version,
    );
    expect(find.text(_edited), findsOneWidget);
    await flow.back(t);
    expect(t.element(find.text('Выбор ЛС')), same(dialog));
    expect(find.text('$_edited (ЛС: 777)'), findsOneWidget);
    expect(find.text('$_initial (ЛС: 777)'), findsNothing);

    flow.api.visible = {..._row, 'fio': 'Тест сервер', 'updated_at': _other};
    final before = flow.pickerReads;
    flow.event(flow.api.visible!);
    await t.pumpAndSettle();
    expect(flow.pickerReads, before + 1);
    expect((await flow.store.getRecords('account')).single['fio'], _edited);
    expect(find.text('$_edited (ЛС: 777)'), findsOneWidget);
    flow.api.on(
      'PUT',
      _item,
      (_) => const FakeReply(412, {'detail': 'Конфликт версии'}),
    );
    final conflict = flow.worker.syncNow();
    await t.pumpAndSettle();
    expect(await conflict, 0);
    expect(
      (await flow.repo.accountChanges().get()).single.syncStatus,
      'conflict',
    );
    expect(find.text('$_edited (ЛС: 777)'), findsOneWidget);
    expect((await flow.repo.accountChanges().get()).single.id, edit.id);
    expect(await flow.worker.syncNow(), 0);
    expect(flow.api.writes.map((r) => r.method), ['POST', 'PUT']);
    final attempt = flow.api.writes.last;
    expect(attempt.path, '/accounts/321');
    expect(attempt.headers['If-Unmodified-Since'], _version);
    expect(attempt.data['fio'], _edited);
    expect(attempt.data['gis_premises_type'], _type);
    await flow.push(t, const AccountsListScreen(locationId: 10));
    await tapPremises(t, find.byKey(const Key('account_conflict_321')));
    expect(find.text('Сейчас на сервере — Тест сервер'), findsOneWidget);
    expect(find.text('Моя правка — $_edited'), findsOneWidget);
    flow.api.on(
      'PUT',
      _item,
      (_) => FakeReply(
        200,
        flow.api.visible = {
          ..._row,
          'fio': _edited,
          'updated_at': '2026-02-03T10:00:00Z',
        },
      ),
    );
    await tapPremises(t, find.text('Применить мою правку'));
    expect(flow.api.writes.map((r) => r.method), ['POST', 'PUT', 'PUT']);
    expect(flow.api.writes.last.path, '/accounts/321');
    expect(flow.api.writes.last.headers['If-Unmodified-Since'], _other);
    expect(flow.api.writes.last.data['fio'], _edited);
    expect(flow.api.writes.last.data['gis_premises_type'], _type);
    expect(await flow.repo.accountChanges().get(), isEmpty);
    final committed = (await flow.store.getRecords('account')).single;
    expect(committed['fio'], _edited);
    expect(committed['gis_premises_type'], _type);
    expect(committed[offlinePendingField], isNot(true));
    expect(committed[offlineAccountConflictField], isNull);
    expect(
      flow.api.requests.where((r) => r.path.contains('/-')).map((r) => r.path),
      isEmpty,
    );
    await flow.back(t);
    expect(t.element(find.text('Выбор ЛС')), same(dialog));
    await tapPremises(t, find.text('$_edited (ЛС: 777)'));
    expect(find.text('Выбор ЛС'), findsNothing);
    final docs = flow.api.requests
        .where((r) => r.path == '/payment-documents/')
        .single;
    expect(docs.queryParameters['account_id'], 321);
    expect(find.text('Период ПД: Февраль 2026'), findsOneWidget);
    expect(
      t.widget<TextField>(find.byType(TextField).first).controller!.text,
      '75.75',
    );
    await _dispose(t);
  });

  for (final path in _Path.values) {
    testWidgets(
      'F03 нежилое помещение от создания до записи ГИС — ${path.name}',
      (t) async {
        _detailsEndpoints(flow.api);
        await flow.openPicker(t);
        final create = await flow.createOffline(t);
        flow.link.online(true);
        await t.pumpAndSettle();
        final sent = flow.worker.syncNow();
        await flow.checkClaim(t, create);
        await flow.accept(t, sent, create.entityId!);
        expect(find.byKey(const ValueKey('acc_321')), findsOneWidget);
        await _openDetails(t, flow, path);
        await _checkParams(t, flow, path);
        expect(flow.api.writes.map((r) => r.method), ['POST']);
        await _dispose(t);
      },
    );
  }
}
