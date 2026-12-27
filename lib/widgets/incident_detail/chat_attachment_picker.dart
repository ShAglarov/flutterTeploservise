import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/pulse_microphone.dart';
import '../../services/tenant_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/chat_resilience.dart';
import '../../utils/media_permission_helper.dart';
import '../../utils/platform_info.dart';
import '../ios_ui.dart';

enum _Source { photo, camera, video, recordVideo, voice, file }

class ChatAttachmentButton extends StatelessWidget {
  const ChatAttachmentButton({
    super.key,
    required this.onPicked,
    required this.selected,
    this.size = 38,
  });

  final ValueChanged<PlatformFile>? onPicked;
  final bool selected;
  final double size;

  Future<void> _pick(BuildContext context) async {
    final session = TenantService.sessionGeneration;
    bool active() =>
        context.mounted && session == TenantService.sessionGeneration;
    FocusScope.of(context).unfocus();
    final source = await showModalBottomSheet<_Source>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => const _AttachmentSourceSheet(),
    );
    if (source == null || !active()) return;

    try {
      final PlatformFile? file;
      if (source == _Source.voice) {
        if (!context.mounted) return;
        file = await showDialog<PlatformFile>(
          context: context,
          builder: (_) => const _RecordVoice(),
        );
      } else if (source == _Source.file) {
        final result = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: chatAttachmentExtensions,
          withData: false,
          withReadStream: kIsWeb,
        );
        final picked = result?.files.singleOrNull;
        if (picked == null || !active()) return;
        if (kIsWeb && picked.readStream != null) {
          // Reject large files before loading them into the browser's memory.
          checkChatAttachment(picked.name, picked.size);
          final buffer = BytesBuilder(copy: false);
          await for (final chunk in picked.readStream!) {
            if (!active()) return;
            checkChatAttachment(picked.name, buffer.length + chunk.length);
            buffer.add(chunk);
          }
          file = PlatformFile(
            name: picked.name,
            size: picked.size,
            bytes: buffer.takeBytes(),
          );
        } else {
          file = picked;
        }
      } else {
        final video = source == _Source.video || source == _Source.recordVideo;
        final device = source == _Source.camera || source == _Source.recordVideo
            ? ImageSource.camera
            : ImageSource.gallery;
        final picker = ImagePicker();
        final picked = video
            ? await picker.pickVideo(source: device)
            : await picker.pickImage(source: device);
        if (picked == null || !active()) return;
        final name = picked.name.isNotEmpty
            ? picked.name
            : (video ? 'video.mp4' : 'photo.jpg');
        final size = await picked.length();
        checkChatAttachment(name, size);
        file = PlatformFile(
          name: name,
          size: size,
          path: kIsWeb ? null : picked.path,
          bytes: kIsWeb ? await picked.readAsBytes() : null,
        );
      }
      if (!active() || file == null) return;
      if (file.bytes == null && (kIsWeb || file.path == null)) {
        throw const FormatException('Не удалось прочитать файл');
      }
      final size =
          file.bytes?.length ??
          await AppPlatform.fileLength(file.path!) ??
          file.size;
      checkChatAttachment(file.name, size);
      if (active()) onPicked?.call(file);
    } catch (e) {
      if (!context.mounted || !active()) return;
      if (e is FormatException) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      } else {
        handleMediaPickerError(
          context,
          e,
          fallbackPrefix: 'Не удалось выбрать файл',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Прикрепить фото, видео, голосовое сообщение или файл',
      onPressed: onPicked == null ? null : () => _pick(context),
      icon: Icon(
        Icons.attach_file_rounded,
        color: selected
            ? AppTheme.accent(context)
            : Theme.of(context).colorScheme.onSurface.withAlpha(150),
      ),
      constraints: BoxConstraints.tightFor(width: size, height: size),
      padding: EdgeInsets.zero,
    );
  }
}

class _AttachmentSourceSheet extends StatefulWidget {
  const _AttachmentSourceSheet();

  @override
  State<_AttachmentSourceSheet> createState() => _AttachmentSourceSheetState();
}

class _AttachmentSourceSheetState extends State<_AttachmentSourceSheet> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final subInk = Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.16)!;
    final groupInk = Color.lerp(
      colors.onSurface,
      colors.onSurfaceVariant,
      0.22,
    )!;
    final cardBg = colors.onSurface.withAlpha(isDark ? 12 : 5);
    final cardBorder = isDark
        ? Colors.white.withAlpha(32)
        : Colors.black.withAlpha(22);
    final dividerColor = isDark
        ? Colors.white.withAlpha(22)
        : Colors.black.withAlpha(16);

    Widget choice(
      _Source source,
      String title,
      IconData icon,
      Color color, [
      String? subtitle,
    ]) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      minLeadingWidth: 0,
      minVerticalPadding: 5,
      minTileHeight: 44,
      horizontalTitleGap: 10,
      leading: IosSquircleIcon(icon: icon, color: color, size: 32, iconSize: 18),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          height: 1.2,
          color: colors.onSurface,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(
                subtitle,
                style: TextStyle(fontSize: 12.5, height: 1.25, color: subInk),
              ),
            ),
      onTap: () => Navigator.pop(context, source),
    );

    Widget group(String label, List<Widget> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 4),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              height: 1.2,
              color: groupInk,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: cardBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 0.75,
                      thickness: 0.75,
                      indent: 54,
                      color: dividerColor,
                    ),
                  items[i],
                ],
              ],
            ),
          ),
        ),
      ],
    );

    final mobile = AppPlatform.isMobile;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const IosSheetHeader(
            title: 'Прикрепить к сообщению',
            titleMaxLines: 2,
            icon: Icons.attach_file_rounded,
          ),
          Flexible(
            child: Scrollbar(
              controller: _scroll,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primary.withAlpha(isDark ? 20 : 12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: colors.primary.withAlpha(isDark ? 64 : 44),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: isDark
                                ? const Color(0xFF5AC8FA)
                                : colors.primary,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              'Один файл до 20 МБ',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                height: 1.2,
                                color: colors.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    group('Выбрать из галереи', [
                      choice(
                        _Source.photo,
                        'Фото из галереи',
                        Icons.photo_library_rounded,
                        AppTheme.accent(context),
                      ),
                      choice(
                        _Source.video,
                        'Видео из галереи',
                        Icons.video_library_rounded,
                        AppTheme.accent(context),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    group(mobile ? 'Создать новое' : 'Записать новое', [
                      if (mobile) ...[
                        choice(
                          _Source.camera,
                          'Сделать фото',
                          Icons.photo_camera_rounded,
                          AppTheme.green(context),
                        ),
                        choice(
                          _Source.recordVideo,
                          'Снять видео',
                          Icons.videocam_rounded,
                          AppTheme.green(context),
                        ),
                      ],
                      choice(
                        _Source.voice,
                        'Записать голосовое сообщение',
                        Icons.mic_rounded,
                        AppTheme.red(context),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    group('С устройства', [
                      choice(
                        _Source.file,
                        'Документ или файл',
                        Icons.insert_drive_file_rounded,
                        AppTheme.orange(context),
                        'PDF, Word, Excel, аудио, ZIP и другие файлы',
                      ),
                    ]),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PendingChatAttachment extends StatelessWidget {
  const PendingChatAttachment({
    super.key,
    required this.file,
    required this.onClear,
  });

  final PlatformFile file;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.only(left: 10),
      decoration: BoxDecoration(
        color: accent.withAlpha(20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withAlpha(70)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.attach_file_rounded, size: 16, color: accent),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              file.name == 'voice.wav' ? 'Голосовое сообщение' : file.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Убрать вложение',
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            onPressed: onClear,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }
}

class _RecordVoice extends ConsumerStatefulWidget {
  const _RecordVoice();

  @override
  ConsumerState<_RecordVoice> createState() => _RecordVoiceState();
}

class _RecordVoiceState extends ConsumerState<_RecordVoice> {
  late final AppLifecycleListener _lifecycle;
  PulseMicrophone? _mic;
  int? _seconds;
  String? _error;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: () => _mic?.cancel());
    _start();
  }

  Future<void> _start() async {
    final session = TenantService.sessionGeneration;
    try {
      final mic = _mic = PulseMicrophone(
        ref.read(pulseRecorderFactory)(),
        maxSeconds: 300,
      );
      final file = await mic.record((seconds) {
        if (!mounted || session != TenantService.sessionGeneration) {
          return mic.cancel();
        }
        setState(() => _seconds = seconds);
      });
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(
          context,
          session == TenantService.sessionGeneration ? file : null,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormatException
            ? e.message
            : 'Микрофон недоступен. Проверьте разрешения устройства.';
      });
    }
  }

  @override
  void dispose() {
    _mic?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = _seconds;
    return AlertDialog(
      scrollable: true,
      title: const Text('Голосовое сообщение'),
      content: Text(
        _error ??
            (seconds == null
                ? 'Подключение микрофона…'
                : 'Запись ${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')} из 5:00'),
      ),
      actions: [
        TextButton(
          onPressed: () {
            _mic?.cancel();
            Navigator.pop(context);
          },
          child: const Text('Отмена'),
        ),
        if (_error == null)
          FilledButton.icon(
            onPressed: seconds == null ? null : _mic?.stop,
            icon: const Icon(Icons.stop_rounded),
            label: const Text('Остановить'),
          ),
      ],
    );
  }
}
