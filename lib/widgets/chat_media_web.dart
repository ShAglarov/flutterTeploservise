import 'dart:js_interop';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:video_player/video_player.dart';
import 'package:web/web.dart' as web;

Future<({VideoPlayerController player, Future<void> Function() release})>
createChatPlayer(Uint8List bytes, String name, String? mime) async {
  final blob = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: mime ?? ''),
  );
  final url = web.URL.createObjectURL(blob);
  return (
    player: VideoPlayerController.networkUrl(Uri.parse(url)),
    release: () async => web.URL.revokeObjectURL(url),
  );
}

Future<({Source source, Future<void> Function() release})> createChatAudio(
  Uint8List bytes,
  String mime,
) async {
  final blob = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: mime),
  );
  final url = web.URL.createObjectURL(blob);
  return (
    source: UrlSource(url, mimeType: mime),
    release: () async => web.URL.revokeObjectURL(url),
  );
}
