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
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/import_policy_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/gis_screen.dart'
    show gisBoilerHousesProvider;
import 'package:teploservice_flutter/screens/import_center/import_center_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/import_center_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart'
    show offlineCacheExtraKey;
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/upload_file.dart';
import 'package:teploservice_flutter/widgets/field_update_policy_card.dart';
import 'package:teploservice_flutter/widgets/import_preview_manager.dart';
import 'package:teploservice_flutter/widgets/missing_house_policy_card.dart';

const _boilers = '/boiler-houses/';
const _schema = '/import/policy-schema';
const _stats = '/import/status-overview';

class _User extends OfflineIdentityNotifier {
  int user = 3;

  @override
  OfflineIdentity build() {
    final org = ref.watch(currentOrganizationProvider);
    return (
      org: org,
      user: user,
      folder: 'demo_${org}_$user',
      suffix: '_u$user',
    );
  }

  void next() {
    user++;
    ref.invalidateSelf();
  }
}

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {PermissionKey.dataImport: true},
  );
  void grant(String permission, bool value) {
    state = state.copyWith(
      permissions: {...state.permissions, permission: value},
    );
  }
}

class _Cache extends Fake implements OfflineCacheStore {
  int reads = 0;
  @override
  Future<List<Map<String, dynamic>>> getBoilerHousesAsApiJson() async {
    reads++;
    return [
      {'id': 42, 'address': 'Автономная'},
    ];
  }
}

class _Import {
  final cache = _Cache();
  final rights = _Rights();
  final user = _User();
  late final ProviderContainer container;
  bool offline = false;
  final requests = <RequestOptions>[];
  int count(String path) => requests.where((r) => r.path == path).length;
  Iterable<RequestOptions> get uploads =>
      requests.where((r) => r.method == 'POST');
  final held = <String, Completer<void>>{};
  int version = 1;
  bool interactive = false;
  bool cachedResponse = false;
  List<int> boilers = [1, 2];
  Future<void> start(
    WidgetTester t, {
    bool appeals = false,
    int? selected,
  }) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1024, 2400);
    addTearDown(t.view.reset);
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (r, h) async {
            requests.add(r);
            final v = version;
            final rows = boilers;
            await held[r.path]?.future;
            final body = switch (r.path) {
              _boilers => [
                for (final id in rows)
                  {'id': id, 'address': id == 1 ? 'Юг $v' : 'Север $v'},
              ],
              _stats => {'houses_total': v},
              '/gis/import/appeals' => {
                'dry_run': false,
                'created': 0,
                'updated': 0,
              },
              _schema => {
                'catalog': {
                  'entities': {
                    'houses': {'label': 'Схема $v'},
                  },
                },
                'presets': [
                  {'id': 'preset-$v'},
                ],
              },
              _ => {
                'dry_run': true,
                if (interactive)
                  'preview_items': [
                    {
                      'item_key': 'mkd:1',
                      'entity': 'account',
                      'status': 'create',
                      'title': 'ЛС 1',
                      'changes': [],
                    },
                  ],
                'missing_houses_total': 1,
                'missing_houses': [
                  {
                    'address': 'Учебный дом',
                    'address_key': 'demo',
                    'rows_count': 1,
                  },
                ],
              },
            };
            h.resolve(
              Response(
                requestOptions: r,
                data: body,
                statusCode: 200,
                extra: {
                  if (cachedResponse && r.path == _boilers)
                    offlineCacheExtraKey: true,
                },
              ),
            );
          },
        ),
      );
    addTearDown(dio.close);
    container = ProviderContainer(
      overrides: [
        currentOrganizationProvider.overrideWithBuild((_, _) => 1),
        offlineIdentityProvider.overrideWith(() => user),
        dioProvider.overrideWithValue(dio),
        permissionStateProvider.overrideWith(() => rights),
        isOfflineProvider.overrideWith((_) => offline),
        offlineCacheStoreProvider.overrideWithValue(cache),
      ],
    );
    addTearDown(container.dispose);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: ImportCenterScreen(
            initialScenario: appeals
                ? ImportScenario.gisExtraTemplates
                : ImportScenario.mkdTemplate,
            initialGisExtraKind: 'appeals',
            lockedSingleScenario: true,
            initialBoilerHouseId: selected,
            initialFiles: [UploadFile(name: 'demo.xlsx', bytes: Uint8List(3))],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  void event(String entity) {
    container
        .read(realtimeEventBusProvider)
        .publish(
          RealtimeDomainEvent.fromActionMap({
            'entity_type': entity,
            'action_type': 'delete',
            'entity_id': 1,
          }),
        );
  }

  MissingHousePolicyCard picker(WidgetTester t) =>
      t.widget<MissingHousePolicyCard>(find.byType(MissingHousePolicyCard));
  List<String> names(WidgetTester t) =>
      picker(t).boilerHouses.map((b) => b.name).toList();
  String schema(WidgetTester t) => t
      .widget<FieldUpdatePolicyCard>(find.byType(FieldUpdatePolicyCard))
      .schema
      .entities
      .first
      .label;
  void network(bool lost) {
    offline = lost;
    container.invalidate(isOfflineProvider);
  }
}

void main() {
  test(
    'Ограниченный перечень выбора не сокращает локальный справочник',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (r, h) {
              expect(r.path, _boilers);
              h.resolve(
                Response(
                  requestOptions: r,
                  statusCode: 200,
                  data: [
                    {'id': 7, 'address': 'Доступная'},
                  ],
                ),
              );
            },
          ),
        );
      addTearDown(dio.close);
      final app = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          dioProvider.overrideWithValue(dio),
          isOfflineProvider.overrideWithValue(false),
          permissionStateProvider.overrideWith(_Rights.new),
        ],
      );
      addTearDown(app.dispose);
      await app.read(syncRepositoryProvider).upsertBoilerHouses([
        BoilerHouseResponse(
          id: 42,
          address: 'Вне выборки',
          latitude: 0,
          longitude: 0,
          createdAt: '',
        ),
      ]);
      final directory = app.listen(gisBoilerHousesProvider, (_, _) {});
      addTearDown(directory.close);
      final available = await app.read(gisBoilerHousesProvider.future);
      expect(available.map((b) => b.id), [7]);
      final saved = await app
          .read(offlineCacheStoreProvider)
          .getBoilerHousesAsApiJson();
      expect(saved.map((row) => row['id']), [42]);
    },
  );

  testWidgets(
    'Скрытие связанного предпросмотра в отдельном маршруте при удалении котельной',
    (t) async {
      final app = _Import()..interactive = true;
      await app.start(t, selected: 1);
      await t.tap(find.byKey(const Key('import_center_dry_run_btn')));
      await t.pumpAndSettle();
      final button = find.byKey(const Key('preview_fullscreen_btn'));
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
      expect(find.byType(ImportPreviewFullScreenPage), findsOneWidget);
      app.boilers = [2];
      app.event('boiler_house');
      await t.pumpAndSettle();
      expect(find.byType(ImportPreviewFullScreenPage), findsNothing);
      expect(find.textContaining('Повторите проверку файла'), findsOneWidget);
      expect(app.count(_boilers), 2);
      expect(app.uploads, hasLength(1));
    },
  );

  for (final employee in [true, false]) {
    testWidgets(
      'Смена ${employee ? "сотрудника" : "организации"} обгоняет три ответа импорта',
      (t) async {
        final app = _Import();
        final first = Completer<void>();
        for (final path in [_boilers, _stats, _schema]) {
          app.held[path] = first;
        }
        await app.start(t, selected: 1);
        expect(app.count(_boilers), 1);
        app.held.clear();
        app.version = 2;
        if (employee) {
          app.user.next();
        } else {
          app.container.read(currentOrganizationProvider.notifier).set(2);
        }
        await t.pumpAndSettle();
        void expectCurrent() {
          expect(app.schema(t), 'Схема 2');
          expect(app.names(t), ['Север 2', 'Юг 2']);
          expect(find.textContaining('Домов: 2 '), findsOneWidget);
          expect(find.text('demo.xlsx'), findsNothing);
          expect(app.picker(t).defaultBoilerHouseId, isNull);
          for (final path in [_boilers, _stats, _schema]) {
            expect(app.count(path), 2, reason: path);
          }
        }

        expectCurrent();
        first.complete();
        await t.pumpAndSettle();
        expectCurrent();
      },
    );
  }

  testWidgets(
    'Обновление провайдера изменяет открытую форму без второго чтения котельных',
    (t) async {
      final app = _Import();
      await app.start(t);
      expect(app.names(t), ['Север 1', 'Юг 1']);
      app.version = 2;
      app.container.invalidate(importOverviewStatsProvider);
      app.container.invalidate(importPolicySchemaProvider);
      await t.pumpAndSettle();
      expect(app.schema(t), 'Схема 2');
      expect(find.textContaining('Домов: 2 '), findsOneWidget);
      expect(app.count(_boilers), 1);
      app.event('account');
      await t.pumpAndSettle();
      expect(app.count(_boilers), 1);
      app.event('boiler_house');
      await t.pumpAndSettle();
      expect(app.count(_boilers), 2);
      expect(app.names(t), ['Север 2', 'Юг 2']);
    },
  );

  testWidgets(
    'Кэш котельных виден только с разрешением, серверный выбор возвращается после подключения',
    (t) async {
      final app = _Import()..offline = true;
      await app.start(t);
      expect(app.names(t), isEmpty);
      expect(app.cache.reads, 0);
      expect(app.count(_boilers), 0);
      app.rights.grant(PermissionKey.boilerHouseRead, true);
      await t.pumpAndSettle();
      expect(app.cache.reads, 1);
      expect(app.names(t), ['Автономная']);
      app.rights.grant(PermissionKey.boilerHouseRead, false);
      await t.pumpAndSettle();
      expect(app.names(t), isEmpty);
      expect(app.picker(t).defaultBoilerHouseId, isNull);
      expect(app.count(_boilers), 0);
      app.network(false);
      for (var i = 0; i < 10 && app.count(_schema) == 0; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.pumpAndSettle();
      expect(app.schema(t), 'Схема 1');
      expect(app.names(t), ['Север 1', 'Юг 1']);
      expect(app.count(_boilers), 1);
    },
  );

  testWidgets(
    'Автономный ответ вместо сетевого скрыт без права чтения котельных',
    (t) async {
      final app = _Import()..cachedResponse = true;
      await app.start(t, selected: 1);
      expect(app.count(_boilers), 1);
      expect(app.names(t), isEmpty);
      expect(app.picker(t).defaultBoilerHouseId, isNull);
      app.rights.grant(PermissionKey.boilerHouseRead, true);
      await t.pumpAndSettle();
      expect(app.names(t), ['Север 1', 'Юг 1']);
    },
  );

  testWidgets(
    'Удаление назначения конкретного дома сохраняет другую котельную по умолчанию',
    (t) async {
      final app = _Import();
      await app.start(t, selected: 2);
      final picker = app.picker(t);
      picker.onMissingChanged(picker.missing.withHouseBoiler('demo', 1));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('import_center_dry_run_btn')));
      await t.pumpAndSettle();
      expect(app.picker(t).missing.houseBoilerMap, {'demo': 1});
      expect(
        find.byKey(const ValueKey('import_missing_houses_card')),
        findsOneWidget,
      );
      app.boilers = [2];
      app.event('boiler_house');
      await t.pumpAndSettle();
      expect(app.picker(t).defaultBoilerHouseId, 2);
      expect(app.picker(t).missing.houseBoilerMap, isEmpty);
      expect(
        find.byKey(const ValueKey('import_missing_houses_card')),
        findsNothing,
      );
      expect(app.uploads, hasLength(1));
    },
  );

  testWidgets(
    'Удаление выбранной котельной очищает предпросмотр без подстановки соседней',
    (t) async {
      final app = _Import();
      await app.start(t, selected: 1);
      expect(app.picker(t).defaultBoilerHouseId, 1);
      await t.tap(find.byKey(const Key('import_center_dry_run_btn')));
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('import_missing_houses_card')),
        findsOneWidget,
      );
      app.boilers = [2];
      app.event('boiler_house');
      await t.pumpAndSettle();
      expect(app.count(_boilers), 2);
      expect(app.picker(t).defaultBoilerHouseId, isNull);
      expect(
        find.byKey(const ValueKey('import_missing_houses_card')),
        findsNothing,
      );
      expect(app.uploads, hasLength(1));
    },
  );

  testWidgets(
    'Смена пользователя скрывает старую сводку и варианты до нового ответа',
    (t) async {
      final app = _Import();
      await app.start(t, selected: 1);
      expect(app.schema(t), 'Схема 1');
      expect(find.textContaining('Домов: 1 '), findsOneWidget);
      final waiting = Completer<void>();
      for (final path in [_boilers, _stats, _schema]) {
        app.held[path] = waiting;
      }
      app.version = 2;
      app.user.next();
      await t.pumpAndSettle();
      expect(app.schema(t), isNot('Схема 1'));
      expect(app.names(t), isEmpty);
      expect(
        find.byKey(const ValueKey('import_overview_banner')),
        findsNothing,
      );
      expect(app.picker(t).defaultBoilerHouseId, isNull);
      waiting.complete();
      await t.pumpAndSettle();
      expect(app.names(t), ['Север 2', 'Юг 2']);
      expect(app.schema(t), 'Схема 2');
      expect(find.textContaining('Домов: 2 '), findsOneWidget);
    },
  );

  testWidgets('Удаление во время проверки не возвращает устаревший результат', (
    t,
  ) async {
    final app = _Import();
    await app.start(t, selected: 1);
    final waiting = Completer<void>();
    app.held['/gis/import/houses'] = waiting;
    await t.tap(find.byKey(const Key('import_center_dry_run_btn')));
    for (var i = 0; i < 10 && app.uploads.isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(app.uploads.single.path, '/gis/import/houses');
    app.boilers = [2];
    app.event('boiler_house');
    for (var i = 0; i < 10 && app.picker(t).defaultBoilerHouseId != null; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(app.picker(t).defaultBoilerHouseId, isNull);
    waiting.complete();
    await t.pumpAndSettle();
    expect(app.picker(t).defaultBoilerHouseId, isNull);
    expect(
      find.byKey(const ValueKey('import_missing_houses_card')),
      findsNothing,
    );
    expect(app.uploads, hasLength(1));
  });

  testWidgets(
    'Запоздалый ответ каталога после отключения сети не раскрывает новые адреса без права',
    (t) async {
      final app = _Import();
      final pending = Completer<void>();
      app.held[_boilers] = pending;
      await app.start(t, selected: 1);
      app.network(true);
      await t.pumpAndSettle();
      pending.complete();
      await t.pumpAndSettle();
      expect(app.cache.reads, 0);
      expect(app.names(t), isEmpty);
      expect(app.picker(t).defaultBoilerHouseId, isNull);
    },
  );

  testWidgets(
    'Завершённый импорт обновляет сводку без повторного чтения справочников',
    (t) async {
      final app = _Import();
      await app.start(t, appeals: true, selected: 1);
      await t.tap(find.byKey(const Key('import_center_apply_btn')));
      await t.pumpAndSettle();
      app.version = 2;
      await t.tap(find.text('Загрузить'));
      await t.pumpAndSettle();
      expect(app.uploads.single.path, '/gis/import/appeals');
      expect(app.count(_stats), 2);
      expect(app.count(_schema), 1);
      expect(app.count(_boilers), 1);
      expect(find.textContaining('Домов: 2 '), findsOneWidget);
    },
  );

  testWidgets('Смена организации скрывает адрес в диалоге подтверждения', (
    t,
  ) async {
    final app = _Import();
    await app.start(t, appeals: true, selected: 1);
    await t.tap(find.byKey(const Key('import_center_apply_btn')));
    await t.pumpAndSettle();
    expect(find.textContaining('Юг 1'), findsWidgets);
    app.version = 2;
    app.container.read(currentOrganizationProvider.notifier).set(2);
    await t.pumpAndSettle();
    expect(find.textContaining('Юг 1'), findsNothing);
    expect(find.text('Загрузить'), findsNothing);
    await t.tap(find.text('Закрыть'));
    await t.pumpAndSettle();
    expect(app.uploads, isEmpty);
    expect(find.text('demo.xlsx'), findsNothing);
    expect(find.textContaining('Домов: 2 '), findsOneWidget);
  });

  for (final reason in ['удаление', 'отключение сети', 'отзыв права']) {
    testWidgets(
      'Обращения ГИС, $reason во время подтверждения блокирует отправку',
      (t) async {
        final app = _Import();
        await app.start(t, appeals: true, selected: 1);
        await t.tap(find.byKey(const Key('import_center_apply_btn')));
        await t.pumpAndSettle();
        expect(find.textContaining('Юг 1'), findsWidgets);
        if (reason == 'удаление') {
          app.boilers = [2];
          app.event('boiler_house');
        } else if (reason == 'отключение сети') {
          app.network(true);
        } else {
          app.rights.grant(PermissionKey.dataImport, false);
        }
        await t.pumpAndSettle();
        await t.tap(find.text('Загрузить'));
        await t.pumpAndSettle();
        expect(app.uploads, isEmpty);
      },
    );
  }
}
