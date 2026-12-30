part of 'payments.dart';

/// Проверка по исходному номеру. Здесь нет команды проведения выплаты.
class PaymentReviewScreen extends ConsumerStatefulWidget {
  const PaymentReviewScreen({super.key, required this.reviewId});
  final int reviewId;

  @override
  ConsumerState<PaymentReviewScreen> createState() => _PaymentReviewState();
}

class _PaymentReviewState extends ConsumerState<PaymentReviewScreen>
    with FinanceLiveState<PaymentReviewScreen> {
  late final _api = ref.read(financeApiProvider);
  String get _path => '/payroll/payment-reviews/${widget.reviewId}';
  _Json? _data;
  String? _outcome;
  String? _error;
  bool _checked = false;
  bool _busy = false;
  bool _queued = false;
  bool _visible = true;
  bool _changed = false;
  bool _active = true;
  String? _stamp;

  Future<void> _refresh() async {
    if (!_active || financeSyncFor(_api)?.denied == true) return;
    if (_busy || !_visible) {
      _queued = true;
      return;
    }
    await _load();
  }

  @override
  void initState() {
    super.initState();
    _active = ref.read(permissionStateProvider).hasPermission('payroll.manage');
    _load();
  }

  Future<void> _load({bool resolve = false}) async {
    if (_busy || !_active || financeSyncFor(_api)?.denied == true) return;
    if (resolve && (!_online(_api) || _changed)) return;
    if (resolve &&
        (!_checked || _outcome == null || _data?['outcome'] != null)) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = resolve
          ? await _api.post('$_path/resolve', {
              'version': _data!['version'],
              'outcome': _outcome,
              'checked_documents': true,
            })
          : await _api.getFresh(_path);
      if (!mounted) return;
      setState(() {
        if (resolve && !_online(_api)) {
          _error = _networkRequired;
          return;
        }
        final stamp = jsonEncode([
          result['version'],
          result['outcome'],
          result['found'],
          result['request_key'],
        ]);
        _data = result as _Json;
        if (_stamp != null && _stamp != stamp && !resolve) {
          _changed = true;
        }
        if (_stamp == null || _stamp != stamp) {
          if (result['found'] == true) {
            _outcome = 'recorded';
          } else if (_outcome == 'recorded') {
            _outcome = null;
          }
        }
        _stamp = stamp;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = financeError(error);
        if (error is DioException &&
            [401, 403, 404].contains(error.response?.statusCode)) {
          _data = null;
        }
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _showPayment(int paymentId) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Consumer(
          builder: (_, ref, _) =>
              identical(ref.watch(financeApiProvider), _api) &&
                  ref
                      .watch(permissionStateProvider)
                      .hasPermission('payroll.manage')
              ? PayrollPaymentsScreen(paymentId: paymentId, readOnly: true)
              : Scaffold(
                  appBar: AppBar(),
                  body: const Center(
                    child: Text('Сеанс или права изменились.'),
                  ),
                ),
        ),
      ),
    );
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final active =
        identical(ref.watch(financeApiProvider), _api) &&
        ref.watch(permissionStateProvider).hasPermission('payroll.manage');
    _active = active;
    _visible =
        ModalRoute.isCurrentOf(context) != false &&
        TickerMode.valuesOf(context).enabled;
    watchFinance(_api, _refresh);
    if (_visible && _queued && !_busy && active) {
      _queued = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refresh();
      });
    }
    return _access(_api, _screen);
  }

  Widget _screen() {
    final data = _data;
    final outcome = data?['outcome'];
    final found = data?['found'] == true;
    return Scaffold(
      appBar: AppBar(title: Text('Сверка № ${widget.reviewId}')),
      body: !_active
          ? const Center(child: Text('Сеанс или права изменились.'))
          : _busy && data == null
          ? const Center(child: CircularProgressIndicator())
          : _List(
              api: _api,
              children: [
                if (_changed)
                  const Text(
                    'Состояние сверки изменилось. Проверьте обновлённые данные.',
                  ),
                if (_changed && outcome == null)
                  OutlinedButton(
                    onPressed: _busy || !_online(_api)
                        ? null
                        : () => setState(() {
                            _changed = false;
                            _checked = false;
                          }),
                    child: const PayrollButtonLabel(
                      Icons.refresh_rounded,
                      'Проверить обновлённую версию',
                    ),
                  ),
                if (_error != null) Text(_error!),
                if (data != null) ...[
                  PayrollHeading(
                    Icons.fact_check_outlined,
                    'Ведомость № ${data['sheet_id']} · выплата № ${data['payment_id']}',
                  ),
                  SelectableText('Код запроса ${data['request_key']}'),
                  Text(
                    'Последняя проверка · ${_timestamp(DateTime.parse(data['checked_at']))} по времени устройства',
                  ),
                  Text(
                    !_online(_api)
                        ? 'Для проверки по исходному номеру требуется связь с сервером.'
                        : found
                        ? 'Сервер подтвердил проведение по исходному номеру.'
                        : 'Запись по исходному номеру не найдена.',
                  ),
                  OutlinedButton(
                    onPressed: () => _showPayment(data['payment_id']),
                    child: const PayrollButtonLabel(
                      Icons.receipt_long_outlined,
                      'Посмотреть выплату',
                    ),
                  ),
                ],
                if (outcome != null) ...[
                  Text(switch (outcome) {
                    'handed' =>
                      'Сверка завершена. Деньги уже переданы. Оформите только запись по документу в ведомости.',
                    'not_handed' => 'Сверка завершена. Деньги не передавались.',
                    _ => 'Сверка завершена. Выплата проведена.',
                  }),
                  Text(
                    'Закрыта · ${_timestamp(DateTime.parse(data!['closed_at']))}',
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const PayrollButtonLabel(
                      Icons.task_alt_rounded,
                      'К задачам',
                    ),
                  ),
                ] else ...[
                  OutlinedButton(
                    onPressed: _busy || !_online(_api) ? null : _load,
                    child: const PayrollButtonLabel(
                      Icons.find_in_page_outlined,
                      'Проверить результат',
                    ),
                  ),
                  if (data != null) ...[
                    const PayrollNote(
                      icon: Icons.fact_check_outlined,
                      'Сверьте кассовый документ или банковскую выписку с ведомостью. '
                      'Закрытие задачи не меняет деньги или долг сотрудника.',
                    ),
                    if (!found)
                      RadioGroup<String>(
                        groupValue: _outcome,
                        onChanged: (value) => setState(() {
                          _outcome = value;
                          _checked = false;
                        }),
                        child: const Column(
                          spacing: 10,
                          children: [
                            RadioListTile<String>(
                              value: 'handed',
                              title: Text('Деньги уже переданы'),
                              subtitle: Text(
                                'В ведомости потребуется отдельно оформить запись. Повторная выдача запрещена.',
                              ),
                            ),
                            RadioListTile<String>(
                              value: 'not_handed',
                              title: Text('Деньги не передавались'),
                              subtitle: Text(
                                'После сверки обычные действия в ведомости станут доступны.',
                              ),
                            ),
                          ],
                        ),
                      ),
                    CheckboxListTile(
                      value: _checked,
                      onChanged:
                          _busy ||
                              _changed ||
                              !_online(_api) ||
                              _outcome == null
                          ? null
                          : (value) => setState(() => _checked = value == true),
                      title: const Text('Факт передачи проверен по документам'),
                    ),
                    FilledButton(
                      onPressed:
                          _checked && !_busy && !_changed && _online(_api)
                          ? () => _load(resolve: true)
                          : null,
                      child: const PayrollButtonLabel(
                        Icons.check_circle_outline_rounded,
                        'Завершить сверку',
                      ),
                    ),
                  ],
                ],
              ],
            ),
    );
  }
}
