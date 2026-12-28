import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_io/universal_io.dart';
import 'package:uuid/uuid.dart';

import '../database/offline_identity.dart';
import '../services/tenant_service.dart';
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
  static String _key(int orgId, int incidentId, String? owner) {
    final account = owner ?? OfflineIdentityNotifier.attachmentScope;
    return 'chat_draft_${account}_org${orgId}_inc$incidentId';
  }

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

/// Одно поле ввода принадлежит одному чату и сотруднику на весь срок жизни.
/// Изменение выделения, правка отправленного сообщения и очистка перед POST
/// не должны менять сохранённый черновик.
class ChatDraftController extends TextEditingController {
  ChatDraftController(this.scope) {
    addListener(_changed);
    unawaited(_restore());
  }

  final ChatDraftScope scope;
  String _lastText = '';
  bool _touched = false;
  bool _editing = false;
  bool _disposed = false;

  Future<void> _restore() async {
    final draft = await ChatDraftStorage.load(
      owner: scope.owner,
      organizationId: scope.organizationId,
      incidentId: scope.incidentId,
    );
    if (_disposed || _touched || draft.isEmpty ||
        scope.session != TenantService.sessionGeneration) {
      return;
    }
    showText(draft);
  }

  void showText(String next, {bool editing = false}) {
    _touched = true;
    _editing = editing;
    _lastText = next;
    value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  void _changed() {
    if (text == _lastText) return;
    _touched = true;
    _lastText = text;
    if (_editing || scope.session != TenantService.sessionGeneration) return;
    unawaited(ChatDraftStorage.save(
      owner: scope.owner,
      organizationId: scope.organizationId,
      incidentId: scope.incidentId,
      text: text,
    ));
  }

  Future<void> confirmSent(String draft) async {
    if (_lastText.isNotEmpty) return;
    await ChatDraftStorage.clear(
      owner: scope.owner,
      organizationId: scope.organizationId,
      incidentId: scope.incidentId,
      onlyIfText: draft,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
