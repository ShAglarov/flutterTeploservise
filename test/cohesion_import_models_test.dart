import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/auth_user.dart';
import 'package:teploservice_flutter/models/import_policy_models.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/services/accounts_bulk_service.dart';
import 'package:teploservice_flutter/services/auth_service.dart';
import 'package:teploservice_flutter/services/data_import_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/gis_service.dart';
import 'package:teploservice_flutter/services/import_center_service.dart';
import 'package:teploservice_flutter/services/import_xls_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/user_cache_service.dart';
import 'package:teploservice_flutter/utils/upload_file.dart';

import 'offline/fake_adapter.dart';

void main() {
  test('Профиль из API и его локальная копия сохраняют SITE_MANAGER', () async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(UserCacheService.clear);
    final adapter = FakeAdapter()
      ..on(
        'GET',
        '/api/v1/users/me',
        (_) => const FakeReply(200, {
          'id': 42,
          'username': 'demo',
          'email': 'demo@example.invalid',
          'role': 'SITE_MANAGER',
          'is_active': true,
          'created_at': '2026-03-01T00:00:00Z',
          'organization_id': 3,
          'can_edit_offline': false,
        }),
      );
    final dio = fakeDio(adapter);
    addTearDown(dio.close);
    final storage = SecureStorageService();
    final auth = AuthService(dio, storage, DeviceIdService(storage));
    final APIUserResponse user = await auth.getCurrentUser();
    expect(user.role, UserRole.manager);
    expect(user.toJson()['role'], 'SITE_MANAGER');
    await UserCacheService.saveUser(user);
    final restored = await UserCacheService.getCachedUser();
    expect(restored!.toJson()['role'], 'SITE_MANAGER');
    expect(restored.organizationId, 3);
    expect(restored.canEditOffline, isFalse);
    for (final role in UserRole.values) {
      final profile = APIUserResponse.fromJson({
        ...user.toJson(),
        'role': role.name,
      });
      expect(profile.toJson()['role'], role.serverValue);
      expect(APIUserResponse.fromJson(profile.toJson()).role, role);
    }
    final unknown = APIUserResponse.fromJson({
      ...user.toJson(),
      'role': 'other',
    });
    expect(unknown.role, UserRole.viewer);
  });

  test('Старое локальное имя роли также записывается серверным кодом', () {
    // Проверяем чтение архивного профиля до снятия поддержки.
    // ignore: deprecated_member_use_from_same_package
    final old = AuthUser.fromJson({
      'id': '42',
      'username': 'demo',
      'displayName': '',
      'role': 'manager',
    });
    expect(old.toJson()['role'], 'SITE_MANAGER');
  });

  const summary = {
    'format': 'dump_archive',
    'entities': [
      {'name': 'Account', 'created': 4, 'updated': 3, 'skipped': 2},
    ],
    'total_created': 4,
    'total_updated': 3,
    'total_skipped': 2,
    'warnings': ['Не указан дом'],
    'preview_items': [
      {'entity': 'accounts', 'item_key': 'demo', 'action': 'update'},
    ],
    'by_field_updated': {'accounts.fio': 3},
  };

  test(
    'Строки ПД отделены от сводки импорта на первой и следующей странице',
    () {
      expect(PaymentDocumentsScreen.parsePage(summary), isNull);
      final first = PaymentDocumentsScreen.parsePage({
        ...summary,
        'total': 4,
        'items': [
          {'id': 42, 'total_paid': null, 'extra': true},
          {'id': 42, 'total_paid': 17},
        ],
      })!;
      expect(first.rows.single, {'id': 42, 'total_paid': null, 'extra': true});
      expect(first.total, 4);
      expect(first.consumed, 2);
      final next = PaymentDocumentsScreen.parsePage({
        'items': [
          {'id': 42, 'total_paid': 123},
          {'id': 5, 'total_paid': 14.5},
        ],
      }, loaded: first.ids)!;
      expect(next.consumed, 2);
      expect(next.rows.single['id'], 5);
      expect(next.ids, {5});
      expect(first.ids, {42});
    },
  );

  test(
    'Загрузка без warnings_total сохраняет фактическое число предупреждений',
    () async {
      final adapter = FakeAdapter()
        ..on(
          'POST',
          '/api/v1/data-import/upload',
          (_) => const FakeReply(200, summary),
        );
      final dio = fakeDio(adapter);
      addTearDown(dio.close);
      final file = UploadFile(name: 'demo.zip', bytes: Uint8List(3));
      final result = await DataImportService(dio).uploadFile(file);
      expect(result.totalCreated, 4);
      expect(result.totalUpdated, 3);
      expect(result.totalSkipped, 2);
      expect(result.entities.single.name, 'Account');
      expect(result.warnings, ['Не указан дом']);
      expect(result.warningsTotal, 1);
      expect(
        ImportResult.fromJson({...summary, 'warnings_total': 15}).warningsTotal,
        15,
      );
    },
  );

  test(
    'Центр импорта сохраняет счётчики, предупреждения и предпросмотр одной загрузки',
    () async {
      final adapter = FakeAdapter()
        ..on(
          'POST',
          '/api/v1/data-import/upload',
          (_) => const FakeReply(200, summary),
        );
      final dio = fakeDio(adapter);
      addTearDown(dio.close);
      final center = ImportCenterService(
        dio: dio,
        gisService: GisService(dio),
        accountsBulkService: AccountsBulkService(dio),
        importXlsService: ImportXlsService(dio),
        dataImportService: DataImportService(dio),
      );
      final result = await center.execute(
        scenario: ImportScenario.legacyMigration,
        files: [UploadFile(name: 'demo.zip', bytes: Uint8List(3))],
        policy: const ImportUpdatePolicy(),
        dryRun: true,
        previewLimit: 12,
      );
      expect(result.dryRun, isTrue);
      expect(result.created, 4);
      expect(result.updated, 3);
      expect(result.skipped, 2);
      expect(result.warnings, ['Не указан дом']);
      expect(result.warningsTotal, 1);
      expect(result.byFieldUpdated['accounts.fio'], 3);
      expect(result.previewItems, hasLength(1));
      final fields = Map.fromEntries(
        (adapter.requests.single.data as FormData).fields,
      );
      expect(fields['preview_limit'], '12');
    },
  );
}
