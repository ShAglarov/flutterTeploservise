part of 'management_registry_screen.dart';

enum _RegistryTask { houses, companies, map, imports, issues, gis }

/// Keep the four destinations visible. A small screen can wrap them, while
/// secondary tools have their own scroller with explicit mouse controls.
class _RegistryNavigation extends StatelessWidget {
  const _RegistryNavigation({
    required this.tabs,
    required this.current,
    required this.onSelect,
    required this.tools,
    required this.issueCount,
  });
  final List<_Section> tabs;
  final _Section current;
  final ValueChanged<_Section> onSelect;
  final List<Widget> tools;
  final int? issueCount;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
    return LayoutBuilder(
      builder: (context, box) {
        final inline = box.maxWidth >= (tabs.length * 122 + 360) * scale;
        final width = inline
            ? (tabs.length * 126.0 * scale).clamp(280.0, box.maxWidth * .66)
            : box.maxWidth;
        final cols = width / scale < 87 * tabs.length ? 2 : tabs.length;
        final icons = width / scale >= cols * 122;
        final destinations = Container(
          width: width,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: colors.onSurface.withAlpha(13),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var start = 0; start < tabs.length; start += cols)
                Row(
                  children: [
                    for (final item in tabs.skip(start).take(cols))
                      Expanded(
                        flex: cols == 2
                            ? 10
                            : switch (item) {
                                _Section.houses => 8,
                                _Section.organizations => 13,
                                _Section.imports => 10,
                                _Section.issues => 13,
                              },
                        child: Semantics(
                          selected: item == current,
                          child: TextButton(
                            onPressed: () => onSelect(item),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.standard,
                              backgroundColor: item == current
                                  ? _accentText(context).withAlpha(30)
                                  : null,
                              foregroundColor: item == current
                                  ? _accentText(context)
                                  : colors.onSurfaceVariant,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                                vertical: 6,
                              ),
                              textStyle: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(
                                    fontSize: 13,
                                    fontWeight: item == current
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (icons) ...[
                                  Icon(item.icon, size: 17),
                                  const SizedBox(width: 6),
                                ],
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      item.title,
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                                if (item == _Section.issues &&
                                    (issueCount ?? 0) > 0) ...[
                                  const SizedBox(width: 5),
                                  Semantics(
                                    label: 'Открытые замечания · $issueCount',
                                    child: Icon(
                                      Icons.circle,
                                      size: 7,
                                      color: AppTheme.orange(context),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        );
        final toolWidth =
            (inline ? box.maxWidth - width - 12 : box.maxWidth) / scale;
        final bar = _RegistryTools(
          compact: toolWidth < 150 * tools.length,
          children: tools,
        );
        if (inline) {
          return Row(
            children: [
              destinations,
              const SizedBox(width: 12),
              Expanded(child: bar),
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [destinations, bar],
        );
      },
    );
  }
}

class _RegistryTools extends StatefulWidget {
  const _RegistryTools({required this.children, required this.compact});
  final List<Widget> children;
  final bool compact;
  @override
  State<_RegistryTools> createState() => _RegistryToolsState();
}

class _RegistryToolsState extends State<_RegistryTools> {
  final controller = ScrollController();
  bool left = false, right = false;

  void _edges() {
    if (!mounted ||
        !controller.hasClients ||
        !controller.position.hasContentDimensions) {
      return;
    }
    final pos = controller.position;
    final before = pos.extentBefore > 1, after = pos.extentAfter > 1;
    if (left != before || right != after) {
      setState(() {
        left = before;
        right = after;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    controller.addListener(_edges);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Widget _arrow(bool back) => IconButton(
    tooltip: back ? 'Предыдущие инструменты' : 'Другие инструменты',
    icon: Icon(back ? Icons.chevron_left : Icons.chevron_right, size: 22),
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints(minWidth: 34, minHeight: 40),
    onPressed: () {
      final position = controller.position;
      final delta = position.viewportDimension * (back ? -.82 : .82);
      controller.animateTo(
        (position.pixels + delta).clamp(0.0, position.maxScrollExtent),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (left) _arrow(true),
        Expanded(
          key: const ValueKey('registry-tools'),
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (_) {
              WidgetsBinding.instance.addPostFrameCallback((_) => _edges());
              return false;
            },
            child: SingleChildScrollView(
              controller: controller,
              scrollDirection: Axis.horizontal,
              child: TextButtonTheme(
                data: TextButtonThemeData(
                  style: TextButton.styleFrom(
                    foregroundColor: _accentText(context),
                    padding: EdgeInsets.symmetric(
                      horizontal: widget.compact ? 5 : 10,
                    ),
                    minimumSize: const Size(0, 40),
                    visualDensity: VisualDensity.standard,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                child: Row(children: widget.children),
              ),
            ),
          ),
        ),
        if (right) _arrow(false),
      ],
    );
  }
}

class _RegistryGuide extends ConsumerWidget {
  const _RegistryGuide({required this.rights});
  final RegistryAccess rights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final permissions = ref.watch(permissionStateProvider);
    final local = permissions.hasPermission(PermissionKey.savedLocationRead);
    final version = ref.watch(registryRevisionProvider);
    final info = version.value;
    final sources = _map(info?['sources']);
    final ink = _accentText(context);
    Widget task(
      _RegistryTask choice,
      IconData icon,
      String label,
      String hint,
    ) {
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        minLeadingWidth: 24,
        horizontalTitleGap: 10,
        leading: Icon(icon, size: 21, color: ink),
        title: Text(label, style: _strong),
        subtitle: Text(hint, style: _muted(context)),
        trailing: const Icon(Icons.chevron_right_rounded, size: 19),
        onTap: () => Navigator.pop(context, choice),
      );
    }

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
      child: SizedBox(
        width: 540,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 12, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Что вы хотите сделать?',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const CloseButton(),
                ],
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(right: 6, top: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      task(
                        _RegistryTask.houses,
                        Icons.apartment_rounded,
                        'Найти УК по адресу',
                        'Укажите улицу и номер. В карточке дома указаны организация, основание и срок управления.',
                      ),
                      task(
                        _RegistryTask.companies,
                        Icons.business_rounded,
                        'Посмотреть дома компании',
                        'Найдите организацию по названию, ИНН или лицензии и откройте её список домов.',
                      ),
                      if (local) ...[
                        task(
                          _RegistryTask.map,
                          Icons.map_outlined,
                          'Показать дома моей карты',
                          'Только адреса реестра, сопоставленные с карточками вашей организации.',
                        ),
                        task(
                          _RegistryTask.gis,
                          Icons.compare_arrows_rounded,
                          'Сравнить УК с ГИС ЖКХ',
                          'Сверьте дома каждой УК с вашей выгрузкой ГИС ЖКХ. Видно, каких домов нет в выгрузке, где УК не указана или указана другая.',
                        ),
                      ],
                      if (rights.canImport)
                        task(
                          _RegistryTask.imports,
                          Icons.upload_file_rounded,
                          rights.canUpload
                              ? 'Загрузить реестр или продолжить сверку'
                              : 'Посмотреть журнал загрузок',
                          rights.canUpload
                              ? 'Выберите файл или откройте начатую загрузку. Для файлов с домами сначала сверьте адреса, затем проверьте назначения УК.'
                              : 'Доступ к загрузке файлов зависит от источника и территории.',
                        ),
                      if (rights.canImport || rights.allows('curate'))
                        task(
                          _RegistryTask.issues,
                          Icons.fact_check_outlined,
                          'Проверить замечания к данным',
                          'Программа отмечает пропуски и расхождения. Выберите источник и откройте запись, чтобы увидеть причину и порядок проверки.',
                        ),
                      const Divider(),
                      const Text('Кто видит изменения', style: _strong),
                      const SizedBox(height: 5),
                      Text(
                        'Опубликованные сведения об УК и основании управления видят все организации. '
                        'Характеристики домов и ручные привязки остаются у вашей организации.',
                        style: _muted(context),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        [
                          if (!rights.canWrite)
                            'У вас доступ только для чтения общего реестра.'
                          else if (!rights.canPublish)
                            'Ваш допуск не включает публикацию.'
                          else if (rights.canAssign)
                            'Для ручного назначения откройте дом и выберите «Изменить управление».',
                          'Сотрудник с правом публикации и допуском ГЖИ может указать ТСЖ, ТСН или кооператив вручную без номера лицензии.',
                          if (rights.territories.isNotEmpty)
                            'Ваши территории — ${rights.territories.join(', ')}.',
                          'Право изменять общий реестр выдаёт только суперадминистратор.',
                        ].join(' '),
                        style: _muted(context),
                      ),
                      if (rights.canUpload) ...[
                        const SizedBox(height: 8),
                        Text(
                          'При новой сверке учитываются ручные привязки, сохранённые при публикации или завершении проверки. Черновики в новую сверку не попадут.',
                          style: _muted(context),
                        ),
                      ],
                      const Divider(),
                      const Text('Данные реестра', style: _strong),
                      const SizedBox(height: 8),
                      if (version.hasError)
                        Text(
                          'Не удалось получить дату обновления.',
                          style: _muted(context),
                        )
                      else if (info == null)
                        _busy()
                      else
                        _values(context, {
                          'Версия': info['revision'],
                          if (info['updated_at'] != null)
                            'Опубликовано': _publicationTime(
                              info['updated_at'],
                            ),
                          for (final entry in sources.entries)
                            _source(entry.key): entry.value == null
                                ? 'Дата не указана'
                                : _date(entry.value),
                          if (rights.allows('curate'))
                            'Открытые замечания': info['open_issues'],
                        }),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
