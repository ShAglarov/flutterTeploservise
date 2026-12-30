/// Идентификатор файла текущего цикла. Имя может не меняться при замене.
/// Передаётся только в RequestOptions.extra и не попадает в URL.
class LegalDecisionVersion {
  static const extra = 'legal_decision_version';
  static final _active = RegExp(r'^/legal-cases/account/(-?\d+)/decision-file$');

  static int? accountForPath(String path) {
    final match = _active.firstMatch(path);
    return match == null ? null : int.tryParse(match[1]!);
  }

  final int accountId;
  final int? organizationId;
  final int cycle;
  final int uploadedAt;

  const LegalDecisionVersion._(
    this.accountId,
    this.organizationId,
    this.cycle,
    this.uploadedAt,
  );

  static LegalDecisionVersion? fromRecord(Map? data) {
    if (data == null || data['has_decision_file'] != true) return null;
    final id = int.tryParse('${data['account_id']}');
    final org = int.tryParse('${data['organization_id']}');
    final cycle = int.tryParse('${data['cycle_number']}');
    final time = DateTime.tryParse('${data['decision_file_uploaded_at']}');
    if (id == null || id <= 0 || cycle == null || cycle <= 0 || time == null) {
      return null;
    }
    return LegalDecisionVersion._(id, org, cycle, time.microsecondsSinceEpoch);
  }

  bool matches(Map? data, {int? organization}) {
    final current = fromRecord(data);
    if (current == null || current.prefix != prefix) return false;
    return {
      ?organization,
      ?organizationId,
      ?current.organizationId,
    }.length <= 1;
  }

  String get prefix => 'decision:$accountId:$cycle:$uploadedAt:';

  String key(String host, {required bool inline}) =>
      '$prefix$host:${inline ? "inline" : "download"}';
}
