import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/address_compare_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';

import 'offline/fake_adapter.dart';

const _path = '/api/v1/address-matcher/sessions/demo';
const _next = 'К назначениям УК';
const _registry = '/api/v1/management-registry';

class _MemoryStore extends SecureStorageService {
  @override
  Future<AddressMatcherApiCredentials> getAddressMatcherCredentials() async =>
      const AddressMatcherApiCredentials();

  @override
  Future<bool> getAiDataConsent(String provider) async => false;
}

class _Access extends PermissionStateNotifier {
  final bool edit;
  _Access(this.edit);

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.managementCompanyRead: true,
      PermissionKey.savedLocationRead: true,
      PermissionKey.savedLocationUpdate: edit,
    },
  );

  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

class _Flow {
  final api = FakeAdapter();
  final result = Completer<bool?>();
  bool failed = false, saved = false;
  Map<String, dynamic> get row => {
    'row_index': 1,
    'raw_address': 'Учебная ул., 17',
    'effective_status': saved ? 'SKIPPED' : 'DISPUTED',
    'computed_status': 'DISPUTED',
    'updated_at': '2026-12-10T12:15:00Z',
  };

  Future<void> start(
    WidgetTester t, {
    bool enabled = true,
    bool history = false,
    bool recent = false,
    bool edit = true,
    double width = 1280,
    Completer<void>? wait,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, width < 500 ? 620 : 1000);
    addTearDown(t.view.reset);
    const session = {
      'session_id': 'demo',
      'status': 'completed',
      'source_meta': {'management_registry': 2},
      'stats': {'total': 1, 'disputed_remaining': 1},
    };
    if (recent) {
      const root = '/api/v1/address-matcher';
      for (final route in [
        '/templates',
        '/rules',
        '/llm/status',
        '/server-db/preview',
      ]) {
        api.on('GET', '$root$route', (_) => const FakeReply(200, {}));
      }
      api
        ..on(
          'GET',
          '$root/sessions',
          (_) => const FakeReply(200, {
            'sessions': [session],
          }),
        )
        ..on(
          'GET',
          '$_registry/imports/for-comparison',
          (_) =>
              enabled ? const FakeReply(200, {'id': 42}) : const FakeReply(404),
        )
        ..on(
          'GET',
          '$_registry/me',
          (_) => const FakeReply(200, {
            'can_write': true,
            'actions': ['gji'],
            'version': 1,
          }),
        )
        ..on(
          'GET',
          '$_registry/version',
          (_) => const FakeReply(200, {'revision': 3}),
        )
        ..on(
          'GET',
          '$_registry/imports/42/preview',
          (_) => const FakeReply(200, {
            'id': 42,
            'status': 'addresses',
            'source': 'gji',
            'revision': 3,
            'filename': 'Сверка.xlsx',
            'address_check': {'session_id': 'demo', 'ready': false},
          }),
        );
    }
    api
      ..on('GET', '$_path/status', (_) => const FakeReply(200, session))
      ..on(
        'GET',
        '$_path/rows',
        (_) => FakeReply(200, {
          'total': saved ? 0 : 1,
          'items': [if (!saved) row],
        }),
      )
      ..on('PATCH', '$_path/rows/1', (r) {
        if (failed) {
          return const FakeReply(422, {'detail': 'Сохранение отклонено'});
        }
        saved = true;
        return FakeReply(200, {
          'item': row,
          'stats': {'total': 1, 'skipped': 1},
        });
      });
    final dio = fakeDio(api)..transformer = SyncTransformer();
    if (wait != null) {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            if (options.method == 'PATCH') await wait.future;
            handler.next(options);
          },
        ),
      );
    }
    addTearDown(dio.close);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          secureStorageServiceProvider.overrideWithValue(_MemoryStore()),
          isOfflineProvider.overrideWithValue(false),
          permissionStateProvider.overrideWith(() => _Access(edit)),
        ],
        child: const MaterialApp(home: Scaffold(body: Text('Загрузка'))),
      ),
    );
    Navigator.of(t.element(find.text('Загрузка')))
        .push<bool>(
          MaterialPageRoute(
            builder: (_) => recent
                ? const AddressCompareScreen()
                : AddressCompareScreen(
                    initialSessionId: 'demo',
                    registryComparison: true,
                    fromHistory: history,
                    canProceedToRegistry: enabled,
                  ),
          ),
        )
        .then(result.complete);
    await t.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester t, String label) async {
  final button = find.text(label);
  await t.ensureVisible(button);
  await t.pumpAndSettle();
  await t.tap(button);
  await t.pumpAndSettle();
}

void main() {
  for (final active in [true, false]) {
    testWidgets(
      'Недавние проверки открывают исходную загрузку только при действующей связи · $active',
      (t) async {
        final flow = _Flow();
        await flow.start(
          t,
          recent: true,
          enabled: active,
          width: active ? 1280 : 320,
        );
        expect(find.text(_next), findsNothing);
        await t.scrollUntilVisible(
          find.text('Реестр УК'),
          220,
          scrollable: find.byType(Scrollable).first,
        );
        await _tap(t, 'Реестр УК');
        expect(
          flow.api.requests
              .singleWhere(
                (r) => r.uri.path == '$_registry/imports/for-comparison',
              )
              .queryParameters,
          {'session_id': 'demo'},
        );
        expect(find.text('К списку сверок'), findsOneWidget);
        if (active) {
          await _tap(t, _next);
          expect(find.text('Сверка.xlsx'), findsOneWidget);
          expect(flow.api.calls, contains('GET $_registry/imports/42/preview'));
        } else {
          expect(find.text(_next), findsNothing);
          await _tap(t, 'К списку сверок');
          expect(
            flow.api.calls,
            isNot(contains('GET $_registry/imports/42/preview')),
          );
        }
        expect(flow.api.requests.every((r) => r.method == 'GET'), isTrue);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Переход с телефона оставляет спорные адреса без привязки и публикации',
    (t) async {
      final flow = _Flow();
      await flow.start(t, width: 320, edit: false);
      expect(
        find.textContaining(
          'До публикации или завершения проверки новый выбор остаётся черновиком.',
        ),
        findsOneWidget,
      );
      expect(find.text(_next).hitTestable(), findsOneWidget);
      await _tap(t, _next);
      expect(await flow.result.future, isTrue);
      expect(flow.api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    },
  );

  for (final history in [true, false]) {
    testWidgets(
      'Без активной загрузки нет перехода к назначениям · история $history',
      (t) async {
        final flow = _Flow();
        await flow.start(t, history: history, enabled: false);
        expect(find.text(_next), findsNothing);
        await _tap(t, history ? 'К списку сверок' : 'Вернуться в реестр');
        expect(await flow.result.future, isNull);
      },
    );
  }

  testWidgets('Обычный выход и отзыв права просмотра не подтверждают сверку', (
    t,
  ) async {
    final flow = _Flow();
    await flow.start(t);
    final button = find.widgetWithText(FilledButton, _next);
    expect(t.widget<FilledButton>(button).enabled, isTrue);
    final scope = ProviderScope.containerOf(
      t.element(find.byType(AddressCompareScreen)),
    );
    (scope.read(permissionStateProvider.notifier) as _Access).revoke();
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(button).enabled, isFalse);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(await flow.result.future, isNull);
  });

  testWidgets(
    'Сверка ждёт сохранения, при ошибке остаётся открытой до исправления',
    (t) async {
      final flow = _Flow()..failed = true;
      final wait = Completer<void>();
      await flow.start(t, wait: wait);
      final button = find.widgetWithText(FilledButton, _next);
      await _tap(t, 'Карточки');
      await t.ensureVisible(find.text('Пропустить'));
      await t.pumpAndSettle();
      await t.tap(find.text('Пропустить'));
      await t.pump();
      expect(t.widget<FilledButton>(button).enabled, isFalse);
      expect(flow.result.isCompleted, isFalse);
      wait.complete();
      await t.pumpAndSettle();
      await _tap(t, 'Понятно');
      expect(t.widget<FilledButton>(button).enabled, isFalse);
      flow.failed = false;
      await _tap(t, 'Пропустить');
      expect(flow.saved, isTrue);
      await _tap(t, _next);
      expect(await flow.result.future, isTrue);
      final writes = flow.api.requests.where((r) => r.method != 'GET');
      expect(writes, hasLength(2));
      expect(
        writes.every(
          (r) => r.method == 'PATCH' && r.data['action'] == 'SKIPPED',
        ),
        isTrue,
      );
    },
  );

  testWidgets('Редактор предупреждает о черновике без скрытых записей', (
    t,
  ) async {
    final flow = _Flow();
    await flow.start(t);
    final edit = find.byTooltip('Редактировать');
    await t.ensureVisible(edit);
    await t.tap(edit);
    await t.pumpAndSettle();
    final input = find.widgetWithText(TextField, 'Итоговый адрес для отчёта');
    await t.ensureVisible(input);
    await t.enterText(input, 'Черновик');
    await _tap(t, _next);
    expect(
      find.textContaining('Сохраните адрес или примечание'),
      findsOneWidget,
    );
    expect(flow.result.isCompleted, isFalse);
    expect(flow.api.requests.every((r) => r.method == 'GET'), isTrue);
  });
}
