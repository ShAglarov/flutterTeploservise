import 'package:flutter/material.dart';

import '../services/resource_billing_service.dart';
import '../utils/app_theme.dart';

/// Показывает исключённые ЛС именно из расчётного снимка. Повторный запрос
/// после проведения мог бы дать новый набор ошибок и другую сумму.
Future<void> showSkippedCharges(BuildContext context, BillingRow snapshot) {
  final skipped = billingRows(snapshot['skipped']);
  final count = snapshot['skipped_count'] ?? skipped.length;
  return showDialog<void>(
    context: context,
    builder: (ctx) => _SkippedChargesDialog(
      skipped: skipped,
      count: count,
    ),
  );
}

class _SkippedChargesDialog extends StatefulWidget {
  final List<BillingRow> skipped;
  final Object count;

  const _SkippedChargesDialog({
    required this.skipped,
    required this.count,
  });

  @override
  State<_SkippedChargesDialog> createState() => _SkippedChargesDialogState();
}

class _SkippedChargesDialogState extends State<_SkippedChargesDialog> {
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
        isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final reasonInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final badgeBg =
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFEFF6FF);
    final badgeBorder =
        isDark ? const Color(0xFF3B82F6) : const Color(0xFF93C5FD);
    final badgeInk =
        isDark ? const Color(0xFFBFDBFE) : const Color(0xFF0052B4);
    final closeBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    return Dialog(
      backgroundColor: dialogBg,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 12 : 24,
        vertical: isNarrow ? 14 : 24,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: dialogBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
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
                'Пропущено ЛС · ${widget.count}',
                softWrap: true,
                style: (theme.textTheme.titleLarge ?? baseBody).copyWith(
                  fontSize: isNarrow ? 17.5 : 19,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                  color: titleInk,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Divider(height: 1, thickness: 1, color: dividerColor),
            Flexible(
              child: Scrollbar(
                controller: _scrollCtrl,
                thumbVisibility: true,
                child: ListView.separated(
                  controller: _scrollCtrl,
                  shrinkWrap: true,
                  padding: EdgeInsets.fromLTRB(
                    isNarrow ? 14 : 20,
                    6,
                    isNarrow ? 16 : 22,
                    10,
                  ),
                  itemCount: widget.skipped.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    thickness: 1,
                    color: dividerColor,
                  ),
                  itemBuilder: (_, index) {
                    final row = widget.skipped[index];
                    final account = row['account_number'] ?? row['account_id'];
                    final house =
                        row['location_name'] ?? 'Дом №${row['location_id']}';
                    final message =
                        row['message']?.toString() ?? 'Требуется проверка';

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 5,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '$house',
                                softWrap: true,
                                style: baseBody.copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                  color: titleInk,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: badgeBorder),
                                ),
                                child: Text(
                                  'ЛС $account',
                                  softWrap: true,
                                  style: baseBody.copyWith(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    height: 1.25,
                                    color: badgeInk,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          SelectableText(
                            message,
                            style: baseBody.copyWith(
                              fontSize: 13,
                              height: 1.38,
                              color: reasonInk,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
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

class SkippedChargesReport extends StatelessWidget {
  final BillingRow snapshot;
  const SkippedChargesReport(this.snapshot, {super.key});

  @override
  Widget build(BuildContext context) {
    final count = snapshot['skipped_count'];
    if (count is! int || count == 0) return const SizedBox.shrink();
    return TextButton.icon(
      onPressed: () => showSkippedCharges(context, snapshot),
      icon: const Icon(Icons.assignment_late_outlined),
      label: Text('Отчёт о пропусках ($count)'),
    );
  }
}
