import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/location_models.dart';
import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../services/permission_service.dart';
import '../utils/app_theme.dart';
import '../utils/network_errors.dart';
import '../widgets/ios_ui.dart';
import 'management_registry_screen.dart';
import 'map_navigation.dart';
import 'house_merge_dialog.dart';
import 'registry_service.dart';

bool _mayLink(PermissionSnapshot p) =>
    p.hasPermission(PermissionKey.savedLocationRead) &&
    p.hasPermission(PermissionKey.savedLocationUpdate) &&
    p.hasPermission(PermissionKey.managementCompanyRead);

bool _mayCreate(RegistryAccess? access) => access?.canAssign == true;

bool _assigned(RegistryData? item) =>
    item?['status'] == 'confirmed' &&
    (item?['company_name'] as String?)?.trim().isNotEmpty == true;

String _linkError(Object e, {String? fallback}) {
  final response = e is DioException ? e.response : null;
  final status = response?.statusCode ?? 0;
  final body = response?.data;
  if (status >= 400 && status < 500 && body is Map) {
    final detail = body['detail'];
    for (final value in [
      detail,
      if (detail is Map) detail['message'],
      if (detail is List && detail.isNotEmpty && detail.first is Map)
        detail.first['msg'],
      body['message'],
    ]) {
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
  }
  return fallback ?? humanizeError(e);
}

typedef _Linked = ({int? openDecision, bool merge});

/// A local link, a public address and a management decision are three distinct
/// user actions. A newly published address can also match map records automatically.
Future<bool> chooseRegistryLink(
  BuildContext context,
  WidgetRef ref,
  SavedLocationResponse location,
  int? houseId, {
  bool assignAfterLink = false,
}) => _presentRegistryLink(
  context,
  ref,
  location.id,
  location.name,
  location.gisUniqueNumber,
  houseId,
  assignAfterLink: assignAfterLink,
);

/// Open the existing confirmation dialog for the *unlinked* GIS row.
/// The current location is the peer and must never be the write target.
Future<bool> confirmPossibleRegistryLink(
  BuildContext context,
  WidgetRef ref,
  RegistryData gis,
) {
  final peer = gis['location_id'],
      target = gis['possible_location_id'],
      house = gis['house_id'];
  if (gis['possible_gis_match'] != true ||
      gis['can_confirm_same_house'] != true ||
      gis['status'] != 'unchecked' ||
      peer is! int ||
      target is! int ||
      target == peer ||
      house is! int ||
      house <= 0 ||
      peer <= 0) {
    return Future.value(false);
  }
  return _presentRegistryLink(
    context,
    ref,
    target,
    gis['possible_gis_address'] as String? ?? '',
    gis['possible_gis_number'] as String?,
    null,
    expectedPair: (house: house, peer: peer),
  );
}

Future<bool> _presentRegistryLink(
  BuildContext context,
  WidgetRef ref,
  int locationId,
  String name,
  String? gisNumber,
  int? houseId, {
  bool assignAfterLink = false,
  ({int house, int peer})? expectedPair,
}) async {
  if (!_mayLink(ref.read(permissionStateProvider)) ||
      ref.read(isOfflineProvider) ||
      locationId <= 0) {
    return false;
  }
  final service = ref.read(registryServiceProvider);
  final result = await showDialog<_Linked>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _LinkDialog(
      service,
      locationId,
      name,
      gisNumber,
      houseId,
      assignAfterLink,
      expectedPair,
    ),
  );
  if (result == null ||
      !context.mounted ||
      !ref.context.mounted ||
      ref.read(registryServiceProvider) != service) {
    return false;
  }
  refreshRegistry(ref);
  if (result.merge) {
    await showHouseMergeDialog(context, locationId);
    if (!context.mounted ||
        !ref.context.mounted ||
        ref.read(registryServiceProvider) != service) {
      return true;
    }
  }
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
    this.gisNumber,
    this.houseId,
    this.assignAfterLink,
    this.expectedPair,
  );
  final RegistryService service;
  final int locationId;
  final String name;
  final String? gisNumber;
  final int? houseId;
  final bool assignAfterLink;
  final ({int house, int peer})? expectedPair;
  @override
  ConsumerState<_LinkDialog> createState() => _LinkDialogState();
}

enum _Stage { search, create, link, unlink }

class _LinkDialogState extends ConsumerState<_LinkDialog> {
  static const _limit = 24;
  static const _gap = SizedBox(height: 12);
  static const _sources = {'gji': 'ГЖИ', 'admin': 'Администрация'};
  final search = TextEditingController();
  final searchFocus = FocusNode();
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
  bool chooseCharacteristics = false;
  _Stage stage = _Stage.search;
  RegistryData? candidate;
  int? revision, grant, previousHouseId;
  bool get creating => stage == _Stage.create;
  bool get _firstLink => stage == _Stage.link && previousHouseId == null;
  bool get unlinking => stage == _Stage.unlink;
  bool get _sameHouse =>
      stage == _Stage.link && _mayConfirmSameHouse(candidate);
  bool _mayConfirmSameHouse(RegistryData? row) =>
      row?['can_confirm_same_house'] == true &&
      (row?['link_blocked_reason']?.toString().trim().isNotEmpty ?? false);
  String get title => switch (stage) {
    _Stage.search =>
      widget.expectedPair == null
          ? 'Связь с реестром'
          : 'Сравнить записи ГИС ЖКХ',
    _Stage.create => 'Добавить адрес в реестр',
    _Stage.link => _sameHouse ? 'Один дом в двух карточках' : 'Проверить связь',
    _Stage.unlink => 'Снять связь',
  };

  @override
  void dispose() {
    timer?.cancel();
    searchFocus.dispose();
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
      openDecision =
          next == _Stage.link &&
          widget.assignAfterLink &&
          !_assigned(item) &&
          !_sameHouse;
      reason.text = _sameHouse
          ? 'Подтверждаю, что обе карточки относятся к одному дому, несмотря на разные идентификаторы.'
          : '';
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
    setState(() => error = null);
    timer = Timer(const Duration(milliseconds: 320), () {
      if (!mounted) return;
      setState(() {
        query = value.trim();
        if (query.isNotEmpty) similar = false;
        error = null;
        offset = 0;
      });
    });
  }

  void _selectMode(bool suggestions) {
    timer?.cancel();
    setState(() {
      similar = suggestions;
      search.clear();
      query = '';
      error = null;
      offset = 0;
    });
    if (suggestions) {
      searchFocus.unfocus();
    } else {
      searchFocus.requestFocus();
    }
  }

  bool _canDecide(RegistryAccess? access) =>
      stage == _Stage.link &&
      candidate != null &&
      !_sameHouse &&
      !_assigned(candidate) &&
      access?.canDecideFor(candidate!) == true;

  String _blocked(RegistryData row) {
    final reason = row['link_blocked_reason']?.toString().trim() ?? '';
    if (reason.isNotEmpty) return reason;
    if (row['linked_location_id'] is int &&
        row['linked_location_id'] != widget.locationId) {
      return 'Этот адрес уже связан с другой карточкой вашей организации.';
    }
    return '';
  }

  Future<void> _openLinked(RegistryData row) async {
    if (!_sameScope()) return;
    final id = row['linked_location_id'];
    if (id is int && ref.read(registryMapTargetProvider).show != null) {
      await openRegistryLocation(context, ref, id);
    } else {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ManagementRegistryScreen(houseId: row['id'] as int),
        ),
      );
      if (mounted && _sameScope()) refreshRegistry(ref);
    }
  }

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
        if (!unlinking && _blocked(candidate!).isNotEmpty && !_sameHouse) {
          return;
        }
        await widget.service.linkLocation(
          locationId: widget.locationId,
          houseId: unlinking ? null : candidate!['id'] as int,
          reason: reason.text,
          revision: revision!,
          confirmSameHouse: _sameHouse,
        );
        if (!mounted) return;
        Navigator.pop<_Linked>(context, (
          merge: _sameHouse && chooseCharacteristics,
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
          message: _linkError(
            e,
            fallback: status == 403
                ? 'Нет доступа. Проверьте права и территорию.'
                : 'Обновлены данные реестра. Повторите поиск, дом уже мог быть добавлен.',
          ),
        );
      } else {
        setState(() => error = _linkError(e));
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
    final isCompare = widget.expectedPair != null;
    final body = Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, isCompare ? 16 : 12),
      child: Column(
        mainAxisSize: isCompare ? MainAxisSize.min : MainAxisSize.max,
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
          Flexible(
            fit: isCompare ? FlexFit.loose : FlexFit.tight,
            child: SingleChildScrollView(
              controller: scroll,
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              child: AbsorbPointer(
                absorbing: busy,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!creating && !(isCompare && stage == _Stage.search)) ...[
                      if (isCompare)
                        _compareRecordCard(
                          label: 'На вашей карте',
                          address: widget.name,
                          gisNumber: widget.gisNumber,
                          icon: Icons.location_on_outlined,
                          highlighted: true,
                        )
                      else ...[
                        Text(
                          'На вашей карте · ${widget.name}',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        if (widget.gisNumber?.trim().isNotEmpty == true)
                          Text(
                            'ГИС № ${widget.gisNumber}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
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
    );
    return PopScope(
      canPop: !busy,
      child: Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: isCompare
            ? ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 580,
                  maxHeight: 700,
                ),
                child: body,
              )
            : SizedBox(width: 580, height: 700, child: body),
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

  Widget _compareNotice(String text) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final red = AppTheme.red(context);
    final iconColor = isDark
        ? const Color(0xFFFF7A73)
        : const Color(0xFFB91C1C);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 2),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: red.withAlpha(isDark ? 34 : 18),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: red.withAlpha(isDark ? 150 : 115),
          width: 1.15,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.warning_amber_rounded,
              size: 19,
              color: iconColor,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _compareRecordCard({
    required String label,
    required String address,
    String? gisNumber,
    String? details,
    required IconData icon,
    required bool highlighted,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final accentInk = isDark
        ? const Color(0xFF9CD1FF)
        : const Color(0xFF0055B8);
    final neutralInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.2)!;
    final headerInk = highlighted ? accentInk : neutralInk;
    final number = gisNumber?.trim() ?? '';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      decoration: BoxDecoration(
        color: highlighted
            ? accent.withAlpha(isDark ? 28 : 14)
            : (isDark ? cs.surfaceContainerHigh : cs.surfaceContainerLow),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlighted
              ? accent.withAlpha(isDark ? 120 : 85)
              : cs.outlineVariant.withAlpha(isDark ? 155 : 195),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: headerInk),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: headerInk,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
          if (number.isNotEmpty) ...[
            const SizedBox(height: 6),
            DecoratedBox(
              decoration: BoxDecoration(
                color: highlighted
                    ? accent.withAlpha(isDark ? 44 : 24)
                    : cs.onSurface.withAlpha(isDark ? 20 : 12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: highlighted
                      ? accent.withAlpha(isDark ? 140 : 100)
                      : cs.outlineVariant.withAlpha(isDark ? 140 : 180),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Text(
                  'ГИС № $number',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: highlighted ? accentInk : cs.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 7),
          Text(
            address,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
              height: 1.32,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (details != null && details.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              details,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.24),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _comparePairView(RegistryData row, {required int version}) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final orange = AppTheme.orange(context);
    final warningInk = isDark
        ? orange
        : Color.lerp(orange, cs.onSurface, 0.3)!;
    final linked = row['linked_location_id'] is int;
    final linkedGis = row['linked_gis_number']?.toString().trim();
    final mapCard = _compareRecordCard(
      label: 'На вашей карте',
      address: widget.name,
      gisNumber: widget.gisNumber,
      icon: Icons.location_on_outlined,
      highlighted: true,
    );
    final registryCard = _compareRecordCard(
      label: 'Связанная карточка',
      address: row['address']?.toString() ?? '',
      gisNumber: linkedGis,
      details: _summary(row),
      icon: Icons.link_rounded,
      highlighted: false,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'К дому в реестре уже привязана другая карточка. Сравните адреса и номера ГИС.',
          style: TextStyle(
            fontSize: 13.5,
            height: 1.4,
            color: Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.2),
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, box) => box.maxWidth >= 480
              ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: mapCard),
                      const SizedBox(width: 10),
                      Expanded(child: registryCard),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    mapCard,
                    const SizedBox(height: 10),
                    registryCard,
                  ],
                ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: orange.withAlpha(isDark ? 30 : 19),
            border: Border.all(
              color: orange.withAlpha(isDark ? 130 : 105),
              width: 1.1,
            ),
            borderRadius: BorderRadius.circular(12),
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
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: warningInk,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Нужно ваше подтверждение',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark ? orange : cs.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _blocked(row),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Если вы уверены, что это один дом, подтвердите связь вручную. Обе карточки сохранятся.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => _move(
                      _Stage.link,
                      version: version,
                      item: row,
                      current: null,
                    ),
                    icon: const Icon(Icons.link_rounded, size: 18),
                    label: const Text('Это один дом'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: cs.onSurface,
                    ),
                    onPressed: () => _openLinked(row),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: Text(
                      linked
                          ? 'Открыть привязанный дом'
                          : 'Открыть дом в реестре',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _searchView(RegistryAccess? access) {
    final provider = registryPageProvider(
      registryRequest('/houses', {
        'limit': _limit,
        'offset': offset,
        if (similar && query.isEmpty)
          'location_id': widget.locationId
        else
          'link_from': widget.locationId,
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
    final pair = widget.expectedPair;
    if (pair != null) {
      final item = rows
          .where(
            (row) =>
                row['id'] == pair.house &&
                row['linked_location_id'] == pair.peer,
          )
          .firstOrNull;
      final canComparePair =
          !waiting &&
          !data.hasError &&
          item != null &&
          ready &&
          current == null &&
          _mayConfirmSameHouse(item);
      if (canComparePair) {
        return [
          if (error != null) ...[_compareNotice(error!), _gap],
          _comparePairView(item, version: version),
        ];
      }
      return [
        _compareRecordCard(
          label: 'На вашей карте',
          address: widget.name,
          gisNumber: widget.gisNumber,
          icon: Icons.location_on_outlined,
          highlighted: true,
        ),
        _gap,
        if (error != null) ...[_compareNotice(error!), _gap],
        if (waiting)
          const LinearProgressIndicator()
        else if (data.hasError) ...[
          _compareNotice(_linkError(data.error!)),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: () => ref.invalidate(provider),
              child: const Text('Повторить'),
            ),
          ),
        ] else
          _compareNotice(
            item == null || current != null || _blocked(item).isEmpty
                ? 'Сведения изменились. Закройте окно и обновите сверку.'
                : _blocked(item),
          ),
      ];
    }
    final single = similar && total == 1 && rows.length == 1;
    final blocked = rows.any((item) => _blocked(item).isNotEmpty);
    final actions = <Widget>[
      if (current != null) ...[
        _gap,
        if (linked == null) Text('Текущая связь · дом № $current в реестре'),
        if (widget.assignAfterLink &&
            linked != null &&
            !_assigned(linked) &&
            access?.canDecideFor(linked) == true)
          FilledButton(
            onPressed: !ready
                ? null
                : () => Navigator.pop<_Linked>(context, (
                    openDecision: current,
                    merge: false,
                  )),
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
      if (_mayCreate(access) && !blocked)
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
      const Text(
        'Выберите тот же дом в реестре. Если управление уже подтверждено, организация и основание появятся на карте автоматически. Новое назначение не требуется.',
      ),
      _gap,
      IosSearchBar(
        controller: search,
        focusNode: searchFocus,
        hintText: 'Улица и номер дома',
        onChanged: _search,
      ),
      Wrap(
        spacing: 8,
        children: [
          for (final mode in const [true, false])
            ChoiceChip(
              label: Text(mode ? 'Похожие адреса' : 'Все дома'),
              selected: (similar && search.text.trim().isEmpty) == mode,
              showCheckmark: false,
              onSelected: (_) => _selectMode(mode),
            ),
        ],
      ),
      if (error != null) _warning(error!),
      if (waiting)
        const LinearProgressIndicator()
      else if (data.hasError) ...[
        _warning(_linkError(data.error!)),
        OutlinedButton(
          onPressed: () => refreshRegistry(ref),
          child: const Text('Повторить'),
        ),
      ] else ...[
        if (rows.isEmpty) ...[
          _gap,
          Text(
            similar ? 'Похожих адресов не найдено' : 'Дом не найден',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text(
            'Поищите по названию улицы без города и микрорайона. Проверьте номер дома и корпус в результатах.',
          ),
          _gap,
          OutlinedButton.icon(
            onPressed: () => _selectMode(false),
            icon: const Icon(Icons.search_rounded),
            label: Text(similar ? 'Искать по всем домам' : 'Изменить поиск'),
          ),
        ] else if (single)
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
                child: Text('${offset + 1}–${offset + rows.length} из $total'),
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
        if (current != null) ...actions,
        for (final item in rows) ...[
          const Divider(height: 1),
          if (item['id'] != current && _blocked(item).isNotEmpty)
            _blockedRow(item, version: ready ? version : null, current: current)
          else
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
        if (similar && rows.isNotEmpty)
          TextButton.icon(
            onPressed: () => _selectMode(false),
            icon: const Icon(Icons.search_rounded),
            label: const Text('Искать по всем домам'),
          ),
        if (current == null) ...actions,
      ],
    ];
  }

  Widget _blockedRow(
    RegistryData row, {
    required int? version,
    required int? current,
  }) {
    final colors = Theme.of(context).colorScheme;
    final linked = row['linked_location_id'] is int;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.orange(context).withAlpha(19),
        border: Border.all(color: AppTheme.orange(context).withAlpha(100)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: DefaultTextStyle(
        style: Theme.of(
          context,
        ).textTheme.bodyMedium!.copyWith(color: colors.onSurface),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              row['address'],
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(_summary(row)),
            _gap,
            Text(
              _mayConfirmSameHouse(row)
                  ? 'Нужно ваше подтверждение'
                  : 'Привязка недоступна',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).brightness == Brightness.dark
                    ? AppTheme.orange(context)
                    : colors.onSurface,
              ),
            ),
            Text(_blocked(row)),
            if (row['linked_gis_number'] is String &&
                !_blocked(row).contains(row['linked_gis_number']))
              Text('Связанная карточка · ГИС № ${row['linked_gis_number']}'),
            if (_mayConfirmSameHouse(row)) ...[
              const Text(
                'Если вы уверены, что это один дом, подтвердите связь вручную. Обе карточки сохранятся.',
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: version == null
                    ? null
                    : () => _move(
                        _Stage.link,
                        version: version,
                        item: row,
                        current: current,
                      ),
                icon: const Icon(Icons.link_rounded, size: 18),
                label: const Text('Это один дом'),
              ),
            ],
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.onSurface,
              ),
              onPressed: () => _openLinked(row),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text(
                linked ? 'Открыть привязанный дом' : 'Открыть дом в реестре',
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _summary(
    RegistryData row, {
    bool linked = false,
    bool addressOnly = false,
  }) => [
    if (linked) 'Этот дом уже связан с вашей картой',
    if (row['territory'] is String &&
        !row['address'].toString().contains(row['territory'] as String))
      row['territory'],
    if (!_mayConfirmSameHouse(row)) row['match_reason'],
    if (!_mayConfirmSameHouse(row) && (row['merged_count'] as int? ?? 0) > 0)
      'Варианты адреса объединены. История УК сохранена.',
    if (!addressOnly && row['status'] == 'conflict')
      'В реестре указаны разные УК. Нужна проверка.'
    else if (!addressOnly && row['company_name'] == null)
      'Действующая УК в реестре не указана. УК назначают отдельно.'
    else if (!addressOnly)
      [
        row['company_name'],
        if (row['status'] == 'basis_review')
          'Основание требует проверки'
        else
          registryBasisLabels[row['basis']],
        if (row['number'] != null || row['license_number'] != null)
          _number(row['number'] ?? row['license_number']),
      ].whereType<String>().join(' · '),
  ].whereType<String>().where((s) => s.isNotEmpty).join('\n');

  String _number(Object? raw) {
    final value = raw?.toString().trim() ?? '';
    return value.isEmpty || value.startsWith('№') ? value : '№ $value';
  }

  String _date(Object? value) {
    final day = DateTime.tryParse(value?.toString() ?? '');
    if (day == null) return '';
    return '${day.day.toString().padLeft(2, '0')}.${day.month.toString().padLeft(2, '0')}.${day.year}';
  }

  Widget _outcome(RegistryData row) {
    final colors = Theme.of(context).colorScheme;
    final document = switch (row['basis']) {
      'license_registry' => 'Лицензия',
      'competition' => 'Конкурс · протокол',
      'temporary_order' => 'Временное управление · постановление',
      'association' => 'Решение собственников · протокол',
      _ => 'Основание управления',
    };
    final number = _number(row['number'] ?? row['license_number']);
    final date = _date(row['document_date']);
    final start = _date(row['start']);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.green(context).withAlpha(23),
        border: Border.all(color: AppTheme.green(context).withAlpha(88)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: DefaultTextStyle(
        style: Theme.of(
          context,
        ).textTheme.bodyMedium!.copyWith(color: colors.onSurface),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('На карте после привязки'),
            Text(
              row['company_name'],
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
            Text(
              [
                document,
                if (number.isNotEmpty) number,
                if (date.isNotEmpty) 'от $date',
              ].join(' '),
            ),
            if (start.isNotEmpty) Text('Управляет с $start'),
            const SizedBox(height: 6),
            const Text(
              'Организация и основание появятся автоматически. Новое назначение не требуется.',
            ),
          ],
        ),
      ),
    );
  }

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
            const Text('В общем реестре'),
            Text(
              candidate!['address'],
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (_summary(
              candidate!,
              addressOnly: _assigned(candidate),
            ).isNotEmpty)
              Text(_summary(candidate!, addressOnly: _assigned(candidate))),
            _gap,
            if (_assigned(candidate)) ...[_outcome(candidate!), _gap],
            if (previousHouseId != null)
              Text('Заменит связь с домом № $previousHouseId.'),
            if (_sameHouse) ...[
              Text(
                _blocked(candidate!),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              const Text(
                'В вашей организации сохранятся обе карточки ГИС. Чтобы видеть один адрес на карте, выберите характеристики сейчас или позже в карточке дома. Кнопка «Снять связь» отменяет привязку.',
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: chooseCharacteristics,
                title: const Text('Выбрать данные и объединить после привязки'),
                onChanged: busy
                    ? null
                    : (v) => setState(() => chooseCharacteristics = v == true),
              ),
            ] else
              const Text(
                'Сверьте населённый пункт, микрорайон, улицу, номер и корпус. '
                'Связь изменится только в вашей организации.',
              ),
          ],
        ],
        _gap,
        _field(
          reason,
          creating
              ? 'Обоснование публикации'
              : _sameHouse
              ? 'Причина подтверждения'
              : _firstLink
              ? 'Что вы проверили'
              : 'Причина изменения связи',
          1000,
          helper: _firstLink && !_sameHouse
              ? 'Например, сверены улица, номер и корпус.'
              : null,
        ),
        if (stage == _Stage.link && !_sameHouse)
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: reason,
            builder: (_, value, _) => value.text.trim().isNotEmpty
                ? const SizedBox.shrink()
                : TextButton.icon(
                    onPressed: () {
                      reason.text =
                          'Адреса сверены. Подтверждаю, что это один и тот же дом.';
                      form.currentState?.validate();
                      FocusScope.of(context).unfocus();
                    },
                    icon: const Icon(Icons.fact_check_outlined, size: 18),
                    label: const Text('Подтверждаю, что это один дом'),
                  ),
          ),
        if (_canDecide(access))
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: openDecision,
            title: const Text('Открыть решение об управлении после привязки'),
            onChanged: (v) => setState(() => openDecision = v == true),
          )
        else if (widget.assignAfterLink &&
            stage == _Stage.link &&
            !_sameHouse &&
            !_assigned(candidate))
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
                : _sameHouse || _assigned(candidate)
                ? 'Связать дом'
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
    String? helper,
  }) => TextFormField(
    controller: c,
    maxLength: limit,
    maxLines: 4,
    minLines: 1,
    decoration: InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 2,
      border: const OutlineInputBorder(),
    ),
    validator: (v) => (v?.trim().length ?? 0) < minimum
        ? (minimum > 1 ? 'Проверьте адрес' : 'Заполните поле')
        : null,
  );
}
