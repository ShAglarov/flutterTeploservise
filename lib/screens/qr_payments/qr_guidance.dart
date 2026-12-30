import 'package:flutter/material.dart';

/// Only used for a confirmed, organization-specific bank setup response.
/// A transport failure or denial must never offer an alternative payment.
class QrBankNotice extends StatelessWidget {
  const QrBankNotice({
    super.key,
    this.onReceipt,
    this.hasDebt,
    this.hasInvoice = false,
  });

  final VoidCallback? onReceipt;

  /// Null on the organization-wide review screen.
  final bool? hasDebt;
  final bool hasInvoice;

  @override
  Widget build(BuildContext context) {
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
          if (hasInvoice)
            const Text(
              'Для этого документа уже выставляли счёт. Проверьте выписку '
              'перед новой оплатой. Если перевод отправлен, не используйте '
              'QR-код в обычной квитанции повторно.',
            )
          else if (hasDebt == false)
            const Text(
              'По документу нет долга. Обновите его, если появились начисления.',
            )
          else if (hasDebt == true) ...[
            const Text(
              'Откройте «Чек». Покажите плательщику QR-код в обычной квитанции '
              'рядом с суммой «К оплате» или «Остаток».',
            ),
            const SizedBox(height: 10),
            const Text(
              'В приложении банка нужно отсканировать код, проверить '
              'получателя и сумму, затем подтвердить перевод.',
            ),
            if (onReceipt != null) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onReceipt,
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text(
                  'Открыть квитанцию',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ] else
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

Future<void> showPaymentHelp(BuildContext context, {required bool desktop}) {
  final receipt = desktop ? 'Выдать чек' : 'Чек';
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Как принять оплату',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            for (final (icon, title, hint) in [
              (
                Icons.qr_code_rounded,
                'Оплата по QR',
                'Если выписка подключена, проверьте сумму и нажмите '
                    '«Получить QR-код». Покажите его плательщику. '
                    'Дождитесь статуса «Оплата зачислена в кассу».',
              ),
              (
                Icons.receipt_long_outlined,
                receipt,
                'Если выписка не подключена, найдите в квитанции код '
                    'рядом с суммой «К оплате» или «Остаток». '
                    'Проверьте поступление в банке вручную.',
              ),
              (
                Icons.payments_outlined,
                'Принять оплату',
                'Для денег, которые вы уже получили. Сначала проверьте историю '
                    'платежей, чтобы дважды не записать один перевод.',
              ),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                titleAlignment: ListTileTitleAlignment.top,
                leading: Icon(
                  icon,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text(title),
                subtitle: Text(hint),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Понятно'),
            ),
          ],
        ),
      ),
    ),
  );
}
