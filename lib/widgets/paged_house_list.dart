import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../management_registry/map_registry.dart';
import '../models/location_models.dart';
import '../providers/house_directory_providers.dart';
import '../services/location_service.dart';
import '../services/realtime_event_bus.dart';
import '../services/request_priority.dart';
import '../utils/realtime_screen_mixin.dart';
import 'map_house_rows.dart';

/// Used in place of building every house in a large boiler/organisation.
/// The loading row only mounts when the user reaches the end of a page.
class PagedHouseList extends ConsumerStatefulWidget {
  final int? boilerHouseId;
  final String query;
  final HouseBuildingKind? houseKind;
  final bool assignedOnly;
  final bool keepRowsDuringRefresh;
  // Only for the unfiltered first page of the selected boiler. No count
  // is inferred from a search, a partial page or the merged GIS rows.
  final void Function(int boilerId, int? previewCount, Future<void> done)? onBoilerRefresh;
  final Widget Function(BuildContext, SavedLocationResponse) itemBuilder;
  final RegistryMapSnapshot? registry;
  final bool Function(int id)? hasIncident;

  const PagedHouseList({
    super.key,
    required this.boilerHouseId,
    required this.query,
    required this.itemBuilder,
    this.houseKind,
    this.assignedOnly = false,
    this.keepRowsDuringRefresh = false,
    this.onBoilerRefresh,
    this.registry,
    this.hasIncident,
  });

  @override
  ConsumerState<PagedHouseList> createState() => _PagedHouseListState();
}

class _PagedHouseListState extends ConsumerState<PagedHouseList>
    with RealtimeScreenMixin<PagedHouseList> {
  static const _limit = 100;
  final _houses = <SavedLocationResponse>[];
  final _ids = <int>{};
  Timer? _timer;
  List<SavedLocationResponse>? _preview;
  Timer? _previewTimer;
  CancelToken? _active;
  CancelToken? _liveToken;
  Timer? _slowTimer;
  bool _slow = false;
  bool _hasMore = true;
  bool _loading = false;
  bool _error = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _reset();
    subscribeRealtime(
      const {'saved_location', 'boiler_house', 'management_company'},
      readsFromServer: true,
      // Same-turn commits are batched by the bus. Cancel the superseded
      // request before its response can briefly enable a removed house.
      window: Duration.zero,
      onEvents: (events) {
        final keep = widget.keepRowsDuringRefresh && ref.read(canFetchHousesProvider) &&
            events.every((e) => e.entityType == 'saved_location' &&
                (e.action == RealtimeAction.create || e.action == RealtimeAction.update ||
                    (e.action == RealtimeAction.reload && e.changes?['point_reload'] == true &&
                        e.affectedIds?.isNotEmpty == true)));
        // The scheduled GET already reads the newest page. A deletion
        // must still withdraw any preview retained from a previous edit.
        if (_timer?.isActive == true) {
          if (!keep && _preview != null) setState(_clearPreview);
          return;
        }
        setState(() => _reset(live: true, keep: keep));
      },
    );
  }

  @override
  void didUpdateWidget(PagedHouseList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.keepRowsDuringRefresh != oldWidget.keepRowsDuringRefresh ||
        widget.boilerHouseId != oldWidget.boilerHouseId ||
        widget.houseKind != oldWidget.houseKind ||
        widget.assignedOnly != oldWidget.assignedOnly ||
        widget.query != oldWidget.query) {
      _reset();
    }
  }

  void _clearPreview() {
    _previewTimer?.cancel();
    _previewTimer = null;
    _preview = null;
  }

  void _reset({bool live = false, bool keep = false}) {
    // Только визуальная подложка. Для повторного GET с нуля не используем
    // прежние курсоры. Серия событий не продлевает показ устаревших строк.
    final previewCount = keep && !_hasMore ? _houses.length : null;
    if (!keep) {
      _clearPreview();
    } else if (_houses.isNotEmpty) {
      _preview = List.of(_houses);
      _previewTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(_clearPreview);
      });
    }
    // Start the first change immediately. Only group the tail of a burst
    // when it already overtook a live read, cancelling that read now.
    final trailing = live && _active != null && identical(_active, _liveToken);
    _timer?.cancel();
    _cancelPage();
    _request++;
    _houses.clear();
    _ids.clear();
    _hasMore = true;
    _error = false;
    _loading = false;
    _timer = Timer(
      trailing
          ? const Duration(milliseconds: 90)
          : !live && widget.query.isNotEmpty
              ? const Duration(milliseconds: 300)
              : Duration.zero,
      live
          ? () => unawaited(ref.read(requestPriorityProvider).runLive(() => _livePage(previewCount)))
          : _nextPage,
    );
  }

  Future<void> _livePage(int? previewCount) {
    final result = _nextPage();
    final token = _liveToken = _active;
    if (token == null) return result;
    // A cancelled transport may not complete immediately. Release the live
    // slot and the header on cancellation, not after the 24-second timeout.
    final done = Future.any<void>([result, token.whenCancel.then<void>((_) {})]);
    final id = widget.boilerHouseId;
    if (id != null && widget.query.isEmpty && widget.houseKind == null && !widget.assignedOnly) {
      widget.onBoilerRefresh?.call(id, previewCount, done);
    }
    return done;
  }

  void _cancelPage() {
    _active?.cancel();
    _active = _liveToken = null;
    _slowTimer?.cancel();
    _slow = false;
  }

  Future<void> _nextPage() async {
    if (!mounted || !_hasMore || _loading || _timer?.isActive == true) return;
    _loading = true;
    if (_error) setState(() => _error = false);
    final request = ++_request;
    final token = _active = CancelToken();
    // Let a slow first lookup of a company finish. A user can retry or
    // change the search independently, including while Dio is backing off.
    _slowTimer = Timer(const Duration(seconds: 6), () {
      if (mounted && _request == request) setState(() => _slow = true);
    });
    try {
      final rows = await ref
          .read(locationServiceProvider)
          .mapHousePage(
            cancelToken: token,
            boilerHouseId: widget.boilerHouseId,
            assignedOnly: widget.assignedOnly,
            houseKind: widget.houseKind,
            query: widget.query,
            skip: _houses.length,
            afterId: _houses.isEmpty ? 0 : _houses.last.id,
            limit: _limit,
          )
          .timeout(
            const Duration(seconds: 24),
            onTimeout: () {
              token.cancel();
              throw TimeoutException('Поиск домов не завершился');
            },
          );
      if (!mounted || _request != request) return;
      if (rows.any((h) => _ids.contains(h.id))) {
        throw const FormatException('Repeated page of houses');
      }
      setState(() {
        _clearPreview();
        _houses.addAll(rows);
        _ids.addAll(rows.map((h) => h.id));
        _hasMore = rows.length == _limit;
      });
    } catch (_) {
      if (mounted && _request == request) {
        setState(() {
          _clearPreview();
          _error = true;
        });
      }
    } finally {
      if (_request == request) {
        _slowTimer?.cancel();
        _active = _liveToken = null;
        _loading = false;
        _slow = false;
      }
    }
  }

  @override
  void dispose() {
    _clearPreview();
    _timer?.cancel();
    _cancelPage();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(locationServiceProvider, (_, _) => setState(_reset));
    ref.listen(canFetchHousesProvider, (_, ready) {
      // Offline pages may contain only a few map points. Their length and
      // last ID cannot be used to continue paging the complete directory.
      if (ready) {
        setState(_reset);
      } else if (_preview != null) {
        setState(_clearPreview);
      }
    });
    // Keep every raw row for skip, afterId and repeated-page checks.
    final preview = _preview;
    final visible = MapHouseRows(preview ?? _houses, widget.registry);
    return SliverList.builder(
      itemCount: visible.length + (preview == null && (_hasMore || _houses.isEmpty) ? 1 : 0),
      itemBuilder: (context, index) {
        if (index < visible.length) {
          final row = visible.buildItem(
            context,
            index,
            widget.itemBuilder,
            hasIncident: widget.hasIncident,
          );
          if (preview == null) return row;
          return ExcludeSemantics(
            child: ExcludeFocus(
              child: IgnorePointer(child: Opacity(opacity: 0.75, child: row)),
            ),
          );
        }
        if (_error || _slow) {
          return Column(
            children: [
              Text(
                _slow
                    ? 'Поиск занимает больше времени, чем обычно.'
                    : 'Не удалось получить список домов.',
              ),
              TextButton.icon(
                onPressed: () {
                  if (_error && _houses.isNotEmpty) {
                    // Offset queries can return a repeated page after the
                    // directory changes. Restart from the first page then.
                    setState(_reset);
                    return;
                  }
                  if (_slow) {
                    _cancelPage();
                    _loading = false;
                  }
                  setState(() => _error = false);
                  _nextPage();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Повторить загрузку домов'),
              ),
            ],
          );
        }
        if (_hasMore) {
          final request = _request;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && request == _request) _nextPage();
          });
        }
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: _hasMore
                ? const CircularProgressIndicator(strokeWidth: 2)
                : const Text('Дома не найдены'),
          ),
        );
      },
    );
  }
}
