import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb, mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/offline_identity.dart';
import '../../models/location_models.dart' show HouseBuildingKind;
import '../../models/permission_key.dart';
import '../../providers/connectivity_provider.dart';
import '../../services/incident_ai_reply_service.dart';
import '../../services/permission_service.dart';
import '../../services/pulse_query_export.dart';
import '../../services/tenant_service.dart';
import '../../utils/web_download.dart';

class HouseExportScreen extends ConsumerStatefulWidget {
  const HouseExportScreen({super.key});
  static const title = 'Выгрузка домов в Excel';

  @override
  ConsumerState<HouseExportScreen> createState() => _HouseExportScreenState();
}

class _HouseExportScreenState extends ConsumerState<HouseExportScreen> {
  static const _kinds = {
    HouseBuildingKind.mkd: 'МКД',
    HouseBuildingKind.privateHouse: 'ИЖС',
    HouseBuildingKind.block: 'Дома блокированной застройки',
    HouseBuildingKind.unknown: 'Без типа',
  };
  final _selected = _kinds.keys.toSet();
  final _session = TenantService.sessionGeneration;
  CancelToken? _request;
  bool _expired = false;
  bool _saving = false;
  int? _percent;
  String? _message;

  bool _allowed(PermissionSnapshot rights) =>
      rights.isLoaded &&
      rights.hasPermission(PermissionKey.dataExport) &&
      rights.hasPermission(PermissionKey.savedLocationRead);

  @override
  void initState() {
    super.initState();
    ref.listenManual(tenantSessionProvider, (_, _) => _expire());
    ref.listenManual(currentOrganizationProvider, (_, _) => _expire());
    ref.listenManual(offlineIdentityProvider, (_, _) => _expire());
    ref.listenManual(incidentAiReplyServiceProvider, (_, _) => _expire());
    ref.listenManual(permissionStateProvider, (previous, next) {
      if (!_allowed(next) ||
          previous?.version != next.version ||
          !mapEquals(previous?.permissions, next.permissions)) {
        _expire();
      }
    });
  }

  void _expire() {
    if (!mounted || _expired) return;
    _request?.cancel();
    setState(() {
      _request = null;
      _selected.clear();
      _expired = true;
      _message = null;
    });
  }

  @override
  void dispose() {
    _request?.cancel();
    super.dispose();
  }

  void _cancel() {
    _request?.cancel();
    setState(() => _request = null);
  }

  bool _active(CancelToken token) =>
      mounted &&
      !token.isCancelled &&
      _request == token &&
      !_expired &&
      _session == TenantService.sessionGeneration &&
      _allowed(ref.read(permissionStateProvider)) &&
      ModalRoute.isCurrentOf(context) == true;

  Future<void> _export() async {
    if (_request != null ||
        _selected.isEmpty ||
        ref.read(isOfflineProvider) ||
        ref.read(currentOrganizationProvider) == null) {
      return;
    }
    final token = CancelToken();
    setState(() {
      _request = token;
      _percent = null;
      _message = null;
    });
    try {
      if (!_active(token)) return;
      final data = await ref
          .read(incidentAiReplyServiceProvider)
          .exportHouses(
            _selected,
            token,
            onProgress: (sent, total) {
              if (total <= 0 || !_active(token)) return;
              final progress = (sent * 100 ~/ total).clamp(0, 100);
              if (_percent != progress) setState(() => _percent = progress);
            },
          );
      if (!_active(token)) return;
      setState(() => _saving = true);
      final date = DateTime.now().toIso8601String().substring(0, 10);
      final name = 'Дома_$date.xlsx';
      if (kIsWeb) {
        await triggerWebDownload(data, name, mimeType: QueryFile.xlsx.mimeType);
        if (_active(token)) _message = 'Файл передан браузеру.';
      } else {
        final saved = await FilePicker.saveFile(
          dialogTitle: 'Сохранить список домов',
          fileName: name,
          type: FileType.custom,
          allowedExtensions: const ['xlsx'],
          bytes: data,
        );
        if (_active(token) && saved != null) _message = 'Файл сохранён.';
      }
    } on DioException catch (error) {
      if (!_active(token)) return;
      final status = error.response?.statusCode;
      if (status == 401 || status == 403) return _expire();
      _message = switch (status) {
        422 => 'Нет доступных домов выбранных категорий.',
        429 => 'Слишком много запросов. Повторите позже.',
        404 => 'Сервер пока не поддерживает эту выгрузку.',
        _ => 'Не удалось получить файл. Проверьте соединение и повторите.',
      };
    } catch (_) {
      if (_active(token)) {
        _message = _saving
            ? 'Не удалось сохранить файл.'
            : 'Сервер не вернул файл Excel.';
      }
    } finally {
      if (mounted && _request == token) {
        setState(() {
          _request = null;
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final screenSize = MediaQuery.sizeOf(context);
    final shortScreen = screenSize.height < 460;
    final horizontalFooter = shortScreen && screenSize.width >= 440;
    final scrollWithFooter = shortScreen && screenSize.width < 440;
    final secondaryText =
        isDark ? const Color(0xFFC7C7CC) : const Color(0xFF45454D);
    final disabledBg =
        isDark ? const Color(0xFF2C3440) : const Color(0xFFE3E7EE);
    final disabledFg =
        isDark ? const Color(0xFFB8BFC9) : const Color(0xFF494E57);
    final disabledBorder = cs.outlineVariant.withAlpha(isDark ? 120 : 170);
    final headerTileBg = isDark
        ? cs.surfaceContainerHighest.withAlpha(115)
        : const Color(0xFFF1F4F9);
    final dividerColor = cs.outlineVariant.withAlpha(isDark ? 120 : 175);
    final itemDividerColor = cs.outlineVariant.withAlpha(isDark ? 70 : 95);

    final offline = ref.watch(isOfflineProvider);
    final noOrganization = ref.watch(currentOrganizationProvider) == null;
    final blocked = _expired || !_allowed(ref.watch(permissionStateProvider));
    final busy = _request != null;
    final all = _selected.length == _kinds.length;

    final statusText = busy
        ? _saving
              ? 'Сохранение файла…'
              : _percent == null
              ? 'Сервер готовит файл…'
              : 'Загружено $_percent %'
        : offline
        ? 'Для выгрузки подключитесь к сети.'
        : _message ??
              'Выбрано категорий — ${_selected.length} из ${_kinds.length}';

    final actionButton = busy
        ? OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: Size(0, shortScreen ? 42 : 48),
              padding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: shortScreen ? 8 : 12,
              ),
            ),
            onPressed: _saving ? null : _cancel,
            child: const Text('Отменить'),
          )
        : FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: Size(0, shortScreen ? 42 : 48),
              padding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: shortScreen ? 8 : 12,
              ),
              disabledBackgroundColor: disabledBg,
              disabledForegroundColor: disabledFg,
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.disabled)
                    ? BorderSide(color: disabledBorder, width: 1)
                    : BorderSide.none,
              ),
            ),
            icon: const Icon(Icons.download_rounded),
            label: const Text('Сохранить Excel'),
            onPressed: offline || _selected.isEmpty ? null : _export,
          );

    final statusLabel = Text(
      statusText,
      textAlign: horizontalFooter ? TextAlign.start : TextAlign.center,
      style: TextStyle(
        fontSize: 13.5,
        height: 1.35,
        color: secondaryText,
      ),
    );

    final footerContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (busy) ...[
          LinearProgressIndicator(
            value: _percent == null ? null : _percent! / 100,
          ),
          SizedBox(height: shortScreen ? 6 : 8),
        ],
        if (horizontalFooter)
          Row(
            children: [
              Expanded(child: statusLabel),
              const SizedBox(width: 12),
              Flexible(fit: FlexFit.loose, child: actionButton),
            ],
          )
        else ...[
          statusLabel,
          const SizedBox(height: 8),
          actionButton,
        ],
      ],
    );

    final tileVisualDensity = VisualDensity(
      horizontal: -2,
      vertical: shortScreen ? -2 : -1,
    );
    final entries = _kinds.entries.toList(growable: false);

    final listChildren = <Widget>[
      Text(
        'В файл XLSX попадут только доступные вам дома текущей организации. Выберите одну или несколько категорий.',
        style: TextStyle(
          fontSize: 14,
          height: 1.38,
          color: secondaryText,
        ),
      ),
      SizedBox(height: shortScreen ? 8 : 12),
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ListTileTheme.merge(
          horizontalTitleGap: 4,
          minLeadingWidth: 24,
          minVerticalPadding: shortScreen ? 4 : 6,
          child: Column(
            children: [
              CheckboxListTile(
                tileColor: headerTileBg,
                contentPadding: const EdgeInsets.fromLTRB(8, 2, 12, 2),
                dense: shortScreen,
                visualDensity: tileVisualDensity,
                title: Text(
                  'Все категории',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                ),
                value: all
                    ? true
                    : _selected.isEmpty
                    ? false
                    : null,
                tristate: true,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: busy
                    ? null
                    : (_) => setState(() {
                        _message = null;
                        if (all) {
                          _selected.clear();
                        } else {
                          _selected.addAll(_kinds.keys);
                        }
                      }),
              ),
              Divider(height: 1, thickness: 1, color: dividerColor),
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 0.6,
                    indent: 52,
                    color: itemDividerColor,
                  ),
                CheckboxListTile(
                  contentPadding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
                  dense: shortScreen,
                  visualDensity: tileVisualDensity,
                  title: Text(entries[i].value),
                  value: _selected.contains(entries[i].key),
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: busy
                      ? null
                      : (checked) => setState(() {
                          _message = null;
                          if (checked == true) {
                            _selected.add(entries[i].key);
                          } else {
                            _selected.remove(entries[i].key);
                          }
                        }),
                ),
              ],
            ],
          ),
        ),
      ),
      if (scrollWithFooter) ...[
        const SizedBox(height: 12),
        footerContent,
      ],
    ];

    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(HouseExportScreen.title),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: blocked || noOrganization
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      blocked
                          ? 'Доступ изменился. Откройте выгрузку заново.'
                          : 'Для выгрузки нужна текущая организация.',
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.4,
                        color: cs.onSurface,
                      ),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ListView(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            shortScreen ? 8 : 14,
                            16,
                            shortScreen ? 8 : 16,
                          ),
                          children: listChildren,
                        ),
                      ),
                      if (!scrollWithFooter)
                        DecoratedBox(
                          decoration: horizontalFooter
                              ? BoxDecoration(
                                  border: Border(
                                    top: BorderSide(color: dividerColor),
                                  ),
                                )
                              : const BoxDecoration(),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              16,
                              horizontalFooter ? 6 : 8,
                              16,
                              horizontalFooter ? 6 : 12,
                            ),
                            child: footerContent,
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
