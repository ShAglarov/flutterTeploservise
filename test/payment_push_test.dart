import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/payment_push.dart';
import 'package:teploservice_flutter/services/mobile_push_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';

const ticket = 'ab0123456789abcdef0123456789abcd';
const data = <String, dynamic>{
  'type': paymentPushType,
  'ticket': ticket,
  'event_id': 'payment-$ticket',
  'organization_id': 17,
  'recipient_ids': [8],
};
const cashier = PermissionSnapshot(
  isLoaded: true,
  permissions: {'finance.cashier': true},
);
const denied = PermissionSnapshot(
  isLoaded: true,
  permissions: {'finance.read': true},
);

void main() {
  late Dio dio;
  late PermissionSnapshot rights;
  late bool active, cached;
  late List<RequestOptions> requests;
  late Map<String, dynamic> body;
  late void Function() inFlight;
  setUp(() {
    active = true;
    cached = false;
    rights = cashier;
    requests = [];
    inFlight = () {};
    body = {'available': true, 'payment_id': 39};
    dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            inFlight();
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: body,
                extra: {offlineCacheExtraKey: cached},
              ),
            );
          },
        ),
      );
  });
  Future<PaymentDestination?> open({
    bool hasUk = true,
    Map<String, dynamic> event = data,
    void Function()? refresh,
  }) => checkedPaymentDestination(
    event,
    user: 8,
    organization: 17,
    hasUk: hasUk,
    current: () => active,
    refresh: () async {
      refresh?.call();
    },
    rights: () => rights,
    dio: dio,
  );

  test(
    'APNs и FCM проверяют персонального адресата, запрос отправляет только билет',
    () async {
      for (final event in [
        data,
        {
          ...data,
          'organization_id': '17',
          'recipient_ids': '[8]',
          'payment_id': 666,
        },
      ]) {
        expect(
          acceptsForegroundPush(event, (
            user: 8,
            organization: 17,
            generation: 1,
          )),
          isTrue,
        );
        expect(await open(event: event), (cashier: true, paymentId: 39));
        final req = requests.last;
        expect(req.method, 'POST');
        expect(req.path, '/qr-payments/notifications/check');
        expect(req.data, {'ticket': ticket});
        expect(req.followRedirects, isFalse);
        for (final key in [
          offlineBypassExtraKey,
          offlineNoStoreExtraKey,
          offlineSkipFallbackExtraKey,
          retrySkipExtraKey,
        ]) {
          expect(req.extra[key], isTrue);
        }
      }
    },
  );
  test(
    'Смена пользователя, чужая организация, несколько получателей, повреждённый билет',
    () async {
      for (final delta in [
        {'organization_id': null},
        {'organization_id': '19'},
        {'recipient_ids': '[7]'},
        {
          'recipient_ids': [7, 8],
        },
        {'recipient_ids': '['},
        {'recipient_ids': null},
        {'type': 'new_comment'},
        {'ticket': 'x'},
        {'event_id': 'payment-other'},
      ]) {
        expect(await open(event: {...data, ...delta}), isNull);
      }
      active = false;
      expect(await open(), isNull);
      expect(requests, isEmpty);
    },
  );
  test(
    'В режиме РСО открываются только разрешённые документы. Роль не подменяет право',
    () async {
      rights = const PermissionSnapshot(
        isLoaded: true,
        permissions: {'account.read': true, 'account.create': true},
      );
      expect(await open(hasUk: false), (cashier: false, paymentId: null));
      expect(await open(), isNull);
      rights = const PermissionSnapshot(isLoaded: true, isAdmin: true);
      expect(await open(), isNull);
      rights = const PermissionSnapshot(
        isLoaded: true,
        isAdmin: true,
        permissions: {'finance.read': true},
      );
      expect(await open(), (cashier: true, paymentId: 39));
    },
  );
  test(
    'После потери доступа до или после ответа ничего не открывается',
    () async {
      expect(
        await open(
          refresh: () {
            rights = denied;
          },
        ),
        isNull,
      );
      expect(requests, isEmpty);
      rights = cashier;
      inFlight = () {
        rights = denied;
      };
      expect(await open(), isNull);
      rights = cashier;
      inFlight = () {
        active = false;
      };
      expect(await open(), isNull);
      expect(requests, hasLength(2));
    },
  );
  test(
    'Только свежая проверка сервера, без доверия номеру в уведомлении',
    () async {
      cached = true;
      expect(await open(), isNull);
      cached = false;
      body = {'available': false};
      expect(await open(), isNull);
      body = {'available': true, 'payment_id': '39'};
      expect(await open(), isNull);
      body = {'available': true, 'payment_id': null};
      expect(await open(event: {...data, 'payment_id': 55}), (
        cashier: true,
        paymentId: null,
      ));
    },
  );
}
