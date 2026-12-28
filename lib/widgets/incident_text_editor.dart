import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/tenant_service.dart';
import '../utils/app_theme.dart';

/// При ошибке сохраняем и исходный текст, и уже начатое следующее сообщение.
void restoreUnsentChatText(TextEditingController controller, String draft) {
  if (draft.isEmpty) return;
  final next = controller.value;
  controller.value = next.text.isEmpty
      ? TextEditingValue(
          text: draft,
          selection: TextSelection.collapsed(offset: draft.length),
        )
      : next.replaced(const TextRange.collapsed(0), '$draft\n');
}

/// Keep the text tools on the same row as the AI action, including narrow chats.
class IncidentComposerBar extends StatelessWidget {
  const IncidentComposerBar({
    super.key,
    required this.controller,
    required this.enabled,
    required this.child,
    this.characterLimit,
  });

  final TextEditingController controller;
  final bool enabled;
  final Widget child;
  final int? characterLimit;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Row(
      children: [
        Expanded(
          child: Align(alignment: Alignment.centerLeft, child: child),
        ),
        IncidentTextActions(
          controller: controller,
          title: 'Редактировать ответ',
          enabled: enabled,
          characterLimit: characterLimit,
          compact: box.maxWidth < MediaQuery.textScalerOf(context).scale(540),
          keyPrefix: 'incident_composer',
        ),
      ],
    ),
  );
}

Future<void> _copyText(
  BuildContext context,
  String text, {
  bool inEditor = false,
}) async {
  if (text.isEmpty) return;
  final session = TenantService.sessionGeneration;
  var message = 'Текст скопирован';
  try {
    await Clipboard.setData(ClipboardData(text: text));
  } catch (_) {
    message = 'Не удалось скопировать текст. Проверьте доступ к буферу обмена.';
  }
  if (context.mounted && session == TenantService.sessionGeneration) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(milliseconds: 1500),
          behavior: inEditor ? SnackBarBehavior.floating : null,
          margin: inEditor ? const EdgeInsets.fromLTRB(12, 0, 12, 68) : null,
        ),
      );
  }
}

/// Editing a separate buffer keeps Cancel safe even for an autosaved chat draft.
class IncidentTextActions extends StatefulWidget {
  const IncidentTextActions({
    super.key,
    required this.controller,
    required this.title,
    this.enabled = true,
    this.characterLimit,
    this.compact = false,
    this.keyPrefix = 'incident_text',
  });

  final TextEditingController controller;
  final String title;
  final bool enabled;
  final int? characterLimit;
  final bool compact;
  final String keyPrefix;

  @override
  State<IncidentTextActions> createState() => _IncidentTextActionsState();
}

class _IncidentTextActionsState extends State<IncidentTextActions> {
  DialogRoute<TextEditingValue>? _route;

  void _dismiss() {
    final route = _route;
    _route = null;
    if (route == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive) route.navigator?.removeRoute(route);
    });
  }

  @override
  void didUpdateWidget(IncidentTextActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller || !widget.enabled) {
      _dismiss();
    }
  }

  @override
  void dispose() {
    _dismiss();
    super.dispose();
  }

  Future<void> _expand() async {
    if (_route != null || !widget.enabled) return;
    final controller = widget.controller;
    final original = controller.value;
    final session = TenantService.sessionGeneration;
    final title = widget.title;
    final limit = widget.characterLimit;
    FocusScope.of(context).unfocus();
    final route = DialogRoute<TextEditingValue>(
      context: context,
      barrierDismissible: false,
      builder: (context) => ScaffoldMessenger(
        child: _Editor(
          title: title,
          initial: original,
          limit: limit,
          isCurrent: () =>
              mounted &&
              _route != null &&
              session == TenantService.sessionGeneration &&
              controller == widget.controller &&
              widget.enabled &&
              controller.text == original.text,
        ),
      ),
    );
    _route = route;
    final result = await Navigator.of(context).push(route);
    if (!mounted || route != _route) return;
    _route = null;
    if (result == null ||
        !widget.enabled ||
        session != TenantService.sessionGeneration ||
        controller != widget.controller ||
        controller.text != original.text ||
        result.text == original.text) {
      return;
    }
    controller.value = result.copyWith(composing: TextRange.empty);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (context, value, _) {
        Widget action(
          String label,
          String key,
          IconData icon,
          VoidCallback? handler,
        ) {
          if (widget.compact) {
            return IconButton(
              key: Key(key),
              icon: Icon(icon, size: 20),
              tooltip: label,
              onPressed: handler,
              visualDensity: VisualDensity.compact,
            );
          }
          return TextButton.icon(
            key: Key(key),
            onPressed: handler,
            icon: Icon(icon, size: 17),
            label: Text(label),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              visualDensity: VisualDensity.compact,
            ),
          );
        }

        return Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            action(
              'Развернуть',
              '${widget.keyPrefix}_expand',
              Icons.open_in_full_rounded,
              widget.enabled ? _expand : null,
            ),
            action(
              'Копировать всё',
              '${widget.keyPrefix}_copy',
              Icons.copy_all_rounded,
              widget.enabled && value.text.isNotEmpty
                  ? () => _copyText(context, widget.controller.text)
                  : null,
            ),
          ],
        );
      },
    );
  }
}

class _Editor extends StatefulWidget {
  const _Editor({
    required this.initial,
    required this.title,
    required this.limit,
    required this.isCurrent,
  });
  final TextEditingValue initial;
  final String title;
  final int? limit;
  final bool Function() isCurrent;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final _text = TextEditingController.fromValue(
    widget.initial.copyWith(
      composing: TextRange.empty,
      selection: widget.initial.selection.isValid
          ? widget.initial.selection
          : const TextSelection.collapsed(offset: 0),
    ),
  );
  final _undo = UndoHistoryController();
  final _focus = FocusNode();
  bool _conflict = false;

  @override
  void dispose() {
    _focus.dispose();
    _undo.dispose();
    _text.dispose();
    super.dispose();
  }

  void _apply() {
    if (!widget.isCurrent()) {
      setState(() => _conflict = true);
      return;
    }
    Navigator.pop(context, _text.value);
  }

  void _selectAll() {
    _focus.requestFocus();
    _text.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _text.text.length,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final wide = screenWidth >= 760;
    final narrowLarge = screenWidth < 460 && textScale > 1.15;
    final stackCounter = screenWidth < 360 && textScale >= 1.55;
    final showLabels = wide && MediaQuery.textScalerOf(context).scale(16) <= 21;
    final accent = AppTheme.accent(context);
    final counterNormalColor = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    final counterErrorColor = isDark
        ? const Color(0xFFFF8A80)
        : const Color(0xFFB71C1C);
    final hintColor = isDark
        ? const Color(0xFFB8C2D1)
        : const Color(0xFF4B5565);
    final compactIconConstraints = narrowLarge
        ? const BoxConstraints(minWidth: 40, minHeight: 44)
        : null;
    final compactIconPadding = narrowLarge ? EdgeInsets.zero : null;
    final compactIconStyle = narrowLarge
        ? IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap)
        : null;

    Widget buildCounter({TextAlign textAlign = TextAlign.center}) {
      return ValueListenableBuilder<TextEditingValue>(
        valueListenable: _text,
        builder: (context, value, _) {
          final n = value.text.characters.length;
          final max = widget.limit;
          final exceeded = max != null && n > max;
          return Text(
            max == null ? '$n' : '$n / $max',
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: exceeded ? counterErrorColor : counterNormalColor,
            ),
            textAlign: textAlign,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
          );
        },
      );
    }

    final body = Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        toolbarHeight: narrowLarge ? 60 : null,
        leadingWidth: narrowLarge ? 44 : null,
        leading: const CloseButton(),
        centerTitle: !narrowLarge,
        title: Text(
          widget.title,
          maxLines: 2,
          softWrap: true,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: narrowLarge ? 15.5 : 17,
            height: narrowLarge ? 1.18 : null,
            color: colors.onSurface,
          ),
        ),
        titleSpacing: 0,
        actions: [
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: accent,
              padding: EdgeInsets.symmetric(
                horizontal: narrowLarge ? 8 : 12,
                vertical: 8,
              ),
              minimumSize: const Size(0, 40),
              textStyle: theme.textTheme.labelLarge?.copyWith(
                fontSize: narrowLarge ? 15 : 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            onPressed: _conflict ? null : _apply,
            child: const Text('Готово'),
          ),
          SizedBox(width: narrowLarge ? 4 : 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              children: [
                if (_conflict)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      'Исходный ответ изменился. Скопируйте свои правки перед закрытием.',
                      style: TextStyle(color: colors.error),
                    ),
                  ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      wide ? 26 : 12,
                      6,
                      wide ? 26 : 12,
                      0,
                    ),
                    child: TextField(
                      key: const Key('incident_text_expanded_field'),
                      controller: _text,
                      focusNode: _focus,
                      autofocus: wide,
                      undoController: _undo,
                      expands: true,
                      minLines: null,
                      maxLines: null,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.newline,
                      textAlignVertical: TextAlignVertical.top,
                      style: TextStyle(
                        color: colors.onSurface,
                        fontSize: 17,
                        height: 1.5,
                      ),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: colors.surface,
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(
                            color: AppTheme.glassBorder(context),
                          ),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: accent, width: 1.4),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        hintText: 'Введите текст ответа',
                        hintStyle: TextStyle(color: hintColor),
                        contentPadding: EdgeInsets.all(wide ? 24 : 16),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: narrowLarge ? 4 : 10,
                    vertical: 4,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (stackCounter)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 2, 8, 2),
                          child: Align(
                            alignment: Alignment.center,
                            child: buildCounter(),
                          ),
                        ),
                      Row(
                        children: [
                          ...[true, false].map(
                            (undo) => ValueListenableBuilder(
                              valueListenable: _undo,
                              builder: (context, state, _) => IconButton(
                                tooltip: undo
                                    ? 'Отменить правку'
                                    : 'Повторить правку',
                                style: compactIconStyle,
                                constraints: compactIconConstraints,
                                padding: compactIconPadding,
                                onPressed: undo
                                    ? (state.canUndo ? _undo.undo : null)
                                    : (state.canRedo ? _undo.redo : null),
                                icon: Icon(
                                  undo ? Icons.undo_rounded : Icons.redo_rounded,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: stackCounter
                                ? const SizedBox.shrink()
                                : Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    child: buildCounter(),
                                  ),
                          ),
                          if (showLabels) ...[
                            TextButton.icon(
                              onPressed: _selectAll,
                              icon: const Icon(Icons.select_all_rounded, size: 19),
                              label: const Text('Выделить всё'),
                            ),
                            TextButton.icon(
                              key: const Key('incident_text_expanded_copy'),
                              icon: const Icon(Icons.copy_all_rounded, size: 19),
                              label: const Text('Копировать всё'),
                              onPressed: () =>
                                  _copyText(context, _text.text, inEditor: true),
                            ),
                          ] else ...[
                            IconButton(
                              tooltip: 'Выделить всё',
                              style: compactIconStyle,
                              constraints: compactIconConstraints,
                              padding: compactIconPadding,
                              icon: const Icon(Icons.select_all_rounded),
                              onPressed: _selectAll,
                            ),
                            IconButton(
                              key: const Key('incident_text_expanded_copy'),
                              tooltip: 'Копировать всё',
                              style: compactIconStyle,
                              constraints: compactIconConstraints,
                              padding: compactIconPadding,
                              icon: const Icon(Icons.copy_all_rounded),
                              onPressed: () =>
                                  _copyText(context, _text.text, inEditor: true),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!wide) return Dialog.fullscreen(child: body);
    return Dialog(
      constraints: const BoxConstraints(maxWidth: 970, maxHeight: 940),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: body,
    );
  }
}
