import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/connectivity_provider.dart';
import '../services/mobile_push_service.dart';

class IosPushSettingsPanel extends ConsumerStatefulWidget {
  const IosPushSettingsPanel({super.key});

  @override
  ConsumerState<IosPushSettingsPanel> createState() =>
      _IosPushSettingsPanelState();
}

class _IosPushSettingsPanelState extends ConsumerState<IosPushSettingsPanel> {
  late final AppLifecycleListener _lifecycle;
  MobilePushService? _service;
  IosNotificationPermission? _permission;
  int _check = 0;
  bool _openFailed = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _checkPermission);
    // Системный диалог iOS может закрыться без перехода приложения в фон.
    ref.listenManual(mobilePushServiceProvider, (previous, next) {
      previous?.status.removeListener(_checkPermission);
      _service = next;
      next.status.addListener(_checkPermission);
      _checkPermission();
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _service?.status.removeListener(_checkPermission);
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _checkPermission() async {
    final check = ++_check;
    IosNotificationPermission permission;
    try {
      permission = await iosNotificationPermission();
    } catch (_) {
      permission = IosNotificationPermission.unknown;
    }
    if (mounted && check == _check) {
      setState(() => _permission = permission);
    }
  }

  Future<void> _openSettings() async {
    bool opened;
    try {
      opened = await openIosNotificationSettings();
    } catch (_) {
      opened = false;
    }
    if (mounted) setState(() => _openFailed = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(mobilePushServiceProvider);
    final offline = ref.watch(isOfflineProvider);
    final permission = _permission;
    final needsPermission =
        permission == IosNotificationPermission.notDetermined;
    final denied = permission == IosNotificationPermission.denied;
    final title = Theme.of(context).textTheme.titleMedium;

    return ValueListenableBuilder(
      valueListenable: service.status,
      builder: (context, status, _) {
        final busy =
            status == PushRegistrationStatus.waitingForToken ||
            status == PushRegistrationStatus.registering;
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Разрешение iOS', style: title),
              Text(switch (permission) {
                null => 'Проверяем разрешение…',
                IosNotificationPermission.notDetermined =>
                  'iOS ещё не запрашивала разрешение для Pulse.',
                IosNotificationPermission.denied =>
                  'Уведомления выключены. Включите «Допуск уведомлений» для Pulse в настройках iPhone.',
                IosNotificationPermission.authorized => 'Уведомления разрешены',
                IosNotificationPermission.provisional =>
                  'Разрешена тихая доставка',
                IosNotificationPermission.unknown =>
                  'Не удалось проверить разрешение.',
              }),
              if (needsPermission)
                FilledButton(
                  onPressed: busy ? null : service.start,
                  child: const Text('Разрешить уведомления'),
                )
              else if (permission != null)
                OutlinedButton(
                  onPressed: _openSettings,
                  child: const Text('Настройки уведомлений iOS'),
                ),
              if (_openFailed)
                const Text(
                  'Откройте на iPhone «Настройки» → «Уведомления» → Pulse.',
                ),
              const Divider(height: 32),
              Text('Регистрация в Pulse', style: title),
              Text(switch (status) {
                PushRegistrationStatus.idle => 'Регистрация ещё не началась',
                PushRegistrationStatus.waitingForToken => 'Ждём ответ Apple…',
                PushRegistrationStatus.denied =>
                  permission == IosNotificationPermission.authorized
                      ? 'Повторите регистрацию после изменения разрешения.'
                      : 'Для регистрации разрешите уведомления.',
                PushRegistrationStatus.permissionError =>
                  'Не удалось запросить разрешение iOS.',
                PushRegistrationStatus.tokenError =>
                  'Не удалось получить токен от Apple.',
                PushRegistrationStatus.registering =>
                  'Регистрируем iPhone на сервере…',
                PushRegistrationStatus.serverError =>
                  'Сервер не подтвердил регистрацию. Проверьте подключение и повторите попытку.',
                PushRegistrationStatus.registered =>
                  'Сервер подтвердил регистрацию',
              }),
              if (offline)
                const Text('Для регистрации нужно подключение к серверу.'),
              if (permission != null && !needsPermission && !denied)
                FilledButton(
                  onPressed: busy || offline ? null : service.start,
                  child: const Text('Повторить регистрацию'),
                ),
            ],
          ),
        );
      },
    );
  }
}
