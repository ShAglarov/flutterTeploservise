import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../utils/safe_filename.dart';

// Never use the plugin's persistent, short hash-based audio cache. Each local
// player gets its own directory, removed after that instance has closed.
Future<({File file, Future<void> Function() release})> _temporaryMedia(
  Uint8List bytes,
  String name,
) async {
  final dir = await (await getTemporaryDirectory()).createTemp('chat-');
  Future<void> release() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  try {
    final file = await File(
      '${dir.path}/${safeFileName(name)}',
    ).writeAsBytes(bytes);
    return (file: file, release: release);
  } catch (_) {
    await release();
    rethrow;
  }
}

Future<({VideoPlayerController player, Future<void> Function() release})>
createChatPlayer(Uint8List bytes, String name, String? mime) async {
  final source = await _temporaryMedia(bytes, name);
  try {
    return (
      player: VideoPlayerController.file(source.file),
      release: source.release,
    );
  } catch (_) {
    await source.release();
    rethrow;
  }
}

Future<({Source source, Future<void> Function() release})> createChatAudio(
  Uint8List bytes,
  String mime,
) async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return (source: BytesSource(bytes, mimeType: mime), release: () async {});
  }
  final extension = switch (mime) {
    'audio/mp4' => 'm4a',
    'audio/mpeg' => 'mp3',
    'audio/ogg' || 'audio/opus' => 'ogg',
    'audio/3gpp' => '3gp',
    'audio/aac' => 'aac',
    'audio/amr' => 'amr',
    'audio/flac' => 'flac',
    'audio/wav' => 'wav',
    'audio/webm' => 'webm',
    _ => throw const FormatException('Неизвестный формат аудио'),
  };
  final temp = await _temporaryMedia(bytes, 'audio.$extension');
  return (
    source: DeviceFileSource(temp.file.path, mimeType: mime),
    release: temp.release,
  );
}
