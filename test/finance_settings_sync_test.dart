import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_policy.dart';
import 'package:teploservice_flutter/finance/finance_setup.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';

class _Live extends FinanceSync {
  @override
  bool offline = false;
  @override
  bool denied = false;
  @override
  int get pending => 0;
  @override
  DateTime? get snapshotTime => null;
  final drafts = <String, Map<String, dynamic>>{};
  @override
  Future<void> saveDraft(String key, Map<String, dynamic> value) async {
    drafts[key] = value;
  }

  @override
  Future<Map<String, dynamic>?> readDraft(String key) async => drafts[key];
  @override
  Future<void> deleteDraft(String key) async => drafts.remove(key);
  @override
  void openQueue(BuildContext context) {}
  @override
  void reconnect() => refresh();
  void refresh() {
    notifyListeners();
    changed();
  }
}

class _Api extends FinanceApi {
  _Api() : super(Dio()) {
    bindFinanceSync(this, live);
  }
  final live = _Live();
  final saved = <Map<String, dynamic>>[];
  bool ready = false;
  String zone = 'Europe/Moscow';
  bool enabled = true;
  int version = 1;
  bool reject = false;
  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    switch (path) {
      case '/context':
        return {'enabled': enabled, 'timezone': zone};
      case '/readiness':
        return {
          'ready': ready,
          'checks': [],
          'accounts': [],
          'date_from': '2026-04-01',
          'date_to': '2026-04-30',
          'timezone': zone,
        };
      case '/policy':
        return {
          'active': version,
          'today': '2026-04-02',
          'versions': [
            {
              'version': version,
              'effective_on': '2026-04-01',
              'approved_name': 'Руководитель',
              for (final k in ['act', 'funds', 'purchases', 'net_pay', 'gph'])
                k: 'Редакция $version — $k',
            },
          ],
        };
      default:
        throw StateError(path);
    }
  }

  @override
  Future<dynamic> put(String path, [Object? data]) async {
    final values = data as Map<String, dynamic>;
    saved.add(values);
    if (reject) {
      final req = RequestOptions(path: path);
      throw DioException(
        requestOptions: req,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: req,
          statusCode: 409,
          data: {'detail': 'Данные уже изменены.'},
        ),
      );
    }
    if (path == '/settings') {
      zone = values['timezone'];
      enabled = values['enabled'];
    } else {
      version++;
    }
    return values;
  }
}

Future<void> _open(WidgetTester t, _Api api, Widget child) async {
  await t.pumpWidget(
    ProviderScope(
      overrides: [financeApiProvider.overrideWithValue(api)],
      child: MaterialApp(home: child),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, String label) async {
  await t.pumpAndSettle();
  final target = find.text(label);
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'a live update reloads readiness and hides results when revoked',
    (t) async {
      final api = _Api();
      await _open(t, api, const FinanceSetup(readiness: true));
      expect(find.text('Есть вопросы к учёту'), findsOneWidget);
      api.ready = true;
      api.live.refresh();
      await t.pumpAndSettle();
      expect(find.text('Контрольные проверки пройдены'), findsOneWidget);
      api.live.denied = true;
      api.live.refresh();
      await t.pumpAndSettle();
      expect(find.text('Контрольные проверки пройдены'), findsNothing);
      expect(find.textContaining('Доступ изменился'), findsOneWidget);
    },
  );

  testWidgets(
    'settings compare the baseline, keep dirty text and reject conflicting saves',
    (t) async {
      final api = _Api();
      await _open(t, api, const FinanceSetup());
      api.zone = 'Asia/Kazan';
      api.live.refresh();
      await t.pumpAndSettle();
      expect(find.text('Asia/Kazan'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'Asia/Irkutsk');
      api.enabled = false;
      api.live.refresh();
      await t.pumpAndSettle();
      expect(find.text('Asia/Irkutsk'), findsOneWidget);
      expect(
        find.textContaining('проведение операций отключено'),
        findsOneWidget,
      );
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Сохранить настройки'),
            )
            .onPressed,
        isNull,
      );
      await _tap(t, 'Сверено, оставить мой ввод');
      api.reject = true;
      await _tap(t, 'Сохранить настройки');
      await _tap(t, 'Применить');
      expect(api.saved.single, {
        'timezone': 'Asia/Irkutsk',
        'enabled': true,
        'expected_timezone': 'Asia/Kazan',
        'expected_enabled': false,
      });
      expect(find.text('Asia/Irkutsk'), findsOneWidget);
      expect(find.text('Данные уже изменены.'), findsOneWidget);
    },
  );

  testWidgets(
    'an offline draft is restored only after confirmation and never replayed',
    (t) async {
      final api = _Api();
      api.live.offline = true;
      await _open(t, api, const FinanceSetup());
      expect(find.text('Без сети'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'Asia/Irkutsk');
      await t.pumpAndSettle();
      await _tap(t, 'Сохранить черновик');
      expect(api.live.drafts, hasLength(1));
      expect(api.saved, isEmpty);
      await t.pumpWidget(const SizedBox());
      api.live.offline = false;
      api.zone = 'Asia/Novosibirsk';
      await _open(t, api, const FinanceSetup());
      expect(find.text('Asia/Novosibirsk'), findsOneWidget);
      await _tap(t, 'Открыть черновик');
      expect(
        find.textContaining('После сохранения данные изменились'),
        findsOneWidget,
      );
      await _tap(t, 'Отмена');
      expect(find.text('Asia/Novosibirsk'), findsOneWidget);
      await _tap(t, 'Открыть черновик');
      await _tap(t, 'Восстановить');
      expect(find.text('Asia/Irkutsk'), findsOneWidget);
      expect(api.saved, isEmpty);
      await _tap(t, 'Сверено, оставить мой ввод');
      await _tap(t, 'Сохранить настройки');
      await _tap(t, 'Применить');
      expect(api.saved.single['expected_timezone'], 'Asia/Novosibirsk');
      expect(api.live.drafts, isEmpty);
    },
  );

  testWidgets(
    'policy live version is shown while the original input remains protected',
    (t) async {
      final api = _Api();
      await _open(t, api, const FinancePolicy());
      await t.enterText(find.byType(TextFormField).first, 'Моё решение');
      api.version++;
      api.live.refresh();
      await t.pumpAndSettle();
      expect(find.text('Действует версия №2'), findsOneWidget);
      expect(find.text('Моё решение'), findsOneWidget);
      expect(find.textContaining('Последняя редакция №2'), findsOneWidget);
      await _tap(t, 'Сохранить черновик');
      expect(api.live.drafts.keys.single, 'ui/settings/policy');
      await _tap(t, 'Взять текущие данные');
      expect(find.text('Редакция 2 — funds'), findsOneWidget);
      expect(api.saved, isEmpty);
      await _tap(t, 'Открыть черновик');
      await _tap(t, 'Восстановить');
      await _tap(t, 'Сверено, оставить мой ввод');
      await _tap(t, 'Утвердить редакцию');
      expect(api.saved, isEmpty);
      await _tap(t, 'Утвердить');
      expect(api.saved.single['version'], 2);
      expect(api.saved.single['funds'], 'Моё решение');
      expect(api.live.drafts, isEmpty);
    },
  );

  testWidgets('a changed server setting during confirmation prevents the PUT', (
    t,
  ) async {
    final api = _Api();
    await _open(t, api, const FinanceSetup());
    await t.enterText(find.byType(TextField), 'Asia/Irkutsk');
    await t.pumpAndSettle();
    await _tap(t, 'Сохранить настройки');
    api.enabled = false;
    await _tap(t, 'Применить');
    expect(api.saved, isEmpty);
    expect(
      find.textContaining('проведение операций отключено'),
      findsOneWidget,
    );
    expect(find.text('Asia/Irkutsk'), findsOneWidget);
    await _tap(t, 'Взять текущие данные');
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      'Europe/Moscow',
    );
  });

  testWidgets(
    'revoked permission or loss of connectivity during approval cannot change rules',
    (t) async {
      final api = _Api();
      await _open(t, api, const FinancePolicy());
      await t.enterText(find.byType(TextFormField).first, 'Новое решение');
      await _tap(t, 'Утвердить редакцию');
      api.live.offline = true;
      api.live.refresh();
      await t.pumpAndSettle();
      await _tap(t, 'Утвердить');
      expect(api.saved, isEmpty);
      expect(find.text('Новое решение'), findsOneWidget);
      await _tap(t, 'Сохранить черновик');
      await _tap(t, 'Удалить черновик');
      await _tap(t, 'Отмена');
      expect(api.live.drafts, isNotEmpty);
      await _tap(t, 'Удалить черновик');
      await _tap(t, 'Удалить');
      expect(api.live.drafts, isEmpty);
      api.live.denied = true;
      api.live.refresh();
      await t.pumpAndSettle();
      expect(find.text('Новое решение'), findsNothing);
      expect(api.saved, isEmpty);
    },
  );
}
