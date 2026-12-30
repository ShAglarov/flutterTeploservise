import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/sync_repository.dart';
import 'incident_access.dart';

// Scope the last value to the actual database. Riverpod may retain the
// previous AsyncValue while a new repository is starting up.
final _incidentAliasProvider = StreamProvider.autoDispose
    .family<int, (SyncRepository, int)>((ref, key) {
      return key.$1.watchIncidentId(key.$2);
    });

final resolvedIncidentIdProvider = Provider.autoDispose.family<int, int>((
  ref,
  id,
) {
  if (id >= 0 || !ref.watch(canReadIncidentsProvider)) return id;
  final repo = ref.watch(syncRepositoryProvider);
  return ref.watch(_incidentAliasProvider((repo, id))).asData?.value ?? id;
});
