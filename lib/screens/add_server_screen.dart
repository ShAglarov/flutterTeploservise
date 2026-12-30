import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/server_manager.dart';
import '../utils/app_theme.dart';
import '../widgets/ios_ui.dart';

class AddServerScreen extends ConsumerStatefulWidget {
  final ServerEntry? editingServer;

  final Future<(bool, String)> Function(String) checkConnection;

  const AddServerScreen({
    super.key,
    this.editingServer,
    this.checkConnection = ServerManagerNotifier.checkConnection,
  });

  @override
  ConsumerState<AddServerScreen> createState() => _AddServerScreenState();
}

class _AddServerScreenState extends ConsumerState<AddServerScreen> {
  final _nameController = TextEditingController();
  final _urlController = TextEditingController();

  int _checkAttempt = 0;
  bool _isChecking = false;
  bool? _checkResult;
  String _checkMessage = '';

  bool get _isEditing => widget.editingServer != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      _nameController.text = widget.editingServer!.name;
      // displayURL убирает также http:// и при переименовании меняет
      // нормализованный адрес. Редактируем сохранённый URL с исходной схемой.
      _urlController.text = widget.editingServer!.url;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  bool get _canSave =>
      _nameController.text.trim().isNotEmpty &&
      _urlController.text.trim().isNotEmpty;

  Future<void> _handleCheckConnection() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      setState(() {
        _checkResult = false;
        _checkMessage = 'Введите адрес сервера';
      });
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _isChecking = true;
      _checkResult = null;
      _checkMessage = 'Проверка соединения...';
    });

    final attempt = ++_checkAttempt;
    final (success, message) = await widget.checkConnection(url);

    if (mounted && attempt == _checkAttempt) {
      setState(() {
        _isChecking = false;
        _checkResult = success;
        _checkMessage = message;
      });
    }
  }

  Future<void> _handleSave() async {
    final name = _nameController.text.trim();
    final url = _urlController.text.trim();
    if (name.isEmpty || url.isEmpty) return;

    final notifier = ref.read(serverManagerProvider);

    try {
      if (_isEditing) {
        await notifier.updateServer(
          widget.editingServer!.id,
          name: name,
          url: url,
        );
      } else {
        await notifier.addServer(name, url, select: true);
      }
    } on ServerStorageException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(ServerStorageException.message)),
        );
      }
      return;
    }

    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final screenW = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final isNarrow = screenW < 360;
    final stackIntroSubtitle = isNarrow && textScale >= 1.3;
    final accent = AppTheme.accent(context);
    final readableAccent = isDark
        ? const Color(0xFF5AC8FA)
        : const Color(0xFF005EC4);
    final secondaryColor = isDark
        ? const Color(0xFFC7C7CC)
        : const Color(0xFF484850);
    final placeholderColor = isDark
        ? const Color(0xFFB4B4BC)
        : const Color(0xFF52525B);
    final green = AppTheme.green(context);
    final red = AppTheme.red(context);
    final introSubtitle = Text(
      'Укажите название и адрес сервера теплоснабжающей организации',
      style: TextStyle(
        color: secondaryColor,
        fontSize: 13.5,
        height: 1.38,
      ),
    );

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: IosCircleIconButton(
            icon: Icons.close_rounded,
            tooltip: 'Закрыть',
            onPressed: () => Navigator.pop(context),
          ),
        ),
        title: Text(
          _isEditing ? 'Редактирование' : 'Новый сервер',
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: SizedBox.expand(
          child: IosAdaptiveBody(
            maxWidth: 640,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                16,
                _isEditing ? 10 : 12,
                16,
                _isEditing ? 28 : 40,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_isEditing) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 2, 4, 14),
                      child: introSubtitle,
                    ),
                  ] else ...[
                    // Intro header
                    IosGlassCard(
                      padding: EdgeInsets.all(isNarrow ? 16 : 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: stackIntroSubtitle
                                ? CrossAxisAlignment.center
                                : CrossAxisAlignment.start,
                            children: [
                              IosSquircleIcon(
                                icon: Icons.dns_rounded,
                                color: accent,
                                size: 48,
                                iconSize: 24,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Подключение сервера',
                                      style: TextStyle(
                                        color: colorScheme.onSurface,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.3,
                                        height: 1.22,
                                      ),
                                    ),
                                    if (!stackIntroSubtitle) ...[
                                      const SizedBox(height: 4),
                                      introSubtitle,
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (stackIntroSubtitle) ...[
                            const SizedBox(height: 10),
                            introSubtitle,
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                  ],

                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                    child: Text(
                      'ПАРАМЕТРЫ ПОДКЛЮЧЕНИЯ',
                      style: TextStyle(
                        color: secondaryColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  IosGlassCard(
                    padding: EdgeInsets.all(isNarrow ? 14 : 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MergeSemantics(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 2,
                                  bottom: 6,
                                ),
                                child: Text(
                                  'Название организации',
                                  style: TextStyle(
                                    color: secondaryColor,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    height: 1.28,
                                  ),
                                ),
                              ),
                              TextField(
                                controller: _nameController,
                                maxLines: 1,
                                textAlignVertical: TextAlignVertical.center,
                                style: TextStyle(
                                  color: colorScheme.onSurface,
                                  fontSize: 15.5,
                                ),
                                textCapitalization: TextCapitalization.words,
                                decoration: InputDecoration(
                                  hintText: _nameController.text.isEmpty
                                      ? 'МУП Теплосеть Казань'
                                      : null,
                                  hintStyle: TextStyle(
                                    color: placeholderColor,
                                    fontSize: 15,
                                  ),
                                  hintMaxLines: 2,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 12,
                                  ),
                                  prefixIcon: Icon(
                                    Icons.business_rounded,
                                    size: 20,
                                    color: secondaryColor,
                                  ),
                                  prefixIconConstraints: const BoxConstraints(
                                    minWidth: 40,
                                    minHeight: 40,
                                  ),
                                ),
                                textInputAction: TextInputAction.next,
                                onChanged: (_) => setState(() {}),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        MergeSemantics(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 2,
                                  bottom: 6,
                                ),
                                child: Text(
                                  'Адрес сервера (URL)',
                                  style: TextStyle(
                                    color: secondaryColor,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    height: 1.28,
                                  ),
                                ),
                              ),
                              TextField(
                                controller: _urlController,
                                maxLines: 1,
                                textAlignVertical: TextAlignVertical.center,
                                style: TextStyle(
                                  color: colorScheme.onSurface,
                                  fontSize: 15.5,
                                ),
                                keyboardType: TextInputType.url,
                                autocorrect: false,
                                decoration: InputDecoration(
                                  hintText: _urlController.text.isEmpty
                                      ? 'https://api.company.ru'
                                      : null,
                                  hintStyle: TextStyle(
                                    color: placeholderColor,
                                    fontSize: 15,
                                  ),
                                  hintMaxLines: 2,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 12,
                                  ),
                                  prefixIcon: Icon(
                                    Icons.link_rounded,
                                    size: 20,
                                    color: secondaryColor,
                                  ),
                                  prefixIconConstraints: const BoxConstraints(
                                    minWidth: 40,
                                    minHeight: 40,
                                  ),
                                ),
                                textInputAction: TextInputAction.done,
                                onChanged: (_) {
                                  setState(() {
                                    _checkAttempt++;
                                    _isChecking = false;
                                    _checkResult = null;
                                    _checkMessage = '';
                                  });
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Check connection button
                  SizedBox(
                    width: double.infinity,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: FilledButton.tonalIcon(
                        onPressed: _isChecking ? null : _handleCheckConnection,
                        icon: _isChecking
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: readableAccent,
                                ),
                              )
                            : Icon(
                                Icons.cell_tower_rounded,
                                size: 20,
                                color: readableAccent,
                              ),
                        label: Text(
                          _isChecking
                              ? 'Проверка соединения...'
                              : 'Проверить соединение',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: readableAccent,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: accent.withAlpha(isDark ? 42 : 28),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ),

                  if (_checkMessage.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    IosGlassCard(
                      tintColor: _checkResult == null
                          ? null
                          : (_checkResult! ? green : red),
                      padding: const EdgeInsets.all(13),
                      child: Row(
                        children: [
                          if (_checkResult != null) ...[
                            Icon(
                              _checkResult!
                                  ? Icons.check_circle_rounded
                                  : Icons.cancel_rounded,
                              color: _checkResult! ? green : red,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Text(
                              _checkMessage,
                              style: TextStyle(
                                color: _checkResult == null
                                    ? secondaryColor
                                    : (_checkResult! ? green : red),
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  SizedBox(height: _isEditing ? 16 : 24),

                  // Save button
                  SizedBox(
                    width: double.infinity,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 52),
                      child: FilledButton(
                        onPressed: _canSave ? _handleSave : null,
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          _isEditing
                              ? 'Сохранить изменения'
                              : 'Сохранить и подключиться',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
