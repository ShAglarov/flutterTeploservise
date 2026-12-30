import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/resident_registration_providers.dart';
import 'package:teploservice_flutter/screens/residents_management_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/widgets/house_detail/house_media_docs.dart';
import 'package:teploservice_flutter/widgets/incident_detail/incident_attachments_card.dart';
import 'package:teploservice_flutter/widgets/incident_detail/incident_photos_card.dart';
import 'package:teploservice_flutter/widgets/ios_ui.dart';
import 'package:teploservice_flutter/widgets/resident_form_sheet.dart';

import 'offline/fake_adapter.dart';
import 'support/action_rights.dart';

void main() {
  const keys = {
    PermissionKey.photoCreate,
    PermissionKey.photoDelete,
    PermissionKey.residentCreate,
    PermissionKey.residentUpdate,
    PermissionKey.residentDelete,
  };
  final photos = [PhotoInfo(id: 12, url: 'file:///missing-access-test.png')];
  late FakeAdapter server;
  late ActionRights rights;

  Future<void> open(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rights = ActionRights(keys);
    server = FakeAdapter()
      ..on(
        'GET',
        '/api/v1/incidents/42/attachments',
        (_) => const FakeReply(200, [
          {'id': 14, 'filename': 'План.pdf'},
        ]),
      )
      ..on(
        'GET',
        '/api/v1/residents',
        (_) => const FakeReply(200, [
          {
            'id': 16,
            'username': 'resident',
            'full_name': 'Жилец тестовый',
            'is_active': true,
          },
        ]),
      );
    final container = ProviderContainer(
      overrides: [
        permissionStateProvider.overrideWith(() => rights),
        dioProvider.overrideWithValue(fakeDio(server)),
        pendingResidentRegistrationsCountProvider.overrideWith((_) async => 0),
        isOfflineProvider.overrideWithValue(false),
        writeAccessProvider.overrideWithValue(true),
        housePhotosProvider(7).overrideWith((_) => Stream.value(photos)),
      ],
    );
    addTearDown(container.dispose);
    container.read(permissionStateProvider);
    rights.change(keys, loaded: false);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: screen),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder addAction(String tooltip) => find.byWidgetPredicate(
    (widget) => widget is IosCircleIconButton && widget.tooltip == tooltip,
  );

  for (final (label, card) in <(String, Widget)>[
    (
      'Фото дома',
      HousePhotosCard(
        location: SavedLocationResponse(
          id: 7,
          name: 'Дом',
          latitude: 42,
          longitude: 47,
          createdAt: '2026-01-01',
          photos: photos,
        ),
      ),
    ),
    ('Фото инцидента', IncidentPhotosCard(incidentId: 42, photos: photos)),
    ('Документ', const IncidentAttachmentsCard(incidentId: 42)),
  ]) {
    testWidgets('$label — добавление и удаление требуют актуальных прав', (
      tester,
    ) async {
      await open(tester, Scaffold(body: SingleChildScrollView(child: card)));
      final add = addAction(
        label == 'Документ' ? 'Прикрепить файл' : 'Добавить фото',
      );
      final remove = find.byTooltip(
        label == 'Документ' ? 'Удалить' : 'Удалить фото',
      );
      expect(add, findsNothing);
      expect(remove, findsNothing);
      rights.change({PermissionKey.photoCreate});
      await tester.pumpAndSettle();
      final stale = tester.widget<IosCircleIconButton>(add).onPressed!;
      expect(remove, findsNothing);
      rights.change({PermissionKey.photoDelete});
      await tester.pumpAndSettle();
      expect(add, findsNothing);
      stale();
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(remove, findsOneWidget);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.text('Удалить'), findsOneWidget);
      rights.change({});
      await tester.pump();
      await tester.tap(find.text('Удалить'));
      await tester.pumpAndSettle();
      expect(remove, findsNothing);
      expect(server.requests.where((r) => r.method != 'GET'), isEmpty);
    });
  }

  testWidgets(
    'Жильцы — устаревшие действия создания, правки и удаления не работают',
    (tester) async {
      await open(tester, const ResidentsManagementScreen());
      final add = addAction('Добавить жильца');
      final menu = find.byType(PopupMenuButton<String>);
      expect(add, findsNothing);
      expect(menu, findsNothing);
      expect(find.text('Жилец тестовый'), findsOneWidget);
      rights.change(keys);
      await tester.pumpAndSettle();
      final staleAdd = tester.widget<IosCircleIconButton>(add).onPressed!;
      final staleMenu = tester
          .widget<PopupMenuButton<String>>(menu)
          .onSelected!;
      rights.change({PermissionKey.residentDelete});
      await tester.pumpAndSettle();
      expect(add, findsNothing);
      staleAdd();
      for (final action in [
        'edit',
        'block',
        'unblock',
        'password',
        'approve',
        'reject',
      ]) {
        staleMenu(action);
      }
      await tester.pumpAndSettle();
      expect(find.byType(ResidentFormSheet), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      staleMenu('delete');
      await tester.pumpAndSettle();
      expect(find.text('Удалить жильца?'), findsOneWidget);
      rights.change({});
      await tester.pump();
      await tester.tap(find.text('Удалить'));
      await tester.pumpAndSettle();
      expect(menu, findsNothing);
      expect(find.text('Жилец тестовый'), findsOneWidget);
      expect(server.requests.where((r) => r.method != 'GET'), isEmpty);
    },
  );
}
