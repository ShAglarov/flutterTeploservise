import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/backups_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/full_dump_service.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/sync_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';
import 'package:teploservice_flutter/widgets/auto_dismiss_scaffold_messenger.dart';

import 'offline/fake_adapter.dart';

class _Identity extends OfflineIdentityNotifier {
  @override
  OfflineIdentity build() => (org: 1, user: 7, folder: 'a', suffix: '_a');

  void changeServer() => state = (org: 1, user: 7, folder: 'b', suffix: '_b');
}

class _Sync extends Fake implements DataSyncService, SyncService {
  int loads = 0;
  int pulls = 0;
  bool fail = false;
  Completer<void>? wait;

  @override
  Future<void> performSystemReload({
    List<String> scopes = const [],
    int? organizationId,
    bool publishEvent = true,
  }) async {
    loads++;
    await wait?.future;
    if (fail) throw StateError('reload');
  }

  @override
  Future<void> incrementalSync() async => pulls++;
}

void main() {
  late FakeAdapter api;
  late _Sync sync;
  late _Identity identity;
  late ValueNotifier<int> target;
  late List<String> applied;
  late bool offline;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await TenantService.setOrganization(1, isSuperadmin: true);
    identity = _Identity();
    target = ValueNotifier(1);
    api = FakeAdapter();
    sync = _Sync();
    applied = [];
    offline = false;
    for (final org in [1, 2]) {
      api.on(
        'GET',
        '/api/v1/backups/$org',
        (_) => FakeReply(200, {
          'organization_id': org,
          'backups': [
            {'backup_id': 'copy-$org', 'total_rows': 12},
          ],
        }),
      );
      api.on('POST', '/api/v1/backups/$org/restore', (request) {
        final id = request.data['backup_id'] as String;
        applied.add(id);
        return FakeReply(200, {
          'backup_id': id,
          'total_inserted': 12,
          'safety_backup_id': 'before-$id',
        });
      });
    }
  });

  tearDown(() async {
    target.dispose();
    await TenantService.setOrganization(null);
  });

  Future<void> open(WidgetTester t, {ThemeData? theme}) async {
    final dio = fakeDio(api)..transformer = SyncTransformer();
    addTearDown(dio.close);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          offlineIdentityProvider.overrideWith(() => identity),
          isOfflineProvider.overrideWith((ref) => offline),
          fullDumpManifestPreviewProvider.overrideWith(
            (ref) async => FullDumpManifestPreview.fromJson({}),
          ),
          dataSyncServiceProvider.overrideWithValue(sync),
          syncServiceProvider.overrideWithValue(sync),
        ],
        child: MaterialApp(
          theme: theme,
          builder: (_, child) => AutoDismissScaffoldMessenger(child: child!),
          home: ValueListenableBuilder<int>(
            valueListenable: target,
            builder: (_, org, _) => BackupsScreen(
              organization: OrganizationResponse(
                id: org,
                name: 'Учебная $org',
                isActive: true,
                usersCount: 2,
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final btn = find.byIcon(Icons.restore_rounded);
    await t.scrollUntilVisible(
      btn,
      140,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(btn);
    await t.pumpAndSettle();
  }

  Future<void> confirm(WidgetTester t) async {
    await t.tap(find.text('Откатить'));
    await t.pumpAndSettle();
  }

  for (final dark in [false, true]) {
    testWidgets(
      '4.09. Отмена после поворота и возврата из фона, тёмная тема $dark',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(320, 568);
        addTearDown(t.view.reset);
        t.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        t.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(accessibleNavigation: true);
        addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
        await open(t, theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme);
        await t.ensureVisible(find.text('Откатить'));
        await t.pumpAndSettle();
        await confirm(t);
        final undo = find.widgetWithText(TextButton, 'Вернуть как было');
        final label = find.text('Вернуть как было');
        for (final size in const [
          Size(320, 568),
          Size(568, 320),
          Size(1120, 780),
        ]) {
          t.view.physicalSize = size;
          await t.pumpAndSettle();
          await t.ensureVisible(undo);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          expect(undo.hitTestable(), findsOneWidget);
          expect(
            Theme.of(t.element(undo)).brightness,
            dark ? Brightness.dark : Brightness.light,
          );
        }

        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await t.pump(const Duration(seconds: 30));
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pumpAndSettle();
        expect(undo.hitTestable(), findsOneWidget);
        bool focused() => Focus.of(t.element(label)).hasFocus;
        for (var i = 0; i < 15 && !focused(); i++) {
          await t.sendKeyEvent(LogicalKeyboardKey.tab);
          await t.pumpAndSettle();
        }
        expect(focused(), isTrue);
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(find.text('Вернуть как было?'), findsOneWidget);
        for (final size in const [Size(320, 568), Size(568, 320)]) {
          t.view.physicalSize = size;
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          final notice = find.textContaining('будут заменены данные');
          await Scrollable.ensureVisible(t.element(notice), alignment: 1);
          await t.pumpAndSettle();
          final paragraph = t.renderObject<RenderParagraph>(notice);
          expect(paragraph.didExceedMaxLines, isFalse);
          final length = paragraph.text.toPlainText().length;
          final last = paragraph
              .getBoxesForSelection(
                TextSelection(baseOffset: length - 1, extentOffset: length),
              )
              .last;
          expect(
            last.bottom,
            lessThanOrEqualTo(paragraph.size.height + 1),
            reason: 'Последняя строка предупреждения должна быть видна',
          );
          final viewport = find
              .ancestor(
                of: notice,
                matching: find.byType(SingleChildScrollView),
              )
              .first;
          final lastLine = paragraph.localToGlobal(last.toRect().center);
          expect(t.getRect(viewport).contains(lastLine), isTrue);
          expect(lastLine.dy, lessThan(t.getTopLeft(find.text('Отмена')).dy));
          expect(find.text('Отмена').hitTestable(), findsOneWidget);
          expect(find.text('Восстановить').hitTestable(), findsOneWidget);
        }
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await t.pumpAndSettle();
        expect(find.text('Вернуть как было?'), findsNothing);
        await t.ensureVisible(undo);
        await t.pumpAndSettle();
        expect(undo.hitTestable(), findsOneWidget);
        expect(applied, ['copy-1']);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    '3.08. Второе сообщение не вытесняет отмену, два нажатия дают один возврат',
    (t) async {
      await open(t);
      await confirm(t);
      final button = find.widgetWithText(TextButton, 'Вернуть как было');
      final undo = t.widget<TextButton>(button).onPressed!;
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await t.pumpAndSettle();
      ScaffoldMessenger.of(
        t.element(button),
      ).showSnackBar(const SnackBar(content: Text('Следующая проверка')));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 7));
      await t.pumpAndSettle();
      expect(find.text('Следующая проверка'), findsOneWidget);
      expect(button.hitTestable(), findsOneWidget);
      undo();
      undo();
      await t.pumpAndSettle();
      await t.tap(find.text('Восстановить'));
      await t.pumpAndSettle();
      expect(applied, ['copy-1', 'before-copy-1']);
      expect(find.text('Вернуть как было?'), findsNothing);
      undo();
      await t.pumpAndSettle();
      expect(find.text('Вернуть как было?'), findsNothing);
      expect(applied, ['copy-1', 'before-copy-1']);
    },
  );

  testWidgets(
    '3.08. Устаревший вызов для другой организации не предлагает отмену',
    (t) async {
      await open(t);
      await confirm(t);
      final old = t
          .widget<TextButton>(
            find.widgetWithText(TextButton, 'Вернуть как было'),
          )
          .onPressed!;
      target.value = 2;
      await t.pumpAndSettle();
      old();
      await t.pumpAndSettle();
      expect(find.text('Вернуть как было?'), findsNothing);
      expect(applied, ['copy-1']);
    },
  );

  testWidgets('Сбой чтения после отката и возврата не повторяет POST', (
    t,
  ) async {
    sync.fail = true;
    await open(t);
    await confirm(t);
    expect(applied, ['copy-1']);
    expect(find.textContaining('Откат выполнен'), findsOneWidget);
    expect(find.text('Вернуть как было'), findsOneWidget);
    sync.fail = false;
    await t.tap(find.text('Обновить данные'));
    await t.pumpAndSettle();
    expect((sync.loads, sync.pulls), (2, 1));
    expect(applied, ['copy-1']);
    expect(find.text('Обновить данные'), findsNothing);
    sync.fail = true;
    await t.tap(find.text('Вернуть как было'));
    await t.pumpAndSettle();
    await t.tap(find.text('Восстановить'));
    await t.pumpAndSettle();
    expect(applied, ['copy-1', 'before-copy-1']);
    expect(
      find.textContaining('Состояние до отката возвращено'),
      findsOneWidget,
    );
    expect(find.text('Обновить данные'), findsOneWidget);
    identity.changeServer();
    await t.pumpAndSettle();
    expect(find.text('Вернуть как было'), findsNothing);
    expect(find.text('Обновить данные'), findsNothing);
  });

  testWidgets('Таймаут восстановления требует сверки и только GET', (t) async {
    api.on('POST', '/api/v1/backups/1/restore', (o) {
      throw DioException(
        requestOptions: o,
        type: DioExceptionType.receiveTimeout,
      );
    });
    await open(t);
    await confirm(t);
    expect(find.textContaining('Откат выполнен'), findsNothing);
    expect(find.textContaining('Сервер не подтвердил'), findsOneWidget);
    final request = api.requests.singleWhere((r) => r.method == 'POST');
    expect(request.extra[skipAuthReplayExtraKey], isTrue);
    expect(request.extra[offlineSkipFallbackExtraKey], isTrue);
    expect(request.extra[retrySkipExtraKey], isTrue);
    expect(api.calls.last, 'GET /api/v1/backups/1');
    expect(sync.loads, 0);
    await t.tap(find.text('Обновить список'));
    await t.pumpAndSettle();
    expect(api.calls.where((c) => c.startsWith('POST')), hasLength(1));
    expect(api.calls.where((c) => c.startsWith('GET')), hasLength(3));
    expect(find.text('Вернуть как было'), findsNothing);
  });

  testWidgets('Ответ для другой копии не подтверждает откат на узком экране', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.reset);
    api.on(
      'POST',
      '/api/v1/backups/1/restore',
      (o) => const FakeReply(200, {
        'backup_id': 'other',
        'total_inserted': 12,
        'safety_backup_id': 'old',
      }),
    );
    await open(t);
    await confirm(t);
    expect(find.textContaining('Сервер не подтвердил'), findsOneWidget);
    expect(sync.loads, 0);
    expect(find.text('Вернуть как было'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Смена целевой организации во время обновления убирает возврат', (
    t,
  ) async {
    sync.wait = Completer<void>();
    await open(t);
    await t.tap(find.text('Откатить'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(sync.loads, 1);
    target.value = 2;
    await t.pump();
    sync.wait!.complete();
    await t.pumpAndSettle();
    expect(sync.pulls, 0);
    expect(applied, ['copy-1']);
    expect(find.text('Вернуть как было'), findsNothing);
    expect(find.textContaining('Откат выполнен'), findsNothing);
    expect(t.takeException(), isNull);
  });

  for (final reason in ['смена сервера', 'отмена', 'нет связи', 'отзыв прав']) {
    testWidgets('$reason при подтверждении исключает восстановление', (
      t,
    ) async {
      offline = reason == 'нет связи';
      await open(t);
      if (reason == 'смена сервера') identity.changeServer();
      if (reason == 'отзыв прав') await TenantService.setOrganization(1);
      await t.pumpAndSettle();
      await t.tap(find.text(reason == 'отмена' ? 'Отмена' : 'Откатить'));
      await t.pumpAndSettle();
      expect(api.calls.every((c) => c.startsWith('GET')), isTrue);
      expect(sync.loads, 0);
      expect(t.takeException(), isNull);
    });
  }
}
