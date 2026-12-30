import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/incident_report_service.dart';

// Считаем вызовы именно публичного API байтов и фактические запросы отдельно.
class _Reports extends IncidentReportService {
  _Reports(super.dio);
  int shifts = 0;
  int periods = 0;

  @override
  Future<({Uint8List bytes, String fileName})> downloadShiftPdfBytes({
    String? shiftDate,
    bool compact = false,
    int? dispatcherId,
    int? engineerId,
  }) {
    shifts++;
    return super.downloadShiftPdfBytes(
      shiftDate: shiftDate,
      compact: compact,
      dispatcherId: dispatcherId,
      engineerId: engineerId,
    );
  }

  @override
  Future<({Uint8List bytes, String fileName})> downloadPeriodPdfBytes({
    required DateTime from,
    required DateTime to,
    int? boilerHouseId,
    int? houseId,
    String? status,
  }) {
    periods++;
    return super.downloadPeriodPdfBytes(
      from: from,
      to: to,
      boilerHouseId: boilerHouseId,
      houseId: houseId,
      status: status,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final payload = Uint8List.fromList(utf8.encode('%PDF-1.4\nПроверка\n%%EOF'));
  late Directory directory;
  late _Reports service;
  late List<RequestOptions> requests;
  late bool offline;

  setUp(() async {
    offline = false;
    directory = await Directory.systemTemp.createTemp('pulse_incidents_');
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'getTemporaryDirectory');
      return directory.path;
    });
    addTearDown(() async {
      messenger.setMockMethodCallHandler(channel, null);
      await directory.delete(recursive: true);
    });
    requests = [];
    final dio = Dio();
    addTearDown(() => dio.close(force: true));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          if (offline) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
              ),
            );
            return;
          }
          handler.resolve(
            Response<List<int>>(
              requestOptions: options,
              data: payload,
              statusCode: 200,
              headers: Headers.fromMap({
                'content-disposition': [
                  "attachment; filename*=utf-8''..%2F..%5CReport%3A1.pdf",
                ],
              }),
            ),
          );
        },
      ),
    );
    service = _Reports(dio);
  });

  void verifyPair(String path, Map<String, dynamic> query) {
    expect(requests, hasLength(2));
    for (final request in requests) {
      expect(request.path, '/incident-reports/$path');
      expect(request.method, 'GET');
      expect(request.responseType, ResponseType.bytes);
      expect(request.queryParameters, query);
    }
  }

  test('Смена и подписанты передаются один раз на каждую выгрузку', () async {
    final bytes = await service.downloadShiftPdfBytes(
      shiftDate: '2024-02-29',
      compact: true,
      dispatcherId: 31,
      engineerId: 27,
    );
    expect(requests, hasLength(1));
    expect(bytes.bytes, payload);
    expect(bytes.fileName, 'Report_1.pdf');
    expect(directory.listSync(), isEmpty);
    final file = await service.downloadShiftPdf(
      shiftDate: '2024-02-29',
      compact: true,
      dispatcherId: 31,
      engineerId: 27,
    );
    verifyPair('shift', {
      'format': 'pdf',
      'shift_date': '2024-02-29',
      'compact': true,
      'dispatcher_id': 31,
      'engineer_id': 27,
    });
    expect(file.parent.path, directory.path);
    expect(file.uri.pathSegments.last, bytes.fileName);
    expect(await file.readAsBytes(), bytes.bytes);
    expect(service.shifts, 2);
    expect(service.periods, 0);
  });

  test(
    'Период с домом, котельной и статусом не получает фильтры смены',
    () async {
      final from = DateTime(2024, 2, 1, 23);
      final to = DateTime(2024, 2, 29, 1);
      final bytes = await service.downloadPeriodPdfBytes(
        from: from,
        to: to,
        boilerHouseId: 5,
        houseId: 9,
        status: 'closed',
      );
      expect(requests, hasLength(1));
      expect(bytes.bytes, payload);
      expect(directory.listSync(), isEmpty);
      final file = await service.downloadPeriodPdf(
        from: from,
        to: to,
        boilerHouseId: 5,
        houseId: 9,
        status: 'closed',
      );
      verifyPair('period', {
        'format': 'pdf',
        'date_from': '2024-02-01',
        'date_to': '2024-02-29',
        'boiler_house_id': 5,
        'house_id': 9,
        'status': 'closed',
      });
      expect(file.parent.path, directory.path);
      expect(file.uri.pathSegments.last, 'Report_1.pdf');
      expect(await file.readAsBytes(), bytes.bytes);
      expect(service.shifts, 0);
      expect(service.periods, 2);
    },
  );

  test(
    'Нет связи — файловая выгрузка не пишет файл и не повторяет запрос',
    () async {
      offline = true;
      await expectLater(
        service.downloadShiftPdf(),
        throwsA(isA<DioException>()),
      );
      expect(requests.single.queryParameters, {
        'format': 'pdf',
        'compact': false,
      });
      expect(directory.listSync(), isEmpty);
    },
  );
}
