import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show listEquals, mapEquals;
import 'package:flutter/material.dart';

import '../../utils/constants.dart';
import '../../widgets/ios_ui.dart';
import '../finance_vault.dart';
import 'api.dart';
import 'tasks_push.dart';

part 'tasks_settings.dart';

typedef _Map = Map<String, dynamic>;

class TasksSection extends StatefulWidget {
  const TasksSection({super.key, required this.scope, this.draftVault});
  final FinanceVault? draftVault;
  final AdvanceScope scope;

  @override
  State<TasksSection> createState() => _TasksState();
}

enum _View { pending, late, news }

class _TasksState extends State<TasksSection> with WidgetsBindingObserver {
  AdvanceScope get scope => widget.scope;
  _Map? _data;
  String? _error;
  bool _busy = false;
  bool _pending = false;
  bool _stale = false;
  int _revision = 0;
  _View _view = _View.pending;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _schedule();
    _load();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (ModalRoute.of(context)?.isCurrent != false) _load();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _schedule();
      _load();
    } else {
      _timer?.cancel();
    }
  }

  @override
  void didUpdateWidget(TasksSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.scope;
    if (!identical(scope.api, old.api) ||
        scope.contextData['user_id'] != old.contextData['user_id'] ||
        scope.contextData['organization_id'] !=
            old.contextData['organization_id'] ||
        scope.purchase?['id'] != old.purchase?['id'] ||
        !listEquals(
          scope.contextData['rights'] as List?,
          old.contextData['rights'] as List?,
        )) {
      ++_revision;
      _data = null;
      _busy = false;
      _view = _View.pending;
      _load();
    } else if (!identical(scope.contextData, old.contextData) ||
        scope.purchase?['version'] != old.purchase?['version']) {
      _load();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  bool _mine(_Map data) =>
      data['organization_id'] == scope.contextData['organization_id'] &&
      data['owner_id'] == scope.contextData['user_id'];

  Future<void> _load({_Map? open}) async {
    if (_busy) {
      _pending = true;
      return;
    }
    final revision = ++_revision;
    bool valid() => mounted && revision == _revision;
    setState(() {
      _busy = true;
      _pending = false;
      _error = null;
    });
    try {
      final result =
          await scope.api.get(
                '/tasks/inbox',
                query: open == null ? null : {'check': open['id']},
              )
              as _Map;
      if (!valid()) return;
      if (!_mine(result)) {
        _data = null;
        _error = 'Организация изменилась. Откройте раздел заново.';
        return;
      }
      _stale = false;
      if (open == null) {
        _data = result;
        return;
      }
      final fresh = (result['items'] as List)
          .cast<_Map>()
          .where(
            (row) =>
                row['id'] == open['id'] &&
                row['purchase_id'] == open['purchase_id'] &&
                row['record_id'] == open['record_id'] &&
                row['section'] == open['section'],
          )
          .firstOrNull;
      final target = fresh == null ? null : advanceTaskRoute(fresh);
      if (target == null || _pending) {
        _pending = true;
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Задача изменилась или уже выполнена. Обновляем список.',
            ),
          ),
        );
        return;
      }
      if (!mounted) return;
      await Navigator.of(
        context,
      ).pushNamed(target.name!, arguments: target.arguments);
      if (valid()) _pending = true;
    } catch (error) {
      if (!valid()) return;
      if (error is AdvanceException &&
          const {401, 403, 404}.contains(error.statusCode)) {
        _data = null;
        _error = 'Доступ изменился. Проверьте организацию и свои права.';
      } else {
        _stale = true;
        _error = _data == null
            ? 'Не удалось получить задачи. Проверьте подключение.'
            : 'На экране последний список. Для открытия задачи подключитесь к серверу.';
      }
    } finally {
      if (valid()) {
        setState(() => _busy = false);
        if (_pending) unawaited(_load());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final data = _data;
    final rows = (data?['items'] as List? ?? const []).cast<_Map>().where(
      (row) =>
          scope.purchase == null || row['purchase_id'] == scope.purchase!['id'],
    );
    final today = data?['today'];
    bool late(_Map row) =>
        const {'overdue', 'escalated'}.contains(row['phase']);
    final pending = rows.where((r) => r['phase'] != 'news').toList();
    final overdue = pending.where(late).toList();
    final news = rows.where((r) => r['phase'] == 'news').toList();
    final items = switch (_view) {
      _View.pending => pending,
      _View.late => overdue,
      _View.news => news,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                scope.purchase == null ? 'Мои задачи' : 'Задачи по заявке',
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              tooltip: 'Обновить задачи',
              onPressed: _busy ? null : _load,
              icon: const Icon(CupertinoIcons.refresh),
            ),
          ],
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              _error!,
              style: text.bodyMedium?.copyWith(color: colors.error),
            ),
          ),
        if (data != null) ...[
          Text(
            'Откройте задачу, чтобы перейти к документу. После выполнения она исчезнет из списка.',
            style: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (view, label, count) in [
                (_View.pending, 'В работе', pending.length),
                (_View.late, 'Просрочено', overdue.length),
                (_View.news, 'Обновления', news.length),
              ])
                ChoiceChip(
                  label: Text('$label · $count'),
                  selected: _view == view,
                  onSelected: (_) => setState(() => _view = view),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(switch (_view) {
                _View.pending => 'Сейчас от вас ничего не требуется.',
                _View.late => 'Нет задач с нарушенным сроком.',
                _View.news => 'Новых решений и готовых архивов пока нет.',
              }),
            ),
          for (final row in items)
            _TaskCard(
              row: row,
              today: today,
              open: _busy || _stale ? null : () => _load(open: row),
            ),
          if (scope.purchase == null)
            _Settings(
              vault: widget.draftVault,
              scope: scope,
              data: data,
              disabled: _busy || _stale,
              refresh: _load,
            ),
        ],
      ],
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.row, required this.today, required this.open});
  final _Map row;
  final String today;
  final VoidCallback? open;

  String _date(String iso) {
    final parts = iso.split('-');
    return parts.length == 3 ? '${parts[2]}.${parts[1]}.${parts[0]}' : iso;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final phase = row['phase'];
    final due = row['due_on'] as String?;
    final isLate = phase == 'overdue' || phase == 'escalated';
    final urgent = row['urgent'] == true;
    final accent = isLate || urgent ? colors.error : colors.primary;
    final source = switch (row['section']) {
      'cash' => 'Касса',
      'bank' => 'Банк',
      'expense' => 'Отчёт',
      'records' => row['kind'] == 'act' ? 'Акт' : 'Письмо',
      'export' => 'Архивы',
      'activity' => 'Материалы',
      _ => 'Заявка',
    };
    final number = row['record_id'] ?? row['purchase_id'];
    final label = [
      if (urgent) 'Срочно',
      if (phase == 'escalated') 'Контроль руководителя',
      if (due != null)
        isLate
            ? 'Срок прошёл · ${_date(due)}'
            : due == today
            ? 'Срок сегодня'
            : 'До ${_date(due)}',
    ].join(' · ');
    return IosGlassCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      onTap: open,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isLate ? Icons.history_toggle_off : CupertinoIcons.doc_text,
                size: 19,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  number == null ? source : '$source № $number',
                  style: text.labelLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              const Icon(CupertinoIcons.chevron_right, size: 16),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            row['title'] as String,
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          if (label.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                label,
                style: text.bodyMedium?.copyWith(color: accent),
              ),
            ),
        ],
      ),
    );
  }
}
