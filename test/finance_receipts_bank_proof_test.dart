import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/receipts/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/widgets/private_document_viewer.dart';

const _path = '/receipts/payments/7';
const _attach = 'Приложить подтверждение зачисления';
const _read = 'Открыть подтверждение';
const _submit = 'Передать на сверку';
const _proof = {
  'mime': 'image/jpeg',
  'reference': 'A-42',
  'credited_on': '2026-04-04',
  'recipient': 'УК Центральная',
  'amount_cents': 50055,
  'bank_name': 'Первый банк',
};

class _Api extends FinanceApi {
  _Api() : super(Dio());
  final row = <String, dynamic>{
    'id': 7,
    'version': 4,
    'method': 'bank',
    'channel': 'manual',
    'status': 'bank',
    'amount_cents': 50055,
    'advance_cents': 0,
    'account_number': '15473',
    'candidate_id': 81,
    'candidate_status': 'pending',
    'bank_name': 'Первый банк',
    'payment_date': '2026-04-04',
    'can_attach_bank_proof': true,
  };
  final gets = <String>[];
  final downloads = <String>[];
  final posts = <(String, FormData)>[];
  bool loseReply = false;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    gets.add(path);
    return switch (path) {
      _path => {...row},
      '/context' => {'today': '2026-04-07'},
      _ => throw StateError(path),
    };
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    posts.add((path, data as FormData));
    row['bank_proof'] = _proof;
    row['can_attach_bank_proof'] = false;
    if (loseReply) {
      throw DioException(
        requestOptions: RequestOptions(path: path, method: 'POST'),
      );
    }
    return {...row};
  }

  @override
  Future<Uint8List> bytes(String path, {Map<String, dynamic>? query}) async {
    downloads.add(path);
    // В момент открытия документа сервер заново проверяет права.
    throw StateError('Доступ отозван');
  }
}

PlatformFile _jpeg() => PlatformFile(
  name: 'Сидоров_ЛС-15473.JPEG',
  size: 5,
  bytes: Uint8List.fromList([0xff, 0xd8, 0xff, 0xff, 0xd9]),
);

Future<void> _show(
  WidgetTester tester,
  _Api api, {
  String permission = 'finance.cashier',
  Future<PlatformFile?> Function()? pick,
}) async {
  tester.view.physicalSize = const Size(580, 1260);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        bankProofPickerProvider.overrideWithValue(pick ?? () async => _jpeg()),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            permissions: {permission: true},
            isLoaded: true,
          ),
        ),
      ],
      child: const MaterialApp(home: CashReceiptScreen(paymentId: 7)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

bool _ready(WidgetTester tester) =>
    tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, _submit))
        .onPressed !=
    null;

Future<void> _fill(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).first, '  A-42  ');
  await tester.enterText(find.byType(TextField).last, '  УК Центральная  ');
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Передача одной копии на сверку без исходного имени и движения денег',
    (tester) async {
      final api = _Api();
      await _show(tester, api);
      expect(find.text('Банковская сверка № 81'), findsOneWidget);
      await _tap(tester, _attach);
      expect(find.text('Дата зачисления · 04.04.2026'), findsOneWidget);
      expect(find.text(formatMoney(50055)), findsOneWidget);
      expect(find.textContaining('Загрузка не меняет остатки'), findsOneWidget);
      await _tap(tester, 'Выбрать файл');
      expect(_ready(tester), isFalse);
      await _fill(tester);
      await _tap(tester, _submit);
      expect(api.posts, isEmpty);
      await _tap(tester, 'Подтвердить');
      final (path, form) = api.posts.single;
      expect(path, '$_path/bank-proof');
      expect(Map.fromEntries(form.fields), {
        'version': '4',
        'reference': 'A-42',
        'credited_on': '2026-04-04',
        'recipient': 'УК Центральная',
      });
      final file = form.files.single;
      expect(file.key, 'file');
      expect(file.value.filename, 'bank.jpg');
      expect(file.value.contentType.toString(), 'image/jpeg');
      expect(file.value.length, 5);
      expect(find.text(_read), findsOneWidget);
      expect(find.text(_attach), findsNothing);
      expect(find.textContaining('Сидоров'), findsNothing);
      expect(
        find.textContaining('только после подтверждения в банке'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'После потери ответа доступна проверка результата без повторного POST',
    (tester) async {
      final api = _Api()..loseReply = true;
      await _show(tester, api);
      await _tap(tester, _attach);
      await _fill(tester);
      await _tap(tester, 'Выбрать файл');
      await _tap(tester, _submit);
      await _tap(tester, 'Подтвердить');
      expect(_ready(tester), isFalse);
      await _tap(tester, 'Проверить результат');
      expect(api.posts, hasLength(1));
      expect(api.gets, [_path, '/context', _path]);
      expect(find.text(_read), findsOneWidget);
    },
  );

  testWidgets('Для доступа к копии недостаточно права на чтение журнала', (
    tester,
  ) async {
    final api = _Api()..row['bank_proof'] = _proof;
    await _show(tester, api, permission: 'finance.read');
    expect(find.text(_read), findsNothing);
    expect(find.text(_attach), findsNothing);
    expect(find.textContaining('УК Центральная'), findsNothing);
    expect(api.downloads, isEmpty);
  });

  testWidgets(
    'Право сверки позволяет открыть защищённую копию только через проверку на сервере',
    (tester) async {
      final api = _Api()..row['bank_proof'] = _proof;
      await _show(tester, api, permission: 'finance.reconcile');
      expect(find.text(_attach), findsNothing);
      await _tap(tester, _read);
      final viewer = tester.widget<PrivateDocumentViewerScreen>(
        find.byType(PrivateDocumentViewerScreen),
      );
      expect(viewer.filename, 'bank.jpg');
      expect(viewer.mimeType, 'image/jpeg');
      expect(api.downloads, ['$_path/bank-proof']);
      expect(find.text('Не удалось загрузить файл'), findsOneWidget);
      final next = _Api();
      await _show(tester, next, permission: 'finance.reconcile');
      expect(find.byType(PrivateDocumentViewerScreen), findsNothing);
      expect(next.downloads, isEmpty);
    },
  );

  testWidgets('Кассир не может прикрепить копию без разрешения карточки', (
    tester,
  ) async {
    final api = _Api()..row['can_attach_bank_proof'] = false;
    await _show(tester, api);
    expect(find.text(_attach), findsNothing);
  });

  testWidgets('Наличная оплата не предлагает подтверждение банка', (
    tester,
  ) async {
    final api = _Api()..row['method'] = 'cashier';
    await _show(tester, api);
    expect(find.text(_attach), findsNothing);
  });

  testWidgets(
    'Размер ограничен до чтения и при неизвестном размере потока, пустой файл запрещён',
    (tester) async {
      final source = StreamController<List<int>>();
      final files = [
        PlatformFile(name: 'doc.exe', size: 1),
        PlatformFile(name: 'doc.pdf', size: 5 * 1024 * 1024 + 1),
        PlatformFile(name: 'doc.pdf', size: 0, readStream: source.stream),
        PlatformFile(name: 'doc.png', size: 0, bytes: Uint8List(0)),
      ];
      final api = _Api();
      await _show(tester, api, pick: () async => files.removeAt(0));
      await _tap(tester, _attach);
      await _fill(tester);
      for (final message in [
        'Поддерживаются только',
        'Выберите файл размером',
        'Выберите файл размером',
        'Выбран пустой файл',
      ]) {
        await _tap(tester, 'Выбрать файл');
        if (source.hasListener) {
          source.add(Uint8List(5 * 1024 * 1024));
          source.add([1]);
          await source.close();
          await tester.pumpAndSettle();
        }
        expect(find.textContaining(message), findsOneWidget);
        expect(_ready(tester), isFalse);
      }
      expect(api.posts, isEmpty);
    },
  );

  testWidgets('Зачисление в будущем нельзя передать до уточнения даты', (
    tester,
  ) async {
    final api = _Api()..row['payment_date'] = '2026-04-08';
    await _show(tester, api);
    await _tap(tester, _attach);
    await _fill(tester);
    await _tap(tester, 'Выбрать файл');
    expect(_ready(tester), isFalse);
    await _tap(tester, 'Дата зачисления · 08.04.2026');
    await _tap(tester, 'OK');
    expect(find.text('Дата зачисления · 07.04.2026'), findsOneWidget);
    expect(_ready(tester), isTrue);
  });

  testWidgets('Смена организации при выборе документа закрывает старую форму', (
    tester,
  ) async {
    final api = _Api();
    final selected = Completer<PlatformFile?>();
    await _show(tester, api, pick: () => selected.future);
    await _tap(tester, _attach);
    await _tap(tester, 'Выбрать файл');
    final next = _Api();
    await _show(tester, next);
    selected.complete(_jpeg());
    await tester.pumpAndSettle();
    expect(find.text(_submit), findsNothing);
    expect(api.posts, isEmpty);
    expect(next.posts, isEmpty);
    expect(next.gets, isEmpty);
  });
}
