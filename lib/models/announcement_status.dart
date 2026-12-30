/// The start date may pass while a publication waits in the outbox.
/// An API acknowledgement can report "created" instead of a display status.
String announcementStatus(
  Map<String, dynamic> data, {
  DateTime? now,
  bool respectStatus = true,
}) {
  final at = now ?? DateTime.now();
  final start = DateTime.tryParse('${data['starts_at']}');
  final end = DateTime.tryParse('${data['expires_at']}');
  final status = respectStatus ? data['status'] : null;
  if (data['is_active'] == false ||
      status == 'expired' ||
      end?.isAfter(at) == false) {
    return 'expired';
  }
  return (start?.isAfter(at) ?? (status == 'scheduled'))
      ? 'scheduled'
      : 'active';
}
