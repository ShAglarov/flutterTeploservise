/// A snapshot of the editor selection. Clearing a broadcast filter must never
/// turn a missing or incomplete selection into an organisation-wide campaign.
final class AnnouncementAudience {
  final List<int> locationIds;
  final int? accountId;

  const AnnouncementAudience._(this.locationIds, this.accountId);
  static const all = AnnouncementAudience._([], null);

  static AnnouncementAudience? fromTarget(
    String type, {
    required Iterable<int> locationIds,
    required int? accountId,
  }) {
    if (type == 'all') return all;
    if (type == 'account' && accountId != null && accountId > 0) {
      return AnnouncementAudience._(const [], accountId);
    }
    if (type != 'location') return null;
    final ids = locationIds.toSet();
    if (ids.isEmpty || ids.any((id) => id <= 0)) return null;
    return AnnouncementAudience._(List.unmodifiable(ids), null);
  }

  bool get restricted => !identical(this, all);

  String get label {
    if (accountId != null) return 'ЛС №$accountId';
    if (!restricted) return 'Все дома';
    if (locationIds.length == 1) return 'Дом №${locationIds.single}';
    final count = locationIds.length;
    final word = switch (count % 100) {
      >= 11 && <= 14 => 'домов',
      _ when count % 10 == 1 => 'дом',
      _ when count % 10 >= 2 && count % 10 <= 4 => 'дома',
      _ => 'домов',
    };
    return '$count $word';
  }
}
