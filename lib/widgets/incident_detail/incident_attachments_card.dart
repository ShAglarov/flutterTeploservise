import 'dart:async';
import 'package:universal_io/universal_io.dart';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/permission_key.dart';
import '../../services/base_api_service.dart';
import '../../services/file_export_helper.dart';
import '../../services/incident_service.dart';
import '../../services/permission_service.dart';
import '../session_action_guard.dart';
import '../../services/realtime_event_bus.dart';
import '../../services/retry_interceptor.dart' show offlineSkipFallbackExtraKey;
import '../../services/tenant_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/offline_write.dart';
import '../../utils/platform_info.dart';
import '../../utils/realtime_list_patcher.dart';
import '../../utils/safe_filename.dart';
import '../ios_ui.dart';
import 'incident_dark_action_theme.dart';

/// Документы инцидента: PDF и прочие файлы к ответу на обращение.
///
/// Отдельно от фото: фото проходит через Pillow и получает миниатюру,
/// PDF так обработать нельзя. Раздел стоит рядом с фотографиями, чтобы
/// для оператора это были «вложения инцидента» в одном месте.
///
/// Эти файлы уезжают в ZIP-архив ответа: портал принимает вложения
/// только архивом, где основной файл «0.xlsx», а приложенные названы
/// числами («1.pdf», «2.jpg»).
class IncidentAttachmentsCard extends ConsumerStatefulWidget {
  final int incidentId;
  final int? gisPretrialAttachmentId;
  final String? gisPretrialPdfSha256;
  final String? gisPretrialStatus;

  const IncidentAttachmentsCard({
    super.key,
    required this.incidentId,
    this.gisPretrialAttachmentId,
    this.gisPretrialPdfSha256,
    this.gisPretrialStatus,
  });

  @override
  ConsumerState<IncidentAttachmentsCard> createState() =>
      _IncidentAttachmentsCardState();
}

class _IncidentAttachmentsCardState
    extends ConsumerState<IncidentAttachmentsCard>
    with SessionActionGuard<IncidentAttachmentsCard> {
  static final DateFormat _dateFormat = DateFormat('dd.MM.yyyy HH:mm');

  List<Map<String, dynamic>> _items = const [];
  int _loadVersion = 0;
  bool _refreshing = false;
  bool _loading = true;
  bool _loadFailed = false;
  bool _busy = false;
  bool _emptyExpanded = false;

  /// id вложения, которое сейчас скачивается — показываем спиннер в его
  /// строке и блокируем повторный тап.
  int? _openingId;
  StreamSubscription<RealtimeDomainEvent>? _rtSub;

  void _subscribeRealtime() {
    _rtSub?.cancel();
    _rtSub = ref
        .read(realtimeEventBusProvider)
        .onEntity('incident_attachment', parentId: widget.incidentId)
        .listen((event) {
      if (!mounted) return;
      // Для досудебного PDF в общем WS доступны только идентификаторы.
      // Имя и право на показ определяет сервер при запросе списка.
      if (_refreshing || (event.action != RealtimeAction.delete &&
          event.entityData?['filename'] == null)) {
        _load();
        return;
      }
      final patched = RealtimeListPatcher.applyMaps(_items, event);
      if (patched != null) {
        setState(() => _items = patched);
      } else {
        _load();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
    _subscribeRealtime();
  }

  @override
  void didUpdateWidget(covariant IncidentAttachmentsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.incidentId != widget.incidentId) {
      _items = const [];
      _loadFailed = false;
      _loading = true;
      _emptyExpanded = false;
      _load();
      _subscribeRealtime();
    } else if (oldWidget.gisPretrialAttachmentId != widget.gisPretrialAttachmentId) {
      _items = _items.where((item) => item['gis_pretrial'] != true).toList();
      _load();
    }
  }

  @override
  void dispose() {
    _rtSub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final version = ++_loadVersion;
    _refreshing = true;
    try {
      final dio = ref.read(dioProvider);
      final resp =
          await dio.get('/incidents/${widget.incidentId}/attachments');
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _items = (resp.data as List).cast<Map<String, dynamic>>();
        _loading = false;
        _loadFailed = false;
      });
    } catch (_) {
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    } finally {
      if (version == _loadVersion) _refreshing = false;
    }
  }

  Future<void> _add() async {
    final incidentId = widget.incidentId;
    final session = TenantService.sessionGeneration;
    bool active() => mayAct(PermissionKey.photoCreate) &&
        session == TenantService.sessionGeneration && incidentId == widget.incidentId;
    if (!active() || _busy) return;
    // Те же форматы, что принимает сервер. PNG и WEBP тоже можно: при
    // выгрузке они переводятся в JPEG, потому что портал их не берёт.
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
        'pdf', 'rtf', 'doc', 'docx', 'xls', 'xlsx',
        'jpg', 'jpeg', 'tif', 'tiff', 'png', 'webp', 'zip',
      ],
      withData: kIsWeb,
    );
    final pickedFile = picked?.files.single;
    if (pickedFile == null || !active()) return;
    if (kIsWeb ? pickedFile.bytes == null : pickedFile.path == null) return;

    setState(() => _busy = true);
    try {
      final dio = ref.read(dioProvider);
      final form = FormData.fromMap({
        'file': kIsWeb
            ? MultipartFile.fromBytes(pickedFile.bytes!, filename: pickedFile.name)
            : await MultipartFile.fromFile(pickedFile.path!, filename: pickedFile.name),
      });
      if (!active()) return;
      final saved = await dio.post('/incidents/$incidentId/attachments',
          data: form);
      if (!active()) return;
      final queued = saved.extra['offline_queued'] == true;
      if (queued && saved.data is Map && saved.data['id'] is int) {
        final item = Map<String, dynamic>.from(saved.data as Map);
        _loadVersion++;
        _refreshing = false;
        setState(() {
          _loading = _loadFailed = false;
          _items = [..._items.where((it) => it['id'] != item['id']), item];
        });
      } else {
        await _load();
      }
      if (mounted && active()) {
        _toast(queued ? offlineSavedMessage : 'Документ приложен',
            queued ? AppTheme.orange(context) : AppTheme.green(context));
      }
    } on DioException catch (e) {
      final detail = e.response?.data;
      if (mounted) {
        _toast(
          detail is Map && detail['detail'] != null
              ? detail['detail'].toString()
              : 'Не удалось загрузить документ',
          AppTheme.red(context),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(Map<String, dynamic> item) async {
    final session = TenantService.sessionGeneration;
    final pretrial = item['gis_pretrial'] == true;
    bool allowed() => mayAct(PermissionKey.photoDelete) &&
        (!pretrial || (mayAct(PermissionKey.accountRead) &&
            mayAct(PermissionKey.incidentUpdate) &&
            widget.gisPretrialStatus == 'draft' &&
            item['id'] == widget.gisPretrialAttachmentId));
    if (!allowed()) return;
    final incidentId = widget.incidentId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        // В альбомном окне длинное имя должно быть видно до подтверждения.
        scrollable: true,
        title: Text(pretrial
            ? 'Снять досудебное уведомление?'
            : 'Удалить документ?'),
        content: Text(pretrial
            ? 'PDF и текст уведомления будут удалены из ответа. Текст оператора и другие документы сохранятся.'
            : 'Файл «${item['filename']}» больше не будет включён в архив ответа.'),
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
    if (ok != true || !allowed() || incidentId != widget.incidentId ||
        session != TenantService.sessionGeneration) {
      return;
    }
    try {
      final removed = await ref.read(dioProvider).delete(
        '/incidents/$incidentId/attachments/${item['id']}',
        options: pretrial
            ? Options(extra: const {offlineSkipFallbackExtraKey: true})
            : null,
      );
      if (!mounted || incidentId != widget.incidentId ||
          session != TenantService.sessionGeneration) {
        return;
      }
      if (removed.extra['offline_queued'] == true) {
        _loadVersion++;
        _refreshing = false;
        setState(() => _items = _items.where((it) => it['id'] != item['id']).toList());
        _toast(offlineSavedMessage, AppTheme.orange(context));
      } else {
        await _load();
      }
    } on DioException catch (e) {
      final data = e.response?.data;
      if (mounted) {
        _toast(
          data is Map && data['detail'] is String
              ? data['detail'] as String
              : 'Не удалось удалить документ',
          AppTheme.red(context),
        );
      }
    } catch (_) {
      if (mounted) _toast('Не удалось удалить', AppTheme.red(context));
    }
  }

  Future<Uint8List> _fileBytes(Map<String, dynamic> item) async {
    final id = item['id'] as int;
    if (item['gis_pretrial'] == true) {
      if (id != widget.gisPretrialAttachmentId ||
          !ref.read(permissionStateProvider).hasPermission(PermissionKey.accountRead)) {
        throw StateError('Обновите карточку для проверки документа');
      }
      return ref.read(incidentServiceProvider).downloadGisPretrialAttachment(
        widget.incidentId, id, widget.gisPretrialPdfSha256,
      );
    }
    final resp = await ref.read(dioProvider).get<List<int>>(
      '/incidents/${widget.incidentId}/attachments/$id/file',
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(resp.data ?? const <int>[]);
  }

  /// Скачивает вложение во временную папку.
  ///
  /// Через Dio с токеном: эндпоинт под авторизацией и tenant-guard,
  /// поэтому открыть его ссылкой в браузере нельзя.
  Future<File?> _download(Map<String, dynamic> item) async {
    final id = item['id'];
    final incidentId = widget.incidentId;
    final name = safeFileName(item['filename']?.toString(),
        fallback: 'document_$id');
    setState(() => _openingId = id as int?);
    try {
      final bytes = await _fileBytes(item);
      if (!mounted || incidentId != widget.incidentId) return null;
      final dir = await getTemporaryDirectory();
      final target =
          Directory('${dir.path}/incident_attachments/$incidentId');
      await target.create(recursive: true);
      final file = File('${target.path}/${id}_$name');
      await file.writeAsBytes(bytes, flush: true);
      return file;
    } on DioException catch (e) {
      final detail = e.response?.data;
      String msg = 'Не удалось скачать документ';
      if (e.response?.statusCode == 404) {
        msg = 'Файл не найден на сервере';
      } else if (detail is Map && detail['detail'] != null) {
        msg = detail['detail'].toString();
      }
      if (mounted) _toast(msg, AppTheme.red(context));
      return null;
    } catch (e) {
      if (mounted) {
        _toast('Не удалось скачать документ: $e', AppTheme.red(context));
      }
      return null;
    } finally {
      if (mounted) setState(() => _openingId = null);
    }
  }

  static bool get _isDesktop => AppPlatform.isDesktop;

  Future<void> _downloadOnWeb(Map<String, dynamic> item) async {
    final id = item['id'];
    final incidentId = widget.incidentId;
    final name = safeFileName(item['filename']?.toString(),
        fallback: 'document_$id');
    setState(() => _openingId = id as int?);
    try {
      final bytes = await _fileBytes(item);
      if (!mounted || incidentId != widget.incidentId) return;
      await FileExportHelper.exportBytes(
        bytes: bytes,
        fileName: name,
        mimeType: item['content_type']?.toString(),
      );
      if (mounted) _toast('Скачано: $name', AppTheme.green(context));
    } catch (e) {
      if (mounted && incidentId == widget.incidentId) {
        final missing = e is DioException && e.response?.statusCode == 404;
        _toast(
          missing ? 'Файл не найден на сервере' : 'Не удалось скачать документ: $e',
          AppTheme.red(context),
        );
      }
    } finally {
      if (mounted) setState(() => _openingId = null);
    }
  }

  /// Открыть документ в системном приложении.
  ///
  /// Десктоп — программа по умолчанию для типа файла. На мобильных
  /// `file://` через url_launcher не открывается (Android запрещает
  /// отдавать file-URI другим приложениям), поэтому системное меню
  /// «Открыть в…/Поделиться».
  Future<void> _open(Map<String, dynamic> item) async {
    if (kIsWeb) {
      await _downloadOnWeb(item);
      return;
    }
    final file = await _download(item);
    if (file == null || !mounted) return;
    try {
      if (_isDesktop) {
        final ok = await launchUrl(Uri.file(file.path));
        if (!ok && mounted) {
          _toast('Нет программы для открытия файла', AppTheme.red(context));
        }
      } else {
        final box = context.findRenderObject() as RenderBox?;
        await SharePlus.instance.share(ShareParams(
          files: [
            XFile(file.path, mimeType: item['content_type']?.toString()),
          ],
          // iPad без точки привязки падает.
          sharePositionOrigin: box != null
              ? box.localToGlobal(Offset.zero) & box.size
              : const Rect.fromLTWH(0, 0, 100, 100),
        ));
      }
    } catch (e) {
      if (mounted) {
        _toast('Не удалось открыть документ: $e', AppTheme.red(context));
      }
    }
  }

  /// Сохранить копию: Web — браузерное скачивание, десктоп — «Сохранить как», мобильные — share.
  Future<void> _save(Map<String, dynamic> item) async {
    if (kIsWeb) {
      await _downloadOnWeb(item);
      return;
    }
    final file = await _download(item);
    if (file == null || !mounted) return;
    try {
      final saved = await FileExportHelper.exportFile(
        sourceFile: file,
        fileName: item['filename']?.toString() ?? 'document',
        mimeType: item['content_type']?.toString(),
      );
      if (saved != null && mounted) _toast('Сохранено', AppTheme.green(context));
    } catch (e) {
      if (mounted) _toast('Не удалось сохранить: $e', AppTheme.red(context));
    }
  }

  void _toast(String text, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), backgroundColor: color),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final accent = AppTheme.accent(context);
    final actionBlue = IncidentDarkActions.actionBlue(context);
    final perms = watchActionRights();
    final canUpload = perms.allowsAction(PermissionKey.photoCreate);
    final canDelete = perms.allowsAction(PermissionKey.photoDelete);
    final items = perms.hasPermission(PermissionKey.accountRead)
        ? _items
        : _items.where((item) => item['gis_pretrial'] != true).toList();

    final hasItems = items.isNotEmpty;
    final isEmptyState = !_loading && !_loadFailed && !hasItems;
    final collapsedEmpty = isEmptyState && !_emptyExpanded;
    final secondaryInk = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF474E5D);

    Widget buildUploadControl() {
      if (_busy) {
        return SizedBox(
          width: 34,
          height: 34,
          child: Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: accent,
              ),
            ),
          ),
        );
      }
      return IosCircleIconButton(
        icon: Icons.add_rounded,
        iconColor: actionBlue,
        tooltip: 'Прикрепить файл',
        size: 34,
        iconSize: 20,
        onPressed: _add,
      );
    }

    Widget buildToggleIndicator({required bool wide}) {
      final bg = isDark
          ? Colors.white.withAlpha(14)
          : Colors.black.withAlpha(8);
      final border = isDark
          ? Colors.white.withAlpha(52)
          : Colors.black.withAlpha(34);
      final icon = _emptyExpanded
          ? Icons.keyboard_arrow_up_rounded
          : Icons.keyboard_arrow_down_rounded;
      if (wide) {
        return Container(
          constraints: const BoxConstraints(minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: border, width: 0.85),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _emptyExpanded ? 'Свернуть' : 'Развернуть',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                  color: onSurface,
                ),
              ),
              const SizedBox(width: 4),
              Icon(icon, size: 18, color: onSurface),
            ],
          ),
        );
      }
      return Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border, width: 0.85),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 22, color: onSurface),
      );
    }

    void toggleEmpty() {
      setState(() => _emptyExpanded = !_emptyExpanded);
    }

    Widget buildHeader() {
      if (!isEmptyState) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IosSquircleIcon(
              icon: Icons.attach_file_rounded,
              color: accent,
              size: 32,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: hasItems
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      Flexible(
                        child: hasItems
                            ? ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 32,
                                ),
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  widthFactor: 1.0,
                                  child: Text(
                                    'Документы инцидента',
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          height: 1.25,
                                        ),
                                  ),
                                ),
                              )
                            : Text(
                                'Документы инцидента',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                      if (hasItems) ...[
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 32),
                          child: Center(
                            child: IosStatusPill(
                              label: '${items.length}',
                              color: actionBlue,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Уйдут в портал вместе с ответом (ZIP-архив)',
                    style: TextStyle(
                      fontSize: hasItems ? 12 : 12.5,
                      height: 1.3,
                      color: secondaryInk,
                    ),
                  ),
                ],
              ),
            ),
            if (canUpload) ...[
              const SizedBox(width: 8),
              buildUploadControl(),
            ],
          ],
        );
      }

      return LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 420;
          final titleContent = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IosSquircleIcon(
                icon: Icons.attach_file_rounded,
                color: accent,
                size: 32,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Документы инцидента',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      collapsedEmpty
                          ? 'Нет документов'
                          : 'Уйдут в портал вместе с ответом (ZIP-архив)',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.3,
                        color: secondaryInk,
                      ),
                    ),
                  ],
                ),
              ),
              if (!canUpload) ...[
                const SizedBox(width: 8),
                buildToggleIndicator(wide: wide),
              ],
            ],
          );

          final titleInk = Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: toggleEmpty,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: titleContent,
              ),
            ),
          );

          final clickableTitle = Semantics(
            button: true,
            expanded: _emptyExpanded,
            hint: _emptyExpanded ? 'Свернуть раздел' : 'Развернуть раздел',
            child: canUpload
                ? titleInk
                : Tooltip(
                    message: _emptyExpanded ? 'Свернуть' : 'Развернуть',
                    child: titleInk,
                  ),
          );

          if (!canUpload) return clickableTitle;

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: clickableTitle),
              const SizedBox(width: 8),
              buildUploadControl(),
              const SizedBox(width: 6),
              Semantics(
                button: true,
                expanded: _emptyExpanded,
                label: _emptyExpanded
                    ? 'Свернуть документы'
                    : 'Развернуть документы',
                child: Tooltip(
                  message: _emptyExpanded ? 'Свернуть' : 'Развернуть',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: toggleEmpty,
                      child: buildToggleIndicator(wide: wide),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    }

    return IosGlassCard(
      padding: collapsedEmpty
          ? const EdgeInsets.symmetric(horizontal: 14, vertical: 12)
          : const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          buildHeader(),
          if (!collapsedEmpty) ...[
            const SizedBox(height: 14),
            if (_loading)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: accent,
                    ),
                  ),
                ),
              )
            else ...[
              if (_loadFailed) ...[
                Text(
                  items.isEmpty
                      ? 'Не удалось загрузить список документов'
                      : 'Не удалось обновить документы. Показан предыдущий список.',
                  style: TextStyle(color: AppTheme.red(context)),
                ),
                TextButton.icon(
                  onPressed: () {
                    setState(() => _loading = true);
                    _load();
                  },
                  style: IncidentDarkActions.textStyle(context),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Повторить'),
                ),
              ],
              if (items.isNotEmpty)
                _buildFileList(context, items, canDelete,
                    perms.hasPermission(PermissionKey.incidentUpdate))
              else if (!_loadFailed)
                _buildEmptyState(context, isDark, onSurface, accent, canUpload),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    bool isDark,
    Color onSurface,
    Color accent,
    bool canUpload,
  ) {
    final secondaryInk = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF474E5D);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: AppTheme.subtleFill(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.glassBorder(context),
          width: AppTheme.cardBorderWidth,
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            children: [
              Text(
                'Нет прикреплённых документов',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                  color: onSurface,
                  letterSpacing: -0.15,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withAlpha(12)
                      : Colors.black.withAlpha(8),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withAlpha(32)
                        : Colors.black.withAlpha(24),
                    width: 0.75,
                  ),
                ),
                child: Text(
                  'PDF, DOC, XLS, JPEG, TIFF, ZIP',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: onSurface,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'PNG конвертируется в JPEG при выгрузке.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.35,
                  color: secondaryInk,
                ),
              ),
              if (canUpload) ...[
                const SizedBox(height: 14),
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : _add,
                  style: FilledButton.styleFrom(
                    backgroundColor: isDark
                        ? IncidentDarkActions.darkBlue.withAlpha(34)
                        : accent.withAlpha(26),
                    foregroundColor: IncidentDarkActions.actionBlue(context),
                    disabledBackgroundColor:
                        isDark ? onSurface.withAlpha(18) : null,
                    disabledForegroundColor:
                        isDark ? onSurface.withAlpha(97) : null,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ).copyWith(
                    side: isDark
                        ? WidgetStateProperty.resolveWith(
                            (states) => BorderSide(
                              color: states.contains(WidgetState.disabled)
                                  ? Colors.white.withAlpha(28)
                                  : IncidentDarkActions.darkBlue.withAlpha(115),
                              width: 0.9,
                            ),
                          )
                        : null,
                  ),
                  icon: const Icon(Icons.attach_file_rounded, size: 17),
                  label: const Text('Прикрепить файл'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFileList(
    BuildContext context,
    List<Map<String, dynamic>> items,
    bool canDelete,
    bool canEditAnswer,
  ) {
    final borderColor = AppTheme.glassBorder(context);
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.subtleFill(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: borderColor,
          width: AppTheme.cardBorderWidth,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            _tile(items[i], canDelete: canDelete &&
                (items[i]['gis_pretrial'] != true ||
                    (canEditAnswer && widget.gisPretrialStatus == 'draft' &&
                        items[i]['id'] == widget.gisPretrialAttachmentId))),
            if (i < items.length - 1)
              Divider(
                height: 0.75,
                thickness: 0.75,
                indent: 12,
                endIndent: 12,
                color: borderColor,
              ),
          ],
        ],
      ),
    );
  }

  Widget _tile(Map<String, dynamic> item, {required bool canDelete}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryInk = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF474E5D);
    final disabledInk = onSurface.withAlpha(97);
    final name = item['filename']?.toString() ?? 'Документ';
    final loading = _openingId != null && _openingId == item['id'];
    final locked = _openingId != null;
    final accent = AppTheme.accent(context);
    final actionBlue = IncidentDarkActions.actionBlue(context);
    final red = AppTheme.red(context);
    final fileVisual = _fileVisual(context, name);
    final sizeText = _size(item['file_size']);
    final dateText = _formatDate(item['created_at'] ?? item['uploaded_at']);
    final metadata =
        dateText != null ? '$sizeText · $dateText' : sizeText;

    Widget actionPill({
      required String label,
      required String tooltip,
      required IconData icon,
      required bool primary,
      required bool busy,
      required bool compact,
      required VoidCallback? onPressed,
    }) {
      final enabled = onPressed != null;
      final fg = !enabled
          ? disabledInk
          : primary
              ? actionBlue
              : onSurface;
      final bg = !enabled
          ? (isDark
                ? Colors.white.withAlpha(10)
                : Colors.black.withAlpha(6))
          : primary
              ? actionBlue.withAlpha(isDark ? 38 : 22)
              : (isDark
                    ? Colors.white.withAlpha(14)
                    : Colors.black.withAlpha(8));
      final border = !enabled
          ? (isDark
                ? Colors.white.withAlpha(24)
                : Colors.black.withAlpha(20))
          : primary
              ? actionBlue.withAlpha(isDark ? 125 : 90)
              : (isDark
                    ? Colors.white.withAlpha(46)
                    : Colors.black.withAlpha(32));

      return Tooltip(
        message: tooltip,
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
            side: BorderSide(color: border, width: 0.9),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 9 : 11,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (busy)
                      SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accent,
                        ),
                      )
                    else
                      Icon(icon, size: compact ? 15 : 16, color: fg),
                    SizedBox(width: compact ? 5 : 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: compact ? 12 : 12.5,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                        color: fg,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget deleteButton() {
      final enabled = !locked;
      return Tooltip(
        message: 'Удалить',
        child: Material(
          color: enabled
              ? red.withAlpha(isDark ? 28 : 16)
              : (isDark
                    ? Colors.white.withAlpha(10)
                    : Colors.black.withAlpha(6)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
            side: BorderSide(
              color: enabled
                  ? red.withAlpha(isDark ? 105 : 75)
                  : (isDark
                        ? Colors.white.withAlpha(24)
                        : Colors.black.withAlpha(20)),
              width: 0.9,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? () => _remove(item) : null,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: enabled ? red : disabledInk,
              ),
            ),
          ),
        ),
      );
    }

    Widget buildActions({required bool compact}) => Wrap(
      alignment: compact ? WrapAlignment.start : WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: compact ? 6 : 8,
      runSpacing: 8,
      children: [
        actionPill(
          label: 'Открыть',
          tooltip: _isDesktop ? 'Открыть' : 'Открыть / Поделиться',
          icon: Icons.open_in_new_rounded,
          primary: true,
          busy: loading,
          compact: compact,
          onPressed: locked ? null : () => _open(item),
        ),
        actionPill(
          label: _isDesktop ? 'Сохранить' : 'Поделиться',
          tooltip: _isDesktop ? 'Сохранить' : 'Сохранить / Поделиться',
          icon: _isDesktop ? Icons.download_rounded : Icons.ios_share_rounded,
          primary: false,
          busy: false,
          compact: compact,
          onPressed: locked ? null : () => _save(item),
        ),
        if (canDelete) deleteButton(),
      ],
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: locked ? null : () => _open(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 520;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: IosSquircleIcon(
                          icon: fileVisual.icon,
                          color: fileVisual.color,
                          size: 36,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                height: 1.3,
                                color: onSurface,
                                letterSpacing: -0.1,
                              ),
                              softWrap: true,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              metadata,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.3,
                                fontWeight: FontWeight.w500,
                                color: secondaryInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!compact) ...[
                        const SizedBox(width: 12),
                        buildActions(compact: false),
                      ],
                    ],
                  ),
                  if (compact) ...[
                    const SizedBox(height: 10),
                    buildActions(compact: true),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  ({IconData icon, Color color}) _fileVisual(
    BuildContext context,
    String name,
  ) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.pdf')) {
      return (icon: Icons.picture_as_pdf_rounded, color: AppTheme.red(context));
    }
    if (RegExp(r'\.(docx?|rtf)$').hasMatch(lower)) {
      return (icon: Icons.description_rounded, color: AppTheme.accent(context));
    }
    if (RegExp(r'\.(xlsx?|csv)$').hasMatch(lower)) {
      return (icon: Icons.table_chart_rounded, color: AppTheme.green(context));
    }
    if (RegExp(r'\.(zip|rar|7z)$').hasMatch(lower)) {
      return (icon: Icons.folder_zip_rounded, color: AppTheme.orange(context));
    }
    if (RegExp(r'\.(jpe?g|png|webp|tiff?)$').hasMatch(lower)) {
      return (icon: Icons.image_rounded, color: AppTheme.systemPurple);
    }
    return (
      icon: Icons.insert_drive_file_rounded,
      color: AppTheme.systemIndigo,
    );
  }

  String? _formatDate(dynamic raw) {
    if (raw == null) return null;
    final parsed = DateTime.tryParse(raw.toString());
    if (parsed == null) return null;
    return _dateFormat.format(parsed.toLocal());
  }

  String _size(dynamic bytes) {
    final n = (bytes is num) ? bytes.toInt() : 0;
    if (n <= 0) return '—';
    if (n < 1024) return '$n Б';
    if (n < 1024 * 1024) return '${(n / 1024).toStringAsFixed(0)} КБ';
    return '${(n / (1024 * 1024)).toStringAsFixed(1)} МБ';
  }
}
