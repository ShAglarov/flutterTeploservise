import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/management_registry/map_registry.dart';
import 'package:teploservice_flutter/management_registry/registry_map_filter.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/models/location_models.dart';

RegistryData row(int id, {String status = 'match'}) => {
  'location_id': id,
  'company_id': 400 + id,
  'company_name': 'УК $id',
  'revision': 1,
  'basis': 'competition',
  'gis': {'status': status},
};

RegistryData page(
  List<RegistryData> items, {
  int offset = 0,
  int total = 2,
  List<int> deleted = const [],
  String mode = 'delta',
}) => {
  'date': '2026-12-26',
  'revision': 2,
  'cursor': 'fixed',
  'local_revision': 9,
  'mode': mode,
  'offset': offset,
  'total': total,
  'deleted_ids': deleted,
  'has_more': offset + items.length < total,
  'items': items,
};

final prior = <String, dynamic>{
  'date': '2026-12-24',
  'revision': 1,
  'cursor': 'prior',
  'items': [row(1), row(2), row(3)],
};

class _Identity extends OfflineIdentityNotifier {
  @override
  OfflineIdentity build() => (user: 1, org: 1, suffix: 'u1', folder: 'org1');
}

void main() {
  test('Очередь старого клиента передаёт правку дома без прежней УК', () {
    final payload = {
      'name': 'Мира, 31',
      'latitude': 42,
      'longitude': 47,
      'floors': 7,
      'management_company_id': 'stale',
      'additional_data': {'notes': 'Только для нашей организации'},
    };
    final sent = SavedLocationUpdate.forReplay(payload).toJson();
    expect(sent.containsKey('management_company_id'), isFalse);
    expect(sent['floors'], 7);
    expect(sent['additional_data'], payload['additional_data']);
    expect(payload['management_company_id'], 'stale');
  });
  test(
    'Дельта с удалением применяется целиком один раз, старый снимок цел',
    () async {
      final queries = <RegistryData>[];
      final result = await loadRegistryChanges(prior, (q) async {
        queries.add(q);
        if (q['offset'] == 0) {
          return page([row(2, status: 'missing')], deleted: [1]);
        }
        return page([row(4)], offset: 1);
      });
      final updated = RegistryMapSnapshot(result);
      expect(queries.map((q) => q['since']), ['prior', 'prior']);
      expect(queries.last['until'], 'fixed');
      expect(queries.last['base'], 'delta');
      expect(updated.byLocation.keys, unorderedEquals([2, 3, 4]));
      expect(updated.discrepancy(2), isTrue);
      expect(updated.byLocation[3]!['revision'], 2);
      expect(RegistryMapSnapshot(prior).byLocation.keys, [1, 2, 3]);
      expect(RegistryMapSnapshot(prior).discrepancy(2), isFalse);
    },
  );
  test(
    '409 между страницами отменяет старую дельту и начинает один чистый снимок',
    () async {
      var count = 0;
      final result = await loadRegistryChanges(prior, (q) async {
        count++;
        if (count == 1) return page([row(4)], deleted: [1, 3]);
        if (count == 2) {
          final r = RequestOptions(path: '/changes');
          throw DioException(
            requestOptions: r,
            response: Response(requestOptions: r, statusCode: 409),
          );
        }
        expect(q.containsKey('since'), isFalse);
        expect(q['offset'], 0);
        return page([row(99)], mode: 'snapshot', total: 1);
      });
      expect(count, 3);
      expect(RegistryMapSnapshot(result).byLocation.keys, [99]);
    },
  );
  test(
    'Неполный ответ, смена курсора и повтор строки не загрязняют копию',
    () async {
      for (final broken in [
        page([], offset: 1),
        {
          ...page([row(5)], offset: 1),
          'cursor': 'other',
        },
        page([row(4)], offset: 1),
      ]) {
        await expectLater(
          loadRegistryChanges(
            prior,
            (q) async => q['offset'] == 0 ? page([row(4)]) : broken,
          ),
          throwsFormatException,
        );
        expect(RegistryMapSnapshot(prior).byLocation.keys, [1, 2, 3]);
      }
    },
  );
  test(
    'Без снимка обозначен источник, с копией видна дата, без УО старое имя скрыто',
    () {
      final house = SavedLocationResponse.fromJson({
        'id': 2,
        'name': 'Мира, 2',
        'latitude': 42,
        'longitude': 47,
        'gis_house_kind': 'MKD',
        'created_at': '2026-01-01T10:00:00Z',
        'management_company_name': 'Старая УК',
      });
      expect(registryCompanyLabel(house, null), contains('локальные сведения'));
      expect(
        registryCompanyLabel(house, RegistryMapSnapshot(prior, cached: true)),
        contains('24.12.2026'),
      );
      expect(
        registryCompanyLabel(house, RegistryMapSnapshot(page([], total: 0))),
        isNull,
      );
      expect(registryCompanyLabel(house, RegistryMapSnapshot(prior)), 'УК 2');
    },
  );
  test('Фильтр карты совместно проверяет УО, основание и расхождение ГИС', () {
    final map = RegistryMapSnapshot(
      page([row(1), row(2, status: 'missing'), row(3, status: 'unchecked')]),
    );
    const all = RegistryPointFilter(discrepancies: true);
    const selected = RegistryPointFilter(
      company: 402,
      basis: 'competition',
      discrepancies: true,
    );
    expect([1, 2, 3, 4].where((id) => all.accepts(id, map)), [2]);
    expect(selected.accepts(2, map), isTrue);
    expect(selected.accepts(1, map), isFalse);
    expect(
      const RegistryPointFilter(basis: 'temporary_order').accepts(2, map),
      isFalse,
    );
    expect(const RegistryPointFilter().accepts(3, null), isTrue);
  });

  testWidgets('Фильтр карты на телефоне сохраняет выбор и сбрасывается', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 540));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final map = RegistryMapSnapshot(page([row(1), row(2, status: 'missing')]));
    final box = ProviderContainer(
      overrides: [
        registryMapProvider.overrideWithValue(map),
        offlineIdentityProvider.overrideWith(_Identity.new),
      ],
    );
    addTearDown(box.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: box,
        child: MaterialApp(
          home: Scaffold(body: RegistryPointFilterButton(onChanged: () {})),
        ),
      ),
    );
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.textContaining('организации — 1'), findsOneWidget);
    await tester.tap(find.text('Применить'));
    await tester.pumpAndSettle();
    expect(box.read(registryPointFilterProvider).discrepancies, isTrue);
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сбросить'));
    await tester.pumpAndSettle();
    expect(box.read(registryPointFilterProvider).active, isFalse);
  });
}
