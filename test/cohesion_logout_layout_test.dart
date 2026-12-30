import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';
import 'package:teploservice_flutter/widgets/logout_confirm.dart';

void main() {
  testWidgets(
    'Выход с двумя очередями. Кнопки остаются доступны после поворота и смены темы',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 640);
      addTearDown(t.view.reset);
      bool? result;
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            pendingCountsProvider.overrideWith(
              (_) => Stream.value(const PendingCounts(pending: 2)),
            ),
            outboxSummaryProvider.overrideWith(
              (_) => Stream.value(const OutboxSummary(failedNeedsReview: 1)),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(1.4)),
              child: child!,
            ),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  ref.watch(pendingCountsProvider);
                  ref.watch(outboxSummaryProvider);
                  return TextButton(
                    onPressed: () async {
                      result = await confirmLogout(context, ref);
                    },
                    child: const Text('Профиль'),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Профиль'));
      await t.pumpAndSettle();
      final brightness = t.binding.platformDispatcher;
      addTearDown(brightness.clearPlatformBrightnessTestValue);
      for (final (size, theme) in [
        (const Size(320, 640), Brightness.light),
        (const Size(640, 320), Brightness.dark),
        (const Size(1240, 1000), Brightness.light),
      ]) {
        t.view.physicalSize = size;
        brightness.platformBrightnessTestValue = theme;
        await t.pumpAndSettle();
        expect(
          find.textContaining('Операций в очереди отправки — 1'),
          findsOneWidget,
        );
        expect(find.textContaining('Не отправлено на сервер'), findsOneWidget);
        for (final title in ['Выйти', 'Открыть очередь', 'Отмена']) {
          expect(
            find.text(title).hitTestable(),
            findsOneWidget,
            reason: '$title $size',
          );
        }
      }
      await t.tap(find.text('Отмена'));
      await t.pumpAndSettle();
      expect(result, isFalse);
      expect(find.byType(Dialog), findsNothing);
    },
  );
}
