import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../models/announcement_audience.dart';
import '../models/announcement_models.dart';
import '../models/permission_key.dart';
import '../services/permission_service.dart';
import '../services/tenant_service.dart';
import '../services/announcement_service.dart';
import '../services/base_api_service.dart';
import '../services/realtime_event_bus.dart';
import '../utils/compact_house_address.dart';
import '../utils/app_theme.dart';
import '../utils/error_message_mapper.dart';
import '../widgets/ios_ui.dart';
import '../widgets/live_conflict_guard.dart';
import 'whatsapp_broadcast_screen.dart' if (dart.library.js_interop) 'web_modules.dart' show WhatsappBroadcastScreen;
import '../widgets/paged_house_list.dart';
import '../widgets/house_kind_filter.dart';
import '../models/location_models.dart';

/// Редактор срочного таргетированного объявления жильцам с живым превью телефона.
class AnnouncementEditorScreen extends ConsumerStatefulWidget {
  final StaffAnnouncementItem? existing;
  final ValueChanged<StaffAnnouncementItem>? onSaved;
  final String? initialTargetType; // all | location | account
  final int? initialLocationId;
  final String? initialLocationName;
  final int? initialAccountId;
  final String? initialAccountLabel;

  const AnnouncementEditorScreen({
    super.key,
    this.existing,
    this.onSaved,
    this.initialTargetType,
    this.initialLocationId,
    this.initialLocationName,
    this.initialAccountId,
    this.initialAccountLabel,
  });

  @override
  ConsumerState<AnnouncementEditorScreen> createState() =>
      _AnnouncementEditorScreenState();
}

class _AnnouncementEditorScreenState
    extends ConsumerState<AnnouncementEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();

  String _priority = 'urgent';
  String _targetType = 'all';
  List<int> _selectedLocationIds = [];
  Map<int, String> _locationNames = {};
  int? _selectedAccountId;
  String? _selectedAccountLabel;

  DateTime _startsAt = DateTime.now();
  DateTime _expiresAt = DateTime.now().add(const Duration(hours: 24));
  int? _selectedPresetHours = 24;

  bool _showOnEveryLaunch = true;
  bool _forceFullscreen = true;
  bool _saving = false;
  final _session = TenantService.sessionGeneration;
  late final OfflineIdentity _owner;

  bool get _sameOwner => mounted &&
      _session == TenantService.sessionGeneration &&
      _owner == ref.read(offlineIdentityProvider);

  AnnouncementAudience? get _audience => AnnouncementAudience.fromTarget(
    _targetType,
    locationIds: _selectedLocationIds,
    accountId: _selectedAccountId,
  );

  bool _checkAccess(String permission) {
    final rights = ref.read(permissionStateProvider);
    if (_sameOwner && rights.isLoaded && rights.hasPermission(permission)) {
      return true;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Проверьте права доступа и откройте объявление заново'),
    ));
    return false;
  }

  LiveConflictController? _conflictCtrl;
  bool _suppressDirty = false;

  bool get _isEditing => widget.existing != null;

  static const _durationPresets = <(int, String)>[
    (2, '2 ч'),
    (6, '6 ч'),
    (12, '12 ч'),
    (24, '24 ч'),
    (72, '3 дня'),
    (168, '7 дней'),
  ];

  @override
  void initState() {
    super.initState();
    _owner = ref.read(offlineIdentityProvider);
    final e = widget.existing;
    if (e != null) {
      _titleCtrl.text = e.title;
      _bodyCtrl.text = e.body;
      _priority = e.priority;
      _targetType = e.targetType;
      _selectedLocationIds = List<int>.from(e.targetLocationIds);
      for (var i = 0; i < e.targetLocationIds.length; i++) {
        _locationNames[e.targetLocationIds[i]] =
            i < e.targetLocationNames.length
                ? e.targetLocationNames[i]
                : 'Дом #${e.targetLocationIds[i]}';
      }
      _selectedAccountId = e.targetAccountId;
      _selectedAccountLabel = e.targetSummary;
      _startsAt = e.startsAt;
      _expiresAt = e.expiresAt;
      _selectedPresetHours = null;
      _showOnEveryLaunch = e.showOnEveryLaunch;
      _forceFullscreen = e.forceFullscreen;
      _conflictCtrl = LiveConflictController(
        entityType: 'resident_announcement',
        detectChanges: true,
        reloadSnapshot: () async {
          final result = await ref.read(dioProvider).get('/announcements',
              queryParameters: const {'tab': 'all'});
          final rows = (result.data as Map)['items'] as List;
          final item = rows.whereType<Map>().where((r) => r['id'] == e.id).firstOrNull;
          return item == null ? null : Map<String, dynamic>.from(item);
        },
        entityId: e.id,
        initialVersion: e.updatedAt ?? e.createdAt.toUtc().toIso8601String(),
        readCurrentValues: () => {
          'title': _titleCtrl.text.trim(),
          'body': _bodyCtrl.text.trim(),
          'priority': _priority,
          'target_type': _targetType,
          'target_account_id': _selectedAccountId,
          'target_location_ids': List<int>.of(_selectedLocationIds),
          'starts_at': _startsAt.toUtc().toIso8601String(),
          'expires_at': _expiresAt.toUtc().toIso8601String(),
          'show_on_every_launch': _showOnEveryLaunch,
          'force_fullscreen': _forceFullscreen,
        },
        onSilentPatchCleanField: (field, val) {
          if (!mounted) return;
          _suppressDirty = true;
          try {
            switch (field) {
              case 'title':
                _titleCtrl.text = (val ?? '').toString();
                break;
              case 'body':
                _bodyCtrl.text = (val ?? '').toString();
                break;
              case 'priority':
                if (val != null) setState(() => _priority = val.toString());
                break;
              case 'target_type':
                if (val is String) setState(() => _targetType = val);
                break;
              case 'target_location_ids':
                setState(() {
                  _selectedLocationIds =
                      (val as List? ?? const []).whereType<int>().toList();
                  for (final id in _selectedLocationIds) {
                    _locationNames.putIfAbsent(id, () => 'Дом #$id');
                  }
                });
                break;
              case 'target_account_id':
                setState(() {
                  _selectedAccountId = (val as num?)?.toInt();
                  _selectedAccountLabel = val == null ? null : 'ЛС #$val';
                });
                break;
              case 'starts_at':
              case 'expires_at':
                final date = DateTime.tryParse('$val')?.toLocal();
                if (date == null) break;
                setState(() {
                  if (field == 'starts_at') {
                    _startsAt = date;
                  } else {
                    _expiresAt = date;
                  }
                  _selectedPresetHours = null;
                });
                break;
              case 'show_on_every_launch':
                if (val is bool) setState(() => _showOnEveryLaunch = val);
                break;
              case 'force_fullscreen':
                if (val is bool) setState(() => _forceFullscreen = val);
                break;
            }
          } finally {
            _suppressDirty = false;
          }
        },
        onAcceptServerData: (data) {
          if (!mounted) return;
          _suppressDirty = true;
          try {
            if (data.containsKey('title')) {
              _titleCtrl.text = (data['title'] ?? '').toString();
            }
            if (data.containsKey('body')) {
              _bodyCtrl.text = (data['body'] ?? '').toString();
            }
            setState(() {
              if (data['priority'] != null) {
                _priority = data['priority'].toString();
              }
              if (data['show_on_every_launch'] is bool) {
                _showOnEveryLaunch = data['show_on_every_launch'] as bool;
              }
              if (data['force_fullscreen'] is bool) {
                _forceFullscreen = data['force_fullscreen'] as bool;
              }
            });
          } finally {
            _suppressDirty = false;
          }
        },
      )..attach(ref.read(realtimeEventBusProvider), ref: ref);
    } else {
      _targetType = widget.initialTargetType ?? 'all';
      if (widget.initialLocationId != null) {
        _targetType = 'location';
        _selectedLocationIds = [widget.initialLocationId!];
        _locationNames[widget.initialLocationId!] =
            widget.initialLocationName ?? 'Дом #${widget.initialLocationId}';
      }
      if (widget.initialAccountId != null) {
        _targetType = 'account';
        _selectedAccountId = widget.initialAccountId;
        _selectedAccountLabel =
            widget.initialAccountLabel ?? 'ЛС #${widget.initialAccountId}';
      }
    }
    _titleCtrl.addListener(() {
      if (!_suppressDirty) _conflictCtrl?.markDirty('title');
      if (mounted) setState(() {});
    });
    _bodyCtrl.addListener(() {
      if (!_suppressDirty) _conflictCtrl?.markDirty('body');
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _conflictCtrl?.dispose();
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  void _applyPresetHours(int hours) {
    setState(() {
      _selectedPresetHours = hours;
      _expiresAt = _startsAt.add(Duration(hours: hours));
    });
  }

  Future<void> _pickDateTime({required bool isStart}) async {
    final current = isStart ? _startsAt : _expiresAt;
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null || !mounted) return;
    final dt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() {
      if (isStart) {
        _startsAt = dt;
        if (_selectedPresetHours != null) {
          _expiresAt = _startsAt.add(Duration(hours: _selectedPresetHours!));
        } else if (!_expiresAt.isAfter(_startsAt)) {
          _expiresAt = _startsAt.add(const Duration(hours: 6));
        }
      } else {
        _selectedPresetHours = null;
        _expiresAt = dt;
      }
    });
  }

  Future<void> _pickLocations() async {
    try {
      final names = Map<int, String>.of(_locationNames);
      final selected = Set<int>.from(_selectedLocationIds);
      HouseBuildingKind? kind;
      var query = '';

      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSt) {
            final theme = Theme.of(ctx);
            final isDark = theme.brightness == Brightness.dark;
            final secondary = _secondaryTextColor(ctx);
            final hintColor =
                isDark ? const Color(0xFFA8A8B2) : const Color(0xFF52525C);
            final media = MediaQuery.of(ctx);
            final size = media.size;
            final usableH = size.height - media.viewInsets.bottom;
            final screenW = size.width;
            final isNarrow = screenW < 420;
            final compact = usableH < 420;
            final isUltraShort = usableH < 250;
            final dialogWidth = isNarrow
                ? (screenW - 24).clamp(240.0, 460.0)
                : 460.0;
            final compactPad = compact
                ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
                : null;
            final compactActionSize = compact ? const Size(44, 44) : null;

            return Padding(
              padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
              child: MediaQuery.removeViewInsets(
                context: ctx,
                removeBottom: true,
                child: AlertDialog(
                  insetPadding: EdgeInsets.symmetric(
                    horizontal: isNarrow ? 12 : 20,
                    vertical: isUltraShort ? 2 : (compact ? 4 : 8),
                  ),
                  titlePadding: compact
                      ? EdgeInsets.zero
                      : EdgeInsets.fromLTRB(
                          isNarrow ? 16 : 20,
                          16,
                          isNarrow ? 16 : 20,
                          6,
                        ),
                  title: compact ? null : const Text('Выберите дома'),
                  contentPadding: EdgeInsets.fromLTRB(
                    isNarrow ? 14 : 16,
                    compact ? 8 : 12,
                    isNarrow ? 14 : 16,
                    compact ? 2 : 4,
                  ),
                  actionsPadding: EdgeInsets.fromLTRB(
                    isNarrow ? 12 : 16,
                    compact ? 0 : 2,
                    isNarrow ? 12 : 16,
                    compact ? 4 : 8,
                  ),
                  content: SizedBox(
                    width: dialogWidth,
                    height: 420,
                    child: Column(
                      children: [
                        TextField(
                          decoration: InputDecoration(
                            hintText: 'Поиск по адресу дома...',
                            hintMaxLines: 2,
                            hintStyle: TextStyle(color: hintColor),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 20,
                            ),
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 38,
                              minHeight: 38,
                            ),
                            isDense: true,
                            contentPadding: compactPad,
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (v) => setSt(() => query = v.trim()),
                        ),
                        HouseKindFilter(
                          value: kind,
                          padding: EdgeInsets.only(top: compact ? 4 : 8),
                          onChanged: (value) => setSt(() => kind = value),
                        ),
                        SizedBox(height: compact ? 4 : 8),
                        Expanded(
                          child: CustomScrollView(
                            key: ValueKey((query, kind)),
                            slivers: [
                              PagedHouseList(
                                boilerHouseId: null,
                                houseKind: kind,
                                query: query,
                                itemBuilder: (_, loc) => CheckboxListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  value: selected.contains(loc.id),
                                  dense: true,
                                  title: Text(
                                    compactHouseAddress(
                                      loc.name,
                                      query: query,
                                    ).label,
                                    semanticsLabel: loc.name,
                                    softWrap: true,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      height: 1.3,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  subtitle: Text(
                                    houseRegistryLabel(loc),
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.3,
                                      color: secondary,
                                    ),
                                  ),
                                  onChanged: (v) => setSt(() {
                                    if (v == true) {
                                      selected.add(loc.id);
                                      names[loc.id] = loc.name;
                                    } else {
                                      selected.remove(loc.id);
                                      names.remove(loc.id);
                                    }
                                  }),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  actions: [
                    if (compact)
                      IconButton(
                        tooltip: 'Отмена',
                        style: IconButton.styleFrom(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          minimumSize: compactActionSize,
                          padding: const EdgeInsets.all(8),
                        ),
                        onPressed: () => Navigator.pop(ctx, false),
                        icon: const Icon(Icons.close),
                      )
                    else
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Отмена'),
                      ),
                    FilledButton(
                      style: compact
                          ? FilledButton.styleFrom(
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              minimumSize: compactActionSize,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                            )
                          : null,
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text('Выбрать (${selected.length})'),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
      if (ok == true && mounted) {
        setState(() {
          _selectedLocationIds = selected.toList();
          _locationNames = names;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Не удалось загрузить список домов: ${ErrorMessageMapper.map(e)}'),
          backgroundColor: AppTheme.red(context),
        ));
      }
    }
  }

  Future<void> _pickAccount() async {
    final searchCtrl = TextEditingController();
    List<Map<String, dynamic>> results = [];
    bool loading = false;
    var generation = 0;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) {
          Future<void> runSearch() async {
            final request = ++generation;
            setSt(() => loading = true);
            try {
              final r = await ref
                  .read(announcementServiceProvider)
                  .searchAccounts(searchCtrl.text.trim());
              if (!ctx.mounted || request != generation) return;
              setSt(() {
                results = r;
                loading = false;
              });
            } catch (_) {
              if (ctx.mounted && request == generation) setSt(() => loading = false);
            }
          }

          final theme = Theme.of(ctx);
          final isDark = theme.brightness == Brightness.dark;
          final cs = theme.colorScheme;
          final secondary = _secondaryTextColor(ctx);
          final hintColor =
              isDark ? const Color(0xFFA8A8B2) : const Color(0xFF52525C);
          final media = MediaQuery.of(ctx);
          final size = media.size;
          final usableH = size.height - media.viewInsets.bottom;
          final screenW = size.width;
          final textScale = media.textScaler.scale(1.0);
          final isNarrow = screenW < 420;
          final compact = usableH < 420;
          final isUltraShort = usableH < 250;
          final dialogWidth = isNarrow
              ? (screenW - 24).clamp(240.0, 480.0)
              : (size.height < 420
                  ? (screenW - 24).clamp(480.0, 540.0)
                  : 480.0);
          final compactPad = compact
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
              : null;

          return Padding(
            padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
            child: MediaQuery.removeViewInsets(
              context: ctx,
              removeBottom: true,
              child: AlertDialog(
                insetPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: isUltraShort ? 2 : (compact ? 4 : 16),
                ),
                titlePadding: compact
                    ? EdgeInsets.zero
                    : EdgeInsets.fromLTRB(
                        isNarrow ? 16 : 24,
                        18,
                        isNarrow ? 16 : 24,
                        8,
                      ),
                contentPadding: EdgeInsets.fromLTRB(
                  isNarrow ? 14 : 18,
                  compact ? 8 : 6,
                  isNarrow ? 14 : 18,
                  compact ? 2 : 6,
                ),
                actionsPadding: EdgeInsets.fromLTRB(
                  isNarrow ? 12 : 18,
                  compact ? 0 : 2,
                  isNarrow ? 12 : 18,
                  compact ? 4 : 10,
                ),
                title: compact
                    ? null
                    : const Text('Выберите лицевой счёт'),
                content: SizedBox(
                  width: dialogWidth,
                  height: compact ? 420 : (usableH * 0.46).clamp(220.0, 380.0),
                  child: LayoutBuilder(
                    builder: (bCtx, box) {
                      final stackSearch =
                          box.maxWidth < (textScale >= 1.25 ? 390.0 : 320.0);
                      final searchField = TextField(
                        controller: searchCtrl,
                        autofocus: true,
                        onSubmitted: (_) => runSearch(),
                        onChanged: (_) => setSt(() {
                          ++generation;
                          loading = false;
                          results = [];
                        }),
                        decoration: InputDecoration(
                          hintText: 'Номер ЛС, ФИО или адрес...',
                          hintMaxLines: 2,
                          hintStyle: TextStyle(color: hintColor),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
                          ),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 38,
                            minHeight: 38,
                          ),
                          isDense: true,
                          contentPadding: compactPad,
                          border: const OutlineInputBorder(),
                        ),
                      );
                      final searchBtn = FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: Size(
                            stackSearch ? double.infinity : 44,
                            44,
                          ),
                          tapTargetSize: compact
                              ? MaterialTapTargetSize.shrinkWrap
                              : null,
                          padding: EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: compact ? 6 : 8,
                          ),
                        ),
                        onPressed: loading ? null : runSearch,
                        child: const Text('Найти'),
                      );

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (stackSearch) ...[
                            searchField,
                            SizedBox(height: compact ? 6 : 8),
                            searchBtn,
                          ] else
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(child: searchField),
                                const SizedBox(width: 8),
                                searchBtn,
                              ],
                            ),
                          SizedBox(height: compact ? 6 : 12),
                          Expanded(
                            child: loading
                                ? const Center(
                                    child: CircularProgressIndicator(),
                                  )
                                : results.isEmpty
                                    ? SingleChildScrollView(
                                        child: Container(
                                          padding: EdgeInsets.all(
                                            compact ? 10 : 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppTheme.subtleFill(bCtx),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(
                                              color:
                                                  AppTheme.glassBorder(bCtx),
                                            ),
                                          ),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Icon(
                                                Icons.person_search_rounded,
                                                size: 20,
                                                color: secondary,
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  'Введите номер ЛС, ФИО или адрес и нажмите «Найти»',
                                                  style: TextStyle(
                                                    fontSize: 13.5,
                                                    height: 1.4,
                                                    color: secondary,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      )
                                    : ListView.separated(
                                        itemCount: results.length,
                                        separatorBuilder: (_, _) =>
                                            const Divider(height: 1),
                                        itemBuilder: (_, i) {
                                          final a = results[i];
                                          final id = (a['id'] as num).toInt();
                                          final numStr =
                                              '${a['account_number'] ?? ''}';
                                          final fio =
                                              '${a['fio'] ?? ''}'.trim();
                                          final addr =
                                              '${a['address'] ?? ''}'.trim();
                                          return ListTile(
                                            contentPadding:
                                                const EdgeInsets.symmetric(
                                              horizontal: 4,
                                            ),
                                            dense: true,
                                            title: Text(
                                              'ЛС $numStr${fio.isNotEmpty ? ' · $fio' : ''}',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w600,
                                                color: cs.onSurface,
                                              ),
                                            ),
                                            subtitle: addr.isNotEmpty
                                                ? Text(
                                                    addr,
                                                    style: TextStyle(
                                                      color: secondary,
                                                    ),
                                                  )
                                                : null,
                                            onTap: () {
                                              setState(() {
                                                _selectedAccountId = id;
                                                _selectedAccountLabel =
                                                    'ЛС $numStr${fio.isNotEmpty ? ' · $fio' : ''}';
                                              });
                                              Navigator.pop(ctx);
                                            },
                                          );
                                        },
                                      ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                actions: [
                  TextButton(
                    style: compact
                        ? TextButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            minimumSize: const Size(44, 44),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                          )
                        : null,
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Закрыть'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    searchCtrl.dispose();
  }

  Future<void> _submit() async {
    if (_saving || (_conflictCtrl?.hasWarning ?? false)) return;
    final permission = _isEditing
        ? PermissionKey.announcementUpdate
        : PermissionKey.announcementCreate;
    if (!_checkAccess(permission)) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_targetType == 'location' && _selectedLocationIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Выберите хотя бы один дом'),
        backgroundColor: AppTheme.orange(context),
      ));
      return;
    }
    if (_targetType == 'account' && _selectedAccountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Выберите лицевой счёт жильца'),
        backgroundColor: AppTheme.orange(context),
      ));
      return;
    }
    final audience = _audience;
    if (audience == null) {
      _invalidRecipients();
      return;
    }
    if (!_expiresAt.isAfter(_startsAt)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Время окончания должно быть позже времени начала'),
        backgroundColor: AppTheme.orange(context),
      ));
      return;
    }

    setState(() => _saving = true);
    try {
      final payload = <String, dynamic>{
        'title': _titleCtrl.text.trim(),
        'body': _bodyCtrl.text.trim(),
        'priority': _priority,
        'target_type': _targetType,
        'target_location_ids':
            _targetType == 'location' ? audience.locationIds : null,
        'target_account_id':
            _targetType == 'account' ? audience.accountId : null,
        'starts_at': _startsAt.toUtc().toIso8601String(),
        'expires_at': _expiresAt.toUtc().toIso8601String(),
        'show_on_every_launch': _showOnEveryLaunch,
        'force_fullscreen': _forceFullscreen,
        'is_active': true,
      };
      final svc = ref.read(announcementServiceProvider);
      final saved = _isEditing
          ? await svc.updateAnnouncement(
              widget.existing!.id,
              payload,
              ifUnmodifiedSince: _conflictCtrl?.baseVersion,
            )
          : await svc.createAnnouncement(payload);
      if (!mounted || !_sameOwner || !_checkAccess(permission)) return;
      widget.onSaved?.call(saved);
      final message = saved.offlineQueued
          ? 'Сохранено на устройстве. Ожидает подтверждения'
          : saved.status == 'scheduled'
              ? 'Объявление запланировано на ${_fmtDt(saved.startsAt)}'
              : saved.status == 'expired'
                  ? 'Срок показа объявления истёк'
                  : _isEditing ? 'Объявление обновлено' : 'Объявление опубликовано для жильцов';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: saved.offlineQueued ? AppTheme.orange(context) : AppTheme.green(context),
      ));
      if (ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context, true);
    } catch (e) {
      if (!_sameOwner) return;
      if (_conflictCtrl?.handleHttpConflict(e) == true) {
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(ErrorMessageMapper.map(e)),
          backgroundColor: AppTheme.red(context),
        ));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _fmtDt(DateTime dt) {
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '$dd.$mm.${dt.year} $hh:$mi';
  }

  void _invalidRecipients() {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Выберите дома или лицевой счёт для объявления'),
    ));
  }

  void _openInWhatsapp() {
    if (_saving || !_checkAccess(PermissionKey.announcementRead)) return;
    final audience = _audience;
    if (audience == null) {
      _invalidRecipients();
      return;
    }
    final title = _titleCtrl.text.trim();
    final body = _bodyCtrl.text.trim();
    final composed = [
      if (title.isNotEmpty) '*$title*',
      if (body.isNotEmpty) body,
    ].join('\n\n');
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => WhatsappBroadcastScreen(
          initialTitle: title.isNotEmpty ? title : 'Объявление в WhatsApp',
          initialMessage: composed.isNotEmpty ? composed : null,
          announcementAudience: audience,
          announcementIsCurrent: () => _sameOwner,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final whatsappColor =
        isDark ? const Color(0xFF25D366) : const Color(0xFF128C7E);
    final isWide = width >= 940;
    final compactActions = width < 500 * MediaQuery.textScalerOf(context).scale(14) / 14;
    final titleText = _isEditing
        ? (width < 460 ? 'Правка объявления' : 'Редактировать объявление')
        : (width < 460 ? 'Новое объявление' : 'Новое объявление жильцам');
    return Scaffold(
      appBar: AppBar(
        titleSpacing: width < 460 ? 4 : null,
        title: Text(
          titleText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: width < 380 ? const TextStyle(fontSize: 16) : null,
        ),
        actions: compactActions ? [
          IconButton(
            key: const Key('announcement_editor_whatsapp_btn'),
            tooltip: 'WhatsApp',
            onPressed: _saving ? null : _openInWhatsapp,
            icon: Icon(Icons.chat_rounded, color: whatsappColor),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: IconButton.filled(
              tooltip: _isEditing ? 'Сохранить' : 'Опубликовать',
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(_isEditing ? Icons.save_rounded : Icons.send_rounded),
            ),
          ),
        ] : [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: OutlinedButton.icon(
              key: const Key('announcement_editor_whatsapp_btn'),
              onPressed: _saving ? null : _openInWhatsapp,
              icon: Icon(
                Icons.chat_rounded,
                size: 16,
                color: whatsappColor,
              ),
              label: Text(
                'WhatsApp',
                style: TextStyle(color: whatsappColor),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: whatsappColor),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : Text(_isEditing ? 'Сохранить' : 'Опубликовать'),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: isWide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.all(20),
                      child: _buildFormBody(),
                    ),
                  ),
                  SizedBox(
                    width: 390,
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(0, 20, 20, 20),
                      child: _buildPhonePreview(),
                    ),
                  ),
                ],
              )
            : SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildFormBody(),
                    const SizedBox(height: 18),
                    _buildPhonePreview(),
                  ],
                ),
              ),
      ),
    );
  }

  Color _secondaryTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFC7C7CC) : const Color(0xFF42424C);
  }

  Widget _sectionHeader(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          color: _secondaryTextColor(context),
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  int? _segmentedColumns(
    BuildContext context,
    Map<String, String> segments,
    double availableWidth,
  ) {
    if (!availableWidth.isFinite || segments.length <= 1) return null;
    final innerW = (availableWidth - 6).clamp(80.0, double.infinity);
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final style = DefaultTextStyle.of(context).style.merge(
          const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        );

    double labelW(String text) {
      final tp = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: textDirection,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      final w = tp.width;
      tp.dispose();
      return w;
    }

    final labels = segments.values.toList();
    final col3Max = innerW / labels.length - 14;
    if (labels.every((l) => labelW(l) <= col3Max)) {
      return null;
    }

    if (labels.length >= 2) {
      final col2Max = innerW / 2 - 14;
      var fitsTwo = true;
      for (var i = 0; i < labels.length; i += 2) {
        final rowItems = labels.skip(i).take(2).toList();
        final slotMax = rowItems.length == 2 ? col2Max : (innerW - 14);
        if (rowItems.any((l) => labelW(l) > slotMax)) {
          fitsTwo = false;
          break;
        }
      }
      if (fitsTwo) return 2;
    }
    return 1;
  }

  bool _fieldLabelFits(
    BuildContext context,
    String text,
    double fieldWidth, {
    required TextStyle labelStyle,
    required double horizontalInset,
  }) {
    if (!fieldWidth.isFinite) return true;
    final theme = Theme.of(context);
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);

    final effectiveLabelStyle = (theme.textTheme.bodyLarge ?? const TextStyle())
        .merge(theme.inputDecorationTheme.labelStyle)
        .merge(labelStyle);
    final unfloatedMaxW =
        (fieldWidth - horizontalInset - 12).clamp(20.0, double.infinity);
    final unfloated = TextPainter(
      text: TextSpan(text: text, style: effectiveLabelStyle),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final fitsUnfloated = unfloated.width <= unfloatedMaxW;
    unfloated.dispose();
    if (!fitsUnfloated) return false;

    final effectiveFloatingStyle = effectiveLabelStyle
        .merge(theme.inputDecorationTheme.floatingLabelStyle)
        .copyWith(
          fontSize: (effectiveLabelStyle.fontSize ?? 14.0) * 0.75,
        );
    final floatingMaxW =
        (fieldWidth - horizontalInset - 20).clamp(20.0, double.infinity);
    final floating = TextPainter(
      text: TextSpan(text: text, style: effectiveFloatingStyle),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final fitsFloating = floating.width <= floatingMaxW;
    floating.dispose();
    return fitsFloating;
  }

  Widget _buildAdaptiveFormField({
    required BuildContext context,
    required double fieldWidth,
    required double horizontalInset,
    required TextStyle labelStyle,
    required TextEditingController controller,
    required String label,
    required String hintText,
    required FormFieldValidator<String> validator,
    int? maxLength,
    int? maxLines = 1,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final secondary = _secondaryTextColor(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.5);
    final useExternal = !_fieldLabelFits(
      context,
      label,
      fieldWidth,
      labelStyle: labelStyle,
      horizontalInset: horizontalInset,
    );
    final field = TextFormField(
      controller: controller,
      maxLines: maxLines,
      maxLength: maxLength,
      scrollPadding: EdgeInsets.fromLTRB(
        20,
        (useExternal ? 34.0 : 24.0) * textScale,
        20,
        20,
      ),
      decoration: InputDecoration(
        labelText: useExternal ? null : label,
        labelStyle: labelStyle,
        hintText: useExternal && maxLines == 1 ? null : hintText,
        hintStyle: TextStyle(
          color: isDark ? const Color(0xFFA8A8B2) : const Color(0xFF5A5A64),
        ),
        helperText: useExternal && maxLines == 1 ? hintText : null,
        helperMaxLines: useExternal && maxLines == 1 ? 3 : null,
        helperStyle: TextStyle(fontSize: 12, height: 1.35, color: secondary),
        counterStyle: TextStyle(fontSize: 12, color: secondary),
        border: const OutlineInputBorder(),
      ),
      validator: validator,
    );
    if (!useExternal) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          softWrap: true,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.3,
            fontWeight: FontWeight.w600,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 6),
        field,
      ],
    );
  }

  Widget _buildDateTimeRow({
    required BuildContext context,
    required double availableWidth,
    required IconData icon,
    required String title,
    required DateTime value,
    required VoidCallback onPick,
  }) {
    final cs = Theme.of(context).colorScheme;
    final secondary = _secondaryTextColor(context);
    final formatted = _fmtDt(value);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final useCompact = availableWidth < 360 || textScale >= 1.2;

    if (!useCompact) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: secondary),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: cs.onSurface,
          ),
        ),
        subtitle: Text(
          formatted,
          style: TextStyle(
            color: secondary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        trailing: TextButton(
          onPressed: onPick,
          child: const Text('Изменить'),
        ),
      );
    }

    final parts = formatted.split(' ');
    final datePart = parts.isNotEmpty ? parts.first : formatted;
    final timePart = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    final valueStyle = TextStyle(
      fontSize: 14,
      height: 1.3,
      fontWeight: FontWeight.w500,
      color: cs.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 20, color: secondary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  softWrap: true,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 28),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 4,
              children: [
                if (timePart.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      Text(datePart, softWrap: false, style: valueStyle),
                      Text(timePart, softWrap: false, style: valueStyle),
                    ],
                  )
                else
                  Text(formatted, style: valueStyle),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: onPick,
                  child: const Text('Изменить'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormBody() {
    final theme = Theme.of(context);
    final secondary = _secondaryTextColor(context);
    final resolvedContentPad = theme.inputDecorationTheme.contentPadding
        ?.resolve(Directionality.of(context));
    final fieldHorizontalInset = (resolvedContentPad?.horizontal ?? 24.0) + 4.0;
    final fieldLabelStyle = TextStyle(
      fontSize: 14,
      letterSpacing: 0,
      color: secondary,
    );
    const audienceSegments = {
      'all': 'Все дома',
      'location': 'Дома',
      'account': 'Жилец (ЛС)',
    };
    const prioritySegments = {
      'info': 'Обычное',
      'warning': 'Важное',
      'urgent': 'Срочное',
    };

    return LayoutBuilder(
      builder: (ctx, box) {
        final cardInnerW = (box.maxWidth - 28).clamp(160.0, double.infinity);
        final audienceCols =
            _segmentedColumns(ctx, audienceSegments, cardInnerW);
        final priorityCols =
            _segmentedColumns(ctx, prioritySegments, cardInnerW);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_conflictCtrl != null)
              LiveConflictBanner(
                controller: _conflictCtrl!,
                entityLabel: 'Объявление',
                onCloseDeleted: () => Navigator.of(context).pop(),
              ),
            _sectionHeader(ctx, 'Аудитория'),
            IosGlassCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  IosSegmentedControl<String>(
                    segments: audienceSegments,
                    selected: _targetType,
                    columns: audienceCols,
                    unselectedTextColor: secondary,
                    onChanged: (v) => setState(() => _targetType = v),
                  ),
                  if (_targetType == 'location') ...[
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _pickLocations,
                        icon: const Icon(Icons.search_rounded, size: 18),
                        label: Text(
                          _selectedLocationIds.isEmpty
                              ? 'Выбрать дома...'
                              : 'Выбрано домов: ${_selectedLocationIds.length} (изменить)',
                        ),
                      ),
                    ),
                    if (_selectedLocationIds.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final id in _selectedLocationIds)
                            Chip(
                              label: Text(_locationNames[id] ?? 'Дом #$id'),
                              onDeleted: () =>
                                  setState(() => _selectedLocationIds.remove(id)),
                            ),
                        ],
                      ),
                    ],
                  ],
                  if (_targetType == 'account') ...[
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _pickAccount,
                        icon: const Icon(Icons.person_search_rounded, size: 18),
                        label: Text(
                          _selectedAccountLabel ??
                              'Найти лицевой счёт / жильца...',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            _sectionHeader(ctx, 'Содержание и срочность'),
            IosGlassCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  IosSegmentedControl<String>(
                    segments: prioritySegments,
                    selected: _priority,
                    columns: priorityCols,
                    unselectedTextColor: secondary,
                    onChanged: (v) => setState(() => _priority = v),
                  ),
                  const SizedBox(height: 14),
                  _buildAdaptiveFormField(
                    context: ctx,
                    fieldWidth: cardInnerW,
                    horizontalInset: fieldHorizontalInset,
                    labelStyle: fieldLabelStyle,
                    controller: _titleCtrl,
                    maxLength: 200,
                    label: 'Заголовок объявления',
                    hintText: 'Например: Аварийное отключение воды',
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Введите заголовок'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  _buildAdaptiveFormField(
                    context: ctx,
                    fieldWidth: cardInnerW,
                    horizontalInset: fieldHorizontalInset,
                    labelStyle: fieldLabelStyle,
                    controller: _bodyCtrl,
                    maxLines: 5,
                    maxLength: 5000,
                    label: 'Текст объявления',
                    hintText:
                        'Опишите детали крупно и понятно для жильцов...',
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Введите текст'
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _sectionHeader(ctx, 'Срок действия и режим показа'),
            IosGlassCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Быстрый выбор длительности:',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (hours, label) in _durationPresets)
                        ChoiceChip(
                          label: Text(label),
                          selected: _selectedPresetHours == hours,
                          onSelected: (_) => _applyPresetHours(hours),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildDateTimeRow(
                    context: ctx,
                    availableWidth: cardInnerW,
                    icon: Icons.play_arrow_rounded,
                    title: 'Начало показа',
                    value: _startsAt,
                    onPick: () => _pickDateTime(isStart: true),
                  ),
                  const Divider(height: 1),
                  _buildDateTimeRow(
                    context: ctx,
                    availableWidth: cardInnerW,
                    icon: Icons.stop_rounded,
                    title: 'Окончание показа',
                    value: _expiresAt,
                    onPick: () => _pickDateTime(isStart: false),
                  ),
                  const Divider(height: 1),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Показывать при каждом входе пока действует срок',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        'Если выключить — покажется на весь экран только 1 раз до «Ознакомлен», но останется в Колокольчике',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.38,
                          color: secondary,
                        ),
                      ),
                    ),
                    value: _showOnEveryLaunch,
                    onChanged: (v) => setState(() => _showOnEveryLaunch = v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Поднимать на весь экран поверх приложения',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    value: _forceFullscreen,
                    onChanged: (v) => setState(() => _forceFullscreen = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                onPressed: _saving ? null : _submit,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        _isEditing
                            ? Icons.save_rounded
                            : Icons.campaign_rounded,
                      ),
                label: Text(
                  _isEditing
                      ? 'Сохранить изменения'
                      : 'Опубликовать объявление',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildPhonePreview() {
    final accent = announcementPriorityColor(_priority);
    final icon = announcementPriorityIcon(_priority);
    final secondary = _secondaryTextColor(context);
    final title = _titleCtrl.text.trim().isEmpty
        ? 'Заголовок объявления'
        : _titleCtrl.text.trim();
    final body = _bodyCtrl.text.trim().isEmpty
        ? 'Так объявление загорится на весь экран телефона жильца при входе в приложение.'
        : _bodyCtrl.text.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(context, 'Предпросмотр экрана жильца (макет)'),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'Только макет — так объявление откроется у жильца. Чтобы отправить, нажмите «Опубликовать».',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.38,
              color: secondary,
            ),
          ),
        ),
        IgnorePointer(
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF111318),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: accent, width: 3),
              boxShadow: [
                BoxShadow(
                  color: accent.withAlpha(70),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: accent.withAlpha(45),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        announcementPriorityLabel(_priority).toUpperCase(),
                        style: TextStyle(
                          color: accent,
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const Text(
                      'Макет · 1 из 1',
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: accent.withAlpha(40),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: accent, size: 34),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'СООБЩЕНИЕ ОТ УПРАВЛЯЮЩЕЙ КОМПАНИИ',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white60,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    body,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                  decoration: BoxDecoration(
                    color: accent.withAlpha(210),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Column(
                    children: [
                      Text(
                        'Ознакомлен / Понятно',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Кнопка в приложении жильца (макет)',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
