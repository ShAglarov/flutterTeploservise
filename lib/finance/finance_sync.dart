import 'dart:async';
import 'package:flutter/material.dart';
import 'finance_api.dart';

/// Lives only as long as the authenticated API instance.
abstract class FinanceSync extends ChangeNotifier {
  final _events = StreamController<void>.broadcast();
  Stream<void> get changes => _events.stream;
  void changed() {
    if (!_events.isClosed) _events.add(null);
  }

  /// Reading this does not initiate a request or acknowledge a write.
  int get resumeEpoch => 0;
  bool get offline;
  DateTime? get snapshotTime;

  /// Existing integrations without per-query timestamps remain conservative.
  DateTime? snapshotFor(Iterable<String> keys) => snapshotTime;
  bool get denied;
  int get pending;
  Future<Map<String, dynamic>?> readDraft(String key);
  Future<void> saveDraft(String key, Map<String, dynamic> value);
  Future<void> deleteDraft(String key);
  void openQueue(BuildContext context);
  void reconnect();
  @override
  void dispose() {
    _events.close();
    super.dispose();
  }
}

final _bindings = Expando<FinanceSync>();
void bindFinanceSync(FinanceApi api, FinanceSync sync) => _bindings[api] = sync;
FinanceSync? financeSyncFor(FinanceApi api) => _bindings[api];
bool financeIsOffline(FinanceApi api) => financeSyncFor(api)?.offline ?? false;

mixin FinanceLiveState<T extends StatefulWidget> on State<T> {
  FinanceSync? _financeSync;
  StreamSubscription<void>? _financeSubscription;
  FutureOr<void> Function()? _financeCallback;
  bool _updatingFinance = false;
  bool _anotherFinanceUpdate = false;

  /// Call from build. Refresh data in place and preserve unsaved forms.
  void watchFinance(FinanceApi api, FutureOr<void> Function() onChanged) {
    _financeCallback = onChanged;
    final next = financeSyncFor(api);
    if (identical(_financeSync, next)) return;
    _financeSubscription?.cancel();
    _financeSync = next;
    _financeSubscription = next?.changes.listen((_) async {
      if (!mounted || next != _financeSync) return;
      if (_updatingFinance) {
        _anotherFinanceUpdate = true;
        return;
      }
      _updatingFinance = true;
      try {
        do {
          _anotherFinanceUpdate = false;
          if (!mounted || next != _financeSync) return;
          try {
            await _financeCallback?.call();
          } catch (_) {
            // The screen owns its transient error and will refresh on reconnect.
          }
        } while (_anotherFinanceUpdate);
      } finally {
        _updatingFinance = false;
      }
    });
  }

  @override
  void dispose() {
    _financeSubscription?.cancel();
    _financeSync = null;
    _financeCallback = null;
    super.dispose();
  }
}

class FinanceSyncBar extends StatelessWidget {
  const FinanceSyncBar({super.key, required this.api, this.keys = const []});
  final FinanceApi api;
  final Iterable<String> keys;

  @override
  Widget build(BuildContext context) {
    final sync = financeSyncFor(api);
    if (sync == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final time = sync.snapshotFor(keys)?.toLocal();
        final count = sync.pending;
        if (!sync.offline && !sync.denied && count == 0 && time == null) {
          return const SizedBox.shrink();
        }
        final stamp = time == null
            ? ''
            : ' · ${MaterialLocalizations.of(context).formatShortDate(time)} ${TimeOfDay.fromDateTime(time).format(context)}';
        return Material(
          color: Theme.of(context).colorScheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                if (sync.denied)
                  const Text('Доступ изменился. Откройте раздел заново.')
                else ...[
                  if (sync.offline || time != null)
                    Text(
                      '${sync.offline ? "Без сети" : "Сохранённые данные"}$stamp',
                    ),
                  if (count > 0)
                    TextButton(
                      onPressed: () => sync.openQueue(context),
                      child: Text('На проверке · $count'),
                    ),
                  if (sync.offline || time != null)
                    TextButton(
                      onPressed: sync.reconnect,
                      child: const Text('Обновить'),
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
