import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../models/organization_models.dart';
import '../services/backup_service.dart';
import '../providers/connectivity_provider.dart';
import '../services/tenant_service.dart';
import '../repositories/offline_outbox_repository.dart';
import '../services/data_sync_service.dart';
import '../services/full_dump_service.dart';
import '../services/realtime_event_bus.dart';
import '../services/sync_service.dart';
import '../utils/app_theme.dart';
import '../utils/constants.dart';
import '../utils/error_message_mapper.dart';
import '../widgets/controlled_dialog.dart';
import '../widgets/ios_ui.dart';

final backupsProvider =
    FutureProvider.autoDispose.family<BackupList, int>((ref, orgId) async {
  ref.watch(offlineIdentityProvider);
  ref.watch(tenantSessionProvider);
  final bus = ref.read(realtimeEventBusProvider);
  final sub = bus
      .onEntitiesCoalesced({'backup'}, readsFromServer: true)
      .listen((events) {
    final relevant = events.any((e) =>
        e.action == RealtimeAction.reload ||
        e.organizationId == null ||
        e.organizationId == orgId);
    if (relevant) ref.invalidateSelf();
  });
  ref.onDispose(sub.cancel);
  return ref.watch(backupServiceProvider).list(orgId);
});

final fullDumpManifestPreviewProvider =
    FutureProvider.autoDispose<FullDumpManifestPreview>((ref) async {
  ref.watch(offlineIdentityProvider);
  return ref.watch(fullDumpServiceProvider).fetchServerManifestPreview();
});

/// Резервные копии одной организации.
///
/// Откат затрагивает ТОЛЬКО эту организацию — остальные компании не
/// меняются. Перед каждым откатом сервер сам снимает копию «как было»,
/// поэтому случайное восстановление можно отменить.
class BackupsScreen extends ConsumerWidget {
  final OrganizationResponse organization;

  const BackupsScreen({super.key, required this.organization});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = (
      orgId: organization.id,
      session: ref.watch(tenantSessionProvider),
      identity: ref.watch(offlineIdentityProvider),
      server: AppConstants.baseUrl,
    );
    return _BackupPage(key: ValueKey(owner), organization: organization, owner: owner);
  }
}

typedef _BackupOwner = ({int orgId, int session, OfflineIdentity identity, String server});

class _BackupPage extends ConsumerStatefulWidget {
  const _BackupPage({super.key, required this.organization, required this.owner});

  final OrganizationResponse organization;
  final _BackupOwner owner;

  @override
  ConsumerState<_BackupPage> createState() => _BackupsScreenState();
}

class _BackupsScreenState extends ConsumerState<_BackupPage> {
  bool _busy = false;
  bool _confirmingUndo = false;
  bool _dumpingServer = false;
  bool _dumpingLocal = false;
  double? _downloadProgress;
  String? _lastSafetyId;
  String? _restoreMessage;
  bool _unknown = false;
  bool _reloadFailed = false;

  bool get _sameOwner => mounted &&
      widget.owner.orgId == _orgId &&
      widget.owner.session == TenantService.sessionGeneration &&
      widget.owner.server == AppConstants.baseUrl &&
      widget.owner.identity == ref.read(offlineIdentityProvider);

  int get _orgId => widget.organization.id;

  bool get _anyBusy => _busy || _dumpingServer || _dumpingLocal;

  Future<void> _downloadFullServerDump() async {
    setState(() {
      _dumpingServer = true;
      _downloadProgress = null;
    });
    try {
      final res = await ref
          .read(fullDumpServiceProvider)
          .downloadAndExportServerFullDump(
            includeMedia: true,
            onProgress: (p) {
              if (mounted) setState(() => _downloadProgress = p);
            },
          );
      final details = [
        if (res.tablesCount != null) 'таблиц: ${res.tablesCount}',
        if (res.totalRows != null) 'строк: ${res.totalRows}',
        if (res.mediaFilesCount != null) 'медиа: ${res.mediaFilesCount}',
      ].join(' · ');
      _toastSuccess(
        details.isEmpty
            ? 'Полный дамп сервера выгружен (${res.fileName})'
            : 'Полный дамп выгружен ($details)',
      );
    } catch (e) {
      _toastError(_errorText(e));
    } finally {
      if (mounted) {
        setState(() {
          _dumpingServer = false;
          _downloadProgress = null;
        });
      }
    }
  }

  Future<void> _exportLocalDump() async {
    setState(() => _dumpingLocal = true);
    try {
      final artifact =
          await ref.read(fullDumpServiceProvider).exportLocalDatabaseDump();
      final tables = artifact.manifest['tables_count'] ?? 0;
      final rows = artifact.manifest['total_rows'] ?? 0;
      _toastSuccess(
        'Локальный дамп проверен и выгружен (таблиц: $tables, строк: $rows)',
      );
    } catch (e) {
      _toastError(_errorText(e));
    } finally {
      if (mounted) setState(() => _dumpingLocal = false);
    }
  }

  Future<void> _create() async {
    final note = await _askNote();
    if (note == null || !mounted) return;

    setState(() => _busy = true);
    try {
      if (ref.read(isOfflineProvider)) {
        final scope = ref.read(outboxActorScopeProvider);
        if (!TenantService.isSuperadmin || scope.userId <= 0) {
          throw StateError('Для резервного копирования нужны права владельца сервиса');
        }
        await ref.read(offlineOutboxRepositoryProvider).enqueue(
          organizationId: scope.organizationId,
          userId: scope.userId,
          operationType: 'server_backup',
          title: 'Резервная копия · ${widget.organization.name}',
          endpoint: '/backups/$_orgId',
          payload: {if (note.isNotEmpty) 'note':note},
        );
        if (mounted) _toastSuccess('Заявка сохранена. Сервер создаст копию после подключения.');
        return;
      }
      final info = await ref.read(backupServiceProvider).create(
            _orgId,
            note: note.isEmpty ? null : note,
          );
      if (!mounted) return;
      ref.invalidate(backupsProvider(_orgId));
      _toastSuccess('Копия создана: ${info.totalRows} записей, ${info.sizeLabel}');
    } catch (e) {
      _toastError(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askNote() async {
    final controller = TextEditingController();
    return showControlledDialog<String>(
      controllers: [controller],
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final cs = theme.colorScheme;
        final dark = theme.brightness == Brightness.dark;
        final secondary = _secondaryTextColor(ctx);
        final hintColor =
            dark ? const Color(0xFFA8A8B3) : const Color(0xFF5A5A64);
        final mq = MediaQuery.of(ctx);
        final availH = mq.size.height - mq.viewInsets.bottom;
        final narrow = mq.size.width < 420;
        final hPad = narrow ? 14.0 : 18.0;

        return Dialog(
          insetPadding: EdgeInsets.symmetric(
            horizontal: narrow ? 12 : 24,
            vertical: availH < 260 ? 4 : (availH < 360 ? 10 : 16),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.dialogCornerRadius),
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final boxH = constraints.maxHeight;
                final tightH = boxH < 250;
                final compactH = boxH < 340;

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          hPad,
                          tightH ? 6 : (compactH ? 12 : 16),
                          hPad,
                          tightH ? 6 : 12,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Создать копию',
                              style: TextStyle(
                                fontSize: tightH ? 15.5 : 18,
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                                color: cs.onSurface,
                              ),
                            ),
                            SizedBox(height: tightH ? 3 : 8),
                            Text(
                              'Организация: ${widget.organization.name}',
                              style: TextStyle(
                                fontSize: tightH ? 12.5 : 13.5,
                                height: 1.3,
                                color: secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Divider(
                      height: 1,
                      thickness: 0.75,
                      color: AppTheme.glassBorder(ctx),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        hPad,
                        tightH ? 5 : 10,
                        hPad,
                        tightH ? 5 : 12,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ExcludeSemantics(
                            child: Padding(
                              padding: EdgeInsets.only(bottom: tightH ? 3 : 6),
                              child: Text(
                                'Примечание (необязательно)',
                                style: TextStyle(
                                  fontSize: tightH ? 12 : 13,
                                  fontWeight: FontWeight.w600,
                                  height: 1.2,
                                  color: cs.onSurface,
                                ),
                              ),
                            ),
                          ),
                          Semantics(
                            container: true,
                            label: 'Примечание (необязательно)',
                            child: TextField(
                              controller: controller,
                              maxLength: 300,
                              style: TextStyle(
                                fontSize: tightH ? 13.5 : 15,
                                height: 1.2,
                                color: cs.onSurface,
                              ),
                              decoration: InputDecoration(
                                hintText: 'например: перед импортом данных',
                                hintMaxLines: tightH ? 1 : 2,
                                hintStyle: TextStyle(
                                  fontSize: tightH ? 12.5 : 13.5,
                                  color: hintColor,
                                ),
                                isDense: tightH,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: tightH ? 6 : 10,
                                ),
                                counterStyle: TextStyle(
                                  fontSize: tightH ? 10.5 : 12,
                                  height: 1.05,
                                  color: secondary,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(height: tightH ? 4 : 8),
                          Wrap(
                            alignment: WrapAlignment.end,
                            spacing: narrow ? 6 : 8,
                            runSpacing: 6,
                            children: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: narrow ? 10 : 12,
                                    vertical: tightH ? 4 : 8,
                                  ),
                                  minimumSize: Size(0, tightH ? 36 : 42),
                                  tapTargetSize: tightH
                                      ? MaterialTapTargetSize.shrinkWrap
                                      : MaterialTapTargetSize.padded,
                                ),
                                child: const Text('Отмена'),
                              ),
                              FilledButton(
                                onPressed: () =>
                                    Navigator.pop(ctx, controller.text.trim()),
                                style: FilledButton.styleFrom(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: narrow ? 14 : 16,
                                    vertical: tightH ? 4 : 8,
                                  ),
                                  minimumSize: Size(0, tightH ? 36 : 42),
                                  tapTargetSize: tightH
                                      ? MaterialTapTargetSize.shrinkWrap
                                      : MaterialTapTargetSize.padded,
                                ),
                                child: const Text('Создать'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Future<void> _restore(BackupInfo backup) async {
    if (_anyBusy || !_sameOwner) return;
    // Откат перезаписывает все данные организации — подтверждение
    // обязательно, и в нём сразу видно, к какому состоянию вернёмся.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final cs = theme.colorScheme;
        final dark = theme.brightness == Brightness.dark;
        final secondary = _secondaryTextColor(ctx);
        final mq = MediaQuery.of(ctx);
        final narrow = mq.size.width < 420;
        final shortH = mq.size.height < 420;
        final hInset = narrow ? 12.0 : 24.0;
        final hPad = narrow ? 14.0 : 18.0;
        final maxDialogW = (mq.size.width - hInset * 2).clamp(240.0, 440.0);
        final contentW = maxDialogW - hPad * 2;

        return AlertDialog(
          insetPadding: EdgeInsets.symmetric(
            horizontal: hInset,
            vertical: shortH ? 8 : 16,
          ),
          titlePadding: EdgeInsets.fromLTRB(
            hPad,
            shortH ? 12 : 20,
            hPad,
            shortH ? 6 : 10,
          ),
          contentPadding: EdgeInsets.fromLTRB(
            hPad,
            0,
            hPad,
            shortH ? 4 : 8,
          ),
          actionsPadding: EdgeInsets.fromLTRB(
            hPad,
            shortH ? 6 : 8,
            hPad,
            shortH ? 10 : 16,
          ),
          title: Text(
            'Откатить данные?',
            style: TextStyle(
              fontSize: shortH ? 16 : 19,
              fontWeight: FontWeight.w700,
              height: 1.2,
              color: cs.onSurface,
            ),
          ),
          content: SizedBox(
            width: contentW,
            child: _RestoreScrollArea(
              borderColor: AppTheme.glassBorder(ctx),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Организация «${widget.organization.name}» вернётся к '
                    'состоянию на:',
                    style: TextStyle(
                      fontSize: shortH ? 12.5 : 13.5,
                      height: 1.3,
                      color: cs.onSurface,
                    ),
                  ),
                  SizedBox(height: shortH ? 4 : 6),
                  Text(
                    backup.dateLabel,
                    style: TextStyle(
                      fontSize: shortH ? 13 : 14,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      color: cs.onSurface,
                    ),
                  ),
                  if (backup.note != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      backup.note!,
                      style: TextStyle(
                        fontSize: shortH ? 12 : 12.5,
                        height: 1.32,
                        color: secondary,
                      ),
                    ),
                  ],
                  SizedBox(height: shortH ? 8 : 12),
                  Text(
                    'Будет заменено ${backup.totalRows} записей: дома, '
                    'котельные, лицевые счета, начисления, оплаты.',
                    style: TextStyle(
                      fontSize: shortH ? 12 : 12.5,
                      height: 1.35,
                      color: cs.onSurface,
                    ),
                  ),
                  SizedBox(height: shortH ? 8 : 10),
                  Container(
                    padding: EdgeInsets.all(shortH ? 8 : 10),
                    decoration: BoxDecoration(
                      color: AppTheme.green(ctx).withAlpha(dark ? 34 : 26),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _readableGreen(ctx).withAlpha(dark ? 90 : 70),
                        width: 0.75,
                      ),
                    ),
                    child: Text(
                      'Перед откатом автоматически сохранится текущее состояние — '
                      'если откат окажется лишним, к нему можно вернуться.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Другие организации не затрагиваются.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.32,
                      color: secondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              style: TextButton.styleFrom(
                padding: EdgeInsets.symmetric(
                  horizontal: narrow ? 10 : 12,
                  vertical: shortH ? 6 : 8,
                ),
                minimumSize: Size(0, shortH ? 38 : 42),
                tapTargetSize: shortH
                    ? MaterialTapTargetSize.shrinkWrap
                    : MaterialTapTargetSize.padded,
              ),
              child: const Text('Отмена'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.red(ctx),
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(
                  horizontal: narrow ? 14 : 16,
                  vertical: shortH ? 6 : 8,
                ),
                minimumSize: Size(0, shortH ? 38 : 42),
                tapTargetSize: shortH
                    ? MaterialTapTargetSize.shrinkWrap
                    : MaterialTapTargetSize.padded,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Откатить'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) await _applyRestore(backup.backupId);
  }

  Future<void> _undoRestore(String safetyId) async {
    bool allowed() => _sameOwner && !_anyBusy && !_unknown &&
        _lastSafetyId == safetyId && !ref.read(isOfflineProvider) &&
        TenantService.isSuperadmin && widget.owner.identity.user != null &&
        ModalRoute.of(context)?.isCurrent == true;
    if (_confirmingUndo || !allowed()) return;
    _confirmingUndo = true;
    try {
      final confirmed = await showIosConfirmDialog(
        context,
        title: 'Вернуть как было?',
        message: 'В организации «${widget.organization.name}» будут заменены данные, '
            'включая изменения после отката.',
        confirmLabel: 'Восстановить',
        isDestructive: true,
        icon: Icons.restore_rounded,
      );
      if (confirmed && allowed()) await _applyRestore(safetyId, undo: true);
    } finally {
      _confirmingUndo = false;
    }
  }

  Future<void> _applyRestore(String id, {bool undo = false}) async {
    if (!_sameOwner || _anyBusy || _unknown) return;
    if (!TenantService.isSuperadmin || widget.owner.identity.user == null) {
      _toastError('Для восстановления нужны права суперадминистратора');
      return;
    }
    if (ref.read(isOfflineProvider)) {
      _toastError('Для восстановления подключитесь к серверу');
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await ref.read(backupServiceProvider).restore(_orgId, id);
      if (!_sameOwner) return;
      final safety = result.safetyBackupId;
      setState(() {
        _lastSafetyId = safety == null || safety.isEmpty ? null : safety;
        _restoreMessage = undo
            ? 'Состояние до отката возвращено. Записей восстановлено — ${result.totalInserted}.'
            : 'Откат выполнен. Записей восстановлено — ${result.totalInserted}.';
        _reloadFailed = false;
      });
    } catch (e) {
      if (!_sameOwner) return;
      final status = e is DioException ? e.response?.statusCode : null;
      if (status != null && status >= 400 && status < 500 && status != 408) {
        setState(() => _busy = false);
        _toastError(ErrorMessageMapper.map(e));
        return;
      }
      setState(() {
        _lastSafetyId = null;
        _restoreMessage = 'Сервер не подтвердил восстановление. '
            'Оно могло завершиться. Сверьте список копий перед новым действием.';
        _unknown = true;
        _reloadFailed = false;
        _busy = false;
      });
      ref.invalidate(backupsProvider(_orgId));
      return;
    }
    // The write is final. A failed refresh must never resubmit it.
    await _refreshAfterRestore();
  }

  Future<void> _refreshAfterRestore() async {
    if (!_sameOwner) return;
    setState(() => _busy = true);
    try {
      await ref.read(dataSyncServiceProvider).performSystemReload(organizationId: _orgId);
      if (!_sameOwner) return;
      await ref.read(syncServiceProvider).incrementalSync();
      if (_sameOwner) setState(() => _reloadFailed = false);
    } catch (_) {
      if (_sameOwner) setState(() => _reloadFailed = true);
    } finally {
      if (_sameOwner) {
        ref.invalidate(backupsProvider(_orgId));
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _delete(BackupInfo backup) async {
    final confirmed = await showIosConfirmDialog(
      context,
      title: 'Удалить копию?',
      message: 'Копия от ${backup.dateLabel} будет удалена навсегда.',
      confirmLabel: 'Удалить',
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!_sameOwner || !confirmed || _anyBusy || _unknown) return;

    setState(() => _busy = true);
    try {
      await ref.read(backupServiceProvider).delete(_orgId, backup.backupId);
      if (!_sameOwner) return;
      if (backup.backupId == _lastSafetyId) setState(() => _lastSafetyId = null);
      ref.invalidate(backupsProvider(_orgId));
      _toastSuccess('Копия удалена');
    } catch (e) {
      _toastError(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toastSuccess(String text) {
    if (!mounted) return;
    _toast(text, AppTheme.green(context));
  }

  void _toastError(String text) {
    if (!mounted) return;
    _toast(text, AppTheme.red(context));
  }

  void _toast(String text, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: color,
      duration: const Duration(seconds: 5),
    ));
  }

  String _errorText(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      String? detail;
      if (data is Map) detail = data['detail']?.toString();
      if (detail == 'superadmin_required') {
        return 'Нужны права суперадмина';
      }
      if (e.type == DioExceptionType.receiveTimeout) {
        return 'Сервер долго отвечает. Операция могла продолжиться — '
            'обновите список.';
      }
      return detail ?? e.message ?? 'Ошибка сети';
    }
    return e.toString();
  }

  Color _secondaryTextColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFFD1D1D6)
          : const Color(0xFF44444C);

  Color _readableGreen(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? AppTheme.green(context)
          : const Color(0xFF146C2E);

  Color _readableOrange(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? AppTheme.orange(context)
          : const Color(0xFFB25000);

  Color _readableRed(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? AppTheme.red(context)
          : const Color(0xFFC62828);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final data = ref.watch(backupsProvider(_orgId));
    final offline = ref.watch(isOfflineProvider);
    final screenSize = MediaQuery.sizeOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final compact = screenSize.width < 430;
    final shortHeight = screenSize.height < 420;
    final useBottomBar = compact || textScale > 1.15 || shortHeight;
    final actionLabel = offline
        ? (compact ? 'Заказать копию' : 'Заказать копию при подключении')
        : 'Создать копию';

    final canPop = ModalRoute.of(context)?.canPop ?? false;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: shortHeight
            ? 48
            : (compact && canPop && textScale > 1.25 ? 64 : null),
        title: const Text(
          'Резервные копии',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IosCircleIconButton(
            icon: Icons.refresh_rounded,
            tooltip: 'Обновить',
            onPressed: _anyBusy
                ? null
                : () {
                    ref.invalidate(backupsProvider(_orgId));
                    ref.invalidate(fullDumpManifestPreviewProvider);
                  },
          ),
          const SizedBox(width: 12),
        ],
      ),
      floatingActionButton: useBottomBar
          ? null
          : FloatingActionButton.extended(
              onPressed: _anyBusy ? null : _create,
              elevation: 0,
              focusElevation: 0,
              hoverElevation: 0,
              highlightElevation: 0,
              disabledElevation: 0,
              backgroundColor: _anyBusy
                  ? cs.onSurface.withAlpha(dark ? 32 : 24)
                  : AppTheme.accent(context),
              foregroundColor: _anyBusy
                  ? (dark
                      ? const Color(0xFF98989F)
                      : const Color(0xFF5A5A64))
                  : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.backup_outlined),
              label: Text(actionLabel),
            ),
      bottomNavigationBar: useBottomBar
          ? Material(
              color: cs.surface,
              child: Container(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: AppTheme.glassBorder(context),
                      width: 0.75,
                    ),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      shortHeight ? 6 : 10,
                      16,
                      shortHeight ? 6 : 10,
                    ),
                    child: FilledButton.icon(
                      onPressed: _anyBusy ? null : _create,
                      style: FilledButton.styleFrom(
                        minimumSize: Size(double.infinity, shortHeight ? 42 : 48),
                        padding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: shortHeight ? 6 : 10,
                        ),
                        backgroundColor: AppTheme.accent(context),
                        foregroundColor: Colors.white,
                        disabledBackgroundColor:
                            cs.onSurface.withAlpha(dark ? 32 : 24),
                        disabledForegroundColor: dark
                            ? const Color(0xFF98989F)
                            : const Color(0xFF5A5A64),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: _busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.backup_outlined),
                      label: Text(
                        actionLabel,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
      body: _withRestoreNotice(data, offline, offline && !data.hasValue
          ? _buildOfflineBody(cs, bottomPadding: useBottomBar ? 20 : 96)
          : data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => offline
            ? _buildOfflineBody(cs, bottomPadding: useBottomBar ? 20 : 96)
            : Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline, size: 42, color: AppTheme.red(context)),
                const SizedBox(height: 12),
                Text(_errorText(e), textAlign: TextAlign.center),
                const SizedBox(height: 14),
                OutlinedButton(
                  onPressed: () => ref.invalidate(backupsProvider(_orgId)),
                  child: const Text('Повторить'),
                ),
              ],
            ),
          ),
        ),
        data: (list) => Align(
          alignment: Alignment.topCenter,
          child: IosAdaptiveBody(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                useBottomBar ? 20 : 96,
              ),
              children: [
                _fullDumpCard(cs, offline: offline),
                const SizedBox(height: 16),
                _intro(list, cs),
                const SizedBox(height: 20),
                IosSectionHeader('Копии (${list.manual.length} из ${list.limitPerKind})'),
                if (list.manual.isEmpty)
                  IosGlassCard(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      offline ? 'Сохранённых копий нет.' : 'Копий пока нет. Нажмите «Создать копию».',
                      style: TextStyle(fontSize: 13, color: _secondaryTextColor(context)),
                    ),
                  )
                else
                  ...list.manual.asMap().entries.map(
                      (e) => _tile(e.value, cs, isLatest: e.key == 0)),
                if (list.preRestore.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const IosSectionHeader('Состояния до откатов'),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Text(
                      'Снимаются автоматически перед каждым откатом. '
                      'Выберите, чтобы отменить откат.',
                      style: TextStyle(fontSize: 12.5, color: _secondaryTextColor(context)),
                    ),
                  ),
                  ...list.preRestore.map((b) => _tile(b, cs)),
                ],
              ],
            ),
          ),
        ),
      )),
    );
  }

  Widget _withRestoreNotice(AsyncValue<BackupList> data, bool offline, Widget body) {
    final message = _restoreMessage;
    if (message == null || !_sameOwner) return body;
    final safety = _lastSafetyId;
    final ready = !offline && !_anyBusy;
    final verified = ready && !data.isLoading && !data.hasError &&
        data.asData?.value.fromCache == false;
    return Column(
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .32),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Semantics(
              liveRegion: true,
              child: IosGlassCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(message, style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (_reloadFailed)
                      const Text('Данные на устройстве не обновились. Можно повторить только загрузку.'),
                    if (_busy)
                      const LinearProgressIndicator(),
                    Wrap(
                      spacing: 10,
                      children: [
                        if (_unknown)
                          TextButton(
                            onPressed: !ready || data.isLoading ? null : () =>
                                ref.invalidate(backupsProvider(_orgId)),
                            child: const Text('Обновить список'),
                          ),
                        if (_unknown && verified)
                          TextButton(
                            onPressed: () => setState(() {
                              _unknown = false;
                              _restoreMessage = null;
                            }),
                            child: const Text('Список проверен'),
                          ),
                        if (_reloadFailed)
                          TextButton(
                            onPressed: ready ? _refreshAfterRestore : null,
                            child: const Text('Обновить данные'),
                          ),
                        if (safety != null)
                          TextButton(
                            onPressed: ready ? () => _undoRestore(safety) : null,
                            child: const Text('Вернуть как было'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(child: body),
      ],
    );
  }

  Widget _buildOfflineBody(ColorScheme cs, {double bottomPadding = 96}) {
    final secondary = _secondaryTextColor(context);
    return Align(
      alignment: Alignment.topCenter,
      child: IosAdaptiveBody(
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 12, 16, bottomPadding),
          children: [
            _fullDumpCard(cs, offline: true),
            const SizedBox(height: 16),
            IosGlassCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: AppTheme.accent(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Список копий сервера не загружен. Заказ новой копии будет отправлен после подключения.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: secondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fullDumpCard(ColorScheme cs, {required bool offline}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final green = _readableGreen(context);
    final secondary = _secondaryTextColor(context);
    final localFg = dark ? const Color(0xFF5CAEFF) : const Color(0xFF005EC4);
    final compactCard = MediaQuery.sizeOf(context).width < 460 ||
        MediaQuery.textScalerOf(context).scale(1.0) > 1.15;

    final titleWidget = Text(
      offline ? 'Копия данных устройства' : 'Полный дамп всей БД (100%)',
      style: TextStyle(
        fontSize: 15.5,
        height: 1.22,
        fontWeight: FontWeight.w700,
        color: cs.onSurface,
      ),
    );
    final descWidget = Text(
      offline
          ? 'Без сети можно выгрузить только локальную базу. Для полной копии сервера потребуется подключение.'
          : 'Нативный pg_dump + все медиафайлы + manifest.json + автопроверка',
      style: TextStyle(
        fontSize: 13,
        height: 1.38,
        color: secondary,
      ),
    );

    return IosGlassCard(
      tintColor: accent,
      padding: EdgeInsets.all(compactCard ? 14 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (compactCard) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                IosSquircleIcon(
                  icon: Icons.archive_rounded,
                  color: accent,
                  size: 32,
                ),
                const SizedBox(width: 10),
                Expanded(child: titleWidget),
              ],
            ),
            const SizedBox(height: 8),
            descWidget,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IosSquircleIcon(
                  icon: Icons.archive_rounded,
                  color: accent,
                  size: 36,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      titleWidget,
                      const SizedBox(height: 4),
                      descWidget,
                    ],
                  ),
                ),
              ],
            ),
          if (!offline) ...[
            const SizedBox(height: 12),
            ref.watch(fullDumpManifestPreviewProvider).when(
              loading: () => Text(
                'Подсчёт таблиц и вложений на сервере…',
                style: TextStyle(fontSize: 12.5, color: secondary),
              ),
              error: (_, _) => const SizedBox.shrink(),
              data: (preview) => Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  IosStatusPill(
                    label: 'Таблиц: ${preview.tablesCount}',
                    color: accent,
                  ),
                  IosStatusPill(
                    label: 'Строк: ${preview.totalRows}',
                    color: green,
                  ),
                  IosStatusPill(
                    label: 'Медиа: ${preview.mediaFilesCount} (${preview.mediaSizeLabel})',
                    color: _readableOrange(context),
                  ),
                ],
              ),
            ),
          ],
          if (_dumpingServer) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(value: _downloadProgress),
          ],
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final stackFullWidth = constraints.maxWidth < 520;
              final minSize = Size(stackFullWidth ? double.infinity : 0, 48);
              final serverBtn = FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: minSize,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  disabledBackgroundColor: cs.onSurface.withAlpha(dark ? 28 : 22),
                  disabledForegroundColor:
                      dark ? const Color(0xFF98989F) : const Color(0xFF5A5A64),
                ),
                onPressed: offline || _anyBusy ? null : _downloadFullServerDump,
                icon: _dumpingServer
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.download_rounded, size: 18),
                label: Text(
                  _dumpingServer
                      ? 'Выгрузка дампа сервера…'
                      : 'Скачать полный дамп сервера (.zip)',
                ),
              );
              final localBtn = OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: minSize,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  backgroundColor: cs.surface,
                  foregroundColor: localFg,
                  disabledForegroundColor:
                      dark ? const Color(0xFF98989F) : const Color(0xFF5A5A64),
                  side: BorderSide(
                    color: _anyBusy
                        ? cs.outlineVariant
                        : accent.withAlpha(dark ? 155 : 145),
                    width: 1.2,
                  ),
                ),
                onPressed: _anyBusy ? null : _exportLocalDump,
                icon: _dumpingLocal
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.storage_rounded, size: 18),
                label: Text(
                  _dumpingLocal
                      ? 'Сборка локальной БД…'
                      : 'Локальная БД (.zip)',
                ),
              );
              if (stackFullWidth) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    serverBtn,
                    const SizedBox(height: 10),
                    localBtn,
                  ],
                );
              }
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [serverBtn, localBtn],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _intro(BackupList list, ColorScheme cs) => IosGlassCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IosSquircleIcon(
                  icon: Icons.apartment_rounded,
                  color: AppTheme.accent(context),
                  size: 32,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    list.organization,
                    style: TextStyle(
                      fontSize: 15.5,
                      height: 1.22,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Копия охватывает только эту организацию: дома, котельные, '
              'лицевые счета, начисления, оплаты, инциденты.\n\n'
              'Хранится до ${list.limitPerKind} копий — старые удаляются сами. '
              'Перед откатом текущее состояние сохраняется автоматически.',
              style: TextStyle(
                fontSize: 13,
                color: _secondaryTextColor(context),
                height: 1.38,
              ),
            ),
          ],
        ),
      );

  Widget _tile(BackupInfo b, ColorScheme cs, {bool isLatest = false}) {
    final compactCard = MediaQuery.sizeOf(context).width < 460 ||
        MediaQuery.textScalerOf(context).scale(1.0) > 1.15;
    final readableRed = _readableRed(context);

    if (b.broken) {
      final deleteBtn = IconButton(
        tooltip: 'Удалить копию',
        icon: const Icon(Icons.delete_outline_rounded, size: 19),
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        visualDensity: VisualDensity.standard,
        onPressed: _anyBusy || _unknown ? null : () => _delete(b),
      );
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: IosGlassCard(
          tintColor: AppTheme.red(context),
          padding: compactCard
              ? const EdgeInsets.fromLTRB(14, 10, 8, 12)
              : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: compactCard
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        IosSquircleIcon(
                          icon: Icons.broken_image_rounded,
                          color: AppTheme.red(context),
                          size: 32,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            b.backupId,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                        deleteBtn,
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6, right: 6),
                      child: Text(
                        'Файл повреждён — восстановление невозможно',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.32,
                          color: readableRed,
                        ),
                      ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    IosSquircleIcon(
                      icon: Icons.broken_image_rounded,
                      color: AppTheme.red(context),
                      size: 34,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            b.backupId,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Файл повреждён — восстановление невозможно',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: readableRed,
                            ),
                          ),
                        ],
                      ),
                    ),
                    deleteBtn,
                  ],
                ),
        ),
      );
    }

    final headerWidget = Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          b.dateLabel,
          style: TextStyle(
            fontSize: 14,
            height: 1.25,
            fontWeight: FontWeight.w600,
            color: cs.onSurface,
          ),
        ),
        if (isLatest)
          IosStatusPill(
            label: 'последняя',
            color: _readableGreen(context),
          ),
      ],
    );
    final statsWidget = Text(
      [
        '${b.totalRows} записей',
        b.sizeLabel,
        if (b.author != null) b.author!,
      ].join(' · '),
      style: TextStyle(
        fontSize: 12.5,
        height: 1.32,
        color: _secondaryTextColor(context),
      ),
    );
    final noteWidget = (b.note != null && b.note!.isNotEmpty)
        ? Text(
            b.note!,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              fontStyle: FontStyle.italic,
              color: _secondaryTextColor(context),
            ),
          )
        : null;
    final safetyWidget = b.backupId == _lastSafetyId
        ? Text(
            'снято перед последним откатом',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: _readableOrange(context),
            ),
          )
        : null;
    final restoreBtn = IconButton(
      icon: const Icon(Icons.restore_rounded, size: 20),
      tooltip: b.isPreRestore ? 'Отменить откат' : 'Откатиться сюда',
      color: AppTheme.red(context),
      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      visualDensity: VisualDensity.standard,
      onPressed: _anyBusy || _unknown ? null : () => _restore(b),
    );
    final deleteBtn = IconButton(
      icon: const Icon(Icons.delete_outline_rounded, size: 19),
      tooltip: 'Удалить копию',
      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      visualDensity: VisualDensity.standard,
      onPressed: _anyBusy || _unknown ? null : () => _delete(b),
    );

    if (compactCard) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: IosGlassCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IosSquircleIcon(
                    icon: b.isPreRestore
                        ? Icons.history_rounded
                        : Icons.inventory_2_rounded,
                    color: b.isPreRestore
                        ? AppTheme.orange(context)
                        : AppTheme.accent(context),
                    size: 32,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: headerWidget),
                ],
              ),
              const SizedBox(height: 8),
              statsWidget,
              if (noteWidget != null) ...[
                const SizedBox(height: 4),
                noteWidget,
              ],
              if (safetyWidget != null) ...[
                const SizedBox(height: 4),
                safetyWidget,
              ],
              const SizedBox(height: 8),
              Divider(
                height: 1,
                thickness: 0.75,
                color: AppTheme.glassBorder(context),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  restoreBtn,
                  const SizedBox(width: 4),
                  deleteBtn,
                ],
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: IosGlassCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: [
            IosSquircleIcon(
              icon: b.isPreRestore
                  ? Icons.history_rounded
                  : Icons.inventory_2_rounded,
              color: b.isPreRestore
                  ? AppTheme.orange(context)
                  : AppTheme.accent(context),
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  headerWidget,
                  const SizedBox(height: 3),
                  statsWidget,
                  ?noteWidget,
                  ?safetyWidget,
                ],
              ),
            ),
            restoreBtn,
            deleteBtn,
          ],
        ),
      ),
    );
  }
}

class _RestoreScrollArea extends StatefulWidget {
  const _RestoreScrollArea({
    required this.child,
    required this.borderColor,
  });

  final Widget child;
  final Color borderColor;

  @override
  State<_RestoreScrollArea> createState() => _RestoreScrollAreaState();
}

class _RestoreScrollAreaState extends State<_RestoreScrollArea> {
  final ScrollController _controller = ScrollController();
  bool _canScroll = false;
  bool _hasMoreBelow = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_syncFromController);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncFromController());
  }

  @override
  void dispose() {
    _controller.removeListener(_syncFromController);
    _controller.dispose();
    super.dispose();
  }

  void _syncMetrics(ScrollMetrics metrics) {
    final canScroll = metrics.maxScrollExtent > 1;
    final hasMoreBelow = canScroll && metrics.pixels < metrics.maxScrollExtent - 2;
    if (canScroll != _canScroll || hasMoreBelow != _hasMoreBelow) {
      if (mounted) {
        setState(() {
          _canScroll = canScroll;
          _hasMoreBelow = hasMoreBelow;
        });
      }
    }
  }

  void _syncFromController() {
    if (!mounted || !_controller.hasClients) return;
    _syncMetrics(_controller.position);
  }

  @override
  Widget build(BuildContext context) {
    final surfaceBg = Material.maybeOf(context)?.color ??
        Theme.of(context).colorScheme.surfaceContainerHigh;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (n) {
              _syncMetrics(n.metrics);
              return false;
            },
            child: Stack(
              children: [
                Scrollbar(
                  controller: _controller,
                  thumbVisibility: _canScroll,
                  thickness: 4,
                  radius: const Radius.circular(4),
                  child: SingleChildScrollView(
                    controller: _controller,
                    padding: EdgeInsets.only(
                      right: _canScroll ? 10 : 0,
                      bottom: _canScroll ? 8 : 2,
                    ),
                    child: widget.child,
                  ),
                ),
                if (_hasMoreBelow)
                  Positioned(
                    left: 0,
                    right: 10,
                    bottom: 0,
                    height: 22,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              surfaceBg.withAlpha(0),
                              surfaceBg.withAlpha(235),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_canScroll) ...[
          const SizedBox(height: 2),
          Divider(
            height: 1,
            thickness: 0.75,
            color: widget.borderColor,
          ),
        ],
      ],
    );
  }
}
