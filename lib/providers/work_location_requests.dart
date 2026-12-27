import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../models/api_models.dart';
import '../services/permission_service.dart';
import '../services/user_service.dart';
import '../services/work_location_service.dart';
import 'connectivity_provider.dart';
import 'user_presence_provider.dart';

final _currentStaffProvider = Provider<APIUserResponse?>((ref) {
  final identity = ref.watch(offlineIdentityProvider);
  final user = ref.watch(currentUserProvider).asData?.value;
  if (user == null ||
      user.id != identity.user ||
      identity.org == null ||
      user.organizationId != null && user.organizationId != identity.org ||
      !canLocateStaffMember(user)) {
    return null;
  }
  return user;
});

/// Общее разрешение на просмотр списка сотрудников не даёт доступ к GPS.
final workLocationViewerProvider = Provider<int?>((ref) {
  final user = ref.watch(_currentStaffProvider);
  if (user == null) return null;
  final rights = ref.watch(permissionStateProvider);
  return mayRequestWorkLocation(user.role.toJson(), rights) ? user.id : null;
});

final workLocationManagerProvider = Provider<int?>((ref) {
  final user = ref.watch(_currentStaffProvider);
  if (user == null) return null;
  final rights = ref.watch(permissionStateProvider);
  return mayManageWorkLocation(user.role.toJson(), rights) ? user.id : null;
});

bool canLocateStaffMember(APIUserResponse user) =>
    user.isActive && user.isBlocked != true && user.isDeleted != true;

class WorkLocationRequest {
  WorkLocationRequest({this.message, this.point});

  final String? message;
  final WorkLocationPoint? point;
  bool get waiting => message == null && point == null;

  WorkLocationPoint? get visiblePoint =>
      point?.expiresAt.isAfter(DateTime.now()) == true ? point : null;
}

/// Никаких записей в кэше пользователей, общем presence и локальной БД.
/// Результат видит только запросившая его сессия, пока действует согласие.
final workLocationRequestsProvider =
    NotifierProvider<WorkLocationRequests, Map<int, WorkLocationRequest>>(
      WorkLocationRequests.new,
    );

class WorkLocationRequests extends Notifier<Map<int, WorkLocationRequest>> {
  final _expires = <int, Timer>{};
  final _checks = <int, Timer>{};
  int _generation = 0;

  @override
  Map<int, WorkLocationRequest> build() {
    _generation++;
    ref.watch(offlineIdentityProvider);
    ref.watch(workLocationViewerProvider);
    ref.watch(workLocationServiceProvider);
    ref.listen(isOfflineProvider, (_, offline) {
      if (offline) {
        for (final id in state.keys.toList()) {
          clear(id);
        }
      }
    });
    ref.listen(usersWithPresenceProvider.select((s) => s.users), (_, users) {
      for (final id in state.keys.toList()) {
        if (!users.any((u) => u.id == id && canLocateStaffMember(u))) {
          clear(id);
        }
      }
    });
    ref.onDispose(() {
      for (final timer in [..._expires.values, ..._checks.values]) {
        timer.cancel();
      }
      _expires.clear();
      _checks.clear();
    });
    return const {};
  }

  void clear(int id) {
    _expires.remove(id)?.cancel();
    _checks.remove(id)?.cancel();
    if (state.containsKey(id)) state = {...state}..remove(id);
  }

  Future<void> request(int id) async {
    final viewer = ref.read(workLocationViewerProvider);
    if (viewer == null || viewer == id || state[id]?.waiting == true) return;
    if (!ref
        .read(usersWithPresenceProvider)
        .users
        .any((u) => u.id == id && canLocateStaffMember(u))) {
      return;
    }
    clear(id);
    if (ref.read(isOfflineProvider)) {
      state = {
        ...state,
        id: WorkLocationRequest(message: 'Для запроса нужна связь с сервером.'),
      };
      return;
    }
    final generation = _generation;
    final service = ref.read(workLocationServiceProvider);
    final waiting = WorkLocationRequest();
    state = {...state, id: waiting};
    bool current(WorkLocationRequest item) =>
        ref.mounted &&
        generation == _generation &&
        identical(state[id], item) &&
        ref.read(workLocationViewerProvider) == viewer;
    void fail(String message) {
      if (current(waiting)) {
        state = {...state, id: WorkLocationRequest(message: message)};
      }
    }

    try {
      final point = await service.request(id);
      if (!current(waiting)) return;
      final ttl = point.expiresAt.difference(DateTime.now());
      if (ttl <= Duration.zero || point.requestId.isEmpty) {
        fail('Срок действия ответа истёк. Запросите геопозицию снова.');
        return;
      }
      final result = WorkLocationRequest(point: point);
      state = {...state, id: result};
      const limit = Duration(minutes: 2);
      _expires[id] = Timer(ttl < limit ? ttl : limit, () => clear(id));

      // Проверка уже полученного ответа не запрашивает новую позицию.
      void scheduleCheck() {
        _checks[id] = Timer(const Duration(seconds: 8), () async {
          if (!current(result)) return;
          var active = false;
          try {
            active = await service.pointActive(id, point.requestId);
          } catch (_) {
            // При потере связи согласие подтвердить нельзя.
          }
          if (!current(result)) return;
          if (!active || result.visiblePoint == null) {
            clear(id);
          } else {
            scheduleCheck();
          }
        });
      }

      scheduleCheck();
    } on WorkLocationException catch (error) {
      fail(error.message);
    } catch (_) {
      fail(
        'Не удалось получить геопозицию. Проверьте подключение и повторите запрос.',
      );
    }
  }
}
