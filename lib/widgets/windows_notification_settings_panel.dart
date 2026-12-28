import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/realtime_service.dart';
import '../services/windows_notification_service.dart';

String _windowsError(String? code) {
  const prefix = 'Windows не удалось показать уведомление.';
  final hint = switch (code) {
    'disabled_app' => 'Разрешите уведомления для Pulse в параметрах Windows.',
    'disabled_user' => 'Включите уведомления в параметрах Windows.',
    'disabled_policy' => 'Уведомления отключены политикой организации.',
    'disabled_manifest' =>
      'Windows не распознала регистрацию приложения. Переустановите Pulse.',
    _ when code != null && RegExp(r'^0x[0-9A-Fa-f]{8}$').hasMatch(code) =>
      'Код ошибки $code. Запустите Pulse без прав администратора.',
    _ => 'Проверьте параметры уведомлений.',
  };
  return '$prefix $hint';
}

class WindowsNotificationSettingsPanel extends ConsumerStatefulWidget {
  const WindowsNotificationSettingsPanel({super.key});

  @override
  ConsumerState<WindowsNotificationSettingsPanel> createState() =>
      _WindowsNotificationSettingsPanelState();
}

class _WindowsNotificationSettingsPanelState
    extends ConsumerState<WindowsNotificationSettingsPanel> {
  bool _busy = false;
  bool? _testResult;
  String? _feedback;

  Future<void> _run(
    Future<bool> Function() action,
    void Function(bool) onResult,
  ) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _testResult = null;
      _feedback = null;
    });
    bool ok;
    try {
      ok = await action();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      onResult(ok);
    });
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(windowsNotificationServiceProvider);
    final realtime = ref.watch(realtimeServiceProvider);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Подключение к Pulse', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          StreamBuilder<bool>(
            stream: realtime.connectionState,
            initialData: realtime.isConnected,
            builder: (context, snapshot) => ValueListenableBuilder(
              valueListenable: service.delivery,
              builder: (context, delivery, _) => Text(
                snapshot.data != true
                    ? 'Нет связи с сервером. Ждём подключения…'
                    : delivery != null
                    ? 'Компьютер зарегистрирован в Pulse'
                    : 'Регистрация компьютера не подтверждена',
              ),
            ),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder(
            valueListenable: service.delivery,
            builder: (context, delivery, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(switch (delivery) {
                  WindowsDelivery.wns =>
                    'Канал Windows (WNS) зарегистрирован. Windows сможет показывать уведомления и после закрытия Pulse. При выходе из учётной записи доставка отключается.',
                  WindowsDelivery.live =>
                    'В активном окне баннер показывает Pulse. Если окно свёрнуто или вы работаете в другой программе, уведомление показывает Windows. Для доставки после закрытия нужна версия MSIX с активным каналом WNS.',
                  WindowsDelivery.liveRetry =>
                    'Уведомления доступны, пока Pulse открыт или свёрнут. Повторим подключение к WNS автоматически.',
                  null => 'Для фоновой доставки нужен канал Windows (WNS).',
                }),
                ValueListenableBuilder(
                  valueListenable: service.trayEnabled,
                  builder: (context, enabled, _) => SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Сворачивать в трей при закрытии'),
                    subtitle: Text(
                      enabled
                          ? 'Чтобы закрыть Pulse, откройте меню значка рядом с часами.'
                          : 'При нажатии на крестик Pulse завершит работу.',
                    ),
                    value: enabled,
                    onChanged: _busy
                        ? null
                        : (value) => _run(() => service.setTray(value), (ok) {
                            if (!ok) {
                              _feedback = 'Не удалось изменить настройку трея.';
                            }
                          }),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 24),
          const Text(
            'Проверка покажет пример внутри Pulse и отправит отдельное уведомление Windows на этот компьютер. '
            'Если видно только пример в Pulse, проверьте режим «Не беспокоить» '
            'и разрешите баннеры для Pulse в параметрах Windows.',
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _run(service.showTest, (ok) => _testResult = ok),
                child: const Text('Проверить уведомления'),
              ),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _run(
                        () => launchUrl(
                          Uri.parse('ms-settings:notifications'),
                          mode: LaunchMode.externalApplication,
                        ),
                        (ok) {
                          if (!ok) {
                            _feedback =
                                'Откройте «Параметры» → «Система» → «Уведомления» в Windows.';
                          }
                        },
                      ),
                child: const Text('Параметры уведомлений Windows'),
              ),
            ],
          ),
          ValueListenableBuilder(
            valueListenable: service.failed,
            builder: (context, failed, _) => Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (failed || _testResult == false)
                    Text(
                      _windowsError(service.failureReason),
                      style: TextStyle(color: theme.colorScheme.error),
                    )
                  else if (_testResult == true)
                    const Text('Тестовое уведомление передано Windows.'),
                  if (_feedback != null) Text(_feedback!),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
