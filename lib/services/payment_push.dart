import 'dart:convert';

import 'package:dio/dio.dart';

import '../models/permission_key.dart';
import 'base_api_service.dart' show skipAuthReplayExtraKey;
import 'offline_cache_interceptor.dart';
import 'permission_service.dart';
import 'realtime_transport.dart' show httpOnlyExtraKey;
import 'retry_interceptor.dart'
    show retrySkipExtraKey, offlineSkipFallbackExtraKey;

const paymentPushType = 'finance_payment_confirmed';
const paymentPushTitle = 'Pulse';
const paymentPushBody = 'Оплата подтверждена. Откройте кассу для проверки.';

/// FCM serializes all fields as strings. Only a single, exact recipient is valid.
/// Do not propagate display text, routes, account numbers or payment ids.
Map<String, dynamic>? paymentPushEnvelope(
  Map<String, dynamic> data, {
  required int user,
  required int? organization,
}) {
  final ticket = data['ticket'];
  final org = data['organization_id'];
  if (user <= 0 ||
      organization == null ||
      organization <= 0 ||
      (org is! int && org is! String) ||
      '$org' != '$organization' ||
      data['type'] != paymentPushType ||
      ticket is! String ||
      !RegExp(r'^[a-f0-9]{32}$').hasMatch(ticket) ||
      data['event_id'] != 'payment-$ticket') {
    return null;
  }
  dynamic recipients = data['recipient_ids'];
  if (recipients is String) {
    try {
      recipients = jsonDecode(recipients);
    } on FormatException {
      return null;
    }
  }
  if (recipients is! List ||
      recipients.length != 1 ||
      recipients.first is! int ||
      recipients.first != user) {
    return null;
  }
  return {
    'type': paymentPushType,
    'ticket': ticket,
    'event_id': 'payment-$ticket',
    'organization_id': organization,
    'recipient_ids': [user],
  };
}

bool paymentAudience(PermissionSnapshot rights, {required bool hasUk}) =>
    rights.isLoaded &&
    (rights.isAdmin ||
        rights.hasPermission(
          hasUk ? PermissionKey.financeCashier : PermissionKey.accountCreate,
        ));

/// A notification is not a grant. The existing screen must be readable too.
typedef PaymentDestination = ({bool cashier, int? paymentId});

bool paymentDestinationAllowed(
  PaymentDestination target,
  PermissionSnapshot rights, {
  required bool hasUk,
}) {
  if (!paymentAudience(rights, hasUk: hasUk)) return false;
  if (!target.cashier) return rights.hasPermission(PermissionKey.accountRead);
  return hasUk &&
      const [
        PermissionKey.financeCashier,
        PermissionKey.financeRead,
        PermissionKey.financeCorrect,
        PermissionKey.financeReconcile,
      ].any(rights.hasPermission);
}

Future<PaymentDestination?> checkedPaymentDestination(
  Map<String, dynamic> payload, {
  required int user,
  required int? organization,
  required bool hasUk,
  required bool Function() current,
  required Future<void> Function() refresh,
  required PermissionSnapshot Function() rights,
  required Dio dio,
}) async {
  final data = paymentPushEnvelope(
    payload,
    user: user,
    organization: organization,
  );
  if (data == null || !current()) return null;
  await refresh();
  if (!current()) return null;
  final access = rights();
  if (!paymentAudience(access, hasUk: hasUk)) return null;
  final response = await dio.post<dynamic>(
    '/qr-payments/notifications/check',
    data: {'ticket': data['ticket']},
    options: Options(
      followRedirects: false,
      headers: {'Cache-Control': 'no-store'},
      extra: {
        httpOnlyExtraKey: true,
        offlineBypassExtraKey: true,
        offlineNoStoreExtraKey: true,
        offlineSkipFallbackExtraKey: true,
        retrySkipExtraKey: true,
        skipAuthReplayExtraKey: true,
      },
    ),
  );
  final body = response.data;
  if (!current() ||
      !identical(access, rights()) ||
      response.statusCode != 200 ||
      response.extra[offlineCacheExtraKey] == true ||
      body is! Map ||
      body['available'] != true) {
    return null;
  }
  final id = body['payment_id'];
  if (id != null && (id is! int || id <= 0)) return null;
  final receipt = (cashier: true, paymentId: id as int?);
  if (paymentDestinationAllowed(receipt, access, hasUk: hasUk)) return receipt;
  const documents = (cashier: false, paymentId: null);
  return paymentDestinationAllowed(documents, access, hasUk: hasUk)
      ? documents
      : null;
}
