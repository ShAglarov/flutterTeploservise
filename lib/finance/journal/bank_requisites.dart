part of 'forms.dart';

const _rublesOnly = 'Валюта счёта · российский рубль (RUB)';

String _shortNumber(String value) {
  final number = value.replaceAll(RegExp(r'\s+'), '');
  if (number.length <= 4) return '••••';
  return '•••• ${number.substring(number.length - 4)}';
}

// Keep the choice inside the protected form. A session change removes the
// suggestions along with all other fields, including any pending response.
class _BankRequisites extends StatefulWidget {
  const _BankRequisites(this.api, this.choose);
  final FinanceApi api;
  final ValueChanged<_Row> choose;

  @override
  State<_BankRequisites> createState() => _BankRequisitesState();
}

class _BankRequisitesState extends State<_BankRequisites>
    with
        FinanceLiveState<_BankRequisites>,
        _LiveRead<_BankRequisites, _Records> {
  bool _requested = false;

  @override
  bool get _canRead =>
      mounted && _requested && financeSyncFor(widget.api)?.denied != true;

  @override
  Future<_Records> _fetch() =>
      widget.api.get('/journal/bank-requisites').then(_rows);

  Future<void> _request() async {
    if (!_requested) setState(() => _requested = true);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    // Stay lazy until the user asks for suggestions. A refresh never chooses
    // an item for them or changes any fields in the enclosing account form.
    watchFinance(widget.api, _refresh);
    final rows = _data;
    if (_requested && rows == null && _loadError == null) {
      return const LinearProgressIndicator();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_loadError != null)
          JournalNote(financeError(_loadError!), warning: true)
        else if (rows != null) ...[
          if (rows.isEmpty)
            const JournalNote(
              'В реквизитах УК нет заполненных банковских счетов. Введите данные вручную.',
            )
          else
            const JournalHeading(
              Icons.account_balance_outlined,
              'Счета УК',
              hint: 'Выберите счёт по последним четырём цифрам.',
            ),
          for (final item in rows)
            ListTile(
              contentPadding: EdgeInsets.zero,
              trailing: Icon(
                item['exists'] == true
                    ? Icons.check_rounded
                    : Icons.chevron_right_rounded,
              ),
              title: Text(
                '${item['bank_name']} · ${_shortNumber(item['bank_account'])}',
              ),
              subtitle: Text(
                item['exists'] == true
                    ? 'Уже добавлен. Проверьте также архив.'
                    : item['is_default'] == true
                    ? 'Основные реквизиты УК'
                    : 'Реквизиты УК',
              ),
              enabled: item['exists'] != true,
              onTap: item['exists'] == true ? null : () => widget.choose(item),
            ),
        ],
        if (rows != null || _loadError != null) const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _request,
          icon: const Icon(Icons.account_balance_outlined),
          label: Text(
            _requested ? 'Обновить реквизиты' : 'Заполнить из реквизитов УК',
          ),
        ),
      ],
    );
  }
}
