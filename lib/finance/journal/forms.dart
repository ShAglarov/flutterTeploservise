import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart' show PdfPreview;
import 'package:uuid/uuid.dart';

import '../../services/permission_service.dart';
import '../finance_api.dart';
import '../finance_guide.dart';
import '../finance_sync.dart';
import 'journal_ui.dart';
import 'screens.dart' show JournalScreen;

part 'accounts.dart';
part 'bank_requisites.dart';
part 'cash_balance.dart';

typedef _Row = Map<String, dynamic>;
typedef _Records = List<_Row>;

_Records _rows(dynamic value) => (value as List).cast<_Row>();
String _rubles(int cents) => formatMoney(cents).split('\u00a0₽').first;
String _day(String iso) => iso.split('T').first.split('-').reversed.join('.');
String _iso(DateTime date) => date.toIso8601String().substring(0, 10);

Map<int, String> _names(_Records rows) => {
  for (final row in rows)
    row['id'] as int: row['name'] as String? ?? '№ ${row['id']}',
};

Widget _bounded(Widget child) => Align(
  alignment: Alignment.topCenter,
  child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 720),
    child: child,
  ),
);

Widget _failure(Object error, VoidCallback retry) => Center(
  child: Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(financeError(error)),
        OutlinedButton(onPressed: retry, child: const Text('Обновить')),
      ],
    ),
  ),
);

const _sessionChanged = Scaffold(
  body: SafeArea(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BackButton(),
        Expanded(
          child: Center(
            child: Text('Сеанс или права изменились. Откройте раздел заново.'),
          ),
        ),
      ],
    ),
  ),
);

class _Intent {
  final String path;
  final _Row data;
  final List<String> summary;
  final bool patch;
  final MultipartFile? attachment;
  _Intent(
    this.path,
    this.data,
    this.summary, {
    this.patch = false,
    this.attachment,
  });

  // Поток multipart может быть прочитан лишь однажды. Повторный запрос
  // содержит те же байты и номер намерения, но создаёт новый поток.
  Object get payload => attachment == null
      ? data
      : FormData.fromMap({...data, 'file': attachment!.clone()});
}

/// Все подтверждения проходят через один экран. По неясному ответу разрешено
/// только проверить прежний номер на сервере.
abstract class _EditState<T extends ConsumerStatefulWidget>
    extends ConsumerState<T>
    with FinanceLiveState<T> {
  static const _invalidFields = 'Проверьте выделенные поля';
  final _form = GlobalKey<FormState>();
  final fields = <String, String>{};
  late final FinanceApi api = ref.read(financeApiProvider);
  late DateTime today;
  late Future<void> _loaded;
  _Intent? _pending;
  String? _error;
  bool _busy = false;
  bool _stored = false;
  bool _unknown = false;
  bool _bankConflict = false;
  bool _changed = false;
  bool _refreshing = false;
  bool _revoked = false;
  String? _refreshError;
  Completer<void>? _submission;
  late final _version = ref.read(permissionStateProvider).version;

  bool get sessionActive =>
      mounted &&
      !_revoked &&
      identical(api, ref.read(financeApiProvider)) &&
      ref.read(permissionStateProvider).version == _version &&
      permitted(ref.read(permissionStateProvider)) &&
      financeSyncFor(api)?.denied != true;

  // Правки счетов и периодов сохраняют версию, с которой начал пользователь.
  // Производные формы обновляют только справочники и состояние операций.
  Future<void> refreshLive() async {}
  String? get reviewIssue => null;
  List<String> reviewLines(_Intent intent) => intent.summary;

  Future<void> _onChanged() async {
    if (!sessionActive || _refreshing) return;
    setState(() => _changed = true);
    if (financeIsOffline(api)) return;
    final initial = _loaded;
    try {
      await initial;
    } catch (_) {
      if (sessionActive && identical(initial, _loaded)) {
        setState(() {
          _loaded = load();
        });
      }
      return;
    }
    final submission = _submission;
    if (submission != null) await submission.future;
    // После успешного POST экран уже закрывается, после отказа обновляем его.
    if (!sessionActive || _busy || financeIsOffline(api)) return;
    setState(() => _refreshing = true);
    try {
      await refreshLive();
      if (sessionActive) _refreshError = null;
    } catch (error) {
      if (!sessionActive) return;
      final status = error is DioException ? error.response?.statusCode : null;
      _revoked = status == 401 || status == 403 || status == 404;
      _refreshError = financeError(error);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Iterable<String> get readKeys => const ['/context'];

  bool _checkUnavailable(_Intent intent) =>
      financeIsOffline(api) ||
      financeSyncFor(
            api,
          )?.snapshotFor(['/journal/results/${intent.data['request_id']}']) !=
          null;

  bool _blocked(_Intent intent, {required bool checkOnly}) {
    if (_busy || _refreshing || _bankConflict) return true;
    if (checkOnly) return _checkUnavailable(intent);
    if (_onlineOnly && financeIsOffline(api)) return true;
    if (_unknown || reviewIssue != null) return true;
    if (!financeIsOffline(api) &&
        financeSyncFor(api)?.snapshotFor(readKeys) != null) {
      return true;
    }
    return financeIsOffline(api) &&
        (_unknown || intent.patch || intent.attachment != null);
  }

  String get title;
  bool get _onlineOnly => false;
  bool get _allowed => true;
  bool permitted(PermissionSnapshot access);
  Future<void> load();
  List<Widget> inputs();
  _Intent prepare();
  int result(_Row response) => response['id'] as int;
  String get confirmLabel => 'Подтвердить';

  @override
  void initState() {
    super.initState();
    _loaded = sessionActive ? load() : Future.value();
  }

  String value(String key) => fields[key]?.trim() ?? '';
  int cents(String key) => parseMoney(value(key))!;

  Widget field(
    String key,
    String label, {
    bool optional = false,
    int limit = 180,
    TextInputType? keyboard,
    String? hint,
    String? Function(String)? check,
  }) {
    final help = switch (key) {
      'amount' =>
        'Введите сумму в рублях без знака минус. Для копеек используйте запятую, например 1250,50.',
      'opening' =>
        'Сверьте сумму на начало выбранного дня с актом или выпиской. Если денег не было, введите 0. Не прибавляйте операции, уже внесённые в журнал.',
      'opening_document' =>
        'Укажите название, номер и дату акта или выписки, по которым можно проверить сумму.',
      'restricted' =>
        'Это часть остатка, которую нельзя расходовать. Не включайте сюда резервы. Если ограничений нет, введите 0.',
      'bank_account' =>
        'Скопируйте номер счёта из банковской выписки. Проверьте последние четыре цифры и название банка.',
      'document' =>
        'Укажите номер и дату документа, например «Акт № 42 от 12.03.2026». Если платёж уже есть в выписке, сначала проверьте его в сверке с банком.',
      'reason' =>
        'Объясните, почему нужна эта запись и кто её согласовал. Так другим сотрудникам будет проще проверить историю.',
      'description' =>
        'Коротко укажите, за что перечислены деньги. Эта запись поможет найти операцию в журнале.',
      'service_period' =>
        'Укажите месяц или даты оказания услуги. Дата движения денег указывается отдельно.',
      'incident_id' =>
        'Возьмите номер из карточки инцидента. Если операция с ним не связана, оставьте поле пустым.',
      _ => null,
    };
    return TextFormField(
      key: ValueKey(key),
      initialValue: fields[key],
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      onChanged: (v) => fields[key] = v,
      keyboardType: keyboard,
      maxLines: limit > 180 ? 3 : 1,
      decoration: InputDecoration(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        labelText: label,
        suffixIcon: help == null ? null : JournalHelp(label, help),
        hintText: switch (key) {
          'amount' || 'uk' || 'rso' || 'opening' || 'restricted' => '0,00',
          'occurred_time' => '14:30',
          'name' => 'Например, «Центральный офис»',
          'document' => 'Номер и дата',
          _ => null,
        },
        helperText: hint ?? (optional ? 'Необязательно' : null),
        helperMaxLines: 5,
        errorMaxLines: 4,
      ),
      validator: (raw) {
        final v = raw?.trim() ?? '';
        if (v.isEmpty) return optional ? null : 'Заполните поле';
        if (v.length > limit) return 'Не более $limit символов';
        return check?.call(v);
      },
    );
  }

  Widget money(
    String key,
    String label, {
    bool allowZero = false,
    int? maximum,
  }) => field(
    key,
    label,
    keyboard: const TextInputType.numberWithOptions(decimal: true),
    check: (v) {
      final amount = parseMoney(v);
      if (amount == null) return 'Введите рубли и до двух знаков копеек';
      if (!allowZero && amount == 0) return 'Сумма должна быть больше нуля';
      if (maximum != null && amount > maximum) {
        return 'Доступно не более ${formatMoney(maximum)}';
      }
      return null;
    },
  );

  Widget choice<V extends Object>(
    String label,
    V? selected,
    Map<V, String> choices,
    ValueChanged<V?> changed, {
    bool optional = false,
  }) {
    // Раскрываем список внутри формы, чтобы при смене сеанса не оставался
    // отдельный маршрут меню с именами сотрудников и названиями счетов.
    return FormField<V>(
      key: ValueKey((label, selected)),
      initialValue: selected,
      validator: (v) => v == null && optional || choices.containsKey(v)
          ? null
          : 'Сделайте выбор',
      builder: (state) => InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          errorText: state.errorText,
        ),
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 8),
          title: Text(
            choices[selected] ?? (optional ? 'Не выбрано' : 'Выберите'),
          ),
          children: [
            if (optional)
              ListTile(
                title: const Text('Не выбрано'),
                onTap: () => changed(null),
              ),
            if (choices.isEmpty) const ListTile(title: Text('Нет вариантов')),
            for (final item in choices.entries)
              ListTile(
                selected: selected == item.key,
                trailing: selected == item.key
                    ? const Icon(Icons.check_rounded)
                    : null,
                title: Text(item.value),
                onTap: () {
                  state.didChange(item.key);
                  changed(item.key);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget dateField(
    String key,
    String label, {
    DateTime? first,
    bool future = false,
    bool optional = false,
  }) {
    return OutlinedButton.icon(
      onPressed: () async {
        final lastDate = future ? DateTime(2100, 12, 31) : today;
        final firstDate = first ?? DateTime(1900);
        final current = DateTime.tryParse(value(key)) ?? today;
        final selected = await showDatePicker(
          context: context,
          firstDate: firstDate,
          lastDate: lastDate,
          initialDate: current.isBefore(firstDate) ? firstDate : current,
          currentDate: today,
        );
        if (!sessionActive || selected == null) return;
        setState(() => fields[key] = _iso(selected));
      },
      icon: const Icon(Icons.calendar_today_outlined),
      label: Text(
        '$label · ${value(key).isEmpty && optional ? 'не задан' : _day(value(key))}',
      ),
    );
  }

  void _review() {
    if (!sessionActive || _busy || _refreshing) return;
    if (_onlineOnly && financeIsOffline(api)) return;
    FocusScope.of(context).unfocus();
    if (!validateJournalFields(_form.currentState!)) {
      setState(() => _error = _invalidFields);
      return;
    }
    try {
      final intent = prepare();
      intent.data['request_id'] = const Uuid().v4();
      setState(() {
        _pending = intent;
        _error = null;
      });
    } on FormatException catch (error) {
      setState(() => _error = error.message);
    }
  }

  void _edit() => setState(() {
    _pending = null;
    _bankConflict = false;
    _error = null;
  });

  Future<void> _submit({bool checkOnly = false}) async {
    final intent = _pending;
    if (!sessionActive ||
        intent == null ||
        _blocked(intent, checkOnly: checkOnly)) {
      return;
    }
    final offline = financeIsOffline(api);
    _submission = Completer<void>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = checkOnly
          ? await api.getFresh('/journal/results/${intent.data['request_id']}')
          : intent.patch
          ? await api.patch(intent.path, intent.data)
          : await api.post(intent.path, intent.payload);
      if (!mounted || !sessionActive) return;
      // Отложенный черновик и снимок /results не подтверждают проводку.
      if (offline ||
          financeIsOffline(api) ||
          (checkOnly && _checkUnavailable(intent))) {
        setState(() {
          _busy = false;
          _unknown = true;
          _error =
              'Подтверждения сервера нет. Проверьте результат после подключения.';
        });
        return;
      }
      final id = result(response as _Row);
      if (id <= 0) throw const FormatException();
      Navigator.of(context).pop(id);
    } catch (error) {
      if (!sessionActive) return;
      if (error is FinanceOfflineException && !checkOnly) {
        setState(() {
          _busy = false;
          _error = error.message;
          if (error.saved) _stored = true;
        });
        return;
      }
      final status = error is DioException ? error.response?.statusCode : null;
      final data = error is DioException ? error.response?.data : null;
      final detail = data is Map ? data['detail'] : null;
      setState(() {
        _busy = false;
        _unknown =
            offline ||
            checkOnly ||
            status == null ||
            status >= 500 ||
            status == 408;
        final notFound =
            checkOnly && status == 404 && !_checkUnavailable(intent);
        _bankConflict =
            status == 409 &&
            detail is Map &&
            detail['code'] == 'bank_reference_exists';
        _error = notFound
            ? 'Пока нет подтверждения. Повторите проверку по исходному номеру.'
            : financeError(error);
      });
    } finally {
      _submission?.complete();
      _submission = null;
    }
  }

  Widget _scrollable(Widget content) => SingleChildScrollView(
    key: ValueKey(_pending != null),
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FinanceSyncBar(api: api, keys: readKeys),
        if (_changed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              liveRegion: true,
              child: const JournalNote(
                'Данные могли измениться. Проверьте их перед подтверждением. Введённые значения сохранены в форме.',
                icon: Icons.sync_rounded,
                warning: true,
              ),
            ),
          ),
        if (_refreshError != null) ...[
          Text(
            _refreshError!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          OutlinedButton(
            onPressed: _busy || _refreshing ? null : _onChanged,
            child: const Text('Повторить обновление'),
          ),
        ],
        content,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final currentApi = ref.watch(financeApiProvider);
    final access = ref.watch(permissionStateProvider);
    if (!identical(api, currentApi) ||
        !permitted(access) ||
        access.version != _version ||
        _revoked) {
      return _sessionChanged;
    }
    watchFinance(api, _onChanged);
    final sync = financeSyncFor(api);
    if (sync == null) return _page(access);
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        if (sync.denied) {
          _revoked = true;
          return Scaffold(
            appBar: AppBar(),
            body: SafeArea(
              child: SingleChildScrollView(child: FinanceSyncBar(api: api)),
            ),
          );
        }
        return _revoked ? _sessionChanged : _page(access);
      },
    );
  }

  Widget _page(PermissionSnapshot access) {
    final pending = _pending;
    final offline = financeIsOffline(api);
    final queueable =
        !_onlineOnly &&
        pending != null &&
        !pending.patch &&
        pending.attachment == null;
    final blocked = pending == null
        ? _busy || _refreshing || (_onlineOnly && offline)
        : _blocked(pending, checkOnly: _unknown);
    return PopScope<int>(
      canPop: !_busy && (pending == null || _unknown || _stored),
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !_busy && !_unknown) _edit();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SafeArea(
          child: FutureBuilder<void>(
            future: _loaded,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return _scrollable(
                  const Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return _scrollable(
                  _failure(
                    snapshot.error!,
                    () => setState(() {
                      _loaded = load();
                    }),
                  ),
                );
              }
              final content = pending == null
                  ? inputs()
                  : [
                      JournalHeading(
                        _stored
                            ? Icons.save_outlined
                            : _unknown
                            ? Icons.manage_search_rounded
                            : Icons.fact_check_outlined,
                        _stored
                            ? 'Черновик сохранён'
                            : _unknown
                            ? 'Нет подтверждения'
                            : 'Проверьте данные',
                        hint: _stored
                            ? 'Откройте очередь после подключения к сети.'
                            : _unknown
                            ? null
                            : 'Сверьте данные перед подтверждением.',
                      ),
                      if (reviewIssue != null)
                        Text(
                          reviewIssue!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final (index, line) in reviewLines(
                                pending,
                              ).indexed)
                                if (line.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      line,
                                      style: index == 0
                                          ? Theme.of(
                                              context,
                                            ).textTheme.titleMedium?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            )
                                          : null,
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                      if (!_unknown && !_stored && offline)
                        Text(
                          queueable
                              ? 'Без сети доступен только черновик. Для проведения потребуется проверка на сервере.'
                              : 'Для сохранения изменений подключитесь к серверу.',
                        ),
                      if (_unknown && _checkUnavailable(pending))
                        const Text(
                          'Результат можно проверить после подключения к серверу.',
                        ),
                      if (_bankConflict &&
                          access.hasPermission('finance.reconcile'))
                        OutlinedButton(
                          onPressed: () =>
                              Navigator.of(context).pushNamed('/finance/bank'),
                          child: const JournalLabel(
                            Icons.fact_check_outlined,
                            'Сопоставить с выпиской',
                          ),
                        ),
                      if (_unknown) ...[
                        const Text(
                          'Не передавайте деньги повторно. Номер запроса',
                        ),
                        SelectableText(pending.data['request_id']),
                      ],
                    ];
              return _bounded(
                Column(
                  children: [
                    Expanded(
                      child: _scrollable(
                        Form(
                          key: _form,
                          onChanged: () {
                            if (_error == _invalidFields) {
                              setState(() => _error = null);
                            }
                          },
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final item in content)
                                Padding(
                                  // При обновлении кассы строка остатка может
                                  // исчезнуть. Сохраняем поле вместе с фокусом
                                  // и выделением при смене его места в Column.
                                  key: item.key == null
                                      ? null
                                      : ValueKey(item.key),
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: item,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_busy || _refreshing) const LinearProgressIndicator(),
                    if (_allowed || pending != null)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.sizeOf(context).height * .40,
                        ),
                        child: SingleChildScrollView(
                          primary: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 10,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_error != null)
                                  Text(
                                    _error!,
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.error,
                                    ),
                                  ),
                                if (pending != null && !_unknown && !_stored)
                                  OutlinedButton(
                                    onPressed: _busy ? null : _edit,
                                    child: const JournalLabel(
                                      Icons.edit_outlined,
                                      'Изменить',
                                    ),
                                  ),
                                if (_stored)
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(),
                                    child: const JournalLabel(
                                      Icons.check_rounded,
                                      'Готово',
                                    ),
                                  )
                                else if (!_bankConflict)
                                  FilledButton(
                                    onPressed: blocked
                                        ? null
                                        : pending == null
                                        ? _review
                                        : () => _submit(checkOnly: _unknown),
                                    child: JournalLabel(
                                      pending == null
                                          ? Icons.fact_check_outlined
                                          : _unknown
                                          ? Icons.manage_search_rounded
                                          : offline && queueable
                                          ? Icons.save_outlined
                                          : Icons.check_rounded,
                                      pending == null
                                          ? 'Проверить'
                                          : _unknown
                                          ? 'Проверить результат'
                                          : offline && queueable
                                          ? 'Сохранить на проверку'
                                          : confirmLabel,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class JournalForm extends StatelessWidget {
  const JournalForm({
    super.key,
    required this.action,
    this.accountId,
    this.entry,
  });

  final String action;
  final int? accountId;
  final Map<String, dynamic>? entry;

  // Другое действие требует своих справочников и нового подтверждения.
  @override
  Widget build(BuildContext context) => _JournalEditor(
    key: ValueKey((action, accountId, entry?['id'])),
    form: this,
  );
}

class _JournalEditor extends ConsumerStatefulWidget {
  const _JournalEditor({required super.key, required this.form});
  final JournalForm form;

  @override
  ConsumerState<_JournalEditor> createState() => _JournalFormState();
}

class _JournalFormState extends _EditState<_JournalEditor> {
  static const _optionsPath = '/journal/options';
  static const _compactQuery = {'include_houses': false};
  static final _compactKey = financeReadKey(_optionsPath, query: _compactQuery);
  static const _waitForHouses =
      'Дождитесь загрузки домов или продолжите без дома.';
  static const _directions = {
    'uk': 'Управление домами',
    'rso': 'Ресурсоснабжение',
    'common': 'Общие',
    'unallocated': 'Требует распределения',
  };
  static const _titles = {
    'income': 'Прочее поступление',
    'expense': 'Прочий расход',
    'transfer': 'Свой перевод',
    'confirm': 'Зачислить перевод',
    'refund': 'Возврат',
    'reverse': 'Сторно',
  };
  static const _income = [
    'Прочие поступления',
    'Проценты банка',
    'Аренда',
    'Возмещение ущерба',
  ];
  static const _expense = [
    'Прочие расходы',
    'Банковская комиссия',
    'Налоги и сборы',
    'Аренда',
  ];

  _Records _accounts = [];
  Map<int, String> _staff = {}, _houses = {};
  bool _usingFullCopy = false;
  bool _withHouses = false;
  Future<void>? _openingHouses;
  String? _houseError;
  String _houseSearch = '';
  List<int> _matches = const [];
  _Row _entry = {};
  int? _source, _destination, _sender, _recipient, _house;
  final _sharedHouses = <int>{};
  bool _equal = false;
  bool _transit = false, _split = false, _both = true;
  String _direction = 'unallocated';
  late String _category = (_isIncome ? _income : _expense).first;

  String get _action => widget.form.action;
  bool get _isIncome => _action == 'income';
  bool get _isTransfer => _action == 'transfer';
  bool get _correct => _action == 'refund' || _action == 'reverse';
  bool get _linked => _correct || _action == 'confirm';

  @override
  String get title => _titles[_action]!;

  @override
  String get confirmLabel => _correct
      ? _action == 'refund'
            ? 'Провести возврат'
            : 'Сторнировать'
      : _action == 'confirm'
      ? 'Подтвердить зачисление'
      : 'Провести операцию';

  @override
  bool permitted(PermissionSnapshot access) =>
      access.hasPermission('finance.read') &&
      access.hasPermission(_correct ? 'finance.correct' : 'finance.post');

  @override
  Future<void> load() => _loadMoney(initial: true);

  @override
  Future<void> refreshLive() async {
    // Событие во время первой загрузки домов требует более свежего ответа.
    final opening = _openingHouses;
    if (opening != null) await opening;
    if (!sessionActive || financeIsOffline(api)) return;
    await _loadMoney(initial: false, houses: _withHouses);
  }

  @override
  Iterable<String> get readKeys => _linked
      ? [
          '/journal/entries/${widget.form.entry!['id']}',
          '/journal/accounts',
          '/context',
        ]
      : [_usingFullCopy ? _optionsPath : _compactKey];

  Future<(_Row, bool)> _loadOptions(bool houses) async {
    final query = houses ? null : _compactQuery;
    final offline = financeIsOffline(api);
    try {
      final options = await api.get(_optionsPath, query: query) as _Row;
      return (options, houses);
    } on FinanceOfflineException {
      // До обновления могла сохраниться только полная копия.
      if (houses || !offline || !sessionActive || !financeIsOffline(api)) {
        rethrow;
      }
      final options = await api.get(_optionsPath) as _Row;
      return (options, true);
    }
  }

  Future<void> _loadMoney({required bool initial, bool houses = false}) async {
    if (!sessionActive) return;
    if (_linked) {
      final linked = await Future.wait([
        api.get('/journal/entries/${widget.form.entry!['id']}'),
        api.get('/journal/accounts'),
        if (initial) api.get('/context'),
      ]);
      if (!sessionActive) return;
      if (initial) today = DateTime.parse(linked[2]['today']);
      _entry = linked[0] as _Row;
      _accounts = _rows(linked[1]);
    } else {
      final (options, full) = await _loadOptions(houses);
      if (!sessionActive) return;
      final directory = houses ? _names(_rows(options['houses'])) : null;
      today = DateTime.parse(options['today']);
      _both = options['both'] != false;
      _accounts = _rows(options['accounts'])
          .where(
            (a) =>
                a['active'] == true &&
                a['kind'] != 'transit' &&
                (_isTransfer || a['kind'] != 'advance') &&
                a['details']?['system'] != true &&
                a['opening_date'] != null,
          )
          .toList();
      _staff = _names(_rows(options['staff']));
      _usingFullCopy = full;
      if (directory != null) {
        _houses = directory;
        _withHouses = true;
        _filterHouses(_houseSearch);
      }
      if (!initial) return;
      if (_names(_accounts).containsKey(widget.form.accountId)) {
        _source = widget.form.accountId;
      } else if (_accounts.length == 1) {
        _source = _accounts.first['id'];
      }
    }
    if (initial) fields['occurred_on'] = _iso(today);
  }

  void _openHouses() {
    if (!sessionActive ||
        _refreshing ||
        _openingHouses != null ||
        _withHouses) {
      return;
    }
    setState(() {
      _houseError = null;
      _openingHouses = _fetchHouses();
    });
  }

  Future<void> _fetchHouses() async {
    try {
      await _loadMoney(initial: false, houses: true);
    } catch (error) {
      if (!sessionActive) return;
      final status = error is DioException ? error.response?.statusCode : null;
      _revoked = status == 401 || status == 403 || status == 404;
      _houseError = financeError(error);
    } finally {
      if (mounted) {
        setState(() {
          _openingHouses = null;
          if (_error == _waitForHouses) _error = null;
        });
      }
    }
  }

  void _filterHouses(String value) {
    _houseSearch = value;
    final query = value.trim().toLowerCase();
    _matches = _houses.keys
        .where(
          (id) =>
              query.isEmpty ||
              id.toString().contains(query) ||
              _houses[id]!.toLowerCase().contains(query),
        )
        .toList();
  }

  @override
  String? get reviewIssue {
    final proposal = _pending;
    if (proposal == null) return null;
    if (!_allowed) {
      return 'Действие больше недоступно. Проверьте состояние операции.';
    }
    final amount = proposal.data['amount_cents'] as int?;
    if (_linked) {
      if (_action == 'refund' &&
          amount! > (_entry['refundable_cents'] as int)) {
        return 'Теперь можно вернуть не более ${formatMoney(_entry['refundable_cents'])}.';
      }
      return null;
    }
    final source = _account(_source);
    if (source == null ||
        (_isTransfer &&
            (_account(_destination) == null ||
                _account(_destination)?['kind'] == 'advance'))) {
      return 'Счёт больше недоступен. Измените выбор.';
    }
    if (_isTransfer &&
        (!_staff.containsKey(_sender) || !_staff.containsKey(_recipient))) {
      return 'Проверьте участников перевода.';
    }
    if (_equal
        ? !_sharedHouses.every(_houses.containsKey)
        : _house != null && !_houses.containsKey(_house)) {
      return 'Проверьте выбор дома.';
    }
    if (!_both && (_split || _direction == 'rso')) {
      return 'Проверьте направление операции.';
    }
    final available = source['available_cents'] as int?;
    if (!_isIncome && available != null && amount! > available) {
      return 'Теперь доступно ${formatMoney(available)}. Измените сумму.';
    }
    return null;
  }

  @override
  List<String> reviewLines(_Intent intent) {
    // Обновляем только расчётный остаток в тексте. Исходный запрос и его
    // request_id остаются неизменными до явного возврата к редактированию.
    if (!_changed) return intent.summary;
    if (reviewIssue != null) {
      return [
        if (intent.data['amount_cents'] is int)
          formatMoney(intent.data['amount_cents']),
        for (final field in ['document', 'description', 'reason'])
          if (intent.data[field] is String) intent.data[field],
      ];
    }
    return prepare().summary;
  }

  @override
  int result(_Row response) => response['entry_id'] as int;

  _Row? _account(int? id) => _accounts.where((a) => a['id'] == id).firstOrNull;

  @override
  bool get _allowed => _linked
      ? _entry['can_$_action'] == true
      : _accounts.length >= (_isTransfer ? 2 : 1);

  @override
  List<Widget> inputs() {
    if (!_allowed) {
      return [
        Text(
          _linked
              ? 'Операцию уже обработали или действие недоступно. Обновите журнал.'
              : 'Для операции нужны ${_isTransfer ? 'два действующих счёта' : 'действующий счёт'} с подтверждённым начальным остатком.',
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Назад'),
        ),
      ];
    }
    final source = _account(_source);
    final available = source?['available_cents'] as int?;
    final access = ref.read(permissionStateProvider);
    final details = _entry['details'] as Map? ?? {};
    final accountNames = _names(_accounts);
    return [
      if (_linked) ...[
        JournalHeading(
          _correct ? Icons.undo_rounded : Icons.swap_horiz_rounded,
          'Исходная операция',
          hint: _action == 'confirm'
              ? 'Проверьте поступление на счёт получателя по выписке или кассовому документу.'
              : null,
        ),
        Text('Операция № ${_entry['id']} · ${_day(_entry['occurred_on'])}'),
        Text(
          '${_entry['account_name']} · ${formatMoney(_entry['delta_cents'])}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text('${_entry['category']} · ${_entry['description'] ?? ''}'),
        if (_entry['kind'] == 'transfer')
          Text(
            '${details['from_account'] ?? 'Отправитель'} → ${details['to_account'] ?? 'Получатель'}',
          ),
        if (_action == 'refund') ...[
          Text('Можно вернуть ${formatMoney(_entry['refundable_cents'])}'),
          money(
            'amount',
            'Сумма возврата, ₽',
            maximum: _entry['refundable_cents'],
          ),
          field('counterparty', 'Плательщик или получатель'),
        ],
        if (_action == 'reverse')
          const Text(
            'Исправление обратной записью. Деньги физически не выдаются.',
          ),
      ] else ...[
        if (_action == 'expense') ...[
          const JournalNote(
            'Закупки и выплаты сотрудникам оформляйте в соответствующем разделе.',
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (access.hasPermission('purchase.read') ||
                  access.hasPermission('purchase.create'))
                OutlinedButton(
                  onPressed: () =>
                      Navigator.of(context).pushNamed('/finance/purchases'),
                  child: const JournalLabel(
                    Icons.shopping_bag_outlined,
                    'Закупки',
                  ),
                ),
              if (access.hasPermission('payroll.read') ||
                  access.hasPermission('payroll.pay'))
                OutlinedButton(
                  onPressed: () =>
                      Navigator.of(context).pushNamed('/finance/payroll'),
                  child: const JournalLabel(
                    Icons.people_outline_rounded,
                    'Выплаты сотрудникам',
                  ),
                ),
            ],
          ),
        ],
        JournalHeading(
          _isTransfer
              ? Icons.swap_horiz_rounded
              : Icons.account_balance_wallet_outlined,
          _isTransfer ? 'Между своими счетами' : 'Счёт и сумма',
          hint: _isTransfer
              ? 'Если зачисление будет позже, включите «В пути».'
              : null,
        ),
        choice<int>(
          _isTransfer ? 'Откуда' : 'Касса или счёт',
          _source,
          accountNames,
          (v) => setState(() {
            _source = v;
            if (v == _destination) _destination = null;
          }),
        ),
        if (!_isIncome && available != null)
          Text('Свободно ${formatMoney(available)}'),
        if (_isTransfer) ...[
          choice<int>(
            'Куда',
            _destination,
            {...accountNames}..removeWhere(
              (id, _) => id == _source || _account(id)?['kind'] == 'advance',
            ),
            (v) => setState(() => _destination = v),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _transit,
            title: const Text('В пути'),
            subtitle: const Text(
              'Подтвердите поступление в журнале через «Переводы в пути». До этого деньги недоступны для выдачи.',
            ),
            onChanged: (v) => setState(() => _transit = v),
          ),
        ],
        money('amount', 'Сумма, ₽', maximum: _isIncome ? null : available),
        if (_isTransfer) ...[
          choice<int>(
            'Передал',
            _sender,
            _staff,
            (v) => setState(() => _sender = v),
          ),
          choice<int>(
            'Принял',
            _recipient,
            _staff,
            (v) => setState(() => _recipient = v),
          ),
        ] else ...[
          choice<String>('Статья', _category, {
            for (final item in _isIncome ? _income : _expense) item: item,
          }, (v) => setState(() => _category = v!)),
          if (_both || _split)
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _split,
              title: const Text('Распределить между УК и РСО'),
              subtitle: _split
                  ? const Text('Разделите всю сумму между двумя направлениями.')
                  : null,
              onChanged: (v) => setState(() => _split = v),
            ),
          if (!_split)
            choice<String>(
              'Направление',
              _direction,
              _both ? _directions : ({..._directions}..remove('rso')),
              (v) => setState(() => _direction = v!),
            )
          else ...[
            money('uk', 'Управление домами, ₽'),
            money('rso', 'Ресурсоснабжение, ₽'),
          ],
          field('counterparty', _isIncome ? 'Плательщик' : 'Получатель'),
        ],
      ],
      JournalHeading(
        Icons.event_note_rounded,
        'Дата и основание',
        hint: _action == 'reverse'
            ? 'Укажите дату исправления.'
            : 'Укажите дату фактического движения денег.',
      ),
      dateField(
        'occurred_on',
        'Дата факта',
        first: _linked ? DateTime.parse(_entry['occurred_on']) : null,
      ),
      if (!_linked)
        field(
          'occurred_time',
          'Время факта',
          optional: true,
          hint:
              'ЧЧ:ММ по местному времени. Оставьте пустым, если время неизвестно.',
          check: (v) => RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(v)
              ? null
              : 'Введите время в формате ЧЧ:ММ',
        ),
      if (_action != 'reverse') field('document', 'Документ-основание'),
      if (!_linked) field('description', 'Назначение', limit: 500),
      if (!_isTransfer && _action != 'confirm')
        field(
          'reason',
          _correct
              ? 'Причина исправления или возврата'
              : 'Причина ручного ввода',
          limit: 500,
        ),
      if (!_isTransfer && !_linked) ...[
        const JournalHeading(
          Icons.link_rounded,
          'Связи с домом и договором',
          hint: 'Заполните при наличии.',
        ),
        if (_action == 'expense' &&
            (!_withHouses || _houses.length >= 2 || _equal))
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Поровну между домами'),
            subtitle: const Text(
              'Одно списание. Остаток по копейке получают дома с меньшими номерами в системе. Правило версии 1.',
            ),
            value: _equal,
            onChanged: _refreshing || _openingHouses != null
                ? null
                : (v) {
                    setState(() {
                      _equal = v;
                      if (v &&
                          _sharedHouses.isEmpty &&
                          _houses.containsKey(_house)) {
                        _sharedHouses.add(_house!);
                      }
                    });
                    if (v) _openHouses();
                  },
          ),
        if (_openingHouses != null)
          const LinearProgressIndicator(semanticsLabel: 'Загрузка домов')
        else if (_houseError != null) ...[
          Text(
            _houseError!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          OutlinedButton(
            onPressed: _refreshing ? null : _openHouses,
            child: const Text('Повторить загрузку домов'),
          ),
          TextButton(
            onPressed: () => setState(() {
              _houseError = null;
              if (_error == _waitForHouses) _error = null;
              _equal = false;
            }),
            child: const Text('Продолжить без дома'),
          ),
        ] else if (!_withHouses)
          OutlinedButton.icon(
            onPressed: _refreshing ? null : _openHouses,
            icon: const Icon(Icons.home_outlined),
            label: const Text('Выбрать дом'),
          )
        else if (_equal || _houses.length > 50)
          _houseSelection()
        else if (_houses.isNotEmpty || _house != null)
          choice<int>(
            'Дом',
            _house,
            _houses,
            (v) => setState(() => _house = v),
            optional: true,
          )
        else
          const Text('Нет доступных домов'),
        field(
          'incident_id',
          'Номер инцидента',
          optional: true,
          keyboard: TextInputType.number,
          check: (v) =>
              (int.tryParse(v) ?? 0) > 0 ? null : 'Нужен номер больше нуля',
        ),
        field('contract', 'Договор', optional: true),
        field('service_period', 'Период услуги', optional: true),
      ],
    ];
  }

  Widget _houseSelection() {
    final missing = _sharedHouses.where((id) => !_houses.containsKey(id));
    Widget home(int id) {
      final name = Text(_houses[id]!);
      final number = Text('№ $id в системе');
      if (!_equal) {
        return ListTile(
          title: name,
          subtitle: number,
          selected: _house == id,
          trailing: _house == id ? const Icon(Icons.check_rounded) : null,
          onTap: () => setState(() => _house = id),
        );
      }
      return CheckboxListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: name,
        subtitle: number,
        value: _sharedHouses.contains(id),
        onChanged: (v) => setState(() {
          if (v == true) {
            _sharedHouses.add(id);
          } else {
            _sharedHouses.remove(id);
          }
        }),
      );
    }

    return ExpansionTile(
      key: ValueKey(_equal),
      initiallyExpanded: true,
      tilePadding: EdgeInsets.zero,
      title: Text(
        _equal
            ? 'Выбрано домов · ${_sharedHouses.length}'
            : _houses[_house] ?? 'Выберите дом',
      ),
      subtitle: _equal
          ? const Text(
              'Отметьте от 2 до 500 домов. Доли видны перед подтверждением.',
            )
          : null,
      children: [
        if (_equal && _houses.length < 2)
          const Text(
            'Недостаточно доступных домов. Отключите распределение или обновите список.',
          ),
        if (!_equal && _house != null)
          TextButton(
            onPressed: () => setState(() => _house = null),
            child: const Text('Убрать дом'),
          ),
        if (_equal && missing.isNotEmpty)
          TextButton(
            onPressed: () => setState(
              () => _sharedHouses.removeWhere((id) => !_houses.containsKey(id)),
            ),
            child: const Text('Убрать недоступные дома'),
          ),
        if (_houses.length > 50) ...[
          TextFormField(
            key: const ValueKey('house_search'),
            initialValue: _houseSearch,
            decoration: const InputDecoration(
              labelText: 'Адрес или номер дома в системе',
            ),
            onChanged: (v) => setState(() => _filterHouses(v)),
          ),
          if (_matches.isEmpty)
            const Text('Дома не найдены')
          else
            SizedBox(
              height: 280,
              child: ListView.builder(
                primary: false,
                itemCount: _matches.length,
                itemBuilder: (_, i) => home(_matches[i]),
              ),
            ),
        ] else
          for (final id in _houses.keys) home(id),
      ],
    );
  }

  String _change(int id, int delta) {
    final account = _account(id);
    final before = account?['balance_cents'] as int?;
    if (before == null) return 'Изменение ${formatMoney(delta)}';
    return "${account!['name']} · ${formatMoney(before)} → ${formatMoney(before + delta)}";
  }

  @override
  _Intent prepare() {
    if (!_allowed) throw const FormatException('Обновите данные');
    if (_openingHouses != null || _houseError != null) {
      throw const FormatException(_waitForHouses);
    }
    if (!_equal && _house != null && !_houses.containsKey(_house)) {
      throw const FormatException('Проверьте выбор дома.');
    }
    if (!_both && _split) {
      throw const FormatException('Отключите распределение между УК и РСО');
    }
    final date = value('occurred_on');
    final time = value('occurred_time');
    final document = value('document');
    final when = '${_day(date)} · ${time.isEmpty ? 'Время не указано' : time}';
    final common = <String, dynamic>{
      'occurred_on': date,
      if (_action != 'reverse') 'document': document,
    };
    if (_action == 'confirm') {
      final details = _entry['details'] as Map? ?? {};
      return _Intent(
        '/journal/transfers/${_entry['transfer_id']}/confirm',
        common,
        [
          'Перевод № ${_entry['transfer_id']} · ${formatMoney(_entry['amount_cents'])}',
          'Зачислить из пути · ${details['to_account'] ?? _entry['account_name']}',
          when,
          document,
        ],
      );
    }
    if (_correct) {
      final refund = _action == 'refund';
      final amount = refund ? cents('amount') : _entry['amount_cents'] as int;
      final delta = (_entry['delta_cents'] as int) > 0 ? -amount : amount;
      return _Intent(
        '/journal/entries/${_entry['id']}/reverse',
        {
          ...common,
          'reason': value('reason'),
          'action': _action,
          if (refund) ...{
            'amount_cents': amount,
            'counterparty': value('counterparty'),
          },
        },
        [
          '$title · операция № ${_entry['id']} · ${formatMoney(amount)}',
          _change(_entry['account_id'], delta),
          if (_entry['kind'] == 'transfer')
            'Обе стороны перевода будут исправлены.',
          when,
          if (refund) ...[value('counterparty'), document],
          value('reason'),
        ],
      );
    }
    final amount = cents('amount');
    final payload = {
      ...common,
      'amount_cents': amount,
      'description': value('description'),
      if (time.isNotEmpty) 'occurred_time': time,
    };
    final summary = [
      '$title · ${formatMoney(amount)}',
      _change(_source!, _isIncome ? amount : -amount),
      when,
      document,
      value('description'),
    ];
    if (_isTransfer) {
      return _Intent(
        '/journal/transfers',
        {
          ...payload,
          'source_id': _source,
          'destination_id': _destination,
          'sender_id': _sender,
          'recipient_id': _recipient,
          'in_transit': _transit,
        },
        [
          ...summary,
          _transit
              ? "В пути до зачисления · ${_account(_destination)!['name']}"
              : _change(_destination!, amount),
          'Передал · ${_staff[_sender]}',
          'Принял · ${_staff[_recipient]}',
        ],
      );
    }
    if (_split && cents('uk') + cents('rso') != amount) {
      throw const FormatException(
        'Суммы УК и РСО должны совпадать с общей суммой',
      );
    }
    final ids = _sharedHouses.toList()..sort();
    if (_equal) {
      if (ids.length < 2 ||
          ids.length > 500 ||
          !ids.every(_houses.containsKey)) {
        throw const FormatException('Выберите от 2 до 500 доступных домов.');
      }
      if (amount < ids.length) {
        throw const FormatException(
          'На каждый дом нужна хотя бы одна копейка.',
        );
      }
      summary.add('Поровну · версия 1 · одно списание');
      for (final (index, id) in ids.indexed) {
        final share =
            amount ~/ ids.length + (index < amount % ids.length ? 1 : 0);
        summary.add('${_houses[id]} (№ $id) · ${formatMoney(share)}');
      }
      summary.add('Не распределено · ${formatMoney(0)}');
    }
    return _Intent(
      '/journal/manual',
      {
        ...payload,
        'kind': _action,
        'account_id': _source,
        'category': _category,
        'direction': _split ? 'unallocated' : _direction,
        if (_split)
          'allocations': [
            for (final part in ['uk', 'rso'])
              {'direction': part, 'amount_cents': cents(part)},
          ],
        'counterparty': value('counterparty'),
        'reason': value('reason'),
        if (_equal)
          'house_rule': {'method': 'equal', 'version': 1, 'house_ids': ids}
        else if (_house != null)
          'house_id': _house,
        if (value('incident_id').isNotEmpty)
          'incident_id': int.parse(value('incident_id')),
        for (final k in ['contract', 'service_period'])
          if (value(k).isNotEmpty) k: value(k),
      },
      [
        ...summary,
        value('counterparty'),
        _category,
        if (_split)
          'УК · ${formatMoney(cents('uk'))}    РСО · ${formatMoney(cents('rso'))}'
        else
          _directions[_direction]!,
        if (!_equal && _house != null) _houses[_house]!,
        if (value('incident_id').isNotEmpty)
          'Инцидент № ${value('incident_id')}',
        if (value('contract').isNotEmpty) 'Договор · ${value('contract')}',
        if (value('service_period').isNotEmpty)
          'Период · ${value('service_period')}',
        value('reason'),
      ],
    );
  }
}
