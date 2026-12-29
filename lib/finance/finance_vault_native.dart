import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../services/secure_storage_service.dart';

const _cacheBytes = 8 << 20;
const _cacheCount = 64;
const _tagBytes = 32;
final _recordName = RegExp(r'^[sd][a-f0-9]{64}$');

Uint8List _randomBytes(int length) {
  final random = Random.secure();
  return Uint8List.fromList(List.generate(length, (_) => random.nextInt(256)));
}

/// A separate random encryption password and MAC keys per scope. The archive
/// package handles WinZip AES-256 and its built-in authentication. Verify the
/// complete container before parsing any untrusted ZIP metadata.
class _Keys {
  _Keys(Uint8List bytes)
    : password = base64Url.encode(bytes.sublist(0, 32)),
      authentication = Hmac(sha256, bytes.sublist(32, 64)),
      names = Hmac(sha256, bytes.sublist(64)) {
    if (bytes.length != 96) throw const FormatException();
  }
  final String password;
  final Hmac authentication;
  final Hmac names;

  String name(String key) =>
      '${key.startsWith('get/') ? 's' : 'd'}${names.convert(utf8.encode(key))}';
}

typedef _Record = ({String key, Map<String, dynamic> value});

Uint8List _seal((_Keys, _Record) input) {
  final (keys, record) = input;
  // WinZip stores a public CRC of the uncompressed member. A random field
  // inside the encrypted body avoids a stable checksum for repeated amounts.
  final content = utf8.encode(
    jsonEncode([record.key, record.value, base64Url.encode(_randomBytes(16))]),
  );
  final archive = Archive()..addFile(ArchiveFile.bytes('v', content));
  final bytes = ZipEncoder(password: keys.password).encodeBytes(archive);
  return Uint8List(_tagBytes + bytes.length)
    ..setAll(0, keys.authentication.convert(bytes).bytes)
    ..setAll(_tagBytes, bytes);
}

_Record _open((_Keys, Uint8List, String) input) {
  final (keys, data, name) = input;
  final bytes = Uint8List.sublistView(data, _tagBytes);
  if (keys.authentication.convert(bytes) !=
      Digest(data.sublist(0, _tagBytes))) {
    throw const FormatException();
  }
  final archive = ZipDecoder().decodeBytes(bytes, password: keys.password);
  final payload = jsonDecode(utf8.decode(archive.single.content));
  final key = payload[0] as String;
  if (keys.name(key) != name) throw const FormatException();
  return (key: key, value: payload[1] as Map<String, dynamic>);
}

class VaultStore {
  VaultStore(this.scope);
  final String scope;
  String get _slot => 'finance_vault_v1_$scope';

  Future<Directory> _folder({bool create = false}) async {
    Directory folder = await getApplicationSupportDirectory();
    for (final component in ['finance-v1', scope]) {
      folder = Directory(path.join(folder.path, component));
      final type = await FileSystemEntity.type(folder.path, followLinks: false);
      if (type == FileSystemEntityType.notFound) {
        if (create) await folder.create();
      } else if (type != FileSystemEntityType.directory) {
        throw const FormatException();
      }
    }
    return folder;
  }

  Stream<File> _records(Directory folder) async* {
    if (!await folder.exists()) return;
    await for (final item in folder.list(followLinks: false)) {
      if (item is File && _recordName.hasMatch(path.basename(item.path))) {
        yield item;
      }
    }
  }

  Future<_Keys?> _keys(Directory folder, {bool create = false}) =>
      SecureStorageService.synchronized(() async {
        var encoded = await appSecureStorage.read(key: _slot);
        if (encoded == null) {
          // A locked or reset keychain must never cause us to overwrite drafts.
          if (!await _records(folder).isEmpty) throw const FormatException();
          if (!create) return null;
          encoded = base64Url.encode(_randomBytes(96));
          await appSecureStorage.write(key: _slot, value: encoded);
          if (await appSecureStorage.read(key: _slot) != encoded) {
            throw const FormatException();
          }
        }
        return _Keys(base64Url.decode(encoded));
      });

  Future<_Record?> _load(File file, _Keys keys) async {
    final name = path.basename(file.path);
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return null;
    if (type != FileSystemEntityType.file) throw const FormatException();
    try {
      if (name.startsWith('s') && await file.length() > _cacheBytes) {
        throw const FormatException();
      }
      return await compute(_open, (keys, await file.readAsBytes(), name));
    } catch (_) {
      if (name.startsWith('s')) return null;
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> read(String key) async {
    final dir = await _folder();
    final keys = await _keys(dir);
    if (keys == null) return null;
    final file = File(path.join(dir.path, keys.name(key)));
    return (await _load(file, keys))?.value;
  }

  Future<void> write(String key, Map<String, dynamic> value) async {
    final dir = await _folder(create: true);
    final keys = (await _keys(dir, create: true))!;
    final name = keys.name(key);
    final file = File(path.join(dir.path, name));
    final encrypted = await compute(_seal, (keys, (key: key, value: value)));
    if (name.startsWith('s') && encrypted.length > _cacheBytes) {
      if (await file.exists()) await file.delete();
      return;
    }
    // Same filesystem, private random temporary filename, no plaintext staging.
    final tmp = File(
      path.join(dir.path, '.${base64Url.encode(_randomBytes(16))}'),
    );
    await tmp.create(exclusive: true);
    try {
      await tmp.writeAsBytes(encrypted, flush: true);
      await tmp.rename(file.path);
    } finally {
      if (await tmp.exists()) await tmp.delete();
    }
    if (name.startsWith('s')) await _trim(dir, file, encrypted.length);
  }

  Future<void> _trim(Directory dir, File newest, int size) async {
    final others = <(File, FileStat)>[];
    await for (final file in _records(dir)) {
      if (file.path != newest.path &&
          path.basename(file.path).startsWith('s')) {
        others.add((file, await file.stat()));
      }
    }
    others.sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
    var count = 1;
    for (final (file, stat) in others) {
      size += stat.size;
      if (++count > _cacheCount || size > _cacheBytes) await file.delete();
    }
  }

  Future<List<String>> keys(String prefix) async {
    final dir = await _folder();
    final keys = await _keys(dir);
    if (keys == null) return [];
    final names = <String>[];
    await for (final file in _records(dir)) {
      final snapshot = path.basename(file.path).startsWith('s');
      if (snapshot &&
          !prefix.startsWith('get/') &&
          !'get/'.startsWith(prefix)) {
        continue;
      }
      if (!snapshot && prefix.startsWith('get/')) continue;
      final record = await _load(file, keys);
      if (record != null && record.key.startsWith(prefix)) {
        names.add(record.key);
      }
    }
    return names..sort();
  }

  Future<void> remove(String key) async {
    final dir = await _folder();
    final keys = await _keys(dir);
    if (keys == null) return;
    final file = File(path.join(dir.path, keys.name(key)));
    if (await file.exists()) await file.delete();
  }

  Future<void> clear() async {
    final dir = await _folder();
    if (await dir.exists()) await dir.delete(recursive: true);
    await SecureStorageService.synchronized(
      () => appSecureStorage.delete(key: _slot),
    );
  }
}
