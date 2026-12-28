import 'dart:async';

import 'package:flutter/material.dart';

import '../models/address_matcher_models.dart';
import '../utils/app_theme.dart';

typedef PulseAddressLaunch = ({
  String scope,
  int threshold,
  int maxApiCalls,
  List<int>? rowIds,
});

enum _PulseScope {
  threshold('below_100'),
  unresolved('unresolved'),
  selected('selected');

  const _PulseScope(this.apiName);
  final String apiName;
}

/// Смета и разовое подтверждение запуска на тех же условиях.
class PulseAddressDialog extends StatefulWidget {
  const PulseAddressDialog({
    super.key,
    required this.initialThreshold,
    required this.estimate,
    required this.errorText,
    this.selectedRowIds = const [],
    this.visibleSelectedRowIds = const [],
    this.resumeScope,
    this.stats,
  });

  final int initialThreshold;
  final List<int> selectedRowIds;
  final List<int> visibleSelectedRowIds;
  final String? resumeScope;
  final MatcherStats? stats;
  final Future<EnrichmentEstimate> Function(String, int, List<int>?) estimate;
  final String Function(Object) errorText;

  @override
  State<PulseAddressDialog> createState() => _PulseAddressDialogState();
}

class _PulseAddressDialogState extends State<PulseAddressDialog> {
  late _PulseScope _scope = switch (widget.resumeScope) {
    'unresolved' => _PulseScope.unresolved,
    'below_100' => _PulseScope.threshold,
    'selected' => _PulseScope.selected,
    _ =>
      widget.selectedRowIds.isNotEmpty
          ? _PulseScope.selected
          : _PulseScope.threshold,
  };
  bool get _selectedOnly => _scope == _PulseScope.selected;
  bool _includeHidden = false;
  int get _hiddenCount =>
      widget.selectedRowIds.length - widget.visibleSelectedRowIds.length;
  List<int>? get _rowIds {
    if (!_selectedOnly) return null;
    return _includeHidden
        ? widget.selectedRowIds
        : widget.visibleSelectedRowIds;
  }

  bool get _overLimit =>
      _selectedOnly && widget.selectedRowIds.length > maxPulseSelectedRows;

  late final _input = TextEditingController(
    text: widget.initialThreshold.clamp(1, 100).toString(),
  );
  final ScrollController _scrollCtrl = ScrollController();
  int? get _threshold {
    if (_scope != _PulseScope.threshold) {
      return widget.initialThreshold.clamp(1, 100);
    }
    final n = int.tryParse(_input.text.trim(), radix: 10);
    return n != null && n >= 1 && n <= 100 ? n : null;
  }

  Timer? _timer;
  int _revision = 0;
  bool _extendLimit = false;
  EnrichmentEstimate? _estimate;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(_threshold!, _revision);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _changed({bool immediate = false}) {
    _timer?.cancel();
    final revision = ++_revision;
    final n = _threshold;
    setState(() {
      _estimate = null;
      _error = null;
      _extendLimit = false;
    });
    if (n == null) return;
    if (immediate) {
      _load(n, revision);
    } else {
      _timer = Timer(
        const Duration(milliseconds: 300),
        () => _load(n, revision),
      );
    }
  }

  Future<void> _load(int threshold, int revision) async {
    final ids = _rowIds;
    if (_overLimit || ids?.isEmpty == true) return;
    try {
      final result = await widget.estimate(_scope.apiName, threshold, ids);
      if (!mounted || revision != _revision) return;
      final confirmed = result.rowIds;
      final stats = widget.stats;
      final sameParameters = switch (_scope) {
        _PulseScope.threshold =>
          result.pulseThreshold == threshold &&
              (confirmed == null || confirmed.isEmpty),
        _PulseScope.unresolved =>
          confirmed == null &&
              result.selectedCount == null &&
              (stats == null ||
                  result.grayZoneTotal <=
                      stats.disputedRemaining + stats.notFound),
        _PulseScope.selected =>
          ids != null &&
              result.selectedCount == ids.length &&
              confirmed != null &&
              confirmed.length == ids.length &&
              confirmed.toSet().containsAll(ids) &&
              result.grayZoneTotal <= ids.length,
      };
      if (result.provider != 'pulse' ||
          result.scope != _scope.apiName ||
          result.grayZoneTotal < 0 ||
          !sameParameters) {
        setState(
          () => _error = switch (_scope) {
            _PulseScope.threshold =>
              'Сервер не подтвердил выбранный порог Pulse AI.',
            _PulseScope.selected =>
              'Сервер не подтвердил выбор отмеченных строк. Проверка не запущена.',
            _PulseScope.unresolved =>
              'Сервер не подтвердил проверку только спорных и ненайденных адресов. Проверка не запущена.',
          },
        );
        return;
      }
      setState(() => _estimate = result);
    } catch (e) {
      if (!mounted || revision != _revision) return;
      setState(() => _error = widget.errorText(e));
    }
  }

  Widget _choice(
    _PulseScope scope,
    String key,
    String label, {
    required bool isDark,
    required bool isNarrow,
    required TextStyle baseLabel,
  }) {
    final selected = _scope == scope;
    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);
    final selectedBg =
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE);
    final selectedBorder =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
    final checkInk =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);
    final idleBg =
        isDark ? const Color(0xFF1B2335) : const Color(0xFFF8FAFC);
    final idleBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);

    final chipTextStyle = baseLabel.copyWith(
      fontSize: 13,
      height: 1.3,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      color: selected ? titleInk : labelInk,
    );

    return ChoiceChip(
      key: ValueKey(key),
      selected: selected,
      showCheckmark: false,
      padding: EdgeInsets.zero,
      labelPadding: EdgeInsets.zero,
      label: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 10 : 12,
          vertical: 7,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (selected)
              Padding(
                padding: const EdgeInsets.only(top: 2, right: 6),
                child: Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: checkInk,
                ),
              ),
            Flexible(
              child: DefaultTextStyle(
                style: chipTextStyle,
                softWrap: true,
                child: Text(
                  label,
                  softWrap: true,
                  style: chipTextStyle,
                ),
              ),
            ),
          ],
        ),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      selectedColor: selectedBg,
      backgroundColor: idleBg,
      side: BorderSide(
        color: selected ? selectedBorder : idleBorder,
        width: selected ? 1.5 : 1.0,
      ),
      onSelected: (active) {
        if (!active) return;
        _scope = scope;
        _includeHidden = false;
        _changed(immediate: true);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = _threshold;
    final est = _estimate;
    final ids = _rowIds;
    final canStart =
        n != null &&
        est != null &&
        est.grayZoneTotal > 0 &&
        (est.estimatedRequests == 0 || est.maxApiCalls >= 2 || _extendLimit);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final screenW = MediaQuery.sizeOf(context).width;
    final isNarrow = screenW < 400;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final bodyInk =
        isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);
    final secondaryInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final surfaceCardBg =
        isDark ? const Color(0xFF1B2335) : const Color(0xFFF8FAFC);
    final surfaceCardBorder =
        isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final dividerColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final errorInk =
        isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);
    final warnInk =
        isDark ? const Color(0xFFFCD34D) : const Color(0xFF9A3412);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
    final cancelFg =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);
    final disabledBtnBg =
        isDark ? const Color(0xFF2D374B) : const Color(0xFFE2E8F0);
    final disabledBtnFg =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;
    final bodyStyle = baseBody.copyWith(
      fontSize: 13.5,
      height: 1.38,
      color: bodyInk,
    );
    final noteStyle = baseBody.copyWith(
      fontSize: 13,
      height: 1.4,
      color: secondaryInk,
    );
    final sectionTitleStyle = (theme.textTheme.titleMedium ?? baseBody)
        .copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          height: 1.3,
          color: titleInk,
        );

    final cancelButton = TextButton(
      onPressed: () => Navigator.pop(context),
      style: TextButton.styleFrom(
        foregroundColor: cancelFg,
        minimumSize: Size(isNarrow ? double.infinity : 0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: baseLabel.copyWith(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: const Text('Отмена'),
    );

    final startButton = FilledButton(
      key: const ValueKey('pulse_start'),
      style: FilledButton.styleFrom(
        backgroundColor: primaryBtnBg,
        foregroundColor: Colors.white,
        disabledBackgroundColor: disabledBtnBg,
        disabledForegroundColor: disabledBtnFg,
        minimumSize: Size(isNarrow ? double.infinity : 0, 44),
        padding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 14 : 18,
          vertical: 10,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: baseLabel.copyWith(
          fontSize: 14.5,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
      ),
      onPressed: canStart
          ? () => Navigator.pop<PulseAddressLaunch>(context, (
              scope: _scope.apiName,
              threshold: n,
              rowIds: ids,
              maxApiCalls: _extendLimit
                  ? est.estimatedRequests.clamp(2, 10000)
                  : est.maxApiCalls,
            ))
          : null,
      child: const Text(
        'Разрешить и проверить',
        textAlign: TextAlign.center,
        softWrap: true,
      ),
    );

    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 12 : 28,
        vertical: isNarrow ? 16 : 24,
      ),
      titlePadding: EdgeInsets.fromLTRB(
        isNarrow ? 16 : 24,
        isNarrow ? 16 : 20,
        isNarrow ? 16 : 24,
        8,
      ),
      contentPadding: EdgeInsets.fromLTRB(
        isNarrow ? 16 : 24,
        4,
        isNarrow ? 16 : 24,
        12,
      ),
      actionsPadding: EdgeInsets.fromLTRB(
        isNarrow ? 16 : 24,
        4,
        isNarrow ? 16 : 24,
        isNarrow ? 14 : 18,
      ),
      title: Text(
        'Проверка адресов с Pulse AI',
        softWrap: true,
        style: (theme.textTheme.titleLarge ?? baseBody).copyWith(
          fontSize: isNarrow ? 18 : 20,
          fontWeight: FontWeight.w700,
          height: 1.25,
          color: titleInk,
        ),
      ),
      content: SizedBox(
        width: 460,
        child: Scrollbar(
          controller: _scrollCtrl,
          child: SingleChildScrollView(
            controller: _scrollCtrl,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.resumeScope == 'selected')
                  Text(
                    'Продолжить проверку ранее отмеченных строк (${widget.selectedRowIds.length})',
                    softWrap: true,
                    style: sectionTitleStyle,
                  )
                else if (widget.resumeScope == 'unresolved')
                  Text(
                    'Продолжить проверку спорных и ненайденных адресов',
                    softWrap: true,
                    style: sectionTitleStyle,
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _choice(
                        _PulseScope.threshold,
                        'pulse_by_threshold',
                        'По порогу',
                        isDark: isDark,
                        isNarrow: isNarrow,
                        baseLabel: baseLabel,
                      ),
                      _choice(
                        _PulseScope.unresolved,
                        'pulse_unresolved',
                        'Спорные и ненайденные',
                        isDark: isDark,
                        isNarrow: isNarrow,
                        baseLabel: baseLabel,
                      ),
                      if (widget.selectedRowIds.isNotEmpty)
                        _choice(
                          _PulseScope.selected,
                          'pulse_selected_only',
                          'Только отмеченные строки (${widget.selectedRowIds.length})',
                          isDark: isDark,
                          isNarrow: isNarrow,
                          baseLabel: baseLabel,
                        ),
                    ],
                  ),
                const SizedBox(height: 12),
                if (ids != null) ...[
                  Text(
                    'Порог не применяется. Проверим отмеченные адреса даже при совпадении 100%.',
                    softWrap: true,
                    style: bodyStyle,
                  ),
                  if (_overLimit) ...[
                    const SizedBox(height: 6),
                    Text(
                      'За один запуск можно проверить до $maxPulseSelectedRows отмеченных строк. Снимите часть отметок и повторите.',
                      softWrap: true,
                      style: bodyStyle.copyWith(
                        color: errorInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ] else if (_hiddenCount > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Отмечено на текущей странице — ${widget.visibleSelectedRowIds.length}',
                      softWrap: true,
                      style: bodyStyle.copyWith(
                        fontWeight: FontWeight.w600,
                        color: titleInk,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: surfaceCardBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: surfaceCardBorder),
                      ),
                      child: CheckboxListTile(
                        key: const ValueKey('pulse_include_hidden'),
                        controlAffinity: ListTileControlAffinity.leading,
                        visualDensity: VisualDensity.compact,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        title: Text(
                          'Включить также скрытые отмеченные строки ($_hiddenCount)',
                          softWrap: true,
                          style: bodyStyle.copyWith(
                            fontWeight: FontWeight.w600,
                            color: titleInk,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            'Отметки из таблицы, которые сейчас не видны. '
                            'В том числе на других страницах и вне результатов поиска.',
                            softWrap: true,
                            style: noteStyle,
                          ),
                        ),
                        value: _includeHidden,
                        onChanged: (value) {
                          _includeHidden = value == true;
                          _changed(immediate: true);
                        },
                      ),
                    ),
                    if (ids.isEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Сейчас на странице нет отмеченных строк.',
                        softWrap: true,
                        style: bodyStyle,
                      ),
                    ],
                  ],
                ] else if (_scope == _PulseScope.unresolved) ...[
                  Text(
                    'Проверим спорные и ненайденные адреса на всех страницах реестра. '
                    'Порог сходства, поиск и отметки в таблице не применяются.',
                    softWrap: true,
                    style: bodyStyle,
                  ),
                  if (widget.stats case final stats?) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Спорные — ${stats.disputedRemaining} · Не найдено — ${stats.notFound}',
                      softWrap: true,
                      style: bodyStyle.copyWith(
                        fontWeight: FontWeight.w600,
                        color: titleInk,
                      ),
                    ),
                  ],
                ] else ...[
                  Text(
                    'Проверить все адреса реестра, у которых сходство с лучшим вариантом ниже порога.',
                    softWrap: true,
                    style: bodyStyle,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      SizedBox(
                        width: 90,
                        child: TextField(
                          key: const ValueKey('pulse_threshold'),
                          controller: _input,
                          onChanged: (_) => _changed(),
                          onTap: () => _input.selection = TextSelection(
                            baseOffset: 0,
                            extentOffset: _input.text.length,
                          ),
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Порог',
                            suffixText: '%',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          key: const ValueKey('pulse_threshold_slider'),
                          value: (n ?? 100).toDouble(),
                          min: 1,
                          max: 100,
                          divisions: 99,
                          label: n == null ? null : '$n%',
                          onChanged: (value) {
                            if (n == value.round()) return;
                            _input.text = value.round().toString();
                            _changed();
                          },
                        ),
                      ),
                    ],
                  ),
                  if (n == null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Введите целое число от 1 до 100.',
                      softWrap: true,
                      style: bodyStyle.copyWith(
                        color: errorInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 10),
                Text(
                  _scope != _PulseScope.threshold
                      ? 'Строки без адреса и ручные решения пропускаются.'
                      : 'Если вариантов нет, сходство равно 0%. Строки без адреса и ручные решения пропускаются.',
                  softWrap: true,
                  style: noteStyle,
                ),
                Divider(height: 22, color: dividerColor),
                if (_error != null) ...[
                  Text(
                    _error!,
                    softWrap: true,
                    style: bodyStyle.copyWith(
                      color: errorInk,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _changed,
                      style: TextButton.styleFrom(foregroundColor: cancelFg),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Повторить расчёт'),
                    ),
                  ),
                ] else if (est != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: surfaceCardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: surfaceCardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          switch (_scope) {
                            _PulseScope.selected =>
                              'К проверке — ${est.grayZoneTotal} из ${est.selectedCount} отмеченных',
                            _PulseScope.unresolved =>
                              est.grayZoneTotal == 0
                                  ? 'Нет новых спорных или ненайденных адресов.'
                                  : 'К проверке по всему реестру — ${est.grayZoneTotal}',
                            _PulseScope.threshold =>
                              est.grayZoneTotal == 0
                                  ? 'Нет новых адресов со сходством ниже $n%.'
                                  : 'Ниже $n% · к проверке ${est.grayZoneTotal}',
                          },
                          softWrap: true,
                          style: sectionTitleStyle,
                        ),
                        const SizedBox(height: 4),
                        if (est.alreadyChecked > 0)
                          Text(
                            'Уже проверено ранее — ${est.alreadyChecked}',
                            softWrap: true,
                            style: bodyStyle,
                          ),
                        if (est.cachedCount > 0)
                          Text(
                            'Из кэша — ${est.cachedCount}',
                            softWrap: true,
                            style: bodyStyle,
                          ),
                        if (est.localOnlyCount > 0)
                          Text(
                            'Только локально — ${est.localOnlyCount}',
                            softWrap: true,
                            style: bodyStyle,
                          ),
                        if (est.estimatedRequests > 0) ...[
                          Text(
                            'До ${est.estimatedRequests} запросов к Google',
                            softWrap: true,
                            style: bodyStyle,
                          ),
                          if (est.estimatedMinutesMax > 0)
                            Text(
                              est.estimatedMinutesMin == est.estimatedMinutesMax
                                  ? 'На все адреса примерно ${est.estimatedMinutesMax} мин.'
                                  : 'На все адреса примерно ${est.estimatedMinutesMin}–${est.estimatedMinutesMax} мин.',
                              softWrap: true,
                              style: bodyStyle,
                            ),
                        ] else if (est.grayZoneTotal > 0)
                          Text(
                            'По текущей оценке запросы к Google не нужны',
                            softWrap: true,
                            style: bodyStyle,
                          ),
                        if (est.exceedsLimit) ...[
                          const SizedBox(height: 6),
                          Text(
                            est.maxApiCalls < 2
                                ? 'Для поиска нужны как минимум два запроса. Увеличьте лимит на этот запуск.'
                                : 'Лимит запросов за запуск — ${est.maxApiCalls}. Проверку можно продолжить позже.',
                            softWrap: true,
                            style: bodyStyle.copyWith(
                              color: warnInk,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (est.maxApiCalls < 10000)
                            CheckboxListTile(
                              controlAffinity: ListTileControlAffinity.leading,
                              visualDensity: VisualDensity.compact,
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              value: _extendLimit,
                              title: Text(
                                'Разрешить до ${est.estimatedRequests.clamp(2, 10000)} запросов только для этого запуска',
                                softWrap: true,
                                style: bodyStyle,
                              ),
                              onChanged: (value) =>
                                  setState(() => _extendLimit = value == true),
                            ),
                        ],
                      ],
                    ),
                  ),
                ] else if (n != null && !_overLimit && ids?.isEmpty != true)
                  const LinearProgressIndicator(),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: surfaceCardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: surfaceCardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Рекомендации появятся в результатах сверки. Спорные привязки подтверждаете вы.',
                        softWrap: true,
                        style: noteStyle.copyWith(
                          fontWeight: FontWeight.w600,
                          color: titleInk,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'При запуске вы разрешаете локальной модели Pulse AI проверять дома в режиме ИИ Google через Chromium. '
                        'В Google передаются только город, улица и дом. Если город пропущен, берём его из реквизитов организации. '
                        'Номера квартир и лицевые счета остаются на сервере.',
                        softWrap: true,
                        style: noteStyle,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: isNarrow
          ? [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  cancelButton,
                  const SizedBox(height: 6),
                  startButton,
                ],
              ),
            ]
          : [
              cancelButton,
              startButton,
            ],
    );
  }
}

class PulseAddressAdvice extends StatelessWidget {
  const PulseAddressAdvice({
    super.key,
    required this.item,
    this.compact = false,
    this.onAccept,
  });

  final MatcherRowItem item;
  final bool compact;
  final VoidCallback? onAccept;

  @override
  Widget build(BuildContext context) {
    final result = item.pulseResult;
    if (result == null) return const SizedBox.shrink();
    // После выбора адреса исчезает только действие. Результат проверки
    // дома и помещения по-прежнему относится к исходной строке.
    final suggestion = item.pulseSuggestion;
    final theme = Theme.of(context);
    final accent = result.hasError
        ? AppTheme.orange(context)
        : result.browserChecked == false
        ? theme.colorScheme.onSurfaceVariant
        : AppTheme.accent(context);
    final title = switch (suggestion) {
      _ when result.hasError =>
        'Pulse AI не завершил проверку · ${result.statusRu}',
      _ when result.statusRu.isNotEmpty => 'Pulse AI · ${result.statusRu}',
      null => 'Pulse AI',
      (rank: final int rank, address: _, refIndex: _) =>
        'Pulse AI предлагает вариант № $rank',
      _ => 'Pulse AI предлагает адрес из эталона',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                result.hasError
                    ? Icons.warning_amber_rounded
                    : Icons.auto_awesome_rounded,
                size: 15,
                color: accent,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          if (suggestion != null) ...[
            if (result.statusRu.isNotEmpty)
              Text(
                suggestion.rank == null
                    ? 'Предложенный адрес'
                    : 'Вариант № ${suggestion.rank}',
                style: theme.textTheme.bodySmall,
              ),
            Text(
              suggestion.address,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ] else if (item.hasManualOverride &&
              result.suggestedAddress.isNotEmpty)
            Text(
              'Ранее Pulse AI предлагал адрес · ${result.suggestedAddress}',
              style: theme.textTheme.bodySmall,
            ),
          _PulseComments(result: result, compact: compact),
          if (suggestion != null && onAccept != null)
            FilledButton.tonal(
              key: ValueKey('pulse_accept_${item.rowIndex}'),
              onPressed: onAccept,
              child: const Text('Принять подсказку'),
            ),
        ],
      ),
    );
  }
}

class _PulseComments extends StatelessWidget {
  const _PulseComments({required this.result, this.compact = false});

  final MatcherPulseResult result;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final style = compact ? theme.bodySmall : theme.bodyMedium;
    final houseLabel = switch (result.commentSource) {
      'google' => 'Дом (Google)',
      'local' => 'Дом (локально)',
      _ => 'Дом',
    };
    Widget detail(String label, String message) => Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label · ',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            TextSpan(text: message),
          ],
        ),
        style: style,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (result.aiComment.isNotEmpty) detail(houseLabel, result.aiComment),
        if (result.unitComment.isNotEmpty)
          detail('Помещение', result.unitComment),
        if ((result.aiComment.isEmpty || result.hasError) &&
            result.reason.isNotEmpty &&
            result.reason != result.aiComment &&
            result.reason != result.unitComment)
          Text(result.reason, style: style),
      ],
    );
  }
}

Future<bool> confirmPulseAddress(
  BuildContext context,
  MatcherRowItem item,
  PulseSuggestion suggestion,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => _ConfirmPulseAddressDialog(
      item: item,
      suggestion: suggestion,
    ),
  );
  return confirmed == true;
}

class _ConfirmPulseAddressDialog extends StatefulWidget {
  const _ConfirmPulseAddressDialog({
    required this.item,
    required this.suggestion,
  });

  final MatcherRowItem item;
  final PulseSuggestion suggestion;

  @override
  State<_ConfirmPulseAddressDialog> createState() =>
      _ConfirmPulseAddressDialogState();
}

class _ConfirmPulseAddressDialogState
    extends State<_ConfirmPulseAddressDialog> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  static bool _hasPulseComments(MatcherPulseResult result) {
    if (result.aiComment.isNotEmpty || result.unitComment.isNotEmpty) {
      return true;
    }
    return (result.aiComment.isEmpty || result.hasError) &&
        result.reason.isNotEmpty &&
        result.reason != result.aiComment &&
        result.reason != result.unitComment;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final screenW = MediaQuery.sizeOf(context).width;
    final isNarrow = screenW < 400;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final refLabelInk =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);
    final sourceBg =
        isDark ? const Color(0xFF1B2335) : const Color(0xFFF8FAFC);
    final sourceBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1);
    final refBg =
        isDark ? const Color(0xFF17253D) : const Color(0xFFEFF6FF);
    final refBorder =
        isDark ? const Color(0xFF3B82F6) : const Color(0xFF93C5FD);
    final commentBg =
        isDark ? const Color(0xFF1E2638) : const Color(0xFFF1F5F9);
    final commentBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1);
    final warnBg =
        isDark ? const Color(0xFF332612) : const Color(0xFFFFFBEB);
    final warnBorder =
        isDark ? const Color(0xFFB45309) : const Color(0xFFD97706);
    final warnIcon =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    final warnInk =
        isDark ? const Color(0xFFFEF3C7) : const Color(0xFF7C2D12);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
    final cancelFg =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseTitle = theme.textTheme.titleMedium ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final addressStyle = baseTitle.copyWith(
      fontSize: isNarrow ? 14.5 : 15.5,
      fontWeight: FontWeight.w600,
      height: 1.35,
      color: titleInk,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final cancelButton = TextButton(
      onPressed: () => Navigator.pop(context),
      style: TextButton.styleFrom(
        foregroundColor: cancelFg,
        minimumSize: Size(isNarrow ? double.infinity : 0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: baseLabel.copyWith(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: const Text('Отмена'),
    );

    final confirmButton = FilledButton(
      key: const ValueKey('pulse_confirm'),
      style: FilledButton.styleFrom(
        backgroundColor: primaryBtnBg,
        foregroundColor: Colors.white,
        minimumSize: Size(isNarrow ? double.infinity : 0, 44),
        padding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 14 : 18,
          vertical: 10,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: baseLabel.copyWith(
          fontSize: 14.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      onPressed: () => Navigator.pop(context, true),
      child: const Text('Сопоставить'),
    );

    final pulseResult = widget.item.pulseResult;

    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 12 : 28,
        vertical: isNarrow ? 16 : 24,
      ),
      titlePadding: EdgeInsets.fromLTRB(
        isNarrow ? 16 : 24,
        isNarrow ? 16 : 20,
        isNarrow ? 16 : 24,
        8,
      ),
      contentPadding: EdgeInsets.fromLTRB(
        isNarrow ? 16 : 24,
        4,
        isNarrow ? 10 : 18,
        12,
      ),
      actionsPadding: EdgeInsets.fromLTRB(
        isNarrow ? 16 : 24,
        4,
        isNarrow ? 16 : 24,
        isNarrow ? 14 : 18,
      ),
      title: Text(
        'Принять подсказку Pulse AI?',
        softWrap: true,
        style: (theme.textTheme.titleLarge ?? baseBody).copyWith(
          fontSize: isNarrow ? 18 : 20,
          fontWeight: FontWeight.w700,
          height: 1.25,
          color: titleInk,
        ),
      ),
      content: SizedBox(
        width: 480,
        child: Scrollbar(
          controller: _scrollCtrl,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _scrollCtrl,
            padding: const EdgeInsets.only(right: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: sourceBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: sourceBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Проверяемая строка № ${widget.item.rowIndex + 1}',
                        softWrap: true,
                        style: baseBody.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                          color: labelInk,
                        ),
                      ),
                      const SizedBox(height: 5),
                      SelectableText(
                        widget.item.rawAddress,
                        style: addressStyle,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: refBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: refBorder, width: 1.25),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Адрес в эталоне',
                        softWrap: true,
                        style: baseBody.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: refLabelInk,
                        ),
                      ),
                      const SizedBox(height: 5),
                      SelectableText(
                        widget.suggestion.address,
                        style: addressStyle,
                      ),
                    ],
                  ),
                ),
                if (pulseResult != null && _hasPulseComments(pulseResult)) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: commentBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: commentBorder),
                    ),
                    child: DefaultTextStyle.merge(
                      style: baseBody.copyWith(
                        fontSize: 13,
                        height: 1.38,
                        color: titleInk,
                      ),
                      child: _PulseComments(result: pulseResult),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(11),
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
                          Icons.warning_amber_rounded,
                          size: 18,
                          color: warnIcon,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Сверьте дом и помещение. Выбор сохранится вручную только для этой строки.',
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            height: 1.38,
                            color: warnInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: isNarrow
          ? [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  cancelButton,
                  const SizedBox(height: 6),
                  confirmButton,
                ],
              ),
            ]
          : [
              cancelButton,
              confirmButton,
            ],
    );
  }
}
