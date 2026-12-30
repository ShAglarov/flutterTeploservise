import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/screens/profile_screen.dart';
import 'package:teploservice_flutter/screens/settings_screen.dart';
import 'package:teploservice_flutter/services/avatar_cache_service.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:universal_io/universal_io.dart' show Directory, File;

import 'offline/fake_adapter.dart';

APIUserResponse _employee(int id, {String? avatarUrl}) => APIUserResponse(
  id: id,
  avatarUrl: avatarUrl,
  username: 'test$id',
  email: 'test$id@example.invalid',
  role: UserRole.operatorUser,
  organizationId: 7,
  createdAt: '2025-01-01',
);

class _Service extends Fake implements UserService {
  final received = Completer<void>();
  final uploads = <(int, String)>[];

  @override
  Future<APIUserResponse> uploadAvatar(int userId, File imageFile) async {
    uploads.add((userId, imageFile.path));
    await received.future;
    return _employee(userId, avatarUrl: '/avatar/$userId.jpg');
  }
}

class _Cache extends Fake implements AvatarCacheService {
  final removed = <String>[];

  @override
  Future<void> invalidateAvatar(String avatarUrl) async {
    removed.add(avatarUrl);
  }
}

class _Device extends Fake implements DeviceIdService {
  @override
  Future<String> getDeviceId() async => 'test-device';
  @override
  Future<DeviceInfoData> getDeviceInfo() async =>
      throw UnsupportedError('device');
}

class _Users extends UsersNotifier {
  int refreshes = 0;

  @override
  UsersState build() =>
      UsersState(users: [_employee(1), _employee(2)], isLoading: false);
  @override
  Future<void> refresh() async {
    refreshes++;
  }
}

enum _Scenario { none, duringPick, duringUpload, lostConnection }

void main() {
  test(
    'Смена сеанса при подготовке multipart не передаёт файл новому пользователю',
    () async {
      SharedPreferences.setMockInitialValues({});
      final adapter = FakeAdapter();
      final dio = fakeDio(adapter);
      addTearDown(() => dio.close(force: true));
      final dir = await Directory.systemTemp.createTemp('avatar_');
      addTearDown(() => dir.delete(recursive: true));
      final file = await File('${dir.path}/avatar.jpg').writeAsBytes([1, 2]);
      final result = UserService(dio).uploadAvatar(1, file);
      final rejected = expectLater(result, throwsStateError);
      await TenantService.setOrganization(7);
      addTearDown(TenantService.clear);
      await rejected;
      expect(adapter.calls, isEmpty);
    },
  );

  for (final settings in [false, true]) {
    final screen = settings ? 'Настройки' : 'Профиль';
    for (final change in _Scenario.values) {
      final scenario = switch (change) {
        _Scenario.lostConnection =>
          'обрыв связи во время выбора исключает отправку',
        _Scenario.none =>
          'одна загрузка через userServiceProvider при повторном нажатии',
        _Scenario.duringPick =>
          'смена сеанса во время выбора исключает отправку',
        _Scenario.duringUpload => 'поздний ответ не обновляет новый сеанс',
      };
      testWidgets('$screen — $scenario', (tester) async {
        final id = settings ? 2 : 1;
        final service = _Service();
        final cache = _Cache();
        final users = _Users();
        final http = FakeAdapter();
        final dio = fakeDio(http);
        addTearDown(() => dio.close(force: true));
        var offline = false;
        var reads = 0;
        var selections = 0;
        final picked = Completer<String>();
        const picker = MethodChannel('plugins.flutter.io/image_picker');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(picker, (
          call,
        ) async {
          expect(call.method, 'pickImage');
          selections++;
          return picked.future;
        });
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              dioProvider.overrideWithValue(dio),
              deviceIdServiceProvider.overrideWithValue(_Device()),
              userServiceProvider.overrideWithValue(service),
              avatarCacheServiceProvider.overrideWithValue(cache),
              usersWithPresenceProvider.overrideWith(() => users),
              currentUserProvider.overrideWith((_) async {
                reads++;
                return _employee(1);
              }),
              permissionStateProvider.overrideWithBuild(
                (_, _) => const PermissionSnapshot(
                  isLoaded: true,
                  permissions: {'user.read': true, 'user.update': true},
                ),
              ),
              offlineIdentityProvider.overrideWithBuild(
                (_, _) => (user: 1, org: 7, folder: '7_1', suffix: '_7_1'),
              ),
              isOfflineProvider.overrideWith((_) => offline),
            ],
            child: MaterialApp(
              home: settings
                  ? UserProfileScreen(user: _employee(2))
                  : const ProfileScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final before = reads;
        final camera = find.byIcon(Icons.camera_alt_rounded);
        final scope = ProviderScope.containerOf(
          tester.element(camera),
          listen: false,
        );
        void endSession() =>
            scope.read(offlineIdentityProvider.notifier).clear();
        await tester.tap(camera);
        await tester.tap(camera);
        expect(selections, 1);
        if (change == _Scenario.duringPick) endSession();
        if (change == _Scenario.lostConnection) {
          offline = true;
          scope.invalidate(isOfflineProvider);
        }
        picked.complete('avatar.jpg');
        await tester.pump();
        if (change == _Scenario.duringUpload) endSession();
        service.received.complete();
        await tester.pumpAndSettle();
        final accepted = change == _Scenario.none;
        final sent = accepted || change == _Scenario.duringUpload;
        expect(service.uploads, sent ? [(id, 'avatar.jpg')] : isEmpty);
        if (change == _Scenario.lostConnection) {
          expect(find.text('Нет подключения к интернету'), findsOneWidget);
        }
        expect(http.calls, isEmpty);
        expect(cache.removed, accepted ? ['/avatar/$id.jpg'] : isEmpty);
        expect(
          find.text('Аватар обновлён'),
          accepted ? findsOneWidget : findsNothing,
        );
        expect(users.refreshes, accepted && settings ? 1 : 0);
        if (!settings) expect(reads, accepted ? before + 1 : before);
      });
    }
  }
}
