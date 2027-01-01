import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/incident_form_controller.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/incident_form_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/house_incident_form_dialog.dart';
import 'offline/fake_adapter.dart';

class _Data extends MapData {
  @override
  MapDataState build() => MapDataState();
}

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.incidentRead: true,
      PermissionKey.incidentCreate: true,
    },
  );
}

class _Local extends Fake implements SyncRepository {}

void main() {
  for (final system24 in [false, true]) {
    for (final house in [false, true]) {
      testWidgets(
        'Начало инцидента в 17:02 с клавиатуры — ${house ? "дом" : "журнал"}, системный флаг 24 ч = $system24',
        (t) async {
          final nav = GlobalKey<NavigatorState>();
          final dio = fakeDio(FakeAdapter());
          addTearDown(dio.close);
          final address = SavedLocationResponse(
            id: 8,
            name: 'Учебный дом',
            latitude: 42,
            longitude: 47,
            createdAt: '2026-01-01',
          );
          await t.pumpWidget(
            ProviderScope(
              overrides: [
                currentOrganizationFunctionProvider.overrideWithBuild(
                  (_, _) => OrganizationFunction.uk,
                ),
                permissionStateProvider.overrideWith(_Permissions.new),
                mapDataProvider.overrideWith(_Data.new),
                usersProvider.overrideWithValue(const AsyncData([])),
                dioProvider.overrideWithValue(dio),
                syncRepositoryProvider.overrideWithValue(_Local()),
              ],
              child: MaterialApp(
                locale: const Locale('ru'),
                supportedLocales: const [Locale('ru'), Locale('en')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                navigatorKey: nav,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(alwaysUse24HourFormat: system24),
                  child: child!,
                ),
                home: const Scaffold(),
              ),
            ),
          );
          await t.pumpAndSettle();
          final container = ProviderScope.containerOf(
            nav.currentContext!,
            listen: false,
          );
          if (house) {
            showDialog<void>(
              context: nav.currentContext!,
              builder: (_) => HouseIncidentFormDialog(house: address),
            );
          } else {
            nav.currentState!.push(
              MaterialPageRoute<void>(
                builder: (_) => const IncidentFormScreen(presetTitle: 'Порыв'),
              ),
            );
          }
          await t.pumpAndSettle();
          final provider = incidentFormControllerProvider(null);
          final controller = container.read(provider.notifier);
          controller.updateStartedAt(DateTime(2026, 1, 1, 16, 59));
          await t.pumpAndSettle();
          Future<void> choose(
            String label,
            String hour,
            String minute, {
            bool checkInvalid = false,
            bool confirmDial = false,
          }) async {
            final start = find.text(label);
            await t.ensureVisible(start);
            await t.pumpAndSettle();
            await t.tap(start);
            await t.pumpAndSettle();
            await t.tap(find.text('ОК'));
            await t.pumpAndSettle();
            final picker = find.byType(TimePickerDialog);
            expect(picker, findsOneWidget);
            if (confirmDial) {
              await t.tap(find.text('ОК'));
              await t.pumpAndSettle();
              expect(picker, findsNothing);
              return;
            }
            await t.tap(find.byIcon(Icons.keyboard_outlined));
            await t.pumpAndSettle();
            final fields = find.descendant(
              of: picker,
              matching: find.byType(EditableText),
            );
            expect(fields, findsNWidgets(2));
            Future<void> enter(String h, String m) async {
              await t.enterText(fields.first, h);
              await t.enterText(fields.last, m);
              await t.tap(find.text('ОК'));
              await t.pumpAndSettle();
            }

            final error = find.text('Указано недопустимое время.');
            if (checkInvalid) {
              await enter('24', '00');
              expect(error, findsOneWidget);
              await enter('17', '60');
              expect(error, findsOneWidget);
            }
            await enter(hour, minute);
            expect(error, findsNothing);
            expect(picker, findsNothing);
          }

          await choose(house ? 'Начало' : 'Время начала', '17', '02');
          expect(
            container.read(provider).startedAt,
            DateTime(2026, 1, 1, 17, 2),
          );
          // Без явного 24-часового режима ввод 09 после 17 мог остаться
          // незамеченным и превратиться в 21 из-за сохранённого PM.
          final startLabel = house ? 'Начало' : 'Время начала';
          await choose(startLabel, '09', '30');
          expect(
            container.read(provider).startedAt,
            DateTime(2026, 1, 1, 9, 30),
          );
          await choose(startLabel, '09', '30', confirmDial: true);
          expect(
            container.read(provider).startedAt,
            DateTime(2026, 1, 1, 9, 30),
          );
          controller.updateFinishedAt(DateTime(2026, 1, 1, 18));
          await t.pumpAndSettle();
          await choose(
            house ? 'Окончание' : 'Время завершения',
            '23',
            '59',
            checkInvalid: true,
          );
          expect(
            container.read(provider).finishedAt,
            DateTime(2026, 1, 1, 23, 59),
          );
          if (!house) {
            controller.updateCreatedAt(DateTime(2026, 1, 1, 15));
            await t.pumpAndSettle();
            await choose('Время создания', '00', '00');
            expect(container.read(provider).createdAt, DateTime(2026, 1, 1));
            controller.updateStatus(IncidentStatus.resolved);
            controller.updateResolvedAt(DateTime(2026, 1, 2, 1));
            await t.pumpAndSettle();
            await choose('Время решения', '13', '04');
            expect(
              container.read(provider).resolvedAt,
              DateTime(2026, 1, 2, 13, 4),
            );
          }
        },
      );
    }
  }
}
