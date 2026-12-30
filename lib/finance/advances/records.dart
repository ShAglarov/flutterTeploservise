import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/server_manager.dart';
import '../finance_vault.dart';
import 'api.dart';
import 'form_status.dart';

part 'records_editor.dart';
part 'records_detail.dart';

const _types = {
  'act': 'Акт выполненных работ',
  'remarks': 'Акт замечаний',
  'incoming': 'Входящее обращение',
  'director': 'Служебное письмо директору',
  'memo': 'Докладная записка',
  'explanation': 'Объяснительная записка',
  'assignment': 'Лист поручений',
  'reply': 'Исходящий ответ',
  'gis': 'Ответ ГИС ЖКХ',
  'contractor': 'Письмо подрядчику',
  'rso': 'Письмо в РСО',
  'claim': 'Претензия',
  'notice': 'Уведомление',
  'cover': 'Сопроводительное письмо',
};
const _actions = {
  'create': 'Создано',
  'revise': 'Новая редакция',
  'register': 'Зарегистрировать',
  'resolve': 'Дать поручение',
  'approve': 'Согласовать',
  'sign': 'Зафиксировать подпись',
  'send': 'Подтвердить отправку',
  'receive': 'Подтвердить получение',
  'accept': 'Принято заказчиком',
  'refuse': 'Мотивированный отказ',
  'silence': 'Зафиксировать отсутствие ответа',
  'dispute': 'Передать на проверку',
};
const _tabs = {
  'act': 'Акты работ',
  'incoming': 'Входящие',
  'internal': 'Внутренние',
  'outgoing': 'Исходящие',
  'control': 'На контроле',
};

String _date(Object? value) {
  final s = value?.toString() ?? '';
  return s.length == 10 ? s.split('-').reversed.join('.') : s;
}

String _money(int? n) =>
    n == null ? '—' : '${n ~/ 100},${(n % 100).toString().padLeft(2, '0')} ₽';

String _error(Object e) => e is AdvanceException
    ? e.message
    : 'Не удалось выполнить действие. Проверьте соединение и повторите.';

List<AdvanceJson> _list(Object? data) =>
    (data as List? ?? const []).whereType<AdvanceJson>().toList();

class _Notice extends StatelessWidget {
  const _Notice(this.message, {this.error = false});
  final String message;
  final bool error;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: error ? colors.errorContainer : colors.secondaryContainer,
      ),
      child: Text(
        message,
        style: TextStyle(
          color: error ? colors.onErrorContainer : colors.onSecondaryContainer,
        ),
      ),
    );
  }
}

class RecordsSection extends StatefulWidget {
  const RecordsSection({
    super.key,
    required this.scope,
    this.incidentId,
    this.houseId,
    this.workId,
    this.recordId,
  });
  final AdvanceScope scope;
  final int? incidentId, houseId, workId, recordId;

  @override
  State<RecordsSection> createState() => _RecordsSectionState();
}

class _RecordsSectionState extends State<RecordsSection> {
  AdvanceScope get scope => widget.scope;
  AdvanceJson? _detail;
  List<AdvanceJson> _items = [];
  String _tab = 'incoming', _search = '';
  String? _failure;
  bool _busy = false;
  int _revision = 0, _limit = 30;
  int? _current;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(RecordsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scope.api != scope.api ||
        oldWidget.scope.contextData['organization_id'] !=
            scope.contextData['organization_id'] ||
        oldWidget.scope.contextData['user_id'] !=
            scope.contextData['user_id'] ||
        oldWidget.scope.purchase?['id'] != scope.purchase?['id'] ||
        oldWidget.scope.can('advance.records') !=
            scope.can('advance.records') ||
        oldWidget.recordId != widget.recordId ||
        oldWidget.houseId != widget.houseId ||
        oldWidget.workId != widget.workId ||
        oldWidget.incidentId != widget.incidentId) {
      _reset();
    }
  }

  void _reset() {
    _revision++;
    _items = [];
    _detail = null;
    _current = null;
    _search = '';
    _busy = false;
    _failure = null;
    _tab = widget.workId != null || widget.houseId != null ? 'act' : 'incoming';
    if (scope.can('advance.records')) _load(widget.recordId);
  }

  Future<void> _load([int? id, int? version]) async {
    final revision = ++_revision;
    setState(() {
      _failure = null;
      _busy = true;
      _current = id;
      _detail = null;
    });
    try {
      final result =
          await scope.api.get(
                id == null ? '/records' : '/records/$id',
                query: id == null
                    ? {
                        'purchase_id': ?scope.purchase?['id'],
                        'house_id': ?widget.houseId,
                        'work_id': ?widget.workId,
                        'incident_id': ?widget.incidentId,
                      }
                    : {'version': ?version},
              )
              as AdvanceJson;
      if (!mounted || revision != _revision) return;
      if (id == null) {
        _items = _list(result['items']);
      } else {
        _detail = result;
        _tab = result['direction'] as String? ?? _tab;
      }
    } catch (e) {
      if (!mounted || revision != _revision) return;
      _items = [];
      _failure = _error(e);
    } finally {
      if (mounted && revision == _revision) setState(() => _busy = false);
    }
  }

  Future<void> _edit(
    String type, {
    AdvanceJson? existing,
    AdvanceJson? parent,
  }) async {
    final revision = _revision;
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => _RecordEditor(
          scope: scope,
          type: type,
          existing: existing,
          parent: parent,
          houseId: widget.houseId,
          incidentId: widget.incidentId,
          workId: widget.workId,
        ),
      ),
    );
    if (mounted && revision == _revision && id != null) await _load(id);
  }

  Future<void> _new() async {
    final type = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => ListView(
        shrinkWrap: true,
        children: [
          for (final e in _types.entries)
            ListTile(
              title: Text(e.value),
              leading: Icon(
                e.key == 'act' || e.key == 'remarks'
                    ? Icons.assignment_outlined
                    : Icons.mail_outline,
              ),
              onTap: () => Navigator.pop(context, e.key),
            ),
        ],
      ),
    );
    if (type != null && mounted) await _edit(type);
  }

  @override
  Widget build(BuildContext context) {
    if (!scope.can('advance.records')) return const SizedBox.shrink();
    final selected = _items.where((r) {
      if (_tab == 'control'
          ? r['controlled'] != true
          : r['direction'] != _tab) {
        return false;
      }
      return [
        r['number'],
        r['title'],
        r['subject'],
      ].join(' ').toLowerCase().contains(_search);
    }).toList();
    final detail = _detail;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_current != null)
              TextButton.icon(
                onPressed: _busy ? null : () => _load(),
                icon: const Icon(Icons.arrow_back),
                label: const Text('К реестру'),
              )
            else ...[
              FilledButton.icon(
                onPressed: _new,
                icon: const Icon(Icons.add),
                label: const Text('Новый документ'),
              ),
              if (widget.workId != null || _tab == 'act')
                OutlinedButton.icon(
                  onPressed: () => _edit('act'),
                  icon: const Icon(Icons.assignment_outlined),
                  label: const Text('Оформить акт'),
                ),
            ],
            IconButton(
              onPressed: _busy ? null : () => _load(_current),
              tooltip: 'Обновить',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_failure != null) _Notice(_failure!, error: true),
        if (detail != null)
          _RecordDetail(
            key: ValueKey('${detail["id"]}-${detail["version"]}'),
            scope: scope,
            data: detail,
            onOpen: _load,
            onEdit: () => _edit(detail['type'], existing: detail),
            onRelated: (type) => _edit(type, parent: detail),
          ),
        if (_current == null) ...[
          const SizedBox(height: 12),
          Text('Акты, письма и обращения', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final e in _tabs.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: _tab == e.key,
                  onSelected: (_) => setState(() {
                    _tab = e.key;
                    _limit = 30;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Номер или тема',
            ),
            onChanged: (v) => setState(() {
              _search = v.trim().toLowerCase();
              _limit = 30;
            }),
          ),
          if (selected.isEmpty && !_busy && _failure == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text('В этой подборке нет документов.'),
            ),
          for (final row in selected.take(_limit))
            Card(
              margin: const EdgeInsets.only(top: 10),
              child: InkWell(
                onTap: () => _load(row['id']),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${row["title"]}  ·  ${row["number"] ?? "Черновик"}',
                        style: theme.textTheme.labelLarge,
                      ),
                      if ((row['subject'] ?? '') != '')
                        Text(
                          row['subject'],
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                      const SizedBox(height: 6),
                      Text('${_date(row["date"])}  ·  ${row["status_label"]}'),
                      if (row['due_date'] != null && row['controlled'] == true)
                        Text(
                          'Срок до ${_date(row["due_date"])}',
                          style: TextStyle(
                            color:
                                row['due_date'].toString().compareTo(
                                      scope.contextData['today'] ?? '',
                                    ) <
                                    0
                                ? theme.colorScheme.error
                                : theme.colorScheme.primary,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          if (selected.length > _limit)
            TextButton(
              onPressed: () => setState(() => _limit += 30),
              child: const Text('Показать ещё'),
            ),
        ],
      ],
    );
  }
}
