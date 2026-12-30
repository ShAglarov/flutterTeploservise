import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/qr_payments/sber_connection_screen.dart';
import 'package:teploservice_flutter/screens/qr_payments/qr_guidance.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/sber_connection_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

class _Grants extends PermissionStateNotifier {
  _Grants(this.admin);
  final bool admin;
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    isAdmin: admin,
    permissions: const {
      PermissionKey.accountCreate: true,
      PermissionKey.qrPaymentsReconcile: true,
    },
  );
  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

class _Api implements SberConnectionService {
  String state = 'disconnected';
  int reads = 0, writes = 0, removals = 0;
  bool invalid = false;
  bool activeWithFailure = false;
  SberConnectionStatus get current => SberConnectionStatus(
    state: state,
    message: state == 'error' ? 'Проверьте сертификат.' : '',
    organizationName: 'ООО «Учебный дом»',
    accountLast4: '1234',
    revision: 'v1',
    organizationId: 7,
    connected: activeWithFailure || state == 'connected',
    canConnect: const ['connected', 'disconnected', 'error'].contains(state),
    canDisconnect: state == 'connected',
    lastSync: state == 'connected' ? DateTime(2026, 12, 30, 12, 5) : null,
    certExpires: state == 'connected' ? DateTime(2027, 12, 30) : null,
  );
  @override
  Future<SberConnectionStatus> status() async {
    reads++;
    if (invalid) throw Exception('private response');
    return current;
  }

  @override
  Future<SberConnectionStatus> connect({
    required SberConnectionStatus current,
    required String clientId,
    required String clientSecret,
    required String refreshToken,
    required Uint8List certificate,
    required String password,
  }) async {
    expect(
      [clientId, clientSecret, refreshToken, password],
      ['id', 'secret', 'token', ' pw '],
    );
    expect(certificate, [1, 2, 3]);
    expect(current.organizationId, 7);
    writes++;
    state = 'checking';
    return this.current;
  }

  @override
  Future<SberConnectionStatus> disconnect(SberConnectionStatus current) async {
    removals++;
    state = 'disconnected';
    return this.current;
  }
}

Widget _app(
  _Api api, {
  OrganizationFunction mode = OrganizationFunction.rso,
  bool admin = true,
  bool offline = false,
  double scale = 1,
  Widget? home,
  PlatformFile? file,
}) => ProviderScope(
  overrides: [
    isOfflineProvider.overrideWithValue(offline),
    permissionStateProvider.overrideWith(() => _Grants(admin)),
    currentOrganizationFunctionProvider.overrideWithBuild((_, _) => mode),
    sberConnectionProvider.overrideWithValue(api),
    sberCertificatePickerProvider.overrideWithValue(
      () async =>
          file ??
          PlatformFile(
            name: 'confidential.p12',
            size: 3,
            bytes: Uint8List.fromList([1, 2, 3]),
          ),
    ),
  ],
  child: MaterialApp(
    theme: AppTheme.darkTheme,
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: home ?? const SberConnectionScreen(),
    ),
  ),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Из отключённого QR в настройки могут перейти только администраторы',
    (tester) async {
      final bank = _Api();
      var returns = 0;
      final entry = Scaffold(
        body: SingleChildScrollView(
          child: QrBankNotice(onSettingsClosed: () => returns++),
        ),
      );
      await tester.pumpWidget(_app(bank, home: entry));
      await _tap(tester, find.text('Подключить СберБизнес'));
      expect(find.text('Client ID'), findsOneWidget);
      expect(bank.reads, 1);
      expect(bank.writes, 0);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(returns, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(bank, home: entry, admin: false));
      expect(find.text('Подключить СберБизнес'), findsNothing);
      expect(bank.reads, 1);
    },
  );

  testWidgets(
    'Only a confirmed form is sent, checked then disconnected at 320px',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final bank = _Api();
      await tester.pumpWidget(_app(bank, scale: 1.35));
      await tester.pumpAndSettle();
      expect(find.textContaining('•••• 1234'), findsOneWidget);
      final fields = tester.widgetList<TextField>(find.byType(TextField));
      expect(fields, hasLength(4));
      expect(
        fields.every(
          (f) =>
              f.obscureText && !f.enableSuggestions && f.autofillHints == null,
        ),
        isTrue,
      );
      await _tap(tester, find.textContaining('Где взять данные'));
      expect(find.textContaining('GET_STATEMENT_ACCOUNT'), findsOneWidget);
      expect(
        find.textContaining('Сохраните права администратора'),
        findsOneWidget,
      );
      expect(find.textContaining('Банк и сверка'), findsNothing);
      await _tap(tester, find.textContaining('Где взять данные'));
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Подключить'),
            )
            .onPressed,
        isNull,
      );
      await _tap(tester, find.text('Выбрать файл .p12'));
      expect(find.textContaining('confidential'), findsNothing);
      for (final (label, value) in [
        ('Client ID', 'id'),
        ('Client Secret', 'secret'),
        ('Refresh Token', 'token'),
        ('Пароль файла .p12', ' pw '),
      ]) {
        await tester.enterText(find.byKey(ValueKey(label)), value);
      }
      await _tap(tester, find.byType(Checkbox));
      expect(bank.writes, 0);
      await _tap(tester, find.text('Подключить'));
      expect(bank.writes, 1);
      expect(find.text('Проверяем доступ'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      bank.state = 'connected';
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(bank.reads, 2);
      expect(find.text('Выписка подключена'), findsOneWidget);
      expect(find.textContaining('Последняя сверка'), findsOneWidget);
      expect(find.textContaining('У Client Secret ограничен'), findsOneWidget);
      await _tap(tester, find.text('Заменить ключи'));
      expect(
        tester
            .widgetList<TextField>(find.byType(TextField))
            .every((f) => f.controller!.text.isEmpty),
        isTrue,
      );
      await _tap(tester, find.text('Отменить замену'));
      await _tap(tester, find.text('Отключить выписку'));
      await _tap(tester, find.text('Отмена'));
      expect(bank.removals, 0);
      await _tap(tester, find.text('Отключить выписку'));
      await _tap(tester, find.text('Отключить'));
      expect(bank.removals, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Overlong certificate streams are rejected and removal of rights destroys the form',
    (tester) async {
      final bank = _Api();
      await tester.pumpWidget(
        _app(
          bank,
          file: PlatformFile(
            name: 'fake.p12',
            size: 1,
            readStream: Stream.fromIterable([
              Uint8List(4),
              Uint8List(sberCertificateLimit),
            ]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Выбрать файл .p12'));
      expect(find.textContaining('до 128 КБ'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('Client Secret')),
        'erase',
      );
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(SberConnectionScreen)),
      );
      (scope.read(permissionStateProvider.notifier) as _Grants).revoke();
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(bank.writes, 0);
    },
  );

  for (final mode in [OrganizationFunction.uk, OrganizationFunction.both]) {
    testWidgets('Show accounting steps for ${mode.name}', (tester) async {
      await tester.pumpWidget(_app(_Api(), mode: mode));
      await tester.pumpAndSettle();
      await _tap(tester, find.textContaining('Где взять данные'));
      expect(find.textContaining('Банк и сверка'), findsOneWidget);
    });
  }

  testWidgets('No issuing advice during a failed bank sync', (tester) async {
    final bank = _Api()
      ..state = 'error'
      ..activeWithFailure = true;
    await tester.pumpWidget(_app(bank));
    await tester.pumpAndSettle();
    expect(find.text('Проверьте сертификат.'), findsOneWidget);
    expect(find.textContaining('Откройте последний'), findsNothing);
    expect(find.text('Заменить ключи'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  for (final (admin, offline) in [(false, false), (true, true)]) {
    testWidgets('Blocked before request for admin=$admin offline=$offline', (
      tester,
    ) async {
      final bank = _Api();
      await tester.pumpWidget(_app(bank, admin: admin, offline: offline));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(bank.reads, 0);
    });
  }

  testWidgets(
    'No credential prompt on unavailable server, unsafe errors never shown',
    (tester) async {
      final bank = _Api()..invalid = true;
      await tester.pumpWidget(_app(bank));
      await tester.pumpAndSettle();
      expect(find.textContaining('private'), findsNothing);
      bank
        ..invalid = false
        ..state = 'unavailable';
      await _tap(tester, find.text('Обновить статус'));
      expect(find.text('Сервис недоступен'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      bank.state = 'error';
      await _tap(tester, find.text('Обновить статус'));
      expect(find.text('Проверьте сертификат.'), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(4));
    },
  );
}
