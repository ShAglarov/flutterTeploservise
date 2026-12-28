import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/pending_count_provider.dart';
import '../repositories/offline_outbox_repository.dart';
import '../utils/app_theme.dart';
import 'ios_ui.dart';
import 'sync_center_sheet.dart';

/// Обе очереди остаются в локальной базе сотрудника.
Future<bool> confirmLogout(BuildContext context, WidgetRef ref) async {
  final unsynced = ref.read(pendingCountsProvider).value?.unsynced ?? 0;
  final outbox = ref.read(outboxSummaryProvider).value ?? const OutboxSummary();

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => _LogoutConfirmDialog(
      hostContext: context,
      outboxUnsynced: outbox.unsynced,
      unsynced: unsynced,
    ),
  );
  return confirmed == true;
}

class _LogoutConfirmDialog extends StatefulWidget {
  final BuildContext hostContext;
  final int outboxUnsynced;
  final int unsynced;

  const _LogoutConfirmDialog({
    required this.hostContext,
    required this.outboxUnsynced,
    required this.unsynced,
  });

  @override
  State<_LogoutConfirmDialog> createState() => _LogoutConfirmDialogState();
}

class _LogoutConfirmDialogState extends State<_LogoutConfirmDialog> {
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
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = media.size.width < 420;
    final hasQueue = widget.outboxUnsynced > 0 || widget.unsynced > 0;

    final dialogBg =
        isDark ? AppTheme.effectiveDarkSurface : Colors.white;
    final dialogBorder =
        isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final dividerColor =
        isDark ? const Color(0xFF28324A) : const Color(0xFFE2E8F0);
    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final bodyInk =
        isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);

    // Высококонтрастные предупреждения в обеих темах
    final warnBg =
        isDark ? const Color(0xFF2E2212) : const Color(0xFFFFF7ED);
    final warnBorder =
        isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706);
    final warnInk =
        isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E);

    final dangerBg =
        isDark ? const Color(0xFF33181C) : const Color(0xFFFEF2F2);
    final dangerBorder =
        isDark ? const Color(0xFFEF4444) : const Color(0xFFDC2626);
    final dangerInk =
        isDark ? const Color(0xFFFECACA) : const Color(0xFF991B1B);

    final cancelBg =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final cancelBorder =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final cancelFg =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final queueBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
    const logoutBg = Color(0xFFB91C1C);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final cancelBtn = OutlinedButton(
      onPressed: () => Navigator.pop(context, false),
      style: OutlinedButton.styleFrom(
        backgroundColor: cancelBg,
        foregroundColor: cancelFg,
        side: BorderSide(color: cancelBorder, width: 1.2),
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: baseLabel.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          height: 1.2,
        ),
      ),
      child: const Text('Отмена', softWrap: true),
    );

    final queueBtn = hasQueue
        ? FilledButton.tonal(
            onPressed: () {
              Navigator.pop(context, false);
              showSyncCenterSheet(widget.hostContext);
            },
            style: FilledButton.styleFrom(
              backgroundColor: queueBg,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: baseLabel.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
            child: const Text('Открыть очередь', softWrap: true),
          )
        : null;

    final logoutBtn = FilledButton(
      onPressed: () => Navigator.pop(context, true),
      style: FilledButton.styleFrom(
        backgroundColor: logoutBg,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: baseLabel.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
      child: const Text('Выйти', softWrap: true),
    );

    return Dialog(
      backgroundColor: dialogBg,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 12 : 24,
        vertical: isNarrow ? 12 : 24,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: dialogBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 480,
          maxHeight: media.size.height * 0.90,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                isNarrow ? 14 : 20,
                isNarrow ? 12 : 18,
                isNarrow ? 14 : 20,
                12,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const IosSquircleIcon(
                    icon: Icons.logout_rounded,
                    color: logoutBg,
                    size: 34,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Выход',
                      softWrap: true,
                      style: (theme.textTheme.titleLarge ?? baseBody).copyWith(
                        fontSize: isNarrow ? 18 : 20,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        color: titleInk,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: dividerColor),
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
                    14,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Вы уверены, что хотите выйти из аккаунта?',
                        softWrap: true,
                        style: baseBody.copyWith(
                          color: bodyInk,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                          height: 1.38,
                        ),
                      ),
                      if (widget.outboxUnsynced > 0) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: warnBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: warnBorder),
                          ),
                          child: Text(
                            'Операций в очереди отправки — ${widget.outboxUnsynced}. '
                            'Они НЕ будут удалены и восстановятся при повторном входе под вашим '
                            'аккаунтом, но рекомендуем отправить их на сервер до выхода.',
                            softWrap: true,
                            style: baseBody.copyWith(
                              color: warnInk,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              height: 1.38,
                            ),
                          ),
                        ),
                      ],
                      if (widget.unsynced > 0) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: dangerBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: dangerBorder),
                          ),
                          child: Text(
                            'Не отправлено на сервер: ${pluralChanges(widget.unsynced)}. '
                            'Изменения останутся на устройстве. Отправка продолжится после повторного входа в вашу учётную запись.',
                            softWrap: true,
                            style: baseBody.copyWith(
                              color: dangerInk,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              height: 1.38,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Divider(height: 1, color: dividerColor),
            Padding(
              padding: EdgeInsets.fromLTRB(
                isNarrow ? 14 : 20,
                10,
                isNarrow ? 14 : 20,
                isNarrow ? 12 : 16,
              ),
              child: LayoutBuilder(
                builder: (btnCtx, constraints) {
                  final wideThreshold = hasQueue ? 380.0 : 280.0;
                  final stackActions =
                      constraints.maxWidth < wideThreshold * textScale;
                  if (stackActions) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        cancelBtn,
                        if (queueBtn != null) ...[
                          const SizedBox(height: 6),
                          queueBtn,
                        ],
                        const SizedBox(height: 6),
                        logoutBtn,
                      ],
                    );
                  }
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      cancelBtn,
                      if (queueBtn != null) ...[
                        const SizedBox(width: 8),
                        queueBtn,
                      ],
                      const SizedBox(width: 8),
                      logoutBtn,
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
