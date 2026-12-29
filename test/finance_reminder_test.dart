import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/tasks/reminder.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

class _Api extends FinanceApi {
  _Api() : super(Dio());

  bool available = true;
  int checks = 0;
  void Function()? duringCheck;

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    expect(path, '/tasks/reminders/check');
    expect(data, {'ticket': _ticket});
    checks++;
    duringCheck?.call();
    return {'available': available};
  }
}

const _ticket = '123456789012345678901234567890ab';
const _payload = {'type': 'finance_tasks', 'ticket': _ticket};
const _granted = PermissionSnapshot(
  isLoaded: true,
  permissions: {'purchase.approve': true},
);

void main() {
  test('Открывается только очередь с повторной проверкой на сервере', () async {
    final api = _Api();
    addTearDown(api.close);
    Future<String?> tap() => financeReminderTarget(
      {..._payload, 'route': '/finance/purchase', 'id': 42},
      current: () => true,
      permissions: () async => _granted,
      api: () => api,
    );
    expect(await tap(), '/finance/tasks');
    api.available = false;
    expect(await tap(), isNull);
    expect(api.checks, 2);
  });

  test('Без прав или метки напоминание не запускает проверку', () async {
    final api = _Api();
    addTearDown(api.close);
    for (final (payload, permissions) in [
      (_payload, const PermissionSnapshot(isAdmin: true, isLoaded: true)),
      (_payload, const PermissionSnapshot()),
      ({..._payload, 'ticket': ''}, _granted),
      ({..._payload, 'type': 'incident_created'}, _granted),
    ]) {
      expect(
        await financeReminderTarget(
          payload,
          current: () => true,
          permissions: () async => permissions,
          api: () => api,
        ),
        isNull,
      );
    }
    expect(api.checks, 0);
  });

  test(
    'Смена пользователя или организации во время проверки закрывает переход',
    () async {
      final api = _Api();
      final other = _Api();
      addTearDown(api.close);
      addTearDown(other.close);
      var current = true;
      var client = api;
      Future<String?> tap() => financeReminderTarget(
        _payload,
        current: () => current,
        permissions: () async => _granted,
        api: () => client,
      );
      api.duringCheck = () => current = false;
      expect(await tap(), isNull);
      current = true;
      api.duringCheck = () => client = other;
      expect(await tap(), isNull);
      expect(other.checks, 0);
    },
  );
}
