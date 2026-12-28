import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../database/offline_identity.dart';
import '../providers/connectivity_provider.dart';
import '../providers/work_location_requests.dart';
import '../services/work_location_service.dart';
import '../utils/platform_info.dart';

const _days = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
const _zones = {
  'Europe/Kaliningrad': 'Калининград',
  'Europe/Moscow': 'Москва',
  'Europe/Samara': 'Самара',
  'Asia/Yekaterinburg': 'Екатеринбург',
  'Asia/Omsk': 'Омск',
  'Asia/Krasnoyarsk': 'Красноярск',
  'Asia/Irkutsk': 'Иркутск',
  'Asia/Yakutsk': 'Якутск',
  'Asia/Vladivostok': 'Владивосток',
  'Asia/Magadan': 'Магадан',
  'Asia/Kamchatka': 'Камчатка',
};

String _pad(int n) => n.toString().padLeft(2, '0');
String _clock(int minute) => '${_pad(minute ~/ 60)}:${_pad(minute % 60)}';
String workLocationTime(DateTime time) {
  final date = time.toLocal();
  return '${_pad(date.day)}.${_pad(date.month)} в ${_clock(date.hour * 60 + date.minute)}:${_pad(date.second)}';
}

String _message(Object error) => error is WorkLocationException
    ? error.message
    : 'Нет связи с сервером. Проверьте подключение и повторите попытку.';

String workScheduleLabel(WorkLocationPolicy policy) {
  final days = policy.weekdays
      .where((day) => day >= 1 && day <= 7)
      .map((day) => _days[day - 1])
      .join(', ');
  final overnight = policy.endMinute < policy.startMinute
      ? ' следующего дня'
      : '';
  return '$days с ${_clock(policy.startMinute)} до ${_clock(policy.endMinute)}$overnight. '
      'Часовой пояс — ${_zones[policy.timezone] ?? policy.timezone}.';
}

final myWorkLocationProvider = FutureProvider.autoDispose<WorkLocationState>((
  ref,
) {
  final account = ref.watch(offlineIdentityProvider);
  if (account.user == null || account.org == null || ref.watch(isOfflineProvider)) {
    return const WorkLocationState();
  }
  // Обновляем и скрытую строку, если администратор изменил график,
  // пока сотрудник был вне приложения.
  final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(lifecycle.dispose);
  return ref.watch(workLocationServiceProvider).status();
});

/// Сотрудник видит рабочий график и состояние разрешения на своём телефоне.
class WorkLocationInfoPanel extends ConsumerStatefulWidget {
  const WorkLocationInfoPanel({super.key});

  @override
  ConsumerState<WorkLocationInfoPanel> createState() =>
      _WorkLocationInfoPanelState();
}

class _WorkLocationInfoPanelState extends ConsumerState<WorkLocationInfoPanel> {
  String? _error;
  bool _busy = false;

  void _refresh() {
    if (mounted && !_busy) {
      setState(() => _error = null);
      ref.invalidate(myWorkLocationProvider);
    }
  }

  Future<void> _openSettings() async {
    bool opened = false;
    try {
      opened = await Geolocator.openAppSettings();
    } catch (_) {
      // Некоторые версии ОС не поддерживают прямую ссылку в настройки.
    }
    if (!opened && mounted) {
      setState(
        () => _error =
            'В настройках телефона выберите Pulse и проверьте доступ к геопозиции.',
      );
    }
  }

  Future<void> _permission() async {
    final session = ref.read(offlineIdentityProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(workLocationServiceProvider).requestPermission();
      if (mounted) ref.invalidate(myWorkLocationProvider);
    } catch (error) {
      if (mounted && ref.read(offlineIdentityProvider) == session) {
        setState(() => _error = _message(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final response = ref.watch(myWorkLocationProvider);
    final status = response.asData?.value;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final isCompact = MediaQuery.sizeOf(context).width < 460;

    final titleInk = dark ? const Color(0xFFF1F5F9) : const Color(0xFF111827);
    final secondaryInk = dark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    final actionAccent = dark
        ? const Color(0xFF81C9FF)
        : const Color(0xFF005FCC);
    final scheduleBg = dark
        ? const Color(0xFF1F2A3F)
        : const Color(0xFFF0F6FF);
    final scheduleBorder = dark
        ? const Color(0xFF60A5FA).withAlpha(88)
        : const Color(0xFFBFDBFE);
    final auditBg = dark ? const Color(0xFF1E2638) : const Color(0xFFF8FAFC);
    final auditBorder = dark
        ? Colors.white.withAlpha(34)
        : const Color(0xFFE2E8F0);
    final dividerColor = dark
        ? Colors.white.withAlpha(28)
        : const Color(0xFFE2E8F0);
    final successInk = dark
        ? const Color(0xFF6EE7B7)
        : const Color(0xFF0B6B60);
    final warnInk = dark ? const Color(0xFFFDBA74) : const Color(0xFF9A4700);
    final errorInk = dark ? const Color(0xFFFCA5A5) : const Color(0xFFB71C1C);

    final primaryActionBg = dark
        ? const Color(0xFF1B2B44)
        : const Color(0xFFF0F6FF);
    final primaryActionStyle = OutlinedButton.styleFrom(
      foregroundColor: actionAccent,
      backgroundColor: primaryActionBg,
      side: BorderSide(color: actionAccent.withAlpha(dark ? 155 : 130)),
      minimumSize: const Size(double.infinity, 46),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: theme.textTheme.labelLarge?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    );
    final secondaryActionStyle = TextButton.styleFrom(
      foregroundColor: actionAccent,
      minimumSize: const Size(double.infinity, 44),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      textStyle: theme.textTheme.labelLarge?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    );

    return Padding(
      padding: EdgeInsets.all(isCompact ? 14 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_busy || response.isLoading) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 12),
          ],
          if (response.hasError) ...[
            Text(
              _message(response.error!),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: errorInk,
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (status != null && !status.enabled) ...[
            Text(
              'Передача геопозиции отключена.',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: secondaryInk,
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (status != null && status.enabled) ...[
            Container(
              padding: EdgeInsets.all(isCompact ? 12 : 14),
              decoration: BoxDecoration(
                color: scheduleBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheduleBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 18,
                        color: actionAccent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Рабочее время',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                            color: titleInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    workScheduleLabel(status),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                      color: titleInk,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Администратор, начальник участка или диспетчер вашей организации '
              'с доступом к сотрудникам может запросить геопозицию по этому графику. '
              'Телефон передаёт одну точку в ответ на каждый запрос, в том числе в фоне. '
              'Её видит только запросивший сотрудник до двух минут и не дольше смены.',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 13.5,
                height: 1.42,
                color: secondaryInk,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: isCompact ? 12 : 14,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: auditBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: auditBorder),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.history_rounded,
                      size: 17,
                      color: status.lastRequestedAt == null
                          ? secondaryInk
                          : actionAccent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: status.lastRequestedAt == null
                        ? Text(
                            'Запросов ещё не было.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 13.5,
                              height: 1.38,
                              color: secondaryInk,
                            ),
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final requester =
                                  status.lastRequestedBy ?? 'Сотрудник';
                              final requestedTime = workLocationTime(
                                status.lastRequestedAt!,
                              );
                              final baseStyle = DefaultTextStyle.of(context)
                                  .style
                                  .merge(
                                    theme.textTheme.bodyMedium?.copyWith(
                                      fontSize: 13.5,
                                      height: 1.42,
                                      color: secondaryInk,
                                    ),
                                  );
                              final prefixStyle = baseStyle.copyWith(
                                fontWeight: FontWeight.w500,
                              );
                              final requesterStyle = baseStyle.copyWith(
                                fontWeight: FontWeight.w700,
                                color: titleInk,
                              );
                              final timeStyle = requesterStyle.copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              );
                              final textScaler = MediaQuery.textScalerOf(
                                context,
                              );
                              final textDirection = Directionality.of(context);
                              final safeWidth = (constraints.maxWidth - 2)
                                  .clamp(0.0, double.infinity);

                              bool fitsSingleLine(InlineSpan span) {
                                final painter = TextPainter(
                                  text: span,
                                  maxLines: 1,
                                  textScaler: textScaler,
                                  textDirection: textDirection,
                                )..layout(maxWidth: safeWidth);
                                final fits = !painter.didExceedMaxLines;
                                painter.dispose();
                                return fits;
                              }

                              final headerFits = fitsSingleLine(
                                TextSpan(
                                  style: baseStyle,
                                  children: [
                                    TextSpan(
                                      text: 'Последний запрос · ',
                                      style: prefixStyle,
                                    ),
                                    TextSpan(
                                      text: requester,
                                      style: requesterStyle,
                                    ),
                                  ],
                                ),
                              );
                              final fullFits =
                                  headerFits &&
                                  fitsSingleLine(
                                    TextSpan(
                                      style: baseStyle,
                                      children: [
                                        TextSpan(
                                          text: 'Последний запрос · ',
                                          style: prefixStyle,
                                        ),
                                        TextSpan(
                                          text: requester,
                                          style: requesterStyle,
                                        ),
                                        const TextSpan(text: ' · '),
                                        TextSpan(
                                          text: requestedTime,
                                          style: timeStyle,
                                        ),
                                        const TextSpan(
                                          text: ' по времени телефона.',
                                        ),
                                      ],
                                    ),
                                  );

                              return Text.rich(
                                TextSpan(
                                  style: baseStyle,
                                  children: [
                                    TextSpan(
                                      text: headerFits
                                          ? 'Последний запрос · '
                                          : 'Последний запрос\n',
                                      style: prefixStyle,
                                    ),
                                    TextSpan(
                                      text: requester,
                                      style: requesterStyle,
                                    ),
                                    TextSpan(text: fullFits ? ' · ' : '\n'),
                                    TextSpan(
                                      text: requestedTime,
                                      style: timeStyle,
                                    ),
                                    const TextSpan(
                                      text: ' по времени телефона.',
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            if (AppPlatform.isMobile) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Divider(height: 1, color: dividerColor),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      status.backgroundAllowed
                          ? Icons.check_circle_outline_rounded
                          : Icons.info_outline_rounded,
                      size: 18,
                      color: status.backgroundAllowed ? successInk : warnInk,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      status.backgroundAllowed
                          ? 'Доступ к геопозиции в фоне разрешён.'
                          : status.permissionGranted
                          ? 'Геопозиция доступна, пока приложение открыто. Для ответа в фоне выберите «Всегда» в настройках телефона.'
                          : 'Проверьте, включена ли геолокация на телефоне. Для ответа в фоне нужен доступ «Всегда».',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        height: 1.4,
                        color: titleInk,
                      ),
                    ),
                  ),
                ],
              ),
              if (status.active && !status.thisDevice) ...[
                const SizedBox(height: 8),
                Text(
                  'Для ответов зарегистрирован другой телефон.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.38,
                    color: warnInk,
                  ),
                ),
              ],
              if (!status.active && status.permissionGranted) ...[
                const SizedBox(height: 8),
                Text(
                  'Телефон ещё не подключён для ответов на запросы.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.38,
                    color: warnInk,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'Телефон может отложить или пропустить тихий запрос.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 13,
                  height: 1.38,
                  color: secondaryInk,
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton(
                style: primaryActionStyle,
                onPressed: _busy
                    ? null
                    : status.backgroundAllowed ||
                          (AppPlatform.isAndroid && status.permissionGranted)
                    ? _openSettings
                    : _permission,
                child: const Text(
                  'Разрешение на телефоне',
                  textAlign: TextAlign.center,
                ),
              ),
              if (!status.backgroundAllowed &&
                  (!status.permissionGranted || AppPlatform.isIOS)) ...[
                const SizedBox(height: 6),
                TextButton(
                  style: secondaryActionStyle,
                  onPressed: _busy ? null : _openSettings,
                  child: const Text(
                    'Открыть настройки приложения',
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: errorInk,
                ),
              ),
            ],
            const SizedBox(height: 4),
          ],
          TextButton.icon(
            style: secondaryActionStyle,
            onPressed: _busy || response.isLoading ? null : _refresh,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text(
              'Обновить состояние',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

/// Настройка только администратором для другого сотрудника.
class WorkLocationPolicyScreen extends ConsumerStatefulWidget {
  const WorkLocationPolicyScreen({
    super.key,
    required this.userId,
    required this.name,
  });
  final int userId;
  final String name;

  @override
  ConsumerState<WorkLocationPolicyScreen> createState() =>
      _WorkLocationPolicyScreenState();
}

class _WorkLocationPolicyScreenState
    extends ConsumerState<WorkLocationPolicyScreen> {
  late final OfflineIdentity _identity;
  WorkLocationPolicy? _saved;
  bool _saving = false;
  bool _confirmed = false;
  String? _error;
  final _weekdays = <int>{};
  int _start = 540;
  int _end = 1080;
  String _zone = 'Europe/Moscow';

  bool get _canManage {
    final manager = ref.read(workLocationManagerProvider);
    return ref.read(offlineIdentityProvider) == _identity &&
        manager != null &&
        manager != widget.userId;
  }

  @override
  void initState() {
    super.initState();
    _identity = ref.read(offlineIdentityProvider);
    _load();
  }

  Future<void> _load() async {
    if (!_canManage) return;
    setState(() => _error = null);
    try {
      final value = await ref
          .read(workLocationServiceProvider)
          .policy(widget.userId);
      if (!mounted || !_canManage) return;
      setState(() {
        _saved = value;
        _confirmed = value.enabled;
        _weekdays
          ..clear()
          ..addAll(value.weekdays);
        _start = value.startMinute;
        _end = value.endMinute;
        _zone = value.timezone;
      });
    } catch (error) {
      if (mounted && _canManage) setState(() => _error = _message(error));
    }
  }

  Future<void> _pick(bool start) async {
    final minute = start ? _start : _end;
    final time = await showTimePicker(
      context: context,
      helpText: start ? 'Начало смены' : 'Конец смены',
      initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
    );
    if (!mounted || time == null || !_canManage) return;
    setState(() {
      final value = time.hour * 60 + time.minute;
      if (start) {
        _start = value;
      } else {
        _end = value;
      }
    });
  }

  bool get _valid => _confirmed && _weekdays.isNotEmpty && _start != _end;

  Future<void> _save(bool enable) async {
    if (!_canManage || _saving || _saved == null || (enable && !_valid)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final policy = WorkLocationPolicy(
        enabled: enable,
        weekdays: enable ? (_weekdays.toList()..sort()) : _saved!.weekdays,
        startMinute: enable ? _start : _saved!.startMinute,
        endMinute: enable ? _end : _saved!.endMinute,
        timezone: enable ? _zone : _saved!.timezone,
      );
      final result = await ref
          .read(workLocationServiceProvider)
          .savePolicy(widget.userId, policy);
      if (!mounted || !_canManage) return;
      if (result.enabled != enable) {
        setState(() => _error = 'Сервер не подтвердил изменение настроек.');
        return;
      }
      ref.read(workLocationRequestsProvider.notifier).clear(widget.userId);
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted && _canManage) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final manager = ref.watch(workLocationManagerProvider);
    final allowed =
        manager != null &&
        manager != widget.userId &&
        ref.watch(offlineIdentityProvider) == _identity;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final isCompact = MediaQuery.sizeOf(context).width < 460;
    final stackCompactTime =
        isCompact && MediaQuery.textScalerOf(context).scale(13.5) > 15;
    final loaded = _saved;
    final offline = ref.watch(isOfflineProvider);
    final disabled = _saving || offline;

    final cardBg = dark ? const Color(0xFF171D28) : Colors.white;
    final cardBorder = dark
        ? Colors.white.withAlpha(34)
        : Colors.black.withAlpha(24);
    final titleInk = dark ? const Color(0xFFF1F5F9) : const Color(0xFF111827);
    final secondaryInk = dark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    final fieldFill = dark ? const Color(0xFF1F2735) : const Color(0xFFF8FAFC);
    final fieldBorder = dark
        ? const Color(0xFF475569)
        : const Color(0xFFCBD5E1);
    final selectedDayBg = dark
        ? const Color(0xFF1D4ED8)
        : const Color(0xFF005FCC);
    final selectedDayBorder = dark
        ? const Color(0xFF60A5FA)
        : const Color(0xFF004BA3);
    final unselectedDayBg = dark ? const Color(0xFF1E2634) : Colors.white;
    final unselectedDayFg = dark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF334155);
    final actionAccent = dark
        ? const Color(0xFF81C9FF)
        : const Color(0xFF005FCC);
    final warnInk = dark ? const Color(0xFFFDBA74) : const Color(0xFF9A4700);
    final dangerInk = dark ? const Color(0xFFFCA5A5) : const Color(0xFFB71C1C);

    final statusOn = loaded?.enabled == true;
    final statusBg = statusOn
        ? (dark ? const Color(0xFF103527) : const Color(0xFFDCFCE7))
        : (dark ? const Color(0xFF283142) : const Color(0xFFE2E8F0));
    final statusBorder = statusOn
        ? (dark
              ? const Color(0xFF34D399).withAlpha(120)
              : const Color(0xFF16A34A).withAlpha(115))
        : (dark ? const Color(0xFF475569) : const Color(0xFFCBD5E1));
    final statusFg = statusOn
        ? (dark ? const Color(0xFFA7F3D0) : const Color(0xFF0B6B60))
        : (dark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B));

    Widget buildDayButton(int day, {required bool compact}) {
      final selected = _weekdays.contains(day);
      final label = _days[day - 1];
      return Semantics(
        button: true,
        selected: selected,
        checked: selected,
        enabled: !disabled,
        child: Material(
          color: selected ? selectedDayBg : unselectedDayBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color: selected ? selectedDayBorder : fieldBorder,
              width: selected ? 1.2 : 0.9,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: disabled
                ? null
                : () => setState(() {
                    selected ? _weekdays.remove(day) : _weekdays.add(day);
                  }),
            child: Container(
              constraints: BoxConstraints(
                minHeight: 40,
                minWidth: compact ? 0 : 62,
              ),
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 4 : 11,
                vertical: 8,
              ),
              alignment: compact ? Alignment.center : null,
              child: Row(
                mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (!compact && selected) ...[
                    const Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    label,
                    maxLines: 1,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontSize: compact ? 13 : 13.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      height: 1.2,
                      color: selected ? Colors.white : unselectedDayFg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget buildSectionCard(List<Widget> children) => Container(
      padding: EdgeInsets.all(isCompact ? 14 : 16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );

    final timeBtnStyle = OutlinedButton.styleFrom(
      foregroundColor: actionAccent,
      side: BorderSide(color: actionAccent.withAlpha(dark ? 115 : 105)),
      minimumSize: Size(stackCompactTime ? double.infinity : 0, 44),
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 14,
        vertical: 10,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      textStyle: theme.textTheme.labelLarge?.copyWith(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );

    final startBtn = OutlinedButton(
      style: timeBtnStyle,
      onPressed: disabled ? null : () => _pick(true),
      child: Text('Начало ${_clock(_start)}'),
    );
    final endBtn = OutlinedButton(
      style: timeBtnStyle,
      onPressed: disabled ? null : () => _pick(false),
      child: Text('Конец ${_clock(_end)}'),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Геопозиция по графику')),
      body: !allowed
          ? const Center(child: Text('Нет доступа к этой настройке.'))
          : SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                isCompact ? 14 : 20,
                12,
                isCompact ? 14 : 20,
                44,
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                    Text(
                      widget.name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: titleInk,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (offline) ...[
                      Text(
                        'Для сохранения нужна связь с сервером.',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: warnInk,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (loaded == null && _error == null || _saving) ...[
                      const LinearProgressIndicator(),
                      const SizedBox(height: 10),
                    ],
                    if (loaded != null) ...[
                      buildSectionCard([
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: statusBg,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: statusBorder),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  statusOn
                                      ? Icons.location_on_outlined
                                      : Icons.location_off_outlined,
                                  size: 16,
                                  color: statusFg,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    statusOn
                                        ? 'Запросы разрешены по графику'
                                        : 'Запросы выключены',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      height: 1.2,
                                      color: statusFg,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (loaded.enabled) ...[
                          const SizedBox(height: 8),
                          Text(
                            workScheduleLabel(loaded),
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              height: 1.38,
                              color: titleInk,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Text(
                          'В рабочее время администратор, диспетчер или начальник участка '
                          'с доступом к сотрудникам может запросить одну точку с телефона. '
                          'Нужно разрешение устройства. Постоянного отслеживания нет.',
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.4,
                            color: secondaryInk,
                          ),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      buildSectionCard([
                        Text(
                          'Дни начала смены',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: titleInk,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (isCompact) ...[
                          Row(
                            children: [
                              for (var day = 1; day <= 5; day++) ...[
                                if (day > 1) const SizedBox(width: 6),
                                Expanded(
                                  child: buildDayButton(day, compact: true),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(child: buildDayButton(6, compact: true)),
                              const SizedBox(width: 6),
                              Expanded(child: buildDayButton(7, compact: true)),
                              const SizedBox(width: 6),
                              const Spacer(flex: 3),
                              const SizedBox(width: 12),
                            ],
                          ),
                        ] else
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (var day = 1; day <= 7; day++)
                                buildDayButton(day, compact: false),
                            ],
                          ),
                        if (_weekdays.isEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Выберите хотя бы один рабочий день.',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: warnInk,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        if (stackCompactTime) ...[
                          startBtn,
                          const SizedBox(height: 8),
                          endBtn,
                        ] else if (isCompact)
                          Row(
                            children: [
                              Expanded(child: startBtn),
                              const SizedBox(width: 8),
                              Expanded(child: endBtn),
                            ],
                          )
                        else
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [startBtn, endBtn],
                          ),
                        if (_start == _end) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Начало и конец смены должны отличаться.',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: warnInk,
                            ),
                          ),
                        ],
                        if (_start > _end) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Смена заканчивается на следующий день.',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: secondaryInk,
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Text(
                          'Часовой пояс графика',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                            color: titleInk,
                          ),
                        ),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<String>(
                          initialValue: _zone,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: titleInk,
                          ),
                          iconEnabledColor: secondaryInk,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: fieldFill,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(11),
                              borderSide: BorderSide(color: fieldBorder),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(11),
                              borderSide: BorderSide(color: fieldBorder),
                            ),
                          ),
                          isExpanded: true,
                          items: [
                            for (final entry in _zones.entries)
                              DropdownMenuItem(
                                value: entry.key,
                                child: Text(entry.value),
                              ),
                            if (!_zones.containsKey(_zone))
                              DropdownMenuItem(
                                value: _zone,
                                child: Text(_zone),
                              ),
                          ],
                          onChanged: disabled
                              ? null
                              : (value) =>
                                    setState(() => _zone = value ?? _zone),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      Container(
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: cardBorder),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: CheckboxListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(
                            'Подтверждаю, что согласие сотрудника на передачу геопозиции оформлено отдельно',
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.35,
                              color: titleInk,
                            ),
                          ),
                          value: _confirmed,
                          onChanged: disabled
                              ? null
                              : (value) =>
                                    setState(() => _confirmed = value == true),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: selectedDayBg,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: disabled || !_valid
                            ? null
                            : () => _save(true),
                        child: Text(
                          loaded.enabled
                              ? 'Сохранить график'
                              : 'Разрешить по графику',
                        ),
                      ),
                      if (loaded.enabled) ...[
                        const SizedBox(height: 10),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: dangerInk,
                            side: BorderSide(
                              color: dangerInk.withAlpha(dark ? 130 : 120),
                            ),
                            minimumSize: const Size(double.infinity, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: disabled ? null : () => _save(false),
                          child: const Text('Отключить запросы'),
                        ),
                      ],
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _error!,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: cs.error,
                        ),
                      ),
                    ],
                    if (loaded == null && _error != null) ...[
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _load,
                        child: const Text('Повторить'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
    );
  }
}
