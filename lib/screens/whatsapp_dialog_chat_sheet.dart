import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/whatsapp_broadcast_models.dart';
import '../providers/connectivity_provider.dart';
import '../services/whatsapp_drafts.dart';
import '../services/whatsapp_broadcast_service.dart';
import '../utils/app_theme.dart';
import '../utils/realtime_screen_mixin.dart';
import '../services/realtime_transport.dart';
import '../utils/network_errors.dart';
import '../widgets/incident_ai_reply.dart';
import '../widgets/whatsapp_audio.dart';
import '../widgets/chat_scroll_physics.dart';
import '../widgets/whatsapp_chat_scroll.dart';
import 'resident_dossier_screen.dart';

const Color _kDialogWaGreen = Color(0xFF25D366);
const Color _kDialogWaDarkGreen = Color(0xFF128C7E);

/// Модальный чат диалога WhatsApp (история сообщений жильца, бота и оператора + ручной ответ
/// + кнопка 1-клик «Подставить в Л/С» для извлечённого номера собственника).
class WhatsappDialogChatSheet extends ConsumerStatefulWidget {
  final WidgetRef ref;
  final int conversationId;
  final WhatsappDialogItem? initialDialog;
  final bool canCreate;
  final VoidCallback? onChanged;

  const WhatsappDialogChatSheet({
    super.key,
    required this.ref,
    required this.conversationId,
    this.initialDialog,
    required this.canCreate,
    this.onChanged,
  });

  @override
  ConsumerState<WhatsappDialogChatSheet> createState() =>
      _WhatsappDialogChatSheetState();
}

class _WhatsappDialogChatSheetState extends ConsumerState<WhatsappDialogChatSheet>
    with RealtimeScreenMixin<WhatsappDialogChatSheet> {
  late final WhatsappAudioOwner _audioOwner;
  bool _pendingUpdate = false;
  bool _opening = false;
  bool _visible = true;
  late final AppLifecycleListener _lifecycle;
  int _dialogRevision = 0;

  void _updated() {
    _pendingUpdate = true;
    _flushUpdates();
  }

  void _flushUpdates() {
    // Загрузка истории отмечает сообщения прочитанными для всей организации.
    // Пока приложение свёрнуто или вместо чата открыто досье, отложим её.
    final state = WidgetsBinding.instance.lifecycleState;
    if (!_pendingUpdate || !mounted || !_visible ||
        (state != null && state != AppLifecycleState.resumed) || _opening ||
        _writing || _silentRefreshing) {
      return;
    }
    _pendingUpdate = false;
    _refreshSilent();
  }

  final TextEditingController _replyCtrl = TextEditingController();
  final _composerFocus = FocusNode();
  int _replyRevision = 0;
  final _scrollCtrl = ChatScrollController();

  WhatsappDialogItem? _dialog;
  bool _loading = true;
  bool _sending = false;
  bool _busyAction = false;
  bool get _writing => _sending || _busyAction;
  bool _silentRefreshing = false;
  String? _replyNotice;
  bool _replyFailed = false;
  String? _error;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _audioOwner = whatsappAudioOwner(ref);
    _lifecycle = AppLifecycleListener(onResume: _updated);
    _dialog = widget.initialDialog;
    if (widget.canCreate) _restoreReplyDraft();
    _load();
    subscribeRealtime(
      const {'whatsapp_dialog', 'whatsapp_settings', 'account'},
      readsFromServer: true,
      onEvents: (_) => _updated(),
    );
    _pollTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) {
        if (mounted && !ref.read(realtimeTransportProvider).replayActive &&
            !ref.read(isOfflineProvider)) {
          _updated();
        }
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasVisible = _visible;
    _visible = TickerMode.valuesOf(context).enabled;
    if (_visible && !wasVisible) _updated();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _pollTimer?.cancel();
    _replyCtrl.dispose();
    _composerFocus.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  String _dialogSignature(WhatsappDialogItem? d) {
    if (d == null) return '';
    // Pulse replaces the queued fallback in place without changing its id.
    final msgSig = d.messages
        .map((m) => '${m.id}:${m.deliveryStatus}:${m.intent}:${m.text.hashCode}:${m.audio}:${m.errorMessage ?? ''}')
        .join(',');
    return '${d.updatedAt}|${d.state}|${d.botPaused}|${d.needsOperator}|${d.ownerPhoneApplied}|${d.extractedOwnerPhone ?? ''}|$msgSig';
  }

  WhatsappReplySource? _replySource(WhatsappDialogItem? dialog) {
    if (dialog == null || dialog.id != widget.conversationId || dialog.id <= 0) {
      return null;
    }
    WhatsappDialogMessage? latest;
    for (final message in dialog.messages) {
      if (message.isIncoming &&
          message.senderType == 'resident' &&
          message.deliveryStatus != 'superseded' &&
          message.id > (latest?.id ?? 0)) {
        latest = message;
      }
    }
    if (latest == null || latest.text.trim().isEmpty) return null;
    return (
      conversationId: dialog.id,
      messageId: latest.id,
      text: latest.text.trim(),
    );
  }

  bool _historyReady = false;
  final _arrival = WhatsappChatArrival();

  void _showDialogData(WhatsappDialogItem dialog) {
    _arrival.track(
      _scrollCtrl,
      _historyReady ? _dialog?.messages : null,
      dialog.messages,
      (message) => message.id,
    );
    _historyReady = true;
    _dialog = dialog;
    _loading = false;
    _error = null;
  }

  Future<void> _refreshSilent() async {
    final revision = _dialogRevision;
    _silentRefreshing = true;
    try {
      final det = await widget.ref
          .read(whatsappBroadcastServiceProvider)
          .getDialogDetail(
            widget.conversationId,
            previousDialog: _dialog,
          );
      if (!mounted || revision != _dialogRevision) return;
      final prev = _dialog;
      if (_loading ||
          _error != null ||
          _dialogSignature(prev) != _dialogSignature(det) ||
          _replySource(prev) != _replySource(det)) {
        setState(() => _showDialogData(det));
        widget.onChanged?.call();
      }
    } catch (e) {
      // Если отправка опередила первый GET и оба запроса завершились ошибкой,
      // у новой загрузки истории не должно остаться вечного индикатора.
      if (mounted && revision == _dialogRevision && _loading) {
        setState(() {
          _loading = false;
          _error = humanizeError(e);
        });
      }
    } finally {
      _silentRefreshing = false;
      _flushUpdates();
    }
  }

  Future<void> _load() async {
    if (_opening || _writing) return;
    final revision = ++_dialogRevision;
    _opening = true;
    setState(() {
      _loading = _dialog == null;
      _error = null;
    });
    try {
      final det = await widget.ref
          .read(whatsappBroadcastServiceProvider)
          .getDialogDetail(
            widget.conversationId,
            previousDialog: _dialog,
          );
      if (!mounted || revision != _dialogRevision) return;
      setState(() => _showDialogData(det));
      widget.onChanged?.call();
    } catch (e) {
      if (!mounted || revision != _dialogRevision) return;
      setState(() {
        if (!isNetworkError(e)) _dialog = null;
        _error = humanizeError(e);
        _loading = false;
      });
    } finally {
      _opening = false;
      _flushUpdates();
    }
  }

  Future<void> _restoreReplyDraft() async {
    final owner = ref.read(whatsappDraftsProvider);
    if (owner == null) return;
    final revision = _replyRevision;
    try {
      final draft = await owner.read(dialogId: widget.conversationId);
      if (mounted &&
          ref.read(whatsappDraftsProvider) == owner &&
          !_sending &&
          _replyRevision == revision &&
          draft != null &&
          _replyCtrl.text.isEmpty) {
        _replyCtrl.text = draft.message;
      }
    } catch (_) {
      if (mounted && _replyRevision == revision) {
        _showReplyNotice('Не удалось открыть черновик ответа');
      }
    }
  }

  void _showReplyNotice(String notice, {bool failed = true}) {
    setState(() {
      _replyNotice = notice;
      _replyFailed = failed;
    });
  }

  Future<void> _saveReplyDraft() async {
    final owner = ref.read(whatsappDraftsProvider);
    if (owner == null || !widget.canCreate || _sending) return;
    final revision = _replyRevision;
    try {
      await owner.save(_replyCtrl.text, dialogId: widget.conversationId);
      if (mounted && revision == _replyRevision) {
        _showReplyNotice('Ответ сохранён на устройстве без отправки', failed: false);
      }
    } catch (_) {
      if (mounted && revision == _replyRevision) {
        _showReplyNotice('Проверьте текст ответа и свободное место на устройстве');
      }
    }
  }

  Future<void> _sendReply() async {
    final draft = _replyCtrl.text;
    final text = draft.trim();
    if (text.isEmpty || _writing || !widget.canCreate) return;
    if (ref.read(isOfflineProvider)) {
      if (ref.read(whatsappDraftsProvider) == null) {
        _showReplyNotice('Нет связи. Текст остался в поле ввода.');
        return;
      }
      return _saveReplyDraft();
    }
    if (text.runes.length > 4000) {
      _showReplyNotice('Сократите ответ до 4000 символов.');
      return;
    }
    final reading = _scrollCtrl.readRevision;
    final revision = ++_replyRevision;
    ++_dialogRevision;
    if (_opening || _silentRefreshing) _pendingUpdate = true;
    setState(() {
      _replyNotice = null;
      _sending = true;
    });
    try {
      final updated = await widget.ref
          .read(whatsappBroadcastServiceProvider)
          .replyDialog(widget.conversationId, text);
      if (!mounted) return;
      final owner = ref.read(whatsappDraftsProvider);
      if (owner != null) {
        unawaited(owner.removeSent(text, dialogId: widget.conversationId).catchError((Object _) {}));
      }
      if (_replyRevision == revision && _replyCtrl.text == draft) {
        _replyCtrl.clear();
      }
      setState(() {
        _showDialogData(updated);
        _sending = false;
      });
      widget.onChanged?.call();
      _scrollCtrl.revealReply(reading);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _replyNotice = 'Не удалось отправить ответ: ${humanizeError(e)}';
        _replyFailed = true;
      });
    } finally {
      _flushUpdates();
    }
  }

  Future<void> _toggleBotPaused() async {
    final d = _dialog;
    if (d == null || _writing) return;
    ++_dialogRevision;
    if (_opening || _silentRefreshing) _pendingUpdate = true;
    setState(() => _busyAction = true);
    try {
      final updated = await widget.ref
          .read(whatsappBroadcastServiceProvider)
          .updateDialogState(
            widget.conversationId,
            previousDialog: d,
            botPaused: !d.botPaused,
            ifUnmodifiedSince: d.updatedAt,
          );
      if (!mounted) return;
      setState(() {
        _showDialogData(updated);
        _busyAction = false;
      });
      widget.onChanged?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyAction = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ошибка: ${humanizeError(e)}'),
          backgroundColor: AppTheme.red(context),
        ),
      );
    } finally {
      _flushUpdates();
    }
  }

  Future<void> _closeDialog() async {
    if (_writing) return;
    ++_dialogRevision;
    if (_opening || _silentRefreshing) _pendingUpdate = true;
    setState(() => _busyAction = true);
    try {
      final updated = await widget.ref
          .read(whatsappBroadcastServiceProvider)
          .updateDialogState(
            widget.conversationId,
            previousDialog: _dialog,
            state: 'closed',
            ifUnmodifiedSince: _dialog?.updatedAt,
          );
      if (!mounted) return;
      setState(() {
        _showDialogData(updated);
        _busyAction = false;
      });
      widget.onChanged?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyAction = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ошибка: ${humanizeError(e)}'),
          backgroundColor: AppTheme.red(context),
        ),
      );
    } finally {
      _flushUpdates();
    }
  }

  Future<void> _applyOwnerPhone() async {
    final d = _dialog;
    if (d == null || !d.hasPendingOwnerPhone || _writing) return;
    ++_dialogRevision;
    if (_opening || _silentRefreshing) _pendingUpdate = true;
    setState(() => _busyAction = true);
    try {
      final res = await widget.ref
          .read(whatsappBroadcastServiceProvider)
          .applyOwnerPhone(widget.conversationId);
      if (!mounted) return;
      final convJson = res['conversation'];
      setState(() {
        if (convJson is Map) {
          _showDialogData(WhatsappDialogItem.fromJson(
            Map<String, dynamic>.from(convJson),
          ));
        }
        _busyAction = false;
      });
      widget.onChanged?.call();
      final newDisp =
          res['new_phone_display']?.toString() ?? d.extractedOwnerPhone ?? '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Номер собственника $newDisp подставлен в Л/С'),
          backgroundColor: _kDialogWaDarkGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyAction = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ошибка подстановки номера: ${humanizeError(e)}'),
          backgroundColor: AppTheme.red(context),
        ),
      );
    } finally {
      _flushUpdates();
    }
  }

  Future<void> _revertOwnerPhone() async {
    final d = _dialog;
    if (d == null || !d.ownerPhoneApplied || _writing) return;
    ++_dialogRevision;
    if (_opening || _silentRefreshing) _pendingUpdate = true;
    setState(() => _busyAction = true);
    try {
      final res = await widget.ref
          .read(whatsappBroadcastServiceProvider)
          .revertOwnerPhone(widget.conversationId);
      if (!mounted) return;
      final convJson = res['conversation'];
      setState(() {
        if (convJson is Map) {
          _showDialogData(WhatsappDialogItem.fromJson(
            Map<String, dynamic>.from(convJson),
          ));
        }
        _busyAction = false;
      });
      widget.onChanged?.call();
      final restored = res['restored_phone_display']?.toString() ?? '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Замена номера отменена (возвращён: $restored)'),
          backgroundColor: AppTheme.orange(context),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyAction = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ошибка отката номера: ${humanizeError(e)}'),
          backgroundColor: AppTheme.red(context),
        ),
      );
    } finally {
      _flushUpdates();
    }
  }

  static const Map<String, String> _collectedFieldLabels = <String, String>{
    'full_name': 'ФИО',
    'last_name': 'Фамилия',
    'first_name': 'Имя',
    'middle_name': 'Отчество',
    'birth_date': 'Дата рождения',
    'birth_place': 'Место рождения',
    'registration_address': 'Прописка',
    'passport_series': 'Серия паспорта',
    'passport_number': 'Номер паспорта',
    'passport_issued_by': 'Кем выдан',
    'passport_issue_date': 'Дата выдачи',
    'passport_department_code': 'Код подр.',
    'snils': 'СНИЛС',
    'inn': 'ИНН',
    'cadastral_number': 'Кадастровый №',
    'egrn_number': 'ЕГРН',
  };

  String _formatTime(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(dt.day)}.${two(dt.month)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mq = MediaQuery.of(context);
    final d = _dialog;
    final offline = ref.watch(isOfflineProvider);
    final canDraft = widget.canCreate && ref.watch(whatsappDraftsProvider) != null;
    final keyboardOpen = mq.viewInsets.bottom > 0;
    final availableH = (mq.size.height - mq.viewInsets.bottom - mq.padding.top)
        .clamp(160.0, 1200.0);
    final maxH = availableH < 460
        ? availableH * 0.96
        : (availableH * 0.90).clamp(360.0, 760.0);
    final textScale = (mq.textScaler.scale(14) / 14).clamp(1.0, 2.0);
    final tightVertical = availableH < 480 || (keyboardOpen && availableH < 580);
    final scrollExtras = tightVertical ||
        availableH < 640 ||
        keyboardOpen ||
        (textScale > 1.15 && availableH < 780);
    final subtitleText = [
      if (d?.accountNumber != null && d!.accountNumber!.isNotEmpty)
        'Л/С ${d.accountNumber}',
      if (d?.address != null && d!.address!.isNotEmpty) d.address!,
      if (d?.phoneDisplay != null) d!.phoneDisplay!,
    ].join(' · ');

    final darkActionBlue = const Color(0xFF7CC4FF);
    final darkActionGreen = const Color(0xFF4ADE80);
    final lightActionGreen = const Color(0xFF0B6B60);

    Widget buildHeaderExtras(double sheetWidth) {
      final stackBannerAction = sheetWidth < 460 || textScale > 1.15;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Подсказка статуса авто-закрытого диалога ──
          if (d != null && d.state == 'closed')
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withAlpha(isDark ? 95 : 130),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(
                  children: [
                    Icon(
                      d.botPaused
                          ? Icons.lock_outline_rounded
                          : Icons.mark_chat_read_rounded,
                      size: 16,
                      color: d.botPaused
                          ? cs.onSurface.withAlpha(isDark ? 200 : 170)
                          : (isDark ? darkActionGreen : lightActionGreen),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        d.botPaused
                            ? 'Диалог закрыт. Бот на паузе.'
                            : 'Диалог закрыт. Новое сообщение жильца вернёт его в активные диалоги.',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurface.withAlpha(isDark ? 210 : 185),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // ── Быстрые действия оператора ──
          if (d != null && widget.canCreate)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ActionChip(
                      avatar: Icon(
                        d.botPaused
                            ? Icons.play_arrow_rounded
                            : Icons.pause_rounded,
                        size: 17,
                        color: d.botPaused
                            ? (isDark ? darkActionGreen : lightActionGreen)
                            : AppTheme.orange(context),
                      ),
                      label: Text(
                        d.botPaused ? 'Вернуть боту' : 'Пауза бота',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onPressed: _writing ? null : _toggleBotPaused,
                    ),
                    if (d.state != 'closed')
                      ActionChip(
                        avatar: Icon(
                          Icons.check_circle_outline_rounded,
                          size: 17,
                          color: isDark
                              ? darkActionBlue
                              : AppTheme.accent(context),
                        ),
                        label: const Text(
                          'Закрыть диалог',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onPressed: _writing ? null : _closeDialog,
                      ),
                    if (d.ownerPhoneApplied && d.accountId != null)
                      ActionChip(
                        key: const Key('wa_revert_owner_phone_btn'),
                        avatar: Icon(
                          Icons.undo_rounded,
                          size: 17,
                          color: AppTheme.orange(context),
                        ),
                        label: Text(
                          d.previousAccountPhoneDisplay != null &&
                                  d.previousAccountPhoneDisplay!.isNotEmpty
                              ? 'Откатить к ${d.previousAccountPhoneDisplay}'
                              : 'Откатить замену номера',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onPressed: _writing ? null : _revertOwnerPhone,
                      ),
                  ],
                ),
              ),
            ),

          // ── Баннер автоматически собранных данных досье ──
          if (d != null && d.collectedFields.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Container(
                key: const Key('wa_collected_dossier_banner'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: _kDialogWaGreen.withAlpha(22),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _kDialogWaGreen.withAlpha(110),
                    width: 0.9,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.badge_rounded,
                              color: isDark ? darkActionGreen : lightActionGreen,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            const Flexible(
                              child: Text(
                                'Автозаполнено ботом в досье',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (d.accountId != null)
                          TextButton.icon(
                            key: const Key('wa_open_dossier_btn'),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ResidentDossierScreen(
                                  accountId: d.accountId!,
                                  accountTitle: d.accountNumber != null
                                      ? 'Л/С ${d.accountNumber}'
                                      : d.contactName,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.open_in_new_rounded, size: 16),
                            label: const Text(
                              'Открыть досье',
                              style: TextStyle(fontSize: 12),
                            ),
                            style: TextButton.styleFrom(
                              foregroundColor: isDark ? darkActionBlue : null,
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final entry in d.collectedFields.entries)
                          if (!const {'last_name', 'first_name', 'middle_name'}
                              .contains(entry.key))
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: cs.surface.withAlpha(185),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${_collectedFieldLabels[entry.key] ?? entry.key}: ${entry.value}',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

          // ── Баннер извлечённого номера собственника ──
          if (d != null && d.hasPendingOwnerPhone)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.orange(context).withAlpha(24),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppTheme.orange(context).withAlpha(110),
                    width: 0.9,
                  ),
                ),
                child: Builder(
                  builder: (context) {
                    final ownerInfo = Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(
                            Icons.contact_phone_rounded,
                            color: AppTheme.orange(context),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Номер собственника: ${d.extractedOwnerPhoneDisplay ?? d.extractedOwnerPhone}',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                ),
                              ),
                              if (d.extractedOwnerNote != null &&
                                  d.extractedOwnerNote!.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  d.extractedOwnerNote!,
                                  maxLines: stackBannerAction ? 3 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.35,
                                    color: cs.onSurface.withAlpha(
                                      isDark ? 210 : 185,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    );

                    final applyBtn = widget.canCreate && d.accountId != null
                        ? FilledButton(
                            key: const Key('wa_apply_owner_phone_btn'),
                            onPressed: _writing ? null : _applyOwnerPhone,
                            style: FilledButton.styleFrom(
                              backgroundColor: _kDialogWaDarkGreen,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              tapTargetSize: MaterialTapTargetSize.padded,
                            ),
                            child: const Text(
                              'Подставить в Л/С',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        : null;

                    if (stackBannerAction) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ownerInfo,
                          if (applyBtn != null) ...[
                            const SizedBox(height: 10),
                            applyBtn,
                          ],
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: ownerInfo),
                        if (applyBtn != null) ...[
                          const SizedBox(width: 12),
                          applyBtn,
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
        ],
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: LayoutBuilder(
          builder: (context, sheetConstraints) {
            final sheetWidth = sheetConstraints.maxWidth.isFinite
                ? sheetConstraints.maxWidth
                : mq.size.width;
            final narrowHeader = sheetWidth < 420 && !tightVertical;
            final headerExtras = buildHeaderExtras(sheetWidth);
            final hasExtras = d != null &&
                (d.state == 'closed' ||
                    widget.canCreate ||
                    d.collectedFields.isNotEmpty ||
                    d.hasPendingOwnerPhone);

            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF141923) : cs.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                border: Border.all(
                  color: cs.onSurface.withAlpha(isDark ? 30 : 18),
                  width: 0.8,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Drag handle
                  Padding(
                    padding: EdgeInsets.only(
                      top: tightVertical ? 6 : 10,
                      bottom: tightVertical ? 2 : 4,
                    ),
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: cs.onSurface.withAlpha(isDark ? 95 : 65),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  // ── Закреплённая шапка диалога ──
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      tightVertical ? 2 : 4,
                      8,
                      narrowHeader ? 2 : (tightVertical ? 4 : 8),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: tightVertical ? 34 : 38,
                          height: tightVertical ? 34 : 38,
                          decoration: BoxDecoration(
                            color: (d?.needsOperator == true
                                    ? AppTheme.orange(context)
                                    : _kDialogWaGreen)
                                .withAlpha(28),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            d?.needsOperator == true
                                ? Icons.support_agent_rounded
                                : Icons.smart_toy_rounded,
                            color: d?.needsOperator == true
                                ? AppTheme.orange(context)
                                : _kDialogWaGreen,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                d?.contactName?.isNotEmpty == true
                                    ? d!.contactName!
                                    : (d?.phoneDisplay ?? d?.phone ?? 'Диалог'),
                                maxLines: tightVertical ? 1 : 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (!narrowHeader && subtitleText.isNotEmpty)
                                Text(
                                  subtitleText,
                                  maxLines: tightVertical ? 1 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurface.withAlpha(
                                      isDark ? 200 : 175,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: _writing ? null : _load,
                          tooltip: 'Обновить',
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          icon: Icon(
                            Icons.refresh_rounded,
                            size: 20,
                            color: cs.onSurface.withAlpha(isDark ? 225 : 200),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          tooltip: 'Закрыть окно',
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 22,
                            color: cs.onSurface.withAlpha(isDark ? 225 : 200),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (narrowHeader && subtitleText.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          subtitleText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.3,
                            color: cs.onSurface.withAlpha(isDark ? 200 : 175),
                          ),
                        ),
                      ),
                    ),

                  if (!scrollExtras && hasExtras) headerExtras,

                  Divider(height: 1, color: cs.onSurface.withAlpha(22)),

                  // ── Лента сообщений ──
                  Flexible(
                    child: CustomScrollView(
                      controller: _scrollCtrl,
                      physics: const ChatScrollPhysics(followDistance: 120),
                      slivers: [
                        if (scrollExtras && hasExtras)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: headerExtras,
                            ),
                          ),
                        if (_loading)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.all(tightVertical ? 24 : 32),
                              child: const Center(
                                child: CircularProgressIndicator(),
                              ),
                            ),
                          )
                        else if (_error != null && d == null)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.all(tightVertical ? 20 : 24),
                              child: Center(
                                child: Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AppTheme.red(context),
                                  ),
                                ),
                              ),
                            ),
                          )
                        else if (d == null || d.messages.isEmpty)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.all(tightVertical ? 24 : 32),
                              child: Center(
                                child: Text(
                                  'Сообщений пока нет',
                                  style: TextStyle(
                                    color: cs.onSurface.withAlpha(
                                      isDark ? 180 : 155,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (d != null && d.messages.isNotEmpty)
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              14,
                              tightVertical ? 10 : 12,
                              14,
                              tightVertical ? 10 : 12,
                            ),
                            sliver: SliverList.builder(
                              itemCount: d.messages.length,
                              itemBuilder: (_, idx) => ChatMessageEntrance(
                                key: ValueKey(d.messages[idx].id),
                                animate: _arrival.take(d.messages[idx].id, _scrollCtrl),
                                child: _buildBubble(
                                  context,
                                  d.messages[idx],
                                  isDark,
                                  sheetWidth,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  if (!widget.canCreate && d != null)
                    WhatsappChatNotice(message: _error, color: AppTheme.red(context)),

                  // ── Закреплённое поле ручного ответа оператора ──
                  if (widget.canCreate) ...[
                    Divider(height: 1, color: cs.onSurface.withAlpha(22)),
                    if (_replySource(d) case final source?)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: isDark
                              ? Theme(
                                  data: Theme.of(context).copyWith(
                                    textButtonTheme: TextButtonThemeData(
                                      style: ButtonStyle(
                                        foregroundColor:
                                            WidgetStateProperty.resolveWith(
                                          (states) => states.contains(
                                                  WidgetState.disabled)
                                              ? cs.onSurface.withAlpha(97)
                                              : darkActionBlue,
                                        ),
                                      ),
                                    ),
                                  ),
                                  child: IncidentAiReplyButton.whatsapp(
                                    source: source,
                                    controller: _replyCtrl,
                                    enabled: !_writing && _error == null,
                                  ),
                                )
                              : IncidentAiReplyButton.whatsapp(
                                  source: source,
                                  controller: _replyCtrl,
                                  enabled: !_writing && _error == null,
                                ),
                        ),
                      ),
                    WhatsappChatNotice(
                      message: _replyNotice ?? (d == null ? null : _error),
                      color: _replyNotice != null && !_replyFailed
                          ? AppTheme.green(context)
                          : AppTheme.red(context),
                    ),
                    SafeArea(
                      top: false,
                      child: Padding(
                        // Не меняем отступы и число строк подсказки на полпути
                        // клавиатуры. Нижний край следует только за viewInsets.
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                        child: TextFieldTapRegion(
                          groupId: _composerFocus,
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: const Key('wa_dialog_reply_input'),
                                  controller: _replyCtrl,
                                  groupId: _composerFocus,
                                  focusNode: _composerFocus,
                                  onTapUpOutside: (_) => _composerFocus.unfocus(),
                                  minLines: 1,
                                  maxLines: mq.size.height < 640 ? 2 : 4,
                                  textInputAction: TextInputAction.send,
                                  // Иначе iOS снимает фокус до вызова onSubmitted.
                                  onEditingComplete: _replyCtrl.clearComposing,
                                  onChanged: (_) {
                                    _replyRevision++;
                                    if (_replyNotice != null) {
                                      setState(() => _replyNotice = null);
                                    }
                                  },
                                  onSubmitted: (_) => _sendReply(),
                                  decoration: InputDecoration(
                                    hintText:
                                        'Написать абоненту от имени оператора...',
                                    hintMaxLines: mq.size.height < 640 ? 1 : 2,
                                    isDense: true,
                                    filled: true,
                                    fillColor: cs.surfaceContainerHighest
                                        .withAlpha(isDark ? 95 : 130),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(18),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (canDraft)
                                IconButton(
                                  key: const Key('wa_reply_draft_btn'),
                                  tooltip: 'Сохранить черновик ответа',
                                  constraints: const BoxConstraints(
                                    minWidth: 44,
                                    minHeight: 44,
                                  ),
                                  onPressed: _sending ? null : _saveReplyDraft,
                                  icon: const Icon(Icons.save_outlined),
                                ),
                              if (!offline)
                                FilledButton(
                                  key: const Key('wa_dialog_reply_send_btn'),
                                  onPressed: _writing ? null : _sendReply,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _kDialogWaDarkGreen,
                                    foregroundColor: Colors.white,
                                    shape: const CircleBorder(),
                                    minimumSize: const Size(44, 44),
                                    padding: const EdgeInsets.all(12),
                                  ),
                                  child: _sending
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(Icons.send_rounded, size: 18),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _copyMessage(String text) async {
    if (text.trim().isEmpty) return;
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Сообщение скопировано'),
            duration: Duration(milliseconds: 1500),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Не удалось скопировать текст'),
          backgroundColor: AppTheme.red(context),
        ),
      );
    }
  }

  Widget _buildBubble(
    BuildContext context,
    WhatsappDialogMessage m,
    bool isDark,
    double sheetWidth,
  ) {
    final cs = Theme.of(context).colorScheme;
    final incoming = m.isIncoming;
    final preparing = !incoming && m.senderType == 'bot' &&
        m.deliveryStatus == 'queued' &&
        (m.intent == 'pulse_pending' || m.intent == 'pulse_generating');
    final roleLabel = switch (m.senderType) {
      'resident' => 'Жилец',
      'bot' when preparing || m.intent == 'pulse_reply' => 'Pulse AI',
      'bot' when m.intent == 'local_help' => 'Бот · справка',
      'bot' when m.intent == 'local_clarify' => 'Бот · уточнение',
      'bot' => 'Бот',
      'campaign' => 'Рассылка',
      'operator' => 'Оператор',
      _ => m.senderType,
    };
    final bgColor = incoming
        ? cs.surfaceContainerHighest.withAlpha(isDark ? 120 : 170)
        : (m.senderType == 'operator'
            ? AppTheme.accent(context).withAlpha(isDark ? 55 : 28)
            : _kDialogWaGreen.withAlpha(isDark ? 45 : 30));
    final borderColor = incoming
        ? cs.onSurface.withAlpha(isDark ? 42 : 26)
        : (m.senderType == 'operator'
            ? AppTheme.accent(context).withAlpha(isDark ? 115 : 90)
            : _kDialogWaGreen.withAlpha(isDark ? 105 : 85));

    final statusIcon = incoming
        ? null
        : switch (m.deliveryStatus) {
            'sent' => Icons.done_all_rounded,
            'failed' => Icons.error_outline_rounded,
            'superseded' => Icons.cancel_outlined,
            _ => Icons.schedule_rounded,
          };

    final metaColor = cs.onSurface.withAlpha(isDark ? 208 : 185);
    final roleColor = incoming
        ? cs.onSurface.withAlpha(isDark ? 228 : 200)
        : (m.senderType == 'operator'
            ? (isDark ? const Color(0xFF7CC4FF) : AppTheme.accent(context))
            : (isDark ? const Color(0xFF4ADE80) : const Color(0xFF0B6B60)));
    final statusColor = m.deliveryStatus == 'failed'
        ? AppTheme.red(context)
        : (m.deliveryStatus == 'sent'
            ? (isDark
                ? const Color(0xFF93C5FD)
                : (m.senderType == 'operator'
                    ? AppTheme.accent(context)
                    : const Color(0xFF0B6B60)))
            : metaColor);
    final caption = whatsappAudioCaption(m.text, m.audio, incoming: incoming);
    final showCopy = !preparing && caption.text.trim().isNotEmpty;
    final bubbleMaxWidth = ((sheetWidth - 28) * (sheetWidth < 460 ? 0.90 : 0.78))
        .clamp(200.0, 480.0);

    return Align(
      alignment: incoming ? Alignment.centerLeft : Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: bubbleMaxWidth),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: EdgeInsets.fromLTRB(
            12,
            showCopy ? 2 : 8,
            showCopy ? 4 : 12,
            10,
          ),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(14),
              topRight: const Radius.circular(14),
              bottomLeft: Radius.circular(incoming ? 4 : 14),
              bottomRight: Radius.circular(incoming ? 14 : 4),
            ),
            border: Border.all(color: borderColor, width: 0.7),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: showCopy ? 4 : 0,
                        bottom: showCopy ? 2 : 0,
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            roleLabel,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: roleColor,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _formatTime(m.createdAt),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: metaColor,
                                ),
                              ),
                              if (statusIcon != null) ...[
                                const SizedBox(width: 4),
                                Tooltip(
                                  message: switch (m.deliveryStatus) {
                                    'sent' => 'Отправлено',
                                    'failed' => 'Ошибка отправки',
                                    'superseded' => 'Отправка отменена',
                                    'queued' when preparing =>
                                      'Ещё не отправлено',
                                    'sending' => 'Отправляется...',
                                    _ => 'В очереди на отправку',
                                  },
                                  child: Icon(
                                    statusIcon,
                                    size: 15,
                                    color: statusColor,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (showCopy) ...[
                    const SizedBox(width: 2),
                    IconButton(
                      key: Key('wa_msg_copy_btn_${m.id}'),
                      tooltip: 'Копировать сообщение',
                      onPressed: () => _copyMessage(caption.text),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.padded,
                      ),
                      icon: Icon(
                        Icons.copy_rounded,
                        size: 16,
                        color: metaColor,
                      ),
                    ),
                  ],
                ],
              ),
              Padding(
                padding: EdgeInsets.only(
                  top: showCopy ? 0 : 4,
                  right: showCopy ? 8 : 0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (preparing)
                      Text(
                        m.intent == 'pulse_generating'
                            ? 'Ответ готовится. Текст ещё может измениться.'
                            : 'В очереди на подготовку. Ответ ещё не отправлен.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurfaceVariant,
                        ),
                      )
                    else if (caption.showAudio)
                      WhatsappAudioControl(
                        key: ValueKey(m.id),
                        owner: _audioOwner,
                        group: false,
                        chatId: widget.conversationId,
                        messageId: m.id,
                        audio: m.audio,
                      ),
                    if (!preparing && caption.text.isNotEmpty)
                      SelectableText(
                        caption.text,
                        onTap: kIsWeb ? () => FocusScope.of(context).unfocus() : null,
                        style: const TextStyle(fontSize: 13.5, height: 1.38),
                      ),
                    if (m.errorMessage != null &&
                        m.errorMessage!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        m.errorMessage!,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.red(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
