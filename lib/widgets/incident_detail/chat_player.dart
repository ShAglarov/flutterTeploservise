import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../services/tenant_service.dart';
import '../incident_read_gate.dart';
import '../chat_media_io.dart'
    if (dart.library.js_interop) '../chat_media_web.dart';

/// The player receives only a private local copy, never a URL with credentials.
/// Returning true asks the caller to export the original attachment.
Future<bool> showChatPlayer(
  BuildContext context, {
  required Uint8List bytes,
  required String name,
  required String? mime,
  required bool video,
  required bool Function() active,
  Future<({VideoPlayerController player, Future<void> Function() release})>
      Function(Uint8List, String, String?) createSource = createChatPlayer,
}) async {
  final session = TenantService.sessionGeneration;
  final source = await createSource(bytes, name, mime);
  final player = source.player;
  try {
    if (!context.mounted || !active()) return false;
    final ready = player.initialize().timeout(const Duration(seconds: 15));
    return await showDialog<bool>(
          context: context,
          builder: (context) => IncidentReadGate(
            chat: true,
            session: session,
            child: AlertDialog(
              scrollable: true,
              title: Text(video ? 'Видео' : 'Аудиосообщение'),
              content: SizedBox(
                width: 440,
                child: FutureBuilder<void>(
                  future: ready,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) return _cannotPlay;
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: player,
                      builder: (context, value, _) {
                        if (value.hasError) return _cannotPlay;
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (video)
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight:
                                      MediaQuery.sizeOf(context).height * 0.45,
                                ),
                                child: AspectRatio(
                                  aspectRatio: value.aspectRatio,
                                  child: VideoPlayer(player),
                                ),
                              ),
                            Row(
                              children: [
                                IconButton(
                                  tooltip: value.isPlaying
                                      ? 'Пауза'
                                      : 'Воспроизвести',
                                  icon: Icon(
                                    value.isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                  ),
                                  onPressed: value.isPlaying
                                      ? player.pause
                                      : player.play,
                                ),
                                Expanded(
                                  child: VideoProgressIndicator(
                                    player,
                                    allowScrubbing: true,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${_time(value.position)} / ${_time(value.duration)}',
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Сохранить оригинал'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Закрыть'),
                ),
              ],
            ),
          ),
        ) ??
        false;
  } finally {
    try {
      await player.dispose().timeout(const Duration(seconds: 3));
    } catch (_) {
      // An unavailable platform plugin can fail before the player is created.
    } finally {
      await source.release();
    }
  }
}

const _cannotPlay = Text(
  'Устройство не воспроизводит этот формат. Сохраните файл, чтобы открыть его в другом приложении.',
);

String _time(Duration value) =>
    '${value.inMinutes}:${value.inSeconds.remainder(60).toString().padLeft(2, '0')}';
