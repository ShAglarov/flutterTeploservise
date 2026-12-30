import 'dart:ui' show SemanticsAction;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/screens/announcement_editor_screen.dart';
import 'package:teploservice_flutter/screens/meters/meter_detail_screen.dart';
import 'package:teploservice_flutter/services/avatar_cache_service.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';
import 'package:teploservice_flutter/widgets/field_label_fit.dart';
import 'package:teploservice_flutter/widgets/ios_ui.dart';
import 'package:teploservice_flutter/widgets/meters/meter_form_sheet.dart';
import 'package:teploservice_flutter/widgets/user_avatar_widget.dart';
import 'package:teploservice_flutter/widgets/user_profile_sheet.dart';

import 'offline/fake_adapter.dart';

class _NonlinearScaler extends TextScaler {
  const _NonlinearScaler();

  @override
  double get textScaleFactor => 1.5;

  @override
  double scale(double fontSize) => fontSize * (fontSize >= 20 ? 2 : 1.5);
}

Future<void> _open(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 1.5;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  final api = FakeAdapter()
    ..on(
      'GET',
      '/api/v1/meters/101',
      (_) => const FakeReply(200, {
        'id': 101,
        'serial_number': 'Т-1',
        'status': 'active',
        'organization_id': 1,
        'location_id': 10,
        'location_name': 'Мира, 2',
        'meter_kind': 'individual',
        'tariff_count': 1,
        'digit_capacity': 5,
        'verification_status': 'ok',
        'resources': [
          {
            'id': 1010,
            'resource': 'cold_water',
            'resource_label': 'ХВС',
            'effective_unit_code': '113',
            'unit_code': '113',
            'is_primary': true,
            'sort_order': 0,
            'base_value_t1': '50',
          },
        ],
        'accounts': [],
        'rooms': [],
        'links': [],
      }),
    )
    ..on('GET', '/api/v1/meters/101/values', (_) => const FakeReply(200, []))
    ..on(
      'GET',
      '/api/v1/locations/',
      (_) => const FakeReply(200, [
        {'id': 10, 'name': 'Мира, 2'},
      ]),
    )
    ..on('GET', '/api/v1/accounts/', (_) => const FakeReply(200, []));
  final dio = fakeDio(api);
  addTearDown(dio.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        usersWithPresenceProvider.overrideWithBuild(
          (_, _) => const UsersState(isLoading: false),
        ),
        permissionStateProvider.overrideWithBuild(
          (_, _) => const PermissionSnapshot(
            isLoaded: true,
            permissions: {
              PermissionKey.meterRead: true,
              PermissionKey.meterWrite: true,
              PermissionKey.meterReadings: true,
              PermissionKey.announcementCreate: true,
            },
          ),
        ),
      ],
      child: MaterialApp(theme: AppTheme.lightTheme, home: screen),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _checkLabel(WidgetTester tester, String label) async {
  // В живом предпросмотре объявления есть одноимённый пример.
  final caption = find.byType(AnnouncementEditorScreen).evaluate().isEmpty
      ? find.text(label)
      : find.descendant(
          of: find.byType(IosGlassCard),
          matching: find.text(label),
        );
  expect(caption, findsOneWidget);
  // Ищем поле в ближайшем общем контейнере с подписью. Подпись может
  // находиться внутри InputDecorator или над полем в отдельной строке.
  Element? field;
  tester.element(caption).visitAncestorElements((element) {
    if (element.widget is TextField) {
      field = element;
    } else if (element.widget is Column) {
      final input = find.descendant(
        of: find.byElementPredicate((e) => e == element),
        matching: find.byType(TextField),
      );
      if (input.evaluate().length == 1) field = input.evaluate().single;
    }
    return field == null;
  });
  expect(field, isNotNull, reason: label);
  final input = find.byElementPredicate((e) => e == field);
  final editable = find.descendant(
    of: input,
    matching: find.byType(EditableText),
  );
  for (final focused in [false, true]) {
    if (focused) {
      await tester.showKeyboard(input);
      await tester.pumpAndSettle();
    }
    expect(tester.widget<EditableText>(editable).focusNode.hasFocus, focused);
    await tester.ensureVisible(caption);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.renderObject<RenderParagraph>(caption).didExceedMaxLines,
      isFalse,
      reason: label,
    );
    final rect = tester.getRect(caption);
    expect(rect.width, greaterThan(0));
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(320));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(568));
  }
  tester.widget<EditableText>(editable).focusNode.unfocus();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('3.05 Измерение учитывает оба стиля, RTL, масштаб и отступы', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          inputDecorationTheme: const InputDecorationThemeData(
            contentPadding: EdgeInsetsDirectional.only(start: 10, end: 16),
          ),
        ),
        home: const MediaQuery(
          data: MediaQueryData(textScaler: _NonlinearScaler()),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: SizedBox(key: Key('field')),
          ),
        ),
      ),
    );
    final context = tester.element(find.byKey(const Key('field')));
    const normal = TextStyle(
      fontFamily: 'Ahem',
      fontSize: 14,
      letterSpacing: 0,
    );
    final inset = fieldLabelInset(context);
    expect(inset, 30);
    expect(
      fieldLabelInset(context, contentPadding: const EdgeInsets.all(14)),
      32,
    );
    bool fits(double width, {TextStyle? raised, double extra = 0}) =>
        fieldLabelFits(
          context,
          'ABCD',
          width,
          labelStyle: normal,
          floatingLabelStyle: raised ?? normal,
          horizontalInset: inset + extra,
        );
    expect(fits(double.infinity), isTrue);
    expect(fits(0), isFalse);
    expect(fits(140), isTrue);
    expect(fits(140, extra: 24), isFalse);
    for (final onFocus in [true, false]) {
      final raised = WidgetStateTextStyle.resolveWith(
        (states) => states.contains(WidgetState.focused) == onFocus
            ? normal.copyWith(fontSize: 24)
            : normal,
      );
      // 4 × 24 × 2 × 0,75 = 144. При снижении размера до применения
      // нелинейного масштаба ошибочно получилось бы только 108.
      expect(fits(170, raised: raised), isFalse);
      expect(fits(204, raised: raised), isTrue);
    }
  });

  testWidgets('3.05 Фото в профиле закрывается одной озвученной кнопкой', (
    tester,
  ) async {
    final user = APIUserResponse(
      id: 3,
      username: 'test',
      email: 'test@example.org',
      fullName: 'Иван М.',
      role: UserRole.admin,
      createdAt: '2026-01-01',
      avatarUrl: '/uploads/avatars/test.png',
    );
    final key = CachedNetworkImageProvider(
      AvatarCacheService.buildAvatarUrl(user.avatarUrl!),
    );
    final image = (await tester.runAsync(
      () => createTestImage(width: 8, height: 8),
    ))!;
    imageCache.putIfAbsent(
      key,
      () => OneFrameImageStreamCompleter(
        SynchronousFuture(ImageInfo(image: image)),
      ),
    );
    addTearDown(() => imageCache.evict(key));
    await _open(tester, Scaffold(body: UserProfileSheet(user: user)));
    await tester.tap(find.byType(UserAvatarWidget));
    await tester.pumpAndSettle();
    expect(find.byType(CachedNetworkImage), findsOneWidget);
    const label = 'Закрыть фото';
    final button = find.bySemanticsLabel(label);
    expect(button, findsOneWidget);
    final node = tester.getSemantics(button);
    expect(node.flagsCollection.isButton, isTrue);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(node.getSemanticsData().tooltip, isEmpty);
    await tester.tap(find.byTooltip(label));
    await tester.pumpAndSettle();
    expect(find.byTooltip(label), findsNothing);
    expect(find.byType(UserAvatarWidget), findsOneWidget);
  });

  testWidgets('3.05 Объявление, 320 и 150% до и после фокуса', (tester) async {
    await _open(tester, const AnnouncementEditorScreen());
    await _checkLabel(tester, 'Заголовок объявления');
    await _checkLabel(tester, 'Текст объявления');
  });

  testWidgets('3.05 Форма прибора, 320 и 150% до и после фокуса', (
    tester,
  ) async {
    await _open(
      tester,
      const Scaffold(body: MeterFormSheet(defaultLocationId: 10)),
    );
    await _checkLabel(tester, 'Заводской номер *');
  });

  for (final (action, label) in [
    ('archive', 'Примечание'),
    ('verify', 'Межповерочный интервал (лет) *'),
    ('replace', 'Заводской номер нового ПУ *'),
  ]) {
    testWidgets('3.05 Прибор $action, 320 и 150% до и после фокуса', (
      tester,
    ) async {
      await _open(tester, const MeterDetailScreen(meterId: 101));
      final button = find.byKey(Key('meter_detail_${action}_btn'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await _checkLabel(tester, label);
    });
  }
}
