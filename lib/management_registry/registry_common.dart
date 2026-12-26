part of 'management_registry_screen.dart';

const _bases = registryBasisLabels;
const _states = {
  'confirmed': 'Подтверждено',
  'conflict': 'На проверке',
  'unknown': 'Нет подтверждения',
  'expiring': 'Срок заканчивается',
};
const _houseStates = {
  ..._states,
  'future': 'Запланировано управление',
  'expired': 'Срок прошёл',
};
const _companyStates = {
  'archived': 'Архив УО',
  'word_only': 'Только в Word',
  'excel_only': 'Только в Excel',
  'no_houses': 'Нет действующих домов',
  'with_houses': 'Есть действующие дома',
  'licensed': 'Есть действующая лицензия',
  'confirmed': 'Управление подтверждено',
  'conflict': 'На проверке',
  'expiring': 'Срок заканчивается',
};
const _sortNames = {
  'address': 'По адресу',
  'start': 'По началу управления',
  'end': 'По окончанию срока',
};
const _stages = {
  'queued': 'В очереди',
  'processing': 'Обработка',
  'cancelled': 'Загрузка отменена',
  'addresses': 'Сверка адресов',
  'review': 'Предпросмотр',
  'published': 'Опубликовано',
  'reverted': 'Отменено',
  'failed': 'Ошибка',
  'duplicate': 'Повтор',
  'stale': 'Нужна повторная проверка',
  'unchanged': 'Без изменений',
};
String _source(dynamic value) => switch (value) {
  'gji' => 'ГЖИ · лицензии',
  'docx' => 'ГЖИ · организации',
  'admin' => 'Администрация',
  'manual' => 'Вручную',
  'revert' => 'Отмена выпуска',
  'merge' => 'Объединение УО',
  'house_merge' => 'Объединение дублей домов',
  'archive' => 'Архивирование УО',
  _ => _text(value),
};
String _text(dynamic value, [String fallback = '']) =>
    value == null || value.toString().trim().isEmpty
    ? fallback
    : value.toString().trim();
int? _integer(dynamic value) => int.tryParse('$value');
RegistryData _map(dynamic value) => value is RegistryData
    ? value
    : value is Map
    ? Map<String, dynamic>.from(value)
    : {};
List<RegistryData> _items(dynamic value) =>
    value is List ? value.whereType<Map>().map(_map).toList() : [];
String _iso(DateTime value) => value.toIso8601String().substring(0, 10);
String _today() => _iso(DateTime.now().toUtc().add(const Duration(hours: 3)));
String _date(dynamic value, {bool end = false}) {
  final parsed = DateTime.tryParse(_text(value));
  if (parsed == null) return _text(value);
  final day = DateTime.utc(
    parsed.year,
    parsed.month,
    parsed.day - (end ? 1 : 0),
  );
  return _iso(day).split('-').reversed.join('.');
}

String? _exclusive(String? inclusive) {
  if (inclusive == null) return null;
  final d = DateTime.parse(inclusive);
  return _iso(DateTime.utc(d.year, d.month, d.day + 1));
}

// Both dates are exclusive. A temporary order's stated term may have
// expired while the assignment is still active until an explicit act.
String? _documentEnd(RegistryData? row) {
  if (row == null) return null;
  return row['auto_renew'] == true
      ? row['contract_end'] ?? row['end']
      : row['end'];
}

String? _effectiveEnd(RegistryData row) =>
    row['auto_renew'] == true ? null : row['end'];

String registryTemporaryTerm(RegistryData row) {
  if (row['auto_renew'] != true) return '';
  final until = _documentEnd(row);
  return [
    if (until != null)
      'Срок по постановлению — до ${_date(until, end: true)} включительно.',
    row['prolonged'] == true
        ? 'Управление пролонгировано до явного прекращения.'
        : 'Управление действует до явного прекращения.',
  ].join(' ');
}

String _period(RegistryData row) => [
  [
    if (_text(row['start']).isNotEmpty) 'с ${_date(row['start'])}',
    if (_effectiveEnd(row) case final end?) 'по ${_date(end, end: true)}',
  ].join(' '),
  registryTemporaryTerm(row),
].where((s) => s.isNotEmpty).join(' · ');
String _doc(RegistryData row) => [
  if (_text(row['number']).isNotEmpty) '№ ${row['number']}',
  if (_text(row['document_date']).isNotEmpty)
    'от ${_date(row['document_date'])}',
].join(' ');
String _basis(RegistryData row) => row['status'] == 'basis_review'
    ? 'Основание уточняется'
    : _bases[row['basis']] ?? _states[row['status']] ?? 'Не подтверждено';
String _name(RegistryData row) => row['status'] == 'conflict'
    ? 'Требуется проверка'
    : _text(row['company_name'], 'УО не подтверждена');
String _line(RegistryData row) => [
  _name(row),
  if (row['basis'] != null) _basis(row),
  _doc(row),
  _period(row),
].where((s) => s.isNotEmpty).join(' · ');
Color _color(BuildContext context, RegistryData h) => h['status'] == 'conflict'
    ? AppTheme.orange(context)
    : switch (h['basis']) {
        'license_registry' =>
          Theme.of(context).brightness == Brightness.dark
              ? Colors.tealAccent
              : Colors.teal.shade800,
        'competition' =>
          Theme.of(context).brightness == Brightness.dark
              ? Colors.deepPurple.shade200
              : Colors.deepPurple.shade700,
        _ => AppTheme.accent(context),
      };
TextStyle _muted(BuildContext context) => TextStyle(
  color: Theme.of(context).colorScheme.onSurfaceVariant,
  fontSize: 12.5,
  height: 1.45,
);
const _strong = TextStyle(
  fontSize: 15,
  fontWeight: FontWeight.w600,
  height: 1.3,
);
const _gap = SizedBox(height: 10);
Widget _busy() => const Center(
  child: Padding(
    padding: EdgeInsets.all(18),
    child: CircularProgressIndicator.adaptive(),
  ),
);
Widget _empty(
  String title,
  String message, {
  Widget? action,
  IconData icon = Icons.inbox_outlined,
}) => Center(
  child: SingleChildScrollView(
    child: IosEmptyState(
      icon: icon,
      title: title,
      subtitle: message,
      action: action,
    ),
  ),
);
String _message(Object e) {
  final status = e is DioException ? e.response?.statusCode : null;
  if (status == 403) {
    final detail = humanizeError(e);
    if (RegExp('[А-Яа-я]').hasMatch(detail)) return detail;
    return 'Доступ к операции отозван или ограничен. Обновите права.';
  }
  if (status == 409) {
    final detail = humanizeError(e);
    if (RegExp('[А-Яа-я]').hasMatch(detail)) return detail;
    return 'Данные изменились. Обновите реестр и повторно проверьте решение.';
  }
  if (status == 413) return 'Файл превышает допустимый размер.';
  return humanizeError(e);
}

Widget _error(Object e, VoidCallback retry) => _empty(
  'Не удалось получить данные',
  _message(e),
  icon: Icons.cloud_off_rounded,
  action: OutlinedButton(onPressed: retry, child: const Text('Повторить')),
);
void _toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Color _accentText(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xff83c5ff)
    : const Color(0xff0656ad);

Widget _badge(String text, Color color) => Builder(
  builder: (context) {
    final theme = Theme.of(context);
    final background = Color.alphaBlend(
      color.withAlpha(23),
      theme.colorScheme.surface,
    );
    final target = theme.brightness == Brightness.dark
        ? Colors.white
        : Colors.black;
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
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          text,
          style: TextStyle(
            color: ink,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  },
);
Widget _info(
  BuildContext context,
  String text, {
  bool warning = false,
  IconData? icon,
}) {
  final color = warning ? AppTheme.orange(context) : AppTheme.accent(context);
  return Container(
    width: double.infinity,
    margin: const EdgeInsets.symmetric(vertical: 6),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withAlpha(20),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon ?? (warning ? Icons.warning_amber_rounded : Icons.info_outline),
          color: color,
          size: 19,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: const TextStyle(height: 1.45, fontSize: 13)),
        ),
      ],
    ),
  );
}

Widget _panel(String title, List<Widget> children, {Widget? action}) =>
    IosGlassCard(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ?action,
            ],
          ),
          _gap,
          ...children,
        ],
      ),
    );
Widget _values(BuildContext context, Map<String, dynamic> fields) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    for (final e in fields.entries)
      if (_text(e.value).isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 4, child: Text(e.key, style: _muted(context))),
              const SizedBox(width: 8),
              Expanded(
                flex: 7,
                child: SelectableText(
                  _text(e.value),
                  style: const TextStyle(fontSize: 13.5, height: 1.4),
                ),
              ),
            ],
          ),
        ),
  ],
);
Widget _page(BuildContext context, List<Widget> children) => ListView(
  padding: EdgeInsets.symmetric(
    horizontal: MediaQuery.sizeOf(context).width < 940 ? 12 : 2,
    vertical: 4,
  ),
  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
  children: children,
);
void _open(
  BuildContext context, {
  String? territory,
  int? companyId,
  int? houseId,
  int? importId,
  int? issueId,
  String? asOf,
  String? knownAt,
}) {
  final owner = territory == null
      ? null
      : ProviderScope.containerOf(
          context,
          listen: false,
        ).read(registryServiceProvider);
  Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => ManagementRegistryScreen._detail(
        territory: territory,
        territoryOwner: owner,
        companyId: companyId,
        houseId: houseId,
        importId: importId,
        issueId: issueId,
        asOf: asOf,
        knownAt: knownAt,
      ),
    ),
  );
}

class _Load extends ConsumerWidget {
  const _Load({required this.request, required this.builder});
  final RegistryRequest request;
  final Widget Function(RegistryData) builder;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final directory =
        request.route == '/houses' || request.route == '/organizations';
    final provider = registryPageProvider(
      directory
          ? (
              route: request.route,
              parameters: request.parameters,
              owner: ref.watch(registryServiceProvider),
            )
          : request,
    );
    return ref
        .watch(provider)
        .when(
          loading: _busy,
          error: (e, _) => _error(e, () => ref.invalidate(provider)),
          data: builder,
        );
  }
}

class _Pager extends StatelessWidget {
  const _Pager({
    required this.total,
    required this.offset,
    required this.limit,
    required this.onPage,
    this.label,
  });
  final int total, offset, limit;
  final ValueChanged<int> onPage;
  final String? label;

  Future<void> _jump(BuildContext context) async {
    final pages = (total + limit - 1) ~/ limit;
    final form = GlobalKey<FormState>();
    var entry = '';
    final result = await _dialog<int>(
      context,
      Builder(
        builder: (ctx) {
          void go() {
            if (form.currentState!.validate()) {
              Navigator.pop(ctx, int.parse(entry.trim()));
            }
          }

          return AlertDialog(
            title: const Text('Перейти на страницу'),
            content: SingleChildScrollView(
              child: Form(
                key: form,
                child: TextFormField(
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Номер страницы',
                    helperText:
                        'Сейчас открыта ${offset ~/ limit + 1} из $pages',
                  ),
                  keyboardType: TextInputType.number,
                  onChanged: (v) => entry = v,
                  onFieldSubmitted: (_) => go(),
                  validator: (v) {
                    final n = int.tryParse(v?.trim() ?? '', radix: 10);
                    return n == null || n < 1 || n > pages
                        ? 'Введите число от 1 до $pages'
                        : null;
                  },
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Отмена'),
              ),
              FilledButton(onPressed: go, child: const Text('Перейти')),
            ],
          );
        },
      ),
    );
    if (result != null && context.mounted) onPage((result - 1) * limit);
  }

  @override
  Widget build(BuildContext context) {
    final last = offset + limit > total ? total : offset + limit;
    final range = total > 0 ? '${offset + 1}–$last из $total' : 'Нет записей';
    final canJump = label != null && total > 2 * limit;
    if (label != null && offset == 0 && last == total) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text('$label · $total', style: _muted(context)),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.only(left: canJump ? 4 : 14, right: 6),
      child: Row(
        children: [
          Expanded(
            child: canJump
                ? Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Tooltip(
                      message: 'Перейти на страницу',
                      child: TextButton.icon(
                        onPressed: () => _jump(context),
                        label: Text(
                          range,
                          style: _muted(
                            context,
                          ).copyWith(color: _accentText(context)),
                        ),
                        icon: const Icon(Icons.expand_more_rounded, size: 18),
                        iconAlignment: IconAlignment.end,
                      ),
                    ),
                  )
                : Text(range, style: _muted(context)),
          ),
          IconButton(
            onPressed: offset > 0 ? () => onPage(offset - limit) : null,
            tooltip: 'Назад на страницу',
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          IconButton(
            onPressed: last < total ? () => onPage(offset + limit) : null,
            tooltip: 'Вперёд на страницу',
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

Future<String?> _chooseDate(BuildContext context, String? current) async {
  final date = await showDatePicker(
    context: context,
    initialDate: DateTime.tryParse(current ?? _today()),
    firstDate: DateTime(1800),
    lastDate: DateTime(2200),
  );
  return date == null ? null : _iso(date);
}

Widget _day(
  BuildContext context,
  String label,
  String? value,
  ValueChanged<String?> changed, {
  bool clear = false,
}) {
  return Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () async {
              final date = await _chooseDate(context, value);
              if (context.mounted && date != null) changed(date);
            },
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            ),
            child: Row(
              children: [
                const Icon(Icons.calendar_today_outlined, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    [label, if (value != null) _date(value)].join(' · '),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (clear && value != null)
          IconButton(
            icon: const Icon(Icons.clear),
            onPressed: () => changed(null),
            tooltip: 'Убрать дату',
          ),
      ],
    ),
  );
}

Widget _field(
  TextEditingController controller,
  String label, {
  bool required = true,
  int lines = 1,
  String? hint,
  bool enabled = true,
  int? max,
}) => Padding(
  padding: const EdgeInsets.only(top: 12),
  child: TextFormField(
    enabled: enabled,
    controller: controller,
    minLines: lines,
    maxLines: lines > 1 ? 6 : 1,
    maxLength: max,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      border: const OutlineInputBorder(),
      alignLabelWithHint: true,
    ),
    validator: (v) => required && _text(v).isEmpty ? 'Заполните поле' : null,
  ),
);
Widget _dropdown(
  String label,
  String value,
  Map<String, String> items,
  ValueChanged<String> action, {
  Set<String>? allowed,
  bool multiline = false,
}) => Padding(
  padding: const EdgeInsets.only(top: 12),
  child: DropdownButtonFormField<String>(
    key: ValueKey((label, value)),
    initialValue: value,
    isExpanded: true,
    isDense: !multiline,
    itemHeight: multiline ? null : kMinInteractiveDimension,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    items: [
      for (final e in items.entries)
        DropdownMenuItem(
          value: e.key,
          enabled: allowed == null || allowed.contains(e.key),
          child: Text(
            e.value,
            maxLines: multiline ? 3 : 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
    onChanged: (v) {
      if (v != null) action(v);
    },
  ),
);
Future<bool> _confirm(
  BuildContext context,
  String title,
  Widget details, {
  String accept = 'Подтвердить',
}) async =>
    await _dialog<bool>(
      context,
      Builder(
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: SizedBox(width: 460, child: details),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Назад'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(accept),
            ),
          ],
        ),
      ),
    ) ??
    false;

// All operator dialogs must stay bound to the identity that opened them.
Future<T?> _dialog<T>(BuildContext context, Widget child) {
  final scope = ProviderScope.containerOf(context, listen: false);
  final service = scope.read(registryServiceProvider);
  final grant = scope.read(registryAccessProvider).value;
  return showDialog<T>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => Consumer(
      builder: (context, ref, _) {
        final access = ref.watch(registryAccessProvider);
        if (ref.watch(isOfflineProvider) ||
            !ref
                .watch(permissionStateProvider)
                .hasPermission(PermissionKey.managementCompanyRead) ||
            ref.watch(registryServiceProvider) != service ||
            access.hasError ||
            grant?.sameGrant(access.value) != true) {
          return AlertDialog(
            title: const Text('Сеанс изменён'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Закрыть'),
              ),
            ],
          );
        }
        return child;
      },
    ),
  );
}

Widget _formDialog(
  BuildContext context,
  String title,
  Widget body,
  String submit,
  VoidCallback? send, {
  String? error,
  bool waiting = false,
}) {
  return PopScope(
    canPop: !waiting,
    child: AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
      title: Text(
        title,
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 490,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              body,
              if (error != null) _info(context, error, warning: true),
              if (waiting) ...[_gap, const LinearProgressIndicator()],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: waiting ? null : () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(onPressed: waiting ? null : send, child: Text(submit)),
      ],
    ),
  );
}
