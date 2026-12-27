import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/location_models.dart';
import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../services/permission_service.dart';
import 'management_registry_screen.dart';
import 'map_link_dialog.dart';
import 'map_registry.dart';
import 'registry_service.dart';

String _day(Object? value) =>
    (value ?? '').toString().split('T').first.split('-').reversed.join('.');

class HouseManagement extends ConsumerStatefulWidget {
  const HouseManagement(this.location, {super.key, this.collapsible = true, this.sourceOnly = false});
  final SavedLocationResponse location;
  final bool collapsible;
  final bool sourceOnly;

  @override
  ConsumerState<HouseManagement> createState() => _HouseManagementState();
}

class _HouseManagementState extends ConsumerState<HouseManagement> {
  static const _duration = Duration(milliseconds: 180);
  bool _expanded = false;

  @override
  void didUpdateWidget(HouseManagement oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location.id != widget.location.id) _expanded = false;
  }

  @override
  Widget build(BuildContext context) {
    final location = widget.location;
    final colors = Theme.of(context).colorScheme;
    final permissions = ref.watch(permissionStateProvider);
    final allowed = readsRegistryMap(permissions);
    final map = allowed ? ref.watch(registryMapProvider) : null;
    final snapshot = widget.sourceOnly ? map?.sources : map;
    final original = snapshot?.byLocation[location.id];
    final source = snapshot?.assignmentSource(location);
    final item = source == null
        ? original
        : snapshot?.displayAssignment(location.id, card: location);
    final rawGis = item?['gis'] as RegistryData?;
    // The comparison widget can also launch a link confirmation, independent
    // of editLocationId. Allow that only on the actual source record.
    final gis = source != null && rawGis?['can_confirm_same_house'] == true
        ? {...rawGis!, 'can_confirm_same_house': false}
        : rawGis;
    final offline = allowed && ref.watch(isOfflineProvider);
    final eligible =
        location.id > 0 && !{'ZHD', 'BLOCK'}.contains(location.gisHouseKind);
    final canEditLocal =
        allowed &&
        eligible &&
        !offline &&
        permissions.hasPermission(PermissionKey.savedLocationUpdate);
    // A linked neighbour is evidence for display, never a write target.
    final canLink = source == null && canEditLocal;
    final canEditGis =
        canEditLocal &&
        snapshot != null &&
        !snapshot.cached &&
        location.gisHouseKind == 'MKD';
    final grant = allowed && !offline
        ? ref.watch(registryAccessProvider)
        : null;
    final access = grant != null && !grant.isLoading && !grant.hasError
        ? grant.value
        : null;
    final hid = item?['id'] as int?;
    final canAssign =
        source == null &&
        eligible &&
        snapshot != null &&
        !snapshot.cached &&
        access?.canAssign == true;
    final canDecide = canAssign && hid != null && access!.canDecideFor(item!);
    final company =
        (snapshot == null
                ? location.managementCompanyName
                : snapshot.company(location))
            ?.trim() ??
        '';
    final gisName = snapshot?.gisCompanyFallback(location);
    final fromGis = gisName != null;
    final placementCard = gis?.containsKey('gis_placement') == true;
    final archivedAssociation =
        gis?['gis_placement'] == 'absent' &&
        gis?['gis_placement_original']?['gis_only_association'] == true;
    final association = fromGis && gis?['gis_only_association'] == true;
    final simple = placementCard && (association || archivedAssociation);
    final reviewedHouse = RegistryGisCard.reviewedHouseId(gis);
    final offerLink = hid == null && !association && reviewedHouse == null;
    final unconfirmed = registryGisUnconfirmed(gis);
    final matched = RegistryGisCard.addressOnly(gis) || unconfirmed;
    final conflict =
        !association &&
        (item?['match'] == 'conflict' ||
            gis?['link_status'] == 'conflict' ||
            RegistryGisCandidate.available(gis));
    final archivedName = archivedAssociation && company.isEmpty
        ? (gis?['gis_placement_original']?['gis_company_name'] ?? '')
              .toString()
              .trim()
        : '';
    final name = archivedName.isNotEmpty ? archivedName : gisName ?? company;
    final manualGis = gis?['gis_source'] == 'manual';
    final title = archivedName.isNotEmpty
        ? 'По прежним сведениям ГИС ЖКХ'
        : association && placementCard
        ? 'Управление домом'
        : fromGis
        ? manualGis
              ? 'ГИС ЖКХ · уточнено вручную'
              : 'По выгрузке ГИС ЖКХ'
        : switch (item?['basis']) {
            'license_registry' => 'Реестр лицензий',
            'competition' => 'Конкурс',
            'temporary_order' => 'Временное управление',
            'association' => 'Решение собственников',
            _ when hid != null => 'Управляющая организация',
            _ when !allowed => 'УК / УО',
            _ when snapshot == null || snapshot.revision == 0 =>
              'УО · локальные сведения',
            _ => 'Управляющая организация',
          };
    final reason = switch (item?['match']) {
      'unlinked' => 'Привязка снята в вашей организации.',
      'changed' => 'Адрес изменился. Проверьте прежнюю привязку.',
      'ambiguous' ||
      'conflict' => 'Адрес или код совпал неоднозначно. Проверьте привязку.',
      _ => 'Дом не сопоставлен с общим реестром.',
    };
    var note = (item?['note'] ?? '').toString();
    if (matched) {
      // The GIS card already explains the missing appointment. Keep the end date.
      note = note
          .replaceFirst('Текущее управление не подтверждено.', '')
          .trim();
    }
    if (name.isNotEmpty && note.startsWith('$name. ')) {
      note = note.substring(name.length + 2);
    }
    final hasGisCard =
        gis != null || (snapshot != null && location.gisHouseKind == 'MKD');
    // Associations already have their own organisation and document sections.
    final collapsible =
        widget.collapsible &&
        allowed &&
        !simple &&
        (!offline ||
            hasGisCard ||
            note.isNotEmpty ||
            item?['auto_renew'] == true);
    final showDetails = !collapsible || _expanded;
    final text = Theme.of(context).textTheme;
    Future<void> open({bool edit = false, int? id}) async {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              ManagementRegistryScreen(houseId: id ?? hid, editInitially: edit),
        ),
      );
      if (context.mounted) reloadRegistryMap(ref);
    }

    Future<void> link({bool assign = false}) async {
      if (await chooseRegistryLink(
            context,
            ref,
            location,
            hid,
            assignAfterLink: assign,
          ) &&
          context.mounted) {
        reloadRegistryMap(ref);
      }
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: AnimatedSize(
        alignment: Alignment.topCenter,
        duration: _duration,
        curve: Curves.easeOutCubic,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.apartment_rounded, color: colors.primary, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DefaultTextStyle(
                        style: text.labelMedium!.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                        child: Wrap(
                          children: [
                            if (!fromGis && hid != null && name.isNotEmpty)
                              const Text('По документам · '),
                            Text(title),
                          ],
                        ),
                      ),
                      Text(
                        name.isEmpty
                            ? (hid != null ? 'Не подтверждена' : 'Не указана')
                            : name,
                        style: text.titleSmall,
                      ),
                    ],
                  ),
                ),
                if (name.isNotEmpty)
                  IconButton(
                    tooltip: simple
                        ? 'Скопировать название организации'
                        : 'Скопировать название УК',
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: name));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            association
                                ? 'Название скопировано'
                                : 'УК скопирована',
                          ),
                        ),
                      );
                    },
                  ),
                if (collapsible)
                  Semantics(
                    expanded: _expanded,
                    child: IconButton(
                      key: const Key('house-management-toggle'),
                      tooltip: _expanded
                          ? 'Скрыть подробности управления'
                          : 'Показать подробности управления',
                      onPressed: () => setState(() => _expanded = !_expanded),
                      icon: AnimatedRotation(
                        turns: _expanded ? 0.5 : 0,
                        duration: _duration,
                        curve: Curves.easeOutCubic,
                        child: Icon(
                          Icons.expand_more_rounded,
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (source != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'С реестром связана вторая запись ГИС № $source. Сверка ниже относится к ней.',
                  style: text.bodyMedium,
                ),
              ),
            if (showDetails &&
                fromGis &&
                !association &&
                reviewedHouse == null &&
                !matched &&
                !conflict)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  hid == null
                      ? canLink
                            ? 'Управление по документам не подтверждено. Свяжите дом с реестром, чтобы проверить организацию.'
                            : 'Управление по документам не подтверждено. Для сверки нужна связь дома с реестром.'
                      : 'Управление по документам не подтверждено.',
                  style: text.bodyMedium,
                ),
              )
            else if (showDetails &&
                !simple &&
                offerLink &&
                !matched &&
                (!conflict || gis == null) &&
                allowed &&
                snapshot != null &&
                snapshot.revision > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(reason, style: text.bodyMedium),
              ),
            if (hasGisCard &&
                (showDetails || placementCard || gis == null)) ...[
              const SizedBox(height: 10),
              RegistryGisCard(
                gis:
                    gis ??
                    {
                      'location_id': location.id,
                      'gis_number': location.gisUniqueNumber,
                      'can_set_gis_placement': true,
                      'gis_placement': 'unknown',
                      'gis_placement_source': 'none',
                      'reason': hid == null
                          ? 'Нет подтверждённой связи с реестром.'
                          : 'Нет исходных сведений ГИС ЖКХ.',
                    },
                onMap: true,
                showComparison: showDetails,
                editLocationId: canEditGis && source == null
                    ? location.id
                    : null,
                gisNameInHeader: fromGis || archivedName.isNotEmpty,
              ),
            ],
            if (source != null && original?['gis'] is RegistryData)
              ExpansionTile(
                dense: true,
                shape: const Border(),
                collapsedShape: const Border(),
                tilePadding: EdgeInsets.zero,
                title: Text(
                  'Основная запись ГИС № ${location.gisUniqueNumber}',
                  style: text.labelLarge,
                ),
                children: [
                  RegistryGisCard(
                    gis: original!['gis'] as RegistryData,
                    onMap: true,
                    editLocationId: canEditGis ? location.id : null,
                    showReport: false,
                  ),
                ],
              ),
            if (showDetails &&
                note.isNotEmpty &&
                !simple &&
                !association &&
                !unconfirmed)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(note, style: text.bodyMedium),
              ),
            // The server's note already contains the order date and renewal.
            // Keep the structured fallback for a partial or older map snapshot.
            if (showDetails &&
                item?['auto_renew'] == true &&
                (note.isEmpty || item?['contract_end'] == null))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.update_rounded, size: 19, color: colors.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        registryTemporaryTerm(item!),
                        style: text.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            if (allowed &&
                (offline || snapshot?.cached == true || snapshot == null))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  snapshot == null
                      ? 'Актуальные сведения реестра не получены.'
                      : 'Сохранённые данные на ${_day(snapshot.day)}. Возможны изменения.',
                  style: text.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            if (showDetails &&
                !simple &&
                canAssign &&
                offerLink &&
                !canLink &&
                !conflict)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Найдите дом в общем реестре, чтобы назначить УО. Для связи с вашей картой нужно право изменения локальной карточки.',
                  style: text.bodySmall,
                ),
              ),
            if (showDetails && allowed && !offline) ...[
              if (simple)
                ExpansionTile(
                  title: Text(
                    'Документы об управлении',
                    style: text.labelLarge,
                  ),
                  dense: true,
                  shape: const Border(),
                  collapsedShape: const Border(),
                  tilePadding: EdgeInsets.zero,
                  expandedAlignment: Alignment.centerLeft,
                  children: [
                    if (hid != null)
                      TextButton(
                        onPressed: () => open(),
                        child: const Text('Основание и история'),
                      ),
                    if (access?.source('association') == true &&
                        ((hid == null && canAssign && canLink) || canDecide))
                      TextButton(
                        onPressed: () =>
                            hid == null ? link(assign: true) : open(edit: true),
                        child: const Text('Указать решение собственников'),
                      ),
                    if (hid == null &&
                        !(access?.source('association') == true &&
                            canAssign &&
                            canLink))
                      Text(
                        'Управление товариществом или кооперативом отражается отдельно от лицензий УК.',
                        style: text.bodySmall,
                      ),
                  ],
                )
              else
                Wrap(
                  spacing: 8,
                  children: [
                    if (canLink && offerLink)
                      FilledButton.tonalIcon(
                        onPressed: () => link(),
                        icon: const Icon(Icons.link_rounded, size: 18),
                        label: Text(
                          conflict ? 'Проверить привязку' : 'Связать с домом',
                        ),
                      ),
                    TextButton(
                      onPressed: () => open(id: reviewedHouse),
                      child: Text(
                        reviewedHouse != null
                            ? 'Открыть дом в реестре'
                            : hid != null
                            ? 'Основание и история'
                            : canAssign && !canLink
                            ? 'Найти дом в реестре'
                            : 'Открыть реестр',
                      ),
                    ),
                    if (item?['company_id'] is int)
                      TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ManagementRegistryScreen(
                              companyId: item!['company_id'] as int,
                            ),
                          ),
                        ),
                        child: const Text('Карточка УО'),
                      ),
                    if (!conflict &&
                        hid == null &&
                        reviewedHouse == null &&
                        canAssign &&
                        canLink)
                      TextButton(
                        onPressed: () => link(assign: true),
                        child: Text(
                          association && access?.source('association') == true
                              ? 'Указать решение собственников'
                              : 'Назначить УО',
                        ),
                      ),
                    if (!conflict && canDecide)
                      FilledButton.tonalIcon(
                        onPressed: () => open(edit: true),
                        icon: const Icon(Icons.business_outlined, size: 18),
                        label: Text(
                          association && access.source('association')
                              ? 'Указать решение собственников'
                              : item['company_id'] == null && company.isEmpty
                              ? 'Назначить УО'
                              : 'Изменить управление',
                        ),
                      ),
                    if (canLink &&
                        (hid != null || reviewedHouse != null) &&
                        !registryGisPossible(gis))
                      TextButton(
                        onPressed: () => link(),
                        child: Text(RegistryGisCard.linkAction(gis)),
                      ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }
}
