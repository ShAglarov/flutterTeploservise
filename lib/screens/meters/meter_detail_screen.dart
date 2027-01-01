/// Карточка прибора учёта: паспорт, ресурсы, привязанные ЛС/комнаты/связи,
/// график расхода, история показаний, цепочка замен и операции жизненного цикла.
library;

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/offline_identity.dart';
import '../../models/action_log_models.dart';
import '../../models/meter_models.dart';
import '../../models/permission_key.dart';
import '../../providers/meter_providers.dart';
import '../../services/meter_service.dart';
import '../../services/permission_service.dart';
import '../../services/realtime_event_bus.dart';
import '../../services/tenant_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/offline_write.dart';
import '../../utils/realtime_screen_mixin.dart';
import '../../utils/server_recovery.dart';
import '../../widgets/field_label_fit.dart';
import '../../widgets/ios_ui.dart';
import '../../widgets/meters/meter_form_sheet.dart';
import '../../widgets/meters/meter_help_sheet.dart';
import '../../widgets/meters/meter_lifecycle_dialogs.dart';
import '../../widgets/meters/meter_reading_sheet.dart';

class MeterDetailScreen extends ConsumerStatefulWidget {
  final int meterId;

  const MeterDetailScreen({super.key, required this.meterId});

  @override
  ConsumerState<MeterDetailScreen> createState() => _MeterDetailScreenState();
}

class _MeterDetailScreenState extends ConsumerState<MeterDetailScreen>
    with RealtimeScreenMixin<MeterDetailScreen>, ServerRecovery<MeterDetailScreen> {
  MeterModel? _meter;
  List<MeterValueModel> _values = const [];
  List<ActionLogEntry> _logs = const [];
  bool _loading = true;
  String? _error;
  bool _showInactiveValues = false;
  bool? _pendingInactiveValues;
  int? _selectedResourceId;
  int _loadGeneration = 0;
  bool _reading = false;

  int _writeEpoch = 0;
  bool _deleting = false;
  DialogRoute<bool>? _confirmation;

  Future<bool> _confirm(WidgetBuilder builder) async {
    if (_confirmation != null || !recoveryAccess) return false;
    final route = DialogRoute<bool>(context: context, builder: builder);
    _confirmation = route;
    try {
      return await Navigator.of(context, rootNavigator: true).push(route) == true;
    } finally {
      _confirmation = null;
    }
  }

  // Закрываем только своё окно, даже если поверх уже открыт другой маршрут.
  void _dismissConfirmation() {
    final route = _confirmation;
    if (route == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive) route.navigator?.removeRoute(route, false);
    });
  }

  Future<bool> _confirmDestructive({
    required String title,
    required String message,
    required String label,
    required IconData icon,
  }) => _confirm((ctx) => AlertDialog(
    scrollable: true,
    title: Row(children: [
      IosSquircleIcon(icon: icon, color: AppTheme.red(ctx), size: 32),
      const SizedBox(width: 12),
      Expanded(child: Text(title)),
    ]),
    content: Text(message),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(ctx, false),
        child: const Text('Отмена'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: AppTheme.red(ctx)),
        onPressed: () => Navigator.pop(ctx, true),
        child: Text(label),
      ),
    ],
  ));

  void _accessChanged() {
    if (recoveryAccess) {
      _load();
      return;
    }
    ++_writeEpoch;
    _dismissConfirmation();
    ++_loadGeneration;
    setState(() {
      _meter = null;
      _logs = const [];
      _values = const [];
      _pendingInactiveValues = null;
      _selectedResourceId = null;
      _showInactiveValues = false;
      _loading = false;
    });
  }

  bool _can(String permission) =>
      recoveryAccess && ref.read(permissionStateProvider).hasPermission(permission);

  bool _stillCurrent(MeterModel shown, int epoch) {
    if (!_can(PermissionKey.meterWrite) || epoch != _writeEpoch) return false;
    final current = _meter;
    if (current == null || shown.id != current.id) return false;
    if (shown.updatedAt != current.updatedAt ||
        shown.createdAt != current.createdAt ||
        shown.serialNumber != current.serialNumber ||
        shown.status != current.status) {
      _toast('Прибор изменился. Проверьте обновлённый паспорт.', isError: true);
      return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    subscribeRecovery(
      canRead: (rights) => rights.hasPermission(PermissionKey.meterRead),
      refresh: () => _load(silent: true, recovery: true),
    );
    ref.listenManual(tenantSessionProvider, (_, _) => _accessChanged());
    ref.listenManual(offlineIdentityProvider, (_, _) => _accessChanged());
    ref.listenManual(permissionStateProvider, (before, rights) {
      if (before?.hasPermission(PermissionKey.meterWrite) !=
          rights.hasPermission(PermissionKey.meterWrite)) {
        ++_writeEpoch;
        if (!rights.hasPermission(PermissionKey.meterWrite)) _dismissConfirmation();
      }
      if (!rights.hasPermission(PermissionKey.actionLogRead)) _logs = const [];
      if (before?.hasPermission(PermissionKey.meterRead) !=
          rights.hasPermission(PermissionKey.meterRead)) {
        _accessChanged();
      }
    });
    _load();
    subscribeRealtime(
      const {'meter', 'meter_value', 'account'},
      readsFromServer: true,
      where: (e) {
        if (e.entityType != 'account') return affectsMeter(e, widget.meterId);
        // Переименование ЛС приходит без события ПУ. В паспорте видны
        // и дополнительные ЛС. При первом чтении состав ещё неизвестен.
        final meter = _meter;
        return meter == null
            ? _loading
            : meter.accounts.any((a) => e.affectsId(a.accountId));
      },
      onEvents: (events) {
        if (!recoveryAccess) return;
        // Изменения показаний могут прийти в одной пачке с удалением ПУ.
        final passport = events.where((e) => e.entityType == 'meter').lastOrNull;
        if (passport != null &&
            passport.action == RealtimeAction.delete &&
            passport.affectsId(widget.meterId)) {
          _markDeleted();
          return;
        }
        _load(
          silent: true,
          accountsOnly: events.every((e) => e.entityType == 'account'),
        );
      },
    );
  }

  @override
  void didUpdateWidget(covariant MeterDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.meterId == widget.meterId) return;
    ++_writeEpoch;
    _dismissConfirmation();
    _meter = null;
    _values = const [];
    _logs = const [];
    _selectedResourceId = null;
    _showInactiveValues = false;
    _pendingInactiveValues = null;
    _load();
  }

  void _markDeleted() {
    _dismissConfirmation();
    ++_loadGeneration;
    setState(() {
      _loading = false;
      _meter = null;
      _values = const [];
      _logs = const [];
      _pendingInactiveValues = null;
      _error = 'Прибор удалён на другом устройстве';
    });
    final route = ModalRoute.of(context);
    if (route != null && route.isCurrent && !route.isFirst) {
      _toast(_error!, isError: true);
      Navigator.of(context).pop();
    }
  }

  Future<void> _load({
    bool silent = false,
    bool recovery = false,
    bool accountsOnly = false,
  }) async {
    if (!recoveryAccess) return;
    final generation = ++_loadGeneration;
    bool current() => recoveryAccess && generation == _loadGeneration && (!recovery || recoveryAllowed);
    // Обновление по событию может опередить ответ на смену фильтра.
    // Последний запрос подтверждает сразу и строки, и состояние кнопки.
    final pending = _pendingInactiveValues;
    final includeInactive = pending ?? _showInactiveValues;
    final keepVisible = _meter != null && (silent || pending != null);
    // Если новое событие обгоняет запрос показаний, доводим его до конца
    // вместе с паспортом. Сама правка ЛС показания не затрагивает.
    final reuseValues = accountsOnly && keepVisible && !_reading && pending == null;
    _reading = true;
    if (!keepVisible) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final svc = ref.read(meterServiceProvider);
      final results = await Future.wait([
        svc.getMeter(widget.meterId),
        if (!reuseValues)
          svc.listValues(
            widget.meterId,
            includeInactive: includeInactive,
            limit: 200,
          ),
      ], eagerError: true);
      if (!current()) return;
      final meter = results[0] as MeterModel;
      final vals = reuseValues ? _values : results[1] as List<MeterValueModel>;
      setState(() {
        _meter = meter;
        _values = vals;
        _showInactiveValues = includeInactive;
        _pendingInactiveValues = null;
        if (!meter.resources.any((resource) => resource.id == _selectedResourceId)) {
          _selectedResourceId = meter.primaryResource?.id;
        }
        _loading = false;
        _error = null;
      });
      if (_can(PermissionKey.actionLogRead)) {
        unawaited(_loadAudit(svc, generation, recovery: recovery));
      } else if (_logs.isNotEmpty) {
        setState(() => _logs = const []);
      }
    } catch (e) {
      if (!current()) return;
      if (e is DioException && e.response?.statusCode == 404 && _meter != null) {
        _markDeleted();
        return;
      }
      final error = extractMeterError(e);
      final denied = error.statusCode == 401 || error.statusCode == 403;
      if (keepVisible && !denied) {
        if (pending != null || _loading) {
          setState(() {
            _loading = false;
            _pendingInactiveValues = null;
          });
        }
        if (pending != null) {
          _toast('Фильтр не изменён. ${error.message}', isError: true);
        }
        return;
      }
      setState(() {
        _loading = false;
        _pendingInactiveValues = null;
        if (denied) {
          _dismissConfirmation();
          _meter = null;
          _values = const [];
          _logs = const [];
        }
        _error = error.message;
      });
    } finally {
      if (generation == _loadGeneration) _reading = false;
    }
  }

  // Журнал может быть недоступен по правам. Паспорт и показания
  // отображаются независимо от времени ответа журнала.
  Future<void> _loadAudit(MeterService service, int generation, {bool recovery = false}) async {
    List<ActionLogEntry> logs;
    try {
      logs = await service.listMeterAuditLogs(widget.meterId, limit: 20);
    } catch (_) {
      logs = const [];
    }
    if (!mounted || generation != _loadGeneration) return;
    if (!_can(PermissionKey.actionLogRead) || (recovery && !recoveryAllowed)) {
      return;
    }
    if (_logs.isEmpty && logs.isEmpty) return;
    setState(() => _logs = logs);
  }

  void _toast(String msg, {bool isError = false}) {
    if (!recoveryAccess) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor:
            isError ? AppTheme.red(context) : AppTheme.green(context),
      ),
    );
  }

  Future<void> _onAddReading() async {
    final m = _meter;
    if (m == null) return;
    final res = await showMeterReadingSheet(context, meter: m, source: 'api');
    if (res != null) {
      _toast('Показание сохранено');
      await _load(silent: true);
    }
  }

  Future<void> _onEdit() async {
    final m = _meter;
    if (m == null) return;
    final updated = await showMeterFormSheet(context, existing: m);
    if (updated != null) {
      _toast('Прибор учёта обновлён');
      await _load(silent: true);
    }
  }

  Future<void> _onVerify() async {
    final m = _meter;
    if (m == null) return;
    final res = await showVerifyMeterDialog(context, meter: m);
    if (res != null) {
      _toast('Поверка зафиксирована');
      await _load(silent: true);
    }
  }

  Future<void> _onReplace() async {
    final m = _meter;
    if (m == null) return;
    final res = await showReplaceMeterDialog(context, meter: m);
    if (res != null && mounted) {
      _toast('ПУ заменён на № ${res.newMeter.serialNumber}');
      await _load(silent: true);
    }
  }

  Widget _buildArchiveField({
    required BuildContext context,
    required bool useExternalLabel,
    required String label,
    required Widget field,
  }) {
    if (!useExternalLabel) return field;
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          softWrap: true,
          style: TextStyle(
            fontSize: 13,
            height: 1.28,
            fontWeight: FontWeight.w600,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 5),
        field,
      ],
    );
  }

  Future<void> _onArchive() async {
    final m = _meter;
    if (m == null || !_can(PermissionKey.meterWrite)) return;
    final epoch = _writeEpoch;
    DateTime archiveDate = DateTime.now();
    String reason = 'dismantled';
    final noteCtrl = TextEditingController();

    final confirmed = await _confirm(
      (dlgCtx) => StatefulBuilder(
        builder: (dlgCtx, ss) {
          final theme = Theme.of(dlgCtx);
          final isDark = theme.brightness == Brightness.dark;
          final accent = AppTheme.accent(dlgCtx);
          final secondary =
              isDark ? const Color(0xFFC7C7CC) : const Color(0xFF42424C);
          final warningColor =
              isDark ? const Color(0xFFFFB340) : const Color(0xFF9A3412);
          final media = MediaQuery.of(dlgCtx);
          final size = media.size;
          final usableH = size.height - media.viewInsets.bottom;
          final screenW = size.width;
          final isNarrow = screenW < 420;
          final isUltraShort = usableH < 250;
          final isShort = size.height < 420 || usableH < 360;
          final dialogWidth = isNarrow
              ? (screenW - 28).clamp(240.0, 380.0)
              : (size.height < 420
                  ? (screenW - 32).clamp(360.0, 480.0)
                  : 380.0);
          final titleIconTheme = isUltraShort
              ? IconButtonThemeData(
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    minimumSize: const Size(44, 44),
                    padding: const EdgeInsets.all(8),
                  ),
                )
              : theme.iconButtonTheme;
          final compactActionPad = isUltraShort
              ? const EdgeInsets.symmetric(horizontal: 14, vertical: 6)
              : null;
          final compactMinSize = isUltraShort ? const Size(44, 44) : null;
          final compactTapTarget =
              isUltraShort ? MaterialTapTargetSize.shrinkWrap : null;

          final fieldLabelStyle = TextStyle(
            fontSize: 14,
            letterSpacing: 0,
            color: secondary,
          );
          final helperStyle = TextStyle(
            fontSize: 12,
            height: 1.38,
            color: secondary,
          );

          return Padding(
            padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
            child: MediaQuery.removeViewInsets(
              context: dlgCtx,
              removeBottom: true,
              child: AlertDialog(
            insetPadding: EdgeInsets.symmetric(
              horizontal: isNarrow ? 14 : 24,
              vertical:
                  isUltraShort ? 2 : (isShort ? 8 : (isNarrow ? 16 : 20)),
            ),
            titlePadding: EdgeInsets.fromLTRB(
              isNarrow ? 16 : 24,
              isUltraShort ? 2 : (isShort ? 12 : (isNarrow ? 16 : 20)),
              isNarrow ? 10 : 16,
              isUltraShort ? 0 : (isShort ? 2 : (isNarrow ? 4 : 8)),
            ),
            contentPadding: EdgeInsets.fromLTRB(
              isNarrow ? 16 : 24,
              isUltraShort ? 0 : (isShort ? 4 : (isNarrow ? 8 : 10)),
              isNarrow ? 16 : 24,
              isUltraShort ? 0 : (isShort ? 4 : (isNarrow ? 8 : 10)),
            ),
            actionsPadding: EdgeInsets.fromLTRB(
              isNarrow ? 16 : 24,
              isUltraShort ? 0 : (isShort ? 2 : 4),
              isNarrow ? 16 : 24,
              isUltraShort ? 2 : (isShort ? 10 : (isNarrow ? 14 : 18)),
            ),
            title: Row(
              crossAxisAlignment: isUltraShort
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    'Архивировать ПУ № ${m.serialNumber}?',
                    maxLines: isUltraShort ? 1 : null,
                    overflow: isUltraShort ? TextOverflow.ellipsis : null,
                    softWrap: !isUltraShort,
                  ),
                ),
                IconButtonTheme(
                  data: titleIconTheme,
                  child: const MeterHelpButton(
                    initialSection: MeterHelpSection.meters,
                    compact: true,
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: dialogWidth,
              child: LayoutBuilder(
                builder: (ctx, box) {
                  final textScale = MediaQuery.textScalerOf(ctx).scale(1.0);
                  final clampedScale = textScale.clamp(1.0, 1.5);
                  final fieldGap = textScale >= 1.3 ? 14.0 : 12.0;
                  final fieldContentPadding = size.height < 420
                      ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
                      : null;

                  final fieldHorizontalInset = fieldLabelInset(
                    ctx, contentPadding: fieldContentPadding,
                  );
                  final dateUseExternal = !fieldLabelFits(
                    ctx,
                    'Дата архивации',
                    box.maxWidth,
                    labelStyle: fieldLabelStyle,
                    horizontalInset: fieldHorizontalInset,
                  );
                  final reasonUseExternal = !fieldLabelFits(
                    ctx,
                    'Причина',
                    box.maxWidth,
                    labelStyle: fieldLabelStyle,
                    horizontalInset: fieldHorizontalInset + 24,
                  );
                  final noteUseExternal = !fieldLabelFits(
                    ctx,
                    'Примечание',
                    box.maxWidth,
                    labelStyle: fieldLabelStyle,
                    horizontalInset: fieldHorizontalInset,
                  );

                  return SingleChildScrollView(
                    padding: const EdgeInsets.only(top: 2, bottom: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: dateUseExternal ? 10 : fieldGap,
                          ),
                          child: Text(
                            'Используйте архив при демонтаже без установки нового прибора. Если счётчик меняют на новый — выберите «Заменить».',
                            softWrap: true,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: secondary,
                            ),
                          ),
                        ),
                        if (m.hasGisNumber)
                          Container(
                            margin: EdgeInsets.only(
                              bottom: dateUseExternal ? 10 : fieldGap,
                            ),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppTheme.orange(ctx)
                                  .withAlpha(isDark ? 30 : 22),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: warningColor.withAlpha(isDark ? 110 : 85),
                              ),
                            ),
                            child: Text(
                              'После локальной архивации прибор попадёт в очередь ручных действий — его нужно также архивировать в ЛК ГИС ЖКХ.',
                              softWrap: true,
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.38,
                                fontWeight: FontWeight.w500,
                                color: warningColor,
                              ),
                            ),
                          ),
                        _buildArchiveField(
                          context: ctx,
                          useExternalLabel: dateUseExternal,
                          label: 'Дата архивации',
                          field: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () async {
                              final d = await showDatePicker(
                                context: dlgCtx,
                                initialDate: archiveDate,
                                firstDate: DateTime(2000),
                                lastDate:
                                    DateTime.now().add(const Duration(days: 31)),
                              );
                              if (d != null && dlgCtx.mounted) ss(() => archiveDate = d);
                            },
                            child: InputDecorator(
                              decoration: InputDecoration(
                                labelText:
                                    dateUseExternal ? null : 'Дата архивации',
                                labelStyle: fieldLabelStyle,
                                border: const OutlineInputBorder(),
                                isDense: true,
                                contentPadding: fieldContentPadding,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.calendar_today_rounded,
                                    size: 17,
                                    color: accent,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      MeterUiHelper.formatIsoDateRu(
                                        MeterUiHelper.toIsoDate(archiveDate),
                                      ),
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: fieldGap),
                        _buildArchiveField(
                          context: ctx,
                          useExternalLabel: reasonUseExternal,
                          label: 'Причина',
                          field: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: reason,
                            isDense: false,
                            itemHeight: null,
                            decoration: InputDecoration(
                              labelText: reasonUseExternal ? null : 'Причина',
                              labelStyle: fieldLabelStyle,
                              helperText:
                                  'Причина снятия прибора с учёта из акта',
                              helperMaxLines: 6,
                              helperStyle: helperStyle,
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: [
                              for (final c in MeterUiHelper.archiveReasonCodes)
                                DropdownMenuItem(
                                  value: c,
                                  child: Text(
                                    MeterUiHelper.archiveReasonLabel(c),
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null) ss(() => reason = v);
                            },
                          ),
                        ),
                        SizedBox(height: fieldGap),
                        _buildArchiveField(
                          context: ctx,
                          useExternalLabel: noteUseExternal,
                          label: 'Примечание',
                          field: TextField(
                            controller: noteCtrl,
                            scrollPadding: EdgeInsets.fromLTRB(
                              20,
                              (noteUseExternal
                                      ? 34.0
                                      : (isUltraShort ? 16.0 : 22.0)) *
                                  clampedScale,
                              20,
                              isUltraShort ? 8.0 : 20.0,
                            ),
                            decoration: InputDecoration(
                              labelText:
                                  noteUseExternal ? null : 'Примечание',
                              labelStyle: fieldLabelStyle,
                              helperText:
                                  'Номер акта демонтажа или комментарий для коллег',
                              helperMaxLines: 6,
                              helperStyle: helperStyle,
                              border: const OutlineInputBorder(),
                              isDense: true,
                              contentPadding: fieldContentPadding,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                style: isUltraShort
                    ? TextButton.styleFrom(
                        tapTargetSize: compactTapTarget,
                        minimumSize: compactMinSize,
                        padding: compactActionPad,
                      )
                    : null,
                onPressed: () => Navigator.pop(dlgCtx, false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                style: isUltraShort
                    ? FilledButton.styleFrom(
                        tapTargetSize: compactTapTarget,
                        minimumSize: compactMinSize,
                        padding: compactActionPad,
                      )
                    : null,
                onPressed: () => Navigator.pop(dlgCtx, true),
                child: const Text('В архив'),
              ),
            ],
              ),
            ),
          );
        },
      ),
    );
    final note = noteCtrl.text;
    noteCtrl.dispose();
    if (!confirmed || !_stillCurrent(m, epoch)) return;

    try {
      await ref.read(meterServiceProvider).archiveMeter(
            m.id,
            archiveDate: archiveDate,
            archiveReason: reason,
            note: note,
          );
      _toast('Прибор переведён в архив');
      await _load(silent: true);
    } catch (e) {
      _toast(extractMeterError(e).message, isError: true);
    }
  }

  Future<void> _onRestore() async {
    final m = _meter;
    if (m == null || !_can(PermissionKey.meterWrite)) return;
    try {
      await ref.read(meterServiceProvider).restoreMeter(m.id);
      _toast('Прибор восстановлен из архива');
      await _load(silent: true);
    } catch (e) {
      _toast(extractMeterError(e).message, isError: true);
    }
  }

  Future<void> _onDelete() async {
    final m = _meter;
    if (m == null || _deleting || !_can(PermissionKey.meterWrite)) return;
    final epoch = _writeEpoch;
    final version = deletionVersion(m.updatedAt ?? m.createdAt);
    if (version == null) {
      _toast('Не удалось проверить версию. Обновите паспорт.', isError: true);
      return;
    }
    _deleting = true;
    try {
      final ok = await _confirmDestructive(
        title: 'Удалить прибор № ${m.serialNumber}?',
        message: 'Удаление доступно только для приборов без номера ГИС и без истории показаний.',
        label: 'Удалить',
        icon: Icons.delete_outline_rounded,
      );
      if (!ok || !_stillCurrent(m, epoch)) return;
      await ref.read(meterServiceProvider).deleteMeter(m.id, ifUnmodifiedSince: version);
      if (!mounted || !recoveryAccess || widget.meterId != m.id || _meter == null) return;
      ++_loadGeneration;
      setState(() {
        _meter = null;
        _values = const [];
        _logs = const [];
        _loading = false;
        _error = 'Прибор учёта удалён';
      });
      final route = ModalRoute.of(context);
      if (route != null && route.isCurrent && !route.isFirst) {
        _toast(_error!);
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!recoveryAccess || widget.meterId != m.id) return;
      if (mapDeletionConflict(e)) {
        _toast('Прибор изменился. Проверьте обновлённый паспорт.', isError: true);
        await _load(silent: true);
      } else {
        _toast(extractMeterError(e).message, isError: true);
      }
    } finally {
      _deleting = false;
    }
  }

  Future<void> _onCancelValue(MeterValueModel val) async {
    final rawDate = val.readingDate?.trim() ?? '';
    final formattedDate =
        rawDate.isEmpty ? '' : MeterUiHelper.formatIsoDateRu(rawDate);
    final datePart =
        formattedDate.isNotEmpty && formattedDate != '—' ? ' от $formattedDate' : '';
    final ok = await _confirmDestructive(
      title: 'Отменить показание?',
      message:
          'Показание ${val.formatValuesSummary()}$datePart будет помечено как отменённое, а расход следующего периода пересчитается.',
      label: 'Отменить показание',
      icon: Icons.cancel_outlined,
    );
    if (!ok || !_can(PermissionKey.meterReadings) ||
        !_values.any((value) => value.id == val.id &&
            value.status == 'active' && value.readingType != 'base' &&
            value.exportedToGisAt == null && value.updatedAt == val.updatedAt)) {
      return;
    }
    try {
      await ref.read(meterServiceProvider).cancelValue(val.id);
      _toast('Показание отменено');
      await _load(silent: true);
    } catch (e) {
      _toast(extractMeterError(e).message, isError: true);
    }
  }

  void _openOtherMeter(int otherId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MeterDetailScreen(meterId: otherId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!recoveryAccess) {
      return Scaffold(
        appBar: AppBar(title: const Text('Приборы учёта')),
        body: const Center(child: Text('Нет доступа к приборам учёта')),
      );
    }
    final perms = ref.watch(permissionStateProvider);
    final canWrite = perms.hasPermission(PermissionKey.meterWrite);
    final canReadings = perms.hasPermission(PermissionKey.meterReadings);
    final m = _meter;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          m != null ? 'ПУ № ${m.serialNumber}' : 'Прибор учёта #${widget.meterId}',
        ),
        actions: [
          const MeterHelpButton(initialSection: MeterHelpSection.meters),
          if (m != null && canWrite)
            IosCircleIconButton(
              key: const Key('meter_detail_edit_btn'),
              icon: Icons.edit_outlined,
              tooltip: 'Редактировать паспорт ПУ',
              onPressed: _onEdit,
            ),
          const SizedBox(width: 6),
          IosCircleIconButton(
            icon: Icons.refresh_rounded,
            tooltip: 'Обновить',
            onPressed: _load,
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildErrorState(context, _error!)
              : m == null
                  ? const SizedBox.shrink()
                  : Center(
                      child: IosAdaptiveBody(
                        child: RefreshIndicator(
                          onRefresh: _load,
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                            children: [
                              _buildPassportCard(m, canWrite, canReadings),
                              const SizedBox(height: 12),
                              _buildRelationsCard(m),
                              const SizedBox(height: 12),
                              _buildChartCard(m),
                              const SizedBox(height: 12),
                              _buildHistoryCard(m, canReadings),
                              if (_logs.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                _buildAuditLogCard(),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
    );
  }

  Widget _buildErrorState(BuildContext context, String message) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtitleColor =
        isDark ? const Color(0xFFD1D1D6) : const Color(0xFF42424A);
    final retryButton = FilledButton.icon(
      onPressed: _load,
      icon: const Icon(Icons.refresh_rounded, size: 18),
      label: const Text('Повторить'),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isShort = constraints.maxHeight < 340;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: isShort
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IosSquircleIcon(
                              icon: Icons.error_outline_rounded,
                              color: AppTheme.red(context),
                              size: 40,
                              iconSize: 22,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Не удалось загрузить ПУ',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: onSurface,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.25,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              message,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: subtitleColor,
                                fontSize: 13,
                                height: 1.32,
                              ),
                            ),
                            const SizedBox(height: 12),
                            retryButton,
                          ],
                        ),
                      ),
                    ),
                  )
                : IosEmptyState(
                    icon: Icons.error_outline_rounded,
                    iconColor: AppTheme.red(context),
                    title: 'Не удалось загрузить ПУ',
                    subtitle: message,
                    subtitleColor: subtitleColor,
                    action: retryButton,
                  ),
          ),
        );
      },
    );
  }

  Color _readableGreen(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF4CD964)
          : const Color(0xFF147A38);

  Color _readableOrange(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFFFFB340)
          : const Color(0xFFB45309);

  Color _readableRed(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFFFF6961)
          : const Color(0xFFC62828);

  Color _readableAccent(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF5AC8FA)
          : const Color(0xFF005EC4);

  Color _readableIndigo(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF9399FF)
          : const Color(0xFF3F3DA8);

  Color _readableMuted(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFFC7C7CC)
          : const Color(0xFF475569);

  Widget _buildDetailBadge({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(isDark ? 42 : 26),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withAlpha(isDark ? 105 : 85), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              softWrap: true,
              style: TextStyle(
                fontSize: 12,
                height: 1.22,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationBadge(MeterModel m) {
    final (color, icon, label) = switch (m.verificationStatus) {
      'ok' => (
          _readableGreen(context),
          Icons.verified_rounded,
          m.nextVerificationDate != null
              ? 'Поверка до ${MeterUiHelper.formatIsoDateRu(m.nextVerificationDate)}'
              : 'Поверка ОК',
        ),
      'expiring' => (
          _readableOrange(context),
          Icons.schedule_rounded,
          MeterUiHelper.verificationShortLabel(
            m.verificationStatus,
            m.daysUntilVerification,
          ),
        ),
      'expired' => (
          _readableRed(context),
          Icons.error_outline_rounded,
          MeterUiHelper.verificationShortLabel(
            m.verificationStatus,
            m.daysUntilVerification,
          ),
        ),
      _ => (
          _readableMuted(context),
          Icons.help_outline_rounded,
          'Нет поверки',
        ),
    };
    return _buildDetailBadge(icon: icon, label: label, color: color);
  }

  Widget _buildGisBadge(MeterModel m) {
    final Color color;
    final IconData icon;
    final String label;

    if (m.gisArchivePending) {
      color = _readableOrange(context);
      icon = Icons.archive_outlined;
      label = 'Архив в ГИС';
    } else if (m.gisSyncStatus == 'error') {
      color = _readableRed(context);
      icon = Icons.cloud_off_rounded;
      label = 'Ошибка ГИС';
    } else if (m.hasGisNumber) {
      color = _readableIndigo(context);
      icon = Icons.cloud_done_rounded;
      label = 'В ГИС';
    } else {
      color = _readableMuted(context);
      icon = Icons.cloud_queue_rounded;
      label = 'Нет номера ГИС';
    }
    return _buildDetailBadge(icon: icon, label: label, color: color);
  }

  Widget _buildActionLegend(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final secondary = AppTheme.secondaryText(context);
    const items = <(String, String)>[
      ('«Внести показания»', 'приём цифр и расчёт Δ'),
      ('«Поверка»', 'продление срока поверки'),
      ('«Заменить»', 'закрыть старый и сразу создать новый ПУ'),
      ('«В архив»', 'демонтаж без замены'),
      ('Карандаш вверху', 'правка паспорта'),
    ];

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: cs.onSurface.withAlpha(isDark ? 18 : 10),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: cs.onSurface.withAlpha(isDark ? 34 : 22),
          width: 0.75,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 5),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(
                    '•',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      fontWeight: FontWeight.w700,
                      color: secondary,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: secondary,
                      ),
                      children: [
                        TextSpan(
                          text: items[i].$1,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: cs.onSurface,
                          ),
                        ),
                        TextSpan(text: ' — ${items[i].$2}'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPassportCard(
    MeterModel m,
    bool canWrite,
    bool canReadings,
  ) {
    final cs = Theme.of(context).colorScheme;
    final secondary = AppTheme.secondaryText(context);
    final res = m.primaryResource;
    final resCode = res?.resource ?? 'cold_water';
    final resColor = MeterUiHelper.resourceColor(resCode);
    final orange = _readableOrange(context);
    final red = _readableRed(context);

    final device = [
      m.brand.trim(),
      m.model.trim(),
    ].where((s) => s.isNotEmpty).join(' ');
    final title = [
      if (device.isNotEmpty) device,
      '№ ${m.serialNumber}',
    ].join(' · ');

    final statusPill = IosStatusPill(
      label: m.isActive ? 'Активен' : 'Архив',
      color: m.isActive ? _readableGreen(context) : _readableMuted(context),
    );

    final fieldEntries = <(String, String)>[
      ('Номер в ГИС', m.gisMeterNumber ?? '—'),
      ('Тарифность', '${m.tariffCount}'),
      if (m.transformationCoeff != null)
        ('K трансф.', MeterUiHelper.displayNumber(m.transformationCoeff)),
      if (m.digitCapacity != null) ('Разрядность', '${m.digitCapacity}'),
      ('Ввод в экспл.', MeterUiHelper.formatIsoDateRu(m.commissioningDate)),
      ('Посл. поверка', MeterUiHelper.formatIsoDateRu(m.lastVerificationDate)),
      ('След. поверка', MeterUiHelper.formatIsoDateRu(m.nextVerificationDate)),
      if (m.verificationIntervalYears != null)
        ('МПИ', '${m.verificationIntervalYears} лет'),
      if (m.factorySealDate != null)
        ('Опломб. изг.', MeterUiHelper.formatIsoDateRu(m.factorySealDate)),
      if (m.isArchived) ...[
        ('Дата архивации', MeterUiHelper.formatIsoDateRu(m.archiveDate)),
        if (m.archiveReason != null)
          ('Причина', MeterUiHelper.archiveReasonLabel(m.archiveReason!)),
      ],
    ];

    return IosGlassCard(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (ctx, box) {
          final textScale = MediaQuery.textScalerOf(ctx).scale(1.0);
          final moveStatusBelow = box.maxWidth < 330 && textScale >= 1.25;
          final fieldCols = box.maxWidth >= 540
              ? (textScale >= 1.3 ? 2 : 3)
              : (box.maxWidth >= 236 && textScale < 1.3 ? 2 : 1);
          const fieldGap = 14.0;
          final fieldWidth = fieldCols == 1
              ? box.maxWidth
              : (box.maxWidth - fieldGap * (fieldCols - 1)) / fieldCols;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IosSquircleIcon(
                    icon: MeterUiHelper.resourceIcon(resCode),
                    color: resColor,
                    size: 42,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 16,
                            height: 1.22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${MeterUiHelper.meterKindLabel(m.meterKind)}'
                          '${m.locationName != null ? ' · ${m.locationName}' : ''}',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.3,
                            color: secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!moveStatusBelow) ...[
                    const SizedBox(width: 8),
                    statusPill,
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (moveStatusBelow) statusPill,
                  _buildVerificationBadge(m),
                  _buildGisBadge(m),
                  if (m.gisReadingsLocked)
                    IosStatusPill(
                      label: 'Есть показания в ГИС (lock)',
                      color: orange,
                      maxLines: null,
                    ),
                ],
              ),

              if (m.gisStatusText != null && m.gisStatusText!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (m.gisSyncStatus == 'error' ? red : orange).withAlpha(20),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Статус ГИС: ${m.gisStatusText}',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.32,
                      color: m.gisSyncStatus == 'error' ? red : cs.onSurface,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 14),
              Wrap(
                spacing: fieldGap,
                runSpacing: 10,
                children: [
                  for (final entry in fieldEntries)
                    _kv(entry.$1, entry.$2, width: fieldWidth),
                ],
              ),

              if (m.notes != null && m.notes!.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Примечание: ${m.notes}',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    color: secondary,
                  ),
                ),
              ],

              // ── Кнопки операций ──
              if (canReadings || canWrite) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (canReadings && m.isActive)
                      FilledButton.icon(
                        key: const Key('meter_detail_add_reading_btn'),
                        onPressed: _onAddReading,
                        icon: const Icon(Icons.add_chart_rounded, size: 17),
                        label: const Text('Внести показания'),
                      ),
                    if (canWrite && m.isActive) ...[
                      OutlinedButton.icon(
                        key: const Key('meter_detail_verify_btn'),
                        onPressed: _onVerify,
                        icon: const Icon(Icons.verified_outlined, size: 17),
                        label: const Text('Поверка'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('meter_detail_replace_btn'),
                        onPressed: _onReplace,
                        icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                        label: const Text('Заменить'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('meter_detail_archive_btn'),
                        onPressed: _onArchive,
                        icon: const Icon(Icons.archive_outlined, size: 17),
                        label: const Text('В архив'),
                      ),
                    ],
                    if (canWrite && m.isArchived)
                      FilledButton.tonalIcon(
                        onPressed: _onRestore,
                        icon: const Icon(Icons.unarchive_outlined, size: 17),
                        label: const Text('Восстановить'),
                      ),
                    if (canWrite && !m.hasGisNumber)
                      TextButton.icon(
                        onPressed: _onDelete,
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 17,
                          color: red,
                        ),
                        label: Text('Удалить', style: TextStyle(color: red)),
                      ),
                  ],
                ),
                _buildActionLegend(context),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildRelationsCard(MeterModel m) {
    return IosGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ресурсы, привязки и цепочка замен',
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in m.resources)
                Chip(
                  avatar: Icon(
                    MeterUiHelper.resourceIcon(r.resource),
                    size: 16,
                    color: MeterUiHelper.resourceColor(r.resource),
                  ),
                  label: Text(
                    '${r.resourceLabel} (${r.shortUnit})'
                    '${r.baseValueT1 != null ? ' · база ${MeterUiHelper.displayNumber(r.baseValueT1)}' : ''}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
          if (m.accounts.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Лицевые счета:',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.secondaryText(context),
              ),
            ),
            const SizedBox(height: 4),
            for (final a in m.accounts)
              Text(
                '• Л/С ${a.accountNumber ?? a.accountId}'
                '${a.apartment != null ? ' (кв. ${a.apartment})' : ''}'
                '${a.fio != null ? ' — ${a.fio}' : ''}'
                '${a.jkuIdentifier != null ? ' · ИЖКУ ${a.jkuIdentifier}' : ''}',
                style: const TextStyle(fontSize: 12.5),
              ),
          ],
          if (m.rooms.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Комнаты: ${m.rooms.map((r) => r.roomNumber ?? r.gisRoomUniqueNumber ?? '#${r.id}').join(', ')}',
              style: const TextStyle(fontSize: 12.5),
            ),
          ],
          if (m.links.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Связанные ПУ: ${m.links.map((l) => l.linkedGisMeterNumber ?? '#${l.linkedMeterId}').join(', ')}',
              style: const TextStyle(fontSize: 12.5),
            ),
          ],
          if (m.replacesMeterId != null || m.replacedByMeterId != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (m.replacesMeterId != null)
                  ActionChip(
                    avatar: const Icon(Icons.arrow_back_rounded, size: 16),
                    label: Text('Установлен взамен ПУ #${m.replacesMeterId}'),
                    onPressed: () => _openOtherMeter(m.replacesMeterId!),
                  ),
                if (m.replacedByMeterId != null)
                  ActionChip(
                    avatar: const Icon(Icons.arrow_forward_rounded, size: 16),
                    label: Text('Заменён на ПУ #${m.replacedByMeterId}'),
                    onPressed: () => _openOtherMeter(m.replacedByMeterId!),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChartCard(MeterModel m) {
    final filtered = _values.where((v) {
      if (v.status != 'active' || v.readingType == 'base') return false;
      if (_selectedResourceId != null && v.meterResourceId != _selectedResourceId) {
        return false;
      }
      return v.totalDelta != null;
    }).toList();

    // Берём последние 12 периодов в хронологическом порядке.
    final points = filtered.take(12).toList().reversed.toList();
    if (points.isEmpty) {
      return const SizedBox.shrink();
    }

    BigInt maxScaled = BigInt.one;
    for (final p in points) {
      final s = p.totalDelta!.scaled;
      if (s > maxScaled) maxScaled = s;
    }

    final activeRes = m.resources.firstWhere(
      (r) => r.id == _selectedResourceId,
      orElse: () => m.primaryResource ?? m.resources.first,
    );
    final barColor = MeterUiHelper.resourceColor(activeRes.resource);
    final unit = activeRes.shortUnit;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondary = AppTheme.secondaryText(context);

    Widget buildBarItem(MeterValueModel p) {
      final periodLabel = p.period != null && p.period!.length >= 7
          ? '${p.period!.substring(5, 7)}.${p.period!.substring(2, 4)}'
          : '—';
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              p.totalDelta!.format(comma: true, maxFrac: 1),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 4),
            Container(
              height: ((p.totalDelta!.scaled * BigInt.from(78)) ~/ maxScaled)
                  .toInt()
                  .clamp(4, 78)
                  .toDouble(),
              decoration: BoxDecoration(
                color: barColor.withAlpha(200),
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              periodLabel,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: secondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
    }

    return IosGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Text(
                  'Динамика расхода по периодам',
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                decoration: BoxDecoration(
                  color: cs.onSurface.withAlpha(isDark ? 24 : 14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  unit,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: secondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (ctx, box) {
              final textScale = MediaQuery.textScalerOf(ctx).scale(1.0);
              final minBarColWidth = (46.0 * textScale).clamp(46.0, 84.0);
              final needsHorizontalScroll =
                  points.length > 1 &&
                  box.maxWidth.isFinite &&
                  points.length * minBarColWidth > box.maxWidth;

              if (needsHorizontalScroll) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final p in points)
                        SizedBox(
                          width: minBarColWidth,
                          child: buildBarItem(p),
                        ),
                    ],
                  ),
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final p in points) Expanded(child: buildBarItem(p)),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryCard(MeterModel m, bool canReadings) {
    final cs = Theme.of(context).colorScheme;
    final secondary = AppTheme.secondaryText(context);
    final visible = _selectedResourceId == null
        ? _values
        : _values
            .where((v) => v.meterResourceId == _selectedResourceId)
            .toList();

    return IosGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'История показаний',
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                FilterChip(
                  label: Text(
                    'С отменёнными',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _showInactiveValues
                          ? _readableAccent(context)
                          : cs.onSurface,
                    ),
                  ),
                  selected: _showInactiveValues,
                  onSelected: _pendingInactiveValues != null
                      ? null
                      : (v) {
                          setState(() => _pendingInactiveValues = v);
                          unawaited(_load(silent: true));
                        },
                ),
              ],
            ),
          ),
          if (m.resources.length > 1) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final r in m.resources)
                  ChoiceChip(
                    label: Text(MeterUiHelper.resourceShortLabel(r.resource)),
                    selected: _selectedResourceId == r.id,
                    onSelected: (_) => setState(() => _selectedResourceId = r.id),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'Показаний ещё нет.',
                style: TextStyle(fontSize: 13, color: secondary),
              ),
            )
          else
            Column(
              children: [
                for (int i = 0; i < visible.length; i++) ...[
                  _buildValueRow(m, visible[i], canReadings),
                  if (i < visible.length - 1)
                    Divider(
                      height: 14,
                      thickness: 0.75,
                      color: cs.onSurface.withAlpha(18),
                    ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildValueRow(
    MeterModel m,
    MeterValueModel v,
    bool canReadings,
  ) {
    final secondary = AppTheme.secondaryText(context);
    final isInactive = v.status != 'active';
    final canCancel = canReadings &&
        v.status == 'active' &&
        v.readingType != 'base' &&
        v.exportedToGisAt == null;

    return Opacity(
      opacity: isInactive ? 0.55 : 1.0,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    Text(
                      MeterUiHelper.formatPeriodRu(v.period),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (v.readingDate?.trim().isNotEmpty == true)
                      Text(
                        'от ${MeterUiHelper.formatIsoDateRu(v.readingDate)}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: secondary,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  'Показание: ${v.formatValuesSummary(tariffCount: m.tariffCount)}'
                  '${v.totalDelta != null ? '  ·  Δ ${v.totalDelta!.toDisplayString()}' : ''}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    IosStatusPill(
                      label: MeterUiHelper.readingTypeLabel(v.readingType),
                      color: _readableAccent(context),
                    ),
                    IosStatusPill(
                      label: MeterUiHelper.valueSourceLabel(v.source),
                      color: _readableMuted(context),
                    ),
                    if (v.exportedToGisAt != null)
                      IosStatusPill(
                        label: v.gisStatus == 'accepted'
                            ? 'ГИС: принят'
                            : (v.gisStatus == 'error'
                                ? 'ГИС: ошибка'
                                : 'Выгружено в ГИС'),
                        color: v.gisStatus == 'error'
                            ? _readableRed(context)
                            : _readableIndigo(context),
                      ),
                    if (isInactive)
                      IosStatusPill(
                        label: v.status == 'cancelled' ? 'Отменено' : 'Замещено',
                        color: _readableMuted(context),
                      ),
                    for (final flag in v.anomalyFlags)
                      IosStatusPill(
                        label: MeterUiHelper.anomalyLabel(flag),
                        color: _readableOrange(context),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (canCancel)
            IconButton(
              tooltip: 'Отменить показание',
              icon: Icon(
                Icons.cancel_outlined,
                size: 19,
                color: _readableRed(context),
              ),
              onPressed: () => _onCancelValue(v),
            ),
        ],
      ),
    );
  }

  Widget _buildAuditLogCard() {
    final cs = Theme.of(context).colorScheme;
    final secondary = AppTheme.secondaryText(context);
    return IosGlassCard(
      key: const Key('meter_detail_audit_card'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Журнал изменений ПУ',
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (int i = 0; i < _logs.length; i++) ...[
            Builder(builder: (_) {
              final entry = _logs[i];
              final stamp = entry.formattedTime('dd.MM.yyyy HH:mm');
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.userName?.isNotEmpty == true
                                ? entry.userName!
                                : 'Система',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          stamp,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: secondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      entry.displayDescription,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.32,
                        color: secondary,
                      ),
                    ),
                  ],
                ),
              );
            }),
            if (i < _logs.length - 1)
              Divider(
                height: 10,
                thickness: 0.75,
                color: cs.onSurface.withAlpha(18),
              ),
          ],
        ],
      ),
    );
  }

  Widget _kv(String label, String value, {double width = 150}) {
    final secondary = AppTheme.secondaryText(context);
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              height: 1.24,
              fontWeight: FontWeight.w500,
              color: secondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.25,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
