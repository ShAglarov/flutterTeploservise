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
import '../widgets/controlled_dialog.dart';
import '../widgets/ios_ui.dart';

final backupsProvider =
    FutureProvider.autoDispose.family<BackupList, int>((ref, orgId) async {
  ref.watch(offlineIdentityProvider);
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
class BackupsScreen extends ConsumerStatefulWidget {
  final OrganizationResponse organization;

  const BackupsScreen({super.key, required this.organization});

  @override
  ConsumerState<BackupsScreen> createState() => _BackupsScreenState();
}

class _BackupsScreenState extends ConsumerState<BackupsScreen> {
  bool _busy = false;
  bool _dumpingServer = false;
  bool _dumpingLocal = false;
  double? _downloadProgress;
  String? _lastSafetyId;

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
      builder: (ctx) => AlertDialog(
        title: const Text('Создать копию'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Организация: ${widget.organization.name}',
                style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLength: 300,
              decoration: const InputDecoration(
                labelText: 'Примечание (необязательно)',
                hintText: 'например: перед импортом данных',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('Создать')),
        ],
      ),
    );
  }

  Future<void> _restore(BackupInfo backup) async {
    // Откат перезаписывает все данные организации — подтверждение
    // обязательно, и в нём сразу видно, к какому состоянию вернёмся.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Откатить данные?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Организация «${widget.organization.name}» вернётся к '
                'состоянию на:'),
            const SizedBox(height: 6),
            Text(backup.dateLabel,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            if (backup.note != null) ...[
              const SizedBox(height: 4),
              Text(backup.note!,
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ],
            const SizedBox(height: 12),
            Text('Будет заменено ${backup.totalRows} записей: дома, '
                'котельные, лицевые счета, начисления, оплаты.',
                style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.green(ctx).withAlpha(28),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Перед откатом автоматически сохранится текущее состояние — '
                'если откат окажется лишним, к нему можно вернуться.',
                style: TextStyle(fontSize: 11.5),
              ),
            ),
            const SizedBox(height: 8),
            const Text('Другие организации не затрагиваются.',
                style: TextStyle(fontSize: 11.5, color: Colors.grey)),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.red(ctx)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Откатить'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _busy = true);
    try {
      final dataSync = ref.read(dataSyncServiceProvider);
      final sync = ref.read(syncServiceProvider);
      final result =
          await ref.read(backupServiceProvider).restore(_orgId, backup.backupId);
      await dataSync.performSystemReload(organizationId: _orgId);
      sync.incrementalSync();
      if (!mounted) return;
      ref.invalidate(backupsProvider(_orgId));
      setState(() => _lastSafetyId = result.safetyBackupId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Откат выполнен: восстановлено '
              '${result.totalInserted} записей'),
          backgroundColor: AppTheme.green(context),
          duration: const Duration(seconds: 6),
          action: result.safetyBackupId == null
              ? null
              : SnackBarAction(
                  label: 'Вернуть как было',
                  textColor: Colors.white,
                  onPressed: () => _undoRestore(result.safetyBackupId!),
                ),
        ));
      }
    } catch (e) {
      _toastError(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Возврат к состоянию до откката — на случай, если откатились зря.
  Future<void> _undoRestore(String safetyId) async {
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final dataSync = ref.read(dataSyncServiceProvider);
      final sync = ref.read(syncServiceProvider);
      final result =
          await ref.read(backupServiceProvider).restore(_orgId, safetyId);
      await dataSync.performSystemReload(organizationId: _orgId);
      sync.incrementalSync();
      if (!mounted) return;
      ref.invalidate(backupsProvider(_orgId));
      setState(() => _lastSafetyId = result.safetyBackupId);
      _toastSuccess('Возвращено состояние до откката: '
          '${result.totalInserted} записей');
    } catch (e) {
      _toastError(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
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
    if (!mounted || !confirmed) return;

    setState(() => _busy = true);
    try {
      await ref.read(backupServiceProvider).delete(_orgId, backup.backupId);
      if (!mounted) return;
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

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final data = ref.watch(backupsProvider(_orgId));
    final offline = ref.watch(isOfflineProvider);
    final compact = MediaQuery.sizeOf(context).width < 430;

    return Scaffold(
      appBar: AppBar(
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
      floatingActionButton: FloatingActionButton.extended(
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
            ? (dark ? const Color(0xFF98989F) : const Color(0xFF5A5A64))
            : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        icon: _busy
            ? const SizedBox(
                width: 16, height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.backup_outlined),
        label: Text(
          offline
              ? (compact ? 'Заказать копию' : 'Заказать копию при подключении')
              : 'Создать копию',
        ),
      ),
      body: offline && !data.hasValue
          ? _buildOfflineBody(cs)
          : data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => offline ? _buildOfflineBody(cs) : Center(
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
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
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
      ),
    );
  }

  Widget _buildOfflineBody(ColorScheme cs) {
    final secondary = _secondaryTextColor(context);
    return Align(
      alignment: Alignment.topCenter,
      child: IosAdaptiveBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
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
    final green = AppTheme.green(context);
    final secondary = _secondaryTextColor(context);
    final localFg = dark ? const Color(0xFF5CAEFF) : const Color(0xFF005EC4);

    return IosGlassCard(
      tintColor: accent,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
                    Text(
                      offline ? 'Копия данных устройства' : 'Полный дамп всей БД (100%)',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      offline
                          ? 'Без сети можно выгрузить только локальную базу. Для полной копии сервера потребуется подключение.'
                          : 'Нативный pg_dump + все медиафайлы + manifest.json + автопроверка',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.38,
                        color: secondary,
                      ),
                    ),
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
                    color: AppTheme.orange(context),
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
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IosSquircleIcon(
                  icon: Icons.apartment_rounded,
                  color: AppTheme.accent(context),
                  size: 34,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    list.organization,
                    style: TextStyle(
                      fontSize: 16,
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
    if (b.broken) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: IosGlassCard(
          tintColor: AppTheme.red(context),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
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
                    Text(b.backupId, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    Text(
                      'Файл повреждён — восстановление невозможно',
                      style: TextStyle(fontSize: 11.5, color: AppTheme.red(context)),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded, size: 19),
                onPressed: _busy ? null : () => _delete(b),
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
              icon: b.isPreRestore ? Icons.history_rounded : Icons.inventory_2_rounded,
              color: b.isPreRestore ? AppTheme.orange(context) : AppTheme.accent(context),
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        b.dateLabel,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      if (isLatest)
                        IosStatusPill(
                          label: 'последняя',
                          color: AppTheme.green(context),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      '${b.totalRows} записей',
                      b.sizeLabel,
                      if (b.author != null) b.author!,
                    ].join(' · '),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: _secondaryTextColor(context),
                    ),
                  ),
                  if (b.note != null && b.note!.isNotEmpty)
                    Text(
                      b.note!,
                      style: TextStyle(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: _secondaryTextColor(context),
                      ),
                    ),
                  if (b.backupId == _lastSafetyId)
                    Text(
                      'снято перед последним откатом',
                      style: TextStyle(fontSize: 11, color: AppTheme.orange(context)),
                    ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.restore_rounded, size: 20),
              tooltip: b.isPreRestore ? 'Отменить откат' : 'Откатиться сюда',
              color: AppTheme.red(context),
              onPressed: _busy ? null : () => _restore(b),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, size: 19),
              tooltip: 'Удалить копию',
              onPressed: _busy ? null : () => _delete(b),
            ),
          ],
        ),
      ),
    );
  }
}
