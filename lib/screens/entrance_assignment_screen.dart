import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/gis_details_models.dart';
import '../services/base_api_service.dart';
import '../utils/app_theme.dart';
import '../utils/realtime_screen_mixin.dart';
import '../widgets/house_field_label.dart';
import '../widgets/ios_ui.dart';

/// Адрес остаётся над прокручиваемым содержимым обоих экранов.
PreferredSizeWidget houseAddressBar(BuildContext context, String address) {
  final style = Theme.of(context).textTheme.bodyMedium!.copyWith(
    fontSize: 13,
    color: Theme.of(context).colorScheme.onSurface,
  );
  final width =
      MediaQuery.sizeOf(context).width -
      MediaQuery.paddingOf(context).horizontal -
      32;
  final painter = TextPainter(
    text: TextSpan(text: address, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout(maxWidth: width.clamp(1.0, double.infinity));
  final height = painter.height.ceilToDouble() + 10;
  painter.dispose();
  return PreferredSize(
    preferredSize: Size.fromHeight(height),
    child: Container(
      alignment: Alignment.centerLeft,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppTheme.glassBorder(context)),
        ),
      ),
      child: Text(address, style: style),
    ),
  );
}

/// Распределение помещений дома по подъездам.
///
/// Подъезд помещения — колонка C листа «Жилые помещения» шаблона импорта
/// сведений о МКД. Портал связывает помещение с листом «Подъезды»
/// ДОСЛОВНО по номеру, а пустой подъезд понимает как помещение с
/// отдельным входом.
///
/// Руками в доме на сотню квартир это не заполнить, поэтому экран
/// работает диапазонами номеров: кв. 1-40 — первый подъезд, 41-80 —
/// второй. Так подъезды и устроены в жизни.
class EntranceAssignmentScreen extends ConsumerStatefulWidget {
  final int locationId;
  final String houseName;

  /// Подъезды дома — из них собираются строки по умолчанию.
  final List<Entrance> entrances;

  const EntranceAssignmentScreen({
    super.key,
    required this.locationId,
    required this.houseName,
    required this.entrances,
  });

  @override
  ConsumerState<EntranceAssignmentScreen> createState() =>
      _EntranceAssignmentScreenState();
}

/// Строка распределения: подъезд и диапазон номеров помещений.
class _Row {
  final TextEditingController entrance;
  final TextEditingController from;
  final TextEditingController to;

  _Row(String entranceNumber, {String from = '', String to = ''})
    : entrance = TextEditingController(text: entranceNumber),
      from = TextEditingController(text: from),
      to = TextEditingController(text: to);

  void dispose() {
    entrance.dispose();
    from.dispose();
    to.dispose();
  }
}

class _EntranceAssignmentScreenState
    extends ConsumerState<EntranceAssignmentScreen>
    with RealtimeScreenMixin<EntranceAssignmentScreen> {
  late List<_Row> _rows;

  /// Квартир в доме — для кнопки «Разбить поровну».
  ///
  /// Заполняется САМО по размещённым помещениям: вводить число руками
  /// бессмысленно, приложение знает его точнее — это количество жилых
  /// лицевых счетов дома.
  final _total = TextEditingController();

  /// Сколько помещений посчитал сервер; null — ещё не ответил.
  int? _placedCount;

  bool _overwrite = false;
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _result;

  /// Предпросмотр это или уже сохранение — итог показывается по-разному.
  bool _resultIsPreview = true;

  /// Чем считали в последний раз: автоматически или по диапазонам.
  /// От этого зависит, что повторять кнопкой «с перезаписью».
  bool _lastWasAuto = false;
  final _rowErrors = <int, String>{};
  final _resultKey = GlobalKey();
  int _revision = 0;

  void _invalidate() {
    _revision++;
    _rowErrors.clear();
    _result = null;
    _error = null;
  }

  void _onInput(String _) {
    if (_result != null || _error != null || _rowErrors.isNotEmpty) {
      setState(_invalidate);
    }
  }

  void _showResult() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _resultKey.currentContext;
      if (mounted && target != null) {
        Scrollable.ensureVisible(target, alignment: 0.3);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    final numbers = widget.entrances
        .map((e) => e.number.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    _rows = (numbers.isEmpty ? <String>['1'] : numbers)
        .map((n) => _Row(n))
        .toList();
    _loadPlaced();
    subscribeRealtime(
      const {'account', 'gis_entrance'},
      where: (e) => e.isBulkReload || e.locationId == widget.locationId,
      readsFromServer: true,
      onEvents: (_) {
        if (_resultIsPreview) setState(_invalidate);
        _loadPlaced();
      },
    );
  }

  /// Количество размещённых помещений — с сервера.
  ///
  /// Ошибку глушим: без числа поле просто остаётся пустым и его можно
  /// заполнить руками.
  Future<void> _loadPlaced() async {
    try {
      final response = await ref
          .read(dioProvider)
          .get('/locations/${widget.locationId}/computed-stats');
      final data = (response.data as Map).cast<String, dynamic>();
      final count = (data['living_count'] as num?)?.toInt() ?? 0;
      if (!mounted || count <= 0) return;
      setState(() {
        _placedCount = count;
        if (_total.text.trim().isEmpty) _total.text = count.toString();
      });
    } catch (_) {
      // число впишут руками
    }
  }

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    _total.dispose();
    super.dispose();
  }

  /// Раскидывает квартиры по подъездам поровну.
  ///
  /// Остаток отдаём первым подъездам: в доме с 45 квартирами и двумя
  /// подъездами это 1-23 и 24-45, а не 1-22 и 23-44 с потерянной
  /// квартирой.
  void _splitEvenly() {
    final total = int.tryParse(_total.text.trim()) ?? 0;
    if (total <= 0 || _rows.isEmpty) {
      setState(() {
        _invalidate();
        _error = 'Укажите, сколько в доме квартир';
      });
      _showResult();
      return;
    }
    final base = total ~/ _rows.length;
    var extra = total % _rows.length;
    var start = 1;
    for (final row in _rows) {
      var size = base;
      if (extra > 0) {
        size += 1;
        extra -= 1;
      }
      if (size <= 0) {
        row.from.text = '';
        row.to.text = '';
        continue;
      }
      row.from.text = '$start';
      row.to.text = '${start + size - 1}';
      start += size;
    }
    setState(_invalidate);
  }

  List<Map<String, dynamic>> _groups() {
    final groups = <Map<String, dynamic>>[];
    for (final (index, row) in _rows.indexed) {
      if (row.from.text.trim().isEmpty && row.to.text.trim().isEmpty) continue;
      final entrance = row.entrance.text.trim();
      final from = int.tryParse(row.from.text.trim());
      final to = int.tryParse(row.to.text.trim());
      if (entrance.isEmpty || from == null || to == null) {
        _rowErrors[index] =
            'Строка ${index + 1}. Укажите подъезд и обе границы диапазона.';
      } else if (from < 1 || to < from) {
        _rowErrors[index] =
            'Строка ${index + 1}. Номера квартир начинаются с 1. Конец не может быть меньше начала.';
      } else {
        groups.add({'entrance': entrance, 'range_from': from, 'range_to': to});
      }
    }
    return groups;
  }

  String _summary(
    bool auto,
    List<Map<String, dynamic>> groups,
    bool overwrite,
  ) {
    return [
      if (auto)
        'Автоматически по всем жилым помещениям'
      else
        for (final group in groups)
          'Подъезд ${group['entrance']} · кв. ${group['range_from']}–${group['range_to']}',
      overwrite
          ? 'Перезапись включена. Уже заполненные номера подъездов могут измениться.'
          : 'Перезапись выключена. Заполненные номера подъездов сохранятся.',
    ].join('\n');
  }

  String _resultSummary = '';

  Future<void> _run({required bool auto, required bool previewOnly}) async {
    if (_busy) return;
    _invalidate();
    final groups = auto ? <Map<String, dynamic>>[] : _groups();
    if (!auto && (groups.isEmpty || _rowErrors.isNotEmpty)) {
      setState(
        () => _error = _rowErrors.isNotEmpty
            ? 'Проверьте строки: ${_rowErrors.keys.map((i) => i + 1).join(', ')}'
            : 'Заполните подъезд и диапазон хотя бы в одной строке',
      );
      _showResult();
      return;
    }

    final revision = _revision;
    final overwrite = _overwrite;
    final summary = _summary(auto, groups, overwrite);
    final data = {
      'location_id': widget.locationId,
      if (auto) 'auto': true else 'groups': groups,
      'overwrite': overwrite,
    };
    Future<Map<String, dynamic>> request(bool dryRun) async {
      final response = await ref
          .read(dioProvider)
          .post(
            '/accounts/assign-entrances',
            data: {...data, 'dry_run': dryRun},
            options: Options(receiveTimeout: const Duration(minutes: 5)),
          );
      return Map<String, dynamic>.from(response.data as Map);
    }

    setState(() {
      _busy = true;
      _resultIsPreview = true;
      _lastWasAuto = auto;
      _resultSummary = summary;
    });
    try {
      final preview = await request(true);
      if (!mounted) return;
      if (revision != _revision) {
        setState(() => _error = 'Данные дома обновились. Повторите проверку.');
        return;
      }
      final count = preview['updated'];
      if (count is! num || preview['dry_run'] != true) {
        setState(
          () => _error =
              'Не удалось проверить количество изменений. Повторите проверку.',
        );
        return;
      }
      setState(() => _result = preview);
      if (previewOnly || count == 0) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: const Text('Сохранить распределение?'),
          content: Text(
            [
              widget.houseName,
              summary,
              'Изменится лицевых счетов — $count',
              'Без подъезда останется — ${preview['without_entrance'] ?? 'нет данных'}',
              for (final warning in (preview['warnings'] as List?) ?? const [])
                '• $warning',
            ].join('\n\n'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(overwrite ? 'Сохранить с перезаписью' : 'Сохранить'),
            ),
          ],
        ),
      );
      if (!mounted || confirm != true) return;
      if (revision != _revision) {
        setState(() => _error = 'Данные дома обновились. Повторите проверку.');
        return;
      }
      setState(() {
        _result = null;
        _resultIsPreview = false;
      });
      final saved = await request(false);
      if (mounted) setState(() => _result = saved);
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _showResult();
      }
    }
  }

  Widget _buttons(Widget first, Widget second) => LayoutBuilder(
    builder: (_, constraints) {
      if (constraints.maxWidth < 360) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 8), second],
        );
      }
      return Row(
        children: [
          Expanded(child: first),
          const SizedBox(width: 10),
          Expanded(child: second),
        ],
      );
    },
  );

  String _message(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['detail'] != null) {
        final detail = data['detail'];
        if (detail is List) {
          return detail
              .map((e) => e is Map ? '${e['msg'] ?? e}' : '$e')
              .join('; ');
        }
        return '$detail';
      }
      return error.message ?? 'Ошибка сети';
    }
    return '$error';
  }

  Color _secondaryTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFD1D1D6) : const Color(0xFF3A3A44);
  }

  Color _warningTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFFFB340) : const Color(0xFF9A3412);
  }

  bool _fieldLabelFits(
    BuildContext context,
    String text,
    double fieldWidth, {
    required TextStyle labelStyle,
    required double horizontalInset,
  }) {
    if (!fieldWidth.isFinite) return true;
    final theme = Theme.of(context);
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);

    final effectiveLabelStyle = (theme.textTheme.bodyLarge ?? const TextStyle())
        .merge(theme.inputDecorationTheme.labelStyle)
        .merge(labelStyle);
    final unfloatedMaxW =
        (fieldWidth - horizontalInset - 12).clamp(20.0, double.infinity);
    final unfloated = TextPainter(
      text: TextSpan(text: text, style: effectiveLabelStyle),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final fitsUnfloated = unfloated.width <= unfloatedMaxW;
    unfloated.dispose();
    if (!fitsUnfloated) return false;

    final effectiveFloatingStyle = effectiveLabelStyle
        .merge(theme.inputDecorationTheme.floatingLabelStyle)
        .copyWith(
          fontSize: (effectiveLabelStyle.fontSize ?? 14.0) * 0.75,
        );
    final floatingMaxW =
        (fieldWidth - horizontalInset - 20).clamp(20.0, double.infinity);
    final floating = TextPainter(
      text: TextSpan(text: text, style: effectiveFloatingStyle),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final fitsFloating = floating.width <= floatingMaxW;
    floating.dispose();
    return fitsFloating;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final accent = AppTheme.accent(context);
    final secondary = _secondaryTextColor(context);
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(1.0);
    final clampedScale = textScale.clamp(1.0, 1.5);
    final isShort = media.size.height < 420;
    final resolvedContentPad = theme.inputDecorationTheme.contentPadding
        ?.resolve(Directionality.of(context));
    final fieldHorizontalInset = (resolvedContentPad?.horizontal ?? 24.0) + 4.0;
    final fieldLabelStyle = TextStyle(
      fontSize: 14,
      letterSpacing: 0,
      color: secondary,
    );
    final compactFieldPad = isShort
        ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
        : null;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        titleSpacing: 4,
        title: const Text(
          'Квартиры по подъездам',
          maxLines: 2,
          style: TextStyle(fontSize: 17, height: 1.15),
        ),
        bottom: houseAddressBar(context, widget.houseName),
      ),
      body: Center(
        child: IosAdaptiveBody(
          maxWidth: 760,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.surface.withAlpha(isDark ? 190 : 220),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.glassBorder(context),
                    ),
                  ),
                  child: Text(
                    'Подъезд проставляется лицевым счетам по номеру помещения. '
                    'В выгрузке это колонка C листа «Жилые помещения» шаблона '
                    'сведений о МКД: по ней портал связывает квартиру с '
                    'подъездом.',
                    style: TextStyle(
                      fontSize: 13,
                      color: secondary,
                      height: 1.42,
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Главная кнопка: ничего заполнять не нужно, приложение само
                // считает подъезды и помещения.
                IosGlassCard(
                  tintColor: accent,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          IosSquircleIcon(
                            icon: Icons.auto_awesome_rounded,
                            color: accent,
                            size: 32,
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Не знаете, какие квартиры в каком подъезде?',
                              style: TextStyle(
                                fontSize: 14.5,
                                height: 1.28,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Приложение возьмёт подъезды дома (или их количество из '
                        'карточки) и раскинет помещения подряд и поровну — так '
                        'они и пронумерованы в доме. Нежилые помещения не '
                        'трогает: у них своя нумерация.',
                        style: TextStyle(
                          fontSize: 13,
                          color: secondary,
                          height: 1.42,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _buttons(
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _run(auto: true, previewOnly: true),
                          child: const Text('Посчитать'),
                        ),
                        FilledButton(
                          onPressed: _busy
                              ? null
                              : () => _run(auto: true, previewOnly: false),
                          child: const Text('Распределить'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(Icons.tune_rounded, size: 18, color: accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Или задайте диапазоны вручную',
                          style: TextStyle(
                            fontSize: 14.5,
                            height: 1.25,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                IosGlassCard(
                  padding: EdgeInsets.fromLTRB(
                    14,
                    textScale >= 1.3 ? 18 : 14,
                    14,
                    14,
                  ),
                  child: LayoutBuilder(
                    builder: (cardCtx, cardBox) {
                      final totalW = cardBox.maxWidth < 360
                          ? cardBox.maxWidth
                          : (cardBox.maxWidth - 10) / 2;
                      final totalUseExternal = !_fieldLabelFits(
                        cardCtx,
                        'Всего квартир в доме',
                        totalW,
                        labelStyle: fieldLabelStyle,
                        horizontalInset: fieldHorizontalInset,
                      );
                      final totalField = TextField(
                        controller: _total,
                        enabled: !_busy,
                        onChanged: _onInput,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        scrollPadding: EdgeInsets.fromLTRB(
                          20,
                          (totalUseExternal ? 34.0 : 22.0) * clampedScale,
                          20,
                          12,
                        ),
                        decoration: InputDecoration(
                          floatingLabelStyle: houseFieldLabel(context),
                          labelText:
                              totalUseExternal ? null : 'Всего квартир в доме',
                          labelStyle: fieldLabelStyle,
                          helperText: _placedCount == null
                              ? null
                              : 'Размещено помещений: $_placedCount',
                          helperMaxLines: 3,
                          helperStyle: TextStyle(
                            fontSize: 12,
                            color: secondary,
                          ),
                          isDense: true,
                          contentPadding: compactFieldPad,
                        ),
                      );
                      final totalInput = totalUseExternal
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Всего квартир в доме',
                                  softWrap: true,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.28,
                                    fontWeight: FontWeight.w600,
                                    color: cs.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                totalField,
                              ],
                            )
                          : totalField;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buttons(
                            totalInput,
                            OutlinedButton(
                              onPressed: _busy ? null : _splitEvenly,
                              child: const Text('Разбить поровну'),
                            ),
                          ),
                          const SizedBox(height: 12),
                          for (var i = 0; i < _rows.length; i++) _rowEditor(i),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => setState(() {
                                      _invalidate();
                                      _rows.add(_Row(''));
                                    }),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Ещё подъезд'),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),

                const SizedBox(height: 12),
                IosGlassCard(
                  child: SwitchListTile.adaptive(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    value: _overwrite,
                    onChanged: _busy
                        ? null
                        : (v) => setState(() {
                            _invalidate();
                            _overwrite = v;
                          }),
                    title: const Text(
                      'Перезаписывать заполненный подъезд',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        'По умолчанию счёт с уже указанным подъездом не трогаем: '
                        'его могли поправить вручную.',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.38,
                          color: secondary,
                        ),
                      ),
                    ),
                  ),
                ),

                if (_error != null || _result != null)
                  SizedBox(key: _resultKey),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  IosGlassCard(
                    tintColor: AppTheme.red(context),
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.red(context),
                      ),
                    ),
                  ),
                ],

                if (_result != null) ...[
                  const SizedBox(height: 16),
                  _resultCard(cs),
                ],

                const SizedBox(height: 20),
                _buttons(
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _run(auto: false, previewOnly: true),
                    child: const Text('Проверить'),
                  ),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _run(auto: false, previewOnly: false),
                    child: Text(_busy ? 'Подождите…' : 'Проставить'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _rowEditor(int index) {
    final row = _rows[index];
    final secondary = _secondaryTextColor(context);
    final warningColor = _warningTextColor(context);
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(1.0);
    final clampedScale = textScale.clamp(1.0, 1.5);
    final isShort = media.size.height < 420;
    final fieldLabelStyle = TextStyle(
      fontSize: 14,
      letterSpacing: 0,
      color: secondary,
    );
    final compactFieldPad = isShort
        ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
        : null;

    Widget field(
      String label,
      TextEditingController ctrl, {
      bool number = true,
    }) {
      return TextField(
        controller: ctrl,
        enabled: !_busy,
        onChanged: _onInput,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        inputFormatters: number
            ? [FilteringTextInputFormatter.digitsOnly]
            : null,
        scrollPadding: EdgeInsets.fromLTRB(
          20,
          22.0 * clampedScale,
          20,
          12,
        ),
        decoration: InputDecoration(
          floatingLabelStyle: houseFieldLabel(context),
          labelText: label,
          labelStyle: fieldLabelStyle,
          isDense: true,
          contentPadding: compactFieldPad,
        ),
      );
    }

    final entrance = field('Подъезд', row.entrance, number: false);
    final remove = IconButton(
      tooltip: 'Убрать строку',
      onPressed: _busy || _rows.length == 1
          ? null
          : () => setState(() {
              _invalidate();
              final removed = _rows.removeAt(index);
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => removed.dispose(),
              );
            }),
      icon: const Icon(Icons.close_rounded, size: 18),
    );
    final limits = LayoutBuilder(
      builder: (context, constraints) {
        final from = field('с кв.', row.from);
        final to = field('по кв.', row.to);
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        if (constraints.maxWidth < 240 * scale) {
          return Column(
            children: [
              from,
              SizedBox(height: scale >= 1.3 ? 12 : 8),
              to,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: from),
            const SizedBox(width: 8),
            Expanded(child: to),
          ],
        );
      },
    );
    final entranceText = row.entrance.text.trim();
    final fromText = row.from.text.trim();
    final toText = row.to.text.trim();
    final hasAnyBound = fromText.isNotEmpty || toText.isNotEmpty;
    final hasBothBounds = fromText.isNotEmpty && toText.isNotEmpty;
    String? liveHint;
    if (hasAnyBound && !hasBothBounds) {
      liveHint =
          'Строка ${index + 1}: заполните оба поля диапазона («с кв.» и «по кв.»)';
    } else if (hasBothBounds && entranceText.isEmpty) {
      liveHint = 'Строка ${index + 1}: укажите номер подъезда';
    }
    final displayError = _rowErrors[index] ?? liveHint;

    return Padding(
      key: ObjectKey(row),
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (index > 0) ...[
            Divider(
              height: 1,
              color: AppTheme.glassBorder(context),
            ),
            const SizedBox(height: 10),
          ],
          Padding(
            padding: EdgeInsets.only(bottom: textScale >= 1.3 ? 14 : 10),
            child: Text(
              'Строка ${index + 1}',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: displayError != null ? warningColor : secondary,
              ),
            ),
          ),
          LayoutBuilder(
            builder: (_, constraints) {
              if (constraints.maxWidth < 380 * clampedScale) {
                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: entrance),
                        remove,
                      ],
                    ),
                    SizedBox(height: textScale >= 1.3 ? 12 : 8),
                    limits,
                  ],
                );
              }
              return Row(
                children: [
                  SizedBox(
                    width: (112 * textScale).clamp(112.0, 168.0),
                    child: entrance,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: limits),
                  remove,
                ],
              );
            },
          ),
          if (displayError != null)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                displayError,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: _rowErrors[index] != null
                      ? AppTheme.red(context)
                      : warningColor,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _resultCard(ColorScheme cs) {
    final result = _result!;
    final byEntrance = (result['by_entrance'] as List?) ?? const [];
    final warnings = (result['warnings'] as List?) ?? const [];
    final updated = result['updated'] ?? 0;
    final kept = result['kept'] ?? 0;
    final without = result['without_entrance'] ?? 0;
    final blocked = (result['blocked_by_filled'] as num?)?.toInt() ?? 0;
    final same = (result['already_same'] as num?)?.toInt() ?? 0;
    final secondary = _secondaryTextColor(context);
    final warningColor = _warningTextColor(context);

    return IosGlassCard(
      tintColor: AppTheme.accent(context),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _resultIsPreview ? 'Предпросмотр — ничего не сохранено' : 'Готово',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(_resultSummary),
          const SizedBox(height: 6),
          Text(
            _resultIsPreview
                ? 'Подъезд будет проставлен: $updated. Оставлено как есть: '
                      '$kept. Останутся без подъезда: $without.'
                : 'Подъезд проставлен: $updated. Оставлено как есть: $kept. '
                      'Без подъезда: $without.',
            style: TextStyle(
              fontSize: 13,
              height: 1.38,
              color: secondary,
            ),
          ),
          // ПОЧЕМУ НИЧЕГО НЕ ИЗМЕНИЛОСЬ — сразу под числами.
          //
          // «Проставлено 0, оставлено 165» выглядит поломкой, хотя
          // причина обычная: подъезд уже стоит, а перезапись выключена.
          // Здесь же и кнопка, которая повторяет расчёт с перезаписью —
          // иначе оператору надо догадаться вернуться к галочке.
          if (blocked > 0) ...[
            const SizedBox(height: 8),
            Text(
              'У $blocked помещений подъезд уже заполнен другим значением, '
              'а перезапись выключена.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w500,
                color: warningColor,
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                ),
                onPressed: _busy
                    ? null
                    : () {
                        setState(() => _overwrite = true);
                        _run(auto: _lastWasAuto, previewOnly: true);
                      },
                icon: const Icon(Icons.autorenew, size: 16),
                label: const Text(
                  'Проверить с перезаписью',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ),
          ] else if (same > 0 && updated == 0) ...[
            const SizedBox(height: 6),
            Text(
              'У всех $same помещений подъезд уже совпадает с расчётом — '
              'менять нечего.',
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurface.withAlpha(165),
              ),
            ),
          ],
          if (byEntrance.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final item in byEntrance)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      'подъезд ${item['entrance']}: ${item['count']}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
              ],
            ),
          ],
          if (warnings.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Замечания (${warnings.length})',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            for (final w in warnings.take(20))
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '• $w',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: cs.onSurface.withAlpha(170),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
