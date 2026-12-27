import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;
import 'package:universal_io/universal_io.dart';

import '../../models/incident_models.dart';
import '../../services/comment_service.dart';
import '../../services/file_export_helper.dart';
import '../../services/offline_blob_store.dart';
import '../../services/tenant_service.dart';
import '../../utils/chat_resilience.dart';
import '../../utils/error_message_mapper.dart';
import '../../utils/platform_info.dart';
import '../../utils/safe_filename.dart';
import '../offline_photo_image.dart';
import '../pending_photo_image.dart';
import '../private_document_viewer.dart';
import 'chat_player.dart';

extension ChatAttachmentDetails on IncidentComment {
  String get chatCaption {
    if (!hasAttachment) return text;
    if (text == '📎 $attachmentName') return '';
    if (isWhatsappComment &&
        _audio &&
        text.startsWith('[Голосовое сообщение] ')) {
      return text.substring('[Голосовое сообщение] '.length);
    }
    return text;
  }

  String get _extension => path.extension(attachmentName ?? '').toLowerCase();
  String get _mime =>
      (attachmentContentType ?? '').split(';').first.trim().toLowerCase();
  bool get _audio =>
      _mime.startsWith('audio/') ||
      chatAudioExtensions.contains(_extension.replaceFirst('.', ''));
  bool get _video =>
      !_audio &&
      (_mime.startsWith('video/') ||
          chatVideoExtensions.contains(_extension.replaceFirst('.', '')));

  bool get _needsApplePreview =>
      _audio &&
      attachmentUrl != null &&
      (AppPlatform.isIOS || AppPlatform.isMacOS) &&
      (const {'.ogg', '.opus', '.amr', '.flac'}.contains(_extension) ||
          _mime == 'audio/webm');
}

class ChatAttachment extends ConsumerStatefulWidget {
  const ChatAttachment({
    super.key,
    required this.comment,
    required this.color,
    this.compact = false,
  });

  final IncidentComment comment;
  final Color color;
  final bool compact;

  @override
  ConsumerState<ChatAttachment> createState() => _ChatAttachmentState();
}

class _ChatAttachmentState extends ConsumerState<ChatAttachment> {
  bool _loading = false;

  Future<Uint8List> _load(
    IncidentComment comment, {
    bool preview = false,
  }) async {
    final local = comment.localAttachmentPath;
    if (local != null && AppPlatform.fileExistsSync(local)) {
      return File(local).readAsBytes();
    }
    final url = comment.attachmentUrl;
    if (url != null && url.isNotEmpty) {
      final data = await ref
          .read(commentServiceProvider)
          .downloadAttachmentBytes(url, audioPreview: preview);
      return data is Uint8List ? data : Uint8List.fromList(data);
    }
    // Browser files and native microphone recordings use pinned outbox blobs.
    final blob = await ref
        .read(offlineBlobStoreProvider)
        .get('chat:${comment.clientMessageId}');
    if (blob == null) throw const FormatException('Вложение недоступно');
    return blob.bytes;
  }

  Future<void> _open() async {
    if (_loading) return;
    final session = TenantService.sessionGeneration;
    final comment = widget.comment;
    bool active() =>
        mounted &&
        session == TenantService.sessionGeneration &&
        widget.comment.id == comment.id &&
        widget.comment.incidentId == comment.incidentId;
    final name = safeFileName(
      comment.attachmentName,
      fallback: 'attachment_${comment.id}',
    );
    final mime = comment._mime;
    setState(() => _loading = true);
    try {
      final playback =
          (comment._audio || comment._video) &&
          (AppPlatform.isMobile || AppPlatform.isWeb || AppPlatform.isMacOS);
      var preview = playback && comment._needsApplePreview;
      Uint8List bytes;
      try {
        bytes = await _load(comment, preview: preview);
      } catch (_) {
        if (!preview || !active()) rethrow;
        preview = false;
        bytes = await _load(comment);
      }
      if (!mounted || !active()) return;

      final pdf = comment._extension == '.pdf' || mime == 'application/pdf';
      if (comment.isImageAttachment || pdf) {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => PrivateDocumentViewerScreen(
              title: name,
              filename: name,
              mimeType: pdf ? 'application/pdf' : mime,
              loadBytes: () async => bytes,
            ),
          ),
        );
        return;
      }

      if (playback) {
        final export = await showChatPlayer(
          context,
          bytes: bytes,
          name: preview ? 'preview.m4a' : name,
          mime: preview ? 'audio/mp4' : mime,
          video: comment._video,
        );
        if (!export || !active()) return;
        if (preview) bytes = await _load(comment);
      }
      if (!active()) return;
      await FileExportHelper.exportBytes(
        bytes: bytes,
        fileName: name,
        mimeType: mime.isEmpty ? null : mime,
        subject: name,
      );
    } catch (error) {
      if (!mounted || !active()) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Не удалось открыть вложение: ${ErrorMessageMapper.map(error)}',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _preview(IncidentComment comment, Widget fallback) {
    if (!comment.isImageAttachment) return fallback;
    final local = comment.localAttachmentPath;
    final Widget image;
    if (local != null && AppPlatform.fileExistsSync(local)) {
      image = Image.file(
        File(local),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => fallback,
      );
    } else if (comment.attachmentUrl != null) {
      image = OfflinePhotoImage(
        comment.attachmentUrl!,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => fallback,
      );
    } else if (comment.isPendingLocal && comment.clientMessageId != null) {
      image = PendingPhotoImage(
        'chat:${comment.clientMessageId}',
        fit: BoxFit.contain,
      );
    } else {
      return fallback;
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 220,
          maxHeight: widget.compact ? 100 : 180,
        ),
        child: image,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final comment = widget.comment;
    final icon = comment._audio
        ? Icons.audio_file_rounded
        : comment._video
        ? Icons.video_file_rounded
        : comment.isImageAttachment
        ? Icons.image_rounded
        : Icons.insert_drive_file_rounded;
    final name = comment.attachmentName ?? 'Вложение';
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(28),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: widget.color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              name == 'voice.wav' ? 'Голосовое сообщение' : name,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: widget.color,
              ),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: InkWell(
        key: Key('chat_attachment_${comment.id}'),
        onTap: _loading ? null : _open,
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          alignment: Alignment.center,
          children: [
            _preview(comment, chip),
            if (_loading)
              const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
      ),
    );
  }
}
