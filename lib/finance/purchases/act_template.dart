part of 'screens.dart';

class _ActTemplate extends StatefulWidget {
  const _ActTemplate(this.session);
  final _Session session;

  @override
  State<_ActTemplate> createState() => _ActTemplateState();
}

class _ActTemplateState extends State<_ActTemplate>
    with FinanceLiveState<_ActTemplate> {
  static const _path = '/purchases/documents/template';
  static const _choices = ['Акт на закупку', 'Акт на приобретение материалов'];
  late Future<_Json> _load = _init();
  String _title = '', _basis = '', _signer = '';
  int _revision = 0;
  int _field = 0;
  bool _changed = false;
  String? _notice;

  Future<void> _onLive() async {
    final api = widget.session.api;
    if (financeSyncFor(api)?.denied == true) return;
    try {
      await _load;
    } catch (_) {
      if (mounted && !financeIsOffline(api)) setState(() => _load = _init());
      return;
    }
    if (!mounted) return;
    try {
      final current = await api.get(_path);
      if (!mounted) return;
      setState(() {
        _changed = current['version'] != _revision;
        _notice = _changed
            ? 'Появилась новая редакция формы. Ваш текст остался на экране. Откройте актуальную форму перед сохранением.'
            : null;
      });
    } catch (error) {
      if (mounted) setState(() => _notice = financeError(error));
    }
  }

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
  Widget build(BuildContext context) {
    final api = widget.session.api;
    watchFinance(api, _onLive);
    return FutureBuilder<_Json>(
      future: _load,
      builder: (context, snap) {
        if (snap.hasError || !snap.hasData) {
          return Scaffold(
            appBar: AppBar(),
            body: _Loading(
              snap.error,
              () => setState(() => _load = _init()),
              api: api,
            ),
          );
        }
        final saved = snap.requireData;
        return _FormPage(
          'Форма внутреннего акта',
          [
            FinanceSyncBar(api: api, keys: [_path]),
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
                runSpacing: 8,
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
            ], icon: Icons.edit_note_outlined),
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
              if (_signer.trim().isNotEmpty)
                Text('${_signer.trim()} __________'),
            ], icon: Icons.print_outlined),
          ],
          'Сохранить форму',
          _changed ? null : _save,
          info: _notice,
        );
      },
    );
  }
}
