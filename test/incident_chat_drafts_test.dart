import 'dart:async';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/chat_providers.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/incident_chat_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/offline_blob_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/chat_resilience.dart';
import 'package:teploservice_flutter/utils/offline_write.dart';
import 'package:teploservice_flutter/widgets/incident_detail/incident_chat_card.dart';
import 'package:universal_io/universal_io.dart' show Directory;

import 'offline/fake_adapter.dart';

class _Read extends UnreadCountsNotifier {
  @override
  Map<int, int> build() => const {};
  @override
  Future<void> enterIncident(int id) async {}
  @override
  void leaveIncident(int id) {}
}

class _Chat extends IncidentChat {
  _Chat(this.result);
  final Completer<WriteOutcome> result;

  @override
  Stream<List<IncidentComment>> build(int id) => Stream.value(const []);

  @override
  Future<WriteOutcome> sendComment(
    String text, {
    String? attachmentPath,
    Uint8List? attachmentBytes,
    String? attachmentName,
    Directory? permanentAttachmentsDir,
  }) => result.future;
}

class _Identity extends OfflineIdentityNotifier {
  @override
  OfflineIdentity build() => _account(7);
  OfflineIdentity _account(int user) =>
      (org: 1, user: user, suffix: '_u$user', folder: 'server_1_$user');
  void login(int user) => state = _account(user);
}

void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'chat_draft_org1_inc42': 'Черновик без известного владельца',
    }),
  );

  test(
    'Позднее восстановление не перезаписывает правки и не оживляет удалённый текст',
    () async {
      final scope = (
        organizationId: 1,
        incidentId: 42,
        owner: 'server_1_7',
        session: TenantService.sessionGeneration,
      );
      await ChatDraftStorage.save(
        organizationId: 1,
        incidentId: 42,
        owner: scope.owner,
        text: 'Старый текст',
      );
      final controller = ChatDraftController(scope);
      addTearDown(controller.dispose);
      controller.text = 'Новый текст';
      controller.clear();
      await Future<void>.delayed(Duration.zero);
      expect(controller.text, isEmpty);
      expect(
        await ChatDraftStorage.load(
          organizationId: 1,
          incidentId: 42,
          owner: scope.owner,
        ),
        isEmpty,
      );
    },
  );

  ChatDraftScope scopeFor(int id) => (
    organizationId: 1,
    incidentId: id,
    owner: 'server_1_7',
    session: TenantService.sessionGeneration,
  );

  test('Правка изолирована, ошибка после закрытия чата возвращает файл и оба текста', () async {
    final book = ChatDraftBook();
    final card = ChatDraftController(scopeFor(42), book: book);
    addTearDown(card.dispose);
    final full = ChatDraftController(scopeFor(42), book: book);
    card.text = 'Начало';
    full.showText('Правка реплики', editing: true);
    full.text = 'Новая редакция';
    expect(card.text, 'Начало');
    final file = PlatformFile(name: 'акт.pdf', size: 2, bytes: Uint8List.fromList([1, 2]));
    card.selectAttachment(file);
    full.finishEditing();
    expect(full.text, 'Начало');
    expect(full.attachment, same(file));
    final response = Completer<void>();
    final sent = full.send((text, selected) {
      expect(text, 'Начало');
      expect(selected, same(file));
      return response.future;
    });
    final failed = expectLater(sent, throwsStateError);
    expect(card.text, isEmpty);
    expect(card.sending, isTrue);
    full.dispose();
    card.text = 'Новый ввод';
    response.completeError(StateError('Ошибка'));
    await failed;
    expect(card.text, 'Начало\nНовый ввод');
    expect(card.attachment, same(file));
    expect(card.sending, isFalse);
    final reopened = ChatDraftController(scopeFor(42), book: book);
    addTearDown(reopened.dispose);
    expect(reopened.text, card.text);
    expect(reopened.attachment, same(file));
    expect(reopened.sending, isFalse);
  });

  test('Поздний ответ после повторного входа не удаляет новую версию с тем же текстом', () async {
    final first = ChatDraftController(scopeFor(42));
    first.text = 'Проверить';
    await first.flush();
    final pending = Completer<void>();
    final sent = first.send((_, _) => pending.future);
    first.dispose();

    // Повторная авторизация пересоздаёт провайдер и его контроллеры.
    final next = ChatDraftController(scopeFor(42));
    addTearDown(next.dispose);
    await next.flush();
    next.clear();
    next.text = 'Проверить';
    await next.flush();
    pending.complete();
    await sent;
    expect(await ChatDraftStorage.load(organizationId: 1, incidentId: 42,
        owner: scopeFor(42).owner), 'Проверить');
  });

  test('Подтверждение после смены ID очищает лишь отправленную версию', () async {
    final book = ChatDraftBook(temporaryId: (id) async => id == 42 ? -42 : null);
    final card = ChatDraftController(scopeFor(-42), book: book);
    addTearDown(card.dispose);
    card.text = 'Одинаковый текст';
    await card.flush();
    final pending = Completer<void>();
    final sent = card.send((_, _) => pending.future);
    final full = ChatDraftController(scopeFor(42), book: book);
    addTearDown(full.dispose);
    await full.flush();
    expect(full.sending, isTrue);
    expect(full.text, isEmpty);
    full.text = 'Одинаковый текст';
    await full.flush();
    pending.complete();
    await sent;
    expect(card.text, 'Одинаковый текст');
    expect(full.sending, isFalse);
    expect(await ChatDraftStorage.load(organizationId: 1, incidentId: 42,
        owner: scopeFor(42).owner), full.text);
    expect(await ChatDraftStorage.load(organizationId: 1, incidentId: -42,
        owner: scopeFor(42).owner), isEmpty);
  });

  for (final reopen in [true, false]) {
    test('Текст и файл переходят только после фиксации ID, перезапуск = $reopen', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = SyncRepository(db);
      final store = OfflineBlobStore(db);
      ChatDraftBook open() => ChatDraftBook(
        temporaryId: repo.temporaryIncidentId,
        blobs: store,
      );
      final book = open();
      final card = ChatDraftController(scopeFor(-42), book: book);
      final bytes = Uint8List.fromList([1, 2]);
      card.text = 'Осмотр';
      card.selectAttachment(PlatformFile(name: 'акт.pdf', size: 2, bytes: bytes));
      await card.flush();
      if (reopen) card.dispose();
      await expectLater(repo.transaction(() async {
        await repo.resolveTemporaryId('incident', -42, 42);
        throw StateError('rollback');
      }), throwsStateError);
      expect(await repo.temporaryIncidentId(42), isNull);
      await repo.resolveTemporaryId('incident', -42, 42);
      final full = ChatDraftController(scopeFor(42), book: reopen ? open() : book);
      addTearDown(full.dispose);
      await full.flush();
      expect(full.text, 'Осмотр');
      expect(full.attachment?.bytes, bytes);
      expect(await ChatDraftStorage.load(organizationId: 1, incidentId: -42,
          owner: scopeFor(42).owner), isEmpty);
      if (!reopen) {
        full.text = 'После переноса';
        expect(card.text, 'После переноса');
        card.dispose();
      }
      await full.flush();
      final restored = ChatDraftController(scopeFor(42), book: open());
      addTearDown(restored.dispose);
      await restored.flush();
      expect(restored.text, full.text);
      expect(restored.attachment?.name, 'акт.pdf');
      await restored.send((_, _) async {});
      final after = ChatDraftController(scopeFor(42), book: open());
      addTearDown(after.dispose);
      await after.flush();
      expect(after.text, isEmpty);
      expect(after.attachment, isNull);
      final count = await db.customSelect('SELECT COUNT(*) AS n FROM offline_blobs').getSingle();
      expect(count.read<int>('n'), 0);
    });
  }

  for (final card in [false, true]) {
    testWidgets(
      'Смена инцидента и сотрудника во время отправки, карточка = $card',
      (tester) async {
        final result = Completer<WriteOutcome>();
        final identity = _Identity();
        final dio = fakeDio(FakeAdapter());
        addTearDown(dio.close);
        final id = ValueNotifier(42);
        addTearDown(id.dispose);
        final container = ProviderContainer.test(
          overrides: [
            dioProvider.overrideWithValue(dio),
            currentOrganizationProvider.overrideWithBuild((_, _) => 1),
            offlineIdentityProvider.overrideWith(() => identity),
            currentUserIdProvider.overrideWith(
              (ref) => ref.watch(offlineIdentityProvider).user,
            ),
            permissionStateProvider.overrideWithBuild(
              (_, _) => const PermissionSnapshot(
                isLoaded: true,
                permissions: {
                  PermissionKey.incidentRead: true,
                  PermissionKey.incidentCommentRead: true,
                  PermissionKey.incidentCommentCreate: true,
                },
              ),
            ),
            isOfflineProvider.overrideWithValue(true),
            unreadCountsProvider.overrideWith(_Read.new),
            for (final i in [42, 43]) ...[
              chatFreshnessProvider(i).overrideWith((_) async => null),
              incidentChatProvider(i).overrideWith(() => _Chat(result)),
            ],
          ],
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: ValueListenableBuilder<int>(
                valueListenable: id,
                builder: (_, incidentId, _) => card
                    ? Scaffold(
                        body: SingleChildScrollView(
                          child: IncidentChatCard(incidentId: incidentId),
                        ),
                      )
                    : IncidentChatScreen(incidentId: incidentId),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final input = find.byType(TextField);
        String draft() => tester.widget<TextField>(input).controller!.text;
        expect(draft(), isEmpty);
        await tester.enterText(input, 'Аууу');
        id.value = 43;
        await tester.pumpAndSettle();
        expect(draft(), isEmpty);
        await tester.enterText(input, 'Другой инцидент');
        id.value = 42;
        await tester.pumpAndSettle();
        expect(draft(), 'Аууу');
        final send = find.byKey(
          Key(card ? 'chat_card_send_btn' : 'chat_send_btn'),
        );
        await tester.ensureVisible(send);
        await tester.pumpAndSettle();
        await tester.tap(send);
        await tester.pump();
        expect(draft(), isEmpty);
        identity.login(8);
        await tester.pumpAndSettle();
        expect(draft(), isEmpty);
        await tester.enterText(input, 'Аууу');
        result.complete(WriteOutcome.queued);
        await tester.pumpAndSettle();
        expect(draft(), 'Аууу');
        identity.login(7);
        await tester.pumpAndSettle();
        expect(draft(), isEmpty);
        id.value = 43;
        await tester.pumpAndSettle();
        expect(draft(), 'Другой инцидент');
        identity.login(8);
        id.value = 42;
        await tester.pumpAndSettle();
        expect(draft(), 'Аууу');
        final org = container.read(currentOrganizationProvider.notifier);
        org.set(2);
        await tester.pumpAndSettle();
        expect(draft(), isEmpty);
        await tester.enterText(input, 'Другая организация');
        org.set(1);
        await tester.pumpAndSettle();
        expect(draft(), 'Аууу');
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
