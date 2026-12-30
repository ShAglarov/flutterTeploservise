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
  int renewals = 0;
  bool? autoSecret;
  bool? sentConsent;
  bool canUpdateCertificate = true;
  DateTime? certExpires;
  String mode = 'manual';
  String notice = '';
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
    certExpires: state == 'connected'
        ? (certExpires ?? DateTime(2027, 12, 30))
        : null,
    autoSecret: autoSecret,
    secretMode: mode,
    canUpdateCertificate: autoSecret != null && canUpdateCertificate,
    lastCheck: state == 'connected' ? DateTime(2026, 12, 30, 12, 3) : null,
    nextRotation: mode == 'rotating' ? DateTime(2027, 1, 21, 12, 3) : null,
    attention: notice.isNotEmpty,
    notice: notice,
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
    required bool autoSecret,
  }) async {
    sentConsent = autoSecret;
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
  Future<bool> checkReminder(Object? ticket) async => false;

  @override
  Future<SberConnectionStatus> replaceCertificate({
    required SberConnectionStatus current,
    required Uint8List certificate,
    required String password,
  }) async {
    expect(current.canReplaceCertificate, isTrue);
    expect(certificate, [1, 2, 3]);
    expect(password, 'empty');
    renewals++;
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
    currentOrganizationProvider.overrideWithBuild((_, _) => 7),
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
    'Пошаговая инструкция сохраняет ввод на узком экране и не отправляет ключи',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final bank = _Api();
      await tester.pumpWidget(
        _app(bank, mode: OrganizationFunction.uk, scale: 1.65),
      );
      await tester.pumpAndSettle();
      final client = find.byType(TextField).first;
      await tester.enterText(client, 'demo-id');
      await tester.pumpAndSettle();
      await _tap(tester, find.textContaining('Где взять данные'));
      const hints = [
        'Интеграция учётных систем',
        'Исправить ошибки',
        'Промышленный сервис',
        'Выпустить сертификат',
        'Изменить client_secret',
        'Подтвердить СМС-кодом',
        'начала дня по Москве',
        'Сверка переводов по QR',
        'Ошибка защищённого соединения',
        'Документ о начале учёта',
      ];
      for (final (i, hint) in hints.indexed) {
        final item = find.byKey(ValueKey('sber_guide_step_${i + 1}'));
        final header = find
            .descendant(of: item, matching: find.byType(Text))
            .first;
        await _tap(tester, header);
        expect(find.textContaining(hint), findsOneWidget);
        await _tap(tester, header);
        expect(tester.takeException(), isNull);
      }
      await _tap(tester, find.textContaining('Где взять данные'));
      expect(tester.widget<TextField>(client).controller!.text, 'demo-id');
      expect(bank.writes, 0);
      expect(bank.reads, 1);
    },
  );

  testWidgets(
    'При подключённой выписке инструкция доступна без замены ключей',
    (tester) async {
      final bank = _Api()..state = 'connected';
      await tester.pumpWidget(_app(bank));
      await tester.pumpAndSettle();
      await _tap(tester, find.textContaining('Где взять данные'));
      expect(find.textContaining('GET_STATEMENT_ACCOUNT'), findsOneWidget);
      expect(find.textContaining('Банк и сверка'), findsNothing);
      expect(find.byKey(const ValueKey('sber_guide_step_10')), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(bank.writes, 0);
    },
  );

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
      expect(find.textContaining('Ручное обновление'), findsOneWidget);
      expect(find.text('Обновить сертификат'), findsNothing);
      expect(bank.sentConsent, isFalse);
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

  for (final consent in [true, false]) {
    testWidgets('Separate opt-in for changing the bank secret ($consent)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final bank = _Api()..autoSecret = false;
      await tester.pumpWidget(_app(bank, scale: 1.35));
      await tester.pumpAndSettle();
      expect(find.textContaining('отдельный Client ID'), findsOneWidget);
      expect(
        find.textContaining('другие программы могут потерять'),
        findsOneWidget,
      );
      const option = ValueKey('sber_auto_secret');
      final toggle = find.byKey(option);
      final box = find.descendant(of: toggle, matching: find.byType(Checkbox));
      expect(tester.widget<CheckboxListTile>(toggle).value, isFalse);
      await _tap(tester, box);
      expect(tester.widget<CheckboxListTile>(toggle).value, isTrue);
      await _tap(tester, find.text('Выбрать файл .p12'));
      for (final (label, value) in [
        ('Client ID', 'id'),
        ('Client Secret', 'secret'),
        ('Refresh Token', 'token'),
        ('Пароль файла .p12', ' pw '),
      ]) {
        await tester.enterText(find.byKey(ValueKey(label)), value);
      }
      // Changing the client must also reset the explicit consent.
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(toggle).value, isFalse);
      if (consent) await _tap(tester, box);
      expect(bank.writes, 0);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Подключить'),
            )
            .onPressed,
        isNull,
      );
      await _tap(tester, find.byType(Checkbox).last);
      await _tap(tester, find.text('Подключить'));
      expect(bank.writes, 1);
      expect(bank.sentConsent, consent);
      expect(find.byType(TextField), findsNothing);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Certificate replacement keeps keys and mode, requires consent', (
    tester,
  ) async {
    final bank = _Api()
      ..state = 'connected'
      ..autoSecret = true
      ..mode = 'rotating'
      ..notice = 'До окончания срока сертификата осталось не более 14 дней.'
      ..certExpires = DateTime.now().add(const Duration(days: 11));
    await tester.pumpWidget(_app(bank));
    await tester.pumpAndSettle();
    expect(find.text(bank.notice), findsOneWidget);
    expect(find.textContaining('Следующая замена'), findsOneWidget);
    expect(find.textContaining('Последняя проверка'), findsOneWidget);
    expect(find.textContaining('Откройте последний'), findsNothing);
    await _tap(tester, find.text('Обновить сертификат'));
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Client ID'), findsNothing);
    expect(find.byKey(const ValueKey('sber_auto_secret')), findsNothing);
    await _tap(tester, find.text('Выбрать файл .p12'));
    await tester.enterText(
      find.byKey(const ValueKey('Пароль файла .p12')),
      'empty',
    );
    final update = find.text('Проверить и обновить сертификат');
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(
              FilledButton,
              'Проверить и обновить сертификат',
            ),
          )
          .onPressed,
      isNull,
    );
    await _tap(tester, find.byType(Checkbox));
    await _tap(tester, update);
    expect(bank.renewals, 1);
    expect(bank.writes, 0);
    expect(find.text('Проверяем доступ'), findsOneWidget);
    bank
      ..state = 'connected'
      ..notice = ''
      ..certExpires = DateTime.now().add(const Duration(days: 365));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.textContaining('30, 14 и 3 дня'), findsOneWidget);
    expect(find.textContaining('Следующая замена'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Older credentials require replacement, no silent upgrade', (
    tester,
  ) async {
    final bank = _Api()
      ..state = 'connected'
      ..autoSecret = false
      ..canUpdateCertificate = false;
    await tester.pumpWidget(_app(bank));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Чтобы включить автообновление'),
      findsOneWidget,
    );
    expect(find.text('Обновить сертификат'), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
    await _tap(tester, find.text('Заменить ключи'));
    expect(find.byKey(const ValueKey('sber_auto_secret')), findsOneWidget);
    await _tap(tester, find.text('Отменить замену'));
    for (final (mode, expected) in [
      ('pending', 'Настраиваем обновление'),
      ('permanent', 'Бессрочный Client Secret'),
      ('attention', 'Проверьте Client Secret'),
    ]) {
      bank
        ..mode = mode
        ..autoSecret = true;
      await _tap(tester, find.text('Обновить статус'));
      expect(find.textContaining(expected), findsOneWidget);
    }
    expect(bank.writes, 0);
  });

  testWidgets('Pending checks stop after 15s and leave editing alone', (
    tester,
  ) async {
    final bank = _Api()
      ..state = 'connected'
      ..autoSecret = true
      ..mode = 'pending';
    await tester.pumpWidget(_app(bank));
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }
    expect(bank.reads, 4);
    await _tap(tester, find.text('Обновить статус'));
    await _tap(tester, find.text('Обновить сертификат'));
    await tester.pump(const Duration(seconds: 5));
    expect(bank.reads, 5);
    expect(find.text('Новый сертификат'), findsOneWidget);
    expect(bank.writes, 0);
  });

  testWidgets(
    'Settings show a scoped, actionable warning and refresh after return',
    (tester) async {
      final bank = _Api()
        ..state = 'connected'
        ..autoSecret = true
        ..mode = 'permanent'
        ..notice = 'Перевыпустите сертификат.';
      const home = Scaffold(body: SberSettingsNotice());
      for (final (admin, offline) in [(false, false), (true, true)]) {
        await tester.pumpWidget(
          _app(bank, home: home, admin: admin, offline: offline),
        );
        await tester.pumpAndSettle();
        expect(bank.reads, 0);
        expect(find.text(bank.notice), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
      await tester.pumpWidget(_app(bank, home: home));
      await tester.pumpAndSettle();
      expect(find.text(bank.notice), findsOneWidget);
      await _tap(tester, find.text(bank.notice));
      expect(find.text('Выписка подключена'), findsOneWidget);
      bank.notice = '';
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Перевыпустите сертификат.'), findsNothing);
      expect(bank.writes, 0);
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
      await _tap(
        tester,
        find.textContaining('Отразить поступление в журнале УК'),
      );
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
      if (admin && offline) {
        await _tap(tester, find.textContaining('Где взять данные'));
        await _tap(tester, find.textContaining('Получить Refresh Token'));
        expect(find.textContaining('Мои ключи'), findsWidgets);
      } else {
        expect(find.byKey(const ValueKey('sber_setup_guide')), findsNothing);
      }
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
