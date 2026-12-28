import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/utils/constants.dart';

class _LocalStorage extends SecureStorageService {
  @override
  Future<String?> getAccessToken() async => 'local';
}

class _LocalDevice extends DeviceIdService {
  _LocalDevice(super.storage);

  @override
  Future<String> getDeviceId() async => 'workstation';

  @override
  Future<DeviceInfoData> getDeviceInfo() async => const DeviceInfoData(
    deviceType: 'Desktop',
    deviceOs: 'Windows',
    deviceModel: 'test',
    deviceModelId: 'test',
  );
}

void main() {
  for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
    test(
      'WebSocket адресует уведомление одному компьютеру и не пишет в синхронизацию ($platform)',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final previous = (
          AppConstants.baseUrl,
          AppConstants.wsBaseUrl,
          debugDefaultTargetPlatformOverride,
        );
        final origin = '127.0.0.1:${server.port}';
        AppConstants.baseUrl = 'http://$origin/api/v1';
        AppConstants.wsBaseUrl = 'ws://$origin/api/v1/sync/ws';
        debugDefaultTargetPlatformOverride = platform;
        final storage = _LocalStorage();
        final realtime = RealtimeService(storage, _LocalDevice(storage));
        WebSocket? socket;
        addTearDown(() async {
          realtime.dispose();
          AppConstants.baseUrl = previous.$1;
          AppConstants.wsBaseUrl = previous.$2;
          debugDefaultTargetPlatformOverride = previous.$3;
          await socket?.close();
          await server.close(force: true);
        });
        server.listen((request) async {
          if (!WebSocketTransformer.isUpgradeRequest(request)) {
            request.response.headers.contentType = ContentType.json;
            request.response.write('{"ticket":"test"}');
            await request.response.close();
            return;
          }
          expect(request.uri.pathSegments.last, 'workstation');
          final ws = await WebSocketTransformer.upgrade(request);
          socket = ws;
          ws.listen((_) {});
          for (final device in ['elsewhere', null, 'workstation']) {
            ws.add(
              jsonEncode({
                'type': 'desktop_notification',
                'target_device_id': device,
                'v': 3,
              }),
            );
          }
          ws.add(jsonEncode({'type': 'chat_read'}));
        });
        final received = <Map<String, dynamic>>[];
        final sync = <Map<String, dynamic>>[];
        realtime.onDesktopNotification.listen(received.add);
        realtime.messages.listen(sync.add);
        final lastFrame = realtime.onChatRead.first;
        await realtime.connect();
        await lastFrame.timeout(const Duration(seconds: 5));
        expect(
          received.map((m) => m['target_device_id']),
          platform == TargetPlatform.windows ? ['workstation'] : isEmpty,
        );
        expect(sync, isEmpty);
      },
    );
  }
}
