part of 'finance_api.dart';

/// Only records which the server can de-duplicate or version-check may
/// be submitted from the queue. No background job replays these commands.
class _PendingFinance {
  _PendingFinance(this.owner);
  final _LocalFinance owner;
  static const _prefix = 'draft/';
  // Protect read -> check -> persist across successive sessions in this isolate.
  static final _claims = <String>{};
  int count = 0;

  Future<void> refreshCount() async {
    try {
      final keys = await owner.drafts.keys(_prefix);
      owner._guard();
      count = keys.length;
      owner.notify();
    } catch (_) {
      // Locked storage is not evidence that the queue is empty.
    }
  }

  static const _titles = {
    'journal': 'Операция журнала',
    'payroll': 'Расчёты с сотрудником',
    'bank': 'Сверка с банком',
    'receipts': 'Кассовая операция',
    'purchases': 'Закупка',
    'annual': 'Годовая отчётность',
    'building-year': 'Отчёт по дому',
    'tasks': 'Задачи',
    'accounts': 'Касса или счёт',
    'periods': 'Период учёта',
    'activity': 'Финансово-хозяйственная деятельность',
    'reports': 'Отчёт',
  };
  String _title(String path, String area) => switch (path) {
    '/journal/manual' => 'Ручная операция',
    '/journal/transfers' => 'Перевод между счетами',
    '/purchases' => 'Заявка на закупку',
    _ => _titles[area]!,
  };

  bool _allowed(String method, String path, Map body) {
    if (method == 'POST' &&
        const {
          '/journal/manual',
          '/journal/transfers',
          '/purchases',
        }.contains(path)) {
      final id = body['request_id'];
      return id is String && id.isNotEmpty;
    }
    return method == 'PUT' &&
        RegExp(r'^/purchases/[1-9]\d*$').hasMatch(path) &&
        body['version'] is int;
  }

  Future<Never> save(String method, String path, Object? data) async {
    owner._guard();
    owner._allowLocal(edit: true);
    if (owner.canEdit?.call() == false) {
      throw const FinanceOfflineException(
        'Нет права редактировать данные без сети.',
      );
    }
    final area = path.split('/')[1];
    if (_needsOnlineConfirmation(path) ||
        !_titles.containsKey(area) ||
        data is! Map ||
        data.isEmpty ||
        !const {'POST', 'PATCH', 'PUT'}.contains(method) ||
        RegExp(r'/(preview|check|seen|export|run|history)$').hasMatch(path)) {
      throw const FinanceOfflineException(
        'Для этого действия нужна связь с сервером. Операция не выполнена.',
      );
    }
    late final String key;
    try {
      final body = jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
      key = _prefix + _hash(jsonEncode([method, path, _ordered(body)]));
      if (!_claims.add(key)) {
        throw const FinanceOfflineException('Запись уже обрабатывается.');
      }
      try {
        final existing = await owner.drafts.read(key);
        owner._guard();
        if (existing == null) {
          await owner.drafts.write(key, {
            'method': method,
            'path': path,
            'data': body,
            'time': DateTime.now().toUtc().toIso8601String(),
            'status': 'draft',
            'requestKey': const Uuid().v4(),
          });
        } else if (existing['status'] != 'draft') {
          throw const FinanceOfflineException(
            'Сначала проверьте предыдущую попытку в очереди и журнале.',
          );
        }
      } finally {
        _claims.remove(key);
      }
    } on FinanceOfflineException {
      rethrow;
    } catch (_) {
      owner._guard();
      throw const FinanceOfflineException(
        'Не удалось сохранить черновик на устройстве. Операция не выполнена.',
      );
    }
    await refreshCount();
    owner._guard();
    throw const FinanceOfflineException(
      'Черновик сохранён на устройстве. Операция не проведена. После подключения проверьте её в очереди.',
      saved: true,
    );
  }

  Future<List<Map<String, dynamic>>> load() async {
    owner._guard();
    if (owner.offline) owner._allowLocal();
    final rows = <Map<String, dynamic>>[];
    for (final key in await owner.drafts.keys(_prefix)) {
      owner._guard();
      final row = await owner.drafts.read(key);
      if (row == null) continue;
      final path = row['path'] as String;
      final area = path.split('/')[1];
      final status = row['status'];
      // A killed process may have sent a command just before termination.
      final interrupted = status == 'sending' && !_claims.contains(key);
      rows.add({
        'key': key,
        'label': _title(path, area),
        'time': row['time'],
        'area': area,
        'status': interrupted ? 'unknown' : status,
        'data': row['data'],
        'attachments': 0,
        'canSubmit':
            status == 'draft' && _allowed(row['method'], path, row['data']),
      });
    }
    owner._guard();
    rows.sort((a, b) => (b['time'] as String).compareTo(a['time']));
    return rows;
  }

  Future<void> discard(String key) => _act(key, false);
  Future<void> submit(String key) => _act(key, true);

  Future<void> _act(String key, bool send) async {
    owner._guard();
    if (!key.startsWith(_prefix) || !_claims.add(key)) {
      throw StateError('Запись занята');
    }
    try {
      final row = await owner.drafts.read(key);
      owner._guard();
      if (row == null) throw StateError('Запись изменилась');
      if (!send) {
        if (owner.offline) owner._allowLocal(edit: true);
        await owner.drafts.remove(key);
        return;
      }
      final method = row['method'] as String;
      final path = row['path'] as String;
      if (row['status'] != 'draft' ||
          !_allowed(method, path, row['data']) ||
          owner.offline) {
        throw StateError('Проверьте исходные данные');
      }
      await owner.checkRights();
      owner._guard();
      final context = await owner.api._remote('GET', '/context');
      owner._guard();
      final purchase = path.startsWith('/purchases');
      final needed = purchase
          ? {'purchase.create'}
          : {'finance.read', 'finance.post'};
      if (context is! Map ||
          context['permissions'] is! List ||
          !needed.every((context['permissions'] as List).contains) ||
          context['organization_id'] != owner.org ||
          context['enabled'] != true ||
          owner.offline) {
        throw StateError('Раздел недоступен');
      }
      await owner.drafts.write(key, {...row, 'status': 'sending'});
      owner._guard();
      try {
        final result = await owner.api._remote(
          method,
          path,
          data: row['data'],
          requestKey: row['requestKey'],
        );
        owner._guard();
        final id = result is Map ? result[purchase ? 'id' : 'entry_id'] : null;
        if (id is! int ||
            id <= 0 ||
            purchase &&
                (result['version'] is! int ||
                    method == 'PUT' && path != '/purchases/$id')) {
          throw const FormatException('Нет подтверждения операции');
        }
        await owner.drafts.remove(key);
      } catch (e) {
        owner._guard();
        final status = e is DioException ? e.response?.statusCode : null;
        final blocked =
            e is DioException &&
            e.requestOptions.extra[offlineShortCircuitExtraKey] == true;
        await owner.drafts.write(key, {
          ...row,
          'status': blocked
              ? 'draft'
              : const {400, 403, 404, 409, 422}.contains(status)
              ? 'conflict'
              : 'unknown',
        });
        rethrow;
      } finally {
        if (!owner._disposed && !owner._blocked) {
          owner._serverRevision = null;
          owner._revision++;
          owner._served.clear();
          owner.changed();
        }
      }
    } finally {
      _claims.remove(key);
      await refreshCount();
    }
  }
}
