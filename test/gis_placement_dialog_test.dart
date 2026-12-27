import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/gis_placement_dialog.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import 'offline/fake_adapter.dart';

const _route = '/api/v1/management-registry/locations/128/gis-placement';
const _address =
    '367030, Республика Дагестан, город Махачкала, улица Ирчи Казака, дом 128в';
const RegistryData _row = {
  'location_id': 128,
  'address': _address,
  'gis_number': 'ОуВ06801',
  'token': 'v1',
  'manual': null,
};
const RegistryData _gis = {
  'location_id': 128,
  'gis_number': 'ОуВ06801',
  'gis_placement': 'placed',
  'gis_placement_source': 'export',
  'gis_placement_date': '2026-12-21',
  'gis_only_association': true,
  'gis_company_name': 'ТСН «Звезда Востока»',
};

RegistryData _manual(String action) => {
  ..._row,
  'token': 'v2',
  'manual': action == 'reset'
      ? null
      : {'action': action, 'created_at': '2026-12-22T21:15:00+00:00'},
};

class _Rights extends PermissionStateNotifier {
  _Rights(this.write);
  final bool write;

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.managementCompanyRead: true,
      PermissionKey.savedLocationRead: true,
      PermissionKey.savedLocationUpdate: write,
    },
  );

  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

void main() {
  late FakeAdapter api;
  late _Rights rights;
  late ProviderContainer scope;
  bool? result;

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  Future<void> open(
    WidgetTester t, {
    RegistryData gis = _gis,
    FakeReply response = const FakeReply(200, _row),
    bool offline = false,
    bool write = true,
    bool narrow = false,
  }) async {
    result = null;
    rights = _Rights(write);
    api = FakeAdapter()
      ..on('GET', _route, (_) => response)
      ..on(
        'POST',
        _route,
        (req) => FakeReply(200, _manual(req.data['action'])),
      );
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = narrow ? const Size(320, 480) : const Size(560, 780);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(fakeDio(api)),
          permissionStateProvider.overrideWith(() => rights),
          isOfflineProvider.overrideWithValue(offline),
        ],
        child: MaterialApp(
          theme: narrow ? ThemeData.dark() : ThemeData.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(narrow ? 1.3 : 1)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showGisPlacementDialog(context, 128, gis);
                },
                child: const Text('Открыть'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    scope = ProviderScope.containerOf(
      t.element(find.text('Открыть')),
      listen: false,
    );
    await tap(t, find.text('Открыть'));
  }

  testWidgets(
    'Ирчи Казака, 128в · меняется только наличие карточки на портале',
    (t) async {
      await open(t);
      for (final text in [
        _address,
        'ГИС № ОуВ06801',
        'Дом размещён в ГИС ЖКХ',
        'Выгрузка ГИС ЖКХ · 21.12.2026',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      expect(find.textContaining('лиценз'), findsNothing);
      expect(find.text('По данным выгрузки'), findsNothing);
      expect(
        t.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tap(t, find.text('Дом не размещён'));
      expect(api.calls, ['GET $_route']);
      await tap(t, find.text('Сохранить'));
      expect(result, isTrue);
      expect(api.calls, ['GET $_route', 'POST $_route']);
      expect(api.requests.last.data, {'token': 'v1', 'action': 'absent'});
    },
  );

  testWidgets(
    'Ручное размещение возможно без УК, даже если раньше стояло «нет»',
    (t) async {
      await open(
        t,
        response: FakeReply(200, _manual('absent')),
        gis: {..._gis, 'gis_missing': true, 'gis_company_name': ''},
      );
      expect(find.text('Дом не размещён в ГИС ЖКХ'), findsOneWidget);
      expect(find.textContaining('23.12.2026 · 00:15 мск'), findsOneWidget);
      await tap(t, find.text('Дом размещён'));
      await tap(t, find.text('Сохранить'));
      expect(api.requests.last.data, {'token': 'v2', 'action': 'placed'});
      expect(result, isTrue);
    },
  );

  testWidgets('320 px · тёмная тема, крупный шрифт и возврат к выгрузке', (
    t,
  ) async {
    await open(t, response: FakeReply(200, _manual('placed')), narrow: true);
    await tap(t, find.text('По данным выгрузки'));
    await tap(t, find.text('Снять отметку'));
    expect(result, isTrue);
    expect(api.requests.last.data, {'token': 'v2', 'action': 'reset'});
  });

  testWidgets('При отсутствии сведений не выставляет отсутствие дома', (
    t,
  ) async {
    await open(t, gis: const {'status': 'missing', 'gis_missing': true});
    expect(find.text('Размещение дома не проверено'), findsOneWidget);
    await tap(t, find.text('Дом размещён'));
    await tap(t, find.byTooltip('Закрыть'));
    expect(result, isFalse);
    expect(api.calls, ['GET $_route']);
  });

  testWidgets('409 требует актуальный токен и повторный выбор', (t) async {
    await open(t);
    api.on('POST', _route, (_) => const FakeReply(409));
    await tap(t, find.text('Дом размещён'));
    await tap(t, find.text('Сохранить'));
    expect(find.textContaining('Сведения изменились'), findsOneWidget);
    expect(find.text('Сохранить'), findsNothing);
    api.on('GET', _route, (_) => FakeReply(200, _manual('absent')));
    await tap(t, find.text('Обновить данные'));
    expect(find.text('Дом не размещён в ГИС ЖКХ'), findsOneWidget);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    api.on('POST', _route, (_) => FakeReply(200, _manual('placed')));
    await tap(t, find.text('Дом размещён'));
    await tap(t, find.text('Сохранить'));
    expect(api.requests.last.data, {'token': 'v2', 'action': 'placed'});
  });

  testWidgets('Сбой POST не выдаётся за успешно сохранённую отметку', (
    t,
  ) async {
    await open(t);
    api.on('POST', _route, (_) => const FakeReply(200, {'ok': true}));
    await tap(t, find.text('Дом размещён'));
    await tap(t, find.text('Сохранить'));
    expect(find.textContaining('Сервер не подтвердил'), findsOneWidget);
    expect(result, isNull);
  });

  for (final code in [404, 405]) {
    testWidgets('Старый API $code · не меняет дом и не отправляет PUT', (
      t,
    ) async {
      await open(t, response: FakeReply(code));
      expect(find.textContaining('Сервер не поддерживает'), findsOneWidget);
      expect(find.text('Сохранить'), findsNothing);
      expect(api.calls, ['GET $_route']);
    });
  }

  testWidgets('Чужую карточку с сервера нельзя просмотреть или сохранить', (
    t,
  ) async {
    await open(t, response: FakeReply(200, {..._row, 'location_id': 999}));
    expect(find.text(_address), findsNothing);
    expect(find.text('Сохранить'), findsNothing);
    expect(api.calls, ['GET $_route']);
  });

  testWidgets(
    'Снятая другим сотрудником отметка отсутствия не появится заново',
    (t) async {
      await open(
        t,
        gis: {
          ..._gis,
          'gis_placement': 'absent',
          'gis_placement_source': 'manual',
        },
      );
      expect(find.text('Дом не размещён в ГИС ЖКХ'), findsNothing);
      expect(find.text('Размещение дома не проверено'), findsOneWidget);
      expect(find.text('По данным выгрузки'), findsNothing);
    },
  );

  testWidgets('Карточка, для которой сервер запретил отметку, не открывается', (
    t,
  ) async {
    await open(t, gis: {..._gis, 'can_set_gis_placement': false});
    expect(result, isFalse);
    expect(api.calls, isEmpty);
  });

  for (final mode in ['offline', 'read', 'wrong']) {
    testWidgets('$mode · диалог не открывается и запросов нет', (t) async {
      await open(
        t,
        offline: mode == 'offline',
        write: mode != 'read',
        gis: mode == 'wrong' ? {..._gis, 'location_id': 999} : _gis,
      );
      expect(result, isFalse);
      expect(api.calls, isEmpty);
    });
  }

  for (final mode in ['tenant', 'revoke']) {
    testWidgets(
      '$mode · открытый диалог скрывает данные и блокирует сохранение',
      (t) async {
        await open(t);
        await tap(t, find.text('Дом размещён'));
        if (mode == 'tenant') {
          scope.read(currentOrganizationProvider.notifier).set(99);
        } else {
          rights.revoke();
        }
        await t.pumpAndSettle();
        expect(find.text(_address), findsNothing);
        expect(find.text('Сохранить'), findsNothing);
        expect(api.calls, ['GET $_route']);
      },
    );
  }
}
