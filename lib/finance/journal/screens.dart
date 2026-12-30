import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/permission_service.dart';
import '../../utils/gis_dictionaries.dart' show gisTimezones;
import '../destinations.dart';
import '../finance_api.dart';
import '../finance_guide.dart';
import '../finance_sync.dart';
import 'journal_ui.dart';
import 'forms.dart';

export 'forms.dart' show AccountsScreen, PeriodsScreen;

part 'overview.dart';
part 'operations.dart';
part 'entry.dart';
part 'filters.dart';

typedef _Data = Map<String, dynamic>;

const _accountKinds = {
  'cash': 'Касса',
  'bank': 'Банк',
  'transit': 'В пути',
  'advance': 'Под отчётом',
  'special': 'Специальные средства',
};
const _sources = {
  'bank': 'Банк',
  'cashier': 'Касса жильцов',
  'purchase': 'Закупки',
  'payroll': 'Оплата труда',
  'manual': 'Ручной ввод',
  'transfer': 'Свой перевод',
};
const _directions = {
  'uk': 'Управление домами',
  'rso': 'Ресурсоснабжение',
  'common': 'Общие',
  'unallocated': 'Требует распределения',
};
const _statuses = {
  'posted': 'Проведено',
  'matched': 'Сверено',
  'corrected': 'Исправлено',
  'pending': 'В пути',
  'conflict': 'Требует сверки',
};
const _kinds = {
  'income': 'Поступления',
  'expense': 'Расходы',
  'transfer': 'Переводы',
  'refund': 'Возвраты',
};

List<_Data> _rows(dynamic value) => (value as List? ?? const []).cast<_Data>();
String _day(dynamic value) => (value as String).split('-').reversed.join('.');
String _iso(DateTime day) => day.toIso8601String().substring(0, 10);
String _time(DateTime stamp) => [
  stamp.hour,
  stamp.minute,
  stamp.second,
].map((n) => n.toString().padLeft(2, '0')).join(':');

String _periodLabel(_Data query, String today) {
  final start = query['from_date'];
  final end = query['to_date'];
  if (start == null && end == null) return 'Всё время';
  if (start == end) return start == today ? 'Сегодня' : _day(start);
  return [
    if (start != null) 'с ${_day(start)}',
    if (end != null) 'по ${_day(end)}',
  ].join(' ');
}

Future<_Data?> _calendar(
  BuildContext context,
  String today,
  _Data query,
) async {
  final last = DateTime.parse(today);
  final selected = await showDateRangePicker(
    context: context,
    firstDate: DateTime(1900),
    lastDate: last,
    currentDate: last,
    initialDateRange: DateTimeRange(
      start: DateTime.parse(query['from_date'] ?? query['to_date'] ?? today),
      end: DateTime.parse(query['to_date'] ?? today),
    ),
    helpText: 'Период операций',
    saveText: 'Применить',
  );
  return selected == null
      ? null
      : {'from_date': _iso(selected.start), 'to_date': _iso(selected.end)};
}

Future<T?> _open<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

/// Изменение доступа очищает загруженные данные. Время снимка и число
/// черновиков обновляет сама панель, без повторного запроса данных.
mixin _JournalAccess<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  late final FinanceApi api = ref.read(financeApiProvider);
  late final FinanceSync? sync = financeSyncFor(api);
  bool denied = false;

  @override
  void initState() {
    super.initState();
    denied = sync?.denied ?? false;
    sync?.addListener(_accessChanged);
  }

  void _accessChanged() {
    if (!mounted || denied == sync?.denied) return;
    setState(() {
      denied = sync!.denied;
      accessChanged();
    });
  }

  void accessChanged() {}

  @override
  void dispose() {
    sync?.removeListener(_accessChanged);
    super.dispose();
  }
}

/// Устаревший ответ не должен заменить новую выборку. После диалога или
/// занятости достаточно одного запроса на все пропущенные события.
abstract class _ReadState<T extends ConsumerStatefulWidget>
    extends ConsumerState<T>
    with _JournalAccess<T>, FinanceLiveState<T> {
  int _request = 0;
  bool loading = false;
  bool _dirty = false;
  bool _scheduled = false;
  String? error;
  _Data? data;

  Iterable<String> get readKeys => const [];
  Future<_Data> fetch();
  Widget buildScreen(BuildContext context);
  bool get fullScreen => true;

  @override
  void initState() {
    super.initState();
    if (!denied) refresh();
  }

  @override
  void accessChanged() {
    _request++;
    loading = false;
    error = null;
    data = null;
    _dirty = !denied;
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(financeApiProvider) != api) return const _Unavailable();
    watchFinance(api, _onChanged);
    if (denied) {
      return const _Unavailable('Доступ изменился. Откройте раздел заново.');
    }
    // При закрытии календаря, меню или очереди маршрут снова станет текущим.
    if (ModalRoute.isCurrentOf(context) != false &&
        _dirty &&
        !loading &&
        !_scheduled) {
      _scheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scheduled = false;
        if (mounted && _dirty && !loading) _onChanged();
      });
    }
    return buildScreen(context);
  }

  Future<void> _onChanged() async {
    if (!mounted || denied || ref.read(financeApiProvider) != api) return;
    if (loading || ModalRoute.isCurrentOf(context) == false) {
      _dirty = true;
      return;
    }
    await refreshLive();
  }

  Future<void> refreshLive() => refresh();

  Future<void> refresh({bool reset = false}) async {
    if (!mounted || denied || ref.read(financeApiProvider) != api) return;
    final request = ++_request;
    _dirty = false;
    setState(() {
      loading = true;
      error = null;
      if (reset) data = null;
    });
    try {
      final result = await fetch();
      if (!mounted ||
          request != _request ||
          ref.read(financeApiProvider) != api) {
        return;
      }
      setState(() {
        loading = false;
        data = result;
      });
    } catch (e) {
      if (!mounted ||
          request != _request ||
          ref.read(financeApiProvider) != api) {
        return;
      }
      setState(() {
        loading = false;
        error = financeError(e);
        if (e is DioException &&
            const {401, 403, 404}.contains(e.response?.statusCode)) {
          data = null;
        }
      });
    }
    if (_dirty) await _onChanged();
  }

  Future<void> navigate(Widget page) async {
    if (!mounted) return;
    await _open<void>(context, page);
    if (mounted) await refresh();
  }

  Future<void> source(String name, [int? id]) async {
    await Navigator.of(context).pushNamed('/finance/$name', arguments: id);
    if (mounted) await refresh();
  }

  Future<void> form(String action, {int? accountId, _Data? entry}) async {
    if (!mounted) return;
    final result = await _open<int>(
      context,
      JournalForm(action: action, accountId: accountId, entry: entry),
    );
    if (!mounted) return;
    if (result != null && result != entry?['id']) {
      await _open<void>(context, JournalScreen(entryId: result));
    }
    if (mounted) await refresh();
  }

  Future<void> checkResult() async {
    if (!mounted) return;
    final api = ref.read(financeApiProvider);
    final destination = await showDialog<Widget>(
      context: context,
      builder: (_) => _ResultDialog(api),
    );
    if (!mounted ||
        destination == null ||
        ref.read(financeApiProvider) != api) {
      return;
    }
    await navigate(destination);
  }

  Widget? createButton([int? accountId]) {
    final can = ref.watch(permissionStateProvider).hasPermission;
    if (!can('finance.post')) {
      if (!can('finance.correct')) return null;
      return IconButton(
        tooltip: _checkTitle,
        icon: const Icon(Icons.manage_search),
        onPressed: checkResult,
      );
    }
    return PopupMenuButton<String>(
      icon: Icon(
        Icons.add_circle_rounded,
        color: Theme.of(context).colorScheme.primary,
      ),
      tooltip: 'Новая операция',
      onSelected: (action) => action == 'result'
          ? checkResult()
          : form(action, accountId: accountId),
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: 'income',
          child: JournalLabel(Icons.south_west_rounded, 'Прочее поступление'),
        ),
        PopupMenuItem(
          value: 'expense',
          child: JournalLabel(Icons.north_east_rounded, 'Прочий расход'),
        ),
        PopupMenuItem(
          value: 'transfer',
          child: JournalLabel(Icons.swap_horiz_rounded, 'Свой перевод'),
        ),
        PopupMenuDivider(),
        PopupMenuItem(
          value: 'result',
          child: JournalLabel(Icons.manage_search_rounded, _checkTitle),
        ),
      ],
    );
  }

  Widget get progress => ListView(
    padding: const EdgeInsets.all(14),
    children: [
      if (fullScreen) FinanceSyncBar(api: api, keys: readKeys),
      if (error == null)
        const Center(child: CircularProgressIndicator())
      else
        _Failure(error!, refresh),
    ],
  );

  Widget refreshButton() => IconButton(
    tooltip: 'Обновить',
    onPressed: loading ? null : refresh,
    icon: const Icon(Icons.refresh),
  );
}

class _Failure extends StatelessWidget {
  const _Failure(this.message, this.retry);
  final String message;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        Text(
          message,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        OutlinedButton(onPressed: retry, child: const Text('Обновить')),
      ],
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section(
    this.title,
    this.children, {
    this.icon = Icons.receipt_long_outlined,
    this.help,
  });
  final IconData icon;
  final String? help;
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: JournalHeading(icon, title)),
              if (help != null) JournalHelp(title, help!),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );
}

/// Длинная сумма при увеличенном шрифте занимает отдельную строку.
class _Field extends StatelessWidget {
  const _Field(this.label, this.value, {this.tap, this.emphasize = false});
  final String label;
  final String value;
  final VoidCallback? tap;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: tap,
      child: Container(
        constraints: BoxConstraints(minHeight: tap == null ? 32 : 46),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: tap == null
                      ? theme.colorScheme.onSurfaceVariant
                      : theme.colorScheme.primary,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      value,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: emphasize ? 18 : null,
                        fontWeight: emphasize
                            ? FontWeight.w600
                            : FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (tap != null)
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 19,
                      color: theme.colorScheme.primary,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable([
    this.message = 'Сеанс изменился. Откройте раздел заново.',
  ]);
  final String message;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: Center(child: Text(message)),
  );
}

const _checkTitle = 'Проверить результат по номеру';

class _ResultDialog extends ConsumerStatefulWidget {
  const _ResultDialog(this.api);
  final FinanceApi api;
  @override
  ConsumerState<_ResultDialog> createState() => _ResultDialogState();
}

class _ResultDialogState extends ConsumerState<_ResultDialog>
    with _JournalAccess<_ResultDialog> {
  final input = TextEditingController();
  String? error;
  bool busy = false;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> lookup() async {
    if (busy || denied || ref.read(financeApiProvider) != widget.api) return;
    const offline = 'Для проверки результата нужна связь с сервером.';
    if (financeIsOffline(widget.api)) {
      setState(() => error = offline);
      return;
    }
    final id = input.text.trim();
    if (!RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(id)) {
      setState(
        () => error =
            'Введите от 8 до 64 латинских букв, цифр, дефисов или знаков подчёркивания.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.api.getFresh('/journal/results/$id');
      if (!mounted ||
          ref.read(financeApiProvider) != widget.api ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      if (denied ||
          financeIsOffline(widget.api) ||
          sync?.snapshotFor(['/journal/results/$id']) != null) {
        setState(() {
          busy = false;
          error = offline;
        });
        return;
      }
      final page = switch (result) {
        {'entry_id': final int entryId} when entryId > 0 => JournalScreen(
          entryId: entryId,
        ),
        {'name': String()} ||
        {'id': int(), 'version': int()} => const AccountsScreen(),
        {'through': String()} => const PeriodsScreen(),
        _ => throw const FormatException(),
      };
      Navigator.of(context).pop(page);
    } catch (e) {
      if (!mounted || ref.read(financeApiProvider) != widget.api) return;
      setState(() {
        busy = false;
        error = e is DioException && e.response?.statusCode == 404
            ? 'Подтверждения по этому номеру нет. Не выдавайте деньги повторно. Проверьте номер и журнал.'
            : financeError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final can = ref.watch(permissionStateProvider).hasPermission;
    final allowed =
        !denied &&
        ref.watch(financeApiProvider) == widget.api &&
        (can('finance.cashier') ||
            can('finance.manage') ||
            (can('finance.read') &&
                (can('finance.post') || can('finance.correct'))));
    return AlertDialog(
      scrollable: true,
      title: const Text(_checkTitle),
      content: !allowed
          ? const Text('Сеанс изменился. Откройте раздел заново.')
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'После обрыва связи скопируйте номер запроса из формы или черновика. Проверка не меняет остатки.',
                ),
                const SizedBox(height: 16),
                TextField(
                  autofocus: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  controller: input,
                  enabled: !busy,
                  decoration: const InputDecoration(
                    labelText: 'Номер запроса',
                    hintText: 'Не номер документа',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => lookup(),
                ),
                if (busy) const LinearProgressIndicator(),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Закрыть'),
        ),
        if (allowed)
          FilledButton(
            onPressed: busy ? null : lookup,
            child: const Text('Проверить'),
          ),
      ],
    );
  }
}
