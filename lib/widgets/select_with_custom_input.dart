/// Выбор значения из справочника ГИС ЖКХ с возможностью ввести своё.
///
/// ЗАЧЕМ
///     Требования портала оператор наизусть не знает: в справочниках до
///     42 значений, и формулировки портал сверяет посимвольно
///     («Эксплуатация», а не «Эксплуатируется»). Поэтому везде, где у
///     поля есть справочник, значение ВЫБИРАЕТСЯ, а не печатается.
///
/// ПОЧЕМУ ВСЁ-ТАКИ ЕСТЬ РУЧНОЙ ВВОД
///     Справочник в приложении — копия из шаблона на сервере. Если
///     портал добавил значение в новой версии, а шаблон ещё не обновлён,
///     без ручного ввода оператор оказался бы заперт. Такое значение
///     сохраняется, но сервер отвечает предупреждением: портал может его
///     отклонить, и это видно в «Статусе обработки» файла-результата.
///
/// ОБРАТНАЯ СОВМЕСТИМОСТЬ
///     Если с сервера пришло значение, которого в справочнике нет (его
///     мог записать импорт из портала), поле само переходит в режим
///     «Свой вариант» и показывает это значение. Молча сбросить его
///     нельзя: оператор потерял бы данные, не заметив этого.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/app_theme.dart';
import '../utils/gis_validators.dart';
import 'ios_ui.dart';

/// Одиночный выбор из списка с пунктом «Свой вариант».
///
/// [values] — справочник портала. [value] — текущее значение (может
/// отсутствовать в справочнике). [onChanged] получает null, когда
/// значение снято.
class SelectWithCustomInput extends StatefulWidget {
  final String label;
  final String? value;
  final List<String> values;
  final ValueChanged<String?> onChanged;

  /// Что показать, когда значение не задано.
  final String emptyLabel;

  /// Подсказка по правилам портала — иконкой «?» рядом с подписью.
  final String? hint;

  /// Единица измерения — показывается в поле ручного ввода.
  final String? unit;

  /// Разрешить несколько значений (портал принимает их отдельными
  /// строками файла, склейка и разбор — на сервере).
  final bool multiple;

  /// Поле только для чтения: статус обработки от портала править нельзя.
  final bool readOnly;
  final bool allowCustom;

  /// Усиленный стиль подписи и поля выбора для экранов расширенных параметров ГИС
  /// (остальные экраны сохраняют прежний вид по умолчанию).
  final bool prominentStyle;

  /// Видимая подсказка под полем (вместо скрытой иконки «?»).
  final String? helperText;

  /// Неблокирующее предупреждение под полем.
  final String? notice;

  const SelectWithCustomInput({
    super.key,
    required this.label,
    required this.value,
    required this.values,
    required this.onChanged,
    this.emptyLabel = 'Не указано',
    this.hint,
    this.unit,
    this.multiple = false,
    this.readOnly = false,
    this.allowCustom = true,
    this.prominentStyle = false,
    this.helperText,
    this.notice,
  });

  @override
  State<SelectWithCustomInput> createState() => _SelectWithCustomInputState();
}

/// Разделитель множественных значений внутри одного поля.
///
/// В файл они уходят отдельными строками — так требует портал; склейку
/// и разбор делает сервер, клиент лишь показывает их одной строкой.
const String kMultiSeparator = '; ';

List<String> splitMulti(String? value) {
  if (value == null || value.trim().isEmpty) return const [];
  return value
      .split(';')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
}

String? joinMulti(Iterable<String> values) {
  final unique = <String>[];
  for (final item in values) {
    final text = item.trim();
    if (text.isNotEmpty && !unique.contains(text)) unique.add(text);
  }
  return unique.isEmpty ? null : unique.join(kMultiSeparator);
}

class _SelectWithCustomInputState extends State<SelectWithCustomInput> {
  /// Режим ручного ввода. Включается выбором «Свой вариант» или сам,
  /// когда пришедшее значение отсутствует в справочнике.
  bool _manual = false;
  late final TextEditingController _controller;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value ?? '');
    _manual = _isCustom(widget.value);
  }

  @override
  void didUpdateWidget(SelectWithCustomInput old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) {
      // Не трогаем текст, пока оператор печатает: иначе каждый
      // onChanged возвращал бы курсор в начало строки.
      if (!_focus.hasFocus) {
        _controller.text = widget.value ?? '';
        _manual = _isCustom(widget.value);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Значение задано, но в справочнике его нет.
  bool _isCustom(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return false;
    if (widget.values.isEmpty) return true;
    final parts = widget.multiple ? splitMulti(text) : [text];
    return parts.any((part) => !widget.values.contains(part));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final value = (widget.value ?? '').trim();
    final helperColor =
        isDark ? const Color(0xFFC7C7CC) : const Color(0xFF484850);
    final warnBg = AppTheme.orange(context).withAlpha(isDark ? 34 : 22);
    final warnBorder = AppTheme.orange(context).withAlpha(isDark ? 110 : 95);
    final warnText = isDark ? const Color(0xFFFFD60A) : const Color(0xFF8A4500);
    final showInlineHelper =
        widget.helperText != null && widget.helperText!.trim().isNotEmpty;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 12,
        vertical: widget.prominentStyle ? 7 : 6,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: widget.prominentStyle ? 13.5 : 13,
                    fontWeight: widget.prominentStyle
                        ? FontWeight.w600
                        : FontWeight.w500,
                    height: widget.prominentStyle ? 1.28 : null,
                    color: widget.prominentStyle
                        ? scheme.onSurface
                        : scheme.onSurface.withValues(alpha: 0.75),
                  ),
                ),
              ),
              if (widget.hint != null && !showInlineHelper)
                Tooltip(
                  message: widget.hint!,
                  triggerMode: TooltipTriggerMode.tap,
                  showDuration: const Duration(seconds: 6),
                  child: Icon(Icons.help_outline,
                      size: 15, color: scheme.onSurface.withValues(alpha: 0.4)),
                ),
              if (_manual && widget.allowCustom && !widget.readOnly && widget.values.isNotEmpty)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.list, size: 15),
                  label: const Text('Из списка',
                      style: TextStyle(fontSize: 12)),
                  onPressed: () => setState(() => _manual = false),
                ),
            ],
          ),
          SizedBox(height: widget.prominentStyle ? 6 : 4),
          if (_manual && widget.allowCustom)
            _buildManualField()
          else
            _buildPickerField(value, scheme),
          if (!widget.allowCustom && _isCustom(value))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Значение вне справочника ГИС. Выберите значение из списка.',
                style: TextStyle(fontSize: 12, color: scheme.error),
              ),
            ),
          if (showInlineHelper) ...[
            const SizedBox(height: 4),
            Text(
              widget.helperText!.trim(),
              style: TextStyle(
                fontSize: 12,
                height: 1.32,
                color: helperColor,
              ),
            ),
          ],
          if (widget.notice != null && widget.notice!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: warnBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: warnBorder, width: 0.8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: warnText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.notice!.trim(),
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.32,
                        fontWeight: FontWeight.w500,
                        color: warnText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildManualField() => TextFormField(
        controller: _controller,
        focusNode: _focus,
        autofocus: true,
        readOnly: widget.readOnly,
        decoration: InputDecoration(
          isDense: true,
          suffixText: widget.unit,
          hintText: 'Своё значение',
          helperText: widget.values.isEmpty
              ? null
              : 'Портал сверяет текст дословно — проверьте формулировку',
          helperMaxLines: 2,
        ),
        onChanged: (text) => widget.onChanged(
            text.trim().isEmpty ? null : text.trim()),
      );

  void _removeSelectedItem(String item) {
    final remaining =
        splitMulti(widget.value).where((v) => v != item).toList();
    final joined = joinMulti(remaining);
    setState(() {
      _controller.text = joined ?? '';
    });
    widget.onChanged(joined);
  }

  Widget _buildPickerField(String value, ColorScheme scheme) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEmpty = value.isEmpty;
    final accentColor =
        isDark ? const Color(0xFF5AC8FA) : const Color(0xFF005EC4);
    final placeholderColor =
        isDark ? const Color(0xFFB4B4BC) : const Color(0xFF52525B);
    final items = widget.multiple ? splitMulti(value) : const <String>[];

    final Widget content;
    if (isEmpty) {
      content = Text(
        widget.emptyLabel,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 14,
          color: widget.prominentStyle
              ? placeholderColor
              : scheme.onSurface.withValues(alpha: 0.45),
          fontStyle:
              widget.prominentStyle ? FontStyle.normal : FontStyle.italic,
          fontWeight: FontWeight.normal,
        ),
      );
    } else if (widget.prominentStyle && widget.multiple && items.isNotEmpty) {
      content = Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final item in items)
            InputChip(
              label: Text(
                item,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface,
                ),
              ),
              deleteIcon: widget.readOnly
                  ? null
                  : const Icon(Icons.close_rounded, size: 16),
              deleteButtonTooltipMessage: 'Убрать «$item»',
              onDeleted: widget.readOnly
                  ? null
                  : () => _removeSelectedItem(item),
              backgroundColor: isDark
                  ? Colors.white.withAlpha(22)
                  : accentColor.withAlpha(20),
              side: BorderSide(
                color: accentColor.withAlpha(isDark ? 110 : 80),
                width: 0.85,
              ),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
        ],
      );
    } else {
      content = Text(
        value,
        maxLines: widget.prominentStyle ? 3 : 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 14,
          color: scheme.onSurface,
          fontWeight: FontWeight.w500,
        ),
      );
    }

    return InkWell(
      onTap: widget.readOnly ? null : _openPicker,
      borderRadius: BorderRadius.circular(14),
      child: InputDecorator(
        isEmpty: false,
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 11,
          ),
          suffixIcon: widget.readOnly
              ? null
              : Icon(
                  widget.prominentStyle && widget.multiple
                      ? Icons.checklist_rounded
                      : Icons.unfold_more_rounded,
                  size: 19,
                  color: widget.prominentStyle
                      ? scheme.onSurface.withAlpha(isDark ? 210 : 185)
                      : null,
                ),
        ),
        child: content,
      ),
    );
  }

  Future<void> _openPicker() async {
    final result = await showModalBottomSheet<_PickResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.sheetCornerRadius),
        ),
      ),
      builder: (ctx) => _ValuePickerSheet(
        title: widget.label,
        values: widget.values,
        selected: widget.multiple
            ? splitMulti(widget.value).toSet()
            : {if ((widget.value ?? '').isNotEmpty) widget.value!.trim()},
        multiple: widget.multiple,
        allowCustom: widget.allowCustom,
        emptyLabel: widget.emptyLabel,
      ),
    );
    if (result == null || !mounted) return;

    if (result.manual) {
      setState(() {
        _manual = true;
        _controller.text = '';
      });
      // Значение не сбрасываем здесь: оператор ещё ничего не ввёл, а
      // стереть уже сохранённое до ввода — потеря данных.
      return;
    }
    final joined = joinMulti(result.values);
    setState(() {
      _manual = false;
      _controller.text = joined ?? '';
    });
    widget.onChanged(joined);
  }
}

/// Что вернул лист выбора: значения либо переход к ручному вводу.
class _PickResult {
  final Set<String> values;
  final bool manual;

  const _PickResult(this.values, {this.manual = false});
}

class _ValuePickerSheet extends StatefulWidget {
  final String title;
  final List<String> values;
  final Set<String> selected;
  final bool multiple;
  final bool allowCustom;
  final String emptyLabel;

  const _ValuePickerSheet({
    required this.title,
    required this.values,
    required this.selected,
    required this.multiple,
    required this.allowCustom,
    required this.emptyLabel,
  });

  @override
  State<_ValuePickerSheet> createState() => _ValuePickerSheetState();
}

class _ValuePickerSheetState extends State<_ValuePickerSheet> {
  late Set<String> _selected;
  final _searchCtrl = TextEditingController();
  String _search = '';

  @override
  void initState() {
    super.initState();
    _selected = widget.allowCustom ? {...widget.selected} : widget.selected.where(widget.values.contains).toSet();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final query = _search.trim().toLowerCase();
    final shown = query.isEmpty
        ? widget.values
        : widget.values
            .where((v) => v.toLowerCase().contains(query))
            .toList();

    return DraggableScrollableSheet(
      expand: false,
      // Высота по числу значений, но не меньше 0.6: при 0.5 последний
      // пункт короткого списка (3-4 значения) оказывался ниже сгиба,
      // под нижней панелью с кнопками, и его приходилось доскроливать
      // вслепую — выглядело так, будто значения просто нет.
      initialChildSize: widget.values.length > 8 ? 0.8 : 0.6,
      maxChildSize: 0.92,
      builder: (_, controller) => Column(
        children: [
          IosSheetHeader(
            title: widget.title,
            icon: widget.multiple
                ? Icons.checklist_rounded
                : Icons.list_rounded,
            iconColor: accent,
            actions: [
              if (widget.multiple)
                TextButton(
                  onPressed: () =>
                      Navigator.pop(context, _PickResult(_selected)),
                  child: const Text('Готово'),
                ),
            ],
            onClose: () => Navigator.pop(context),
          ),
          // Поиск нужен не всегда: в справочнике «Состояние» три
          // значения, а в «Материал сети» — сорок два.
          if (widget.values.length > 8)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: IosSearchBar(
                controller: _searchCtrl,
                hintText: 'Поиск значения',
                onChanged: (v) => setState(() => _search = v),
              ),
            ),
          if (widget.multiple)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Можно выбрать несколько значений — в файл они уйдут '
                  'отдельными строками',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFFC7C7CC)
                        : const Color(0xFF484850),
                  ),
                ),
              ),
            ),
          Expanded(
            child: ListView(
              controller: controller,
              padding: const EdgeInsets.symmetric(vertical: 4),
              children: [
                if (!widget.multiple)
                  ListTile(
                    title: Text(widget.emptyLabel,
                        style: const TextStyle(fontStyle: FontStyle.italic)),
                    trailing: _selected.isEmpty
                        ? Icon(Icons.check_rounded, color: accent)
                        : null,
                    onTap: () =>
                        Navigator.pop(context, const _PickResult(<String>{})),
                  ),
                for (final value in shown)
                  widget.multiple
                      ? SwitchListTile.adaptive(
                          value: _selected.contains(value),
                          title: Text(value),
                          onChanged: (on) => setState(() {
                            if (on) {
                              _selected.add(value);
                            } else {
                              _selected.remove(value);
                            }
                          }),
                        )
                      : ListTile(
                          title: Text(
                            value,
                            style: TextStyle(
                              fontWeight: _selected.contains(value)
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                          trailing: _selected.contains(value)
                              ? Icon(Icons.check_rounded, color: accent)
                              : null,
                          onTap: () => Navigator.pop(
                              context, _PickResult({value})),
                        ),
                if (shown.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('Ничего не найдено')),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  if (widget.multiple)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(
                            context, const _PickResult(<String>{})),
                        child: const Text('Очистить'),
                      ),
                    ),
                  if (widget.multiple && widget.allowCustom) const SizedBox(width: 8),
                  if (widget.allowCustom) Expanded(
                    child: FilledButton.tonalIcon(
                      icon: const Icon(Icons.edit_rounded, size: 18),
                      label: const Text('Свой вариант'),
                      onPressed: () => Navigator.pop(
                          context, const _PickResult(<String>{}, manual: true)),
                    ),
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

/// Числовое / текстовое поле параметра ГИС с единицей измерения.
///
/// Отдельным виджетом, чтобы правила ввода (цифры для целых, запятая для
/// дробных, формат даты, множественный ручной ввод) не повторялись в каждой форме.
class GisValueField extends StatefulWidget {
  final String label;
  final String? value;

  /// number / integer / year / date / string.
  final String valueType;
  final String? unit;
  final String? hint;
  final String? notice;
  final bool multiple;

  /// Для полей типа `year` открывать календарь выбора года (без месяца и дня)
  /// вместо текстового ввода. По умолчанию false для совместимости с тестами.
  final bool useYearPicker;
  final ValueChanged<String?> onChanged;

  const GisValueField({
    super.key,
    required this.label,
    required this.value,
    required this.valueType,
    required this.onChanged,
    this.unit,
    this.hint,
    this.notice,
    this.multiple = false,
    this.useYearPicker = false,
  });

  @override
  State<GisValueField> createState() => _GisValueFieldState();
}

class _GisValueFieldState extends State<GisValueField> {
  final List<TextEditingController> _controllers = [];
  final List<FocusNode> _focusNodes = [];

  bool get _hasAnyFocus => _focusNodes.any((n) => n.hasFocus);
  bool get _isYearPickerMode =>
      widget.valueType == 'year' && widget.useYearPicker;

  @override
  void initState() {
    super.initState();
    _resetRowsFromValue(widget.value);
  }

  void _resetRowsFromValue(String? value) {
    final items = widget.multiple
        ? splitMulti(value)
        : [(value ?? '')];
    final target = items.isEmpty ? const [''] : items;

    while (_controllers.length > target.length) {
      _controllers.removeLast().dispose();
      _focusNodes.removeLast().dispose();
    }
    for (int i = 0; i < target.length; i++) {
      if (i < _controllers.length) {
        if (_controllers[i].text != target[i]) {
          _controllers[i].text = target[i];
        }
      } else {
        _controllers.add(TextEditingController(text: target[i]));
        _focusNodes.add(FocusNode());
      }
    }
  }

  @override
  void didUpdateWidget(GisValueField old) {
    super.didUpdateWidget(old);
    if (old.multiple != widget.multiple ||
        old.useYearPicker != widget.useYearPicker) {
      _resetRowsFromValue(widget.value);
      return;
    }
    if (old.value != widget.value && !_hasAnyFocus) {
      final currentJoined = widget.multiple
          ? joinMulti(_controllers.map((c) => c.text))
          : (_controllers.first.text.trim().isEmpty
              ? null
              : _controllers.first.text.trim());
      if (currentJoined != widget.value) {
        _resetRowsFromValue(widget.value);
      }
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final n in _focusNodes) {
      n.dispose();
    }
    super.dispose();
  }

  /// Календарь вместо ручного ввода даты.
  ///
  /// Портал принимает дату ТОЛЬКО как «ДД.ММ.ГГГГ», а набранная руками
  /// «4.5.2011» или «31.02.2024» уходила в файл как есть и отклонялась
  /// уже на портале. Поле только для чтения: формат задаёт календарь.
  Future<void> _pickDate(int index) async {
    final ctrl = _controllers[index];
    final current = parseGisDate(ctrl.text);
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      // Границы как у года в описании полей: раньше 1600 портал
      // значения не принимает.
      firstDate: DateTime(gisYearMin),
      lastDate: DateTime(gisYearMax, 12, 31),
      locale: const Locale('ru'),
    );
    if (picked == null) return;
    final text = formatGisDate(picked);
    setState(() => ctrl.text = text);
    _emitChange();
  }

  /// Календарь выбора ГОДА (без месяца и дня) в границах ГИС ЖКХ (1600–2215).
  Future<void> _pickYear() async {
    final existing = widget.multiple
        ? splitMulti(widget.value)
        : [
            if ((widget.value ?? '').trim().isNotEmpty) widget.value!.trim(),
          ];
    int initialYear = DateTime.now().year.clamp(gisYearMin, gisYearMax);
    for (final item in existing.reversed) {
      final parsed = int.tryParse(item);
      if (parsed != null && parsed >= gisYearMin && parsed <= gisYearMax) {
        initialYear = parsed;
        break;
      }
    }

    final pickedYear = await showDialog<int>(
      context: context,
      builder: (dialogCtx) {
        final dialogTheme = Theme.of(dialogCtx);
        final isDark = dialogTheme.brightness == Brightness.dark;
        final secondaryColor =
            isDark ? const Color(0xFFC7C7CC) : const Color(0xFF484850);
        final media = MediaQuery.sizeOf(dialogCtx);
        final pickerHeight = (media.height * 0.48).clamp(150.0, 290.0);
        final pickerWidth = (media.width - 72).clamp(220.0, 320.0);

        return AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 16,
          ),
          titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: dialogTheme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (widget.multiple && existing.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Выбрано: ${existing.join(', ')}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: secondaryColor,
                  ),
                ),
              ],
            ],
          ),
          content: SizedBox(
            width: pickerWidth,
            height: pickerHeight,
            child: YearPicker(
              firstDate: DateTime(gisYearMin),
              lastDate: DateTime(gisYearMax),
              currentDate: DateTime(
                DateTime.now().year.clamp(gisYearMin, gisYearMax),
              ),
              selectedDate: DateTime(initialYear),
              onChanged: (date) => Navigator.pop(dialogCtx, date.year),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Отмена'),
            ),
          ],
        );
      },
    );

    if (pickedYear == null || !mounted) return;
    final pickedStr = '$pickedYear';
    if (widget.multiple) {
      final next = [...existing, pickedStr];
      widget.onChanged(joinMulti(next));
    } else {
      widget.onChanged(pickedStr);
    }
  }

  void _removeYearValue(String year) {
    if (!widget.multiple) {
      widget.onChanged(null);
      return;
    }
    final remaining = splitMulti(widget.value)
        .where((item) => item != year)
        .toList();
    widget.onChanged(joinMulti(remaining));
  }

  void _clearRow(int index) {
    setState(() => _controllers[index].clear());
    _emitChange();
  }

  void _addRow() {
    final node = FocusNode();
    setState(() {
      _controllers.add(TextEditingController());
      _focusNodes.add(node);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) node.requestFocus();
    });
  }

  void _removeRow(int index) {
    if (_controllers.length <= 1) {
      _clearRow(0);
      return;
    }
    setState(() {
      _controllers.removeAt(index).dispose();
      _focusNodes.removeAt(index).dispose();
    });
    _emitChange();
  }

  void _emitChange() {
    if (widget.multiple) {
      widget.onChanged(joinMulti(_controllers.map((c) => c.text)));
    } else {
      final text = _controllers.first.text.trim();
      widget.onChanged(text.isEmpty ? null : text);
    }
  }

  String? _duplicateNotice() {
    if (!widget.multiple || _isYearPickerMode || _controllers.length < 2) {
      return null;
    }
    final seen = <String>{};
    final dups = <String>[];
    for (final c in _controllers) {
      final v = c.text.trim();
      if (v.isEmpty) continue;
      if (!seen.add(v) && !dups.contains(v)) dups.add(v);
    }
    if (dups.isEmpty) return null;
    return 'Повторяющееся значение (${dups.join(', ')}): в шаблоне ГИС ЖКХ '
        'значения множественного параметра не могут повторяться (дубликат не сохранится).';
  }

  String? _invalidStoredYearError() {
    if (!_isYearPickerMode) return null;
    final items = widget.multiple
        ? splitMulti(widget.value)
        : [
            if ((widget.value ?? '').trim().isNotEmpty) widget.value!.trim(),
          ];
    for (final item in items) {
      final err = gisYearError(item);
      if (err != null) return 'Значение «$item»: $err';
    }
    return null;
  }

  Widget _buildYearPickerControl(
    BuildContext context, {
    required Color hintTextColor,
    required Color accentColor,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final items = widget.multiple
        ? splitMulti(widget.value)
        : [
            if ((widget.value ?? '').trim().isNotEmpty) widget.value!.trim(),
          ];
    final isEmpty = items.isEmpty;
    final invalidError = _invalidStoredYearError();

    final fieldBox = InkWell(
      onTap: _pickYear,
      borderRadius: BorderRadius.circular(14),
      child: InputDecorator(
        isEmpty: false,
        decoration: InputDecoration(
          isDense: true,
          errorText: invalidError,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!widget.multiple && !isEmpty)
                IconButton(
                  tooltip: 'Очистить',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => widget.onChanged(null),
                ),
              IconButton(
                tooltip: widget.multiple && !isEmpty
                    ? 'Добавить год'
                    : 'Выбрать год',
                icon: const Icon(Icons.calendar_today, size: 18),
                onPressed: _pickYear,
              ),
            ],
          ),
        ),
        child: isEmpty
            ? Text(
                widget.multiple ? 'Выберите год' : 'Выберите год',
                style: TextStyle(
                  fontSize: 14,
                  color: hintTextColor,
                ),
              )
            : widget.multiple
                ? Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final year in items)
                        InputChip(
                          label: Text(
                            year,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurface,
                            ),
                          ),
                          deleteIcon: const Icon(Icons.close_rounded, size: 16),
                          deleteButtonTooltipMessage: 'Убрать год $year',
                          onDeleted: () => _removeYearValue(year),
                          backgroundColor: isDark
                              ? Colors.white.withAlpha(22)
                              : accentColor.withAlpha(22),
                          side: BorderSide(
                            color: accentColor.withAlpha(isDark ? 110 : 80),
                            width: 0.85,
                          ),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                    ],
                  )
                : Text(
                    items.first,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color: cs.onSurface,
                    ),
                  ),
      ),
    );

    if (!widget.multiple || isEmpty) return fieldBox;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        fieldBox,
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: accentColor,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: const Size(0, 34),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text(
              'Добавить ещё год',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            onPressed: _pickYear,
          ),
        ),
      ],
    );
  }

  String _placeholderFor(int index) {
    if (widget.valueType == 'date') return 'ДД.ММ.ГГГГ';
    if (widget.valueType == 'year') {
      return index == 0 ? 'ГГГГ, например 1975' : 'Ещё один год (ГГГГ)';
    }
    if (widget.valueType == 'integer') {
      return index == 0 ? 'Введите целое число' : 'Ещё одно значение';
    }
    if (widget.valueType == 'number') {
      if (widget.unit?.trim() == '%') {
        return index == 0 ? 'От 0 до 100, например 25,5' : 'От 0 до 100';
      }
      return index == 0 ? 'Например 120,5' : 'Ещё одно значение';
    }
    return index == 0 ? 'Введите значение' : 'Ещё одно значение';
  }

  Widget _buildSingleInput(
    BuildContext context,
    int index, {
    required Color hintTextColor,
  }) {
    final isInteger =
        widget.valueType == 'integer' || widget.valueType == 'year';
    final isNumber = widget.valueType == 'number';
    final isDate = widget.valueType == 'date';
    final ctrl = _controllers[index];
    final focus = _focusNodes[index];

    final field = TextFormField(
      controller: ctrl,
      focusNode: focus,
      readOnly: isDate,
      onTap: isDate ? () => _pickDate(index) : null,
      keyboardType: isNumber
          ? const TextInputType.numberWithOptions(decimal: true)
          : (isInteger ? TextInputType.number : TextInputType.text),
      inputFormatters: [
        if (isInteger) FilteringTextInputFormatter.digitsOnly,
        if (isNumber)
          // Запятая разрешена: сервер сам приведёт её к точке. Но
          // «1.2.3» и «,,» портал отклонит, поэтому разделитель
          // допускается ровно один, а знаков после него — 5, как в
          // описании полей.
          const GisDecimalFormatter(
            maxIntDigits: 20,
            maxFractionDigits: 5,
          ),
        if (widget.valueType == 'year') LengthLimitingTextInputFormatter(4),
        if (widget.valueType == 'integer')
          LengthLimitingTextInputFormatter(gisMaxIntDigits),
        if (widget.valueType == 'string')
          LengthLimitingTextInputFormatter(gisMaxStringLength),
      ],
      // Ошибку показываем сразу при вводе: иначе оператор узнаёт о ней
      // только из отказа портала, через сутки после загрузки файла.
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (value) {
        switch (widget.valueType) {
          case 'year':
            return gisYearError(value);
          case 'integer':
            return gisIntError(value);
          case 'number':
            return gisDecimalError(
              value,
              maxIntDigits: 20,
              maxFractionDigits: 5,
            );
          case 'date':
            return gisDateError(value);
          default:
            return null;
        }
      },
      decoration: InputDecoration(
        isDense: true,
        suffixText: isDate ? null : widget.unit,
        suffixIcon: isDate
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (ctrl.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Очистить',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => _clearRow(index),
                    ),
                  IconButton(
                    tooltip: 'Выбрать дату',
                    icon: const Icon(Icons.calendar_today, size: 18),
                    onPressed: () => _pickDate(index),
                  ),
                ],
              )
            : null,
        hintText: _placeholderFor(index),
        hintStyle: TextStyle(color: hintTextColor),
      ),
      onChanged: (_) {
        if (widget.multiple) setState(() {});
        _emitChange();
      },
    );

    if (!widget.multiple || _controllers.length <= 1) return field;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: field),
        const SizedBox(width: 4),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: IconButton(
            tooltip: 'Удалить значение',
            icon: const Icon(Icons.close_rounded, size: 18),
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            onPressed: () => _removeRow(index),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final helperColor =
        isDark ? const Color(0xFFC7C7CC) : const Color(0xFF484850);
    final hintTextColor =
        isDark ? const Color(0xFFB4B4BC) : const Color(0xFF52525B);
    final accentColor =
        isDark ? const Color(0xFF5AC8FA) : const Color(0xFF005EC4);
    final warnBg = AppTheme.orange(context).withAlpha(isDark ? 34 : 22);
    final warnBorder = AppTheme.orange(context).withAlpha(isDark ? 110 : 95);
    final warnText = isDark ? const Color(0xFFFFD60A) : const Color(0xFF8A4500);

    final dupNotice = _duplicateNotice();
    final notices = <String>[
      ?dupNotice,
      if (widget.notice != null && widget.notice!.trim().isNotEmpty)
        widget.notice!.trim(),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              height: 1.28,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          if (_isYearPickerMode)
            _buildYearPickerControl(
              context,
              hintTextColor: hintTextColor,
              accentColor: accentColor,
            )
          else ...[
            for (int i = 0; i < _controllers.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              _buildSingleInput(context, i, hintTextColor: hintTextColor),
            ],
            if (widget.multiple)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: accentColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: const Size(0, 34),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: Text(
                    widget.valueType == 'year'
                        ? 'Добавить год'
                        : 'Добавить значение',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: _addRow,
                ),
              ),
          ],
          if (widget.hint != null && widget.hint!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              widget.hint!.trim(),
              style: TextStyle(
                fontSize: 12,
                height: 1.32,
                color: helperColor,
              ),
            ),
          ],
          for (final message in notices) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: warnBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: warnBorder, width: 0.8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: warnText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      message,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.32,
                        fontWeight: FontWeight.w500,
                        color: warnText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
