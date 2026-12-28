import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/permission_key.dart';
import '../models/whatsapp_broadcast_models.dart';
import '../services/permission_service.dart';
import '../services/tenant_service.dart';
import '../services/whatsapp_broadcast_service.dart';
import '../utils/app_theme.dart';
import '../utils/network_errors.dart';
import '../utils/pulse_ai.dart';
import '../utils/realtime_screen_mixin.dart';
import 'ios_ui.dart';
import 'whatsapp_audio.dart';
import 'chat_scroll_physics.dart';
import 'whatsapp_chat_scroll.dart';
import '../widgets/house_selection_dialog.dart';

const Color _kGroupWaGreen = Color(0xFF25D366);
const Color _kGroupWaDarkGreen = Color(0xFF128C7E);
final _groupPulseTime = DateFormat('dd.MM HH:mm');

/// Null cancels the change. False explicitly saves monitoring without Pulse.
Future<bool?> confirmWhatsappGroupPulse(
  BuildContext context,
  String subject, {
  bool startingMonitoring = false,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => _WhatsappGroupPulseDialog(
      subject: subject,
      startingMonitoring: startingMonitoring,
    ),
  );
}

class _WhatsappGroupPulseDialog extends StatefulWidget {
  final String subject;
  final bool startingMonitoring;

  const _WhatsappGroupPulseDialog({
    required this.subject,
    required this.startingMonitoring,
  });

  @override
  State<_WhatsappGroupPulseDialog> createState() =>
      _WhatsappGroupPulseDialogState();
}

class _WhatsappGroupPulseDialogState extends State<_WhatsappGroupPulseDialog> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = media.size.width < 420;

    final dialogBg =
        isDark ? AppTheme.effectiveDarkSurface : Colors.white;
    final dialogBorder =
        isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final dividerColor =
        isDark ? const Color(0xFF28324A) : const Color(0xFFE2E8F0);
    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final bodyInk =
        isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);

    // Высококонтрастный блок предупреждений, визуально отделённый от описания.
    final warnBg =
        isDark ? const Color(0xFF2E2212) : const Color(0xFFFFF7ED);
    final warnBorder =
        isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706);
    final warnIcon =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    final warnInk =
        isDark ? const Color(0xFFFDE68A) : const Color(0xFF7C2D12);
    final warnDivider =
        isDark ? const Color(0xFF6B4E16) : const Color(0xFFF5C287);

    // Нейтральная рамка итогового требования разрешения.
    final reqBg =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final reqBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);

    // Равновесное нейтральное оформление всех вариантов выбора.
    final actionBg =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final actionBorder =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final actionFg =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final actionStyle = OutlinedButton.styleFrom(
      backgroundColor: actionBg,
      foregroundColor: actionFg,
      side: BorderSide(color: actionBorder, width: 1.25),
      minimumSize: const Size(0, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 12 : 10,
        vertical: 10,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      textStyle: baseLabel.copyWith(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        height: 1.2,
      ),
    );

    final cancelBtn = OutlinedButton(
      onPressed: () => Navigator.pop(context),
      style: actionStyle,
      child: const Text(
        'Отмена',
        textAlign: TextAlign.center,
        softWrap: true,
      ),
    );

    final monitorOnlyBtn = widget.startingMonitoring
        ? OutlinedButton(
            key: const Key('wa_group_monitor_only'),
            onPressed: () => Navigator.pop(context, false),
            style: actionStyle,
            child: const Text(
              'Только мониторинг',
              textAlign: TextAlign.center,
              softWrap: true,
            ),
          )
        : null;

    final confirmBtn = OutlinedButton(
      key: const Key('wa_group_pulse_confirm'),
      onPressed: () => Navigator.pop(context, true),
      style: actionStyle,
      child: const Text(
        'Разрешение получено',
        textAlign: TextAlign.center,
        softWrap: true,
      ),
    );

    final notice = widget.startingMonitoring
        ? 'Автоответы начнут работать, когда бот включён и доступен Pulse AI. '
            'Если выбрать «Только мониторинг», ответы Pulse AI останутся выключенными '
            'и после восстановления сервиса.\n\n'
        : '';

    return Dialog(
      backgroundColor: dialogBg,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 12 : 24,
        vertical: isNarrow ? 12 : 24,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: dialogBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: widget.startingMonitoring ? 560 : 520,
          maxHeight: media.size.height * 0.90,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                isNarrow ? 14 : 20,
                isNarrow ? 12 : 18,
                isNarrow ? 14 : 20,
                10,
              ),
              child: Text(
                widget.startingMonitoring
                    ? 'Включить мониторинг и Pulse AI?'
                    : 'Включить Pulse AI для группы?',
                softWrap: true,
                style: (theme.textTheme.titleLarge ?? baseBody).copyWith(
                  fontSize: isNarrow ? 16.5 : 19,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                  color: titleInk,
                ),
              ),
            ),
            Divider(height: 1, color: dividerColor),
            Flexible(
              child: Scrollbar(
                controller: _scrollCtrl,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _scrollCtrl,
                  padding: EdgeInsets.fromLTRB(
                    isNarrow ? 14 : 20,
                    12,
                    isNarrow ? 16 : 22,
                    12,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Группа «${widget.subject}». $notice'
                        'На @упоминание бота или прямой вопрос бот отвечает '
                        'сразу. Для остальных вопросов бот автоматически публикует один общий '
                        'ответ раз в час.',
                        softWrap: true,
                        style: baseBody.copyWith(
                          fontSize: 13.5,
                          height: 1.4,
                          color: bodyInk,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: EdgeInsets.all(isNarrow ? 10 : 12),
                        decoration: BoxDecoration(
                          color: warnBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: warnBorder, width: 1.2),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Icon(
                                    Icons.warning_amber_rounded,
                                    size: 18,
                                    color: warnIcon,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Pulse AI передаёт во внешний сервис сообщения с условными номерами, без имён и телефонов. '
                                    'Маскировка может пропустить личные данные. Сервер заменяет номера на '
                                    '@упоминания в WhatsApp. Участники группы могут увидеть телефоны друг '
                                    'друга. Строки с неподтверждённым адресатом или небезопасным ответом '
                                    'пропускаются.',
                                    softWrap: true,
                                    style: baseBody.copyWith(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w500,
                                      height: 1.4,
                                      color: warnInk,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Divider(height: 1, color: warnDivider),
                            ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Icon(
                                    Icons.warning_amber_rounded,
                                    size: 18,
                                    color: warnIcon,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Публикация автоматическая, без проверки сотрудником. ИИ может ошибаться. '
                                    'Модерация, инциденты и срочные обращения идут отдельно.',
                                    softWrap: true,
                                    style: baseBody.copyWith(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w500,
                                      height: 1.4,
                                      color: warnInk,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: EdgeInsets.all(isNarrow ? 10 : 12),
                        decoration: BoxDecoration(
                          color: reqBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: reqBorder),
                        ),
                        child: Text(
                          'Нужно разрешение на передачу переписки во внешний сервис и автопубликацию.',
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            height: 1.38,
                            color: titleInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Divider(height: 1, color: dividerColor),
            Padding(
              padding: EdgeInsets.fromLTRB(
                isNarrow ? 14 : 20,
                10,
                isNarrow ? 14 : 20,
                isNarrow ? 12 : 16,
              ),
              child: LayoutBuilder(
                builder: (btnCtx, constraints) {
                  final wideThreshold =
                      widget.startingMonitoring ? 460.0 : 340.0;
                  final stackActions =
                      constraints.maxWidth < wideThreshold * textScale;
                  if (stackActions) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        cancelBtn,
                        if (monitorOnlyBtn != null) ...[
                          SizedBox(height: isNarrow ? 6 : 8),
                          monitorOnlyBtn,
                        ],
                        SizedBox(height: isNarrow ? 6 : 8),
                        confirmBtn,
                      ],
                    );
                  }
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: cancelBtn),
                        if (monitorOnlyBtn != null) ...[
                          const SizedBox(width: 8),
                          Expanded(child: monitorOnlyBtn),
                        ],
                        const SizedBox(width: 8),
                        Expanded(child: confirmBtn),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One server snapshot for the group row, saved settings and activity log.
class WhatsappGroupPulseStatus extends StatelessWidget {
  final WhatsappGroupChatItem group;

  const WhatsappGroupPulseStatus({super.key, required this.group});

  @override
  Widget build(BuildContext context) {
    final g = group;
    if (g.pulseHourlyEnabled == null && g.pulseHourlyStatus == null) {
      return const SizedBox.shrink();
    }
    final cs = Theme.of(context).colorScheme;
    final error = g.pulseHourlyError ?? '';
    final explanation = g.pulseHourlyStatusText ?? '';
    final status = g.pulseHourlyStatus ?? switch (g) {
      WhatsappGroupChatItem(monitoringEnabled: false) => 'monitoring_off',
      WhatsappGroupChatItem(pulseHourlyEnabled: true) =>
        error.isEmpty ? 'enabled' : 'failed',
      WhatsappGroupChatItem(pulseHourlyAutomatic: true) => 'browser_off',
      _ => 'off',
    };
    final disabled = status == 'off' || status == 'monitoring_off';
    final label = switch (status) {
      'monitoring_off' => 'Мониторинг выключен',
      'off' => 'Выключен',
      'worker_off' => 'Служба ответов остановлена',
      'dry_run' => 'Тестовый режим без отправки',
      'bot_paused' => 'Бот на паузе',
      'no_access' => 'Нет прав',
      'browser_off' when g.pulseHourlyWaiting => 'ожидает Pulse AI',
      'browser_off' => 'Недоступен',
      'collecting' => 'Работает · сбор сообщений за час',
      'due' => 'Час завершён, ожидается обработка',
      'processing' => 'Подготовка ответа',
      'queued' => 'Ответ в очереди на отправку',
      'sending' => 'Отправка ответа',
      'failed' => 'Последняя ошибка',
      'sent' => 'Ответ отправлен в группу',
      'empty' => 'Работает · за час нет новых вопросов',
      'enabled' => 'Включён',
      _ => 'Статус неизвестен',
    };
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = switch (status) {
      'browser_off' when g.pulseHourlyWaiting =>
        cs.onSurface.withAlpha(isDark ? 215 : 195),
      'worker_off' || 'no_access' || 'browser_off' || 'failed' => cs.error,
      'dry_run' || 'bot_paused' =>
        isDark ? AppTheme.orange(context) : const Color(0xFFB45309),
      'sent' => isDark ? const Color(0xFF4ADE80) : const Color(0xFF0B6B60),
      _ => disabled ? cs.onSurfaceVariant : cs.primary,
    };
    final next = g.pulseHourlyNextAt?.toLocal();
    final last = g.pulseHourlyLastAt?.toLocal();
    final count = g.pulseHourlyPendingCount;
    final details = [
      if (g.pulseHourlyAutomatic == true)
        'Для автоответов нужны мониторинг, работающий бот и доступ к Pulse AI.'
      else if (g.pulseHourlyAutomatic == false && g.pulseHourlyEnabled == false)
        'Выключено вручную. Автоматически не включится.',
      if (explanation.isNotEmpty) explanation,
      if (!disabled && error.isNotEmpty && !explanation.contains(error)) error,
      if (!disabled && count != null && count >= 0) 'Ожидают обработки: $count',
      if (!disabled && next != null)
        '${status == 'due' || status == 'processing' ? 'Граница часа' : 'Следующая проверка'}: ${_groupPulseTime.format(next)}',
      if (last != null) 'Последний ответ подготовлен ${_groupPulseTime.format(last)}',
    ];
    return SizedBox(
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              g.pulseHourlyWaiting ? 'Авто · $label' : 'Pulse AI · $label',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
                color: color,
              ),
            ),
            if (details.isNotEmpty) const SizedBox(height: 2),
            for (final detail in details)
              Text(
                detail,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: cs.onSurface.withAlpha(isDark ? 205 : 185),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class WhatsappGroupDecisions extends StatelessWidget {
  final List<WhatsappGroupDecision> decisions;

  const WhatsappGroupDecisions({super.key, required this.decisions});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 16),
        Text(
          decisions.isEmpty ? 'Решений бота пока нет' : 'Последние решения бота',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
        ),
        for (final decision in decisions) ...[
          const SizedBox(height: 5),
          _entry(context, decision, cs),
        ],
      ],
    );
  }

  Widget _entry(BuildContext context, WhatsappGroupDecision decision, ColorScheme cs) {
    final (label, color) = switch (decision.outcome) {
      'replied' => ('Ответил', AppTheme.green(context)),
      'skipped' => ('Пропустил', AppTheme.orange(context)),
      'pending' => ('В работе', cs.primary),
      'failed' => ('Ошибка', cs.error),
      _ => ('Статус неизвестен', cs.onSurfaceVariant),
    };
    final at = decision.at?.toLocal();
    return Text.rich(
      TextSpan(children: [
        if (at != null) TextSpan(text: '${_groupPulseTime.format(at)}  '),
        TextSpan(
          text: label,
          style: TextStyle(fontWeight: FontWeight.w700, color: color),
        ),
        if (decision.reason.isNotEmpty) TextSpan(text: ' — ${decision.reason}'),
      ]),
      style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
    );
  }
}

/// Шторка детальных настроек группового чата WhatsApp (24/7 мониторинг,
/// автосоздание инцидентов ЖКХ, привязка к дому и правила антиспама).
class WhatsappGroupSettingsSheet extends ConsumerStatefulWidget {
  final WhatsappGroupChatItem group;
  final List<Map<String, dynamic>> locations;
  final String defaultRulesText;

  const WhatsappGroupSettingsSheet({
    super.key,
    required this.group,
    required this.locations,
    required this.defaultRulesText,
  });

  @override
  ConsumerState<WhatsappGroupSettingsSheet> createState() =>
      _WhatsappGroupSettingsSheetState();
}

class _WhatsappGroupSettingsSheetState
    extends ConsumerState<WhatsappGroupSettingsSheet> {
  final _sessionGeneration = TenantService.sessionGeneration;
  late bool _monitoringEnabled;
  bool? _pulseChoice;
  bool get _pulseHourlyEnabled =>
      _monitoringEnabled && (_pulseChoice ?? widget.group.pulseHourlyEnabled ?? false);
  bool get _pulseAutomatic => _pulseChoice == null && widget.group.pulseHourlyAutomatic == true;
  late bool _autoCreateIncidents;
  late bool _spamModerationEnabled;
  int? _savedLocationId;
  String? _savedLocationName;
  late final TextEditingController _rulesCtrl;
  late final TextEditingController _cooldownCtrl;
  late final TextEditingController _timeoutCtrl;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final g = widget.group;
    _monitoringEnabled = g.monitoringEnabled;
    _autoCreateIncidents = g.autoCreateIncidents;
    _spamModerationEnabled = g.spamModerationEnabled;
    _savedLocationId = g.savedLocationId;
    _savedLocationName = g.savedLocationName;
    _rulesCtrl = TextEditingController(
      text: g.groupRulesText.isNotEmpty
          ? g.groupRulesText
          : widget.defaultRulesText,
    );
    _cooldownCtrl = TextEditingController(
      text: g.spamCooldownMinutes.toString(),
    );
    _timeoutCtrl = TextEditingController(
      text: g.autoCreateTimeoutMinutes.toString(),
    );
  }

  @override
  void dispose() {
    _rulesCtrl.dispose();
    _cooldownCtrl.dispose();
    _timeoutCtrl.dispose();
    super.dispose();
  }

  Future<void> _changeMonitoring(bool enabled) async {
    if (_saving) return;
    final g = widget.group;
    if (enabled && g.pulseHourlyAutomatic != null &&
        (_pulseChoice ?? (g.pulseHourlyAutomatic == true || g.pulseHourlyEnabled == true))) {
      final choice = await confirmWhatsappGroupPulse(
        context,
        g.subject,
        startingMonitoring: true,
      );
      if (!mounted || choice == null) return;
      if (!choice) _pulseChoice = false;
    }
    setState(() {
      _monitoringEnabled = enabled;
      if (!enabled) {
        if (g.pulseHourlyAutomatic == null) {
          _pulseChoice = false;
        } else if (_pulseChoice == true) {
          _pulseChoice = null;
        }
      }
    });
  }

  Future<void> _changePulseHourly(bool enabled) async {
    if (_saving || !_monitoringEnabled) return;
    if (enabled) {
      final confirmed = await confirmWhatsappGroupPulse(context, widget.group.subject);
      if (!mounted || confirmed != true || !_monitoringEnabled) return;
    }
    setState(() => _pulseChoice = enabled);
  }

  Future<void> _save() async {
    if (_saving) return;
    final rights = ref.read(permissionStateProvider);
    if (_sessionGeneration != TenantService.sessionGeneration ||
        !rights.hasPermission(PermissionKey.announcementRead) ||
        !rights.hasPermission(PermissionKey.announcementCreate)) {
      setState(() => _error = 'Доступ изменился. Откройте настройки заново.');
      return;
    }
    final cooldown = int.tryParse(_cooldownCtrl.text.trim()) ?? 10;
    final timeout = int.tryParse(_timeoutCtrl.text.trim()) ?? 15;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await ref
          .read(whatsappBroadcastServiceProvider)
          .updateGroupSettings(
            widget.group.id,
            ifUnmodifiedSince: widget.group.updatedAt,
            monitoringEnabled: _monitoringEnabled,
            pulseHourlyEnabled: widget.group.pulseHourlyChange(_pulseChoice),
            autoCreateIncidents: _autoCreateIncidents,
            spamModerationEnabled: _spamModerationEnabled,
            groupRulesText: _rulesCtrl.text.trim(),
            updateGroupRulesText: true,
            spamCooldownMinutes: cooldown.clamp(1, 1440),
            autoCreateTimeoutMinutes: timeout.clamp(3, 180),
            savedLocationId: _savedLocationId,
            updateSavedLocationId: true,
          );
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Не удалось сохранить настройки: ${pulseAiMessage(e.toString())}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mq = MediaQuery.of(context);
    final bottomInset = mq.viewInsets.bottom;
    final textScale = (mq.textScaler.scale(14) / 14).clamp(1.0, 2.0);
    final warnClr = isDark ? AppTheme.orange(context) : const Color(0xFFB45309);
    final groupJid = widget.group.groupJid.trim();
    final subtitleText = [
      'Участников: ${widget.group.participantsCount}',
      if (groupJid.isNotEmpty) groupJid,
    ].join(' · ');

    final uniqueLocations = <Map<String, dynamic>>[];
    final locationIds = <int>{};
    for (final loc in widget.locations) {
      final rawId = loc['id'];
      final id = rawId is int ? rawId : int.tryParse('$rawId');
      if (id != null && locationIds.add(id)) {
        uniqueLocations.add({'id': id, 'name': loc['name'] ?? 'Дом #$id'});
      }
    }
    final safeLocationId =
        (_savedLocationId != null && locationIds.contains(_savedLocationId))
            ? _savedLocationId
            : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final sheetWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : mq.size.width;
        final availableH = (constraints.maxHeight.isFinite
                ? constraints.maxHeight - bottomInset
                : mq.size.height - bottomInset - mq.padding.top)
            .clamp(160.0, 1200.0);
        final tightVertical =
            availableH < 460 || (bottomInset > 0 && availableH < 560);
        final maxSheetH = tightVertical
            ? availableH * 0.96
            : (availableH * 0.88).clamp(320.0, 820.0);
        final fullWidthSubtitle =
            groupJid.isNotEmpty && (sheetWidth < 420 || textScale > 1.15);

        return Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Container(
            constraints: BoxConstraints(maxHeight: maxSheetH),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(height: tightVertical ? 6 : 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: cs.onSurface.withAlpha(isDark ? 85 : 55),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    tightVertical ? 8 : 12,
                    8,
                    fullWidthSubtitle ? 2 : 8,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: _kGroupWaGreen.withAlpha(28),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.groups_rounded,
                          color: isDark
                              ? const Color(0xFF4ADE80)
                              : const Color(0xFF0B6B60),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.group.subject,
                              maxLines: tightVertical ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (!fullWidthSubtitle)
                              Text(
                                subtitleText,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.onSurface
                                      .withAlpha(isDark ? 195 : 175),
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Закрыть',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                if (fullWidthSubtitle)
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
                          color: cs.onSurface.withAlpha(isDark ? 195 : 175),
                        ),
                      ),
                    ),
                  ),
                const Divider(height: 1),
                Flexible(
                  child: SafeArea(
                    top: false,
                    bottom: bottomInset == 0,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (widget.group.announceOnly) ...[
                            Container(
                              key: const Key('wa_group_sheet_announce_warning'),
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTheme.orange(context).withAlpha(24),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppTheme.orange(context).withAlpha(95),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.admin_panel_settings_outlined,
                                    size: 18,
                                    color: warnClr,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'В этой группе писать могут только администраторы. Назначьте номер бота администратором группы, иначе он не сможет отвечать и напоминать правила.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: warnClr,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          if (_error != null) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTheme.red(context).withAlpha(22),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _error!,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.red(context),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          IosGlassCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SwitchListTile.adaptive(
                                  key: const Key(
                                      'wa_group_sheet_monitoring_switch'),
                                  contentPadding: EdgeInsets.zero,
                                  activeTrackColor: _kGroupWaGreen,
                                  title: const Text(
                                    'Мониторинг группы 24/7',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    widget.group.pulseHourlyEnabled == null
                                        ? 'Бот круглосуточно читает сообщения в этой группе'
                                        : 'Нужен для ответов бота, обработки жалоб и антиспама.',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  value: _monitoringEnabled,
                                  onChanged: _saving ? null : _changeMonitoring,
                                ),
                                if (widget.group.pulseHourlyEnabled != null) ...[
                                  const Divider(height: 1),
                                  SwitchListTile.adaptive(
                                    key: const Key(
                                        'wa_group_sheet_pulse_switch'),
                                    contentPadding: EdgeInsets.zero,
                                    activeTrackColor: _kGroupWaGreen,
                                    title: const Text(
                                      'Pulse AI в группах',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    subtitle: Text(
                                      !_monitoringEnabled
                                          ? 'Сначала включите мониторинг группы 24/7.'
                                          : _pulseAutomatic
                                              ? 'Автоматически, когда бот включён и доступен Pulse AI.'
                                              : 'Настройка действует только для этой группы.',
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                    value: _pulseHourlyEnabled,
                                    onChanged: _monitoringEnabled && !_saving
                                        ? _changePulseHourly
                                        : null,
                                  ),
                                  Container(
                                    width: double.infinity,
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: cs.surfaceContainerHighest
                                          .withAlpha(isDark ? 75 : 95),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: cs.onSurface
                                            .withAlpha(isDark ? 28 : 20),
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (_monitoringEnabled &&
                                            _pulseAutomatic &&
                                            !_pulseHourlyEnabled)
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              padding: EdgeInsets.zero,
                                              alignment: Alignment.centerLeft,
                                            ),
                                            onPressed: _saving
                                                ? null
                                                : () =>
                                                    _changePulseHourly(false),
                                            child: const Text(
                                              'Отключить автозапуск Pulse AI',
                                            ),
                                          )
                                        else if (_monitoringEnabled &&
                                            widget.group.pulseHourlyStatus !=
                                                null)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                                bottom: 4),
                                            child: Text(
                                              _pulseHourlyEnabled
                                                  ? 'Упомяните бота через @ или напишите «Пульс, …». На прямые вопросы бот отвечает сразу. Для остальных раз в час публикует один ответ с @упоминаниями.'
                                                  : 'Если бот включён, на @упоминание или прямой вопрос сразу ответит встроенный бот. Для общего ответа раз в час включите Pulse AI.',
                                              style: TextStyle(
                                                fontSize: 12,
                                                height: 1.35,
                                                color: cs.onSurface.withAlpha(
                                                    isDark ? 205 : 185),
                                              ),
                                            ),
                                          ),
                                        if (_monitoringEnabled ==
                                                widget
                                                    .group.monitoringEnabled &&
                                            widget.group
                                                    .pulseHourlyChange(
                                                        _pulseChoice) ==
                                                null)
                                          WhatsappGroupPulseStatus(
                                              group: widget.group)
                                        else
                                          Text(
                                            'Изменения вступят в силу после сохранения.',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: cs.onSurface.withAlpha(
                                                  isDark ? 205 : 185),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                                const Divider(height: 1),
                            SwitchListTile.adaptive(
                              key: const Key('wa_group_sheet_incidents_switch'),
                              contentPadding: EdgeInsets.zero,
                              activeTrackColor: _kGroupWaGreen,
                              title: const Text(
                                'Автосоздание инцидентов ЖКХ',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: const Text(
                                'Сначала уточняет детали у жильца в чате, затем оформляет инцидент с заголовком, датой и выдержками',
                                style: TextStyle(fontSize: 11.5),
                              ),
                              value: _autoCreateIncidents,
                              onChanged: (v) =>
                                  setState(() => _autoCreateIncidents = v),
                            ),
                            const Divider(height: 1),
                            SwitchListTile.adaptive(
                              key: const Key('wa_group_sheet_spam_switch'),
                              contentPadding: EdgeInsets.zero,
                              activeTrackColor: _kGroupWaGreen,
                              title: const Text(
                                'Антиспам и правила группы',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: const Text(
                                'При рекламе, продажах и сторонних ссылках вежливо напоминает правила',
                                style: TextStyle(fontSize: 11.5),
                              ),
                              value: _spamModerationEnabled,
                              onChanged: (v) =>
                                  setState(() => _spamModerationEnabled = v),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Привязанный дом (для автоинцидентов)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withAlpha(180),
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (widget.locations.length >= houseMenuLimit)
                        HousePickerButton(
                          label: _savedLocationId == null
                              ? 'Не привязан'
                              : _savedLocationName ?? 'Дом №$_savedLocationId',
                          onSelected: (house) => setState(() {
                            _savedLocationId = house.id;
                            _savedLocationName = house.name;
                          }),
                          onClear: _savedLocationId == null ? null : () => setState(() {
                            _savedLocationId = null;
                            _savedLocationName = null;
                          }),
                        )
                      else
                        DropdownButtonFormField<int?>(
                        key: const Key('wa_group_sheet_location_dropdown'),
                        initialValue: safeLocationId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          isDense: true,
                          filled: true,
                          fillColor: cs.surfaceContainerHighest
                              .withAlpha(isDark ? 95 : 130),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        items: [
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text(
                              'Не привязан (определять дом из сообщения / Л/С)',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          for (final loc in uniqueLocations)
                            DropdownMenuItem<int?>(
                              value: loc['id'] as int,
                              child: Text(
                                loc['name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (val) =>
                            setState(() => _savedLocationId = val),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Пауза правил (мин)',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: cs.onSurface.withAlpha(180),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                TextField(
                                  controller: _cooldownCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    filled: true,
                                    fillColor: cs.surfaceContainerHighest
                                        .withAlpha(isDark ? 95 : 130),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Таймаут уточнения (мин)',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: cs.onSurface.withAlpha(180),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                TextField(
                                  controller: _timeoutCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    filled: true,
                                    fillColor: cs.surfaceContainerHighest
                                        .withAlpha(isDark ? 95 : 130),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Текст правил группы (при спаме / продажах)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withAlpha(180),
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        key: const Key('wa_group_sheet_rules_input'),
                        controller: _rulesCtrl,
                        maxLines: 4,
                        minLines: 3,
                        decoration: InputDecoration(
                          hintText: 'Введите вежливый текст правил группы...',
                          filled: true,
                          fillColor: cs.surfaceContainerHighest
                              .withAlpha(isDark ? 95 : 130),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          key: const Key('wa_group_save_settings_btn'),
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.check_rounded, size: 18),
                          label: Text(
                            _saving ? 'Сохранение...' : 'Сохранить настройки',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: _kGroupWaDarkGreen,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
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
        );
      },
    );
  }
}

/// Шторка 24/7 журнала группового чата: активные диалоги уточнения,
/// созданные инциденты, распознанный спам и ручная отправка в группу.
class WhatsappGroupActivitySheet extends ConsumerStatefulWidget {
  final WhatsappGroupChatItem group;
  final bool canSend;

  const WhatsappGroupActivitySheet({
    super.key,
    required this.group,
    required this.canSend,
  });

  @override
  ConsumerState<WhatsappGroupActivitySheet> createState() =>
      _WhatsappGroupActivitySheetState();
}

class _WhatsappGroupActivitySheetState
    extends ConsumerState<WhatsappGroupActivitySheet>
    with RealtimeScreenMixin<WhatsappGroupActivitySheet> {
  late final WhatsappAudioOwner _audioOwner;
  int _version = 0;
  WhatsappGroupActivity? _activity;
  bool _loading = true;
  String? _error;
  bool _sending = false;
  final _scrollCtrl = ChatScrollController();
  int _messageRevision = 0;
  String? _sendError;
  final TextEditingController _msgCtrl = TextEditingController();
  final _composerFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _audioOwner = whatsappAudioOwner(ref);
    subscribeRealtime(const {'whatsapp_group'}, readsFromServer: true, onEvents: (_) => _load());
    _load();
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _msgCtrl.dispose();
    _composerFocus.dispose();
    super.dispose();
  }

  final _arrival = WhatsappChatArrival();

  void _showActivity(WhatsappGroupActivity activity) {
    _arrival.track(
      _scrollCtrl,
      _activity?.messages,
      activity.messages,
      (message) => message.id,
    );
    _activity = activity;
  }

  Future<void> _load({int? confirmedMessageId}) async {
    final version = ++_version;
    setState(() {
      _loading = _activity == null;
      _error = null;
    });
    try {
      final act = await ref
          .read(whatsappBroadcastServiceProvider)
          .getGroupActivity(widget.group.id);
      if (!mounted || version != _version) return;
      // GET сразу после отправки может ещё не видеть подтверждённое сообщение.
      if (confirmedMessageId != null &&
          (act.messages.lastOrNull?.id ?? 0) < confirmedMessageId) {
        return;
      }
      setState(() {
        _showActivity(act);
        _loading = false;
      });
    } catch (e) {
      if (!mounted || version != _version) return;
      setState(() {
        _loading = false;
        if (!isNetworkError(e)) _activity = null;
        _error = 'Не удалось загрузить журнал группы: ${humanizeError(e)}';
      });
    }
  }

  Future<void> _send() async {
    final draft = _msgCtrl.text;
    final txt = draft.trim();
    if (txt.isEmpty || _sending || !widget.canSend) return;
    if (txt.runes.length > 4000) {
      setState(() => _sendError = 'Сократите сообщение до 4000 символов.');
      return;
    }
    final reading = _scrollCtrl.readRevision;
    final revision = _messageRevision;
    setState(() {
      _sendError = null;
      _sending = true;
    });
    try {
      final sent = await ref
          .read(whatsappBroadcastServiceProvider)
          .sendGroupMessage(widget.group.id, txt);
      if (!mounted) return;
      if (revision == _messageRevision && _msgCtrl.text == draft) {
        _msgCtrl.clear();
      }
      // Показываем реальный ответ шлюза сразу, даже если сеть пропадёт
      // во время повторной загрузки. Событие realtime могло прийти раньше.
      final current = _activity;
      final confirmed = sent.groupChatId == widget.group.id && sent.id > 0;
      setState(() {
        _sending = false;
        if (!confirmed) return;
        final messages = current?.messages ?? const <WhatsappGroupMessageItem>[];
        _showActivity(WhatsappGroupActivity(
          group: current?.group ?? widget.group,
          sessions: current?.sessions ?? const [],
          messages: messages.any((m) => m.id == sent.id)
              ? messages
              : ([...messages, sent]..sort((a, b) => a.id.compareTo(b.id))),
        ));
      });
      _scrollCtrl.revealReply(reading);
      await _load(confirmedMessageId: confirmed ? sent.id : null);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sendError = 'Ошибка отправки в группу: ${humanizeError(e)}';
      });
    }
  }

  (String, Color) _classificationBadge(BuildContext context, String cls) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final green = isDark ? const Color(0xFF4ADE80) : const Color(0xFF0B6B60);
    final warn = isDark ? AppTheme.orange(context) : const Color(0xFFB45309);
    return switch (cls) {
      'jkh_complaint' => ('Жалоба ЖКХ', AppTheme.red(context)),
      'complaint_detail' => ('Уточнение жильца', warn),
      'clarification_ask' => ('Вопрос бота', green),
      'incident_created' => ('Инцидент создан', green),
      'spam' => ('Спам / реклама', Colors.purple),
      'rules_warning' => ('Правила группы', warn),
      'pulse_pending' => ('Ожидает ответа за час', warn),
      'pulse_included' => ('Учтено в ответе за час', green),
      'pulse_skipped' => ('Пропущено Pulse AI', warn),
      'pulse_hourly' => ('Pulse AI за час', green),
      'pulse_direct' => ('Прямой вопрос в работе', warn),
      'pulse_direct_done' => ('Прямой вопрос обработан', green),
      'pulse_direct_reply' => ('Прямой ответ Pulse AI', green),
      'pulse_direct_local' => ('Ответ встроенного бота', green),
      'info_who_are_you' => ('О боте / УК', green),
      'info_office_contacts' => ('Контакты УК', green),
      'info_payment' => ('Оплата / реквизиты', green),
      'info_meters' => ('Показания ПУ', green),
      'info_incident_status' => ('Статус аварии', warn),
      'cancelled' => ('Решено / отбой', Colors.grey),
      _ => ('Чат', Theme.of(context).colorScheme.onSurface.withAlpha(170)),
    };
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mq = MediaQuery.of(context);
    final bottomInset = mq.viewInsets.bottom;
    final textScale = (mq.textScaler.scale(14) / 14).clamp(1.0, 2.0);
    final act = _activity;
    final sessions = act?.sessions ?? const <WhatsappGroupSessionItem>[];
    final messages = act?.messages ?? const <WhatsappGroupMessageItem>[];
    final summaryText =
        'Журнал 24/7 · Инцидентов: ${act?.group.incidentsCreatedCount ?? widget.group.incidentsCreatedCount} · Антиспам: ${act?.group.spamWarningsCount ?? widget.group.spamWarningsCount}';

    return LayoutBuilder(
      builder: (context, constraints) {
        final sheetWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : mq.size.width;
        final availableH = (constraints.maxHeight.isFinite
                ? constraints.maxHeight - bottomInset
                : mq.size.height - bottomInset - mq.padding.top)
            .clamp(160.0, 1200.0);
        final tightVertical =
            availableH < 460 || (bottomInset > 0 && availableH < 560);
        final sheetHeight = tightVertical
            ? availableH * 0.96
            : (availableH * 0.86).clamp(320.0, 760.0);
        final fullWidthSummary = sheetWidth < 460 || textScale > 1.15;

        return Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Container(
            height: sheetHeight,
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              children: [
                SizedBox(height: tightVertical ? 6 : 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: cs.onSurface.withAlpha(isDark ? 85 : 55),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    tightVertical ? 6 : 10,
                    8,
                    fullWidthSummary ? 2 : 8,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.group.subject,
                                maxLines: tightVertical ? 1 : 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  height: 1.25,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (!fullWidthSummary)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    summaryText,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurface
                                          .withAlpha(isDark ? 195 : 175),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Обновить',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        onPressed: _load,
                        icon: const Icon(Icons.refresh_rounded, size: 20),
                      ),
                      IconButton(
                        tooltip: 'Закрыть',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                if (fullWidthSummary)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      0,
                      16,
                      tightVertical ? 6 : 8,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        summaryText,
                        maxLines: tightVertical ? 2 : 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          color: cs.onSurface.withAlpha(isDark ? 195 : 175),
                        ),
                      ),
                    ),
                  ),
                const Divider(height: 1),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _error != null && act == null
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child:
                                    Text(_error!, textAlign: TextAlign.center),
                              ),
                            )
                          : ListView(
                              controller: _scrollCtrl,
                              physics: const ChatScrollPhysics(followDistance: 120),
                              padding: const EdgeInsets.fromLTRB(
                                14,
                                12,
                                14,
                                16,
                              ),
                              children: [
                              WhatsappGroupPulseStatus(
                                group: act?.group.pulseHourlyStatus != null
                                    ? act!.group
                                    : widget.group,
                              ),
                              if (sessions.isNotEmpty) ...[
                                Text(
                                  'Обращения ЖКХ и инциденты (${sessions.length})',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                for (final s in sessions.take(10))
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: IosGlassCard(
                                      padding: const EdgeInsets.all(10),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  s.extractedSummary ??
                                                      s.categoryLabel,
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: (s.status == 'created'
                                                          ? AppTheme.green(
                                                              context)
                                                          : s.status ==
                                                                  'gathering'
                                                              ? AppTheme.orange(
                                                                  context)
                                                              : Colors.grey)
                                                      .withAlpha(28),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  s.incidentId != null
                                                      ? 'Инцидент #${s.incidentId}'
                                                      : (s.status == 'gathering'
                                                          ? 'Уточняет детали'
                                                          : s.status),
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: s.status == 'created'
                                                        ? AppTheme.green(
                                                            context)
                                                        : s.status ==
                                                                'gathering'
                                                            ? AppTheme.orange(
                                                                context)
                                                            : Colors.grey,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            [
                                              if (s.senderName != null &&
                                                  s.senderName!.isNotEmpty)
                                                s.senderName!,
                                              if (s.senderPhoneDisplay != null)
                                                s.senderPhoneDisplay!,
                                              s.categoryLabel,
                                              s.severityLabel,
                                            ].join(' · '),
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color:
                                                  cs.onSurface.withAlpha(155),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 10),
                              ],
                              Text(
                                'Лента сообщений (${messages.length})',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 6),
                              if (messages.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 24,
                                  ),
                                  child: Text(
                                    'Сообщений пока нет. Когда включён мониторинг 24/7, бот автоматически записывает и анализирует переписку.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: cs.onSurface.withAlpha(140),
                                    ),
                                  ),
                                )
                              else
                                for (final m in messages)
                                  Builder(
                                    key: ValueKey(m.id),
                                    builder: (_) => ChatMessageEntrance(
                                      animate: _arrival.take(m.id, _scrollCtrl),
                                      child: Padding(
                                        padding: const EdgeInsets.only(bottom: 6),
                                        child: _buildMessageBubble(context, m),
                                      ),
                                    ),
                                  ),
                            ],
                          ),
              ),
              if (widget.canSend) const Divider(height: 1),
              if (widget.canSend || act != null)
                WhatsappChatNotice(
                  message: _sendError ?? (act == null ? null : _error),
                  color: AppTheme.red(context),
                ),
              if (widget.canSend) ...[
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _msgCtrl,
                            focusNode: _composerFocus,
                            onTapUpOutside: (_) => _composerFocus.unfocus(),
                            onChanged: (_) {
                              _messageRevision++;
                              if (_sendError != null) {
                                setState(() => _sendError = null);
                              }
                            },
                            minLines: 1,
                            maxLines: mq.size.height < 640 ? 2 : 3,
                            decoration: InputDecoration(
                              hintText: 'Написать в группу от имени УК...',
                              hintMaxLines: mq.size.height < 640 ? 1 : 2,
                              isDense: true,
                              filled: true,
                              fillColor:
                                  cs.surfaceContainerHighest.withAlpha(115),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextFieldTapRegion(
                          child: IconButton.filled(
                            tooltip: 'Отправить в группу',
                            onPressed: _sending ? null : _send,
                            style: IconButton.styleFrom(
                              backgroundColor: _kGroupWaDarkGreen,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(44, 44),
                            ),
                            icon: _sending
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.send_rounded, size: 18),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        );
      },
    );
  }

  String _formatMsgTime(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.hour)}:${two(dt.minute)} · ${two(dt.day)}.${two(dt.month)}';
  }

  // The server already resolved the recipients. Preserve the exact reply and
  // only emphasize its line prefixes, never infer mentions from resident text.
  static final _mention = RegExp(r'^@[1-9][0-9]{9,14}(?= — )', multiLine: true);

  Text _pulseReply(String text, Color color) {
    final spans = <TextSpan>[];
    var offset = 0;
    for (final match in _mention.allMatches(text)) {
      if (offset < match.start) {
        spans.add(TextSpan(text: text.substring(offset, match.start)));
      }
      spans.add(TextSpan(
        text: match.group(0),
        style: TextStyle(color: color, fontWeight: FontWeight.w700),
      ));
      offset = match.end;
    }
    spans.add(TextSpan(text: text.substring(offset)));
    return Text.rich(
      TextSpan(children: spans),
      style: const TextStyle(fontSize: 12.5),
    );
  }

  Widget _buildMessageBubble(BuildContext context, WhatsappGroupMessageItem m) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final greenAccent = isDark
        ? const Color(0xFF4ADE80)
        : const Color(0xFF0B6B60);
    final warnAccent =
        isDark ? AppTheme.orange(context) : const Color(0xFFB45309);
    final (badgeLabel, badgeColor) =
        _classificationBadge(context, m.classification);
    final caption = whatsappAudioCaption(m.text, m.audio, incoming: !m.isOutgoing);
    final isFailed = m.isOutgoing && m.deliveryStatus == 'failed';
    final pulseReply = m.isOutgoing && m.isBot &&
        const {'pulse_hourly', 'pulse_direct_reply', 'pulse_direct_local'}.contains(m.classification);
    final delivery = switch (m.deliveryStatus) {
      'queued' => 'В очереди на отправку',
      'sending' => 'Отправляется…',
      'sent' when pulseReply || m.senderType == 'operator' => 'Отправлено в группу',
      'superseded' => 'Отправка отменена',
      _ when pulseReply => 'Отправка не подтверждена',
      _ => null,
    };
    final cancelled = m.deliveryStatus == 'superseded';
    final timeStr = _formatMsgTime(m.createdAt);
    final author = m.isBot
        ? 'Бот УК'
        : (m.senderType == 'operator'
            ? 'Оператор'
            : [
                if (m.senderName != null && m.senderName!.isNotEmpty)
                  m.senderName!,
                if (m.senderPhoneDisplay != null) m.senderPhoneDisplay!,
              ].join(' · '));

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isFailed
            ? AppTheme.red(context).withAlpha(18)
            : (m.isOutgoing
                ? _kGroupWaGreen.withAlpha(20)
                : cs.surfaceContainerHighest.withAlpha(80)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isFailed
              ? AppTheme.red(context).withAlpha(110)
              : (m.isOutgoing
                  ? _kGroupWaDarkGreen.withAlpha(55)
                  : cs.outline.withAlpha(35)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                author.isNotEmpty ? author : 'Участник',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                  color: isFailed
                      ? AppTheme.red(context)
                      : (m.isOutgoing ? greenAccent : cs.onSurface),
                ),
              ),
              if (timeStr.isNotEmpty)
                Text(
                  timeStr,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: cs.onSurface.withAlpha(isDark ? 200 : 178),
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor.withAlpha(isDark ? 34 : 24),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  m.incidentId != null && m.classification == 'incident_created'
                      ? 'Инцидент #${m.incidentId}'
                      : badgeLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (caption.showAudio)
            WhatsappAudioControl(
              key: ValueKey(m.id),
              owner: _audioOwner,
              group: true,
              chatId: widget.group.id,
              messageId: m.id,
              audio: m.groupChatId == widget.group.id ? m.audio : null,
            ),
          if (pulseReply)
            _pulseReply(m.text, cs.primary)
          else if (caption.text.isNotEmpty)
            Text(caption.text, style: const TextStyle(fontSize: 12.5)),
          if (m.isOutgoing && !isFailed && delivery != null) ...[
            const SizedBox(height: 4),
            Text(
              delivery,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: cancelled
                    ? warnAccent
                    : cs.onSurface.withAlpha(isDark ? 200 : 180),
              ),
            ),
            if (cancelled && m.errorMessage?.trim().isNotEmpty == true)
              Text(m.errorMessage!, style: const TextStyle(fontSize: 11)),
          ],
          if (isFailed) ...[
            const SizedBox(height: 6),
            Container(
              key: Key('wa_group_msg_failed_${m.id}'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: AppTheme.red(context).withAlpha(22),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                (m.errorMessage != null && m.errorMessage!.trim().isNotEmpty)
                    ? 'Не отправлено: ${m.errorMessage}'
                    : 'Ошибка доставки в группу',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.red(context),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
