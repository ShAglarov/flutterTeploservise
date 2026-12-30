import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../repositories/offline_accounts.dart';
import '../services/tenant_service.dart';

// Временный ЛС не является адресом серверного запроса. Подписка на очередь
// отдаёт и начальное состояние, включая уже завершённое создание.
final confirmedAccountIdProvider = StreamProvider.autoDispose.family<int?, int>(
  (ref, id) async* {
    final session = ref.watch(tenantSessionProvider);
    final owner = ref.watch(offlineIdentityProvider);
    final accounts = ref.watch(offlineAccountsProvider);
    var first = true;
    await for (final changes in accounts.watchChanges()) {
      if (!first && !changes.contains(id)) continue;
      first = false;
      final resolved = await accounts.resolveId(id);
      if (!ref.mounted ||
          ref.read(tenantSessionProvider) != session ||
          owner != ref.read(offlineIdentityProvider)) {
        return;
      }
      if (resolved != null && resolved > 0) {
        yield resolved;
        return;
      }
      yield null;
    }
  },
  retry: (_, _) => null,
);
