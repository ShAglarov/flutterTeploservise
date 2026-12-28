import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/location_models.dart';
import '../services/location_service.dart';
import '../services/tenant_service.dart';
import '../services/offline_cache_store.dart';
import '../utils/compact_house_address.dart';
import '../utils/app_theme.dart';
import '../utils/realtime_screen_mixin.dart';
import 'house_kind_filter.dart';
import 'ios_ui.dart';
import 'paged_house_list.dart';

const houseMenuLimit = 150;
const billingHouseMenuLimit = 600;

/// Preserve compact menus for small organisations. Billing supports a
/// second page of assigned houses, with a fixed upper bound on the menu.
Future<List<Map<String, dynamic>>> firstHouseMenuPage(Dio dio, {bool assignedOnly = false}) async {
  final session = TenantService.sessionGeneration;
  final maxRows = assignedOnly ? billingHouseMenuLimit : houseMenuLimit;
  final result = <Map<String, dynamic>>[];
  while (result.length < maxRows) {
    final limit = (maxRows - result.length).clamp(1, 500);
    final response = await dio.get('/locations/', queryParameters: {
      'directory': true, 'off_balance': 'exclude', 'skip': result.length,
      'after_id': result.isEmpty ? 0 : result.last['id'],
      'limit': limit, if (assignedOnly) 'assigned_only': true,
    });
    if (session != TenantService.sessionGeneration) throw StateError('Session changed during house selection');
    final data = response.data;
    final rows = (data is Map ? data['items'] ?? data['locations'] : data) as List;
    result.addAll(rows.take(limit).map((r) => Map<String, dynamic>.from(r as Map)));
    if (rows.length < limit) break;
  }
  return result;
}

/// Keep the original value in the row and in screen-reader output.
Widget directoryHouseTitle(Map row, {required String query}) {
  final name = row['name']?.toString() ?? 'ID: ${row['id']}';
  return Text(
    compactHouseAddress(name, query: query).label,
    semanticsLabel: name,
    style: const TextStyle(fontSize: 14),
  );
}

/// Подпись не меняет адрес, который уходит в карточку или документ.
String? directoryHouseSubtitle(Map row, {String query = ''}) {
  final details = [
    if (row.containsKey('gis_house_kind') || row['gis_unique_number'] != null)
      houseRegistryText(row['gis_house_kind'], row['gis_unique_number']),
    if (row['address'] != null && row['address'] != row['name'])
      compactHouseAddress(row['address'].toString(), query: query).label,
  ];
  return details.isEmpty ? null : details.join('\n');
}

/// Single-house forms need just one row, even in a very large directory.
Future<Map<String, dynamic>?> pickActiveHouse(BuildContext context) async {
  final house = await showDialog<SavedLocationResponse>(
    context: context,
    builder: (_) => const HouseSelectionDialog(),
  );
  return house == null ? null : {
    'id': house.id,
    'name': house.name,
    'address': house.name,
    'accounts_count': house.accountsCount,
    'gis_house_kind': house.gisHouseKind,
    'gis_unique_number': house.gisUniqueNumber,
  };
}

Future<void> showPagedHouseFilter(
  BuildContext context, {
  required int? selectedId,
  required void Function(int?, String) onSelect,
  bool assignedOnly = false,
  int? boilerHouseId,
}) async {
  var query = '';
  HouseBuildingKind? houseKind;
  final choice = await showDialog<(int?, String)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) {
        final theme = Theme.of(ctx);
        final isDark = theme.brightness == Brightness.dark;
        final media = MediaQuery.of(ctx);
        final isNarrow = media.size.width < 380;

        final titleInk =
            isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
        final secondaryInk =
            isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
        final hintInk =
            isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
        final fieldFill =
            isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
        final fieldBorder =
            isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
        final cardBg =
            isDark ? const Color(0xFF212736) : const Color(0xFFF8FAFC);
        final cardBorder =
            isDark ? const Color(0xFF364159) : const Color(0xFFCBD5E1);
        final selectedBg =
            isDark ? const Color(0xFF1B2E4B) : const Color(0xFFEBF4FF);
        final selectedBorder =
            isDark ? const Color(0xFF60A5FA) : const Color(0xFF005FCC);
        final accentInk =
            isDark ? const Color(0xFF81C9FF) : const Color(0xFF005FCC);
        final badgeBg =
            isDark ? const Color(0xFF1D4ED8) : const Color(0xFF005FCC);

        final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
        final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
        final baseLabel = theme.textTheme.labelLarge ?? baseBody;

        Widget buildSelectedBadge(String label) => ExcludeSemantics(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check, size: 13, color: Colors.white),
                    const SizedBox(width: 3),
                    Text(
                      label,
                      style: baseLabel.copyWith(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            );

        final allSelected = selectedId == null;

        return AlertDialog(
          insetPadding: EdgeInsets.symmetric(
            horizontal: isNarrow ? 12 : 20,
            vertical: 10,
          ),
          titlePadding: EdgeInsets.fromLTRB(
            isNarrow ? 14 : 20,
            12,
            isNarrow ? 14 : 20,
            6,
          ),
          contentPadding: EdgeInsets.fromLTRB(
            isNarrow ? 12 : 20,
            4,
            isNarrow ? 12 : 20,
            0,
          ),
          actionsPadding: EdgeInsets.fromLTRB(
            isNarrow ? 12 : 20,
            4,
            isNarrow ? 12 : 20,
            6,
          ),
          title: Text(
            'Выбор дома',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (theme.textTheme.titleLarge ?? baseLabel).copyWith(
              color: titleInk,
              fontSize: isNarrow ? 17.5 : 19,
              fontWeight: FontWeight.w700,
              height: 1.22,
            ),
          ),
          content: SizedBox(
            width: 420,
            height: 440,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tightHeight = constraints.maxHeight < 220;
                return Column(
              children: [
                TextField(
                  style: baseBody.copyWith(
                    color: titleInk,
                    fontSize: isNarrow ? 14 : 15,
                    height: 1.25,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Адрес, ФИАС или УК',
                    hintMaxLines: tightHeight ? 1 : 2,
                    hintStyle: baseBody.copyWith(
                      color: hintInk,
                      fontSize: isNarrow ? 14 : 15,
                      height: 1.25,
                    ),
                    prefixIcon: Icon(Icons.search, color: hintInk, size: 20),
                    filled: true,
                    fillColor: fieldFill,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: tightHeight ? 8 : 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: fieldBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: fieldBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: accentInk, width: 1.6),
                    ),
                  ),
                  onChanged: (v) => update(() => query = v.trim()),
                ),
                HouseKindFilter(
                  padding: const EdgeInsets.only(top: 6),
                  value: houseKind,
                  boilerHouseId: boilerHouseId,
                  assignedOnly: assignedOnly,
                  onChanged: (kind) => update(() => houseKind = kind),
                ),
                SizedBox(height: tightHeight ? 4 : 8),
                Expanded(
                  child: CustomScrollView(
                    key: ValueKey((query, houseKind)),
                    slivers: [
                      if (query.isEmpty && houseKind == null)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Material(
                              color: allSelected ? selectedBg : cardBg,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: allSelected
                                      ? selectedBorder
                                      : cardBorder,
                                  width: allSelected ? 1.6 : 1.0,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: ListTile(
                                selected: allSelected,
                                dense: tightHeight,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: isNarrow ? 10 : 14,
                                  vertical: 2,
                                ),
                                leading: Icon(
                                  Icons.public_rounded,
                                  color: allSelected ? accentInk : secondaryInk,
                                  size: 22,
                                ),
                                title: Text(
                                  'Все дома',
                                  softWrap: true,
                                  style: (theme.textTheme.titleSmall ??
                                          baseBody)
                                      .copyWith(
                                    color: titleInk,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    height: 1.28,
                                  ),
                                ),
                                trailing: allSelected
                                    ? buildSelectedBadge('Выбрано')
                                    : null,
                                onTap: () =>
                                    Navigator.pop(ctx, (null, 'Все дома')),
                              ),
                            ),
                          ),
                        ),
                      PagedHouseList(
                        boilerHouseId: boilerHouseId,
                        assignedOnly: assignedOnly,
                        query: query,
                        houseKind: houseKind,
                        itemBuilder: (_, house) {
                          final isSelected = selectedId == house.id;
                          final fias = house.fiasHouseGuid?.trim();
                          final hasFias = fias != null && fias.isNotEmpty;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Material(
                              color: isSelected ? selectedBg : cardBg,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color:
                                      isSelected ? selectedBorder : cardBorder,
                                  width: isSelected ? 1.6 : 1.0,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: ListTile(
                                selected: isSelected,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: isNarrow ? 10 : 14,
                                  vertical: 6,
                                ),
                                title: Text(
                                  compactHouseAddress(house.name, query: query)
                                      .label,
                                  semanticsLabel: house.name,
                                  softWrap: true,
                                  style: (theme.textTheme.titleSmall ??
                                          baseBody)
                                      .copyWith(
                                    color: titleInk,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    height: 1.3,
                                  ),
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 5),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            houseRegistryLabel(house),
                                            softWrap: true,
                                            style: baseBodySmall.copyWith(
                                              color: secondaryInk,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                              height: 1.32,
                                            ),
                                          ),
                                          if (isSelected)
                                            buildSelectedBadge('Выбран'),
                                        ],
                                      ),
                                      if (hasFias) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          'ФИАС: $fias',
                                          softWrap: true,
                                          style: baseBodySmall.copyWith(
                                            color: secondaryInk,
                                            fontSize: isNarrow ? 12.0 : 12.5,
                                            height: 1.32,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                onTap: () =>
                                    Navigator.pop(ctx, (house.id, house.name)),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: cardBorder),
              ],
            );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              style: TextButton.styleFrom(
                foregroundColor: accentInk,
                minimumSize: const Size(0, 40),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                textStyle: baseLabel.copyWith(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Закрыть'),
            ),
          ],
        );
      },
    ),
  );
  if (context.mounted && choice != null) onSelect(choice.$1, choice.$2);
}

/// Open the directory only on demand. A nullable callback clears the
/// filter explicitly, whereas dismissing the dialog keeps the selection.
class HousePickerButton extends StatelessWidget {
  final String label;
  final ValueChanged<SavedLocationResponse>? onSelected;
  final VoidCallback? onClear;

  const HousePickerButton({
    super.key,
    required this.label,
    required this.onSelected,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: OutlinedButton.icon(
          onPressed: onSelected == null ? null : () async {
            final house = await showDialog<SavedLocationResponse>(
              context: context,
              builder: (_) => const HouseSelectionDialog(),
            );
            if (context.mounted && house != null) onSelected?.call(house);
          },
          icon: const Icon(Icons.search, size: 18),
          label: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
      ),
      if (onClear != null)
        IconButton(icon: const Icon(Icons.close), tooltip: 'Сбросить выбор дома', onPressed: onClear),
    ],
  );
}

class HouseSelectionDialog extends ConsumerStatefulWidget {
  final bool unassignedOnly;

  const HouseSelectionDialog({super.key, this.unassignedOnly = false});

  @override
  ConsumerState<HouseSelectionDialog> createState() => _HouseSelectionDialogState();
}

class _HouseSelectionDialogState extends ConsumerState<HouseSelectionDialog>
    with RealtimeScreenMixin<HouseSelectionDialog> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<SavedLocationResponse> _houses = [];
  bool _isLoading = false;
  bool _isMoreLoading = false;
  bool _hasMore = true;
  int _skip = 0;
  int _request = 0;
  final int _limit = 100;
  String _query = '';
  HouseBuildingKind? _houseKind;
  Timer? _debounce;
  bool _isOfflineMode = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadHouses();
    _scrollController.addListener(_onScroll);
    subscribeRealtime(
      {'saved_location'},
      onEvents: (_) {
        if (_debounce?.isActive != true) _loadHouses(isInitial: true, silent: true);
      },
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent * 0.8) {
      if (!_isMoreLoading && _hasMore && !_isLoading) {
        _loadMore();
      }
    }
  }

  Future<void> _loadHouses({bool isInitial = true, bool silent = false}) async {
    if (!mounted) return;
    final request = ++_request;
    final targetLimit = isInitial && silent && _houses.length > _limit
        ? _houses.length.clamp(_limit, 1000)
        : _limit;
    final requestSkip = isInitial ? 0 : _skip;

    if (isInitial) {
      if (!silent) {
        setState(() {
          _isLoading = true;
          _isMoreLoading = false;
          _skip = 0;
          _hasMore = true;
          _houses = [];
          _isOfflineMode = false;
          _errorMessage = null;
        });
      }
    } else {
      setState(() => _isMoreLoading = true);
    }

    if (!isInitial && _isOfflineMode) {
      await _loadFromLocalDb(request, skip: requestSkip);
      return;
    }
    try {
      final service = ref.read(locationServiceProvider);
      final results = await service.searchHouses(
        skip: requestSkip,
        limit: targetLimit,
        q: _query,
        unassignedOnly: widget.unassignedOnly,
        houseKind: _houseKind,
      );

      if (!mounted || request != _request) return;
      setState(() {
        if (isInitial) {
          _isMoreLoading = false;
          _houses = results;
          _skip = results.length;
          _isLoading = false;
        } else {
          _houses.addAll(results);
          _skip += results.length;
          _isMoreLoading = false;
        }
        _hasMore = results.length >= targetLimit;
        _isOfflineMode = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      // OFFLINE FALLBACK: при сетевой ошибке ищем в локальной Drift БД
      if (_isNetworkError(e)) {
        await _loadFromLocalDb(request);
      } else {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _isMoreLoading = false;
          if (isInitial && (!silent || _houses.isEmpty)) {
            _errorMessage = 'Не удалось загрузить список домов. Проверьте подключение и попробуйте снова.';
          }
        });
        if (!isInitial) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Ошибка загрузки домов: $e')),
          );
        }
      }
    }
  }

  /// Use the same SQL filters as the offline API. On a network loss
  /// restart from page one, since local and server ordering can differ.
  Future<void> _loadFromLocalDb(int request, {int skip = 0}) async {
    const limit = 150;
    try {
      final mode = ref.read(currentOrganizationFunctionProvider);
      final rows = await ref.read(offlineCacheStoreProvider).locationResponse({
        'limit': '$limit',
        'skip': '$skip',
        'q': _query,
        'gis_house_kind': ?_houseKind?.filterCode,
        'unassigned_only': '${widget.unassignedOnly}',
        'off_balance': widget.unassignedOnly && mode.hasRso ? 'all' : 'exclude',
      }) as List;
      if (!mounted || request != _request) return;
      final models = rows.cast<Map<String, dynamic>>().map(SavedLocationResponse.fromJson);
      setState(() {
        if (skip == 0) _houses = [];
        _houses.addAll(models);
        _skip = _houses.length;
        _isLoading = false;
        _isMoreLoading = false;
        _hasMore = rows.length == limit;
        _isOfflineMode = true;
        _errorMessage = null;
      });
    } catch (dbError) {
      if (!mounted || request != _request) return;
      setState(() {
        _isLoading = false;
        _isMoreLoading = false;
        _errorMessage = 'Нет подключения к серверу и не удалось прочитать локальную базу.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Нет интернета и ошибка локальной БД: $dbError')),
      );
    }
  }

  bool _isNetworkError(Object e) {
    if (e is DioException) {
      return e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.unknown;
    }
    return false;
  }

  Future<void> _loadMore() async {
    await _loadHouses(isInitial: false);
  }

  void _onSearchChanged(String value) {
    if (_query == value.trim()) return;
    _debounce?.cancel();
    ++_request;
    setState(() {
      _query = value.trim();
      _isLoading = true;
      _isMoreLoading = false;
    });
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _loadHouses();
    });
  }

  void _changeKind(HouseBuildingKind? kind) {
    if (kind == _houseKind) return;
    _debounce?.cancel();
    _houseKind = kind;
    _loadHouses();
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    _query = '';
    _loadHouses();
  }

  String? _headerSubtitle() {
    if (widget.unassignedOnly) {
      if (!_isLoading && _errorMessage == null && _houses.isNotEmpty) {
        return 'Без котельной • найдено ${_houses.length}${_hasMore ? '+' : ''}';
      }
      return 'Дома без привязки к котельной';
    }
    if (!_isLoading && _errorMessage == null && _houses.isNotEmpty) {
      return 'Найдено домов: ${_houses.length}${_hasMore ? '+' : ''}';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final orange = AppTheme.orange(context);
    final red = AppTheme.red(context);
    final screenSize = MediaQuery.sizeOf(context);
    final isNarrow = screenSize.width < 380;
    final hPad = isNarrow ? 12.0 : 16.0;
    final mediaCompact =
        screenSize.height - MediaQuery.viewInsetsOf(context).bottom < 400;
    final hasFilters = _query.isNotEmpty || _houseKind != null;

    final titleInk = isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryInk = isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final hintInk = isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final dividerColor = isDark ? const Color(0xFF2E384E) : const Color(0xFFD5DCE6);
    final searchBorder = isDark ? const Color(0xFF3E4B66) : const Color(0xFFCBD5E1);
    final offlineInk = isDark ? const Color(0xFFFDBA74) : const Color(0xFF9A3412);
    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final searchFontSize = isNarrow ? 14.0 : 15.0;

    return IosDialogShell(
      maxWidth: 620,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 10 : 16,
        vertical: mediaCompact ? 8 : 28,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = mediaCompact || constraints.maxHeight < 360;
          final shortOfflineNotice = compact ||
              screenSize.width <
                  400 * MediaQuery.textScalerOf(context).scale(13) / 13;
          final headerSubtitle = compact ? null : _headerSubtitle();
          final searchMinHeight = compact ? 40.0 : 44.0;
          return Column(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  hPad,
                  compact ? 4 : 12,
                  isNarrow ? 10 : 12,
                  compact ? 4 : 12,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    IosSquircleIcon(
                      icon: Icons.home_work_rounded,
                      color: accent,
                      size: compact ? 30 : (isNarrow ? 34 : 36),
                    ),
                    SizedBox(width: isNarrow ? 10 : 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Выбрать дом',
                            maxLines: compact ? 1 : 2,
                            overflow: compact ? TextOverflow.ellipsis : TextOverflow.clip,
                            softWrap: !compact,
                            style: (theme.textTheme.titleMedium ?? baseBody).copyWith(
                              color: titleInk,
                              fontSize: compact ? 15.5 : 17,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.25,
                              height: 1.2,
                            ),
                          ),
                          if (headerSubtitle != null && headerSubtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              headerSubtitle,
                              maxLines: 2,
                              softWrap: true,
                              style: baseBodySmall.copyWith(
                                color: secondaryInk,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                height: 1.3,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_isOfflineMode && shortOfflineNotice)
                      IconButton(
                        icon: Icon(Icons.wifi_off_rounded, color: orange),
                        tooltip: 'Офлайн. Повторить загрузку',
                        padding: EdgeInsets.zero,
                        constraints: BoxConstraints(
                          minWidth: compact ? 34 : 40,
                          minHeight: compact ? 34 : 40,
                        ),
                        onPressed: () => _loadHouses(),
                      )
                    else if (_isOfflineMode)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: IosStatusPill(
                          label: 'Офлайн',
                          color: orange,
                          showDot: true,
                        ),
                      ),
                    const SizedBox(width: 4),
                    IosCircleIconButton(
                      icon: Icons.close_rounded,
                      tooltip: 'Закрыть',
                      iconColor: titleInk,
                      size: 34,
                      iconSize: 18,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              Divider(height: 0.75, thickness: 0.75, color: dividerColor),
            ],
          ),
          if (_isOfflineMode && !shortOfflineNotice)
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 0),
              child: IosGlassCard(
                tintColor: orange,
                borderRadius: 14,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: Row(
                  children: [
                    IosSquircleIcon(
                      icon: Icons.wifi_off_rounded,
                      color: orange,
                      size: 28,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Поиск по локальной базе (нет сети)',
                        style: baseBodySmall.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: offlineInk,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _loadHouses(),
                      style: TextButton.styleFrom(
                        foregroundColor: offlineInk,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, compact ? 6 : 10, hPad, 4),
            child: Container(
              constraints: BoxConstraints(minHeight: searchMinHeight),
              decoration: BoxDecoration(
                color: isDark ? cs.surface : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: searchBorder, width: 1.0),
                boxShadow: AppTheme.cardShadow(context),
              ),
              alignment: Alignment.center,
              child: TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                textAlignVertical: TextAlignVertical.center,
                style: baseBody.copyWith(
                  color: titleInk,
                  fontSize: searchFontSize,
                  height: 1.25,
                ),
                decoration: InputDecoration(
                  filled: false,
                  hintText: 'Поиск по адресу, УК или ЛС...',
                  hintMaxLines: 2,
                  hintStyle: baseBody.copyWith(
                    color: hintInk,
                    fontSize: searchFontSize,
                    height: 1.25,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: hintInk,
                    size: isNarrow ? 18 : 20,
                  ),
                  prefixIconConstraints: BoxConstraints(
                    minWidth: isNarrow ? 36 : 40,
                    minHeight: searchMinHeight,
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Очистить',
                          padding: EdgeInsets.zero,
                          constraints: BoxConstraints(
                            minWidth: 36,
                            minHeight: searchMinHeight,
                          ),
                          icon: Icon(
                            Icons.cancel_rounded,
                            color: hintInk,
                            size: 18,
                          ),
                          onPressed: _clearSearch,
                        )
                      : null,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.fromLTRB(
                    0,
                    compact ? 6 : 10,
                    12,
                    compact ? 6 : 10,
                  ),
                  isDense: true,
                ),
              ),
            ),
          ),
          HouseKindFilter(
            padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 4),
            value: _houseKind,
            unassignedOnly: widget.unassignedOnly,
            onChanged: _changeKind,
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? SingleChildScrollView(child: IosEmptyState(
                        icon: Icons.cloud_off_rounded,
                        iconColor: red,
                        title: 'Ошибка загрузки',
                        subtitle: _errorMessage,
                        action: FilledButton.icon(
                          onPressed: () => _loadHouses(),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Повторить'),
                        ),
                      ))
                    : _houses.isEmpty
                        ? SingleChildScrollView(child: IosEmptyState(
                            icon: hasFilters
                                ? Icons.search_off_rounded
                                : Icons.home_work_outlined,
                            iconColor: accent,
                            title: hasFilters
                                ? 'Дома не найдены'
                                : 'Список домов пуст',
                            subtitle: hasFilters
                                ? 'Попробуйте изменить адрес или тип дома'
                                : (widget.unassignedOnly
                                    ? 'Все дома уже привязаны к котельным'
                                    : 'Нет доступных домов для выбора'),
                            action: hasFilters
                                ? OutlinedButton.icon(
                                    onPressed: () {
                                      _houseKind = null;
                                      _clearSearch();
                                    },
                                    icon: const Icon(Icons.close_rounded, size: 18),
                                    label: const Text('Сбросить поиск'),
                                  )
                                : OutlinedButton.icon(
                                    onPressed: () => _loadHouses(),
                                    icon: const Icon(Icons.refresh_rounded, size: 18),
                                    label: const Text('Повторить'),
                                  ),
                          ))
                        : ListView.builder(
                            key: ValueKey((_query, _houseKind)),
                            controller: _scrollController,
                            padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 16),
                            itemCount: _houses.length + (_hasMore ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (index == _houses.length) {
                                return const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 16),
                                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                                );
                              }
                              return _buildHouseCard(_houses[index]);
                            },
                          ),
          ),
        ],
      );
        },
      ),
    );
  }

  Widget _buildHouseCard(SavedLocationResponse house) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isNarrow = MediaQuery.sizeOf(context).width < 380;
    final accent = AppTheme.accent(context);
    final titleInk = isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryInk = isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final warningInk = isDark ? const Color(0xFFFDBA74) : const Color(0xFFB45309);
    final chevronBg = isDark ? const Color(0xFF2B3447) : const Color(0xFFE8EEF5);
    final chevronBorder = isDark ? const Color(0xFF3E4B66) : const Color(0xFFCBD5E1);
    final chevronInk = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155);
    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;

    final stats = <String>[
      if (house.yearBuilt != null) '${house.yearBuilt} г.',
      if (house.floors != null) '${house.floors} эт.',
      if (house.rooms != null) '${house.rooms} кв.',
      if (house.totalArea != null)
        '${house.totalArea!.toStringAsFixed(house.totalArea! % 1 == 0 ? 0 : 1)} м²',
    ];
    final mcName = house.managementCompanyName?.trim();
    final hasAccounts = house.accountsCount != null;
    final hasResidents = house.residentsCount != null && house.residentsCount! > 0;
    final registryLabel = houseRegistryLabel(house);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: IosGlassCard(
        onTap: () => Navigator.pop(context, house),
        borderRadius: 18,
        padding: EdgeInsets.symmetric(horizontal: isNarrow ? 12 : 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            IosSquircleIcon(
              icon: Icons.apartment_rounded,
              color: accent,
              size: isNarrow ? 34 : 38,
            ),
            SizedBox(width: isNarrow ? 10 : 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    compactHouseAddress(house.name, query: _query).label,
                    semanticsLabel: house.name,
                    softWrap: true,
                    style: (theme.textTheme.titleSmall ?? baseBody).copyWith(
                      color: titleInk,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.28,
                      letterSpacing: -0.15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Тип дома: $registryLabel',
                    softWrap: true,
                    style: baseBodySmall.copyWith(
                      color: secondaryInk,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 1.32,
                    ),
                  ),
                  if (house.fiasHouseGuid?.isNotEmpty == true) ...[
                    const SizedBox(height: 2),
                    Text(
                      'ФИАС ${house.fiasHouseGuid}',
                      softWrap: true,
                      style: baseBodySmall.copyWith(
                        color: secondaryInk,
                        fontSize: 12.5,
                        height: 1.32,
                      ),
                    ),
                  ],
                  if (widget.unassignedOnly && house.isOffBalance == true) ...[
                    const SizedBox(height: 4),
                    Text(
                      house.offBalanceReason == noBoilerBalanceReason && house.offBalanceManual != true
                          ? 'Вернётся на баланс после привязки'
                          : 'Останется снятым с баланса после привязки',
                      softWrap: true,
                      style: baseBodySmall.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: warningInk,
                        height: 1.32,
                      ),
                    ),
                  ],
                  if (mcName != null && mcName.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.business_rounded,
                            size: 14,
                            color: secondaryInk,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            mcName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: baseBodySmall.copyWith(
                              color: secondaryInk,
                              fontSize: 12.5,
                              height: 1.32,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (stats.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      stats.join(' • '),
                      softWrap: true,
                      style: baseBodySmall.copyWith(
                        color: secondaryInk,
                        fontSize: 12.5,
                        height: 1.32,
                      ),
                    ),
                  ],
                  if (hasAccounts || hasResidents) ...[
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (hasAccounts)
                          IosStatusPill(
                            label: '${house.accountsCount} ЛС',
                            color: accent,
                            icon: Icons.receipt_long_rounded,
                          ),
                        if (hasResidents)
                          IosStatusPill(
                            label: '${house.residentsCount} жит.',
                            color: AppTheme.systemIndigo,
                            icon: Icons.people_outline_rounded,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            ExcludeSemantics(
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: chevronBg,
                  shape: BoxShape.circle,
                  border: Border.all(color: chevronBorder, width: 0.8),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: chevronInk,
                  size: 18,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
