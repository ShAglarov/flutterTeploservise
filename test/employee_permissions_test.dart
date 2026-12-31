import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/screens/permission_editor_screen.dart';
import 'package:teploservice_flutter/screens/settings_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/create_user_sheet.dart';

import 'support/action_rights.dart';

const _manage = PermissionKey.userManagePermissions;
const _read = PermissionKey.userRead;
const _update = PermissionKey.userUpdate;
const _create = PermissionKey.userCreate;
const _registry = '/permissions/registry';
const _matrix = '/permissions/42';

APIUserResponse _employee({bool protected = false, String role = 'OPERATOR'}) =>
    APIUserResponse.fromJson({
      'id': 42,
      'organization_id': 9,
      'username': 'employee42',
      'first_name': 'Сотрудник',
      'email': 'office@example.invalid',
      'role': role,
      'created_at': '2026-01-03T11:00:00Z',
      if (protected) 'requires_manage_permissions': true,
    });

class _Users extends UsersNotifier {
  _Users(this.person);
  final APIUserResponse person;
  @override
  UsersState build() => UsersState(users: [person], isLoading: false);
  @override
  Future<void> refresh() async {}
}

class _Api {
  final dio = Dio();
  final target = ValueNotifier(42);
  final requests = <RequestOptions>[];
  Iterable<RequestOptions> get writes => requests.where((r) => r.method != 'GET');
  late ActionRights rights;
  late ProviderContainer container;
  String? pause;
  String? denied;
  bool includeFinance = false;
  final release = Completer<void>();
  bool conflict = false;
  bool cached = false;
  String role = 'OPERATOR';
  int org = 9;
  int version = 5;
  Map<String, bool> matrix = {_read: true, _update: false, _manage: true};

  _Api() {
    addTearDown(dio.close);
    addTearDown(target.dispose);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, handler) async {
          requests.add(r);
          if (r.path == denied) {
            handler.reject(
              DioException(
                requestOptions: r,
                type: DioExceptionType.badResponse,
                response: Response(requestOptions: r, statusCode: 403),
              ),
            );
            return;
          }
          final data = switch (r.path) {
            _registry => {
              'items': [
                if (includeFinance)
                  {
                    'key': PermissionKey.advanceBuy,
                    'description': 'Покупки',
                    'category': 'advance',
                  },
                for (final key in [_read, _update, _manage, _create])
                  {'key': key, 'description': 'Описание $key', 'category': 'user'},
              ],
            },
            '/permissions/audit' => [
              {
                'target_user_id': 42,
                'target_username': 'Учебная цель',
                'permission_key': _update,
                'new_value': true,
              },
              {
                'target_user_id': 77,
                'target_username': 'Другая цель',
                'permission_key': _read,
                'new_value': true,
              },
            ],
            '/permissions/presets' => [
              {
                'role_key': 'OPERATOR',
                'display_name': 'Оператор',
                'permissions': {_update: true, _read: false, _manage: false},
              },
            ],
            _matrix || '/permissions/43' || '$_matrix/reset' => {
              'version': version,
              'role': role,
              'user_id': r.path.endsWith('/43') ? 43 : 42,
              'organization_id': org,
              'permissions': {...matrix},
            },
            _ => throw StateError('Неожиданный запрос ${r.path}'),
          };
          if (pause == '${r.method} ${r.path}') await release.future;
          if (r.method != 'GET' && conflict) {
            conflict = false;
            version++;
            matrix[_create] = true;
            handler.reject(
              DioException(
                requestOptions: r,
                type: DioExceptionType.badResponse,
                response: Response(requestOptions: r, statusCode: 409),
              ),
            );
            return;
          }
          handler.resolve(
            Response(
              requestOptions: r,
              data: data,
              statusCode: 200,
              extra: {offlineCacheExtraKey: cached},
            ),
          );
        },
      ),
    );
  }

  Future<void> open(
    WidgetTester t, {
    Widget? page,
    int actor = 1,
    bool admin = false,
    Set<String> keys = const {_manage},
    APIUserResponse? employee,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.reset);
    rights = ActionRights(keys, admin: admin);
    container = ProviderContainer(
      overrides: [
        permissionStateProvider.overrideWith(() => rights),
        dioProvider.overrideWithValue(dio),
        isOfflineProvider.overrideWithValue(false),
        currentUserIdProvider.overrideWithValue(actor),
        currentUserProvider.overrideWith(
          (_) async => APIUserResponse.fromJson({..._employee().toJson(), 'id': actor}),
        ),
        currentOrganizationProvider.overrideWithBuild((_, _) => 9),
        usersWithPresenceProvider.overrideWith(() => _Users(employee ?? _employee())),
      ],
    );
    addTearDown(container.dispose);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: const Scaffold(body: Text('Назад')),
          initialRoute: '/test',
          routes: {
            '/test': (_) =>
                page ??
                ValueListenableBuilder<int>(
                  valueListenable: target,
                  builder: (_, id, _) =>
                      PermissionEditorScreen(userId: id, userName: 'Учебный $id'),
                ),
          },
        ),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    if (pause == null) await t.pumpAndSettle();
  }
}

Finder _switch(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('320 px · поиск, конфликт версии и повтор только своей дельты', (t) async {
    final api = _Api()..conflict = true;
    await api.open(t);
    await _tap(t, find.byTooltip('Как устроены права'));
    expect(find.textContaining('Выбор пресета'), findsOneWidget);
    await _tap(t, find.text('Понятно'));
    await _tap(t, find.byTooltip('Найти право'));
    await t.enterText(find.byType(TextField), 'user.update');
    await t.pumpAndSettle();
    expect(find.byType(SwitchListTile), findsOneWidget);
    await _tap(t, _switch(_update));
    await _tap(t, find.text('Сохранить'));
    expect(find.textContaining('Права уже изменены'), findsOneWidget);
    expect(api.writes.single.data, {
      'expected_version': 5,
      'permissions': {_update: true},
    });
    expect(t.widget<SwitchListTile>(_switch(_update)).value, isTrue);
    expect(find.text('user.update'), findsOneWidget);
    t.view.viewInsets = const FakeViewPadding(bottom: 390);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    await _tap(t, find.byTooltip('Закрыть поиск'));
    expect(t.widget<SwitchListTile>(_switch(_create)).value, isTrue);
    api.version = 7;
    api.matrix[_update] = true;
    await _tap(t, find.text('Сохранить'));
    expect(api.writes, hasLength(2));
    expect(api.writes.last.data, {
      'expected_version': 6,
      'permissions': {_update: true},
    });
    expect(find.text('Назад'), findsOneWidget);
    for (final r in api.requests) {
      expect(r.extra[offlineBypassExtraKey], isTrue);
      expect(r.extra[offlineSkipFallbackExtraKey], isTrue);
      expect(r.extra[offlineNoStoreExtraKey], isTrue);
      if (r.method != 'GET') expect(r.extra[retrySkipExtraKey], isTrue);
    }
  });

  testWidgets('При конфликте сохраняются основание и изменение финансового права', (t) async {
    final api = _Api()
      ..includeFinance = true
      ..conflict = true;
    await api.open(t);
    await _tap(t, _switch(PermissionKey.advanceBuy));
    await _tap(t, find.text('Сохранить'));
    await t.enterText(find.byType(TextField), 'Проверка полномочий');
    await t.pumpAndSettle();
    await _tap(t, find.text('Применить права'));
    expect(api.writes.single.data, {
      'permissions': {PermissionKey.advanceBuy: true},
      'expected_version': 5,
      'reason': 'Проверка полномочий',
    });
    await _tap(t, find.text('Сохранить'));
    expect(find.text('Проверка полномочий'), findsOneWidget);
    await _tap(t, find.text('Отмена'));
    expect(api.writes, hasLength(1));
  });

  for (final (label, path) in [
    ('Журнал изменений прав', '/permissions/audit'),
    ('Пресеты ролей', '/permissions/presets'),
  ]) {
    testWidgets('403 при запросе «$label» очищает матрицу и закрывает окно', (t) async {
      final api = _Api()..denied = path;
      await api.open(t);
      await _tap(t, _switch(_update));
      await _tap(t, find.byTooltip(label));
      expect(find.textContaining('Нет доступа'), findsOneWidget);
      expect(find.textContaining('Учебный 42'), findsNothing);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(api.writes, isEmpty);
    });
  }

  testWidgets('Сброс GUEST проверяет пресет, версию и сохраняет черновик при 409', (t) async {
    final api = _Api()
      ..role = 'GUEST'
      ..conflict = true;
    await api.open(t);
    await _tap(t, _switch(_update));
    Future<void> reset() async {
      await t.drag(find.byType(ListView), const Offset(0, 620));
      await t.pumpAndSettle();
      await _tap(t, find.text('Сбросить'));
      expect(find.text('Пресет: Оператор'), findsOneWidget);
      await _tap(t, find.text('Сбросить права'));
    }

    await reset();
    expect(api.writes.single.path, '$_matrix/reset');
    expect(api.writes.single.data, {'expected_version': 5});
    expect(t.widget<SwitchListTile>(_switch(_update)).value, isTrue);
    expect(find.text('Сохранить'), findsOneWidget);
    api.version = 7;
    api.matrix = {_read: false, _update: true, _manage: false};
    await reset();
    expect(api.writes.last.data, {'expected_version': 6});
    expect(t.widget<SwitchListTile>(_switch(_read)).value, isFalse);
    expect(find.text('Сохранить'), findsNothing);
  });

  testWidgets('Своё управление нельзя выключить тумблером, пресетом или сбросом', (t) async {
    final api = _Api();
    await api.open(t, actor: 42);
    expect(t.widget<SwitchListTile>(_switch(_manage)).onChanged, isNull);
    await _tap(t, find.byTooltip('Пресеты ролей'));
    await _tap(t, find.text('Оператор'));
    expect(t.widget<SwitchListTile>(_switch(_manage)).value, isTrue);
    await _tap(t, find.text('Сбросить'));
    expect(find.textContaining('Этот сброс снимет'), findsOneWidget);
    expect(find.text('Сбросить права'), findsNothing);
    expect(api.writes, isEmpty);
  });

  for (final method in ['GET', 'PUT']) {
    testWidgets('Смена цели игнорирует запоздалый $method', (t) async {
      final api = _Api()..pause = '$method $_matrix';
      await api.open(t);
      if (method == 'PUT') {
        await t.pumpAndSettle();
        await _tap(t, _switch(_update));
        api.matrix[_update] = true;
        await t.tap(find.text('Сохранить'));
        await t.pump(const Duration(milliseconds: 100));
        expect(api.writes, hasLength(1));
      }
      api.matrix = {_read: false, _update: false};
      api.target.value = 43;
      await t.pumpAndSettle();
      api.release.complete();
      await t.pumpAndSettle();
      expect(find.text('Сотрудник: Учебный 43'), findsOneWidget);
      expect(t.widget<SwitchListTile>(_switch(_read)).value, isFalse);
      expect(find.text('Сохранить'), findsNothing);
      expect(find.text('Права обновлены'), findsNothing);
    });
  }

  testWidgets('При смене организации закрывается аудит, старые значения скрываются', (t) async {
    final api = _Api();
    await api.open(t);
    await _tap(t, find.byTooltip('Журнал изменений прав'));
    expect(find.textContaining('Учебная цель'), findsOneWidget);
    expect(find.textContaining('Другая цель'), findsNothing);
    api.container.read(currentOrganizationProvider.notifier).set(10);
    await t.pumpAndSettle();
    expect(find.textContaining('Учебная цель'), findsNothing);
    expect(find.textContaining('Учебный 42'), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
  });

  testWidgets('После отзыва прав и возврата доступа старый черновик удалён', (t) async {
    final api = _Api();
    await api.open(t);
    await _tap(t, _switch(_update));
    api.rights.change({}, admin: true);
    await t.pumpAndSettle();
    expect(find.textContaining('Учебный 42'), findsNothing);
    api.rights.change({_manage});
    await t.pumpAndSettle();
    expect(find.text('Сохранить'), findsNothing);
    expect(t.widget<SwitchListTile>(_switch(_update)).value, isFalse);
    expect(api.requests.where((r) => r.path == _matrix), hasLength(2));
  });

  testWidgets('Матрица из кэша и ответ другой организации недоступны', (t) async {
    final api = _Api()..org = 77;
    await api.open(t);
    expect(find.byType(SwitchListTile), findsNothing);
    api.org = 9;
    api.cached = true;
    await _tap(t, find.text('Повторить'));
    expect(find.byType(SwitchListTile), findsNothing);
    api.cached = false;
    await _tap(t, find.text('Повторить'));
    expect(find.byType(SwitchListTile), findsWidgets);
  });

  testWidgets('Деактивация показывает выбранное имя и закрывает доступ при отзыве user.update', (
    t,
  ) async {
    final api = _Api();
    await api.open(t, page: const UserManagementScreen(), keys: {_read, _update});
    await _tap(t, find.byType(Switch));
    expect(find.textContaining('Деактивировать пользователя Сотрудник?'), findsOneWidget);
    api.rights.change({_read});
    await t.pumpAndSettle();
    expect(find.text('Деактивировать'), findsNothing);
    expect(api.writes, isEmpty);
  });

  testWidgets('Список и карточка используют разные права даже для администратора', (t) async {
    final api = _Api();
    await api.open(t, page: const UserManagementScreen(), keys: {_read, _update}, admin: true);
    await _tap(t, find.text('Сотрудник'));
    expect(find.byTooltip('Редактировать профиль'), findsOneWidget);
    expect(find.byTooltip('Сменить пароль'), findsOneWidget);
    expect(find.byTooltip('Права доступа'), findsNothing);
    api.rights.change({_read, _manage});
    await t.pumpAndSettle();
    expect(find.byTooltip('Редактировать профиль'), findsNothing);
    expect(find.byTooltip('Сменить пароль'), findsNothing);
    expect(find.byIcon(Icons.camera_alt_rounded), findsNothing);
    await _tap(t, find.byTooltip('Права доступа'));
    expect(t.widget<SwitchListTile>(_switch(_update)).value, isFalse);
    await t.pageBack();
    await t.pumpAndSettle();
    api.version++;
    api.matrix[_update] = true;
    await _tap(t, find.byTooltip('Права доступа'));
    expect(t.widget<SwitchListTile>(_switch(_update)).value, isTrue);
    expect(api.requests.where((r) => r.path == _matrix), hasLength(2));
    await t.pageBack();
    await t.pumpAndSettle();
    api.rights.change({}, admin: true);
    await t.pumpAndSettle();
    expect(find.text('Сотрудник'), findsNothing);
    expect(find.text('office@example.invalid'), findsNothing);
    expect(api.writes, isEmpty);
  });

  for (final role in ['ADMIN', 'OPERATOR']) {
    testWidgets('Профиль защищённого $role доступен отдельно от статуса и пароля', (t) async {
      final api = _Api();
      final person = _employee(protected: true, role: role);
      final copy = APIUserResponse.fromJson(person.toJson());
      expect(copy.requiresManagePermissions, isTrue);
      await api.open(t, page: const UserManagementScreen(), keys: {_read, _update}, employee: copy);
      expect(t.widget<Switch>(find.byType(Switch)).onChanged, isNull);
      await _tap(t, find.text('Сотрудник'));
      expect(find.byTooltip('Редактировать профиль'), findsOneWidget);
      expect(find.byTooltip('Сменить пароль'), findsNothing);
      api.rights.change({_read, _update, _manage});
      await t.pumpAndSettle();
      expect(find.byTooltip('Сменить пароль'), role == 'ADMIN' ? findsNothing : findsOneWidget);
      api.rights.change({_read, _update, _manage}, admin: true);
      await t.pumpAndSettle();
      await _tap(t, find.byTooltip('Сменить пароль'));
      expect(find.byType(AdminChangePasswordSheet), findsOneWidget);
      api.rights.change({_read, _update}, admin: true);
      await t.pumpAndSettle();
      expect(find.byType(AdminChangePasswordSheet), findsNothing);
      expect(api.writes, isEmpty);
    });
  }

  testWidgets('Создание без управления даёт только гостя, роли ADMIN нужна и роль инициатора', (
    t,
  ) async {
    final api = _Api();
    await api.open(
      t,
      page: const Scaffold(body: CreateUserSheet()),
      keys: {_read, _create},
    );
    await _tap(t, find.text('Гость'));
    expect(find.text('Выберите роль сотрудника'), findsNothing);
    api.rights.change({_read, _create, _manage});
    await t.pumpAndSettle();
    await _tap(t, find.text('Гость'));
    expect(find.text('Выберите роль сотрудника'), findsOneWidget);
    expect(find.text('Администратор'), findsNothing);
    await _tap(t, find.text('Диспетчер'));
    api.rights.change({_read, _create});
    await t.pumpAndSettle();
    expect(find.text('Гость'), findsOneWidget);
    expect(api.writes, isEmpty);
  });

  testWidgets('Права user.update недостаточно для роли и записи без сети', (t) async {
    final api = _Api();
    await api.open(
      t,
      page: Scaffold(body: EditUserSheet(user: _employee())),
      keys: {_read, _update},
    );
    expect(t.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    await _tap(t, find.text('Оператор'));
    expect(find.text('Выберите роль сотрудника'), findsNothing);
    api.rights.change({_read, _manage});
    await t.pumpAndSettle();
    expect(find.text('Сохранить изменения'), findsNothing);
    expect(api.writes, isEmpty);
  });
}
