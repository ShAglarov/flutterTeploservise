/// Only cash payments belong to a person and a physical cash account.
/// A bank import can have an author, but that author did not take cash.
class CashierAttribution {
  const CashierAttribution({
    this.cashierId,
    this.cashierName,
    this.cashAccountId,
    this.cashAccountName,
  });

  final int? cashierId, cashAccountId;
  final String? cashierName, cashAccountName;

  static int? id(Object? value) {
    final n = int.tryParse('$value');
    return n != null && n > 0 ? n : null;
  }

  static String? _name(Object? value) {
    final name = value?.toString().trim();
    return name == null || name.isEmpty ? null : name;
  }

  static bool bank(Map row) {
    const methods = {'bank', 'qr', 'bank_qr', 'bank-qr', 'xls', 'xls_registry'};
    return methods.contains(row['payment_method']) ||
        methods.contains(row['channel']) ||
        methods.contains(row['source']) ||
        '${row['tx_group_id']}'.startsWith('bank-qr:') ||
        '${row['client_tx_id']}'.startsWith('bank-qr:');
  }

  static CashierAttribution? fromPayment(Map row) {
    if (bank(row) || row['_local_pending'] == true) return null;
    // Explicit null means the server did not supply an identity. Only
    // older offline records without these fields use the operation author.
    final legacy =
        !row.containsKey('cashier_id') && !row.containsKey('cashier_name');
    return CashierAttribution(
      cashierId: id(legacy ? row['created_by'] : row['cashier_id']),
      cashierName: _name(
        legacy ? row['created_by_name'] ?? row['cashier'] : row['cashier_name'],
      ),
      cashAccountId: id(row['cash_account_id']),
      cashAccountName: _name(row['cash_account_name']),
    );
  }

  bool get active => cashierId != null || cashAccountId != null;

  Map<String, int> get query => {
    'cashier_id': ?cashierId,
    'cash_account_id': ?cashAccountId,
  };

  static const header = 'X-Cashier-Filter';

  static String signature(Map query) =>
      "${query['cashier_id'] ?? ''}:${query['cash_account_id'] ?? ''}";

  static void verify(Map query, String? actual) {
    if (filtered(query) && signature(query) != actual) {
      throw CashierFilterMismatch();
    }
  }

  static bool filtered(Map query) =>
      query['cashier_id'] != null || query['cash_account_id'] != null;

  bool matches(Map query) =>
      (query['cashier_id'] == null ||
          cashierId != null && '${query['cashier_id']}' == '$cashierId') &&
      (query['cash_account_id'] == null ||
          cashAccountId != null &&
              '${query['cash_account_id']}' == '$cashAccountId');

  String? get person =>
      cashierName ?? (cashierId == null ? null : '№$cashierId');
  String? get desk =>
      cashAccountName ?? (cashAccountId == null ? null : '№$cashAccountId');
  String get label => [
    if (person != null) 'Кассир · $person',
    if (desk != null) 'Касса · $desk',
  ].join('   •   ');

  /// A receipt can contain several service lines. Historical records may
  /// only carry one of the two identifiers. Keep their namespaces separate
  /// and require the same payment document, operator, desk and channel.
  static Object receiptKey(Map row, {required bool grouped}) {
    final xls = row['channel'] == 'xls_registry';
    final tx = row['tx_group_id']?.toString() ?? '';
    final client = row['client_tx_id']?.toString() ?? '';
    if (!grouped || xls || (tx.isEmpty && client.isEmpty)) {
      return (xls, row['id'] ?? row);
    }
    return (
      tx,
      client,
      row['payment_document_id'] ?? row['doc_id'],
      row['account_id'],
      bank(row),
      row['created_by'],
      row['cashier_id'],
      row['cash_account_id'],
    );
  }

  static String registerLabel(Map row) {
    final info = fromPayment(row);
    if (info == null) return '';
    // Older registers supplied a ready-to-display label. Keep its exact
    // contents for the CSV exporter, including leading spaces.
    if (!row.containsKey('cashier_id') &&
        !row.containsKey('cashier_name') &&
        info.desk == null &&
        row['cashier'] != null) {
      return row['cashier'].toString();
    }
    return info.label;
  }

  static String describe(Map row) {
    if (row['_local_pending'] == true) return 'Ожидает отправки';
    if (bank(row)) {
      return row['channel'] == 'xls_registry' ? 'Реестр XLS' : 'Банк';
    }
    return registerLabel(row);
  }
}

/// No operator, account, query or response data may appear in this message.
final class CashierFilterMismatch extends StateError {
  CashierFilterMismatch()
    : super(
        'Сервер не подтвердил фильтр по кассе или кассиру. Обновите список.',
      );

  CashierFilterMismatch.rows()
    : super('Не удалось подтвердить выборку по кассовым оплатам. Обновите отчёт.');

  @override
  String toString() => message;
}
