# 01 · Общие механизмы · K

[К инвентаризации](01_inventory_and_map.md) · [Реестр файлов](01_files.md) · [Матрица](01_matrix.md) · [Прямые импорты](01_boundary_imports.md)

Здесь собраны все файлы соответствующих функциональных областей из разных каталогов. В каждой записи указан полный путь. Идентификаторы J постоянны для этого снимка. Номер после имени обозначает строку объявления. Для класса в скобках приведён выбранный базовый тип из разрешённой иерархии Flutter, Riverpod или Drift, если он найден.

Связи указаны по строкам директив. I — import, E — export, P — part, знак + указывает на условную альтернативу. Обратная принадлежность part of указана у части. Внешние библиотеки сгруппированы по пакету. Служебные методы и поля классов в перечень верхнеуровневых объявлений не входят.

[K01 Запуск, оболочка и вкладки](#k01) · [K02 Тема и общие UI-компоненты](#k02) · [K03 HTTP, доступность сети и адрес сервера](#k03) · [K04 Локальная БД и идентичность](#k04) · [K05 Синхронизация, очередь, кэш и офлайн](#k05) · [K06 События в реальном времени](#k06) · [K07 Уведомления и платформенные push-сервисы](#k07) · [K08 Файлы, медиа, печать и экспорт](#k08) · [K09 Платформа, диагностика и форматирование](#k09) · [K10 Обновления и установщики](#k10)

<a id="k01"></a>
## K01 · Запуск, оболочка и вкладки

Файлов 3, самостоятельных библиотек 3, частей 0. [Связи области](01_matrix.md#k01).

<a id="j161"></a>
### J161 · [`lib/main.dart`](../../lib/main.dart)

библиотека · 1 193 строк · 6 объявл. · из main NW

- `function` — `main:77`, `_syncConstants:135`.
- `class` — `MyApp:145` (`ConsumerStatefulWidget`), `_MyAppState:152` (`ConsumerState`), `_SafeAreaBannerOverlay:1146` (`StatefulWidget`), `_SafeAreaBannerOverlayState:1155` (`State`).
- **I** 7 → [J558](01_catalog_k.md#j558) · **I** 8 → [J073](01_catalog_f.md#j073) · **I** 9 → [J070](01_catalog_f.md#j070) · **I** 10 → [J151](01_catalog_f.md#j151) · **I** 11 → [J018](01_catalog_f.md#j018) · **I** 12 → [J046](01_catalog_f.md#j046) · **I** 13 → [J586](01_catalog_k.md#j586) · **I** 14 → [J602](01_catalog_k.md#j602) · **I** 15 → [J269](01_catalog_k.md#j269) · **I** 16 → [J241](01_catalog_k.md#j241)
- **I** 17 → [J567](01_catalog_k.md#j567) · **I** 18 → [J349](01_catalog_h.md#j349) · **I** 19 → [J781](01_catalog_p.md#j781) · **I** 20 → [J344](01_catalog_a.md#j344) · **I** 21 → [J301](01_catalog_h.md#j301) · **I** 22 → [J405](01_catalog_b.md#j405) · **I** 23 → [J663](01_catalog_h.md#j663) · **I** 24 → [J336](01_catalog_i.md#j336) · **I** 25 → [J337](01_catalog_i.md#j337) · **I** 26 → [J369](01_catalog_b.md#j369)
- **I** 27 → [J465](01_catalog_i.md#j465) · **I** 28 → [J505](01_catalog_b.md#j505) · **I** 29 → [J437](01_catalog_k.md#j437) · **I** 30 → [J133](01_catalog_f.md#j133) · **I** 31 → [J360](01_catalog_b.md#j360) · **I** 32 → [J535](01_catalog_b.md#j535) · **I** 33 → [J242](01_catalog_a.md#j242) · **I** 34 → [J537](01_catalog_k.md#j537) · **I** 35 → [J245](01_catalog_h.md#j245) · **I** 37 → [J541](01_catalog_k.md#j541)
- **I** 38 → [J525](01_catalog_k.md#j525) · **I** 39 → [J504](01_catalog_k.md#j504) · **I** 40 → [J435](01_catalog_k.md#j435) · **I** 41 → [J521](01_catalog_k.md#j521) · **I** 42 → [J444](01_catalog_k.md#j444) · **I** 43 → [J540](01_catalog_k.md#j540) · **I** 44 → [J548](01_catalog_k.md#j548) · **I** 45 → [J485](01_catalog_k.md#j485) · **I** 46 → [J551](01_catalog_a.md#j551) · **I** 47 → [J423](01_catalog_a.md#j423)
- **I** 48 → [J441](01_catalog_i.md#j441) · **I** 49 → [J438](01_catalog_h.md#j438) · **I** 50 → [J468](01_catalog_i.md#j468) · **I** 51 → [J482](01_catalog_h.md#j482) · **I** 52 → [J536](01_catalog_a.md#j536) · **I** 53 → [J506](01_catalog_a.md#j506) · **I** 54 → [J538](01_catalog_k.md#j538) · **I** 55 → [J545](01_catalog_a.md#j545) · **I** 56 → [J544](01_catalog_a.md#j544) · **I** 57 → [J006](01_catalog_k.md#j006)
- **I** 58 → [J494](01_catalog_k.md#j494) · **I** 59 → [J501](01_catalog_h.md#j501) · **I** 60 → [J265](01_catalog_k.md#j265) · **I** 61 → [J248](01_catalog_k.md#j248) · **I** 62 → [J276](01_catalog_k.md#j276) · **I** 63 → [J278](01_catalog_k.md#j278) · **I** 64 → [J565](01_catalog_i.md#j565) · **I** 65 → [J599](01_catalog_k.md#j599) · **I** 66 → [J255](01_catalog_i.md#j255) · **I** 67 → [J259](01_catalog_h.md#j259)
- **I** 68 → [J543](01_catalog_a.md#j543) · **I** 69 → [J557](01_catalog_k.md#j557) · **I** 70 → [J581](01_catalog_k.md#j581) · **I** 71 → [J673](01_catalog_k.md#j673) · **I** 72 → [J828](01_catalog_k.md#j828) · **I** 73 → [J644](01_catalog_k.md#j644) · **E** 75 → [J581](01_catalog_k.md#j581)
- Вне lib · `dart:async`, `flutter`, `flutter_localizations`, `flutter_riverpod`, `universal_io`.

<a id="j345"></a>
### J345 · [`lib/screens/main_tabs_screen.dart`](../../lib/screens/main_tabs_screen.dart)

библиотека · 179 строк · 3 объявл. · из main —

- `class` — `MainTabsScreen:15` (`ConsumerStatefulWidget`), `_MainTabsScreenState:22` (`ConsumerState`), `PlaceholderScreen:164` (`StatelessWidget`).
- **I** 3 → [J227](01_catalog_a.md#j227) · **I** 4 → [J241](01_catalog_k.md#j241) · **I** 5 → [J255](01_catalog_i.md#j255) · **I** 6 → [J268](01_catalog_b.md#j268) · **I** 7 → [J441](01_catalog_i.md#j441) · **I** 8 → [J506](01_catalog_a.md#j506) · **I** 9 → [J558](01_catalog_k.md#j558) · **I** 10 → [J753](01_catalog_k.md#j753) · **I** 11 → [J339](01_catalog_i.md#j339) · **I** 12 → [J349](01_catalog_h.md#j349)
- **I** 13 → [J414](01_catalog_a.md#j414)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j419"></a>
### J419 · [`lib/screens/web_modules.dart`](../../lib/screens/web_modules.dart)

библиотека · 69 строк · 3 объявл. · из main W

- `class` — `ReportsScreen:11` (`StatelessWidget`), `AddressCompareScreen:23` (`StatelessWidget`), `WhatsappBroadcastScreen:45` (`StatelessWidget`).
- **I** 6 → [J292](01_catalog_d.md#j292) · **I** 7 → [J403](01_catalog_d.md#j403) · **I** 8 → [J420](01_catalog_i.md#j420) · **I** 9 → [J678](01_catalog_k.md#j678)
- Вне lib · `flutter`.

<a id="k02"></a>
## K02 · Тема и общие UI-компоненты

Файлов 22, самостоятельных библиотек 21, частей 1. [Связи области](01_matrix.md#k02).

<a id="j269"></a>
### J269 · [`lib/providers/theme_provider.dart`](../../lib/providers/theme_provider.dart)

библиотека · 83 строк · 5 объявл. · из main NW

- `enum` — `ThemePreference:11`.
- `var` — `_themeStorageKey:13`.
- `class` — `ThemeController:19` (`AnyNotifier`).
- `function` — `themeMode:56`, `isDarkMode:71`.
- **I** 4 → [J536](01_catalog_a.md#j536) · **P** 6 → [J270](01_catalog_k.md#j270)
- Вне lib · `flutter`, `riverpod_annotation`.

<a id="j270"></a>
### J270 · [`lib/providers/theme_provider.g.dart`](../../lib/providers/theme_provider.g.dart)

часть · [J269](01_catalog_k.md#j269) · генерация · 156 строк · 10 объявл. · из main NW

- `var` — `themeControllerProvider:13`, `themeModeProvider:67`, `isDarkModeProvider:114`.
- `class` — `ThemeControllerProvider:15`, `_$ThemeController:46` (`AnyNotifier`), `ThemeModeProvider:71`, `IsDarkModeProvider:119`.
- `function` — `_$themeControllerHash:44`, `_$themeModeHash:108`, `_$isDarkModeHash:156`.
- `part of` на строке 3 → [J269](01_catalog_k.md#j269).

<a id="j558"></a>
### J558 · [`lib/utils/app_theme.dart`](../../lib/utils/app_theme.dart)

библиотека · 638 строк · 1 объявл. · из main NW

- `class` — `AppTheme:7`.
- **I** 2 → [J602](01_catalog_k.md#j602)
- Вне lib · `flutter`.

<a id="j581"></a>
### J581 · [`lib/utils/global_snack.dart`](../../lib/utils/global_snack.dart)

библиотека · 14 строк · 2 объявл. · из main NW

- `var` — `scaffoldMessengerKey:3`.
- `function` — `showGlobalSnack:6`.
- Вне lib · `flutter`.

<a id="j620"></a>
### J620 · [`lib/utils/ui_update_coalescer.dart`](../../lib/utils/ui_update_coalescer.dart)

библиотека · 49 строк · 1 объявл. · из main NW

- `class` — `UIUpdateCoalescer:7`.
- Вне lib · `dart:async`.

<a id="j644"></a>
### J644 · [`lib/widgets/auto_dismiss_scaffold_messenger.dart`](../../lib/widgets/auto_dismiss_scaffold_messenger.dart)

библиотека · 368 строк · 5 объявл. · из main NW

- `get` — `_nativeMac:7`.
- `class` — `AutoDismissScaffoldMessenger:20` (`StatefulWidget`), `AutoDismissScaffoldMessengerState:38` (`State`), `_SlideDownToastBody:130` (`StatefulWidget`), `_SlideDownToastBodyState:161` (`State`).
- Вне lib · `dart:async`, `flutter`.

<a id="j646"></a>
### J646 · [`lib/widgets/base_card.dart`](../../lib/widgets/base_card.dart)

библиотека · 25 строк · 1 объявл. · из main NW

- `class` — `BaseCard:5` (`StatelessWidget`).
- **I** 2 → [J558](01_catalog_k.md#j558) · **I** 3 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j674"></a>
### J674 · [`lib/widgets/controlled_dialog.dart`](../../lib/widgets/controlled_dialog.dart)

библиотека · 35 строк · 3 объявл. · из main NW

- `function` — `showControlledDialog:5`.
- `class` — `_ControlledDialog:14` (`StatefulWidget`), `_ControlledDialogState:24` (`State`).
- Вне lib · `flutter`.

<a id="j675"></a>
### J675 · [`lib/widgets/copyable_reasons.dart`](../../lib/widgets/copyable_reasons.dart)

библиотека · 175 строк · 2 объявл. · из main NW

- `class` — `CopyableReasons:12` (`StatefulWidget`), `_CopyableReasonsState:37` (`State`).
- Вне lib · `flutter`.

<a id="j678"></a>
### J678 · [`lib/widgets/deferred_page.dart`](../../lib/widgets/deferred_page.dart)

библиотека · 65 строк · 2 объявл. · из main W

- `class` — `DeferredPage:4` (`StatefulWidget`), `_DeferredPageState:20` (`State`).
- Вне lib · `flutter`.

<a id="j685"></a>
### J685 · [`lib/widgets/filter_strip.dart`](../../lib/widgets/filter_strip.dart)

библиотека · 95 строк · 3 объявл. · из main NW

- `class` — `FilterStrip:7` (`StatefulWidget`), `_FilterStripState:25` (`State`), `_FilterEdgeFade:58`.
- Вне lib · `dart:ui`, `flutter`.

<a id="j687"></a>
### J687 · [`lib/widgets/fullscreen_image_viewer.dart`](../../lib/widgets/fullscreen_image_viewer.dart)

библиотека · 166 строк · 2 объявл. · из main NW

- `class` — `FullscreenImageViewer:9` (`StatefulWidget`), `_FullscreenImageViewerState:27` (`State`).
- **I** 1 → [J780](01_catalog_k.md#j780) · **I** 6 → [J215](01_catalog_i.md#j215) · **I** 7 → [J787](01_catalog_k.md#j787)
- Вне lib · `dart:async`, `flutter`, `universal_io`.

<a id="j753"></a>
### J753 · [`lib/widgets/ios_ui.dart`](../../lib/widgets/ios_ui.dart)

библиотека · 1 454 строк · 23 объявл. · из main NW

- `class` — `IosSquircleIcon:17` (`StatelessWidget`), `IosGlassCard:93` (`StatelessWidget`), `IosGroupedSection:156` (`StatelessWidget`), `IosSectionHeader:211` (`StatelessWidget`), `IosSectionFooter:240` (`StatelessWidget`), `IosCircleIconButton:268` (`StatelessWidget`), `IosSheetHeader:318` (`StatelessWidget`), `IosSearchBar:426` (`StatelessWidget`), `IosSegmentedControl:513` (`StatefulWidget`), `_IosSegmentedControlState:533` (`State`), `IosNavTile:678` (`StatelessWidget`), `IosStatusPill:797` (`StatelessWidget`).
- `class` — `IosEmptyState:856` (`StatelessWidget`), `IosDetailRow:929` (`StatelessWidget`), `IosCirclePopupMenuButton:994` (`StatelessWidget`), `IosDialogShell:1058` (`StatelessWidget`), `IosAmbientBackdrop:1144` (`StatelessWidget`), `_AmbientLayer:1192` (`StatefulWidget`), `_AmbientLayerState:1201` (`State`), `_IosAmbientGlowPainter:1241`, `IosAdaptiveBody:1303` (`StatelessWidget`), `IosMapLiquidGlass:1354` (`StatelessWidget`).
- `function` — `showIosConfirmDialog:1098`.
- **I** 7 → [J558](01_catalog_k.md#j558)
- Вне lib · `dart:math`, `dart:ui`, `flutter`.

<a id="j755"></a>
### J755 · [`lib/widgets/isolated_scroll_area.dart`](../../lib/widgets/isolated_scroll_area.dart)

библиотека · 286 строк · 2 объявл. · из main NW

- `class` — `IsolatedScrollArea:28` (`StatefulWidget`), `_IsolatedScrollAreaState:78` (`State`).
- Вне lib · `flutter`.

<a id="j756"></a>
### J756 · [`lib/widgets/journal_field_row.dart`](../../lib/widgets/journal_field_row.dart)

библиотека · 52 строк · 1 объявл. · из main NW

- `class` — `JournalFieldRow:5` (`StatelessWidget`).
- **I** 2 → [J553](01_catalog_a.md#j553) · **I** 3 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`.

<a id="j760"></a>
### J760 · [`lib/widgets/live_conflict_guard.dart`](../../lib/widgets/live_conflict_guard.dart)

библиотека · 551 строк · 2 объявл. · из main NW

- `class` — `LiveConflictController:19` (`ChangeNotifier`), `LiveConflictBanner:439` (`StatelessWidget`).
- **I** 5 → [J437](01_catalog_k.md#j437) · **I** 6 → [J519](01_catalog_k.md#j519) · **I** 7 → [J558](01_catalog_k.md#j558)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j776"></a>
### J776 · [`lib/widgets/money_label.dart`](../../lib/widgets/money_label.dart)

библиотека · 33 строк · 1 объявл. · из main NW

- `class` — `MoneyLabel:5` (`StatelessWidget`).
- Вне lib · `flutter`.

<a id="j777"></a>
### J777 · [`lib/widgets/month_year_picker_dialog.dart`](../../lib/widgets/month_year_picker_dialog.dart)

библиотека · 578 строк · 6 объявл. · из main NW

- `var` — `kRussianMonthsFull:6`, `kRussianMonthsShort:22`.
- `function` — `formatMonthYearRu:38`, `showMonthYearPickerDialog:44`.
- `class` — `_MonthYearPickerDialog:66` (`StatefulWidget`), `_MonthYearPickerDialogState:85` (`State`).
- **I** 3 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`.

<a id="j792"></a>
### J792 · [`lib/widgets/property_note.dart`](../../lib/widgets/property_note.dart)

библиотека · 40 строк · 1 объявл. · из main NW

- `class` — `PropertyNote:4` (`StatelessWidget`).
- Вне lib · `flutter`.

<a id="j812"></a>
### J812 · [`lib/widgets/resilient_ui.dart`](../../lib/widgets/resilient_ui.dart)

библиотека · 152 строк · 3 объявл. · из main NW

- `class` — `OfflineFreshnessBadge:9` (`StatelessWidget`), `OfflineEmptyStateCard:73` (`StatelessWidget`), `CashierOutboxHeaderChip:102` (`ConsumerWidget`).
- **I** 3 → [J276](01_catalog_k.md#j276) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J753](01_catalog_k.md#j753) · **I** 6 → [J816](01_catalog_k.md#j816)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j813"></a>
### J813 · [`lib/widgets/review_common_widgets.dart`](../../lib/widgets/review_common_widgets.dart)

библиотека · 158 строк · 4 объявл. · из main NW

- `class` — `ReviewStatusBadge:7` (`StatelessWidget`), `ReviewFilterTab:63`, `ReviewFilterPillChip:80` (`StatelessWidget`), `ReviewFilterPillBar:125` (`StatelessWidget`).
- **I** 3 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`.

<a id="j814"></a>
### J814 · [`lib/widgets/select_with_custom_input.dart`](../../lib/widgets/select_with_custom_input.dart)

библиотека · 1 318 строк · 10 объявл. · из main NW

- `class` — `SelectWithCustomInput:35` (`StatefulWidget`), `_SelectWithCustomInputState:113` (`State`), `_PickResult:453`, `_ValuePickerSheet:460` (`StatefulWidget`), `_ValuePickerSheetState:481` (`State`), `GisValueField:650` (`StatefulWidget`), `_GisValueFieldState:683` (`State`).
- `var` — `kMultiSeparator:93`.
- `function` — `splitMulti:95`, `joinMulti:104`.
- **I** 26 → [J558](01_catalog_k.md#j558) · **I** 27 → [J579](01_catalog_d.md#j579) · **I** 28 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="k03"></a>
## K03 · HTTP, доступность сети и адрес сервера

Файлов 19, самостоятельных библиотек 19, частей 0. [Связи области](01_matrix.md#k03).

<a id="j248"></a>
### J248 · [`lib/providers/connectivity_provider.dart`](../../lib/providers/connectivity_provider.dart)

библиотека · 51 строк · 5 объявл. · из main NW

- `var` — `connectivityProvider:5`, `noNetworkInterfaceProvider:23`, `serverUnreachableProvider:31`, `isOfflineProvider:40`, `effectiveConnectionStatusProvider:46`.
- **I** 3 → [J538](01_catalog_k.md#j538)
- Вне lib · `connectivity_plus`, `flutter_riverpod`.

<a id="j290"></a>
### J290 · [`lib/screens/add_server_screen.dart`](../../lib/screens/add_server_screen.dart)

библиотека · 479 строк · 2 объявл. · из main NW

- `class` — `AddServerScreen:7` (`ConsumerStatefulWidget`), `_AddServerScreenState:16` (`ConsumerState`).
- **I** 3 → [J537](01_catalog_k.md#j537) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j408"></a>
### J408 · [`lib/screens/server_list_screen.dart`](../../lib/screens/server_list_screen.dart)

библиотека · 554 строк · 3 объявл. · из main NW

- `class` — `ServerPickerSheet:10` (`StatelessWidget`), `ServerListScreen:38` (`ConsumerWidget`), `_ServerTile:353` (`StatelessWidget`).
- **I** 4 → [J537](01_catalog_k.md#j537) · **I** 5 → [J558](01_catalog_k.md#j558) · **I** 6 → [J667](01_catalog_b.md#j667) · **I** 7 → [J753](01_catalog_k.md#j753) · **I** 8 → [J290](01_catalog_k.md#j290)
- Вне lib · `flutter`, `flutter_riverpod`, `flutter_slidable`.

<a id="j437"></a>
### J437 · [`lib/services/base_api_service.dart`](../../lib/services/base_api_service.dart)

библиотека · 752 строк · 9 объявл. · из main NW

- `var` — `dioProvider:27`, `tokenRefreshCoordinatorProvider:230`, `skipAuthReplayExtraKey:437`, `authRefreshNoReplayExtraKey:442`, `authRefreshOfflineExtraKey:443`.
- `class` — `ReachabilityInterceptor:181`, `TokenRefreshCoordinator:244`, `AuthInterceptor:445`.
- `enum` — `TokenRefreshResult:212`.
- **I** 2 → [J527](01_catalog_k.md#j527) · **I** 6 → [J536](01_catalog_a.md#j536) · **I** 7 → [J519](01_catalog_k.md#j519) · **I** 8 → [J445](01_catalog_k.md#j445) · **I** 9 → [J537](01_catalog_k.md#j537) · **I** 10 → [J538](01_catalog_k.md#j538) · **I** 11 → [J489](01_catalog_a.md#j489) · **I** 12 → [J493](01_catalog_k.md#j493) · **I** 13 → [J495](01_catalog_k.md#j495) · **I** 14 → [J499](01_catalog_k.md#j499)
- **I** 15 → [J552](01_catalog_k.md#j552) · **I** 16 → [J506](01_catalog_a.md#j506) · **I** 17 → [J543](01_catalog_a.md#j543) · **I** 18 → [J227](01_catalog_a.md#j227) · **I** 19 → [J006](01_catalog_k.md#j006) · **I** 20 → [J530](01_catalog_k.md#j530) · **I** 21 → [J522](01_catalog_k.md#j522) · **I** 22 → [J248](01_catalog_k.md#j248) · **I** 23 → [J567](01_catalog_k.md#j567) · **I** 24 → [J557](01_catalog_k.md#j557)
- **I** 25 → [J598](01_catalog_k.md#j598)
- Вне lib · `dart:async`, `dart:convert`, `dio`, `flutter_riverpod`.

<a id="j527"></a>
### J527 · [`lib/services/request_trace.dart`](../../lib/services/request_trace.dart)

библиотека · 35 строк · 4 объявл. · из main NW

- `var` — `requestIdHeader:4`, `_allowed:5`.
- `class` — `RequestTraceInterceptor:8`.
- `function` — `serverErrorWithReference:20`.
- Вне lib · `dio`, `uuid`.

<a id="j530"></a>
### J530 · [`lib/services/retry_interceptor.dart`](../../lib/services/retry_interceptor.dart)

библиотека · 212 строк · 6 объявл. · из main NW

- `var` — `retrySkipExtraKey:8`, `retryConnectTimeoutKey:9`, `retryReceiveTimeoutKey:10`, `offlineSkipFallbackExtraKey:14`, `offlineShortCircuitExtraKey:18`.
- `class` — `RetryInterceptor:30`.
- **I** 4 → [J557](01_catalog_k.md#j557) · **I** 5 → [J598](01_catalog_k.md#j598)
- Вне lib · `dart:async`, `dart:math`, `dio`.

<a id="j537"></a>
### J537 · [`lib/services/server_manager.dart`](../../lib/services/server_manager.dart)

библиотека · 364 строк · 6 объявл. · из main NW

- `var` — `kEnvApiBaseUrl:9`, `serverManagerProvider:346`, `serverStateProvider:354`.
- `class` — `ServerEntry:18`, `ServerManagerState:107`, `ServerManagerNotifier:153` (`ChangeNotifier`).
- Вне lib · `dart:async`, `dart:convert`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j538"></a>
### J538 · [`lib/services/server_reachability_service.dart`](../../lib/services/server_reachability_service.dart)

библиотека · 490 строк · 8 объявл. · из main NW

- `function` — `probeVpnServer:11`, `_pingOnce:44`.
- `enum` — `ConnectionStatus:59`, `ServerReachability:74`.
- `var` — `serverReachabilityProvider:76`, `connectionStatusProvider:82`.
- `typedef` — `ConnectivityService:96`.
- `class` — `ServerReachabilityNotifier:98` (`AnyNotifier`).
- **I** 5 → [J557](01_catalog_k.md#j557) · **I** 6 → [J567](01_catalog_k.md#j567) · **I** 7 → [J521](01_catalog_k.md#j521)
- Вне lib · `connectivity_plus`, `dart:async`, `dio`, `flutter_riverpod`.

<a id="j539"></a>
### J539 · [`lib/services/snapshot_pagination.dart`](../../lib/services/snapshot_pagination.dart)

библиотека · 197 строк · 5 объявл. · из main NW

- `var` — `housePageTimeout:9`.
- `function` — `readSnapshotPage:13`, `readServerSnapshot:76`, `readDirectoryRows:115`.
- `class` — `SnapshotCursor:38`.
- **I** 5 → [J219](01_catalog_h.md#j219) · **I** 6 → [J493](01_catalog_k.md#j493) · **I** 7 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:async`, `dio`.

<a id="j552"></a>
### J552 · [`lib/services/write_receipt.dart`](../../lib/services/write_receipt.dart)

библиотека · 179 строк · 1 объявл. · из main NW

- `class` — `WriteReceiptInterceptor:18`.
- **I** 5 → [J004](01_catalog_k.md#j004) · **I** 6 → [J248](01_catalog_k.md#j248) · **I** 7 → [J265](01_catalog_k.md#j265) · **I** 8 → [J276](01_catalog_k.md#j276) · **I** 9 → [J569](01_catalog_k.md#j569) · **I** 10 → [J600](01_catalog_k.md#j600) · **I** 11 → [J493](01_catalog_k.md#j493) · **I** 12 → [J499](01_catalog_k.md#j499) · **I** 13 → [J530](01_catalog_k.md#j530)
- Вне lib · `dio`, `flutter_riverpod`, `uuid`.

<a id="j555"></a>
### J555 · [`lib/utils/api_json.dart`](../../lib/utils/api_json.dart)

библиотека · 56 строк · 5 объявл. · из main NW

- `function` — `readApiIdentifier:3`, `parseApiCount:14`, `asDoubleOrNull:24`, `asIntOrNull:42`, `requireApiInt:55`.

<a id="j567"></a>
### J567 · [`lib/utils/constants.dart`](../../lib/utils/constants.dart)

библиотека · 26 строк · 1 объявл. · из main NW

- `class` — `AppConstants:1`.

<a id="j572"></a>
### J572 · [`lib/utils/error_message_mapper.dart`](../../lib/utils/error_message_mapper.dart)

библиотека · 210 строк · 1 объявл. · из main NW

- `class` — `ErrorMessageMapper:15`.
- **I** 2 → [J527](01_catalog_k.md#j527) · **I** 6 → [J592](01_catalog_k.md#j592) · **I** 7 → [J598](01_catalog_k.md#j598) · **I** 8 → [J600](01_catalog_k.md#j600)
- Вне lib · `dart:async`, `dio`, `flutter`.

<a id="j592"></a>
### J592 · [`lib/utils/io_error_checks.dart`](../../lib/utils/io_error_checks.dart)

библиотека · 8 строк · 4 объявл. · из main NW

- `function` — `isSocketException:4`, `isHandshakeException:5`, `isHttpException:6`, `createOfflineException:7`.
- **I** 1 → [J593](01_catalog_k.md#j593) · **I+** 2 → [J594](01_catalog_k.md#j594)

<a id="j593"></a>
### J593 · [`lib/utils/io_error_checks_io.dart`](../../lib/utils/io_error_checks_io.dart)

библиотека · 6 строк · 4 объявл. · из main N

- `function` — `isSocketException:3`, `isHandshakeException:4`, `isHttpException:5`, `createOfflineException:6`.
- Вне lib · `universal_io`.

<a id="j594"></a>
### J594 · [`lib/utils/io_error_checks_web.dart`](../../lib/utils/io_error_checks_web.dart)

библиотека · 4 строк · 4 объявл. · из main W

- `function` — `isSocketException:1`, `isHandshakeException:2`, `isHttpException:3`, `createOfflineException:4`.

<a id="j598"></a>
### J598 · [`lib/utils/network_errors.dart`](../../lib/utils/network_errors.dart)

библиотека · 125 строк · 7 объявл. · из main NW

- `var` — `wsCommandSentKey:6`, `missingOfflineDataMessage:8`.
- `function` — `isNetworkError:21`, `wasNotDelivered:58`, `isServerUnavailableStatus:84`, `isPermanentError:89`, `humanizeError:102`.
- **I** 2 → [J527](01_catalog_k.md#j527) · **I** 4 → [J592](01_catalog_k.md#j592)
- Вне lib · `dart:async`, `dio`.

<a id="j616"></a>
### J616 · [`lib/utils/secure_http.dart`](../../lib/utils/secure_http.dart)

библиотека · 79 строк · 2 объявл. · из main N

- `class` — `SecureHttp:21`, `SecureHttpOverrides:72`.
- Вне lib · `flutter`, `universal_io`.

<a id="j673"></a>
### J673 · [`lib/widgets/connectivity_banner.dart`](../../lib/widgets/connectivity_banner.dart)

библиотека · 387 строк · 3 объявл. · из main NW

- `class` — `ConnectivityBanner:23` (`ConsumerStatefulWidget`), `_ConnectivityBannerState:41` (`ConsumerState`), `_StatusChip:345` (`StatelessWidget`).
- **I** 4 → [J248](01_catalog_k.md#j248) · **I** 5 → [J267](01_catalog_k.md#j267) · **I** 6 → [J265](01_catalog_k.md#j265) · **I** 7 → [J276](01_catalog_k.md#j276) · **I** 8 → [J504](01_catalog_k.md#j504) · **I** 9 → [J538](01_catalog_k.md#j538) · **I** 10 → [J541](01_catalog_k.md#j541) · **I** 11 → [J816](01_catalog_k.md#j816)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="k04"></a>
## K04 · Локальная БД и идентичность

Файлов 6, самостоятельных библиотек 5, частей 1. [Связи области](01_matrix.md#k04).

<a id="j001"></a>
### J001 · [`lib/database/connection.dart`](../../lib/database/connection.dart)

библиотека · 5 строк · 1 объявл. · из main NW

- `function` — `openAppDatabaseConnection:5`.
- **I** 2 → [J002](01_catalog_k.md#j002) · **I+** 3 → [J003](01_catalog_k.md#j003)
- Вне lib · `drift`.

<a id="j002"></a>
### J002 · [`lib/database/connection_native.dart`](../../lib/database/connection_native.dart)

библиотека · 29 строк · 2 объявл. · из main N

- `function` — `openAppDatabaseConnection:8`, `openNativeCache:24`.
- Вне lib · `drift`, `path`, `path_provider`, `universal_io`.

<a id="j003"></a>
### J003 · [`lib/database/connection_web.dart`](../../lib/database/connection_web.dart)

библиотека · 23 строк · 1 объявл. · из main W

- `function` — `openAppDatabaseConnection:6`.
- Вне lib · `drift`, `flutter`.

<a id="j004"></a>
### J004 · [`lib/database/database.dart`](../../lib/database/database.dart)

библиотека · 1 093 строк · 29 объявл. · из main NW

- `class` — `ActionLogs:14` (`Table`), `AppUsers:33` (`Table`), `BoilerHouses:91` (`Table`), `BoilerPhotos:111` (`Table`), `HousePhotos:132` (`Table`), `Incidents:156` (`Table`), `AffectedHouses:268` (`Table`), `IncidentComments:279` (`Table`), `IncidentPhotos:308` (`Table`), `ManagementCompanies:329` (`Table`), `MyAccounts:348` (`Table`), `PendingChanges:406` (`Table`).
- `class` — `HttpCacheEntries:432` (`Table`), `CachedRecords:451` (`Table`), `SavedLocations:464` (`Table`), `SyncMetadata:536` (`Table`), `PaymentDocumentsLocal:550` (`Table`), `OfflineOutbox:640` (`Table`), `NetworkNodes:671` (`Table`), `PipeSegments:702` (`Table`), `HeatingNetworkPhotosLocal:760` (`Table`), `PipeInspectionsLocal:779` (`Table`), `BoilerEquipmentUnitsLocal:810` (`Table`), `EquipmentComponentsLocal:854` (`Table`).
- `class` — `EquipmentChangeLogsLocal:896` (`Table`), `EquipmentDocumentsLocal:923` (`Table`), `BoilerTelemetryLatestLocal:946` (`Table`), `AppDatabase:996` (`GeneratedDatabase`).
- `var` — `databaseProvider:1088`.
- **I** 3 → [J543](01_catalog_a.md#j543) · **I** 4 → [J001](01_catalog_k.md#j001) · **I** 5 → [J006](01_catalog_k.md#j006) · **P** 7 → [J005](01_catalog_k.md#j005)
- Вне lib · `drift`, `flutter_riverpod`.

<a id="j005"></a>
### J005 · [`lib/database/database.g.dart`](../../lib/database/database.g.dart)

часть · [J004](01_catalog_k.md#j004) · генерация · 54 117 строк · 281 объявл. · из main NW

- `class` — `$ActionLogsTable:6` (`Table`), `ActionLogDb:313`, `ActionLogsCompanion:550`, `$AppUsersTable:727` (`Table`), `AppUserDb:1938`, `AppUsersCompanion:2777`, `$BoilerHousesTable:3340` (`Table`), `BoilerHouseDb:3639`, `BoilerHousesCompanion:3884`, `$BoilerPhotosTable:4037` (`Table`), `BoilerPhotoDb:4344`, `BoilerPhotosCompanion:4581`.
- `class` — `$ManagementCompaniesTable:4745` (`Table`), `ManagementCompanyDb:4979`, `ManagementCompaniesCompanion:5175`, `$SavedLocationsTable:5318` (`Table`), `SavedLocationDb:6561`, `SavedLocationsCompanion:7520`, `$HousePhotosTable:8107` (`Table`), `HousePhotoDb:8415`, `HousePhotosCompanion:8640`, `$IncidentsTable:8806` (`Table`), `IncidentDb:10901`, `IncidentsCompanion:12676`.
- `class` — `$AffectedHousesTable:13732` (`Table`), `AffectedHouseDb:13825`, `AffectedHousesCompanion:13901`, `$IncidentCommentsTable:13966` (`Table`), `IncidentCommentDb:14392`, `IncidentCommentsCompanion:14722`, `$IncidentPhotosTable:14935` (`Table`), `IncidentPhotoDb:15239`, `IncidentPhotosCompanion:15474`, `$MyAccountsTable:15638` (`Table`), `MyAccountDb:16717`, `MyAccountsCompanion:17555`.
- `class` — `$PendingChangesTable:18074` (`Table`), `PendingChangeDb:18368`, `PendingChangesCompanion:18589`, `$SyncMetadataTable:18743` (`Table`), `SyncMetadataDb:18854`, `SyncMetadataCompanion:18949`, `$PaymentDocumentsLocalTable:19024` (`Table`), `PaymentDocumentDb:20341`, `PaymentDocumentsLocalCompanion:21343`, `$HttpCacheEntriesTable:21956` (`Table`), `HttpCacheEntryDb:22110`, `HttpCacheEntriesCompanion:22220`.
- `class` — `$CachedRecordsTable:22320` (`Table`), `CachedRecordDb:22475`, `CachedRecordsCompanion:22589`, `$OfflineOutboxTable:22689` (`Table`), `OfflineOutboxDb:23156`, `OfflineOutboxCompanion:23465`, `$NetworkNodesTable:23700` (`Table`), `NetworkNodeDb:24230`, `NetworkNodesCompanion:24597`, `$PipeSegmentsTable:24876` (`Table`), `PipeSegmentDb:26142`, `PipeSegmentsCompanion:27029`.
- `class` — `$HeatingNetworkPhotosLocalTable:27629` (`Table`), `HeatingNetworkPhotoDb:27994`, `HeatingNetworkPhotosLocalCompanion:28270`, `$PipeInspectionsLocalTable:28457` (`Table`), `PipeInspectionDb:28928`, `PipeInspectionsLocalCompanion:29278`, `$BoilerEquipmentUnitsLocalTable:29526` (`Table`), `BoilerEquipmentUnitDb:30410`, `BoilerEquipmentUnitsLocalCompanion:31088`, `$EquipmentComponentsLocalTable:31545` (`Table`), `EquipmentComponentDb:32385`, `EquipmentComponentsLocalCompanion:33013`.
- `class` — `$EquipmentChangeLogsLocalTable:33442` (`Table`), `EquipmentChangeLogDb:33942`, `EquipmentChangeLogsLocalCompanion:34332`, `$EquipmentDocumentsLocalTable:34589` (`Table`), `EquipmentDocumentDb:35014`, `EquipmentDocumentsLocalCompanion:35318`, `$BoilerTelemetryLatestLocalTable:35540` (`Table`), `BoilerTelemetryLatestLocalData:35882`, `BoilerTelemetryLatestLocalCompanion:36134`, `_$AppDatabase:36298` (`GeneratedDatabase`), `$$ActionLogsTableFilterComposer:36569`, `$$ActionLogsTableOrderingComposer:36639`.
- `class` — `$$ActionLogsTableAnnotationComposer:36709`, `$$ActionLogsTableTableManager:36761`, `$$AppUsersTableFilterComposer:36978`, `$$AppUsersTableOrderingComposer:37228`, `$$AppUsersTableAnnotationComposer:37478`, `$$AppUsersTableTableManager:37682`, `$$BoilerHousesTableReferences:37959`, `$$BoilerHousesTableFilterComposer:38031`, `$$BoilerHousesTableOrderingComposer:38171`, `$$BoilerHousesTableAnnotationComposer:38236`, `$$BoilerHousesTableTableManager:38366`, `$$BoilerPhotosTableReferences:38592`.
- `class` — `$$BoilerPhotosTableFilterComposer:38619`, `$$BoilerPhotosTableOrderingComposer:38707`, `$$BoilerPhotosTableAnnotationComposer:38795`, `$$BoilerPhotosTableTableManager:38863`, `$$ManagementCompaniesTableReferences:39039`, `$$ManagementCompaniesTableFilterComposer:39076`, `$$ManagementCompaniesTableOrderingComposer:39156`, `$$ManagementCompaniesTableAnnotationComposer:39211`, `$$ManagementCompaniesTableTableManager:39277`, `$$SavedLocationsTableReferences:39524`, `$$SavedLocationsTableFilterComposer:39625`, `$$SavedLocationsTableOrderingComposer:39966`.
- `class` — `$$SavedLocationsTableAnnotationComposer:40258`, `$$SavedLocationsTableTableManager:40566`, `$$HousePhotosTableReferences:40975`, `$$HousePhotosTableFilterComposer:41002`, `$$HousePhotosTableOrderingComposer:41090`, `$$HousePhotosTableAnnotationComposer:41178`, `$$HousePhotosTableTableManager:41246`, `$$IncidentsTableReferences:41566`, `$$IncidentsTableFilterComposer:41664`, `$$IncidentsTableOrderingComposer:42178`, `$$IncidentsTableAnnotationComposer:42618`, `$$IncidentsTableTableManager:43113`.
- `class` — `$$AffectedHousesTableReferences:43653`, `$$AffectedHousesTableFilterComposer:43707`, `$$AffectedHousesTableOrderingComposer:43763`, `$$AffectedHousesTableAnnotationComposer:43819`, `$$AffectedHousesTableTableManager:43875`, `$$IncidentCommentsTableReferences:44047`, `$$IncidentCommentsTableFilterComposer:44083`, `$$IncidentCommentsTableOrderingComposer:44191`, `$$IncidentCommentsTableAnnotationComposer:44299`, `$$IncidentCommentsTableTableManager:44397`, `$$IncidentPhotosTableReferences:44597`, `$$IncidentPhotosTableFilterComposer:44629`.
- `class` — `$$IncidentPhotosTableOrderingComposer:44717`, `$$IncidentPhotosTableAnnotationComposer:44805`, `$$IncidentPhotosTableTableManager:44873`, `$$MyAccountsTableFilterComposer:45120`, `$$MyAccountsTableOrderingComposer:45350`, `$$MyAccountsTableAnnotationComposer:45580`, `$$MyAccountsTableTableManager:45778`, `$$PendingChangesTableFilterComposer:46045`, `$$PendingChangesTableOrderingComposer:46110`, `$$PendingChangesTableAnnotationComposer:46175`, `$$PendingChangesTableTableManager:46228`, `$$SyncMetadataTableFilterComposer:46355`.
- `class` — `$$SyncMetadataTableOrderingComposer:46380`, `$$SyncMetadataTableAnnotationComposer:46405`, `$$SyncMetadataTableTableManager:46428`, `$$PaymentDocumentsLocalTableFilterComposer:46615`, `$$PaymentDocumentsLocalTableOrderingComposer:46880`, `$$PaymentDocumentsLocalTableAnnotationComposer:47145`, `$$PaymentDocumentsLocalTableTableManager:47390`, `$$HttpCacheEntriesTableFilterComposer:47694`, `$$HttpCacheEntriesTableOrderingComposer:47729`, `$$HttpCacheEntriesTableAnnotationComposer:47764`, `$$HttpCacheEntriesTableTableManager:47791`, `$$CachedRecordsTableFilterComposer:47902`.
- `class` — `$$CachedRecordsTableOrderingComposer:47937`, `$$CachedRecordsTableAnnotationComposer:47972`, `$$CachedRecordsTableTableManager:47999`, `$$OfflineOutboxTableFilterComposer:48128`, `$$OfflineOutboxTableOrderingComposer:48228`, `$$OfflineOutboxTableAnnotationComposer:48328`, `$$OfflineOutboxTableTableManager:48410`, `$$NetworkNodesTableFilterComposer:48595`, `$$NetworkNodesTableOrderingComposer:48710`, `$$NetworkNodesTableAnnotationComposer:48825`, `$$NetworkNodesTableTableManager:48916`, `$$PipeSegmentsTableFilterComposer:49175`.
- `class` — `$$PipeSegmentsTableOrderingComposer:49435`, `$$PipeSegmentsTableAnnotationComposer:49695`, `$$PipeSegmentsTableTableManager:49925`, `$$HeatingNetworkPhotosLocalTableFilterComposer:50226`, `$$HeatingNetworkPhotosLocalTableOrderingComposer:50306`, `$$HeatingNetworkPhotosLocalTableAnnotationComposer:50386`, `$$HeatingNetworkPhotosLocalTableTableManager:50454`, `$$PipeInspectionsLocalTableFilterComposer:50636`, `$$PipeInspectionsLocalTableOrderingComposer:50736`, `$$PipeInspectionsLocalTableAnnotationComposer:50836`, `$$PipeInspectionsLocalTableTableManager:50920`, `$$BoilerEquipmentUnitsLocalTableFilterComposer:51153`.
- `class` — `$$BoilerEquipmentUnitsLocalTableOrderingComposer:51338`, `$$BoilerEquipmentUnitsLocalTableAnnotationComposer:51523`, `$$BoilerEquipmentUnitsLocalTableTableManager:51684`, `$$EquipmentComponentsLocalTableFilterComposer:51986`, `$$EquipmentComponentsLocalTableOrderingComposer:52166`, `$$EquipmentComponentsLocalTableAnnotationComposer:52346`, `$$EquipmentComponentsLocalTableTableManager:52498`, `$$EquipmentChangeLogsLocalTableFilterComposer:52766`, `$$EquipmentChangeLogsLocalTableOrderingComposer:52871`, `$$EquipmentChangeLogsLocalTableAnnotationComposer:52976`, `$$EquipmentChangeLogsLocalTableTableManager:53069`, `$$EquipmentDocumentsLocalTableFilterComposer:53271`.
- `class` — `$$EquipmentDocumentsLocalTableOrderingComposer:53361`, `$$EquipmentDocumentsLocalTableAnnotationComposer:53451`, `$$EquipmentDocumentsLocalTableTableManager:53525`, `$$BoilerTelemetryLatestLocalTableFilterComposer:53705`, `$$BoilerTelemetryLatestLocalTableOrderingComposer:53775`, `$$BoilerTelemetryLatestLocalTableAnnotationComposer:53845`, `$$BoilerTelemetryLatestLocalTableTableManager:53911`, `$AppDatabaseManager:54041`.
- `typedef` — `$$ActionLogsTableCreateCompanionBuilder:36536`, `$$ActionLogsTableUpdateCompanionBuilder:36552`, `$$ActionLogsTableProcessedTableManager:36858`, `$$AppUsersTableCreateCompanionBuilder:36875`, `$$AppUsersTableUpdateCompanionBuilder:36926`, `$$AppUsersTableProcessedTableManager:37916`, `$$BoilerHousesTableCreateCompanionBuilder:37930`, `$$BoilerHousesTableUpdateCompanionBuilder:37944`, `$$BoilerHousesTableProcessedTableManager:38543`, `$$BoilerPhotosTableCreateCompanionBuilder:38561`, `$$BoilerPhotosTableUpdateCompanionBuilder:38576`, `$$BoilerPhotosTableProcessedTableManager:38998`.
- `typedef` — `$$ManagementCompaniesTableCreateCompanionBuilder:39012`, `$$ManagementCompaniesTableUpdateCompanionBuilder:39025`, `$$ManagementCompaniesTableProcessedTableManager:39405`, `$$SavedLocationsTableCreateCompanionBuilder:39419`, `$$SavedLocationsTableUpdateCompanionBuilder:39471`, `$$SavedLocationsTableProcessedTableManager:40925`, `$$HousePhotosTableCreateCompanionBuilder:40944`, `$$HousePhotosTableUpdateCompanionBuilder:40959`, `$$HousePhotosTableProcessedTableManager:41381`, `$$IncidentsTableCreateCompanionBuilder:41395`, `$$IncidentsTableUpdateCompanionBuilder:41480`, `$$IncidentsTableProcessedTableManager:43621`.
- `typedef` — `$$AffectedHousesTableCreateCompanionBuilder:43640`, `$$AffectedHousesTableUpdateCompanionBuilder:43646`, `$$AffectedHousesTableProcessedTableManager:43994`, `$$IncidentCommentsTableCreateCompanionBuilder:44008`, `$$IncidentCommentsTableUpdateCompanionBuilder:44027`, `$$IncidentCommentsTableProcessedTableManager:44552`, `$$IncidentPhotosTableCreateCompanionBuilder:44566`, `$$IncidentPhotosTableUpdateCompanionBuilder:44581`, `$$IncidentPhotosTableProcessedTableManager:45011`, `$$MyAccountsTableCreateCompanionBuilder:45025`, `$$MyAccountsTableUpdateCompanionBuilder:45072`, `$$MyAccountsTableProcessedTableManager:45999`.
- `typedef` — `$$PendingChangesTableCreateCompanionBuilder:46016`, `$$PendingChangesTableUpdateCompanionBuilder:46030`, `$$PendingChangesTableProcessedTableManager:46323`, `$$SyncMetadataTableCreateCompanionBuilder:46340`, `$$SyncMetadataTableUpdateCompanionBuilder:46347`, `$$SyncMetadataTableProcessedTableManager:46489`, `$$PaymentDocumentsLocalTableCreateCompanionBuilder:46506`, `$$PaymentDocumentsLocalTableUpdateCompanionBuilder:46560`, `$$PaymentDocumentsLocalTableProcessedTableManager:47654`, `$$HttpCacheEntriesTableCreateCompanionBuilder:47675`, `$$HttpCacheEntriesTableUpdateCompanionBuilder:47684`, `$$HttpCacheEntriesTableProcessedTableManager:47866`.
- `typedef` — `$$CachedRecordsTableCreateCompanionBuilder:47883`, `$$CachedRecordsTableUpdateCompanionBuilder:47892`, `$$CachedRecordsTableProcessedTableManager:48068`, `$$OfflineOutboxTableCreateCompanionBuilder:48085`, `$$OfflineOutboxTableUpdateCompanionBuilder:48106`, `$$OfflineOutboxTableProcessedTableManager:48527`, `$$NetworkNodesTableCreateCompanionBuilder:48544`, `$$NetworkNodesTableUpdateCompanionBuilder:48569`, `$$NetworkNodesTableProcessedTableManager:49049`, `$$PipeSegmentsTableCreateCompanionBuilder:49066`, `$$PipeSegmentsTableUpdateCompanionBuilder:49120`, `$$PipeSegmentsTableProcessedTableManager:50174`.
- `typedef` — `$$HeatingNetworkPhotosLocalTableCreateCompanionBuilder:50191`, `$$HeatingNetworkPhotosLocalTableUpdateCompanionBuilder:50208`, `$$HeatingNetworkPhotosLocalTableProcessedTableManager:50570`, `$$PipeInspectionsLocalTableCreateCompanionBuilder:50591`, `$$PipeInspectionsLocalTableUpdateCompanionBuilder:50613`, `$$PipeInspectionsLocalTableProcessedTableManager:51053`, `$$BoilerEquipmentUnitsLocalTableCreateCompanionBuilder:51074`, `$$BoilerEquipmentUnitsLocalTableUpdateCompanionBuilder:51113`, `$$BoilerEquipmentUnitsLocalTableProcessedTableManager:51888`, `$$EquipmentComponentsLocalTableCreateCompanionBuilder:51909`, `$$EquipmentComponentsLocalTableUpdateCompanionBuilder:51947`, `$$EquipmentComponentsLocalTableProcessedTableManager:52698`.
- `typedef` — `$$EquipmentChangeLogsLocalTableCreateCompanionBuilder:52719`, `$$EquipmentChangeLogsLocalTableUpdateCompanionBuilder:52742`, `$$EquipmentChangeLogsLocalTableProcessedTableManager:53209`, `$$EquipmentDocumentsLocalTableCreateCompanionBuilder:53230`, `$$EquipmentDocumentsLocalTableUpdateCompanionBuilder:53250`, `$$EquipmentDocumentsLocalTableProcessedTableManager:53653`, `$$BoilerTelemetryLatestLocalTableCreateCompanionBuilder:53674`, `$$BoilerTelemetryLatestLocalTableUpdateCompanionBuilder:53689`, `$$BoilerTelemetryLatestLocalTableProcessedTableManager:54019`.
- `part of` на строке 3 → [J004](01_catalog_k.md#j004).

<a id="j006"></a>
### J006 · [`lib/database/offline_identity.dart`](../../lib/database/offline_identity.dart)

библиотека · 146 строк · 3 объявл. · из main NW

- `typedef` — `OfflineIdentity:15`.
- `var` — `offlineIdentityProvider:17`.
- `class` — `OfflineIdentityNotifier:22` (`AnyNotifier`).
- **I** 9 → [J543](01_catalog_a.md#j543) · **I** 10 → [J567](01_catalog_k.md#j567) · **I** 11 → [J004](01_catalog_k.md#j004)
- Вне lib · `crypto`, `dart:convert`, `drift`, `flutter_riverpod`, `shared_preferences`.

<a id="k05"></a>
## K05 · Синхронизация, очередь, кэш и офлайн

Файлов 24, самостоятельных библиотек 23, частей 1. [Связи области](01_matrix.md#k05).

<a id="j265"></a>
### J265 · [`lib/providers/offline_edit_permission.dart`](../../lib/providers/offline_edit_permission.dart)

библиотека · 44 строк · 3 объявл. · из main NW

- `var` — `canReadOfflineProvider:8`, `canEditOfflineProvider:18`, `writeAccessProvider:40`.
- **I** 2 → [J199](01_catalog_a.md#j199) · **I** 3 → [J544](01_catalog_a.md#j544) · **I** 4 → [J545](01_catalog_a.md#j545) · **I** 5 → [J248](01_catalog_k.md#j248) · **I** 6 → [J271](01_catalog_a.md#j271)
- Вне lib · `flutter_riverpod`.

<a id="j267"></a>
### J267 · [`lib/providers/pending_count_provider.dart`](../../lib/providers/pending_count_provider.dart)

библиотека · 59 строк · 4 объявл. · из main NW

- `class` — `PendingCounts:6`.
- `var` — `pendingCountsProvider:41`, `syncActivityProvider:49`.
- `function` — `pluralChanges:54`.
- **I** 2 → [J278](01_catalog_k.md#j278) · **I** 3 → [J541](01_catalog_k.md#j541)
- Вне lib · `flutter_riverpod`.

<a id="j273"></a>
### J273 · [`lib/repositories/building_photo_projection.dart`](../../lib/repositories/building_photo_projection.dart)

библиотека · 94 строк · 1 объявл. · из main NW

- `class` — `BuildingPhotoProjection:7`.
- **I** 3 → [J004](01_catalog_k.md#j004)
- Вне lib · `drift`.

<a id="j276"></a>
### J276 · [`lib/repositories/offline_outbox_repository.dart`](../../lib/repositories/offline_outbox_repository.dart)

библиотека · 640 строк · 11 объявл. · из main NW

- `class` — `OutboxStatus:17`, `OutboxOperationType:27`, `OutboxSummary:49`, `OutboxActorScope:71`, `OfflineOutboxRepository:140`.
- `var` — `outboxActorScopeProvider:81`, `offlineOutboxRepositoryProvider:87`, `outboxActiveItemsProvider:92`, `outboxSummaryProvider:102`, `outboxDocItemsProvider:112`, `outboxChatItemsProvider:124`.
- **I** 6 → [J004](01_catalog_k.md#j004) · **I** 7 → [J273](01_catalog_k.md#j273) · **I** 8 → [J492](01_catalog_k.md#j492) · **I** 9 → [J495](01_catalog_k.md#j495) · **I** 10 → [J497](01_catalog_k.md#j497) · **I** 11 → [J543](01_catalog_a.md#j543) · **I** 12 → [J545](01_catalog_a.md#j545) · **P** 14 → [J277](01_catalog_k.md#j277)
- Вне lib · `dart:convert`, `drift`, `flutter_riverpod`, `universal_io`, `uuid`.

<a id="j277"></a>
### J277 · [`lib/repositories/outbox_projection.dart`](../../lib/repositories/outbox_projection.dart)

часть · [J276](01_catalog_k.md#j276) · 375 строк · 5 объявл. · из main NW

- `function` — `_isId:5`, `_mapIds:8`, `unresolvedOutboxIds:29`, `_record:56`.
- `extension` — `OutboxProjection:63`.
- `part of` на строке 1 → [J276](01_catalog_k.md#j276).

<a id="j278"></a>
### J278 · [`lib/repositories/sync_repository.dart`](../../lib/repositories/sync_repository.dart)

библиотека · 5 846 строк · 6 объявл. · из main NW

- `var` — `syncRepositoryProvider:28`.
- `class` — `SnapshotSuperseded:40`, `SnapshotLoader:50`, `SyncRepository:134`.
- `extension` — `IncidentsCompanionExtension:4893`, `SyncRepositoryEquipmentExtension:4997`.
- **I** 9 → [J004](01_catalog_k.md#j004) · **I** 10 → [J215](01_catalog_i.md#j215) · **I** 11 → [J203](01_catalog_h.md#j203) · **I** 12 → [J219](01_catalog_h.md#j219) · **I** 13 → [J218](01_catalog_h.md#j218) · **I** 14 → [J211](01_catalog_h.md#j211) · **I** 15 → [J206](01_catalog_h.md#j206) · **I** 16 → [J583](01_catalog_h.md#j583) · **I** 18 → [J567](01_catalog_k.md#j567) · **I** 19 → [J559](01_catalog_i.md#j559)
- **I** 20 → [J557](01_catalog_k.md#j557) · **I** 21 → [J600](01_catalog_k.md#j600) · **I** 22 → [J617](01_catalog_k.md#j617) · **I** 23 → [J276](01_catalog_k.md#j276) · **I** 24 → [J492](01_catalog_k.md#j492) · **I** 25 → [J495](01_catalog_k.md#j495) · **I** 26 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:async`, `dart:convert`, `dart:developer`, `drift`, `flutter`, `flutter_riverpod`, `latlong2`, `universal_io`, `uuid`.

<a id="j416"></a>
### J416 · [`lib/screens/sync_queue_screen.dart`](../../lib/screens/sync_queue_screen.dart)

библиотека · 998 строк · 12 объявл. · из main NW

- `var` — `_unsyncedChangesProvider:20`, `syncQueueSummaryProvider:26`, `stopCheckingConfirmation:45`.
- `function` — `discardConfirmedChange:50`, `discardConfirmedOutboxItem:81`, `_syncSecondaryTextColor:108`, `_syncOfflineAccentColor:113`, `_syncSectionHeader:118`.
- `class` — `SyncQueueScreen:134` (`ConsumerWidget`), `_StatusCard:450` (`ConsumerWidget`), `_OfflineDataCard:616` (`ConsumerWidget`), `_ChangeTile:814` (`ConsumerWidget`).
- **I** 3 → [J004](01_catalog_k.md#j004) · **I** 4 → [J248](01_catalog_k.md#j248) · **I** 5 → [J265](01_catalog_k.md#j265) · **I** 6 → [J267](01_catalog_k.md#j267) · **I** 7 → [J276](01_catalog_k.md#j276) · **I** 8 → [J278](01_catalog_k.md#j278) · **I** 9 → [J468](01_catalog_i.md#j468) · **I** 10 → [J494](01_catalog_k.md#j494) · **I** 11 → [J501](01_catalog_h.md#j501) · **I** 12 → [J504](01_catalog_k.md#j504)
- **I** 13 → [J541](01_catalog_k.md#j541) · **I** 14 → [J525](01_catalog_k.md#j525) · **I** 15 → [J558](01_catalog_k.md#j558) · **I** 16 → [J597](01_catalog_k.md#j597) · **I** 17 → [J753](01_catalog_k.md#j753) · **I** 18 → [J786](01_catalog_k.md#j786)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j435"></a>
### J435 · [`lib/services/background_process_gate.dart`](../../lib/services/background_process_gate.dart)

библиотека · 117 строк · 4 объявл. · из main NW

- `enum` — `BackgroundProcessMode:6`.
- `var` — `backgroundProcessGateProvider:21`.
- `typedef` — `BackgroundPauseCallback:34`.
- `class` — `BackgroundProcessGate:42`.
- **I** 3 → [J557](01_catalog_k.md#j557)
- Вне lib · `dart:async`, `flutter_riverpod`.

<a id="j444"></a>
### J444 · [`lib/services/data_sync_service.dart`](../../lib/services/data_sync_service.dart)

библиотека · 2 051 строк · 3 объявл. · из main NW

- `var` — `dataSyncServiceProvider:40`.
- `class` — `_SyncOrder:64`, `DataSyncService:92`.
- **I** 5 → [J006](01_catalog_k.md#j006) · **I** 6 → [J278](01_catalog_k.md#j278) · **I** 7 → [J199](01_catalog_a.md#j199) · **I** 8 → [J215](01_catalog_i.md#j215) · **I** 9 → [J203](01_catalog_h.md#j203) · **I** 10 → [J211](01_catalog_h.md#j211) · **I** 11 → [J206](01_catalog_h.md#j206) · **I** 12 → [J219](01_catalog_h.md#j219) · **I** 13 → [J227](01_catalog_a.md#j227) · **I** 14 → [J434](01_catalog_a.md#j434)
- **I** 15 → [J437](01_catalog_k.md#j437) · **I** 16 → [J442](01_catalog_i.md#j442) · **I** 17 → [J446](01_catalog_h.md#j446) · **I** 18 → [J493](01_catalog_k.md#j493) · **I** 19 → [J494](01_catalog_k.md#j494) · **I** 20 → [J520](01_catalog_k.md#j520) · **I** 21 → [J542](01_catalog_h.md#j542) · **I** 22 → [J438](01_catalog_h.md#j438) · **I** 23 → [J456](01_catalog_h.md#j456) · **I** 24 → [J468](01_catalog_i.md#j468)
- **I** 25 → [J489](01_catalog_a.md#j489) · **I** 26 → [J506](01_catalog_a.md#j506) · **I** 27 → [J519](01_catalog_k.md#j519) · **I** 28 → [J521](01_catalog_k.md#j521) · **I** 29 → [J445](01_catalog_k.md#j445) · **I** 30 → [J540](01_catalog_k.md#j540) · **I** 31 → [J543](01_catalog_a.md#j543) · **I** 32 → [J544](01_catalog_a.md#j544) · **I** 34 → [J545](01_catalog_a.md#j545) · **I** 35 → [J441](01_catalog_i.md#j441)
- **I** 36 → [J482](01_catalog_h.md#j482) · **I** 37 → [J567](01_catalog_k.md#j567) · **I** 38 → [J495](01_catalog_k.md#j495)
- Вне lib · `dart:async`, `dart:developer`, `dio`, `flutter_riverpod`.

<a id="j493"></a>
### J493 · [`lib/services/offline_cache_interceptor.dart`](../../lib/services/offline_cache_interceptor.dart)

библиотека · 1 054 строк · 7 объявл. · из main NW

- `var` — `offlineCacheExtraKey:18`, `deferSnapshotSaveKey:21`, `offlineCacheSavedAtExtraKey:24`, `offlineNoStoreExtraKey:421`, `offlineBypassExtraKey:425`.
- `class` — `OfflineCacheInterceptor:38`, `OfflineResolver:432`.
- **I** 4 → [J492](01_catalog_k.md#j492) · **I** 5 → [J500](01_catalog_k.md#j500) · **I** 6 → [J481](01_catalog_d.md#j481) · **I** 7 → [J502](01_catalog_i.md#j502) · **I** 8 → [J479](01_catalog_d.md#j479) · **I** 10 → [J557](01_catalog_k.md#j557) · **I** 11 → [J592](01_catalog_k.md#j592) · **I** 12 → [J598](01_catalog_k.md#j598) · **I** 13 → [J495](01_catalog_k.md#j495) · **I** 14 → [J530](01_catalog_k.md#j530)
- **I** 15 → [J570](01_catalog_h.md#j570)
- Вне lib · `dart:async`, `dart:convert`, `dart:typed_data`, `dio`.

<a id="j494"></a>
### J494 · [`lib/services/offline_cache_service.dart`](../../lib/services/offline_cache_service.dart)

библиотека · 1 680 строк · 8 объявл. · из main NW

- `typedef` — `_LocationManifest:31`, `_LocationProbe:38`.
- `class` — `_IncompleteLocationDelta:44`, `_BootstrapDownload:50`, `OfflineWarmProgress:59`, `OfflineCacheService:133`.
- `var` — `offlineCacheServiceProvider:83`, `offlineCacheFreshnessProvider:122`.
- **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J218](01_catalog_h.md#j218) · **I** 9 → [J219](01_catalog_h.md#j219) · **I** 10 → [J555](01_catalog_k.md#j555) · **I** 11 → [J278](01_catalog_k.md#j278) · **I** 12 → [J557](01_catalog_k.md#j557) · **I** 13 → [J435](01_catalog_k.md#j435) · **I** 14 → [J437](01_catalog_k.md#j437) · **I** 15 → [J490](01_catalog_b.md#j490) · **I** 16 → [J438](01_catalog_h.md#j438)
- **I** 17 → [J468](01_catalog_i.md#j468) · **I** 18 → [J446](01_catalog_h.md#j446) · **I** 19 → [J456](01_catalog_h.md#j456) · **I** 20 → [J530](01_catalog_k.md#j530) · **I** 21 → [J520](01_catalog_k.md#j520) · **I** 22 → [J522](01_catalog_k.md#j522) · **I** 23 → [J543](01_catalog_a.md#j543) · **I** 24 → [J482](01_catalog_h.md#j482) · **I** 25 → [J493](01_catalog_k.md#j493) · **I** 26 → [J539](01_catalog_k.md#j539)
- **I** 27 → [J495](01_catalog_k.md#j495) · **I** 28 → [J506](01_catalog_a.md#j506) · **I** 29 → [J545](01_catalog_a.md#j545)
- Вне lib · `dart:async`, `dart:convert`, `dio`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j495"></a>
### J495 · [`lib/services/offline_cache_store.dart`](../../lib/services/offline_cache_store.dart)

библиотека · 1 423 строк · 5 объявл. · из main NW

- `typedef` — `AddressSearchSql:11`.
- `var` — `offlineCacheStoreProvider:18`.
- `class` — `OfflineCollections:27`, `OfflineRecord:151`, `OfflineCacheStore:168`.
- **I** 4 → [J004](01_catalog_k.md#j004) · **I** 5 → [J219](01_catalog_h.md#j219) · **I** 6 → [J554](01_catalog_h.md#j554) · **I** 7 → [J557](01_catalog_k.md#j557) · **I** 8 → [J492](01_catalog_k.md#j492) · **I** 9 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:convert`, `drift`, `flutter_riverpod`.

<a id="j499"></a>
### J499 · [`lib/services/offline_mutation_router.dart`](../../lib/services/offline_mutation_router.dart)

библиотека · 934 строк · 6 объявл. · из main NW

- `var` — `offlineQueuedExtraKey:21`, `offlineReplayExtraKey:22`, `_originKey:23`.
- `typedef` — `_Json:25`.
- `class` — `_Route:30`, `OfflineMutationInterceptor:399`.
- **I** 6 → [J581](01_catalog_k.md#j581) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J265](01_catalog_k.md#j265) · **I** 10 → [J276](01_catalog_k.md#j276) · **I** 11 → [J273](01_catalog_k.md#j273) · **I** 12 → [J278](01_catalog_k.md#j278) · **I** 13 → [J598](01_catalog_k.md#j598) · **I** 14 → [J600](01_catalog_k.md#j600) · **I** 15 → [J493](01_catalog_k.md#j493)
- **I** 16 → [J495](01_catalog_k.md#j495) · **I** 17 → [J496](01_catalog_k.md#j496) · **I** 18 → [J506](01_catalog_a.md#j506) · **I** 19 → [J530](01_catalog_k.md#j530)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j500"></a>
### J500 · [`lib/services/offline_resolver_domains.dart`](../../lib/services/offline_resolver_domains.dart)

библиотека · 1 558 строк · 3 объявл. · из main NW

- `typedef` — `_Row:14`, `_Query:15`.
- `class` — `OfflineResolverDomains:20`.
- **I** 3 → [J004](01_catalog_k.md#j004) · **I** 4 → [J191](01_catalog_a.md#j191) · **I** 5 → [J207](01_catalog_f.md#j207) · **I** 6 → [J205](01_catalog_b.md#j205) · **I** 7 → [J582](01_catalog_b.md#j582) · **I** 8 → [J597](01_catalog_k.md#j597) · **I** 9 → [J493](01_catalog_k.md#j493) · **I** 10 → [J491](01_catalog_b.md#j491) · **I** 11 → [J495](01_catalog_k.md#j495) · **I** 12 → [J570](01_catalog_h.md#j570)
- Вне lib · `dart:convert`, `drift`.

<a id="j504"></a>
### J504 · [`lib/services/outbox_sync_service.dart`](../../lib/services/outbox_sync_service.dart)

библиотека · 663 строк · 5 объявл. · из main NW

- `class` — `OutboxSyncActivity:27`, `OutboxSyncService:74`.
- `var` — `outboxSyncServiceProvider:39`, `outboxSyncActivityProvider:61`.
- `enum` — `_OutboxOutcome:663`.
- **I** 6 → [J004](01_catalog_k.md#j004) · **I** 7 → [J215](01_catalog_i.md#j215) · **I** 8 → [J276](01_catalog_k.md#j276) · **I** 9 → [J278](01_catalog_k.md#j278) · **I** 10 → [J557](01_catalog_k.md#j557) · **I** 11 → [J572](01_catalog_k.md#j572) · **I** 12 → [J598](01_catalog_k.md#j598) · **I** 13 → [J569](01_catalog_k.md#j569) · **I** 14 → [J248](01_catalog_k.md#j248) · **I** 15 → [J437](01_catalog_k.md#j437)
- **I** 16 → [J490](01_catalog_b.md#j490) · **I** 17 → [J493](01_catalog_k.md#j493) · **I** 18 → [J498](01_catalog_k.md#j498) · **I** 19 → [J499](01_catalog_k.md#j499) · **I** 20 → [J496](01_catalog_k.md#j496) · **I** 21 → [J506](01_catalog_a.md#j506) · **I** 22 → [J530](01_catalog_k.md#j530) · **I** 23 → [J538](01_catalog_k.md#j538) · **I** 24 → [J265](01_catalog_k.md#j265)
- Вне lib · `dart:async`, `dart:math`, `dio`, `flutter_riverpod`, `universal_io`.

<a id="j525"></a>
### J525 · [`lib/services/reconnect_sync.dart`](../../lib/services/reconnect_sync.dart)

библиотека · 42 строк · 1 объявл. · из main NW

- `function` — `syncAfterReconnect:9`.
- **I** 1 → [J504](01_catalog_k.md#j504) · **I** 2 → [J541](01_catalog_k.md#j541)

<a id="j540"></a>
### J540 · [`lib/services/sync_service.dart`](../../lib/services/sync_service.dart)

библиотека · 222 строк · 2 объявл. · из main NW

- `var` — `syncServiceProvider:12`.
- `class` — `SyncService:28`.
- **I** 5 → [J278](01_catalog_k.md#j278) · **I** 6 → [J437](01_catalog_k.md#j437) · **I** 7 → [J444](01_catalog_k.md#j444) · **I** 8 → [J445](01_catalog_k.md#j445) · **I** 9 → [J493](01_catalog_k.md#j493) · **I** 10 → [J521](01_catalog_k.md#j521)
- Вне lib · `dart:async`, `dart:developer`, `dio`, `flutter_riverpod`.

<a id="j541"></a>
### J541 · [`lib/services/sync_worker.dart`](../../lib/services/sync_worker.dart)

библиотека · 1 118 строк · 5 объявл. · из main NW

- `var` — `syncWorkerProvider:33`.
- `class` — `SyncActivity:55`, `_DependencyNotReady:66`, `SyncWorker:80`.
- `enum` — `_Outcome:1118`.
- **I** 8 → [J004](01_catalog_k.md#j004) · **I** 9 → [J278](01_catalog_k.md#j278) · **I** 10 → [J581](01_catalog_k.md#j581) · **I** 11 → [J203](01_catalog_h.md#j203) · **I** 12 → [J211](01_catalog_h.md#j211) · **I** 13 → [J219](01_catalog_h.md#j219) · **I** 14 → [J221](01_catalog_h.md#j221) · **I** 15 → [J437](01_catalog_k.md#j437) · **I** 16 → [J438](01_catalog_h.md#j438) · **I** 17 → [J442](01_catalog_i.md#j442)
- **I** 18 → [J446](01_catalog_h.md#j446) · **I** 19 → [J456](01_catalog_h.md#j456) · **I** 20 → [J468](01_catalog_i.md#j468) · **I** 21 → [J482](01_catalog_h.md#j482) · **I** 22 → [J483](01_catalog_h.md#j483) · **I** 23 → [J493](01_catalog_k.md#j493) · **I** 24 → [J495](01_catalog_k.md#j495) · **I** 25 → [J248](01_catalog_k.md#j248) · **I** 26 → [J538](01_catalog_k.md#j538) · **I** 27 → [J215](01_catalog_i.md#j215)
- **I** 28 → [J557](01_catalog_k.md#j557) · **I** 29 → [J598](01_catalog_k.md#j598) · **I** 30 → [J569](01_catalog_k.md#j569) · **I** 31 → [J600](01_catalog_k.md#j600)
- Вне lib · `dart:async`, `dart:convert`, `dart:math`, `dio`, `flutter`, `flutter_riverpod`, `universal_io`.

<a id="j600"></a>
### J600 · [`lib/utils/offline_write.dart`](../../lib/utils/offline_write.dart)

библиотека · 96 строк · 11 объявл. · из main NW

- `enum` — `WriteOutcome:6`.
- `class` — `OfflineWriteNotPermitted:15`.
- `var` — `offlineNotPermittedMessage:22`, `offlineSavedMessage:25`, `offlineLostMessage:28`, `_offlineReplayZone:80`.
- `function` — `offlineAwareWrite:41`, `serverVersionOf:70`, `asOfflineReplay:82`, `offlineWriteOptions:89`.
- `get` — `isOfflineReplay:81`.
- **I** 3 → [J598](01_catalog_k.md#j598)
- Вне lib · `dart:async`, `dio`.

<a id="j617"></a>
### J617 · [`lib/utils/single_flight_cache.dart`](../../lib/utils/single_flight_cache.dart)

библиотека · 85 строк · 1 объявл. · из main NW

- `class` — `SingleFlightCache:18`.
- Вне lib · `dart:async`.

<a id="j779"></a>
### J779 · [`lib/widgets/offline_guard.dart`](../../lib/widgets/offline_guard.dart)

библиотека · 108 строк · 2 объявл. · из main NW

- `class` — `OfflineGuard:10` (`ConsumerStatefulWidget`), `_OfflineGuardState:31` (`ConsumerState`).
- **I** 6 → [J248](01_catalog_k.md#j248) · **I** 7 → [J558](01_catalog_k.md#j558)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j786"></a>
### J786 · [`lib/widgets/pending_conflict_dialog.dart`](../../lib/widgets/pending_conflict_dialog.dart)

библиотека · 236 строк · 3 объявл. · из main NW

- `function` — `retryWithConflictReview:13`, `retryOutboxWithReview:155`.
- `var` — `_titles:139`.
- **I** 4 → [J004](01_catalog_k.md#j004) · **I** 5 → [J276](01_catalog_k.md#j276) · **I** 6 → [J278](01_catalog_k.md#j278) · **I** 7 → [J504](01_catalog_k.md#j504) · **I** 8 → [J437](01_catalog_k.md#j437) · **I** 9 → [J493](01_catalog_k.md#j493) · **I** 10 → [J530](01_catalog_k.md#j530)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j816"></a>
### J816 · [`lib/widgets/sync_center_sheet.dart`](../../lib/widgets/sync_center_sheet.dart)

библиотека · 717 строк · 4 объявл. · из main NW

- `var` — `_syncCenterPendingChangesProvider:15`.
- `function` — `showSyncCenterSheet:21`.
- `class` — `SyncCenterSheet:36` (`ConsumerStatefulWidget`), `_SyncCenterSheetState:43` (`ConsumerState`).
- **I** 3 → [J004](01_catalog_k.md#j004) · **I** 4 → [J248](01_catalog_k.md#j248) · **I** 5 → [J267](01_catalog_k.md#j267) · **I** 6 → [J276](01_catalog_k.md#j276) · **I** 7 → [J278](01_catalog_k.md#j278) · **I** 8 → [J416](01_catalog_k.md#j416) · **I** 9 → [J504](01_catalog_k.md#j504) · **I** 10 → [J541](01_catalog_k.md#j541) · **I** 11 → [J558](01_catalog_k.md#j558) · **I** 12 → [J753](01_catalog_k.md#j753)
- **I** 13 → [J786](01_catalog_k.md#j786)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j817"></a>
### J817 · [`lib/widgets/sync_status_badge.dart`](../../lib/widgets/sync_status_badge.dart)

библиотека · 71 строк · 1 объявл. · из main NW

- `class` — `SyncStatusBadge:11` (`ConsumerWidget`).
- **I** 4 → [J267](01_catalog_k.md#j267) · **I** 5 → [J416](01_catalog_k.md#j416) · **I** 6 → [J558](01_catalog_k.md#j558) · **I** 7 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="k06"></a>
## K06 · События в реальном времени

Файлов 12, самостоятельных библиотек 12, частей 0. [Связи области](01_matrix.md#k06).

<a id="j517"></a>
### J517 · [`lib/services/realtime_cursor.dart`](../../lib/services/realtime_cursor.dart)

библиотека · 7 строк · 2 объявл. · из main N

- `function` — `readCursor:3`, `saveCursor:6`.
- Вне lib · `shared_preferences`.

<a id="j518"></a>
### J518 · [`lib/services/realtime_cursor_web.dart`](../../lib/services/realtime_cursor_web.dart)

библиотека · 24 строк · 3 объявл. · из main W

- `var` — `_memory:5`.
- `function` — `readCursor:7`, `saveCursor:16`.
- Вне lib · `web`.

<a id="j519"></a>
### J519 · [`lib/services/realtime_event_bus.dart`](../../lib/services/realtime_event_bus.dart)

библиотека · 401 строк · 5 объявл. · из main NW

- `enum` — `AppEvent:5`, `RealtimeAction:13`.
- `class` — `RealtimeDomainEvent:80`, `RealtimeEventBus:265`.
- `var` — `realtimeEventBusProvider:396`.
- Вне lib · `dart:async`, `flutter_riverpod`.

<a id="j520"></a>
### J520 · [`lib/services/realtime_scopes.dart`](../../lib/services/realtime_scopes.dart)

библиотека · 185 строк · 8 объявл. · из main NW

- `var` — `equipmentScopes:5`, `networkScopes:15`, `telemetryScopes:23`, `_financial:32`.
- `function` — `realtimeHttpPrefixes:42`, `realtimePointScope:118`, `realtimePointIds:131`.
- `class` — `RealtimeRefreshPool:139`.
- Вне lib · `dart:async`, `dart:collection`.

<a id="j521"></a>
### J521 · [`lib/services/realtime_service.dart`](../../lib/services/realtime_service.dart)

библиотека · 935 строк · 2 объявл. · из main NW

- `var` — `realtimeServiceProvider:22`.
- `class` — `RealtimeService:49`.
- **I** 7 → [J567](01_catalog_k.md#j567) · **I** 8 → [J602](01_catalog_k.md#j602) · **I** 9 → [J629](01_catalog_k.md#j629) · **I** 10 → [J435](01_catalog_k.md#j435) · **I** 11 → [J437](01_catalog_k.md#j437) · **I** 12 → [J536](01_catalog_a.md#j536) · **I** 13 → [J538](01_catalog_k.md#j538) · **I** 14 → [J543](01_catalog_a.md#j543) · **I** 15 → [J522](01_catalog_k.md#j522) · **I** 17 → [J445](01_catalog_k.md#j445)
- **I** 19 → [J550](01_catalog_a.md#j550) · **I** 20 → [J557](01_catalog_k.md#j557)
- Вне lib · `dart:async`, `dart:convert`, `dart:developer`, `dart:math`, `dio`, `flutter_riverpod`, `uuid`, `web_socket_channel`.

<a id="j522"></a>
### J522 · [`lib/services/realtime_transport.dart`](../../lib/services/realtime_transport.dart)

библиотека · 560 строк · 9 объявл. · из main NW

- `typedef` — `Frame:17`, `ApplyChanges:23`.
- `var` — `httpOnlyExtraKey:21`, `realtimeTransportProvider:31`.
- `enum` — `ReplayPhase:39`, `ReplayIssue:52`.
- `class` — `ReplayDiagnostics:67` (`ChangeNotifier`), `RealtimeTransport:100`, `RealtimeAdapter:424`.
- **I** 11 → [J602](01_catalog_k.md#j602) · **I** 12 → [J598](01_catalog_k.md#j598) · **I** 13 → [J517](01_catalog_k.md#j517) · **I+** 14 → [J518](01_catalog_k.md#j518) · **I** 15 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:async`, `dart:convert`, `dart:math`, `dart:typed_data`, `dio`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j609"></a>
### J609 · [`lib/utils/realtime_list_patcher.dart`](../../lib/utils/realtime_list_patcher.dart)

библиотека · 275 строк · 1 объявл. · из main NW

- `class` — `RealtimeListPatcher:14`.
- **I** 1 → [J519](01_catalog_k.md#j519)

<a id="j610"></a>
### J610 · [`lib/utils/realtime_screen_mixin.dart`](../../lib/utils/realtime_screen_mixin.dart)

библиотека · 68 строк · 1 объявл. · из main NW

- `mixin` — `RealtimeScreenMixin:9`.
- **I** 3 → [J519](01_catalog_k.md#j519)
- Вне lib · `dart:async`, `flutter_riverpod`.

<a id="j629"></a>
### J629 · [`lib/utils/ws_connector.dart`](../../lib/utils/ws_connector.dart)

библиотека · 9 строк · 1 объявл. · из main NW

- `function` — `connectWebSocket:5`.
- **I** 2 → [J630](01_catalog_k.md#j630) · **I+** 3 → [J631](01_catalog_k.md#j631)
- Вне lib · `web_socket_channel`.

<a id="j630"></a>
### J630 · [`lib/utils/ws_connector_io.dart`](../../lib/utils/ws_connector_io.dart)

библиотека · 13 строк · 1 объявл. · из main N

- `function` — `connectWebSocket:5`.
- **I** 3 → [J616](01_catalog_k.md#j616)
- Вне lib · `web_socket_channel`.

<a id="j631"></a>
### J631 · [`lib/utils/ws_connector_web.dart`](../../lib/utils/ws_connector_web.dart)

библиотека · 8 строк · 1 объявл. · из main W

- `function` — `connectWebSocket:3`.
- Вне lib · `web_socket_channel`.

<a id="j821"></a>
### J821 · [`lib/widgets/websocket_diagnostics_sheet.dart`](../../lib/widgets/websocket_diagnostics_sheet.dart)

библиотека · 1 837 строк · 24 объявл. · из main NW

- `function` — `showWebSocketDiagnosticsSheet:23`, `describeDisconnectReason:46`, `shortDeviceId:117`, `formatWsDeviceLabel:125`, `formatWsTimestamp:161`, `_replayStatus:178`, `_wsSecondaryTextColor:203`, `_wsReadableStatusColor:208`, `_kpiRow:1292`.
- `class` — `WsReasonInfo:33`, `WebSocketDiagnosticsSheet:224` (`ConsumerStatefulWidget`), `_WebSocketDiagnosticsSheetState:246` (`ConsumerState`), `_ParsedWsDiagnostics:1187`, `_WsUserConnection:1207`, `_WsDevice:1229`, `_WsReasonSummary:1245`, `_WsDisconnectEvent:1261`, `_KpiCard:1303` (`StatelessWidget`), `_SectionTitle:1359` (`StatelessWidget`), `_EmptyBanner:1390` (`StatelessWidget`), `_OnlineUserCard:1437` (`StatelessWidget`).
- `class` — `_ReasonCard:1660` (`StatelessWidget`), `_DisconnectEventCard:1724` (`StatelessWidget`), `_LocalMetricItem:1808` (`StatelessWidget`).
- **I** 8 → [J199](01_catalog_a.md#j199) · **I** 9 → [J271](01_catalog_a.md#j271) · **I** 10 → [J248](01_catalog_k.md#j248) · **I** 11 → [J598](01_catalog_k.md#j598) · **I** 12 → [J278](01_catalog_k.md#j278) · **I** 13 → [J437](01_catalog_k.md#j437) · **I** 14 → [J519](01_catalog_k.md#j519) · **I** 15 → [J521](01_catalog_k.md#j521) · **I** 16 → [J522](01_catalog_k.md#j522) · **I** 17 → [J540](01_catalog_k.md#j540)
- **I** 18 → [J558](01_catalog_k.md#j558) · **I** 19 → [J753](01_catalog_k.md#j753) · **I** 20 → [J818](01_catalog_a.md#j818)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`.

<a id="k07"></a>
## K07 · Уведомления и платформенные push-сервисы

Файлов 6, самостоятельных библиотек 6, частей 0. [Связи области](01_matrix.md#k07).

<a id="j341"></a>
### J341 · [`lib/screens/ios_push_settings_screen.dart`](../../lib/screens/ios_push_settings_screen.dart)

библиотека · 146 строк · 2 объявл. · из main NW

- `class` — `IosPushSettingsPanel:7` (`ConsumerStatefulWidget`), `_IosPushSettingsPanelState:15` (`ConsumerState`).
- **I** 4 → [J248](01_catalog_k.md#j248) · **I** 5 → [J485](01_catalog_k.md#j485)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j485"></a>
### J485 · [`lib/services/mobile_push_service.dart`](../../lib/services/mobile_push_service.dart)

библиотека · 490 строк · 16 объявл. · из main NW

- `var` — `mobilePushServiceProvider:21`, `_settingsChannel:70`, `_options:83`, `_mobileChannel:106`.
- `enum` — `PushRegistrationStatus:51`, `IosNotificationPermission:62`.
- `function` — `iosNotificationPermission:72`, `openIosNotificationSettings:80`, `apnsTokens:94`, `_nativeNotification:108`, `_iosOpens:119`, `acceptsForegroundPush:126`.
- `typedef` — `MobilePushToken:92`, `MobilePushSession:105`.
- `class` — `_AndroidPush:168`, `MobilePushService:292`.
- **I** 11 → [J006](01_catalog_k.md#j006) · **I** 12 → [J046](01_catalog_f.md#j046) · **I** 13 → [J557](01_catalog_k.md#j557) · **I** 14 → [J602](01_catalog_k.md#j602) · **I** 15 → [J437](01_catalog_k.md#j437) · **I** 16 → [J445](01_catalog_k.md#j445) · **I** 17 → [J505](01_catalog_b.md#j505) · **I** 18 → [J550](01_catalog_a.md#j550) · **I** 19 → [J522](01_catalog_k.md#j522)
- Вне lib · `dart:async`, `dart:convert`, `dio`, `firebase_core`, `firebase_messaging`, `flutter`, `flutter_riverpod`.

<a id="j548"></a>
### J548 · [`lib/services/windows_notification_service.dart`](../../lib/services/windows_notification_service.dart)

библиотека · 394 строк · 3 объявл. · из main NW

- `class` — `WindowsBanner:21`, `WindowsNotificationService:48`.
- `var` — `windowsNotificationServiceProvider:28`.
- **I** 10 → [J046](01_catalog_f.md#j046) · **I** 11 → [J557](01_catalog_k.md#j557) · **I** 12 → [J435](01_catalog_k.md#j435) · **I** 13 → [J465](01_catalog_i.md#j465) · **I** 14 → [J485](01_catalog_k.md#j485) · **I** 15 → [J505](01_catalog_b.md#j505) · **I** 16 → [J506](01_catalog_a.md#j506) · **I** 17 → [J549](01_catalog_k.md#j549) · **E** 19 → [J549](01_catalog_k.md#j549)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`, `shared_preferences`, `uuid`.

<a id="j549"></a>
### J549 · [`lib/services/wns_push_service.dart`](../../lib/services/wns_push_service.dart)

библиотека · 116 строк · 3 объявл. · из main NW

- `enum` — `WindowsDelivery:11`.
- `var` — `wnsPushServiceProvider:13`.
- `class` — `WnsPushService:21`.
- **I** 4 → [J602](01_catalog_k.md#j602) · **I** 5 → [J437](01_catalog_k.md#j437) · **I** 6 → [J522](01_catalog_k.md#j522) · **I** 7 → [J445](01_catalog_k.md#j445) · **I** 8 → [J543](01_catalog_a.md#j543) · **I** 9 → [J557](01_catalog_k.md#j557)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j828"></a>
### J828 · [`lib/widgets/windows_notification_banner.dart`](../../lib/widgets/windows_notification_banner.dart)

библиотека · 97 строк · 1 объявл. · из main NW

- `class` — `WindowsNotificationBanner:8` (`ConsumerWidget`).
- **I** 4 → [J548](01_catalog_k.md#j548)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j829"></a>
### J829 · [`lib/widgets/windows_notification_settings_panel.dart`](../../lib/widgets/windows_notification_settings_panel.dart)

библиотека · 183 строк · 3 объявл. · из main NW

- `function` — `_windowsError:8`.
- `class` — `WindowsNotificationSettingsPanel:23` (`ConsumerStatefulWidget`), `_WindowsNotificationSettingsPanelState:31` (`ConsumerState`).
- **I** 5 → [J521](01_catalog_k.md#j521) · **I** 6 → [J548](01_catalog_k.md#j548)
- Вне lib · `flutter`, `flutter_riverpod`, `url_launcher`.

<a id="k08"></a>
## K08 · Файлы, медиа, печать и экспорт

Файлов 26, самостоятельных библиотек 26, частей 0. [Связи области](01_matrix.md#k08).

<a id="j447"></a>
### J447 · [`lib/services/file_export_helper.dart`](../../lib/services/file_export_helper.dart)

библиотека · 110 строк · 1 объявл. · из main NW

- `class` — `FileExportHelper:17`.
- **I** 9 → [J602](01_catalog_k.md#j602) · **I** 10 → [J615](01_catalog_k.md#j615) · **I** 11 → [J622](01_catalog_k.md#j622)
- Вне lib · `dart:typed_data`, `file_picker`, `flutter`, `path_provider`, `share_plus`, `universal_io`.

<a id="j492"></a>
### J492 · [`lib/services/offline_blob_store.dart`](../../lib/services/offline_blob_store.dart)

библиотека · 117 строк · 3 объявл. · из main NW

- `var` — `offlineBlobStoreProvider:6`.
- `class` — `OfflineBlob:10`, `OfflineBlobStore:21`.
- **I** 4 → [J004](01_catalog_k.md#j004)
- Вне lib · `drift`, `flutter_riverpod`.

<a id="j496"></a>
### J496 · [`lib/services/offline_document_files.dart`](../../lib/services/offline_document_files.dart)

библиотека · 180 строк · 1 объявл. · из main NW

- `class` — `OfflineDocumentFiles:13`.
- **I** 3 → [J004](01_catalog_k.md#j004) · **I** 4 → [J227](01_catalog_a.md#j227) · **I** 5 → [J276](01_catalog_k.md#j276) · **I** 6 → [J557](01_catalog_k.md#j557) · **I** 7 → [J493](01_catalog_k.md#j493) · **I** 8 → [J498](01_catalog_k.md#j498) · **I** 9 → [J495](01_catalog_k.md#j495)
- Вне lib · `dio`.

<a id="j497"></a>
### J497 · [`lib/services/offline_file_staging_service.dart`](../../lib/services/offline_file_staging_service.dart)

библиотека · 79 строк · 1 объявл. · из main NW

- `class` — `OfflineFileStagingService:9`.
- **I** 5 → [J492](01_catalog_k.md#j492)
- Вне lib · `dart:typed_data`, `dio`.

<a id="j498"></a>
### J498 · [`lib/services/offline_media_cache.dart`](../../lib/services/offline_media_cache.dart)

библиотека · 69 строк · 2 объявл. · из main NW

- `function` — `applicationPhotoUrl:11`, `cacheUploadedMedia:40`.
- **I** 5 → [J557](01_catalog_k.md#j557) · **I** 6 → [J492](01_catalog_k.md#j492) · **I** 7 → [J493](01_catalog_k.md#j493)
- Вне lib · `dart:typed_data`, `dio`.

<a id="j507"></a>
### J507 · [`lib/services/print_service.dart`](../../lib/services/print_service.dart)

библиотека · 783 строк · 13 объявл. · из main NW

- `enum` — `ReceiptPrintLayout:16`, `ReceiptDisplayStyle:99`, `PrintOutcome:218`.
- `class` — `PrintPreferences:159`, `PrintExecutionResult:236`, `PrintService:298`.
- `typedef` — `PrintingInfoLoader:258`, `PrintersLoader:259`, `DirectPdfPrinter:260`, `LayoutPdfPrinter:266`, `WebPdfPrinter:271`, `PdfFallbackExporter:275`.
- `var` — `printServiceProvider:282`.
- **I** 10 → [J602](01_catalog_k.md#j602) · **I** 11 → [J615](01_catalog_k.md#j615) · **I** 12 → [J625](01_catalog_k.md#j625) · **I** 13 → [J447](01_catalog_k.md#j447)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`, `pdf`, `printing`, `shared_preferences`.

<a id="j586"></a>
### J586 · [`lib/utils/image_cache_budget.dart`](../../lib/utils/image_cache_budget.dart)

библиотека · 25 строк · 1 объявл. · из main NW

- `function` — `configureImageCache:5`.
- Вне lib · `flutter`.

<a id="j595"></a>
### J595 · [`lib/utils/media_permission_helper.dart`](../../lib/utils/media_permission_helper.dart)

библиотека · 73 строк · 3 объявл. · из main NW

- `function` — `handleMediaPickerError:12`, `isMediaPermissionDeniedError:50`, `_isCameraDenied:68`.
- **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J572](01_catalog_k.md#j572)
- Вне lib · `flutter`, `geolocator`.

<a id="j599"></a>
### J599 · [`lib/utils/offline_files.dart`](../../lib/utils/offline_files.dart)

библиотека · 13 строк · 1 объявл. · из main NW

- `function` — `pendingPhotosDirectory:10`.
- **I** 1 → [J006](01_catalog_k.md#j006)
- Вне lib · `path`, `path_provider`, `universal_io`.

<a id="j605"></a>
### J605 · [`lib/utils/private_doc_web_viewer.dart`](../../lib/utils/private_doc_web_viewer.dart)

экспорт · 2 строк · 0 объявл. · из main NW

Нет объявлений верхнего уровня. Файл перенаправляет экспорты.
- **E** 1 → [J606](01_catalog_k.md#j606) · **E+** 2 → [J607](01_catalog_k.md#j607)

<a id="j606"></a>
### J606 · [`lib/utils/private_doc_web_viewer_stub.dart`](../../lib/utils/private_doc_web_viewer_stub.dart)

библиотека · 17 строк · 1 объявл. · из main N

- `class` — `WebPdfBlobPreview:5` (`StatelessWidget`).
- Вне lib · `dart:typed_data`, `flutter`.

<a id="j607"></a>
### J607 · [`lib/utils/private_doc_web_viewer_web.dart`](../../lib/utils/private_doc_web_viewer_web.dart)

библиотека · 68 строк · 2 объявл. · из main W

- `class` — `WebPdfBlobPreview:12` (`StatefulWidget`), `_WebPdfBlobPreviewState:26` (`State`).
- Вне lib · `dart:js_interop`, `dart:typed_data`, `dart:ui_web`, `flutter`, `web`.

<a id="j615"></a>
### J615 · [`lib/utils/safe_filename.dart`](../../lib/utils/safe_filename.dart)

библиотека · 76 строк · 5 объявл. · из main NW

- `var` — `_illegal:13`, `_control:16`, `_reserved:20`.
- `function` — `safeFileName:32`, `fileTimeStamp:72`.

<a id="j621"></a>
### J621 · [`lib/utils/upload_file.dart`](../../lib/utils/upload_file.dart)

библиотека · 58 строк · 1 объявл. · из main NW

- `class` — `UploadFile:10`.
- Вне lib · `dart:typed_data`, `dio`, `file_picker`, `flutter`, `image_picker`.

<a id="j622"></a>
### J622 · [`lib/utils/web_download.dart`](../../lib/utils/web_download.dart)

библиотека · 11 строк · 1 объявл. · из main NW

- `function` — `triggerWebDownload:6`.
- **I** 2 → [J623](01_catalog_k.md#j623) · **I+** 3 → [J624](01_catalog_k.md#j624)
- Вне lib · `dart:typed_data`.

<a id="j623"></a>
### J623 · [`lib/utils/web_download_io.dart`](../../lib/utils/web_download_io.dart)

библиотека · 7 строк · 1 объявл. · из main N

- `function` — `triggerWebDownload:3`.
- Вне lib · `dart:typed_data`.

<a id="j624"></a>
### J624 · [`lib/utils/web_download_web.dart`](../../lib/utils/web_download_web.dart)

библиотека · 30 строк · 1 объявл. · из main W

- `function` — `triggerWebDownload:5`.
- Вне lib · `dart:js_interop`, `dart:typed_data`, `web`.

<a id="j625"></a>
### J625 · [`lib/utils/web_print.dart`](../../lib/utils/web_print.dart)

библиотека · 18 строк · 1 объявл. · из main NW

- `function` — `printPdfOnWeb:14`.
- **I** 3 → [J626](01_catalog_k.md#j626) · **I+** 4 → [J628](01_catalog_k.md#j628) · **I** 5 → [J627](01_catalog_k.md#j627) · **E** 7 → [J627](01_catalog_k.md#j627)
- Вне lib · `dart:typed_data`.

<a id="j626"></a>
### J626 · [`lib/utils/web_print_io.dart`](../../lib/utils/web_print_io.dart)

библиотека · 10 строк · 1 объявл. · из main N

- `function` — `printPdfOnWeb:6`.
- **I** 3 → [J627](01_catalog_k.md#j627)
- Вне lib · `dart:typed_data`.

<a id="j627"></a>
### J627 · [`lib/utils/web_print_outcome.dart`](../../lib/utils/web_print_outcome.dart)

библиотека · 17 строк · 1 объявл. · из main NW

- `enum` — `WebPrintOutcome:2`.

<a id="j628"></a>
### J628 · [`lib/utils/web_print_web.dart`](../../lib/utils/web_print_web.dart)

библиотека · 163 строк · 2 объявл. · из main W

- `var` — `_printFrameId:10`.
- `function` — `printPdfOnWeb:18`.
- **I** 7 → [J622](01_catalog_k.md#j622) · **I** 8 → [J627](01_catalog_k.md#j627)
- Вне lib · `dart:async`, `dart:js_interop`, `dart:typed_data`, `web`.

<a id="j780"></a>
### J780 · [`lib/widgets/offline_photo_image.dart`](../../lib/widgets/offline_photo_image.dart)

библиотека · 118 строк · 3 объявл. · из main NW

- `var` — `_photoBytes:13`.
- `function` — `_imageData:44`.
- `class` — `OfflinePhotoImage:52` (`ConsumerWidget`).
- **I** 7 → [J437](01_catalog_k.md#j437) · **I** 8 → [J492](01_catalog_k.md#j492) · **I** 9 → [J498](01_catalog_k.md#j498) · **I** 10 → [J598](01_catalog_k.md#j598) · **I** 11 → [J787](01_catalog_k.md#j787)
- Вне lib · `dart:typed_data`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j787"></a>
### J787 · [`lib/widgets/pending_photo_image.dart`](../../lib/widgets/pending_photo_image.dart)

библиотека · 28 строк · 2 объявл. · из main NW

- `var` — `_pendingPhoto:6`.
- `class` — `PendingPhotoImage:11` (`ConsumerWidget`).
- **I** 4 → [J492](01_catalog_k.md#j492)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j789"></a>
### J789 · [`lib/widgets/print_preview_pane.dart`](../../lib/widgets/print_preview_pane.dart)

библиотека · 220 строк · 3 объявл. · из main NW

- `class` — `PrintPreviewPane:9` (`StatefulWidget`), `_PrintPreviewPaneState:31` (`State`), `DashedCutLine:196` (`StatelessWidget`).
- **I** 3 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`.

<a id="j790"></a>
### J790 · [`lib/widgets/printer_selector_bar.dart`](../../lib/widgets/printer_selector_bar.dart)

библиотека · 147 строк · 2 объявл. · из main NW

- `class` — `PrinterSelectorBar:13` (`ConsumerStatefulWidget`), `_PrinterSelectorBarState:27` (`ConsumerState`).
- **I** 5 → [J507](01_catalog_k.md#j507) · **I** 6 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`, `flutter_riverpod`, `printing`.

<a id="j791"></a>
### J791 · [`lib/widgets/private_document_viewer.dart`](../../lib/widgets/private_document_viewer.dart)

библиотека · 509 строк · 2 объявл. · из main NW

- `class` — `PrivateDocumentViewerScreen:19` (`StatefulWidget`), `_PrivateDocumentViewerScreenState:38` (`State`).
- **I** 9 → [J447](01_catalog_k.md#j447) · **I** 10 → [J558](01_catalog_k.md#j558) · **I** 11 → [J605](01_catalog_k.md#j605) · **I** 12 → [J625](01_catalog_k.md#j625) · **I** 13 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:typed_data`, `flutter`, `pdf`, `printing`.

<a id="k09"></a>
## K09 · Платформа, диагностика и форматирование

Файлов 10, самостоятельных библиотек 10, частей 0. [Связи области](01_matrix.md#k09).

<a id="j445"></a>
### J445 · [`lib/services/device_id_service.dart`](../../lib/services/device_id_service.dart)

библиотека · 285 строк · 3 объявл. · из main NW

- `var` — `deviceIdServiceProvider:9`.
- `class` — `DeviceInfoData:22`, `DeviceIdService:54`.
- **I** 6 → [J602](01_catalog_k.md#j602) · **I** 7 → [J536](01_catalog_a.md#j536)
- Вне lib · `device_info_plus`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j557"></a>
### J557 · [`lib/utils/app_logger.dart`](../../lib/utils/app_logger.dart)

библиотека · 18 строк · 1 объявл. · из main NW

- `function` — `logDebug:14`.
- Вне lib · `flutter`.

<a id="j568"></a>
### J568 · [`lib/utils/cp1251.dart`](../../lib/utils/cp1251.dart)

библиотека · 75 строк · 3 объявл. · из main NW

- `var` — `_extra:25`, `_replacement:57`.
- `function` — `cp1251Encode:60`.
- Вне lib · `dart:typed_data`.

<a id="j569"></a>
### J569 · [`lib/utils/delivery_retry.dart`](../../lib/utils/delivery_retry.dart)

библиотека · 68 строк · 7 объявл. · из main NW

- `var` — `automaticReplayWindow:7`, `expiredReplayMessage:8`.
- `function` — `alreadyCommitted:12`, `retryAfter:20`, `retryPause:30`, `serverStillReachable:35`.
- `class` — `DeliveryWakeup:48`.
- Вне lib · `dart:async`, `dart:math`, `dio`.

<a id="j597"></a>
### J597 · [`lib/utils/money_format.dart`](../../lib/utils/money_format.dart)

библиотека · 210 строк · 17 объявл. · из main NW

- `var` — `monthsRu:3`, `monthsRuGen:19`, `shortMonthsRu:55`.
- `function` — `formatPeriodGenitiveRu:36`, `formatMoneyNumber:73`, `formatRub:95`, `formatMoneyNumberForUi:105`, `formatRubForUi:115`, `formatLegacyCompactNum:123`, `formatLegacyCompactRub:131`, `_groupThousands:133`, `parseMoneyInput:150`, `formatPeriodRu:164`, `formatShortPeriodRu:172`, `formatDateRu:180`.
- `function` — `formatDateTimeRu:190`, `pluralRu:203`.

<a id="j602"></a>
### J602 · [`lib/utils/platform_info.dart`](../../lib/utils/platform_info.dart)

библиотека · 43 строк · 1 объявл. · из main NW

- `class` — `AppPlatform:6`.
- **I** 2 → [J603](01_catalog_k.md#j603) · **I+** 3 → [J604](01_catalog_k.md#j604)
- Вне lib · `flutter`.

<a id="j603"></a>
### J603 · [`lib/utils/platform_info_io.dart`](../../lib/utils/platform_info_io.dart)

библиотека · 245 строк · 37 объявл. · из main N

- `get` — `pathSeparator:9`, `localHostname:10`, `operatingSystem:11`, `operatingSystemVersion:12`.
- `function` — `environment:13`, `directoryExistsSync:15`, `fileExistsSync:23`, `fileExists:31`, `fileLength:39`, `deleteFileIfExists:47`, `normalizeWindowsPath:60`, `windowsRevealExplorerArgs:76`, `_revealFileWin32Sync:126`, `revealFileInExplorer:190`, `openFolderNative:215`, `initGlobalHttpOverrides:233`.
- `function` — `initMacOsWindow:237`.
- `var` — `_coInitApartmentThreaded:93`, `_coInitDisableOle1Dde:94`, `_sOk:95`, `_sFalse:96`, `_rpcEChangedMode:97`.
- `typedef` — `_CoInitNative:99`, `_CoInitDart:100`, `_CoUninitNative:101`, `_CoUninitDart:102`, `_CoTaskMemAllocNative:103`, `_CoTaskMemAllocDart:104`, `_CoTaskMemFreeNative:105`, `_CoTaskMemFreeDart:106`, `_IlCreateFromPathWNative:107`, `_IlCreateFromPathWDart:108`, `_ShOpenFolderAndSelectItemsNative:109`, `_ShOpenFolderAndSelectItemsDart:115`.
- `typedef` — `_IlFreeNative:121`, `_IlFreeDart:122`.
- `enum` — `_Win32RevealResult:124`.
- **I** 7 → [J616](01_catalog_k.md#j616)
- Вне lib · `dart:ffi`, `dart:isolate`, `flutter`, `path`, `universal_io`, `window_manager`.

<a id="j604"></a>
### J604 · [`lib/utils/platform_info_web.dart`](../../lib/utils/platform_info_web.dart)

библиотека · 15 строк · 14 объявл. · из main W

- `get` — `pathSeparator:1`, `localHostname:2`, `operatingSystem:3`, `operatingSystemVersion:4`.
- `function` — `environment:5`, `directoryExistsSync:7`, `fileExistsSync:8`, `fileExists:9`, `fileLength:10`, `deleteFileIfExists:11`, `revealFileInExplorer:12`, `openFolderNative:13`, `initGlobalHttpOverrides:14`, `initMacOsWindow:15`.

<a id="j614"></a>
### J614 · [`lib/utils/ru_phone_formatter.dart`](../../lib/utils/ru_phone_formatter.dart)

библиотека · 258 строк · 5 объявл. · из main NW

- `function` — `normalizeRuPhoneForApi:7`, `formatRuPhoneDisplay:26`, `validateRuPhoneOptional:55`, `_formatNationalDigits:66`.
- `class` — `RuPhoneInputFormatter:84`.
- Вне lib · `flutter`.

<a id="j619"></a>
### J619 · [`lib/utils/time_formatter.dart`](../../lib/utils/time_formatter.dart)

библиотека · 125 строк · 1 объявл. · из main NW

- `class` — `TimeFormatter:6`.

<a id="k10"></a>
## K10 · Обновления и установщики

Файлов 10, самостоятельных библиотек 10, частей 0. [Связи области](01_matrix.md#k10).

<a id="j241"></a>
### J241 · [`lib/providers/app_update_provider.dart`](../../lib/providers/app_update_provider.dart)

библиотека · 76 строк · 4 объявл. · из main NW

- `var` — `_version:13`, `installerSupportedProvider:15`, `webVersionProvider:22`, `appUpdateVersionProvider:44`.
- **I** 3 → [J471](01_catalog_k.md#j471) · **I** 4 → [J474](01_catalog_k.md#j474) · **I** 5 → [J488](01_catalog_k.md#j488) · **I+** 6 → [J487](01_catalog_k.md#j487) · **I** 8 → [J556](01_catalog_a.md#j556) · **I** 9 → [J602](01_catalog_k.md#j602) · **E** 11 → [J471](01_catalog_k.md#j471)
- Вне lib · `flutter_riverpod`.

<a id="j471"></a>
### J471 · [`lib/services/installer_downloads.dart`](../../lib/services/installer_downloads.dart)

библиотека · 256 строк · 16 объявл. · из main NW

- `var` — `androidSignatureVersion:10`, `_version:11`, `windowsStoreIdProvider:133`, `installerMetadataClientProvider:202`, `installerDownloadsProvider:243`.
- `function` — `isNewerVersion:13`, `needsAndroidSignatureChange:28`, `scheduleVersionCheck:219`.
- `get` — `_downloads:33`.
- `typedef` — `InstallerArtifact:40`, `InstallerProgress:44`.
- `enum` — `InstallerStep:42`.
- `class` — `InstallerDownloads:46`, `InstallerDownload:112`, `WindowsInstallers:137`.
- `extension` — `InstallerDownloadState:153`.
- **I** 8 → [J473](01_catalog_k.md#j473) · **I+** 8 → [J472](01_catalog_k.md#j472)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j472"></a>
### J472 · [`lib/services/installer_http_io.dart`](../../lib/services/installer_http_io.dart)

библиотека · 16 строк · 3 объявл. · из main N

- `class` — `_SystemHttp:7`.
- `function` — `createInstallerHttpClient:9`, `configureInstallerTls:12`.
- Вне lib · `dio`, `universal_io`.

<a id="j473"></a>
### J473 · [`lib/services/installer_http_web.dart`](../../lib/services/installer_http_web.dart)

библиотека · 4 строк · 1 объявл. · из main W

- `function` — `configureInstallerTls:4`.
- Вне lib · `dio`.

<a id="j474"></a>
### J474 · [`lib/services/ios_updates.dart`](../../lib/services/ios_updates.dart)

библиотека · 149 строк · 9 объявл. · из main NW

- `var` — `_bridge:9`, `_token:10`, `_number:11`, `iosUpdateChannelProvider:135`, `iosReleaseProvider:140`, `iosOpenUpdateProvider:147`.
- `class` — `IosBuild:13`, `IosRelease:59`, `IosUpdateChannel:81`.
- **I** 6 → [J602](01_catalog_k.md#j602) · **I** 7 → [J471](01_catalog_k.md#j471)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`, `url_launcher`.

<a id="j487"></a>
### J487 · [`lib/services/native_installer_io.dart`](../../lib/services/native_installer_io.dart)

библиотека · 209 строк · 6 объявл. · из main N

- `var` — `_channel:11`.
- `function` — `canInstall:13`, `_launch:22`, `installUpdate:45`, `_checkCancel:74`, `downloadVerifiedInstaller:80`.
- **I** 8 → [J471](01_catalog_k.md#j471) · **I** 9 → [J472](01_catalog_k.md#j472)
- Вне lib · `crypto`, `dio`, `flutter`, `path`, `path_provider`, `universal_io`.

<a id="j488"></a>
### J488 · [`lib/services/native_installer_stub.dart`](../../lib/services/native_installer_stub.dart)

библиотека · 11 строк · 2 объявл. · из main W

- `function` — `canInstall:5`, `installUpdate:7`.
- **I** 3 → [J471](01_catalog_k.md#j471)
- Вне lib · `dio`.

<a id="j754"></a>
### J754 · [`lib/widgets/ios_update_panel.dart`](../../lib/widgets/ios_update_panel.dart)

библиотека · 164 строк · 2 объявл. · из main NW

- `class` — `IosUpdatePanel:6` (`ConsumerStatefulWidget`), `_IosUpdatePanelState:15` (`ConsumerState`).
- **I** 4 → [J474](01_catalog_k.md#j474)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j778"></a>
### J778 · [`lib/widgets/native_update_panel.dart`](../../lib/widgets/native_update_panel.dart)

библиотека · 281 строк · 6 объявл. · из main NW

- `var` — `installActionProvider:19`, `_androidTransition:21`.
- `function` — `downloadAndroidApk:32`.
- `class` — `NativeUpdatePanel:70` (`ConsumerWidget`), `_InstallDialog:181` (`ConsumerStatefulWidget`), `_InstallDialogState:189` (`ConsumerState`).
- **I** 6 → [J241](01_catalog_k.md#j241) · **I** 7 → [J471](01_catalog_k.md#j471) · **I** 8 → [J474](01_catalog_k.md#j474) · **I** 9 → [J488](01_catalog_k.md#j488) · **I+** 10 → [J487](01_catalog_k.md#j487) · **I** 12 → [J556](01_catalog_a.md#j556) · **I** 13 → [J602](01_catalog_k.md#j602) · **I** 14 → [J754](01_catalog_k.md#j754) · **E** 16 → [J241](01_catalog_k.md#j241)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j820"></a>
### J820 · [`lib/widgets/web_update_panel.dart`](../../lib/widgets/web_update_panel.dart)

библиотека · 94 строк · 2 объявл. · из main NW

- `var` — `openWebUpdateProvider:10`.
- `class` — `WebUpdatePanel:14` (`ConsumerWidget`).
- **I** 5 → [J241](01_catalog_k.md#j241) · **I** 6 → [J556](01_catalog_a.md#j556)
- Вне lib · `flutter`, `flutter_riverpod`, `url_launcher`.
