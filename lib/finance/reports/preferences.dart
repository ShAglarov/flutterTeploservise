part of 'screens.dart';

/// Session-scoped encrypted storage. Never persist rows, options or snapshots
/// as filter settings. Detail routes must not replace the parent selection.
class _ReportPreferences {
  const _ReportPreferences(this.api);
  final FinanceApi api;
  static const _key = 'ui/reports/filters';
  static const _fields = {
    'from_date',
    'to_date',
    'account_id',
    'account_kind',
    'movement',
    'source',
    'direction',
    'method',
    'house_id',
    'category',
    'cashier_id',
    'incident_id',
    'supplier',
    'contract',
    'status',
    'min_cents',
    'max_cents',
    'q',
    'exclude_payroll',
  };

  Future<_Json?> read() async {
    final saved = await financeSyncFor(api)?.readDraft(_key);
    if (saved == null) return null;
    final query = saved['query'];
    if (query is! _Json ||
        query.entries.any(
          (e) =>
              !_fields.contains(e.key) ||
              e.value is! String && e.value is! int && e.value is! bool,
        )) {
      throw const FormatException();
    }
    return Map.of(query);
  }

  Future<void> write(_Json query, _Report? previous) async {
    final sync = financeSyncFor(api);
    if (sync == null || sync.denied) return;
    if (query.isEmpty || previous != null && mapEquals(query, previous.dates)) {
      await sync.deleteDraft(_key);
    } else {
      await sync.saveDraft(_key, {'query': Map.of(query)});
    }
  }
}
