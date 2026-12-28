import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/providers/auth_providers.dart';
import 'package:teploservice_flutter/screens/legal_info_screen.dart';
import 'package:teploservice_flutter/screens/login_screen.dart';
import 'package:teploservice_flutter/services/installer_downloads.dart';
import 'package:teploservice_flutter/services/saved_credentials_service.dart';
import 'package:teploservice_flutter/services/server_manager.dart';
import 'package:teploservice_flutter/utils/app_legal_config.dart';
import 'package:teploservice_flutter/widgets/ios_ui.dart';
import 'package:teploservice_flutter/widgets/native_update_panel.dart';

const _versions = InstallerDownloads(windows: '6.10.5', android: '6.9.4');
const _windows = Key('login_download_windows_button');
const _android = Key('login_download_android_button');
const _msix = Key('login_download_msix_button');

Future<void> _approveApk(WidgetTester tester) async {
  await tester.pumpAndSettle();
  expect(find.textContaining('обе очереди'), findsOneWidget);
  expect(find.textContaining('5.1.151 и выше'), findsOneWidget);
  expect(find.textContaining('Удалять приложение не нужно'), findsOneWidget);
  expect(find.textContaining('пропадут все неотправленные данные'), findsOneWidget);
  await tester.tap(find.text('Скачать APK'));
  await tester.pumpAndSettle();
}

class _NoSavedAccounts extends SavedCredentialsService {
  @override
  Future<List<SavedCredential>> getAll() async => [];
}

Future<void> _show(
  WidgetTester tester,
  Future<InstallerDownloads> Function() load,
  List<Uri> opened, {
  String storeId = '',
}) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        windowsStoreIdProvider.overrideWithValue(storeId),
        installerDownloadsProvider.overrideWith((_) => load()),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 264, // Экран 320 с отступами страницы входа.
              child: Column(
                children: [
                  LoginInstallerButtons(
                    accent: Colors.teal,
                    onDownload: (url, _) => opened.add(url),
                  ),
                  SupportInstallerDownloads(onDownload: opened.add),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openLogin(WidgetTester tester, InstallerDownloads data) async {
  tester.view.physicalSize = const Size(320, 760);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final server = ServerManagerNotifier(
    read: (_) async => null,
    write: (_, _) async {},
    onServerSwitch: () async {},
  );
  await server.addServer('Тест', 'https://example.invalid');
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWithBuild(
          (_, _) => AuthState(status: AuthStatus.unauthenticated),
        ),
        serverManagerProvider.overrideWithValue(server),
        savedCredentialsServiceProvider.overrideWithValue(_NoSavedAccounts()),
        installerSupportedProvider.overrideWith((_) async => true),
        windowsStoreIdProvider.overrideWithValue(''),
        installerDownloadsProvider.overrideWith((_) async => data),
      ],
      child: const MaterialApp(home: LoginScreen()),
    ),
  );
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump();
}

Future<void> _openSupport(WidgetTester tester) async {
  final support = find.byKey(const Key('login_support_link'));
  await tester.ensureVisible(support);
  await tester.pump();
  await tester.tap(support);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  testWidgets('Справка VPN открывается до входа для выбранного сервера', (tester) async {
    await _openLogin(tester, _versions);
    final entry = find.byKey(const Key('login_vpn_help'));
    await tester.ensureVisible(entry);
    await tester.pump();
    await tester.tap(entry);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Исключение VPN'), findsOneWidget);
    expect(find.text('example.invalid'), findsOneWidget);
    expect(find.byKey(const Key('vpn_copy')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Вход и поддержка показывают и открывают версию выбранного файла',
    (tester) async {
      final opened = <Uri>[];
      await _show(tester, () async => _versions, opened);
      expect(find.byKey(_msix), findsNothing);
      expect(
        tester.getTopLeft(find.byKey(_android)).dy,
        greaterThan(tester.getTopLeft(find.byKey(_windows)).dy),
      );
      for (final (label, version, suffix) in [
        ('Windows', '6.10.5', 'exe'),
        ('Android', '6.9.4', 'apk'),
      ]) {
        final path = '/api/v1/downloads/${label.toLowerCase()}/latest';
        final button = find.widgetWithText(OutlinedButton, 'Скачать $label');
        expect(
          find.descendant(of: button, matching: find.text('Версия $version')),
          findsOneWidget,
        );
        await tester.tap(button);
        if (suffix == 'apk') await _approveApk(tester);
        final row = find.widgetWithText(IosNavTile, 'Скачать для $label');
        expect(
          find.descendant(
            of: row,
            matching: find.text('Версия $version · .$suffix'),
          ),
          findsOneWidget,
        );
        await tester.tap(row);
        if (suffix == 'apk') await _approveApk(tester);
        expect(opened, hasLength(2));
        for (final uri in opened) {
          expect(uri.path, path);
          expect(uri.queryParameters, {'version': version});
        }
        opened.clear();
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'EXE, APK, MSIX и Store открываются независимо на узком экране',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final opened = <Uri>[];
      var includeMsix = true;
      await _show(
        tester,
        () async => InstallerDownloads(
          windows: '6.10.5',
          android: '6.9.4',
          msix: includeMsix ? '6.10.3' : null,
        ),
        opened,
        storeId: '9TEST1234567',
      );
      expect(find.textContaining('доверенная подпись'), findsNWidgets(2));
      expect(find.text('Версия 6.10.5 · .exe'), findsNWidgets(2));
      expect(find.text('Версия 6.9.4 · .apk'), findsNWidgets(2));
      expect(find.text('Версия 6.10.3 · .msix'), findsOneWidget);
      final store = find.text('Microsoft Store');
      expect(store, findsNWidgets(2));
      for (final (button, target) in [
        (find.byKey(_windows), 'windows/latest?version=6.10.5'),
        (find.byKey(_android), 'android/latest?version=6.9.4'),
        (find.byKey(_msix), 'msix/latest?version=6.10.3'),
        (find.text('Скачать для Windows (MSIX)'), 'msix/latest?version=6.10.3'),
        (store.first, 'apps.microsoft.com/detail/9TEST1234567'),
        (store.last, 'apps.microsoft.com/detail/9TEST1234567'),
      ]) {
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        if (target.startsWith('android/')) await _approveApk(tester);
        expect(opened.single.toString(), endsWith(target));
        opened.clear();
      }
      includeMsix = false;
      ProviderScope.containerOf(
        tester.element(find.byKey(_windows)),
        listen: false,
      ).invalidate(installerDownloadsProvider);
      await tester.pumpAndSettle();
      expect(find.byKey(_msix), findsNothing);
      expect(find.textContaining('6.10.3'), findsNothing);
      expect(find.textContaining('доверенная подпись'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Вход и поддержка открывают Store, Android скачивается по версии', (tester) async {
    final opened = <Uri>[];
    await _show(tester, () async => _versions, opened, storeId: '9TEST1234567');
    expect(find.text('Microsoft Store'), findsNWidgets(2));
    expect(find.textContaining('.exe'), findsNothing);
    expect(find.textContaining('6.10.5'), findsNothing);
    await tester.tap(find.byKey(_windows));
    await tester.tap(find.text('Скачать для Windows'));
    await tester.tap(find.byKey(_android));
    await _approveApk(tester);
    final store = Uri.parse('https://apps.microsoft.com/detail/9TEST1234567');
    expect(opened, [store, store, opened.last]);
    expect(opened.last.path, '/api/v1/downloads/android/latest');
    expect(opened.last.queryParameters, {'version': '6.9.4'});
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Во время проверки и при отсутствии файла нельзя открыть загрузку',
    (tester) async {
      final data = Completer<InstallerDownloads>();
      final opened = <Uri>[];
      await _show(tester, () => data.future, opened);
      expect(find.textContaining('Проверяем версию…'), findsNWidgets(4));
      await tester.tap(find.byKey(_windows));
      await tester.tap(find.text('Скачать для Android'));
      expect(opened, isEmpty);
      data.complete(const InstallerDownloads(windows: '6.10.5', android: null));
      await tester.pumpAndSettle();
      expect(find.textContaining('Пока недоступно'), findsNWidgets(2));
      await tester.tap(find.byKey(_android));
      await tester.tap(find.text('Скачать для Android'));
      expect(opened, isEmpty);
      await tester.tap(find.byKey(_windows));
      expect(opened.single.queryParameters['version'], '6.10.5');
    },
  );

  testWidgets(
    'Сбой проверки оставляет прежние ссылки, повтор возвращает версии',
    (tester) async {
      final opened = <Uri>[];
      var attempts = 0;
      await _show(tester, () async {
        if (++attempts == 1) throw const FormatException();
        return _versions;
      }, opened);
      expect(find.textContaining('Версия неизвестна'), findsNWidgets(4));
      await tester.tap(find.byKey(_android));
      await _approveApk(tester);
      await tester.tap(find.text('Скачать для Windows'));
      expect(opened.map((uri) => uri.path), [
        '/api/v1/downloads/android/latest',
        '/api/v1/downloads/windows/latest',
      ]);
      expect(opened.every((uri) => !uri.hasQuery), isTrue);
      await tester.tap(find.text('Проверить версии ещё раз').first);
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.textContaining('Версия 6.10.5'), findsNWidgets(2));
      expect(find.textContaining('Версия 6.9.4'), findsNWidgets(2));
    },
  );

  if (kIsWeb) {
    testWidgets(
      'На страницах входа и поддержки версии файлов отделены от версии сайта',
      (tester) async {
        await _openLogin(tester, _versions);
        expect(find.text('Версия 6.10.5'), findsOneWidget);
        expect(find.text('Версия 6.9.4'), findsOneWidget);
        expect(find.byType(NativeUpdatePanel), findsNothing);
        await _openSupport(tester);
        expect(
          find.textContaining('Версия сайта ${AppLegalConfig.appVersion}'),
          findsOneWidget,
        );
        expect(find.text('Версия 6.10.5 · .exe'), findsOneWidget);
        expect(find.text('Версия 6.9.4 · .apk'), findsOneWidget);
        expect(find.byType(NativeUpdatePanel), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  } else {
    testWidgets(
      'Вход и поддержка предлагают обновление только для текущей платформы',
      (tester) async {
        final artifact = (size: 1048576, sha256: 'a' * 64);
        await _openLogin(
          tester,
          InstallerDownloads(
            windows: '1999.0.0',
            android: '1998.3.4',
            windowsArtifact: artifact,
            androidArtifact: artifact,
          ),
        );
        final version = defaultTargetPlatform == TargetPlatform.windows
            ? '1999.0.0'
            : '1998.3.4';
        void expectUpdate() {
          expect(find.byType(LoginInstallerButtons), findsNothing);
          expect(find.byType(SupportInstallerDownloads), findsNothing);
          expect(
            find.textContaining('Доступна версия $version'),
            findsOneWidget,
          );
          expect(find.text('Обновить сейчас'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }

        expectUpdate();
        await _openSupport(tester);
        expectUpdate();
      },
      variant: TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.android,
        TargetPlatform.windows,
      }),
    );
  }
}
