part of 'management_registry_screen.dart';

String _terminationDetails(RegistryData row) {
  final act = _map(row['termination']);
  return [
    _doc(act),
    _text(act['issuer']),
    _text(act['document_url']),
  ].where((s) => s.isNotEmpty).join(' · ');
}

String _cardLine(Iterable<String> parts) =>
    parts.where((s) => s.isNotEmpty).join(' · ');

Widget _rowMeta(BuildContext context, String text, {IconData? icon}) {
  if (text.isEmpty) return const SizedBox.shrink();
  final style = _muted(context);
  final label = Text(text, style: style);
  return Padding(
    padding: const EdgeInsets.only(top: 3),
    child: icon == null
        ? label
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2, right: 5),
                child: Icon(icon, size: 14, color: style.color),
              ),
              Expanded(child: label),
            ],
          ),
  );
}

Widget _houseBadges(
  BuildContext context,
  RegistryData h, {
  bool onMap = false,
}) {
  final caution = AppTheme.orange(context);
  final status = h['status'];
  return Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      if (status == 'confirmed') ...[
        if (_bases.containsKey(h['basis']))
          _badge(_basis(h), _color(context, h)),
        _badge('Подтверждено', Colors.teal),
      ] else if (status == 'basis_review')
        _badge('Основание уточняется', caution)
      else if (status == 'conflict')
        _badge('На проверке', caution)
      else
        _badge(
          'Нет подтверждения',
          Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      if (h['in_registry'] == true && h['basis'] != 'license_registry')
        _badge('Есть в реестре', Colors.teal),
      if (h['prolonged'] == true) _badge('Пролонгировано', Colors.teal),
      if (h['missing'] == true) _badge('Нет повторного подтверждения', caution),
      if (h['future'] == true)
        _badge('Есть будущее назначение', AppTheme.accent(context)),
      if (onMap) _badge('На карте', AppTheme.accent(context)),
    ],
  );
}

Widget _companyBadges(
  BuildContext context,
  RegistryData r,
  bool canSeeLocal, {
  String territory = '',
}) {
  final counts = _map(r['counts']);
  final accent = AppTheme.accent(context);
  final licenseCount =
      _integer(r['license_count']) ??
      (r['licenses'] is List ? _items(r['licenses']).length : null);
  return Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      if (r['archived'] == true)
        _badge('Архив УО', Theme.of(context).colorScheme.onSurfaceVariant),
      if (territory.isNotEmpty && _integer(counts['territory']) != null)
        _badge('$territory · ${counts['territory']}', accent),
      if (_integer(counts['total']) != null)
        _badge(
          territory.isNotEmpty
              ? 'Домов по республике · ${counts['total']}'
              : 'Домов · ${counts['total']}',
          territory.isNotEmpty
              ? Theme.of(context).colorScheme.onSurfaceVariant
              : accent,
        ),
      if (licenseCount != null) _badge('Лицензий · $licenseCount', accent),
      if (canSeeLocal && _integer(counts['mine']) != null)
        _badge(
          territory.isNotEmpty
              ? 'Всего на карте · ${counts['mine']}'
              : 'На карте · ${counts['mine']}',
          Colors.teal,
        ),
      if ((_integer(counts['basis_review']) ?? 0) > 0)
        _badge(
          'Основание уточняется · ${counts['basis_review']}',
          AppTheme.orange(context),
        ),
    ],
  );
}

Widget _importHeading(BuildContext context, RegistryData row) {
  final status = row['status'];
  final blocked =
      row['source'] == 'admin' &&
      (status == 'review' || status == 'addresses') &&
      _map(row['admin_validation'])['blocked'] == true;
  final color = switch (status) {
    _ when blocked => AppTheme.red(context),
    'failed' => AppTheme.red(context),
    'stale' => AppTheme.orange(context),
    'published' => Colors.teal,
    'reverted' ||
    'cancelled' ||
    'unchanged' ||
    'duplicate' => Theme.of(context).colorScheme.onSurfaceVariant,
    _ => AppTheme.accent(context),
  };
  final progress = _integer(_map(row['stats'])['progress']);
  final label = switch (status) {
    _ when blocked => 'Исправьте файл ОМС',
    'reverted' => 'Выпуск отменён',
    'processing' when progress != null =>
      'Обработка · ${progress.clamp(0, 100)} %',
    _ => _stages[status] ?? _text(status, 'Статус уточняется'),
  };
  return Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 4,
    children: [
      Text(
        'Загрузка № ${row['id']}',
        style: _muted(context).copyWith(fontWeight: FontWeight.w600),
      ),
      _badge(label, color),
    ],
  );
}

class _RegistryRow extends StatelessWidget {
  const _RegistryRow({
    required this.section,
    required this.row,
    required this.selected,
    required this.canSeeLocal,
    required this.onTap,
    this.territory,
  });
  final _Section section;
  final RegistryData row;
  final bool selected;
  final bool canSeeLocal;
  final VoidCallback onTap;
  final String? territory;

  List<Widget> _house(BuildContext context) {
    final h = row;
    final period = _map(h['selected_period']);
    final houseTerritory = _text(h['territory']);
    final description = switch (h['status']) {
      'conflict' => 'В источниках указаны разные УК',
      'unknown' => 'На эту дату нет действующего назначения',
      _ => _name(h),
    };
    return [
      Text(
        description,
        style: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 14,
          height: 1.3,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      const SizedBox(height: 6),
      _houseBadges(
        context,
        h,
        onMap: canSeeLocal && (h['location_ids'] as List?)?.isNotEmpty == true,
      ),
      _rowMeta(
        context,
        _cardLine([
          if (!_text(h['address']).contains(houseTerritory)) houseTerritory,
          _doc(h),
          if (h['auto_renew'] == true && h['start'] != null)
            'с ${_date(h['start'])}'
          else
            _period(h),
          if (h['confirmed_as_of'] != null)
            'Сведения на ${_date(h['confirmed_as_of'])}',
        ]),
      ),
      // A filtered record can be expired, disputed, or not effective yet.
      // It must never supply the current company or its basis.
      if (period.isNotEmpty && h['status'] != 'conflict')
        _rowMeta(
          context,
          _cardLine([
            'Период по фильтру',
            _text(period['company_name']),
            _basis(period),
            _period(period),
          ]),
          icon: Icons.event_outlined,
        ),
    ];
  }

  List<Widget> _company(BuildContext context) {
    final counts = _map(row['counts']);
    final byBasis = [
      for (final basis in _bases.entries)
        if ((_integer(counts[basis.key]) ?? 0) > 0)
          '${basis.value} · ${counts[basis.key]}',
    ];
    return [
      _companyBadges(context, row, canSeeLocal, territory: _text(territory)),
      if (byBasis.isNotEmpty)
        _rowMeta(
          context,
          _cardLine([
            if (_text(territory).isNotEmpty) 'По республике',
            ...byBasis,
          ]),
        ),
      _rowMeta(
        context,
        _cardLine([
          _text(row['legal_form']),
          if (row['inn'] != null) 'ИНН ${row['inn']}',
          if (row['ogrn'] != null) 'ОГРН ${row['ogrn']}',
          _text(row['license_status']),
          if (row['as_of'] != null) 'Сведения на ${_date(row['as_of'])}',
        ]),
      ),
    ];
  }

  List<Widget> _import(BuildContext context) {
    final dateStyle = _muted(context).copyWith(fontSize: 12, height: 1.35);
    return [
      _rowMeta(
        context,
        _cardLine([
          _source(row['source']),
          if (row['history_only'] == true) 'Только история',
          _text(row['territory']),
          _text(row['author']),
        ]),
        icon: row['source'] == 'docx'
            ? Icons.description_outlined
            : Icons.table_chart_outlined,
      ),
      Wrap(
        spacing: 10,
        children: [
          if (_text(row['as_of']).isNotEmpty)
            Text('Сведения на ${_date(row['as_of'])}', style: dateStyle),
          if (_text(row['created_at']).isNotEmpty)
            Text(
              'Загружено ${_publicationTime(row['created_at'])}',
              style: dateStyle,
            ),
        ],
      ),
    ];
  }

  List<Widget> _issue(BuildContext context) {
    final review = _Review(row);
    final linked = review.parent['row'];
    return [
      if (review.contextLine.isNotEmpty) _rowMeta(context, review.contextLine),
      const SizedBox(height: 6),
      Text(
        review.reason,
        style: const TextStyle(
          fontSize: 14,
          height: 1.35,
          fontWeight: FontWeight.w500,
        ),
      ),
      if (linked != null)
        _rowMeta(context, 'Начало раздела лицензии в Excel · строка $linked'),
      const SizedBox(height: 7),
      Wrap(
        spacing: 6,
        runSpacing: 5,
        children: [
          if (row['assigned'] == true)
            _badge(
              row['mine'] == true ? 'У меня в работе' : 'У другого куратора',
              Colors.teal,
            ),
          if (row['status'] != null && row['status'] != 'open')
            _badge(
              row['status'] == 'resolved' ? 'Закрыто' : 'Нужны документы',
              AppTheme.accent(context),
            ),
          _badge(review.origin, _accentText(context)),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final (title, hint) = switch (section) {
      _Section.houses => (
        _text(row['address'], 'Адрес уточняется'),
        'Открыть карточку дома',
      ),
      _Section.organizations => (
        _text(row['name'], 'Организация № ${row['id']}'),
        'Открыть карточку организации',
      ),
      _Section.imports => (
        _text(row['filename'], 'Файл без названия'),
        'Открыть загрузку',
      ),
      _Section.issues => (
        _Review(row).title,
        'Открыть причину и порядок проверки',
      ),
    };
    final accent = AppTheme.accent(context);
    return Semantics(
      button: true,
      selected: selected,
      hint: hint,
      child: Material(
        color: selected ? accent.withAlpha(19) : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(13, 10, 9, 10),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  width: 3,
                  color: selected ? accent : Colors.transparent,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (section == _Section.imports) ...[
                  _importHeading(context, row),
                  const SizedBox(height: 5),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: _strong.copyWith(
                          color: selected ? _accentText(context) : null,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Tooltip(
                      message: hint,
                      excludeFromSemantics: true,
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 21,
                        color: selected
                            ? accent
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ...switch (section) {
                  _Section.houses => _house(context),
                  _Section.organizations => _company(context),
                  _Section.imports => _import(context),
                  _Section.issues => _issue(context),
                },
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A candidate with different identifiers must not look like the assignment
/// of the current map card. Only offer navigation, never an implicit link.
class RegistryGisCandidate extends ConsumerWidget {
  const RegistryGisCandidate(this.gis, {super.key});
  final RegistryData gis;
  static bool available(RegistryData? gis) =>
      gis?['candidate_house_id'] is int &&
      !(gis?['house_id'] is int &&
          const {'matched', 'manual'}.contains(gis?['link_status'])) &&
      gis?['gis_only_association'] != true &&
      gis?['same_house_confirmed'] != true;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final location = gis['candidate_location_id'];
    final name = _text(gis['candidate_company_name']);
    final number = _text(gis['candidate_number']);
    final document = switch (gis['candidate_basis']) {
      'competition' => 'Конкурс · протокол',
      'temporary_order' => 'Временное управление · постановление',
      'association' => 'Решение собственников · протокол',
      _ => 'Лицензия',
    };
    final gisNumber = _text(gis['candidate_gis_number']);
    if (gis['same_house_confirmed'] == true) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Две карточки одного дома',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              'Связь подтверждена вручную в вашей организации. У каждой карточки свои характеристики.${gisNumber.isNotEmpty ? ' Вторая карточка · ГИС № $gisNumber.' : ''}',
            ),
            if (location is int &&
                !ref.watch(isOfflineProvider) &&
                ref.read(registryMapTargetProvider).show != null)
              TextButton.icon(
                onPressed: () => openRegistryLocation(context, ref, location),
                icon: const Icon(Icons.map_outlined, size: 18),
                label: const Text('Открыть вторую карточку'),
              ),
          ],
        ),
      );
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: colors.outlineVariant),
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: DefaultTextStyle(
        style: theme.textTheme.bodyMedium!.copyWith(color: colors.onSurface),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Похожий адрес в реестре',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(_text(gis['candidate_address'])),
            if (gisNumber.isNotEmpty) Text('ГИС № $gisNumber'),
            if (name.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('По этому адресу управляет $name'),
              if (number.isNotEmpty)
                Text(
                  '$document ${number.startsWith('№') ? number : '№ $number'}',
                ),
            ],
            const SizedBox(height: 6),
            const Text('Для текущей карточки это назначение не подтверждено.'),
            if (!ref.watch(isOfflineProvider)) ...[
              TextButton.icon(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => ManagementRegistryScreen(
                      houseId: gis['candidate_house_id'] as int,
                    ),
                  ),
                ),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Открыть дом в реестре'),
              ),
              if (location is int &&
                  ref.read(registryMapTargetProvider).show != null)
                TextButton.icon(
                  onPressed: () => openRegistryLocation(context, ref, location),
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('Открыть привязанный дом'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Two distinct source records. Never substitute the other name in the first
/// record or count it as a discrepancy before the user confirms the pair.
class RegistryPossibleGisMatch extends ConsumerWidget {
  const RegistryPossibleGisMatch(
    this.gis, {
    this.reportStyle = false,
    super.key,
  });
  final RegistryData gis;
  final bool reportStyle;
  static String explanation(RegistryData row) {
    final ogrn = _text(row['possible_gis_ogrn']);
    return ogrn.isNotEmpty && ogrn == _text(row['expected_ogrn'])
        ? 'ОГРН совпадает с реестром. Коды ФИАС разные.'
        : 'УК совпадает с реестром. Коды ФИАС разные.';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final alternate = gis['possible_location_id'];
    final online = !ref.watch(isOfflineProvider);
    final rights = ref.watch(permissionStateProvider);
    final canCompare =
        online &&
        gis['can_confirm_same_house'] == true &&
        alternate is int &&
        alternate != gis['location_id'] &&
        gis['location_id'] is int &&
        gis['house_id'] is int &&
        rights.hasPermission(PermissionKey.savedLocationRead) &&
        rights.hasPermission(PermissionKey.savedLocationUpdate) &&
        rights.hasPermission(PermissionKey.managementCompanyRead);
    Future<void> compareAction() async {
      final saved = await confirmPossibleRegistryLink(context, ref, gis);
      if (!saved || !context.mounted) return;
      reloadRegistryMap(ref);
      ref.invalidate(registryGisReportProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Связь второй карточки подтверждена. Сверка обновляется.',
          ),
        ),
      );
    }

    if (reportStyle) {
      final isDark = theme.brightness == Brightness.dark;
      final accent = AppTheme.accent(context);
      final orange = AppTheme.orange(context);
      final neutralHeaderInk = Color.lerp(
        colors.onSurface,
        colors.onSurfaceVariant,
        0.2,
      )!;
      final accentHeaderInk = isDark
          ? const Color(0xFF9CD1FF)
          : const Color(0xFF0055B8);
      final noticeIconInk = isDark
          ? orange
          : Color.lerp(orange, colors.onSurface, 0.28)!;
      Widget recordCard({
        required String label,
        required Object? number,
        required Object? address,
        required Object? company,
        Object? ogrn,
        required IconData icon,
        required bool highlighted,
      }) {
        final headerInk = highlighted ? accentHeaderInk : neutralHeaderInk;
        final hasCompany = _text(company).isNotEmpty;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
          decoration: BoxDecoration(
            color: highlighted
                ? accent.withAlpha(isDark ? 30 : 15)
                : (isDark
                      ? colors.surfaceContainerHigh
                      : colors.surfaceContainerLow),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: highlighted
                  ? accent.withAlpha(isDark ? 125 : 90)
                  : colors.outlineVariant.withAlpha(isDark ? 150 : 195),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(icon, size: 15, color: headerInk),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      [
                        label,
                        if (_text(number).isNotEmpty) 'ГИС № $number',
                      ].join(' · '),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: headerInk,
                        height: 1.3,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
              if (_text(address).isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  _text(address),
                  style: TextStyle(
                    fontSize: 13.5,
                    color: colors.onSurface,
                    height: 1.35,
                  ),
                ),
              ],
              const SizedBox(height: 3),
              Text(
                _text(company, 'УК не указана'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                  color: hasCompany
                      ? colors.onSurface
                      : Color.lerp(
                          colors.onSurface,
                          colors.onSurfaceVariant,
                          0.32,
                        ),
                ),
              ),
              if (_text(ogrn).isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  'ОГРН $ogrn',
                  style: TextStyle(
                    fontSize: 13,
                    color: Color.lerp(
                      colors.onSurface,
                      colors.onSurfaceVariant,
                      0.2,
                    ),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        );
      }

      final linkedCard = recordCard(
        label: 'Связана с реестром',
        number: gis['gis_number'],
        address: gis['address'],
        company: gis['gis_company_name'],
        icon: Icons.link_rounded,
        highlighted: false,
      );
      final similarCard = recordCard(
        label: 'Похожая запись',
        number: gis['possible_gis_number'],
        address: gis['possible_gis_address'],
        company: gis['possible_gis_name'],
        ogrn: gis['possible_gis_ogrn'],
        icon: Icons.compare_arrows_rounded,
        highlighted: true,
      );
      final showEditorHint =
          !canCompare &&
          online &&
          !rights.hasPermission(PermissionKey.savedLocationUpdate);
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, box) => box.maxWidth >= 600
                  ? IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: linkedCard),
                          const SizedBox(width: 12),
                          Expanded(child: similarCard),
                        ],
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        linkedCard,
                        const SizedBox(height: 10),
                        similarCard,
                      ],
                    ),
            ),
            if (canCompare) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: accent.withAlpha(isDark ? 24 : 14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: accent.withAlpha(isDark ? 95 : 65)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(
                            Icons.info_outline_rounded,
                            size: 17,
                            color: accentHeaderInk,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Сравните обе записи. Подтверждайте связь, только если это один дом.',
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                              color: colors.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.compare_arrows_rounded, size: 18),
                      label: const Text('Сравнить записи'),
                      onPressed: compareAction,
                    ),
                  ],
                ),
              ),
            ] else if (showEditorHint) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: orange.withAlpha(isDark ? 30 : 20),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: orange.withAlpha(isDark ? 125 : 100),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.info_outline_rounded,
                        size: 17,
                        color: noticeIconInk,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Попросите редактора карты сравнить записи.',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (online &&
                alternate is int &&
                ref.read(registryMapTargetProvider).show != null) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () =>
                      openRegistryLocation(context, ref, alternate),
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('Открыть похожую запись на карте'),
                ),
              ),
            ],
          ],
        ),
      );
    }

    Widget record(
      String label,
      Object? number,
      Object? address,
      Object? company,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          [label, if (_text(number).isNotEmpty) 'ГИС № $number'].join(' · '),
          style: theme.textTheme.labelLarge?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        if (_text(address).isNotEmpty) Text(_text(address)),
        Text(_text(company, 'УК не указана'), style: _strong),
      ],
    );
    return Container(
      margin: const EdgeInsets.only(top: 8),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: colors.outlineVariant),
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: DefaultTextStyle(
        style: theme.textTheme.bodyMedium!.copyWith(color: colors.onSurface),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            record(
              'Связана с реестром',
              gis['gis_number'],
              gis['address'],
              gis['gis_company_name'],
            ),
            const Divider(height: 20),
            record(
              'Похожая запись',
              gis['possible_gis_number'],
              gis['possible_gis_address'],
              gis['possible_gis_name'],
            ),
            if (_text(gis['possible_gis_ogrn']).isNotEmpty)
              Text('ОГРН ${gis['possible_gis_ogrn']}'),
            const SizedBox(height: 8),
            if (canCompare) ...[
              const Text(
                'Сравните обе записи. Подтверждайте связь, только если это один дом.',
              ),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.compare_arrows_rounded, size: 18),
                label: const Text('Сравнить записи'),
                onPressed: compareAction,
              ),
            ] else if (online &&
                !rights.hasPermission(PermissionKey.savedLocationUpdate))
              const Text('Попросите редактора карты сравнить записи.'),
            if (online &&
                alternate is int &&
                ref.read(registryMapTargetProvider).show != null)
              TextButton.icon(
                onPressed: () => openRegistryLocation(context, ref, alternate),
                icon: const Icon(Icons.map_outlined, size: 18),
                label: const Text('Открыть похожую запись на карте'),
              ),
          ],
        ),
      ),
    );
  }
}

/// One comparison for a house on the tenant's map or in the shared register.
/// The server decides whether the export covers the address. A missing link
/// alone never means the house is absent from GIS.
class RegistryGisCard extends ConsumerWidget {
  const RegistryGisCard({
    required this.gis,
    this.assignedCompany,
    this.onMap = false,
    this.gisNameInHeader = false,
    this.showComparison = true,
    this.showReport = true,
    this.editLocationId,
    super.key,
  });

  final RegistryData gis;
  final String? assignedCompany;
  final int? editLocationId;
  final bool onMap, gisNameInHeader, showComparison, showReport;

  static const reviewLabel = 'ОГРН совпадает с реестром';

  // The other card owns the appointment. Use this ID for navigation only.
  static int? reviewedHouseId(RegistryData? gis) => switch (gis) {
    {
      'link_status': 'unmatched',
      'status': 'unchecked',
      'gis_source': 'export',
      'gis_ogrn': String(isNotEmpty: true),
      'company_review': {
        'house_id': final int id,
        'gis_number': String(isNotEmpty: true),
      },
    }
        when id > 0 && gis['house_id'] == null =>
      id,
    _ => null,
  };

  static String linkAction(RegistryData? gis) => reviewedHouseId(gis) != null
      ? 'Настройки связи'
      : gis?['same_house_confirmed'] == true && gis?['status'] != 'match'
      ? 'Проверить или снять связь'
      : 'Изменить привязку';

  static String companyAction(RegistryData gis) => gis['gis_source'] == 'manual'
      ? 'Изменить уточнение'
      : gis['status'] == 'match' || reviewedHouseId(gis) != null
      ? 'Сведения об УК в ГИС'
      : 'Уточнить УК в ГИС';

  // An expired period does not invalidate the address match.
  static bool addressOnly(RegistryData? gis) =>
      gis != null &&
      gis['gis_only_association'] != true &&
      gis['status'] == 'unchecked' &&
      gis['registry_status'] == 'unknown' &&
      const {'matched', 'manual'}.contains(gis['link_status']);

  static String addressLabel(RegistryData gis) => gis['link_status'] == 'manual'
      ? 'Адрес сопоставлен вручную'
      : 'Адрес сопоставлен';

  static String assignmentReason(RegistryData gis) {
    // Keep details about a future period, without repeating the address badge.
    final reason = _text(
      gis['reason'],
    ).replaceFirst(RegExp(r'^Адрес сопоставлен\.\s*'), '');
    return _text(reason, 'В реестре нет действующего назначения на сегодня.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lid = editLocationId ?? (onMap ? null : gis['location_id'] as int?);
    final canReview =
        lid != null &&
        lid > 0 &&
        !ref.watch(isOfflineProvider) &&
        ref.watch(
          permissionStateProvider.select(
            (p) =>
                p.hasPermission(PermissionKey.savedLocationRead) &&
                p.hasPermission(PermissionKey.managementCompanyRead) &&
                p.hasPermission(PermissionKey.savedLocationUpdate),
          ),
        );
    final editId = canReview ? lid : null;
    final comparison = showComparison ? _comparison(context, ref, editId) : null;
    if (!gis.containsKey('gis_placement')) {
      return comparison ?? const SizedBox.shrink();
    }
    return _GisPlacementCard(
      gis: gis,
      editId: editId,
      nameInHeader: gisNameInHeader,
      onMap: onMap,
      showReport: showReport,
      comparison: comparison,
    );
  }

  Widget _comparison(BuildContext context, WidgetRef ref, int? lid) {
    final colors = Theme.of(context).colorScheme;
    final manual = gis['gis_source'] == 'manual';
    final status = manual && gis['manual_action'] == 'missing'
        ? 'missing'
        : gis['status'];
    final association = gis['gis_only_association'] == true;
    final matched = addressOnly(gis);
    final unconfirmed = registryGisUnconfirmed(gis);
    final possible = registryGisPossible(gis);
    final conflict =
        !association &&
        (gis['link_status'] == 'conflict' ||
            RegistryGisCandidate.available(gis));
    final placed = status == 'match';
    final reviewed = reviewedHouseId(gis) != null;
    final recordLabel = registryGisRecordLabel(gis);
    final pending =
        recordLabel != null && gis['other_record_kind'] != 'identified';
    final issue = gisIssueLabels.containsKey(status) && !pending;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final issueAccent = isDark
        ? const Color(0xFFFF7A73)
        : const Color(0xFFB91C1C);
    final foreground = colors.onSurface;
    final keyColor = Color.lerp(
      colors.onSurface,
      colors.onSurfaceVariant,
      0.22,
    );
    final reason = matched
        ? assignmentReason(gis)
        : _text(gis['reason'], switch (status) {
            _ when unconfirmed => gisUnconfirmedReason,
            _ when possible =>
              'Проверьте, относятся ли две записи ГИС ЖКХ к одному дому.',
            _ when conflict =>
              'Сверьте адрес и идентификаторы дома на карте и в реестре.',
            _ when association =>
              'Для ТСЖ, ТСН и кооперативов связь с реестром лицензий не требуется.',
            'absent' => 'Дома нет в выгрузке ГИС ЖКХ по этой территории.',
            'missing' =>
              'Дом есть в выгрузке, но управляющая организация не указана.',
            'mismatch' =>
              'Управляющая организация в выгрузке отличается от указанной в документах.',
            _ => 'Недостаточно данных для сверки.',
          });
    final actual = _text(gis['gis_company_name']);
    final expected = _text(gis['company_name'], assignedCompany ?? '');
    final date = _date(gis['gis_date']);
    final imported = _date(gis['gis_imported_on']);
    final legacy = const {
      'legacy',
      'legacy_snapshot',
    }.contains(gis['gis_source']);
    final source = switch (gis['gis_source']) {
      'manual' => 'Уточнено вручную в вашей организации',
      'export' => 'Выгрузка вашей организации · Объекты жилищного фонда',
      _ when legacy => 'Архивная выгрузка вашей организации',
      _ => 'Выгрузка вашей организации',
    };
    final hasExport =
        placed ||
        issue ||
        actual.isNotEmpty ||
        date.isNotEmpty ||
        imported.isNotEmpty ||
        legacy ||
        const {'direct', 'snapshot', 'export'}.contains(gis['gis_source']);
    final values = <String, String>{
      if (!onMap && !possible && gis['location_id'] != null)
        'На моей карте': _text(gis['address']),
      if (recordLabel != null)
        'Номер этой записи ГИС': _text(gis['gis_number']),
      if (!onMap || status == 'mismatch') 'УО по документам': expected,
      'ИНН по документам': _text(gis['expected_inn']),
      if (!gisNameInHeader && !possible && actual.isNotEmpty)
        'УО в ГИС ЖКХ': actual,
      'ИНН в ГИС ЖКХ': _text(gis['gis_inn']),
      'ОГРН в ГИС ЖКХ': _text(gis['gis_ogrn']),
    }..removeWhere((_, value) => value.isEmpty);

    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: issue
              ? AppTheme.red(context).withAlpha(isDark ? 38 : 22)
              : unconfirmed
              ? AppTheme.orange(context).withAlpha(22)
              : colors.surfaceContainerHigh,
          border: issue
              ? Border.all(
                  color: AppTheme.red(context).withAlpha(isDark ? 175 : 130),
                  width: 1.25,
                )
              : unconfirmed
              ? Border.all(color: AppTheme.orange(context).withAlpha(90))
              : null,
          borderRadius: BorderRadius.circular(12),
        ),
        child: DefaultTextStyle(
          style: Theme.of(
            context,
          ).textTheme.bodySmall!.copyWith(color: foreground, height: 1.4),
          child: LayoutBuilder(
            builder: (context, box) {
              final stackValues =
                  box.maxWidth <
                  290 * MediaQuery.textScalerOf(context).scale(1);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          issue || unconfirmed
                              ? Icons.warning_amber_rounded
                              : placed
                              ? Icons.check_circle_outline
                              : Icons.info_outline,
                          color: issue
                              ? issueAccent
                              : placed
                              ? AppTheme.green(context)
                              : unconfirmed
                              ? AppTheme.orange(context)
                              : foreground,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          switch (status) {
                            _ when issue => gisIssueLabels[status]!,
                            _ when possible => gisPossibleLabel,
                            _ when unconfirmed => gisUnconfirmedLabel,
                            _ when recordLabel != null => recordLabel,
                            'match' =>
                              gis.containsKey('gis_placement')
                                  ? 'Организация совпадает с документами'
                                  : 'Размещен в ГИС ЖКХ',
                            _ when reviewed => reviewLabel,
                            _ when matched => addressLabel(gis),
                            _ when conflict => 'Нужно проверить привязку',
                            _ when manual && association =>
                              'УК по данным ручной проверки',
                            _ when association =>
                              gisNameInHeader
                                  ? 'Дом указан в выгрузке ГИС ЖКХ'
                                  : 'По выгрузке ГИС ЖКХ',
                            _ =>
                              gis.containsKey('gis_placement')
                                  ? 'Управление домом'
                                  : 'Сверка не выполнена',
                          },
                          style: TextStyle(
                            color: issue ? issueAccent : foreground,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  if (unconfirmed &&
                      const {'manual', 'matched'}.contains(gis['link_status']))
                    Text(addressLabel(gis)),
                  if (recordLabel != null) Text(gis['other_record_note']),
                  if (pending && _text(gis['other_gis_address']).isNotEmpty)
                    Text('Адрес второй записи · ${gis['other_gis_address']}'),
                  if (placed && !gis.containsKey('gis_placement'))
                    const Text('УО совпадает с ГИС ЖКХ')
                  else if (possible)
                    Text(RegistryPossibleGisMatch.explanation(gis))
                  else if (!placed &&
                      !pending &&
                      reason != gis['other_record_note'])
                    Text(reason),
                  if (placed &&
                      _text(gis['reason']).isNotEmpty &&
                      reason != gis['other_record_note'])
                    Text(reason),
                  if (possible) RegistryPossibleGisMatch(gis),
                  if (gis['house_merge'] == null &&
                      (RegistryGisCandidate.available(gis) ||
                          gis['same_house_confirmed'] == true))
                    RegistryGisCandidate(gis),
                  if (values.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    for (final entry in values.entries)
                      if (onMap)
                        Text('${entry.key} — ${entry.value}')
                      else if (stackValues)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.key,
                                style: TextStyle(
                                  color: keyColor,
                                  fontSize: 12.5,
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 1),
                              SelectableText(
                                entry.value,
                                style: TextStyle(
                                  color: foreground,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 4,
                                child: Text(
                                  entry.key,
                                  style: TextStyle(color: keyColor),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 7,
                                child: SelectableText(
                                  entry.value,
                                  style: TextStyle(
                                    color: foreground,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                  if (hasExport &&
                      (!gis.containsKey('gis_placement') ||
                          manual ||
                          gisPlacementManual(gis) ||
                          legacy)) ...[
                    const SizedBox(height: 8),
                    Text(
                      source,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (manual && date.isNotEmpty)
                      Text('Проверено $date')
                    else if (date.isNotEmpty)
                      Text(
                        onMap
                            ? 'Выгрузка на $date'
                            : 'Сверка с выгрузкой ГИС ЖКХ на $date.',
                      )
                    else if (imported.isEmpty)
                      const Text('Дата выгрузки не указана'),
                    if (imported.isNotEmpty) Text('Загружено $imported'),
                  ],
                  if (gis['manual_updated_export'] == true)
                    const Text(
                      'Поступила новая выгрузка. Проверьте, актуально ли уточнение.',
                    ),
                  if (lid != null)
                    TextButton.icon(
                      key: Key('gis-manual-card-$lid'),
                      style: TextButton.styleFrom(
                        foregroundColor: foreground,
                        padding: EdgeInsets.zero,
                        alignment: Alignment.centerLeft,
                      ),
                      onPressed: () async {
                        if (await showGisManualDialog(context, lid) &&
                            context.mounted) {
                          reloadRegistryMap(ref);
                          ref.invalidate(registryGisReportProvider);
                          ref.invalidate(registryPageProvider);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Сведения сохранены. Обновляем сверку с ГИС ЖКХ.',
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.fact_check_outlined, size: 18),
                      label: Text(companyAction(gis)),
                    ),
                  // The report itself opens both kinds of house cards. Do not
                  // push another copy of that report onto the same stack.
                  if (showReport &&
                      !ref.watch(isOfflineProvider) &&
                      !ref.exists(registryGisReportProvider))
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: issue ? issueAccent : foreground,
                        padding: EdgeInsets.zero,
                        alignment: Alignment.centerLeft,
                      ),
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => const RegistryGisReportScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.compare_arrows_rounded, size: 18),
                      label: const Text('Сверка по всем домам'),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Detail extends ConsumerStatefulWidget {
  const _Detail({
    super.key,
    required this.section,
    required this.id,
    required this.rights,
    this.asOf,
    this.knownAt,
    this.territory,
    this.editInitially = false,
    this.reviewRequest,
    this.issueId,
  });
  final _Section section;
  final _ReviewRequest? reviewRequest;
  final int id;
  final RegistryAccess rights;
  final String? asOf, knownAt, territory;
  final bool editInitially;
  final int? issueId;
  @override
  ConsumerState<_Detail> createState() => _DetailState();
}

class _DetailState extends ConsumerState<_Detail> {
  bool opened = false;
  @override
  Widget build(BuildContext context) {
    final granted = ref.watch(permissionStateProvider);
    final canSeeLocal =
        granted.hasPermission(PermissionKey.savedLocationRead) &&
        granted.hasPermission(PermissionKey.managementCompanyRead);
    final route =
        '${widget.section.route}/${widget.id}${widget.section == _Section.imports ? '/preview' : ''}';
    return _Load(
      request: registryRequest(route, {
        'as_of': ?widget.asOf,
        'known_at': ?widget.knownAt,
      }),
      builder: (data) {
        if (widget.section == _Section.organizations) {
          return _CompanyCard(
            canSeeLocal: canSeeLocal,
            row: data,
            rights: widget.rights,
            asOf: widget.asOf,
            knownAt: widget.knownAt,
            territory: widget.territory,
          );
        }
        if (widget.section == _Section.imports) {
          return _ImportCard(
            row: data,
            rights: widget.rights,
            reviewRequest: widget.reviewRequest,
          );
        }
        final issues = _items(data['issues']);
        final chosenIssue = issues
            .where((e) => e['id'] == widget.issueId)
            .firstOrNull;
        final conflict = data['status'] == 'conflict';
        final assigned = _integer(data['company_id']);
        final local = (data['location_ids'] as List? ?? const [])
            .map(_integer)
            .whereType<int>()
            .toList();
        final history = _items(data['history']);
        final present = widget.asOf == null && widget.knownAt == null;
        final comparisons = present && canSeeLocal
            ? _items(data['gis'])
            : const <RegistryData>[];
        final association =
            data['status'] == 'unknown' &&
            comparisons.any((gis) => gis['gis_only_association'] == true);
        final matched =
            comparisons.any(RegistryGisCard.addressOnly) ||
            comparisons.any(registryGisUnconfirmed);
        final allowed = present && _canDecide(widget.rights, data);
        if (widget.editInitially && !opened) {
          opened = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (allowed) {
              _editHouse(context, widget.rights, data, issue: chosenIssue);
            } else {
              _toast(context, 'Изменение управления для этого дома недоступно');
            }
          });
        }
        return _page(context, [
          _panel(_text(data['address'], 'Дом № ${widget.id}'), [
            Text(
              [
                _text(data['territory']),
                widget.asOf == null ? 'На сегодня' : 'На ${_date(widget.asOf)}',
                if (widget.knownAt != null)
                  'Было известно на ${_date(widget.knownAt)}',
                if (data['revision'] != null) 'Версия ${data['revision']}',
              ].where((s) => s.isNotEmpty).join(' · '),
              style: _muted(context),
            ),
            _gap,
            if (!association && !matched) _houseBadges(context, data),
            if (!conflict && assigned != null)
              Tooltip(
                message: 'Открыть карточку организации',
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: _accentText(context),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    alignment: Alignment.centerLeft,
                  ),
                  onPressed: () => _open(
                    context,
                    companyId: assigned,
                    asOf: widget.asOf,
                    knownAt: widget.knownAt,
                    territory: widget.territory,
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.business_outlined, size: 20),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_name(data), style: _strong)),
                      const Icon(Icons.chevron_right_rounded, size: 20),
                    ],
                  ),
                ),
              )
            else if (!conflict && data['status'] != 'unknown') ...[
              _gap,
              Text(_name(data), style: _strong),
            ],
            if (conflict)
              _info(
                context,
                'В документах указаны разные УК на один период. Сравните их в истории управления.',
                warning: true,
              )
            else if (data['status'] == 'basis_review')
              _info(
                context,
                'Документы указывают одну УК и разные основания управления. Сравните записи в истории.',
                warning: true,
              )
            else if (data['status'] == 'unknown' && !association && !matched)
              _info(
                context,
                data['future'] == true
                    ? 'На эту дату нет действующего назначения. Начало будущего управления указано в истории.'
                    : 'На эту дату в реестре нет действующего назначения. У дома может быть УК, сведения о которой ещё не поступили.',
              ),
            for (final gis in comparisons) ...[
              _gap,
              RegistryGisCard(
                gis: gis,
                assignedCompany: data['company_name'] as String?,
                showReport: identical(gis, comparisons.last),
              ),
            ],
            if (allowed)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: FilledButton.icon(
                  onPressed: () => _editHouse(
                    context,
                    widget.rights,
                    data,
                    issue: chosenIssue,
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(
                    conflict ? 'Разобрать расхождение' : 'Изменить управление',
                  ),
                ),
              ),
            _gap,
            _values(context, {
              'Период': _period(data),
              'Документ': _doc(data),
              'Орган': data['issuer'],
              'Условие прекращения': data['end_condition'],
              'Контроль': _date(data['control_date']),
              'Ссылка на документ': data['document_url'],
              'Источник': _source(data['source']),
              'Лицензия': data['license_number'],
              if (data['license_as_of'] != null &&
                  data['license_as_of'] != data['confirmed_as_of'])
                'В реестре на': _date(data['license_as_of']),
              'Сведения на': _date(data['confirmed_as_of']),
            }),
            if (data['source_area'] != null || data['source_year'] != null)
              _info(
                context,
                [
                  'По источнику',
                  if (data['source_area'] != null)
                    'площадь ${data['source_area']} м²',
                  if (data['source_year'] != null)
                    'год постройки ${data['source_year']}',
                  'Характеристики на вашей карте сохраняются отдельно.',
                ].join(' · '),
              ),
            if (!association &&
                !conflict &&
                (_text(data['note']).isNotEmpty ||
                    data['in_registry'] == true)) ...[
              const Text('Примечание к дому', style: _strong),
              _info(
                context,
                _text(
                  data['note'],
                  'Дом находится в реестре лицензий Республики Дагестан',
                ),
                icon: Icons.fact_check_outlined,
              ),
            ],
            if (present && data['revision'] != null)
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: () => _sendFeedback(context, data),
                    icon: const Icon(Icons.outlined_flag, size: 18),
                    label: const Text('Сообщить об ошибке'),
                  ),
                  TextButton.icon(
                    onPressed: () => _dialog<void>(
                      context,
                      _SubscriptionSettings(house: data),
                    ),
                    icon: const Icon(
                      Icons.notifications_none_rounded,
                      size: 18,
                    ),
                    label: const Text('Подписка на сроки'),
                  ),
                ],
              ),
          ]),
          if (issues.isNotEmpty && widget.rights.allows('curate'))
            _panel('На проверке', [
              for (final issue in issues)
                _info(
                  context,
                  '№ ${issue['id']} · ${_text(issue['message'])}',
                  warning: true,
                ),
            ]),
          if (canSeeLocal)
            _panel('Моя карта', [
              if (local.isEmpty)
                Text(
                  'В вашей организации дом не сопоставлен или недоступен.',
                  style: _muted(context),
                ),
              for (final id in local)
                OutlinedButton.icon(
                  onPressed: () => openRegistryLocation(context, ref, id),
                  icon: const Icon(Icons.map_outlined),
                  label: Text(
                    local.length == 1
                        ? 'Открыть на моей карте'
                        : 'Открыть мой объект № $id',
                  ),
                ),
            ]),
          _panel('История управления', [
            if (history.isEmpty)
              Text('Предыдущих решений нет.', style: _muted(context)),
            for (final entry in history) ...[
              Text(
                _text(entry['company_name'], 'Управление завершено'),
                style: _strong,
              ),
              _gap,
              _values(context, {
                'Версия': entry['revision'],
                'Основание': _bases[entry['basis']],
                'Период': entry['void'] == true ? 'Отменено' : _period(entry),
                if (entry['auto_renew'] != true &&
                    entry['contract_end'] != entry['end'])
                  'Срок по постановлению': _date(
                    entry['contract_end'],
                    end: true,
                  ),
                'Документ': _doc(entry),
                'Орган': entry['issuer'],
                'Ссылка на документ': entry['document_url'],
                'Акт о прекращении': _terminationDetails(entry),
                'Условие прекращения': entry['end_condition'],
                'Контроль': _date(entry['control_date']),
                'Источник': _source(entry['source']),
                'Сведения на': _date(entry['as_of']),
                'Опубликовано': _publicationTime(
                  entry['published_at'] ?? entry['created_at'],
                ),
                'Автор': entry['author'],
                'Ведомство': entry['organization'],
                'Решение': entry['reason'],
              }),
              if (entry != history.last) const Divider(),
            ],
          ]),
        ]);
      },
    );
  }
}
