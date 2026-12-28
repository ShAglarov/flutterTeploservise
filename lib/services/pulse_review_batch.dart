import 'package:dio/dio.dart';

import '../models/pulse_review.dart';
import 'pulse_review_service.dart';
import 'tenant_service.dart';

enum PulseReviewBatchAction { accept, complete }

/// The confirmation covers specific IDs, never "everything currently in the
/// filter". Changing a task moves the offset of every task after it.
class PulseReviewBatch {
  PulseReviewBatch._(
    this._service,
    this.action,
    this._generation,
    this._ids,
    this.otherOperators,
    this.unchecked,
    this.critical,
  );

  final PulseReviewService _service;
  final PulseReviewBatchAction action;
  final int _generation;
  final List<int> _ids;
  final int otherOperators;
  final int unchecked;
  final int critical;
  int get count => _ids.length;

  static void _checkSession(int generation, CancelToken token) {
    if (token.isCancelled || generation != TenantService.sessionGeneration) {
      throw const PulseReviewSessionChangedException();
    }
  }

  static Future<PulseReviewBatch> prepare(
    PulseReviewService service,
    PulseReviewBatchAction action,
    CancelToken token,
  ) async {
    final generation = TenantService.sessionGeneration;
    final accepting = action == PulseReviewBatchAction.accept;
    const pageSize = 100;
    final seen = <int>{};
    final ids = <int>[];
    var otherOperators = 0;
    var unchecked = 0;
    var critical = 0;
    while (true) {
      _checkSession(generation, token);
      final page = await service.fetchQueue(
        state: accepting ? 'pending' : 'accepted',
        offset: seen.length,
        limit: pageSize,
        cancelToken: token,
      );
      _checkSession(generation, token);
      for (final task in page.items) {
        if (task.organizationId != null &&
            task.organizationId != TenantService.currentOrganizationId) {
          throw const PulseReviewSessionChangedException();
        }
        // An insertion before an offset can shift a task onto two pages.
        // Never confirm an incomplete or inconsistent selection.
        if (!seen.add(task.id) ||
            !(accepting ? task.isPending : task.isAccepted)) {
          throw const PulseReviewQueueChanged();
        }
        if (!accepting && !task.isMine) {
          otherOperators++;
        } else if (!accepting && !task.canComplete) {
          unchecked++;
        } else {
          ids.add(task.id);
          if (task.priority == PulseReviewPriority.p0) critical++;
        }
      }
      if (!page.hasMore) break;
      if (page.items.isEmpty) throw const PulseReviewQueueChanged();
    }
    // A removal on an earlier page can also silently skip a row.
    if (seen.length >= pageSize) {
      final summary = await service.fetchSummary(cancelToken: token);
      _checkSession(generation, token);
      final total = accepting ? summary.pendingCount : summary.acceptedCount;
      if (total != seen.length) throw const PulseReviewQueueChanged();
    }
    return PulseReviewBatch._(
      service,
      action,
      generation,
      ids,
      otherOperators,
      unchecked,
      critical,
    );
  }

  /// Keep at most one write in flight. The normal endpoints enforce ownership,
  /// hazard checks and audit logging, and never retry an uncertain POST.
  Future<({int succeeded, int conflicts, Object? failure})> apply({
    required CancelToken token,
    required bool Function() shouldStop,
    required void Function(int processed) onProgress,
  }) async {
    var succeeded = 0;
    var conflicts = 0;
    Object? failure;
    final accepting = action == PulseReviewBatchAction.accept;
    for (final id in _ids) {
      _checkSession(_generation, token);
      if (shouldStop()) break;
      try {
        final task = accepting
            ? await _service.accept(id, cancelToken: token)
            : (await _service.complete(id, cancelToken: token)).task;
        if (task.id != id ||
            !task.isMine ||
            !(accepting ? task.isAccepted : task.isCompleted)) {
          throw const FormatException('Unexpected review transition');
        }
        succeeded++;
      } catch (error) {
        _checkSession(_generation, token);
        if (!PulseReviewService.isConflict(error)) {
          failure = error;
          break;
        }
        // Another operator claimed it or a new safety check blocks completion.
        conflicts++;
      }
      _checkSession(_generation, token);
      onProgress(succeeded + conflicts);
    }
    return (succeeded: succeeded, conflicts: conflicts, failure: failure);
  }
}

class PulseReviewQueueChanged implements Exception {
  const PulseReviewQueueChanged();
}
