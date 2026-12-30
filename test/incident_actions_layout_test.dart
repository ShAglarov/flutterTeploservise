import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/equipment_models.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';
import 'package:teploservice_flutter/widgets/equipment/incident_equipment_defects_card.dart';
import 'package:teploservice_flutter/widgets/incident_detail/incident_header_card.dart';

import 'support/theme_contrast.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('Контраст остановки котла и потери мощности, тёмная тема $dark', (t) async {
      final desktop = AppTheme.isDesktopPlatform;
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(desktop ? 1024 : 320, 720);
      addTearDown(t.view.reset);
      Future<void> show(IncidentResponse incident) async {
        await t.pumpWidget(ProviderScope(
          child: MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: IncidentEquipmentDefectsCard(
                  incident: incident,
                  canAct: false,
                  onUpdated: () async {},
                ),
              ),
            ),
          ),
        ));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }

      final warning = find.textContaining('Котёл остановлен');
      await show(IncidentResponse(
        id: 21, boilerStopped: true, powerLossPercent: 100,
        equipmentUnit: const EquipmentUnitBrief(
          id: 1,
          localUuid: 'boiler-1',
          unitType: 'boiler',
          boilerNumber: 1,
          name: 'Котёл №1',
          status: 'faulty',
        ),
        equipmentUnitImpacts: const [
          IncidentEquipmentUnitImpact(
            boilerNumber: 1, operatingMode: 'stopped', powerLossPercent: 100,
          ),
          IncidentEquipmentUnitImpact(
            boilerNumber: 2, operatingMode: 'reduced_power', powerLossPercent: 25,
          ),
        ],
      ));
      expect(find.byIcon(Icons.report_problem_rounded), findsOneWidget);
      expectReadableText(t, warning);
      expectReadableText(t, find.text('−100%'));
      for (final label in [
        'Аварийный останов (−100%)',
        'Аварийный останов',
        'Снижена мощность',
      ]) {
        final status = find.text(label);
        expectReadableText(t, status);
        expect(t.renderObject<RenderParagraph>(status).didExceedMaxLines, isFalse);
      }
      expectReadableText(t, find.text('Снижение: −100%'));
      expectReadableText(t, find.text('Снижение: −25%'));
      await show(IncidentResponse(id: 21, boilerStopped: true));
      expectReadableText(t, warning);
      await show(IncidentResponse(id: 21, powerLossPercent: 25));
      expect(warning, findsNothing);
      expectReadableText(t, find.text('−25%'));
      await show(IncidentResponse(id: 21));
      expect(find.byKey(const ValueKey('incident_equipment_defects_card')), findsNothing);
    }, variant: phoneAndDesktop);
  }

  testWidgets('Пустой выбор оставляет участников, явный выбор их не дублирует', (
    tester,
  ) async {
    Future<void> check(NotificationConfig config, String expected) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            usersMapProvider.overrideWithValue(const AsyncData({})),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: IncidentHeaderCard(
                  incident: IncidentResponse(
                    id: 27,
                    title: 'Проверка уведомлений',
                    status: IncidentStatus.open,
                    reportedBy: 1,
                    assignedTo: 2,
                    notificationConfig: config,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text(expected), findsOneWidget);
    }

    await check(
      NotificationConfig(type: AudienceType.userBased, userIds: const []),
      'Создатель и ответственный',
    );
    await check(
      NotificationConfig(type: AudienceType.roleBased, roleIds: const []),
      'Создатель и ответственный',
    );
    await check(
      NotificationConfig(type: AudienceType.userBased, userIds: const [1, 2, 3]),
      'Создатель и ответственный · ID 3',
    );
  });

  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(568, 300),
    const Size(1100, 768),
  ]) {
    for (final scale in [1.0, 1.4]) {
      testWidgets('Действия в карточке $size, шрифт $scale читаются и работают', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        int edits = 0, toggles = 0;
        Future<void> show(IncidentStatus status, {bool busy = false}) async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                usersMapProvider.overrideWithValue(const AsyncData({})),
              ],
              child: MaterialApp(
                home: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: Scaffold(
                    body: SingleChildScrollView(
                      child: IncidentHeaderCard(
                        incident: IncidentResponse(
                          id: 2395,
                          title:
                              'Учебный инцидент. Проверка длинного заголовка в мобильной карточке',
                          status: status,
                        ),
                        onEdit: () => edits++,
                        onStatusToggle: () => toggles++,
                        isTogglingStatus: busy,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
        }

        Future<void> activate(String title) async {
          final finder = find.text(title);
          await tester.ensureVisible(finder);
          await tester.pump();
          final text = tester.renderObject<RenderParagraph>(finder);
          expect(text.didExceedMaxLines, isFalse, reason: title);
          expect(finder.hitTestable(), findsOneWidget);
          await tester.tap(finder);
          await tester.pump();
        }

        await show(IncidentStatus.open);
        await activate('Редактировать');
        await activate('Закрыть инцидент');
        expect(edits, 1);
        expect(toggles, 1);
        await show(IncidentStatus.inProgress, busy: true);
        await activate('Закрыть инцидент');
        expect(toggles, 1);
        await show(IncidentStatus.resolved);
        await activate('Открыть повторно');
        expect(toggles, 2);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
