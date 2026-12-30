import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/archives_screen.dart';
import 'package:teploservice_flutter/screens/meters/meters_screen.dart';
import 'package:teploservice_flutter/screens/subsidies_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/list_revalidation.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';

typedef _Row = Map<String, dynamic>;

enum _List {
  subsidies('/subsidies/', SubsidiesScreen()),
  meters('/meters/', MetersScreen()),
  archives('/archives/by-period', ArchivesScreen());

  const _List(this.path, this.screen);
  final String path;
  final Widget screen;
  String get offsetKey => this == meters ? 'offset' : 'skip';
}

// Номер ЛС намеренно одинаков у разных документов одного периода.
_Row _row(int id) => {
  'id': id,
  'account_number': '001',
  'resident': 'Запись №$id',
  'serial_number': 'Запись №$id',
  'status': 'active',
  'meter_kind': 'individual',
  'amount_total': 12.34,
  'charged_total': 12.34,
};

_Row _page(List<int> ids, {int total = 10}) => {
  'items': ids.map(_row).toList(),
  'total': total,
};

Future<void> _tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

class _Registry {
  _Registry(this.kind);
  final _List kind;
  final calls = <RequestOptions>[];
  bool failNextPage = false;
  final bus = RealtimeEventBus();
  List<int> get offsets =>
      calls.map((r) => r.queryParameters[kind.offsetKey] as int).toList();
  Finder get more => find.textContaining('Загрузить ещё');
  Finder get reload => find.text('Обновить список');

  Future<void> start(
    WidgetTester t,
    _Row Function(int, RequestOptions) fetch,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1024, 1400);
    addTearDown(t.view.reset);
    addTearDown(bus.dispose);
    SharedPreferences.setMockInitialValues({});
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, handler) {
          final dynamic data;
          if (r.path == kind.path) {
            calls.add(r);
            if (failNextPage) {
              failNextPage = false;
              handler.reject(
                DioException(
                  requestOptions: r,
                  type: DioExceptionType.connectionError,
                ),
              );
              return;
            }
            data = fetch(offsets.last, r);
          } else {
            data = switch (r.path) {
              '/archives/periods' => [
                {'period': '2026-11-01', 'period_label': 'Ноябрь 2026'},
              ],
              '/archives/summary' => {
                'total_documents': 10,
                'total_periods': 1,
              },
              '/subsidies/sources' => {'budget': 'Бюджет'},
              '/subsidies/statuses' => {'assigned': 'Назначена'},
              '/subsidies/stats' => {'total_count': 10},
              '/meters/stats' => {'total': 10, 'ipu_active': 10},
              _ => const [],
            };
          }
          handler.resolve(
            Response(requestOptions: r, data: data, statusCode: 200),
          );
        },
      ),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          realtimeEventBusProvider.overrideWithValue(bus),
          isOfflineProvider.overrideWithValue(false),
          permissionStateProvider.overrideWithBuild(
            (_, _) => const PermissionSnapshot(
              isLoaded: true,
              isAdmin: true,
              permissions: {PermissionKey.meterRead: true},
            ),
          ),
        ],
        child: MaterialApp(home: kind.screen),
      ),
    );
    await t.pumpAndSettle();
    if (kind == _List.archives) await _tap(t, find.text('Ноябрь 2026'));
    expect(t.takeException(), isNull);
  }
}

void main() {
  for (final kind in _List.values) {
    for (final repeated in [false, true]) {
      testWidgets(
        '${kind.name} — пересечение страниц и ${repeated ? "полный повтор" : "пустой ответ"}',
        (t) async {
          final registry = _Registry(kind);
          await registry.start(
            t,
            (offset, _) => _page(switch (offset) {
              0 => [1, 2],
              2 => [2, 3],
              _ => repeated ? [2, 3] : [],
            }),
          );
          await _tap(t, registry.more);
          expect(registry.offsets, [0, 2]);
          for (final id in [1, 2, 3]) {
            expect(find.textContaining('Запись №$id'), findsOneWidget);
          }
          await _tap(t, registry.more);
          expect(registry.offsets, [0, 2, 4]);
          for (final id in [1, 2, 3]) {
            expect(find.textContaining('Запись №$id'), findsOneWidget);
          }
          expect(registry.more, findsNothing);
          await _tap(t, registry.reload);
          expect(registry.offsets, [0, 2, 4, 0]);
          expect(find.textContaining('Запись №3'), findsNothing);
          expect(registry.more, findsOneWidget);
          expect(t.takeException(), isNull);
        },
      );
    }

    testWidgets('${kind.name} — пустая первая страница при ненулевом total', (
      t,
    ) async {
      final registry = _Registry(kind);
      await registry.start(
        t,
        (_, _) =>
            registry.calls.length == 1 ? _page([]) : _page([1, 1, 2], total: 3),
      );
      expect(registry.more, findsNothing);
      await _tap(t, registry.reload);
      expect(registry.offsets, [0, 0]);
      expect(find.textContaining('Запись №1'), findsOneWidget);
      expect(find.textContaining('Запись №2'), findsOneWidget);
      expect(registry.more, findsNothing);
    });

    testWidgets(
      '${kind.name} — свежая страница после обрыва связи повторяет прежнее смещение',
      (t) async {
        final registry = _Registry(kind);
        await registry.start(
          t,
          (offset, _) => _page(offset == 0 ? [1, 2] : [3], total: 3),
        );
        registry.failNextPage = true;
        await _tap(t, registry.more);
        expect(find.textContaining('Запись №2'), findsOneWidget);
        expect(registry.reload, findsNothing);
        if (kind == _List.meters) {
          expect(find.text('Нет связи. Загрузить ещё раз'), findsOneWidget);
        }
        await _tap(t, registry.more);
        expect(registry.offsets, [0, 2, 2]);
        expect(find.textContaining('Запись №3'), findsOneWidget);
        expect(registry.more, findsNothing);
      },
    );

    if (kind != _List.archives) {
      testWidgets(
        '${kind.name} — смещение исключает локальную вставку и обнуляется при поиске',
        (t) async {
          final registry = _Registry(kind);
          await registry.start(t, (offset, r) {
            if (offset == 0) {
              ListRevalidation.of(r)!.localDelta = 1;
              return _page([-1, 1, 2]);
            }
            return _page([2, 3]);
          });
          await _tap(t, registry.more);
          await _tap(t, registry.more);
          expect(registry.offsets, [0, 2, 4]);
          await t.enterText(find.byType(TextField).first, 'Запись');
          await t.pump(const Duration(milliseconds: 400));
          await t.pumpAndSettle();
          expect(registry.offsets, [0, 2, 4, 0]);
          expect(
            registry.calls.last.queryParameters[kind == _List.meters
                ? 'q'
                : 'search'],
            'Запись',
          );
          await _tap(t, registry.more);
          expect(registry.offsets.last, 2);
        },
      );
    }
  }

  testWidgets('Архив не объединяет строки без ID документа по номеру ЛС', (
    t,
  ) async {
    final registry = _Registry(_List.archives);
    await registry.start(
      t,
      (offset, _) => {
        'total': 3,
        'items': [
          for (final id in offset == 0 ? [1, 2] : [3]) _row(id)..remove('id'),
        ],
      },
    );
    await _tap(t, registry.more);
    for (final id in [1, 2, 3]) {
      expect(find.textContaining('Запись №$id'), findsOneWidget);
    }
    expect(registry.more, findsNothing);
  });

  for (final kind in [_List.subsidies, _List.meters]) {
    testWidgets(
      '${kind.name} — свежая страница после удаления из очереди, запоздалый ответ после подгрузки',
      (t) async {
        final registry = _Registry(kind);
        await registry.start(t, (offset, r) {
          if (offset > 0) return _page([1, 3]);
          ListRevalidation.of(r)!.start(() => true);
          return _page([9]);
        });
        final first = registry.calls.single;
        final refresh = ListRevalidation.of(first)!;
        refresh.localDelta = -1;
        refresh.publish(Response(requestOptions: first, data: _page([1])));
        await t.pumpAndSettle();
        expect(find.textContaining('Запись №1'), findsOneWidget);
        expect(find.textContaining('Запись №9'), findsNothing);
        await _tap(t, registry.more);
        expect(registry.offsets, [0, 2]);
        expect(find.textContaining('Запись №3'), findsOneWidget);

        // От следующего поиска успевает прийти только первый снимок.
        await t.enterText(find.byType(TextField).first, 'новый');
        await t.pump(const Duration(milliseconds: 400));
        await t.pumpAndSettle();
        final pending = registry.calls.last;
        await _tap(t, registry.more);
        final old = ListRevalidation.of(pending)!;
        expect(old.cancelled, isTrue);
        old.publish(Response(requestOptions: pending, data: _page([7])));
        await t.pumpAndSettle();
        expect(registry.offsets, [0, 2, 0, 1]);
        expect(find.textContaining('Запись №3'), findsOneWidget);
        expect(find.textContaining('Запись №7'), findsNothing);
      },
    );

    testWidgets(
      '${kind.name} — событие создания сдвигает серверное окно один раз',
      (t) async {
        final registry = _Registry(kind);
        await registry.start(
          t,
          (offset, r) => offset == 0 ? _page([2, 1]) : _page([4]),
        );
        final event = RealtimeDomainEvent(
          entityType: kind == _List.meters ? 'meter' : 'subsidy',
          action: RealtimeAction.create,
          rawAction: 'create',
          entityId: '3',
          entityIdInt: 3,
          entityData: {..._row(3), 'resources': const []},
          receivedAt: DateTime.now(),
        );
        registry.bus.publish(event);
        registry.bus.publish(event);
        await t.pump(const Duration(milliseconds: 250));
        await t.pumpAndSettle();
        expect(find.textContaining('Запись №3'), findsOneWidget);
        await _tap(t, registry.more);
        expect(registry.offsets, [0, 3]);
        expect(find.textContaining('Запись №4'), findsOneWidget);
      },
    );
  }

  testWidgets(
    'Счётчики — фоновое перечитывание останавливается на полном повторе',
    (t) async {
      final registry = _Registry(_List.meters);
      var repeating = false;
      await registry.start(
        t,
        (offset, _) => repeating
            ? _page([1])
            : offset == 0
            ? _page([1, 2])
            : _page([2, 3]),
      );
      await _tap(t, registry.more);
      repeating = true;
      registry.bus.publish(
        RealtimeDomainEvent(
          entityType: 'meter_value',
          action: RealtimeAction.create,
          rawAction: 'create',
          receivedAt: DateTime.now(),
        ),
      );
      await t.pump(const Duration(milliseconds: 250));
      await t.pumpAndSettle();
      expect(registry.offsets, [0, 2, 0, 1]);
      expect(registry.more, findsNothing);
      expect(registry.reload, findsOneWidget);
      expect(find.textContaining('Запись №1'), findsOneWidget);
    },
  );
}
