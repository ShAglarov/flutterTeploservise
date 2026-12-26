import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/location_models.dart';
import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../services/permission_service.dart';
import '../utils/network_errors.dart';
import '../widgets/ios_ui.dart';
import 'management_registry_screen.dart';
import 'registry_service.dart';

bool _mayLink(PermissionSnapshot p) =>
    p.hasPermission(PermissionKey.savedLocationRead) &&
    p.hasPermission(PermissionKey.savedLocationUpdate) &&
    p.hasPermission(PermissionKey.managementCompanyRead);

bool _mayCreate(RegistryAccess? access) => access?.canAssign == true;

typedef _Linked = ({int? openDecision});

/// A local link, a public address and a management decision are three distinct
/// user actions. A newly published address can also match map records automatically.
Future<bool> chooseRegistryLink(
  BuildContext context,
  WidgetRef ref,
  SavedLocationResponse location,
  int? houseId, {
  bool assignAfterLink = false,
}) async {
  if (!_mayLink(ref.read(permissionStateProvider)) ||
      ref.read(isOfflineProvider) ||
      location.id <= 0) {
    return false;
  }
  final service = ref.read(registryServiceProvider);
  final result = await showDialog<_Linked>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _LinkDialog(
      service,
      location.id,
      location.name,
      houseId,
      assignAfterLink,
    ),
  );
  if (result == null ||
      !context.mounted ||
      !ref.context.mounted ||
      ref.read(registryServiceProvider) != service) {
    return false;
  }
  refreshRegistry(ref);
  if (result.openDecision != null) {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ManagementRegistryScreen(
          houseId: result.openDecision,
          editInitially: true,
        ),
      ),
    );
  }
  return true;
}

class _LinkDialog extends ConsumerStatefulWidget {
  const _LinkDialog(
    this.service,
    this.locationId,
    this.name,
    this.houseId,
    this.assignAfterLink,
  );
  final RegistryService service;
  final int locationId;
  final String name;
  final int? houseId;
  final bool assignAfterLink;
  @override
  ConsumerState<_LinkDialog> createState() => _LinkDialogState();
}

enum _Stage { search, create, link, unlink }

class _LinkDialogState extends ConsumerState<_LinkDialog> {
  static const _limit = 24;
  static const _gap = SizedBox(height: 12);
  static const _sources = {'gji': 'ГЖИ', 'admin': 'Администрация'};
  final search = TextEditingController();
  // Never seed public form fields from a tenant's location, even its name.
  final address = TextEditingController(),
      territory = TextEditingController(),
      reason = TextEditingController();
  final form = GlobalKey<FormState>();
  final scroll = ScrollController();
  Timer? timer;
  String query = '', source = '';
  String? error;
  int offset = 0;
  bool busy = false, openDecision = false, created = false, similar = true;
  _Stage stage = _Stage.search;
  RegistryData? candidate;
  int? revision, grant, previousHouseId;
  bool get creating => stage == _Stage.create;
  bool get unlinking => stage == _Stage.unlink;
  String get title => switch (stage) {
    _Stage.search => 'Связь с реестром',
    _Stage.create => 'Добавить адрес в реестр',
    _Stage.link => 'Проверить связь',
    _Stage.unlink => 'Снять связь',
  };

  @override
  void dispose() {
    timer?.cancel();
    scroll.dispose();
    for (final c in [search, address, territory, reason]) {
      c.dispose();
    }
    super.dispose();
  }

  void _move(
    _Stage next, {
    RegistryData? item,
    int? version,
    int? current,
    RegistryAccess? access,
    String? message,
    bool justCreated = false,
  }) {
    FocusScope.of(context).unfocus();
    timer?.cancel();
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      stage = next;
      if (next != _Stage.link || !justCreated) previousHouseId = current;
      candidate = item;
      revision = version;
      error = message;
      created = justCreated;
      openDecision = next == _Stage.link && widget.assignAfterLink;
      reason.clear();
      if (next == _Stage.search) {
        query = search.text.trim();
        offset = 0;
      }
      if (access != null) {
        grant = access.version;
        source = access.allows('gji') ? 'gji' : 'admin';
        address.clear();
        territory.text = access.territories.length == 1
            ? access.territories.single
            : '';
      }
    });
  }

  void _search(String value) {
    timer?.cancel();
    setState(() {
      similar = value.trim().isEmpty;
    });
    timer = Timer(const Duration(milliseconds: 320), () {
      if (!mounted) return;
      setState(() {
        query = value.trim();
        error = null;
        offset = 0;
      });
    });
  }

  bool _canDecide(RegistryAccess? access) =>
      stage == _Stage.link &&
      candidate != null &&
      access?.canDecideFor(candidate!) == true;

  bool _sameScope() =>
      widget.service == ref.read(registryServiceProvider) &&
      _mayLink(ref.read(permissionStateProvider)) &&
      !ref.read(isOfflineProvider);

  Future<void> _submit() async {
    if (busy ||
        revision == null ||
        !_sameScope() ||
        !form.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    final access = ref.read(registryAccessProvider).value;
    if (creating) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          insetPadding: const EdgeInsets.all(14),
          title: const Text('Опубликовать адрес?'),
          content: SingleChildScrollView(
            child: Text(
              '${address.text.trim()}\n${territory.text.trim()} · ${_sources[source]}\n\n'
              'Адрес увидят все организации. Совпадающие адреса на картах могут связаться автоматически. Назначение УО подтверждается отдельно.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Назад'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Опубликовать'),
            ),
          ],
        ),
      );
      if (!mounted || confirm != true || !_sameScope()) return;
      final active = ref.read(registryAccessProvider);
      if (active.isLoading ||
          active.hasError ||
          !_mayCreate(active.value) ||
          grant != active.value!.version ||
          !active.value!.allows(source) ||
          !active.value!.covers(territory.text.trim())) {
        _move(_Stage.search, message: 'Проверьте допуск и территорию.');
        return;
      }
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (creating) {
        final data = await widget.service.submit('/houses', {
          'address': address.text.trim(),
          'territory': territory.text.trim(),
          'source': source,
          'reason': reason.text.trim(),
          'revision': revision,
        }, access!);
        if (!mounted) return;
        refreshRegistry(ref);
        _move(
          _Stage.link,
          version: data['revision'],
          justCreated: true,
          item: {
            'id': data['id'] as int,
            'address': address.text.trim(),
            'territory': territory.text.trim(),
          },
        );
      } else {
        await widget.service.linkLocation(
          locationId: widget.locationId,
          houseId: unlinking ? null : candidate!['id'] as int,
          reason: reason.text,
          revision: revision!,
        );
        if (!mounted) return;
        Navigator.pop<_Linked>(context, (
          openDecision: openDecision && _canDecide(access)
              ? candidate!['id'] as int
              : null,
        ));
      }
    } catch (e) {
      if (!mounted) return;
      final status = e is DioException ? e.response?.statusCode : null;
      if (status == 409 || status == 403) {
        refreshRegistry(ref);
        _move(
          _Stage.search,
          message: status == 403
              ? 'Нет доступа. Проверьте права и территорию.'
              : 'Обновлены данные реестра. Повторите поиск, дом уже мог быть добавлен.',
        );
      } else {
        setState(() => error = humanizeError(e));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active =
        ref.watch(registryServiceProvider) == widget.service &&
        _mayLink(ref.watch(permissionStateProvider)) &&
        !ref.watch(isOfflineProvider);
    final rights = active ? ref.watch(registryAccessProvider) : null;
    final access = rights?.hasError == false ? rights?.value : null;
    final valid =
        active &&
        (!creating || (_mayCreate(access) && access!.version == grant));
    if (!valid) {
      return AlertDialog(
        title: const Text('Связь недоступна'),
        content: const Text('Проверьте подключение, организацию и свои права.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Закрыть'),
          ),
        ],
      );
    }
    return PopScope(
      canPop: !busy,
      child: Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: SizedBox(
          width: 580,
          height: 700,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (stage != _Stage.search)
                      IconButton(
                        onPressed: busy ? null : () => _move(_Stage.search),
                        tooltip: 'К поиску',
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: busy ? null : () => Navigator.pop(context),
                      tooltip: 'Закрыть',
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                if (busy) const LinearProgressIndicator(),
                Expanded(
                  child: SingleChildScrollView(
                    controller: scroll,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: AbsorbPointer(
                      absorbing: busy,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!creating) ...[
                            Text(
                              'На вашей карте · ${widget.name}',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            _gap,
                          ],
                          if (stage == _Stage.search)
                            ..._searchView(access)
                          else
                            _review(access),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _warning(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(
      text,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );

  List<Widget> _searchView(RegistryAccess? access) {
    final provider = registryPageProvider(
      registryRequest('/houses', {
        'limit': _limit,
        'offset': offset,
        if (similar && query.isEmpty) 'location_id': widget.locationId,
        if (query.isNotEmpty) 'q': query,
      }),
    );
    final data = ref.watch(provider);
    final rows = (data.value?['items'] as List? ?? const [])
        .cast<RegistryData>();
    final total = data.value?['total'] as int? ?? 0;
    final version = data.value?['revision'] as int?;
    final waiting = search.text.trim() != query || data.isLoading;
    final ready = version != null && !data.hasError && !waiting;
    // The local snapshot may still refer to the house before a merge.
    final linked = rows
        .where(
          (row) =>
              (row['location_ids'] as List?)?.contains(widget.locationId) ==
              true,
        )
        .firstOrNull;
    final current = linked?['id'] as int? ?? widget.houseId;
    final single = similar && total == 1 && rows.length == 1;
    final actions = <Widget>[
      if (current != null) ...[
        _gap,
        if (linked == null) Text('Текущая связь · дом № $current в реестре'),
        if (widget.assignAfterLink &&
            linked != null &&
            access?.canDecideFor(linked) == true)
          FilledButton(
            onPressed: !ready
                ? null
                : () =>
                      Navigator.pop<_Linked>(context, (openDecision: current)),
            child: const Text('Выбрать УК для связанного дома'),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: !ready
                ? null
                : () =>
                      _move(_Stage.unlink, version: version, current: current),
            icon: const Icon(Icons.link_off_rounded),
            label: const Text('Снять связь'),
          ),
        ),
      ],
      if (_mayCreate(access))
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: !ready
                ? null
                : () => _move(
                    _Stage.create,
                    version: version,
                    access: access,
                    current: current,
                  ),
            icon: const Icon(Icons.add_home_outlined),
            label: const Text('Добавить адрес в реестр'),
          ),
        ),
    ];
    return [
      Text(
        widget.assignAfterLink
            ? 'Сначала найдите дом в реестре. Затем можно отдельно выбрать УК и основание управления, если есть допуск.'
            : 'Здесь можно связать дом на вашей карте с его записью в реестре. УК назначают отдельно.',
      ),
      _gap,
      IosSearchBar(
        controller: search,
        hintText: 'Город, улица, номер дома',
        onChanged: _search,
        onClear: () => _search(''),
      ),
      if (search.text.trim().isEmpty)
        Wrap(
          spacing: 8,
          children: [
            for (final mode in const [true, false])
              ChoiceChip(
                label: Text(mode ? 'Похожие адреса' : 'Все дома'),
                selected: similar == mode,
                showCheckmark: false,
                onSelected: (_) {
                  timer?.cancel();
                  setState(() {
                    similar = mode;
                    query = '';
                    offset = 0;
                  });
                },
              ),
          ],
        ),
      if (error != null) _warning(error!),
      if (!single) ...actions,
      if (waiting)
        const LinearProgressIndicator()
      else if (data.hasError) ...[
        _warning(humanizeError(data.error!)),
        OutlinedButton(
          onPressed: () => refreshRegistry(ref),
          child: const Text('Повторить'),
        ),
      ] else ...[
        if (single)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              'Найден один дом',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          )
        else
          Row(
            children: [
              Expanded(
                child: Text(
                  total == 0
                      ? similar
                            ? 'Похожих адресов нет. Найдите дом по улице и номеру.'
                            : 'Адресов не найдено'
                      : '${offset + 1}–${offset + rows.length} из $total',
                ),
              ),
              IconButton(
                onPressed: offset == 0
                    ? null
                    : () => setState(() => offset -= _limit),
                tooltip: 'Назад на страницу',
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                onPressed: offset + _limit >= total
                    ? null
                    : () => setState(() => offset += _limit),
                tooltip: 'Вперёд на страницу',
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        for (final item in rows) ...[
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(item['address']),
            subtitle: Text(_summary(item, linked: item['id'] == current)),
            trailing: Icon(
              item['id'] == current
                  ? Icons.check_rounded
                  : Icons.chevron_right_rounded,
            ),
            onTap: !ready || item['id'] == current
                ? null
                : () => _move(
                    _Stage.link,
                    version: version,
                    item: item,
                    current: current,
                  ),
          ),
        ],
      ],
      if (single) ...actions,
    ];
  }

  String _summary(RegistryData row, {bool linked = false}) => [
    if (linked) 'Этот дом уже связан с вашей картой',
    if (row['territory'] is String &&
        !row['address'].toString().contains(row['territory'] as String))
      row['territory'],
    row['match_reason'],
    if ((row['merged_count'] as int? ?? 0) > 0)
      'Варианты адреса объединены. История УК сохранена.',
    if (row['status'] == 'conflict')
      'В реестре указаны разные УК. Нужна проверка.'
    else if (row['company_name'] == null)
      'Действующая УК в реестре не указана'
    else
      [
        row['company_name'],
        if (row['status'] == 'basis_review')
          'Основание требует проверки'
        else
          registryBasisLabels[row['basis']],
        if (row['number'] != null) '№ ${row['number']}',
      ].whereType<String>().join(' · '),
  ].whereType<String>().where((s) => s.isNotEmpty).join('\n');

  Widget _review(RegistryAccess? access) => Form(
    key: form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (creating) ...[
          const Text(
            'Новый адрес станет общим. Сначала проверьте, что его нет в реестре. '
            'Введите данные из документа, без заметок и характеристик вашей организации.',
          ),
          _gap,
          DropdownButtonFormField<String>(
            initialValue: source,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Источник'),
            items: [
              for (final e in _sources.entries)
                if (access!.allows(e.key))
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => source = v!),
          ),
          _gap,
          if (access!.territories.isEmpty)
            _field(territory, 'Территория', 180)
          else
            DropdownButtonFormField<String>(
              initialValue: territory.text.isEmpty ? null : territory.text,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Территория'),
              items: [
                for (final area in access.territories.toSet())
                  DropdownMenuItem(value: area, child: Text(area)),
              ],
              onChanged: (v) => territory.text = v!,
              validator: (v) => v == null ? 'Выберите территорию' : null,
            ),
          _gap,
          _field(address, 'Адрес с населённым пунктом', 512, minimum: 5),
        ] else ...[
          if (created)
            const Text(
              'Адрес опубликован. Проверьте его перед ручной привязкой к карте.',
            ),
          if (unlinking)
            Text(
              'Дом № $previousHouseId останется в общем реестре. '
              'На вашей карте он больше не будет связан с этой карточкой.',
            )
          else ...[
            _gap,
            Text(
              candidate!['address'],
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(_summary(candidate!)),
            _gap,
            if (previousHouseId != null)
              Text('Заменит связь с домом № $previousHouseId.'),
            const Text(
              'Проверьте населённый пункт, улицу, номер и корпус. '
              'Связь изменится только в вашей организации.',
            ),
          ],
        ],
        _gap,
        _field(
          reason,
          creating ? 'Обоснование публикации' : 'Причина изменения связи',
          1000,
        ),
        if (_canDecide(access))
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: openDecision,
            title: const Text('Открыть решение об управлении после привязки'),
            onChanged: (v) => setState(() => openDecision = v == true),
          )
        else if (widget.assignAfterLink && stage == _Stage.link)
          _warning(
            'Для этого дома назначение УО недоступно. Можно подтвердить только связь на вашей карте.',
          ),
        if (error != null) _warning(error!),
        _gap,
        FilledButton(
          onPressed: busy ? null : _submit,
          child: Text(
            creating
                ? 'Проверить адрес'
                : unlinking
                ? 'Подтвердить снятие'
                : 'Связать с домом',
          ),
        ),
      ],
    ),
  );

  Widget _field(
    TextEditingController c,
    String label,
    int limit, {
    int minimum = 1,
  }) => TextFormField(
    controller: c,
    maxLength: limit,
    maxLines: 4,
    minLines: 1,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    validator: (v) => (v?.trim().length ?? 0) < minimum
        ? (minimum > 1 ? 'Проверьте адрес' : 'Заполните поле')
        : null,
  );
}
