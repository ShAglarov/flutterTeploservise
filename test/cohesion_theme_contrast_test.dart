import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/account_details_screen.dart';
import 'package:teploservice_flutter/screens/accounts_list_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';
import 'package:teploservice_flutter/widgets/ios_ui.dart';

import 'offline/fake_adapter.dart';
import 'support/theme_contrast.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'Вторичный текст в карточке, на экране и в полях, тёмная тема $dark',
      (t) async {
        final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(
          AppTheme.isDesktopPlatform ? 1100 : 320,
          768,
        );
        addTearDown(t.view.reset);
        final api = FakeAdapter()
          ..on(
            'GET',
            '/api/v1/gis/details/rooms',
            (_) => const FakeReply(200, []),
          )
          ..on(
            'GET',
            '/api/v1/gis/details/bases',
            (_) => const FakeReply(200, []),
          );
        final dio = fakeDio(api);
        addTearDown(dio.close);
        await t.pumpWidget(
          ProviderScope(
            overrides: [
              dioProvider.overrideWithValue(dio),
              permissionStateProvider.overrideWithBuild(
                (_, _) => const PermissionSnapshot(
                  isLoaded: true,
                  permissions: {PermissionKey.accountRead: true},
                ),
              ),
            ],
            child: MaterialApp(
              theme: theme,
              home: const AccountDetailsScreen(
                accountId: 7,
                accountTitle: 'ЛС 007',
                premisesType: 'Нежилое помещение',
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final subtitle = find.text('Назначение нежилого помещения');
        expectReadableText(t, subtitle);
        final ink = t.widget<Text>(subtitle).style!.color!;
        final scheme = theme.colorScheme;
        expect(ink, AppTheme.secondaryText(t.element(subtitle)));
        expect(t.widget<Text>(find.text('ЛС 007')).style!.color, ink);
        expect(
          t
              .widget<Text>(find.textContaining('Комнаты нужны только'))
              .style!
              .color,
          ink,
        );
        for (final background in [
          theme.scaffoldBackgroundColor,
          theme.appBarTheme.backgroundColor!,
          scheme.surface,
          scheme.surfaceContainerHigh,
          scheme.surfaceContainerHighest,
          theme.inputDecorationTheme.fillColor!,
          // Худшая заливка IosGlassCard при произвольном оттенке.
          Color.alphaBlend(
            dark ? Colors.white.withAlpha(26) : Colors.black.withAlpha(16),
            scheme.surface,
          ),
        ]) {
          expect(
            contrastRatio(ink, background),
            greaterThanOrEqualTo(4.5),
            reason: '$ink на $background',
          );
        }
        expect(t.takeException(), isNull);
      },
      variant: phoneAndDesktop,
    );

    testWidgets('Контраст подсказки в ЛС, тёмная тема $dark', (t) async {
      final desktop = AppTheme.isDesktopPlatform;
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(desktop ? 1100 : 320, 768);
      addTearDown(t.view.reset);
      final api = FakeAdapter()
        ..on('GET', '/api/v1/accounts/', (_) => const FakeReply(200, []));
      final dio = fakeDio(api);
      addTearDown(dio.close);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(dio),
            isOfflineProvider.overrideWithValue(false),
            permissionStateProvider.overrideWithBuild(
              (_, _) => const PermissionSnapshot(
                isLoaded: true,
                permissions: {PermissionKey.accountRead: true},
              ),
            ),
          ],
          child: MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: const AccountsListScreen(),
          ),
        ),
      );
      await t.pumpAndSettle();
      final hint = find.text(
        desktop ? 'ФИО, Л/С или адрес' : 'ФИО, Л/С, адрес',
      );
      expectReadableText(t, hint);
      final input = find.descendant(
        of: find.byType(IosSearchBar),
        matching: find.byType(TextField),
      );
      await t.tap(input);
      await t.pumpAndSettle();
      expectReadableText(t, hint);
      await t.enterText(input, 'А123');
      await t.pumpAndSettle();
      expect(t.widget<TextField>(input).controller!.text, 'А123');
      await t.enterText(input, '');
      await t.pumpAndSettle();
      expectReadableText(t, hint);
      expect(t.takeException(), isNull);
    }, variant: phoneAndDesktop);
  }
}
