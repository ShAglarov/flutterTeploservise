import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'installer_http_web.dart' if (dart.library.io) 'installer_http_io.dart';

const androidSignatureVersion = '5.1.151';
final _version = RegExp(r'^\d+\.\d+\.\d+$');

bool isNewerVersion(String available, String installed) {
  if (!_version.hasMatch(available) || !_version.hasMatch(installed)) {
    return false;
  }
  final candidate = available.split('.');
  final current = installed.split('.');
  for (var i = 0; i < 3; i++) {
    final a = int.tryParse(candidate[i]);
    final b = int.tryParse(current[i]);
    if (a == null || b == null) return false;
    if (a != b) return a > b;
  }
  return false;
}

bool needsAndroidSignatureChange({String? installed, String? target}) =>
    (installed == null || isNewerVersion(androidSignatureVersion, installed)) &&
    (target == null || !isNewerVersion(androidSignatureVersion, target));

// Ссылки на установщики не зависят от выбранного сервера организации.
Uri get _downloads {
  final origin = kIsWeb
      ? Uri.base
      : Uri.parse('https://standart.teploservis05.ru');
  return origin.resolve('/api/v1/downloads/');
}

typedef InstallerArtifact = ({int size, String sha256});

enum InstallerStep { download, verify, handoff }

typedef InstallerProgress = void Function(InstallerStep step, double? fraction);

class InstallerDownloads {
  const InstallerDownloads({
    required this.windows,
    required this.android,
    this.msix,
    this.windowsArtifact,
    this.androidArtifact,
    this.msixArtifact,
  });

  final String? windows;
  final String? android;
  final String? msix;
  final InstallerArtifact? windowsArtifact;
  final InstallerArtifact? androidArtifact;
  final InstallerArtifact? msixArtifact;

  factory InstallerDownloads.fromJson(Map<String, dynamic> json) {
    String? version(String platform, {bool optional = false}) {
      final value = json[platform];
      if (value == null && json.containsKey(platform)) return null;
      if (value is String &&
          value.length <= 32 &&
          _version.hasMatch(value)) {
        return value;
      }
      // Необязательный пакет не должен блокировать обновление EXE или APK.
      if (optional) return null;
      throw const FormatException('Не удалось определить версию установщика');
    }

    InstallerArtifact? artifact(String platform) {
      final artifacts = json['artifacts'];
      final file = artifacts is Map ? artifacts[platform] : null;
      if (file is! Map) return null;
      final size = file['size'];
      final digest = file['sha256'];
      if (size is! int ||
          size <= 0 ||
          digest is! String ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
        return null;
      }
      return (size: size, sha256: digest);
    }

    final windows = version('windows');
    final android = version('android');
    final msix = version('msix', optional: true);
    return InstallerDownloads(
      windows: windows,
      android: android,
      msix: msix,
      windowsArtifact: windows == null ? null : artifact('windows'),
      // Разные ключи подписи. Старым приложениям сервер оставляет версию,
      // но не отдаёт android_v2 под прежним именем android, и наоборот.
      androidArtifact: android == null
          ? null
          : artifact(isNewerVersion(androidSignatureVersion, android)
              ? 'android'
              : 'android_v2'),
      msixArtifact: msix == null ? null : artifact('msix'),
    );
  }
}

class InstallerDownload {
  const InstallerDownload._(
    this.label,
    this.uri, [
    this.version,
    this._artifact,
  ]);
  final String label;
  final Uri? uri;
  final String? version;
  final InstallerArtifact? _artifact;
  int? get size => _artifact?.size;
  String? get sha256 => _artifact?.sha256;

  bool get isStore => uri?.host == 'apps.microsoft.com';
  String withExtension(String extension) =>
      isStore ? label : '$label · .$extension';
}

// Указываем Product ID только после подтверждения публикации в Partner Center.
// Версия и контрольная сумма EXE никак не связаны с доступным в Store MSIX.
final windowsStoreIdProvider = Provider<String>(
  (_) => kIsWeb ? const String.fromEnvironment('PULSE_WINDOWS_STORE_ID') : '',
);

class WindowsInstallers {
  const WindowsInstallers._(this.primary, {this.msix, this.store});

  final InstallerDownload primary;
  final InstallerDownload? msix;
  final InstallerDownload? store;

  String? get hint {
    if (msix == null) return null;
    const signing = 'Для установки MSIX нужна доверенная подпись.';
    return primary.version == null
        ? signing
        : 'Для установки Pulse на Windows рекомендуем EXE. $signing';
  }
}

extension InstallerDownloadState on AsyncValue<InstallerDownloads> {
  InstallerDownload windowsForSite(String productId) {
    if (!RegExp(r'^[A-Z0-9]{12}$').hasMatch(productId)) return windows;
    return InstallerDownload._(
      'Microsoft Store',
      Uri.https('apps.microsoft.com', '/detail/$productId'),
    );
  }

  InstallerDownload get windows =>
      _file('windows', value?.windows, value?.windowsArtifact);
  InstallerDownload get android =>
      _file('android', value?.android, value?.androidArtifact);

  WindowsInstallers windowsChoices(String productId) {
    final preferred = windowsForSite(productId);
    final version = value?.msix;
    // У старого API нет маршрута MSIX. Не предлагаем непроверенную ссылку
    // при ошибке, даже если Riverpod сохранил предыдущий ответ.
    if (hasError || version == null) return WindowsInstallers._(preferred);
    final package = _file('msix', version, value?.msixArtifact);
    final exe = windows;
    if (preferred.isStore && exe.version != null) {
      return WindowsInstallers._(exe, msix: package, store: preferred);
    }
    return WindowsInstallers._(preferred, msix: package);
  }

  InstallerDownload _file(
    String platform,
    String? version,
    InstallerArtifact? artifact,
  ) {
    final latest = _downloads.resolve('$platform/latest');
    if (hasError) return InstallerDownload._('Версия неизвестна', latest);
    if (!hasValue) return const InstallerDownload._('Проверяем версию…', null);
    if (version == null) {
      return const InstallerDownload._('Пока недоступно', null);
    }
    return InstallerDownload._(
      'Версия $version',
      latest.replace(queryParameters: {'version': version}),
      version,
      artifact,
    );
  }
}

/// Отдельный клиент без авторизации, идентификатора устройства и офлайн-кэша.
final installerMetadataClientProvider = Provider.autoDispose<Dio>((ref) {
  final client = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 16),
      followRedirects: false,
      headers: const {'Cache-Control': 'no-store'},
    ),
  );
  configureInstallerTls(client);
  ref.onDispose(() => client.close(force: true));
  return client;
});

/// Одна проверка на канал независимо от числа подписчиков. При реальном
/// сворачивании останавливаем опрос, а при возврате не ждём очередной минуты.
/// Потеря фокуса окна или диалог разрешений — не сворачивание приложения.
void scheduleVersionCheck(Ref ref) {
  bool hidden(AppLifecycleState? state) =>
      state == AppLifecycleState.paused || state == AppLifecycleState.hidden;
  var suspended = hidden(WidgetsBinding.instance.lifecycleState);
  final refresh = suspended
      ? null
      : Timer(const Duration(minutes: 1), ref.invalidateSelf);
  final lifecycle = AppLifecycleListener(
    onStateChange: (state) {
      if (hidden(state)) {
        suspended = true;
        refresh?.cancel();
      } else if (state == AppLifecycleState.resumed && suspended) {
        suspended = false;
        ref.invalidateSelf();
      }
    },
  );
  ref.onDispose(() {
    refresh?.cancel();
    lifecycle.dispose();
  });
}

final installerDownloadsProvider =
    FutureProvider.autoDispose<InstallerDownloads>((ref) async {
      if (!kIsWeb &&
          defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.windows) {
        return const InstallerDownloads(windows: null, android: null);
      }
      final client = ref.watch(installerMetadataClientProvider);
      scheduleVersionCheck(ref);
      final response = await client.getUri<Map<String, dynamic>>(
        _downloads.resolve('latest'),
      );
      return InstallerDownloads.fromJson(response.data ?? const {});
    }, retry: (_, _) => null);
