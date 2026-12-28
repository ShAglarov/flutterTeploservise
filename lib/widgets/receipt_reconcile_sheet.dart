import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/permission_key.dart';
import '../models/receipt_reconcile_models.dart';
import '../services/permission_service.dart';
import '../services/realtime_event_bus.dart';
import '../services/receipt_reconcile_service.dart';
import '../utils/app_theme.dart';
import 'ios_ui.dart';
import 'private_document_viewer.dart';
import 'receipt_file_drop_zone.dart';

/// null — диалог закрыли, пустая строка — подтверждение без причины.
Future<String?> confirmReceiptUndo(
  BuildContext context, {
  required Key confirmKey,
  required String description,
}) {
  var reason = '';
  return showDialog<String>(
    context: context,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final isDark = theme.brightness == Brightness.dark;
      final media = MediaQuery.of(ctx);
      final screenW = media.size.width;
      final textScale = media.textScaler.scale(1.0);
      final isNarrow = screenW < 380;

      final titleInk =
          isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
      final labelInk =
          isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
      final hintInk =
          isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
      final fieldFill =
          isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
      final fieldBorder =
          isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
      final focusBorder =
          isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
      final warnBg =
          isDark ? const Color(0xFF332614) : const Color(0xFFFFFBEB);
      final warnBorder =
          isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706);
      final warnText =
          isDark ? const Color(0xFFFEF3C7) : const Color(0xFF78350F);
      final dangerBg =
          isDark ? const Color(0xFFC81E1E) : const Color(0xFFB91C1C);

      final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
      final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
      final baseLabel = theme.textTheme.labelLarge ?? baseBody;

      final btnTextStyle = baseLabel.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        height: 1.2,
      );
      final cancelBtn = OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: titleInk,
          side: BorderSide(color: fieldBorder, width: 1.1),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: btnTextStyle,
        ),
        onPressed: () => Navigator.of(ctx).pop(),
        child: const Text(
          'Отмена',
          softWrap: true,
          textAlign: TextAlign.center,
        ),
      );
      final confirmBtn = FilledButton(
        key: confirmKey,
        style: FilledButton.styleFrom(
          backgroundColor: dangerBg,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: btnTextStyle,
        ),
        onPressed: () => Navigator.of(ctx).pop(reason),
        child: const Text(
          'Откатить',
          softWrap: true,
          textAlign: TextAlign.center,
        ),
      );

      final stackButtons = isNarrow && textScale >= 1.5;

      return AlertDialog(
        scrollable: true,
        insetPadding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 14 : 24,
          vertical: isNarrow ? 16 : 24,
        ),
        titlePadding: EdgeInsets.fromLTRB(
          isNarrow ? 16 : 24,
          isNarrow ? 18 : 22,
          isNarrow ? 16 : 24,
          10,
        ),
        contentPadding: EdgeInsets.fromLTRB(
          isNarrow ? 16 : 24,
          0,
          isNarrow ? 16 : 24,
          14,
        ),
        actionsPadding: EdgeInsets.fromLTRB(
          isNarrow ? 16 : 24,
          0,
          isNarrow ? 16 : 24,
          isNarrow ? 16 : 20,
        ),
        title: Text(
          'Отменить сверку чека?',
          softWrap: true,
          style: baseBody.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            height: 1.22,
            color: titleInk,
          ),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                description,
                softWrap: true,
                style: baseBody.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  height: 1.38,
                  color: titleInk,
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: warnBg,
                    border: Border(
                      left: BorderSide(color: warnBorder, width: 3.5),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.warning_amber_rounded,
                          size: 18,
                          color: warnBorder,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Платёжные документы и кассовые операции вернутся к состоянию до сверки.',
                          softWrap: true,
                          style: baseBodySmall.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                            color: warnText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Причина отмены',
                softWrap: true,
                style: baseBodySmall.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                  color: labelInk,
                ),
              ),
              const SizedBox(height: 5),
              TextField(
                key: const Key('reconcile_undo_reason'),
                maxLength: 500,
                maxLines: 3,
                minLines: 1,
                style: baseBody.copyWith(
                  fontSize: 14,
                  height: 1.35,
                  color: titleInk,
                ),
                decoration: InputDecoration(
                  hintText: 'Необязательно',
                  hintStyle: baseBody.copyWith(
                    fontSize: 14,
                    color: hintInk,
                  ),
                  counterStyle: baseBodySmall.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: labelInk,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  filled: true,
                  fillColor: fieldFill,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: isNarrow ? 10 : 12,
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
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: focusBorder, width: 1.5),
                  ),
                ),
                onChanged: (value) => reason = value.trim(),
              ),
            ],
          ),
        ),
        actions: [
          if (stackButtons)
            SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  cancelBtn,
                  const SizedBox(height: 8),
                  confirmBtn,
                ],
              ),
            )
          else if (isNarrow)
            SizedBox(
              width: double.infinity,
              child: Row(
                children: [
                  Expanded(child: cancelBtn),
                  const SizedBox(width: 10),
                  Expanded(child: confirmBtn),
                ],
              ),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                cancelBtn,
                const SizedBox(width: 10),
                confirmBtn,
              ],
            ),
        ],
      );
    },
  );
}

/// Выбранный файл скана чека в памяти (строго `Uint8List`, 100% Web-safe).
class PickedReceiptFile {
  final Uint8List bytes;
  final String filename;

  const PickedReceiptFile({required this.bytes, required this.filename});
}

/// Открывает 4-шаговый мастер сверки по чекам (для конкретного ЛС или свободно).
/// Возвращает последний актуальный [ReceiptReconcileItemModel], если элемент загружался/менялся.
Future<ReceiptReconcileItemModel?> showReceiptReconcileSheet(
  BuildContext context, {
  int? accountId,
  String? accountNumber,
  String? fio,
  String? address,
  int? initialItemId,
  ReceiptReconcileItemModel? initialItem,
  Future<List<PickedReceiptFile>?> Function()? filePickerOverride,
}) {
  return showModalBottomSheet<ReceiptReconcileItemModel?>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: DraggableScrollableSheet(
          initialChildSize: 0.90,
          minChildSize: 0.50,
          maxChildSize: 0.96,
          expand: false,
          builder: (_, scrollController) => ReceiptReconcileSheet(
            accountId: accountId,
            accountNumber: accountNumber,
            fio: fio,
            address: address,
            initialItemId: initialItemId,
            initialItem: initialItem,
            scrollController: scrollController,
            filePickerOverride: filePickerOverride,
          ),
        ),
      ),
    ),
  );
}

class _EditableServiceRow {
  final String service;
  final String label;
  final double? rate;
  final double? monthlyCharge;
  final TextEditingController paidCtrl;

  _EditableServiceRow({
    required this.service,
    required this.label,
    this.rate,
    this.monthlyCharge,
    required double paidAmount,
  }) : paidCtrl = TextEditingController(text: paidAmount.toStringAsFixed(2));

  void dispose() => paidCtrl.dispose();
}

/// Интерактивный 4-шаговый мастер сверки по скану чека (100% Web-safe, строго `Uint8List`).
class ReceiptReconcileSheet extends ConsumerStatefulWidget {
  final int? accountId;
  final String? accountNumber;
  final String? fio;
  final String? address;
  final int? initialItemId;
  final ReceiptReconcileItemModel? initialItem;
  final ScrollController? scrollController;

  /// Опциональный override выбора файлов для автотестов без нативного FilePicker.
  final Future<List<PickedReceiptFile>?> Function()? filePickerOverride;

  const ReceiptReconcileSheet({
    super.key,
    this.accountId,
    this.accountNumber,
    this.fio,
    this.address,
    this.initialItemId,
    this.initialItem,
    this.scrollController,
    this.filePickerOverride,
  });

  @override
  ConsumerState<ReceiptReconcileSheet> createState() =>
      _ReceiptReconcileSheetState();
}

class _ReceiptReconcileSheetState extends ConsumerState<ReceiptReconcileSheet> {
  static const int _maxFilesPerScanRequest = 50;

  final List<ReceiptReconcileItemModel> _items = [];
  int _selectedIndex = 0;

  bool _loading = false;
  bool _uploading = false;
  bool _previewing = false;
  bool _applying = false;
  bool _undoing = false;
  double? _uploadProgress;
  String? _uploadChunkStatus;
  String? _error;
  String? _dropNotice;
  String? _conflictMessage;
  bool _showUploadCard = true;

  // Контроллеры Шага 1 и Шага 2
  final _noteCtrl = TextEditingController();
  final _accountIdCtrl = TextEditingController();
  final _noticeCtrl = TextEditingController();
  final _paymentDateCtrl = TextEditingController();
  final _periodFromCtrl = TextEditingController();
  final _periodToCtrl = TextEditingController();
  final _totalPaidCtrl = TextEditingController();
  final List<_EditableServiceRow> _serviceRows = [];
  ReceiptRoundingMode _roundingMode = ReceiptRoundingMode.advance;

  StreamSubscription<List<RealtimeDomainEvent>>? _wsSub;
  int _itemRequest = 0;
  String? _editorBaseline;
  ReceiptReconcileItemModel? _pendingRemote;
  bool _unavailable = false;
  bool _refreshing = false;
  bool _refreshAfterWrite = false;

  String _editorState() => jsonEncode([
    _accountIdCtrl.text, _noticeCtrl.text, _paymentDateCtrl.text,
    _periodFromCtrl.text, _periodToCtrl.text, _totalPaidCtrl.text,
    _roundingMode.apiValue, for (final row in _serviceRows) [row.service, row.paidCtrl.text],
  ]);

  bool get _canWrite => !_unavailable && !_refreshing && _pendingRemote == null;

  ReceiptReconcileItemModel? get _currentItem {
    if (_items.isEmpty) return null;
    final idx = _selectedIndex.clamp(0, _items.length - 1);
    return _items[idx];
  }

  bool get _isBusy => _refreshing || _loading || _uploading || _previewing || _applying || _undoing;

  @override
  void initState() {
    super.initState();
    if (widget.accountId != null) {
      _accountIdCtrl.text = widget.accountId.toString();
    }
    if (widget.initialItem != null) {
      _items.add(widget.initialItem!);
      _showUploadCard = false;
      _hydrateEditorsFromItem(widget.initialItem!);
    } else if (widget.initialItemId != null) {
      _showUploadCard = false;
      _loadItemById(widget.initialItemId!);
    }
    _attachRealtime();
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _noteCtrl.dispose();
    _accountIdCtrl.dispose();
    _noticeCtrl.dispose();
    _paymentDateCtrl.dispose();
    _periodFromCtrl.dispose();
    _periodToCtrl.dispose();
    _totalPaidCtrl.dispose();
    for (final row in _serviceRows) {
      row.dispose();
    }
    super.dispose();
  }

  void _attachRealtime() {
    final bus = ref.read(realtimeEventBusProvider);
    _wsSub = bus.onEntitiesCoalesced(const {'receipt_reconcile'}, readsFromServer: true).listen((events) {
      if (!mounted) return;
      final current = _currentItem;
      final id = current?.id ?? widget.initialItemId;
      if (id == null) return;
      final matching = events.where((event) => event.affectsId(id) ||
          event.entityData?['id']?.toString() == id.toString());
      if (matching.isEmpty) return;
      if (matching.any((event) => event.entityType == 'receipt_reconcile' &&
          event.action == RealtimeAction.delete && event.affectsId(id))) {
        _markRemoved();
      } else if (_previewing || _applying || _undoing || _uploading) {
        _refreshAfterWrite = true;
      } else {
        _loadItemById(id, silent: true);
      }
    });
  }

  void _markRemoved() {
    ++_itemRequest;
    setState(() {
      _pendingRemote = null;
      _unavailable = true;
      _loading = false;
      _refreshing = false;
      _error = 'Чек удалён на другом устройстве. Сохранение недоступно.';
    });
  }

  void _afterWrite() {
    if (!mounted || !_refreshAfterWrite || _unavailable) return;
    _refreshAfterWrite = false;
    _reloadCurrentItem(silent: true);
  }

  void _clearServiceRows() {
    for (final row in _serviceRows) {
      row.dispose();
    }
    _serviceRows.clear();
  }

  void _hydrateEditorsFromItem(ReceiptReconcileItemModel item) {
    _accountIdCtrl.text = item.accountId?.toString() ??
        (widget.accountId?.toString() ?? '');
    _noticeCtrl.text = item.effectiveNoticeNumber ?? '';
    _paymentDateCtrl.text = item.effectivePaymentDate ?? '';
    _periodFromCtrl.text = item.effectivePeriodFrom ?? '';
    _periodToCtrl.text = item.effectivePeriodTo ?? '';
    final total = item.effectiveTotalPaid;
    _totalPaidCtrl.text = total != null ? total.toStringAsFixed(2) : '';
    _roundingMode = item.roundingMode;

    _clearServiceRows();
    for (final line in item.effectiveServices) {
      _serviceRows.add(
        _EditableServiceRow(
          service: line.service,
          label: line.label,
          rate: line.rate,
          monthlyCharge: line.monthlyCharge,
          paidAmount: line.paidAmount,
        ),
      );
    }
    _editorBaseline = _editorState();
    _pendingRemote = null;
    _unavailable = false;
  }

  Future<void> _loadItemById(int itemId, {bool silent = false}) async {
    final request = ++_itemRequest;
    if (silent) setState(() => _refreshing = true);
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final service = ref.read(receiptReconcileServiceProvider);
      final fetched = await service.getItem(itemId);
      if (!mounted || request != _itemRequest) return;
      setState(() {
        _refreshing = false;
        _loading = false;
        final previous = _currentItem;
        if (silent && previous?.id == itemId && _editorBaseline != null &&
            _editorBaseline != _editorState()) {
          if (previous!.updatedAt == null || previous.updatedAt != fetched.updatedAt ||
              previous.status != fetched.status) {
            _pendingRemote = fetched;
            _conflictMessage = 'Чек изменён на другом устройстве. Черновик сохранён. '
                'Загрузите новую версию или пересчитайте ваш ввод.';
          }
          return;
        }
        if (!silent) _conflictMessage = null;
        if (_items.isEmpty) {
          _items.add(fetched);
          _selectedIndex = 0;
        } else {
          final idx = _items.indexWhere((e) => e.id == fetched.id);
          if (idx >= 0) {
            _items[idx] = fetched;
          } else {
            _items.add(fetched);
            _selectedIndex = _items.length - 1;
          }
        }
        _loading = false;
        _hydrateEditorsFromItem(_currentItem!);
      });
    } catch (e) {
      if (!mounted || request != _itemRequest) return;
      if (e is DioException && e.response?.statusCode == 404) {
        _markRemoved();
        return;
      }
      setState(() {
        _refreshing = false;
        _loading = false;
        _error = ReceiptReconcileService.extractErrorMessage(e);
      });
    }
  }

  Future<void> _reloadCurrentItem({bool silent = false}) async {
    final item = _currentItem;
    if (item == null) return;
    await _loadItemById(item.id, silent: silent);
  }

  /// Строит `edited_payload` из текущих полей формы оператора.
  Map<String, dynamic> _buildEditedPayload() {
    final map = <String, dynamic>{};
    final accId = int.tryParse(_accountIdCtrl.text.trim());
    if (accId != null && accId > 0) {
      map['account_id'] = accId;
    }
    final notice = _noticeCtrl.text.trim();
    if (notice.isNotEmpty) map['notice_number'] = notice;
    final payDate = _paymentDateCtrl.text.trim();
    if (payDate.isNotEmpty) map['payment_date'] = payDate;
    final pFrom = _periodFromCtrl.text.trim();
    if (pFrom.isNotEmpty) map['period_from'] = pFrom;
    final pTo = _periodToCtrl.text.trim();
    if (pTo.isNotEmpty) map['period_to'] = pTo;

    if (_serviceRows.isNotEmpty) {
      final svcs = <Map<String, dynamic>>[];
      double svcSum = 0.0;
      for (final row in _serviceRows) {
        final parsed = double.tryParse(
              row.paidCtrl.text.trim().replaceAll(' ', '').replaceAll(',', '.'),
            ) ??
            0.0;
        svcSum += parsed;
        svcs.add({
          'service': row.service,
          'label': row.label,
          if (row.rate != null) 'rate': row.rate,
          if (row.monthlyCharge != null) 'monthly_charge': row.monthlyCharge,
          'paid_amount': parsed,
        });
      }
      map['services'] = svcs;
      final explicitTotal = double.tryParse(
        _totalPaidCtrl.text.trim().replaceAll(' ', '').replaceAll(',', '.'),
      );
      map['total_paid'] = explicitTotal ?? double.parse(svcSum.toStringAsFixed(2));
    } else {
      final explicitTotal = double.tryParse(
        _totalPaidCtrl.text.trim().replaceAll(' ', '').replaceAll(',', '.'),
      );
      if (explicitTotal != null) {
        map['total_paid'] = explicitTotal;
      }
    }
    return map;
  }

  Future<List<PickedReceiptFile>?> _pickFiles() async {
    if (widget.filePickerOverride != null) {
      return widget.filePickerOverride!();
    }
    final res = await FilePicker.pickFiles(
      allowMultiple: true,
      withData: true,
      type: FileType.custom,
      allowedExtensions: kReceiptReconcileAllowedExtensions,
    );
    if (!mounted || res == null || res.files.isEmpty) return null;
    final picked = <PickedReceiptFile>[];
    for (final f in res.files) {
      final bytes = f.bytes;
      if (bytes == null || bytes.isEmpty) {
        setState(() {
          _error =
              'Не удалось прочитать байты файла «${f.name}». Попробуйте выбрать файл заново.';
        });
        return null;
      }
      picked.add(PickedReceiptFile(bytes: bytes, filename: f.name));
    }
    return picked;
  }

  Future<void> _onPickAndScan() async {
    if (_isBusy) return;
    setState(() {
      _error = null;
      _dropNotice = null;
      _conflictMessage = null;
    });

    final picked = await _pickFiles();
    if (picked == null || picked.isEmpty || !mounted) return;

    // Клиентская проверка лимита 25 МБ на каждый файл до отправки
    for (final f in picked) {
      if (f.bytes.length > kReceiptReconcileMaxFileBytes) {
        final mb = (f.bytes.length / (1024 * 1024)).toStringAsFixed(1);
        setState(() {
          _error =
              'Файл «${f.filename}» ($mb МБ) превышает максимальный лимит 25 МБ.';
        });
        return;
      }
    }

    await _scanPickedFiles(picked);
  }

  Future<void> _onFilesDropped(DroppedReceiptExtractionResult result) async {
    if (_isBusy || !mounted) return;
    final notice = result.buildNoticeMessage();
    if (result.files.isEmpty) {
      setState(() {
        _dropNotice = null;
        _error = notice ??
            'Не найдено подходящих файлов чеков (JPG, PNG, WEBP, PDF до 25 МБ).';
      });
      return;
    }
    setState(() {
      _error = null;
      _conflictMessage = null;
      _dropNotice = notice;
    });
    await _scanPickedFiles(result.files);
  }

  Future<void> _scanPickedFiles(List<PickedReceiptFile> picked) async {
    if (picked.isEmpty || !mounted) return;

    final totalChunks =
        (picked.length + _maxFilesPerScanRequest - 1) ~/ _maxFilesPerScanRequest;
    setState(() {
      _uploading = true;
      _uploadProgress = 0.0;
      _uploadChunkStatus = totalChunks > 1
          ? 'Загрузка пачки 1 из $totalChunks (${picked.length} файлов)...'
          : null;
      _error = null;
    });

    final scannedItems = <ReceiptReconcileItemModel>[];
    try {
      final service = ref.read(receiptReconcileServiceProvider);
      final note = _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim();
      for (var chunkIdx = 0; chunkIdx < totalChunks; chunkIdx++) {
        final start = chunkIdx * _maxFilesPerScanRequest;
        final end = (start + _maxFilesPerScanRequest > picked.length)
            ? picked.length
            : start + _maxFilesPerScanRequest;
        final slice = picked.sublist(start, end);

        if (mounted && totalChunks > 1) {
          setState(() {
            _uploadProgress = 0.0;
            _uploadChunkStatus =
                'Загрузка пачки ${chunkIdx + 1} из $totalChunks (${slice.length} файлов)...';
          });
        }

        final resp = await service.scanReceipts(
          files: [
            for (final f in slice) (bytes: f.bytes, filename: f.filename),
          ],
          accountId: widget.accountId,
          note: note,
          onSendProgress: (sent, total) {
            if (!mounted || total <= 0) return;
            setState(() => _uploadProgress = sent / total);
          },
        );
        scannedItems.addAll(resp.items);
      }

      if (!mounted) return;
      setState(() {
        _uploading = false;
        _uploadProgress = null;
        _uploadChunkStatus = null;
        _items
          ..clear()
          ..addAll(scannedItems);
        _selectedIndex = 0;
        _showUploadCard = false;
        if (_currentItem != null) {
          _hydrateEditorsFromItem(_currentItem!);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _uploadProgress = null;
        _uploadChunkStatus = null;
        if (scannedItems.isNotEmpty) {
          _items
            ..clear()
            ..addAll(scannedItems);
          _selectedIndex = 0;
          _showUploadCard = false;
          if (_currentItem != null) {
            _hydrateEditorsFromItem(_currentItem!);
          }
        }
        _error = ReceiptReconcileService.extractErrorMessage(e);
      });
    }
  }

  Future<void> _recalculatePreview({ReceiptRoundingMode? overrideMode}) async {
    final item = _currentItem;
    if (item == null || _isBusy || !_canWrite) return;

    final nextMode = overrideMode ?? _roundingMode;
    setState(() {
      _roundingMode = nextMode;
      _previewing = true;
      _error = null;
      _conflictMessage = null;
    });

    try {
      final service = ref.read(receiptReconcileServiceProvider);
      final resp = await service.previewItem(
        item.id,
        editedPayload: _buildEditedPayload(),
        roundingMode: nextMode.apiValue,
      );
      if (!mounted) return;
      setState(() {
        _items[_selectedIndex] = resp.item;
        _previewing = false;
        _hydrateEditorsFromItem(resp.item);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _previewing = false;
        _error = ReceiptReconcileService.extractErrorMessage(e);
      });
    } finally {
      _afterWrite();
    }
  }

  Future<void> _applyCurrentItem() async {
    final item = _currentItem;
    if (item == null || _isBusy || !_canWrite || !item.canApply) return;

    setState(() {
      _applying = true;
      _error = null;
      _conflictMessage = null;
    });

    try {
      final service = ref.read(receiptReconcileServiceProvider);
      final resp = await service.applyItem(
        item.id,
        editedPayload: _buildEditedPayload(),
        roundingMode: _roundingMode.apiValue,
        ifUnmodifiedSince: item.updatedAt,
      );
      if (!mounted) return;
      setState(() {
        _items[_selectedIndex] = resp.item;
        _applying = false;
        _hydrateEditorsFromItem(resp.item);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Сверка #${resp.item.id} применена (затронуто ПД: ${resp.affectedDocIds.length}).',
          ),
          backgroundColor: AppTheme.green(context),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      if (ReceiptReconcileService.isConflictError(e)) {
        final msg = ReceiptReconcileService.extractErrorMessage(e);
        setState(() {
          _applying = false;
          _conflictMessage =
              'Конфликт версий (409): $msg. Карточка обновлена с сервера — проверьте состояние перед повтором.';
        });
        await _reloadCurrentItem(silent: true);
      } else {
        setState(() {
          _applying = false;
          _error = ReceiptReconcileService.extractErrorMessage(e);
        });
      }
    } finally {
      _afterWrite();
    }
  }

  Future<void> _confirmAndUndoCurrentItem() async {
    final item = _currentItem;
    if (item == null || _isBusy || !_canWrite || !item.canUndo) return;

    final reason = await confirmReceiptUndo(
      context,
      confirmKey: const Key('receipt_reconcile_undo_confirm_btn'),
      description: 'Сверка №${item.id} (${item.fileOriginalName})',
    );
    if (reason == null || !mounted || !_canWrite || !identical(item, _currentItem)) return;

    setState(() {
      _undoing = true;
      _error = null;
      _conflictMessage = null;
    });

    try {
      final service = ref.read(receiptReconcileServiceProvider);
      final resp = await service.undoItem(
        item.id,
        reason: reason,
        ifUnmodifiedSince: item.updatedAt,
      );
      if (!mounted) return;
      setState(() {
        _items[_selectedIndex] = resp.item;
        _undoing = false;
        _hydrateEditorsFromItem(resp.item);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Сверка #${resp.item.id} откачена (восстановлено ПД: ${resp.restoredDocIds.length}).',
          ),
          backgroundColor: AppTheme.orange(context),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      if (ReceiptReconcileService.isConflictError(e)) {
        final msg = ReceiptReconcileService.extractErrorMessage(e);
        setState(() {
          _undoing = false;
          _conflictMessage =
              'Откат заблокирован (409 Conflict): $msg';
        });
        await _reloadCurrentItem(silent: true);
      } else {
        setState(() {
          _undoing = false;
          _error = ReceiptReconcileService.extractErrorMessage(e);
        });
      }
    } finally {
      _afterWrite();
    }
  }

  void _openOriginalScan(ReceiptReconcileItemModel item) {
    final service = ref.read(receiptReconcileServiceProvider);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PrivateDocumentViewerScreen(
          title: 'Скан чека #${item.id}',
          filename: item.fileOriginalName,
          mimeType: item.fileMimeType,
          loadBytes: () async {
            final dl = await service.downloadItemFile(
              item.id,
              inline: true,
              fallbackFilename: item.fileOriginalName,
              fallbackMimeType: item.fileMimeType,
            );
            return dl.bytes;
          },
        ),
      ),
    );
  }

  void _addServiceRowDialog() {
    const options = [
      'maintenance',
      'odn_electricity',
      'heating',
      'hot_water',
      'cold_water',
      'wastewater',
      'electricity',
      'gas',
      'garbage',
      'capital_repair',
      'intercom',
    ];
    final existingCodes = _serviceRows.map((e) => e.service).toSet();
    final available =
        options.where((code) => !existingCodes.contains(code)).toList();
    if (available.isEmpty) return;

    showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text(
                'Добавить услугу из чека',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            for (final code in available)
              ListTile(
                title: Text(receiptServiceLabelRu(code)),
                subtitle: Text(code),
                onTap: () => Navigator.of(ctx).pop(code),
              ),
          ],
        ),
      ),
    ).then((selected) {
      if (selected == null || !mounted) return;
      setState(() {
        _serviceRows.add(
          _EditableServiceRow(
            service: selected,
            label: receiptServiceLabelRu(selected),
            paidAmount: 0.0,
          ),
        );
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(permissionStateProvider);
    final canRead = perms.hasPermission(PermissionKey.receiptReconcileRead);
    final canScan = perms.hasPermission(PermissionKey.receiptReconcileScan);
    final canApply = perms.hasPermission(PermissionKey.receiptReconcileApply);
    final canUndo = perms.hasPermission(PermissionKey.receiptReconcileUndo);

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final isNarrow = media.size.width < 380;
    final isStep1Only = _currentItem == null;
    final bgColor =
        isDark ? AppTheme.secondaryDarkBackground : AppTheme.lightBackground;

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          _buildHeader(context, cs, canScan: canScan),
          const Divider(height: 1),
          Expanded(
            child: (!canRead && !canScan)
                ? IosEmptyState(
                    icon: Icons.lock_outline_rounded,
                    iconColor: AppTheme.orange(context),
                    title: 'Нет доступа к сверке по чекам',
                    subtitle:
                        'Требуется право «receipt_reconcile.read» или «receipt_reconcile.scan».',
                  )
                : _loading
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        controller: widget.scrollController,
                        padding: isStep1Only && isNarrow
                            ? EdgeInsets.fromLTRB(
                                10,
                                10,
                                10,
                                24 + media.padding.bottom,
                              )
                            : EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                28 + media.padding.bottom,
                              ),
                        children: [
                          if (_conflictMessage != null)
                            _buildConflictBanner(context),
                          if (_error != null) _buildErrorBanner(context),
                          if (_dropNotice != null)
                            _buildDropNoticeBanner(context),
                          if (_items.length > 1) _buildBatchItemSwitcher(context),
                          if (_showUploadCard || _currentItem == null)
                            _buildStep1UploadCard(context, canScan: canScan),
                          if (_currentItem != null) ...[
                            _buildStep2ScanAndFieldsCard(
                              context,
                              _currentItem!,
                              canScan: canScan,
                            ),
                            const SizedBox(height: 12),
                            _buildStep3DiffCard(
                              context,
                              _currentItem!,
                              canScan: canScan,
                            ),
                            const SizedBox(height: 12),
                            _buildStep4ActionsCard(
                              context,
                              _currentItem!,
                              canApply: canApply,
                              canUndo: canUndo,
                            ),
                          ],
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    ColorScheme cs, {
    required bool canScan,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isNarrow = MediaQuery.sizeOf(context).width < 380;
    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;

    final subtitleParts = <String>[];
    if (widget.accountNumber != null && widget.accountNumber!.isNotEmpty) {
      subtitleParts.add('ЛС ${widget.accountNumber}');
    } else if (_currentItem?.effectiveAccountNumber != null) {
      subtitleParts.add('ЛС ${_currentItem!.effectiveAccountNumber}');
    }
    if (widget.fio != null && widget.fio!.isNotEmpty) {
      subtitleParts.add(widget.fio!);
    } else if (_currentItem?.effectivePayerName != null) {
      subtitleParts.add(_currentItem!.effectivePayerName!);
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(isNarrow ? 12 : 16, 10, isNarrow ? 6 : 10, 10),
      child: Column(
        children: [
          Container(
            width: 38,
            height: 4,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: cs.onSurface.withAlpha(isDark ? 90 : 75),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Row(
            children: [
              IosSquircleIcon(
                icon: Icons.document_scanner_rounded,
                color: AppTheme.accent(context),
                size: 38,
              ),
              SizedBox(width: isNarrow ? 10 : 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Сверка по чеку (QR + OCR)',
                      softWrap: true,
                      style: baseBody.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        color: titleInk,
                      ),
                    ),
                    if (subtitleParts.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitleParts.join(' · '),
                        softWrap: true,
                        style: baseBodySmall.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          height: 1.25,
                          color: labelInk,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (_currentItem != null && canScan && !_showUploadCard)
                IconButton(
                  tooltip: 'Загрузить ещё чеки',
                  color: labelInk,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  onPressed: _isBusy
                      ? null
                      : () => setState(() => _showUploadCard = true),
                ),
              IconButton(
                tooltip: 'Закрыть',
                color: labelInk,
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.of(context).pop(_currentItem),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildConflictBanner(BuildContext context) {
    final red = AppTheme.orange(context);
    return Container(
      key: const Key('receipt_reconcile_conflict_banner'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: red.withAlpha(28),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: red.withAlpha(130)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sync_problem_rounded, color: red, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _conflictMessage!,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_pendingRemote != null && _pendingRemote!.canApply)
            TextButton(
              onPressed: _isBusy ? null : () {
                setState(() {
                  _items[_selectedIndex] = _pendingRemote!;
                  _pendingRemote = null;
                  _conflictMessage = null;
                });
                _recalculatePreview();
              },
              child: const Text('Пересчитать мой ввод'),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              onPressed: _isBusy ? null : () => _reloadCurrentItem(),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Обновить актуальное состояние'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(BuildContext context) {
    final red = AppTheme.red(context);
    return Container(
      key: const Key('receipt_reconcile_error_banner'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: red.withAlpha(24),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: red.withAlpha(120)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: red, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _error!,
              style: TextStyle(
                fontSize: 13,
                color: red,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDropNoticeBanner(BuildContext context) {
    final orange = AppTheme.orange(context);
    return Container(
      key: const Key('receipt_reconcile_drop_notice'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: orange.withAlpha(24),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: orange.withAlpha(110)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: orange, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _dropNotice!,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 16),
            onPressed: () => setState(() => _dropNotice = null),
          ),
        ],
      ),
    );
  }

  Widget _buildBatchItemSwitcher(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        height: 40,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _items.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (ctx, i) {
            final item = _items[i];
            final selected = i == _selectedIndex;
            final color = item.status.color(ctx);
            return ChoiceChip(
              selected: selected,
              avatar: Icon(item.status.icon, size: 16, color: color),
              label: Text(
                '#${item.id} · ${item.status.shortLabel}',
                style: const TextStyle(fontSize: 12.5),
              ),
              onSelected: _isBusy
                  ? null
                  : (_) {
                      setState(() {
                        ++_itemRequest;
                        _selectedIndex = i;
                        _conflictMessage = null;
                        _error = null;
                        _hydrateEditorsFromItem(item);
                      });
                    },
            );
          },
        ),
      ),
    );
  }

  Widget _buildCard(BuildContext context, {required Widget child, Key? key}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      key: key,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.tertiaryDarkBackground : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).colorScheme.onSurface.withAlpha(22),
        ),
      ),
      child: child,
    );
  }

  Widget _buildStepHeader(
    BuildContext context, {
    required String step,
    required String title,
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final stepBadgeBg =
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE);
    final stepBadgeInk =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);
    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final stepBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: stepBadgeBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        step,
        style: baseLabel.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: stepBadgeInk,
        ),
      ),
    );
    final stepTitle = Text(
      title,
      softWrap: true,
      style: baseBody.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        height: 1.25,
        color: titleInk,
      ),
    );

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final textScale = MediaQuery.textScalerOf(ctx).scale(1.0);
        final stacked =
            trailing != null && constraints.maxWidth < 460 * textScale;
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  stepBadge,
                  trailing,
                ],
              ),
              const SizedBox(height: 8),
              stepTitle,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            stepBadge,
            const SizedBox(width: 8),
            Expanded(child: stepTitle),
            if (trailing != null) ...[
              const SizedBox(width: 10),
              trailing,
            ],
          ],
        );
      },
    );
  }

  // ── Шаг 1: Загрузка сканов ───────────────────────────────────────────────

  Widget _buildStep1UploadCard(
    BuildContext context, {
    required bool canScan,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isNarrow = MediaQuery.sizeOf(context).width < 380;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final hintInk =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    final badgeBg =
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE);
    final badgeInk =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);
    final fieldFill =
        isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final focusBorder =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final dropZoneTheme = theme.copyWith(
      colorScheme: cs.copyWith(
        onSurface: isDark ? Colors.white : Colors.black,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryBtnBg,
          foregroundColor: Colors.white,
          minimumSize: Size(isNarrow ? double.infinity : 0, 46),
          padding: EdgeInsets.symmetric(
            horizontal: isNarrow ? 10 : 18,
            vertical: isNarrow ? 11 : 12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: baseLabel.copyWith(
            fontSize: isNarrow ? 13.0 : 14.5,
            fontWeight: FontWeight.w700,
            height: 1.25,
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        key: const Key('receipt_reconcile_step1_card'),
        padding: EdgeInsets.all(isNarrow ? 10 : 14),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.tertiaryDarkBackground : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: cs.onSurface.withAlpha(isDark ? 36 : 26),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Шаг 1',
                    style: baseLabel.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: badgeInk,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Загрузка фото или PDF чеков',
                    softWrap: true,
                    style: baseBody.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      color: titleInk,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Поддерживаются JPG, PNG, WEBP и PDF (до 25 МБ на файл). '
              'Движок извлечёт ГОСТ-QR ST00012, распознает таблицу услуг, восстановит обрезанные цифры и отделит рукописные заметки.',
              softWrap: true,
              style: baseBodySmall.copyWith(
                fontSize: 13,
                height: 1.4,
                color: labelInk,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Комментарий к загрузке (необязательно)',
              softWrap: true,
              style: baseBodySmall.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.25,
                color: labelInk,
              ),
            ),
            const SizedBox(height: 5),
            TextField(
              controller: _noteCtrl,
              enabled: canScan && !_uploading,
              style: baseBody.copyWith(
                fontSize: 14,
                height: 1.35,
                color: titleInk,
              ),
              decoration: InputDecoration(
                hintText: 'Например: чеки за ноябрь от жильца кв. 120',
                hintMaxLines: 2,
                hintStyle: baseBody.copyWith(
                  fontSize: 13.5,
                  height: 1.3,
                  color: hintInk,
                ),
                isDense: true,
                filled: true,
                fillColor: fieldFill,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: isNarrow ? 10 : 12,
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
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: focusBorder, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_uploading) ...[
              LinearProgressIndicator(value: _uploadProgress),
              const SizedBox(height: 8),
              Text(
                _uploadChunkStatus != null
                    ? _uploadChunkStatus!
                    : (_uploadProgress != null && _uploadProgress! < 1.0
                        ? 'Загрузка сканов: ${(_uploadProgress! * 100).round()}%...'
                        : 'Распознавание QR + OCR и построение Diff-превью...'),
                softWrap: true,
                style: baseBodySmall.copyWith(
                  fontSize: 12.5,
                  color: badgeInk,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ] else
              Theme(
                data: dropZoneTheme,
                child: DefaultTextStyle.merge(
                  style: const TextStyle(height: 1.35),
                  child: ReceiptFileDropZone(
                    compact: true,
                    enabled: canScan && !_isBusy,
                    isBusy: _isBusy,
                    buttonKey: const Key('receipt_reconcile_upload_btn'),
                    title: canScan
                        ? 'Перетащите чеки или папку сюда мышкой'
                        : 'Нет права «receipt_reconcile.scan»',
                    buttonLabel: canScan
                        ? 'Выбрать скан(ы) чеков и распознать'
                        : 'Нет права «receipt_reconcile.scan»',
                    onTapPick: _onPickAndScan,
                    onFilesDropped: _onFilesDropped,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ── Шаг 2: Просмотр скана, рукописные заметки, валидатор и поля ──────────

  Widget _buildStep2ScanAndFieldsCard(
    BuildContext context,
    ReceiptReconcileItemModel item, {
    required bool canScan,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final editable =
        canScan && item.status != ReceiptReconcileStatus.applied && !_isBusy;
    final confidencePct =
        item.confidence != null ? '${(item.confidence! * 100).round()}%' : '—';
    final sizeKb = (item.fileSizeBytes / 1024).toStringAsFixed(0);
    final corrections = item.mathValidation?.corrections ?? const [];
    final allWarnings = item.allWarnings;

    final (statusBg, statusBorder, statusInk) = switch (item.status) {
      ReceiptReconcileStatus.scanned => isDark
          ? (
              const Color(0xFF3B280D),
              const Color(0xFFB45309),
              const Color(0xFFFCD34D),
            )
          : (
              const Color(0xFFFFF3E0),
              const Color(0xFFD97706),
              const Color(0xFF9A3412),
            ),
      ReceiptReconcileStatus.previewed => isDark
          ? (
              const Color(0xFF1E3A5F),
              const Color(0xFF3B82F6),
              const Color(0xFF93C5FD),
            )
          : (
              const Color(0xFFDBEAFE),
              const Color(0xFF60A5FA),
              const Color(0xFF0052B4),
            ),
      ReceiptReconcileStatus.applied => isDark
          ? (
              const Color(0xFF123124),
              const Color(0xFF22C55E),
              const Color(0xFF86EFAC),
            )
          : (
              const Color(0xFFDCFCE7),
              const Color(0xFF4ADE80),
              const Color(0xFF14532D),
            ),
      ReceiptReconcileStatus.undone => isDark
          ? (
              const Color(0xFF23224A),
              const Color(0xFF6366F1),
              const Color(0xFFA5B4FC),
            )
          : (
              const Color(0xFFE0E7FF),
              const Color(0xFF818CF8),
              const Color(0xFF3730A3),
            ),
      ReceiptReconcileStatus.duplicate => isDark
          ? (
              const Color(0xFF331B45),
              const Color(0xFFA855F7),
              const Color(0xFFD8B4FE),
            )
          : (
              const Color(0xFFF3E8FF),
              const Color(0xFFC084FC),
              const Color(0xFF6B21A8),
            ),
      ReceiptReconcileStatus.error => isDark
          ? (
              const Color(0xFF3F181B),
              const Color(0xFFEF4444),
              const Color(0xFFFCA5A5),
            )
          : (
              const Color(0xFFFEE2E2),
              const Color(0xFFF87171),
              const Color(0xFF991B1B),
            ),
    };
    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final statusBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: statusBg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: statusBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(item.status.icon, size: 14, color: statusInk),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              item.status.label,
              softWrap: true,
              style: baseLabel.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                height: 1.2,
                color: statusInk,
              ),
            ),
          ),
        ],
      ),
    );

    return _buildCard(
      context,
      key: const Key('receipt_reconcile_step2_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStepHeader(
            context,
            step: 'Шаг 2',
            title: 'Распознанные данные чека #${item.id}',
            trailing: statusBadge,
          ),
          const SizedBox(height: 10),

          // Строка файла + движок OCR + уверенность + кнопка просмотра оригинала
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Chip(
                avatar: const Icon(Icons.insert_drive_file_outlined, size: 16),
                label: Text(
                  '${item.fileOriginalName} ($sizeKb КБ)',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              Chip(
                avatar: const Icon(Icons.psychology_alt_outlined, size: 16),
                label: Text(
                  'OCR: ${item.ocrEngine ?? "—"} · $confidencePct',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              if (item.scenario != null)
                Chip(
                  avatar: const Icon(Icons.route_rounded, size: 16),
                  label: Text(
                    item.scenario!.shortLabel,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              if (item.hasFile)
                OutlinedButton.icon(
                  key: const Key('receipt_reconcile_open_scan_btn'),
                  onPressed: () => _openOriginalScan(item),
                  icon: const Icon(Icons.visibility_rounded, size: 16),
                  label: const Text('Открыть скан'),
                ),
            ],
          ),

          // Отдельно выделенный предупреждающий блок «Рукописная заметка на чеке»
          if ((item.handwrittenNotes ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              key: const Key('receipt_reconcile_handwritten_box'),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.orange(context).withAlpha(26),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.orange(context).withAlpha(140),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.edit_note_rounded,
                        color: AppTheme.orange(context),
                        size: 20,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Рукописная заметка на чеке',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.orange(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '«${item.handwrittenNotes!.trim()}»',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Рукописная пометка изолирована и НЕ подменила печатную сумму чека. Сверьте с оригиналом скана перед применением.',
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurface.withAlpha(180),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Блок математических автокоррекций и предупреждений валидатора
          if (corrections.isNotEmpty || allWarnings.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              key: const Key('receipt_reconcile_warnings_box'),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withAlpha(110),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: cs.onSurface.withAlpha(30)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Проверки валидатора и предупреждения',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final corr in corrections)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.auto_fix_high_rounded,
                            size: 16,
                            color: AppTheme.accent(context),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Автокоррекция: ${corr.displaySummary}',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  for (final w in allWarnings)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            w.isError
                                ? Icons.error_rounded
                                : (w.isInfo
                                    ? Icons.info_outline_rounded
                                    : Icons.warning_amber_rounded),
                            size: 16,
                            color: w.isError
                                ? AppTheme.red(context)
                                : (w.isInfo
                                    ? AppTheme.accent(context)
                                    : AppTheme.orange(context)),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              w.message,
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),
          Builder(
            builder: (ctx) {
              final theme = Theme.of(ctx);
              final isDark = theme.brightness == Brightness.dark;
              final media = MediaQuery.of(ctx);
              final screenW = media.size.width;
              final textScale = media.textScaler.scale(1.0);
              final isNarrow = screenW < 380;
              final singleColumn = screenW < 500 * textScale;

              final titleInk =
                  isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
              final labelInk =
                  isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
              final hintInk =
                  isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
              final fieldFill =
                  isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
              final fieldBorder =
                  isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
              final focusBorder =
                  isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
              final actionInk =
                  isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);

              final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
              final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;

              final labelStyle = baseBodySmall.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.25,
                color: labelInk,
              );
              final inputStyle = baseBody.copyWith(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                height: 1.25,
                color: titleInk,
                fontFeatures: const [FontFeature.tabularFigures()],
              );
              final hintStyle = baseBody.copyWith(
                fontSize: 13.5,
                height: 1.25,
                color: hintInk,
              );

              InputDecoration fieldDecoration({String? hintText}) {
                return InputDecoration(
                  hintText: hintText,
                  hintStyle: hintStyle,
                  isDense: true,
                  filled: true,
                  fillColor: fieldFill,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: isNarrow ? 10 : 12,
                    vertical: isNarrow ? 10 : 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: fieldBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: fieldBorder),
                  ),
                  disabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: fieldBorder.withAlpha(110)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: focusBorder, width: 1.5),
                  ),
                );
              }

              Widget labeledTextField({
                required Key fieldKey,
                required TextEditingController controller,
                required String label,
                String? hintText,
                TextInputType? keyboardType,
              }) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, softWrap: true, style: labelStyle),
                    const SizedBox(height: 4),
                    TextField(
                      key: fieldKey,
                      controller: controller,
                      enabled: editable,
                      keyboardType: keyboardType,
                      style: inputStyle,
                      decoration: fieldDecoration(hintText: hintText),
                    ),
                  ],
                );
              }

              Widget dateField({
                required Key fieldKey,
                required TextEditingController isoController,
                required String label,
              }) {
                return _ReconcileDateField(
                  fieldKey: fieldKey,
                  isoController: isoController,
                  label: label,
                  enabled: editable,
                  isNarrow: isNarrow,
                  labelStyle: labelStyle,
                  inputStyle: inputStyle,
                  hintStyle: hintStyle,
                  labelInk: labelInk,
                  actionInk: actionInk,
                  fieldFill: fieldFill,
                  fieldBorder: fieldBorder,
                  focusBorder: focusBorder,
                );
              }

              Widget fieldPair(Widget left, Widget right) {
                if (singleColumn) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      left,
                      const SizedBox(height: 10),
                      right,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: left),
                    const SizedBox(width: 10),
                    Expanded(child: right),
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Поля для сверки (можно уточнить вручную)',
                    softWrap: true,
                    style: baseBody.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      color: titleInk,
                    ),
                  ),
                  const SizedBox(height: 10),
                  fieldPair(
                    labeledTextField(
                      fieldKey: const Key('receipt_reconcile_account_id_field'),
                      controller: _accountIdCtrl,
                      label: 'ID ЛС',
                      hintText: item.accountId == null ? 'Укажите ID ЛС' : null,
                      keyboardType: TextInputType.number,
                    ),
                    labeledTextField(
                      fieldKey: const Key('receipt_reconcile_notice_field'),
                      controller: _noticeCtrl,
                      label: 'Извещение №',
                    ),
                  ),
                  const SizedBox(height: 10),
                  fieldPair(
                    dateField(
                      fieldKey: const Key('receipt_reconcile_pay_date_field'),
                      isoController: _paymentDateCtrl,
                      label: 'Дата оплаты',
                    ),
                    labeledTextField(
                      fieldKey: const Key('receipt_reconcile_total_paid_field'),
                      controller: _totalPaidCtrl,
                      label: 'Итого оплачено (₽)',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  fieldPair(
                    dateField(
                      fieldKey: const Key('receipt_reconcile_period_from_field'),
                      isoController: _periodFromCtrl,
                      label: 'Период с',
                    ),
                    dateField(
                      fieldKey: const Key('receipt_reconcile_period_to_field'),
                      isoController: _periodToCtrl,
                      label: 'Период по',
                    ),
                  ),
                ],
              );
            },
          ),

          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Услуги на чеке',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
              if (editable)
                TextButton.icon(
                  onPressed: _addServiceRowDialog,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Добавить услугу'),
                ),
            ],
          ),
          if (_serviceRows.isEmpty)
            Text(
              'Строки услуг не распознаны — добавьте вручную или укажите общую сумму.',
              style: TextStyle(fontSize: 12, color: cs.onSurface.withAlpha(150)),
            )
          else
            for (var i = 0; i < _serviceRows.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _serviceRows[i].label,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (_serviceRows[i].rate != null ||
                              _serviceRows[i].monthlyCharge != null)
                            Text(
                              [
                                if (_serviceRows[i].rate != null)
                                  'тариф ${_serviceRows[i].rate!.toStringAsFixed(2)}',
                                if (_serviceRows[i].monthlyCharge != null)
                                  '${_serviceRows[i].monthlyCharge!.toStringAsFixed(2)} ₽/мес',
                              ].join(' · '),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: cs.onSurface.withAlpha(150),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        key: Key('receipt_reconcile_svc_${_serviceRows[i].service}'),
                        controller: _serviceRows[i].paidCtrl,
                        enabled: editable,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Оплата ₽',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('receipt_reconcile_recalc_btn'),
              onPressed: editable && _canWrite ? () => _recalculatePreview() : null,
              icon: _previewing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.calculate_outlined, size: 18),
              label: const Text('Пересчитать Diff'),
            ),
          ),
        ],
      ),
    );
  }

  // ── Шаг 3: Diff «Сейчас в базе → Станет после сверки» ────────────────────

  Widget _buildStep3DiffCard(
    BuildContext context,
    ReceiptReconcileItemModel item, {
    required bool canScan,
  }) {
    final diff = item.diffPreview;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final screenW = media.size.width;
    final isNarrow = screenW < 380;
    final editable =
        canScan && item.status != ReceiptReconcileStatus.applied && !_isBusy;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final mutedInk =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    final badgeBg =
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE);
    final badgeInk =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);
    final chipSelectedBg =
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE);
    final chipSelectedBorder =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
    final chipIdleBg =
        isDark ? const Color(0xFF1B2335) : const Color(0xFFF8FAFC);
    final chipIdleBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    Widget buildRoundingChip({
      required Key chipKey,
      required String text,
      required bool selected,
      required ValueChanged<bool>? onSelected,
    }) {
      final chipLabelStyle = baseLabel.copyWith(
        fontSize: 13,
        height: 1.3,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        color: editable
            ? (selected ? titleInk : labelInk)
            : mutedInk,
      );
      return ChoiceChip(
        key: chipKey,
        selected: selected,
        showCheckmark: false,
        padding: EdgeInsets.zero,
        labelPadding: EdgeInsets.zero,
        label: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isNarrow ? 10 : 12,
            vertical: 7,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (selected)
                Padding(
                  padding: const EdgeInsets.only(top: 2, right: 6),
                  child: Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: editable ? badgeInk : mutedInk,
                  ),
                ),
              Flexible(
                child: DefaultTextStyle(
                  style: chipLabelStyle,
                  softWrap: true,
                  child: Text(
                    text,
                    softWrap: true,
                    style: chipLabelStyle,
                  ),
                ),
              ),
            ],
          ),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        selectedColor: chipSelectedBg,
        backgroundColor: chipIdleBg,
        disabledColor: chipIdleBg.withAlpha(isDark ? 160 : 180),
        side: BorderSide(
          color: selected ? chipSelectedBorder : chipIdleBorder,
          width: selected ? 1.5 : 1.0,
        ),
        onSelected: onSelected,
      );
    }

    final stepBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: badgeBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'Шаг 3',
        style: baseLabel.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: badgeInk,
        ),
      ),
    );
    final stepTitle = Text(
      'Diff: Сейчас в базе → Станет после сверки',
      softWrap: true,
      style: baseBody.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        height: 1.25,
        color: titleInk,
      ),
    );

    final warnIconColor = item.isDuplicate
        ? (isDark ? const Color(0xFFD8B4FE) : const Color(0xFF7E22CE))
        : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309));
    final warnBg = item.isDuplicate
        ? (isDark ? const Color(0xFF2D1B3D) : const Color(0xFFFAF5FF))
        : (isDark ? const Color(0xFF332612) : const Color(0xFFFFFBEB));
    final warnBorder = item.isDuplicate
        ? (isDark ? const Color(0xFF9333EA) : const Color(0xFFA855F7))
        : (isDark ? const Color(0xFFB45309) : const Color(0xFFD97706));

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        key: const Key('receipt_reconcile_diff_card'),
        padding: EdgeInsets.all(isNarrow ? 10 : 14),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.tertiaryDarkBackground : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: cs.onSurface.withAlpha(isDark ? 36 : 26),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isNarrow) ...[
              stepBadge,
              const SizedBox(height: 6),
              stepTitle,
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  stepBadge,
                  const SizedBox(width: 8),
                  Expanded(child: stepTitle),
                ],
              ),
            const SizedBox(height: 10),
            if (diff == null)
              Text(
                'Diff-превью ещё не рассчитано. Проверьте привязку ЛС и нажмите «Пересчитать Diff».',
                softWrap: true,
                style: baseBody.copyWith(
                  fontSize: 13,
                  height: 1.35,
                  color: labelInk,
                ),
              )
            else ...[
              // Сводка периода и аванса Before → After
              _buildDiffSummaryRow(
                context,
                label: 'Закрытый период',
                before: diff.before.closedPeriodLabel ?? '—',
                after: diff.after.closedPeriodLabel ?? '—',
              ),
              const SizedBox(height: 6),
              _buildDiffSummaryRow(
                context,
                label: 'Итоговый остаток / долг',
                before: '${diff.before.debtEnd.toStringAsFixed(2)} ₽',
                after: '${diff.after.debtEnd.toStringAsFixed(2)} ₽',
              ),
              const SizedBox(height: 6),
              _buildDiffSummaryRow(
                context,
                label: 'Аванс на след. месяц',
                before: '${diff.before.advanceAmount.toStringAsFixed(2)} ₽',
                after: '${diff.after.advanceAmount.toStringAsFixed(2)} ₽',
              ),

              // Сравнение по услугам
              if (diff.before.services.isNotEmpty ||
                  diff.after.services.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'По услугам (Долг нач. / Оплачено / Остаток)',
                  softWrap: true,
                  style: baseBodySmall.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    color: titleInk,
                  ),
                ),
                const SizedBox(height: 6),
                for (final svcCode in {
                  ...diff.before.services.keys,
                  ...diff.after.services.keys,
                })
                  _buildServiceDiffTile(
                    context,
                    svcCode: svcCode,
                    before: diff.before.services[svcCode],
                    after: diff.after.services[svcCode],
                  ),
              ],

              // Пошаговый список plannedSteps
              if (diff.plannedSteps.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'План изменений (атомарная транзакция)',
                  softWrap: true,
                  style: baseBodySmall.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    color: titleInk,
                  ),
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < diff.plannedSteps.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          constraints: const BoxConstraints(
                            minWidth: 22,
                            minHeight: 22,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${i + 1}',
                            style: baseLabel.copyWith(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              height: 1.1,
                              color: badgeInk,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            diff.plannedSteps[i].description,
                            softWrap: true,
                            style: baseBody.copyWith(
                              fontSize: 13,
                              height: 1.35,
                              color: titleInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],

              // Пояснения на русском
              if (diff.explanations.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  'Пояснения',
                  softWrap: true,
                  style: baseBodySmall.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    color: titleInk,
                  ),
                ),
                const SizedBox(height: 4),
                for (final exp in diff.explanations)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '• $exp',
                      softWrap: true,
                      style: baseBody.copyWith(
                        fontSize: 13,
                        height: 1.35,
                        color: labelInk,
                      ),
                    ),
                  ),
              ],

              // Переключатель режима копеек округления (roundingMode)
              const SizedBox(height: 14),
              Text(
                'Режим копеек округления',
                softWrap: true,
                style: baseBodySmall.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                  color: titleInk,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  buildRoundingChip(
                    chipKey: const Key('receipt_reconcile_rounding_advance'),
                    text: ReceiptRoundingMode.advance.shortLabel,
                    selected: _roundingMode == ReceiptRoundingMode.advance,
                    onSelected: editable
                        ? (selected) {
                            if (selected &&
                                _roundingMode != ReceiptRoundingMode.advance) {
                              _recalculatePreview(
                                overrideMode: ReceiptRoundingMode.advance,
                              );
                            }
                          }
                        : null,
                  ),
                  buildRoundingChip(
                    chipKey: const Key('receipt_reconcile_rounding_writeoff'),
                    text: ReceiptRoundingMode.writeoff.label,
                    selected: _roundingMode == ReceiptRoundingMode.writeoff,
                    onSelected: editable
                        ? (selected) {
                            if (selected &&
                                _roundingMode != ReceiptRoundingMode.writeoff) {
                              _recalculatePreview(
                                overrideMode: ReceiptRoundingMode.writeoff,
                              );
                            }
                          }
                        : null,
                  ),
                ],
              ),

              // Блокировка для duplicate / canApply == false
              if (item.isDuplicate || !diff.canApply) ...[
                const SizedBox(height: 12),
                Container(
                  key: const Key('receipt_reconcile_duplicate_lock'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: warnBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: warnBorder),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          item.isDuplicate
                              ? Icons.content_copy_rounded
                              : Icons.block_rounded,
                          size: 18,
                          color: warnIconColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          item.isDuplicate
                              ? 'Дубль заблокирован: этот чек или идентичная корректная оплата уже учтены в базе.'
                              : 'Применение недоступно: нет готового плана изменений. Проверьте привязку ЛС и поля выше.',
                          softWrap: true,
                          style: baseBodySmall.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                            color: titleInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDiffSummaryRow(
    BuildContext context, {
    required String label,
    required String before,
    required String after,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final changed = before != after;

    final rowFill =
        isDark ? const Color(0xFF1B2335) : const Color(0xFFF8FAFC);
    final rowBorder =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final valueInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final arrowInk =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    final changedInk =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF146C2E);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final labelStyle = baseBody.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w500,
      height: 1.3,
      color: labelInk,
    );
    final beforeStyle = baseBody.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      height: 1.3,
      color: valueInk,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final afterStyle = baseBody.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      height: 1.3,
      color: changed ? changedInk : valueInk,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final compact = constraints.maxWidth < 380 * textScale;
        return Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: compact ? 9 : 8,
          ),
          decoration: BoxDecoration(
            color: rowFill,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: rowBorder),
          ),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, softWrap: true, style: labelStyle),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(before, softWrap: true, style: beforeStyle),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 14,
                              color: arrowInk,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                after,
                                softWrap: true,
                                style: afterStyle,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(label, softWrap: true, style: labelStyle),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: Text(
                        before,
                        textAlign: TextAlign.right,
                        softWrap: true,
                        style: beforeStyle,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: 15,
                        color: arrowInk,
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        after,
                        textAlign: TextAlign.right,
                        softWrap: true,
                        style: afterStyle,
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildServiceDiffTile(
    BuildContext context, {
    required String svcCode,
    ReceiptDiffServiceBalance? before,
    ReceiptDiffServiceBalance? after,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final rowFill =
        isDark ? const Color(0xFF1B2335) : const Color(0xFFF8FAFC);
    final rowBorder =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();

    final bStart = (before?.debtStart ?? 0.0).toStringAsFixed(2);
    final aStart = (after?.debtStart ?? 0.0).toStringAsFixed(2);
    final bPaid = (before?.paid ?? 0.0).toStringAsFixed(2);
    final aPaid = (after?.paid ?? 0.0).toStringAsFixed(2);
    final bEnd = (before?.debtEnd ?? 0.0).toStringAsFixed(2);
    final aEnd = (after?.debtEnd ?? 0.0).toStringAsFixed(2);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: rowFill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: rowBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            receiptServiceLabelRu(svcCode),
            softWrap: true,
            style: baseBody.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              height: 1.3,
              color: titleInk,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Долг нач.: $bStart → $aStart ₽ · Оплачено: $bPaid → $aPaid ₽ · Остаток: $bEnd → $aEnd ₽',
            softWrap: true,
            style: baseBody.copyWith(
              fontSize: 12.5,
              height: 1.35,
              color: labelInk,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  // ── Шаг 4: Применение и Откат (Apply / Undo) ────────────────────────────

  Widget _buildStep4ActionsCard(
    BuildContext context,
    ReceiptReconcileItemModel item, {
    required bool canApply,
    required bool canUndo,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isNarrow = MediaQuery.sizeOf(context).width < 380;
    final isApplied = item.status == ReceiptReconcileStatus.applied;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final mutedInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final badgeBg =
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE);
    final badgeInk =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);

    final warnBg =
        isDark ? const Color(0xFF332612) : const Color(0xFFFFFBEB);
    final warnBorder =
        isDark ? const Color(0xFFB45309) : const Color(0xFFD97706);
    final warnIcon =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    final warnInk =
        isDark ? const Color(0xFFFEF3C7) : const Color(0xFF7C2D12);

    final okBg =
        isDark ? const Color(0xFF123124) : const Color(0xFFECFDF5);
    final okBorder =
        isDark ? const Color(0xFF22C55E) : const Color(0xFF16A34A);
    final okIcon =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF146C2E);
    final okInk =
        isDark ? const Color(0xFFDCFCE7) : const Color(0xFF14532D);

    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
    final disabledBtnBg =
        isDark ? const Color(0xFF2D374B) : const Color(0xFFE2E8F0);
    final disabledBtnFg =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final undoRed =
        isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        key: const Key('receipt_reconcile_step4_card'),
        padding: EdgeInsets.all(isNarrow ? 10 : 14),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.tertiaryDarkBackground : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: cs.onSurface.withAlpha(isDark ? 36 : 26),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Шаг 4',
                    style: baseLabel.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: badgeInk,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isApplied ? 'Сверка применена' : 'Применение сверки',
                    softWrap: true,
                    style: baseBody.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      color: titleInk,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (isApplied) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: okBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: okBorder),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.check_circle_rounded,
                        color: okIcon,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Изменения применены атомарно'
                        '${item.appliedDocIds.isNotEmpty ? " (документов: ${item.appliedDocIds.length})" : ""}.',
                        softWrap: true,
                        style: baseBody.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                          color: okInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (canUndo)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const Key('receipt_reconcile_undo_btn'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: undoRed,
                      disabledForegroundColor: disabledBtnFg,
                      side: BorderSide(color: undoRed.withAlpha(180)),
                      minimumSize: const Size(double.infinity, 46),
                      padding: EdgeInsets.symmetric(
                        horizontal: isNarrow ? 12 : 16,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: baseLabel.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    onPressed:
                        _isBusy || !_canWrite ? null : _confirmAndUndoCurrentItem,
                    icon: _undoing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.undo_rounded, size: 18),
                    label: const Text(
                      'Откатить сверку (Undo)',
                      softWrap: true,
                    ),
                  ),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Откат недоступен: у вашей учётной записи нет прав на отмену сверки. Обратитесь к администратору.',
                      softWrap: true,
                      style: baseBodySmall.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                        color: labelInk,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Для администратора: право receipt_reconcile.undo',
                      softWrap: true,
                      style: baseBodySmall.copyWith(
                        fontSize: 11.5,
                        height: 1.3,
                        color: mutedInk,
                      ),
                    ),
                  ],
                ),
            ] else ...[
              if (!canApply)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: warnBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: warnBorder),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(
                            Icons.lock_outline_rounded,
                            size: 18,
                            color: warnIcon,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Применение недоступно: у вашей учётной записи нет прав на применение сверки. Обратитесь к администратору.',
                                softWrap: true,
                                style: baseBodySmall.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  height: 1.35,
                                  color: warnInk,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Для администратора: право receipt_reconcile.apply',
                                softWrap: true,
                                style: baseBodySmall.copyWith(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  height: 1.3,
                                  color: mutedInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('receipt_reconcile_apply_btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: primaryBtnBg,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: disabledBtnBg,
                    disabledForegroundColor: disabledBtnFg,
                    minimumSize: const Size(double.infinity, 46),
                    padding: EdgeInsets.symmetric(
                      horizontal: isNarrow ? 12 : 16,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: baseLabel.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                  onPressed: (canApply && item.canApply && !_isBusy && _canWrite)
                      ? _applyCurrentItem
                      : null,
                  icon: _applying
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_rounded, size: 18),
                  label: const Text(
                    'Применить сверку',
                    softWrap: true,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// UI-обёртка поля даты Шага 2: показывает `ДД.ММ.ГГГГ` и календарь,
/// сохраняя в [isoController] формат `YYYY-MM-DD` и не теряя неполные/нестандартные строки.
class _ReconcileDateField extends StatefulWidget {
  final Key fieldKey;
  final TextEditingController isoController;
  final String label;
  final bool enabled;
  final bool isNarrow;
  final TextStyle labelStyle;
  final TextStyle inputStyle;
  final TextStyle hintStyle;
  final Color labelInk;
  final Color actionInk;
  final Color fieldFill;
  final Color fieldBorder;
  final Color focusBorder;

  const _ReconcileDateField({
    required this.fieldKey,
    required this.isoController,
    required this.label,
    required this.enabled,
    required this.isNarrow,
    required this.labelStyle,
    required this.inputStyle,
    required this.hintStyle,
    required this.labelInk,
    required this.actionInk,
    required this.fieldFill,
    required this.fieldBorder,
    required this.focusBorder,
  });

  @override
  State<_ReconcileDateField> createState() => _ReconcileDateFieldState();
}

class _ReconcileDateFieldState extends State<_ReconcileDateField> {
  static final _isoRe = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
  static final _ruRe = RegExp(r'^(\d{2})\.(\d{2})\.(\d{4})$');
  static final DateTime _minCalendarDate = DateTime(1, 1, 1);
  static final DateTime _maxCalendarDate = DateTime(9999, 12, 31);

  late final TextEditingController _displayCtrl;
  bool _syncing = false;
  String _lastSyncedIso = '';

  static DateTime? _parseStrictIso(String raw) {
    final m = _isoRe.firstMatch(raw.trim());
    if (m == null) return null;
    final y = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final d = int.parse(m.group(3)!);
    if (y < 1 || mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    final dt = DateTime(y, mo, d);
    return (dt.year == y && dt.month == mo && dt.day == d) ? dt : null;
  }

  static DateTime? _parseStrictRu(String raw) {
    final m = _ruRe.firstMatch(raw.trim());
    if (m == null) return null;
    final d = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final y = int.parse(m.group(3)!);
    if (y < 1 || mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    final dt = DateTime(y, mo, d);
    return (dt.year == y && dt.month == mo && dt.day == d) ? dt : null;
  }

  static String _formatIso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String _formatRu(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year.toString().padLeft(4, '0')}';

  static String _isoToDisplay(String raw) {
    if (raw.isEmpty) return '';
    final dt = _parseStrictIso(raw);
    return dt != null ? _formatRu(dt) : raw;
  }

  static String _displayToStored(String raw) {
    if (raw.trim().isEmpty) return '';
    final dtRu = _parseStrictRu(raw);
    if (dtRu != null) return _formatIso(dtRu);
    final dtIso = _parseStrictIso(raw);
    if (dtIso != null) return _formatIso(dtIso);
    return raw;
  }

  @override
  void initState() {
    super.initState();
    _lastSyncedIso = widget.isoController.text;
    _displayCtrl = TextEditingController(text: _isoToDisplay(_lastSyncedIso));
    widget.isoController.addListener(_onIsoChanged);
  }

  @override
  void didUpdateWidget(covariant _ReconcileDateField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isoController != widget.isoController) {
      oldWidget.isoController.removeListener(_onIsoChanged);
      widget.isoController.addListener(_onIsoChanged);
      _syncFromIso();
    }
  }

  @override
  void dispose() {
    widget.isoController.removeListener(_onIsoChanged);
    _displayCtrl.dispose();
    super.dispose();
  }

  void _onIsoChanged() {
    if (_syncing) return;
    _syncFromIso();
  }

  void _syncFromIso() {
    final nextIso = widget.isoController.text;
    if (nextIso == _lastSyncedIso) return;
    _lastSyncedIso = nextIso;
    final nextDisplay = _isoToDisplay(nextIso);
    if (_displayCtrl.text != nextDisplay) {
      _syncing = true;
      _displayCtrl.value = TextEditingValue(
        text: nextDisplay,
        selection: TextSelection.collapsed(offset: nextDisplay.length),
      );
      _syncing = false;
    }
    if (mounted) setState(() {});
  }

  void _onDisplayChanged(String value) {
    final stored = _displayToStored(value);
    _syncing = true;
    _lastSyncedIso = stored;
    if (widget.isoController.text != stored) {
      widget.isoController.text = stored;
    }
    _syncing = false;
    setState(() {});
  }

  void _clearDate() {
    if (!widget.enabled) return;
    _syncing = true;
    _lastSyncedIso = '';
    widget.isoController.text = '';
    _displayCtrl.clear();
    _syncing = false;
    setState(() {});
  }

  Future<void> _pickDate() async {
    if (!widget.enabled) return;
    final now = DateTime.now();
    var initial = _parseStrictIso(widget.isoController.text) ??
        _parseStrictRu(_displayCtrl.text) ??
        DateTime(now.year, now.month, now.day);
    if (initial.isBefore(_minCalendarDate)) initial = _minCalendarDate;
    if (initial.isAfter(_maxCalendarDate)) initial = _maxCalendarDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: _minCalendarDate,
      lastDate: _maxCalendarDate,
      helpText: widget.label,
    );
    if (picked == null || !mounted || !widget.enabled) return;

    final iso = _formatIso(picked);
    final ru = _formatRu(picked);
    _syncing = true;
    _lastSyncedIso = iso;
    widget.isoController.text = iso;
    _displayCtrl.value = TextEditingValue(
      text: ru,
      selection: TextSelection.collapsed(offset: ru.length),
    );
    _syncing = false;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.label, softWrap: true, style: widget.labelStyle),
        const SizedBox(height: 4),
        TextField(
          key: widget.fieldKey,
          controller: _displayCtrl,
          enabled: widget.enabled,
          style: widget.inputStyle,
          onChanged: _onDisplayChanged,
          decoration: InputDecoration(
            hintText: 'ДД.ММ.ГГГГ',
            hintStyle: widget.hintStyle,
            isDense: true,
            filled: true,
            fillColor: widget.fieldFill,
            contentPadding: EdgeInsets.fromLTRB(
              widget.isNarrow ? 10 : 12,
              widget.isNarrow ? 10 : 11,
              4,
              widget.isNarrow ? 10 : 11,
            ),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.enabled && _displayCtrl.text.isNotEmpty)
                  IconButton(
                    tooltip: 'Очистить дату',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 36,
                    ),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 17,
                      color: widget.labelInk,
                    ),
                    onPressed: _clearDate,
                  ),
                IconButton(
                  tooltip: 'Выбрать дату',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  icon: Icon(
                    Icons.calendar_today_rounded,
                    size: 17,
                    color: widget.enabled
                        ? widget.actionInk
                        : widget.labelInk.withAlpha(110),
                  ),
                  onPressed: widget.enabled ? _pickDate : null,
                ),
              ],
            ),
            suffixIconConstraints: const BoxConstraints(
              minHeight: 36,
              minWidth: 36,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: widget.fieldBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: widget.fieldBorder),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: widget.fieldBorder.withAlpha(110)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: widget.focusBorder, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
