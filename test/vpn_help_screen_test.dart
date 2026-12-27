import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/screens/vpn_help_screen.dart';
import 'package:teploservice_flutter/services/server_manager.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

const _server = 'https://standart.teploservis05.ru/api/v1';
const _route = '161.104.16.166/32';
const _copy = Key('vpn_copy');
const _happ = Key('vpn_happ');
const _check = Key('vpn_check');

Future<void> _show(
  WidgetTester tester,
  Widget page, {
  double scale = 1,
  bool dark = false,
  double width = 390,
}) async {
  tester.view.physicalSize = Size(width, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      theme: (dark ? AppTheme.darkTheme : AppTheme.lightTheme).copyWith(
        platform: TargetPlatform.iOS,
      ),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Key key) async {
  final b = find.byKey(key);
  if (b.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      b,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(b);
  await tester.pump();
  await tester.tap(b);
  await tester.pump();
}

void main() {
  testWidgets(
    'Копирует ровно один маршрут. Если Happ недоступен, остаётся инструкция',
    (tester) async {
      var opens = 0;
      var fail = false;
      final values = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          if (fail) throw PlatformException(code: 'clipboard');
          values.add(call.arguments['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await _show(
        tester,
        VpnGuide(
          baseUrl: _server,
          openHapp: () async {
            opens++;
            return false;
          },
        ),
      );
      expect(values, isEmpty);
      expect(opens, 0);
      expect(find.textContaining('Dev Settings'), findsOneWidget);
      await _tap(tester, _copy);
      expect(values, [_route]);
      expect(find.text('Адрес скопирован'), findsOneWidget);
      fail = true;
      await _tap(tester, _copy);
      expect(find.textContaining('Не удалось скопировать'), findsOneWidget);
      await _tap(tester, _happ);
      expect(opens, 1);
      expect(
        find.textContaining('Откройте приложение вручную'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
    skip: kIsWeb,
  );

  testWidgets(
    'Проверка по запросу, без двойного старта и ложного подтверждения VPN',
    (tester) async {
      final pending = Completer<bool>();
      final urls = <String>[];
      await _show(
        tester,
        VpnGuide(
          baseUrl: _server,
          probe: (url) async {
            urls.add(url);
            return urls.length == 1 ? pending.future : true;
          },
        ),
      );
      expect(urls, isEmpty);
      await _tap(tester, _check);
      expect(find.text('Проверяем…'), findsOneWidget);
      await _tap(tester, _check);
      expect(urls, [_server]);
      pending.complete(false);
      await tester.pumpAndSettle();
      expect(find.textContaining('Сервер не ответил'), findsOneWidget);
      await _tap(tester, _check);
      await tester.pumpAndSettle();
      final result = find.textContaining('Сервер отвечает');
      expect(result, findsOneWidget);
      expect(tester.getBottomLeft(result).dy, lessThanOrEqualTo(780));
      expect(find.textContaining('нельзя определить маршрут'), findsOneWidget);
      expect(urls, [_server, _server]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('При смене сервера скрывает прежнее исключение и результат', (
    tester,
  ) async {
    final stream = StreamController<ServerManagerState>();
    addTearDown(stream.close);
    await _show(
      tester,
      ProviderScope(
        overrides: [serverStateProvider.overrideWith((ref) => stream.stream)],
        child: const VpnHelpScreen(),
      ),
    );
    stream.add(const ServerManagerState());
    await tester.pumpAndSettle();
    expect(find.byKey(_copy), findsOneWidget);
    stream.add(
      ServerManagerState(
        servers: [
          ServerEntry(
            id: '2',
            name: 'Другой',
            url: 'https://standart.teploservis05.ru.example.org/api/v1',
            addedAt: DateTime(2026),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(_copy), findsNothing);
    expect(find.textContaining(_route), findsNothing);
    expect(find.textContaining('у администратора'), findsOneWidget);
  });

  for (final dark in [true, false]) {
    testWidgets(
      'Узкий экран, крупный текст и инструкция отмены, тёмная тема $dark',
      (tester) async {
        await _show(
          tester,
          const VpnGuide(baseUrl: _server),
          dark: dark,
          width: 320,
          scale: 1.55,
        );
        expect(tester.takeException(), isNull);
        final how = find.text('Что изменится и как отменить');
        await tester.scrollUntilVisible(
          how,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(how);
        await tester.pumpAndSettle();
        expect(find.textContaining('удалите только'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
