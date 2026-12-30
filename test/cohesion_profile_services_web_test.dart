@TestOn('browser')
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// У image_picker нет сеттера для подмены браузерного диалога.
// Используем платформенный интерфейс из уже установленного плагина.
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/screens/profile_screen.dart';
import 'package:teploservice_flutter/screens/settings_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:universal_io/universal_io.dart' show File;

APIUserResponse _employee(int id) => APIUserResponse(
  id: id,
  username: 'test$id',
  email: 'test$id@example.invalid',
  role: UserRole.operatorUser,
  organizationId: 7,
  createdAt: '2025-01-01',
);

// Завершаем чтение вручную, чтобы сменить сеанс именно между выбором
// изображения и отправкой байтов. В браузере не нужен доступ к диску.
class _Selection extends Fake implements XFile {
  _Selection(this.name);

  @override
  final String name;
  final data = Completer<Uint8List>();
  int reads = 0;
  int pathReads = 0;

  @override
  Future<Uint8List> readAsBytes() {
    reads++;
    return data.future;
  }

  @override
  String get path {
    pathReads++;
    throw UnsupportedError('Браузер должен передавать байты');
  }
}

class _Picker extends ImagePickerPlatform {
  _Picker(this.selection);

  final _Selection selection;
  final sources = <ImageSource>[];

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    sources.add(source);
    return selection;
  }
}

class _Service extends Fake implements UserService {
  final uploads = <(int, String, List<int>)>[];
  int fileUploads = 0;

  @override
  Future<APIUserResponse> uploadAvatarBytes(
    int userId,
    List<int> bytes,
    String fileName,
  ) async {
    uploads.add((userId, fileName, List.of(bytes)));
    return _employee(userId);
  }

  @override
  Future<APIUserResponse> uploadAvatar(int userId, File imageFile) async {
    fileUploads++;
    throw UnsupportedError('В Web загрузка через File недопустима');
  }
}

// Не читаем и не заполняем хранилище браузера при открытии профиля.
class _Device extends Fake implements DeviceIdService {
  @override
  Future<String> getDeviceId() async => 'web-test';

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

void main() {
  for (final settings in [false, true]) {
    final screen = settings ? 'Настройки' : 'Профиль';
    for (final switchSession in [false, true]) {
      final scenario = switchSession
          ? 'смена сеанса во время чтения отменяет отправку'
          : 'повторное нажатие отправляет байты ровно один раз';
      testWidgets('Web — $screen — $scenario', (tester) async {
        final selection = _Selection(settings ? '' : 'portrait.png');
        final picker = _Picker(selection);
        final original = ImagePickerPlatform.instance;
        ImagePickerPlatform.instance = picker;
        addTearDown(() => ImagePickerPlatform.instance = original);

        final http = <String>[];
        final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/api/v1'));
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              http.add(options.path);
              handler.reject(DioException(requestOptions: options));
            },
          ),
        );
        addTearDown(() => dio.close(force: true));
        final service = _Service();
        final users = _Users();
        var profileReads = 0;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              dioProvider.overrideWithValue(dio),
              deviceIdServiceProvider.overrideWithValue(_Device()),
              userServiceProvider.overrideWithValue(service),
              usersWithPresenceProvider.overrideWith(() => users),
              currentUserProvider.overrideWith((_) async {
                profileReads++;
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
              isOfflineProvider.overrideWithValue(false),
            ],
            child: MaterialApp(
              home: settings
                  ? UserProfileScreen(user: _employee(2))
                  : const ProfileScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final before = profileReads;
        final camera = find.byIcon(Icons.camera_alt_rounded);
        await tester.tap(camera);
        await tester.pump();
        await tester.tap(camera);
        expect(selection.reads, 1);
        expect(service.uploads, isEmpty);
        if (switchSession) {
          final scope = ProviderScope.containerOf(
            tester.element(camera),
            listen: false,
          );
          scope.read(offlineIdentityProvider.notifier).clear();
        }
        const bytes = [0, 1, 128, 255];
        selection.data.complete(Uint8List.fromList(bytes));
        await tester.pumpAndSettle();

        expect(picker.sources, [ImageSource.gallery]);
        expect(selection.pathReads, 0);
        expect(service.fileUploads, 0);
        expect(http, isEmpty);
        if (switchSession) {
          expect(service.uploads, isEmpty);
          expect(find.text('Аватар обновлён'), findsNothing);
        } else {
          final (id, name, data) = service.uploads.single;
          expect(id, settings ? 2 : 1);
          expect(name, settings ? 'avatar.jpg' : 'portrait.png');
          expect(data, orderedEquals(bytes));
          expect(find.text('Аватар обновлён'), findsOneWidget);
        }
        expect(users.refreshes, settings && !switchSession ? 1 : 0);
        if (!settings) {
          expect(profileReads, switchSession ? before : before + 1);
        }
      });
    }
  }
}
