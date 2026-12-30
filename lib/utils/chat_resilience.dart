import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_io/universal_io.dart';
import 'package:uuid/uuid.dart';

import '../database/offline_identity.dart';
import '../services/tenant_service.dart';
import '../services/offline_blob_store.dart';
import 'platform_info.dart';

const chatAudioExtensions = ['ogg', 'opus', 'mp3', 'aac', 'm4a', 'wav', 'amr', 'flac'];
const chatVideoExtensions = ['mp4', 'mov', 'm4v', '3gp', 'webm', 'avi', 'mkv'];
const chatAttachmentExtensions = [
  'jpg', 'jpeg', 'png', 'webp', 'heic', 'heif', 'gif',
  ...chatVideoExtensions, ...chatAudioExtensions,
  'pdf', 'rtf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx',
  'odt', 'ods', 'odp', 'csv', 'txt', 'zip',
];

void checkChatAttachment(String name, int size) {
  if (size <= 0) throw const FormatException('Файл пуст');
  if (size > 20 * 1024 * 1024) {
    throw const FormatException('Выберите файл размером до 20 МБ');
  }
  if (!name.contains('.') ||
      !chatAttachmentExtensions.contains(name.split('.').last.toLowerCase())) {
    throw const FormatException('Этот формат файла не поддерживается');
  }
}

/// Постоянная локальная папка для вложений чатов, ожидающих отправки.
///
/// КРИТИЧНО: никогда не полагаемся на системный `/tmp` или кэш камеры — ОС
/// может очистить их в любой момент, пока телефон в офлайне.
Future<Directory> pendingChatAttachmentsDirectory() async {
  final account = OfflineIdentityNotifier.attachmentScope;
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory(
    '${docs.path}${AppPlatform.pathSeparator}pending_chat_attachments${AppPlatform.pathSeparator}$account',
  );
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

/// Копирует выбранный файл/фото в постоянный локальный каталог приложения.
///
/// Возвращает путь к сохранённой постоянной копии.
Future<String> copyChatAttachmentToPermanentStorage(
  String sourcePath, {
  Directory? baseDir,
}) async {
  final dir = baseDir ?? await pendingChatAttachmentsDirectory();
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  final dotIdx = sourcePath.lastIndexOf('.');
  final slashIdx = sourcePath.lastIndexOf(RegExp(r'[/\\]'));
  final ext = (dotIdx > slashIdx && dotIdx >= 0)
      ? sourcePath.substring(dotIdx).toLowerCase()
      : '.bin';
  final targetPath =
      '${dir.path}${AppPlatform.pathSeparator}${const Uuid().v4()}$ext';
  final copied = await File(sourcePath).copy(targetPath);
  return copied.path;
}

/// Смена любого поля создаёт новый редактор, включая вложения и режим правки.
typedef ChatDraftScope = ({
  String owner,
  int organizationId,
  int incidentId,
  int session,
});

class ChatDraftStorage {
  ChatDraftStorage._();

  static ChatDraftScope watchScope(WidgetRef ref, int incidentId) => (
    owner: ref.watch(offlineIdentityProvider.select((identity) => identity.folder)),
    organizationId: ref.watch(currentOrganizationProvider) ?? 0,
    incidentId: incidentId,
    session: ref.watch(tenantSessionProvider),
  );

  // Старый ключ содержал только организацию и инцидент. Владелец такого
  // черновика неизвестен, поэтому не открываем его первому вошедшему.
  static String _prefix(int orgId, String? owner) {
    final account = owner ?? OfflineIdentityNotifier.attachmentScope;
    return 'chat_draft_${account}_org${orgId}_inc';
  }

  static String _key(int orgId, int incidentId, String? owner) =>
      '${_prefix(orgId, owner)}$incidentId';

  static Future<String> load({
    required int organizationId,
    required int incidentId,
    String? owner,
  }) async {
    try {
      final key = _key(organizationId, incidentId, owner);
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key) ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<void> save({
    required int organizationId,
    required int incidentId,
    String? owner,
    required String text,
  }) async {
    try {
      final key = _key(organizationId, incidentId, owner);
      final prefs = await SharedPreferences.getInstance();
      if (text.trim().isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, text);
      }
    } catch (_) {}
  }

  static Future<void> clear({
    required int organizationId,
    required int incidentId,
    String? owner,
    String? onlyIfText,
  }) async {
    try {
      final key = _key(organizationId, incidentId, owner);
      final prefs = await SharedPreferences.getInstance();
      if (onlyIfText != null && prefs.getString(key) != onlyIfText) return;
      await prefs.remove(key);
    } catch (_) {}
  }
}

/// Общая версия нового сообщения. Выделение текста и правка существующей
/// реплики остаются в конкретном поле. Ключи относятся к одной базе сотрудника.
class ChatDraftBook {
  ChatDraftBook({this.temporaryId, this.blobs});

  final Future<int?> Function(int)? temporaryId;
  final OfflineBlobStore? blobs;
  final _entries = <ChatDraftScope, _ChatDraft>{};

  _ChatDraft _open(ChatDraftScope scope) =>
      _entries.putIfAbsent(scope, () => _ChatDraft(this, scope));

  Future<void> _restore(_ChatDraft target) async {
    final scope = target.scope;
    final prefs = await SharedPreferences.getInstance();
    final prefix = ChatDraftStorage._prefix(scope.organizationId, scope.owner);
    if (scope.incidentId > 0 && temporaryId != null &&
        (_entries.keys.any((key) => key.incidentId < 0) ||
         prefs.getKeys().any((key) => key.startsWith('$prefix-')))) {
      // Читаем только зафиксированную в Drift связь, даже если на момент
      // подтверждения POST оба экрана были закрыты.
      final previous = await temporaryId!(scope.incidentId);
      if (previous != null && previous < 0) {
        final oldScope = (
          owner: scope.owner, organizationId: scope.organizationId,
          incidentId: previous, session: scope.session,
        );
        final old = _open(oldScope);
        await old.ready;
        await old.writes;
        await target.writes;
        if (old.scope == oldScope && (old.sending || old.text.isNotEmpty || old.file != null)) {
          final oldKey = old.key;
          old.moveTo(scope);
          _entries[scope] = old;
          for (final editor in target.editors.toList()) {
            editor._draft = old;
            old.editors.add(editor);
          }
          target.editors.clear();
          // Сохраняем ввод, успевший прийти до ответа SQLite.
          final current = target.typed ? target.text : prefs.getString(old.key) ?? '';
          if (current.isNotEmpty && current != old.text) {
            old.text = old.text.isEmpty ? current : '${old.text}\n$current';
            old.revision++;
          }
          if (target.file != null) old.file = target.file;
          final handle = prefs.getString('${oldKey}_file');
          if (handle != null && target.file != null) {
            await blobs?.delete(handle);
          } else if (handle != null) {
            await prefs.setString('${old.key}_file', handle);
          }
          await old.persist(moving: true);
          await prefs.remove(oldKey);
          await prefs.remove('${oldKey}_file');
          old.publish();
          return;
        }
      }
    }
    final key = target.key;
    if (!target.typed) target.text = prefs.getString(key) ?? '';
    target.publish();
    final handle = prefs.getString('${key}_file');
    if (handle != null && blobs != null && !target.fileChanged) {
      final blob = await blobs!.get(handle);
      if (blob != null && !target.fileChanged && !target.sending) {
        target.file = PlatformFile(name: blob.name ?? 'Вложение',
          size: blob.bytes.length, bytes: blob.bytes);
        target.publish();
      }
    }
  }
}

class _ChatDraft {
  _ChatDraft(this.book, this.scope) {
    ready = book._restore(this).catchError((Object _) {
      // Отсутствие автономного кэша не блокирует ввод.
    });
  }

  // После повторного входа работает уже другой ChatDraftBook. Для общих
  // ключей SharedPreferences держим только метку незавершённой отправки,
  // без ссылок на прошлый сеанс, текст, файл или базу.
  static final _deliveries = <String, Object>{};
  final _writer = Object();

  final ChatDraftBook book;
  ChatDraftScope scope;
  final editors = <ChatDraftController>{};
  late final Future<void> ready;
  Future<void> writes = Future.value();
  String text = '';
  PlatformFile? file;
  int revision = 0;
  bool typed = false;
  bool fileChanged = false;
  bool cacheFailed = false;
  bool sending = false;
  String? inFlight;

  String get key => ChatDraftStorage._key(scope.organizationId, scope.incidentId, scope.owner);

  void recordEdit() {
    revision++;
    if (_deliveries[key] != _writer) _deliveries.remove(key);
  }

  void moveTo(ChatDraftScope next) {
    final transfer = _deliveries[key] == _writer;
    if (transfer) _deliveries.remove(key);
    scope = next;
    if (transfer) _deliveries[key] = _writer;
  }

  void publish() {
    for (final editor in editors.toList()) {
      editor._sync();
    }
  }

  Future<void> release() async {
    await ready;
    await writes;
    if (editors.isNotEmpty || sending || cacheFailed ||
        file != null && book.blobs == null) {
      return;
    }
    book._entries.removeWhere((_, draft) => identical(draft, this));
  }

  Future<void> persist({
    bool fileChanged = false,
    bool moving = false,
    bool completing = false,
  }) {
    final value = moving && text.isEmpty ? inFlight ?? '' : text;
    final attachment = file;
    final storageKey = key;
    return writes = writes.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      if (completing && _deliveries[storageKey] != _writer) return;
      if (value.trim().isNotEmpty) {
        await prefs.setString(storageKey, value);
      } else {
        await prefs.remove(storageKey);
      }
      if (!fileChanged || book.blobs == null) return;
      final fileKey = '${storageKey}_file';
      final old = prefs.getString(fileKey);
      if (attachment == null) {
        await prefs.remove(fileKey);
      } else {
        final bytes = attachment.bytes ?? await File(attachment.path!).readAsBytes();
        final handle = 'chat-draft:${const Uuid().v4()}';
        await book.blobs!.put(handle, bytes, name: attachment.name, pinned: true);
        await prefs.setString(fileKey, handle);
      }
      if (old != null) await book.blobs!.delete(old);
    }).catchError((Object _) {
      // При недоступной БД оставляем выбранный файл в живом редакторе.
      cacheFailed = true;
    });
  }

  Future<void> send(Future<void> Function(String, PlatformFile?) dispatch) async {
    if (sending || text.trim().isEmpty && file == null) return;
    final version = revision;
    final original = text;
    final selected = file;
    sending = true;
    _deliveries[key] = _writer;
    inFlight = original;
    fileChanged = true;
    text = '';
    file = null;
    typed = true;
    publish();
    try {
      await dispatch(original.trim(), selected);
      inFlight = null;
      if (revision == version || selected != null) {
        await persist(completing: true, fileChanged: selected != null && file == null);
      }
    } catch (_) {
      inFlight = null;
      if (original.isNotEmpty) {
        text = text.isEmpty ? original : '$original\n$text';
      }
      file ??= selected;
      revision++;
      await persist(completing: true);
      rethrow;
    } finally {
      if (_deliveries[key] == _writer) _deliveries.remove(key);
      sending = false;
      publish();
      if (editors.isEmpty) unawaited(release());
    }
  }
}

class ChatDraftController extends TextEditingController {
  ChatDraftController(this.scope, {ChatDraftBook? book, this.onStateChanged})
      : _draft = (book ?? ChatDraftBook())._open(scope) {
    _draft.editors.add(this);
    _sync(notify: false);
    addListener(_changed);
  }

  final ChatDraftScope scope;
  final VoidCallback? onStateChanged;
  _ChatDraft _draft;
  bool _editing = false;
  bool _updating = false;
  bool _disposed = false;
  bool _busy = false;
  PlatformFile? _selected;

  bool get sending => _draft.sending;
  PlatformFile? get attachment => _draft.file;

  Future<void> flush() async {
    await _draft.ready;
    await _draft.writes;
  }

  void selectAttachment(PlatformFile? file) {
    if (_editing || _draft.sending || scope.session != TenantService.sessionGeneration) return;
    _draft.fileChanged = true;
    _draft.file = file;
    _draft.recordEdit();
    unawaited(_draft.persist(fileChanged: true));
    _draft.publish();
  }

  void _sync({bool notify = true}) {
    if (_disposed || scope.session != TenantService.sessionGeneration) return;
    if (!_editing && text != _draft.text) showText(_draft.text);
    final changed = _busy != sending || _selected != attachment;
    _busy = sending;
    _selected = attachment;
    if (notify && changed) onStateChanged?.call();
  }

  void showText(String next, {bool editing = false}) {
    _editing = editing;
    _updating = true;
    value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _updating = false;
  }

  void finishEditing() => showText(_draft.text);

  void _changed() {
    if (_updating || _editing || text == _draft.text ||
        scope.session != TenantService.sessionGeneration) {
      return;
    }
    _draft.typed = true;
    _draft.text = text;
    _draft.recordEdit();
    unawaited(_draft.persist());
    _draft.publish();
  }

  Future<void> send(Future<void> Function(String, PlatformFile?) dispatch) =>
      _draft.send(dispatch);

  @override
  void dispose() {
    _disposed = true;
    _draft.editors.remove(this);
    if (_draft.editors.isEmpty) unawaited(_draft.release());
    super.dispose();
  }
}
