import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../help/accountant_guide.dart';
import '../models/permission_key.dart';
import '../services/permission_service.dart';
import '../utils/app_theme.dart';
import '../utils/meter_number.dart';
import '../widgets/ios_ui.dart';
import '../widgets/offline_guard.dart';
import 'billing_access.dart';
import 'billing_screen.dart';
import 'gis_screen.dart';
import 'meters/meter_bulk_readings_screen.dart';
import 'receipt_generation_screen.dart';
import 'resource_rules_screen.dart';

export '../help/accountant_guide.dart' show AccountantTopic;

Future<void> openAccountantHelp(
  BuildContext context, {
  AccountantTopic topic = AccountantTopic.start,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    settings: RouteSettings(name: '/help/accountant/${topic.name}'),
    builder: (_) => AccountantHelpScreen(initialTopic: topic),
  ),
);

class AccountantHelpButton extends StatelessWidget {
  final AccountantTopic topic;

  const AccountantHelpButton(this.topic, {super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('accountant_help_button'),
    tooltip: 'Инструкция бухгалтера',
    icon: Icon(Icons.help_outline_rounded, color: AppTheme.accent(context)),
    onPressed: () => openAccountantHelp(context, topic: topic),
  );
}

class AccountantHelpScreen extends StatefulWidget {
  final AccountantTopic initialTopic;

  const AccountantHelpScreen({
    super.key,
    this.initialTopic = AccountantTopic.start,
  });

  @override
  State<AccountantHelpScreen> createState() => _AccountantHelpScreenState();
}

class _AccountantHelpScreenState extends State<AccountantHelpScreen> {
  late AccountantTopic _topic = widget.initialTopic;
  final _query = TextEditingController();
  final _searchAnchor = GlobalKey();
  final _done = <int>{};
  final _scroll = ScrollController(keepScrollOffset: false);
  final _target = GlobalKey();
  GuideArticle? _jumpTo;
  String _search = '';

  @override
  void dispose() {
    _scroll.dispose();
    _query.dispose();
    super.dispose();
  }

  void _changed(String value) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _search = value.trim();
      _jumpTo = null;
    });
  }

  void _select(AccountantTopic topic, [GuideArticle? target]) {
    FocusScope.of(context).unfocus();
    _query.clear();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _search = '';
      _topic = topic;
      _jumpTo = target;
    });
    if (target != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !identical(target, _jumpTo)) return;
        final anchor = _target.currentContext;
        if (anchor != null) Scrollable.ensureVisible(anchor);
      });
    }
  }

  // Для чтения справки сессия и подключение не нужны. Права проверяем
  // только при переходе из инструкции к рабочему разделу.
  void _open(GuideDestination destination) {
    FocusScope.of(context).unfocus();
    final settings = RouteSettings(name: '/accountant/${destination.name}');
    final page = switch (destination) {
      GuideDestination.rules => const ResourceRulesScreen(),
      GuideDestination.readings => const MeterBulkReadingsScreen(),
      GuideDestination.billing => const BillingScreen(),
      GuideDestination.receipts => const ReceiptGenerationScreen(),
      GuideDestination.gis => const OfflineGuard(
        feature: 'ГИС ЖКХ',
        child: GisScreen(),
      ),
    };
    if (BillingAccess.appliesTo(page)) {
      BillingAccess.open(context, page, settings: settings);
      return;
    }
    final permissions = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(permissionStateProvider);
    final allowed = switch (destination) {
      GuideDestination.readings => permissions.hasPermission(
        PermissionKey.meterRead,
      ),
      GuideDestination.gis =>
        permissions.hasPermission(PermissionKey.dataExport) ||
            permissions.hasPermission(PermissionKey.dataImport),
      _ => permissions.hasPermission(PermissionKey.accountRead),
    };
    if (!allowed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Нет доступа к разделу. Проверьте права в выбранной организации.',
          ),
        ),
      );
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(settings: settings, builder: (_) => page),
    );
  }

  Future<void> _contents() async {
    FocusScope.of(context).unfocus();
    final selection = await showModalBottomSheet<Object>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .84,
        child: SafeArea(
          top: false,
          child: _Directory(
            selected: _topic,
            onSelect: (topic) => Navigator.pop(context, topic),
            onOpen: (page) => Navigator.pop(context, page),
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (selection is AccountantTopic) _select(selection);
    if (selection is GuideDestination) _open(selection);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final wide = mq.size.width >= 960;
    final textScale = mq.textScaler.scale(14) / 14;
    final availableHeight =
        mq.size.height - mq.viewInsets.bottom - mq.viewPadding.top;
    final compactBar = !wide && availableHeight < 198;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: compactBar ? (textScale > 1.2 ? 44 : 40) : null,
        title: Text(
          wide ? 'Инструкция бухгалтера УК и РСО' : 'Инструкция бухгалтера',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (!wide)
            IconButton(
              key: const ValueKey('accountant_contents'),
              onPressed: _contents,
              icon: const Icon(Icons.menu_book_rounded),
              padding: compactBar ? const EdgeInsets.all(8) : null,
              constraints: compactBar
                  ? const BoxConstraints(minWidth: 40, minHeight: 40)
                  : null,
              tooltip: 'Разделы и быстрые переходы',
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: IosAdaptiveBody(
          maxWidth: 1180,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide)
                SizedBox(
                  width: 300,
                  child: _Directory(
                    selected: _topic,
                    onSelect: _select,
                    onOpen: _open,
                  ),
                ),
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: LayoutBuilder(
                      builder: (context, box) => _readingPane(
                        context,
                        wide,
                        box.maxWidth,
                        box.maxHeight,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _secondaryTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFC7C7CC) : const Color(0xFF484850);
  }

  Color _placeholderTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFB4B4BC) : const Color(0xFF52525B);
  }

  Color _readableAccent(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFF5AC8FA) : const Color(0xFF005EC4);
  }

  Widget _articleTitle(
    BuildContext context,
    String title, {
    required bool problem,
    bool compact = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme;
    final baseStyle = style.titleMedium?.copyWith(
      fontSize: compact ? 15 : 16,
      fontWeight: FontWeight.w700,
      height: compact ? 1.24 : 1.32,
      color: problem ? cs.error : cs.onSurface,
    );
    if (!problem) {
      final match =
          RegExp(r'^(\d+\s+минут[аы]?)(\s*·\s*)(.+)$').firstMatch(title);
      if (match != null) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final accent = _readableAccent(context);
        final secondary = _secondaryTextColor(context);
        return Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: match.group(1),
                style: baseStyle?.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: accent,
                  backgroundColor: accent.withAlpha(isDark ? 36 : 22),
                ),
              ),
              TextSpan(
                text: match.group(2),
                style: baseStyle?.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: secondary,
                ),
              ),
              TextSpan(
                text: match.group(3),
                style: baseStyle,
              ),
            ],
          ),
        );
      }
    }
    return Text(title, style: baseStyle);
  }

  Widget _readingPane(
    BuildContext context,
    bool wide,
    double maxWidth,
    double height,
  ) {
    final colors = Theme.of(context).colorScheme;
    final secondaryColor = _secondaryTextColor(context);
    final placeholderColor = _placeholderTextColor(context);
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final searching = _search.isNotEmpty;
    final matches = searching
        ? findAccountantHelp(_search)
        : const <GuideMatch>[];
    final pinSearch = height >= 158;
    final compact = !pinSearch;
    final horizontalPad = wide ? 18.0 : 12.0;
    final innerWidth = maxWidth - horizontalPad * 2;
    final inlineSearchCount =
        compact &&
        searching &&
        matches.isNotEmpty &&
        innerWidth >= 380 * textScale.clamp(1.0, 1.5);
    final search = Padding(
      key: _searchAnchor,
      padding: EdgeInsets.only(
        top: compact ? 2 : 8,
        bottom: compact ? 4 : 8,
      ),
      child: TextField(
        key: const ValueKey('accountant_search'),
        controller: _query,
        onChanged: _changed,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Тема или текст ошибки',
          hintStyle: TextStyle(color: placeholderColor),
          hintMaxLines: 1,
          isDense: compact,
          contentPadding: compact
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
              : null,
          prefixIcon: Icon(
            Icons.search_rounded,
            color: secondaryColor,
            size: compact ? 20 : null,
          ),
          prefixIconConstraints: compact
              ? const BoxConstraints(minWidth: 34, minHeight: 32)
              : null,
          suffixIcon: _query.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Очистить поиск',
                  icon: Icon(
                    Icons.cancel_outlined,
                    color: secondaryColor,
                    size: compact ? 20 : null,
                  ),
                  style: compact
                      ? IconButton.styleFrom(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        )
                      : null,
                  padding: compact ? const EdgeInsets.all(6) : null,
                  constraints: compact
                      ? const BoxConstraints(minWidth: 34, minHeight: 34)
                      : null,
                  onPressed: () => _select(_topic),
                ),
          suffixIconConstraints: compact
              ? const BoxConstraints(minWidth: 34, minHeight: 34)
              : null,
          filled: true,
          fillColor: colors.surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(compact ? 12 : 16),
          ),
        ),
      ),
    );
    final foundCountText = Text(
      'НАЙДЕНО МАТЕРИАЛОВ · ${matches.length}',
      style: TextStyle(
        color: secondaryColor,
        fontSize: compact ? 11.5 : 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.5,
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPad),
      child: Column(
        children: [
          if (pinSearch) search,
          Expanded(
            child: CustomScrollView(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                if (!pinSearch)
                  SliverToBoxAdapter(
                    child: inlineSearchCount
                        ? Row(
                            children: [
                              Expanded(child: search),
                              const SizedBox(width: 10),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: foundCountText,
                              ),
                            ],
                          )
                        : search,
                  ),
                if (searching && matches.isEmpty)
                  SliverToBoxAdapter(
                    child: IosGlassCard(
                      padding: EdgeInsets.all(compact ? 12 : 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Совпадений нет',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          SizedBox(height: compact ? 4 : 8),
                          const Text(
                            'Сократите запрос или введите код ошибки, например PD_COMPONENT_MAPPING.',
                          ),
                          TextButton(
                            onPressed: () => _select(AccountantTopic.errors),
                            child: const Text('Все ошибки и предупреждения'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (searching) ...[
                  if (!inlineSearchCount)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          4,
                          0,
                          4,
                          compact ? 4 : 8,
                        ),
                        child: foundCountText,
                      ),
                    ),
                  // Короткий запрос может совпасть почти со всей инструкцией.
                  SliverList.builder(
                    itemCount: matches.length,
                    itemBuilder: (context, index) {
                      final match = matches[index];
                      return _article(
                        context,
                        match.article,
                        result: match.topic,
                        compact: compact,
                      );
                    },
                  ),
                ] else
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _header(context, wide),
                        for (final article in accountantGuide[_topic]!)
                          _article(context, article, compact: compact),
                        if (!wide)
                          TextButton.icon(
                            onPressed: _contents,
                            icon: const Icon(Icons.menu_book_outlined),
                            label: const Text('Разделы и быстрые переходы'),
                          ),
                        if (_topic != AccountantTopic.values.last)
                          OutlinedButton(
                            onPressed: () => _select(
                              AccountantTopic.values[_topic.index + 1],
                            ),
                            child: Text(
                              'Далее · ${AccountantTopic.values[_topic.index + 1].label}',
                            ),
                          ),
                      ],
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 28)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, bool wide) {
    final accent = _readableAccent(context);
    final secondaryColor = _secondaryTextColor(context);
    final textTheme = Theme.of(context).textTheme;
    final chapter =
        'Раздел ${_topic.index + 1} из ${AccountantTopic.values.length}';
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (wide)
            Text(
              chapter,
              style: TextStyle(color: accent, fontWeight: FontWeight.w600),
            )
          else
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: accent,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                visualDensity: VisualDensity.compact,
                alignment: Alignment.centerLeft,
              ),
              onPressed: _contents,
              icon: const Icon(Icons.toc_rounded, size: 19),
              label: Text('$chapter · Содержание'),
            ),
          const SizedBox(height: 2),
          Semantics(
            header: true,
            child: Text(
              _topic.title,
              style: textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                height: 1.24,
              ),
            ),
          ),
          if (_topic == AccountantTopic.start)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Для УК и РСО. Инструкция и учебные примеры работают без интернета. '
                'Все суммы условные. Для начисления сверяйтесь с действующими ставками и основаниями.',
                style: textTheme.bodyMedium?.copyWith(
                  fontSize: 13.5,
                  height: 1.44,
                  color: secondaryColor,
                ),
              ),
            ),
          if (_topic == AccountantTopic.billing) ...[
            const SizedBox(height: 10),
            Text(
              'Отмечайте выполненные шаги. Отметки действуют до выхода из инструкции и не меняют начисления.',
              style: textTheme.bodyMedium?.copyWith(
                fontSize: 13.5,
                height: 1.44,
                color: secondaryColor,
              ),
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text('Выполнено ${_done.length} из 7'),
                TextButton(
                  onPressed: _done.isEmpty ? null : () => setState(_done.clear),
                  child: const Text('Сбросить отметки'),
                ),
              ],
            ),
            LinearProgressIndicator(value: _done.length / 7),
          ],
        ],
      ),
    );
  }

  Widget _article(
    BuildContext context,
    GuideArticle article, {
    AccountantTopic? result,
    bool compact = false,
  }) {
    final style = Theme.of(context).textTheme;
    final accent = _readableAccent(context);
    final secondaryColor = _secondaryTextColor(context);
    final step = article.step;
    final problem = article.fix != null;
    final paragraphs = article.text.split('\n\n');
    final bodyStyle = style.bodyMedium?.copyWith(
      fontSize: compact ? 13.5 : 14.5,
      height: compact ? 1.34 : 1.48,
    );
    final sectionButton = result == null
        ? null
        : TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: accent,
              padding: EdgeInsets.symmetric(
                horizontal: 4,
                vertical: compact ? 2 : 4,
              ),
              minimumSize: compact ? const Size(0, 24) : null,
              tapTargetSize: compact
                  ? MaterialTapTargetSize.shrinkWrap
                  : null,
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () => _select(result, article),
            icon: Icon(
              Icons.arrow_forward_rounded,
              size: compact ? 16 : 18,
            ),
            label: Text(
              'В раздел «${result.label}»',
              style: compact ? const TextStyle(fontSize: 13) : null,
            ),
          );

    return IosGlassCard(
      key: result == null && identical(_jumpTo, article)
          ? _target
          : ObjectKey(article),
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
          : const EdgeInsets.all(16),
      margin: EdgeInsets.only(bottom: compact ? 8 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (step == null && compact && sectionButton != null)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 2,
              children: [
                _articleTitle(
                  context,
                  article.title,
                  problem: problem,
                  compact: true,
                ),
                sectionButton,
              ],
            )
          else ...[
            if (sectionButton != null)
              Align(
                alignment: Alignment.centerLeft,
                child: sectionButton,
              ),
            if (step != null)
              CheckboxListTile(
                key: ValueKey('accountant_step_$step'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _done.contains(step),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _done.add(step);
                  } else {
                    _done.remove(step);
                  }
                }),
                title: Text(
                  '$step. ${article.title}',
                  style: style.titleMedium?.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    height: 1.32,
                  ),
                ),
              )
            else
              _articleTitle(
                context,
                article.title,
                problem: problem,
                compact: compact,
              ),
          ],
          SizedBox(height: compact ? 3 : 10),
          if (problem)
            Padding(
              padding: EdgeInsets.only(bottom: compact ? 1 : 4),
              child: Text(
                'Причина',
                style: style.labelLarge?.copyWith(
                  fontSize: compact ? 12 : null,
                  height: compact ? 1.2 : null,
                  color: secondaryColor,
                ),
              ),
            ),
          for (var i = 0; i < paragraphs.length; i++) ...[
            if (i > 0) SizedBox(height: compact ? 6 : 10),
            Text(paragraphs[i], style: bodyStyle),
          ],
          if (article.fix case final fix?) ...[
            SizedBox(height: compact ? 8 : 12),
            Padding(
              padding: EdgeInsets.only(bottom: compact ? 2 : 4),
              child: Text(
                'Что сделать',
                style: style.labelLarge?.copyWith(
                  fontSize: compact ? 12 : null,
                  height: compact ? 1.2 : null,
                  color: accent,
                ),
              ),
            ),
            Text(fix, style: bodyStyle),
          ],
          if (article.example case final example?)
            IosGlassCard(
              tintColor: AppTheme.accent(context),
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(12),
              child: Text(
                example,
                style: style.bodyMedium?.copyWith(
                  fontSize: 13.5,
                  height: 1.46,
                ),
              ),
            ),
          if (article.hotWaterDemo) const _HotWaterExample(),
          if (article.destination case final destination?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: accent,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.arrow_outward_rounded, size: 18),
                  label: Text(destination.label),
                  onPressed: () => _open(destination),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Directory extends StatelessWidget {
  final AccountantTopic selected;
  final ValueChanged<AccountantTopic> onSelect;
  final ValueChanged<GuideDestination> onOpen;
  const _Directory({
    required this.selected,
    required this.onSelect,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    return SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const IosSectionHeader('Содержание'),
          IosGlassCard(
            child: Column(
              children: [
                for (final topic in AccountantTopic.values)
                  Material(
                    color: topic == selected
                        ? accent.withAlpha(24)
                        : Colors.transparent,
                    child: ListTile(
                      key: ValueKey('accountant_topic_${topic.name}'),
                      selected: topic == selected,
                      selectedColor: accent,
                      leading: Text(
                        '${topic.index + 1}',
                        style: TextStyle(
                          color: accent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      minLeadingWidth: 18,
                      horizontalTitleGap: 6,
                      title: Text(topic.label),
                      onTap: () => onSelect(topic),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const IosSectionHeader('Быстрые переходы'),
          IosGlassCard(
            child: Material(
              color: Colors.transparent,
              child: Column(
                children: [
                  for (final page in GuideDestination.values)
                    ListTile(
                      key: ValueKey('accountant_open_${page.name}'),
                      title: Text(page.label),
                      trailing: Icon(
                        Icons.arrow_outward_rounded,
                        color: accent,
                        size: 18,
                      ),
                      onTap: () => onOpen(page),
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

/// Учебные значения из пяти месяцев тестового дома. Ничего не сохраняется.
class _HotWaterExample extends StatefulWidget {
  const _HotWaterExample();

  @override
  State<_HotWaterExample> createState() => _HotWaterExampleState();
}

class _HotWaterExampleState extends State<_HotWaterExample> {
  int _cubes = 3;

  @override
  Widget build(BuildContext context) {
    final quantity = MeterNumber.parse('$_cubes');
    final energy = quantity.multiply(MeterNumber.parse('0.058'));
    final water = quantity.multiply(MeterNumber.parse('48.51'));
    final heat = energy.multiply(MeterNumber.parse('3280'));
    String rubles(MeterNumber n) =>
        n.format(minFrac: 2, maxFrac: 2, comma: true);
    return IosGlassCard(
      tintColor: AppTheme.accent(context),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Учебный пример. Вода стоит 48,51 ₽/м³. На подогрев 1 м³ уходит 0,058 Гкал по 3 280 ₽/Гкал.',
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                tooltip: 'Уменьшить расход на 1 м³',
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: _cubes > 0 ? () => setState(() => _cubes--) : null,
              ),
              Text(
                '$_cubes м³',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              IconButton(
                tooltip: 'Увеличить расход на 1 м³',
                icon: const Icon(Icons.add_circle_outline),
                onPressed: _cubes < 100 ? () => setState(() => _cubes++) : null,
              ),
            ],
          ),
          Text(
            'Вода · $_cubes × 48,51 = ${rubles(water)} ₽\n'
            'Тепло · $_cubes × 0,058 = ${energy.toDisplayString()} Гкал\n'
            'Подогрев · ${energy.toDisplayString()} × 3 280 = ${rubles(heat)} ₽',
          ),
          const SizedBox(height: 6),
          Semantics(
            liveRegion: true,
            child: Text(
              'ГВС · ${rubles(water + heat)} ₽',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ],
      ),
    );
  }
}
