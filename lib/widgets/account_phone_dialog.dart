import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/whatsapp_broadcast_models.dart';
import '../services/whatsapp_broadcast_service.dart';
import '../utils/ru_phone_formatter.dart';
import 'ios_ui.dart';

export '../utils/ru_phone_formatter.dart' show formatRuPhoneDisplay;

/// Общая подсказка для карточки, досье и диалога телефонов счёта.
const gisApplicantPhoneHint =
    'ФИО заявителя из ГИС ЖКХ не подтверждает, кому принадлежит номер.';
const gisOwnerMatchHint =
    'Номер остаётся дополнительным. Совпадение не даёт доступа к личному кабинету или боту и не заменяет согласие на рассылку.\n'
    'Менять роль не нужно. Для согласия жилец сам отправляет с этого номера в WhatsApp текущей организации «Согласен на рассылку» или «Согласна на рассылку». '
    'В «Рассылках WhatsApp» администратор задаёт общий режим для организации. При создании отдельной рассылки можно выбрать прямую отправку для таких номеров без согласия и ответа. '
    '«Стоп» имеет приоритет. Повторное согласие не отменяет отписку.';

/// Результат редактирования телефона лицевого счёта.
class AccountPhoneEditResult {
  final String? phone;
  final String? phoneDisplay;
  final bool extraPhonesChanged;

  const AccountPhoneEditResult({
    this.phone,
    this.phoneDisplay,
    this.extraPhonesChanged = false,
  });
}

/// Диалог добавления / редактирования одного дополнительного контакта Л/С
/// (мать, отец, брат, сестра, родственник, квартирант и т.д.).
Future<AccountPhoneItem?> showAccountExtraPhoneEditorDialog({
  required BuildContext context,
  required WidgetRef ref,
  required int accountId,
  AccountPhoneItem? existing,
}) {
  return showDialog<AccountPhoneItem>(
    context: context,
    builder: (ctx) => _AccountExtraPhoneEditorDialog(
      ref: ref,
      accountId: accountId,
      existing: existing,
    ),
  );
}

class _AccountExtraPhoneEditorDialog extends StatefulWidget {
  final WidgetRef ref;
  final int accountId;
  final AccountPhoneItem? existing;

  const _AccountExtraPhoneEditorDialog({
    required this.ref,
    required this.accountId,
    this.existing,
  });

  @override
  State<_AccountExtraPhoneEditorDialog> createState() =>
      _AccountExtraPhoneEditorDialogState();
}

class _AccountExtraPhoneEditorDialogState
    extends State<_AccountExtraPhoneEditorDialog> {
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _labelCtrl;
  late final TextEditingController _noteCtrl;
  final ScrollController _scrollCtrl = ScrollController();
  late String _relationType;
  late bool _isPrimary;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _phoneCtrl = TextEditingController(
      text: formatRuPhoneDisplay(ex?.phone),
    );
    _labelCtrl = TextEditingController(text: ex?.label ?? '');
    _noteCtrl = TextEditingController(text: ex?.note ?? '');
    _relationType = ex?.relationType ?? 'mother';
    _isPrimary = ex?.isPrimary ?? false;
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _phoneCtrl.dispose();
    _labelCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final raw = _phoneCtrl.text.trim();
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 10 || digits.length > 15) {
      setState(() {
        _error = 'Укажите корректный номер (10–11 цифр), например +7 999 123-45-67';
      });
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final svc = widget.ref.read(whatsappBroadcastServiceProvider);
      final AccountPhoneItem saved;
      if (widget.existing != null) {
        saved = await svc.updateAccountExtraPhone(
          widget.accountId,
          widget.existing!.id,
          ifUnmodifiedSince: widget.existing!.updatedAt,
          phone: raw,
          // Системный статус присваивает сервер. Сохранение подписи не
          // должно подтверждать номер вручную или сбрасывать совпадение.
          relationType: widget.existing!.isGisImport && _relationType == widget.existing!.relationType
              ? null
              : _relationType,
          label: _labelCtrl.text.trim(),
          note: _noteCtrl.text.trim(),
          isPrimary: _isPrimary,
        );
      } else {
        saved = await svc.addAccountExtraPhone(
          widget.accountId,
          phone: raw,
          relationType: _relationType,
          label: _labelCtrl.text.trim(),
          note: _noteCtrl.text.trim(),
          isPrimary: _isPrimary,
        );
      }
      if (!mounted) return;
      Navigator.pop(context, saved);
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? (e.response!.data as Map)['detail']?.toString()
          : null;
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = detail ?? 'Не удалось сохранить номер: ${e.message ?? e}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Ошибка сохранения: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    const saveBtnGreen = Color(0xFF0F766E);
    final screenW = MediaQuery.sizeOf(context).width;
    final isCompact = screenW < 460;
    final textScale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.0);
    final isEdit = widget.existing != null;
    final imported = widget.existing?.isGisImport == true;
    final matched = widget.existing?.isGisOwnerMatch == true;
    final confirmsNumber = imported &&
        (_isPrimary || _relationType != widget.existing!.relationType);
    final losesMatch = matched && !confirmsNumber &&
        normalizeRuPhoneForApi(_phoneCtrl.text) != normalizeRuPhoneForApi(widget.existing!.phone);

    final secondaryTextColor =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF3E4554);
    final hintTextColor =
        isDark ? const Color(0xFFA8B4C4) : const Color(0xFF4B5565);
    final dangerFg =
        isDark ? const Color(0xFFFF8A80) : const Color(0xFFB71C1C);
    final dangerBg =
        isDark ? const Color(0xFF361D22) : const Color(0xFFFEF2F2);
    final dangerBorder = isDark
        ? const Color(0xFFFF8A80).withAlpha(130)
        : const Color(0xFFF87171);
    final phoneIconColor =
        isDark ? const Color(0xFF34D399) : const Color(0xFF0B6B60);
    final cancelFg =
        isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1F2937);
    final cancelBorder = cs.outline.withAlpha(isDark ? 145 : 130);
    final sectionSurfaceBg =
        isDark ? const Color(0xFF1E2534) : const Color(0xFFF8FAFC);
    final sectionBorder = cs.outline.withAlpha(isDark ? 95 : 85);

    final selectedChipBg =
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE);
    final selectedChipFg =
        isDark ? const Color(0xFFE0F2FE) : const Color(0xFF0B3D91);
    final selectedChipBorder = isDark
        ? const Color(0xFF60A5FA).withAlpha(160)
        : const Color(0xFF3B82F6).withAlpha(150);
    final unselectedChipBg =
        isDark ? const Color(0xFF1C2331) : cs.surface;
    final unselectedChipFg =
        isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1F2937);
    final unselectedChipBorder =
        cs.outline.withAlpha(isDark ? 120 : 105);

    final titleStyle =
        (theme.textTheme.titleMedium ?? const TextStyle()).copyWith(
      fontSize: 17,
      fontWeight: FontWeight.w700,
      height: 1.24,
      color: cs.onSurface,
    );
    final sectionLabelStyle =
        (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: cs.onSurface,
    );
    final hintStyle =
        (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
      fontSize: 14,
      color: hintTextColor,
    );
    final chipTextStyle =
        (theme.textTheme.labelMedium ?? const TextStyle()).copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
    );
    final helpTextStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 13,
      height: 1.35,
      color: secondaryTextColor,
    );
    final actionBtnTextStyle =
        (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.2,
    );
    const actionBtnPadding =
        EdgeInsets.symmetric(horizontal: 14, vertical: 11);
    final actionBtnShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
    );

    Widget buildRoleChip({
      Key? key,
      required String label,
      required bool selected,
      required ValueChanged<bool> onSelected,
    }) {
      return ChoiceChip(
        key: key,
        label: Text(
          label,
          style: chipTextStyle.copyWith(
            color: selected ? selectedChipFg : unselectedChipFg,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
        selected: selected,
        selectedColor: selectedChipBg,
        backgroundColor: unselectedChipBg,
        checkmarkColor: selectedChipFg,
        visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        side: BorderSide(
          color: selected ? selectedChipBorder : unselectedChipBorder,
        ),
        onSelected: onSelected,
      );
    }

    final cancelBtn = OutlinedButton(
      onPressed: _saving ? null : () => Navigator.pop(context),
      style: OutlinedButton.styleFrom(
        foregroundColor: cancelFg,
        side: BorderSide(color: cancelBorder),
        padding: actionBtnPadding,
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: actionBtnTextStyle,
        shape: actionBtnShape,
      ),
      child: const Text('Отмена'),
    );

    final saveBtn = FilledButton(
      key: const Key('extra_phone_save_btn'),
      onPressed: _saving ? null : _save,
      style: FilledButton.styleFrom(
        backgroundColor: saveBtnGreen,
        foregroundColor: Colors.white,
        padding: actionBtnPadding,
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: actionBtnTextStyle,
        shape: actionBtnShape,
      ),
      child: _saving
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Text(
              !confirmsNumber
                  ? 'Сохранить'
                  : matched
                      ? 'Подтвердить вручную'
                      : 'Подтвердить номер',
            ),
    );

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 14 : 24,
        vertical: 16,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: isCompact ? 340 : 440),
        child: Scrollbar(
          controller: _scrollCtrl,
          child: SingleChildScrollView(
            controller: _scrollCtrl,
            padding: EdgeInsets.all(isCompact ? 16 : 20),
            child: LayoutBuilder(
              builder: (_, constraints) {
                final stackActions = constraints.maxWidth < 310 * textScale;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isEdit ? 'Изменить контактный номер' : 'Дополнительный номер',
                      style: titleStyle,
                    ),
                    const SizedBox(height: 12),
                    if (matched) ...[
                      Text(
                        widget.existing!.relationLabel,
                        style: theme.textTheme.titleSmall,
                      ),
                      if (!losesMatch && !confirmsNumber)
                        if (widget.existing!.gisWhatsappStatus case final status?)
                          Text(
                            status,
                            style: (theme.textTheme.labelMedium ??
                                    const TextStyle())
                                .copyWith(color: secondaryTextColor),
                          ),
                      const SizedBox(height: 6),
                      Text(
                        '$gisOwnerMatchHint Смена роли или назначение основным подтверждает номер вручную.',
                        style: helpTextStyle,
                      ),
                      const SizedBox(height: 12),
                    ] else if (imported) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: dangerBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: dangerBorder, width: 0.7),
                        ),
                        child: Text(
                          'Это номер из ГИС ЖКХ. Проверьте, кому он принадлежит. '
                          'При смене роли или назначении основным номер станет подтверждённым и сможет участвовать в рассылках.',
                          style: (theme.textTheme.bodySmall ??
                                  const TextStyle())
                              .copyWith(
                            color: dangerFg,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Text('Чей это номер:', style: sectionLabelStyle),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (imported)
                          buildRoleChip(
                            label: matched && !losesMatch
                                ? 'По адресу и ФИО'
                                : 'Не подтверждён',
                            selected: !confirmsNumber,
                            onSelected: (_) => setState(() {
                              _relationType = widget.existing!.relationType;
                              _isPrimary = false;
                            }),
                          ),
                        for (final (key, lbl) in kAccountPhoneRelationPresets)
                          buildRoleChip(
                            key: Key('extra_phone_rel_$key'),
                            label: lbl,
                            selected: _relationType == key,
                            onSelected: (_) =>
                                setState(() => _relationType = key),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text('Номер телефона', style: sectionLabelStyle),
                    const SizedBox(height: 6),
                    TextField(
                      key: const Key('extra_phone_number_input'),
                      controller: _phoneCtrl,
                      autofocus: !isEdit,
                      onChanged: matched ? (_) => setState(() {}) : null,
                      keyboardType: TextInputType.phone,
                      inputFormatters: const [RuPhoneInputFormatter()],
                      decoration: InputDecoration(
                        hintText: '+7 (999) 123-45-67',
                        hintStyle: hintStyle,
                        prefixIcon: Icon(
                          Icons.phone_rounded,
                          color: phoneIconColor,
                          size: 20,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        border: fieldBorder,
                      ),
                    ),
                    if (losesMatch) ...[
                      const SizedBox(height: 6),
                      Text(
                        'После изменения номера контакт вернётся в очередь ручной проверки.',
                        style: (theme.textTheme.bodySmall ?? const TextStyle())
                            .copyWith(color: dangerFg, fontSize: 13),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      'Имя / подпись (необязательно)',
                      style: sectionLabelStyle,
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      key: const Key('extra_phone_label_input'),
                      controller: _labelCtrl,
                      minLines: 1,
                      maxLines: imported ? 4 : 1,
                      keyboardType: TextInputType.text,
                      decoration: InputDecoration(
                        hintText: 'Например: Мама Аминат или Брат Руслан',
                        hintStyle: hintStyle,
                        hintMaxLines: 2,
                        prefixIcon: Icon(
                          Icons.person_outline_rounded,
                          size: 20,
                          color: secondaryTextColor,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        border: fieldBorder,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Комментарий (необязательно)',
                      style: sectionLabelStyle,
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _noteCtrl,
                      decoration: InputDecoration(
                        hintText: 'Например: звонить после 18:00',
                        hintStyle: hintStyle,
                        hintMaxLines: 2,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        border: fieldBorder,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      decoration: BoxDecoration(
                        color: sectionSurfaceBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: sectionBorder, width: 0.8),
                      ),
                      child: SwitchListTile.adaptive(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 2,
                        ),
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        title: Text(
                          'Сделать основным номером Л/С',
                          style: (theme.textTheme.bodyMedium ??
                                  const TextStyle())
                              .copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            height: 1.28,
                            color: cs.onSurface,
                          ),
                        ),
                        value: _isPrimary,
                        onChanged: (v) => setState(() => _isPrimary = v),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: dangerBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: dangerBorder, width: 0.7),
                        ),
                        child: Text(
                          _error!,
                          style: (theme.textTheme.bodySmall ??
                                  const TextStyle())
                              .copyWith(
                            fontSize: 12.5,
                            color: dangerFg,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    if (stackActions)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          cancelBtn,
                          const SizedBox(height: 8),
                          saveBtn,
                        ],
                      )
                    else
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [cancelBtn, saveBtn],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Быстрый iOS 26 диалог добавления / изменения основного и дополнительных телефонов Л/С.
///
/// Возвращает [AccountPhoneEditResult] при успешном сохранении или `null` при отмене.
Future<AccountPhoneEditResult?> showAccountPhoneDialog({
  required BuildContext context,
  required WidgetRef ref,
  required int accountId,
  String? currentPhone,
  String? accountLabel,
}) {
  return showDialog<AccountPhoneEditResult>(
    context: context,
    builder: (ctx) => _AccountPhoneDialog(
      ref: ref,
      accountId: accountId,
      currentPhone: currentPhone,
      accountLabel: accountLabel,
    ),
  );
}

class _AccountPhoneDialog extends StatefulWidget {
  final WidgetRef ref;
  final int accountId;
  final String? currentPhone;
  final String? accountLabel;

  const _AccountPhoneDialog({
    required this.ref,
    required this.accountId,
    this.currentPhone,
    this.accountLabel,
  });

  @override
  State<_AccountPhoneDialog> createState() => _AccountPhoneDialogState();
}

class _AccountPhoneDialogState extends State<_AccountPhoneDialog> {
  late final TextEditingController _ctrl;
  final ScrollController _scrollCtrl = ScrollController();
  String? _currentPrimaryPhone;
  String? _accountVersion;
  bool _versionConflict = false;
  bool _saving = false;
  bool _loadingExtras = true;
  bool _extrasChanged = false;
  List<AccountPhoneItem> _extraPhones = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _currentPrimaryPhone = widget.currentPhone;
    _ctrl = TextEditingController(
      text: formatRuPhoneDisplay(widget.currentPhone),
    );
    _loadExtras();
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _loadExtras() async {
    try {
      final snapshot = await widget.ref
          .read(whatsappBroadcastServiceProvider)
          .accountPhonesSnapshot(widget.accountId);
      if (!mounted) return;
      setState(() {
        _extraPhones = snapshot.items;
        if (snapshot.updatedAt != null) {
          final initial = formatRuPhoneDisplay(_currentPrimaryPhone);
          final latest = formatRuPhoneDisplay(snapshot.primary);
          if (_ctrl.text == initial) {
            _ctrl.text = latest;
            _currentPrimaryPhone = snapshot.primary;
          } else if (initial != latest) {
            _versionConflict = true;
            _error = 'Телефон уже изменён. Откройте карточку повторно.';
            _loadingExtras = false;
            return;
          }
        }
        _accountVersion = snapshot.updatedAt;
        _loadingExtras = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingExtras = false);
    }
  }

  Future<void> _addOrEditExtra([AccountPhoneItem? existing]) async {
    final res = await showAccountExtraPhoneEditorDialog(
      context: context,
      ref: widget.ref,
      accountId: widget.accountId,
      existing: existing,
    );
    if (res != null && mounted) {
      _extrasChanged = true;
      if (res.isPrimary) {
        _currentPrimaryPhone = res.phone;
        _ctrl.text = formatRuPhoneDisplay(res.phone);
      }
      await _loadExtras();
    }
  }

  Future<void> _deleteExtra(AccountPhoneItem item) async {
    try {
      final resp = await widget.ref
          .read(whatsappBroadcastServiceProvider)
          .deleteAccountExtraPhone(widget.accountId, item.id);
      if (!mounted) return;
      _extrasChanged = true;
      if (resp['primary_phone_cleared'] == true) {
        _currentPrimaryPhone = null;
        _ctrl.text = '';
      }
      setState(() {
        _accountVersion = resp['updated_at']?.toString() ?? _accountVersion;
        _extraPhones = _extraPhones.where((e) => e.id != item.id).toList();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Не удалось удалить номер: $e');
    }
  }

  Future<void> _save({bool clear = false}) async {
    if (_loadingExtras || _saving || _versionConflict) return;
    final raw = clear ? '' : _ctrl.text.trim();
    if (!clear && raw.isNotEmpty) {
      final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.length < 10 || digits.length > 15) {
        setState(() {
          _error = 'Укажите корректный номер (10–11 цифр), например +7 999 123-45-67';
        });
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final svc = widget.ref.read(whatsappBroadcastServiceProvider);
      final data = await svc.updateAccountPhone(
        widget.accountId, raw, ifUnmodifiedSince: _accountVersion,
      );
      if (!mounted) return;
      Navigator.pop(
        context,
        AccountPhoneEditResult(
          phone: data['phone']?.toString(),
          phoneDisplay: data['phone_display']?.toString(),
          extraPhonesChanged: _extrasChanged,
        ),
      );
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? (e.response!.data as Map)['detail']?.toString()
          : null;
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = detail ?? 'Не удалось сохранить номер: ${e.message ?? e}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Ошибка сохранения: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    const waBrandGreen = Color(0xFF25D366);
    const saveBtnGreen = Color(0xFF0F766E);
    final screenW = MediaQuery.sizeOf(context).width;
    final isCompact = screenW < 460;
    final textScale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.0);
    final hasExisting = _currentPrimaryPhone != null &&
        _currentPrimaryPhone!.trim().isNotEmpty;

    final secondaryTextColor =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF3E4554);
    final hintTextColor =
        isDark ? const Color(0xFFA8B4C4) : const Color(0xFF4B5565);
    final actionBlue =
        isDark ? const Color(0xFF60A5FA) : const Color(0xFF005FCC);
    final addBtnBg =
        isDark ? const Color(0xFF162338) : const Color(0xFFEFF6FF);
    final addBtnBorder = isDark
        ? const Color(0xFF60A5FA).withAlpha(95)
        : const Color(0xFF93C5FD);
    final dangerFg =
        isDark ? const Color(0xFFFF8A80) : const Color(0xFFB71C1C);
    final dangerBg =
        isDark ? const Color(0xFF361D22) : const Color(0xFFFEF2F2);
    final dangerBorder = isDark
        ? const Color(0xFFFF8A80).withAlpha(130)
        : const Color(0xFFF87171);
    final primaryBadgeColor =
        isDark ? const Color(0xFF34D399) : const Color(0xFF0B6B60);
    final cancelFg =
        isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1F2937);
    final cancelBorder = cs.outline.withAlpha(isDark ? 145 : 130);
    final extraCardBg =
        isDark ? const Color(0xFF1E2534) : const Color(0xFFF8FAFC);
    final extraCardBorder = cs.outline.withAlpha(isDark ? 95 : 85);

    final titleStyle =
        (theme.textTheme.titleMedium ?? const TextStyle()).copyWith(
      fontSize: 17,
      fontWeight: FontWeight.w700,
      height: 1.24,
      color: cs.onSurface,
    );
    final accountLabelStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      height: 1.32,
      color: secondaryTextColor,
    );
    final helpStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12.5,
      height: 1.38,
      color: secondaryTextColor,
    );
    final fieldLabelStyle =
        (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: cs.onSurface,
    );
    final sectionTitleStyle =
        (theme.textTheme.titleSmall ?? const TextStyle()).copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      height: 1.28,
      color: cs.onSurface,
    );
    final extraPhoneNumberStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w500,
      color: secondaryTextColor,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final actionBtnTextStyle =
        (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.2,
    );
    const actionBtnPadding =
        EdgeInsets.symmetric(horizontal: 14, vertical: 11);
    final actionBtnShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );

    final deleteBtn = hasExisting
        ? OutlinedButton(
            onPressed: _saving || _loadingExtras || _versionConflict
                ? null
                : () => _save(clear: true),
            style: OutlinedButton.styleFrom(
              foregroundColor: dangerFg,
              backgroundColor: dangerBg,
              side: BorderSide(color: dangerBorder),
              padding: actionBtnPadding,
              minimumSize: const Size(0, 44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: actionBtnTextStyle,
              shape: actionBtnShape,
            ),
            child: const Text('Удалить'),
          )
        : null;

    final cancelBtn = OutlinedButton(
      onPressed: _saving
          ? null
          : () => Navigator.pop(
                context,
                _extrasChanged
                    ? AccountPhoneEditResult(
                        phone: _currentPrimaryPhone,
                        phoneDisplay:
                            formatRuPhoneDisplay(_currentPrimaryPhone),
                        extraPhonesChanged: true,
                      )
                    : null,
              ),
      style: OutlinedButton.styleFrom(
        foregroundColor: cancelFg,
        side: BorderSide(color: cancelBorder),
        padding: actionBtnPadding,
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: actionBtnTextStyle,
        shape: actionBtnShape,
      ),
      child: const Text('Отмена'),
    );

    final saveBtn = FilledButton(
      key: const Key('account_phone_save_btn'),
      onPressed: _saving || _loadingExtras || _versionConflict
          ? null
          : () => _save(),
      style: FilledButton.styleFrom(
        backgroundColor: saveBtnGreen,
        foregroundColor: Colors.white,
        padding: actionBtnPadding,
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: actionBtnTextStyle,
        shape: actionBtnShape,
      ),
      child: _saving
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Text('Сохранить'),
    );

    final addExtraBtn = TextButton.icon(
      key: const Key('account_add_extra_phone_btn'),
      onPressed: _saving ? null : () => _addOrEditExtra(),
      icon: const Icon(Icons.add_rounded, size: 16),
      label: const Text('Добавить'),
      style: TextButton.styleFrom(
        foregroundColor: actionBlue,
        backgroundColor: addBtnBg,
        side: BorderSide(color: addBtnBorder, width: 0.8),
        minimumSize: const Size(0, 36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        textStyle: (theme.textTheme.labelMedium ?? const TextStyle()).copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 14 : 24,
        vertical: 16,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: isCompact ? 340 : 440),
        child: Scrollbar(
          controller: _scrollCtrl,
          child: SingleChildScrollView(
            controller: _scrollCtrl,
            padding: EdgeInsets.all(isCompact ? 16 : 20),
            child: LayoutBuilder(
              builder: (_, constraints) {
                final stackActions = constraints.maxWidth < 330 * textScale;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const IosSquircleIcon(
                          icon: Icons.phone_rounded,
                          color: waBrandGreen,
                          size: 36,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            hasExisting
                                ? 'Телефоны абонента'
                                : 'Добавить телефон',
                            style: titleStyle,
                          ),
                        ),
                      ],
                    ),
                    if (widget.accountLabel != null &&
                        widget.accountLabel!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: extraCardBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: extraCardBorder,
                            width: 0.7,
                          ),
                        ),
                        child: Text(
                          widget.accountLabel!.replaceAllMapped(
                            RegExp(r'№\s+'),
                            (_) => '№\u00A0',
                          ),
                          style: accountLabelStyle,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text(
                      'Основной номер сохранится в Л/С; ниже можно привязать сколько угодно доп. номеров (мать, отец, брат, родственники).',
                      style: helpStyle,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Основной телефон (WhatsApp)',
                      style: fieldLabelStyle,
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      key: const Key('account_phone_input'),
                      controller: _ctrl,
                      autofocus: true,
                      keyboardType: TextInputType.phone,
                      inputFormatters: const [RuPhoneInputFormatter()],
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _saving ? null : _save(),
                      decoration: InputDecoration(
                        hintText: '+7 (999) 123-45-67',
                        hintStyle: (theme.textTheme.bodyMedium ??
                                const TextStyle())
                            .copyWith(color: hintTextColor),
                        prefixIcon: Icon(
                          Icons.chat_rounded,
                          color: primaryBadgeColor,
                          size: 20,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Text(
                            'Дополнительные номера (${_extraPhones.length})',
                            style: sectionTitleStyle,
                          ),
                          addExtraBtn,
                        ],
                      ),
                    ),
                    if (_extraPhones.any((ep) => ep.isGisCandidate)) ...[
                      const SizedBox(height: 6),
                      Text(gisApplicantPhoneHint, style: helpStyle),
                    ],
                    if (_extraPhones.any((ep) => ep.isGisOwnerMatch)) ...[
                      const SizedBox(height: 6),
                      Text(gisOwnerMatchHint, style: helpStyle),
                    ],
                    if (_loadingExtras)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: LinearProgressIndicator(minHeight: 2),
                      )
                    else if (_extraPhones.isEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Нет доп. номеров (можно добавить номер матери, отца, брата, родственника)',
                        style: helpStyle,
                      ),
                    ] else
                      ..._extraPhones.map(
                        (ep) => Container(
                          margin: const EdgeInsets.only(top: 8),
                          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                          decoration: BoxDecoration(
                            color: extraCardBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: extraCardBorder,
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          ep.displayTitle,
                                          style: (theme.textTheme.bodyMedium ??
                                                  const TextStyle())
                                              .copyWith(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: cs.onSurface,
                                          ),
                                        ),
                                        if (ep.isPrimary)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: primaryBadgeColor
                                                  .withAlpha(isDark ? 36 : 24),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              border: Border.all(
                                                color: primaryBadgeColor
                                                    .withAlpha(80),
                                                width: 0.6,
                                              ),
                                            ),
                                            child: Text(
                                              'Основной',
                                              style: (theme.textTheme
                                                          .labelSmall ??
                                                      const TextStyle())
                                                  .copyWith(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                color: primaryBadgeColor,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      ep.phoneDisplay ?? ep.phone,
                                      style: extraPhoneNumberStyle,
                                    ),
                                    if (ep.gisWhatsappStatus
                                        case final status?) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        status,
                                        style: (theme.textTheme.labelMedium ??
                                                const TextStyle())
                                            .copyWith(
                                          color: secondaryTextColor,
                                        ),
                                      ),
                                    ],
                                    if (ep.isGisImport &&
                                        ep.note?.isNotEmpty == true) ...[
                                      const SizedBox(height: 2),
                                      Text(ep.note!, style: helpStyle),
                                    ],
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Изменить',
                                icon: Icon(
                                  Icons.edit_outlined,
                                  size: 18,
                                  color: secondaryTextColor,
                                ),
                                style: IconButton.styleFrom(
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  visualDensity: VisualDensity.compact,
                                ),
                                constraints: const BoxConstraints(
                                  minWidth: 38,
                                  minHeight: 38,
                                ),
                                onPressed:
                                    _saving ? null : () => _addOrEditExtra(ep),
                              ),
                              IconButton(
                                tooltip: 'Удалить',
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: dangerFg,
                                ),
                                style: IconButton.styleFrom(
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  visualDensity: VisualDensity.compact,
                                ),
                                constraints: const BoxConstraints(
                                  minWidth: 38,
                                  minHeight: 38,
                                ),
                                onPressed:
                                    _saving ? null : () => _deleteExtra(ep),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: dangerBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: dangerBorder, width: 0.7),
                        ),
                        child: Text(
                          _error!,
                          style: (theme.textTheme.bodySmall ??
                                  const TextStyle())
                              .copyWith(
                            fontSize: 12.5,
                            color: dangerFg,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    if (stackActions)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (deleteBtn != null) ...[
                            deleteBtn,
                            const SizedBox(height: 8),
                          ],
                          cancelBtn,
                          const SizedBox(height: 8),
                          saveBtn,
                        ],
                      )
                    else
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ?deleteBtn,
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [cancelBtn, saveBtn],
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
