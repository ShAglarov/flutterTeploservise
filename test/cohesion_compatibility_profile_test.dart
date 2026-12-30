import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Нужна запись каждого отдельного шага SharedPreferences на диск.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/services/user_cache_service.dart';
import 'package:teploservice_flutter/utils/constants.dart';

// Тот же протокол before → after → return, что и у копий SQLite.
// Для отката читаем исходный снимок и каждое промежуточное состояние
// при записи другого сотрудника с теми же числовыми идентификаторами.
const _root = String.fromEnvironment('PULSE_COMPAT_FIXTURES');
const _phase = String.fromEnvironment('PULSE_COMPAT_PHASE');
const _first = 'https://one.invalid/api/v1';
const _second = 'https://two.invalid/api/v1';
typedef _Snapshot = Map<String, Object>;

class _Steps extends InMemorySharedPreferencesStore {
  _Steps(super.data) : super.withData();
  final writes = <Future<_Snapshot>>[];

  @override
  Future<bool> setValue(String valueType, String key, Object value) {
    final result = super.setValue(valueType, key, value);
    writes.add(getAll());
    return result;
  }

  @override
  Future<bool> remove(String key) {
    final result = super.remove(key);
    writes.add(getAll());
    return result;
  }
}

Future<List<_Snapshot>> _save(_Snapshot initial, String server) async {
  SharedPreferences.setMockInitialValues({});
  final store = _Steps(initial);
  SharedPreferencesStorePlatform.instance = store;
  AppConstants.baseUrl = server;
  final first = server == _first;
  await UserCacheService.saveUser(
    APIUserResponse.fromJson({
      'id': 7,
      'organization_id': 5,
      'username': first ? 'staff_a' : 'staff_b',
      'email': 'office@example.invalid',
      'is_active': true,
      'can_edit_offline': first,
      'role': 'OPERATOR',
      'created_at': '2026-01-01T00:00:00Z',
    }),
  );
  expect(store.writes, isNotEmpty);
  return Future.wait(store.writes);
}

Future<void> _verify(_Snapshot snapshot, {String? committed}) async {
  for (final server in [_first, _second]) {
    AppConstants.baseUrl = server;
    SharedPreferences.setMockInitialValues(snapshot);
    final user = await UserCacheService.getCachedUser();
    if (server == committed) expect(user, isNotNull);
    if (user == null) continue;
    if (committed != null) expect(server, committed);
    expect(user.id, 7);
    expect(user.organizationId, 5);
    expect(user.username, server == _first ? 'staff_a' : 'staff_b');
    expect(user.canEditOffline, server == _first);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    '4.09. Прерванная запись профиля при смене сервера не переносит доступ при откате',
    () async {
      final original = AppConstants.baseUrl;
      addTearDown(() async {
        SharedPreferences.setMockInitialValues({});
        await UserCacheService.clear();
        AppConstants.baseUrl = original;
      });
      final external = _root.isNotEmpty;
      final path = external
          ? Directory(_root)
          : await Directory.systemTemp.createTemp('profile_compat_');
      if (!external) addTearDown(() => path.delete(recursive: true));
      File file(String phase) => File('${path.path}/profile_$phase.json');
      Future<void> persist(String phase, List<_Snapshot> snapshots) async {
        final target = await file(phase).create(exclusive: true);
        await target.writeAsString(jsonEncode(snapshots), flush: true);
      }

      Future<List<_Snapshot>> snapshots(String phase) async =>
          (jsonDecode(await file(phase).readAsString()) as List)
              .map((item) => (item as Map).cast<String, Object>())
              .toList();

      if (external) expect(_phase, anyOf('before', 'after', 'return'));
      if (!external || _phase == 'before') {
        final first = (await _save({}, _first)).last;
        await _verify(first, committed: _first);
        await persist('before', [first]);
      }
      if (!external || _phase == 'after') {
        final first = (await snapshots('before')).single;
        await _verify(first, committed: _first);
        await persist('after', await _save(first, _second));
      }
      if (!external || _phase != 'before') {
        final history = await snapshots('after');
        for (final step in history) {
          await _verify(step);
        }
        await _verify(history.last, committed: _second);
      }
    },
  );
}
