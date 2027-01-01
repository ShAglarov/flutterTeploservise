import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/address_book_screen.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';

import 'offline/fake_adapter.dart';
import 'support/action_rights.dart';

class _LocalHouses extends Fake implements SyncRepository {
  final removed = <int>[];

  @override
  Future<void> deleteSavedLocation(int backendId) async =>
      removed.add(backendId);
}

const _delete = {PermissionKey.savedLocationRead, PermissionKey.savedLocationDelete};
const _read = {PermissionKey.savedLocationRead};
const _linked =
    'Дом «Мира, 2» нельзя удалить: с ним связаны лицевых счетов: 7, '
    'участков теплосети: 1. Удаление уничтожит эти данные без возможности восстановления.';

class _Locations extends Fake implements LocationService {
  final calls = <(List<int>, bool)>[];
  final single = <(int, bool)>[];
  (int, String)? failure;

  @override
  Future<void> deleteSavedLocation(
    int id, {
    bool force = false,
    String? idempotencyKey,
    String? ifUnmodifiedSince,
  }) async {
    expect(ifUnmodifiedSince, '2026-01-01T12:00:00.123456Z');
    single.add((id, force));
    if (failure != null && !force) {
      final request = RequestOptions(path: '/locations/$id');
      throw DioException.badResponse(
        statusCode: failure!.$1,
        requestOptions: request,
        response: Response(
          requestOptions: request,
          statusCode: failure!.$1,
          data: {'detail': failure!.$2},
        ),
      );
    }
  }
  bool failFirst = false;
  bool failSecond = false;
  bool secondSucceeded = false;
  Map<String, dynamic>? first;
  int loads = 0;

  @override
  Future<List<SavedLocationResponse>> searchHouses({
    HouseBuildingKind? houseKind,
    int skip = 0,
    int limit = 20,
    String? q,
    bool unassignedOnly = false,
    HouseDirectorySort? sort,
  }) async {
    loads++;
    return [
      for (final id in [1, 2, 3])
        if (calls.isEmpty || id != 1)
          SavedLocationResponse(
            id: id,
            name: 'Мира, $id',
            latitude: 0,
            longitude: 0,
            createdAt: '2026-01-01T12:00:00.123456Z',
            canDelete: id != 2,
            accountsCount: id == 2 ? 7 : 0,
          ),
    ];
  }

  @override
  Future<Map<String, dynamic>> bulkDeleteLocations(
    List<int> ids, {
    bool force = false,
  }) async {
    calls.add((ids, force));
    if (!force) {
      if (failFirst) throw Exception('Нет связи');
      if (first != null) return first!;
      return {
        'deleted': 1,
        'skipped': [
          {
            'id': 2,
            'name': 'Мира, 2',
            'reason': 'лицевых счетов: 7, документов: 3',
          },
        ],
        'errors': [
          {'id': 3, 'name': 'Мира, 3', 'error': 'Дом занят'},
        ],
      };
    }
    if (failSecond) throw Exception('Нет связи');
    if (secondSucceeded) return {'deleted': 1, 'skipped': [], 'errors': []};
    return {
      'deleted': 0,
      'skipped': [],
      'errors': [
        {'id': 2, 'name': 'Мира, 2', 'error': 'Связанные записи'},
      ],
    };
  }
}

Future<_Locations> _directory(
  WidgetTester t, {
  ActionRights? rights,
  bool offline = false,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(390, 844);
  addTearDown(t.view.reset);
  final svc = _Locations();
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        locationServiceProvider.overrideWithValue(svc),
        permissionStateProvider.overrideWith(() => rights ?? ActionRights(_delete)),
        isOfflineProvider.overrideWithValue(offline),
        canEditOfflineProvider.overrideWithValue(true),
      ],
      child: const MaterialApp(home: AddressBookScreen()),
    ),
  );
  await t.pumpAndSettle();
  return svc;
}

Future<_Locations> _open(WidgetTester t, {ActionRights? rights}) async {
  final svc = await _directory(t, rights: rights);
  await t.longPress(find.text('Мира, 1'));
  await t.pumpAndSettle();
  for (final id in [2, 3]) {
    await t.tap(find.text('Мира, $id'));
    await t.pumpAndSettle();
  }
  await t.tap(find.byTooltip('Удалить выбранные'));
  await t.pumpAndSettle();
  return svc;
}

Future<void> _press(WidgetTester t, String label) async {
  await t.tap(find.text(label));
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> _menu(WidgetTester t) async {
  await t.tap(find.byTooltip('Действия с домом').at(1));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Адреса. Нет обхода по роли, право правки не разрешает удалять', (t) async {
    final rights = ActionRights(_read, admin: true);
    final svc = await _directory(t, rights: rights);
    expect(find.byTooltip('Добавить адрес'), findsNothing);
    await t.longPress(find.text('Мира, 2'));
    await t.pumpAndSettle();
    expect(find.textContaining('Выбрано:'), findsNothing);
    if (find.byType(BottomSheet).evaluate().isNotEmpty) {
      expect(find.text('Изменить'), findsNothing);
      await t.tap(find.byTooltip('Закрыть'));
      await t.pumpAndSettle();
    }
    await _menu(t);
    expect(find.text('Скопировать адрес'), findsOneWidget);
    for (final option in ['Изменить', 'Снять с баланса', 'Выбрать', 'Удалить']) {
      expect(find.text(option), findsNothing);
    }
    await t.tapAt(const Offset(20, 20));
    await t.pumpAndSettle();
    rights.change({..._read, PermissionKey.savedLocationUpdate});
    await t.pumpAndSettle();
    await _menu(t);
    expect(find.text('Изменить'), findsOneWidget);
    expect(find.text('Удалить'), findsNothing);
    await _press(t, 'Выбрать');
    expect(find.byTooltip('Заполнить поля'), findsOneWidget);
    expect(find.byTooltip('Удалить выбранные'), findsNothing);
    expect(svc.single, isEmpty);
  });

  testWidgets('Отзыв правки скрывает кнопку на открытой карточке адреса', (t) async {
    final rights = ActionRights({..._read, PermissionKey.savedLocationUpdate});
    final svc = await _directory(t, rights: rights);
    await _press(t, 'Мира, 2');
    expect(find.text('Изменить'), findsOneWidget);
    rights.change(_read);
    await t.pumpAndSettle();
    expect(find.text('Изменить'), findsNothing);
    expect(svc.single, isEmpty);
  });

  testWidgets('Правка без сети допустима, удаление и массовая правка требуют сервера', (t) async {
    await _directory(t, rights: ActionRights({..._delete, PermissionKey.savedLocationUpdate}), offline: true);
    await _menu(t);
    expect(find.text('Изменить'), findsOneWidget);
    expect(find.text('Удалить'), findsNothing);
    expect(find.text('Выбрать'), findsNothing);
    expect(find.text('Снять с баланса'), findsNothing);
  });

  for (final change in ['права', 'загрузка прав', 'организация']) {
    testWidgets('После подтверждения снова проверяются $change', (t) async {
      final rights = ActionRights(_delete);
      final svc = await _directory(t, rights: rights);
      await _menu(t);
      expect(find.text('Изменить'), findsNothing);
      await _press(t, 'Удалить');
      if (change == 'организация') {
        final container = ProviderScope.containerOf(t.element(find.byType(AddressBookScreen)), listen: false);
        container.read(currentOrganizationProvider.notifier).set(35);
      } else {
        rights.change(change == 'права' ? _read : _delete, admin: true, loaded: change == 'права');
      }
      await t.pumpAndSettle();
      await _press(t, 'Удалить');
      expect(svc.single, isEmpty);
    });
  }

  for (final code in [403, 409]) {
    testWidgets('$code без подтверждения связей не позволяет удалить принудительно', (t) async {
      final svc = await _directory(t);
      svc.failure = (code, code == 403 ? 'permission_denied' : 'Версия устарела');
      await _menu(t);
      await _press(t, 'Удалить');
      await _press(t, 'Удалить');
      expect(svc.single, [(2, false)]);
      expect(find.text('Удалить всё'), findsNothing);
      expect(find.textContaining('DioException'), findsNothing);
      expect(find.textContaining(code == 403 ? 'Недостаточно прав' : 'Версия устарела'), findsOneWidget);
    });
  }

  for (final revoke in [true, false]) {
    testWidgets('Связи подтверждает сервер, повтор с force, отзыв права = $revoke', (t) async {
      final rights = ActionRights(_delete);
      final svc = await _directory(t, rights: rights);
      svc.failure = (409, _linked);
      await _menu(t);
      await _press(t, 'Удалить');
      await _press(t, 'Удалить');
      expect(svc.single, [(2, false)]);
      expect(find.textContaining('участков теплосети: 1'), findsOneWidget);
      if (revoke) rights.change(_read);
      await _press(t, 'Удалить всё');
      expect(svc.single, [(2, false), if (!revoke) (2, true)]);
    });
  }

  testWidgets('После отзыва права массовое удаление не переходит ко второму шагу', (t) async {
    final rights = ActionRights(_delete);
    final svc = await _open(t, rights: rights);
    await _press(t, 'Удалить без связей');
    rights.change(_read);
    await _press(t, 'Удалить 1');
    expect(svc.calls, hasLength(1));
    expect(svc.calls.single.$2, isFalse);
  });

  testWidgets('Пропуск по иной причине исключает принудительное удаление', (t) async {
    final svc = await _open(t);
    svc.first = {
      'deleted': 2,
      'skipped': [{'id': 2, 'reason': 'Версия изменилась'}],
      'errors': [],
    };
    await _press(t, 'Удалить без связей');
    expect(find.text('Удалить 1'), findsNothing);
    expect(find.text('Итог удаления'), findsOneWidget);
    expect(svc.calls, hasLength(1));
  });

  test('Кэш удаляет лишь однозначно подтверждённые сервером дома', () async {
    final api = FakeAdapter();
    final dio = fakeDio(api);
    addTearDown(dio.close);
    final cache = _LocalHouses();
    final service = LocationService(dio, cache);
    Future<void> run(int count, List<int> skipped) async {
      api.on(
        'POST',
        '/api/v1/locations/bulk-delete',
        (_) => FakeReply(200, {
          'deleted': count,
          'skipped': [
            for (final id in skipped) {'id': id},
          ],
          'errors': [
            {'id': 3},
          ],
        }),
      );
      await service.bulkDeleteLocations([1, 2, 3]);
    }

    await run(1, []);
    await run(2, [99]);
    await run(1, [2, 2]);
    expect(cache.removed, isEmpty);
    await run(1, [2]);
    expect(cache.removed, [1]);
  });

  for (final refresh in [false, true]) {
    testWidgets(
      'Сбой первого удаления сохраняет выбор без повтора, сверка $refresh',
      (t) async {
        final svc = await _open(t);
        svc.failFirst = true;
        await _press(t, 'Удалить без связей');
        expect(find.text('Результат удаления неизвестен'), findsOneWidget);
        expect(find.textContaining('Нет связи'), findsOneWidget);
        expect(find.textContaining('Exception:'), findsNothing);
        expect(
          find.textContaining('Нет подтверждения по адресам (3)'),
          findsOneWidget,
        );
        expect(find.textContaining('сверьте выбор'), findsOneWidget);
        expect(find.textContaining('Удалено'), findsNothing);
        expect(svc.loads, 1);
        await _press(t, refresh ? 'Обновить список' : 'Закрыть');
        // При сверке сервер возвращает только дома 2 и 3.
        expect(svc.loads, refresh ? 2 : 1);
        expect(
          find.text(refresh ? 'Выбрано: 2' : 'Выбрано: 3'),
          findsOneWidget,
        );
        expect(svc.calls, hasLength(1));
        expect(svc.calls.single.$2, isFalse);
      },
    );
  }
  testWidgets('Отмена после сверки адресов не запускает удаление', (t) async {
    final svc = await _open(t);
    t.view.physicalSize = const Size(320, 568);
    await t.pumpAndSettle();
    expect(find.text('Удалить без связей').hitTestable(), findsOneWidget);
    for (final id in [1, 2, 3]) {
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining('Мира, $id'),
        ),
        findsOneWidget,
      );
    }
    expect(find.textContaining('лицевых счетов: 7'), findsOneWidget);
    await _press(t, 'Отмена');
    expect(svc.calls, isEmpty);
  });
  testWidgets('Посторонний адрес из ответа не попадает во второй запрос', (
    t,
  ) async {
    final svc = await _open(t);
    svc.first = {
      'deleted': 0,
      'skipped': [
        {'id': 99, 'name': 'Чужой адрес'},
      ],
    };
    await _press(t, 'Удалить без связей');
    expect(svc.calls, hasLength(1));
    expect(find.text('Удалить 1'), findsNothing);
    expect(find.textContaining('Нет подтверждения'), findsOneWidget);
  });
  testWidgets('Количество без подтверждения не приписывается к удалённым', (
    t,
  ) async {
    final svc = await _open(t);
    svc.first = {'deleted': 2, 'skipped': [], 'errors': []};
    await _press(t, 'Удалить без связей');
    for (final id in [1, 2, 3]) {
      expect(find.textContaining('Мира, $id (№ $id)'), findsOneWidget);
    }
    expect(find.textContaining('Удалено 2 из 3'), findsOneWidget);
    expect(
      find.textContaining('Нет подтверждения по адресам (1)'),
      findsOneWidget,
    );
  });
  testWidgets('Успех первой операции не требует второго подтверждения', (
    t,
  ) async {
    final svc = await _open(t);
    svc.first = {'deleted': 3, 'skipped': [], 'errors': []};
    await _press(t, 'Удалить без связей');
    expect(svc.calls, hasLength(1));
    expect(find.text('Удалено 3 из 3'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });
  testWidgets('Успех второго шага не скрывает ошибку первого', (t) async {
    final svc = await _open(t);
    svc.secondSucceeded = true;
    await _press(t, 'Удалить без связей');
    await _press(t, 'Удалить 1');
    expect(find.textContaining('Удалено 2 из 3'), findsOneWidget);
    expect(find.textContaining('Мира, 3 — Дом занят'), findsOneWidget);
    expect(find.textContaining('Пропущено'), findsNothing);
    expect(svc.calls.last.$1, [2]);
  });
  for (final action in ['Оставить', 'Подтвердить', 'Сбой']) {
    testWidgets('Частичный итог двух этапов — $action', (t) async {
      final svc = await _open(t);
      await _press(t, 'Удалить без связей');
      expect(svc.calls.single.$1, [1, 2, 3]);
      expect(svc.calls.single.$2, isFalse);
      expect(
        find.textContaining('Мира, 2 — лицевых счетов: 7, документов: 3'),
        findsOneWidget,
      );
      expect(find.textContaining('Мира, 3 — Дом занят'), findsOneWidget);
      svc.failSecond = action == 'Сбой';
      await _press(t, action == 'Оставить' ? 'Оставить' : 'Удалить 1');
      expect(svc.loads, 2);
      expect(find.textContaining('Удалено 1 из 3'), findsOneWidget);
      expect(find.textContaining('Мира, 3 — Дом занят'), findsOneWidget);
      if (action == 'Оставить') {
        expect(svc.calls, hasLength(1));
        expect(find.textContaining('Пропущено 1'), findsOneWidget);
      } else {
        expect(svc.calls, hasLength(2));
        expect(svc.calls.last.$1, [2]);
        expect(svc.calls.last.$2, isTrue);
        expect(
          find.textContaining(
            action == 'Сбой' ? 'Нет связи' : 'Мира, 2 — Связанные записи',
          ),
          findsOneWidget,
        );
      }
    });
  }
}
