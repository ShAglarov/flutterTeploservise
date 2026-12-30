import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/offline_identity.dart';
import '../finance_vault.dart';
import 'api.dart';
import 'form_status.dart';
import 'assist_links.dart';

enum _Mode {
  memo('Служебная записка', 'Подготовить записку'),
  letter('Проект письма', 'Подготовить письмо'),
  similar('Похожие заявки', 'Найти похожие заявки'),
  variance('Сравнить со сметой', 'Сравнить суммы'),
  overdue('Просроченные отчёты', 'Показать остатки'),
  search('Поиск по заявкам', 'Найти заявки');

  const _Mode(this.label, this.action);
  final String label, action;
  bool get draft => this == memo || this == letter;
  bool get input => draft || this == search || this == similar;
}

class AssistSection extends ConsumerWidget {
  const AssistSection({super.key, required this.scope});
  final AdvanceScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = scope.contextData;
    final rights = (data['rights'] as List? ?? []).whereType<String>().toSet();
    final finder = canSearchAdvances(rights);
    final reviewer = rights.any(
      const {'advance.approve', 'advance.read', 'advance.account'}.contains,
    );
    final buyer = scope.can('advance.buy');
    final own = scope.purchase?['buyer_id'] == data['user_id'];
    final modes = [
      if (scope.purchase != null && (reviewer || buyer && own)) _Mode.variance,
      if (reviewer || buyer || scope.can('advance.create')) _Mode.memo,
      if (scope.can('advance.records')) _Mode.letter,
      if (finder) _Mode.similar,
      if (reviewer || buyer) _Mode.overdue,
      if (finder) _Mode.search,
    ];
    if (modes.isEmpty) return const SizedBox.shrink();
    final identity = ref.watch(offlineIdentityProvider);
    final owner = jsonEncode([
      'advance-assist',
      identity.folder,
      data['organization_id'],
      data['user_id'],
      rights.toList()..sort(),
      scope.purchase?['id'],
    ]);
    final persist =
        identity.org != null &&
        identity.user != null &&
        identity.org == data['organization_id'] &&
        identity.user == data['user_id'] &&
        identity.folder.isNotEmpty &&
        identity.folder != 'guest';
    return _Assistant(
      key: ValueKey(owner),
      scope: scope,
      modes: modes,
      vault: persist ? FinanceVault(scope: owner) : null,
    );
  }
}

class _Assistant extends StatefulWidget {
  const _Assistant({
    required super.key,
    required this.scope,
    required this.modes,
    required this.vault,
  });
  final AdvanceScope scope;
  final List<_Mode> modes;
  final FinanceVault? vault;
  @override
  State<_Assistant> createState() => _AssistantState();
}

class _AssistantState extends State<_Assistant> with AdvanceEditor<_Assistant> {
  @override
  bool get hasPendingInput =>
      busy || input.text.isNotEmpty || drafts.values.any((text) => text.isNotEmpty);

  late _Mode mode = widget.modes.first;
  final input = TextEditingController();
  final drafts = <_Mode, String>{};
  Timer? debounce;
  String? storage, error;
  bool busy = false;
  int revision = 0;
  Map<String, dynamic>? result;
  DateTimeRange? range;
  int offset = 0;
  AdvanceScope get scope => widget.scope;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void didUpdateWidget(_Assistant oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.scope, scope)) {
      _reset();
      if (!widget.modes.contains(mode)) _choose(widget.modes.first);
    }
  }

  void _reset() {
    revision++;
    busy = false;
    result = null;
    error = null;
    offset = 0;
  }

  // Persist only the operator's own words. No result, finance data or
  // pending request is ever replayed on reconnect.
  Future<void> _restore() async {
    final vault = widget.vault;
    if (vault == null || !mode.draft || drafts.containsKey(mode)) return;
    final target = mode;
    try {
      final draft = await vault.read(target.name);
      if (!mounted || drafts.containsKey(target) || draft?['text'] is! String) {
        return;
      }
      drafts[target] = draft!['text'];
      if (mode == target) {
        setState(() {
          input.text = drafts[target]!;
          storage = 'Черновик восстановлен';
        });
      }
    } catch (_) {
      if (mounted && mode == target) {
        setState(
          () => storage = 'Не удалось прочитать черновик на устройстве.',
        );
      }
    }
  }

  Future<void> _save() async {
    debounce?.cancel();
    debounce = null;
    final target = mode;
    final text = drafts[target];
    final vault = widget.vault;
    if (text == null || vault == null || !target.draft) return;
    String status;
    try {
      if (text.trim().isEmpty) {
        await vault.remove(target.name);
        status = 'Черновик удалён';
      } else {
        await vault.write(target.name, {'text': text});
        status = kIsWeb
            ? 'Черновик сохранён в этой вкладке'
            : 'Черновик сохранён на устройстве';
      }
    } catch (_) {
      status =
          'Не удалось сохранить на устройстве. Текст пока доступен только на этом экране.';
    }
    if (mounted && mode == target && drafts[target] == text) {
      setState(() => storage = status);
    }
  }

  void _edit(String text) {
    setState(() {
      _reset();
      drafts[mode] = text;
      storage = null;
    });
    if (mode.draft) {
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 400), _save);
    }
  }

  void _choose(_Mode value) {
    if (debounce != null) unawaited(_save());
    _reset();
    mode = value;
    input.text = drafts[value] ?? '';
    storage = null;
    _restore();
  }

  @override
  void dispose() {
    if (debounce != null) unawaited(_save());
    input.dispose();
    super.dispose();
  }

  String _day(DateTime date) => date.toIso8601String().substring(0, 10);

  Future<void> _period() async {
    final today = DateTime.tryParse('${scope.contextData['today']}');
    if (today == null) return;
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: today,
      initialDateRange: range,
      helpText: 'Сроки сдачи отчёта',
    );
    if (!mounted || selected == null) return;
    setState(() {
      range = selected;
      _reset();
    });
  }

  Future<void> _ask([int start = 0]) async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    final text = input.text.trim();
    final id = scope.purchase?['id'];
    if (mode.input && text.isEmpty && !(mode == _Mode.similar && id != null)) {
      setState(
        () => error = mode.draft
            ? 'Опишите задачу своими словами.'
            : 'Введите номер, цель или товар.',
      );
      return;
    }
    if (debounce != null) unawaited(_save());
    final rev = ++revision;
    setState(() {
      busy = true;
      error = null;
      result = null;
    });
    try {
      final answer = await scope.api.post('/assist/query', {
        'mode': mode.name,
        if (mode.input && text.isNotEmpty) 'text': text,
        if (id != null && mode != _Mode.search && mode != _Mode.overdue)
          'purchase_id': id,
        if (mode == _Mode.overdue && range != null) ...{
          'from_date': _day(range!.start),
          'to_date': _day(range!.end),
        },
        'limit': 10,
        'offset': start,
      });
      if (!mounted || revision != rev) return;
      if (answer is! Map<String, dynamic> ||
          answer['organization_id'] != scope.contextData['organization_id'] ||
          answer['text'] is! String ||
          answer['items'] is! List) {
        throw const FormatException();
      }
      setState(() {
        result = answer;
        offset = start;
      });
    } catch (e) {
      if (!mounted || revision != rev) return;
      final status = e is AdvanceException ? e.statusCode : null;
      setState(
        () => error = switch (status) {
          401 ||
          403 ||
          404 => 'Нет доступа. Проверьте организацию и обновите раздел.',
          422 =>
            'Уточните описание или период. Не указывайте пароли и реквизиты.',
          _ =>
            'Не удалось получить подсказку. Проверьте сеть и повторите запрос.',
        },
      );
    } finally {
      if (mounted && revision == rev) setState(() => busy = false);
    }
  }

  Future<void> _open(int id) async {
    try {
      await scope.open(id);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Заявка недоступна. Обновите раздел.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Pulse AI · Подотчёт', style: theme.textTheme.titleLarge),
        const SizedBox(height: 6),
        const Text(
          'Подсказки формируются внутри Pulse. Письма остаются черновиками. '
          'Проводки, подписи и отправка недоступны помощнику.',
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final item in widget.modes)
              ChoiceChip(
                label: Text(item.label),
                selected: mode == item,
                onSelected: (yes) {
                  if (yes) setState(() => _choose(item));
                },
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (mode.input) ...[
          TextField(
            key: ValueKey('assist-${mode.name}'),
            controller: input,
            minLines: mode.draft ? 3 : 1,
            maxLines: mode.draft ? 6 : 2,
            maxLength: 600,
            onChanged: _edit,
            decoration: InputDecoration(
              labelText: switch (mode) {
                _Mode.memo => 'Цель закупки',
                _Mode.letter => 'Суть обращения',
                _Mode.search => 'Номер, цель или товар',
                _ => 'Что нужно найти',
              },
              helperText: mode == _Mode.similar && scope.purchase != null
                  ? 'Оставьте поле пустым для сравнения по текущей заявке.'
                  : 'Без персональных данных, паролей и реквизитов',
              helperMaxLines: 5,
              border: const OutlineInputBorder(),
            ),
          ),
          if (mode.draft) ...[
            if (storage != null)
              Text(storage!, style: theme.textTheme.bodySmall),
            if (widget.vault == null)
              const Text('Черновик доступен только до закрытия экрана.'),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: input.text.isEmpty
                    ? null
                    : () {
                        input.clear();
                        _edit('');
                        unawaited(_save());
                      },
                child: const Text('Очистить черновик'),
              ),
            ),
          ],
        ],
        if (mode == _Mode.overdue) ...[
          const Text(
            'Только открытые остатки по просроченным отчётам. Отчёты на проверке исключены.',
          ),
          Wrap(
            children: [
              TextButton(
                onPressed: _period,
                child: Text(
                  range == null
                      ? 'Выбрать период по сроку сдачи'
                      : '${_day(range!.start)} — ${_day(range!.end)}',
                ),
              ),
              if (range != null)
                TextButton(
                  onPressed: () => setState(() {
                    range = null;
                    _reset();
                  }),
                  child: const Text('Все сроки'),
                ),
            ],
          ),
        ],
        if (mode == _Mode.variance)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'Сравним смету этой заявки с принятыми расходами по журналу.',
            ),
          ),
        FilledButton(
          onPressed: busy ? null : () => _ask(),
          child: Text(mode.action),
        ),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        if (data != null) ...[
          const Divider(height: 28),
          Text(
            '${data['organization']} · ${data['period']}',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          if (mode.draft) const Text('Проект для проверки'),
          SelectableText(data['text']),
          const SizedBox(height: 12),
          Text(
            'Источник — ${data['source']}',
            style: theme.textTheme.bodySmall,
          ),
          for (final row in (data['items'] as List).whereType<Map>())
            if (row['purchase_id'] is int && row['purchase_id'] > 0)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(row['title']),
                subtitle: Text(row['hint']),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(row['purchase_id']),
              ),
          Wrap(
            children: [
              if (offset > 0)
                TextButton(
                  onPressed: () => _ask(offset - 10),
                  child: const Text('Назад'),
                ),
              if (offset + 10 < (data['total'] ?? 0))
                TextButton(
                  onPressed: () => _ask(offset + 10),
                  child: const Text('Дальше'),
                ),
            ],
          ),
        ],
        if (mode.draft && (mode == _Mode.letter || scope.can('advance.create')))
          OutlinedButton(
            onPressed: () => Navigator.pushNamed(
              context,
              advancePath,
              arguments: {
                'section': mode == _Mode.memo ? 'purchases' : 'records',
                'purchase_id': ?scope.purchase?['id'],
              },
            ),
            child: Text(
              mode == _Mode.memo
                  ? 'Открыть заявку вручную'
                  : 'К документам организации',
            ),
          ),
      ],
    );
  }
}
