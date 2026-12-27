part of 'management_registry_screen.dart';

const _reviewSources = {
  'gji': 'Реестр лицензий ГЖИ',
  'docx': 'Реестр организаций ГЖИ',
  'admin': 'Реестр администрации',
  'manual': 'Ручное изменение',
};

const _reviewCategories = {
  'Компания': 'Реквизиты организации',
  'Лицензия': 'Сведения о лицензии',
  'Адрес': 'Строки домов',
  'Срок': 'Даты и сроки',
  'Разные УК': 'Пересечение периодов разных УК',
  'Разные основания': 'Несколько оснований',
  'Пропала строка': 'Запись отсутствует в новом файле',
  'Сводка': 'Организации и сводки из Word',
};

String _reviewSource(String source) =>
    _reviewSources[source] ??
    (_source(source).isEmpty ? 'Общий реестр' : _source(source));

// Keep server category keys intact for grouping, but explain the actual
// validation. A house row can be flagged solely because of its licence.
const _summaryFields = {
  'G': ('licensed', 'По лицензии'),
  'H': ('temporary', 'Временное управление'),
  'I': ('total', 'Всего домов'),
  'J': ('area', 'Площадь, м²'),
};

const _missingCounts = 'В сводке отсутствуют все три счётчика домов';
const _wrongTotal = 'Сумма двух граф не совпадает с общим количеством домов';
const _licenseCheck = 'Необходимо проверить лицензию';

class _Review {
  _Review(this.row);
  final RegistryData row;
  late final details = _map(row['details']);
  late final summary = _map(row['summary']);
  late final parent = _map(row['license_issue']);
  late final companies = _items(row['companies']);
  late final source = _text(row['source']);
  late final category = _text(row['category']);
  late final message = _text(row['message']);
  late final company = _text(row['company_name']);
  late final address = _text(row['address']);
  late final number = _text(details['number']);
  late final inn = _text(details['inn']);
  late final territory = _text(row['territory']);
  late final conflict = details['overlap'] == true;
  late final fromLicense = message.contains(_licenseCheck);
  late final missing =
      category == 'Пропала строка' || message.contains('отсутствует в полном');
  late final isSummary =
      source == 'docx' &&
      (summary.isNotEmpty ||
          message.contains(_missingCounts) ||
          message.contains(_wrongTotal) ||
          message.contains('Текст вместо числа в графе'));
  late final document = _reviewSource(source);
  String get place =>
      territory.isNotEmpty &&
          !address.toLowerCase().contains(territory.toLowerCase())
      ? territory
      : '';
  String get line => row['row'] == null
      ? ''
      : missing
      ? 'Прежняя строка ${row['row']}'
      : 'Строка ${row['row']}';
  String get title {
    if (address.isNotEmpty) return address;
    if (company.isNotEmpty) return company;
    if (number.isNotEmpty) {
      return '${source == 'gji' ? 'Лицензия' : 'Документ'} № $number';
    }
    if (inn.isNotEmpty) return 'ИНН в файле · $inn';
    return _cardLine([document, line]);
  }

  String get contextLine => _cardLine([
    if (address.isNotEmpty && company.isNotEmpty) company,
    if (companies.isNotEmpty)
      companies
          .map((c) => _text(c['name']))
          .where((v) => v.isNotEmpty)
          .join(' и '),
    if (number.isNotEmpty && (company.isNotEmpty || address.isNotEmpty))
      '${source == 'gji' ? 'Лицензия' : 'Документ'} № $number',
    place,
  ]);
  String get origin => _cardLine([document, line]);
  int get affected =>
      _integer(parent['affected_count'] ?? row['affected_count']) ?? 0;

  String value(String col) {
    final raw = summary[_summaryFields[col]!.$1];
    if (message.contains('Текст вместо числа в графе $col')) {
      return 'Вместо числа — текст';
    }
    if (_text(raw).isEmpty) return 'Нет данных';
    return _text(raw).replaceAll('.', ',');
  }

  String get sum {
    final a = _integer(summary['licensed']);
    final b = _integer(summary['temporary']);
    final total = _integer(summary['total']);
    if (a == null || b == null || total == null || a + b == total) return '';
    return '$a + $b = ${a + b}, в графе «Всего» указано $total';
  }

  late final reasons = <String>{
    for (final m in message.split('. '))
      if (m.trim().isNotEmpty)
        if (m == _licenseCheck && _text(parent['message']).isNotEmpty)
          for (final reason in _text(parent['message']).split('. '))
            _reason(reason)
        else
          _reason(m),
  }.toList();

  String _reason(String m) {
    if (m.startsWith('Текст вместо числа в графе ')) {
      return switch (m.split(' ').last) {
        'G' => 'Не удалось прочитать число домов по лицензии',
        'H' => 'Не удалось прочитать число домов во временном управлении',
        'I' => 'Не удалось прочитать общее число домов',
        'J' => 'Не удалось прочитать площадь',
        _ => m,
      };
    }
    return switch (m) {
      _missingCounts => 'Не указано количество домов',
      _wrongTotal =>
        sum.isEmpty
            ? 'Количество домов по видам управления не сходится с итогом'
            : sum,
      _licenseCheck => 'Нужно уточнить сведения о лицензии',
      'Наложение периодов разных УК' =>
        'В истории дома пересекаются сроки управления разных УК',
      'Уточните основание управления одной УК' =>
        'За один период у УК указано несколько оснований',
      'Противоречие адреса в ГАР' =>
        'Не удалось однозначно подтвердить адрес по ГАР',
      'Не определён населённый пункт' => 'Не удалось определить город или село',
      'Не определена лицензия для адреса' =>
        'Не удалось связать дом с лицензией',
      'Не подтверждена связь с лицензией' =>
        'Не удалось подтвердить, к какой лицензии относится дом',
      'Сначала подтвердите УО на региональном уровне' =>
        'Организация ещё не подтверждена в общем реестре',
      'Проверьте сведения о продлении и прекращении деятельности' =>
        'Требуют проверки сведения о продлении и прекращении лицензии',
      'Проверьте сведения о судебном аннулировании лицензии' =>
        'Нужно сверить сведения об аннулировании лицензии судом',
      'Тип лицензиата не соответствует ИНН' =>
        'Тип организации не соответствует ИНН',
      'Противоречие ИНН и ОГРН в одном файле' =>
        'В файле не совпадают ИНН и ОГРН организации',
      'Неверный ИНН организации' => 'ИНН организации не прошёл проверку',
      'Проверьте дату и основание исключения дома' =>
        'Нужно сверить дату и причину исключения дома из лицензии',
      'Номер дома сохранён как дата Excel' =>
        'Вместо номера дома в Excel указана дата',
      'Окончание не позже начала управления' =>
        'Дата окончания не позже даты начала управления',
      'Включение раньше регистрации лицензии' =>
        'Дом включён раньше даты регистрации лицензии',
      'Дом отсутствует в полном срезе. Прежняя связь сохранена' ||
      'Дом отсутствует в полном срезе' => 'Дома нет в новой полной выгрузке',
      _ => m,
    };
  }

  String get reason =>
      reasons.isEmpty ? 'Проверьте исходные сведения' : reasons.join('. ');

  String get advice {
    if (conflict) {
      return 'Сравните документы и даты в истории дома. Пересечение могло быть в прошлом. Если сроки нужно изменить, оформите решение в карточке дома по подтверждающему документу.';
    }
    if (missing) {
      return 'Сверьте прежнюю запись с новой выгрузкой. Отсутствие строки само по себе не прекращает управление домом.';
    }
    if (isSummary) {
      if (message.contains(_missingCounts)) {
        return 'Уточните у ГЖИ число домов по лицензии, во временном управлении и всего. Пропуск не означает ноль.';
      }
      if (message.contains(_wrongTotal)) {
        return 'Сложите число домов по лицензии и во временном управлении. Уточните у ГЖИ, какую из граф нужно исправить.';
      }
      return 'Сверьте отмеченную графу с документом ГЖИ. В ней должно быть число. Если нужно, запросите исправленную строку.';
    }
    if (message.contains('ИНН') || message.contains('ОГРН')) {
      return 'Сверьте ИНН, тип организации и ОГРН или ОГРНИП с документами. Проверьте, что они относятся к одной организации.';
    }
    if (source == 'gji' && (fromLicense || category == 'Лицензия')) {
      final issues = _text(parent['message'], message);
      final columns = [
        if (issues.contains('продлении')) 'продление (X–AE)',
        if (issues.contains('основание прекращения'))
          'дату и основание прекращения (AO и AP)',
        if (issues.contains('судебном')) 'сведения о решении суда (AQ–AS)',
        if (issues.contains('ОГРН') || issues.contains('ИНН'))
          'реквизиты организации (B, C и P)',
      ];
      if (columns.isNotEmpty) {
        return 'Сверьте с документами ГЖИ ${columns.join(', ')}. В Excel проверьте весь раздел лицензии, включая строки ниже её номера.';
      }
    }
    if (fromLicense || category == 'Лицензия') {
      return 'Сверьте номер и даты лицензии с документами ГЖИ. Проверьте все строки раздела этой лицензии.';
    }
    if (message.contains('ГАР')) {
      return 'Сравните населённый пункт, улицу и номер дома с Государственным адресным реестром (ГАР). Откройте сверку адресов в загрузке, если она доступна. Это замечание не определяет, есть ли дом на карте.';
    }
    if (source == 'gji' &&
        message.contains('выходит за срок действия лицензии')) {
      return 'Сравните дату исключения дома (AM) с датой прекращения лицензии (AO). Если дата исключения не указана, уточните её у ГЖИ.';
    }
    if (category == 'Срок' || message.contains('дату')) {
      return 'Сопоставьте даты начала и окончания управления со сроками в документе. Проверьте дату и основание исключения дома, если они указаны.';
    }
    if (address.isNotEmpty) {
      return 'Сверьте город, улицу, дом и корпус с оригиналом документа. Если в файле есть ошибка, запросите уточнение у источника.';
    }
    return 'Сравните сведения с исходным документом. Если данных недостаточно, запросите уточнение у источника.';
  }
}

void _reviewHelp(BuildContext context) => _dialog<void>(
  context,
  AlertDialog(
    title: const Text('Как разбирать замечания'),
    content: const SingleChildScrollView(
      child: SizedBox(
        width: 470,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Откуда взялись записи', style: _strong),
            SizedBox(height: 6),
            Text(
              'При публикации реестра программа отмечает пропуски и расхождения. Здесь видны замечания по всем доступным вам территориям. Обращения пользователей находятся отдельно в «Обращениях».',
            ),
            SizedBox(height: 16),
            Text('Почему записей так много', style: _strong),
            SizedBox(height: 6),
            Text(
              'Каждая строка списка — отдельное замечание. Например, если нужно проверить лицензию, отметка может появиться у каждого дома из её раздела в Excel. Начните со строки лицензии.',
            ),
            SizedBox(height: 16),
            Text('Как проверить', style: _strong),
            SizedBox(height: 6),
            Text(
              'Выберите источник и откройте запись. Сравните значения с указанной строкой файла. В Word номер строки учитывает заголовки таблицы. Сводка по территории сама по себе не назначает УК конкретному дому.',
            ),
            SizedBox(height: 16),
            Text('Что меняют действия', style: _strong),
            SizedBox(height: 6),
            Text(
              '«Взять в работу» закрепляет проверку за вами. «Нужны документы» откладывает её без отправки запроса. «Закрыть с пояснением» сохраняет результат проверки. Эти действия не исправляют файл и не меняют УК дома.',
            ),
            SizedBox(height: 8),
            Text(
              'Для исправления данных загрузите уточнённый файл или оформите решение в карточке дома, если у вас есть соответствующие права.',
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Понятно'),
      ),
    ],
  ),
);

Widget _reviewIntro(BuildContext context) => LayoutBuilder(
  builder: (context, box) {
    final compact =
        box.maxWidth < 480 * MediaQuery.textScalerOf(context).scale(1);
    if (compact && MediaQuery.sizeOf(context).height < 700) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Tooltip(
          message: 'Как разбирать',
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: _accentText(context),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              minimumSize: const Size(0, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => _reviewHelp(context),
            icon: const Icon(Icons.help_outline_rounded, size: 17),
            label: const Text('Замечания при загрузке'),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(5, 3, 4, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  compact ? 'Проверка данных' : 'Замечания к данным реестра',
                  style: _strong.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (compact)
                IconButton(
                  tooltip: 'Как разбирать',
                  onPressed: () => _reviewHelp(context),
                  icon: const Icon(Icons.help_outline_rounded),
                )
              else
                TextButton.icon(
                  onPressed: () => _reviewHelp(context),
                  icon: const Icon(Icons.help_outline_rounded, size: 17),
                  label: const Text('Как разбирать'),
                ),
            ],
          ),
          Text(
            compact
                ? 'Программа отметила пропуски и расхождения при загрузке.'
                : 'При загрузке программа отметила пропуски и расхождения. У одного дома или УК может быть несколько замечаний.',
            style: _muted(context).copyWith(fontSize: 13),
          ),
        ],
      ),
    );
  },
);

class _ReviewFiltersBar extends StatelessWidget {
  const _ReviewFiltersBar({
    required this.pager,
    required this.sources,
    required this.stages,
    required this.status,
    required this.source,
    required this.selectSource,
    required this.selectStatus,
    required this.onGroup,
    required this.selecting,
  });
  final Widget? pager;
  final RegistryData sources, stages;
  final String status, source;
  final ValueChanged<String> selectSource, selectStatus;
  final VoidCallback? onGroup;
  final bool selecting;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth / MediaQuery.textScalerOf(context).scale(1);
      final compact = width < 575 || sources.length > 2;
      final options = {
        '': 'Все источники',
        for (final k in {
          ..._reviewSources.keys,
          ...sources.keys,
          if (source.isNotEmpty) source,
        })
          if (sources[k] != null || k == source)
            k: '${_reviewSource(k)} · ${sources[k] ?? 0}',
      };
      final statuses = {
        for (final s in ['open', 'deferred', 'resolved', 'all'])
          s: _cardLine([_issueStates[s]!, _text(stages[s])]),
      };
      Widget menu(
        String hint,
        Map<String, String> labels,
        String selected,
        ValueChanged<String> update, {
        String? abbreviated,
      }) {
        return PopupMenuButton<String>(
          tooltip: hint,
          initialValue: selected,
          onSelected: update,
          itemBuilder: (_) => [
            for (final e in labels.entries)
              CheckedPopupMenuItem(
                value: e.key,
                checked: e.key == selected,
                child: Text(e.value),
              ),
          ],
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: width < 310 ? 2 : 6,
                vertical: width < 310 ? 6 : 8,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      abbreviated ?? labels[selected]!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _accentText(context),
                      ),
                    ),
                  ),
                  Icon(
                    Icons.expand_more_rounded,
                    size: 18,
                    color: _accentText(context),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          children: [
            if (!compact && options.length > 1)
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 6,
                  children: [
                    for (final e in options.entries)
                      ChoiceChip(
                        label: Text(
                          e.value,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        selected: e.key == source,
                        onSelected: (v) => selectSource(v ? e.key : ''),
                      ),
                  ],
                ),
              ),
            Row(
              children: [
                Flexible(
                  flex: compact ? 6 : 5,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: menu(
                      'Состояние проверки',
                      statuses,
                      status,
                      selectStatus,
                      abbreviated: width < 360
                          ? (status == 'open'
                                ? 'Открытые'
                                : status == 'deferred'
                                ? 'Отложены'
                                : status == 'resolved'
                                ? 'Закрытые'
                                : 'Все')
                          : null,
                    ),
                  ),
                ),
                if (compact && options.length > 1)
                  Flexible(
                    flex: 5,
                    child: menu(
                      'Источник данных',
                      options,
                      source,
                      selectSource,
                      abbreviated: width < 420
                          ? switch (source) {
                              'docx' => 'Word',
                              'gji' => 'Лицензии',
                              'admin' => 'ОМС',
                              'manual' => 'Вручную',
                              _ => 'Источник',
                            }
                          : null,
                    ),
                  ),
                if (!compact && pager != null)
                  SizedBox(
                    width: 250 * MediaQuery.textScalerOf(context).scale(1),
                    child: pager,
                  ),
                if (onGroup != null)
                  if (width < 460)
                    IconButton(
                      constraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                      padding: EdgeInsets.zero,
                      style: const ButtonStyle(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      tooltip: selecting
                          ? 'Отменить выбор'
                          : 'Выбрать несколько',
                      onPressed: onGroup,
                      icon: Icon(
                        selecting ? Icons.close : Icons.checklist_rounded,
                        size: 19,
                      ),
                    )
                  else
                    Tooltip(
                      message: selecting
                          ? 'Отменить выбор'
                          : 'Выбрать несколько',
                      child: TextButton.icon(
                        onPressed: onGroup,
                        icon: Icon(
                          selecting ? Icons.close : Icons.checklist_rounded,
                          size: 18,
                        ),
                        label: Text(selecting ? 'Отмена' : 'Выбрать несколько'),
                      ),
                    ),
              ],
            ),
            if (compact && pager != null) pager!,
          ],
        ),
      );
    },
  );
}

void _issuePage(
  BuildContext context,
  RegistryData row,
  RegistryAccess rights,
  int? revision,
) {
  final service = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(registryServiceProvider);
  Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Проверка записи')),
        body: _IssueCard(
          issue: row,
          rights: rights,
          revision: revision,
          standalone: true,
          originalScope: service,
        ),
      ),
    ),
  );
}

class _IssueCard extends ConsumerWidget {
  const _IssueCard({
    super.key,
    required this.issue,
    required this.rights,
    this.revision,
    this.standalone = false,
    this.originalScope,
  });
  final RegistryData issue;
  final RegistryAccess rights;
  final int? revision;
  final bool standalone;
  final RegistryService? originalScope;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(registryAccessProvider).value;
    if ((standalone && ref.watch(registryServiceProvider) != originalScope) ||
        !ref
            .watch(permissionStateProvider)
            .hasPermission(PermissionKey.managementCompanyRead) ||
        !rights.sameGrant(current)) {
      return _empty('Доступ изменился', 'Вернитесь в реестр.');
    }
    final house = _integer(issue['house_id']);
    final open = (issue['status'] ?? 'open') == 'open';
    final info = _Review(issue);
    final detail = info.details;
    final canAct = _canCurate(issue, rights) && revision != null;
    final assignedElsewhere =
        issue['assigned'] == true && issue['mine'] != true;
    final canImport =
        issue['batch'] != null &&
        issue['can_open_batch'] == true &&
        rights.canImport &&
        rights.source(info.source);
    final companyId = _integer(issue['company_id']);
    final stamp = _publicationTime(issue['published_at']);
    final changed = _publicationTime(issue['status_changed_at']);
    final isClosed = issue['status'] == 'resolved';
    final state = !open
        ? (isClosed ? 'Закрыто' : 'Нужны документы')
        : assignedElsewhere
        ? 'У другого куратора'
        : issue['mine'] == true
        ? 'У меня в работе'
        : 'Ждёт проверки';
    final raw = _text(issue['message']);
    final docs = detail['documents'];
    final extra = _fields({
      for (final key in [
        'basis',
        'start',
        'end',
        'from',
        'document_date',
        'issued_on',
        'terminated_on',
        'ogrn',
        'name',
      ])
        if (detail[key] != null) key: detail[key],
    });
    final canOpenHouse = house != null;
    final metadata = <String, dynamic>{
      if (canImport) 'Имя файла': issue['filename'],
      'Опубликовано': stamp,
      'Сведения на': _date(issue['as_of']),
      if (stamp.isEmpty) 'Дней с появления': issue['age_days'],
      'Номер замечания': issue['id'],
      if (raw != info.reason) 'Исходная проверка': raw,
    };
    void openHouse() => _open(
      context,
      houseId: house,
      issueId: open && canAct ? _integer(issue['id']) : null,
    );
    final cs = Theme.of(context).colorScheme;
    final showInn = info.inn.isNotEmpty && !info.title.contains(info.inn);
    final metaStyle = TextStyle(
      color: Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.25),
      fontSize: 13.5,
      height: 1.4,
    );
    final linkStyle = TextButton.styleFrom(
      foregroundColor: _accentText(context),
      padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 8),
      minimumSize: const Size(0, 40),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      alignment: Alignment.centerLeft,
    );
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: standalone ? 12 : 2,
        vertical: 4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _panel(info.title, [
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _badge(
                  state,
                  isClosed ? Colors.teal : AppTheme.orange(context),
                ),
                if (info.contextLine.isNotEmpty)
                  Text(info.contextLine, style: metaStyle),
                if (showInn) Text('ИНН\u00A0${info.inn}', style: metaStyle),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.description_outlined,
                    size: 18,
                    color: _accentText(context),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    info.origin,
                    style: _strong.copyWith(fontSize: 14),
                  ),
                ),
              ],
            ),
            if (info.parent['row'] != null)
              _rowMeta(
                context,
                'Начало раздела лицензии в Excel · строка ${info.parent['row']}',
              ),
            if (info.affected > 0)
              _rowMeta(
                context,
                'Строки домов с тем же замечанием по лицензии · ${info.affected}',
              ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 16,
              runSpacing: 2,
              children: [
                if (canImport)
                  TextButton.icon(
                    style: linkStyle,
                    onPressed: () =>
                        _open(context, importId: _integer(issue['batch'])),
                    icon: const Icon(Icons.folder_open_outlined, size: 18),
                    label: Text('Открыть загрузку № ${issue['batch']}'),
                  ),
                if (companyId != null)
                  TextButton.icon(
                    style: linkStyle,
                    onPressed: () => _open(context, companyId: companyId),
                    icon: const Icon(Icons.business_rounded, size: 18),
                    label: const Text('Открыть УК'),
                  ),
                TextButton.icon(
                  style: linkStyle,
                  onPressed: () => _dialog<void>(
                    context,
                    AlertDialog(
                      title: const Text('Об источнике'),
                      content: SingleChildScrollView(
                        child: SizedBox(
                          width: 480,
                          child: _values(context, {
                            'Источник': info.document,
                            if (info.line.isNotEmpty)
                              'Место в файле': info.line,
                            ...metadata,
                          }),
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Закрыть'),
                        ),
                      ],
                    ),
                  ),
                  icon: const Icon(Icons.info_outline, size: 18),
                  label: const Text('Об источнике'),
                ),
              ],
            ),
          ]),
          _panel('Что проверить', [
            Text(info.reason, style: _strong.copyWith(fontSize: 16)),
            if (info.fromLicense)
              _rowMeta(
                context,
                'Эта проверка появилась у дома из-за сведений в разделе лицензии.',
              ),
            if (info.isSummary && info.summary.isNotEmpty) ...[
              _gap,
              _SummaryValues(info),
            ],
            if (extra.isNotEmpty || docs is List && docs.isNotEmpty) ...[
              _gap,
              _values(context, {
                ...extra,
                if (docs is List && docs.isNotEmpty)
                  'Документы': docs.join(', '),
              }),
            ],
            for (final key in ['before', 'after'])
              if (detail[key] != null) ...[
                _gap,
                Text(
                  key == 'before'
                      ? 'Прежнее значение'
                      : 'Предложение источника',
                  style: _strong,
                ),
                if (detail[key] is Map)
                  _values(context, _fields(_map(detail[key])))
                else
                  SelectableText(_text(detail[key])),
              ],
            _gap,
            Text(
              info.advice,
              style: const TextStyle(fontSize: 14, height: 1.4),
            ),
            if (info.isSummary)
              _rowMeta(
                context,
                'В этой сводке нет адресов. Уточнение итогов само по себе не меняет УК домов.',
              ),
            if (canImport &&
                rights.allows('originals') &&
                rights.territories.isEmpty &&
                !info.missing &&
                {'gji', 'docx'}.contains(info.source) &&
                _integer(issue['row']) != null)
              Wrap(
                spacing: 8,
                children: [
                  for (final number in <int>{
                    _integer(issue['row'])!,
                    ?_integer(info.parent['row']),
                  })
                    TextButton.icon(
                      onPressed: () {
                        final owner = ref.read(registryServiceProvider);
                        _dialog<void>(
                          context,
                          _ReviewEvidence(
                            rights: rights,
                            owner: owner,
                            info: info,
                            number: number,
                          ),
                        );
                      },
                      icon: const Icon(Icons.table_view_outlined, size: 18),
                      label: Text(
                        number == issue['row']
                            ? 'Сверить со строкой $number'
                            : 'Раздел лицензии · строка $number',
                      ),
                    ),
                ],
              ),
            if (canOpenHouse) ...[
              _gap,
              _Load(
                request: registryRequest('/houses/$house'),
                builder: (r) {
                  final history = _items(
                    r['history'],
                  ).where((f) => f['void'] != true).toList();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Сейчас в реестре', style: _strong),
                      _rowMeta(context, _line(r)),
                      if (history.isNotEmpty)
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: Text(
                            'Документы по дому · ${history.length}',
                            style: _strong,
                          ),
                          children: [
                            for (final entry in history)
                              _info(
                                context,
                                '${_source(entry['source'])} · ${_evidence(entry)}',
                                icon: Icons.description_outlined,
                              ),
                          ],
                        ),
                    ],
                  );
                },
              ),
              _gap,
              FilledButton.icon(
                onPressed: openHouse,
                icon: const Icon(Icons.apartment_rounded, size: 19),
                label: const Text('Открыть дом'),
              ),
            ],
          ]),
          if (!open ||
              _text(issue['resolution']).isNotEmpty ||
              _text(issue['status_reason']).isNotEmpty)
            _panel(
              isClosed
                  ? 'Результат проверки'
                  : open
                  ? 'Почему открыли повторно'
                  : 'Почему отложили',
              [
                _values(context, {
                  'Решение': issue['resolution'],
                  if (issue['resolution'] != issue['status_reason'])
                    'Пояснение': issue['status_reason'],
                  'Дата': changed,
                }),
              ],
            ),
          _panel('Как поступить', [
            if (assignedElsewhere)
              const Text(
                'Проверку ведёт другой куратор. Вы можете посмотреть данные и документы.',
              )
            else if (!canAct)
              const Text(
                'Вам доступен просмотр. Решение сохраняет куратор с правом публикации на этой территории.',
              )
            else ...[
              if (open) ...[
                if (info.conflict)
                  const Text(
                    'Пересечение нужно разобрать по документам в карточке дома. Просто закрыть замечание нельзя.',
                  )
                else
                  const Text(
                    'Если данные проверены, запишите результат. Закрытие замечания не меняет данные реестра и УК дома.',
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (!info.conflict)
                      FilledButton.icon(
                        onPressed: () => _decision(context, 'resolve'),
                        icon: const Icon(Icons.done_rounded, size: 18),
                        label: const Text('Закрыть с пояснением'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => _decision(context, 'defer'),
                      icon: const Icon(Icons.schedule_rounded, size: 18),
                      label: const Text('Нужны документы'),
                    ),
                  ],
                ),
                _rowMeta(
                  context,
                  'Если сведений не хватает, отложите проверку. Запрос документов нужно отправить отдельно.',
                ),
                const Divider(height: 22),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _IssueClaim(
                      issue: issue,
                      rights: rights,
                      revision: revision!,
                      standalone: standalone,
                    ),
                    Text(
                      issue['mine'] == true
                          ? 'Освободите запись, чтобы её мог проверить другой куратор.'
                          : 'Закрепите проверку за собой, если продолжите позже.',
                      style: _muted(context),
                    ),
                  ],
                ),
              ] else ...[
                Text(
                  isClosed
                      ? 'Появились новые сведения? Верните замечание в открытые.'
                      : 'Когда получите документы, верните замечание в открытые и сверьте сведения.',
                ),
                _gap,
                OutlinedButton(
                  onPressed: () => _decision(context, 'reopen'),
                  child: const Text('Открыть повторно'),
                ),
              ],
            ],
          ]),
        ],
      ),
    );
  }

  Future<void> _decision(BuildContext context, String action) async {
    final (title, notice, done) = switch (action) {
      'resolve' => (
        'Закрыть с пояснением',
        'Укажите, что вы проверили и к какому выводу пришли. Замечание перейдёт в закрытые. Данные и управление домом останутся прежними.',
        'Замечание закрыто',
      ),
      'defer' => (
        'Отложить до получения документов',
        'Укажите, каких документов не хватает. Запись перейдёт в «Нужны документы». Программа не отправит запрос и не изменит управление.',
        'Проверка отложена',
      ),
      _ => (
        'Открыть повторно',
        'Опишите полученные сведения. Запись вернётся в открытые без изменения управления домом.',
        'Замечание снова открыто',
      ),
    };
    final ok = await _dialog<bool>(
      context,
      _TextCommand(
        title: title,
        rights: rights,
        route: '/issues/${issue['id']}/$action',
        revision: revision!,
        notice: '${_Review(issue).title}\n$notice',
      ),
    );
    if (ok == true && context.mounted) {
      _toast(context, done);
      if (standalone) Navigator.pop(context);
    }
  }
}

class _SummaryValues extends StatelessWidget {
  const _SummaryValues(this.info);
  final _Review info;
  @override
  Widget build(BuildContext context) {
    final fields = [
      'G',
      'H',
      'I',
      if (info.message.contains('графе J') || info.summary['area'] != null) 'J',
    ];
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: colors.onSurface.withAlpha(10),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 5, 12, 5),
        child: Column(
          children: [
            for (final key in fields) ...[
              if (key != fields.first) const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Expanded(
                      flex: 6,
                      child: Text(
                        _summaryFields[key]!.$2,
                        style: _muted(context).copyWith(fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      flex: 5,
                      fit: FlexFit.tight,
                      child: Text(
                        info.value(key),
                        textAlign: TextAlign.right,
                        style: _strong.copyWith(
                          fontSize: 14,
                          color:
                              info.message.contains('графе $key') ||
                                  (key == 'I' && info.sum.isNotEmpty)
                              ? AppTheme.orange(context)
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// Originals are requested on demand and never mixed into the public issue list.
class _ReviewEvidence extends ConsumerWidget {
  const _ReviewEvidence({
    required this.rights,
    required this.owner,
    required this.info,
    required this.number,
  });
  final RegistryAccess rights;
  final RegistryService owner;
  final _Review info;
  final int number;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(registryAccessProvider).value;
    final access = ref.watch(permissionStateProvider);
    if (ref.watch(registryServiceProvider) != owner ||
        current == null ||
        !rights.sameGrant(current) ||
        !current.source(info.source) ||
        !current.allows('originals') ||
        current.territories.isNotEmpty ||
        !access.hasPermission(PermissionKey.managementCompanyRead)) {
      return AlertDialog(
        title: const Text('Доступ изменился'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Закрыть'),
          ),
        ],
      );
    }
    final word = info.source == 'docx';
    return _tableDialog(context, 'Строка $number в ${word ? 'Word' : 'Excel'}', [
      Expanded(
        child: _Load(
          request: registryRequest('/imports/${info.row['batch']}/rows', {
            'row_number': number,
            if (word && info.territory.isNotEmpty) 'sheet': info.territory,
          }),
          builder: (data) {
            final matches = _items(
              data['items'],
            ).where((r) => _integer(r['row']) == number).toList();
            if (matches.length != 1) {
              return _empty(
                'Строка не определена однозначно',
                'Откройте загрузку и сверьте документ вручную.',
              );
            }
            final row = matches.single;
            final values = {
              ..._map(row['values']),
              for (final e in _map(row['inherited']).entries)
                e.key: _map(e.value)['value'],
            };
            final parsed = _map(row['parsed']);
            final license = _map(parsed['licenses']);
            final events = _items(license['events']);
            final fields = word
                ? {
                    'C': 'Организация',
                    'D': 'ИНН',
                    for (final e in _summaryFields.entries) e.key: e.value.$2,
                  }
                : {
                    if (parsed.containsKey('companies') ||
                        license.isNotEmpty ||
                        info.address.isEmpty ||
                        info.parent['row'] == number) ...{
                      'E': 'Организация',
                      'B': 'ИНН',
                      'C': 'Тип организации',
                      'P': 'ОГРН или ОГРНИП',
                      'Q': 'Номер лицензии',
                      'R': 'Дата регистрации',
                      for (final k in [
                        'X',
                        'Y',
                        'Z',
                        'AA',
                        'AB',
                        'AC',
                        'AD',
                        'AE',
                      ])
                        if (_text(values[k]).isNotEmpty) k: 'Продление',
                    },
                    if (info.address.isNotEmpty &&
                        info.row['row'] == number) ...{
                      'AF': 'Муниципалитет',
                      'AG': 'Населённый пункт',
                      'AH': 'Улица',
                      'AI': 'Дом',
                      'AL': 'Дата включения',
                      'AM': 'Дата исключения',
                      'AN': 'Основание исключения',
                    },
                  };
            return ListView(
              children: [
                Text(
                  _text(info.row['filename'], info.document),
                  style: _muted(context),
                ),
                if (word)
                  _rowMeta(
                    context,
                    'Номер строки учитывает заголовки таблицы.',
                  ),
                _gap,
                _panel(
                  word
                      ? _text(row['territory'], 'Данные из Word')
                      : _text(row['sheet'], 'Данные из Excel'),
                  [
                    _values(context, {
                      for (final e in fields.entries)
                        '${e.value} · ${e.key}': _text(
                          values[e.key],
                          'Не заполнено',
                        ),
                    }),
                  ],
                ),
                for (final event in events)
                  _panel('Сведения о лицензии · строка ${event['row']}', [
                    _values(context, {
                      for (final e in _map(event['values']).entries)
                        switch (e.key) {
                          'AO' => 'Дата прекращения · AO',
                          'AP' => 'Основание прекращения · AP',
                          'AQ' => 'Дата решения суда · AQ',
                          'AR' => 'Основание решения · AR',
                          'AS' => 'Номер решения · AS',
                          _ => 'Графа ${e.key}',
                        }: e.value,
                    }),
                  ]),
                _info(
                  context,
                  'Значения показаны из загруженного файла. По ним можно проверить замечание, но сам файл здесь не редактируется.',
                ),
              ],
            );
          },
        ),
      ),
    ]);
  }
}
