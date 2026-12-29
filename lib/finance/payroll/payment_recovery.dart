part of 'payments.dart';

// Only lookup information. No API path, document, person, amount or payment body.
typedef _Receipt = ({int payment, int version, String key});
typedef _StorageLock = Future<T> Function<T>(Future<T> Function() operation);

final payrollStorageLockProvider = Provider<_StorageLock>(
  (_) => SecureStorageService.synchronized,
);

String? _receiptScope(OfflineIdentity identity, int? org) {
  if (org == null ||
      org <= 0 ||
      identity.org != org ||
      (identity.user ?? 0) <= 0 ||
      identity.folder.isEmpty ||
      identity.folder == 'guest') {
    return null;
  }
  final owner = jsonEncode([identity.folder, org, identity.user]);
  return 'finance_payroll_v1_${sha256.convert(utf8.encode(owner))}';
}

class _Receipts {
  const _Receipts(this.scope, this.lock, this.api);
  final FinanceApi api;
  final String scope;
  final _StorageLock lock;

  static final _uuid = RegExp(
    r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
  );

  Future<Map<int, _Receipt>> _read() async {
    final raw = await appSecureStorage.read(key: scope);
    final result = <int, _Receipt>{};
    if (raw == null) return result;
    for (final item in _rows(jsonDecode(raw))) {
      final id = item['payment_id'] as int;
      final version = item['version'] as int;
      final key = item['request_key'] as String;
      if (id <= 0 ||
          version <= 0 ||
          !_uuid.hasMatch(key) ||
          result.containsKey(id)) {
        throw const FormatException();
      }
      result[id] = (payment: id, version: version, key: key);
    }
    return result;
  }

  Future<void> _write(Map<int, _Receipt> items) async {
    if (items.isEmpty) return appSecureStorage.delete(key: scope);
    await appSecureStorage.write(
      key: scope,
      value: jsonEncode([
        for (final r in items.values)
          {'payment_id': r.payment, 'version': r.version, 'request_key': r.key},
      ]),
    );
  }

  Future<Map<int, _Receipt>> load() => lock(_read);

  /// A second form must recover the first request instead of replacing its key.
  Future<_Receipt?> reserve(_Receipt request) => lock(() async {
    final items = await _read();
    final pending = items[request.payment];
    if (pending != null) return pending;
    if (!_online(api)) throw const FormatException();
    items[request.payment] = request;
    await _write(items);
    if ((await _read())[request.payment] != request) {
      throw const FormatException();
    }
    return null;
  });

  Future<void> clear(_Receipt request) async {
    try {
      await lock(() async {
        final items = await _read();
        if (!_online(api) || items[request.payment] != request) return;
        items.remove(request.payment);
        await _write(items);
      });
    } catch (_) {
      // Keep the confirmed server result authoritative. The next check is read-only.
    }
  }
}
