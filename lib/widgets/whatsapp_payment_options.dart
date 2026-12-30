import 'package:flutter/material.dart';

import '../models/whatsapp_broadcast_models.dart';
import '../utils/money_format.dart';

class WhatsappPaymentOptions extends StatelessWidget {
  const WhatsappPaymentOptions({
    super.key,
    required this.mode,
    required this.onChanged,
    required this.preview,
    required this.loading,
    required this.error,
    required this.onRefresh,
  });

  final WhatsappPaymentMode mode;
  final ValueChanged<WhatsappPaymentMode>? onChanged;
  final WhatsappPreviewResponse? preview;
  final bool loading;
  final String? error;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final result = preview;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: colors.primary.withValues(alpha: 0.06),
        border: Border.all(color: colors.primary.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text('Что получит житель', style: theme.textTheme.titleSmall),
          SegmentedButton<WhatsappPaymentMode>(
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: const Color(0xff087466),
              selectedForegroundColor: Colors.white,
            ),
            segments: [
              for (final option in WhatsappPaymentMode.values)
                ButtonSegment(
                  value: option,
                  label: Text(
                    option.label,
                    key: Key('wa_${option.purpose}'),
                    textAlign: TextAlign.center,
                  ),
                  icon: Icon(
                    option == WhatsappPaymentMode.image
                        ? Icons.qr_code_2_rounded
                        : Icons.link_rounded,
                  ),
                ),
            ],
            showSelectedIcon: false,
            selected: {mode},
            onSelectionChanged: onChanged == null
                ? null
                : (value) => onChanged!(value.single),
          ),
          Text(
            mode == WhatsappPaymentMode.image
                ? 'Житель сможет сохранить картинку и открыть QR-код в приложении банка.'
                : 'Ссылка на личный QR-код действует до 7 дней. После оплаты или изменения суммы код исчезнет.',
            style: theme.textTheme.bodyMedium,
          ),
          Text(
            'Услуги и долг — из последней квитанции. После подтверждения банком оплата появится в кассе и платёжных документах.',
            style: theme.textTheme.bodySmall,
          ),
          if (loading) const LinearProgressIndicator(),
          if (error != null) ...[
            Text(error!, style: TextStyle(color: colors.error)),
            OutlinedButton.icon(
              key: const Key('wa_payment_retry'),
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Проверить ещё раз'),
            ),
          ],
          if (result != null) ...[
            const Divider(height: 1),
            _PaymentTotals(preview: result),
            if (result.samples.isNotEmpty)
              _PaymentExample(result.samples.first),
          ],
        ],
      ),
    );
  }
}

class _PaymentTotals extends StatelessWidget {
  const _PaymentTotals({required this.preview});
  final WhatsappPreviewResponse preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final exclusions = preview.paymentExcluded;
    final skipped = <String>[
      if (exclusions != null) ...[
        if (exclusions.noDebt > 0)
          'нет актуального долга — ${exclusions.noDebt}',
        if (exclusions.contact > 0)
          'нужно уточнить номер — ${exclusions.contact}',
        if (exclusions.review > 0) 'платёж на проверке — ${exclusions.review}',
      ],
      if (preview.unsubscribedCount > 0)
        'отписка — ${preview.unsubscribedCount}',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(
          preview.activeRecipients > 0
              ? 'Получателей — ${preview.activeRecipients} · ${formatRubForUi(preview.totalDebt)}'
              : 'Нет получателей с подтверждённым долгом',
          style: theme.textTheme.titleSmall,
        ),
        Text(
          'Только основные номера и телефоны из подтверждённых кабинетов жильцов. Номера, связанные с несколькими счетами, пропускаем.',
          style: theme.textTheme.bodySmall,
        ),
        if (skipped.isNotEmpty)
          Text(
            'Исключены (${skipped.join(', ')}).',
            style: theme.textTheme.bodySmall,
          ),
      ],
    );
  }
}

class _PaymentExample extends StatelessWidget {
  const _PaymentExample(this.sample);
  final WhatsappPreviewSample sample;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Text(
            'Пример для ЛС ${sample.accountNumber ?? sample.accountId}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
          if (sample.greetingMessage?.isNotEmpty == true) ...[
            Text(sample.greetingMessage!),
            Text('После подтверждения', style: theme.textTheme.labelLarge),
          ],
          Text(sample.renderedMessage),
        ],
      ),
    );
  }
}

Future<bool> confirmWhatsappPayment(
  BuildContext context, {
  required WhatsappPaymentMode mode,
  required WhatsappPreviewResponse preview,
  required String audience,
  required bool dryRun,
}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        dryRun ? 'Запустить тест?' : 'Отправить приглашения к оплате?',
      ),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Text(audience),
          _PaymentTotals(preview: preview),
          Text(
            dryRun
                ? 'В тестовом режиме сообщения жильцам не уйдут.'
                : 'Каждый получит личное сообщение с перечнем услуг, суммой долга и ${mode == WhatsappPaymentMode.image ? 'QR-кодом' : 'ссылкой на QR-код'}. Перед отправкой Pulse ещё раз проверит долг.',
          ),
          if (preview.samples.isNotEmpty)
            _PaymentExample(preview.samples.first),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Отмена'),
        ),
        FilledButton(
          key: const Key('wa_payment_confirm'),
          onPressed: () => Navigator.pop(context, true),
          child: Text(dryRun ? 'Запустить тест' : 'В очередь'),
        ),
      ],
    ),
  );
  return answer == true;
}
