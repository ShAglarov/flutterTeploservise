import 'package:flutter/widgets.dart';

import 'finance_api.dart';
import 'finance_sync.dart';

/// У кассовых экранов есть своя очередь чтений. При обрыве сети
/// первый сигнал с сервера должен обойти зависший запрос из старой сети.
mixin CashReadRecovery<T extends StatefulWidget>
    on State<T>, FinanceLiveState<T> {
  FinanceSync? _sync;
  bool _missed = false;

  void _rememberDisconnect() {
    if (_sync?.offline == true) _missed = true;
  }

  void watchCashReads(FinanceApi api, void Function(bool recovered) reload) {
    final sync = financeSyncFor(api);
    if (!identical(_sync, sync)) {
      _sync?.removeListener(_rememberDisconnect);
      _sync = sync;
      _missed = sync?.offline ?? false;
      sync?.addListener(_rememberDisconnect);
    }
    // Одно лишь появление сетевого интерфейса не подтверждает связь
    // с сервером. Ждём обычный сигнал /changes после проверки доступа.
    watchFinance(api, () {
      if (sync == null) return;
      final recovered = _missed && !sync.offline;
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
