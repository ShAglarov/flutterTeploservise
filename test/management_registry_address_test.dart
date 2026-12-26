import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/screens/address_compare_screen.dart';
import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';

const prefix = fixture.prefix;
const session = 'отдельная проверка';
const check = {
  'session_id': session,
  'total': 42,
  'matched': 38,
  'refined': 6,
  'manual': 1,
  'manual_unavailable': 1,
  'disputed': 1,
  'missing': 2,
  'blocked': 0,
  'token': 'тестовая версия проверки',
  'message': 'Проверьте корпус у спорного адреса',
  'ready': true,
  'can_open': true,
};
const step = 'Перейти к назначениям';
const restart = 'Повторить сверку адресов';

class _Scenario {
  final String source;
  final List<String> roles;
  bool ready = true, canOpen = true, conflict = false;
  String token = check['token'] as String, sid = session;
  String status = 'addresses';
  late final FakeAdapter api;
  _Scenario({this.source = 'gji', this.roles = fixture.operator}) {
    api = fixture.fixture(roles: roles)
      ..on(
        'GET',
        '$prefix/imports',
        (_) => FakeReply(200, fixture.page(preview)),
      )
      ..on('GET', '$prefix/imports/2/preview', (_) => FakeReply(200, preview))
      ..on('POST', '$prefix/imports/2/compare-addresses', (_) {
        status = 'addresses';
        ready = true;
        return FakeReply(200, preview);
      })
      ..on('POST', '$prefix/imports/2/confirm-addresses', (_) {
        if (conflict) return const FakeReply(409);
        status = 'review';
        return FakeReply(200, preview);
      });
  }
  Map<String, dynamic> get preview => {
    ...fixture.batch,
    'source': source,
    'status': status,
    if (source != 'docx')
      'address_check': {
        ...check,
        'can_open': canOpen,
        'ready': ready,
        'token': token,
        'session_id': sid,
      },
  };
  Future<void> start(WidgetTester t) async {
    await fixture.mount(t, api);
    await fixture.tap(t, 'Загрузки');
  }

  Iterable<RequestOptions> get writes =>
      api.requests.where((r) => r.method == 'POST');
}

void main() {
  testWidgets(
    'Прежние подтверждения входят в число ручных привязок на всех этапах',
    (t) async {
      final upload = _Scenario();
      var reused = 2;
      upload.api.on(
        'GET',
        '$prefix/imports/2/preview',
        (_) => FakeReply(200, {
          ...upload.preview,
          'address_check': {
            ...check,
            'total': 45,
            'manual': 4,
            'reused': reused,
          },
        }),
      );
      await upload.start(t);
      const notice = 'Ранее подтверждено вручную в вашей организации · 2 из 4';
      expect(find.text(notice), findsOneWidget);
      expect(
        find.textContaining('фильтр «Исправлено вручную»'),
        findsOneWidget,
      );
      final manual = find
          .ancestor(of: find.text('Вручную'), matching: find.byType(Row))
          .first;
      expect(
        find.descendant(of: manual, matching: find.text('4')),
        findsOneWidget,
      );
      expect(find.text('38'), findsOneWidget);
      await fixture.tap(t, step);
      expect(find.text(notice), findsOneWidget);
      expect(find.textContaining('фильтр «Исправлено вручную»'), findsNothing);
      await fixture.tap(t, 'Опубликовать');
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(notice),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('только на карте вашей организации'),
        findsOneWidget,
      );
      await fixture.tap(t, 'Назад');
      reused = 0;
      await t.tap(find.byTooltip('Обновить'));
      await t.pumpAndSettle();
      expect(find.textContaining('Ранее подтверждено вручную'), findsNothing);
      expect(upload.writes, hasLength(1));
    },
  );

  for (final historyOnly in [true, false]) {
    testWidgets(
      'Завершение проверки учитывает режим загрузки истории · $historyOnly',
      (t) async {
        final upload = _Scenario(source: 'admin')..status = 'review';
        upload.api.on(
          'GET',
          '$prefix/imports/2/preview',
          (_) => FakeReply(200, {
            ...upload.preview,
            'history_only': historyOnly,
            'registry_unchanged': true,
            'changes': [],
            'issues': [],
            'stats': {'changes': 0, 'issues': 0},
            'address_check': {...check, 'manual_unavailable': 0, 'reused': 1},
          }),
        );
        await upload.start(t);
        await t.scrollUntilVisible(
          find.text('Завершить проверку'),
          300,
          scrollable: find
              .ancestor(
                of: find.textContaining('Новых изменений в общем реестре'),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await fixture.tap(t, 'Завершить проверку');
        expect(find.text('Завершить проверку?'), findsOneWidget);
        expect(
          find.textContaining('только на карте вашей организации'),
          historyOnly ? findsNothing : findsOneWidget,
        );
        expect(upload.writes, isEmpty);
      },
    );
  }

  for (final replaced in [false, true]) {
    testWidgets(
      'Переход из сверки проверяет обновлённый результат, смена сессии $replaced',
      (t) async {
        final upload = _Scenario();
        await upload.start(t);
        final button = find.text('Открыть сравнение адресов');
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        await t.tap(button);
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
        final screen = find.byType(AddressCompareScreen);
        expect(
          t.widget<AddressCompareScreen>(screen).canProceedToRegistry,
          isTrue,
        );
        upload.token = 'после ручной правки';
        if (replaced) upload.sid = 'чужая сессия';
        Navigator.of(t.element(screen)).pop(true);
        await t.pumpAndSettle();
        if (replaced) {
          expect(upload.writes, isEmpty);
        } else {
          expect(
            upload.writes.single.uri.path,
            '$prefix/imports/2/confirm-addresses',
          );
          expect(upload.writes.single.data['token'], upload.token);
          expect(find.text('Назначения УК'), findsOneWidget);
        }
      },
    );
  }
  testWidgets('Сверка адресов предшествует назначениям и публикации', (
    t,
  ) async {
    final upload = _Scenario();
    await upload.start(t);
    expect(find.text('1. Сверка адресов'), findsOneWidget);
    expect(find.text('2. Назначения УК'), findsOneWidget);
    expect(find.text('3. Публикация и ГИС ЖКХ'), findsOneWidget);
    expect(find.text('Опубликовать'), findsNothing);
    expect(find.text('Сравнить · 1'), findsNothing);
    expect(find.text('Проверьте корпус у спорного адреса'), findsOneWidget);
    expect(find.text('Спорных'), findsOneWidget);
    expect(
      find.textContaining('уточнено по адресу и периодам · 6'),
      findsOneWidget,
    );
    expect(find.text('Не найдено'), findsOneWidget);
    expect(find.text('Заблокировано'), findsOneWidget);
    await fixture.tap(t, step);
    expect(
      upload.writes.single.uri.path,
      '$prefix/imports/2/confirm-addresses',
    );
    expect(upload.writes.single.data, {
      'revision': 8,
      'grant_version': 3,
      'token': check['token'],
    });
    expect(find.text('Итог сверки адресов'), findsOneWidget);
    expect(find.text('Назначения УК'), findsOneWidget);
    expect(find.text('Опубликовать'), findsOneWidget);
    await fixture.tap(t, 'Вернуться к сверке адресов');
    expect(upload.writes.last.uri.path, '$prefix/imports/2/compare-addresses');
    expect(upload.writes.last.uri.queryParameters, {'keep_session': 'true'});
    expect(upload.writes.last.data, {'revision': 8, 'grant_version': 3});
    expect(find.text('Опубликовать'), findsNothing);
    expect(find.text(step), findsOneWidget);
  });

  testWidgets(
    'Оператор администрации без публикации повторяет сверку без файла',
    (t) async {
      final upload = _Scenario(source: 'admin', roles: ['admin'])
        ..ready = false
        ..canOpen = false;
      await upload.start(t);
      expect(find.text('Открыть сравнение адресов'), findsNothing);
      expect(find.text(step), findsNothing);
      await fixture.tap(t, restart);
      await fixture.tap(t, 'Начать заново');
      expect(upload.writes.single.data, {'revision': 8, 'grant_version': 3});
      await fixture.tap(t, step);
      expect(find.text('Назначения УК'), findsOneWidget);
      expect(find.text('Опубликовать'), findsNothing);
      expect(upload.writes, hasLength(2));
    },
  );

  testWidgets('409 не пропускает назначение и предлагает повторную сверку', (
    t,
  ) async {
    final upload = _Scenario()..conflict = true;
    await upload.start(t);
    await fixture.tap(t, step);
    expect(find.text('Опубликовать'), findsNothing);
    expect(find.text(restart), findsOneWidget);
    upload.conflict = false;
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await fixture.tap(t, restart);
    expect(find.text('Начать новую сверку?'), findsOneWidget);
    expect(
      find.textContaining('сохранённые при публикации или завершении проверки'),
      findsOneWidget,
    );
    expect(find.textContaining('Черновые решения сбросятся.'), findsOneWidget);
    expect(upload.writes, hasLength(1));
    await fixture.tap(t, 'Начать заново');
    expect(upload.writes.last.uri.queryParameters, isEmpty);
    expect(upload.writes.last.uri.path, '$prefix/imports/2/compare-addresses');
    expect(find.text(step), findsOneWidget);
  });

  testWidgets(
    'Ограничение ручных привязок видно и до, и при подтверждении публикации',
    (t) async {
      final upload = _Scenario()..status = 'review';
      await upload.start(t);
      expect(
        find.textContaining('Ручные привязки, которые не будут применены · 1'),
        findsOneWidget,
      );
      await t.drag(
        find.textContaining('Ручные привязки, которые не будут применены · 1'),
        const Offset(0, -420),
      );
      await t.pumpAndSettle();
      await fixture.tap(t, 'Опубликовать');
      final dialog = find.byType(AlertDialog);
      expect(
        find.descendant(
          of: dialog,
          matching: find.text('Проверьте корпус у спорного адреса'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: dialog,
          matching: find.textContaining(
            'Ручные привязки, которые не будут применены · 1',
          ),
        ),
        findsOneWidget,
      );
      expect(upload.writes, isEmpty);
    },
  );

  testWidgets('Word идёт прямо в предварительную сверку реквизитов', (t) async {
    final upload = _Scenario(source: 'docx')..status = 'review';
    await upload.start(t);
    expect(find.text('1. Сверка адресов'), findsNothing);
    expect(find.text(step), findsNothing);
    expect(find.text('Опубликовать'), findsOneWidget);
  });

  testWidgets(
    'Существующая сессия открывается по идентификатору и перечитывается при возврате',
    (t) async {
      final upload = _Scenario()..ready = false;
      await upload.start(t);
      final button = find.text('Открыть сравнение адресов');
      await t.ensureVisible(button);
      await t.pumpAndSettle();
      await t.tap(button);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(
        t
            .widget<AddressCompareScreen>(find.byType(AddressCompareScreen))
            .initialSessionId,
        session,
      );
      expect(
        t
            .widget<AddressCompareScreen>(find.byType(AddressCompareScreen))
            .registryComparison,
        isTrue,
      );
      upload.ready = true;
      Navigator.of(t.element(find.byType(AddressCompareScreen))).pop();
      await t.pumpAndSettle();
      expect(find.text(step), findsOneWidget);
      expect(upload.writes, isEmpty);
    },
  );
}
