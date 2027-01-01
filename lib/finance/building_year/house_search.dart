part of 'screens.dart';

/// The picker lives inside the report so a role or tenant change also removes
/// the results. Only the server-provided houses are selectable, including archives.
class _HouseSearch extends StatefulWidget {
  const _HouseSearch({
    required this.rows,
    required this.value,
    required this.select,
  });

  final List<_Row> rows;
  final int? value;
  final ValueChanged<int>? select;

  @override
  State<_HouseSearch> createState() => _HouseSearchState();
}

class _HouseSearchState extends State<_HouseSearch> {
  String? _query;

  static String _label(_Row row) => row['archived'] == true
      ? 'Архив · ${row['name']}'
      : row['name'] as String;

  static String _normalize(String s) => s.toLowerCase().replaceAll('ё', 'е');

  @override
  Widget build(BuildContext context) {
    final query = _query;
    if (query == null) {
      final current = widget.value == null
          ? null
          : widget.rows.where((row) => row['id'] == widget.value).firstOrNull;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: OutlinedButton(
          onPressed: widget.select == null
              ? null
              : () => setState(() => _query = ''),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                const Icon(Icons.apartment_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    current == null ? 'Выберите адрес' : _label(current),
                  ),
                ),
                const Icon(Icons.search),
              ],
            ),
          ),
        ),
      );
    }
    final terms = _normalize(
      query,
    ).split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    final rows = terms.isEmpty
        ? widget.rows
        : widget.rows.where((row) {
            final label = _normalize(_label(row));
            return terms.every(label.contains);
          }).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('year-find-house'),
            autofocus: true,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'Поиск по адресу',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: 'Закрыть поиск дома',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _query = null),
              ),
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('Дома не найдены'),
            )
          else
            SizedBox(
              height: 236,
              child: ListView.builder(
                key: ValueKey(query),
                primary: false,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: rows.length,
                itemBuilder: (_, index) {
                  final row = rows[index];
                  final id = row['id'] as int;
                  return ListTile(
                    key: ValueKey(id),
                    selected: id == widget.value,
                    title: Text(_label(row)),
                    subtitle: Text('ID дома · $id'),
                    onTap: widget.select == null
                        ? null
                        : () {
                            setState(() => _query = null);
                            if (id != widget.value) widget.select!(id);
                          },
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
