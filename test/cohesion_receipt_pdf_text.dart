import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// pdf встраивает два подмножества Roboto. Один код может означать разные
// символы в обычном и жирном начертаниях, поэтому сверяем шрифт каждой строки.
String readReceiptPdfText(List<int> bytes, {double minFontSize = 0}) {
  final pdf = latin1.decode(bytes);
  expect(pdf, startsWith('%PDF'));
  final objects = {
    for (final m in RegExp(
      r'(\d+) 0 obj\b(.*?)endobj',
      dotAll: true,
    ).allMatches(pdf))
      m.group(1)!: m.group(2)!,
  };
  final streams = <String, String>{};
  for (final entry in objects.entries) {
    final raw = RegExp(
      r'stream\r?\n(.*?)\r?\nendstream',
      dotAll: true,
    ).firstMatch(entry.value)?.group(1);
    if (raw == null) continue;
    streams[entry.key] = raw.startsWith('x')
        ? latin1.decode(zlib.decode(latin1.encode(raw)))
        : raw;
  }
  final fonts = <String, Map<String, String>>{};
  for (final font in RegExp(r'/(\w+)\s*(\d+) 0 R').allMatches(pdf)) {
    final reference = objects[font.group(2)] ?? '';
    final cmapId = RegExp(
      r'/ToUnicode\s*(\d+) 0 R',
    ).firstMatch(reference)?.group(1);
    final table = streams[cmapId];
    if (table == null) continue;
    fonts[font.group(1)!] = {
      for (final m in RegExp(
        r'<([0-9A-F]{4})> <([0-9A-F]{4})>',
      ).allMatches(table))
        m.group(1)!.toLowerCase(): String.fromCharCode(
          int.parse(m.group(2)!, radix: 16),
        ),
    };
  }
  final result = StringBuffer();
  for (final page in streams.values.where((s) => s.contains(']TJ'))) {
    final parts = RegExp(r'/(\w+)\s+([\d.]+)\s+Tf|<([a-fA-F0-9]+)>');
    var font = <String, String>{};
    var fontSize = 0.0;
    for (final m in parts.allMatches(page)) {
      if (m.group(1) != null) {
        font = fonts[m.group(1)]!;
        fontSize = double.parse(m.group(2)!);
        continue;
      }
      if (fontSize < minFontSize) continue;
      final run = m.group(3)!.toLowerCase();
      for (var i = 0; i + 4 <= run.length; i += 4) {
        result.write(font[run.substring(i, i + 4)] ?? '');
      }
    }
  }
  return result.toString().replaceAll(RegExp(r'\s+'), '');
}
