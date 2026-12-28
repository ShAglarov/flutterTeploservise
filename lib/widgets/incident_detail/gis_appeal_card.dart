import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/incident_models.dart';
import '../../models/permission_key.dart';
import '../../providers/connectivity_provider.dart';
import '../../providers/offline_edit_permission.dart';
import '../../repositories/sync_repository.dart';
import '../../utils/offline_write.dart';
import '../../screens/gis_executors_screen.dart';
import '../../services/gis_executor_service.dart';
import '../../services/incident_service.dart';
import '../../services/permission_service.dart';
import '../../services/realtime_event_bus.dart';
import '../../utils/app_theme.dart';
import '../../utils/gis_appeal_time.dart';
import '../incident_ai_reply.dart';
import '../incident_text_editor.dart';
import '../ios_ui.dart';
import '../live_conflict_guard.dart';
import 'gis_pretrial_panel.dart';
import 'gis_pretrial_confirmation.dart';

/// Обращение ГИС ЖКХ и ответ оператора.
///
/// Показывается ТОЛЬКО у инцидентов, загруженных из выгрузки обращений
/// (`incident.isGisAppeal`). У инцидента, созданного в приложении,
/// карточки нет вовсе: поля портала там пустые, и показывать их значило
/// бы превращать обычный инцидент в заполнение реквизитов ГИС.
///
/// Ответ, написанный здесь, уезжает в портал через
/// «Настройки → ГИС ЖКХ → Ответы на обращения».
class GisAppealCard extends ConsumerStatefulWidget {
  final IncidentResponse incident;
  final Key? originalTextKey;
  final Key? answerKey;
  final bool showRegistration;

  const GisAppealCard({
    super.key,
    required this.incident,
    this.originalTextKey,
    this.answerKey,
    this.showRegistration = true,
  });

  @override
  ConsumerState<GisAppealCard> createState() => _GisAppealCardState();
}

class _GisAppealCardState extends ConsumerState<GisAppealCard> {
  late TextEditingController _answer;
  final FocusNode _answerFocusNode = FocusNode();
  late TextEditingController _execName;
  late TextEditingController _execGuid;
  late bool _markDone;
  late bool _autoSend;
  // Вставка черновика не меняет параметры исполнения и выгрузки.
  List<String>? _draftWarnings;
  late IncidentResponse _saved;
  late GisPretrialDraft _notice;
  bool _saving = false;
  bool _dirty = false;
  String? _answerError;
  bool _suppressDirty = false;
  late LiveConflictController _conflictCtrl;

  void _initConflictController() {
    _conflictCtrl = LiveConflictController(
      entityType: 'incident',
      entityId: widget.incident.id,
      initialVersion: widget.incident.updatedAt,
      readCurrentValues: () => {
        'gis_answer_text': _answer.text.trim(),
        'gis_answer_executor_name': _execName.text.trim(),
        'gis_answer_executor_guid': _execGuid.text.trim(),
        'gis_answer_mark_done': _markDone,
        'gis_answer_auto_send': _autoSend,
        ..._notice.fields,
        'account_id': _saved.accountId,
      },
      onCleanPatch: _applyCleanFields,
      onAcceptServerData: _applyAllServerData,
    )..attach(ref.read(realtimeEventBusProvider), ref: ref);
  }

  void _applyCleanFields(Map<String, dynamic> data) {
    if (!mounted) return;
    _suppressDirty = true;
    try {
      setState(() {
        if (data.keys.any(_notice.fields.containsKey) ||
            data.containsKey('account_id')) {
          _notice = _notice.patch(data, remote: true);
        }
        if (data.containsKey('gis_answer_text')) {
          _answer.text = (data['gis_answer_text'] ?? '').toString();
        }
        if (data.containsKey('gis_answer_executor_name')) {
          _execName.text = (data['gis_answer_executor_name'] ?? '').toString();
        }
        if (data.containsKey('gis_answer_executor_guid')) {
          _execGuid.text = (data['gis_answer_executor_guid'] ?? '').toString();
        }
        if (data['gis_answer_mark_done'] is bool) {
          _markDone = data['gis_answer_mark_done'] as bool;
        }
        if (data['gis_answer_auto_send'] is bool) {
          _autoSend = data['gis_answer_auto_send'] as bool;
        }
        _dirty = _conflictCtrl.isDirty || _notice.regenerate;
      });
    } finally {
      _suppressDirty = false;
    }
  }

  void _changeNotice(GisPretrialDraft next) {
    final old = _notice.fields;
    for (final field in next.fields.entries) {
      if (old[field.key] != field.value) _conflictCtrl.markDirty(field.key);
    }
    setState(() {
      _notice = next;
      _dirty = _dirty || _conflictCtrl.isDirty || next.regenerate;
    });
  }

  void _applyAllServerData(Map<String, dynamic> data) {
    if (!mounted) return;
    _applyCleanFields(data);
    setState(() {
      if (data.containsKey('gis_answer_text')) _draftWarnings = null;
      _dirty = false;
      _answerError = null;
    });
  }

  // Событие изменения ответа может прийти до обновления всей карточки.
  String _savedText(String key, String? original) {
    final remote = _conflictCtrl.lastServerData;
    return (remote.containsKey(key) ? remote[key] : original)?.toString() ?? '';
  }

  String get _previousAnswer => _savedText('gis_answer_text', _saved.gisAnswerText);
  bool get _changedSettings =>
      _conflictCtrl.dirtyFields.any((field) => field != 'gis_answer_text');

  void _insertDraft(List<String> warnings) {
    setState(() => _draftWarnings = warnings);
  }

  void _trackAnswerField(String key, bool changed) {
    if (_suppressDirty) return;
    if (changed) {
      _conflictCtrl.markDirty(key);
    } else {
      _conflictCtrl.markClean(key);
    }
    setState(() {
      _answerError = null;
      _dirty = _conflictCtrl.isDirty || _notice.regenerate;
    });
  }

  @override
  void initState() {
    super.initState();
    _saved = widget.incident;
    _notice = GisPretrialDraft.fromIncident(_saved);
    _answer = TextEditingController(text: widget.incident.gisAnswerText ?? '');
    _execName = TextEditingController(
      text: widget.incident.gisAnswerExecutorName ?? '',
    );
    _execGuid = TextEditingController(
      text: widget.incident.gisAnswerExecutorGuid ?? '',
    );
    _markDone = widget.incident.gisAnswerMarkDone ?? true;
    _autoSend = widget.incident.gisAnswerAutoSend ?? true;
    _initConflictController();

    _execName.addListener(() {
      _trackAnswerField('gis_answer_executor_name',
          _execName.text != _savedText('gis_answer_executor_name', _saved.gisAnswerExecutorName));
    });
    _execGuid.addListener(() {
      _trackAnswerField('gis_answer_executor_guid',
          _execGuid.text != _savedText('gis_answer_executor_guid', _saved.gisAnswerExecutorGuid));
    });
    var previousAnswer = _answer.text;
    _answer.addListener(() {
      // Перемещение курсора и выделение не изменяют черновик.
      if (previousAnswer == _answer.text) return;
      previousAnswer = _answer.text;
      _trackAnswerField('gis_answer_text', _answer.text != _previousAnswer);
    });
  }

  @override
  void didUpdateWidget(covariant GisAppealCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldInc = oldWidget.incident;
    final nextInc = widget.incident;

    if (oldInc.id != nextInc.id) {
      _conflictCtrl.dispose();
      _saved = nextInc;
      _notice = GisPretrialDraft.fromIncident(nextInc);
      _draftWarnings = null;
      _saving = false;
      _answerError = null;
      _suppressDirty = true;
      _answer.text = nextInc.gisAnswerText ?? '';
      _execName.text = nextInc.gisAnswerExecutorName ?? '';
      _execGuid.text = nextInc.gisAnswerExecutorGuid ?? '';
      _markDone = nextInc.gisAnswerMarkDone ?? true;
      _autoSend = nextInc.gisAnswerAutoSend ?? true;
      _dirty = false;
      _suppressDirty = false;
      _initConflictController();
      return;
    }

    final serverChanged =
        oldInc.localPendingAck != nextInc.localPendingAck ||
        oldInc.gisText != nextInc.gisText ||
        oldInc.gisAppealStatus != nextInc.gisAppealStatus ||
        oldInc.gisAppealDate != nextInc.gisAppealDate ||
        oldInc.gisDueDate != nextInc.gisDueDate ||
        oldInc.gisAnswerNotRequired != nextInc.gisAnswerNotRequired ||
        oldInc.gisAnswerText != nextInc.gisAnswerText ||
        oldInc.gisAnswerExecutorName != nextInc.gisAnswerExecutorName ||
        oldInc.gisAnswerExecutorGuid != nextInc.gisAnswerExecutorGuid ||
        oldInc.gisAnswerMarkDone != nextInc.gisAnswerMarkDone ||
        oldInc.gisAnswerAutoSend != nextInc.gisAnswerAutoSend ||
        oldInc.accountId != nextInc.accountId ||
        oldInc.gisAnswerPretrialEnabled != nextInc.gisAnswerPretrialEnabled ||
        oldInc.gisAnswerPretrialDeadline != nextInc.gisAnswerPretrialDeadline ||
        oldInc.gisAnswerPretrialIncludeBreakdown !=
            nextInc.gisAnswerPretrialIncludeBreakdown ||
        oldInc.gisAnswerPretrialStatus != nextInc.gisAnswerPretrialStatus ||
        oldInc.gisAnswerPretrialPdfSha256 !=
            nextInc.gisAnswerPretrialPdfSha256 ||
        oldInc.gisAnswerAt != nextInc.gisAnswerAt ||
        oldInc.updatedAt != nextInc.updatedAt;
    if (!serverChanged) return;
    final storedDate = DateTime.tryParse(_saved.updatedAt ?? '');
    final nextDate = DateTime.tryParse(nextInc.updatedAt ?? '');
    if (storedDate != null &&
        nextDate != null &&
        nextDate.isBefore(storedDate)) {
      return;
    }
    _saved = nextInc;

    _conflictCtrl.handleRemoteEvent(
      RealtimeDomainEvent(
        entityType: 'incident',
        action: RealtimeAction.update,
        rawAction: 'update',
        entityId: '${nextInc.id}',
        updatedAt: nextInc.updatedAt,
        entityData: {
          'gis_answer_text': nextInc.gisAnswerText ?? '',
          'gis_answer_executor_name': nextInc.gisAnswerExecutorName ?? '',
          'gis_answer_executor_guid': nextInc.gisAnswerExecutorGuid ?? '',
          'gis_answer_mark_done': nextInc.gisAnswerMarkDone ?? true,
          'gis_answer_auto_send': nextInc.gisAnswerAutoSend ?? true,
          'account_id': nextInc.accountId,
          ...GisPretrialDraft.fromIncident(nextInc).fields,
        },
        receivedAt: DateTime.now(),
      ),
    );
  }

  @override
  void dispose() {
    _conflictCtrl.dispose();
    _answer.dispose();
    _answerFocusNode.dispose();
    _execName.dispose();
    _execGuid.dispose();
    super.dispose();
  }

  void _focusAnswerForEdit() {
    _answerFocusNode.requestFocus();
    _answer.selection = TextSelection.collapsed(offset: _answer.text.length);
  }

  bool get _canWrite =>
      !_saving && _conflictCtrl.canSave && !_conflictCtrl.hasConflict;

  Future<void> _confirmNotice(GisPretrialReview review) async {
    final inc = review.incident;
    final id = inc.gisAnswerPretrialDebtNoticeId;
    final checksum = inc.gisAnswerPretrialPdfSha256;
    final today = review.today;
    if (id == null ||
        checksum == null ||
        today == null ||
        !_canWrite ||
        _dirty) {
      return;
    }
    final delivered = inc.gisAnswerPretrialStatus == 'sent';
    final result = await showGisPretrialConfirmation(
      context,
      delivered: delivered,
      today: today,
      incident: inc,
      account: review.preview!.accountSummary!,
    );
    if (result == null || !mounted) return;
    final rights = ref.read(permissionStateProvider);
    if (!_canWrite ||
        _dirty ||
        _saved.id != inc.id ||
        _saved.updatedAt != inc.updatedAt ||
        _saved.gisAnswerPretrialPdfSha256 != checksum ||
        _saved.gisAnswerPretrialStatus != inc.gisAnswerPretrialStatus ||
        !rights.hasPermission(PermissionKey.incidentRead) ||
        !rights.hasPermission(PermissionKey.accountRead) ||
        !rights.hasPermission(PermissionKey.legalCaseUpdate) ||
        ref.read(isOfflineProvider)) {
      _toast(
        'Обновите карточку и проверьте уведомление.',
        AppTheme.red(context),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final updated = await ref
          .read(incidentServiceProvider)
          .confirmGisPretrial(
            inc.id,
            status: delivered ? 'delivered' : 'sent',
            eventDate: result.date,
            evidence: result.evidence,
            debtNoticeId: id,
            pdfSha256: checksum,
            ifUnmodifiedSince: inc.updatedAt,
          );
      if (!mounted || _saved.id != inc.id) return;
      setState(() {
        _saved = updated;
        _notice = GisPretrialDraft.fromIncident(updated);
      });
      _conflictCtrl.resetDirty(newBaseVersion: updated.updatedAt);
      _toast(
        delivered ? 'Вручение зафиксировано' : 'Отправка зафиксирована',
        AppTheme.green(context),
      );
    } catch (error) {
      if (mounted && _saved.id == inc.id) {
        review.refresh(ref);
        _handleWriteError(error, 'Не удалось сохранить подтверждение');
      }
    } finally {
      if (mounted && _saved.id == inc.id) setState(() => _saving = false);
    }
  }

  Future<void> _linkAccount(int? accountId, GisPretrialReview review) async {
    if (!_canWrite ||
        _saved.id != review.incident.id ||
        _saved.updatedAt != review.incident.updatedAt) {
      return;
    }
    final id = _saved.id;
    setState(() => _saving = true);
    try {
      final updated = await ref
          .read(incidentServiceProvider)
          .linkIncidentAccount(
            id,
            accountId,
            ifUnmodifiedSince: _conflictCtrl.baseVersion,
          );
      if (!mounted || _saved.id != id) return;
      // Счёт сохраняется отдельно. Нельзя перезаписывать ещё не отправленный
      // текст оператора при получении нового снимка с сервера.
      for (final field in _notice.fields.keys) {
        _conflictCtrl.markClean(field);
      }
      setState(() {
        _saved = updated;
        _notice = GisPretrialDraft.fromIncident(updated);
        _dirty = _conflictCtrl.isDirty;
      });
      _conflictCtrl.applySnapshot(_notice.fields, version: updated.updatedAt);
    } catch (error) {
      if (mounted && _saved.id == id) {
        _handleWriteError(error, 'Не удалось изменить привязку счёта');
      }
    } finally {
      if (mounted && _saved.id == id) setState(() => _saving = false);
    }
  }

  void _handleWriteError(Object error, String fallback) {
    if (_conflictCtrl.handleHttpConflict(error)) return;
    final data = error is DioException ? error.response?.data : null;
    _toast(
      data is Map && data['detail'] is String
          ? data['detail'] as String
          : fallback,
      AppTheme.red(context),
    );
  }

  Future<bool> _confirmLoss({required bool clear}) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(clear ? 'Очистить сохранённый ответ?' : 'Выйти из обращения?'),
        content: Text(clear
            ? 'Вместо сохранённого текста останется пустой ответ.'
            : 'Несохранённые изменения ответа будут потеряны.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(clear ? 'Отмена' : 'Продолжить правку'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.red(ctx)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(clear ? 'Очистить ответ' : 'Выйти без сохранения'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _leaveEditor() async {
    if (_saving || !_dirty || ModalRoute.of(context)?.isCurrent != true) return;
    final id = _saved.id;
    if (await _confirmLoss(clear: false) && mounted && !_saving &&
        _saved.id == id && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
    }
  }

  // A pretrial document requires the latest debt, recipient and hash from
  // the server. An ordinary reply is a local incident edit until exported.
  bool _canQueueReply(GisPretrialReview? review) =>
      !_saved.gisAnswerPretrialEnabled &&
      review?.sendSettings != true &&
      ref.read(canEditOfflineProvider);

  Future<void> _save(GisPretrialReview? review) async {
    if (!_canWrite || !_dirty || review?.canSave == false) return;
    final id = _saved.id;
    final text = _answer.text.trim();
    final clearing = text.isEmpty && _previousAnswer.trim().isNotEmpty;
    if (text.isEmpty && !clearing && !_changedSettings) return;
    if (clearing) {
      final version = _conflictCtrl.baseVersion;
      if (!await _confirmLoss(clear: true) || !mounted || !_canWrite ||
          _saved.id != id || _conflictCtrl.baseVersion != version ||
          _answer.text.trim().isNotEmpty) {
        return;
      }
    }
    final queue = _canQueueReply(review);
    if (ref.read(isOfflineProvider) && !queue) return;
    if (!ref
        .read(permissionStateProvider)
        .hasPermission(PermissionKey.incidentUpdate)) {
      _toast('Нет прав на редактирование инцидентов', AppTheme.red(context));
      return;
    }
    final withNotice = review?.sendSettings == true && _notice.enabled;
    final markDone = _saved.isGisWithdrawn ? null : _markDone;
    final autoSend = _saved.isGisWithdrawn ? null : _autoSend;
    // Только явное сохранение подтверждает текст из сессии ИИ.
    final confirmAnswer = text.isNotEmpty &&
        (_draftWarnings != null ||
            (text == _previousAnswer &&
                (_conflictCtrl.dirtyFields.contains('gis_answer_mark_done') ||
                    _conflictCtrl.dirtyFields.contains('gis_answer_auto_send'))));
    setState(() {
      _answerError = null;
      _saving = true;
    });
    try {
      final update = IncidentUpdate(
        id: id,
        gisAnswerText: text,
        gisAnswerExecutorName: _execName.text.trim(),
        gisAnswerExecutorGuid: _execGuid.text.trim(),
        gisAnswerMarkDone: markDone,
        gisAnswerAutoSend: autoSend,
        gisAnswerDraftOnly: confirmAnswer ? false : null,
        gisAnswerPretrialEnabled: review?.sendSettings == true
            ? _notice.enabled
            : null,
        gisAnswerPretrialDeadline: withNotice ? review!.deadline : null,
        gisAnswerPretrialIncludeBreakdown: withNotice
            ? _notice.breakdown
            : null,
        gisAnswerPretrialExpectedTextSha256: withNotice
            ? review!.expectedSha256
            : null,
        gisAnswerPretrialRegenerate: withNotice && review!.regenerate
            ? true
            : null,
        gisAnswerPretrialConfirmRecipient:
            withNotice && review!.checkRecipient && review.confirmed
            ? true
            : null,
      );
      if (queue) {
        final version = _conflictCtrl.baseVersion;
        await ref.read(syncRepositoryProvider).updateIncidentOffline(
          update,
          baseVersion: version,
        );
        if (!mounted || _saved.id != id) return;
        setState(() {
          _dirty = false;
          _draftWarnings = null;
        });
        _conflictCtrl.resetDirty(newBaseVersion: version);
        _toast(offlineSavedMessage, AppTheme.orange(context));
        return;
      }
      final updated = await ref.read(incidentServiceProvider).updateIncident(
        id,
        update,
        ifUnmodifiedSince: _conflictCtrl.baseVersion,
      );
      if (!mounted || _saved.id != id) return;
      final savedText = updated.gisAnswerText ?? '';
      // Даже при ответе 200 проверяем, что сервер вернул именно эту правку.
      if (updated.id != id || savedText.trim() != text) {
        setState(() {
          _answerError = 'Сохранение не подтверждено. Сервер вернул другой ответ. '
              'Ваш текст остался в форме.';
        });
        return;
      }
      bool confirmed(bool? value, bool? requested) =>
          requested == null || (value == null ? !confirmAnswer : value == requested);
      if (!confirmed(updated.gisAnswerMarkDone, markDone) ||
          !confirmed(updated.gisAnswerAutoSend, autoSend)) {
        setState(() {
          _answerError = 'Сервер не подтвердил параметры исполнения и отправки. '
              'Проверьте карточку перед выгрузкой в ГИС ЖКХ.';
        });
        return;
      }
      if (_answer.text != savedText) {
        _suppressDirty = true;
        _answer.text = savedText;
        _suppressDirty = false;
      }
      setState(() {
        _saved = updated;
        _notice = GisPretrialDraft.fromIncident(updated);
        _markDone = updated.gisAnswerMarkDone ?? _markDone;
        _autoSend = updated.gisAnswerAutoSend ?? _autoSend;
        _draftWarnings = null;
        _dirty = false;
      });
      _conflictCtrl.resetDirty(newBaseVersion: updated.updatedAt);
      final String message;
      if (savedText.trim().isEmpty) {
        message = clearing
            ? 'Ответ очищен. Текста для выгрузки нет.'
            : 'Настройки сохранены. Текста для выгрузки нет.';
      } else {
        message = !_isAnswerable(updated.gisAppealStatus)
            ? 'Ответ сохранён в приложении. Текущий статус обращения не допускает выгрузку.'
            : 'Ответ сохранён в приложении. Для выгрузки откройте «ГИС ЖКХ → Ответы на обращения».';
      }
      _toast(message, AppTheme.green(context));
    } catch (error) {
      if (mounted && _saved.id == id) {
        if (error is DioException && error.response?.statusCode == 409) {
          review?.refresh(ref);
        }
        if (_conflictCtrl.handleHttpConflict(error)) return;
        final data = error is DioException ? error.response?.data : null;
        setState(() {
          _answerError = data is Map && data['detail'] is String
              ? data['detail'] as String
              : 'Сохранение не подтверждено. Проверьте ответ перед повтором.';
        });
      }
    } finally {
      if (mounted && _saved.id == id) setState(() => _saving = false);
    }
  }

  Future<void> _copyText(String text, String label) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) _toast('$label скопирован', AppTheme.accent(context));
    } on PlatformException {
      if (mounted) {
        _toast(
          'Буфер обмена недоступен. Выделите и скопируйте текст вручную.',
          AppTheme.red(context),
        );
      }
    }
  }

  void _toast(String text, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
  }

  /// Можно ли отвечать: портал принимает ответ только у «В работе» и
  /// «Исполнено» (INT043021). Пустой статус не мешаем — он мог не
  /// приехать в выгрузке.
  bool _isAnswerable(String? status) {
    final value = (status ?? '').trim().toLowerCase();
    return value.isEmpty || value == 'в работе' || value == 'исполнено';
  }

  Color _appealStatusColor(BuildContext context, String? status) {
    final value = (status ?? '').trim().toLowerCase();
    if (value == 'исполнено' || value == 'закрыто') {
      return AppTheme.green(context);
    }
    if (value == 'в работе') {
      return AppTheme.accent(context);
    }
    if (value.contains('отказ') || value.contains('отклон')) {
      return AppTheme.red(context);
    }
    if (!_isAnswerable(status)) {
      return AppTheme.orange(context);
    }
    return AppTheme.systemTeal;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final inc = _saved;
    final exported = (inc.gisAnswerAt?.trim().isNotEmpty ?? false) && !_dirty;
    final hasStatus =
        inc.gisAppealStatus != null && inc.gisAppealStatus!.trim().isNotEmpty;
    final metadataRows = _buildMetadataRows(inc);

    return IosGlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IosSquircleIcon(
                icon: Icons.account_balance_rounded,
                color: AppTheme.systemTeal,
                size: 32,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Обращение ГИС ЖКХ',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.25,
                    color: onSurface,
                  ),
                ),
              ),
            ],
          ),
          if (hasStatus || exported || inc.gisAnswerNotRequired) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (hasStatus)
                  IosStatusPill(
                    label: inc.isGisWithdrawn ? 'Отозвано' : inc.gisAppealStatus!,
                    color: inc.isGisWithdrawn
                        ? theme.colorScheme.onSurfaceVariant
                        : _appealStatusColor(context, inc.gisAppealStatus),
                    showDot: true,
                  ),
                if (inc.gisAnswerNotRequired)
                  IosStatusPill(
                    label: 'Ответ не требуется',
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                if (exported)
                  IosStatusPill(
                    label: inc.needsGisReply
                        ? 'Выгружено ${_date(inc.gisAnswerAt)}. Проверьте отправку'
                        : 'Выгружено ${_date(inc.gisAnswerAt)}',
                    maxLines: null,
                    color: inc.needsGisReply ? AppTheme.orange(context) : AppTheme.green(context),
                    icon: inc.needsGisReply ? Icons.file_upload_outlined : Icons.check_circle_rounded,
                  ),
              ],
            ),
          ],
          if (metadataRows.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: AppTheme.subtleFill(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppTheme.glassBorder(context),
                  width: AppTheme.cardBorderWidth,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (int i = 0; i < metadataRows.length; i++) ...[
                    metadataRows[i].widget,
                    if (i < metadataRows.length - 1)
                      Divider(
                        height: 0.75,
                        thickness: 0.75,
                        color: AppTheme.glassBorder(context),
                        indent:
                            (metadataRows[i].highlighted ||
                                metadataRows[i + 1].highlighted)
                            ? 0
                            : 14,
                        endIndent:
                            (metadataRows[i].highlighted ||
                                metadataRows[i + 1].highlighted)
                            ? 0
                            : 14,
                      ),
                  ],
                ],
              ),
            ),
          ],
          if ((inc.gisText ?? '').isNotEmpty) ...[
            const SizedBox(height: 14),
            _buildAppealTextBlock(context, inc.gisText!),
          ],

          const SizedBox(height: 12),
          LiveConflictBanner(
            controller: _conflictCtrl,
            entityLabel: 'Обращение ГИС',
          ),

          // Портал принимает ответ только у обращения в статусе
          // «В работе» или «Исполнено» (INT043021). Предупреждаем
          // здесь, а не после отказа портала.
          if (inc.needsGisReply && !_isAnswerable(inc.gisAppealStatus)) ...[
            const SizedBox(height: 14),
            IosGlassCard(
              tintColor: AppTheme.orange(context),
              borderRadius: 14,
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IosSquircleIcon(
                    icon: Icons.info_outline_rounded,
                    color: AppTheme.orange(context),
                    size: 30,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Обращение в статусе «${inc.gisAppealStatus}». '
                      'Портал примет ответ только после того, как его '
                      'возьмут в работу в личном кабинете ГИС ЖКХ — '
                      'в выгрузку оно пока не попадёт.',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: onSurface.withAlpha(220),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Divider(
              height: 0.75,
              thickness: 0.75,
              color: AppTheme.glassBorder(context),
            ),
          ),
          IgnorePointer(
            key: widget.answerKey,
            ignoring: _saving,
            child: _answerBlock(theme),
          ),
        ],
      ),
    );
  }

  ({Widget widget, bool highlighted}) _metadataRow({
    required IconData icon,
    Color? iconColor,
    required String label,
    required String value,
    Color? highlightColor,
    Color? highlightValueColor,
  }) {
    final widget = LayoutBuilder(
      builder: (context, constraints) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final colors = theme.colorScheme;
        final scale = MediaQuery.textScalerOf(context).scale(14.5) / 14.5;
        final wide = constraints.maxWidth >= 550 * scale;

        if (highlightColor != null) {
          final bg = highlightColor.withAlpha(isDark ? 26 : 16);
          final valueColor = highlightValueColor ?? colors.onSurface;
          return Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: bg,
              border: Border(
                left: BorderSide(color: highlightColor, width: 3),
              ),
            ),
            padding: wide
                ? const EdgeInsets.fromLTRB(13, 12, 16, 12)
                : const EdgeInsets.fromLTRB(9, 10, 12, 10),
            child: wide
                ? Row(
                    children: [
                      Icon(icon, size: 18, color: highlightColor),
                      const SizedBox(width: 10),
                      Text(
                        label,
                        style: TextStyle(
                          color: highlightColor,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          value,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: valueColor,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(icon, size: 16, color: highlightColor),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: highlightColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        value,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: valueColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
          );
        }

        // Для длинных подписей оставляем целиком и календарную дату.
        if (wide) {
          return IosDetailRow(
            icon: icon,
            iconColor: iconColor,
            label: label,
            value: value,
          );
        }
        // На телефоне длинная подпись может вытеснить даже дату целиком.
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    icon,
                    size: 16,
                    color: iconColor ?? colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        );
      },
    );
    return (widget: widget, highlighted: highlightColor != null);
  }

  List<({Widget widget, bool highlighted})> _buildMetadataRows(
    IncidentResponse inc,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rows = <({Widget widget, bool highlighted})>[];
    if (inc.gisAppealNumber != null && inc.gisAppealNumber!.isNotEmpty) {
      rows.add(
        _metadataRow(
          icon: Icons.confirmation_number_rounded,
          iconColor: AppTheme.systemTeal,
          label: 'Номер',
          value: inc.gisAppealNumber!,
        ),
      );
    }
    if (widget.showRegistration) {
      final registered = inc.gisRegisteredAt;
      rows.add(
        _metadataRow(
          icon: Icons.event_rounded,
          label: 'Регистрация в ГИС',
          value: registered == null ? 'Дата не указана' : gisAppealTime(registered),
        ),
      );
    }
    final deadline = inc.gisReplyDeadline;
    if (deadline != null) {
      final overdue = inc.isOverdue;
      final deadlineAccent = overdue
          ? (isDark ? const Color(0xFFFF8E85) : AppTheme.red(context))
          : (isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0055B3));
      final deadlineValue = overdue
          ? (isDark ? const Color(0xFFFFD5D1) : const Color(0xFFB42318))
          : (isDark ? const Color(0xFFE0F2FE) : const Color(0xFF00408A));
      rows.add(
        _metadataRow(
          icon: Icons.alarm_rounded,
          iconColor: deadlineAccent,
          label: overdue ? 'Ответ просрочен' : 'Срок ответа · 10 дней',
          value: gisAppealTime(deadline),
          highlightColor: deadlineAccent,
          highlightValueColor: deadlineValue,
        ),
      );
    }
    if (inc.gisDueDate?.trim().isNotEmpty ?? false) {
      rows.add(
        _metadataRow(
          icon: Icons.schedule_rounded,
          label: 'Срок в файле ГИС',
          value: inc.gisDueDate!,
        ),
      );
    }
    if (inc.gisThemeName != null && inc.gisThemeName!.isNotEmpty) {
      rows.add(
        _metadataRow(
          icon: Icons.topic_rounded,
          label: 'Тема',
          value:
              '${inc.gisThemeName}'
              '${inc.gisThemeCode != null ? " (код ${inc.gisThemeCode})" : ""}',
        ),
      );
    }
    if (inc.gisApplicantName != null && inc.gisApplicantName!.isNotEmpty) {
      rows.add(
        _metadataRow(
          icon: Icons.person_rounded,
          label: 'Заявитель',
          value: inc.gisApplicantName!,
        ),
      );
    }
    if (inc.gisApplicantEmail != null && inc.gisApplicantEmail!.isNotEmpty) {
      rows.add(
        _metadataRow(
          icon: Icons.email_rounded,
          label: 'E-mail',
          value: inc.gisApplicantEmail!,
        ),
      );
    }
    if (inc.gisApplicantPhone != null && inc.gisApplicantPhone!.isNotEmpty) {
      rows.add(
        _metadataRow(
          icon: Icons.phone_rounded,
          label: 'Телефон',
          value: inc.gisApplicantPhone!,
        ),
      );
    }
    if (inc.gisAddressWithPremises() case final address?) {
      rows.add(
        _metadataRow(
          icon: Icons.location_on_rounded,
          label: 'Адрес',
          value: address,
        ),
      );
    }
    if ((inc.gisCollective ?? '').toLowerCase() == 'да') {
      rows.add(
        _metadataRow(
          icon: Icons.groups_rounded,
          iconColor: AppTheme.systemIndigo,
          label: 'Коллективное',
          value: 'Да',
        ),
      );
    }
    return rows;
  }

  Widget _buildAppealTextBlock(BuildContext context, String text) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final headingColor = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    return Container(
      key: widget.originalTextKey,
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.subtleFill(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.glassBorder(context),
          width: AppTheme.cardBorderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'ТЕКСТ ОБРАЩЕНИЯ',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.55,
                    color: headingColor,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Копировать текст обращения',
                onPressed: () => _copyText(text, 'Текст обращения'),
                icon: Icon(Icons.copy_rounded, size: 17, color: onSurface),
                style: IconButton.styleFrom(
                  backgroundColor: onSurface.withAlpha(isDark ? 24 : 14),
                  side: BorderSide(
                    color: onSurface.withAlpha(isDark ? 56 : 36),
                    width: 0.9,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  fixedSize: const Size.square(34),
                  minimumSize: const Size.square(34),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(
            height: 0.75,
            thickness: 0.75,
            color: AppTheme.glassBorder(context),
          ),
          const SizedBox(height: 8),
          SelectableText(
            text,
            style: TextStyle(fontSize: 13.5, height: 1.45, color: onSurface),
          ),
        ],
      ),
    );
  }

  Widget _answerBlock(ThemeData theme) => PopScope<Object?>(
    canPop: !_saving && !_dirty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leaveEditor();
    },
    child: _answerEditor(theme),
  );

  Widget _answerEditor(ThemeData theme) {
    final onSurface = theme.colorScheme.onSurface;
    final accent = AppTheme.accent(context);
    final size = MediaQuery.sizeOf(context);
    final short = size.height - MediaQuery.viewInsetsOf(context).bottom < 420;
    final offline = ref.watch(isOfflineProvider);
    final emptyAnswer = _answer.text.trim().isEmpty;
    final clearing = emptyAnswer && _previousAnswer.trim().isNotEmpty;
    final missingText = emptyAnswer && !clearing && !_changedSettings;
    final rights = ref.watch(permissionStateProvider);
    final accountRequired =
        _saved.gisAnswerPretrialEnabled &&
        !rights.hasPermission(PermissionKey.accountRead);
    final canEdit =
        rights.hasPermission(PermissionKey.incidentUpdate) && !accountRequired;
    final review =
        _saved.isGisAppeal && rights.hasPermission(PermissionKey.accountRead)
        ? GisPretrialReview.watch(ref, _saved, _notice, _answer.text)
        : null;
    final mustConnect = offline && !_canQueueReply(review);
    final overLimit = review == null ? _answer.text.trim().runes.length - 10000 : 0;
    final String draftMessage;
    if (_answerError != null) {
      draftMessage = _answerError!;
    } else if (mustConnect) {
      draftMessage = 'Нет сети. Изменения остались в форме. Подключитесь, чтобы сохранить ответ.';
    } else if (overLimit > 0) {
      draftMessage = 'Сократите ответ на $overLimit симв.';
    } else if (clearing) {
      draftMessage = 'Текст удалён. При сохранении прежний ответ будет очищен.';
    } else {
      draftMessage = missingText ? 'Введите текст ответа.' : 'Изменения ответа не сохранены.';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IosSquircleIcon(icon: Icons.reply_rounded, color: accent, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Ответ на обращение',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: onSurface,
                ),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _answer,
              builder: (_, value, _) {
                final hasText = value.text.trim().isNotEmpty;
                if (!hasText) return const SizedBox.shrink();
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (canEdit) ...[
                      IosCircleIconButton(
                        key: const Key('gis_answer_edit_btn'),
                        icon: Icons.edit_outlined,
                        tooltip: 'Редактировать ответ',
                        size: 30,
                        iconSize: 15,
                        onPressed: _saving ? null : _focusAnswerForEdit,
                      ),
                      const SizedBox(width: 6),
                    ],
                    IosCircleIconButton(
                      key: const Key('gis_answer_copy_btn'),
                      icon: Icons.copy_rounded,
                      tooltip: 'Копировать ответ',
                      size: 30,
                      iconSize: 15,
                      onPressed: () =>
                          _copyText(_answer.text, 'Ответ на обращение'),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_draftWarnings case final warnings?) ...[
          Text(
            'Черновик ГИС ЖКХ. Проверьте текст и параметры перед сохранением.',
            style: theme.textTheme.titleSmall,
          ),
          for (final warning in warnings)
            Text(warning, style: TextStyle(color: AppTheme.orange(context))),
          const SizedBox(height: 8),
        ],
        TextField(
          controller: _answer,
          focusNode: _answerFocusNode,
          readOnly: !canEdit || _saving,
          maxLines: short ? 5 : (size.width >= 760 ? 22 : 14),
          minLines: short ? 3 : 6,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          textCapitalization: TextCapitalization.sentences,
          // Портал ограничивает текст ответа 10 000 символами.
          maxLength: 10000,
          maxLengthEnforcement: MaxLengthEnforcement.none,
          style: TextStyle(fontSize: 16, color: onSurface, height: 1.45),
          decoration: InputDecoration(
            hintText: 'Что сделано по обращению — этот текст уйдёт заявителю',
            hintStyle: TextStyle(
              color: theme.brightness == Brightness.dark
                  ? const Color(0xFF9EA6B8)
                  : const Color(0xFF5A6070),
            ),
            isDense: true,
            counterText: review != null ? '' : null,
            counterStyle: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: theme.brightness == Brightness.dark
                  ? const Color(0xFFB6C0D2)
                  : const Color(0xFF474E5D),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        if (canEdit)
          ListenableBuilder(
            listenable: _conflictCtrl,
            builder: (_, _) => LayoutBuilder(
              builder: (composerCtx, box) {
                final textScale = MediaQuery.textScalerOf(composerCtx).scale(1);
                final compactComposer = box.maxWidth < 340 * textScale;
                final bar = IncidentComposerBar(
                  key: ValueKey(_saved.id),
                  controller: _answer,
                  enabled: !_saving,
                  characterLimit: 10000,
                  child: IncidentAiReplyButton(
                    incidentId: _saved.id,
                    controller: _answer,
                    gis: true,
                    onGisDraftInserted: _insertDraft,
                    enabled: _canWrite,
                  ),
                );
                if (!compactComposer) return bar;
                final composerTheme = Theme.of(composerCtx);
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Theme(
                    data: composerTheme.copyWith(
                      textButtonTheme: TextButtonThemeData(
                        style:
                            (composerTheme.textButtonTheme.style ??
                                    const ButtonStyle())
                                .copyWith(
                                  padding: const WidgetStatePropertyAll(
                                    EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 6,
                                    ),
                                  ),
                                  minimumSize: const WidgetStatePropertyAll(
                                    Size(0, 36),
                                  ),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                      ),
                      iconButtonTheme: IconButtonThemeData(
                        style:
                            (composerTheme.iconButtonTheme.style ??
                                    const ButtonStyle())
                                .copyWith(
                                  padding: const WidgetStatePropertyAll(
                                    EdgeInsets.all(6),
                                  ),
                                  minimumSize: const WidgetStatePropertyAll(
                                    Size(36, 36),
                                  ),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                      ),
                    ),
                    child: bar,
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 12),
        // Исполнитель выбирается из справочника организации, а GUID
        // подставляется сам: в шаблон уезжает только он (колонка E), а
        // вбивать 36 символов руками в каждое обращение — верный способ
        // получить отказ портала уже после загрузки файла.
        _executorPicker(theme, enabled: canEdit && !_saving),
        const SizedBox(height: 12),
        if (accountRequired)
          const Text(
            'Для редактирования этого ответа требуется доступ к лицевым счетам.',
          ),
        if (review != null) ...[
          GisPretrialPanel(
            review: review,
            canEdit: canEdit && _canWrite,
            hasChanges: _dirty || _saving || !_canWrite,
            onConfirm:
                rights.hasPermission(PermissionKey.incidentRead) &&
                    rights.hasPermission(PermissionKey.legalCaseUpdate)
                ? () => _confirmNotice(review)
                : null,
            onChanged: _changeNotice,
            onLink: (id) => _linkAccount(id, review),
            onCopy: (text) => _copyText(text, 'Полный ответ'),
          ),
          const SizedBox(height: 12),
        ],
        if (!_saved.isGisWithdrawn)
          LayoutBuilder(
            builder: (swCtx, box) {
              final isDark = theme.brightness == Brightness.dark;
              final narrow =
                  box.maxWidth < 340 * MediaQuery.textScalerOf(swCtx).scale(1);
              final subtitleColor = isDark
                  ? const Color(0xFFCBD5E1)
                  : const Color(0xFF474E5D);
              return Container(
                decoration: BoxDecoration(
                  color: AppTheme.subtleFill(swCtx),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppTheme.glassBorder(swCtx),
                    width: AppTheme.cardBorderWidth,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _answerSwitchTile(
                      context: swCtx,
                      narrow: narrow,
                      availableWidth: box.maxWidth - 2 * AppTheme.cardBorderWidth,
                      value: _markDone,
                      onChanged: !canEdit || _saving
                          ? null
                          : (v) {
                              _markDone = v;
                              _trackAnswerField(
                                'gis_answer_mark_done',
                                v !=
                                    (_conflictCtrl
                                            .lastServerData['gis_answer_mark_done'] ??
                                        _saved.gisAnswerMarkDone ??
                                        true),
                              );
                            },
                      title: 'Отметить обращение исполненным',
                      subtitle: !_markDone
                          ? 'Ответ сохранится без отметки об исполнении.'
                          : _saved.needsGisReply
                          ? 'После сохранения ответа инцидент закроется в приложении. '
                                'Срок останется на контроле, пока из ГИС не придёт статус '
                                '«Исполнено» или «Закрыто».'
                          : 'После сохранения непустого ответа инцидент закроется в приложении.',
                      titleColor: onSurface,
                      subtitleColor: subtitleColor,
                    ),
                    Divider(
                      height: 0.75,
                      thickness: 0.75,
                      color: AppTheme.glassBorder(swCtx),
                      indent: 14,
                      endIndent: 14,
                    ),
                    _answerSwitchTile(
                      context: swCtx,
                      narrow: narrow,
                      availableWidth: box.maxWidth - 2 * AppTheme.cardBorderWidth,
                      value: _autoSend,
                      onChanged: !canEdit || _saving
                          ? null
                          : (v) {
                              _autoSend = v;
                              _trackAnswerField(
                                'gis_answer_auto_send',
                                v !=
                                    (_conflictCtrl
                                            .lastServerData['gis_answer_auto_send'] ??
                                        _saved.gisAnswerAutoSend ??
                                        true),
                              );
                            },
                      title: 'Отправить ответ заявителю автоматически',
                      subtitle:
                          'При импорте файла на портале. Если выключить, ответ добавится без отправки.',
                      titleColor: onSurface,
                      subtitleColor: subtitleColor,
                    ),
                  ],
                ),
              );
            },
          ),
        const SizedBox(height: 14),
        if (_dirty && !_saving) ...[
          Text(
            draftMessage,
            style: TextStyle(
              color: _answerError != null || clearing || overLimit > 0
                  ? AppTheme.red(context) : onSurface,
            ),
          ),
          const SizedBox(height: 8),
        ],
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: double.infinity, minHeight: 46),
          child: ListenableBuilder(
            listenable: _conflictCtrl,
            builder: (_, _) => FilledButton.icon(
              onPressed:
                  !canEdit ||
                      mustConnect ||
                      missingText ||
                      !_canWrite ||
                      !_dirty ||
                      overLimit > 0 ||
                      review?.canSave == false
                  ? null
                  : () => _save(review),
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    AppTheme.fieldCornerRadius,
                  ),
                ),
              ),
              icon: _saving
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: theme.colorScheme.onPrimary,
                      ),
                    )
                  : const Icon(Icons.save_rounded, size: 18),
              label: Text(_saving ? 'Сохранение…' : 'Сохранить ответ'),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _isAnswerable(_saved.gisAppealStatus)
              ? 'Сохранение не отправляет ответ заявителю. Для выгрузки выберите период в «ГИС ЖКХ → Ответы на обращения».'
              : 'Этот статус пока не допускает выгрузку. Ответ можно сохранить в приложении.',
          style: TextStyle(
            fontSize: 11.5,
            height: 1.35,
            color: onSurface.withAlpha(130),
          ),
        ),
      ],
    );
  }

  Widget _answerSwitchTile({
    required BuildContext context,
    required bool narrow,
    required double availableWidth,
    required bool value,
    required ValueChanged<bool>? onChanged,
    required String title,
    required String subtitle,
    required Color titleColor,
    required Color subtitleColor,
  }) {
    final titleWidget = Text(
      title,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.28,
        color: titleColor,
      ),
    );
    final subtitleStyle = TextStyle(
      fontSize: 12.5,
      height: 1.38,
      color: subtitleColor,
    );
    final subtitleWidget = Text(subtitle, style: subtitleStyle);
    if (!narrow) {
      return SwitchListTile.adaptive(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        dense: true,
        value: value,
        onChanged: onChanged,
        title: titleWidget,
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: subtitleWidget,
        ),
      );
    }
    const horizontalPad = 12.0;
    final fullSubtitleWidth = (availableWidth - horizontalPad * 2).clamp(
      120.0,
      double.infinity,
    );
    final effectiveStyle = DefaultTextStyle.of(
      context,
    ).style.merge(subtitleStyle);
    final tp = TextPainter(
      text: TextSpan(text: subtitle, style: effectiveStyle),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    );
    final double subtitleHeight;
    try {
      tp.layout(maxWidth: fullSubtitleWidth);
      subtitleHeight = tp.height.ceilToDouble();
    } finally {
      tp.dispose();
    }
    return ListTileTheme.merge(
      titleAlignment: ListTileTitleAlignment.top,
      child: SwitchListTile.adaptive(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: horizontalPad,
          vertical: 4,
        ),
        minVerticalPadding: 8,
        dense: true,
        value: value,
        onChanged: onChanged,
        title: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 42),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: titleWidget,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: SizedBox(
            height: subtitleHeight,
            child: OverflowBox(
              alignment: AlignmentDirectional.topStart,
              minWidth: fullSubtitleWidth,
              maxWidth: fullSubtitleWidth,
              minHeight: subtitleHeight,
              maxHeight: subtitleHeight,
              child: subtitleWidget,
            ),
          ),
        ),
      ),
    );
  }

  /// Выбор исполнителя из справочника организации.
  ///
  /// Справочник у каждой компании свой (tenant), поэтому список приходит
  /// с сервера как есть — фильтровать на клиенте нечего.
  Widget _executorPicker(ThemeData theme, {required bool enabled}) {
    final async = ref.watch(gisExecutorsProvider);
    final onSurface = theme.colorScheme.onSurface;
    final retained = _execName.text.trim().isEmpty ? _execGuid.text : _execName.text;
    final executorHint = _execGuid.text.trim().isEmpty
        ? 'При импорте файла ответ оформит текущий пользователь портала.'
        : 'В ответе останется выбранный исполнитель — $retained.';

    return async.when(
      loading: () => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: const LinearProgressIndicator(minHeight: 3),
        ),
      ),
      error: (_, _) => LayoutBuilder(
        builder: (errCtx, box) {
          final isDark = theme.brightness == Brightness.dark;
          final narrow =
              box.maxWidth < 340 * MediaQuery.textScalerOf(errCtx).scale(1);
          final errTitle = isDark
              ? const Color(0xFFFFB4AE)
              : const Color(0xFFB42318);
          final errHint = isDark
              ? const Color(0xFFD9DEE8)
              : const Color(0xFF3E4554);
          final retryFg = isDark ? Colors.white : const Color(0xFFB42318);
          final retryBg = isDark
              ? Colors.white.withAlpha(20)
              : Colors.white.withAlpha(220);
          final retryBorder = isDark
              ? const Color(0xFFFFB4AE).withAlpha(155)
              : const Color(0xFFB42318).withAlpha(120);
          return IosGlassCard(
            tintColor: AppTheme.red(context),
            borderRadius: 14,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IosSquircleIcon(
                      icon: Icons.error_outline_rounded,
                      color: AppTheme.red(context),
                      size: 28,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Не удалось загрузить исполнителей.',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              height: 1.28,
                              color: errTitle,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            executorHint,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.36,
                              color: errHint,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => ref.invalidate(gisExecutorsProvider),
                  icon: Icon(Icons.refresh_rounded, size: 16, color: retryFg),
                  label: Text(
                    'Повторить загрузку',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: retryFg,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: retryFg,
                    backgroundColor: retryBg,
                    side: BorderSide(color: retryBorder, width: 1),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    minimumSize: Size(narrow ? double.infinity : 0, 38),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
      data: (list) {
        if (list.isEmpty) {
          return IosGlassCard(
            tintColor: AppTheme.orange(context),
            borderRadius: 14,
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IosSquircleIcon(
                  icon: Icons.badge_outlined,
                  color: AppTheme.orange(context),
                  size: 30,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Справочник исполнителей пуст',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        executorHint,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.35,
                          color: onSurface.withAlpha(165),
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Прямой переход: иначе оператор ищет справочник по
                      // меню, уже находясь в карточке обращения.
                      Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: !enabled ? null : () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const GisExecutorsScreen(),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.open_in_new_rounded,
                                  size: 15,
                                  color: AppTheme.accent(context),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Открыть справочник исполнителей',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.accent(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        // Если в обращении лежит GUID, которого нет в справочнике
        // (исполнителя удалили или ответ пришёл из прошлой выгрузки),
        // показываем его отдельным пунктом, а не теряем молча.
        final known = list.any((x) => x.gisGuid == _execGuid.text);
        final current = _execGuid.text.isEmpty ? null : _execGuid.text;
        final selectedValue = known
            ? current
            : (current == null ? null : '__kept__');
        final isDark = theme.brightness == Brightness.dark;
        final labelInk = isDark
            ? const Color(0xFF93C5FD)
            : const Color(0xFF0055B3);
        final secondaryInk = isDark
            ? const Color(0xFFCBD5E1)
            : const Color(0xFF474E5D);

        Widget menuItemContent({
          required String title,
          String? subtitle,
          required bool selected,
          bool showDivider = false,
        }) => Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: showDivider
              ? BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: AppTheme.glassBorder(context),
                      width: 0.75,
                    ),
                  ),
                )
              : null,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        height: 1.28,
                        color: selected ? labelInk : onSurface,
                      ),
                      softWrap: true,
                    ),
                    if (subtitle != null && subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          color: secondaryInk,
                        ),
                        softWrap: true,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 22,
                child: selected
                    ? Icon(Icons.check_rounded, size: 20, color: labelInk)
                    : null,
              ),
            ],
          ),
        );

        Widget selectedItem({
          required bool active,
          required Widget Function() build,
        }) {
          if (!active) return const SizedBox.shrink();
          return ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 24),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: build(),
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String?>(
                initialValue: selectedValue,
                isExpanded: true,
                isDense: false,
                itemHeight: null,
                icon: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: secondaryInk,
                ),
                borderRadius: BorderRadius.circular(AppTheme.fieldCornerRadius),
                decoration: InputDecoration(
                  labelText: 'Исполнитель',
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  floatingLabelStyle: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: labelInk,
                  ),
                  contentPadding: const EdgeInsets.fromLTRB(14, 14, 10, 12),
                  isDense: true,
                ),
                selectedItemBuilder: (_) => [
                  selectedItem(
                    active: selectedValue == null,
                    build: () => Text(
                      'Не указывать',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        height: 1.28,
                        color: onSurface,
                      ),
                      softWrap: true,
                    ),
                  ),
                  if (current != null && !known)
                    selectedItem(
                      active: selectedValue == '__kept__',
                      build: () => Text(
                        '${_execName.text.isEmpty ? "Прежний исполнитель" : _execName.text}'
                        ' (нет в справочнике)',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          height: 1.28,
                          color: onSurface,
                        ),
                        softWrap: true,
                      ),
                    ),
                  for (final ex in list)
                    selectedItem(
                      active: selectedValue == ex.gisGuid,
                      build: () => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ex.fullName,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                height: 1.28,
                                color: onSurface,
                              ),
                              softWrap: true,
                            ),
                            if (ex.subtitle.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                ex.subtitle,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.35,
                                  color: secondaryInk,
                                ),
                                softWrap: true,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: menuItemContent(
                      title: 'Не указывать',
                      selected: selectedValue == null,
                    ),
                  ),
                  if (current != null && !known)
                    DropdownMenuItem<String?>(
                      value: '__kept__',
                      child: menuItemContent(
                        title:
                            '${_execName.text.isEmpty ? "Прежний исполнитель" : _execName.text}'
                            ' (нет в справочнике)',
                        selected: selectedValue == '__kept__',
                        showDivider: selectedValue != null &&
                            selectedValue != '__kept__',
                      ),
                    ),
                  for (int i = 0; i < list.length; i++)
                    DropdownMenuItem<String?>(
                      value: list[i].gisGuid,
                      child: menuItemContent(
                        title: list[i].fullName,
                        subtitle: list[i].subtitle,
                        selected: selectedValue == list[i].gisGuid,
                        showDivider: selectedValue != list[i].gisGuid &&
                            (i == 0
                                ? (current != null && !known
                                      ? selectedValue != '__kept__'
                                      : selectedValue != null)
                                : selectedValue != list[i - 1].gisGuid),
                      ),
                    ),
                ],
                onChanged: !enabled
                    ? null
                    : (value) {
                        if (value == '__kept__') return;
                        setState(() {
                          if (value == null) {
                            _execGuid.text = '';
                            _execName.text = '';
                          } else {
                            final picked = list.firstWhere(
                              (x) => x.gisGuid == value,
                            );
                            _execGuid.text = picked.gisGuid;
                            _execName.text = picked.fullName;
                          }
                        });
                      },
              ),
              const SizedBox(height: 8),
              Semantics(
                container: true,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.subtleFill(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppTheme.glassBorder(context),
                      width: 0.75,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 1.5),
                          child: Icon(
                            Icons.info_outline_rounded,
                            size: 15,
                            color: secondaryInk,
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'Без выбора исполнителя ответ оформит текущий пользователь портала.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: secondaryInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// «08.10.2026» из ISO-даты.
  String _date(String? iso) {
    if (iso == null) return '—';
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    final l = d.toLocal();
    return '${l.day.toString().padLeft(2, '0')}.'
        '${l.month.toString().padLeft(2, '0')}.${l.year}';
  }
}
