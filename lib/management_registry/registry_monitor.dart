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
  late String range = widget.subscribed ? 'subscribed' : '30';
  @override
  Widget build(BuildContext context) => _tableDialog(
    context,
    'Сроки и подписки',
    [
      Consumer(
        builder: (context, ref, _) {
          final settings = ref.watch(_subscriptions);
          if (settings.hasError || !_tracksHouses(settings.value)) {
            return const SizedBox.shrink();
          }
          final count = _integer(settings.value?['unread_count']) ?? 0;
          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Изменения выбранных домов', style: _strong),
            subtitle: Text(
              count > 0 ? 'Непрочитанных · $count' : 'Все изменения прочитаны',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _dialog<void>(context, const _SubscriptionFeed()),
          );
        },
      ),
      Row(
        children: [
          Expanded(
            child: _dropdown('Срок', range, const {
              'subscribed': 'Сегодня по подписке',
              '1': 'Ближайший день',
              '7': 'Ближайшие 7 дней',
              '30': 'Ближайшие 30 дней',
              '90': 'Ближайшие 90 дней',
              'overdue': 'Срок прошёл за последние 30 дней',
            }, (v) => setState(() => range = v)),
          ),
          IconButton(
            tooltip: 'Настроить уведомления',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () =>
                _dialog<void>(context, const _SubscriptionSettings()),
          ),
        ],
      ),
      _gap,
      _PagedList(
        route: '/deadlines',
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
        item: (context, h, _) {
          final left = _integer(h['days_left']);
          final control =
              h['is_control'] == true ||
              (h['is_control'] == null && _text(h['end_condition']).isNotEmpty);
          return ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(_text(h['address']), style: _strong),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _gap,
                _badge(
                  [
                    control || h['auto_renew'] == true
                        ? 'Контроль'
                        : 'Прекращение с',
                    _date(h['deadline']),
                    if (left != null)
                      left < 0
                          ? 'Срок прошёл'
                          : left == 0
                          ? 'Сегодня'
                          : 'Осталось дней · $left',
                  ].join(' · '),
                  (left ?? 1) <= 0
                      ? AppTheme.red(context)
                      : AppTheme.accent(context),
                ),
                _gap,
                Text(_line(h)),
                if (control && _text(h['end_condition']).isNotEmpty)
                  Text('Условие прекращения — ${h['end_condition']}'),
              ],
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _open(context, houseId: h['id'] ?? h['house_id']),
          );
        },
      ),
    ],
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

  @override
  Widget build(BuildContext context) {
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
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.done_all_rounded),
                      label: const Text('Отметить прочитанным'),
                      onPressed: pending || settings.isLoading
                          ? null
                          : () => read(revision, total),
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
                            separatorBuilder: (_, _) => const Divider(),
                            itemBuilder: (context, index) {
                              final item = rows[index];
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  _text(item['address']),
                                  style: _strong,
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Версия ${item['revision']} · ${_publicationTime(item['created_at'])}',
                                      style: _muted(context),
                                    ),
                                    if (_text(item['description']).isNotEmpty)
                                      Text(_text(item['description'])),
                                    Text(_line(item)),
                                  ],
                                ),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                ),
                                onTap: () =>
                                    _open(context, houseId: item['id']),
                              );
                            },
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
    final house = widget.house;
    final id = _integer(house?['id']);
    return _formDialog(
      context,
      'Уведомления о сроках',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Получать сводку в реестре'),
            subtitle: const Text('Окончания и контрольные даты одним списком.'),
            value: enabled,
            onChanged: busy ? null : (v) => setState(() => enabled = v),
          ),
          if (enabled) ...[
            const Text('За сколько дней напоминать', style: _strong),
            Wrap(
              spacing: 8,
              children: [
                for (final n in (<int>{0, 1, 7, 30, ...days}.toList()..sort()))
                  FilterChip(
                    label: Text(n == 0 ? 'В день события' : '$n дн.'),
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
                  ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: custom,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Другой срок, от 1 до 365 дней',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Добавить срок',
                  icon: const Icon(Icons.add),
                  onPressed: busy
                      ? null
                      : () {
                          final value = int.tryParse(custom.text.trim());
                          setState(() {
                            if (value == null || value < 1 || value > 365) {
                              error = 'Укажите целое число от 1 до 365.';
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
            _gap,
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Все дома республики'),
              subtitle: const Text(
                'Чтобы выбрать адреса, откройте подписку в карточке конкретного дома.',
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
              Text('Выбрано домов · ${ids.length}', style: _muted(context)),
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

  @override
  Widget build(BuildContext context) => _formDialog(
    context,
    'Сообщить об ошибке',
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_text(widget.house['address']), style: _strong),
        Text(_line(widget.house), style: _muted(context)),
        _field(message, 'Что требуется проверить', lines: 4, max: 1000),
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

class _FeedbackBoard extends StatelessWidget {
  const _FeedbackBoard(this.rights);
  final RegistryAccess rights;
  @override
  Widget build(BuildContext context) => _tableDialog(context, 'Обращения', [
    _PagedList(
      route: '/feedback',
      empty: 'Открытых обращений нет.',
      item: (context, r, version) => _panel(
        _text(r['address'], 'Обращение № ${r['id']}'),
        [
          Text(_publicationTime(r['created_at']), style: _muted(context)),
          _gap,
          SelectableText(_text(r['message'])),
          _gap,
          Wrap(
            spacing: 6,
            children: [
              if (r['house_id'] != null)
                TextButton(
                  onPressed: () => _open(context, houseId: r['house_id']),
                  child: const Text('Открыть дом'),
                ),
              if (rights.allows('curate') &&
                  version != null &&
                  !{'resolved', 'closed'}.contains(r['status']))
                OutlinedButton(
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
      ),
    ),
  ]);
}

class _QualityBoard extends StatelessWidget {
  const _QualityBoard();
  @override
  Widget build(BuildContext context) =>
      _tableDialog(context, 'Качество данных', [
        _PagedList(
          route: '/quality',
          empty: 'Нет сведений по территориям.',
          item: (context, r, _) =>
              _panel(_text(r['territory'], 'Без территории'), [
                _values(context, {
                  'Всего домов': r['total'],
                  'Подтверждено': r['confirmed'],
                  'Спорные': r['conflict'],
                  'Без подтверждения': r['unknown'],
                  'Открытые вопросы': r['open_issues'],
                  'Старейший вопрос, дней': r['oldest_days'],
                }),
              ]),
        ),
      ]);
}

class _PagedList extends StatefulWidget {
  const _PagedList({
    required this.route,
    this.query = const {},
    required this.empty,
    required this.item,
  });
  final String route, empty;
  final RegistryData query;
  final Widget Function(BuildContext, RegistryData, int?) item;
  @override
  State<_PagedList> createState() => _PagedListState();
}

class _PagedListState extends State<_PagedList> {
  static const limit = 30;
  int offset = 0;
  @override
  void didUpdateWidget(_PagedList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (registryRequest(widget.route, widget.query) !=
        registryRequest(oldWidget.route, oldWidget.query)) {
      offset = 0;
    }
  }

  @override
  Widget build(BuildContext context) => Expanded(
    child: _Load(
      request: registryRequest(widget.route, {
        ...widget.query,
        'limit': limit,
        'offset': offset,
      }),
      builder: (r) {
        final rows = _items(r['items']);
        final total = _integer(r['total']) ?? rows.length;
        return Column(
          children: [
            _Pager(
              total: total,
              offset: offset,
              limit: limit,
              onPage: (v) => setState(() => offset = v),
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
    ),
  );
}
