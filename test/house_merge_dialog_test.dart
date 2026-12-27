import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/house_merge_dialog.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import 'offline/fake_adapter.dart';

const _route = '/api/v1/management-registry/locations/1/house-merge';
const _oasis = 'г. Махачкала, мкр. Оазис, ул. Красноярская, 37';
const _street = 'г. Махачкала, ул. Красноярская, 37';
const _saved = {
  'primary_id': 2,
  'other_id': 1,
  'primary_number': 'OBa03354',
  'other_number': 'Xyx06488',
  'primary_address': _street,
  'other_address': _oasis,
  'choices': {'total_area': 1, 'floors': 2},
  'values': {'total_area': 3377.7, 'floors': 7},
};
const _data = {
  'token': 'first',
  'cards': [
    {'id': 1, 'name': _oasis, 'gis_number': 'Xyx06488'},
    {'id': 2, 'name': _street, 'gis_number': 'OBa03354'},
  ],
  'fields': [
    {
      'key': 'total_area',
      'label': 'Общая площадь, м²',
      'values': [3377.7, 3688.1],
    },
    {
      'key': 'floors',
      'label': 'Этажность',
      'values': [5, 7],
    },
  ],
};

class _Rights extends PermissionStateNotifier {
  _Rights(this.edit);
  final bool edit;
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.savedLocationRead: true,
      PermissionKey.savedLocationUpdate: edit,
      PermissionKey.managementCompanyRead: true,
    },
  );
  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

void main() {
  late List<bool> results;
  late FakeAdapter api;
  late ProviderContainer scope;
  late _Rights rights;

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> choose(WidgetTester t, String key, int id) =>
      tap(t, find.byKey(ValueKey('merge-$key-$id')));

  bool enabled(WidgetTester t) =>
      t.widget<FilledButton>(find.byType(FilledButton)).onPressed != null;

  Future<void> open(
    WidgetTester t, {
    bool small = false,
    bool offline = false,
    bool edit = true,
    RegistryData data = _data,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = small ? const Size(320, 568) : const Size(1024, 860);
    addTearDown(t.view.reset);
    results = [];
    rights = _Rights(edit);
    api = FakeAdapter()
      ..on('GET', _route, (_) => FakeReply(200, data))
      ..on('POST', _route, (_) => const FakeReply(200, {'ok': true}));
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(fakeDio(api)),
          permissionStateProvider.overrideWith(() => rights),
          isOfflineProvider.overrideWithValue(offline),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                scope = ProviderScope.containerOf(context, listen: false);
                return TextButton(
                  onPressed: () async =>
                      results.add(await showHouseMergeDialog(context, 1)),
                  child: const Text('Открыть'),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tap(t, find.text('Открыть'));
  }

  Finder summary(String field, String text) => find.descendant(
    of: find.byKey(ValueKey('merge-summary-$field')),
    matching: find.text(text),
  );

  testWidgets(
    '320 px · коды и положение можно выбрать отдельно от адреса и проверить до записи',
    (t) async {
      const fias1 = 'aab7ec14-df22-40bb-a5ed-738377cdddc1';
      const fias2 = 'aab7ec14-df22-40bb-a5ed-738377cdddc2';
      const ao = '11098ae4-fb70-43db-a252-b92d33335fb0';
      const title = 'ООО «Стандарт Сервис»';
      final cards = _data['cards'] as List;
      await open(
        t,
        small: true,
        data: {
          ..._data,
          'cards': [
            {
              ...cards.first as Map,
              'company_name': title,
              'basis': 'license_registry',
              'number': '№ 05-242',
            },
            cards.last,
          ],
          'fields': [
            ..._data['fields'] as List,
            {
              'key': 'fias_house_guid',
              'label': 'ФИАС дома',
              'values': [fias1, fias2],
            },
            {
              'key': 'fias_ao_guid',
              'label': 'ФИАС адресного объекта',
              'values': [null, ao],
            },
            {
              'key': 'coordinates',
              'label': 'Координаты',
              'values': ['42.111, 47.222', '42.111, 47.223'],
            },
            {
              'key': 'cadastral_number',
              'label': 'Кадастровый номер',
              'values': ['05:40:123:789', null],
            },
            {
              'key': 'gis_oktmo',
              'label': 'ОКТМО',
              'values': ['82701000', null],
            },
            {
              'key': 'gis_timezone',
              'label': 'Часовой пояс',
              'values': [null, 'UTC+03:00'],
            },
            {
              'key': 'gis_status',
              'label': 'Статус ГИС',
              'values': ['Размещён', null],
            },
          ],
        },
      );
      expect(find.text(fias1), findsOneWidget);
      expect(find.text(fias2), findsOneWidget);
      expect(find.text('Оставить пустым'), findsNWidgets(5));
      expect(summary('fias_ao_guid', ao), findsOneWidget);
      expect(summary('gis_oktmo', '82701000'), findsOneWidget);
      await choose(t, 'primary', 2);
      await tap(t, find.byKey(const ValueKey('merge-next')));
      expect(
        find.byKey(const ValueKey('merge-total_area-1')).hitTestable(),
        findsOneWidget,
      );
      await choose(t, 'total_area', 1);
      await choose(t, 'floors', 2);
      await choose(t, 'fias_house_guid', 2);
      await choose(t, 'gis_status', 2);
      expect(enabled(t), isFalse);
      await choose(t, 'coordinates', 1);
      expect(enabled(t), isTrue);
      await tap(t, find.text('Проверить итог'));
      expect(
        find.text('Что будет в карточке дома').hitTestable(),
        findsOneWidget,
      );
      expect(summary('primary', _street), findsOneWidget);
      expect(summary('primary', 'ГИС № OBa03354'), findsOneWidget);
      expect(
        find.text(
          'Управление по записи ГИС № Xyx06488\n$title · Лицензия № 05-242',
        ),
        findsOneWidget,
      );
      expect(summary('gis_status', 'Нет данных'), findsOneWidget);
      expect(summary('coordinates', '42.111, 47.222'), findsOneWidget);
      expect(summary('fias_house_guid', fias2), findsOneWidget);
      expect(summary('total_area', '3\u00a0377,7'), findsOneWidget);
      await tap(t, find.byKey(const ValueKey('merge-summary-fias_house_guid')));
      expect(
        find.byKey(const ValueKey('merge-fias_house_guid-1')).hitTestable(),
        findsOneWidget,
      );
      await choose(t, 'fias_house_guid', 1);
      expect(summary('fias_house_guid', fias1), findsOneWidget);
      expect(api.requests, hasLength(1));
      await tap(t, find.text('Объединить'));
      expect(api.requests.last.data['primary_id'], 2);
      expect(api.requests.last.data['choices'], {
        'total_area': 1,
        'floors': 2,
        'fias_house_guid': 1,
        'fias_ao_guid': 2,
        'coordinates': 1,
        'cadastral_number': 1,
        'gis_oktmo': 1,
        'gis_timezone': 2,
        'gis_status': 2,
      });
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Сохранённое пустое поле не подменяем заполненным даже при 0 и Нет во второй записи',
    (t) async {
      await open(
        t,
        data: {
          ..._data,
          'merged': {
            ..._saved,
            'choices': {'floors': 1, 'provides_heating': 2},
            'values': {'floors': null, 'provides_heating': false},
          },
          'fields': [
            {
              'key': 'floors',
              'label': 'Этажность',
              'values': [null, 0],
            },
            {
              'key': 'provides_heating',
              'label': 'Отопление',
              'values': [null, false],
            },
          ],
        },
      );
      expect(summary('floors', 'Нет данных'), findsOneWidget);
      expect(summary('provides_heating', 'Нет'), findsOneWidget);
      expect(enabled(t), isFalse);
      await choose(t, 'floors', 2);
      expect(summary('floors', '0'), findsOneWidget);
      await tap(t, find.text('Сохранить изменения'));
      expect(api.requests.last.data['choices'], {
        'floors': 2,
        'provides_heating': 2,
      });
    },
  );

  testWidgets(
    'Изменение ранее выбранного пустого значения после импорта требует нового решения',
    (t) async {
      await open(
        t,
        data: {
          ..._data,
          'merged': {
            ..._saved,
            'choices': {'floors': 1},
            'values': {'floors': null},
            'needs_review': true,
          },
          'fields': [
            {
              'key': 'floors',
              'label': 'Этажность',
              'values': [4, null],
            },
          ],
        },
      );
      expect(find.text('Ранее выбрано · Нет данных'), findsOneWidget);
      await choose(t, 'primary', 1);
      expect(enabled(t), isFalse);
      await choose(t, 'floors', 2);
      expect(enabled(t), isTrue);
      await tap(t, find.text('Сохранить изменения'));
      expect(api.requests.last.data['choices'], {'floors': 2});
    },
  );

  testWidgets(
    'При выборе пустых координат видно, что дом останется без точки на карте',
    (t) async {
      await open(
        t,
        small: true,
        data: {
          ..._data,
          'fields': [
            {
              'key': 'coordinates',
              'label': 'Координаты',
              'values': [null, '42.111, 47.222'],
            },
          ],
        },
      );
      await choose(t, 'primary', 1);
      expect(summary('coordinates', '42.111, 47.222'), findsOneWidget);
      await choose(t, 'coordinates', 1);
      expect(summary('coordinates', 'Без точки на карте'), findsOneWidget);
      await tap(t, find.text('Объединить'));
      expect(api.requests.last.data['choices'], {'coordinates': 1});
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('320 px · основной адрес и каждое различие выбирают отдельно', (
    t,
  ) async {
    await open(t, small: true);
    expect(find.text(_oasis), findsOneWidget);
    expect(find.text(_street), findsOneWidget);
    expect(find.text('3\u00a0377,7'), findsOneWidget);
    expect(find.text('ГИС № OBa03354'), findsNWidgets(3));
    expect(enabled(t), isFalse);
    await choose(t, 'primary', 2);
    await choose(t, 'total_area', 1);
    expect(enabled(t), isFalse);
    await choose(t, 'floors', 2);
    expect(enabled(t), isTrue);
    await tap(t, find.text('Объединить'));
    expect(results, [true]);
    expect(api.calls, ['GET $_route', 'POST $_route']);
    expect(api.requests.last.data, {
      'token': 'first',
      'primary_id': 2,
      'choices': {'total_area': 1, 'floors': 2},
      'undo': false,
    });
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Одинаковые сведения требуют только выбора адреса. Повторный клик не повторяет POST',
    (t) async {
      await open(t, data: {..._data, 'fields': []});
      expect(enabled(t), isFalse);
      await choose(t, 'primary', 1);
      final submit = t
          .widget<FilledButton>(find.byType(FilledButton))
          .onPressed!;
      submit();
      submit();
      await t.pumpAndSettle();
      expect(api.calls, ['GET $_route', 'POST $_route']);
      expect(api.requests.last.data['choices'], isEmpty);
      expect(results, [true]);
    },
  );

  testWidgets(
    'При повторном открытии виден сохранённый выбор, можно изменить его',
    (t) async {
      await open(t, data: {..._data, 'merged': _saved});
      expect(enabled(t), isFalse);
      await choose(t, 'floors', 1);
      expect(enabled(t), isTrue);
      await tap(t, find.text('Сохранить изменения'));
      expect(api.requests.last.data['primary_id'], 2);
      expect(api.requests.last.data['choices'], {'total_area': 1, 'floors': 1});
      expect(results, [true]);
    },
  );

  testWidgets('320 px · отмену объединения нужно подтвердить', (t) async {
    await open(t, small: true, data: {..._data, 'merged': _saved});
    await tap(t, find.text('Отменить объединение'));
    await tap(t, find.text('Оставить как есть'));
    expect(api.calls, ['GET $_route']);
    await tap(t, find.text('Отменить объединение'));
    await tap(t, find.text('Разделить карточки'));
    expect(api.requests.last.data, {
      'token': 'first',
      'primary_id': 2,
      'choices': {},
      'undo': true,
    });
    expect(results, [true]);
    expect(t.takeException(), isNull);
  });

  for (final changed in [true, false]) {
    testWidgets(
      'После новой загрузки нельзя сохранить старый выбор · смена площади $changed',
      (t) async {
        await open(
          t,
          data: {
            ..._data,
            'merged': {
              ..._saved,
              if (changed) 'values': {'total_area': 1200.1, 'floors': 7},
              'needs_review': !changed,
            },
          },
        );
        expect(find.textContaining('Данные изменились'), findsOneWidget);
        if (changed) {
          expect(find.textContaining('1\u00a0200,1'), findsOneWidget);
        }
        await choose(t, 'primary', 2);
        await choose(t, 'floors', 2);
        expect(enabled(t), isFalse);
        await choose(t, 'total_area', 1);
        expect(enabled(t), isTrue);
        await tap(t, find.text('Сохранить изменения'));
        expect(results, [true]);
      },
    );
  }

  testWidgets(
    '320 px · исчезнувшие расхождения требуют подтверждения замены и очистки',
    (t) async {
      await open(
        t,
        small: true,
        data: {
          ..._data,
          'merged': {..._saved, 'needs_review': true},
          'fields': [],
          'previous_fields': [
            {
              'key': 'total_area',
              'label': 'Общая площадь, м²',
              'previous': 3377.7,
              'current': 3688.1,
            },
            {
              'key': 'floors',
              'label': 'Этажность',
              'previous': 7,
              'current': null,
            },
          ],
        },
      );
      expect(find.textContaining('3\u00a0377,7'), findsOneWidget);
      expect(find.textContaining('3\u00a0688,1'), findsOneWidget);
      expect(find.textContaining('Поле будет очищено'), findsOneWidget);
      await choose(t, 'primary', 2);
      expect(enabled(t), isFalse);
      await tap(t, find.byKey(const ValueKey('merge-accept-changes')));
      expect(enabled(t), isTrue);
      await tap(t, find.text('Сохранить изменения'));
      expect(api.requests.last.data['choices'], isEmpty);
      expect(results, [true]);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Новые различия показывают на русском языке без отметки старого выбора',
    (t) async {
      await open(
        t,
        data: {
          ..._data,
          'merged': {
            ..._saved,
            'choices': {},
            'values': {'stove_type': 'electric'},
          },
          'fields': [
            {
              'key': 'stove_type',
              'label': 'Тип плит',
              'values': ['gas', 'electric'],
            },
            {
              'key': 'housing_type',
              'label': 'Тип жилья',
              'values': ['municipal', 'departmental'],
            },
            {
              'key': 'year_built',
              'label': 'Год постройки',
              'values': [2000, 2001],
            },
            {
              'key': 'commissioning_date',
              'label': 'Дата ввода',
              'values': ['2000-01-03', '2001-02-01'],
            },
            {
              'key': 'provides_heating',
              'label': 'Отопление',
              'values': [true, false],
            },
          ],
        },
      );
      for (final caption in [
        'Газовые',
        'Электрические',
        'Муниципальное',
        'Ведомственное',
        '2000',
        '01.02.2001',
        'Да',
        'Нет',
      ]) {
        expect(find.text(caption), findsOneWidget);
      }
      expect(
        find.textContaining('Ранее выбрано · Электрические'),
        findsNothing,
      );
      expect(enabled(t), isFalse);
    },
  );

  testWidgets('409 с причиной блокировки показывает понятное объяснение', (
    t,
  ) async {
    await open(t, data: {..._data, 'fields': []});
    const reason = 'Карточки относятся к разным котельным.';
    api.on('POST', _route, (_) => const FakeReply(409, {'detail': reason}));
    await choose(t, 'primary', 1);
    await tap(t, find.text('Объединить'));
    expect(find.text(reason), findsOneWidget);
    expect(results, isEmpty);
    await tap(t, find.byTooltip('Закрыть'));
    expect(results, [false]);
  });

  testWidgets(
    '409 требует обновления и нового выбора, старый токен не повторяется',
    (t) async {
      await open(t, data: {..._data, 'fields': []});
      api.on('POST', _route, (_) => const FakeReply(409, {'detail': 'stale'}));
      await choose(t, 'primary', 1);
      await tap(t, find.text('Объединить'));
      expect(results, isEmpty);
      expect(find.textContaining('Карточки изменились'), findsOneWidget);
      api.on(
        'GET',
        _route,
        (_) => FakeReply(200, {..._data, 'token': 'second', 'fields': []}),
      );
      api.on('POST', _route, (_) => const FakeReply(200, {}));
      await tap(t, find.text('Обновить данные'));
      expect(enabled(t), isFalse);
      await choose(t, 'primary', 2);
      await tap(t, find.text('Объединить'));
      expect(api.requests.last.data['token'], 'second');
      expect(results, [true]);
    },
  );

  for (final offline in [true, false]) {
    testWidgets(
      'Без доступа к изменению или без связи запросов нет · офлайн $offline',
      (t) async {
        await open(t, offline: offline, edit: offline);
        expect(api.calls, isEmpty);
        expect(results, [false]);
      },
    );
  }

  for (final orgChange in [true, false]) {
    testWidgets(
      'После смены прав или организации данные скрываются · смена организации $orgChange',
      (t) async {
        await open(t, data: {..._data, 'fields': []});
        await choose(t, 'primary', 2);
        final submit = t
            .widget<FilledButton>(find.byType(FilledButton))
            .onPressed!;
        if (orgChange) {
          scope.read(currentOrganizationProvider.notifier).set(99);
        } else {
          rights.revoke();
        }
        submit();
        await t.pumpAndSettle();
        expect(find.text(_street), findsNothing);
        expect(api.calls, ['GET $_route']);
        await tap(t, find.byTooltip('Закрыть'));
        expect(results, [false]);
      },
    );
  }
}
