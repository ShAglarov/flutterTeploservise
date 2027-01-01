import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/repositories/offline_accounts.dart';
import 'package:teploservice_flutter/screens/account_details_screen.dart';
import 'package:teploservice_flutter/screens/account_form_screen.dart';
import 'package:teploservice_flutter/screens/account_gis_screen.dart';
import 'package:teploservice_flutter/screens/charge_preview_screen.dart';
import 'package:teploservice_flutter/screens/gis_params_screen.dart';
import 'package:teploservice_flutter/screens/off_balance_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/resource_billing_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import 'support/account_premises.dart';

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.accountRead: true,
      PermissionKey.savedLocationUpdate: true,
    },
  );

  void revokeRead() => state = const PermissionSnapshot(
    isLoaded: true,
    permissions: {PermissionKey.savedLocationUpdate: true},
  );
}

class _Owner extends OfflineIdentityNotifier {
  @override
  OfflineIdentity build() => (org: 1, user: 7, suffix: '7', folder: '7');
}

class _Accounts extends Fake implements OfflineAccounts {
  _Accounts(this.resolve);
  final Future<int?> Function(int) resolve;
  @override
  Future<int?> resolveId(int id) => resolve(id);
}

class _Local extends Fake implements OfflineCacheStore {
  @override
  Future<Map<String, dynamic>?> getRecord(String collection, String id) async =>
      collection == OfflineCollections.account && id == '-7'
      ? {
          'id': -7,
          'account_number': '007',
          'gis_premises_type': 'Нежилое помещение',
        }
      : null;
}

const _details = AccountDetailsScreen(
  accountId: 42,
  accountNumber: '007',
  accountTitle: 'ЛС 007',
);
const _temporary = AccountDetailsScreen(
  accountId: -7,
  accountNumber: '007',
  accountTitle: 'ЛС 007',
);

Future<ProviderContainer> _show(
  WidgetTester t,
  PremisesApi api,
  Widget home, {
  Future<int?> Function(int)? resolve,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(540, 940);
  addTearDown(t.view.reset);
  final dio = Dio();
  addTearDown(dio.close);
  api.attach(dio);
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (r, handler) {
        final data = switch (r.path) {
          '/accounts/' => [api.account],
          '/locations/off-balance/summary' => {
            'houses': [],
            'accounts_count': 1,
          },
          '/tariffs/mass-charge/preview' => {
            'revision':
                '19c0e42bf0a3875c39fe8dbc8811fc09ab41efd06d902cbe27878d06a530b2df',
            'errors': [
              {'account_id': 42, 'account_number': '007'},
            ],
          },
          _ => [],
        };
        handler.resolve(
          Response(requestOptions: r, data: data, statusCode: 200),
        );
      },
    ),
  );
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  addTearDown(db.close);
  final container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(db),
      dioProvider.overrideWithValue(dio),
      isOfflineProvider.overrideWithValue(false),
      permissionStateProvider.overrideWith(_Permissions.new),
      offlineIdentityProvider.overrideWith(_Owner.new),
      if (resolve != null) ...[
        offlineAccountsProvider.overrideWithValue(_Accounts(resolve)),
        offlineCacheStoreProvider.overrideWithValue(_Local()),
      ],
    ],
  );
  addTearDown(container.dispose);
  await t.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: home),
    ),
  );
  await t.pumpAndSettle();
  return container;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final tile = find.text('Расширенные сведения');

  for (final selected in [
    'Договор найма жилого помещения жилищного фонда социального использования',
    'Договор найма жилого помещения государственного или муниципального жилищного фонда',
  ]) {
    testWidgets('Виден полный тип договора на телефоне · $selected', (t) async {
      final api = PremisesApi('Жилое помещение');
      await _show(t, api, _details);
      t.view.physicalSize = const Size(390, 844);
      t.platformDispatcher.textScaleFactorTestValue = 1.25;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpAndSettle();
      final add = find.text('Добавить основание');
      await t.scrollUntilVisible(add, 240, scrollable: find.byType(Scrollable).first);
      await tapPremises(t, add);
      final menus = find.byType(DropdownButtonFormField<String>);
      await tapPremises(t, menus.first);
      const rental = 'Договор социального найма жилого помещения (ЛС ОГВ/ОМС или ЛС РЦ)';
      await tapPremises(t, find.text(rental).last);
      expect(menus, findsNWidgets(2));
      await tapPremises(t, menus.last);
      await tapPremises(t, find.text(selected).last);
      for (final text in [rental, selected]) {
        final field = find.text(text);
        await t.ensureVisible(field);
        await t.pumpAndSettle();
        final paragraph = t.renderObject<RenderBox>(field);
        final full = paragraph.getMaxIntrinsicHeight(paragraph.size.width);
        expect(full, greaterThan(30));
        expect(paragraph.size.height, greaterThanOrEqualTo(full - 1));
      }
      expect(t.takeException(), isNull);
      await tapPremises(t, find.text('Отмена'));
      expect(api.requests.where((r) => r.method != 'GET'), isEmpty);
    });
  }

  for (final type in premisesGroups.keys) {
    for (final gis in [false, true]) {
      final link = gis
          ? 'Комнаты, основания, параметры'
          : 'Комнаты и основания';
      testWidgets('$link · $type', (t) async {
        final api = PremisesApi(type);
        final account = AccountResponse.fromJson({
          ...api.account,
          'gis_premises_type': '  ${type.toUpperCase()} ',
        });
        await _show(
          t,
          api,
          gis
              ? AccountGisScreen(account: account)
              : AccountFormScreen(account: account, locationId: 1),
        );
        await t.scrollUntilVisible(
          find.text(link),
          490,
          scrollable: find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tapPremises(t, find.text(link));
        await api.checkGroup(t, reads: 0);
      });
    }

    testWidgets('Снятые с баланса · $type', (t) async {
      final api = PremisesApi(type);
      await _show(t, api, const OffBalanceScreen(initialTab: 'accounts'));
      await tapPremises(t, find.text('Л/С 007'));
      await api.checkGroup(t, reads: 0);
    });

    testWidgets('Предпросмотр начислений · $type', (t) async {
      final api = PremisesApi(type);
      await _show(
        t,
        api,
        ChargePreviewScreen(
          selection: billingSelection(month: DateTime(2026, 3), accountId: 42),
          scope: 'ЛС 007',
        ),
      );
      await tapPremises(t, find.text('Открыть ЛС'));
      expect(api.lookups, isEmpty);
      await api.checkGroup(t, reads: 1);
    });
  }

  testWidgets(
    'Неизвестный тип и промах кэша позволяют повторить без выбора группы',
    (t) async {
      final api = PremisesApi('Нежилое помещение')
        ..cacheMiss = true
        ..roomsUnavailable = true;
      await _show(
        t,
        api,
        AccountDetailsScreen.fromRow(
          accountId: 42,
          accountTitle: 'ЛС 007',
          row: {
            'gis_premises_type': 'неизвестно',
            'premises_type': 'Жилое помещение',
          },
        ),
      );
      expect(find.text('Комнаты, проживающие'), findsNothing);
      expect(find.text('Ошибка загрузки'), findsOneWidget);
      await tapPremises(t, tile);
      expect(find.textContaining('чтобы повторить'), findsOneWidget);
      expect(api.params, isEmpty);
      api.cacheMiss = false;
      api.details['gis_premises_type'] = 'нежилое?';
      await tapPremises(t, tile);
      expect(find.textContaining('Уточните тип помещения'), findsOneWidget);
      expect(api.params, isEmpty);
      api.details.clear();
      await api.checkGroup(t, reads: 3);
      await t.pageBack();
      await t.pumpAndSettle();
      await tapPremises(t, tile);
      expect(api.lookups, hasLength(3));
      expect(api.params.last.queryParameters['group_key'], 'nonliving_info');
    },
  );

  testWidgets('Основной ключ важнее устаревшего premises_type', (t) async {
    final api = PremisesApi('Нежилое помещение');
    api.details['gis_premises_type'] = 'Жилое помещение';
    await _show(
      t,
      api,
      AccountDetailsScreen.fromRow(
        accountId: 42,
        accountTitle: 'ЛС 007',
        row: {
          'gis_premises_type': api.type,
          'premises_type': 'Жилое помещение',
        },
      ),
    );
    await api.checkGroup(t, reads: 0);
  });

  testWidgets('Форма передаёт несохранённый выбор без повторного GET', (
    t,
  ) async {
    final api = PremisesApi('Нежилое помещение');
    final account = AccountResponse.fromJson({
      ...api.account,
      'gis_premises_type': 'Жилое помещение',
    });
    await _show(t, api, AccountFormScreen(account: account, locationId: 1));
    final list = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    await t.scrollUntilVisible(
      find.text('Тип помещения'),
      400,
      scrollable: list,
    );
    await tapPremises(t, find.text('Тип помещения'));
    await tapPremises(t, find.text('Нежилое помещение'));
    await t.scrollUntilVisible(
      find.text('Комнаты и основания'),
      400,
      scrollable: list,
    );
    await tapPremises(t, find.text('Комнаты и основания'));
    await api.checkGroup(t, reads: 0);
  });

  testWidgets('Блок из справочника открывает жилую группу без перечитывания', (
    t,
  ) async {
    final api = PremisesApi('Жилое помещение');
    await _show(
      t,
      api,
      const AccountDetailsScreen(
        accountId: 42,
        accountTitle: 'Блок',
        premisesType: 'Блок в доме блокированной застройки',
      ),
    );
    await api.checkGroup(t, reads: 0);
  });

  testWidgets(
    'Локальное помещение ждёт подтверждения, затем GET и PUT идут на серверный ID',
    (t) async {
      final api = PremisesApi('Нежилое помещение');
      int? current = -7;
      await _show(
        t,
        api,
        _temporary,
        resolve: (id) async => id == -7 ? current : null,
      );
      await tapPremises(t, tile);
      expect(
        find.textContaining('Нежилое помещение. После синхронизации'),
        findsOneWidget,
      );
      expect(api.requests, isEmpty);
      current = null;
      await tapPremises(t, tile);
      expect(find.textContaining('Откройте его заново'), findsOneWidget);
      expect(api.requests, isEmpty);
      current = 42;
      await api.checkGroup(t, reads: 1);
    },
  );

  testWidgets('При замене временного ID проверяются и номер, и ID ответа', (
    t,
  ) async {
    final api = PremisesApi('Нежилое помещение');
    await _show(t, api, _temporary, resolve: (_) async => 42);
    for (final mismatch in [
      {'account_number': '7'},
      {'id': 12},
    ]) {
      api.details
        ..clear()
        ..addAll(mismatch);
      await tapPremises(t, tile);
      expect(find.textContaining('Откройте его заново'), findsOneWidget);
      expect(api.params, isEmpty);
    }
    expect(api.lookups, hasLength(2));
  });

  testWidgets(
    'Отзыв чтения ЛС закрывает редактор даже при сохранённом праве записи',
    (t) async {
      final api = PremisesApi('Нежилое помещение');
      final container = await _show(t, api, _details);
      await tapPremises(t, tile);
      expect(find.byType(FloatingActionButton), findsOneWidget);
      (container.read(permissionStateProvider.notifier) as _Permissions)
          .revokeRead();
      await t.pumpAndSettle();
      expect(find.text('Лицевой счёт недоступен'), findsOneWidget);
      expect(find.byType(GisParamsScreen), findsNothing);
      expect(api.params.single.method, 'GET');
    },
  );

  for (final change in ['владелец', 'сеанс', 'права', 'ЛС']) {
    testWidgets('Пока ответ задержан, меняется $change · переход отменён', (
      t,
    ) async {
      final wait = Completer<void>();
      final api = PremisesApi('Нежилое помещение')
        ..waitForAccount = wait.future;
      final page = ValueNotifier(_details);
      addTearDown(page.dispose);
      final container = await _show(
        t,
        api,
        ValueListenableBuilder(
          valueListenable: page,
          builder: (_, value, _) => value,
        ),
      );
      await tapPremises(t, tile);
      await tapPremises(t, tile);
      expect(api.lookups, hasLength(1));
      switch (change) {
        case 'владелец':
          container.read(offlineIdentityProvider.notifier).clear();
        case 'сеанс':
          await TenantService.clear();
        case 'права':
          (container.read(permissionStateProvider.notifier) as _Permissions)
              .revokeRead();
        case 'ЛС':
          page.value = const AccountDetailsScreen(
            accountId: 55,
            accountTitle: 'ЛС 55',
          );
      }
      await t.pump();
      wait.complete();
      await t.pumpAndSettle();
      expect(api.params, isEmpty);
      expect(find.byType(GisParamsScreen), findsNothing);
    });
  }
}
