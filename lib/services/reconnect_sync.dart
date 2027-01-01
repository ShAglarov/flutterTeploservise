import 'outbox_sync_service.dart';
import 'queue_authorization.dart';
import 'request_priority.dart';
import 'sync_worker.dart';

/// На старте очереди Drift и проверка доступа ещё не видны планировщику
/// как запись. Даём им короткую фору перед следующей страницей прогрева.
/// Ограничивается только приоритет. Запрос, его результат и блокировка
/// от параллельной отправки сохраняются до фактического завершения.
Future<void> prioritizeQueueRecovery(
  RequestPriority priority,
  Future<void> Function() drain,
) async {
  late final Future<void> completed;
  await priority.runLive(() {
    completed = Future<void>.sync(drain);
    return completed.timeout(
      const Duration(milliseconds: 500),
      onTimeout: () {},
    );
  });
  await completed;
}

/// Одна смена состояния сети может разблокировать целую цепочку зависимостей.
/// Сначала публикуем локальные сущности с временными ID. Операции кассы и
/// вложения получают серверные ID прежде, чем попадают в следующий запрос.
/// Повтор с сохранённым ключом разрешён только при обрыве. Ответы 409 с
/// Retry-After и ошибки валидации остаются на штатном расписании очереди.
Future<int> syncAfterReconnect({
  required SyncWorker worker,
  required OutboxSyncService sender,
  required bool Function() isCurrent,
  QueueAuthorization? authorization,
  Duration initialDelay = const Duration(milliseconds: 600),
}) async {
  bool ready() => isCurrent() && (authorization?.canSend ?? true);
  var total = 0;
  var interruptions = 0;
  // Обычно хватает одного прохода и проверки пустых очередей. Ограничение
  // важно, если оператор добавляет новые записи во время отправки.
  for (var pass = 0; pass < 16 && isCurrent(); pass++) {
    await Future.wait([worker.whenIdle, sender.whenIdle]);
    var created = 0;
    var submitted = 0;
    var interrupted = false;
    if (ready()) {
      created = await worker.syncPending(bypassOfflineCheck: true);
      total += created;
      interrupted = worker.interruptedByNetwork;
    }
    if (!interrupted && ready()) {
      submitted = await sender.syncPending(bypassOfflineCheck: true);
      total += submitted;
      interrupted = sender.interruptedByNetwork;
    }
    if (!isCurrent()) break;
    // Пока ждали Drift, whenIdle или ответ сервера, другой экран мог
    // временно закрыть доступ. После проверки перечитываем обе очереди
    // с начала, сохраняя зависимости, ключи и время следующей попытки.
    if (authorization != null && !authorization.canSend) {
      if (!await authorization.waitForRecheck()) break;
      if (!interrupted) continue;
    }
    if (!interrupted) {
      if (created + submitted == 0) break;
      continue;
    }
    if (++interruptions > 6) break;
    final delay = initialDelay * (1 << (interruptions - 1).clamp(0, 3));
    await Future<void>.delayed(delay);
  }
  return total;
}
