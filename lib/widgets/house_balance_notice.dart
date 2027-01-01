import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/permission_key.dart';
import '../services/location_service.dart';
import '../services/offline_cache_store.dart';
import '../services/permission_service.dart';
import '../services/realtime_event_bus.dart';
import '../services/tenant_service.dart';
import 'auto_dismiss_scaffold_messenger.dart';
import 'house_action_access.dart';

typedef HouseBalanceHandle =
    ScaffoldFeatureController<SnackBar, SnackBarClosedReason>;

/// Watch from submission until dismissal. The response can arrive after
/// another client has reversed the change, and the sheet closes before the
/// receipt is shown. Neither the command nor the receipt retries the write.
Future<void> changeHouseBalanceWithNotice(
  BuildContext context, {
  required int id,
  required String name,
  required bool offBalance,
  required bool Function() current,
  String? reason,
  ModalRoute<dynamic>? noticePage,
  Listenable? dismissOn,
  required HouseBalanceHandle? Function(String message, SnackBar notice)
  present,
  VoidCallback? openArchive,
}) async {
  final scope = ProviderScope.containerOf(context, listen: false);
  final session = scope.read(houseSessionProvider);
  final messenger = ScaffoldMessenger.of(context);
  final message = offBalance
      ? 'Дом «$name» снят с баланса и исключён из отчётов и ГИС ЖКХ'
      : 'Дом «$name» возвращён на баланс';
  bool authorized() =>
      messenger.mounted &&
      session.session == TenantService.sessionGeneration &&
      scope.read(houseSessionProvider) == session &&
      scope
          .read(permissionStateProvider)
          .hasPermission(PermissionKey.savedLocationRead);
  if (!authorized() || !current() || !scope.read(houseActionsProvider).manage) {
    return;
  }

  HouseBalanceHandle? receipt;
  Timer? timer;
  // Capture the source page before waiting. A queued notice might first
  // become visible after navigation to a different screen.
  final origin = noticePage ?? ModalRoute.of(context);
  ModalRoute<dynamic>? page = origin is PageRoute ? origin : null;
  var stale = false;
  var closed = false;
  var version = 0;
  void dismiss() {
    if (closed || stale) return;
    stale = true;
    timer?.cancel();
    // Only the Pulse messenger can also withdraw a queued action by handle.
    // The standard Flutter controller must wait until its turn is visible.
    scheduleMicrotask(() {
      if (!closed &&
          messenger.mounted &&
          (timer != null || messenger is AutoDismissScaffoldMessengerState)) {
        receipt?.close();
      }
    });
  }

  final owner = scope.listen(houseSessionProvider, (_, next) {
    if (next != session) dismiss();
  });
  final access = scope.listen(permissionStateProvider, (_, next) {
    if (!next.hasPermission(PermissionKey.savedLocationRead)) dismiss();
  });
  final events = scope
      .read(realtimeEventBusProvider)
      .onEntity('saved_location', entityId: id)
      .listen((event) async {
        if (closed || stale || !authorized()) return;
        if (event.organizationId != null &&
            event.organizationId != session.org) {
          return;
        }
        if (event.entityType != 'saved_location' && !event.isSystemReload) {
          return;
        }
        final request = ++version;
        if (event.action == RealtimeAction.delete) {
          dismiss();
          return;
        }
        // A v3 reload supplies IDs only, after the local transaction commits.
        // Read one local row to distinguish our own echo from a remote reversal.
        final off =
            event.entityData?['is_off_balance'] ??
            event.changes?['is_off_balance'];
        if (off is bool) {
          if (off != offBalance) dismiss();
        } else if (event.isBulkReload) {
          try {
            final row = await scope
                .read(offlineCacheStoreProvider)
                .locationResponse(const {}, id: id);
            if (request == version &&
                (row == null || row['is_off_balance'] != offBalance)) {
              dismiss();
            }
          } catch (_) {
            // The confirmation is no longer verifiable. Do not retry the write.
            if (request == version) dismiss();
          }
        }
      });

  void dispose() {
    if (closed) return;
    closed = true;
    dismissOn?.removeListener(dismiss);
    timer?.cancel();
    owner.close();
    access.close();
    unawaited(events.cancel());
  }

  // The archive owns its acknowledgement even if the global messenger
  // outlives the route. Stop the timer when the owner goes away.
  dismissOn?.addListener(dismiss);
  try {
    await scope
        .read(locationServiceProvider)
        .setOffBalance(
          id,
          isOffBalance: offBalance,
          reason: offBalance && reason != null && reason.isNotEmpty
              ? reason
              : null,
        );
    if (!context.mounted || stale || !authorized() || !current()) return;
    receipt = present(
      message,
      SnackBar(
        content: _BalanceText(message, (route) {
          page ??= route;
          if (page != route) dismiss();
        }),
        duration: const Duration(seconds: 5),
        onVisible: () {
          if (stale) {
            scheduleMicrotask(() {
              if (!closed && messenger.mounted) receipt?.close();
            });
            return;
          }
          // The optional shortcut remains available in Settings. Give screen
          // readers extra time starting at display, never from queue insertion.
          timer ??= Timer(
            Duration(seconds: openArchive == null ? 10 : 30),
            dismiss,
          );
        },
        action: openArchive == null
            ? null
            : SnackBarAction(
                label: 'Открыть',
                onPressed: () {
                  if (!stale &&
                      !closed &&
                      authorized() &&
                      (page?.isCurrent ?? true)) {
                    openArchive();
                  }
                },
              ),
      ),
    );
  } finally {
    final handle = receipt;
    if (handle == null) {
      dispose();
    } else {
      unawaited(handle.closed.then((_) => dispose()));
    }
  }
}

// The messenger moves its child between pages. Preserve Text itself for the
// native VoiceOver announcement and observe the actual host, not the sheet.
class _BalanceText extends Text {
  const _BalanceText(super.data, this.onPage);
  final ValueChanged<ModalRoute<dynamic>> onPage;

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route is PageRoute && route.isCurrent) onPage(route);
    return super.build(context);
  }
}
