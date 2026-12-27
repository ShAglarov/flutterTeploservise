import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/server_manager.dart';
import '../services/server_reachability_service.dart';
import '../utils/app_theme.dart';
import '../utils/constants.dart';

/// The verified production route must remain available before login, offline.
/// Never suggest it for a different server or import a replacement VPN profile.
const _pulseHost = 'standart.teploservis05.ru';
const _pulseRoute = '161.104.16.166/32';

class VpnHelpScreen extends ConsumerWidget {
  const VpnHelpScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url =
        ref.watch(serverStateProvider).value?.currentBaseUrl ??
        AppConstants.baseUrl;
    return VpnGuide(key: ValueKey(url), baseUrl: url);
  }
}

Future<bool> _launchHapp() =>
    launchUrl(Uri.parse('happ://'), mode: LaunchMode.externalApplication);

class VpnGuide extends StatefulWidget {
  const VpnGuide({
    super.key,
    required this.baseUrl,
    this.probe = probeVpnServer,
    this.openHapp = _launchHapp,
  });

  final String baseUrl;
  final Future<bool> Function(String) probe;
  final Future<bool> Function() openHapp;

  @override
  State<VpnGuide> createState() => _VpnGuideState();
}

class _VpnGuideState extends State<VpnGuide> {
  final _feedback = GlobalKey();
  bool _copied = false;
  bool _copyFailed = false;
  bool _openFailed = false;
  bool _checking = false;
  bool? _reachable;

  Future<void> _copy() async {
    try {
      await Clipboard.setData(const ClipboardData(text: _pulseRoute));
      if (!mounted) return;
      setState(() {
        _copied = true;
        _copyFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _copied = false;
        _copyFailed = true;
      });
    }
  }

  Future<void> _open() async {
    setState(() {
      _openFailed = false;
      _reachable = null;
    });
    try {
      if (await widget.openHapp()) return;
    } catch (_) {
      // The scheme may not be registered on this device.
    }
    if (mounted) setState(() => _openFailed = true);
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _reachable = null;
    });
    bool result;
    try {
      result = await widget.probe(widget.baseUrl);
    } catch (_) {
      result = false;
    }
    if (!mounted) return;
    setState(() {
      _checking = false;
      _reachable = result;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final feedback = _feedback.currentContext;
      if (feedback != null) {
        Scrollable.ensureVisible(
          feedback,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          duration: const Duration(milliseconds: 220),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(widget.baseUrl);
    final host = uri?.host ?? '';
    final known =
        host == _pulseHost &&
        uri?.scheme == 'https' &&
        uri?.userInfo == '' &&
        uri?.port == 443;
    final platform = Theme.of(context).platform;
    final android = platform == TargetPlatform.android;
    final canOpen =
        !kIsWeb &&
        (android ||
            platform == TargetPlatform.iOS ||
            platform == TargetPlatform.macOS);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tint = theme.brightness == Brightness.dark
        ? const Color(0xFF81C9FF)
        : const Color(0xFF005AA4);
    final path = android
        ? 'Настройки  ›  Настройки VPN  ›  Исключённые маршруты'
        : 'Настройки  ›  Dev Settings  ›  Исключённые маршруты';
    final actionStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 48),
      foregroundColor: tint,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Исключение VPN')),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Text(
                  'Pulse и сайт будут работать напрямую через Wi-Fi '
                  'или мобильную сеть. Остальные правила VPN сохранятся.',
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.35),
                ),
                const SizedBox(height: 16),
                _Step(
                  number: 1,
                  title: known
                      ? 'Скопируйте адрес сервера'
                      : 'Уточните адрес сервера',
                  children: [
                    if (host.isNotEmpty)
                      Text(host, style: theme.textTheme.bodyMedium),
                    if (known) ...[
                      const SizedBox(height: 4),
                      const SelectableText(
                        _pulseRoute,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 21,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        key: const ValueKey('vpn_copy'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF075EAF),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        onPressed: _copy,
                        icon: Icon(
                          _copied ? Icons.check_rounded : Icons.copy_rounded,
                          size: 19,
                        ),
                        label: Text(
                          _copied ? 'Адрес скопирован' : 'Скопировать адрес',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      if (_copyFailed)
                        const _Note(
                          'Не удалось скопировать. Выделите адрес выше и скопируйте его целиком.',
                        ),
                    ] else
                      const _Note(
                        'Для этого сервера нет сохранённого маршрута. '
                        'Уточните точный IP-адрес с маской у администратора.',
                      ),
                  ],
                ),
                _Step(
                  number: 2,
                  title: 'Добавьте адрес в Happ',
                  children: [
                    Text(
                      path,
                      style: TextStyle(
                        color: tint,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Вставьте адрес в поле «IP-адрес» и нажмите «+». '
                      'Сохраните прежние строки. Если адрес уже есть, перейдите к шагу 3.',
                    ),
                    if (canOpen) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const ValueKey('vpn_happ'),
                        style: actionStyle,
                        onPressed: _checking ? null : _open,
                        icon: const Icon(Icons.open_in_new_rounded, size: 19),
                        label: const Text(
                          'Открыть Happ',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      if (_openFailed)
                        const _Note(
                          'Не удалось открыть Happ. Откройте приложение вручную и выполните шаги выше.',
                        ),
                    ],
                  ],
                ),
                _Step(
                  number: 3,
                  title: 'Переподключите VPN',
                  children: [
                    const Text(
                      'На главном экране Happ выключите VPN и включите его снова '
                      'с тем же профилем. Вернитесь в Pulse и проверьте связь.',
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const ValueKey('vpn_check'),
                      style: actionStyle,
                      onPressed: _checking ? null : _check,
                      icon: _checking
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.network_check_rounded, size: 21),
                      label: Text(
                        _checking
                            ? 'Проверяем…'
                            : _reachable == null
                            ? 'Проверить связь'
                            : 'Проверить ещё раз',
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (_reachable != null)
                      _Note(
                        key: _feedback,
                        success: _reachable,
                        _reachable!
                            ? 'Сервер отвечает. Проверьте в Happ, что адрес остался в исключениях. '
                                  'По ответу сервера нельзя определить маршрут.'
                            : 'Сервер не ответил. Проверьте интернет, адрес в исключениях '
                                  'и повторите проверку.',
                      ),
                  ],
                ),
                ExpansionTile(
                  title: const Text('Что изменится и как отменить'),
                  tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                  childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
                  expandedAlignment: Alignment.centerLeft,
                  children: [
                    Text(
                      '${known ? 'Маска /32 обозначает один IP-адрес. ' : ''}'
                      'Исключение действует для всех приложений на этом устройстве, '
                      'когда они обращаются к этому IP. Сервер увидит обычный IP вашей сети. '
                      '${uri?.scheme == 'https' ? 'HTTPS останется включённым. ' : ''}'
                      'На других устройствах настройка выполняется отдельно.\n\n'
                      'Чтобы отменить, удалите только добавленную строку в «Исключённых '
                      'маршрутах» и переподключите VPN.',
                    ),
                  ],
                ),
                const ExpansionTile(
                  title: Text('Если у меня другой VPN'),
                  tilePadding: EdgeInsets.symmetric(horizontal: 4),
                  childrenPadding: EdgeInsets.fromLTRB(4, 0, 4, 14),
                  expandedAlignment: Alignment.centerLeft,
                  children: [
                    Text(
                      'Найдите «Исключения» или «Раздельное туннелирование». '
                      'Выберите прямое подключение для IP сервера Pulse. '
                      'Если можно выбрать только приложение, правило для Pulse '
                      'не охватит сайт в браузере.',
                    ),
                  ],
                ),
                Text(
                  'Pulse не меняет настройки VPN самостоятельно.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text, {super.key, this.success});
  final bool? success;
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            success == true
                ? Icons.check_circle_outline_rounded
                : Icons.info_outline,
            size: 20,
            color: success == true
                ? AppTheme.green(context)
                : AppTheme.orange(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    ),
  );
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.title,
    required this.children,
  });
  final int number;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.cardCornerRadius),
        border: Border.all(color: AppTheme.glassBorder(context)),
        color: dark
            ? AppTheme.secondaryDarkBackground
            : AppTheme.secondaryLightBackground,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 15,
                backgroundColor: const Color(0xFF075EAF),
                foregroundColor: Colors.white,
                child: Text(
                  '$number',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}
