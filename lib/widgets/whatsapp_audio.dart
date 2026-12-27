import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/whatsapp_broadcast_models.dart';
import '../providers/connectivity_provider.dart';
import '../services/tenant_service.dart';
import '../services/whatsapp_broadcast_service.dart';
import 'chat_media_io.dart' if (dart.library.js_interop) 'chat_media_web.dart';

const _marker = '[Голосовое сообщение]';

/// A transcript can arrive alone from an earlier gateway, with or without a marker.
({bool showAudio, String text}) whatsappAudioCaption(
  String text,
  WhatsappAudio? audio, {
  required bool incoming,
}) {
  final marker =
      incoming &&
      (text == _marker ||
          text.startsWith('$_marker ') ||
          text.startsWith('$_marker\n'));
  return (
    showAudio: incoming && (marker || audio != null),
    text: marker ? text.substring(_marker.length).trimLeft() : text,
  );
}

typedef WhatsappAudioOwner = ({int? org, int session});

WhatsappAudioOwner whatsappAudioOwner(WidgetRef ref) => (
  org: ref.read(currentOrganizationProvider),
  session: ref.read(tenantSessionProvider),
);

/// There is only one foreground recording across the dialog and group sheets.
class _Focus {
  VoidCallback? stop;
}

final _focus = Provider.autoDispose((_) => _Focus());
final whatsappAudioPlayerFactory = Provider<AudioPlayer Function()>(
  (_) => AudioPlayer.new,
);

class WhatsappAudioControl extends ConsumerStatefulWidget {
  const WhatsappAudioControl({
    super.key,
    required this.owner,
    required this.group,
    required this.chatId,
    required this.messageId,
    required this.audio,
  });

  final WhatsappAudioOwner owner;
  final bool group;
  final int chatId;
  final int messageId;
  final WhatsappAudio? audio;

  @override
  ConsumerState<WhatsappAudioControl> createState() =>
      _WhatsappAudioControlState();
}

class _WhatsappAudioControlState extends ConsumerState<WhatsappAudioControl> {
  AppLifecycleListener? _lifecycle;
  _Focus? _focusOwner;
  CancelToken? _request;
  AudioPlayer? _player;
  Future<void> Function()? _release;
  bool _loading = false;
  bool _playing = false;
  bool _failed = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  void didUpdateWidget(WhatsappAudioControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.audio != oldWidget.audio ||
        widget.owner != oldWidget.owner ||
        widget.messageId != oldWidget.messageId ||
        widget.chatId != oldWidget.chatId ||
        widget.group != oldWidget.group) {
      _reset();
    }
  }

  @override
  void dispose() {
    _reset();
    super.dispose();
  }

  Future<void> _close(
    AudioPlayer? player,
    Future<void> Function()? release,
  ) async {
    try {
      await player?.dispose().timeout(const Duration(seconds: 3));
    } catch (_) {
      // The decoder may already have stopped after a failed initialization.
    }
    try {
      await release?.call();
    } catch (_) {
      // A temporary directory may already have been reclaimed by the system.
    }
  }

  void _reset() {
    if (_focusOwner?.stop == _stop) _focusOwner?.stop = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    _request?.cancel();
    _request = null;
    unawaited(_close(_player, _release));
    _player = null;
    _release = null;
    _loading = _playing = _failed = false;
    _position = _duration = Duration.zero;
  }

  void _stop() {
    if (mounted && _request != null) setState(_reset);
  }

  Future<void> _toggle() async {
    final audio = widget.audio;
    if (audio == null ||
        _loading ||
        whatsappAudioOwner(ref) != widget.owner ||
        ref.read(isOfflineProvider)) {
      return;
    }

    _focusOwner = ref.read(_focus);
    if (_focusOwner!.stop != _stop) _focusOwner!.stop?.call();
    _focusOwner!.stop = _stop;
    _lifecycle ??= AppLifecycleListener(onHide: _stop);
    final request = _request ??= CancelToken();
    bool active() =>
        mounted &&
        _request == request &&
        whatsappAudioOwner(ref) == widget.owner;
    void failed(Object _) {
      if (!active()) return;
      setState(() {
        _reset();
        _failed = true;
      });
    }

    try {
      if (_player == null) {
        setState(() {
          _failed = false;
          _loading = true;
        });
        // Safari, AVFoundation and Windows Media Foundation may lack Ogg/Opus.
        final m4a =
            (defaultTargetPlatform == TargetPlatform.iOS ||
                defaultTargetPlatform == TargetPlatform.macOS ||
                !kIsWeb && defaultTargetPlatform == TargetPlatform.windows) &&
            const {
              'audio/ogg',
              'audio/opus',
              'audio/amr',
              'audio/flac',
              'audio/webm',
            }.contains(audio.mime);
        final data = await ref
            .read(whatsappBroadcastServiceProvider)
            .downloadAudio(
              group: widget.group,
              chatId: widget.chatId,
              messageId: widget.messageId,
              audio: audio,
              m4a: m4a,
              cancelToken: request,
            );
        if (!active()) return;
        final local = await createChatAudio(
          data,
          m4a ? 'audio/mp4' : audio.mime,
        );
        if (!active()) {
          await local.release();
          return;
        }
        _release = local.release;
        final player = _player = ref.read(whatsappAudioPlayerFactory)();
        // dispose() closes these streams. Always ignore late events from a
        // previous recording, even after re-login to the same organization.
        player.onPositionChanged.listen((position) {
          if (position.inSeconds != _position.inSeconds && active()) {
            setState(() => _position = position);
          }
        }, onError: failed);
        player.onDurationChanged.listen((duration) {
          if (active()) setState(() => _duration = duration);
        }, onError: failed);
        player.onPlayerStateChanged.listen((state) {
          if (!active()) return;
          if (state == PlayerState.completed) return _stop();
          setState(() {
            _playing = state == PlayerState.playing;
            if (_playing) _failed = false;
          });
        }, onError: failed);
        await player.setSource(local.source);
        if (!active()) return;
        setState(() => _loading = false);
      }
      if (_playing) {
        await _player!.pause();
      } else {
        try {
          await _player!.resume().timeout(const Duration(seconds: 5));
        } catch (e) {
          // A slow download can outlive browser user activation. The next
          // button press must resume the prepared source without another GET.
          if (kIsWeb &&
              (e is TimeoutException ||
                  e.toString().contains('NotAllowedError'))) {
            if (active() && !_playing) setState(() => _failed = true);
          } else {
            rethrow;
          }
        }
      }
    } catch (e) {
      failed(e);
    }
  }

  String _time(Duration value) =>
      '${value.inMinutes}:${value.inSeconds.remainder(60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    ref.watch(_focus);
    ref.listen(tenantSessionProvider, (_, _) => _stop());
    ref.listen(currentOrganizationProvider, (_, _) => _stop());
    ref.listen(isOfflineProvider, (_, offline) {
      if (offline) _stop();
    });
    final expired =
        ref.watch(tenantSessionProvider) != widget.owner.session ||
        ref.watch(currentOrganizationProvider) != widget.owner.org;
    final offline = ref.watch(isOfflineProvider);
    final available = widget.audio != null && !expired;
    final enabled = available && !offline;
    final action = !available
        ? 'Запись недоступна'
        : offline
        ? 'Для прослушивания нужен интернет'
        : _loading
        ? 'Загрузка записи…'
        : _failed && _player != null
        ? 'Нажмите для воспроизведения'
        : _failed
        ? 'Не удалось воспроизвести. Повторить'
        : _playing
        ? 'Пауза'
        : 'Прослушать';
    final color = enabled
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return TextButton.icon(
      key: Key(
        'wa_audio_${widget.group ? 'group' : 'dialog'}_${widget.messageId}',
      ),
      onPressed: enabled ? (_loading ? _stop : _toggle) : null,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        foregroundColor: color,
      ),
      icon: _loading
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              !enabled
                  ? Icons.voice_over_off_outlined
                  : _failed
                  ? Icons.refresh_rounded
                  : _playing
                  ? Icons.pause_circle_filled_rounded
                  : Icons.play_circle_fill_rounded,
            ),
      label: Text(
        enabled && _duration > Duration.zero
            ? '$action · ${_time(_position)} / ${_time(_duration)}'
            : action,
        style: const TextStyle(fontSize: 13),
      ),
    );
  }
}
