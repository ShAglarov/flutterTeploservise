import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/offline_identity.dart';
import '../models/management_company_models.dart';
import '../repositories/sync_repository.dart';
import '../services/management_company_service.dart';
import '../services/realtime_event_bus.dart';
import '../services/tenant_service.dart';
import '../utils/network_errors.dart';

/// Only an employee's own database can contribute unsent changes. A
/// server-only reader (e.g. the WebSocket reader fixture) has no local owner.
SyncRepository? _companyQueue(Ref ref) {
  final owner = ref.watch(offlineIdentityProvider);
  final organization = ref.watch(currentOrganizationProvider);
  ref.watch(tenantSessionProvider);
  if (owner.user == null) return null;
  if (owner.org != organization) throw StateError('Организация изменилась');

  return ref.watch(syncRepositoryProvider);
}

/// Both readers use the same serial for remote events and queue changes.
/// A delayed success or error (including a 404) cannot win over a newer read.
Stream<T> _companyUpdates<T>(
  Ref ref,
  SyncRepository? queue,
  Future<T> Function() read, {
  String Function()? currentId,
}) {
  final bus = ref.watch(realtimeEventBusProvider);
  final results = StreamController<T>();
  var serial = 0;
  Future<void> fetch() async {
    if (results.isClosed) return;
    final ticket = ++serial;
    try {
      final value = await read();
      if (ticket == serial && !results.isClosed) results.add(value);
    } catch (error, stack) {
      if (ticket == serial && !results.isClosed) results.addError(error, stack);
    }
  }

  final sub = bus
      .onEntitiesCoalesced(
        const {'management_company', 'saved_location'},
        readsFromServer: true,
        where: (event) =>
            currentId == null ||
            event.entityType != 'management_company' ||
            event.matchesEntity('saved_location') ||
            event.affectsId(currentId()),
      )
      .listen((_) => unawaited(fetch()));
  final pending = queue
      ?.watchCompanyChanges()
      .skip(1)
      .listen(
        (_) => unawaited(fetch()),
        onError: (Object error, StackTrace stack) {
          if (!results.isClosed) results.addError(error, stack);
        },
      );
  ref.onDispose(() {
    ++serial;
    unawaited(sub.cancel());
    unawaited(pending?.cancel());
    unawaited(results.close());
  });
  unawaited(fetch());
  return results.stream;
}

final managementCompaniesProvider =
    StreamProvider.autoDispose<List<ManagementCompanyResponse>>((ref) {
      final api = ref.watch(managementCompanyServiceProvider);
      final queue = _companyQueue(ref);
      return _companyUpdates(ref, queue, () async {
        List<ManagementCompanyResponse> base;
        try {
          base = await api.getAllManagementCompanies();
        } catch (error) {
          if (queue == null || !isNetworkError(error)) rethrow;
          // Even a never-warmed directory may contain a first local creation.
          final local = await queue.projectCompanies(const []);
          if (local.isEmpty) rethrow;
          return local;
        }
        return queue == null ? base : queue.projectCompanies(base);
      });
    });

class CompanyUnavailable implements Exception {
  const CompanyUnavailable();
}

final managementCompanyDetailProvider = StreamProvider.autoDispose
    .family<ManagementCompanyResponse, String>((ref, id) {
      final api = ref.watch(managementCompanyServiceProvider);
      final queue = _companyQueue(ref);
      var current = id;
      return _companyUpdates(ref, queue, () async {
        final target = isLocalCompany(id) && queue != null
            ? await queue.resolveCompanyId(id)
            : id;
        current = target;
        ManagementCompanyResponse? row;
        if (!isLocalCompany(target)) {
          try {
            row = await api.getManagementCompany(target);
            if (row.id != target) {
              throw const FormatException('Ответ не соответствует УК');
            }
          } catch (error) {
            if (queue == null || !isNetworkError(error)) rethrow;
            final local = await queue.projectCompanies(const [], only: target);
            if (local.isEmpty) rethrow;
            return local.single;
          }
        }
        if (queue == null && row != null) return row;
        final rows = await queue?.projectCompanies([?row], only: target);
        if (rows == null || rows.isEmpty) throw const CompanyUnavailable();
        return rows.single;
      }, currentId: () => current);
    });
