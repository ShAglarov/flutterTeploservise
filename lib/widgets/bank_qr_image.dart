import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../utils/gost_qr_builder.dart';

/// Keep the declared encoding in bank applications. QrImageView(data: ...)
/// unconditionally converts strings to UTF-8, corrupting ST00011 payments.
class BankQrImage extends StatelessWidget {
  const BankQrImage({super.key, required this.bytes, required this.size});

  factory BankQrImage.receipt({
    required String text,
    String? base64Bytes,
    required double size,
  }) {
    return BankQrImage(bytes: receiptQrBytes(text, base64Bytes), size: size);
  }

  final Uint8List bytes;
  final double size;

  @override
  Widget build(BuildContext context) {
    // QR version 40-M accepts at most 2331 bytes in byte mode.
    if (bytes.isEmpty || bytes.length > 2331) {
      return SizedBox.square(
        dimension: size,
        child: const Center(
          child: Icon(Icons.error_outline, semanticLabel: 'QR-код недоступен'),
        ),
      );
    }
    final code = QrCode.fromUint8List(
      data: bytes,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    return QrImageView.withQr(
      qr: code,
      key: ObjectKey(bytes),
      size: size,
      padding: EdgeInsets.all(size * 4 / (code.moduleCount + 8)),
      backgroundColor: Colors.white,
      semanticsLabel: 'Банковский QR-код для оплаты',
    );
  }
}
