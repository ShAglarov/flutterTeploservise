part of 'sync_repository.dart';

typedef PendingNetworkGraph = ({
  List<NetworkNodeModel> pendingNodes,
  List<PipeSegmentModel> pendingSegments,
  List<String> deletedNodeUuids,
  List<String> deletedSegmentUuids,
});

const _networkOwner = '_network_org';
const _networkRequest = '_network_request';
const _networkAccepted = '_network_accepted';

bool _hasNetworkRequest(Map<String, dynamic> payload) =>
    payload.containsKey(_networkRequest) || payload[_networkAccepted] == true;

/// До первого POST изменения можно объединять. После него одному ключу
/// навсегда соответствуют то же тело и те же локальные версии отправленных строк.
class NetworkBatchCommand {
  final Map<String, dynamic> body;
  final Map<String, String?> sentNodes;
  final Map<String, String?> sentSegments;

  const NetworkBatchCommand(this.body, this.sentNodes, this.sentSegments);

  factory NetworkBatchCommand.fromJson(Map<String, dynamic> packet) => NetworkBatchCommand(
    Map<String, dynamic>.from(packet['body'] as Map),
    Map<String, String?>.from(packet['nodes'] as Map),
    Map<String, String?>.from(packet['segments'] as Map),
  );

  Map<String, dynamic> toJson() => {'body': body, 'nodes': sentNodes, 'segments': sentSegments};
}

class NetworkQueueSessionChanged extends StateError {
  NetworkQueueSessionChanged()
    : super('Сеанс изменился. Откройте карту нужной организации заново.');
}

extension NetworkQueue on SyncRepository {
  void checkNetworkSession(int session) {
    if (_retired || session != TenantService.sessionGeneration) {
      throw NetworkQueueSessionChanged();
    }
  }

  /// Захват и чтение графа выполняются в одной транзакции. Более поздние
  /// команды ждут разрешения ошибки предыдущей версии в очереди.
  Future<({PendingChangeDb change, PendingNetworkGraph? graph})?> claimNetworkBatch(
    int id,
    DateTime attemptedAt,
  ) => _db.transaction(() async {
    _ensureActive();
    final tasks = await _networkTasks();
    final row = tasks.where((t) => t.id == id).firstOrNull;
    if (row == null || row.syncStatus != 'pending') return null;
    final body = SyncRepository.decodePayload(row);
    if (body.containsKey(_networkOwner) &&
        body[_networkOwner] != TenantService.currentOrganizationId) {
      return null;
    }
    if (tasks.any(
      (t) =>
          t.id < id &&
          (t.syncStatus == 'syncing' || _hasNetworkRequest(SyncRepository.decodePayload(t))),
    )) {
      return null;
    }
    final claimed = await claimPending(id, attemptedAt);
    if (claimed == null) return null;
    PendingNetworkGraph? graph;
    if (body.containsKey(_networkRequest)) {
      // На повторе сервис читает сохранённое тело. Не подмешиваем даже
      // временно новые локальные изменения, пока не подтверждены предыдущие.
      graph = const (
        pendingNodes: <NetworkNodeModel>[],
        pendingSegments: <PipeSegmentModel>[],
        deletedNodeUuids: <String>[],
        deletedSegmentUuids: <String>[],
      );
    } else if (body[_networkAccepted] != true) {
      final current = await getPendingHeatingNetworkChanges();
      if (current.pendingNodes.isNotEmpty ||
          current.pendingSegments.isNotEmpty ||
          current.deletedNodeUuids.isNotEmpty ||
          current.deletedSegmentUuids.isNotEmpty) {
        graph = current;
      }
    }
    return (change: claimed, graph: graph);
  });

  Future<PendingChangeDb> _sendingNetworkTask(String? key) async {
    _ensureActive();
    final matches = (await _networkTasks()).where((t) {
      if (t.syncStatus != 'syncing') return false;
      final data = SyncRepository.decodePayload(t);
      final identity =
          data[SyncRepository.idempotencyField] ??
          'pc-${t.id}-${t.createdAt.millisecondsSinceEpoch}';
      return identity == key;
    });
    if (matches.length != 1) throw StateError('Не найдена отправляемая правка теплосети.');
    return matches.single;
  }

  Future<void> _writeNetworkTask(PendingChangeDb task, Map<String, dynamic> data) async {
    final changed =
        await (_db.update(_db.pendingChanges)
              ..where((t) => t.id.equals(task.id) & t.syncStatus.equals('syncing')))
            .write(PendingChangesCompanion(payload: Value(SyncRepository.encodePayload(data))));
    if (changed != 1) throw StateError('Задание теплосети изменилось.');
  }

  Future<NetworkBatchCommand> freezeNetworkRequest(String? key, NetworkBatchCommand candidate) =>
      _db.transaction(() async {
        final task = await _sendingNetworkTask(key);
        final data = SyncRepository.decodePayload(task);
        if (data.containsKey(_networkOwner) &&
            data[_networkOwner] != TenantService.currentOrganizationId) {
          throw NetworkQueueSessionChanged();
        }
        if (data.containsKey(_networkRequest)) {
          return NetworkBatchCommand.fromJson(data[_networkRequest] as Map<String, dynamic>);
        }
        data[_networkOwner] = TenantService.currentOrganizationId;
        data[_networkRequest] = candidate.toJson();
        await _writeNetworkTask(task, data);
        return candidate;
      });

  /// После подтверждения остаётся только доставка фото и осмотров. Не
  /// храним копию графа после завершения и не шлём его повторно из-за фото.
  Future<void> acceptNetworkRequest(String? key) async {
    final task = await _sendingNetworkTask(key);
    final data = SyncRepository.decodePayload(task)
      ..remove(_networkRequest)
      ..[_networkAccepted] = true;
    await _writeNetworkTask(task, data);
  }
}
