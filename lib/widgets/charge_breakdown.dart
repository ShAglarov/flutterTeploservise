import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/meter_models.dart';
import '../services/base_api_service.dart';
import '../services/resource_billing_service.dart';
import '../utils/app_theme.dart';
import '../utils/error_message_mapper.dart';
import '../utils/meter_number.dart';
import 'ios_ui.dart';

String chargeLabel(BillingRow line) =>
    (line['label'] ??
            basicBillingServices[line['service']] ??
            line['service'] ??
            'Услуга')
        .toString();

String chargeMode(BillingRow line) {
  final mode = billingModeLabel(line['mode'], gap: line['gap']);
  final policy = line['policy_mode'] ?? line['policy'];
  return policy is String && policy != 'auto' ? '$mode · вручную' : mode;
}

/// Показываем сохранённый сервером снимок. Текущие цены и новые показания
/// не должны менять расшифровку уже выставленного документа.
class ChargeBreakdownCard extends StatelessWidget {
  final BillingRow line;
  final bool includeAccount;
  const ChargeBreakdownCard(
    this.line, {
    super.key,
    this.includeAccount = false,
  });

  @override
  Widget build(BuildContext context) {
    final automatic = MeterNumber.tryParse(line['auto_recalc']?.toString());
    final recalc = MeterNumber.tryParse(line['recalc']?.toString()) ?? automatic;
    final unit = line['unit'] ?? '';
    final resource = line['resource']?.toString() ?? '';
    final meters = billingRows(line['meters']);
    final rates = line['rates'] is List ? line['rates'] as List : const [];
    final notes = [
      if (line['volume'] != null) '${billingNumber(line['volume'])} $unit',
      if (rates.length > 1)
        for (final (i, rate) in rates.indexed)
          'Т${i + 1} ${billingNumber(rate)} ₽/$unit'
      else if (line['rate'] != null)
        'Тариф ${billingNumber(line['rate'])} ₽${unit == '' ? '' : '/$unit'}',
      if (line['heat_volume'] != null)
        'Подогрев ${billingNumber(line['heat_volume'])} Гкал × ${billingNumber(line['heat_rate'])} ₽/Гкал',
      if (line['house_volume'] != null)
        'ОДПУ ${billingNumber(line['house_volume'])} $unit',
      if (line['individual_volume'] != null)
        'Помещения ${billingNumber(line['individual_volume'])} $unit',
    ];
    return IosGlassCard(
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (includeAccount)
            Text(
              'ЛС ${line['account_number'] ?? line['account_id']}',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              Text(
                chargeLabel(line),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                billingNumber(line['amount'], money: true),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.accent(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          IosStatusPill(
            label: chargeMode(line),
            color: AppTheme.accent(context),
            maxLines: 2,
          ),
          if (line['formula'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SelectableText(line['formula'].toString()),
            ),
          if (notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                notes.join(' · '),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (recalc != null &&
              (!recalc.isZero || automatic?.isZero == false))
            Text(
              'Перерасчёт ${billingNumber(recalc, money: true)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          if (automatic != null && !automatic.isZero && recalc != automatic)
            Text('В том числе зачёт среднего ${billingNumber(automatic, money: true)}'),
          for (final credit in billingRows(line['reversed_estimates']))
            Text(
              'Зачтено за ${credit['period']} · ${billingNumber(credit['volume'])} $unit · ${billingNumber(credit['amount'], money: true)}',
            ),
          for (final m in meters) ...[
            const Divider(),
            Text(
              '${m['kind'] == 'collective' ? 'ОДПУ' : 'ПУ'} № ${m['serial'] ?? m['meter_id']}'
              '${m['reading_type'] == null ? '' : ' · ${MeterUiHelper.readingTypeLabel(m['reading_type'])}'}',
            ),
            Text(
              '${m['volume_mode'] == true ? 'Расход' : '${_values(m['prev'])} →'} ${_values(m['curr'])} '
              '${MeterUiHelper.unitLabel(resource, m['unit_code']?.toString())}'
              '${m['coeff'] == null ? '' : ' · К = ${billingNumber(m['coeff'])}'}'
              '${m['is_rollover'] == true ? ' · Переход через ноль' : ''}',
            ),
          ],
        ],
      ),
    );
  }

  String _values(Object? data) {
    if (data is! List) return billingNumber(data);
    if (data.isEmpty) return '—';
    return data.indexed
        .where((e) => e.$2 != null)
        .map(
          (e) =>
              '${data.length > 1 ? 'Т${e.$1 + 1} ' : ''}${billingNumber(e.$2)}',
        )
        .join(' / ');
  }
}

Future<void> showChargeBreakdown(
  BuildContext context,
  WidgetRef ref, {
  required int documentId,
  Object? snapshot,
  String? service,
  bool pending = false,
}) async {
  final api = snapshot is Map
      ? null
      : ResourceBillingService(ref.read(dioProvider));
  // Быстрый ответ из офлайн-кэша может прийти ещё до первого кадра диалога.
  // Создаём Future при построении FutureBuilder, когда он уже может подписаться.
  late final load = api == null
      ? Future.value(billingDetails(snapshot))
      : api
            .breakdown(documentId: documentId)
            .then((r) => billingDetails(r['charge_breakdown']));
  await showDialog<void>(
    context: context,
    builder: (ctx) => _ChargeBreakdownDialog(
      getLoad: () => load,
      service: service,
      pending: pending,
    ),
  );
}

class _ChargeBreakdownDialog extends StatefulWidget {
  final Future<Map<String, BillingRow>> Function() getLoad;
  final String? service;
  final bool pending;

  const _ChargeBreakdownDialog({
    required this.getLoad,
    required this.service,
    required this.pending,
  });

  @override
  State<_ChargeBreakdownDialog> createState() => _ChargeBreakdownDialogState();
}

class _ChargeBreakdownDialogState extends State<_ChargeBreakdownDialog> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final isNarrow = media.size.width < 420;

    final dialogBg =
        isDark ? AppTheme.effectiveDarkSurface : Colors.white;
    final dialogBorder =
        isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final dividerColor =
        isDark ? const Color(0xFF28324A) : const Color(0xFFE2E8F0);
    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final bodyInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final warnBg =
        isDark ? const Color(0xFF2E2212) : const Color(0xFFFFF7ED);
    final warnBorder =
        isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706);
    final warnInk =
        isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E);
    final errorInk =
        isDark ? const Color(0xFFFCA5A5) : const Color(0xFF991B1B);
    final closeBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    return Dialog(
      backgroundColor: dialogBg,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 12 : 24,
        vertical: isNarrow ? 16 : 24,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: dialogBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 540,
          maxHeight: media.size.height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                isNarrow ? 14 : 20,
                isNarrow ? 14 : 18,
                isNarrow ? 14 : 20,
                12,
              ),
              child: Text(
                'Расчёт начислений',
                softWrap: true,
                style: (theme.textTheme.titleLarge ?? baseBody).copyWith(
                  fontSize: isNarrow ? 17.5 : 19,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                  color: titleInk,
                ),
              ),
            ),
            Divider(height: 1, thickness: 1, color: dividerColor),
            Flexible(
              child: Scrollbar(
                controller: _scrollCtrl,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _scrollCtrl,
                  padding: EdgeInsets.fromLTRB(
                    isNarrow ? 14 : 20,
                    12,
                    isNarrow ? 16 : 22,
                    6,
                  ),
                  child: FutureBuilder<Map<String, BillingRow>>(
                    future: widget.getLoad(),
                    builder: (_, result) {
                      if (result.hasError) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            ErrorMessageMapper.map(result.error!),
                            softWrap: true,
                            style: baseBody.copyWith(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              height: 1.38,
                              color: errorInk,
                            ),
                          ),
                        );
                      }
                      if (!result.hasData) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: LinearProgressIndicator(),
                        );
                      }
                      final lines = result.data!.entries.where(
                        (e) => widget.service == null || widget.service == e.key,
                      );
                      if (lines.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'В документе нет сохранённой расшифровки для этой суммы.',
                            softWrap: true,
                            style: baseBody.copyWith(
                              fontSize: 13.5,
                              height: 1.38,
                              color: bodyInk,
                            ),
                          ),
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.pending)
                            Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: EdgeInsets.all(isNarrow ? 10 : 12),
                              decoration: BoxDecoration(
                                color: warnBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: warnBorder),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 1),
                                    child: Icon(
                                      Icons.info_outline_rounded,
                                      size: 18,
                                      color: warnInk,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Показан расчёт на сервере. Изменения из офлайн-очереди ещё не учтены.',
                                      softWrap: true,
                                      style: baseBody.copyWith(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        height: 1.38,
                                        color: warnInk,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          for (final line in lines)
                            ChargeBreakdownCard(line.value),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
            Divider(height: 1, thickness: 1, color: dividerColor),
            Padding(
              padding: EdgeInsets.fromLTRB(
                isNarrow ? 14 : 20,
                10,
                isNarrow ? 14 : 20,
                isNarrow ? 12 : 16,
              ),
              child: Align(
                alignment:
                    isNarrow ? Alignment.center : Alignment.centerRight,
                child: SizedBox(
                  width: isNarrow ? double.infinity : null,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: closeBg,
                      foregroundColor: Colors.white,
                      minimumSize: Size(isNarrow ? double.infinity : 112, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: baseLabel.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: const Text(
                      'Закрыть',
                      softWrap: true,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
