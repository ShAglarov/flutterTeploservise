import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/widgets/whatsapp_director_settings.dart';

const _admin = PermissionSnapshot(
  isAdmin: true,
  isLoaded: true,
  permissions: {
    PermissionKey.announcementRead: true,
    PermissionKey.announcementCreate: true,
  },
);

class _Rights extends PermissionStateNotifier {
  _Rights(this.initial);
  final PermissionSnapshot initial;
  @override
  PermissionSnapshot build() => initial;
}

class _Api implements HttpClientAdapter {
  String? phone;
  bool badResponse = false;
  final requests = <RequestOptions>[];
  Iterable<RequestOptions> get writes =>
      requests.where((r) => r.method == 'PATCH');

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    var status = 200;
    if (options.method == 'PATCH') {
      if (options.data['expected_phone'] != phone) {
        status = 409;
      } else {
        phone = options.data['phone'] as String?;
      }
    }
    return ResponseBody.fromString(
      jsonEncode(badResponse ? {} : {'phone': phone}),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  final open = find.byKey(const Key('wa_director_settings'));
  final field = find.byKey(const Key('wa_director_phone'));
  final submit = find.byKey(const Key('wa_director_submit'));

  Future<_Api> mount(
    WidgetTester tester, {
    PermissionSnapshot rights = _admin,
    bool offline = false,
  }) async {
    final api = _Api();
    final dio = Dio(BaseOptions(baseUrl: 'https://test.local/api/v1'))
      ..httpClientAdapter = api;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          permissionStateProvider.overrideWith(() => _Rights(rights)),
          isOfflineProvider.overrideWithValue(offline),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: WhatsappDirectorSettings(
              sessionGeneration: TenantService.sessionGeneration,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.requests, isEmpty);
    return api;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Добавление и удаление требуют подтверждения, кэш не используется',
    (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = await mount(tester);
      await tap(tester, open);
      expect(api.requests.single.method, 'GET');
      expect(find.text('Убрать номер'), findsNothing);
      for (final invalid in [
        '+7 999',
        '+7999000000',
        '+74950000000',
        '+19990000000',
        '899900000000',
      ]) {
        await tester.enterText(field, invalid);
        await tap(tester, submit);
        expect(find.textContaining('Укажите полный номер'), findsOneWidget);
      }
      await tester.enterText(field, '8 (999) 000-00-01');
      await tap(tester, submit);
      expect(find.text('+7 (999) 000-00-01'), findsOneWidget);
      expect(
        find.textContaining('данные обратившегося, адрес и переписка'),
        findsOneWidget,
      );
      expect(find.textContaining('номер АДС из реквизитов'), findsOneWidget);
      await tap(tester, find.text('Назад'));
      expect(api.writes, isEmpty);
      await tap(tester, submit);
      await tap(tester, submit);
      expect(api.writes.single.data, {
        'phone': '+79990000001',
        'expected_phone': null,
      });
      expect(find.textContaining('000-00-01'), findsNothing);
      await tap(tester, open);
      expect(
        tester.widget<TextField>(field).controller!.text,
        '+7 (999) 000-00-01',
      );
      await tap(tester, find.text('Убрать номер'));
      expect(api.writes, hasLength(1));
      expect(find.text('Отключить'), findsOneWidget);
      await tap(tester, submit);
      expect(api.writes.last.data, {
        'phone': null,
        'expected_phone': '+79990000001',
      });
      expect(api.requests.map((r) => r.method), [
        'GET',
        'PATCH',
        'GET',
        'PATCH',
      ]);
      for (final r in api.requests) {
        expect(r.path, '/whatsapp/bot/director');
        expect(r.headers['Cache-Control'], 'no-store');
        for (final key in [
          offlineBypassExtraKey,
          offlineNoStoreExtraKey,
          offlineSkipFallbackExtraKey,
          retrySkipExtraKey,
          httpOnlyExtraKey,
        ]) {
          expect(r.extra[key], isTrue);
        }
      }
    },
  );

  testWidgets('409 исключает перезапись чужого номера без повторной проверки', (
    tester,
  ) async {
    final api = await mount(tester);
    api.phone = '+79990000001';
    await tap(tester, open);
    await tester.enterText(field, '9990000002');
    await tap(tester, submit);
    api.phone = '+79990000003';
    await tap(tester, submit);
    expect(api.writes.single.data, {
      'phone': '+79990000002',
      'expected_phone': '+79990000001',
    });
    expect(find.textContaining('Номер уже изменён'), findsOneWidget);
    expect(submit, findsNothing);
    await tap(tester, find.text('Обновить'));
    expect(
      tester.widget<TextField>(field).controller!.text,
      '+7 (999) 000-00-03',
    );
    await tester.enterText(field, '+79990000002');
    await tap(tester, submit);
    await tap(tester, submit);
    expect(api.writes.last.data, {
      'phone': '+79990000002',
      'expected_phone': '+79990000003',
    });
    expect(api.phone, '+79990000002');
  });

  testWidgets('Отсутствующее поле phone не считается пустым номером', (
    tester,
  ) async {
    final api = await mount(tester);
    api.badResponse = true;
    await tap(tester, open);
    expect(find.textContaining('Не удалось загрузить номер'), findsOneWidget);
    expect(submit, findsNothing);
    expect(api.writes, isEmpty);
  });

  testWidgets('Смена организации скрывает номер и блокирует сохранение', (
    tester,
  ) async {
    final api = await mount(tester);
    api.phone = '+79990000001';
    await tap(tester, open);
    final container = ProviderScope.containerOf(tester.element(open));
    container.read(currentOrganizationProvider.notifier).set(42);
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(submit, findsNothing);
    expect(find.textContaining('000-00-01'), findsNothing);
    expect(api.requests, hasLength(1));
  });

  for (final (label, rights) in [
    ('оператор', _admin.copyWith(isAdmin: false)),
    (
      'без чтения',
      _admin.copyWith(permissions: {PermissionKey.announcementCreate: true}),
    ),
    (
      'без записи',
      _admin.copyWith(permissions: {PermissionKey.announcementRead: true}),
    ),
  ]) {
    testWidgets('Настройки директора скрыты · $label', (tester) async {
      await mount(tester, rights: rights);
      expect(open, findsNothing);
    });
  }

  testWidgets('Офлайн номер директора недоступен', (tester) async {
    await mount(tester, offline: true);
    expect(tester.widget<TextButton>(open).onPressed, isNull);
  });
}
