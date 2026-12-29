part of 'payments.dart';

/// Проверка по исходному номеру. Здесь нет команды проведения выплаты.
class PaymentReviewScreen extends ConsumerStatefulWidget {
  const PaymentReviewScreen({super.key, required this.reviewId});
  final int reviewId;

  @override
  ConsumerState<PaymentReviewScreen> createState() => _PaymentReviewState();
}

class _PaymentReviewState extends ConsumerState<PaymentReviewScreen> {
  late final _api = ref.read(financeApiProvider);
  String get _path => '/payroll/payment-reviews/${widget.reviewId}';
  _Json? _data;
  String? _outcome;
  String? _error;
  bool _checked = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool resolve = false}) async {
    if (_busy) return;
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
          : await _api.get(_path);
      if (!mounted) return;
      setState(() {
        _data = result as _Json;
        _outcome = result['found'] == true ? 'recorded' : null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = financeError(error);
        _data = null;
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _checked = false;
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
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final active =
        identical(ref.watch(financeApiProvider), _api) &&
        ref.watch(permissionStateProvider).hasPermission('payroll.manage');
    final data = _data;
    final outcome = data?['outcome'];
    final found = data?['found'] == true;
    return Scaffold(
      appBar: AppBar(title: Text('Сверка № ${widget.reviewId}')),
      body: !active
          ? const Center(child: Text('Сеанс или права изменились.'))
          : _busy
          ? const Center(child: CircularProgressIndicator())
          : _List(
              children: [
                if (_error != null) Text(_error!),
                if (data != null) ...[
                  Text(
                    'Ведомость № ${data['sheet_id']} · выплата № ${data['payment_id']}',
                  ),
                  SelectableText('Код запроса ${data['request_key']}'),
                  Text(
                    'Последняя проверка · ${_timestamp(DateTime.parse(data['checked_at']))} по времени устройства',
                  ),
                  Text(
                    found
                        ? 'Сервер подтвердил проведение по исходному номеру.'
                        : 'Запись по исходному номеру не найдена.',
                  ),
                  OutlinedButton(
                    onPressed: () => _showPayment(data['payment_id']),
                    child: const Text('Посмотреть выплату'),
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
                    child: const Text('К задачам'),
                  ),
                ] else ...[
                  OutlinedButton(
                    onPressed: _load,
                    child: const Text('Проверить результат'),
                  ),
                  if (data != null) ...[
                    const Text(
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
                      onChanged: _outcome == null
                          ? null
                          : (value) => setState(() => _checked = value == true),
                      title: const Text('Факт передачи проверен по документам'),
                    ),
                    FilledButton(
                      onPressed: _checked ? () => _load(resolve: true) : null,
                      child: const Text('Завершить сверку'),
                    ),
                  ],
                ],
              ],
            ),
    );
  }
}
