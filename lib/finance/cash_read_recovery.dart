import 'package:flutter/widgets.dart';

import 'finance_api.dart';
import 'finance_sync.dart';

/// У кассовых экранов есть своя очередь чтений. При обрыве сети
/// первый сигнал с сервера должен обойти зависший запрос из старой сети.
mixin CashReadRecovery<T extends StatefulWidget>
    on State<T>, FinanceLiveState<T> {
  FinanceSync? _sync;
  bool _missed = false;
  int _resumeEpoch = 0;

  void _rememberDisconnect() {
    if (_sync?.offline == true) _missed = true;
  }

  void watchCashReads(FinanceApi api, void Function(bool recovered) reload) {
    final sync = financeSyncFor(api);
    if (!identical(_sync, sync)) {
      _sync?.removeListener(_rememberDisconnect);
      _sync = sync;
      _missed = sync?.offline ?? false;
      _resumeEpoch = sync?.resumeEpoch ?? 0;
      sync?.addListener(_rememberDisconnect);
    }
    // Одно лишь появление сетевого интерфейса не подтверждает связь
    // с сервером. Ждём обычный сигнал /changes после проверки доступа.
    watchFinance(api, () {
      if (sync == null) return;
      // ОС могла приостановить чтение без сигнала потери сети.
      final resumed = _resumeEpoch != sync.resumeEpoch;
      _resumeEpoch = sync.resumeEpoch;
      final recovered = (_missed || resumed) && !sync.offline;
      _missed = sync.offline;
      reload(recovered);
    });
  }

  @override
  void dispose() {
    _sync?.removeListener(_rememberDisconnect);
    super.dispose();
  }
}
