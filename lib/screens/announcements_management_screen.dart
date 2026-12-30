import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart' show OfflineOutboxDb;
import '../database/offline_identity.dart';
import '../models/announcement_models.dart';
import '../providers/announcement_publications.dart';
import '../repositories/offline_outbox_repository.dart';
import '../services/list_revalidation.dart';
import '../services/offline_cache_store.dart';
import '../services/tenant_service.dart';
import '../models/permission_key.dart';
import '../services/announcement_service.dart';
import '../services/permission_service.dart';
import '../services/realtime_event_bus.dart' show RealtimeAction;
import '../utils/app_theme.dart';
import '../utils/realtime_screen_mixin.dart';
import '../widgets/ios_ui.dart';
import 'announcement_editor_screen.dart';
import 'whatsapp_broadcast_screen.dart' if (dart.library.js_interop) 'web_modules.dart' show WhatsappBroadcastScreen;

/// Управление срочными объявлениями жильцам (Активные / Запланированные / Завершённые).
class AnnouncementsManagementScreen extends ConsumerStatefulWidget {
  const AnnouncementsManagementScreen({super.key});

  @override
  ConsumerState<AnnouncementsManagementScreen> createState() =>
      _AnnouncementsManagementScreenState();
}

class _AnnouncementsManagementScreenState
    extends ConsumerState<AnnouncementsManagementScreen>
    with RealtimeScreenMixin<AnnouncementsManagementScreen> {
  String _tab = 'active';
  final _session = TenantService.sessionGeneration;
  late final OfflineIdentity _owner;
  final _confirmed = <int, StaffAnnouncementItem>{};

  bool get _canRead => mounted &&
      _session == TenantService.sessionGeneration &&
      _owner == ref.read(offlineIdentityProvider) &&
      ref.read(permissionStateProvider).isLoaded &&
      ref.read(permissionStateProvider).hasPermission(PermissionKey.announcementRead);

  StaffAnnouncementsPage? _page;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _owner = ref.read(offlineIdentityProvider);
    ref.listenManual(
      permissionStateProvider.select(
        (p) => p.isLoaded && p.hasPermission(PermissionKey.announcementRead),
      ),
      (_, allowed) {
        _listRead?.cancel();
        ++_liveRequest;
        _confirmed.clear();
        _page = null;
        if (allowed) _load();
      },
    );
    ref.listenManual(announcementPublicationsProvider, (previous, next) {
      if (!_canRead || previous == null || next == null) return;
      final active = next.map((row) => row.id).toSet();
      final closed = previous.where((row) => !active.contains(row.id));
      if (closed.isNotEmpty) _refreshPublications(closed);
    });
    _load();
    subscribeRealtime(
      {'resident_announcement', 'account', 'saved_location'},
      readsFromServer: true,
      onEvents: (events) {
        for (final event in events) {
          if (event.entityType == 'resident_announcement' &&
              event.action == RealtimeAction.delete) {
            _confirmed.remove(event.entityIdInt);
          }
        }
        _load(silent: true);
      },
    );
  }

  ListRevalidation? _listRead;

  @override
  void dispose() {
    _listRead?.cancel();
    super.dispose();
  }

  int _liveRequest = 0;

  Future<void> _refreshPublications(Iterable<OfflineOutboxDb> closed) async {
    final repo = ref.read(offlineOutboxRepositoryProvider);
    final cache = ref.read(offlineCacheStoreProvider);
    for (final old in closed) {
      try {
        final receipt = await repo.getById(old.id);
        if (!_canRead) return;
        // A discarded operation also disappears from the active list.
        if (receipt == null || receipt.status != OutboxStatus.synced ||
            receipt.userId != _owner.user || receipt.organizationId != _owner.org ||
            receipt.idempotencyKey != old.idempotencyKey) {
          continue;
        }
        final id = receipt.docId;
        if (id == null || id <= 0) continue;
        final data = await cache.getRecord(OfflineCollections.residentAnnouncement, '$id');
        if (!_canRead) return;
        if (data == null) {
          _confirmed.remove(id);
        } else if (data['id'] == id && data['_local_pending'] != true) {
          _confirmed[id] = StaffAnnouncementItem.fromJson(data);
        }
      } catch (_) {
        // The DB may have closed on logout. The list GET is authoritative.
      }
    }
    if (!_canRead) return;
    setState(() {});
    await _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    _listRead?.cancel();
    if (!_canRead) {
      _loading = false;
      return;
    }
    final load = ++_liveRequest;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final tab = _tab;
      final refresh = _listRead = ListRevalidation();
      void apply(StaffAnnouncementsPage page) {
        if (!_canRead || load != _liveRequest || tab != _tab) return;
        setState(() {
          for (final item in page.items) {
            if (!item.offlineQueued) _confirmed.remove(item.id);
          }
          _page = page;
          _error = null;
          _loading = false;
        });
      }

      apply(await ref.read(announcementServiceProvider)
          .listAnnouncements(tab: tab, revalidation: refresh));
      refresh.listen((response) => apply(AnnouncementService.parseList(response)));
    } catch (e) {
      if (!_canRead || load != _liveRequest) return;
      if (!silent || _page == null || _loading) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _openWhatsappBroadcast() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const WhatsappBroadcastScreen()),
    );
  }

  Future<void> _openEditor([StaffAnnouncementItem? existing]) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AnnouncementEditorScreen(
          existing: existing,
          onSaved: (item) {
            if (!_canRead) return;
            _tab = item.status;
            if (!item.offlineQueued) _confirmed[item.id] = item;
          },
        ),
      ),
    );
    if (changed == true && mounted) _load();
  }

  Future<void> _stop(StaffAnnouncementItem item) async {
    try {
      await ref.read(announcementServiceProvider).stopAnnouncement(item.id);
      if (mounted && _canRead) {
        _confirmed.remove(item.id);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('Показ объявления остановлен'),
          backgroundColor: AppTheme.orange(context),
        ));
        _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Ошибка: $e'),
          backgroundColor: AppTheme.red(context),
        ));
      }
    }
  }

  Future<void> _extend(StaffAnnouncementItem item) async {
    final hours = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Продлить срок показа',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            for (final (h, label) in const [
              (6, '+ 6 часов'),
              (24, '+ 24 часа (1 день)'),
              (72, '+ 3 дня'),
              (168, '+ 7 дней'),
            ])
              ListTile(
                leading: const Icon(Icons.more_time_rounded),
                title: Text(label),
                onTap: () => Navigator.pop(ctx, h),
              ),
          ],
        ),
      ),
    );
    if (hours == null) return;
    try {
      await ref
          .read(announcementServiceProvider)
          .extendAnnouncement(item.id, addHours: hours);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('Срок показа продлён'),
          backgroundColor: AppTheme.green(context),
        ));
        _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Ошибка продления: $e'),
          backgroundColor: AppTheme.red(context),
        ));
      }
    }
  }

  Future<void> _delete(StaffAnnouncementItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить объявление?'),
        content: Text('«${item.title}» и статистика его просмотров будут удалены.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.red(ctx)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(announcementServiceProvider).deleteAnnouncement(item.id);
      if (mounted && _canRead) {
        _confirmed.remove(item.id);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('Объявление удалено'),
          backgroundColor: AppTheme.green(context),
        ));
        _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Ошибка удаления: $e'),
          backgroundColor: AppTheme.red(context),
        ));
      }
    }
  }

  Future<void> _showViews(StaffAnnouncementItem item) async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        builder: (ctx, scrollCtrl) => _AnnouncementViewsSheet(
          announcementId: item.id,
          scrollController: scrollCtrl,
          formatDateTime: _fmtDt,
        ),
      ),
    );
  }

  String _fmtDt(DateTime? dt) {
    if (dt == null) return '—';
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '$dd.$mm.${dt.year} $hh:$mi';
  }

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(permissionStateProvider);
    final canCreate = perms.hasPermission(PermissionKey.announcementCreate);
    final canUpdate = perms.hasPermission(PermissionKey.announcementUpdate);
    final canDelete = perms.hasPermission(PermissionKey.announcementDelete);
    ref.watch(tenantSessionProvider);
    ref.watch(offlineIdentityProvider);
    final publications = ref.watch(announcementPublicationsProvider);
    final page = _canRead ? _page : null;
    final items = !_canRead ? const <StaffAnnouncementItem>[] : visibleAnnouncements(
      tab: _tab,
      items: page?.items ?? const [],
      publications: publications,
      confirmed: _confirmed.values,
    );
    int? count(String tab, int? total) =>
        tab == _tab && items.length > (total ?? 0) ? items.length : total;
    final compact = MediaQuery.sizeOf(context).width < 520;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    final subtitleColor = dark
        ? const Color(0xFFD1D1D6)
        : const Color(0xFF48484F);

    return Scaffold(
      appBar: AppBar(
        centerTitle: !compact,
        titleSpacing: compact && canPop ? 4 : null,
        title: Padding(
          padding: compact ? const EdgeInsets.only(right: 10) : EdgeInsets.zero,
          child: Text(
            'Объявления жильцам',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: compact
                ? Theme.of(context).appBarTheme.titleTextStyle?.copyWith(
                      fontSize: 16,
                      height: 1.15,
                    )
                : null,
          ),
        ),
        actions: [
          if (!compact) ...[
            IosCircleIconButton(
              key: const Key('announcements_open_whatsapp_btn'),
              icon: Icons.chat_rounded,
              iconColor: const Color(0xFF25D366),
              tooltip: 'WhatsApp-рассылка абонентам',
              onPressed: _openWhatsappBroadcast,
            ),
            const SizedBox(width: 6),
          ],
          IosCircleIconButton(
            icon: Icons.refresh_rounded,
            tooltip: 'Обновить',
            onPressed: _load,
          ),
          const SizedBox(width: 8),
          if (canCreate && compact) ...[
            IosCircleIconButton(
              tooltip: 'Создать объявление',
              icon: Icons.add_rounded,
              iconColor: AppTheme.accent(context),
              onPressed: () => _openEditor(),
            ),
            const SizedBox(width: 12),
          ] else if (canCreate)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                onPressed: () => _openEditor(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Создать'),
              ),
            )
          else
            const SizedBox(width: 4),
        ],
      ),
      body: Center(
        child: IosAdaptiveBody(
          maxWidth: 900,
          child: Column(
            children: [
              // ── Быстрый переход в центр WhatsApp-рассылок ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                child: IosGlassCard(
                  key: const Key('announcements_whatsapp_banner'),
                  tintColor: const Color(0xFF25D366),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  onTap: _openWhatsappBroadcast,
                  child: Row(
                    children: [
                      const IosSquircleIcon(
                        icon: Icons.chat_rounded,
                        color: Color(0xFF25D366),
                        size: 38,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Объявления и рассылка в WhatsApp',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Все абоненты с телефоном · фильтр по сумме долга · выборочно или массово',
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.32,
                                color: subtitleColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: dark
                            ? const Color(0xFF4CE08A)
                            : const Color(0xFF128C7E),
                      ),
                    ],
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tab in [
                        ('active', 'Активные', count('active', page?.activeCount)),
                        ('scheduled', 'Запланированные', count('scheduled', page?.scheduledCount)),
                        ('expired', 'Завершённые', count('expired', page?.expiredCount)),
                      ])
                        ChoiceChip(
                          label: Text(tab.$3 == null ? tab.$2 : '${tab.$2} (${tab.$3})'),
                          showCheckmark: false,
                          selected: _tab == tab.$1,
                          onSelected: (selected) {
                            if (!selected) return;
                            setState(() => _tab = tab.$1);
                            _load();
                          },
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: !_canRead
                    ? const Center(child: Text('Нет доступа к списку объявлений'))
                    : _loading && items.isEmpty
                        ? const Center(child: CircularProgressIndicator())
                    : _error != null && items.isEmpty
                        ? SingleChildScrollView(child: IosEmptyState(
                            icon: Icons.error_outline_rounded,
                            iconColor: AppTheme.red(context),
                            title: 'Ошибка загрузки',
                            subtitle: _error!,
                            action: FilledButton.icon(
                              onPressed: _load,
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Повторить'),
                            ),
                          ))
                        : items.isEmpty
                            ? SingleChildScrollView(child: IosEmptyState(
                                icon: Icons.campaign_outlined,
                                title: 'Нет объявлений',
                                subtitle: _tab == 'active'
                                    ? 'Создайте срочное объявление для всех домов, конкретного дома или жильца.'
                                    : 'В этой вкладке объявлений нет.',
                                action: canCreate
                                    ? FilledButton.icon(
                                        onPressed: () => _openEditor(),
                                        icon: const Icon(Icons.add_rounded),
                                        label: const Text('Новое объявление'),
                                      )
                                    : null,
                              ))
                            : RefreshIndicator(
                                onRefresh: _load,
                                child: ListView.separated(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 6, 16, 36),
                                  itemCount: items.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 12),
                                  itemBuilder: (_, idx) => _buildCard(
                                    items[idx],
                                    canUpdate: canUpdate,
                                    canDelete: canDelete,
                                  ),
                                ),
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCard(
    StaffAnnouncementItem item, {
    required bool canUpdate,
    required bool canDelete,
  }) {
    final pColor = announcementPriorityColor(item.priority);

    return IosGlassCard(
      key: ValueKey('announcement_${item.id}'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IosSquircleIcon(
                icon: announcementPriorityIcon(item.priority),
                color: pColor,
                size: 36,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.targetSummary,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xFFC7C7CC)
                            : const Color(0xFF48484F),
                      ),
                    ),
                  ],
                ),
              ),
              IosStatusPill(
                label: announcementPriorityLabel(item.priority),
                color: pColor,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            item.body,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, height: 1.35),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (item.offlineQueued)
                IosStatusPill(
                  label: item.publicationError != null
                      ? 'Требует проверки' : 'Ожидает подтверждения',
                  color: item.publicationError != null
                      ? AppTheme.red(context) : AppTheme.orange(context),
                )
              else ...[
                IosStatusPill(
                  label: item.status == 'active'
                      ? (item.remainingSeconds > 0
                          ? 'Опубликовано · ${formatRemainingTime(item.remainingSeconds)}'
                          : 'Опубликовано')
                      : item.status == 'scheduled'
                          ? 'Старт: ${_fmtDt(item.startsAt)}'
                          : 'До: ${_fmtDt(item.expiresAt)}',
                  color: item.status == 'active'
                      ? AppTheme.green(context)
                      : Colors.grey,
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => _showViews(item),
                  child: IosStatusPill(
                    label:
                        'Просмотрели: ${item.viewsAccountsCount} ЛС (${item.viewsTotalCount})',
                    color: AppTheme.accent(context),
                  ),
                ),
              ],
              if (item.showOnEveryLaunch)
                const IosStatusPill(
                  label: 'Каждый вход',
                  color: Color(0xFF5856D6),
                )
              else
                const IosStatusPill(
                  label: 'Однократно',
                  color: Color(0xFF8E8E93),
                ),
            ],
          ),
          if (item.publicationError case final error?) ...[
            const SizedBox(height: 8),
            Text(error, style: TextStyle(color: AppTheme.red(context))),
          ],
          if (!item.offlineQueued) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _showViews(item),
                  icon: const Icon(Icons.visibility_rounded, size: 16),
                  label: const Text('Просмотры'),
                ),
                if (canUpdate)
                  OutlinedButton.icon(
                    onPressed: () => _openEditor(item),
                    icon: const Icon(Icons.edit_rounded, size: 16),
                    label: const Text('Редактировать'),
                  ),
                if (canUpdate)
                  OutlinedButton.icon(
                    onPressed: () => _extend(item),
                    icon: const Icon(Icons.more_time_rounded, size: 16),
                    label: const Text('Продлить'),
                  ),
                if (canUpdate && item.status == 'active')
                  FilledButton.tonalIcon(
                    onPressed: () => _stop(item),
                    icon: Icon(Icons.stop_circle_outlined,
                        size: 16, color: AppTheme.orange(context)),
                    label: const Text('Остановить'),
                  ),
                if (canDelete)
                  IconButton(
                    tooltip: 'Удалить',
                    icon: Icon(Icons.delete_outline_rounded,
                        color: AppTheme.red(context)),
                    onPressed: () => _delete(item),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Живой bottom sheet статистики просмотров (`ack`) объявления —
/// мгновенно обновляется по WebSocket при каждом ознакомлении жильцов.
class _AnnouncementViewsSheet extends ConsumerStatefulWidget {
  final int announcementId;
  final ScrollController scrollController;
  final String Function(DateTime?) formatDateTime;

  const _AnnouncementViewsSheet({
    required this.announcementId,
    required this.scrollController,
    required this.formatDateTime,
  });

  @override
  ConsumerState<_AnnouncementViewsSheet> createState() =>
      _AnnouncementViewsSheetState();
}

class _AnnouncementViewsSheetState
    extends ConsumerState<_AnnouncementViewsSheet>
    with RealtimeScreenMixin<_AnnouncementViewsSheet> {
  AnnouncementViewsPage? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    subscribeRealtime(
      {'resident_announcement'},
      readsFromServer: true,
      onEvents: (_) => _load(silent: true),
      where: (e) => e.affectsId(widget.announcementId),
    );
  }

  int _liveRequest = 0;

  Future<void> _load({bool silent = false}) async {
    final load = ++_liveRequest;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final page = await ref
          .read(announcementServiceProvider)
          .getViews(widget.announcementId);
      if (!mounted || load != _liveRequest) return;
      setState(() {
        _data = page;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || load != _liveRequest) return;
      if (!silent || _data == null) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(child: Text('Ошибка: $_error'));
    }
    final data = _data!;
    return Column(
      children: [
        IosSheetHeader(
          title: 'Кто просмотрел',
          subtitle:
              'Уникальных ЛС: ${data.uniqueAccountsCount} · Всего показов: ${data.totalViewsCount}',
          icon: Icons.visibility_rounded,
          iconColor: AppTheme.accent(context),
          onClose: () => Navigator.pop(context),
        ),
        Expanded(
          child: data.items.isEmpty
              ? const IosEmptyState(
                  icon: Icons.visibility_off_outlined,
                  title: 'Пока нет просмотров',
                  subtitle:
                      'Статистика появится, как только жильцы нажмут «Ознакомлен».',
                )
              : ListView.separated(
                  controller: widget.scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: data.items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final v = data.items[i];
                    return ListTile(
                      title: Text(
                        '${v.fio ?? 'Без ФИО'} · ЛС ${v.accountNumber ?? v.accountId}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${v.address ?? ''}\nПоследний показ: ${widget.formatDateTime(v.lastSeenAt)}',
                      ),
                      isThreeLine: true,
                      trailing: IosStatusPill(
                        label: '${v.viewsCount} раз',
                        color: AppTheme.accent(context),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
