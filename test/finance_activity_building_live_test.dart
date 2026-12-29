import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/building_year/screens.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

typedef _Map = Map<String, dynamic>;

const _key = 'ui/activity/building-year/42/2025';
const _path = '/building-year/42/2025';
const _save = 'Сохранить версию';
const _pdf = 'Скачать PDF';
const _management = '3. Управление домом';

_Map _copy(Object? data) => jsonDecode(jsonEncode(data)) as _Map;

_Map _form(String amount) => {
  'address': 'Учебная, д. 42',
  'manager': 'УК Пример',
  'owners': <String, dynamic>{},
  'tenants': <String, dynamic>{},
  'maintenance': <dynamic>[],
  'repairs': <dynamic>[],
  'management': amount,
};

class _FakeSync extends FinanceSync {
  final drafts = <String, _Map>{};
  bool failSave = false;
  int saves = 0;

  @override
  bool offline = false;
  @override
  bool denied = false;
  void publish() => notifyListeners();
  @override
  int get pending => 0;
  @override
  DateTime? get snapshotTime => null;
  @override
  void openQueue(BuildContext context) {}
  @override
  void reconnect() {}

  @override
  Future<_Map?> readDraft(String key) async =>
      drafts.containsKey(key) ? _copy(drafts[key]) : null;

  @override
  Future<void> saveDraft(String key, _Map value) async {
    saves++;
    if (failSave) throw StateError('Ошибка локального хранилища');
    drafts[key] = _copy(value);
  }

  @override
  Future<void> deleteDraft(String key) async {
    drafts.remove(key);
  }
}

class _Api extends FinanceApi {
  _Api() : super(Dio());

  int version = 2;
  bool multiple = false;
  bool archived = false;
  bool withWork = false;
  String? preset;
  final reads = <String>[];
  final writes = <String>[];
  _Map? saved;
  _Map? exportQuery;
  Completer<void>? nextRead;

  _Map _report(String path, int selected, [_Map? form]) => {
    'house_id': int.parse(path.split('/')[2]),
    'year': int.parse(path.split('/').last),
    'version': selected,
    'archived': archived,
    'form': form ?? _form(preset ?? '${selected}00.00'),
    'versions': [
      for (int i = version; i > 0; i--)
        {'version': i, 'actor_id': 7, 'created_at': '2026-03-20T00:00:00Z'},
    ],
    'checks': {
      'missing': <String>[],
      'warnings': <String>[],
      'maintenance': <String, dynamic>{},
      'payments': <String, dynamic>{},
      'costs': <dynamic>[],
    },
    'work_records': <dynamic>[
      if (withWork)
        {'month': 7, 'work_code': 'Ремонт крыши', 'fact_total_cost': '7000.00'},
    ],
  };

  @override
  Future<dynamic> get(String path, {_Map? query}) async {
    if (path == '/building-year/houses') {
      return {
        'year': 2026,
        'houses': [
          {
            'id': 42,
            'name': 'Учебная, д. 42',
            'verified_kind': true,
            if (archived) ...{
              'archived': true,
              'years': [2025],
            },
          },

          if (multiple)
            {'id': 64, 'name': 'Учебная, д. 64', 'verified_kind': true},
        ],
      };
    }
    reads.add(path);
    final data = _report(path, query?['version'] ?? version);
    // Ответ уже сформирован. Изменения во время ожидания он не содержит.
    final wait = nextRead;
    nextRead = null;
    if (wait != null) await wait.future;
    return data;
  }

  @override
  Future<dynamic> put(String path, [Object? data]) async {
    writes.add(path);
    saved = _copy(data);
    return _report(path, ++version, saved!['form']);
  }

  @override
  Future<Uint8List> bytes(String path, {_Map? query}) async {
    exportQuery = query;
    throw const FormatException(); // Без системного диалога в тесте.
  }
}

Future<void> _open(
  WidgetTester tester,
  _Api api, {
  double width = 760,
  bool canEdit = true,
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            permissions: {
              'finance.read': true,
              'finance.manage': canEdit,
              'finance.export': true,
            },
            isLoaded: true,
          ),
        ),
      ],
      child: const MaterialApp(home: BuildingYearScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final finder = find.text(label).last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _select(WidgetTester tester, int index, String label) async {
  await tester.tap(find.byType(DropdownButton<int>).at(index));
  await tester.pumpAndSettle();
  await _tap(tester, label);
}

DropdownButton<int> _history(WidgetTester tester) =>
    tester.widget<DropdownButton<int>>(find.byType(DropdownButton<int>).last);

VoidCallback? _action(WidgetTester tester, String text) => tester
    .widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text(text),
        matching: find.bySubtype<ButtonStyleButton>(),
      ),
    )
    .onPressed;

Future<void> _edit(WidgetTester tester, String amount) async {
  await _tap(tester, _management);
  await tester.enterText(find.byType(TextFormField).first, amount);
}

void main() {
  late _FakeSync sync;
  late _Api api;

  setUp(() {
    sync = _FakeSync();
    api = _Api();
    bindFinanceSync(api, sync);
  });
  tearDown(() {
    sync.dispose();
    api.close();
  });

  testWidgets('События обновляют выбранные дом и год без дублей версий', (
    tester,
  ) async {
    api.multiple = true;
    await _open(tester, api);
    await _select(tester, 0, 'Учебная, д. 64');
    await _select(tester, 1, '2026');
    api.reads.clear();
    api.version = 3;
    for (var i = 0; i < 2; i++) {
      sync.changed();
      await tester.pumpAndSettle();
      expect(_history(tester).value, 3);
      expect(_history(tester).items!.map((item) => item.value), [3, 2, 1]);
    }
    expect(api.reads, ['/building-year/64/2026', '/building-year/64/2026']);
  });

  testWidgets('Новая версия не переключает открытый архив и его PDF', (
    tester,
  ) async {
    await _open(tester, api);
    await _select(tester, 2, '№ 1 · 2026-03-20 · сотрудник № 7');
    api.version = 3;
    sync.changed();
    await tester.pumpAndSettle();
    expect(_history(tester).value, 1);
    expect(find.textContaining('архивная версия'), findsOneWidget);
    expect(find.text(_save), findsNothing);
    await _tap(tester, _pdf);
    expect(api.exportQuery, {'version': 1});
  });

  testWidgets('События во время загрузки требуют одной повторной сверки', (
    tester,
  ) async {
    await _open(tester, api);
    final waiting = Completer<void>();
    api.nextRead = waiting;
    api.reads.clear();
    await tester.tap(find.byTooltip('Обновить'));
    await tester.pump();
    api.version = 3;
    sync.changed();
    sync.changed();
    await tester.pump();
    expect(api.reads, [_path]);
    waiting.complete();
    await tester.pumpAndSettle();
    expect(api.reads, [_path, _path]);
    expect(_history(tester).value, 3);
  });

  testWidgets('Обновление сохраняет ввод и предупреждает о конфликте', (
    tester,
  ) async {
    await _open(tester, api);
    await _edit(tester, '731,65');
    sync.changed();
    await tester.pumpAndSettle();
    expect(find.text('731,65'), findsOneWidget);
    expect(_action(tester, _save), isNotNull);
    api.version = 3;
    sync.changed();
    await tester.pumpAndSettle();
    expect(find.textContaining('На сервере новая версия'), findsWidgets);
    expect(find.text('731,65'), findsOneWidget);
    expect(_action(tester, _save), isNull);
    expect(_action(tester, _pdf), isNull);
    await tester.pump(const Duration(milliseconds: 450));
    expect(api.writes, isEmpty);
  });

  testWidgets('Без сети ввод сохраняется после паузы и восстанавливается', (
    tester,
  ) async {
    sync.offline = true;
    await _open(tester, api);
    expect(_action(tester, _pdf), isNull);
    await _edit(tester, '73');
    await tester.pump(const Duration(milliseconds: 220));
    await tester.enterText(find.byType(TextFormField).first, '731,65');
    await tester.pump(const Duration(milliseconds: 399));
    expect(_action(tester, _save), isNull);
    expect(_action(tester, _pdf), isNull);
    expect(sync.saves, 0);
    await tester.pump(const Duration(milliseconds: 1));
    expect(sync.saves, 1);
    final draft = sync.drafts[_key]!;
    expect(draft['house_id'], 42);
    expect(draft['year'], 2025);
    expect(draft['version'], 2);
    expect(draft['form'], _form('731,65'));
    expect(api.writes, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    sync.offline = false;
    await _open(tester, api);
    expect(find.text('Удалить черновик'), findsOneWidget);
    await _tap(tester, 'Восстановить');
    await _tap(tester, _management);
    expect(find.text('731,65'), findsOneWidget);
    expect(_action(tester, _pdf), isNull);
    await _tap(tester, _save);
    await tester.pump(const Duration(milliseconds: 500));
    expect(api.writes, [_path]);
    expect(api.saved!['version'], 2);
    expect(api.saved!['form']['management'], '731,65');
    expect(sync.drafts, isEmpty);
  });

  testWidgets('Старый черновик не применяется поверх новой версии', (
    tester,
  ) async {
    sync.drafts[_key] = {
      'house_id': 42,
      'year': 2025,
      'version': 1,
      'form': _form('901,12'),
    };
    await _open(tester, api);
    expect(find.textContaining('На сервере новая версия'), findsWidgets);
    expect(find.text('Восстановить'), findsNothing);
    expect(_action(tester, _save), isNull);
    await _tap(tester, _management);
    expect(find.text('200.00'), findsOneWidget);
    expect(find.text('901,12'), findsNothing);
    expect(sync.drafts[_key]!['version'], 1);
    await _tap(tester, 'Удалить черновик');
    expect(sync.drafts, isEmpty);
    expect(api.writes, isEmpty);
  });

  testWidgets('Ошибка записи черновика видна и не стирает поле', (
    tester,
  ) async {
    sync.failSave = true;
    await _open(tester, api);
    await _edit(tester, '991,17');
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    expect(find.textContaining('Не удалось сохранить черновик'), findsWidgets);
    expect(find.text('991,17'), findsOneWidget);
    expect(sync.drafts, isEmpty);
    expect(api.writes, isEmpty);
  });

  testWidgets(
    'Пока открыт диалог, события ждут его закрытия и не стирают ввод',
    (tester) async {
      await _open(tester, api);
      await _edit(tester, '99,99');
      await tester.tap(find.byTooltip('Обновить'));
      await tester.pumpAndSettle();
      api.version = 3;
      sync.changed();
      await tester.pumpAndSettle();
      expect(api.reads, [_path]);
      await _tap(tester, 'Продолжить ввод');
      expect(api.reads, [_path, _path]);
      expect(find.text('99,99'), findsOneWidget);
      expect(find.textContaining('На сервере новая версия'), findsOneWidget);
    },
  );

  testWidgets(
    'Неполная форма с работами остаётся в своём году после смены фильтра',
    (tester) async {
      api.withWork = true;
      sync.offline = true;
      await _open(tester, api);
      await _tap(tester, 'Фиксации работ дома · 1');
      await _tap(tester, 'В ремонт');
      await _select(tester, 1, '2026');
      await _tap(tester, 'Оставить черновик');
      expect(sync.drafts[_key]!['form']['repairs'].single['cost'], '7000.00');
      expect(find.text('Восстановить'), findsNothing);
      await _select(tester, 1, '2025');
      await _tap(tester, 'Восстановить');
      await _tap(tester, '2. Текущий ремонт');
      expect(find.text('7000.00'), findsOneWidget);
      expect(api.writes, isEmpty);
    },
  );

  testWidgets('Изменение реквизитов нулевой версии проверяется до PUT', (
    tester,
  ) async {
    api.version = 0;
    await _open(tester, api);
    await _edit(tester, '21,09');
    api.preset = '87,34';
    await _tap(tester, _save);
    expect(api.writes, isEmpty);
    expect(find.textContaining('На сервере новая версия'), findsOneWidget);
    expect(find.text('21,09'), findsOneWidget);
    expect(sync.drafts[_key]!['form']['management'], '21,09');
    await _open(tester, api);
    expect(find.text('Восстановить'), findsNothing);
    await _tap(tester, 'Посмотреть черновик');
    expect(find.byType(SelectableText), findsOneWidget);
  });

  testWidgets('Ошибка хранилища отменяет переход до повтора записи', (
    tester,
  ) async {
    sync.failSave = true;
    await _open(tester, api);
    await _edit(tester, '99,75');
    await _select(tester, 1, '2026');
    await _tap(tester, 'Оставить черновик');
    expect(find.text('99,75'), findsOneWidget);
    expect(api.reads, [_path]);
    sync.failSave = false;
    await _tap(tester, 'Повторить сохранение черновика');
    expect(sync.drafts[_key]!['form']['management'], '99,75');
  });

  testWidgets('Узкий экран, архив и отзыв доступа при фоновом запросе', (
    tester,
  ) async {
    api.archived = true;
    sync.offline = true;
    await _open(tester, api, width: 320);
    expect(find.byType(FinanceSyncBar), findsOneWidget);
    expect(find.textContaining('Без сети'), findsOneWidget);
    expect(find.text(_save), findsNothing);
    expect(_action(tester, _pdf), isNull);
    expect(tester.takeException(), isNull);
    final waiting = Completer<void>();
    api.nextRead = waiting;
    sync.offline = false;
    sync.changed();
    await tester.pump();
    sync.denied = true;
    sync.publish();
    await tester.pumpAndSettle();
    waiting.complete();
    await tester.pumpAndSettle();
    expect(find.byType(DropdownButton<int>), findsNothing);
    expect(find.textContaining('Доступ изменился'), findsOneWidget);
    expect(find.text(_pdf), findsNothing);
  });

  testWidgets('По праву чтения форма доступна без личного черновика', (
    tester,
  ) async {
    sync.drafts[_key] = {
      'house_id': 42,
      'year': 2025,
      'version': 2,
      'form': _form('999'),
    };
    await _open(tester, api, canEdit: false);
    expect(find.text(_save), findsNothing);
    expect(find.text('Восстановить'), findsNothing);
    await _tap(tester, _management);
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField).first).enabled,
      isNot(false),
    );
    expect(
      tester.widget<EditableText>(find.byType(EditableText).first).readOnly,
      isTrue,
    );
    expect(find.text('999'), findsNothing);
  });
}
