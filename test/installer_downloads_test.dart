import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/installer_downloads.dart';

void main() {
  final origin = kIsWeb ? Uri.base.origin : 'https://standart.teploservis05.ru';
  final digest = 'ab' * 32;

  test('APK двух подписей используют только свою контрольную сумму', () {
    for (final (version, key) in [
      ('5.1.150', 'android'),
      ('5.1.151', 'android_v2'),
      ('5.1.152', 'android_v2'),
      ('5.2.0', 'android_v2'),
    ]) {
      for (final field in ['android', 'android_v2']) {
        final result = InstallerDownloads.fromJson({
          'android': version,
          'windows': null,
          'artifacts': {field: {'size': 1050, 'sha256': digest}},
        });
        expect(result.android, version);
        expect(result.androidArtifact?.sha256, field == key ? digest : null);
      }
    }
    for (final installed in ['5.1.149', '5.1.150', '5.1.151', '5.1.152']) {
      expect(
        needsAndroidSignatureChange(installed: installed, target: '5.1.153'),
        installed == '5.1.149' || installed == '5.1.150',
      );
    }
    expect(needsAndroidSignatureChange(target: '5.1.149'), isFalse);
  });

  test('Версия и ссылка совпадают для каждой платформы', () {
    final versions = AsyncData(
      InstallerDownloads.fromJson({
        'windows': '5.1.3',
        'android': '5.1.2',
        'artifacts': {
          'windows': {'size': 1050, 'sha256': digest},
          'android': {'size': 1028, 'sha256': '01' * 32},
        },
      }),
    );
    expect(versions.windows.label, 'Версия 5.1.3');
    expect(versions.android.label, 'Версия 5.1.2');
    expect(
      versions.windows.uri.toString(),
      '$origin/api/v1/downloads/windows/latest?version=5.1.3',
    );
    expect(
      versions.android.uri.toString(),
      '$origin/api/v1/downloads/android/latest?version=5.1.2',
    );
    expect(versions.windows.size, 1050);
    expect(versions.windows.sha256, digest);
    expect(versions.android.size, 1028);
    expect(versions.android.sha256, '01' * 32);
  });

  test('MSIX из Store отделён от версии, ссылки и подписи EXE', () {
    final versions = AsyncData(
      InstallerDownloads(
        windows: '6.0.0',
        android: '6.0.1',
        windowsArtifact: (size: 12, sha256: digest),
      ),
    );
    for (final data in [
      versions,
      const AsyncLoading<InstallerDownloads>(),
      AsyncError<InstallerDownloads>(Exception(), StackTrace.empty),
    ]) {
      final store = data.windowsForSite('9TEST1234567');
      expect(store.uri.toString(), 'https://apps.microsoft.com/detail/9TEST1234567');
      expect(store.withExtension('exe'), 'Microsoft Store');
      expect(store.version, isNull);
      expect(store.size, isNull);
      expect(store.sha256, isNull);
      for (final id in ['', '../bad', '9TEST1234567?other=1']) {
        expect(data.windowsForSite(id).uri, data.windows.uri);
      }
    }
    expect(versions.windows.version, '6.0.0');
    expect(versions.windows.sha256, digest);
    expect(versions.android.version, '6.0.1');
  });

  test('MSIX получает собственную версию, ссылку и контрольную сумму', () {
    final versions = AsyncData(
      InstallerDownloads.fromJson({
        'windows': '6.10.5',
        'android': '6.9.4',
        'msix': '6.10.3',
        'artifacts': {
          'msix': {'size': 1050, 'sha256': digest},
        },
      }),
    );
    final choices = versions.windowsChoices('9TEST1234567');
    expect(choices.primary.uri, versions.windows.uri);
    expect(choices.primary.sha256, isNull);
    expect(choices.store?.isStore, isTrue);
    expect(choices.msix?.size, 1050);
    expect(choices.msix?.sha256, digest);
    expect(
      choices.msix?.uri.toString(),
      '$origin/api/v1/downloads/msix/latest?version=6.10.3',
    );
    expect(versions.android.version, '6.9.4');
  });

  test('Старый API и некорректный MSIX не меняют ссылки EXE и APK', () {
    for (final fields in <Map<String, dynamic>>[
      {},
      {'msix': null},
      {'msix': '6.10.5&other=1'},
    ]) {
      final versions = AsyncData(
        InstallerDownloads.fromJson({
          'windows': '6.10.5',
          'android': '6.9.4',
          ...fields,
        }),
      );
      final choices = versions.windowsChoices('');
      expect(choices.msix, isNull);
      expect(choices.hint, isNull);
      expect(choices.primary.version, '6.10.5');
      expect(versions.android.version, '6.9.4');
    }
    final error = AsyncError<InstallerDownloads>(Exception(), StackTrace.empty);
    expect(error.windowsChoices('').msix, isNull);
  });

  test('Загрузка, отсутствие файла и ошибка метаданных различаются', () {
    const loading = AsyncLoading<InstallerDownloads>();
    expect(loading.windows.label, 'Проверяем версию…');
    expect(loading.windows.uri, isNull);
    final result = AsyncData(
      InstallerDownloads.fromJson({
        'windows': null,
        'android': '6.0.0',
        'artifacts': {
          'windows': {'size': 1050, 'sha256': digest},
        },
      }),
    );
    expect(result.windows.label, 'Пока недоступно');
    expect(result.windows.uri, isNull);
    expect(result.windows.sha256, isNull);
    expect(result.android.version, '6.0.0');
    expect(result.android.size, isNull);
    final error = AsyncError<InstallerDownloads>(Exception(), StackTrace.empty);
    expect(error.windows.label, 'Версия неизвестна');
    expect(error.windows.version, isNull);
    expect(
      error.windows.uri.toString(),
      '$origin/api/v1/downloads/windows/latest',
    );
    expect(
      error.android.uri.toString(),
      '$origin/api/v1/downloads/android/latest',
    );
  });

  test(
    'Неполная контрольная сумма или неверный размер исключают автообновление',
    () {
      for (final fields in [
        {'size': 100},
        {'size': 0, 'sha256': digest},
        {'size': 100, 'sha256': digest.substring(1)},
        {'size': 100, 'sha256': 'z' * 64},
        {'size': 100, 'sha256': 'sha256:$digest'},
        {'size': '100', 'sha256': digest},
      ]) {
        final result = AsyncData(
          InstallerDownloads.fromJson({
            'windows': '5.2.0',
            'android': null,
            'artifacts': {'windows': fields},
          }),
        );
        expect(result.windows.size, isNull);
        expect(result.windows.sha256, isNull);
        expect(result.windows.uri!.queryParameters, {'version': '5.2.0'});
      }
    },
  );

  test('Некорректный ответ сервера не становится номером версии', () {
    for (final json in <Map<String, dynamic>>[
      {},
      {'windows': '5.1.3'},
      for (final value in ['v5.1.3', '', 5, '5.1.3&extra=1', '1.0.${'1' * 32}'])
        {'windows': value, 'android': null},
    ]) {
      expect(() => InstallerDownloads.fromJson(json), throwsFormatException);
    }
  });

  testWidgets(
    'Публичные метаданные обновляются раз в минуту до ухода с экрана',
    (tester) async {
      final scope = ProviderContainer();
      final requests = <RequestOptions>[];
      final client = scope.read(installerMetadataClientProvider);
      client.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: request,
                statusCode: 200,
                data: {'windows': '5.1.${requests.length}', 'android': null},
              ),
            );
          },
        ),
      );
      final sub = scope.listen(installerDownloadsProvider, (_, _) {});
      await tester.pump(Duration.zero);
      expect(scope.read(installerDownloadsProvider).windows.version, '5.1.1');
      final request = requests.single;
      expect(request.method, 'GET');
      expect(request.uri.toString(), '$origin/api/v1/downloads/latest');
      expect(request.headers['Cache-Control'], 'no-store');
      expect(request.headers, isNot(contains('Authorization')));
      expect(request.headers, isNot(contains('X-Device-Id')));
      expect(request.followRedirects, isFalse);
      await tester.pump(const Duration(seconds: 59));
      expect(requests, hasLength(1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(Duration.zero);
      expect(scope.read(installerDownloadsProvider).windows.version, '5.1.2');
      sub.close();
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(minutes: 2));
      expect(requests, hasLength(2));
      expect(scope.exists(installerDownloadsProvider), isFalse);
      scope.dispose();
    },
  );
}
