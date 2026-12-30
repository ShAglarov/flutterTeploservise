import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'secure_storage_service.dart';
import 'server_manager.dart';

class SavedCredential {
  final String serverId;
  final String serverName;
  // Старые записи не содержат адреса. Доверять текущему URL по одному ID нельзя.
  final String? baseUrl;

  bool matches(ServerManagerState server) =>
      server.activeServer?.id == serverId &&
      baseUrl != null && baseUrl!.isNotEmpty &&
      ServerEntry.normalizeURL(baseUrl!) == server.currentBaseUrl;
  final String username;
  final String password;

  String get displayLabel => '$username @ $serverName';

  const SavedCredential({
    required this.serverId,
    required this.serverName,
    this.baseUrl,
    required this.username,
    required this.password,
  });

  Map<String, dynamic> toJson() => {
        'serverId': serverId,
        'serverName': serverName,
        'baseUrl': ?baseUrl,
        'username': username,
        'password': password,
      };

  factory SavedCredential.fromJson(Map<String, dynamic> json) =>
      SavedCredential(
        serverId: json['serverId'] as String,
        serverName: json['serverName'] as String,
        baseUrl: json['baseUrl'] as String?,
        username: json['username'] as String,
        password: json['password'] as String,
      );
}

class SavedCredentialsService {
  static const _storageKey = 'saved_credentials';

  SavedCredentialsService({Future<String?> Function(String)? read})
      : _read = read ?? SecureStorageService.readRawStrict;

  final Future<String?> Function(String) _read;

  Future<List<SavedCredential>?> _load({bool changing = false}) async {
    try {
      final read = _read(_storageKey);
      final raw = await (changing ? read.timeout(const Duration(seconds: 2)) : read);
      if (raw == null) return [];
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => SavedCredential.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      // При отказе чтения список можно скрыть, перезаписывать его нельзя.
      return null;
    }
  }

  Future<List<SavedCredential>> getAll() async => await _load() ?? [];

  // Сериализуем весь цикл чтение → изменение → запись списка.
  Future<void> _tail = Future.value();

  Future<void> _change(Future<void> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.catchError((Object _) {});
    return result;
  }

  Future<void> save(SavedCredential cred) => _change(() async {
    final all = await _load(changing: true);
    if (all == null) return;
    final idx = all.indexWhere(
        (c) => c.serverId == cred.serverId && c.username == cred.username);
    if (idx >= 0) {
      all[idx] = cred;
    } else {
      all.add(cred);
    }
    await _write(all);
  });

  Future<void> delete(String serverId, String username) => _change(() async {
    final all = await _load(changing: true);
    if (all == null) return;
    all.removeWhere(
        (c) => c.serverId == serverId && c.username == username);
    await _write(all);
  });

  Future<void> deleteForAccount(ServerManagerState server, String username) =>
      _change(() async {
        final all = await _load(changing: true);
        if (all == null) return;
        final count = all.length;
        all.removeWhere((c) => c.matches(server) &&
            c.username.trim().toLowerCase() == username.trim().toLowerCase());
        if (all.length != count) await _write(all);
      });

  Future<void> deleteAll() =>
      _change(() => SecureStorageService.deleteRaw(_storageKey));

  Future<SavedCredential?> find(String serverId, String username) async {
    final all = await getAll();
    for (final c in all) {
      if (c.serverId == serverId && c.username == username) return c;
    }
    return null;
  }

  Future<void> _write(List<SavedCredential> list) async {
    final json = jsonEncode(list.map((e) => e.toJson()).toList());
    await SecureStorageService.writeRaw(_storageKey, json);
  }
}

final savedCredentialsServiceProvider =
    Provider<SavedCredentialsService>((ref) => SavedCredentialsService());
