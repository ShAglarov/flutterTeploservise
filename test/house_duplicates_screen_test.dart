import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/house_duplicates_screen.dart';
import 'package:teploservice_flutter/management_registry/map_navigation.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import 'offline/fake_adapter.dart';

const _root = '/api/v1/management-registry';
const _route = '$_root/house-duplicates';
const _local = '$_route/1/2';
const _linked = '$_root/locations/1/house-merge';
const _classify = '$_local/classification';
const _first = 'г. Махачкала, мкр. Оазис, ул. Красноярская, 37';
const _second = 'г. Махачкала, ул. Красноярская, 37';
const _cards = [
  {
    'id': 1,
    'name': _first,
    'gis_number': 'Хух06488',
    'area': 3377.7,
    'cadastre': '05:40:123:789',
  },
  {
    'id': 2,
    'name': _second,
    'gis_number': 'Ова03354',
    'area': 3688.1,
    'company': 'ООО «Стандарт Сервис»',
  },
];

RegistryData _pair(String status, {bool local = true}) => {
  'cards': _cards,
  'token': 'current',
  'local_only': local,
  'status': status,
  'reason': 'Совпадают улица и номер дома.',
  'warning': status == 'blocked' ? 'Кадастровые номера различаются.' : '',
  'differences': 1,
  if (status == 'review' || status == 'merged') ...{
    'primary_id': 2,
    'area': 3377.7,
  },
};

FakeReply _ok(List<RegistryData> pairs) =>
    FakeReply(200, {'scanned': 2114, 'items': pairs});

class _Rights extends PermissionStateNotifier {
  _Rights(this.read, this.edit);
  final bool read, edit;
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.savedLocationRead: true,
      PermissionKey.managementCompanyRead: read,
      PermissionKey.savedLocationUpdate: edit,
    },
  );
  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

void main() {
  late FakeAdapter api;
  late ProviderContainer scope;
  late _Rights rights;
  late FakeReply reply;

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> open(
    WidgetTester t, {
    String status = 'candidate',
    bool local = true,
    bool read = true,
    bool edit = true,
    bool offline = false,
    bool map = false,
    Size size = const Size(629, 868),
    FakeReply? data,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    reply = data ?? _ok([_pair(status, local: local)]);
    rights = _Rights(read, edit);
    api = FakeAdapter()
      ..on('GET', _route, (_) => reply)
      ..on('POST', _classify, (req) {
        reply = _ok([
          _pair(req.data['dismiss'] == true ? 'dismissed' : 'candidate'),
        ]);
        return const FakeReply(200, {'ok': true});
      });
    for (final preview in [_local, _linked]) {
      api.on(
        'GET',
        preview,
        (_) => FakeReply(200, {
          'cards': _cards,
          'fields': [],
          'token': 'preview',
          'local_only': local,
        }),
      );
      api.on('POST', preview, (_) {
        reply = _ok([_pair('merged', local: local)]);
        return const FakeReply(200, {'ok': true});
      });
    }
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(fakeDio(api)),
          permissionStateProvider.overrideWith(() => rights),
          isOfflineProvider.overrideWithValue(offline),
          if (map)
            registryMapTargetProvider.overrideWithValue(
              RegistryMapTarget()..show = (_) => true,
            ),
        ],
        child: const MaterialApp(home: HouseDuplicatesScreen()),
      ),
    );
    await t.pumpAndSettle();
    scope = ProviderScope.containerOf(
      t.element(find.byType(HouseDuplicatesScreen)),
      listen: false,
    );
    expect(t.takeException(), isNull);
  }

  testWidgets('629 px · обе карточки, источник и локальный поиск', (t) async {
    await open(t, map: true);
    expect(find.text('Проверено МКД · 2\u00a0114'), findsOneWidget);
    expect(find.text(_first), findsOneWidget);
    expect(find.text(_second), findsOneWidget);
    expect(find.textContaining('3\u00a0377,7'), findsOneWidget);
    expect(find.byTooltip('Открыть на карте'), findsNWidgets(2));
    expect(
      t.getTopLeft(find.text(_first)).dy,
      t.getTopLeft(find.text(_second)).dy,
    );
    for (final query in [
      'оазис',
      'ОВА03354',
      'Стандарт Сервис',
      '05:40:123:789',
      'красноярская 37',
    ]) {
      await t.enterText(find.byType(TextField), query);
      await t.pumpAndSettle();
      expect(find.text(_first), findsOneWidget);
    }
    await t.enterText(find.byType(TextField), 'несуществующий');
    await t.pumpAndSettle();
    expect(find.text(_first), findsNothing);
    await tap(t, find.text('Сбросить фильтры'));
    expect(find.text(_second), findsOneWidget);
    expect(api.calls, ['GET $_route']);
  });

  testWidgets('Все пары доступны, сначала те, что требуют решения', (t) async {
    await open(
      t,
      data: _ok([
        {
          ..._pair('merged'),
          'cards': [
            {'id': 3, 'name': 'Мира, 2'},
            {'id': 4, 'name': 'ул. Мира, д. 2'},
          ],
        },
        _pair('candidate'),
      ]),
    );
    expect(
      t.getTopLeft(find.text(_first)).dy,
      lessThan(t.getTopLeft(find.text('Мира, 2')).dy),
    );
    await tap(t, find.text('Все пары · 2').first);
    await tap(t, find.text('Объединены · 1').last);
    expect(find.text(_first), findsNothing);
    expect(find.text('Мира, 2'), findsOneWidget);
    expect(find.text('Изменить выбор'), findsOneWidget);
    expect(find.byTooltip('Открыть на карте'), findsNothing);
    expect(api.calls, ['GET $_route']);
  });

  testWidgets('320 px · отклонить пару и вернуть после подтверждения', (
    t,
  ) async {
    await open(t, size: const Size(320, 568));
    expect(
      t.getTopLeft(find.text(_first)).dy,
      lessThan(t.getTopLeft(find.text(_second)).dy),
    );
    await tap(t, find.text('Разные дома'));
    await tap(t, find.text('Отмена'));
    expect(api.calls, ['GET $_route']);
    await tap(t, find.text('Разные дома'));
    await tap(t, find.text('Да, разные дома'));
    expect(api.calls, ['GET $_route', 'POST $_classify', 'GET $_route']);
    expect(api.requests[1].data, {'token': 'current', 'dismiss': true});
    expect(find.text('Сравнить карточки'), findsNothing);
    await tap(t, find.text('Вернуть на проверку'));
    await tap(t, find.text('Вернуть'));
    expect(api.requests[3].data, {'token': 'current', 'dismiss': false});
    expect(find.text('Сравнить карточки'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final local in [true, false]) {
    testWidgets('Сравнение с правильной парой · локальная $local', (t) async {
      await open(t, status: local ? 'candidate' : 'linked', local: local);
      if (!local) expect(find.text('Разные дома'), findsNothing);
      await tap(t, find.text(local ? 'Сравнить карточки' : 'Выбрать данные'));
      expect(api.calls, ['GET $_route', 'GET ${local ? _local : _linked}']);
      await tap(t, find.byKey(const ValueKey('merge-primary-2')));
      if (local) {
        await tap(t, find.byKey(const ValueKey('merge-confirm-same')));
      }
      await tap(t, find.text('Объединить'));
      expect(api.calls, [
        'GET $_route',
        'GET ${local ? _local : _linked}',
        'POST ${local ? _local : _linked}',
        'GET $_route',
      ]);
      expect(find.text('Основная карточка'), findsOneWidget);
      expect(find.text('Изменить выбор'), findsOneWidget);
    });
  }

  testWidgets('Разные кадастровые номера требуют отдельного подтверждения', (
    t,
  ) async {
    await open(t, size: const Size(320, 568));
    api.on(
      'GET',
      _local,
      (_) => FakeReply(200, {
        'cards': [
          _cards.first,
          {..._cards.last, 'cadastre': '05:40:123:790'},
        ],
        'fields': [],
        'warning': 'Кадастровые номера различаются.',
        'token': 'check-cadastre',
      }),
    );
    await tap(t, find.text('Сравнить карточки'));
    await tap(t, find.byKey(const ValueKey('merge-primary-1')));
    await tap(t, find.byKey(const ValueKey('merge-confirm-same')));
    final save = find.widgetWithText(FilledButton, 'Объединить');
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    expect(api.calls, ['GET $_route', 'GET $_local']);
    await tap(t, find.byKey(const ValueKey('merge-confirm-cadastre')));
    expect(t.widget<FilledButton>(save).onPressed, isNotNull);
    await tap(t, save);
    expect(api.requests[2].data, {
      'confirm_same_house': true,
      'confirm_cadastre': true,
      'token': 'check-cadastre',
      'primary_id': 1,
      'choices': {},
      'undo': false,
    });
    expect(find.text('Изменить выбор'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('После изменения привязки можно только отменить объединение', (
    t,
  ) async {
    await open(t, status: 'review');
    api.on(
      'GET',
      _local,
      (_) => const FakeReply(200, {
        'cards': _cards,
        'fields': [],
        'warning': 'Прежнее объединение приостановлено.',
        'token': 'only-undo',
        'undo_only': true,
        'merged': {
          'primary_id': 2,
          'other_id': 1,
          'primary_address': _second,
          'other_address': _first,
          'primary_number': 'Ова03354',
          'other_number': 'Хух06488',
          'values': {},
          'choices': {},
        },
      }),
    );
    api.on('POST', _local, (_) {
      reply = _ok([_pair('candidate')]);
      return const FakeReply(200, {'merged': null});
    });
    await tap(t, find.text('Проверить данные'));
    expect(find.text('Прежнее объединение приостановлено.'), findsOneWidget);
    expect(find.text('Сохранить изменения'), findsNothing);
    expect(find.byKey(const ValueKey('merge-confirm-same')), findsNothing);
    await tap(t, find.text('Отменить объединение'));
    await tap(t, find.text('Разделить карточки'));
    expect(api.requests[2].data, {
      'token': 'only-undo',
      'primary_id': 2,
      'choices': {},
      'undo': true,
    });
    expect(api.calls, [
      'GET $_route',
      'GET $_local',
      'POST $_local',
      'GET $_route',
    ]);
    expect(find.text('Сравнить карточки'), findsOneWidget);
  });

  testWidgets('Объединение заблокировано с объяснением, 409 обновляет данные', (
    t,
  ) async {
    await open(t, status: 'blocked');
    expect(find.text('Кадастровые номера различаются.'), findsOneWidget);
    expect(find.text('Сравнить карточки'), findsNothing);
    api.on('POST', _classify, (_) => const FakeReply(409, {}));
    reply = _ok([_pair('review')]);
    await tap(t, find.text('Разные дома'));
    await tap(t, find.text('Да, разные дома'));
    expect(find.textContaining('Карточки изменились'), findsOneWidget);
    expect(find.text('Проверить данные'), findsOneWidget);
    expect(api.calls, ['GET $_route', 'POST $_classify', 'GET $_route']);
  });

  testWidgets(
    'Ошибка 502 позволяет повторить, пустой ответ отличим от ошибки',
    (t) async {
      await open(t, data: const FakeReply(502, {}));
      expect(find.textContaining('Не удалось загрузить'), findsOneWidget);
      reply = _ok([]);
      await tap(t, find.text('Повторить'));
      expect(find.text('Похожих пар домов не найдено'), findsOneWidget);
      reply = _ok([_pair('review')]);
      await tap(t, find.byTooltip('Обновить список'));
      expect(find.text('Проверить данные'), findsOneWidget);
    },
  );

  testWidgets('Читатель видит пару без действий', (t) async {
    await open(t, edit: false);
    expect(find.text(_first), findsOneWidget);
    expect(find.text('Сравнить карточки'), findsNothing);
    expect(find.text('Разные дома'), findsNothing);
    expect(find.textContaining('Только просмотр'), findsOneWidget);
  });

  for (final offline in [true, false]) {
    testWidgets(
      'Без права чтения или без связи запросов нет · офлайн $offline',
      (t) async {
        await open(t, read: offline, offline: offline);
        expect(api.calls, isEmpty);
        expect(find.text(_first), findsNothing);
      },
    );
  }

  for (final changeOrg in [true, false]) {
    testWidgets(
      'Скрыть сведения и отменить подтверждение · смена организации $changeOrg',
      (t) async {
        await open(t);
        await t.enterText(find.byType(TextField), 'Оазис');
        await tap(t, find.text('Разные дома'));
        reply = _ok([]);
        if (changeOrg) {
          scope.read(currentOrganizationProvider.notifier).set(99);
        } else {
          rights.revoke();
        }
        await t.pumpAndSettle();
        expect(find.textContaining(_first), findsNothing);
        expect(find.textContaining('Оазис'), findsNothing);
        expect(find.text('Да, разные дома'), findsNothing);
        expect(api.calls.where((v) => v.startsWith('POST')), isEmpty);
        await tap(t, find.text('Закрыть'));
      },
    );
  }
}
