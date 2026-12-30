import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/permission_service.dart';
import '../../services/sber_connection_service.dart';
import '../../services/tenant_service.dart';
import 'sber_connection_screen.dart';

/// Only used for a confirmed, organization-specific bank setup response.
/// A transport failure or denial must never offer an alternative payment.
class QrBankNotice extends ConsumerWidget {
  const QrBankNotice({super.key, this.onSettingsClosed});

  final VoidCallback? onSettingsClosed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(
            Icons.account_balance_outlined,
            size: 38,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 12),
          Text(
            'Банковская сверка по QR не подключена',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          if (canManageSber(
            ref.watch(permissionStateProvider),
            hasUk: ref.watch(currentOrganizationFunctionProvider).hasUk,
          )) ...[
            OutlinedButton.icon(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SberConnectionScreen(),
                  ),
                );
                if (context.mounted) onSettingsClosed?.call();
              },
              icon: const Icon(Icons.account_balance_outlined),
              label: const Text(
                'Подключить СберБизнес',
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 16),
          ],
          const Text(
            'Здесь появятся переводы из банковской выписки, '
            'которые нужно сопоставить со счетами вручную.',
          ),
          const SizedBox(height: 16),
          DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Как проверить оплату',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Сверьте поступление с выпиской банка вручную. '
                    'Сканирование кода и снимок чека не подтверждают зачисление.',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Автоматическая сверка доступна только после подключения '
                    'выписки организации.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
