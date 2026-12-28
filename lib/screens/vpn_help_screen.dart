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
    final dark = theme.brightness == Brightness.dark;
    final tint = dark ? const Color(0xFF81C9FF) : const Color(0xFF005AA4);
    final secondaryInk = dark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    final cardBorder = dark
        ? Colors.white.withAlpha(36)
        : Colors.black.withAlpha(24);
    final cardBg = dark
        ? AppTheme.secondaryDarkBackground
        : AppTheme.secondaryLightBackground;
    final pathBg = dark ? const Color(0xFF13263B) : const Color(0xFFEEF6FF);
    final pathBorder = dark
        ? const Color(0xFF60A5FA).withAlpha(90)
        : const Color(0xFF93C5FD);
    final hostBg = dark
        ? Colors.white.withAlpha(14)
        : Colors.black.withAlpha(10);
    final hostBorder = dark
        ? Colors.white.withAlpha(30)
        : Colors.black.withAlpha(20);
    final pathSteps = android
        ? const ['Настройки', 'Настройки VPN', 'Исключённые маршруты']
        : const ['Настройки', 'Dev Settings', 'Исключённые маршруты'];
    final actionStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 48),
      foregroundColor: tint,
      side: BorderSide(color: tint.withAlpha(dark ? 115 : 105)),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
    );

    Widget buildAccordionCard({
      required String title,
      required Widget child,
    }) => Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.cardCornerRadius),
        border: Border.all(color: cardBorder),
        color: cardBg,
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        dense: true,
        title: Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: colors.onSurface,
          ),
        ),
        iconColor: tint,
        collapsedIconColor: secondaryInk,
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        expandedAlignment: Alignment.centerLeft,
        children: [child],
      ),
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
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                Text(
                  'Pulse и сайт будут работать напрямую через Wi-Fi '
                  'или мобильную сеть. Остальные правила VPN сохранятся.',
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.35),
                ),
                const SizedBox(height: 12),
                _Step(
                  number: 1,
                  title: known
                      ? 'Скопируйте адрес сервера'
                      : 'Уточните адрес сервера',
                  children: [
                    if (host.isNotEmpty)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: hostBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: hostBorder),
                          ),
                          child: Text(
                            host,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface,
                            ),
                          ),
                        ),
                      ),
                    if (known) ...[
                      const SizedBox(height: 6),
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
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: pathBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: pathBorder),
                      ),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (var i = 0; i < pathSteps.length; i++)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (i > 0) ...[
                                  Padding(
                                    padding: const EdgeInsets.only(top: 1.5),
                                    child: ExcludeSemantics(
                                      child: Icon(
                                        Icons.chevron_right_rounded,
                                        size: 17,
                                        color: tint.withAlpha(200),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                ],
                                Flexible(
                                  child: Text(
                                    pathSteps[i],
                                    style: TextStyle(
                                      color: tint,
                                      fontWeight: FontWeight.w600,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Вставьте адрес в поле «IP-адрес» и нажмите «+». '
                      'Сохраните прежние строки. Если адрес уже есть, перейдите к шагу 3.',
                      style: TextStyle(height: 1.4),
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
                buildAccordionCard(
                  title: 'Что изменится и как отменить',
                  child: Text(
                    '${known ? 'Маска /32 обозначает один IP-адрес. ' : ''}'
                    'Исключение действует для всех приложений на этом устройстве, '
                    'когда они обращаются к этому IP. Сервер увидит обычный IP вашей сети. '
                    '${uri?.scheme == 'https' ? 'HTTPS останется включённым. ' : ''}'
                    'На других устройствах настройка выполняется отдельно.\n\n'
                    'Чтобы отменить, удалите только добавленную строку в «Исключённых '
                    'маршрутах» и переподключите VPN.',
                    style: const TextStyle(height: 1.4),
                  ),
                ),
                buildAccordionCard(
                  title: 'Если у меня другой VPN',
                  child: const Text(
                    'Найдите «Исключения» или «Раздельное туннелирование». '
                    'Выберите прямое подключение для IP сервера Pulse. '
                    'Если можно выбрать только приложение, правило для Pulse '
                    'не охватит сайт в браузере.',
                    style: TextStyle(height: 1.4),
                  ),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'Pulse не меняет настройки VPN самостоятельно.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 13,
                      height: 1.35,
                      color: secondaryInk,
                    ),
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ok = success == true;
    final bg = ok
        ? (dark ? const Color(0xFF102A20) : const Color(0xFFECFDF5))
        : (dark ? const Color(0xFF2B2114) : const Color(0xFFFFF8EB));
    final border = ok
        ? (dark
              ? const Color(0xFF34D399).withAlpha(110)
              : const Color(0xFF10B981).withAlpha(125))
        : (dark
              ? const Color(0xFFF59E0B).withAlpha(115)
              : const Color(0xFFD97706).withAlpha(125));
    final iconColor = ok
        ? (dark ? const Color(0xFF34D399) : const Color(0xFF0B6B60))
        : (dark ? const Color(0xFFFDBA74) : const Color(0xFF9A4700));
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                ok ? Icons.check_circle_outline_rounded : Icons.info_outline,
                size: 19,
                color: iconColor,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.38,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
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
    final border = dark
        ? Colors.white.withAlpha(36)
        : Colors.black.withAlpha(24);
    return Container(
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.cardCornerRadius),
        border: Border.all(color: border),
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
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}
