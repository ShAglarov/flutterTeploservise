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

class _BankRequisitesState extends State<_BankRequisites> {
  Future<_Records>? _request;

  void _fetch() => setState(() {
    _request = widget.api.get('/journal/bank-requisites').then(_rows);
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<_Records>(
    future: _request,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const LinearProgressIndicator();
      }
      final rows = snapshot.data;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (snapshot.hasError)
            Text(financeError(snapshot.error!))
          else if (rows != null) ...[
            if (rows.isEmpty)
              const Text(
                'В реквизитах УК нет заполненных банковских счетов. Введите данные вручную.',
              )
            else
              const Text('Выберите реквизиты УК для заполнения полей банка.'),
            for (final item in rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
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
                onTap: item['exists'] == true
                    ? null
                    : () => widget.choose(item),
              ),
          ],
          OutlinedButton.icon(
            onPressed: _fetch,
            icon: const Icon(Icons.account_balance_outlined),
            label: Text(
              _request == null
                  ? 'Заполнить из реквизитов УК'
                  : 'Обновить реквизиты',
            ),
          ),
        ],
      );
    },
  );
}
