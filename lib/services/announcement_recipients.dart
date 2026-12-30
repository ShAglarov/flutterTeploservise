import '../models/announcement_audience.dart';
import '../models/whatsapp_broadcast_models.dart';

/// The recipients endpoint accepts one location at a time. A partial page
/// cannot be used to represent "all" in the composer.
Future<WhatsappRecipientsPage> announcementRecipients(
  AnnouncementAudience audience, {
  required Future<WhatsappRecipientsPage> Function(int? locationId, int skip)
  fetch,
  required bool Function() current,
}) async {
  if (!audience.restricted) throw ArgumentError.value(audience);
  const incomplete = FormatException(
    'Не удалось проверить всех получателей объявления. Обновите список.',
  );
  final rows = <int, WhatsappRecipientItem>{};
  WhatsappRecipientsPage? first;
  // A personal announcement has one explicit account, even when it isn't
  // on the first page. There is no account_id filter on this GET.
  final locations = audience.accountId == null
      ? audience.locationIds
      : const <int?>[null];
  for (final house in locations) {
    var skip = 0;
    int? total;
    final seen = <int>{};
    do {
      if (!current()) throw incomplete;
      final page = await fetch(house, skip);
      first ??= page;
      total ??= page.total;
      if (!current() ||
          total <= 0 ||
          total != page.total ||
          first.gisPolicyVersion != page.gisPolicyVersion ||
          first.allowGisOwnerMatchWithoutConsent !=
              page.allowGisOwnerMatchWithoutConsent ||
          (page.items.isEmpty && skip < total)) {
        throw incomplete;
      }
      final before = seen.length;
      for (final item in page.items) {
        if (item.accountId <= 0 ||
            (house != null && item.locationId != house)) {
          throw incomplete;
        }
        seen.add(item.accountId);
        if (audience.accountId == null ||
            item.accountId == audience.accountId) {
          rows[item.accountId] = item;
        }
      }
      if (seen.length > total || (seen.length == before && total > 0)) {
        throw incomplete;
      }
      if (audience.accountId != null && rows.isNotEmpty) break;
      skip += page.items.length;
    } while (skip < total);
    if (house != null && seen.length != total) throw incomplete;
    if (rows.isEmpty) throw incomplete;
  }

  final items = rows.values.toList(growable: false);
  return WhatsappRecipientsPage(
    items: items,
    total: items.length,
    withPhoneCount: items.where((r) => r.hasPhone).length,
    debtorsCount: items.where((r) => r.debtAmount > 0).length,
    totalDebt: items.fold<double>(0, (sum, r) => sum + r.debtAmount),
    optedInCount: items.where((r) => r.waOptedIn).length,
    unsubscribedCount: items.where((r) => r.waUnsubscribed).length,
    coldCount: items
        .where((r) => r.hasPhone && !r.waOptedIn && !r.waUnsubscribed)
        .length,
    gisOwnerMatchCount: items.where((r) => r.gisOwnerMatchDirect).length,
    gisPolicyVersion: first?.gisPolicyVersion,
    allowGisOwnerMatchWithoutConsent:
        first?.allowGisOwnerMatchWithoutConsent ?? false,
    statsMonth: first?.statsMonth,
    statsMonthLabel: first?.statsMonthLabel,
    sentThisMonthAccountsCount: items
        .where((r) => r.sentThisMonthCount > 0)
        .length,
    notSentThisMonthAccountsCount: items
        .where((r) => r.hasPhone && r.sentThisMonthCount == 0)
        .length,
  );
}
