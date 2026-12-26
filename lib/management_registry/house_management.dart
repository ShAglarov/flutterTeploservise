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

class HouseManagement extends ConsumerWidget {
  const HouseManagement(this.location, {super.key});
  final SavedLocationResponse location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final permissions = ref.watch(permissionStateProvider);
    final allowed = readsRegistryMap(permissions);
    final snapshot = ref.watch(registryMapProvider);
    final item = snapshot?.byLocation[location.id];
    final gis = item?['gis'] as RegistryData?;
    final offline = allowed && ref.watch(isOfflineProvider);
    final eligible =
        location.id > 0 && !{'ZHD', 'BLOCK'}.contains(location.gisHouseKind);
    final canLink =
        allowed &&
        eligible &&
        !offline &&
        permissions.hasPermission(PermissionKey.savedLocationUpdate);
    final grant = allowed && !offline
        ? ref.watch(registryAccessProvider)
        : null;
    final access = grant != null && !grant.isLoading && !grant.hasError
        ? grant.value
        : null;
    final hid = item?['id'] as int?;
    final canAssign =
        eligible &&
        snapshot != null &&
        !snapshot.cached &&
        access?.canAssign == true;
    final canDecide = canAssign && hid != null && access!.canDecideFor(item!);
    final name =
        (snapshot == null
                ? location.managementCompanyName
                : snapshot.company(location))
            ?.trim() ??
        '';
    final problem = snapshot?.discrepancy(location.id) == true;
    final title = switch (item?['basis']) {
      'license_registry' => 'Реестр лицензий',
      'competition' => 'Конкурс',
      'temporary_order' => 'Временное управление',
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
    if (name.isNotEmpty && note.startsWith('$name. ')) {
      note = note.substring(name.length + 2);
    }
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

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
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
                      Text(
                        title,
                        style: text.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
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
                    tooltip: 'Скопировать название УК',
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: name));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('УК скопирована')),
                      );
                    },
                  ),
              ],
            ),
            if (note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(note, style: text.bodyMedium),
              ),
            // The server's note already contains the order date and renewal.
            // Keep the structured fallback for a partial or older map snapshot.
            if (item?['auto_renew'] == true &&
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
                snapshot != null &&
                snapshot.revision > 0 &&
                hid == null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(reason, style: text.bodyMedium),
              ),
            if (gis != null ||
                (allowed &&
                    snapshot != null &&
                    location.gisHouseKind == 'MKD')) ...[
              const SizedBox(height: 10),
              Semantics(
                liveRegion: true,
                container: true,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: problem
                        ? colors.errorContainer
                        : colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: DefaultTextStyle(
                    style: text.bodySmall!.copyWith(
                      color: problem
                          ? colors.onErrorContainer
                          : colors.onSurfaceVariant,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              problem
                                  ? Icons.warning_amber_rounded
                                  : gis?['status'] == 'match'
                                  ? Icons.check_circle_outline
                                  : Icons.info_outline,
                              color: problem
                                  ? colors.onErrorContainer
                                  : colors.onSurfaceVariant,
                              size: 19,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                problem
                                    ? 'не размещен в ГИС ЖКХ'
                                    : gis?['status'] == 'match'
                                    ? 'УО совпадает с ГИС ЖКХ'
                                    : 'Сверка не выполнена',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (gis?['status'] != 'match')
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              gis?['reason'] ??
                                  (hid == null
                                      ? 'Нет подтверждённой связи с реестром.'
                                      : 'Нет исходных сведений ГИС ЖКХ.'),
                            ),
                          ),
                        if ((gis?['gis_company_name'] ?? '')
                            .toString()
                            .isNotEmpty)
                          Text('УО в ГИС ЖКХ — ${gis?['gis_company_name']}'),
                        if ((gis?['gis_inn'] ?? '').toString().isNotEmpty)
                          Text('ИНН в ГИС ЖКХ — ${gis?['gis_inn']}'),
                        if ((gis?['gis_ogrn'] ?? '').toString().isNotEmpty)
                          Text('ОГРН в ГИС ЖКХ — ${gis?['gis_ogrn']}'),
                        if (gis?['gis_date'] != null)
                          Text('Выгрузка на ${_day(gis?['gis_date'])}')
                        else if (gis != null && gis['status'] != 'unchecked')
                          const Text('Дата выгрузки не указана'),
                        if (gis?['gis_imported_on'] != null)
                          Text('Загружено ${_day(gis?['gis_imported_on'])}'),
                      ],
                    ),
                  ),
                ),
              ),
            ],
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
            if (canAssign && hid == null && !canLink)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Найдите дом в общем реестре, чтобы назначить УО. Для связи с вашей картой нужно право изменения локальной карточки.',
                  style: text.bodySmall,
                ),
              ),
            if (allowed && !offline)
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => open(),
                    child: Text(
                      hid != null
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
                  if (canDecide || canAssign && canLink && hid == null)
                    FilledButton.tonalIcon(
                      onPressed: () =>
                          hid == null ? link(assign: true) : open(edit: true),
                      icon: const Icon(Icons.business_outlined, size: 18),
                      label: Text(
                        hid == null ||
                                item?['company_id'] == null && name.isEmpty
                            ? 'Назначить УО'
                            : 'Изменить управление',
                      ),
                    ),
                  if (canLink)
                    TextButton(
                      onPressed: () => link(),
                      child: Text(
                        hid == null ? 'Связать с домом' : 'Проверить привязку',
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
