part of 'screens.dart';

// Only editable input belongs here. No attachment, server card, authorization
// decision, request queue or API callback is persisted.
String? _draftKey(
  _Session session,
  String kind,
  int incident,
  _Json p, {
  int? related,
  String? localUuid,
}) {
  final scope = session.identity;
  if (scope.org == null ||
      scope.org! <= 0 ||
      scope.user == null ||
      scope.user! <= 0 ||
      scope.org != session.info['organization_id'] ||
      scope.folder == 'guest' ||
      incident <= 0 && localUuid == null) {
    return null;
  }
  // Use the existing encrypted autosave and keep all previously issued keys.
  // Only provisional estimates need a UUID before the server assigns an ID.
  if (localUuid != null) {
    return 'ui/purchases/${scope.folder}/${scope.org}/${scope.user}/estimate/$localUuid';
  }
  return [
    'finance_purchase_v1',
    scope.folder,
    scope.org,
    scope.user,
    kind,
    incident,
    p['id'] ?? 0,
    p['revision'] ?? 0,
    related ?? 0,
  ].join('_');
}

Future<void> _deleteDraft(String key) =>
    SecureStorageService.synchronized(() => appSecureStorage.delete(key: key));

// A confirmed result may arrive via a later GET, after the form was closed.
// Only touch the current user's draft for the exact order and revision.
Future<void> _clearAfterDecision(
  _Session session,
  _Json p, {
  bool submitted = false,
}) async {
  final status = p['status'];
  final kinds = [
    if (const {
      'purchased',
      'reimbursement',
      'deferred',
      'revoked',
      'cancelled',
      'returned',
    }.contains(status))
      'buy',
    if (submitted || status == 'cancelled') 'estimate',
  ];
  for (final kind in kinds) {
    final key = _draftKey(session, kind, p['incident_id'], p);
    if (key == null) continue;
    try {
      await _deleteDraft(key);
    } catch (_) {
      // Keep the server outcome authoritative. A later card read can retry cleanup.
    }
  }
}

class _Draft {
  _Draft(this.key, this.version, this.snapshot) {
    _lifecycle = AppLifecycleListener(onInactive: () => unawaited(flush()));
  }

  String? key;
  final int? version;
  final _Json Function() snapshot;
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  bool _dirty = false;
  bool _closed = false;
  bool _disposed = false;
  bool _ready = false;
  final message = ValueNotifier<String>(
    'Черновик сохраняется только на этом устройстве.',
  );

  void _report(String text) {
    if (!_disposed && !_closed) message.value = text;
  }

  Future<_Json?> restore(
    BuildContext context,
    Future<void> Function() verify, {
    String? pendingKey,
  }) async {
    final id = key;
    if (id == null) {
      _report(
        'Локальное сохранение недоступно. Не закрывайте форму до отправки.',
      );
      return null;
    }
    _Json? stored;
    try {
      final raw = await SecureStorageService.synchronized(() async {
        final value = await appSecureStorage.read(key: id);
        // Keep the original UUID key until the user discards or submits the
        // draft. Never rename it based on a reused temporary incident number.
        if (value != null || pendingKey == null || pendingKey == id) {
          return value;
        }
        final pending = await appSecureStorage.read(key: pendingKey);
        if (pending != null) key = pendingKey;
        return pending;
      });
      if (raw != null) stored = jsonDecode(raw) as _Json;
    } catch (_) {
      _report(
        'Не удалось прочитать защищённое хранилище. Локальное сохранение недоступно.',
      );
      return null;
    }
    if (!context.mounted) return null;
    if (stored == null) {
      _ready = true;
      return null;
    }
    final compatible =
        stored['version'] == version && stored['fields'] is _Json;
    final choice = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        scrollable: true,
        actionsOverflowButtonSpacing: 8,
        insetPadding: const EdgeInsets.all(16),
        title: Text(
          compatible ? 'Восстановить черновик?' : 'Карточка изменилась',
        ),
        content: Text(
          compatible
              ? 'На устройстве остались незавершённые данные. Проверьте их перед отправкой. Восстановление не проводит оплату.'
              : 'Данные старой версии нельзя применить к обновлённой закупке. Удалите их или вернитесь к карточке.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Назад'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Удалить черновик'),
          ),
          if (compatible)
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Восстановить'),
            ),
        ],
      ),
    );
    if (!context.mounted) return null;
    if (choice == null) {
      Navigator.pop(context);
      return null;
    }
    if (!choice) {
      try {
        await _deleteDraft(key!);
        key = id;
        _ready = true;
      } catch (_) {
        _report(
          'Не удалось удалить черновик. Локальное сохранение недоступно.',
        );
      }
      return null;
    }
    await verify();
    if (!context.mounted) return null;
    _ready = true;
    _report('Черновик восстановлен. Проверьте данные перед отправкой.');
    return stored['fields'] as _Json;
  }

  void changed() {
    if (!_ready || _closed || _disposed) return;
    _dirty = true;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 350), () => unawaited(flush()));
  }

  Future<void> flush({bool force = false}) async {
    _timer?.cancel();
    if (!_ready || _closed || (!_dirty && !force)) return;
    _dirty = false;
    try {
      final value = jsonEncode({'version': version, 'fields': snapshot()});
      await SecureStorageService.synchronized(
        () => appSecureStorage.write(key: key!, value: value),
      );
      _report('Черновик сохранён на устройстве.');
    } catch (_) {
      _dirty = true;
      _report(
        'Не удалось сохранить черновик на устройстве. Не закрывайте форму.',
      );
    }
  }

  Future<bool> clear() async {
    _timer?.cancel();
    _closed = true;
    if (key == null) return true;
    try {
      // FIFO also orders this delete after any in-flight save.
      await _deleteDraft(key!);
      return true;
    } catch (_) {
      _closed = false;
      _report('Не удалось удалить черновик с устройства.');
      return false;
    }
  }

  void dispose() {
    _disposed = true;
    _lifecycle.dispose();
    unawaited(flush());
    message.dispose();
  }
}

class _DraftNotice extends StatelessWidget {
  const _DraftNotice(this.draft);
  final _Draft draft;

  Future<void> _discard(BuildContext context) async {
    final discard = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        scrollable: true,
        actionsOverflowButtonSpacing: 8,
        insetPadding: const EdgeInsets.all(16),
        title: const Text('Удалить черновик?'),
        content: const Text(
          'Введённые данные на устройстве будут потеряны. Закупка на сервере останется без изменений.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Продолжить ввод'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (!context.mounted || discard != true) return;
    final cleared = await draft.clear();
    if (context.mounted && cleared) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ValueListenableBuilder(
        valueListenable: draft.message,
        builder: (_, text, _) => _Hint(
          text,
          warning: !draft._ready || text.startsWith('Не удалось'),
        ),
      ),
      if (draft._ready)
        TextButton.icon(
          onPressed: () => _discard(context),
          icon: const Icon(Icons.delete_outline),
          label: const Text('Удалить черновик'),
        ),
    ],
  );
}

Future<_Json> _verifyAccess(_Session session, String permission) async {
  final current = await session.api.getFresh('/context') as _Json;
  if (current['organization_id'] != session.info['organization_id'] ||
      current['enabled'] == false ||
      !session.can(permission) ||
      !(current['permissions'] as List).contains(permission)) {
    throw const _Validation('Полномочия изменились. Откройте закупки заново.');
  }
  return current;
}

Future<_Json> _verifyOrder(
  _Session session,
  _Json p,
  String action, {
  bool forControl = false,
}) async {
  final fresh = await session.api.getFresh('/purchases/${p['id']}') as _Json;
  final sameOrder =
      fresh['id'] == p['id'] && fresh['incident_id'] == p['incident_id'];
  if (sameOrder && forControl && fresh['control_id'] != null) {
    throw const _Validation(_controlled);
  }
  if (!sameOrder ||
      fresh['version'] != p['version'] ||
      fresh['revision'] != p['revision'] ||
      !(fresh['actions'] as List).contains(action) ||
      (action == 'buy' &&
          (fresh['status'] != 'approved' ||
              fresh['has_act'] != true ||
              fresh['buyer_id'] != p['buyer_id'] ||
              (session.identity.user != null &&
                  fresh['buyer_id'] != session.identity.user) ||
              (fresh['deadline'] != null &&
                  (fresh['deadline'] as String).compareTo(fresh['today']) <
                      0) ||
              fresh['limit_cents'] != p['limit_cents'] ||
              fresh['decision']?['method'] != p['decision']?['method']))) {
    throw const _Validation(
      'Закупка изменилась. Вернитесь к карточке и проверьте решение.',
    );
  }
  return fresh;
}
