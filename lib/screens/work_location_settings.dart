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
  if (account.user == null || account.org == null) {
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
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (_busy || response.isLoading) const LinearProgressIndicator(),
          if (response.hasError) Text(_message(response.error!)),
          if (status != null && !status.enabled)
            const Text('Передача геопозиции отключена.'),
          if (status != null && status.enabled) ...[
            Text('Рабочее время', style: theme.textTheme.titleMedium),
            Text(workScheduleLabel(status)),
            const Text(
              'Администратор, начальник участка или диспетчер вашей организации '
              'с доступом к сотрудникам может запросить геопозицию по этому графику. '
              'Телефон передаёт одну точку в ответ на каждый запрос, в том числе в фоне. '
              'Её видит только запросивший сотрудник до двух минут и не дольше смены.',
            ),
            Text(
              status.lastRequestedAt == null
                  ? 'Запросов ещё не было.'
                  : 'Последний запрос · ${status.lastRequestedBy ?? 'Сотрудник'} · '
                        '${workLocationTime(status.lastRequestedAt!)} по времени телефона.',
            ),
            if (AppPlatform.isMobile) ...[
              const Divider(),
              Text(
                status.backgroundAllowed
                    ? 'Доступ к геопозиции в фоне разрешён.'
                    : status.permissionGranted
                    ? 'Геопозиция доступна, пока приложение открыто. Для ответа в фоне выберите «Всегда» в настройках телефона.'
                    : 'Проверьте, включена ли геолокация на телефоне. Для ответа в фоне нужен доступ «Всегда».',
              ),
              if (status.active && !status.thisDevice)
                const Text('Для ответов зарегистрирован другой телефон.'),
              if (!status.active && status.permissionGranted)
                const Text('Телефон ещё не подключён для ответов на запросы.'),
              const Text('Телефон может отложить или пропустить тихий запрос.'),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : status.backgroundAllowed ||
                          (AppPlatform.isAndroid && status.permissionGranted)
                    ? _openSettings
                    : _permission,
                child: const Text('Разрешение на телефоне'),
              ),
              if (!status.backgroundAllowed &&
                  (!status.permissionGranted || AppPlatform.isIOS))
                TextButton(
                  onPressed: _busy ? null : _openSettings,
                  child: const Text('Открыть настройки приложения'),
                ),
            ],
            if (_error != null)
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          TextButton.icon(
            onPressed: _busy || response.isLoading ? null : _refresh,
            icon: const Icon(Icons.refresh),
            label: const Text('Обновить состояние'),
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
    final loaded = _saved;
    final offline = ref.watch(isOfflineProvider);
    final disabled = _saving || offline;
    return Scaffold(
      appBar: AppBar(title: const Text('Геопозиция по графику')),
      body: !allowed
          ? const Center(child: Text('Нет доступа к этой настройке.'))
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 44),
                  children: [
                    Text(widget.name, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 12),
                    if (offline)
                      const Text('Для сохранения нужна связь с сервером.'),
                    if (loaded == null && _error == null || _saving)
                      const LinearProgressIndicator(),
                    if (loaded != null) ...[
                      Text(
                        loaded.enabled
                            ? 'Запросы разрешены по графику'
                            : 'Запросы выключены',
                        style: theme.textTheme.titleMedium,
                      ),
                      if (loaded.enabled) Text(workScheduleLabel(loaded)),
                      const SizedBox(height: 12),
                      const Text(
                        'В рабочее время администратор, диспетчер или начальник участка '
                        'с доступом к сотрудникам может запросить одну точку с телефона. '
                        'Нужно разрешение устройства. Постоянного отслеживания нет.',
                      ),
                      const Divider(height: 28),
                      Text(
                        'Дни начала смены',
                        style: theme.textTheme.titleMedium,
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (var day = 1; day <= 7; day++)
                            FilterChip(
                              label: Text(_days[day - 1]),
                              selected: _weekdays.contains(day),
                              onSelected: disabled
                                  ? null
                                  : (selected) => setState(() {
                                      selected
                                          ? _weekdays.add(day)
                                          : _weekdays.remove(day);
                                    }),
                            ),
                        ],
                      ),
                      if (_weekdays.isEmpty)
                        const Text('Выберите хотя бы один рабочий день.'),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 12,
                        children: [
                          OutlinedButton(
                            onPressed: disabled ? null : () => _pick(true),
                            child: Text('Начало ${_clock(_start)}'),
                          ),
                          OutlinedButton(
                            onPressed: disabled ? null : () => _pick(false),
                            child: Text('Конец ${_clock(_end)}'),
                          ),
                        ],
                      ),
                      if (_start == _end)
                        const Text('Начало и конец смены должны отличаться.'),
                      if (_start > _end)
                        const Text('Смена заканчивается на следующий день.'),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: _zone,
                        decoration: const InputDecoration(
                          labelText: 'Часовой пояс графика',
                        ),
                        isExpanded: true,
                        items: [
                          for (final entry in _zones.entries)
                            DropdownMenuItem(
                              value: entry.key,
                              child: Text(entry.value),
                            ),
                          if (!_zones.containsKey(_zone))
                            DropdownMenuItem(value: _zone, child: Text(_zone)),
                        ],
                        onChanged: disabled
                            ? null
                            : (value) => setState(() => _zone = value ?? _zone),
                      ),
                      const SizedBox(height: 12),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text(
                          'Подтверждаю, что согласие сотрудника на передачу геопозиции оформлено отдельно',
                        ),
                        value: _confirmed,
                        onChanged: disabled
                            ? null
                            : (value) =>
                                  setState(() => _confirmed = value == true),
                      ),
                      FilledButton(
                        onPressed: disabled || !_valid
                            ? null
                            : () => _save(true),
                        child: Text(
                          loaded.enabled
                              ? 'Сохранить график'
                              : 'Разрешить по графику',
                        ),
                      ),
                      if (loaded.enabled)
                        OutlinedButton(
                          onPressed: disabled ? null : () => _save(false),
                          child: const Text('Отключить запросы'),
                        ),
                    ],
                    if (_error != null)
                      Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    if (loaded == null && _error != null)
                      OutlinedButton(
                        onPressed: _load,
                        child: const Text('Повторить'),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}
