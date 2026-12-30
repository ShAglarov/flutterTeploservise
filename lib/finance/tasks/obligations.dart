import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../../utils/app_theme.dart';
import '../../widgets/ios_ui.dart';
import '../finance_api.dart';
import '../finance_guide.dart';
import '../finance_sync.dart';

part 'obligation_form.dart';

typedef _Map = Map<String, dynamic>;
const _root = '/tasks/obligations';
const _blocked = 'Доступ изменился. Откройте раздел заново.';
const _titles = {
  'create': 'Запись добавлена',
  'change': 'Срок и ответственный',
  'link': 'Связать с движением',
  'unlink': 'Снять связь',
  'cancel': 'Отменить запись',
};
List<_Map> _rows(dynamic value) => (value as List).cast<_Map>();
String _day(String iso) => iso.substring(0, 10).split('-').reversed.join('.');
String _rub(int cents) => formatMoney(cents);
String _amountText(int cents) =>
    formatMoney(cents).replaceFirst('₽', '').trimRight();
String _kind(_Map row) =>
    row['kind'] == 'incoming' ? 'Поступление' : 'Обязательство';
String _draftKey(String kind, int? id) => 'ui/tasks/obligations/${id ?? kind}';

bool _access(WidgetRef ref, {bool write = false}) {
  final rights = ref.watch(permissionStateProvider);
  return rights.isLoaded &&
      ref.watch(currentOrganizationFunctionProvider).hasUk &&
      rights.hasPermission('finance.read') &&
      (!write || rights.hasPermission('finance.manage'));
}

class ObligationsScreen extends ConsumerWidget {
  const ObligationsScreen({super.key, this.obligationId});
  final int? obligationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final arg = ModalRoute.of(context)?.settings.arguments;
    final id = obligationId ?? (arg is int ? arg : null);
    if (!_access(ref) || (id != null && id <= 0)) return const _NoAccess();
    final api = ref.watch(financeApiProvider);
    return _SessionGuard(
      api: api,
      child: _Register(key: ValueKey((api, id)), api: api, id: id),
    );
  }
}

class _NoAccess extends StatelessWidget {
  const _NoAccess();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: const Center(child: Text(_blocked)),
  );
}

/// Invalidate the content of a pushed route as well as that of its parent.
class _SessionGuard extends ConsumerWidget {
  const _SessionGuard({
    required this.api,
    required this.child,
    this.write = false,
  });
  final FinanceApi api;
  final Widget child;
  final bool write;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!identical(api, ref.watch(financeApiProvider)) ||
        !_access(ref, write: write)) {
      return const _NoAccess();
    }
    final sync = financeSyncFor(api);
    if (sync == null) return child;
    return ListenableBuilder(
      listenable: sync,
      builder: (_, _) => sync.denied ? const _NoAccess() : child,
    );
  }
}

class _Register extends ConsumerStatefulWidget {
  const _Register({super.key, required this.api, required this.id});
  final FinanceApi api;
  final int? id;
  @override
  ConsumerState<_Register> createState() => _RegisterState();
}

enum _Filter { open, overdue, incoming, closed }

class _RegisterState extends ConsumerState<_Register>
    with FinanceLiveState<_Register>, WidgetsBindingObserver {
  _Map? data;
  bool loading = false, pending = false, editing = false, active = true;
  int revision = 0;
  String? error;
  String? message;
  _Filter filter = _Filter.open;
  Set<String> drafts = {};
  FinanceApi get api => widget.api;
  String get path => widget.id == null ? _root : '$_root/${widget.id}';
  bool get current =>
      mounted &&
      active &&
      identical(api, ref.read(financeApiProvider)) &&
      financeSyncFor(api)?.denied != true &&
      ref.read(permissionStateProvider).hasPermission('finance.read');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (active) {
      _load();
    } else {
      ++revision;
      setState(() {
        loading = false;
        data = null;
        message = error = null;
      });
    }
  }

  Future<void> _load() async {
    if (!current) return;
    if (loading || editing) {
      pending = true;
      return;
    }
    final serial = ++revision;
    pending = false;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await api.get(path) as _Map;
      if (!current || revision != serial) return;
      final found = <String>{};
      final sync = financeSyncFor(api);
      if (sync != null && result['can_manage'] == true) {
        for (final kind
            in widget.id == null ? ['obligation', 'incoming'] : ['change']) {
          try {
            if (await sync.readDraft(_draftKey(kind, widget.id)) != null) {
              found.add(kind);
            }
          } catch (_) {
            found.add('error');
          }
        }
      }
      if (!current || revision != serial) return;
      setState(() {
        data = result;
        drafts = found;
      });
    } catch (e) {
      if (current && revision == serial) {
        setState(() {
          data = null;
          error = financeError(e);
        });
      }
    } finally {
      if (current && revision == serial) {
        setState(() => loading = false);
        if (pending) unawaited(_load());
      }
    }
  }

  Future<void> _edit(
    String action, {
    String kind = 'obligation',
    int? linkId,
  }) async {
    if (editing || loading || data == null || !current) return;
    final client = api;
    final source = data!;
    editing = true;
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => _SessionGuard(
          api: client,
          write: true,
          child: _Editor(
            api: client,
            data: source,
            action: action,
            kind: kind,
            linkId: linkId,
          ),
        ),
      ),
    );
    editing = false;
    if (!current) return;
    setState(() => message = result);
    await _load();
  }

  Future<void> _open(String route, [int? id]) async {
    if (!current || loading) return;
    if (route == '/finance/entry' || route == '/finance/bank') {
      try {
        final fresh = await api.getFresh(path) as _Map;
        if (!mounted || !current) return;
        final linked = _rows(fresh['links']).any(
          (f) => route == '/finance/entry'
              ? f['entry_id'] == id
              : (f['candidate_ids'] as List).contains(id),
        );
        if (!linked || financeIsOffline(api)) {
          setState(() => message = 'Связь изменилась. Проверьте запись.');
          await _load();
          return;
        }
      } catch (e) {
        if (current) setState(() => message = financeError(e));
        return;
      }
    }
    if (!mounted || !current) return;
    await Navigator.of(context).pushNamed(route, arguments: id);
    if (current) await _load();
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(api, _load);
    final rights = ref.watch(permissionStateProvider);
    final manage =
        rights.hasPermission('finance.manage') && data?['can_manage'] == true;
    final sync = financeSyncFor(api);
    Widget content() => Scaffold(
      appBar: AppBar(
        title: Text(
          widget.id == null ? 'Обязательства' : 'Запись № ${widget.id}',
        ),
        actions: [
          IconButton(
            tooltip: 'Обновить',
            onPressed: loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: !active
          ? null
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(14),
                      children: [
                        FinanceSyncBar(api: api),
                        if (loading) const LinearProgressIndicator(),
                        if (error != null) ...[
                          _Info(error!, warning: true),
                          OutlinedButton(
                            onPressed: _load,
                            child: const Text('Повторить загрузку'),
                          ),
                        ],
                        if (message != null) _Info(message!),
                        if (drafts.contains('error'))
                          const _Info(
                            'Не удалось проверить сохранённые черновики. Обновите реестр.',
                            warning: true,
                          ),
                        if (data != null)
                          if (widget.id == null)
                            ..._list(data!, manage)
                          else
                            ..._detail(data!, manage),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
    return sync == null
        ? content()
        : ListenableBuilder(listenable: sync, builder: (_, _) => content());
  }

  List<Widget> _list(_Map result, bool manage) {
    final today = result['today'] as String;
    final owners = {
      for (final person in _rows(result['owners']))
        person['id']: person['name'],
    };
    final rows = _rows(result['items']).where((r) {
      final open = r['remaining_cents'] > 0;
      return switch (filter) {
        _Filter.open => open,
        _Filter.overdue => open && today.compareTo(r['due_on']) > 0,
        _Filter.incoming => open && r['kind'] == 'incoming',
        _Filter.closed => !open,
      };
    }).toList();
    return [
      const FinanceGuide(
        topic: 'tasks',
        showAi: false,
        title: 'Прочие платежи и поступления',
        hint: 'Укажите срок аренды или ожидаемого поступления.',
        steps: [
          'Счета РСО, ведомости и закупки уже учитываются в своих разделах.',
          'Укажите документ, сумму и срок. Ответственный увидит напоминание в задачах.',
          'После оплаты свяжите запись с существующим движением журнала. Деньги повторно не проводятся.',
        ],
      ),
      _calendar(),
      if (manage) ...[
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            for (final kind in ['obligation', 'incoming'])
              FilledButton.icon(
                onPressed: loading ? null : () => _edit('create', kind: kind),
                icon: Icon(
                  drafts.contains(kind) ? Icons.edit_note : Icons.add_rounded,
                ),
                label: Text(
                  '${drafts.contains(kind) ? "Черновик · " : ""}${kind == "incoming" ? "Поступление" : "Обязательство"}',
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
      ],
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final item in const {
            _Filter.open: 'Открытые',
            _Filter.overdue: 'Просрочены',
            _Filter.incoming: 'Ожидаем',
            _Filter.closed: 'Закрытые',
          }.entries)
            ChoiceChip(
              label: Text(item.value),
              selected: filter == item.key,
              showCheckmark: false,
              onSelected: (_) => setState(() => filter = item.key),
            ),
        ],
      ),
      const SizedBox(height: 12),
      if (rows.isEmpty) const _Info('В этом списке пока нет записей.'),
      for (final row in rows)
        _Panel(
          onTap: () => _open('/finance/obligations', row['id']),
          children: [
            _Heading(
              '${_kind(row)} № ${row['id']}',
              row['kind'] == 'incoming' ? Icons.south_west : Icons.north_east,
            ),
            Text('${row['recipient']} · ${row['document']}'),
            _status(row, today),
            if (manage &&
                row['remaining_cents'] > 0 &&
                !owners.containsKey(row['owner_id']))
              const _Info(
                'Назначьте нового ответственного. У прежнего нет доступа.',
                warning: true,
              ),
            Text(
              'Открыть запись  ›',
              style: TextStyle(color: Theme.of(context).colorScheme.primary),
            ),
          ],
        ),
    ];
  }

  Widget _calendar() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: OutlinedButton.icon(
      onPressed: () => _open('/finance/calendar'),
      icon: const Icon(Icons.calendar_month_rounded),
      label: const Text('Платёжный календарь'),
    ),
  );

  Widget _status(_Map row, String today) {
    final date = row['due_on'] as String;
    final rest = row['remaining_cents'] as int;
    final late = rest > 0 && today.compareTo(date) > 0;
    final state = row['cancelled'] == true
        ? 'Отменено'
        : rest == 0
        ? 'Подтверждено'
        : '${late ? "Просрочено" : "Срок"} · ${_day(date)}';
    return Text(
      rest > 0 ? '$state · ${_rub(rest)}' : state,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: late ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  List<Widget> _detail(_Map row, bool manage) {
    final open = row['remaining_cents'] > 0;
    final links = _rows(row['links']);
    final online = !financeIsOffline(api) && !loading;
    final owner = _rows(
      row['owners'],
    ).where((o) => o['id'] == row['owner_id']).firstOrNull;
    return [
      _Panel(
        children: [
          _Heading(_kind(row), Icons.description_outlined),
          _status(row, row['today']),
          Text('${row['recipient']} · ${row['contract']}'),
          Text('${row['document']} · ${row['basis']}'),
          Text('По документу · ${_rub(row['amount_cents'])}'),
          Text('Зачтено · ${_rub(row['paid_cents'])}'),
          Text('Осталось · ${_rub(row['remaining_cents'])}'),
          Text('Ответственный · ${owner?['name'] ?? "№ ${row['owner_id']}"}'),
          Text(
            row['remind_days'] == 0
                ? 'Напоминание в день срока'
                : 'Напомнить заранее · дней до срока ${row['remind_days']}',
          ),
          if (open && manage) ...[
            OutlinedButton.icon(
              onPressed: loading ? null : () => _edit('change'),
              icon: const Icon(Icons.edit_calendar_outlined),
              label: Text(
                drafts.contains('change')
                    ? 'Черновик переноса срока'
                    : 'Срок и ответственный',
              ),
            ),
            FilledButton.icon(
              onPressed: online ? () => _edit('link') : null,
              icon: const Icon(Icons.link_rounded),
              label: const Text('Связать с движением'),
            ),
            if (links.isEmpty)
              TextButton(
                onPressed: online ? () => _edit('cancel') : null,
                child: const Text('Отменить запись'),
              ),
          ],
          if (!online && !loading)
            const Text('Сверка с журналом доступна при подключении.'),
        ],
      ),
      _calendar(),
      for (final link in links)
        _Panel(
          children: [
            _Heading(
              'Зачтено · ${_rub(link['paid_cents'])}',
              Icons.link_rounded,
            ),
            Text(
              '${_day(link['occurred_on'])} · привязано ${_rub(link['amount_cents'])}',
            ),
            if (link['paid_cents'] < link['amount_cents'])
              Text(
                'После возврата восстановлено · ${_rub(link['amount_cents'] - link['paid_cents'])}',
              ),
            OutlinedButton(
              onPressed: online
                  ? () => _open('/finance/entry', link['entry_id'])
                  : null,
              child: Text('Движение № ${link['entry_id']}'),
            ),
            for (final id in link['candidate_ids'] as List)
              OutlinedButton(
                onPressed: online ? () => _open('/finance/bank', id) : null,
                child: Text('Операция банка № $id'),
              ),
            if (manage)
              TextButton(
                onPressed: online
                    ? () => _edit('unlink', linkId: link['id'])
                    : null,
                child: const Text('Снять связь'),
              ),
          ],
        ),
      _Panel(
        children: [
          const _Heading('История изменений', Icons.history_rounded),
          for (final e in _rows(row['history'])) ...[
            const Divider(),
            Text('Версия ${e['version']} · ${_titles[e['action']]}'),
            Text('${_day(e['created_at'])} · сотрудник № ${e['actor_id']}'),
            Text(
              'Срок ${_day(e['due_on'])} · ответственный № ${e['owner_id']}',
            ),
            if (e['entry_id'] != null)
              Text('Движение № ${e['entry_id']} · ${_rub(e['amount_cents'])}'),
            if (e['reason'] != '') Text(e['reason'] as String),
          ],
        ],
      ),
    ];
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.children, this.onTap});
  final List<Widget> children;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => IosGlassCard(
    padding: const EdgeInsets.all(14),
    margin: const EdgeInsets.only(bottom: 12),
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: children,
    ),
  );
}

class _Info extends StatelessWidget {
  const _Info(this.text, {this.warning = false});
  final String text;
  final bool warning;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(
        text,
        style: TextStyle(
          color: warning ? Theme.of(context).colorScheme.error : null,
        ),
      ),
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, this.icon);
  final String title;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      IosSquircleIcon(icon: icon, color: AppTheme.accent(context)),
      const SizedBox(width: 10),
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
    ],
  );
}
