part of 'management_registry_screen.dart';

// Subscriptions are private, even for an operator who can publish a release.
final _dueRequest = registryRequest('/deadlines', {
  'subscribed': true,
  'offset': 0,
  'limit': 1,
});
final _subscriptions = registryPageProvider(registryRequest('/subscriptions'));

bool _tracksHouses(RegistryData? settings) =>
    settings?['enabled'] == true &&
    (settings?['house_ids'] as List? ?? const []).isNotEmpty;

class _DeadlineButton extends ConsumerWidget {
  const _DeadlineButton();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(_subscriptions).value;
    final n =
        _integer(settings?['due_today']) ??
        _integer(
          ref.watch(registryPageProvider(_dueRequest)).value?['total'],
        ) ??
        0;
    final unread = _tracksHouses(settings)
        ? _integer(settings?['unread_count']) ?? 0
        : 0;
    return TextButton.icon(
      onPressed: () =>
          _dialog<void>(context, _DeadlineBoard(subscribed: n > 0)),
      icon: Badge(
        isLabelVisible: n > 0 || unread > 0,
        child: const Icon(Icons.notifications_none_rounded, size: 19),
      ),
      label: Text(
        [
          n > 0 ? 'Сегодня по подписке · $n' : 'Сроки и подписки',
          if (unread > 0) 'Новых изменений · $unread',
        ].join('   '),
      ),
    );
  }
}

class _DeadlineBoard extends StatefulWidget {
  const _DeadlineBoard({this.subscribed = false});
  final bool subscribed;
  @override
  State<_DeadlineBoard> createState() => _DeadlineBoardState();
}

class _DeadlineBoardState extends State<_DeadlineBoard> {
  static const _deadlineRangeOptions = {
    'subscribed': 'Сегодня по подписке',
    '1': 'Ближайший день',
    '7': 'Ближайшие 7 дней',
    '30': 'Ближайшие 30 дней',
    '90': 'Ближайшие 90 дней',
    'overdue': 'Срок прошёл за последние 30 дней',
  };
  late String range = widget.subscribed ? 'subscribed' : '30';

  Widget _pill(
    BuildContext context,
    String text,
    Color color, {
    bool emphasized = false,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final background = Color.alphaBlend(
      color.withAlpha(emphasized ? (isDark ? 42 : 28) : (isDark ? 26 : 18)),
      theme.colorScheme.surface,
    );
    final target = isDark ? Colors.white : Colors.black;
    final luminance = background.computeLuminance() + 0.05;
    Color ink = color;
    for (int step = 1; step <= 10; step++) {
      final contrast = (ink.computeLuminance() + 0.05) / luminance;
      if (contrast >= 4.5 || contrast <= 1 / 4.5) break;
      ink = Color.lerp(color, target, step / 10)!;
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: background,
        border: emphasized
            ? Border.all(color: color.withAlpha(isDark ? 145 : 105))
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
        child: Text(
          text,
          style: TextStyle(
            color: ink,
            fontSize: 12,
            fontWeight: emphasized ? FontWeight.w700 : FontWeight.w600,
            height: 1.25,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }

  Widget _deadlineItem(BuildContext context, RegistryData h) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final left = _integer(h['days_left']);
    final control =
        h['is_control'] == true ||
        (h['is_control'] == null && _text(h['end_condition']).isNotEmpty);
    final tone = (left ?? 1) <= 0
        ? AppTheme.red(context)
        : AppTheme.accent(context);
    final eventText = [
      control || h['auto_renew'] == true ? 'Контроль' : 'Прекращение с',
      _date(h['deadline']),
    ].where((s) => s.isNotEmpty).join(' · ');
    final leftText = left == null
        ? ''
        : left < 0
        ? 'Срок прошёл'
        : left == 0
        ? 'Сегодня'
        : 'Осталось дней · $left';
    final doc = _doc(h);
    final period = _period(h);
    final basis = h['basis'] != null ? _basis(h) : '';
    final metaInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.22);
    return Material(
      color: isDark ? cs.surfaceContainerHigh : cs.onSurface.withAlpha(8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: cs.outlineVariant.withAlpha(isDark ? 150 : 205),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        dense: true,
        minVerticalPadding: 8,
        contentPadding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
        title: Text(_text(h['address']), style: _strong),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (eventText.isNotEmpty) _pill(context, eventText, tone),
                  if (leftText.isNotEmpty)
                    _pill(context, leftText, tone, emphasized: true),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                _name(h),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                  color: cs.onSurface,
                ),
              ),
              if (basis.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  basis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    height: 1.3,
                    color: metaInk,
                  ),
                ),
              ],
              if (doc.isNotEmpty || period.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (doc.isNotEmpty)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: cs.onSurface.withAlpha(isDark ? 20 : 12),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: cs.outlineVariant.withAlpha(
                              isDark ? 145 : 190,
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.description_outlined,
                                size: 13.5,
                                color: metaInk,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  doc,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: cs.onSurface,
                                    height: 1.25,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (period.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1.5),
                            child: Icon(
                              Icons.date_range_outlined,
                              size: 14,
                              color: metaInk,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              period,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: metaInk,
                                height: 1.3,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
              if (control && _text(h['end_condition']).isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  'Условие прекращения — ${h['end_condition']}',
                  style: TextStyle(fontSize: 12.5, height: 1.35, color: metaInk),
                ),
              ],
            ],
          ),
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: metaInk),
        onTap: () => _open(context, houseId: h['id'] ?? h['house_id']),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(14),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760, maxHeight: 740),
      child: SizedBox(
        width: 760,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.only(right: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Сроки и подписки',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    CloseButton(),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Consumer(
                  builder: (context, ref, _) {
                    final settings = ref.watch(_subscriptions);
                    if (settings.hasError || !_tracksHouses(settings.value)) {
                      return const SizedBox.shrink();
                    }
                    final count = _integer(settings.value?['unread_count']) ?? 0;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.notifications_active_outlined),
                      title: const Text(
                        'Изменения выбранных домов',
                        style: _strong,
                      ),
                      subtitle: Text(
                        count > 0
                            ? 'Непрочитанных · $count'
                            : 'Все изменения прочитаны',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () =>
                          _dialog<void>(context, const _SubscriptionFeed()),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: DropdownButtonFormField<String>(
                          key: ValueKey(('Срок', range)),
                          initialValue: range,
                          isExpanded: true,
                          isDense: false,
                          itemHeight: null,
                          decoration: const InputDecoration(
                            labelText: 'Срок',
                            border: OutlineInputBorder(),
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                          selectedItemBuilder: (context) => [
                            for (final e in _deadlineRangeOptions.entries)
                              e.key == range
                                  ? Align(
                                      alignment: AlignmentDirectional.centerStart,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 2,
                                        ),
                                        child: Text(e.value, softWrap: true),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                          ],
                          items: [
                            for (final e in _deadlineRangeOptions.entries)
                              DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value, softWrap: true),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => range = v);
                          },
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Настроить уведомления',
                      icon: const Icon(Icons.tune_rounded),
                      onPressed: () =>
                          _dialog<void>(context, const _SubscriptionSettings()),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              _PagedList(
                route: '/deadlines',
                shrinkToContent: true,
                query: {
                  if (range == 'subscribed')
                    'subscribed': true
                  else if (range == 'overdue')
                    'overdue': true
                  else
                    'days': int.parse(range),
                },
                empty: range == 'subscribed'
                    ? 'На сегодня нет напоминаний. Проверьте настройки подписки.'
                    : 'Нет сроков по выбранным условиям.',
                item: (context, h, _) => _deadlineItem(context, h),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SubscriptionFeed extends ConsumerStatefulWidget {
  const _SubscriptionFeed();
  @override
  ConsumerState<_SubscriptionFeed> createState() => _SubscriptionFeedState();
}

class _SubscriptionFeedState extends ConsumerState<_SubscriptionFeed> {
  static const limit = 30;
  int offset = 0;
  bool pending = false;
  String? error;
  RegistryRequest get request => registryRequest('/subscriptions/changes', {
    'limit': limit,
    'offset': offset,
  });
  Future<void> read(int revision, int count) async {
    if (pending) return;
    final service = ref.read(registryServiceProvider);
    if (count > limit) {
      final all = await _confirm(
        context,
        'Прочитать все изменения?',
        Text(
          'Отметка включит изменения на всех страницах по версию $revision. Следующие версии останутся непрочитанными.',
        ),
        accept: 'Отметить все',
      );
      if (!mounted || !all) return;
    }
    if (!mounted ||
        service != ref.read(registryServiceProvider) ||
        ref.read(isOfflineProvider) ||
        !_tracksHouses(ref.read(_subscriptions).value)) {
      return;
    }
    setState(() {
      pending = true;
      error = null;
    });
    try {
      await service.markSubscriptionsRead(revision);
      if (!mounted) return;
      ref.invalidate(_subscriptions);
      ref.invalidate(registryPageProvider(request));
      setState(() => offset = 0);
    } catch (e) {
      if (!mounted) return;
      if (_accessChanged(e)) {
        ref.invalidate(_subscriptions);
        ref.invalidate(registryPageProvider(request));
      }
      setState(() => error = _message(e));
    } finally {
      if (mounted) setState(() => pending = false);
    }
  }

  static final _dateClauseBreak = RegExp(
    r' (?=(?:от|по) \d{2}\.\d{2}\.\d{4})',
  );

  Widget _dateText(String text, TextStyle style) {
    final parts = text.split(_dateClauseBreak);
    if (parts.length == 1) return Text(text, style: style);
    return Wrap(
      spacing: 4,
      runSpacing: 1,
      children: [for (final part in parts) Text(part, style: style)],
    );
  }

  Widget _changeItem(BuildContext context, RegistryData item) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final metaInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.22);
    final accentInk = isDark
        ? const Color(0xFF9CD1FF)
        : const Color(0xFF0055B8);
    final description = _text(item['description']);
    final orgLine = [
      _name(item),
      if (item['basis'] != null) _basis(item),
    ].where((s) => s.isNotEmpty).join(' · ');
    final doc = _doc(item);
    final period = _period(item);
    return Material(
      color: isDark ? cs.surfaceContainerHigh : cs.onSurface.withAlpha(8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: cs.outlineVariant.withAlpha(isDark ? 150 : 205),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        dense: true,
        minVerticalPadding: 8,
        contentPadding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
        title: Text(_text(item['address']), style: _strong),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Версия ${item['revision']} · ${_publicationTime(item['created_at'])}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                  color: metaInk,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (description.isNotEmpty)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: cs.primary.withAlpha(isDark ? 30 : 15),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: cs.primary.withAlpha(isDark ? 115 : 75),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1.5),
                        child: Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: accentInk,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          description,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (orgLine.isNotEmpty) ...[
                const SizedBox(height: 7),
                Text(
                  orgLine,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.32,
                    color: cs.onSurface,
                  ),
                ),
              ],
              if (doc.isNotEmpty || period.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (doc.isNotEmpty)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: cs.onSurface.withAlpha(isDark ? 20 : 12),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: cs.outlineVariant.withAlpha(
                              isDark ? 145 : 190,
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 1.5),
                                child: Icon(
                                  Icons.description_outlined,
                                  size: 13.5,
                                  color: metaInk,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: _dateText(
                                  doc,
                                  TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: cs.onSurface,
                                    height: 1.25,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (period.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1.5),
                            child: Icon(
                              Icons.date_range_outlined,
                              size: 14,
                              color: metaInk,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: _dateText(
                              period,
                              TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: metaInk,
                                height: 1.3,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: metaInk),
        onTap: () => _open(context, houseId: item['id']),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final settings = ref.watch(_subscriptions);
    final active = !settings.hasError && _tracksHouses(settings.value);
    final n = _integer(settings.value?['unread_count']) ?? 0;
    return _tableDialog(context, 'Изменения выбранных домов', [
      if (!active)
        const Expanded(
          child: Center(child: Text('Подписка на отдельные дома недоступна.')),
        )
      else
        Expanded(
          child: _Load(
            request: request,
            builder: (r) {
              final rows = _items(r['items']);
              final total = _integer(r['total']) ?? rows.length;
              final revision = _integer(r['revision']);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (n > 0 && revision != null && rows.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2, bottom: 10),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: cs.primary.withAlpha(
                              isDark ? 32 : 16,
                            ),
                            foregroundColor: isDark
                                ? const Color(0xFF9CD1FF)
                                : const Color(0xFF0055B8),
                            side: BorderSide(
                              color: cs.primary.withAlpha(isDark ? 125 : 90),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            minimumSize: const Size(0, 40),
                            textStyle: theme.textTheme.labelLarge?.copyWith(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          icon: const Icon(Icons.done_all_rounded, size: 18),
                          label: const Text('Отметить прочитанным'),
                          onPressed: pending || settings.isLoading
                              ? null
                              : () => read(revision, total),
                        ),
                      ),
                    ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(color: AppTheme.red(context)),
                    ),
                  if (total > limit || offset > 0)
                    _Pager(
                      total: total,
                      offset: offset,
                      limit: limit,
                      onPage: (next) => setState(() => offset = next),
                    ),
                  Expanded(
                    child: rows.isEmpty
                        ? const Center(
                            child: Text(
                              'Новых изменений по выбранным домам нет.',
                            ),
                          )
                        : ListView.separated(
                            key: ValueKey(offset),
                            itemCount: rows.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) =>
                                _changeItem(context, rows[index]),
                          ),
                  ),
                ],
              );
            },
          ),
        ),
    ]);
  }
}

class _SubscriptionSettings extends StatelessWidget {
  const _SubscriptionSettings({this.house});
  final RegistryData? house;
  @override
  Widget build(BuildContext context) => _Load(
    request: registryRequest('/subscriptions'),
    builder: (r) => _SubscriptionForm(r, house),
  );
}

class _SubscriptionForm extends ConsumerStatefulWidget {
  const _SubscriptionForm(this.row, this.house);
  final RegistryData row;
  final RegistryData? house;
  @override
  ConsumerState<_SubscriptionForm> createState() => _SubscriptionFormState();
}

class _SubscriptionFormState extends ConsumerState<_SubscriptionForm> {
  late bool enabled = widget.row['enabled'] == true;
  late final days = _days(widget.row['days'] ?? const [30, 7, 1]);
  late final ids = _days(widget.row['house_ids'] ?? const []);
  late bool all = ids.isEmpty && (enabled || widget.house == null);
  bool busy = false;
  String? error;
  final custom = TextEditingController();
  Set<int> _days(dynamic list) =>
      (list as List).map(_integer).whereType<int>().toSet();
  @override
  void dispose() {
    custom.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    if (enabled && days.isEmpty) {
      setState(() => error = 'Выберите хотя бы один срок.');
      return;
    }
    if (days.length > 32 || (!all && ids.length > 1000)) {
      setState(
        () => error = 'Можно выбрать до 32 сроков и 1000 отдельных домов.',
      );
      return;
    }
    if (enabled && !all && ids.isEmpty) {
      setState(
        () => error =
            'Выберите дом или отключите напоминания. Для всей республики используйте отдельный переключатель.',
      );
      return;
    }
    final scope = ref.read(registryServiceProvider);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await scope.subscriptions(
        enabled,
        (days.isEmpty ? [30, 7, 1] : days.toList())
          ..sort((a, b) => b.compareTo(a)),
        all ? [] : ids.toList(),
      );
      if (!mounted) return;
      ref.invalidate(registryPageProvider(registryRequest('/subscriptions')));
      ref.invalidate(registryPageProvider(_dueRequest));
      ref.invalidate(
        registryPageProvider(
          registryRequest('/deadlines', {
            'subscribed': true,
            'limit': 30,
            'offset': 0,
          }),
        ),
      );
      _toast(context, 'Настройки уведомлений сохранены.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = _message(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final house = widget.house;
    final id = _integer(house?['id']);
    final subInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.22);
    final hintInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.28);
    final titleStyle = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      height: 1.3,
      color: cs.onSurface,
    );
    final subStyle = TextStyle(fontSize: 13.5, height: 1.35, color: subInk);
    final allDays = <int>{0, 1, 7, 30, ...days}.toList()..sort();

    Widget dayChip(int n) => FilterChip(
      label: Text(
        n == 0 ? 'В день события' : '$n дн.',
        style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
      ),
      selected: days.contains(n),
      onSelected: busy
          ? null
          : (v) => setState(() {
              if (v) {
                days.add(n);
              } else {
                days.remove(n);
              }
            }),
    );

    return _formDialog(
      context,
      'Уведомления о сроках',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Получать сводку в реестре', style: titleStyle),
            subtitle: Text(
              'Окончания и контрольные даты одним списком.',
              style: subStyle,
            ),
            value: enabled,
            onChanged: busy ? null : (v) => setState(() => enabled = v),
          ),
          if (enabled) ...[
            const SizedBox(height: 6),
            const Text('За сколько дней напоминать', style: _strong),
            const SizedBox(height: 4),
            LayoutBuilder(
              builder: (context, box) {
                final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                if (allDays.length == 4 && box.maxWidth < 380 * scale) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        children: [dayChip(allDays[0]), dayChip(allDays[1])],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        children: [dayChip(allDays[2]), dayChip(allDays[3])],
                      ),
                    ],
                  );
                }
                return Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  children: [for (final n in allDays) dayChip(n)],
                );
              },
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, box) {
                final labelStyle =
                    (theme.inputDecorationTheme.labelStyle ??
                            const TextStyle(fontSize: 14.5))
                        .copyWith(color: hintInk);
                final effectiveLabelStyle = DefaultTextStyle.of(
                  context,
                ).style.merge(labelStyle);
                final fieldTextWidth = (box.maxWidth - 48 - 24).clamp(
                  0.0,
                  double.infinity,
                );
                final painter = TextPainter(
                  text: TextSpan(
                    text: 'Другой срок, от 1 до 365 дней',
                    style: effectiveLabelStyle,
                  ),
                  maxLines: 1,
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                )..layout(maxWidth: fieldTextWidth);
                final splitRange = painter.didExceedMaxLines;
                painter.dispose();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: custom,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: splitRange
                                  ? 'Другой срок'
                                  : 'Другой срок, от 1 до 365 дней',
                              labelStyle: labelStyle,
                              floatingLabelStyle: TextStyle(
                                color: cs.primary,
                                fontWeight: FontWeight.w600,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              isDense: true,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Добавить срок',
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          icon: const Icon(Icons.add),
                          onPressed: busy
                              ? null
                              : () {
                                  final value = int.tryParse(
                                    custom.text.trim(),
                                  );
                                  setState(() {
                                    if (value == null ||
                                        value < 1 ||
                                        value > 365) {
                                      error =
                                          'Укажите целое число от 1 до 365.';
                                      return;
                                    }
                                    days.add(value);
                                    error = null;
                                    custom.clear();
                                  });
                                },
                        ),
                      ],
                    ),
                    if (splitRange)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('От 1 до 365 дней', style: subStyle),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Все дома республики', style: titleStyle),
              subtitle: Text(
                'Чтобы выбрать адреса, откройте подписку в карточке конкретного дома.',
                style: subStyle,
              ),
              value: all,
              onChanged: busy ? null : (v) => setState(() => all = v),
            ),
            if (id != null && !all)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_text(house?['address'])),
                value: ids.contains(id),
                onChanged: busy
                    ? null
                    : (v) => setState(() {
                        if (v == true) {
                          ids.add(id);
                        } else {
                          ids.remove(id);
                        }
                      }),
              ),
            if (!all)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: ids.isNotEmpty
                      ? cs.primary.withAlpha(isDark ? 32 : 16)
                      : (isDark
                            ? cs.surfaceContainerHigh
                            : cs.onSurface.withAlpha(10)),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: ids.isNotEmpty
                        ? cs.primary.withAlpha(isDark ? 125 : 85)
                        : cs.outlineVariant.withAlpha(isDark ? 155 : 205),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.apartment_outlined,
                      size: 18,
                      color: ids.isNotEmpty
                          ? (isDark
                                ? const Color(0xFF9CD1FF)
                                : const Color(0xFF0055B8))
                          : subInk,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Выбрано домов · ${ids.length}',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                          color: cs.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (all && ids.isNotEmpty)
              _info(
                context,
                'При сохранении индивидуальный список домов будет заменён подпиской на всю республику.',
                warning: true,
              ),
          ],
        ],
      ),
      'Сохранить',
      save,
      error: error,
      waiting: busy,
    );
  }
}

Future<void> _sendFeedback(BuildContext context, RegistryData house) async {
  final ok = await _dialog<bool>(context, _FeedbackForm(house));
  if (ok == true && context.mounted) {
    _toast(context, 'Обращение направлено куратору.');
  }
}

class _FeedbackForm extends ConsumerStatefulWidget {
  const _FeedbackForm(this.house);
  final RegistryData house;
  @override
  ConsumerState<_FeedbackForm> createState() => _FeedbackFormState();
}

class _FeedbackFormState extends ConsumerState<_FeedbackForm> {
  final message = TextEditingController();
  bool busy = false, stale = false;
  String? error;
  @override
  void dispose() {
    message.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (busy || stale) return;
    final h = widget.house;
    final text = message.text.trim();
    if (text.isEmpty) {
      setState(() => error = 'Опишите, что требуется проверить.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref
          .read(registryServiceProvider)
          .feedback(h['id'], text, h['revision']);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      stale = _accessChanged(e);
      if (stale) refreshRegistry(ref);
      setState(() {
        busy = false;
        error = _message(e);
      });
    }
  }

  static final _dateClauseBreak = RegExp(
    r' (?=(?:от|с|по) \d{2}\.\d{2}\.\d{4})',
  );

  Widget _dateText(String text, TextStyle style) {
    final parts = text.split(_dateClauseBreak);
    if (parts.length == 1) return Text(text, style: style);
    return Wrap(
      spacing: 4,
      runSpacing: 1,
      children: [for (final part in parts) Text(part, style: style)],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final metaInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.18)!;
    final h = widget.house;
    final address = _text(h['address']);
    final company = _name(h);
    final basis = h['basis'] != null ? _basis(h) : '';
    final doc = _doc(h);
    final periodRange = [
      if (_text(h['start']).isNotEmpty) 'с ${_date(h['start'])}',
      if (_effectiveEnd(h) case final end?) 'по ${_date(end, end: true)}',
    ].join(' ');
    final tempTerm = registryTemporaryTerm(h);
    final metaStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      height: 1.35,
      color: metaInk,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return _formDialog(
      context,
      'Сообщить об ошибке',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: isDark
                  ? cs.surfaceContainerHigh
                  : cs.onSurface.withAlpha(10),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: cs.outlineVariant.withAlpha(isDark ? 150 : 200),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (address.isNotEmpty)
                  Text(
                    address,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                      color: cs.onSurface,
                    ),
                  ),
                if (company.isNotEmpty) ...[
                  if (address.isNotEmpty) const SizedBox(height: 3),
                  Text(
                    company,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      height: 1.32,
                      color: cs.onSurface,
                    ),
                  ),
                ],
                if (basis.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(basis, style: metaStyle),
                ],
                if (doc.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  _dateText(doc, metaStyle),
                ],
                if (periodRange.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  _dateText(periodRange, metaStyle),
                ],
                if (tempTerm.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(tempTerm, style: metaStyle),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Что требуется проверить',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              height: 1.3,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Semantics(
            label: 'Что требуется проверить',
            child: TextFormField(
              controller: message,
              minLines: 4,
              maxLines: 6,
              maxLength: 1000,
              style: TextStyle(
                fontSize: 14,
                height: 1.38,
                color: cs.onSurface,
              ),
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                counterStyle: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: metaInk,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              validator: (v) => _text(v).isEmpty ? 'Заполните поле' : null,
            ),
          ),
          const SizedBox(height: 4),
          _info(
            context,
            'Текст увидит куратор реестра. Не указывайте данные жильцов или внутренние заметки. Назначение УК останется прежним.',
          ),
        ],
      ),
      'Отправить куратору',
      stale ? null : send,
      waiting: busy,
      error: error,
    );
  }
}

class _FeedbackBoard extends StatelessWidget {
  const _FeedbackBoard(this.rights);
  final RegistryAccess rights;

  Widget _card(BuildContext context, RegistryData r, int? version) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final metaInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.2);
    final accentInk = isDark
        ? const Color(0xFF9CD1FF)
        : const Color(0xFF0055B8);
    final canOpen = r['house_id'] != null;
    final canResolve =
        rights.allows('curate') &&
        version != null &&
        !{'resolved', 'closed'}.contains(r['status']);
    final buttonText = theme.textTheme.labelLarge?.copyWith(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
    );
    return IosGlassCard(
      padding: const EdgeInsets.all(14),
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _text(r['address'], 'Обращение № ${r['id']}'),
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              height: 1.28,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Icon(Icons.schedule_rounded, size: 14, color: metaInk),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  _publicationTime(r['created_at']),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    height: 1.3,
                    color: metaInk,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          SelectableText(
            _text(r['message']),
            style: TextStyle(fontSize: 14, height: 1.42, color: cs.onSurface),
          ),
          if (canOpen || canResolve) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (canOpen)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: accentInk,
                      side: BorderSide(
                        color: cs.outlineVariant.withAlpha(isDark ? 185 : 225),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 9,
                      ),
                      minimumSize: const Size(0, 40),
                      textStyle: buttonText,
                    ),
                    onPressed: () => _open(context, houseId: r['house_id']),
                    child: const Text('Открыть дом'),
                  ),
                if (canResolve)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: cs.primary.withAlpha(isDark ? 30 : 15),
                      foregroundColor: accentInk,
                      side: BorderSide(
                        color: cs.primary.withAlpha(isDark ? 125 : 90),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 9,
                      ),
                      minimumSize: const Size(0, 40),
                      textStyle: buttonText,
                    ),
                    onPressed: () => _dialog<bool>(
                      context,
                      _TextCommand(
                        title: 'Закрыть обращение № ${r['id']}',
                        rights: rights,
                        route: '/feedback/${r['id']}/resolve',
                        revision: version,
                        notice:
                            'Укажите итог проверки по адресу ${r['address']}. Назначение УК не изменится.',
                      ),
                    ),
                    child: const Text('Закрыть с пояснением'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DividerTheme(
    data: const DividerThemeData(
      color: Colors.transparent,
      thickness: 0,
      space: 10,
    ),
    child: _tableDialog(context, 'Обращения', [
      _PagedList(
        route: '/feedback',
        empty: 'Открытых обращений нет.',
        item: _card,
      ),
    ]),
  );
}

class _QualityBoard extends StatelessWidget {
  const _QualityBoard();

  Widget _card(BuildContext context, RegistryData r) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final labelInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.18);
    final zeroInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.32);
    final dividerColor = cs.outlineVariant.withAlpha(isDark ? 75 : 105);
    final metrics = <(String, String)>[
      for (final e in {
        'Всего домов': r['total'],
        'Подтверждено': r['confirmed'],
        'Спорные': r['conflict'],
        'Без подтверждения': r['unknown'],
        'Открытые вопросы': r['open_issues'],
        'Старейший вопрос, дней': r['oldest_days'],
      }.entries)
        if (_text(e.value).isNotEmpty) (e.key, _text(e.value)),
    ];
    return IosGlassCard(
      padding: const EdgeInsets.all(14),
      margin: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _text(r['territory'], 'Без территории'),
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                height: 1.28,
                color: cs.onSurface,
              ),
            ),
            if (metrics.isNotEmpty) const SizedBox(height: 8),
            for (var i = 0; i < metrics.length; i++) ...[
              if (i > 0) Container(height: 1, color: dividerColor),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6.5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        metrics[i].$1,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          height: 1.32,
                          color: labelInk,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: box.maxWidth * 0.45,
                      ),
                      child: SelectableText(
                        metrics[i].$2,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: metrics[i].$2 == '0'
                              ? FontWeight.w600
                              : FontWeight.w700,
                          height: 1.3,
                          color: metrics[i].$2 == '0' ? zeroInk : cs.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DividerTheme(
    data: const DividerThemeData(
      color: Colors.transparent,
      thickness: 0,
      space: 10,
    ),
    child: _tableDialog(context, 'Качество данных', [
      _PagedList(
        route: '/quality',
        empty: 'Нет сведений по территориям.',
        item: (context, r, _) => _card(context, r),
      ),
    ]),
  );
}

class _PagedList extends StatefulWidget {
  const _PagedList({
    required this.route,
    this.query = const {},
    required this.empty,
    required this.item,
    this.shrinkToContent = false,
  });
  final String route, empty;
  final RegistryData query;
  final Widget Function(BuildContext, RegistryData, int?) item;
  final bool shrinkToContent;
  @override
  State<_PagedList> createState() => _PagedListState();
}

class _PagedListState extends State<_PagedList> {
  static const limit = 30;
  int offset = 0;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_PagedList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (registryRequest(widget.route, widget.query) !=
        registryRequest(oldWidget.route, oldWidget.query)) {
      offset = 0;
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  void _setPage(int value) {
    setState(() => offset = value);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final content = _Load(
      request: registryRequest(widget.route, {
        ...widget.query,
        'limit': limit,
        'offset': offset,
      }),
      builder: (r) {
        final rows = _items(r['items']);
        final total = _integer(r['total']) ?? rows.length;
        if (widget.shrinkToContent) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: _Pager(
                  total: total,
                  offset: offset,
                  limit: limit,
                  onPage: _setPage,
                ),
              ),
              if (rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 20, 22, 20),
                  child: Text(widget.empty, textAlign: TextAlign.center),
                )
              else
                Flexible(
                  child: Scrollbar(
                    controller: _scroll,
                    thumbVisibility: true,
                    thickness: 4,
                    radius: const Radius.circular(4),
                    child: SingleChildScrollView(
                      key: ValueKey((
                        widget.route,
                        widget.query.toString(),
                        offset,
                      )),
                      controller: _scroll,
                      padding: const EdgeInsets.only(right: 10),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < rows.length; i++) ...[
                            if (i > 0) const SizedBox(height: 8),
                            widget.item(
                              context,
                              rows[i],
                              _integer(r['revision']),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        }
        return Column(
          children: [
            _Pager(
              total: total,
              offset: offset,
              limit: limit,
              onPage: _setPage,
            ),
            Expanded(
              child: rows.isEmpty
                  ? Center(child: Text(widget.empty))
                  : ListView.separated(
                      key: ValueKey((
                        widget.route,
                        widget.query.toString(),
                        offset,
                      )),
                      itemCount: rows.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (_, index) => widget.item(
                        context,
                        rows[index],
                        _integer(r['revision']),
                      ),
                    ),
            ),
          ],
        );
      },
    );
    return widget.shrinkToContent ? Flexible(child: content) : Expanded(child: content);
  }
}
