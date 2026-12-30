import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../services/base_api_service.dart';
import '../services/tenant_service.dart';

/// Данные открытого экрана принадлежат конкретному серверу и входу.
/// Смена сотрудника в той же организации также завершает этот сеанс.
final billingReadScopeProvider = Provider.autoDispose((ref) => (
  dio: ref.watch(dioProvider),
  session: ref.watch(tenantSessionProvider),
  organization: ref.watch(currentOrganizationProvider),
  owner: ref.watch(offlineIdentityProvider),
));
