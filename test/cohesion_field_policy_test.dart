import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/models/import_policy_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/accounts_bulk_screen.dart';
import 'package:teploservice_flutter/screens/accounts_mass_screen.dart';
import 'package:teploservice_flutter/screens/import_center/import_center_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/import_center_service.dart';
import 'package:teploservice_flutter/services/sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/utils/upload_file.dart';
import 'package:teploservice_flutter/widgets/field_update_policy_card.dart';

import 'offline/fake_adapter.dart';

class _Preferences extends ImportPolicyStorage {
  final restored = Completer<ImportUpdatePolicy?>();
  @override
  Future<ImportUpdatePolicy?> loadLastPolicy(String scenarioTag) =>
      restored.future;
}

// Тесты сверяют только запросы импорта. Обновление реальной БД отключено.
class _Sync extends Fake implements SyncService, DataSyncService {
  @override
  Future<void> performSystemReload({
    List<String> scopes = const [],
    int? organizationId,
    bool publishEvent = true,
  }) async {}
  @override
  Future<void> incrementalSync() async {}
}

enum _Entry { house, mass, center }

const _fileRoute = '/api/v1/accounts/import-apartments/file';
const _previewRoute = '/api/v1/accounts/import-apartments/preview';

Future<FakeAdapter> _open(
  WidgetTester t,
  _Entry entry, {
  _Preferences? preferences,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(970, 1800);
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  final server = FakeAdapter()
    ..on(
      'GET',
      '/api/v1/gis/details/entrances',
      (_) => const FakeReply(200, []),
    )
    ..on('GET', '/api/v1/boiler-houses/', (_) => const FakeReply(200, []))
    ..on(
      'GET',
      '/api/v1/import/status-overview',
      (_) => const FakeReply(200, {'houses_total': 1}),
    )
    ..on('GET', '/api/v1/import/policy-schema', (_) => const FakeReply(200, {}))
    ..on(
      'GET',
      '/api/v1/accounts/bulk-generate/candidates',
      (_) => const FakeReply(200, {
        'houses': [
          {
            'id': 42,
            'name': 'Учебный дом',
            'apartments': 3,
            'accounts_count': 1,
          },
        ],
      }),
    )
    ..on(
      'POST',
      _previewRoute,
      (_) => const FakeReply(200, {
        'multi_house': true,
        'count': 1,
        'addresses': ['Учебный дом'],
        'rows': [
          {'apartment': '1', 'house_address': 'Учебный дом'},
        ],
        'columns': {'a': 'apartment', 'b': 'house_address'},
      }),
    )
    ..on(
      'POST',
      _fileRoute,
      (r) => FakeReply(200, {
        'dry_run': r.queryParameters['dry_run'],
        'created': 0,
        'updated': 1,
        'skipped': 0,
      }),
    );
  final dio = fakeDio(server);
  addTearDown(dio.close);
  final input = UploadFile(name: 'demo.xlsx', bytes: Uint8List(3));
  final screen = switch (entry) {
    _Entry.house => const AccountsBulkScreen(locationId: 42),
    _Entry.mass => const AccountsMassScreen(),
    _Entry.center => ImportCenterScreen(
      initialScenario: ImportScenario.accountsTable,
      lockedSingleScenario: true,
      initialFiles: [input],
    ),
  };
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        isOfflineProvider.overrideWithValue(false),
        syncServiceProvider.overrideWithValue(_Sync()),
        dataSyncServiceProvider.overrideWithValue(_Sync()),
        if (preferences != null)
          importPolicyStorageProvider.overrideWithValue(preferences),
        permissionStateProvider.overrideWithBuild(
          (_, _) => const PermissionSnapshot(
            isLoaded: true,
            permissions: {
              PermissionKey.dataImport: true,
              PermissionKey.accountCreate: true,
              PermissionKey.accountImport: true,
              PermissionKey.accountRead: true,
              PermissionKey.accountDelete: true,
            },
          ),
        ),
      ],
      child: MaterialApp(home: screen),
    ),
  );
  await t.pumpAndSettle();
  if (entry != _Entry.center) {
    final dir = Directory.systemTemp.createTempSync('cohesion-policy-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/demo.xlsx')..writeAsBytesSync(input.bytes!);
    const channel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => [
        {'path': file.path, 'name': input.name, 'size': input.bytes!.length},
      ],
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await _tap(t, find.text('Из файла').first);
    await _tap(
      t,
      find.text(
        entry == _Entry.house
            ? 'Выбрать файл XLSX'
            : 'Выбрать заполненный файл',
      ),
      settle: false,
    );
    await _waitForFile(t, server, _previewRoute);
  }
  return server;
}

// Реальный multipart читает учебный файл через файловый дескриптор.
// Продвигаем обе очереди событий до первого запроса к подставному адаптеру.
Future<void> _waitForFile(
  WidgetTester t,
  FakeAdapter server,
  String path, {
  int count = 1,
}) async {
  int sent() => server.calls.where((c) => c == 'POST $path').length;
  for (var i = 0; i < 100 && sent() < count; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await t.pump(const Duration(milliseconds: 50));
  }
  expect(sent(), count, reason: server.calls.toString());
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, Finder target, {bool settle = true}) async {
  if (target.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      target,
      500,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first,
    );
  }
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  if (settle) await t.pumpAndSettle();
}

Finder _key(String value) => find.byKey(ValueKey(value));

void main() {
  for (final entry in _Entry.values) {
    testWidgets(
      'Режимы полей ЛС совпадают при проверке и записи · ${entry.name}',
      (t) async {
        final server = await _open(t, entry);
        await _tap(t, find.text('Настроить по каждому полю'));
        expect(find.byType(FieldUpdatePolicyCard), findsOneWidget);
        await _tap(t, _key('policy_field_accounts_fio_skip'));
        await _tap(t, _key('policy_field_accounts_phone_overwrite'));
        await _tap(t, _key('policy_field_accounts_email_skip'));
        await _tap(t, _key('policy_field_accounts_email_fill_empty'));
        await _tap(t, find.text('Настроить по каждому полю'));
        await _tap(t, switch (entry) {
          _Entry.house => find.text('Предварительный расчёт'),
          _Entry.mass => find.text('Проверить'),
          _Entry.center => _key('import_center_dry_run_btn'),
        }, settle: false);
        await _waitForFile(t, server, _fileRoute);
        final request = server.requests.singleWhere(
          (r) => r.uri.path == _fileRoute,
        );
        expect(request.queryParameters['dry_run'], isTrue);
        expect(request.queryParameters['replace_existing'], isFalse);
        expect(
          request.queryParameters['force_location_id'],
          entry == _Entry.house ? 42 : null,
        );
        final fields = Map.fromEntries((request.data as FormData).fields);
        final policy = jsonDecode(fields['update_policy']!) as Map;
        final accounts = policy['accounts'] as Map;
        final modes = accounts['fields'] as Map;
        expect(modes['fio'], 'skip');
        expect(modes['phone'], 'overwrite');
        expect(modes['email'] ?? accounts['default_mode'], 'fill_empty');
        expect(policy.containsKey('preset_id'), isFalse);

        await _tap(t, switch (entry) {
          _Entry.house => find.text('Создать счета'),
          _Entry.mass => find.text('Создать'),
          _Entry.center => _key('import_center_apply_btn'),
        });
        final confirm = entry == _Entry.center
            ? _key('import_apply_confirm_btn')
            : find.descendant(
                of: find.byType(AlertDialog),
                matching: find.text('Создать'),
              );
        expect(confirm, findsOneWidget);
        await _tap(t, confirm, settle: false);
        await _waitForFile(
          t,
          server,
          _fileRoute,
          count: entry == _Entry.mass ? 3 : 2,
        );
        final applied = server.requests.where((r) => r.uri.path == _fileRoute);
        expect(
          applied.where((r) => r.queryParameters['dry_run'] == false),
          hasLength(1),
        );
        for (final sent in applied) {
          final data = Map.fromEntries((sent.data as FormData).fields);
          expect(jsonDecode(data['update_policy']!), policy);
        }
      },
    );
  }

  testWidgets(
    'Позднее восстановление предыдущей политики не меняет уже выбранную',
    (t) async {
      final preferences = _Preferences();
      await _open(t, _Entry.center, preferences: preferences);
      await _tap(t, _key('policy_preset_create_only'));
      preferences.restored.complete(
        ImportPolicySchema.fallback().presetById('full_overwrite')!.policy,
      );
      await t.pumpAndSettle();
      final card = t.widget<FieldUpdatePolicyCard>(
        find.byType(FieldUpdatePolicyCard),
      );
      expect(card.policy.modeFor('accounts', 'fio'), FieldUpdateMode.skip);
    },
  );
}
