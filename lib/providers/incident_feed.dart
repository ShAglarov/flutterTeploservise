import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/incident_models.dart';
import '../repositories/sync_repository.dart';
import 'incident_access.dart';

// Riverpod owns the sole Drift subscription and replays its current value
// when the second screen opens. Never replay a different account's list.
final _rows = StreamProvider.autoDispose
    .family<List<IncidentResponse>, SyncRepository>((ref, repo) {
      if (!ref.watch(canReadIncidentsProvider)) return Stream.value(const []);
      return repo.watchAllIncidents(includeComments: false);
    });

/// Feed before map coalescing and journal throttling. Chat previews belong
/// exclusively to the journal and are guarded by a separate permission.
Stream<List<IncidentResponse>> incidentFeed(
  Ref ref,
  SyncRepository repo, {
  bool withPreviews = false,
}) {
  final output = StreamController<List<IncidentResponse>>();
  List<IncidentResponse>? rows;
  Map<int, IncidentComment>? previews = withPreviews ? null : const {};

  void emit() {
    final list = rows;
    final latest = previews;
    if (list == null || latest == null || !ref.mounted) return;
    if (latest.isEmpty || !ref.read(canReadIncidentChatProvider)) {
      output.add(list);
      return;
    }
    output.add([
      for (final incident in list)
        if (latest[incident.id] case final message?)
          IncidentResponse.withLastComment(incident, message)
        else
          incident,
    ]);
  }

  final source = ref.listen(_rows(repo), (_, next) {
    if (next is AsyncData<List<IncidentResponse>>) {
      rows = next.value;
      emit();
    } else if (next is AsyncError<List<IncidentResponse>>) {
      output.addError(next.error, next.stackTrace);
    }
  }, fireImmediately: true);
  final chat = withPreviews
      ? repo.watchIncidentPreviews().listen((value) {
          previews = value;
          emit();
        }, onError: output.addError)
      : null;
  output.onCancel = () {
    source.close();
    return chat?.cancel();
  };
  return output.stream;
}
