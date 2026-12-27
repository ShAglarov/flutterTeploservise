import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/connectivity_provider.dart';
import '../services/whatsapp_drafts.dart';
import '../utils/app_theme.dart';

/// Возвращает текст только после явного выбора «Проверить получателей».
class WhatsappDraftEditor extends ConsumerStatefulWidget {
  const WhatsappDraftEditor({
    super.key,
    required this.owner,
    required this.initial,
  });
  final WhatsappDrafts owner;
  final WhatsappDraft initial;
  @override
  ConsumerState<WhatsappDraftEditor> createState() =>
      _WhatsappDraftEditorState();
}

class _WhatsappDraftEditorState extends ConsumerState<WhatsappDraftEditor> {
  late final _title = TextEditingController(text: widget.initial.title);
  late final _message = TextEditingController(text: widget.initial.message);
  final _scroll = ScrollController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _scroll.dispose();
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _save({bool review = false, bool delete = false}) async {
    if (_busy || ref.read(whatsappDraftsProvider) != widget.owner) return;
    setState(() => _busy = true);
    final draft = (title: _title.text.trim(), message: _message.text.trim());
    try {
      if (delete) {
        await widget.owner.remove();
      } else {
        await widget.owner.save(draft.message, title: draft.title);
      }
      if (!mounted) return;
      if (!review) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              delete ? 'Черновик удалён' : 'Черновик сохранён на устройстве',
            ),
          ),
        );
      }
      Navigator.pop(context, review ? draft : null);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e is FormatException
              ? e.message
              : 'Не удалось сохранить черновик. Проверьте доступное место на устройстве.';
        });
      }
    }
  }

  Future<void> _confirmDelete() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final cs = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;
        final media = MediaQuery.of(ctx);
        final width = media.size.width;
        final textScale = media.textScaler.scale(1.0);
        final compact = width < 440 || textScale > 1.15;
        final stackButtons = width < 380 && textScale >= 1.75;
        final hPad = compact ? 16.0 : 20.0;
        final secondaryText = isDark
            ? const Color(0xFFCBD5E1)
            : const Color(0xFF3E4554);
        final borderColor = isDark
            ? Colors.white.withAlpha(32)
            : Colors.black.withAlpha(24);
        // Контраст белого текста на кнопке удаления >= 5.6:1 в обеих темах.
        final dangerBg = isDark
            ? const Color(0xFFC62828)
            : const Color(0xFFB91C1C);
        final buttonTextStyle = theme.textTheme.labelLarge?.copyWith(
          fontSize: compact ? 14 : 14.5,
          fontWeight: FontWeight.w600,
        );

        final cancelButton = OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: cs.onSurface,
            side: BorderSide(
              color: isDark
                  ? Colors.white.withAlpha(76)
                  : const Color(0xFFB3C0D1),
              width: 1.1,
            ),
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: buttonTextStyle,
          ),
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Отмена'),
        );

        final deleteButton = FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: dangerBg,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: buttonTextStyle,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Удалить'),
        );

        return Dialog(
          insetPadding: EdgeInsets.symmetric(
            horizontal: compact ? 18 : 24,
            vertical: 16,
          ),
          backgroundColor: cs.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(compact ? 18 : 20),
            side: BorderSide(color: borderColor, width: 0.8),
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: compact ? 360 : 400,
              maxHeight: (media.size.height - media.viewInsets.bottom - 32)
                  .clamp(200.0, 560.0),
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(hPad, compact ? 16 : 20, hPad, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Удалить черновик?',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: compact ? 17 : 18,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Сохранённый текст черновика будет удалён без возможности восстановления.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: compact ? 13.5 : 14,
                      height: 1.4,
                      color: secondaryText,
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (stackButtons)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        cancelButton,
                        const SizedBox(height: 8),
                        deleteButton,
                      ],
                    )
                  else if (compact)
                    Row(
                      children: [
                        Expanded(child: cancelButton),
                        const SizedBox(width: 10),
                        Expanded(child: deleteButton),
                      ],
                    )
                  else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        cancelButton,
                        const SizedBox(width: 10),
                        deleteButton,
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (confirmed == true && mounted) {
      await _save(delete: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(whatsappDraftsProvider) != widget.owner) {
      return const AlertDialog(content: Text('Доступ к черновику изменился'));
    }
    final offline = ref.watch(isOfflineProvider);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final width = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final compact = width < 480 || textScale > 1.15;
    final hPad = compact ? 14.0 : 20.0;
    final accent = isDark ? AppTheme.accent(context) : const Color(0xFF005FCC);
    final secondaryText = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    final errorColor = isDark
        ? const Color(0xFFFF8A80)
        : const Color(0xFFB71C1C);
    final dividerColor = isDark
        ? Colors.white.withAlpha(24)
        : Colors.black.withAlpha(22);
    final infoBg = isDark
        ? Colors.white.withAlpha(14)
        : const Color(0xFFF3F6FA);
    final infoBorder = isDark
        ? Colors.white.withAlpha(28)
        : const Color(0xFFD5DCE6);
    final fieldFill = isDark
        ? Colors.white.withAlpha(12)
        : const Color(0xFFF6F7FA);
    final fieldBorder = isDark
        ? Colors.white.withAlpha(38)
        : const Color(0xFFC5CCD6);
    final hasDelete = widget.initial.message.isNotEmpty;

    final labelStyle = theme.textTheme.labelMedium?.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: accent,
    );
    final buttonTextStyle = theme.textTheme.labelLarge?.copyWith(
      fontSize: compact ? 14 : 14.5,
      fontWeight: FontWeight.w600,
    );

    InputDecoration fieldDecoration(String label, {bool alignHint = false}) =>
        InputDecoration(
          labelText: label,
          alignLabelWithHint: alignHint,
          isDense: compact,
          filled: true,
          fillColor: fieldFill,
          labelStyle: labelStyle?.copyWith(color: secondaryText),
          floatingLabelStyle: labelStyle,
          contentPadding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: compact ? 10 : 12,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: fieldBorder, width: 0.9),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: accent, width: 1.5),
          ),
        );

    final deleteButton = hasDelete
        ? TextButton(
            key: const Key('wa_draft_delete'),
            style: TextButton.styleFrom(
              foregroundColor: errorColor,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              minimumSize: const Size(0, 38),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: buttonTextStyle,
            ),
            onPressed: _busy ? null : _confirmDelete,
            child: const Text('Удалить'),
          )
        : null;

    final cancelButton = TextButton(
      style: TextButton.styleFrom(
        foregroundColor: secondaryText,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        minimumSize: const Size(0, 38),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: buttonTextStyle,
      ),
      onPressed: _busy ? null : () => Navigator.pop(context),
      child: const Text('Отмена'),
    );

    final saveButton = offline
        ? FilledButton(
            key: const Key('wa_draft_save'),
            style: FilledButton.styleFrom(
              minimumSize: Size(0, compact ? 42 : 44),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: buttonTextStyle,
            ),
            onPressed: _busy ? null : () => _save(),
            child: const Text('Сохранить'),
          )
        : OutlinedButton(
            key: const Key('wa_draft_save'),
            style: OutlinedButton.styleFrom(
              foregroundColor: accent,
              side: BorderSide(
                color: isDark
                    ? Colors.white.withAlpha(72)
                    : const Color(0xFFB3C0D1),
                width: 1.1,
              ),
              minimumSize: Size(0, compact ? 40 : 44),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: buttonTextStyle,
            ),
            onPressed: _busy ? null : () => _save(),
            child: const Text('Сохранить'),
          );

    final reviewButton = !offline
        ? FilledButton(
            key: const Key('wa_draft_review'),
            style: FilledButton.styleFrom(
              minimumSize: Size(0, compact ? 42 : 44),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: buttonTextStyle,
            ),
            onPressed: _busy ? null : () => _save(review: true),
            child: const Text('Проверить получателей'),
          )
        : null;

    Widget buildActions() {
      if (compact) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (reviewButton != null) ...[
              reviewButton,
              const SizedBox(height: 6),
            ],
            saveButton,
            const SizedBox(height: 4),
            Wrap(
              alignment: deleteButton == null
                  ? WrapAlignment.end
                  : WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 4,
              children: [?deleteButton, cancelButton],
            ),
          ],
        );
      }
      final rightGroup = Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [cancelButton, saveButton, ?reviewButton],
      );
      if (deleteButton == null) {
        return Align(alignment: Alignment.centerRight, child: rightGroup);
      }
      return SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [deleteButton, rightGroup],
        ),
      );
    }

    final fields = Padding(
      padding: EdgeInsets.fromLTRB(hPad, 2, hPad, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 12,
              vertical: compact ? 8 : 10,
            ),
            decoration: BoxDecoration(
              color: infoBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: infoBorder, width: 0.8),
            ),
            child: Text(
              'Сохраняются только название и текст. После подключения проверьте долги и выберите получателей заново. Автоматической отправки нет.',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: compact ? 12 : 13,
                height: 1.32,
                color: secondaryText,
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _title,
            key: const Key('wa_draft_title'),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: compact ? 14 : 15,
              color: cs.onSurface,
            ),
            decoration: fieldDecoration('Название'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _message,
            key: const Key('wa_draft_text'),
            minLines: compact ? 3 : 4,
            maxLines: 9,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: compact ? 14 : 15,
              height: 1.35,
              color: cs.onSurface,
            ),
            decoration: fieldDecoration('Сообщение', alignHint: true),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 13,
                  color: errorColor,
                ),
              ),
            ),
        ],
      ),
    );

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 24,
        vertical: compact ? 10 : 24,
      ),
      backgroundColor: cs.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(compact ? 18 : 22),
        side: BorderSide(color: dividerColor, width: 0.8),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: compact ? 460 : 540,
          maxHeight: (media.size.height - media.viewInsets.bottom - 20).clamp(
            260.0,
            680.0,
          ),
        ),
        // Заголовок и кнопки прокручиваются вместе с полями, чтобы
        // при появлении клавиатуры не терялись место для ввода и фокус.
        child: Scrollbar(
          controller: _scroll,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _scroll,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    hPad,
                    compact ? 14 : 18,
                    hPad,
                    8,
                  ),
                  child: Text(
                    'Черновик рассылки',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: compact ? 16.5 : 18,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                fields,
                Divider(height: 1, thickness: 0.75, color: dividerColor),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    hPad,
                    compact ? 8 : 12,
                    hPad,
                    compact ? 8 : 14,
                  ),
                  child: buildActions(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
