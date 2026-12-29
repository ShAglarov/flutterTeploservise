import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/permission_service.dart';
import 'destinations.dart';
import 'finance_api.dart';
import 'finance_sync.dart';

typedef _Draft = Map<String, dynamic>;

/// Only the owner of the queue may issue a command. Opening this screen,
/// resuming the app and regaining connectivity never send anything.
class FinanceQueue extends ConsumerWidget {
  const FinanceQueue({
    super.key,
    required this.api,
    required this.load,
    required this.submit,
    required this.discard,
  });

  final FinanceApi api;
  final Future<List<Map<String, dynamic>>> Function() load;
  final Future<void> Function(String key) submit;
  final Future<void> Function(String key) discard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = financeSyncFor(api);
    const denied = Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('Сеанс или права изменились. Откройте раздел заново.'),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(fit: BoxFit.scaleDown, child: Text('Черновики')),
      ),
      body: SafeArea(
        child: !identical(ref.watch(financeApiProvider), api) || sync == null
            ? denied
            : ListenableBuilder(
                listenable: sync,
                builder: (_, _) => sync.denied
                    ? denied
                    : _Review(
                        key: ObjectKey(sync),
                        queue: this,
                        sync: sync,
                        count: sync.pending,
                      ),
              ),
      ),
    );
  }
}

class _Review extends ConsumerStatefulWidget {
  const _Review({
    super.key,
    required this.queue,
    required this.sync,
    required this.count,
  });

  final FinanceQueue queue;
  final FinanceSync sync;
  final int count;

  @override
  ConsumerState<_Review> createState() => _ReviewState();
}

const _unknown =
    'Результат неизвестен. Проверьте журнал и остатки. Не передавайте деньги повторно.';

class _ReviewState extends ConsumerState<_Review> {
  late Future<List<_Draft>> _rows = Future.sync(widget.queue.load);
  bool _busy = false;
  String? _notice;

  bool get _active =>
      mounted &&
      identical(ref.read(financeApiProvider), widget.queue.api) &&
      !widget.sync.denied;

  @override
  void didUpdateWidget(_Review oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_busy && oldWidget.count != widget.count) {
      _rows = Future.sync(widget.queue.load);
    }
  }

  void _reload([String? notice]) {
    if (!_active) return;
    setState(() {
      _notice = notice;
      _rows = Future.sync(widget.queue.load);
    });
  }

  bool _canSend(_Draft row) =>
      !widget.sync.offline &&
      row['status'] == 'draft' &&
      row['canSubmit'] == true;

  Future<void> _act(_Draft row, {required bool send}) async {
    if (_busy || !_active || row['status'] == 'sending') return;
    if (send && !_canSend(row)) return;
    final key = row['key'];
    if (key is! String || key.isEmpty) return;
    setState(() => _busy = true);
    String? notice;
    bool closed = false;
    bool started = false;
    try {
      final original = jsonEncode(row);
      final api = widget.queue.api;
      final sync = widget.sync;
      final agreed = await showDialog<bool>(
        context: context,
        builder: (context) {
          void finish(bool accept) {
            if (closed) return;
            closed = true;
            Navigator.pop(context, accept);
          }

          return Consumer(
            builder: (_, ref, _) {
              final same = identical(ref.watch(financeApiProvider), api);
              return ListenableBuilder(
                listenable: sync,
                builder: (_, _) {
                  final valid =
                      same && !sync.denied && (!send || !sync.offline);
                  return AlertDialog(
                    scrollable: true,
                    title: Text(
                      send ? 'Отправить операцию?' : 'Удалить черновик?',
                    ),
                    content: Text(
                      !valid
                          ? 'Условия изменились. Вернитесь к списку.'
                          : [
                              _title(row),
                              ..._details(row),
                              '',
                              if (send)
                                'Проверьте реквизиты. Операция будет отправлена на сервер.'
                              else
                                'Исчезнет только запись на этом устройстве. Удаление не отменит операцию на сервере.',
                              if (!send && row['status'] == 'unknown') _unknown,
                            ].join('\n'),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => finish(false),
                        child: const Text('Отмена'),
                      ),
                      if (valid)
                        FilledButton(
                          onPressed: () => finish(true),
                          child: Text(
                            send
                                ? 'Подтвердить отправку'
                                : 'Подтвердить удаление',
                          ),
                        ),
                    ],
                  );
                },
              );
            },
          );
        },
      );
      if (agreed != true || !_active) return;
      // A background sync or another screen may have changed the entry while
      // confirmation was visible. Never substitute a newer command by key.
      final current = (await widget.queue.load()).where((e) => e['key'] == key);
      if (!_active) return;
      if (current.length != 1 ||
          jsonEncode(current.single) != original ||
          (send && !_canSend(current.single))) {
        notice = 'Данные изменились. Проверьте запись заново.';
        return;
      }
      started = true;
      if (send) {
        await widget.queue.submit(key);
        notice = 'Операция отправлена.';
      } else {
        await widget.queue.discard(key);
        notice = 'Черновик удалён с устройства.';
      }
    } catch (_) {
      notice = !started
          ? 'Не удалось проверить запись. Обновите список.'
          : send
          ? _unknown
          : 'Не удалось удалить черновик. Обновите список.';
    } finally {
      _busy = false;
      _reload(notice);
    }
  }

  Future<void> _open(String area) async {
    if (_busy || !_active) return;
    final target = _destination(area);
    if (target == null ||
        !target.$1.allowed(ref.read(permissionStateProvider))) {
      return;
    }
    setState(() => _busy = true);
    try {
      await Navigator.of(context).pushNamed('/finance/${target.$2}');
    } finally {
      _busy = false;
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final rights = ref.watch(permissionStateProvider);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: FutureBuilder<List<_Draft>>(
          future: _rows,
          builder: (_, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final rows = snapshot.data ?? const [];
            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: rows.length + 1,
              itemBuilder: (_, index) {
                if (index > 0) return _card(rows[index - 1], rights);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_notice != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _notice!,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    if (snapshot.hasError)
                      const Text('Не удалось прочитать черновики.')
                    else if (rows.isEmpty)
                      const Text('На этом устройстве нет черновиков.')
                    else ...[
                      if (widget.sync.offline)
                        const Text('Без сети. Отправка недоступна.'),
                      const Text(
                        'Автоматической отправки нет. Проверьте каждую запись.',
                      ),
                    ],
                    TextButton(
                      onPressed: _busy ? null : () => _reload(),
                      child: const Text('Обновить список'),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _card(_Draft row, PermissionSnapshot rights) {
    final send = _canSend(row);
    final sending = row['status'] == 'sending';
    final area = row['area'];
    final destination = _destination(area);
    final theme = Theme.of(context);
    final advice = switch (row['status']) {
      'unknown' => _unknown,
      'sending' => 'Идёт отправка. Дождитесь результата и проверьте журнал.',
      'conflict' =>
        'Данные изменились. Проверьте исходную запись и при необходимости заполните форму заново.',
      'draft' when send => 'Черновик готов к проверке.',
      'draft' when row['canSubmit'] == true =>
        'Черновик. Отправить можно после подключения к сети.',
      _ =>
        'Проверьте исходную запись и при необходимости заполните форму заново.',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_title(row), style: theme.textTheme.titleMedium),
            Text(_time(row['time']), style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            for (final line in _details(row)) Text(line),
            const SizedBox(height: 8),
            Text(
              advice,
              style: row['status'] == 'unknown'
                  ? TextStyle(color: theme.colorScheme.error)
                  : null,
            ),
            Wrap(
              spacing: 8,
              children: [
                if (send)
                  FilledButton(
                    onPressed: _busy ? null : () => _act(row, send: true),
                    child: const Text('Отправить'),
                  )
                else if (area is String &&
                    destination != null &&
                    destination.$1.allowed(rights))
                  OutlinedButton(
                    onPressed: _busy ? null : () => _open(area),
                    child: Text('Открыть «${destination.$3}»'),
                  ),
                if (!sending)
                  TextButton(
                    onPressed: _busy ? null : () => _act(row, send: false),
                    child: const Text('Удалить'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// Never turn a URL or an ID from the saved payload into a navigation route.
(MoneyPage, String, String)? _destination(dynamic area) => switch (area) {
  'journal' => (MoneyPage.journal, 'journal', 'Журнал'),
  'bank' => (MoneyPage.bank, 'bank', 'Банк и сверка'),
  'receipts' || 'shifts' => (MoneyPage.shifts, 'shifts', 'Смены и выдачи'),
  'purchases' => (MoneyPage.purchases, 'purchases', 'Закупки'),
  'payroll' => (MoneyPage.payroll, 'payroll', 'Сотрудники'),
  'annual' => (MoneyPage.reports, 'annual', 'Годовой отчёт'),
  'activity' => (
    MoneyPage.reports,
    'activity',
    'Финансово-хозяйственная деятельность',
  ),
  'building-year' => (MoneyPage.reports, 'building-year', 'Отчёт по дому'),
  'reports' => (MoneyPage.reports, 'reports', 'Отчёты'),
  'settings' => (MoneyPage.settings, 'settings', 'Настройки учёта'),
  'policy' => (MoneyPage.settings, 'policy', 'Правила учёта'),
  'tasks' => (MoneyPage.tasks, 'tasks', 'Задачи'),
  'accounts' => (MoneyPage.accounts, 'accounts', 'Кассы и счета'),
  'periods' => (MoneyPage.periods, 'periods', 'Закрытие периода'),
  _ => null,
};

String _time(dynamic raw) {
  final date = raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
  if (date == null) return 'Дата сохранения неизвестна';
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(date.day)}.${two(date.month)}.${date.year} · ${two(date.hour)}:${two(date.minute)}';
}

// Whitelist display fields. File locations, opaque identifiers, authorization
// data, technical keys and raw server errors do not belong on this screen.
final _unsafe = RegExp(
  r'[/\\_=@\x00-\x1f\u202a-\u202e\u2066-\u2069]|[a-z0-9-]{20,}|bearer|token|password|secret|токен|пароль',
  caseSensitive: false,
);
String? _text(dynamic value) {
  if (value is! String) return null;
  final text = value.trim();
  if (text.isEmpty || text.length > 500 || _unsafe.hasMatch(text)) return null;
  return text;
}

String _title(_Draft row) => _text(row['label']) ?? 'Финансовая операция';

const _money = {
  'amount_cents': 'Сумма',
  'price_cents': 'Цена',
  'gross_cents': 'Начислено',
  'net_cents': 'К выплате',
  'first_cents': 'Первая выплата',
  'fee_cents': 'Комиссия',
  'limit_cents': 'Лимит',
  'opening_cents': 'Начальный остаток',
  'closing_cents': 'Конечный остаток',
  'counted_cents': 'Пересчитано',
  'income_cents': 'Доход',
  'expense_cents': 'Расход',
};

const _numbers = {
  'account_id': 'Счёт',
  'source_id': 'Со счёта',
  'destination_id': 'На счёт',
  'user_id': 'Сотрудник',
  'sender_id': 'Передал',
  'recipient_id': 'Получатель',
  'control_id': 'Ответственный за контроль',
  'buyer_id': 'Исполнитель',
  'contract_id': 'Договор',
  'incident_id': 'Инцидент',
  'house_id': 'Дом',
  'entry_id': 'Операция',
};

const _labels = {
  'name': 'Название',
  'model': 'Модель',
  'object_name': 'Объект',
  'account_name': 'Счёт',
  'employee_name': 'Сотрудник',
  'category': 'Статья',
  'occurred_on': 'Дата',
  'occurred_time': 'Время',
  'time': 'Время',
  'needed_on': 'Нужно к',
  'deadline': 'Срок',
  'effective_on': 'Действует с',
  'starts_on': 'Начало',
  'ends_on': 'Окончание',
  'period': 'Период',
  'service_period': 'Период услуги',
  'supplier': 'Поставщик',
  'counterparty': 'Контрагент',
  'recipient': 'Получатель',
  'recipient_name': 'Получатель',
  'sender_name': 'Отправитель',
  'cashier_name': 'Кассир',
  'number': 'Номер',
  'contract': 'Договор',
  'document_number': 'Номер документа',
  'act_number': 'Номер акта',
  'document': 'Документ',
  'reference': 'Подтверждение',
  'basis': 'Основание',
  'description': 'Назначение',
  'reason': 'Причина',
  'duplicate_reason': 'Почему повторно',
  'comment': 'Комментарий',
};

const _codes = {
  'income': 'Доход',
  'expense': 'Расход',
  'transfer': 'Перевод',
  'staff': 'Штат',
  'gph': 'ГПХ',
  'item': 'Товар',
  'discount': 'Скидка',
  'uk': 'УК',
  'rso': 'РСО',
  'unallocated': 'Без распределения',
  'simple': 'Упрощённая форма',
  'full': 'Полная форма',
};

Iterable<String> _fields(Map data) sync* {
  for (final key in ['kind', 'direction', 'mode']) {
    final code = _codes[data[key]];
    if (code != null) yield code;
  }
  for (final field in _money.entries) {
    final value = data[field.key];
    if (value is int) yield '${field.value} · ${formatMoney(value)}';
  }
  for (final field in _numbers.entries) {
    final value = data[field.key];
    if (value is int && value > 0) yield '${field.value} № $value';
  }
  for (final field in _labels.entries) {
    final value = _text(data[field.key]);
    if (value != null) yield '${field.value} · $value';
  }
  final milli = data['quantity_milli'];
  if (milli is int && milli > 0) {
    final part = (milli % 1000)
        .toString()
        .padLeft(3, '0')
        .replaceFirst(RegExp(r'0+$'), '');
    yield 'Количество · ${milli ~/ 1000}${part.isEmpty ? '' : ',$part'} ${_text(data['unit']) ?? ''}';
  }
  if (data['percent'] is int) yield 'Доля · ${data['percent']}%';
  if (data['in_transit'] == true) yield 'Перевод в пути';
  if (data['urgent'] == true) yield 'Срочная закупка';
}

// The estimate editor rounds each line before applying the discount sign.
// Its temporary amount_cents is deliberately absent in the saved request.
int? _estimate(List items) {
  final limit = BigInt.from(1000000000000);
  var sum = BigInt.zero;
  for (final item in items) {
    if (item is! Map) return null;
    final milli = item['quantity_milli'];
    final cents = item['price_cents'];
    if (milli is! int || milli <= 0 || cents is! int || cents <= 0) return null;
    final product = BigInt.from(milli) * BigInt.from(cents);
    final line = (product + BigInt.from(500)) ~/ BigInt.from(1000);
    if (line == BigInt.zero || line > limit) return null;
    sum += item['kind'] == 'discount' ? -line : line;
  }
  return sum > BigInt.zero && sum <= limit ? sum.toInt() : null;
}

Iterable<String> _details(_Draft row) sync* {
  final files = row['attachments'];
  if (files is int && files > 0) yield 'Вложений · $files';
  final data = row['data'];
  if (data is! Map) return;
  if (data['year'] is int) yield 'Год · ${data['year']}';
  final items = data['items'];
  if (row['area'] == 'purchases' && items is List) {
    final estimate = _estimate(items);
    if (estimate != null) yield 'Итого по смете · ${formatMoney(estimate)}';
  }
  yield* _fields(data);
  if (data['terms'] case final Map terms) yield* _fields(terms);
  for (final section in const {
    'items': 'Позиция',
    'rows': 'Строка',
    'allocations': 'Распределение',
    'prices': 'Цена позиции',
  }.entries) {
    final list = data[section.key];
    if (list is! List) continue;
    for (final (index, item) in list.indexed) {
      final label = '${section.value} № ${index + 1}';
      if (section.key == 'prices' && item is int) {
        yield '$label · ${formatMoney(item)}';
      } else if (item is Map) {
        yield [label, ..._fields(item)].join(' · ');
      }
    }
  }
  // Financial statements have their own units, distinct from ledger amounts.
  final amounts = data['amounts'];
  if (row['area'] == 'annual' && amounts is Map) {
    for (final line in amounts.entries) {
      final code = line.key;
      final values = line.value;
      if (code is! String ||
          !RegExp(r'^\d{4}$').hasMatch(code) ||
          values is! List) {
        continue;
      }
      final unit = const {'2900', '2910'}.contains(code)
          ? 'коп. на акцию'
          : 'тыс. руб.';
      yield 'Строка $code · ${values.map((v) => v is int ? v.toString() : '—').join(' / ')} $unit';
    }
  }
}
