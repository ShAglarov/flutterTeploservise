/// Мастер двустороннего обмена приборами учёта и показаниями с ГИС ЖКХ:
/// 1) Выгрузка: выбор шаблона (Сведения / ИПУ / ОДПУ), домов/выбранных ПУ, месяца,
///    авто-предпроверка (ошибки сгруппированы по коду, переход в карточку ПУ),
///    скачивание «Все» или «Только валидные» (`.xlsx` / `.zip`);
/// 2) Загрузка из ГИС: 5 типов обратных импортов, dry-run превью → «Применить»,
///    построчный отчёт;
/// 3) История пакетов (`/batches`), очередь ручных действий (`/manual-actions`)
///    и версии эталонных шаблонов (`conf`).
library;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/meter_models.dart';
import '../../providers/meter_providers.dart';
import '../../screens/meters/meter_detail_screen.dart';
import '../../services/meter_service.dart';
import '../../utils/realtime_screen_mixin.dart';
import '../../utils/app_theme.dart';
import '../../utils/upload_file.dart';
import '../house_selection_dialog.dart';
import '../ios_ui.dart';
import '../month_year_picker_dialog.dart';
import 'meter_help_sheet.dart';

Future<void> showMeterGisExchangeSheet(
  BuildContext context, {
  List<int>? initialLocationIds,
  List<int>? initialMeterIds,
  int initialTab = 0,
  String? initialExportMode,
  Future<UploadFile?> Function()? filePickerOverride,
  Future<void> Function(MeterExportDownloadResult result)? onExportDownloaded,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppTheme.sheetCornerRadius),
      ),
    ),
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.94,
      child: MeterGisExchangeSheet(
        initialLocationIds: initialLocationIds,
        initialMeterIds: initialMeterIds,
        initialTab: initialTab,
        initialExportMode: initialExportMode,
        filePickerOverride: filePickerOverride,
        onExportDownloaded: onExportDownloaded,
      ),
    ),
  );
}

class MeterGisExchangeSheet extends ConsumerStatefulWidget {
  final List<int>? initialLocationIds;
  final List<int>? initialMeterIds;
  final int initialTab;
  final String? initialExportMode;
  final Future<UploadFile?> Function()? filePickerOverride;
  final Future<void> Function(MeterExportDownloadResult result)?
      onExportDownloaded;

  const MeterGisExchangeSheet({
    super.key,
    this.initialLocationIds,
    this.initialMeterIds,
    this.initialTab = 0,
    this.initialExportMode,
    this.filePickerOverride,
    this.onExportDownloaded,
  });

  @override
  ConsumerState<MeterGisExchangeSheet> createState() =>
      _MeterGisExchangeSheetState();
}

class _MeterGisExchangeSheetState extends ConsumerState<MeterGisExchangeSheet>
    with SingleTickerProviderStateMixin, RealtimeScreenMixin<MeterGisExchangeSheet> {
  int _historySeq = 0;
  int _locationsSeq = 0;
  late final TabController _tabController;

  // ── Вкладка 1: Выгрузка ──
  late String _exportMode; // info | readings_ipu | readings_odpu
  DateTime _period = DateTime(DateTime.now().year, DateTime.now().month, 1);
  bool _includeUnexportedOnly = false;
  final Set<int> _selectedLocationIds = {};
  List<int>? _lockedMeterIds;
  List<Map<String, dynamic>> _locations = const [];
  bool _validating = false;
  bool _lostSelection = false;
  int _validationSeq = 0;
  bool _exporting = false;
  MeterValidationReport? _validationReport;
  String? _exportError;

  // ── Вкладка 2: Загрузка из ГИС ──
  String _importKind = 'info-result';
  bool _fillEmptyOnly = true;
  UploadFile? _pickedFile;
  bool _importing = false;
  MeterGisImportReport? _importReport;
  String? _importError;

  // ── Вкладка 3: История и ручные действия ──
  bool _loadingHistory = false;
  List<MeterGisManualAction> _manualActions = const [];
  List<MeterGisBatchModel> _batches = const [];
  List<MeterGisTemplateInfo> _templates = const [];
  String? _historyError;

  static const _importKinds = <({
    String kind,
    String title,
    String whereToGet,
    String hint,
  })>[
    (
      kind: 'info-result',
      title: 'Результат импорта «Сведения о ПУ»',
      whereToGet:
          'ЛК ГИС ЖКХ → «Результат импорта/экспорта файлов» → скачайте файл-результат после загрузки «Сведения о ПУ».',
      hint:
          'Проставит нашим приборам присвоенные Номера ПУ в ГИС ЖКХ и покажет замечания по строкам.',
    ),
    (
      kind: 'readings-result',
      title: 'Результат импорта показаний ИПУ/ОДПУ',
      whereToGet:
          'ЛК ГИС ЖКХ → «Результат импорта/экспорта файлов» → скачайте файл-результат после загрузки показаний ИПУ или ОДПУ.',
      hint:
          'Отметит принятые ГИС показания, зафиксирует ошибки и включит защиту ключевых реквизитов ПУ.',
    ),
    (
      kind: 'export-meters',
      title: 'Экспорт сведений о ПУ (6 листов)',
      whereToGet:
          'ЛК ГИС ЖКХ → «Реестр приборов учета» → кнопка «Действия» → «Экспортировать ПУ» → скачайте файл.',
      hint:
          'Синхронизирует приборы с портала вместе с Номерами ГИС и снимет пометку «Архив в ГИС» у закрытых счётчиков.',
    ),
    (
      kind: 'export-readings',
      title: 'Экспорт показаний ПУ (Госуслуги/ГИС)',
      whereToGet:
          'ЛК ГИС ЖКХ → «Реестр приборов учета» → кнопка «Действия» → «Экспортировать показания ПУ» → скачайте файл.',
      hint:
          'Загрузит показания, которые жильцы сдали через Госуслуги или ГИС ЖКХ, без создания дубликатов.',
    ),
    (
      kind: 'housing-objects',
      title: 'Экспорт объектов ЖФ / ЕЛС',
      whereToGet:
          'ЛК ГИС ЖКХ → «Реестр объектов жилищного фонда» (или «Реестр лицевых счетов») → «Выгрузить информацию».',
      hint:
          'Автоматически заполнит уникальные номера домов, помещений, ЕЛС и комнат без ручного ввода.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 2),
    );
    _exportMode = widget.initialExportMode ?? 'info';
    if (widget.initialLocationIds != null) {
      _selectedLocationIds.addAll(widget.initialLocationIds!);
    }
    if (widget.initialMeterIds != null && widget.initialMeterIds!.isNotEmpty) {
      _lockedMeterIds = List<int>.from(widget.initialMeterIds!);
    }
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && _tabController.index == 2) {
        _loadHistory();
      }
    });
    subscribeRealtime(
      const {'meter', 'meter_value', 'meter_settings', 'meter_gis_batch', 'saved_location', 'account'},
      readsFromServer: true,
      onEvents: (events) async {
        if (events.any((e) => e.matchesEntity('saved_location'))) await _loadLocations();
        if (!mounted) return;
        if (_tabController.index == 2) _loadHistory(silent: true);
        _runValidate();
      },
    );
    _loadLocations();
    _runValidate();
    if (_tabController.index == 2) {
      _loadHistory();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor:
            isError ? AppTheme.red(context) : AppTheme.green(context),
      ),
    );
  }

  Future<void> _loadLocations() async {
    if (_lockedMeterIds != null) return;
    final request = ++_locationsSeq;
    try {
      final list = await ref.read(meterServiceProvider).pickerLocations(_selectedLocationIds);
      if (!mounted || request != _locationsSeq) return;
      setState(() {
        _locations = list;
        if (_lockedMeterIds == null && _selectedLocationIds.isNotEmpty) {
          final active = list.map((row) => row['id']).whereType<int>().toSet();
          if (!active.containsAll(_selectedLocationIds)) {
            // Пустой фильтр означал бы экспорт всех домов.
            _lostSelection = true;
            _selectedLocationIds.retainAll(active);
            ++_validationSeq;
            _validating = false;
            _validationReport = null;
          }
        }
      });
    } catch (_) {}
  }

  Future<void> _runValidate() async {
    if (_lostSelection) return;
    final seq = ++_validationSeq;
    setState(() {
      _validating = true;
      _exportError = null;
    });
    try {
      final report = await ref.read(meterServiceProvider).validateGis(
            mode: _exportMode,
            locationIds: _selectedLocationIds.isNotEmpty
                ? _selectedLocationIds.toList()
                : null,
            meterIds: _lockedMeterIds,
            period: _exportMode == 'info' ? null : _period,
            includeUnexportedOnly: _includeUnexportedOnly,
          );
      if (!mounted || seq != _validationSeq) return;
      setState(() {
        _validationReport = report;
        _validating = false;
      });
    } catch (e) {
      if (!mounted || seq != _validationSeq) return;
      setState(() {
        _validating = false;
        _exportError = extractMeterError(e).message;
      });
    }
  }

  Future<void> _runExport({required bool onlyValid}) async {
    if (_lostSelection || _validating || _exporting) return;
    setState(() {
      _exporting = true;
      _exportError = null;
    });
    try {
      final svc = ref.read(meterServiceProvider);
      final locIds = _selectedLocationIds.isNotEmpty
          ? _selectedLocationIds.toList()
          : null;
      final MeterExportDownloadResult res;
      if (_exportMode == 'info') {
        res = await svc.exportGisInfo(
          locationIds: locIds,
          meterIds: _lockedMeterIds,
          onlyValid: onlyValid,
        );
      } else if (_exportMode == 'readings_ipu') {
        res = await svc.exportGisReadingsIpu(
          period: _period,
          locationIds: locIds,
          meterIds: _lockedMeterIds,
          includeUnexportedOnly: _includeUnexportedOnly,
          onlyValid: onlyValid,
        );
      } else {
        res = await svc.exportGisReadingsOdpu(
          period: _period,
          locationIds: locIds,
          meterIds: _lockedMeterIds,
          includeUnexportedOnly: _includeUnexportedOnly,
          onlyValid: onlyValid,
        );
      }

      if (widget.onExportDownloaded != null) {
        await widget.onExportDownloaded!(res);
      } else {
        await svc.saveExportToDevice(res);
      }
      if (!mounted) return;
      _toast(
        'Выгружено: ${res.fileName} (строк: ${res.rowsCount}, файлов: ${res.filesCount})',
      );
      setState(() => _exporting = false);
    } catch (e) {
      if (!mounted) return;
      final msg = extractMeterError(e).message;
      setState(() {
        _exporting = false;
        _exportError = msg;
      });
      _toast(msg, isError: true);
    }
  }

  Future<void> _pickImportFile() async {
    if (widget.filePickerOverride != null) {
      final f = await widget.filePickerOverride!();
      if (f != null && mounted) {
        setState(() {
          _pickedFile = f;
          _importReport = null;
          _importError = null;
        });
      }
      return;
    }

    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'zip'],
      withData: kIsWeb,
    );
    if (result == null || result.files.isEmpty) return;
    final upload = UploadFile.fromPlatformFile(result.files.first);
    if (upload != null && mounted) {
      setState(() {
        _pickedFile = upload;
        _importReport = null;
        _importError = null;
      });
    }
  }

  Future<void> _runImport({required bool dryRun}) async {
    final file = _pickedFile;
    if (file == null) {
      setState(() => _importError = 'Выберите файл .xlsx или .zip');
      return;
    }
    setState(() {
      _importing = true;
      _importError = null;
    });
    try {
      final report = await ref.read(meterServiceProvider).importGis(
            kind: _importKind,
            file: file,
            dryRun: dryRun,
            fillEmptyOnly: _fillEmptyOnly,
          );
      if (!mounted) return;
      setState(() {
        _importReport = report;
        _importing = false;
      });
      if (!dryRun) {
        _toast(
          'Импорт применён: создано ${report.created}, обновлено ${report.updated}, ошибок ${report.errorsTotal}',
        );
        _loadHistory();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _importError = extractMeterError(e).message;
      });
    }
  }

  Future<void> _loadHistory({bool silent = false}) async {
    final request = ++_historySeq;
    setState(() {
      if (!silent) _loadingHistory = true;
      _historyError = null;
    });
    try {
      final svc = ref.read(meterServiceProvider);
      final results = await Future.wait([
        svc.listGisManualActions(),
        svc.listGisBatches(limit: 50),
        svc.listGisTemplates(),
      ]);
      if (!mounted || request != _historySeq) return;
      setState(() {
        _manualActions = results[0] as List<MeterGisManualAction>;
        _batches = results[1] as List<MeterGisBatchModel>;
        _templates = results[2] as List<MeterGisTemplateInfo>;
        _loadingHistory = false;
      });
    } catch (e) {
      if (!mounted || request != _historySeq) return;
      setState(() {
        _loadingHistory = false;
        _historyError = extractMeterError(e).message;
      });
    }
  }

  Future<void> _downloadBlank(String kind) async {
    try {
      final svc = ref.read(meterServiceProvider);
      final res = await svc.downloadGisBlank(kind);
      if (widget.onExportDownloaded != null) {
        await widget.onExportDownloaded!(res);
      } else {
        await svc.saveExportToDevice(res);
      }
      _toast('Скачан эталонный шаблон: ${res.fileName}');
    } catch (e) {
      _toast(extractMeterError(e).message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final width = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final scrollableTabs = width < 520 * textScale;

    final titleInk = dark ? const Color(0xFFF1F5F9) : const Color(0xFF111827);
    final tabActiveInk = dark
        ? const Color(0xFF81C9FF)
        : const Color(0xFF005FCC);
    final tabIdleInk = dark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 10, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Мастер обмена ПУ с ГИС ЖКХ',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    color: titleInk,
                  ),
                ),
              ),
              const MeterHelpButton(
                initialSection: MeterHelpSection.gis,
                compact: true,
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        TabBar(
          controller: _tabController,
          isScrollable: scrollableTabs,
          tabAlignment: scrollableTabs ? TabAlignment.start : TabAlignment.fill,
          labelColor: tabActiveInk,
          unselectedLabelColor: tabIdleInk,
          indicatorColor: tabActiveInk,
          labelStyle: theme.textTheme.labelLarge?.copyWith(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
          unselectedLabelStyle: theme.textTheme.labelLarge?.copyWith(
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
          ),
          labelPadding: scrollableTabs
              ? const EdgeInsets.symmetric(horizontal: 14)
              : null,
          tabs: const [
            Tab(
              key: Key('gis_wizard_tab_export'),
              text: 'Выгрузка в ГИС',
            ),
            Tab(
              key: Key('gis_wizard_tab_import'),
              text: 'Загрузка из ГИС',
            ),
            Tab(
              key: Key('gis_wizard_tab_history'),
              text: 'История и действия',
            ),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildExportTab(),
              _buildImportTab(),
              _buildHistoryTab(),
            ],
          ),
        ),
      ],
    );
  }

  // ─────────────────────────── Вкладка 1: Выгрузка ───────────────────────────

  Widget _buildExportTab() {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final width = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final compactModeSelector = width < 480 * textScale;
    final orange = AppTheme.orange(context);
    final red = AppTheme.red(context);
    final report = _validationReport;

    final titleInk = dark ? const Color(0xFFF1F5F9) : const Color(0xFF111827);
    final hintInk = dark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final noteBg = dark ? const Color(0xFF1D273B) : const Color(0xFFF4F7FB);
    final noteBorder = dark
        ? Colors.white.withAlpha(28)
        : const Color(0xFFE2E8F0);
    final segSelectedBg = dark
        ? const Color(0xFF1D4ED8)
        : const Color(0xFF005FCC);
    final segIdleBg = dark ? const Color(0xFF1E2638) : Colors.white;
    final segIdleFg = dark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);
    final segBorder = dark
        ? Colors.white.withAlpha(42)
        : const Color(0xFFCBD5E1);
    final actionAccent = dark
        ? const Color(0xFF81C9FF)
        : const Color(0xFF005FCC);

    const modeItems = <(String, String)>[
      ('info', 'Сведения о ПУ'),
      ('readings_ipu', 'Показания ИПУ'),
      ('readings_odpu', 'Показания ОДПУ'),
    ];

    Widget buildExportHint(
      String text, {
      EdgeInsetsGeometry padding = const EdgeInsets.only(top: 8),
      bool framed = false,
    }) {
      final textWidget = Text(
        text,
        softWrap: true,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontSize: 13,
          height: 1.42,
          color: hintInk,
        ),
      );
      if (!framed) {
        return Padding(padding: padding, child: textWidget);
      }
      return Padding(
        padding: padding,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: noteBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: noteBorder),
          ),
          child: textWidget,
        ),
      );
    }

    Widget buildStatusBadge(
      String label, {
      required Color fg,
      required Color bg,
      required Color border,
    }) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          height: 1.2,
          color: fg,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );

    Widget buildModeSelector() {
      if (!compactModeSelector) {
        return SegmentedButton<String>(
          key: const Key('gis_wizard_mode_selector'),
          style: SegmentedButton.styleFrom(
            selectedBackgroundColor: segSelectedBg,
            selectedForegroundColor: Colors.white,
            backgroundColor: segIdleBg,
            foregroundColor: segIdleFg,
            side: BorderSide(color: segBorder),
            textStyle: theme.textTheme.labelLarge?.copyWith(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          segments: [
            for (final (value, label) in modeItems)
              ButtonSegment(value: value, label: Text(label)),
          ],
          selected: {_exportMode},
          onSelectionChanged: (s) {
            setState(() => _exportMode = s.first);
            _runValidate();
          },
        );
      }
      return Container(
        key: const Key('gis_wizard_mode_selector'),
        decoration: BoxDecoration(
          color: segIdleBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: segBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (int i = 0; i < modeItems.length; i++) ...[
              if (i > 0) Divider(height: 1, color: segBorder),
              Builder(
                builder: (context) {
                  final (value, label) = modeItems[i];
                  final selected = _exportMode == value;
                  return Semantics(
                    button: true,
                    selected: selected,
                    inMutuallyExclusiveGroup: true,
                    child: Material(
                      color: selected ? segSelectedBg : Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          if (_exportMode == value) return;
                          setState(() => _exportMode = value);
                          _runValidate();
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 20,
                                child: selected
                                    ? const Icon(
                                        Icons.check_rounded,
                                        size: 18,
                                        color: Colors.white,
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  label,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontSize: 14,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    height: 1.25,
                                    color: selected ? Colors.white : segIdleFg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      );
    }

    // Группировка проблем по коду
    final grouped = <String, List<MeterValidationIssue>>{};
    if (report != null) {
      for (final issue in report.items) {
        grouped.putIfAbsent(issue.code, () => []).add(issue);
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        buildModeSelector(),
        buildExportHint(
          switch (_exportMode) {
            'info' =>
              '«Сведения о ПУ» — выгрузка паспортов новых и изменённых счётчиков. После загрузки на портал обязательно верните файл-результат во вкладку «Загрузка из ГИС».',
            'readings_ipu' =>
              '«Показания ИПУ» — ежемесячная выгрузка показаний квартирных, общих квартирных и комнатных счётчиков (до 20 000 записей на файл).',
            _ =>
              '«Показания ОДПУ» — ежемесячная выгрузка показаний общедомовых счётчиков (до 10 000 записей на файл).',
          },
        ),
        const SizedBox(height: 12),

        if (_lockedMeterIds != null) ...[
          IosGlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.checklist_rounded, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Выгружаются выбранные в реестре приборы: ${_lockedMeterIds!.length} шт.',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() => _lockedMeterIds = null);
                    _runValidate();
                  },
                  child: const Text('Сбросить'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],

        if (_exportMode != 'info') ...[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showMonthYearPickerDialog(
                    context: context,
                    initialDate: _period,
                    title: 'Период выгрузки показаний',
                  );
                  if (mounted && picked != null) {
                    setState(() => _period = picked);
                    _runValidate();
                  }
                },
                icon: const Icon(Icons.calendar_month_rounded, size: 17),
                label: Text('Период: ${formatMonthYearRu(_period)}'),
              ),
              FilterChip(
                label: const Text('Только невыгруженные'),
                selected: _includeUnexportedOnly,
                onSelected: (v) {
                  setState(() => _includeUnexportedOnly = v);
                  _runValidate();
                },
              ),
            ],
          ),
          buildExportHint(
            'Выберите месяц сдачи. Фильтр «Только невыгруженные» выгрузит новые показания и строки с ошибками ГИС, без повтора уже принятых',
          ),
          const SizedBox(height: 10),
        ],

        if (_locations.isNotEmpty && _lockedMeterIds == null) ...[
          if (_locations.length >= MeterService.locationMenuLimit)
            HousePickerButton(
              label: 'Добавить дом по адресу',
              onSelected: (house) {
                if (_selectedLocationIds.contains(house.id)) return;
                setState(() {
                  _locationsSeq++;
                  _selectedLocationIds.add(house.id);
                  if (!_locations.any((r) => r['id'] == house.id)) {
                    _locations.add({'id': house.id, 'name': house.name});
                  }
                });
                _runValidate();
              },
            )
          else if (_locations.length > 12)
            DropdownMenu<int>(
              key: ValueKey(_selectedLocationIds.length),
              expandedInsets: EdgeInsets.zero,
              menuHeight: 300,
              enableFilter: true,
              requestFocusOnTap: true,
              label: const Text('Добавить дом по адресу'),
              dropdownMenuEntries: [
                for (final loc in _locations)
                  if (!_selectedLocationIds.contains(loc['id']))
                    DropdownMenuEntry(
                      value: (loc['id'] as num).toInt(),
                      label: loc['name']?.toString() ?? 'Дом #${loc['id']}',
                    ),
              ],
              onSelected: (id) {
                if (id == null) return;
                setState(() => _selectedLocationIds.add(id));
                _runValidate();
              },
            ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              FilterChip(
                label: Text(
                  'Все дома',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontSize: 13,
                    fontWeight: _selectedLocationIds.isEmpty
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: _selectedLocationIds.isEmpty
                        ? Colors.white
                        : segIdleFg,
                  ),
                ),
                selected: _selectedLocationIds.isEmpty,
                selectedColor: segSelectedBg,
                checkmarkColor: Colors.white,
                backgroundColor: segIdleBg,
                side: BorderSide(
                  color: _selectedLocationIds.isEmpty
                      ? segSelectedBg
                      : segBorder,
                ),
                onSelected: (_) {
                  setState(() => _selectedLocationIds.clear());
                  _runValidate();
                },
              ),
              for (final loc in _locations)
                if (_locations.length <= 12 || _selectedLocationIds.contains(loc['id']))
                  Builder(
                    builder: (context) {
                      final id = (loc['id'] as num).toInt();
                      final selected = _selectedLocationIds.contains(id);
                      final labelStyle = theme.textTheme.labelMedium?.copyWith(
                        fontSize: 13,
                        height: 1.3,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected ? Colors.white : segIdleFg,
                      );
                      return FilterChip(
                        label: DefaultTextStyle(
                          style: labelStyle ?? const TextStyle(),
                          softWrap: true,
                          child: Text(
                            loc['name']?.toString() ?? 'Дом #${loc['id']}',
                            softWrap: true,
                            style: labelStyle,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        selected: selected,
                        selectedColor: segSelectedBg,
                        checkmarkColor: Colors.white,
                        backgroundColor: segIdleBg,
                        side: BorderSide(
                          color: selected ? segSelectedBg : segBorder,
                        ),
                        onSelected: (v) {
                          setState(() {
                            if (v) {
                              _selectedLocationIds.add(id);
                            } else {
                              _selectedLocationIds.remove(id);
                            }
                          });
                          _runValidate();
                        },
                      );
                    },
                  ),
            ],
          ),
          const SizedBox(height: 12),
        ],

        // ── Итог предпроверки ──
        if (_lostSelection) ...[
          Text('Список доступных домов изменился. Проверьте выбор для выгрузки.',
              style: TextStyle(color: red)),
          TextButton(
            onPressed: () {
              setState(() => _lostSelection = false);
              _runValidate();
            },
            child: Text(_selectedLocationIds.isEmpty
                ? 'Проверить все дома'
                : 'Проверить выбранные дома'),
          ),
        ] else if (_validating)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_exportError != null)
          IosGlassCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(Icons.error_outline_rounded, color: red),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(_exportError!, style: TextStyle(color: red)),
                ),
                TextButton(
                  onPressed: _runValidate,
                  child: const Text('Повторить'),
                ),
              ],
            ),
          )
        else if (report != null) ...[
          IosGlassCard(
            key: const Key('gis_wizard_validation_summary'),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Предпроверка перед выгрузкой',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: titleInk,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Перепроверить готовность счётчиков',
                      icon: Icon(
                        Icons.refresh_rounded,
                        size: 20,
                        color: hintInk,
                      ),
                      onPressed: _runValidate,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    buildStatusBadge(
                      'Проверено: ${report.totalChecked}',
                      fg: dark
                          ? const Color(0xFF93C5FD)
                          : const Color(0xFF004B9A),
                      bg: dark
                          ? const Color(0xFF1B2D4B)
                          : const Color(0xFFE6F0FF),
                      border: dark
                          ? const Color(0xFF60A5FA).withAlpha(115)
                          : const Color(0xFF93C5FD),
                    ),
                    buildStatusBadge(
                      'Готовы: ${report.readyCount}',
                      fg: dark
                          ? const Color(0xFF6EE7B7)
                          : const Color(0xFF0B6B46),
                      bg: dark
                          ? const Color(0xFF103527)
                          : const Color(0xFFDCFCE7),
                      border: dark
                          ? const Color(0xFF34D399).withAlpha(120)
                          : const Color(0xFF86EFAC),
                    ),
                    buildStatusBadge(
                      'Ошибок: ${report.errorCount}',
                      fg: report.errorCount > 0
                          ? (dark
                                ? const Color(0xFFFECACA)
                                : const Color(0xFF991B1B))
                          : (dark
                                ? const Color(0xFFCBD5E1)
                                : const Color(0xFF334155)),
                      bg: report.errorCount > 0
                          ? (dark
                                ? const Color(0xFF3B1A1F)
                                : const Color(0xFFFEF2F2))
                          : (dark
                                ? const Color(0xFF232D42)
                                : const Color(0xFFEEF2F6)),
                      border: report.errorCount > 0
                          ? (dark
                                ? const Color(0xFFF87171).withAlpha(140)
                                : const Color(0xFFFCA5A5))
                          : (dark
                                ? Colors.white.withAlpha(38)
                                : const Color(0xFFCBD5E1)),
                    ),
                    buildStatusBadge(
                      'Предупреждений: ${report.warningCount}',
                      fg: report.warningCount > 0
                          ? (dark
                                ? const Color(0xFFFDE68A)
                                : const Color(0xFF9A3412))
                          : (dark
                                ? const Color(0xFFCBD5E1)
                                : const Color(0xFF334155)),
                      bg: report.warningCount > 0
                          ? (dark
                                ? const Color(0xFF332414)
                                : const Color(0xFFFFF7ED))
                          : (dark
                                ? const Color(0xFF232D42)
                                : const Color(0xFFEEF2F6)),
                      border: report.warningCount > 0
                          ? (dark
                                ? const Color(0xFFF59E0B).withAlpha(135)
                                : const Color(0xFFFDBA74))
                          : (dark
                                ? Colors.white.withAlpha(38)
                                : const Color(0xFFCBD5E1)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      key: const Key('gis_wizard_export_valid_btn'),
                      style: FilledButton.styleFrom(
                        backgroundColor: segSelectedBg,
                        foregroundColor: Colors.white,
                        textStyle: theme.textTheme.labelLarge?.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: (!_exporting && report.readyCount > 0)
                          ? () => _runExport(onlyValid: true)
                          : null,
                      icon: _exporting
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.download_rounded, size: 17),
                      label: Text('Скачать валидные (${report.readyCount})'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('gis_wizard_export_all_btn'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: actionAccent,
                        side: BorderSide(
                          color: (!_exporting && report.totalChecked > 0)
                              ? actionAccent.withAlpha(dark ? 130 : 120)
                              : segBorder,
                        ),
                        textStyle: theme.textTheme.labelLarge?.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: (!_exporting && report.totalChecked > 0)
                          ? () => _runExport(onlyValid: false)
                          : null,
                      icon: const Icon(Icons.file_download_outlined, size: 17),
                      label: const Text('Скачать все'),
                    ),
                  ],
                ),
                buildExportHint(
                  'Рекомендуется «Скачать валидные» — в файл попадут только 100% готовые строки (кнопка обновления перепроверит список после правок). НЕ открывайте и НЕ пересохраняйте скачанный .xlsx в Excel перед загрузкой в ГИС ЖКХ!',
                  padding: const EdgeInsets.only(top: 12),
                  framed: true,
                ),
              ],
            ),
          ),

          // ── Группы ошибок/предупреждений по коду ──
          if (grouped.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final entry in grouped.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: IosGlassCard(
                  padding: EdgeInsets.zero,
                  child: ExpansionTile(
                    key: Key('gis_wizard_code_${entry.key}'),
                    leading: Icon(
                      entry.value.first.isError
                          ? Icons.error_outline_rounded
                          : Icons.warning_amber_rounded,
                      color: entry.value.first.isError ? red : orange,
                    ),
                    title: Text(
                      '${entry.key} (${entry.value.length})',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      entry.value.first.fixHint,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurface.withAlpha(155),
                      ),
                    ),
                    children: [
                      for (final issue in entry.value.take(50))
                        ListTile(
                          dense: true,
                          title: Text(
                            'ПУ № ${issue.serialNumber} · ${issue.address}'
                            '${issue.accountNumber != null ? ' · Л/С ${issue.accountNumber}' : ''}',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          subtitle: Text(
                            '[кол. ${issue.column}] ${issue.message}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    MeterDetailScreen(meterId: issue.meterId),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ],
    );
  }

  // ─────────────────────────── Вкладка 2: Загрузка из ГИС ───────────────────────────

  Widget _buildImportTab() {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final width = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final compactImport = width < 460 * textScale;
    final stackImportActions = width < 380 && textScale > 1.1;
    final green = AppTheme.green(context);
    final red = AppTheme.red(context);
    final orange = AppTheme.orange(context);
    final report = _importReport;

    final titleInk = dark ? const Color(0xFFF1F5F9) : const Color(0xFF111827);
    final hintInk = dark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final fieldFill = dark ? const Color(0xFF1E2638) : const Color(0xFFF8FAFC);
    final fieldBorder = dark
        ? Colors.white.withAlpha(42)
        : const Color(0xFFCBD5E1);
    final guideBg = dark ? const Color(0xFF1B2D4B) : const Color(0xFFEFF6FF);
    final guideBorder = dark
        ? const Color(0xFF60A5FA).withAlpha(110)
        : const Color(0xFFBFDBFE);
    final noteBg = dark ? const Color(0xFF1D273B) : const Color(0xFFF4F7FB);
    final noteBorder = dark
        ? Colors.white.withAlpha(28)
        : const Color(0xFFE2E8F0);
    final actionAccent = dark
        ? const Color(0xFF81C9FF)
        : const Color(0xFF005FCC);
    final primaryBtnBg = dark
        ? const Color(0xFF1D4ED8)
        : const Color(0xFF005FCC);
    final pickBtnBg = dark ? const Color(0xFF1B2B44) : const Color(0xFFF0F6FF);
    final actionsEnabled = !_importing && _pickedFile != null;

    final pickFileBtn = OutlinedButton(
      key: const Key('gis_wizard_pick_file_btn'),
      style: OutlinedButton.styleFrom(
        foregroundColor: actionAccent,
        backgroundColor: _importing ? null : pickBtnBg,
        side: BorderSide(
          color: _importing
              ? fieldBorder
              : actionAccent.withAlpha(dark ? 155 : 130),
        ),
        minimumSize: Size(compactImport ? double.infinity : 0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
        textStyle: theme.textTheme.labelLarge?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      onPressed: _importing ? null : _pickImportFile,
      child: const Text('Выбрать'),
    );

    final dryRunBtn = OutlinedButton.icon(
      key: const Key('gis_wizard_import_dry_btn'),
      style: OutlinedButton.styleFrom(
        foregroundColor: actionAccent,
        side: BorderSide(
          color: actionsEnabled
              ? actionAccent.withAlpha(dark ? 140 : 125)
              : fieldBorder,
        ),
        minimumSize: const Size(double.infinity, 46),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: theme.textTheme.labelLarge?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      onPressed: actionsEnabled ? () => _runImport(dryRun: true) : null,
      icon: const Icon(Icons.preview_rounded, size: 17),
      label: const Text('Проверить'),
    );

    final applyBtn = FilledButton.icon(
      key: const Key('gis_wizard_import_apply_btn'),
      style: FilledButton.styleFrom(
        backgroundColor: primaryBtnBg,
        foregroundColor: Colors.white,
        minimumSize: const Size(double.infinity, 46),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: theme.textTheme.labelLarge?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      onPressed: actionsEnabled ? () => _runImport(dryRun: false) : null,
      icon: _importing
          ? const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Icon(Icons.check_rounded, size: 17),
      label: const Text('Применить'),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        Text(
          'Тип файла из ГИС ЖКХ',
          style: theme.textTheme.labelLarge?.copyWith(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            height: 1.25,
            color: titleInk,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          key: const Key('gis_wizard_import_kind_dropdown'),
          isExpanded: true,
          isDense: false,
          itemHeight: null,
          initialValue: _importKind,
          iconEnabledColor: hintInk,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            height: 1.32,
            color: titleInk,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: fieldFill,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: fieldBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: fieldBorder),
            ),
          ),
          selectedItemBuilder: (context) => [
            for (final item in _importKinds)
              item.kind == _importKind
                  ? Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          item.title,
                          softWrap: true,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            height: 1.32,
                            color: titleInk,
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
          ],
          items: [
            for (final item in _importKinds)
              DropdownMenuItem(
                value: item.kind,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          softWrap: true,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 14,
                            fontWeight: item.kind == _importKind
                                ? FontWeight.w700
                                : FontWeight.w500,
                            height: 1.35,
                            color: titleInk,
                          ),
                        ),
                      ),
                      if (item.kind == _importKind) ...[
                        const SizedBox(width: 8),
                        Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: actionAccent,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null) {
              setState(() {
                _importKind = v;
                _importReport = null;
                _importError = null;
              });
            }
          },
        ),
        const SizedBox(height: 10),
        Builder(
          builder: (ctx) {
            final meta = _importKinds.firstWhere((e) => e.kind == _importKind);
            return Container(
              key: const Key('gis_wizard_import_guide_card'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: guideBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: guideBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: actionAccent,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Где скачать: ${meta.whereToGet}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 13,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                            color: titleInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(left: 26),
                    child: Text(
                      'Что обновит: ${meta.hint}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 13,
                        height: 1.4,
                        color: hintInk,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        if (_importKind == 'housing-objects')
          SwitchListTile(
            value: _fillEmptyOnly,
            onChanged: (v) => setState(() => _fillEmptyOnly = v),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Заполнять только пустые уникальные номера',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: titleInk,
              ),
            ),
            subtitle: Text(
              'Оставьте включённым, чтобы не перезаписать уже проверенные номера домов и квартир',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12.5,
                height: 1.38,
                color: hintInk,
              ),
            ),
          ),
        const SizedBox(height: 12),

        IosGlassCard(
          padding: const EdgeInsets.all(14),
          child: compactImport
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.upload_file_rounded,
                            size: 24,
                            color: actionAccent,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _pickedFile?.name ??
                                    'Файл не выбран (.xlsx или .zip)',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                  color: titleInk,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Поддерживаются .xlsx и архивы .zip прямо с портала ГИС ЖКХ',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 13,
                                  height: 1.38,
                                  color: hintInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    pickFileBtn,
                  ],
                )
              : Row(
                  children: [
                    Icon(
                      Icons.upload_file_rounded,
                      size: 28,
                      color: actionAccent,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _pickedFile?.name ??
                                'Файл не выбран (.xlsx или .zip)',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                              color: titleInk,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Поддерживаются .xlsx и архивы .zip прямо с портала ГИС ЖКХ',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 13,
                              height: 1.38,
                              color: hintInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    pickFileBtn,
                  ],
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
          child: Text(
            'Нажмите «Выбрать» и укажите скачанный с dom.gosuslugi.ru файл — колонки распознаются автоматически по заголовкам',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 13,
              height: 1.4,
              color: hintInk,
            ),
          ),
        ),
        const SizedBox(height: 14),

        if (stackImportActions) ...[
          dryRunBtn,
          const SizedBox(height: 8),
          applyBtn,
        ] else
          Row(
            children: [
              Expanded(child: dryRunBtn),
              const SizedBox(width: 10),
              Expanded(child: applyBtn),
            ],
          ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: noteBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: noteBorder),
            ),
            child: Text.rich(
              TextSpan(
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 13,
                  height: 1.42,
                  color: hintInk,
                ),
                children: [
                  TextSpan(
                    text: '«Проверить»',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: titleInk,
                    ),
                  ),
                  const TextSpan(
                    text: ' — безопасный предпросмотр без записи в базу; ',
                  ),
                  TextSpan(
                    text: '«Применить»',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: titleInk,
                    ),
                  ),
                  const TextSpan(
                    text: ' — сохранить проверенные данные из файла в программу',
                  ),
                ],
              ),
            ),
          ),
        ),

        if (_importError != null) ...[
          const SizedBox(height: 10),
          Text(_importError!, style: TextStyle(color: red, fontSize: 12.5)),
        ],

        if (report != null) ...[
          const SizedBox(height: 14),
          IosGlassCard(
            key: const Key('gis_wizard_import_report_card'),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      report.dryRun
                          ? 'Предпросмотр (без сохранения в базу)'
                          : 'Импорт применён',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    IosStatusPill(label: 'Создано: ${report.created}', color: green),
                    IosStatusPill(
                      label: 'Обновлено: ${report.updated}',
                      color: AppTheme.accent(context),
                    ),
                    IosStatusPill(
                      label: 'Пропущено: ${report.skipped}',
                      color: Colors.blueGrey,
                    ),
                    IosStatusPill(
                      label: 'Ошибок: ${report.errorsTotal}',
                      color: report.errorsTotal > 0 ? red : Colors.blueGrey,
                    ),
                  ],
                ),
                if (report.errors.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  for (final err in report.errors.take(10))
                    Text(
                      '• $err',
                      style: TextStyle(fontSize: 12, color: red),
                    ),
                ],
                if (report.warnings.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  for (final w in report.warnings.take(10))
                    Text(
                      '• $w',
                      style: TextStyle(fontSize: 12, color: orange),
                    ),
                ],
                if (report.rows.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Строки отчёта:',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  for (final row in report.rows.take(50))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        'Стр. ${row.row}${row.sheet != null ? ' (${row.sheet})' : ''} '
                        '[${row.status}]: ${row.message}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ─────────────────────────── Вкладка 3: История и действия ───────────────────────────

  static const Map<String, String> _batchKindLabels = {
    'export_info': 'Выгрузка: Сведения о ПУ',
    'export_readings_ipu': 'Выгрузка: Показания ИПУ',
    'export_readings_odpu': 'Выгрузка: Показания ОДПУ',
    'import_info_result': 'Загрузка: Результат импорта «Сведения о ПУ»',
    'import_readings_result': 'Загрузка: Результат импорта показаний ИПУ/ОДПУ',
    'import_export_meters': 'Загрузка: Экспорт сведений о ПУ (6 листов)',
    'import_export_readings': 'Загрузка: Экспорт показаний ПУ (Госуслуги/ГИС)',
    'import_housing_objects': 'Загрузка: Экспорт объектов ЖФ / ЕЛС',
  };

  Widget _buildHistoryTab() {
    if (_loadingHistory) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_historyError != null) {
      return IosEmptyState(
        icon: Icons.error_outline_rounded,
        iconColor: AppTheme.red(context),
        title: 'Ошибка загрузки истории',
        subtitle: _historyError!,
        action: FilledButton(
          onPressed: _loadHistory,
          child: const Text('Повторить'),
        ),
      );
    }

    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final width = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final compactHistory = width < 460 * textScale;

    final titleInk = dark ? const Color(0xFFF1F5F9) : const Color(0xFF111827);
    final bodyInk = dark ? const Color(0xFFE2E8F0) : const Color(0xFF1F2937);
    final hintInk = dark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final noteBg = dark ? const Color(0xFF1D273B) : const Color(0xFFF4F7FB);
    final noteBorder = dark
        ? Colors.white.withAlpha(28)
        : const Color(0xFFE2E8F0);
    final neutralPillBg = dark
        ? const Color(0xFF232D42)
        : const Color(0xFFEEF2F6);
    final neutralPillBorder = dark
        ? Colors.white.withAlpha(38)
        : const Color(0xFFCBD5E1);
    final actionAccent = dark
        ? const Color(0xFF81C9FF)
        : const Color(0xFF005FCC);
    final blankBtnBg = dark
        ? const Color(0xFF1B2B44)
        : const Color(0xFFF0F6FF);
    final warnIconInk = dark
        ? const Color(0xFFFDBA74)
        : const Color(0xFF9A3412);
    final errIconInk = dark
        ? const Color(0xFFFCA5A5)
        : const Color(0xFF991B1B);

    Widget buildHistoryPill(
      String label, {
      required Color fg,
      required Color bg,
      required Color border,
    }) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.5, vertical: 3.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          height: 1.2,
          color: fg,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );

    return RefreshIndicator(
      onRefresh: _loadHistory,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          // ── Очередь ручных действий ──
          Text(
            'Очередь ручных действий в ЛК ГИС (${_manualActions.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.28,
              color: titleInk,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: noteBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: noteBorder),
            ),
            child: Text(
              'ГИС ЖКХ не умеет архивировать приборы через Excel. По каждой записи ниже: 1) найдите номер ПУ на dom.gosuslugi.ru → «Реестр приборов учета»; 2) нажмите «Архивировать» вручную; 3) загрузите свежий «Экспорт сведений о ПУ» — задача закроется сама.',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 13,
                height: 1.42,
                color: hintInk,
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (_manualActions.isEmpty)
            IosGlassCard(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Ручных действий в портале ГИС ЖКХ не требуется.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 13.5,
                  color: hintInk,
                ),
              ),
            )
          else
            for (final act in _manualActions)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: IosGlassCard(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MeterDetailScreen(meterId: act.meterId),
                    ),
                  ),
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              act.actionKind == 'fix_gis_error'
                                  ? Icons.error_outline_rounded
                                  : Icons.archive_outlined,
                              size: 18,
                              color: act.actionKind == 'fix_gis_error'
                                  ? errIconInk
                                  : warnIconInk,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'ПУ № ${act.serialNumber}'
                              '${act.gisMeterNumber != null ? ' · ГИС ${act.gisMeterNumber}' : ''}',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                height: 1.28,
                                color: titleInk,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: hintInk,
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        act.instruction,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 13,
                          height: 1.38,
                          color: hintInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

          // ── Эталонные шаблоны ──
          if (_templates.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Эталонные шаблоны ГИС ЖКХ',
              style: theme.textTheme.titleSmall?.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                height: 1.28,
                color: titleInk,
              ),
            ),
            const SizedBox(height: 8),
            for (final tpl in _templates)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: IosGlassCard(
                  padding: const EdgeInsets.all(12),
                  child: Builder(
                    builder: (context) {
                      final blankBtn = OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: actionAccent,
                          backgroundColor: tpl.available ? blankBtnBg : null,
                          side: BorderSide(
                            color: tpl.available
                                ? actionAccent.withAlpha(dark ? 150 : 125)
                                : neutralPillBorder,
                          ),
                          minimumSize: Size(
                            compactHistory ? double.infinity : 0,
                            40,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          textStyle: theme.textTheme.labelLarge?.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: tpl.available
                            ? () => _downloadBlank(tpl.kind)
                            : null,
                        icon: const Icon(Icons.download_outlined, size: 16),
                        label: const Text('Бланк'),
                      );
                      final infoCol = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tpl.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                              color: titleInk,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${tpl.type ?? '—'} · версия ${tpl.version ?? '—'}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 13,
                              height: 1.35,
                              color: hintInk,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      );
                      if (compactHistory) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            infoCol,
                            const SizedBox(height: 10),
                            blankBtn,
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(child: infoCol),
                          const SizedBox(width: 12),
                          blankBtn,
                        ],
                      );
                    },
                  ),
                ),
              ),
          ],

          // ── История пакетов ──
          const SizedBox(height: 16),
          Text(
            'История пакетов обмена (${_batches.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.28,
              color: titleInk,
            ),
          ),
          const SizedBox(height: 8),
          if (_batches.isEmpty)
            IosGlassCard(
              padding: const EdgeInsets.all(12),
              child: Text(
                'История обменов пуста.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 13.5,
                  color: hintInk,
                ),
              ),
            )
          else
            for (final b in _batches)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: IosGlassCard(
                  padding: const EdgeInsets.all(12),
                  child: Builder(
                    builder: (context) {
                      final knownLabel = _batchKindLabels[b.kind];
                      final okFg = b.rowsOk > 0
                          ? (dark
                                ? const Color(0xFF6EE7B7)
                                : const Color(0xFF0B6B46))
                          : hintInk;
                      final okBg = b.rowsOk > 0
                          ? (dark
                                ? const Color(0xFF103527)
                                : const Color(0xFFDCFCE7))
                          : neutralPillBg;
                      final okBorder = b.rowsOk > 0
                          ? (dark
                                ? const Color(0xFF34D399).withAlpha(115)
                                : const Color(0xFF86EFAC))
                          : neutralPillBorder;
                      final errFg = b.rowsError > 0
                          ? (dark
                                ? const Color(0xFFFECACA)
                                : const Color(0xFF991B1B))
                          : hintInk;
                      final errBg = b.rowsError > 0
                          ? (dark
                                ? const Color(0xFF3B1A1F)
                                : const Color(0xFFFEF2F2))
                          : neutralPillBg;
                      final errBorder = b.rowsError > 0
                          ? (dark
                                ? const Color(0xFFF87171).withAlpha(140)
                                : const Color(0xFFFCA5A5))
                          : neutralPillBorder;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                knownLabel ?? b.kind,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                  color: titleInk,
                                ),
                              ),
                              if (b.dryRun)
                                buildHistoryPill(
                                  'предпросмотр',
                                  fg: hintInk,
                                  bg: neutralPillBg,
                                  border: neutralPillBorder,
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                b.fileName ?? '—',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  height: 1.35,
                                  color: bodyInk,
                                ),
                              ),
                              if (knownLabel != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: neutralPillBg,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: neutralPillBorder,
                                    ),
                                  ),
                                  child: Text(
                                    b.kind,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                      height: 1.2,
                                      color: hintInk,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                Icons.schedule_rounded,
                                size: 14,
                                color: hintInk,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  MeterUiHelper.formatIsoDateRu(b.createdAt),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    height: 1.25,
                                    color: hintInk,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 7),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              buildHistoryPill(
                                'Строк: ${b.rowsTotal}',
                                fg: hintInk,
                                bg: neutralPillBg,
                                border: neutralPillBorder,
                              ),
                              buildHistoryPill(
                                'Ок: ${b.rowsOk}',
                                fg: okFg,
                                bg: okBg,
                                border: okBorder,
                              ),
                              buildHistoryPill(
                                'Ошибок: ${b.rowsError}',
                                fg: errFg,
                                bg: errBg,
                                border: errBorder,
                              ),
                              buildHistoryPill(
                                'Файлов: ${b.filesCount}',
                                fg: hintInk,
                                bg: neutralPillBg,
                                border: neutralPillBorder,
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
