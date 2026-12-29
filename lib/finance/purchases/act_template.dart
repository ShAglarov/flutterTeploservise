part of 'screens.dart';

class _ActTemplate extends StatefulWidget {
  const _ActTemplate(this.session);
  final _Session session;

  @override
  State<_ActTemplate> createState() => _ActTemplateState();
}

class _ActTemplateState extends State<_ActTemplate> {
  static const _path = '/purchases/documents/template';
  static const _choices = ['Акт на закупку', 'Акт на приобретение материалов'];
  late Future<_Json> _load = _init();
  String _title = '', _basis = '', _signer = '';
  int _revision = 0;
  int _field = 0;

  Future<_Json> _init() async {
    final value = await widget.session.api.get(_path) as _Json;
    _revision = value['version'];
    _title = value['title'];
    _basis = value['basis'];
    _signer = value['extra_signer'];
    return value;
  }

  Future<_Json> _save() async {
    if (_title.trim().isEmpty) {
      throw const _Validation('Укажите название для печати.');
    }
    return await widget.session.api.put(_path, {
      'version': _revision,
      'title': _title.trim(),
      'basis': _basis.trim(),
      'extra_signer': _signer.trim(),
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_Json>(
    future: _load,
    builder: (context, snap) {
      if (snap.hasError || !snap.hasData) {
        return Scaffold(
          appBar: AppBar(),
          body: _Loading(snap.error, () => setState(() => _load = _init())),
        );
      }
      final saved = snap.requireData;
      return _FormPage(
        'Форма внутреннего акта',
        [
          _Section('Форма организации', [
            if (saved['applied_at'] case final String date)
              Text(
                'Редакция № $_revision · ${_day(date)} · ${saved['actor_name']}',
              ),
            const Text(
              'Выберите название или введите своё. Изменения применятся при следующем согласовании. У выданных поручений сохранится прежняя форма.',
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final item in _choices)
                  ChoiceChip(
                    label: Text(item),
                    selected: _title == item,
                    onSelected: (_) => setState(() {
                      _title = item;
                      _field++;
                    }),
                  ),
              ],
            ),
            _Field(
              'Название для печати',
              _title,
              (v) => setState(() => _title = v),
              key: ValueKey(_field),
              length: 100,
            ),
            _Field(
              'Основание формы',
              _basis,
              (v) => setState(() => _basis = v),
              length: 200,
              helper:
                  'Например, приложение к приказу об утверждении формы. Можно оставить пустым.',
            ),
            _Field(
              'Дополнительная подпись',
              _signer,
              (v) => setState(() => _signer = v),
              length: 80,
              helper:
                  'Должность, например «Главный инженер». Можно оставить пустым.',
            ),
          ]),
          _Section('Образец для печати', [
            if (_basis.trim().isNotEmpty)
              Text(_basis.trim(), textAlign: TextAlign.end),
            Text(
              '${_title.trim()} № 418-1',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Text(
              'В документе будут реквизиты организации, заявление, поручение директора, объект ремонта и смета.',
            ),
            const Text(
              'Заявитель __________\nИсполнитель __________\nУтвердил(а) __________',
            ),
            if (_signer.trim().isNotEmpty) Text('${_signer.trim()} __________'),
          ]),
        ],
        'Сохранить форму',
        _save,
      );
    },
  );
}
