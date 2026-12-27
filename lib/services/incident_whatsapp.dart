import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import 'base_api_service.dart';
import 'offline_cache_interceptor.dart';
import 'permission_service.dart';
import 'realtime_event_bus.dart';
import 'realtime_transport.dart';
import 'retry_interceptor.dart';
import 'tenant_service.dart';

typedef IncidentWhatsappScope = ({int incident, int org, int session});

typedef WhatsappParticipant = ({
  int id,
  String name,
  String? phone,
  int? groupId,
  int? residentId,
  bool isGroup,
  bool enabled,
  String? error,
});

typedef IncidentWhatsappSettings = ({
  bool enabled,
  bool closed,
  bool canManage,
  bool canSearchResidents,
  int activeCount,
  List<WhatsappParticipant> participants,
});

typedef WhatsappResident = ({
  int id,
  String name,
  String phone,
  String address,
  String apartment,
});

final incidentWhatsappResidentsProvider = FutureProvider.autoDispose
    .family<
      List<WhatsappResident>,
      ({IncidentWhatsappScope scope, String query})
    >((ref, search) async {
      final provider = incidentWhatsappProvider(search.scope);
      final settings = ref.watch(provider).value;
      final rights = ref.watch(permissionStateProvider);
      if (settings?.canSearchResidents != true ||
          !canManageIncidentWhatsapp(rights) ||
          !rights.hasPermission(PermissionKey.residentRead)) {
        return [];
      }
      if (search.query.isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        if (!ref.mounted) return [];
      }
      final response = await ref
          .watch(dioProvider)
          .get<Map<String, dynamic>>(
            '/incidents/${search.scope.incident}/whatsapp/residents',
            queryParameters: {'search': search.query, 'limit': 30},
            options: incidentWhatsappOnlineOnly('GET'),
          );
      return [
        for (final p in response.data!['items'] as List)
          (
            id: p['id'] as int,
            name: p['name'] as String,
            phone: p['phone'] as String,
            address: p['address'] as String? ?? '',
            apartment: p['apartment'] as String? ?? '',
          ),
      ];
    }, retry: (_, _) => null);

Options incidentWhatsappOnlineOnly(String method) => Options(
  method: method,
  headers: const {'Cache-Control': 'no-store'},
  extra: const {
    httpOnlyExtraKey: true,
    offlineNoStoreExtraKey: true,
    offlineSkipFallbackExtraKey: true,
    retrySkipExtraKey: true,
  },
);

bool canReadIncidentWhatsapp(PermissionSnapshot rights) =>
    rights.hasPermission(PermissionKey.incidentRead) &&
    rights.hasPermission(PermissionKey.incidentCommentRead);

bool canManageIncidentWhatsapp(PermissionSnapshot rights) =>
    canReadIncidentWhatsapp(rights) &&
    rights.hasPermission(PermissionKey.incidentUpdate) &&
    rights.hasPermission(PermissionKey.incidentCommentCreate) &&
    rights.hasPermission(PermissionKey.announcementRead) &&
    rights.hasPermission(PermissionKey.announcementCreate);

final incidentWhatsappProvider = AsyncNotifierProvider.autoDispose
    .family<IncidentWhatsapp, IncidentWhatsappSettings?, IncidentWhatsappScope>(
      IncidentWhatsapp.new,
      retry: (_, _) => null,
    );

/// Одна актуальная настройка для карточки, полного чата и открытой панели.
/// Контакты и команды управления не попадают в офлайн-кэш и очередь отправки.
class IncidentWhatsapp extends AsyncNotifier<IncidentWhatsappSettings?> {
  IncidentWhatsapp(this.scope);
  final IncidentWhatsappScope scope;

  @override
  FutureOr<IncidentWhatsappSettings?> build() {
    final session = ref.watch(tenantSessionProvider);
    final org = ref.watch(currentOrganizationProvider);
    final rights = ref.watch(permissionStateProvider);
    if (org != scope.org ||
        session != scope.session ||
        !canReadIncidentWhatsapp(rights) ||
        ref.watch(isOfflineProvider)) {
      return null;
    }
    final owner = ref;
    final subscription = ref
        .watch(realtimeEventBusProvider)
        .onEntitiesCoalesced(
          const {'incident'},
          readsFromServer: true,
          where: (event) => event.affectsId(scope.incident),
        )
        .listen((_) {
          if (owner.mounted) owner.invalidateSelf();
        });
    ref.onDispose(subscription.cancel);
    return _request(ref.watch(dioProvider), 'GET');
  }

  Future<IncidentWhatsappSettings> _request(
    Dio dio,
    String method, {
    String suffix = '',
    Map<String, Object>? data,
  }) async {
    final response = await dio.request<Map<String, dynamic>>(
      '/incidents/${scope.incident}/whatsapp$suffix',
      data: data,
      options: incidentWhatsappOnlineOnly(method),
    );
    final raw = response.data!;
    final manage = raw['can_manage'] == true;
    return (
      enabled: raw['enabled'] == true,
      closed: raw['closed'] == true,
      activeCount: raw['active_count'] as int,
      canManage: manage,
      canSearchResidents: manage && raw['can_search_residents'] == true,
      participants: [
        if (manage)
          for (final p in raw['participants'] as List)
            (
              id: p['id'] as int,
              name: p['name'] as String,
              phone: p['phone'] as String?,
              groupId: p['group_id'] as int?,
              residentId: p['resident_id'] as int?,
              isGroup: p['kind'] == 'group',
              enabled: p['enabled'] == true,
              error: p['last_error'] as String?,
            ),
      ],
    );
  }

  Future<void> setEnabled(bool value, {int? participantId}) => _save(
    'PATCH',
    suffix: participantId == null ? '' : '/participants/$participantId',
    data: {'enabled': value},
  );

  Future<void> attach(Map<String, Object> target) =>
      _save('POST', suffix: '/participants', data: target);

  Future<void> detach(int id) => _save('DELETE', suffix: '/participants/$id');

  Future<void> _save(
    String method, {
    required String suffix,
    Map<String, Object>? data,
  }) async {
    final owner = ref;
    if (owner.read(isOfflineProvider) ||
        owner.read(tenantSessionProvider) != scope.session ||
        owner.read(currentOrganizationProvider) != scope.org ||
        !canManageIncidentWhatsapp(owner.read(permissionStateProvider)) ||
        state.isLoading ||
        state.value?.canManage != true) {
      throw 'Настройки изменились. Откройте панель заново.';
    }
    final next = await _request(
      owner.read(dioProvider),
      method,
      suffix: suffix,
      data: data,
    );
    if (owner.mounted) state = AsyncData(next);
  }
}
