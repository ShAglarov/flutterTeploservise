import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, listEquals;
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../services/file_export_helper.dart';
import '../utils/app_theme.dart';
import '../utils/private_doc_web_viewer.dart';
import '../utils/web_print.dart';
import '../widgets/ios_ui.dart';

/// Просмотрщик приватных документов жильца (PNG/JPEG с зумом + PDF просмотр/скачивание/печать).
///
/// На Web PDF отображается через `WebPdfBlobPreview`, который гарантированно
/// освобождает Blob URL (`URL.revokeObjectURL`) при закрытии окна.
class PrivateDocumentViewerScreen extends StatefulWidget {
  final String title;
  final String filename;
  final String mimeType;
  final Future<Uint8List> Function() loadBytes;
  final bool revalidateBeforeUse;

  const PrivateDocumentViewerScreen({
    super.key,
    required this.title,
    required this.filename,
    required this.mimeType,
    required this.loadBytes,
    this.revalidateBeforeUse = false,
  });

  @override
  State<PrivateDocumentViewerScreen> createState() =>
      _PrivateDocumentViewerScreenState();
}

class _PrivateDocumentViewerScreenState
    extends State<PrivateDocumentViewerScreen> {
  Uint8List? _bytes;
  bool _loading = true;
  bool _busyAction = false;
  String? _error;

  bool get _isPdf => widget.mimeType == 'application/pdf';

  @override
  void initState() {
    super.initState();
    _load();
  }

  static final _cyrillicRe = RegExp(r'[А-Яа-яЁё]');
  static final _techMarkerRe = RegExp(
    r'(DioException|SocketException|ClientException|FormatException|'
    r'StateError|HttpException|PlatformException|RangeError|TypeError|'
    r'AssertionError|ArgumentError|UnsupportedError|Instance of |'
    r'package:|dart:|#\d+\s)',
  );

  String? _extractReadableMessage(Object rawError) {
    var raw = '$rawError'.trim();
    const prefixes = [
      'Exception: ',
      'FormatException: ',
      'StateError: ',
      'Bad state: ',
      'DioException: ',
      'HttpException: ',
      'Error: ',
    ];
    var changed = true;
    while (changed) {
      changed = false;
      for (final prefix in prefixes) {
        if (raw.startsWith(prefix)) {
          raw = raw.substring(prefix.length).trim();
          changed = true;
        }
      }
    }
    if (raw.isEmpty || raw.length > 240 || raw.contains('\n')) return null;
    if (_techMarkerRe.hasMatch(raw)) return null;
    if (!_cyrillicRe.hasMatch(raw)) return null;
    return raw;
  }

  String _displayLoadError(String rawError) =>
      _extractReadableMessage(rawError) ??
      'Попробуйте повторить загрузку позже.';

  String _displayImageError(Object err) =>
      _extractReadableMessage(err) ??
      'Предпросмотр недоступен. Попробуйте скачать файл.';

  double _measureTextHeight(
    String text, {
    required TextStyle style,
    required double maxWidth,
    required int maxLines,
    required TextScaler textScaler,
    required TextDirection textDirection,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: maxLines,
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout(maxWidth: maxWidth);
    return painter.height;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.loadBytes();
      if (!mounted) return;
      setState(() {
        _bytes = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<Uint8List> _buildPrintablePdf(Uint8List rawBytes) async {
    if (_isPdf) return rawBytes;
    final doc = pw.Document();
    final image = pw.MemoryImage(rawBytes);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        build: (_) => pw.Center(
          child: pw.Image(image, fit: pw.BoxFit.contain),
        ),
      ),
    );
    return doc.save();
  }

  // Активный документ может смениться, пока открыт просмотрщик.
  Future<bool> _stillCurrent(Uint8List data) async {
    try {
      if (!listEquals(data, await widget.loadBytes())) {
        throw StateError('Файл изменился. Откройте актуальную карточку.');
      }
      return mounted;
    } catch (error) {
      if (mounted) {
        setState(() {
          _bytes = null;
          _error = '$error';
        });
      }
      return false;
    }
  }

  Future<void> _download() async {
    final data = _bytes;
    if (data == null || _busyAction) return;
    setState(() => _busyAction = true);
    try {
      if (widget.revalidateBeforeUse && !await _stillCurrent(data)) return;
      await FileExportHelper.exportBytes(
        bytes: data,
        fileName: widget.filename,
        mimeType: widget.mimeType,
        subject: widget.title,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Файл «${widget.filename}» сохранён'),
            backgroundColor: AppTheme.green(context),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Не удалось скачать: $e'),
            backgroundColor: AppTheme.red(context),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _print() async {
    final data = _bytes;
    if (data == null || _busyAction) return;
    setState(() => _busyAction = true);
    try {
      final pdfBytes = await _buildPrintablePdf(data);
      if (widget.revalidateBeforeUse && !await _stillCurrent(data)) return;
      final pdfName = _isPdf ? widget.filename : '${widget.filename}.pdf';
      if (kIsWeb) {
        final outcome = await printPdfOnWeb(bytes: pdfBytes, fileName: pdfName);
        if (mounted && outcome == WebPrintOutcome.failed) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Не удалось открыть печать в браузере'),
              backgroundColor: AppTheme.orange(context),
            ),
          );
        }
      } else {
        await Printing.layoutPdf(
          name: pdfName,
          onLayout: (_) async => pdfBytes,
          dynamicLayout: false,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка печати: $e'),
            backgroundColor: AppTheme.red(context),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor = isDark
        ? const Color(0xFFD1D1D6)
        : const Color(0xFF44444C);
    final screenSize = MediaQuery.sizeOf(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final textScale = textScaler.scale(1.0);
    final textDirection = Directionality.of(context);
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    final hasActions = _bytes != null;
    final shortH = screenSize.height < 420;
    final allowMultilineTitle =
        !shortH && (screenSize.width < 460 || textScale > 1.15);

    final leftReserve = canPop ? 56.0 : 16.0;
    final rightReserve = hasActions ? 98.0 : 16.0;
    final inlineAvailW =
        (screenSize.width - leftReserve - rightReserve).clamp(80.0, screenSize.width);
    final moveTitleToBottom =
        allowMultilineTitle && (canPop || hasActions) && inlineAvailW < 190;

    final baseTitleStyle = theme.appBarTheme.titleTextStyle ??
        TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: cs.onSurface,
        );
    final titleStyle = baseTitleStyle.copyWith(
      fontSize: allowMultilineTitle ? 16 : (baseTitleStyle.fontSize ?? 17),
      height: 1.2,
      color: cs.onSurface,
    );
    final filenameStyle = (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12,
      height: 1.2,
      fontWeight: FontWeight.w400,
      color: secondaryColor,
    );

    final titleMaxLines = allowMultilineTitle ? 3 : 1;
    final fileMaxLines = allowMultilineTitle ? 2 : 1;
    final measureW = moveTitleToBottom
        ? (screenSize.width - 32.0).clamp(120.0, screenSize.width)
        : inlineAvailW;

    final titleH = _measureTextHeight(
      widget.title,
      style: titleStyle,
      maxWidth: measureW,
      maxLines: titleMaxLines,
      textScaler: textScaler,
      textDirection: textDirection,
    );
    final fileH = _measureTextHeight(
      widget.filename,
      style: filenameStyle,
      maxWidth: measureW,
      maxLines: fileMaxLines,
      textScaler: textScaler,
      textDirection: textDirection,
    );
    final blockH = (titleH + 2 + fileH).ceilToDouble();

    final titleColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.title,
          maxLines: titleMaxLines,
          overflow: TextOverflow.ellipsis,
          style: titleStyle,
        ),
        const SizedBox(height: 2),
        Text(
          widget.filename,
          maxLines: fileMaxLines,
          overflow: TextOverflow.ellipsis,
          style: filenameStyle,
        ),
      ],
    );

    final double? toolbarHeight = moveTitleToBottom
        ? 48
        : (allowMultilineTitle
            ? (blockH + 18).clamp(kToolbarHeight, 148.0)
            : null);

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        toolbarHeight: toolbarHeight,
        titleSpacing: canPop ? 4 : 16,
        title: moveTitleToBottom ? null : titleColumn,
        bottom: moveTitleToBottom
            ? PreferredSize(
                preferredSize: Size.fromHeight(blockH + 14),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: titleColumn,
                  ),
                ),
              )
            : null,
        actions: [
          if (_bytes != null) ...[
            IosCircleIconButton(
              icon: Icons.download_rounded,
              tooltip: 'Скачать',
              onPressed: _busyAction ? null : _download,
            ),
            const SizedBox(width: 6),
            IosCircleIconButton(
              icon: Icons.print_rounded,
              tooltip: 'Печать',
              onPressed: _busyAction ? null : _print,
            ),
            const SizedBox(width: 10),
          ],
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Builder(
                  builder: (_) {
                    final errorText = _displayLoadError(_error!);
                    return Center(
                      child: SingleChildScrollView(
                        padding: shortH
                            ? const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 12,
                              )
                            : EdgeInsets.zero,
                        child: shortH
                            ? ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 420),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IosSquircleIcon(
                                      icon: Icons.error_outline_rounded,
                                      color: AppTheme.red(context),
                                      size: 40,
                                      iconSize: 22,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'Не удалось загрузить файл',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: cs.onSurface,
                                        fontSize: 16.5,
                                        height: 1.2,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      errorText,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: secondaryColor,
                                        fontSize: 13,
                                        height: 1.35,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    FilledButton.icon(
                                      onPressed: _load,
                                      icon: const Icon(
                                        Icons.refresh_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Повторить'),
                                    ),
                                  ],
                                ),
                              )
                            : IosEmptyState(
                                icon: Icons.error_outline_rounded,
                                iconColor: AppTheme.red(context),
                                title: 'Не удалось загрузить файл',
                                subtitle: errorText,
                                subtitleColor: secondaryColor,
                                action: FilledButton.icon(
                                  onPressed: _load,
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Повторить'),
                                ),
                              ),
                      ),
                    );
                  },
                )
              : _buildContent(),
    );
  }

  Widget _buildContent() {
    final data = _bytes!;
    if (_isPdf) {
      if (kIsWeb) {
        return WebPdfBlobPreview(bytes: data, fileName: widget.filename);
      }
      return PdfPreview(
        build: (_) async => data,
        // Для сменяемых документов доступны только проверяемые действия AppBar.
        allowPrinting: !widget.revalidateBeforeUse,
        allowSharing: !widget.revalidateBeforeUse,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        pdfFileName: widget.filename,
      );
    }

    // PNG / JPEG — полноэкранный зум через InteractiveViewer
    return Container(
      color: Colors.black,
      alignment: Alignment.center,
      child: InteractiveViewer(
        minScale: 0.5,
        maxScale: 6.0,
        child: Image.memory(
          data,
          fit: BoxFit.contain,
          errorBuilder: (_, err, _) {
            final detail = _displayImageError(err);
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 20,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IosSquircleIcon(
                        icon: Icons.broken_image_outlined,
                        color: AppTheme.red(context),
                        size: 52,
                        iconSize: 26,
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Не удалось отобразить изображение',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16.5,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        detail,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withAlpha(220),
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
