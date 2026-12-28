import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/incident_models.dart';
import '../providers/connectivity_provider.dart';
import 'base_api_service.dart';
import 'incident_whatsapp.dart';
import 'permission_service.dart';
import 'tenant_service.dart';

/// Участники групп с известным составом. Прочитавшие входят и в delivered.
typedef WhatsappGroupProgress = ({int total, int delivered, int read});

WhatsappGroupProgress? _groupProgress(Object? value) {
  // Некорректное дополнительное поле не должно скрывать статусы остальных чатов.
  if (value case {
    'total': int total,
    'delivered': int delivered,
    'read': int read,
  }) {
    if (total > 0 && read >= 0 && read <= delivered && delivered <= total) {
      return (total: total, delivered: delivered, read: read);
    }
  }
  return null;
}

/// В каждом счётчике только адресаты на этом этапе. Группа — один адресат.
class WhatsappDeliverySummary {
  const WhatsappDeliverySummary({
    this.queued = 0,
    this.sending = 0,
    this.sent = 0,
    this.delivered = 0,
    this.read = 0,
    this.failed = 0,
    this.cancelled = 0,
    this.groupProgress,
  });

  final int queued, sending, sent, delivered, read, failed, cancelled;
  final WhatsappGroupProgress? groupProgress;
  int get total =>
      queued + sending + sent + delivered + read + failed + cancelled;

  // Riverpod .select не перестраивает неизменившиеся реплики при опросе.
  (int, int, int, int, int, int, int, WhatsappGroupProgress?) get _counts => (
    queued,
    sending,
    sent,
    delivered,
    read,
    failed,
    cancelled,
    groupProgress,
  );

  @override
  bool operator ==(Object other) =>
      other is WhatsappDeliverySummary && _counts == other._counts;

  @override
  int get hashCode => _counts.hashCode;

  factory WhatsappDeliverySummary.fromJson(Map<String, dynamic> json) {
    int count(String key) {
      final value = json[key] ?? 0;
      if (value is! int || value < 0) throw const FormatException();
      return value;
    }

    return WhatsappDeliverySummary(
      queued: count('queued'),
      sending: count('sending'),
      sent: count('sent'),
      delivered: count('delivered'),
      read: count('read'),
      failed: count('failed'),
      cancelled: count('cancelled'),
      groupProgress: _groupProgress(json['group_progress']),
    );
  }
}

typedef _Page = ({IncidentWhatsappScope scope, String ids});
typedef _Summaries = Map<int, WhatsappDeliverySummary>;

// При подтверждении нового сообщения меняется список ID запроса. Пока
// новая страница загружается, не убираем отметки у соседних реплик.
// Данные живут только в открытом чате текущей организации и сессии.
final _lastDeliveries = Provider.autoDispose
    .family<_Summaries, IncidentWhatsappScope>((ref, scope) => {});

/// Короткий опрос только для видимой части истории. Не трогаем Drift,
/// счётчик непрочитанных в Pulse и очередь повторной отправки комментариев.
final _deliveryPage = StreamProvider.autoDispose.family<_Summaries, _Page>((
  ref,
  page,
) {
  final dio = ref.watch(dioProvider);
  final previous = ref.watch(_lastDeliveries(page.scope));
  final stream = StreamController<_Summaries>();
  final token = CancelToken();
  final ids = page.ids.split(',').map(int.parse).toSet();
  Timer? timer;
  var active = true;
  var loading = false;
  var finished = false;
  var attempts = 0;

  bool getActive() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return active &&
        !finished &&
        !token.isCancelled &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed);
  }

  Future<void> refresh() async {
    if (!getActive() || loading) return;
    timer?.cancel();
    loading = true;
    var delay = const Duration(seconds: 15);
    try {
      final response = await dio.get<Object?>(
        '/incidents/${page.scope.incident}/whatsapp/deliveries',
        queryParameters: {'comment_ids': page.ids},
        cancelToken: token,
        options: incidentWhatsappOnlineOnly('GET'),
      );
      if (token.isCancelled) return;
      final data = response.data;
      if (data is! Map || data['items'] is! List) throw const FormatException();
      final next = <int, WhatsappDeliverySummary>{};
      for (final item in data['items'] as List) {
        if (item is! Map<String, dynamic> || item['comment_id'] is! int) {
          throw const FormatException();
        }
        final id = item['comment_id'] as int;
        if (!ids.contains(id)) continue;
        final value = WhatsappDeliverySummary.fromJson(item);
        if (value.total > 0) next[id] = value;
      }
      previous.removeWhere((id, _) => ids.contains(id));
      previous.addAll(next);
      stream.add(next);
      final pending = next.values.any((s) => s.queued + s.sending > 0);
      finished = !pending && !next.values.any((s) => s.sent + s.delivered > 0);
      if (pending) {
        delay = Duration(seconds: attempts < 10 ? 1 : 5);
      } else if (attempts < 10) {
        delay = const Duration(seconds: 4);
      }
      attempts++;
    } on DioException catch (error) {
      if (token.isCancelled) return;
      if (const {
        400,
        401,
        403,
        404,
        422,
      }.contains(error.response?.statusCode)) {
        finished = true;
        previous.removeWhere((id, _) => ids.contains(id));
        stream.add(const {});
      }
    } on FormatException {
      finished = true;
      previous.removeWhere((id, _) => ids.contains(id));
      stream.add(const {});
    } finally {
      loading = false;
      if (getActive()) timer = Timer(delay, refresh);
    }
  }

  final listener = AppLifecycleListener(onResume: refresh);
  ref.onCancel(() {
    active = false;
    timer?.cancel();
  });
  ref.onResume(() {
    active = true;
    unawaited(refresh());
  });
  ref.onDispose(() {
    timer?.cancel();
    token.cancel();
    listener.dispose();
    unawaited(stream.close());
  });
  unawaited(refresh());
  return stream.stream;
}, retry: (_, _) => null);

/// При отправке WhatsApp отвечает позднее, чем сам чат. Оставляем место
/// до первого ответа только для исходящих сообщений при включённой связи.
bool expectsWhatsappDelivery(
  WidgetRef ref,
  int incidentId,
  IncidentComment comment,
) {
  if (incidentId <= 0 ||
      comment.isFailedLocal ||
      (comment.clientMessageId ?? '').isEmpty) {
    return false;
  }
  final org = ref.watch(currentOrganizationProvider);
  if (org == null ||
      !canReadIncidentWhatsapp(ref.watch(permissionStateProvider)) ||
      ref.watch(isOfflineProvider)) {
    return false;
  }
  final scope = (
    incident: incidentId,
    org: org,
    session: ref.watch(tenantSessionProvider),
  );
  final settings = ref.watch(incidentWhatsappProvider(scope)).value;
  return settings != null &&
      settings.enabled &&
      !settings.closed &&
      settings.activeCount > 0;
}

/// Соседние сообщения и оба представления чата делят один запрос на страницу.
WhatsappDeliverySummary? watchWhatsappDelivery(
  WidgetRef ref,
  int incidentId,
  List<IncidentComment> comments,
  int index,
) {
  final comment = comments[index];
  bool eligible(IncidentComment c) =>
      c.id > 0 &&
      c.incidentId == incidentId &&
      !c.isSystemMessage &&
      !c.isPendingLocal &&
      !c.isFailedLocal;
  if (incidentId <= 0 || !eligible(comment)) return null;
  final org = ref.watch(currentOrganizationProvider);
  if (org == null ||
      !canReadIncidentWhatsapp(ref.watch(permissionStateProvider)) ||
      ref.watch(isOfflineProvider)) {
    return null;
  }
  final scope = (
    incident: incidentId,
    org: org,
    session: ref.watch(tenantSessionProvider),
  );
  const size = 60;
  final start = index ~/ size * size;
  final ids = comments
      .getRange(start, (start + size).clamp(0, comments.length))
      .where(eligible)
      .map((c) => c.id)
      .join(',');
  final previous = ref.watch(_lastDeliveries(scope));
  return ref.watch(
    _deliveryPage((scope: scope, ids: ids)).select(
      (result) => result.hasValue
          ? result.requireValue[comment.id]
          : previous[comment.id],
    ),
  );
}
