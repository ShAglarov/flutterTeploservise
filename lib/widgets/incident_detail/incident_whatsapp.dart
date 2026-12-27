import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/permission_key.dart';
import '../../models/whatsapp_broadcast_models.dart';
import '../../providers/connectivity_provider.dart';
import '../../services/incident_whatsapp.dart';
import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../../services/whatsapp_broadcast_service.dart';
import '../../utils/error_message_mapper.dart';
import '../../utils/ru_phone_formatter.dart';
import '../ios_ui.dart';

const _notice =
    'Новые сообщения и вложения видны в чате инцидента и всем активным '
    'контактам и группам WhatsApp. В подписи жителя будут дом и квартира, '
    'если адрес неизвестен — телефон. У внешнего контакта видны имя или роль и номер.';

const _routing =
    'Если номер или группа участвуют в нескольких инцидентах, ответ с цитатой '
    'попадёт в исходный чат. Без цитаты — в активный чат с самой недавней '
    'перепиской. Если переписки не было, выберем последнюю привязку.\n\n'
    'Фото, видео, голосовые сообщения и документы до 20 МБ передаются в обе стороны.';

const _closed =
    'Инцидент закрыт. Обмен приостановлен до повторного открытия. '
    'Настройки сохраняются.';

class IncidentWhatsappButton extends ConsumerWidget {
  const IncidentWhatsappButton({
    super.key,
    required this.incidentId,
    this.compact = false,
  });

  final int incidentId;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final org = ref.watch(currentOrganizationProvider);
    final rights = ref.watch(permissionStateProvider);
    if (org == null ||
        incidentId <= 0 ||
        !canReadIncidentWhatsapp(rights) ||
        ref.watch(isOfflineProvider)) {
      return const SizedBox.shrink();
    }
    final scope = (
      incident: incidentId,
      org: org,
      session: ref.watch(tenantSessionProvider),
    );
    final result = ref.watch(incidentWhatsappProvider(scope));
    final settings = result.value;
    final count = settings?.activeCount ?? 0;
    final active = settings?.enabled == true && !settings!.closed && count > 0;
    if (!active &&
        (!canManageIncidentWhatsapp(rights) || settings?.canManage == false)) {
      return const SizedBox.shrink();
    }
    final status = switch (settings) {
      null => result.hasError ? 'Ошибка' : '…',
      _ when settings.closed => 'Пауза',
      _ when !settings.enabled => 'Выкл.',
      _ => compact ? '$count' : 'Вкл. · Активных $count',
    };
    final colors = Theme.of(context).colorScheme;
    final color = result.hasError
        ? colors.error
        : active
        ? (colors.brightness == Brightness.dark
              ? Colors.greenAccent.shade100
              : Colors.green.shade800)
        : colors.onSurfaceVariant;
    return Tooltip(
      message: 'Синхронизация WhatsApp · $status',
      child: TextButton(
        key: const Key('incident_whatsapp'),
        style: TextButton.styleFrom(
          foregroundColor: color,
          backgroundColor: color.withAlpha(20),
          padding: const EdgeInsets.symmetric(horizontal: 9),
          minimumSize: const Size(40, 32),
        ),
        onPressed: () {
          ref.invalidate(incidentWhatsappProvider(scope));
          showModalBottomSheet<void>(
            context: context,
            useSafeArea: true,
            isScrollControlled: true,
            constraints: const BoxConstraints(maxWidth: 560),
            builder: (_) => _Panel(scope),
          );
        },
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: compact ? 104 : 260),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  settings?.enabled == false || settings?.closed == true
                      ? Icons.sync_disabled_rounded
                      : Icons.sync_rounded,
                  size: 16,
                ),
                const SizedBox(width: 4),
                Text('WhatsApp · $status'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Panel extends ConsumerStatefulWidget {
  const _Panel(this.scope);
  final IncidentWhatsappScope scope;

  @override
  ConsumerState<_Panel> createState() => _PanelState();
}

class _PanelState extends ConsumerState<_Panel> {
  final _scroll = ScrollController();
  bool _busy = false;
  _Source? _adding;
  String? _error;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _save(Future<void> Function(IncidentWhatsapp) change) async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await change(ref.read(incidentWhatsappProvider(widget.scope).notifier));
      _adding = null;
    } catch (error) {
      _error = ErrorMessageMapper.map(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm(
    String title,
    String description,
    String action,
    Future<void> Function(IncidentWhatsapp) change,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (confirmed == true) await _save(change);
  }

  @override
  Widget build(BuildContext context) {
    final provider = incidentWhatsappProvider(widget.scope);
    final result = ref.watch(provider);
    final settings = result.value;
    final rights = ref.watch(permissionStateProvider);
    final manage =
        settings?.canManage == true && canManageIncidentWhatsapp(rights);
    final residents =
        settings?.canSearchResidents == true &&
        rights.hasPermission(PermissionKey.residentRead);
    final picking =
        _adding != null &&
        manage &&
        (_adding != _Source.residents || residents);
    final loading = _busy || result.isLoading;
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF5AC8FA) : colors.primary;
    final subInk = Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.2)!;
    final noteInk = Color.lerp(
      colors.onSurface,
      colors.onSurfaceVariant,
      0.14,
    )!;
    final cardBg = colors.onSurface.withAlpha(isDark ? 12 : 6);
    final cardBorder = isDark
        ? Colors.white.withAlpha(32)
        : Colors.black.withAlpha(22);
    final scrollView = SingleChildScrollView(
      key: ValueKey(picking),
      controller: picking ? null : _scroll,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IosSheetHeader(
            title: 'WhatsApp',
            subtitle: 'Инцидент №${widget.scope.incident}',
            icon: Icons.sync_rounded,
            closeEnabled: !_busy,
          ),
          if (loading) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (result.hasError)
                  _loadErrorCard(
                    context,
                    result.error!,
                    () => ref.invalidate(provider),
                  )
                else if (settings == null && !loading)
                  Text(
                    ref.watch(isOfflineProvider)
                        ? 'Для настроек WhatsApp нужен интернет.'
                        : 'Нет доступа к настройкам.',
                  )
                else if (settings != null) ...[
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        _error!,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                  if (picking)
                    _Picker(
                      scope: widget.scope,
                      source: _adding!,
                      participants: settings.participants,
                      busy: loading,
                      cancel: () => setState(() {
                        _adding = null;
                        _error = null;
                      }),
                      select: (label, target) => _confirm(
                        'Подключить к инциденту?',
                        [
                          label,
                          _notice,
                          if (settings.closed)
                            _closed
                          else if (!settings.enabled)
                            'Синхронизация пока выключена.',
                        ].join('\n\n'),
                        'Подключить',
                        (api) => api.attach(target),
                      ),
                    )
                  else ...[
                    if (settings.closed) ...[
                      _closedPauseBanner(context),
                      const SizedBox(height: 10),
                    ],
                    Container(
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: settings.closed
                              ? (isDark
                                    ? const Color(0xFFFFBC52).withAlpha(64)
                                    : const Color(0xFFB45309).withAlpha(56))
                              : cardBorder,
                        ),
                      ),
                      child: ListTileTheme.merge(
                        horizontalTitleGap: 6,
                        child: SwitchListTile.adaptive(
                          key: const Key('whatsapp_sync'),
                          contentPadding: const EdgeInsets.fromLTRB(
                            10,
                            0,
                            6,
                            0,
                          ),
                          visualDensity: const VisualDensity(horizontal: -2),
                          title: settings.closed
                              ? Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    const Text(
                                      'Синхронизация',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    _pauseChip(context, 'Пауза'),
                                  ],
                                )
                              : const Text(
                                  'Синхронизация',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              settings.closed
                                  ? (settings.enabled
                                        ? 'Сохранённая настройка, включится при открытии'
                                        : 'Обмен сообщениями остановлен в обе стороны')
                                  : settings.enabled
                                  ? 'Активных участников и групп · ${settings.activeCount}'
                                  : 'Обмен сообщениями остановлен в обе стороны',
                              style: TextStyle(color: subInk, height: 1.35),
                            ),
                          ),
                          value: settings.enabled,
                          onChanged: !manage || loading
                              ? null
                              : (value) =>
                                    _save((api) => api.setEnabled(value)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primary.withAlpha(isDark ? 20 : 12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: colors.primary.withAlpha(isDark ? 68 : 48),
                        ),
                      ),
                      child: Text(
                        _notice,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurface,
                          height: 1.4,
                        ),
                      ),
                    ),
                    if (manage) ...[
                      const SizedBox(height: 14),
                      for (final source in _Source.values)
                        if (source != _Source.residents || residents)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _addButton(
                              source,
                              loading,
                              accent: accent,
                              subInk: subInk,
                              cardBorder: cardBorder,
                            ),
                          ),
                      if (settings.participants.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        for (final p in settings.participants)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _participant(
                              p,
                              loading,
                              syncActive: settings.enabled && !settings.closed,
                              paused: settings.closed && p.enabled,
                              subInk: subInk,
                            ),
                          ),
                      ],
                    ],
                    const SizedBox(height: 6),
                    _routingCard(
                      context,
                      cardBg: cardBg,
                      cardBorder: cardBorder,
                      noteInk: noteInk,
                      subInk: subInk,
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: picking
            ? scrollView
            : Scrollbar(
                controller: _scroll,
                thumbVisibility: true,
                child: scrollView,
              ),
      ),
    );
  }

  Widget _loadErrorCard(
    BuildContext context,
    Object error,
    VoidCallback retry,
  ) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final errAccent = isDark ? const Color(0xFFFF7B72) : colors.error;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.error.withAlpha(isDark ? 24 : 14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.error.withAlpha(isDark ? 96 : 76),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: colors.error.withAlpha(isDark ? 42 : 24),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.error_outline_rounded,
                  size: 20,
                  color: errAccent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    ErrorMessageMapper.map(error),
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      height: 1.38,
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: retry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Повторить'),
          ),
        ],
      ),
    );
  }

  Widget _pauseChip(BuildContext context, String label) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final warnAccent = isDark
        ? const Color(0xFFFFBC52)
        : const Color(0xFFB45309);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: warnAccent.withAlpha(isDark ? 34 : 20),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: warnAccent.withAlpha(isDark ? 96 : 80),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.pause_rounded, size: 13, color: warnAccent),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.2,
                color: warnAccent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _closedPauseBanner(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final warnAccent = isDark
        ? const Color(0xFFFFBC52)
        : const Color(0xFFB45309);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warnAccent.withAlpha(isDark ? 28 : 16),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: warnAccent.withAlpha(isDark ? 115 : 92),
          width: 1.1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: warnAccent.withAlpha(isDark ? 42 : 24),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.pause_circle_outline_rounded,
              size: 20,
              color: warnAccent,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Обмен на паузе',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    color: warnAccent,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _closed,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.38,
                    color: colors.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _routingCard(
    BuildContext context, {
    required Color cardBg,
    required Color cardBorder,
    required Color noteInk,
    required Color subInk,
  }) {
    final parts = _routing.split('\n\n');
    final icons = [Icons.reply_rounded, Icons.attach_file_rounded];
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: noteInk, height: 1.4);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < parts.length; i++) ...[
            if (i > 0)
              Divider(height: 18, thickness: 0.75, color: cardBorder),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    icons[i < icons.length ? i : icons.length - 1],
                    size: 16,
                    color: subInk,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(parts[i], style: style)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _addButton(
    _Source source,
    bool loading, {
    required Color accent,
    required Color subInk,
    required Color cardBorder,
  }) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final isDialogs = source == _Source.dialogs;
    final onPressed = loading
        ? null
        : () => setState(() {
            _error = null;
            _adding = source;
          });
    final bg = isDialogs
        ? colors.onSurface.withAlpha(isDark ? 10 : 5)
        : colors.primary.withAlpha(isDark ? 24 : 14);
    final border = isDialogs
        ? cardBorder
        : colors.primary.withAlpha(isDark ? 72 : 56);
    final iconBg = isDialogs
        ? colors.onSurface.withAlpha(isDark ? 20 : 12)
        : colors.primary.withAlpha(isDark ? 38 : 24);
    final iconColor = loading
        ? colors.onSurface.withAlpha(100)
        : isDialogs
        ? subInk
        : accent;
    final labelColor = loading
        ? colors.onSurface.withAlpha(110)
        : colors.onSurface;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: bg,
        disabledBackgroundColor: colors.onSurface.withAlpha(8),
        foregroundColor: labelColor,
        side: BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        minimumSize: const Size(double.infinity, 48),
        alignment: Alignment.centerLeft,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Icon(source.icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              source.title,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: isDialogs ? FontWeight.w500 : FontWeight.w600,
                height: 1.25,
                color: labelColor,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: loading ? colors.onSurface.withAlpha(80) : subInk,
          ),
        ],
      ),
    );
  }

  Widget _participant(
    WhatsappParticipant p,
    bool loading, {
    required bool syncActive,
    bool paused = false,
    required Color subInk,
  }) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final phone = formatRuPhoneDisplay(p.phone);
    final label = p.isGroup ? 'Группа' : phone;
    final title = p.name == p.phone ? phone : p.name;
    final active = p.enabled && syncActive;
    final activeGreen = isDark
        ? const Color(0xFF34D399)
        : const Color(0xFF15803D);
    final cardBg = active
        ? activeGreen.withAlpha(isDark ? 22 : 14)
        : colors.onSurface.withAlpha(isDark ? 14 : 6);
    final cardBorder = active
        ? activeGreen.withAlpha(isDark ? 92 : 76)
        : (isDark ? Colors.white.withAlpha(36) : Colors.black.withAlpha(24));
    final badgeBg = active
        ? activeGreen.withAlpha(isDark ? 36 : 24)
        : colors.onSurface.withAlpha(isDark ? 22 : 14);
    final badgeIcon = active ? activeGreen : subInk;

    final avatar = Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: badgeBg,
        borderRadius: BorderRadius.circular(9),
      ),
      alignment: Alignment.center,
      child: Icon(
        p.isGroup
            ? Icons.groups_rounded
            : p.residentId != null
            ? Icons.home_outlined
            : Icons.person_outline_rounded,
        size: 20,
        color: badgeIcon,
      ),
    );

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        if (label.isNotEmpty && label != title || paused)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (label.isNotEmpty && label != title)
                  Text(
                    label,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: subInk),
                  ),
                if (paused) _pauseChip(context, 'На паузе'),
              ],
            ),
          ),
        if (p.error?.isNotEmpty == true)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              p.error!,
              style: TextStyle(color: colors.error, fontSize: 12.5),
            ),
          ),
      ],
    );

    final toggle = Switch.adaptive(
      key: ValueKey('whatsapp_participant_${p.id}'),
      value: p.enabled,
      onChanged: loading
          ? null
          : (value) => _save((api) => api.setEnabled(value, participantId: p.id)),
    );

    final detach = IconButton(
      tooltip: 'Открепить',
      icon: const Icon(Icons.link_off_rounded),
      onPressed: loading
          ? null
          : () => _confirm(
              'Открепить от инцидента?',
              [
                title,
                if (label != title) label,
                '\nИстория чата сохранится.',
              ].join('\n'),
              'Открепить',
              (api) => api.detach(p.id),
            ),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cardBorder),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          final compact = box.maxWidth < 330 * scale;
          if (!compact) {
            return Row(
              children: [
                avatar,
                const SizedBox(width: 10),
                Expanded(child: info),
                const SizedBox(width: 6),
                toggle,
                detach,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(padding: const EdgeInsets.only(top: 1), child: avatar),
                  const SizedBox(width: 10),
                  Expanded(child: info),
                ],
              ),
              const SizedBox(height: 6),
              Divider(height: 1, thickness: 0.75, color: cardBorder),
              const SizedBox(height: 2),
              Row(
                children: [
                  toggle,
                  const Spacer(),
                  detach,
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Failure extends StatelessWidget {
  const _Failure(this.error, this.retry);
  final Object error;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(ErrorMessageMapper.map(error)),
      TextButton(onPressed: retry, child: const Text('Повторить')),
    ],
  );
}

final _dialogs = FutureProvider.autoDispose.family<WhatsappDialogsPage, String>(
  (ref, query) async {
    if (query.isNotEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!ref.mounted) return const WhatsappDialogsPage();
    }
    return ref
        .watch(whatsappBroadcastServiceProvider)
        .listDialogs(filter: 'all', residentsOnly: false, search: query);
  },
  retry: (_, _) => null,
);

final _groups = FutureProvider.autoDispose<WhatsappGroupsPage>(
  (ref) => ref.watch(whatsappBroadcastServiceProvider).listGroups(),
  retry: (_, _) => null,
);

enum _Source {
  residents('Прикрепить жильца', Icons.home_outlined),
  phone('Подключить номер WhatsApp', Icons.add_call),
  groups('Подключить группу WhatsApp', Icons.group_add_outlined),
  dialogs('Выбрать из диалогов WhatsApp', Icons.forum_outlined);

  const _Source(this.title, this.icon);
  final String title;
  final IconData icon;
}

class _Picker extends ConsumerStatefulWidget {
  const _Picker({
    required this.scope,
    required this.source,
    required this.participants,
    required this.busy,
    required this.cancel,
    required this.select,
  });
  final IncidentWhatsappScope scope;
  final _Source source;
  final List<WhatsappParticipant> participants;
  final bool busy;
  final VoidCallback cancel;
  final void Function(String, Map<String, Object>) select;

  @override
  ConsumerState<_Picker> createState() => _PickerState();
}

class _PickerState extends ConsumerState<_Picker> {
  String _query = '';
  final _phone = TextEditingController();
  final _name = TextEditingController();
  String? _phoneError;
  bool _syncing = false;
  WhatsappGroupsPage? _syncedGroups;
  String? _syncError;

  Future<void> _syncGroups() async {
    if (_syncing || widget.busy) return;
    setState(() {
      _syncing = true;
      _syncError = null;
    });
    try {
      _syncedGroups = await ref
          .read(whatsappBroadcastServiceProvider)
          .syncGroups();
    } catch (error) {
      _syncError = ErrorMessageMapper.map(error);
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  bool _attached(String phone) => widget.participants.any(
    (p) => p.phone != null && p.phone == normalizeRuPhoneForApi(phone),
  );

  void _manual() {
    final raw = _phone.text.trim();
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    final error = _IncidentPhoneFormatter.inputError(raw);
    if (error != null || digits.length != 11 || !digits.startsWith('7')) {
      setState(() => _phoneError = error ?? 'Укажите полный номер телефона');
      return;
    }
    if (_attached(raw)) {
      setState(() => _phoneError = 'Номер уже прикреплён');
      return;
    }
    final name = _name.text.trim();
    final phone = normalizeRuPhoneForApi(raw)!;
    widget.select([if (name.isNotEmpty) name, phone].join('\n'), {
      'phone': phone,
      if (name.isNotEmpty) 'name': name,
    });
  }

  @override
  Widget build(BuildContext context) {
    final residents = incidentWhatsappResidentsProvider((
      scope: widget.scope,
      query: _query,
    ));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: widget.busy ? null : widget.cancel,
            icon: const Icon(Icons.arrow_back_rounded),
            label: const Text('К настройкам'),
          ),
        ),
        Text(
          widget.source.title,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        if (widget.source == _Source.phone)
          _phoneForm(context)
        else ...[
          TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              labelText: switch (widget.source) {
                _Source.groups => 'Название группы',
                _Source.residents => 'Адрес, ФИО или телефон',
                _ => 'Имя или телефон',
              },
            ),
            onChanged: (value) => setState(() => _query = value.trim()),
          ),
          const SizedBox(height: 8),
          if (widget.source == _Source.residents)
            _results(
              ref.watch(residents),
              () => ref.invalidate(residents),
              (r) => _residentItem(
                r.name,
                [
                  if (r.address.isNotEmpty) r.address,
                  if (r.apartment.isNotEmpty) 'кв. ${r.apartment}',
                ].join(', '),
                formatRuPhoneDisplay(r.phone),
                _attached(r.phone) ||
                    widget.participants.any((p) => p.residentId == r.id),
                {'resident_id': r.id},
              ),
            )
          else if (widget.source == _Source.groups) ...[
            _groupsRefreshButton(context),
            const SizedBox(height: 10),
            if (_syncing) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
            ],
            if (_syncError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _syncError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            _results(
              (_syncedGroups == null
                      ? ref.watch(_groups)
                      : AsyncData(_syncedGroups!))
                  .whenData(
                    (page) => page.items
                        .where(
                          (g) => g.subject.toLowerCase().contains(
                            _query.toLowerCase(),
                          ),
                        )
                        .toList(),
                  ),
              () => ref.invalidate(_groups),
              (g) {
                final label = g.subject.trim().isEmpty
                    ? 'Группа WhatsApp'
                    : g.subject;
                return _groupItem(
                  label,
                  'Участников · ${g.participantsCount}',
                  widget.participants.any((p) => p.groupId == g.id),
                  {'group_id': g.id},
                );
              },
            ),
          ] else
            _results(
              ref.watch(_dialogs(_query)).whenData((page) => page.items),
              () => ref.invalidate(_dialogs(_query)),
              (d) {
                final phone = d.phoneDisplay ?? formatRuPhoneDisplay(d.phone);
                final name = d.contactName?.trim() ?? '';
                final address = d.address?.trim() ?? '';
                return _dialogItem(
                  name.isEmpty ? phone : name,
                  name.isNotEmpty ? phone : '',
                  address,
                  _attached(
                    d.canonicalPhone.isEmpty ? d.phone : d.canonicalPhone,
                  ),
                  {'conversation_id': d.id},
                );
              },
            ),
        ],
      ],
    );
  }

  Widget _phoneForm(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final labelInk = Color.lerp(
      colors.onSurface,
      colors.onSurfaceVariant,
      0.08,
    )!;
    final subInk = Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.45)!;
    final hintInk = isDark
        ? const Color(0xFF8E96AC)
        : const Color(0xFF636368);
    final labelStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: labelInk,
    );
    final hintStyle =
        (theme.inputDecorationTheme.hintStyle ?? const TextStyle()).copyWith(
          color: hintInk,
          fontWeight: FontWeight.w400,
        );
    final fieldPadding = const EdgeInsets.symmetric(
      horizontal: 14,
      vertical: 10,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: colors.primary.withAlpha(isDark ? 20 : 12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colors.primary.withAlpha(isDark ? 68 : 48),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.info_outline_rounded,
                  size: 17,
                  color: isDark ? const Color(0xFF5AC8FA) : colors.primary,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Text(
                    'Можно подключить мастера или другого человека, даже если его нет в списке жильцов.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 13.5,
                      color: colors.onSurface,
                      height: 1.32,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text('Телефон WhatsApp', style: labelStyle),
        const SizedBox(height: 4),
        TextField(
          controller: _phone,
          inputFormatters: const [_IncidentPhoneFormatter()],
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            hintText: '+7 (988) 000-00-00',
            hintStyle: hintStyle,
            contentPadding: fieldPadding,
            isDense: true,
            errorText: _phoneError,
            errorMaxLines: 3,
          ),
          onChanged: (value) {
            final error = _IncidentPhoneFormatter.inputError(value);
            if (_phoneError != error) setState(() => _phoneError = error);
          },
        ),
        const SizedBox(height: 10),
        Text('Имя / роль (необязательно)', style: labelStyle),
        const SizedBox(height: 4),
        TextField(
          controller: _name,
          maxLength: 255,
          decoration: InputDecoration(
            hintText: 'Мастер по лифтам',
            hintStyle: hintStyle,
            contentPadding: fieldPadding,
            isDense: true,
            counterStyle: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: subInk,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: widget.busy ? null : _manual,
          child: const Text('Добавить номер'),
        ),
      ],
    );
  }

  Widget _results<T>(
    AsyncValue<List<T>> items,
    VoidCallback retry,
    Widget Function(T) row,
  ) => items.when(
    error: (error, _) => _Failure(error, retry),
    loading: () => const LinearProgressIndicator(),
    data: (items) => items.isEmpty
        ? const Center(child: Text('Ничего не найдено'))
        : ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .43,
            ),
            child: ListView.builder(
              shrinkWrap: true,
              primary: false,
              itemCount: items.length,
              itemBuilder: (_, i) => row(items[i]),
            ),
          ),
  );

  Widget _residentItem(
    String title,
    String address,
    String phone,
    bool linked,
    Map<String, Object> data,
  ) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF5AC8FA) : colors.primary;
    final activeGreen = isDark
        ? const Color(0xFF5CE07F)
        : const Color(0xFF15803D);
    final addrInk = Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.14)!;
    final subInk = Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.2)!;
    final disabled = linked || widget.busy || _syncing;
    final titleInk = linked
        ? Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.2)!
        : colors.onSurface;
    final cardBg = linked
        ? activeGreen.withAlpha(isDark ? 16 : 10)
        : colors.onSurface.withAlpha(isDark ? 12 : 5);
    final cardBorder = linked
        ? activeGreen.withAlpha(isDark ? 72 : 56)
        : (isDark ? Colors.white.withAlpha(38) : Colors.black.withAlpha(24));
    final phoneBg = colors.onSurface.withAlpha(isDark ? 18 : 10);
    final phoneBorder = colors.onSurface.withAlpha(isDark ? 34 : 22);
    final fullSubtitle = [
      if (address.isNotEmpty) address,
      if (phone.isNotEmpty) phone,
    ].join('\n');

    final hasDetails = address.isNotEmpty || phone.isNotEmpty || linked;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(12, 6, 10, 6),
          horizontalTitleGap: 10,
          title: Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.28,
              color: titleInk,
            ),
          ),
          subtitle: hasDetails
              ? Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (address.isNotEmpty)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(
                                Icons.home_outlined,
                                size: 15,
                                color: subInk,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                address,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  height: 1.32,
                                  color: addrInk,
                                ),
                              ),
                            ),
                          ],
                        ),
                      if (phone.isNotEmpty || linked)
                        Padding(
                          padding: EdgeInsets.only(
                            top: address.isNotEmpty ? 6 : 0,
                          ),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 5,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (phone.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: phoneBg,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: phoneBorder,
                                      width: 0.75,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.phone_outlined,
                                        size: 14,
                                        color: subInk,
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          phone,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            height: 1.25,
                                            color: colors.onSurface,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (linked)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: activeGreen.withAlpha(
                                      isDark ? 34 : 22,
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: activeGreen.withAlpha(
                                        isDark ? 88 : 74,
                                      ),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.check_rounded,
                                        size: 14,
                                        color: activeGreen,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          'Уже прикреплён',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            height: 1.25,
                                            color: activeGreen,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                )
              : null,
          trailing: linked
              ? null
              : Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: colors.primary.withAlpha(isDark ? 38 : 22),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.primary.withAlpha(isDark ? 92 : 70),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.add_rounded,
                    size: 20,
                    color: disabled ? colors.onSurface.withAlpha(90) : accent,
                  ),
                ),
          enabled: !disabled,
          onTap: () => widget.select(
            [title, if (fullSubtitle.isNotEmpty) fullSubtitle].join('\n'),
            data,
          ),
        ),
      ),
    );
  }

  Widget _groupsRefreshButton(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final disabled = _syncing || widget.busy;
    final accent = isDark ? const Color(0xFF5AC8FA) : colors.primary;
    return OutlinedButton(
      onPressed: disabled ? null : _syncGroups,
      style: OutlinedButton.styleFrom(
        backgroundColor: colors.primary.withAlpha(isDark ? 20 : 10),
        disabledBackgroundColor: colors.onSurface.withAlpha(8),
        foregroundColor: accent,
        side: BorderSide(
          color: colors.primary.withAlpha(isDark ? 68 : 50),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        minimumSize: const Size(double.infinity, 46),
        alignment: Alignment.centerLeft,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: colors.primary.withAlpha(isDark ? 36 : 22),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.refresh_rounded,
              size: 18,
              color: disabled ? colors.onSurface.withAlpha(100) : accent,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Обновить группы из WhatsApp',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                height: 1.25,
                color: disabled ? colors.onSurface.withAlpha(110) : accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _groupItem(
    String title,
    String subtitle,
    bool linked,
    Map<String, Object> data,
  ) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF5AC8FA) : colors.primary;
    final activeGreen = isDark
        ? const Color(0xFF5CE07F)
        : const Color(0xFF15803D);
    final subInk = Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.18)!;
    final disabled = linked || widget.busy || _syncing;
    final titleInk = linked
        ? Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.2)!
        : colors.onSurface;
    final cardBg = linked
        ? activeGreen.withAlpha(isDark ? 16 : 10)
        : colors.onSurface.withAlpha(isDark ? 12 : 5);
    final cardBorder = linked
        ? activeGreen.withAlpha(isDark ? 72 : 56)
        : (isDark ? Colors.white.withAlpha(36) : Colors.black.withAlpha(24));

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(12, 4, 10, 4),
          title: Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.28,
              color: titleInk,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Wrap(
              spacing: 8,
              runSpacing: 5,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.25,
                      color: subInk,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                if (linked)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: activeGreen.withAlpha(isDark ? 34 : 22),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: activeGreen.withAlpha(isDark ? 88 : 74),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_rounded, size: 14, color: activeGreen),
                        const SizedBox(width: 4),
                        Text(
                          'Уже подключена',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                            color: activeGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          trailing: linked
              ? null
              : Icon(
                  Icons.add_circle_outline_rounded,
                  size: 22,
                  color: disabled ? colors.onSurface.withAlpha(90) : accent,
                ),
          enabled: !disabled,
          onTap: () => widget.select(
            [
              'Группа WhatsApp',
              title,
              if (subtitle.isNotEmpty) subtitle,
            ].join('\n'),
            data,
          ),
        ),
      ),
    );
  }

  Widget _dialogItem(
    String title,
    String phone,
    String address,
    bool linked,
    Map<String, Object> data,
  ) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF5AC8FA) : colors.primary;
    final activeGreen = isDark
        ? const Color(0xFF5CE07F)
        : const Color(0xFF15803D);
    final addrInk = Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.14)!;
    final subInk = Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.2)!;
    final disabled = linked || widget.busy || _syncing;
    final titleInk = linked
        ? Color.lerp(colors.onSurface, colors.onSurfaceVariant, 0.2)!
        : colors.onSurface;
    final cardBg = linked
        ? activeGreen.withAlpha(isDark ? 16 : 10)
        : colors.onSurface.withAlpha(isDark ? 12 : 5);
    final cardBorder = linked
        ? activeGreen.withAlpha(isDark ? 72 : 56)
        : (isDark ? Colors.white.withAlpha(38) : Colors.black.withAlpha(24));
    final phoneBg = colors.onSurface.withAlpha(isDark ? 18 : 10);
    final phoneBorder = colors.onSurface.withAlpha(isDark ? 34 : 22);
    final fullSubtitle = [
      if (phone.isNotEmpty) phone,
      if (address.isNotEmpty) address,
    ].join('\n');
    final hasDetails = phone.isNotEmpty || address.isNotEmpty || linked;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(12, 2, 10, 2),
          visualDensity: const VisualDensity(vertical: -2),
          horizontalTitleGap: 10,
          title: Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.24,
              color: titleInk,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          subtitle: hasDetails
              ? Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (phone.isNotEmpty || linked)
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (phone.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: phoneBg,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: phoneBorder,
                                    width: 0.75,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.phone_outlined,
                                      size: 14,
                                      color: subInk,
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        phone,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                          height: 1.22,
                                          color: colors.onSurface,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (linked)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: activeGreen.withAlpha(
                                    isDark ? 34 : 22,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: activeGreen.withAlpha(
                                      isDark ? 88 : 74,
                                    ),
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.check_rounded,
                                      size: 14,
                                      color: activeGreen,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        'Уже подключён',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          height: 1.22,
                                          color: activeGreen,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      if (address.isNotEmpty)
                        Padding(
                          padding: EdgeInsets.only(
                            top: phone.isNotEmpty || linked ? 5 : 0,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Icon(
                                  Icons.home_outlined,
                                  size: 15,
                                  color: subInk,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  address,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.28,
                                    color: addrInk,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                )
              : null,
          trailing: linked
              ? null
              : Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: colors.primary.withAlpha(isDark ? 38 : 22),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.primary.withAlpha(isDark ? 92 : 70),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.add_rounded,
                    size: 20,
                    color: disabled ? colors.onSurface.withAlpha(90) : accent,
                  ),
                ),
          enabled: !disabled,
          onTap: () => widget.select(
            [title, if (fullSubtitle.isNotEmpty) fullSubtitle].join('\n'),
            data,
          ),
        ),
      ),
    );
  }
}

class _IncidentPhoneFormatter extends RuPhoneInputFormatter {
  const _IncidentPhoneFormatter();

  static String? inputError(String text) {
    final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return null;
    if (digits.length > (digits.startsWith('9') ? 10 : 11)) {
      return 'Слишком много цифр в номере';
    }
    if (!RegExp(r'^[789]').hasMatch(digits)) {
      return 'Начните номер с +7, 8 или 9';
    }
    return null;
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // При вводе «+», «7», «9» не дублируем код страны после первого символа.
    if (oldValue.text.isEmpty && newValue.text == '+') return newValue;
    // Не обрезаем лишние цифры до чужого, но формально подходящего номера.
    if (inputError(newValue.text) != null) return newValue;
    if (inputError(oldValue.text) != null ||
        (newValue.text.length < oldValue.text.length - 1 &&
            newValue.text.isNotEmpty)) {
      oldValue = TextEditingValue.empty;
    }
    return super.formatEditUpdate(oldValue, newValue);
  }
}
