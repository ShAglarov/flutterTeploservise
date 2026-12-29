import 'dart:convert';
import 'dart:typed_data';

/// Web: isolated in the current tab. Never use localStorage, IndexedDB or
/// shared preferences for financial data, even when WebCrypto is unavailable.
class VaultStore {
  VaultStore(this.scope);
  final String scope;
  static final _sessions = <String, Map<String, Uint8List>>{};

  Future<Map<String, dynamic>?> read(String key) async {
    final bytes = _sessions[scope]?[key];
    return bytes == null
        ? null
        : jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  }

  Future<void> write(String key, Map<String, dynamic> value) async {
    final bytes = utf8.encode(jsonEncode(value));
    final entries = _sessions.putIfAbsent(scope, () => {});
    entries.remove(key);
    if (key.startsWith('get/')) {
      if (bytes.length > 8 << 20) return;
      var total = bytes.length;
      var count = 1;
      for (final name in entries.keys.toList().reversed) {
        if (!name.startsWith('get/')) continue;
        total += entries[name]!.length;
        if (++count > 64 || total > 8 << 20) entries.remove(name);
      }
    }
    entries[key] = bytes;
  }

  Future<List<String>> keys(String prefix) async =>
      (_sessions[scope]?.keys ?? const <String>[])
          .where((key) => key.startsWith(prefix))
          .toList()
        ..sort();

  Future<void> remove(String key) async {
    _sessions[scope]?.remove(key);
    if (_sessions[scope]?.isEmpty == true) _sessions.remove(scope);
  }

  Future<void> clear() async {
    _sessions.remove(scope);
  }
}
