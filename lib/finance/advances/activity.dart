import 'dart:convert';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/offline_identity.dart';
import '../../services/base_api_service.dart';
import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../finance_api.dart' show formatMoney;
import '../finance_vault.dart';
import 'api.dart';
import 'form_status.dart';

part 'activity_editor.dart';
part 'activity_summary.dart';

const _actions = {
  'receive': ('Получить', CupertinoIcons.tray_arrow_down),
  'transfer': ('Передать', CupertinoIcons.arrow_right_arrow_left),
  'install': ('Установить', CupertinoIcons.wrench),
  'write_off': ('Списать', CupertinoIcons.doc_text),
  'return': ('Вернуть покупателю', CupertinoIcons.arrow_uturn_left),
};
const _events = {
  'receive': 'Получено',
  'transfer': 'Передано',
  'install': 'Установлено',
  'write_off': 'Списано',
  'return': 'Возвращено покупателю',
  'supplier_return': 'Возвращено продавцу',
};

List<AdvanceJson> _rows(dynamic items) => [
  if (items is List)
    for (final item in items.whereType<Map>()) Map<String, dynamic>.from(item),
];
String _money(dynamic cents) => formatMoney(cents as int? ?? 0);
String _qty(dynamic value) =>
    (value is double
            ? value
                  .toStringAsFixed(6)
                  .replaceFirst(RegExp(r'0+$'), '')
                  .replaceFirst(RegExp(r'\.$'), '')
            : '${value ?? 0}')
        .replaceAll('.', ',');
String _volume(AdvanceJson row, String field) =>
    '${_qty(row['${field}_qty'])} ${row['unit']} · ${_money(row['${field}_cents'])}';
String _date(String iso) => iso.split('-').reversed.join('.');
String _iso(DateTime day) => day.toIso8601String().substring(0, 10);
String _error(Object e) => e is AdvanceException
    ? e.message
    : 'Нет подтверждения от сервера. Проверьте соединение и повторите.';
String _who(AdvanceScope scope, dynamic id) {
  if (id == scope.contextData['user_id']) return 'Вы';
  for (final p in [
    ..._rows(scope.contextData['people']),
    ..._rows(scope.purchase?['panels']?['activity']?['people']),
  ]) {
    if (p['id'] == id) return p['name'] as String;
  }
  return 'Сотрудник №$id';
}

String _location(AdvanceScope scope, AdvanceJson row) {
  for (final h in _rows(scope.contextData['houses'])) {
    if (h['id'] == row['house_id']) return h['name'] as String;
  }
  if ((row['object_name'] ?? '').toString().isNotEmpty) {
    return row['object_name'];
  }
  if (row['house_id'] != null) return 'Дом №${row['house_id']}';
  if (row['incident_id'] != null) return 'Инцидент №${row['incident_id']}';
  return 'Без привязки к дому';
}

Widget _button(
  String title,
  IconData icon,
  VoidCallback? tap, {
  bool primary = false,
}) {
  final label = Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 19),
      const SizedBox(width: 8),
      Flexible(child: Text(title)),
    ],
  );
  const size = Size(44, 46);
  const padding = EdgeInsets.symmetric(vertical: 10, horizontal: 14);
  return primary
      ? FilledButton(
          onPressed: tap,
          style: FilledButton.styleFrom(minimumSize: size, padding: padding),
          child: label,
        )
      : OutlinedButton(
          onPressed: tap,
          style: OutlinedButton.styleFrom(minimumSize: size, padding: padding),
          child: label,
        );
}

Widget _stack(List<Widget> children) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  spacing: 10,
  children: children,
);
Widget _actionsRow(List<Widget> children) =>
    Wrap(spacing: 8, runSpacing: 8, children: children);
Widget _title(BuildContext context, String title) => Text(
  title,
  style: Theme.of(
    context,
  ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
);
Widget _hint(BuildContext context, String text, {bool error = false}) {
  final theme = Theme.of(context);
  return Text(
    text,
    style: theme.textTheme.bodyMedium?.copyWith(
      color: error
          ? theme.colorScheme.error
          : theme.colorScheme.onSurfaceVariant,
    ),
  );
}

Widget _box(BuildContext context, List<Widget> parts) => DecoratedBox(
  decoration: BoxDecoration(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    borderRadius: BorderRadius.circular(18),
  ),
  child: Padding(padding: const EdgeInsets.all(14), child: _stack(parts)),
);
Widget _pair(String label, String value) => Wrap(
  alignment: WrapAlignment.spaceBetween,
  spacing: 10,
  runSpacing: 2,
  children: [
    Text(label),
    Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
  ],
);

class ActivitySection extends StatelessWidget {
  const ActivitySection({super.key, required this.scope});
  final AdvanceScope scope;

  @override
  Widget build(BuildContext context) {
    final ctx = scope.contextData;
    final p = scope.purchase;
    if (![
          'advance.material',
          'advance.read',
          'advance.account',
          'advance.approve',
          'advance.buy',
        ].any(scope.can) ||
        (p != null &&
            p['organization_id'] != null &&
            p['organization_id'] != ctx['organization_id'])) {
      return const Text('Нет доступа к материалам.');
    }
    final key = ValueKey((
      scope.api,
      ctx['organization_id'],
      ctx['user_id'],
      p?['id'],
      ctx['rights'].toString(),
    ));
    if (p == null) return _Summary(key: key, scope: scope);
    final data = p['panels']?['activity'];
    if (data is! Map || data['purchase_id'] != p['id']) {
      return const Text('Материалы этой закупки недоступны.');
    }
    final rows = _rows(data['rows']);
    if (rows.isEmpty) {
      return _box(context, [
        _title(context, 'Материалы'),
        const Text(
          'Здесь появятся товары из утверждённого авансового отчёта. Услуги учитываются отдельно.',
        ),
      ]);
    }
    final movements = _rows(data['movements']);
    final edit = scope.can('advance.material');
    return KeyedSubtree(
      key: key,
      child: _stack([
        _title(
          context,
          data['open'] == true ? 'Материалы в работе' : 'Материалы учтены',
        ),
        _pair('Куплено', _money(data['purchased_cents'])),
        _pair('Использовано', _money(data['used_cents'])),
        if (data['returned_cents'] != 0)
          _pair('Возвращено продавцу', _money(data['returned_cents'])),
        _pair('Остаток', _money(data['remaining_cents'])),
        _hint(
          context,
          'Стоимость уже учтена при покупке. Установка и списание не увеличивают расход и начисления жителям.',
        ),
        if (!edit)
          _hint(context, 'Движения подтверждает ответственный за материалы.'),
        for (final row in rows)
          _Line(
            key: ValueKey((row['report_id'], row['row_index'])),
            scope: scope,
            row: row,
            history: movements
                .where(
                  (m) =>
                      m['report_id'] == row['report_id'] &&
                      m['row_index'] == row['row_index'],
                )
                .toList(),
          ),
        if (movements.isNotEmpty)
          _button(
            'Документы и акты',
            CupertinoIcons.doc_text,
            () => Navigator.pushNamed(
              context,
              '/finance/advances/${p['id']}',
              arguments: {'section': 'forms'},
            ),
          ),
      ]),
    );
  }
}

class _Line extends StatefulWidget {
  const _Line({
    super.key,
    required this.scope,
    required this.row,
    required this.history,
  });
  final AdvanceScope scope;
  final AdvanceJson row;
  final List<AdvanceJson> history;
  @override
  State<_Line> createState() => _LineState();
}

class _LineState extends State<_Line> {
  String? action;
  String? result;
  int? downloading;
  String? fileError;

  Future<void> _download(AdvanceJson file) async {
    if (downloading != null) return;
    final id = file['id'] as int;
    final suffix = switch (file['mime']) {
      'image/jpeg' => 'jpg',
      'image/png' => 'png',
      'application/pdf' => 'pdf',
      _ => null,
    };
    if (suffix == null) return;
    setState(() {
      downloading = id;
      fileError = null;
    });
    try {
      await widget.scope.api.save('/files/$id', 'Материалы-$id.$suffix');
    } catch (e) {
      if (mounted) setState(() => fileError = _error(e));
    } finally {
      if (mounted) setState(() => downloading = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final scope = widget.scope;
    final holders = _rows(row['holders']);
    final files = _rows(scope.purchase!['panels']['activity']['files']);
    final own = holders
        .where((h) => h['user_id'] == scope.contextData['user_id'])
        .firstOrNull;
    final pending = row['pending_qty'] > 0;
    final edit = scope.can('advance.material');
    return _box(context, [
      _title(context, row['name']),
      _hint(
        context,
        '${_location(scope, row)} · Отчёт ${row['report_number'] ?? row['report_id']} · строка ${row['row_index'] + 1}',
      ),
      _pair('Куплено', _volume(row, 'purchased')),
      for (final (key, label) in const [
        ('installed', 'Установлено'),
        ('written_off', 'Списано'),
        ('returned', 'Продавцу'),
      ])
        if ((row['${key}_qty'] ?? 0) > 0) _pair(label, _volume(row, key)),
      _pair('Осталось', _volume(row, 'remaining')),
      if (pending) _pair('У покупателя', _volume(row, 'pending')),
      for (final h in holders)
        _pair(
          _who(scope, h['user_id']),
          '${_qty(h['qty'])} ${row['unit']} · ${_money(h['amount_cents'])}',
        ),
      if (result != null) Text(result!, semanticsLabel: result),
      if (edit && action == null && (pending || own != null)) ...[
        _hint(
          context,
          own != null
              ? 'Отметьте использование своего остатка или передайте его коллеге.'
              : 'Получите материал у покупателя после фактической передачи.',
        ),
        _actionsRow([
          for (final e in _actions.entries)
            if (e.key == 'receive' ? pending : own != null)
              _button(
                e.value.$1,
                e.value.$2,
                () => setState(() {
                  action = e.key;
                  result = null;
                }),
                primary: e.key == (own == null ? 'receive' : 'install'),
              ),
        ]),
      ],
      if (edit && action != null)
        _Editor(
          scope: scope,
          row: row,
          action: action!,
          available: action == 'receive'
              ? row['pending_qty']
              : own?['qty'] ?? 0,
          cents: action == 'receive'
              ? row['pending_cents']
              : own?['amount_cents'] ?? 0,
          close: (message) => setState(() {
            action = null;
            result = message;
          }),
        ),
      if (widget.history.isNotEmpty)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('Движения · ${widget.history.length}'),
          children: [
            for (final m in widget.history.reversed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _stack([
                  _title(
                    context,
                    '${_events[m['kind']]} · ${_qty(m['qty'])} ${row['unit']} · ${_money(m['amount_cents'])}',
                  ),
                  Text('${_date(m['date'])} · ${m['number']}\n${m['place']}'),
                  Text(
                    m['to_id'] == null
                        ? 'Исполнитель · ${_who(scope, m['actor_id'])}'
                        : '${_who(scope, m['from_id'])} → ${_who(scope, m['to_id'])}',
                  ),
                  if (m['reason'] != null) Text(m['reason']),
                  if (m['work_code'] != null)
                    Text('Работа · ${m['work_code']}'),
                  if ((m['file_ids'] as List?)?.isNotEmpty == true)
                    _actionsRow([
                      for (final file in files.where(
                        (f) => m['file_ids'].contains(f['id']),
                      ))
                        _button(
                          file['id'] == m['before_file_id']
                              ? 'Фото до'
                              : file['id'] == m['after_file_id']
                              ? 'Фото после'
                              : 'Приложение №${file['id']}',
                          CupertinoIcons.arrow_down_doc,
                          downloading != null ? null : () => _download(file),
                        ),
                    ]),
                  if (m['kind'] == 'install' &&
                      m['house_id'] != null &&
                      scope.can('advance.records'))
                    _button(
                      'Акт работ по дому',
                      CupertinoIcons.doc_text,
                      () => Navigator.pushNamed(
                        context,
                        '/finance/advances/${scope.purchase!['id']}',
                        arguments: {
                          'section': 'records',
                          'house_id': m['house_id'],
                          'work_id': m['work_id'],
                          'incident_id': m['incident_id'],
                        },
                      ),
                    ),
                ]),
              ),
          ],
        ),
      if (fileError != null) _hint(context, fileError!, error: true),
    ]);
  }
}
