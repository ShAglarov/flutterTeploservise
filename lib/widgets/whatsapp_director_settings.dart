import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../services/permission_service.dart';
import '../services/tenant_service.dart';
import '../services/whatsapp_broadcast_service.dart';
import '../utils/ru_phone_formatter.dart';

bool _canManage(PermissionSnapshot rights) =>
    rights.isAdmin &&
    rights.hasPermission(PermissionKey.announcementRead) &&
    rights.hasPermission(PermissionKey.announcementCreate);

class WhatsappDirectorSettings extends ConsumerWidget {
  const WhatsappDirectorSettings({super.key, required this.sessionGeneration});

  final int sessionGeneration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!_canManage(ref.watch(permissionStateProvider)) ||
        ref.watch(tenantSessionProvider) != sessionGeneration) {
      return const SizedBox.shrink();
    }
    final offline = ref.watch(isOfflineProvider);
    return TextButton.icon(
      key: const Key('wa_director_settings'),
      onPressed: offline ? null : () => _open(context, ref),
      icon: const Icon(Icons.notifications_outlined, size: 18),
      label: Text(
        offline ? 'Уведомления директору · офлайн' : 'Уведомления директору',
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final service = ref.read(whatsappBroadcastServiceProvider);
    final org = ref.read(currentOrganizationProvider);
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          // При смене организации или прав уничтожаем форму вместе с номером.
          if (ref.watch(tenantSessionProvider) != sessionGeneration ||
              ref.watch(currentOrganizationProvider) != org ||
              ref.watch(whatsappBroadcastServiceProvider) != service ||
              !_canManage(ref.watch(permissionStateProvider)) ||
              ref.watch(isOfflineProvider)) {
            return AlertDialog(
              content: const Text('Настройки уведомлений недоступны.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Закрыть'),
                ),
              ],
            );
          }
          return _DirectorDialog(
            service: service,
            canEdit: () =>
                TenantService.sessionGeneration == sessionGeneration &&
                ref.read(currentOrganizationProvider) == org &&
                ref.read(whatsappBroadcastServiceProvider) == service &&
                _canManage(ref.read(permissionStateProvider)) &&
                !ref.read(isOfflineProvider),
          );
        },
      ),
    );
    if (result != null &&
        context.mounted &&
        TenantService.sessionGeneration == sessionGeneration) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result)));
    }
  }
}

class _DirectorDialog extends StatefulWidget {
  const _DirectorDialog({required this.service, required this.canEdit});

  final WhatsappBroadcastService service;
  final bool Function() canEdit;

  @override
  State<_DirectorDialog> createState() => _DirectorDialogState();
}

class _DirectorDialogState extends State<_DirectorDialog> {
  final _input = TextEditingController();
  final _scrollCtrl = ScrollController();
  String? _current;
  String? _proposed;
  String? _error;
  String? _inputError;
  bool _confirming = false;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!widget.canEdit()) return;
    try {
      final phone = await widget.service.getDirectorPhone();
      if (!mounted || !widget.canEdit()) return;
      _current = phone;
      _input.text = formatRuPhoneDisplay(phone);
      setState(() => _loading = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Не удалось загрузить номер директора.';
      });
    }
  }

  void _confirm({bool remove = false}) {
    final raw = _input.text.replaceAll(RegExp(r'[\s()\-]'), '');
    final phone = remove ? null : normalizeRuPhoneForApi(raw);
    if (!remove && !RegExp(r'^(?:\+?7|8)?9[0-9]{9}$').hasMatch(raw)) {
      setState(
        () => _inputError =
            'Укажите полный номер мобильного в формате +7 (9XX) XXX-XX-XX.',
      );
      return;
    }
    if (phone == _current) {
      setState(() => _inputError = 'Этот номер уже указан.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _inputError = null;
      _proposed = phone;
      _confirming = true;
    });
  }

  Future<void> _save() async {
    if (_saving || !widget.canEdit()) return;
    setState(() => _saving = true);
    try {
      await widget.service.updateDirectorPhone(
        phone: _proposed,
        expectedPhone: _current,
      );
      if (!mounted || !widget.canEdit()) return;
      Navigator.pop(
        context,
        _proposed == null
            ? 'Уведомления директору отключены.'
            : 'Номер для уведомлений директору сохранён.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _confirming = false;
        _error = e is DioException && e.response?.statusCode == 409
            ? 'Номер уже изменён. Загрузите текущий номер и проверьте его.'
            : 'Не удалось подтвердить изменение. Проверьте текущий номер.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final removing = _confirming && _proposed == null;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final screenW = MediaQuery.sizeOf(context).width;
    final isCompact = screenW < 440;
    final stackActions = isCompact && _confirming;

    final dialogBg = isDark ? const Color(0xFF1A202C) : Colors.white;
    final titleColor = isDark ? const Color(0xFFF1F5F9) : const Color(0xFF111827);
    final bodyColor = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1F2937);
    final secondaryColor =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF3E4554);
    final hintColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF525C6E);
    final fieldFill =
        isDark ? const Color(0xFF232B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1);
    final dividerColor = cs.onSurface.withAlpha(isDark ? 28 : 22);

    final primaryBtnBg =
        isDark ? const Color(0xFF2563EB) : const Color(0xFF005FCC);
    final dangerBtnBg =
        isDark ? const Color(0xFFC62828) : const Color(0xFFB71C1C);

    final notifyBg =
        isDark ? const Color(0xFF142236) : const Color(0xFFF0F7FF);
    final notifyBorder = isDark
        ? const Color(0xFF60A5FA).withAlpha(90)
        : const Color(0xFF93C5FD);
    final notifyAccent =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF005FCC);
    final notifyTitleColor =
        isDark ? const Color(0xFFBFDBFE) : const Color(0xFF0B3D91);

    final adsBg =
        isDark ? const Color(0xFF2B2114) : const Color(0xFFFFF8EB);
    final adsBorder = isDark
        ? const Color(0xFFFBBF24).withAlpha(95)
        : const Color(0xFFF59E0B).withAlpha(125);
    final adsAccent =
        isDark ? const Color(0xFFFDBA74) : const Color(0xFF9A4700);
    final adsTitleColor =
        isDark ? const Color(0xFFFDE68A) : const Color(0xFF7C3600);

    final titleStyle =
        (theme.textTheme.titleMedium ?? const TextStyle()).copyWith(
      fontSize: isCompact ? 17 : 18.5,
      fontWeight: FontWeight.w700,
      height: 1.22,
      color: titleColor,
    );
    final fieldLabelStyle =
        (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      height: 1.25,
      color: titleColor,
    );
    final helperStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12,
      height: 1.32,
      color: secondaryColor,
    );
    final infoTitleStyle =
        (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
      height: 1.25,
    );
    final infoBodyStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12.5,
      height: 1.4,
      color: bodyColor,
    );

    Widget buildInfoCard({
      required Color bg,
      required Color border,
      required Color iconColor,
      required Color headingColor,
      required IconData icon,
      required String heading,
      required String text,
    }) {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.all(isCompact ? 10 : 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(icon, size: 16, color: iconColor),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    heading,
                    style: infoTitleStyle.copyWith(color: headingColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(text, style: infoBodyStyle),
          ],
        ),
      );
    }

    final cancelBtn = OutlinedButton(
      onPressed: _saving
          ? null
          : () {
              if (_confirming) {
                setState(() => _confirming = false);
              } else {
                Navigator.pop(context);
              }
            },
      style: OutlinedButton.styleFrom(
        foregroundColor: titleColor,
        side: BorderSide(color: fieldBorder),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Text(_confirming ? 'Назад' : 'Отмена'),
    );

    final Widget? primaryBtn = _error != null
        ? FilledButton(
            onPressed: () {
              setState(() {
                _loading = true;
                _error = null;
              });
              _load();
            },
            style: FilledButton.styleFrom(
              backgroundColor: primaryBtnBg,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Обновить'),
          )
        : !_loading
        ? FilledButton(
            key: const Key('wa_director_submit'),
            onPressed: _saving
                ? null
                : _confirming
                ? _save
                : _confirm,
            style: FilledButton.styleFrom(
              backgroundColor: removing ? dangerBtnBg : primaryBtnBg,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              !_confirming
                  ? 'Далее'
                  : removing
                  ? 'Отключить'
                  : 'Подтвердить номер',
            ),
          )
        : null;

    final hPad = isCompact ? 16.0 : 20.0;

    return PopScope(
      canPop: !_saving,
      child: Dialog(
        backgroundColor: dialogBg,
        surfaceTintColor: Colors.transparent,
        insetPadding: isCompact
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 16)
            : const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: dividerColor),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: isCompact ? 340 : 460,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: removing
                            ? dangerBtnBg.withAlpha(isDark ? 45 : 22)
                            : notifyBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: removing
                              ? dangerBtnBg.withAlpha(110)
                              : notifyBorder,
                        ),
                      ),
                      child: Icon(
                        removing
                            ? Icons.notifications_off_outlined
                            : Icons.notifications_outlined,
                        size: 18,
                        color: removing
                            ? (isDark
                                  ? const Color(0xFFFFB4AB)
                                  : dangerBtnBg)
                            : notifyAccent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        removing
                            ? 'Отключить уведомления директору?'
                            : 'Уведомления директору',
                        style: titleStyle,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: dividerColor),
              Flexible(
                child: Scrollbar(
                  controller: _scrollCtrl,
                  child: SingleChildScrollView(
                    controller: _scrollCtrl,
                    padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 14),
                    child: _loading
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: LinearProgressIndicator(),
                          )
                        : _error != null
                        ? Text(
                            _error!,
                            style: infoBodyStyle.copyWith(fontSize: 13.5),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_confirming)
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: fieldFill,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: fieldBorder),
                                  ),
                                  child: Text(
                                    formatRuPhoneDisplay(
                                      removing ? _current : _proposed,
                                    ),
                                    style:
                                        (theme.textTheme.titleMedium ??
                                                const TextStyle())
                                            .copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: titleColor,
                                    ),
                                  ),
                                )
                              else ...[
                                Text(
                                  'WhatsApp директора',
                                  style: fieldLabelStyle,
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  key: const Key('wa_director_phone'),
                                  controller: _input,
                                  keyboardType: TextInputType.phone,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                    color: titleColor,
                                  ),
                                  onChanged: (_) {
                                    if (_inputError != null) {
                                      setState(() => _inputError = null);
                                    }
                                  },
                                  decoration: InputDecoration(
                                    hintText: '+7 (9__) ___-__-__',
                                    hintStyle: TextStyle(
                                      fontSize: 15,
                                      color: hintColor,
                                    ),
                                    helperText:
                                        'Формат: +7 (9XX) XXX-XX-XX',
                                    helperStyle: helperStyle,
                                    helperMaxLines: 2,
                                    errorText: _inputError,
                                    errorMaxLines: 3,
                                    filled: true,
                                    fillColor: fieldFill,
                                    prefixIcon: Icon(
                                      Icons.phone_outlined,
                                      size: 19,
                                      color: secondaryColor,
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 12,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                        color: fieldBorder,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                        color: fieldBorder,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 12),
                              if (removing)
                                Text(
                                  'Уведомления на этот номер прекратятся. Задания останутся в очереди Pulse AI.',
                                  style: infoBodyStyle.copyWith(fontSize: 13),
                                )
                              else ...[
                                buildInfoCard(
                                  bg: notifyBg,
                                  border: notifyBorder,
                                  iconColor: notifyAccent,
                                  headingColor: notifyTitleColor,
                                  icon: Icons.mark_chat_unread_outlined,
                                  heading: 'Что приходит в WhatsApp',
                                  text:
                                      'По каждому сложному вопросу из личного чата, переданному сотруднику, '
                                      'на этот номер в WhatsApp будут приходить данные обратившегося, адрес и переписка по вопросу.',
                                ),
                                const SizedBox(height: 8),
                                buildInfoCard(
                                  bg: adsBg,
                                  border: adsBorder,
                                  iconColor: adsAccent,
                                  headingColor: adsTitleColor,
                                  icon: Icons.support_agent_rounded,
                                  heading: 'Только внутри УК · АДС отдельно',
                                  text:
                                      'Номер директора нужен только для внутренних уведомлений. '
                                      'При аварии жильцу предлагается номер АДС из реквизитов организации.',
                                ),
                                if (!_confirming && _current != null) ...[
                                  const SizedBox(height: 6),
                                  TextButton(
                                    onPressed: () => _confirm(remove: true),
                                    child: const Text('Убрать номер'),
                                  ),
                                ],
                              ],
                              if (_saving) ...[
                                const SizedBox(height: 10),
                                const LinearProgressIndicator(),
                              ],
                            ],
                          ),
                  ),
                ),
              ),
              Divider(height: 1, color: dividerColor),
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 14),
                child: stackActions
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (primaryBtn != null) ...[
                            primaryBtn,
                            const SizedBox(height: 8),
                          ],
                          cancelBtn,
                        ],
                      )
                    : isCompact
                    ? Row(
                        children: [
                          Expanded(child: cancelBtn),
                          if (primaryBtn != null) ...[
                            const SizedBox(width: 8),
                            Expanded(child: primaryBtn),
                          ],
                        ],
                      )
                    : Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          cancelBtn,
                          ?primaryBtn,
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
