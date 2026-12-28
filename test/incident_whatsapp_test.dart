import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/widgets/incident_detail/incident_whatsapp.dart';

import 'incident_whatsapp_test_binding.dart';
import 'offline/fake_adapter.dart';

const _path = '/api/v1/incidents/42/whatsapp';
const _add = 'Выбрать из диалогов WhatsApp';
const _addGroup = 'Подключить группу WhatsApp';
const _addResident = 'Прикрепить жильца';
const _addNumber = 'Подключить номер WhatsApp';
const _wa = Key('incident_whatsapp');
const _global = Key('whatsapp_sync');
const _single = Key('whatsapp_participant_3');
const _group = {
  'id': 3,
  'name': 'Победы 27',
  'kind': 'group',
  'enabled': true,
  'group_id': 9,
};
const _contact = {
  'id': 3,
  'name': 'Елена',
  'kind': 'phone',
  'enabled': true,
  'phone': '+79991234567',
};

FakeReply _state({
  bool enabled = true,
  bool manage = true,
  bool residents = true,
  bool closed = false,
  Map<String, Object>? participant,
}) => FakeReply(200, {
  'enabled': enabled,
  'can_manage': manage,
  'can_search_residents': residents && manage,
  'closed': closed,
  'active_count': !closed && enabled && participant?['enabled'] == true ? 1 : 0,
  'participants': [?participant],
});

void main() {
  installIncidentWhatsappTestBinding();
  late FakeAdapter api;
  setUp(() {
    api = FakeAdapter();
    api.on('GET', _path, (_) => _state());
    api.on(
      'GET',
      '/api/v1/whatsapp/dialogs',
      (_) => const FakeReply(200, {
        'items': [
          {'id': 8, 'phone': '+79991234567', 'contact_name': 'Елена'},
        ],
      }),
    );
    api.on(
      'GET',
      '/api/v1/whatsapp/groups',
      (_) => const FakeReply(200, {
        'items': [
          {'id': 9, 'subject': 'Победы 27', 'monitoring_enabled': false},
          {'id': 10, 'subject': 'Ленина 8', 'monitoring_enabled': true},
        ],
      }),
    );
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> open(
    WidgetTester tester, {
    bool offline = false,
    bool read = true,
    bool manage = true,
    bool residents = true,
  }) async {
    final dio = fakeDio(api);
    addTearDown(dio.close);
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          currentOrganizationProvider.overrideWithBuild((_, _) => 1),
          permissionStateProvider.overrideWithBuild(
            (_, _) => PermissionSnapshot(
              isLoaded: true,
              permissions: {
                PermissionKey.incidentRead: true,
                PermissionKey.incidentCommentRead: read,
                PermissionKey.incidentCommentCreate: true,
                PermissionKey.incidentUpdate: true,
                PermissionKey.announcementRead: manage,
                PermissionKey.announcementCreate: true,
                PermissionKey.residentRead: residents,
              },
            ),
          ),
          isOfflineProvider.overrideWithValue(offline),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: Center(child: IncidentWhatsappButton(incidentId: 42)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (read && !offline) await tap(tester, find.byKey(_wa));
  }

  testWidgets('Выбор группы без мониторинга, оба тумблера и открепление', (
    tester,
  ) async {
    api.on('POST', '$_path/participants', (_) => _state(participant: _group));
    api.on(
      'PATCH',
      _path,
      (request) =>
          _state(enabled: request.data['enabled'], participant: _group),
    );
    api.on(
      'PATCH',
      '$_path/participants/3',
      (request) =>
          _state(participant: {..._group, 'enabled': request.data['enabled']}),
    );
    api.on('DELETE', '$_path/participants/3', (_) => _state());
    await open(tester);
    expect(api.requests.first.extra[offlineNoStoreExtraKey], isTrue);
    expect(api.requests.first.extra[offlineSkipFallbackExtraKey], isTrue);
    await tap(tester, find.text(_addGroup));
    expect(find.text('Ленина 8'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'победы');
    await tester.pumpAndSettle();
    expect(find.text('Ленина 8'), findsNothing);
    await tap(tester, find.text('Победы 27'));
    expect(find.textContaining('адрес неизвестен — телефон'), findsOneWidget);
    await tap(tester, find.text('Подключить'));
    expect(api.requests.last.data, {'group_id': 9});
    expect(find.textContaining('Активных 1'), findsOneWidget);
    await tap(tester, find.byKey(_global));
    expect(api.requests.last.data, {'enabled': false});
    expect(find.textContaining('остановлен в обе стороны'), findsOneWidget);
    expect(tester.widget<Switch>(find.byKey(_single)).value, isTrue);
    await tap(tester, find.byKey(_global));
    expect(api.requests.last.data, {'enabled': true});
    await tap(tester, find.byKey(_single));
    expect(api.requests.last.data, {'enabled': false});
    expect(tester.widget<Switch>(find.byKey(_single)).value, isFalse);
    await tap(tester, find.byTooltip('Открепить'));
    await tap(tester, find.text('Открепить'));
    expect(api.calls.last, 'DELETE $_path/participants/3');
    expect(find.text('Победы 27'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Загрузка групп с рабочего WhatsApp даже при пустом списке', (
    tester,
  ) async {
    api.on(
      'GET',
      '/api/v1/whatsapp/groups',
      (_) => const FakeReply(200, {'items': []}),
    );
    api.on(
      'POST',
      '/api/v1/whatsapp/groups/sync',
      (_) => const FakeReply(200, {
        'items': [
          {'id': 9, 'subject': 'Победы 27', 'monitoring_enabled': false},
        ],
      }),
    );
    await open(tester);
    await tap(tester, find.text(_addGroup));
    expect(find.text('Ничего не найдено'), findsOneWidget);
    await tap(tester, find.text('Обновить группы из WhatsApp'));
    expect(api.calls.last, 'POST /api/v1/whatsapp/groups/sync');
    expect(find.text('Победы 27'), findsOneWidget);
  });

  testWidgets('Жилец из базы по адресу, ФИО и телефону, защита от дубля', (
    tester,
  ) async {
    api.on(
      'GET',
      '$_path/residents',
      (_) => const FakeReply(200, {
        'items': [
          {
            'id': 58,
            'name': 'Елена Петрова',
            'phone': '+79991234567',
            'address': 'Победы 27',
            'apartment': '14',
          },
        ],
      }),
    );
    api.on(
      'POST',
      '$_path/participants',
      (_) => _state(
        participant: {
          ..._contact,
          'type': 'user',
          'resident_id': 58,
          'name': 'Дом 27, кв. 14',
        },
      ),
    );
    await open(tester);
    await tap(tester, find.text(_addResident));
    for (final search in ['Победы 27', 'Петрова', '9991234567']) {
      await tester.enterText(find.byType(TextField), search);
      await tester.pumpAndSettle();
      expect(api.requests.last.queryParameters, containsPair('search', search));
      expect(api.requests.last.extra[offlineNoStoreExtraKey], isTrue);
    }
    expect(find.textContaining('Победы 27, кв. 14'), findsOneWidget);
    await tap(tester, find.text('Елена Петрова'));
    await tap(tester, find.text('Подключить'));
    expect(api.requests.last.data, {'resident_id': 58});
    expect(find.text('Дом 27, кв. 14'), findsOneWidget);
    await tap(tester, find.text(_add));
    expect(
      tester.widget<ListTile>(find.widgetWithText(ListTile, 'Елена')).enabled,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Закрытый инцидент приостанавливает обмен, сохраняет настройки', (
    tester,
  ) async {
    api.on('GET', _path, (_) => _state(closed: true, participant: _contact));
    await open(tester);
    expect(find.text('WhatsApp · Пауза'), findsOneWidget);
    expect(find.textContaining('Обмен приостановлен'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byKey(_global)).value, isTrue);
    expect(tester.widget<Switch>(find.byKey(_single)).value, isTrue);
    expect(find.textContaining('Активных 1'), findsNothing);
  });

  testWidgets('Поиск среди всех диалогов, добавление и ошибка доставки', (
    tester,
  ) async {
    api.on(
      'POST',
      '$_path/participants',
      (_) => _state(participant: {..._contact, 'last_error': 'Не доставлено'}),
    );
    await open(tester);
    await tap(tester, find.text(_add));
    await tester.enterText(find.byType(TextField), 'Елена');
    await tester.pumpAndSettle();
    expect(api.requests.last.queryParameters, containsPair('filter', 'all'));
    expect(
      api.requests.last.queryParameters,
      containsPair('residents_only', false),
    );
    expect(api.requests.last.queryParameters, containsPair('search', 'Елена'));
    await tap(tester, find.widgetWithText(ListTile, 'Елена'));
    await tap(tester, find.text('Подключить'));
    expect(api.requests.last.data, {'conversation_id': 8});
    expect(find.text('Не доставлено'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Телефон мастера без карточки жильца и без диалога', (
    tester,
  ) async {
    api.on(
      'POST',
      '$_path/participants',
      (_) => _state(
        participant: {
          ..._contact,
          'name': 'Мастер по лифтам',
          'phone': '+79882088888',
        },
      ),
    );
    await open(tester);
    await tap(tester, find.text(_addNumber));
    final field = find.byType(TextField).first;
    final phone = tester.widget<TextField>(field).controller!;
    Future<void> type(String text) async {
      for (final digit in text.split('')) {
        await tester.enterText(field, '${phone.text}$digit');
        await tester.pump();
        expect(phone.selection.end, phone.text.length);
      }
    }

    await type('+79');
    expect(phone.text, '+7 (9');
    await type('882088888');
    expect(phone.text, '+7 (988) 208-88-88');
    for (final start in ['988', '8988', '7988']) {
      await tester.enterText(field, '');
      await type(start);
      expect(phone.text, '+7 (988');
      await type('208888');
      await tap(tester, find.text('Добавить номер'));
      expect(find.text('Укажите полный номер телефона'), findsOneWidget);
      await type('8');
      expect(phone.text, '+7 (988) 208-88-88');
    }
    for (final pasted in ['8 (988) 208-88-88', '+79882088888', '9882088888']) {
      await tester.enterText(field, '');
      await tester.enterText(field, pasted);
      expect(phone.text, '+7 (988) 208-88-88');
    }
    await tester.enterText(find.byType(TextField).last, 'Мастер по лифтам');
    await tap(tester, find.text('Добавить номер'));
    await tap(tester, find.text('Подключить'));
    expect(api.requests.last.data, {
      'phone': '+79882088888',
      'name': 'Мастер по лифтам',
    });
    expect(find.text('Мастер по лифтам'), findsOneWidget);
    expect(
      api.calls.where((path) => path.contains('/whatsapp/dialogs')),
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Слишком длинные номера не обрезаются и не отправляются', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, find.text(_addNumber));
    final field = find.byType(TextField).first;
    for (final raw in [
      '+798837633450',
      '898837633450',
      '98837633450',
      '+7 (988) 376-33-45 доб. 34',
    ]) {
      await tester.enterText(field, raw);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, raw);
      await tap(tester, find.text('Добавить номер'));
      expect(find.text('Слишком много цифр в номере'), findsOneWidget);
      expect(find.text('Подключить'), findsNothing);
    }
    expect(api.calls.any((path) => path.startsWith('POST')), isFalse);
    await tester.enterText(field, '+79883763345');
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(field).controller!.text,
      '+7 (988) 376-33-45',
    );
    expect(find.text('Слишком много цифр в номере'), findsNothing);
  });

  testWidgets('Ручной ввод без имени и отказ получателя от сообщений', (
    tester,
  ) async {
    const message = 'Получатель отказался от сообщений WhatsApp.';
    api.on(
      'POST',
      '$_path/participants',
      (_) => const FakeReply(409, {'detail': message}),
    );
    await open(tester);
    await tap(tester, find.text(_addNumber));
    await tap(tester, find.text('Добавить номер'));
    expect(find.text('Укажите полный номер телефона'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '8 (999) 123-45-67');
    await tap(tester, find.text('Добавить номер'));
    await tap(tester, find.text('Подключить'));
    expect(api.requests.last.data, {'phone': '+79991234567'});
    expect(find.text(message), findsOneWidget);
    expect(find.byKey(_single), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final offline in [true, false]) {
    testWidgets('Нет запросов ${offline ? 'офлайн' : 'без права чтения'}', (
      tester,
    ) async {
      await open(tester, offline: offline, read: offline);
      expect(find.byKey(_wa), findsNothing);
      expect(api.requests, isEmpty);
    });
  }

  for (final server in [true, false]) {
    testWidgets('Поиск жильцов закрыт без прав, сервер = $server', (
      tester,
    ) async {
      api.on('GET', _path, (_) => _state(residents: !server));
      await open(tester, residents: server);
      expect(find.text(_addResident), findsNothing);
      expect(find.text(_addNumber), findsOneWidget);
      expect(find.text(_addGroup), findsOneWidget);
    });
    testWidgets(
      'Только статус, если нет прав ${server ? 'на сервере' : 'на устройстве'}',
      (tester) async {
        api.on(
          'GET',
          _path,
          (_) => _state(manage: !server, participant: _contact),
        );
        await open(tester, manage: server);
        expect(find.textContaining('Активных 1'), findsOneWidget);
        expect(find.text('Елена'), findsNothing);
        expect(find.text(_add), findsNothing);
        expect(find.text(_addNumber), findsNothing);
        expect(
          tester.widget<SwitchListTile>(find.byKey(_global)).onChanged,
          isNull,
        );
      },
    );
  }
}
