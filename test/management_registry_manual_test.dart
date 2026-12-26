import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/address_matcher_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/address_compare_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/widgets/address_reference_lookup.dart';
import 'offline/fake_adapter.dart';

const _root = '/api/v1/address-matcher/sessions/check';
const _raw = 'г. Дербент, ул. Садовая, дом 45, корпус 2';
const _mapAddress = 'Дербент, Садовая, 45 к2';
const _revision = '2026-12-26T11:30:00Z';

class _Permissions extends PermissionStateNotifier {
  final bool edit;
  _Permissions(this.edit);
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.savedLocationRead: true,
      PermissionKey.savedLocationUpdate: edit,
      PermissionKey.managementCompanyRead: true,
    },
  );
}

class _Flow {
  final api = FakeAdapter();
  String status;
  String? chosen;
  int? fail;
  bool badSession = false;
  _Flow({this.status = 'DISPUTED'}) {
    api.on(
      'GET',
      '$_root/status',
      (_) => FakeReply(200, {
        'session_id': 'check',
        'status': 'completed',
        'source_meta': {
          if (!badSession) 'management_registry': 'synthetic',
          'label': 'Реестр',
        },
        'reference_meta': {'label': 'Карта'},
        'stats': stats,
      }),
    );
    api.on('GET', '$_root/rows', (r) {
      final which = r.queryParameters['status'];
      final include =
          which == 'all' ||
          which == status ||
          which == 'MODERATION' && status == 'DISPUTED';
      return FakeReply(200, {
        'items': [if (include) row],
        'total': include ? 1 : 0,
      });
    });
    api.on('GET', '$_root/reference-search', (r) {
      final offset = r.queryParameters['offset'];
      final first = offset == 0;
      return FakeReply(200, {
        'total': 26,
        'offset': offset,
        'items': [
          if (first)
            for (var i = 1; i <= 25; i++)
              {'ref_index': i, 'ref_raw': 'Другой дом $i'}
          else
            {
              'ref_index': 99,
              'ref_raw': _mapAddress,
              'meta': {'location_id': 475},
            },
        ],
      });
    });
    api.on(
      'GET',
      '$_root/unmatched-reference',
      (_) => FakeReply(200, {
        'total': stats['unmatched_reference'],
        'items': [
          if (chosen == null)
            {
              'ref_index': 99,
              'raw_address': _mapAddress,
              'extra_fields': {'ID дома': 475},
            },
        ],
      }),
    );
    api.on('PATCH', '$_root/rows/7', (r) {
      if (fail != null) {
        return FakeReply(fail!, {
          'detail': fail == 409
              ? 'Строка изменена другим оператором'
              : 'Этот дом уже выбран вручную для другого адреса',
        });
      }
      final action = r.data['action'];
      status = switch (action) {
        'MARK_NOT_FOUND' => 'NOT_FOUND',
        'CUSTOM_TEXT' => 'CUSTOM_TEXT',
        'SKIPPED' => 'SKIPPED',
        _ => 'MANUAL',
      };
      chosen = action == 'PICK_REFERENCE' ? _mapAddress : r.data['custom_text'];
      return FakeReply(200, {'item': row, 'stats': stats});
    });
  }
  Iterable<RequestOptions> get writes =>
      api.requests.where((r) => r.method == 'PATCH');
  Map<String, dynamic> get stats => {
    'total': 1,
    'disputed_remaining': status == 'DISPUTED' ? 1 : 0,
    'not_found': status == 'NOT_FOUND' ? 1 : 0,
    'manual': status == 'MANUAL' ? 1 : 0,
    'custom_text': status == 'CUSTOM_TEXT' ? 1 : 0,
    'unmatched_reference': chosen == null ? 1 : 0,
  };
  Map<String, dynamic> get row => {
    'row_index': 7,
    'raw_address': _raw,
    'original_row': {'Строка': 39},
    'updated_at': _revision,
    'computed_status': 'DISPUTED',
    'effective_status': status,
    'effective_ref_raw': chosen,
    'top_candidates': [
      {
        'ref_index': 3,
        'ref_raw': 'Дербент, Садовая, 45 к1',
        'score': 82,
        'auto_blocked': true,
      },
    ],
  };

  Future<void> start(
    WidgetTester t, {
    bool edit = true,
    double width = 1280,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, width < 380 ? 600 : 1000);
    addTearDown(t.view.reset);
    final dio = fakeDio(api)..transformer = SyncTransformer();
    addTearDown(dio.close);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          isOfflineProvider.overrideWithValue(false),
          permissionStateProvider.overrideWith(() => _Permissions(edit)),
        ],
        child: const MaterialApp(
          home: AddressCompareScreen(
            initialSessionId: 'check',
            registryComparison: true,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester t, Finder f) async {
  if (f.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      f,
      150,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 5,
    );
  }
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

final _query = find.byKey(const Key('address-reference-query'));
Future<void> _search(WidgetTester t, String text) async {
  await t.ensureVisible(_query);
  await t.enterText(_query, text);
  await t.pump(const Duration(milliseconds: 300));
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Прежнее подтверждение видно вместе с примечанием в фильтре ручных решений',
    (t) async {
      const reason = 'Ранее подтверждено вручную в вашей организации';
      final flow = _Flow(status: 'MANUAL')..chosen = _mapAddress;
      flow.api.on('GET', '$_root/rows', (request) {
        final include = request.queryParameters['status'] != 'DISPUTED';
        return FakeReply(200, {
          'total': include ? 1 : 0,
          'items': [
            if (include)
              {
                ...flow.row,
                'reason': reason,
                'manual_comment': 'Сверен корпус',
              },
          ],
        });
      });
      await flow.start(t, width: 320);
      await _tap(t, find.text('Исправлено вручную (1)'));
      expect(flow.api.requests.last.queryParameters['status'], 'MANUAL');
      expect(find.text('Примечание: Сверен корпус'), findsOneWidget);
      expect(t.widget<Text>(find.text(reason)).maxLines, isNull);
      expect(find.byTooltip('Редактировать'), findsOneWidget);
      expect(flow.writes, isEmpty);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Карточки · полный справочник, выбор вне топа, отмена и повторная попытка',
    (t) async {
      final flow = _Flow();
      await flow.start(t);
      expect(
        flow.api.calls.where((c) => !c.startsWith('GET $_root/')),
        isEmpty,
      );
      expect(find.text('Вернуться в реестр'), findsOneWidget);
      expect(find.text('Проверить с Pulse AI'), findsNothing);
      await _tap(t, find.text('Карточки'));
      expect(find.text('Запомнить для всей улицы'), findsNothing);
      await _search(t, 'Садовая');
      await _tap(t, find.byTooltip('Следующие адреса'));
      expect(flow.api.requests.last.queryParameters, {
        'q': 'Садовая',
        'limit': 25,
        'offset': 25,
      });
      expect(find.text('Дом на карте № 475'), findsOneWidget);
      await _tap(t, find.text(_mapAddress));
      expect(find.text('Сопоставить адреса?'), findsOneWidget);
      await _tap(t, find.text('Отмена'));
      expect(flow.writes, isEmpty);
      await _tap(t, find.text(_mapAddress));
      await _tap(t, find.text('Сопоставить'));
      final write = flow.writes.single;
      expect(write.uri.path, '$_root/rows/7');
      expect(write.headers['If-Unmodified-Since'], _revision);
      expect(write.data, {
        'ref_index': 99,
        'action': 'PICK_REFERENCE',
        'apply_to_street': false,
      });
      for (final request in flow.api.requests) {
        expect(request.extra[offlineNoStoreExtraKey], true);
        expect(request.extra[offlineSkipFallbackExtraKey], true);
        expect(request.extra[retrySkipExtraKey], true);
      }
      expect(find.text('Спорных адресов не осталось!'), findsOneWidget);
      expect(find.text('Перейти к скачиванию Excel'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Узкий экран · выбор из карты, отказ 422 виден поверх формы, повторное сохранение',
    (t) async {
      final flow = _Flow(status: 'NOT_FOUND')..fail = 422;
      await flow.start(t, width: 320);
      await _tap(t, find.byTooltip('Редактировать'));
      await _search(t, 'Садовая');
      await _tap(t, find.byTooltip('Следующие адреса'));
      await _tap(t, find.text(_mapAddress));
      await _tap(t, find.text('Сопоставить'));
      expect(
        find.text('Этот дом уже выбран вручную для другого адреса'),
        findsOneWidget,
      );
      await _tap(t, find.text('Понятно'));
      expect(find.text(_mapAddress), findsOneWidget);
      flow.fail = null;
      await _tap(t, find.text(_mapAddress));
      await _tap(t, find.text('Сопоставить'));
      expect(flow.writes, hasLength(2));
      expect(flow.writes.last.data['action'], 'PICK_REFERENCE');
      expect(find.byType(AddressReferenceLookup), findsNothing);
      expect(find.text(_raw), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Свободный адрес, отложенная строка и отклонение не подменяют друг друга',
    (t) async {
      final flow = _Flow();
      await flow.start(t);
      await _tap(t, find.byTooltip('Редактировать'));
      final field = find.widgetWithText(TextField, 'Итоговый адрес для отчёта');
      await t.ensureVisible(field);
      await t.enterText(field, '   ');
      await t.pumpAndSettle();
      await _tap(t, find.text('Сохранить свой вариант'));
      expect(flow.writes, isEmpty);
      await t.enterText(field, _mapAddress);
      await t.pumpAndSettle();
      await _tap(t, find.text('Сохранить свой вариант'));
      expect(flow.writes.single.data['action'], 'CUSTOM_TEXT');
      expect(flow.writes.single.data['custom_text'], _mapAddress);
      await _tap(t, find.text('Не найдено').last);
      expect(flow.writes, hasLength(1));
      await _tap(t, find.text('Отметить отсутствие'));
      expect(flow.writes.last.data['action'], 'MARK_NOT_FOUND');
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      await _tap(t, find.text('Пропустить'));
      expect(flow.writes.last.data['action'], 'SKIPPED');
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Несвежая строка 409 закрывает панель и обновляет таблицу', (
    t,
  ) async {
    final flow = _Flow()..fail = 409;
    await flow.start(t);
    await _tap(t, find.byTooltip('Редактировать'));
    await _tap(t, find.text('Не найдено').last);
    await _tap(t, find.text('Отметить отсутствие'));
    expect(find.text('Строка изменена другим оператором'), findsOneWidget);
    await _tap(t, find.text('Понятно'));
    expect(find.byType(AddressReferenceLookup), findsNothing);
    expect(flow.writes, hasLength(1));
    expect(
      flow.api.calls.where((c) => c == 'GET $_root/rows').length,
      greaterThan(2),
    );
  });
  testWidgets('Обратная привязка из раздела «Только на карте»', (t) async {
    final flow = _Flow();
    await flow.start(t);
    await _tap(t, find.text('Только на карте (1)'));
    await _tap(t, find.text('Привязать'));
    await _search(t, 'Садовая');
    await _tap(t, find.text(_raw));
    expect(find.text('В реестре · строка 39'), findsWidgets);
    await _tap(t, find.text('Сопоставить'));
    expect(flow.writes.single.data['ref_index'], 99);
    expect(flow.writes.single.data['action'], 'PICK_REFERENCE');
    expect(flow.writes.single.headers['If-Unmodified-Since'], _revision);
    expect(find.text('Привязать'), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('Сотруднику без права изменения карты доступен просмотр', (
    t,
  ) async {
    final flow = _Flow();
    await flow.start(t, edit: false);
    expect(find.textContaining('Только просмотр.'), findsOneWidget);
    expect(find.byTooltip('Редактировать'), findsNothing);
    expect(find.text('Карточки'), findsNothing);
    await _tap(t, find.text('Только на карте (1)'));
    expect(find.text(_mapAddress), findsOneWidget);
    expect(find.text('Привязать'), findsNothing);
    expect(flow.writes, isEmpty);
  });
  testWidgets('Иная сессия из истории не может подменить сверку реестра', (
    t,
  ) async {
    final flow = _Flow()..badSession = true;
    await flow.start(t);
    expect(find.text('Не удалось открыть сверку'), findsOneWidget);
    expect(flow.api.calls, ['GET $_root/status']);
    flow.badSession = false;
    await _tap(t, find.text('Повторить'));
    expect(find.text('Вернуться в реестр'), findsOneWidget);
  });
  testWidgets(
    'Поиск игнорирует запоздалый ответ и показывает повтор при ошибке',
    (t) async {
      final first = Completer<ReferencePage>();
      const item = MatcherReferenceItem(
        refIndex: 99,
        refRaw: _mapAddress,
        meta: {},
      );
      var fail = true;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddressReferenceLookup(
              source: _raw,
              busy: false,
              onPick: (_) {},
              search: (query, offset, limit) async {
                if (query == 'старый') return first.future;
                if (fail) throw Exception('Сеть');
                return (items: [item], total: 1);
              },
            ),
          ),
        ),
      );
      await t.enterText(_query, 'старый');
      await t.pump(const Duration(milliseconds: 300));
      await _search(t, 'новый');
      expect(find.text('Повторить поиск'), findsOneWidget);
      fail = false;
      await _tap(t, find.text('Повторить поиск'));
      expect(find.text(_mapAddress), findsOneWidget);
      await _tap(t, find.byTooltip('Очистить поиск по справочнику'));
      first.complete((items: [item], total: 1));
      await t.pumpAndSettle();
      expect(find.text(_mapAddress), findsNothing);
    },
  );
}
