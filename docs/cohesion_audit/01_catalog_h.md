# 01 · Дома, карты и инфраструктура · H

[К инвентаризации](01_inventory_and_map.md) · [Реестр файлов](01_files.md) · [Матрица](01_matrix.md) · [Прямые импорты](01_boundary_imports.md)

Здесь собраны все файлы соответствующих функциональных областей из разных каталогов. В каждой записи указан полный путь. Идентификаторы J постоянны для этого снимка. Номер после имени обозначает строку объявления. Для класса в скобках приведён выбранный базовый тип из разрешённой иерархии Flutter, Riverpod или Drift, если он найден.

Связи указаны по строкам директив. I — import, E — export, P — part, знак + указывает на условную альтернативу. Обратная принадлежность part of указана у части. Внешние библиотеки сгруппированы по пакету. Служебные методы и поля классов в перечень верхнеуровневых объявлений не входят.

[H01 Карта, метки и тайлы](#h01) · [H02 Адресная книга, дома, подъезды и карточка объекта](#h02) · [H03 Работы, планы и фиксация по дому](#h03) · [H04 Справочник управляющих компаний](#h04) · [H05 Реестр УК, мониторинг и размещение ГИС](#h05) · [H06 Котельные, телеметрия и цифровой двойник](#h06) · [H07 Тепловые сети и редактор схем](#h07) · [H08 Оборудование, компоненты и дефекты](#h08)

<a id="h01"></a>
## H01 · Карта, метки и тайлы

Файлов 14, самостоятельных библиотек 12, частей 2. [Связи области](01_matrix.md#h01).

<a id="j245"></a>
### J245 · [`lib/providers/cached_tile_provider.dart`](../../lib/providers/cached_tile_provider.dart)

библиотека · 239 строк · 3 объявл. · из main NW

- `class` — `OfflineTileProvider:14`, `_RetryTile:52`, `CachedTileProviderManager:114`.
- **I** 10 → [J557](01_catalog_k.md#j557)
- Вне lib · `dio`, `dio_cache_interceptor`, `flutter`, `flutter_map`, `flutter_map_cache`, `http_cache_hive_store`, `path_provider`, `universal_io`.

<a id="j259"></a>
### J259 · [`lib/providers/map_providers.dart`](../../lib/providers/map_providers.dart)

библиотека · 940 строк · 20 объявл. · из main NW

- `class` — `MapDataState:28`, `MapFilterState:132`, `MapData:159` (`AnyNotifier`), `MapSearchQuery:483` (`AnyNotifier`), `MapFilter:535` (`AnyNotifier`), `MapIncidentHighlights:796`.
- `var` — `_sentinel:156`, `mapAddressSearchProvider:515`, `mapHouseScoresProvider:518`, `localMapHouseKindCountsProvider:548`, `matchingHouseCountsProvider:563`, `housePhotosProvider:723`, `boilerPhotosProvider:729`.
- `function` — `filteredMapData:580`, `mapSections:707`, `maxIncidentColorStatus:735`, `isThermalOrSupplyIncident:742`, `isBoilerOnlyIncident:757`, `computeIncidentColorStatus:769`, `computeMapIncidentHighlights:821`.
- **I** 1 → [J173](01_catalog_h.md#j173) · **I** 6 → [J006](01_catalog_k.md#j006) · **I** 7 → [J203](01_catalog_h.md#j203) · **I** 8 → [J211](01_catalog_h.md#j211) · **I** 9 → [J219](01_catalog_h.md#j219) · **I** 10 → [J218](01_catalog_h.md#j218) · **I** 11 → [J215](01_catalog_i.md#j215) · **I** 12 → [J227](01_catalog_a.md#j227) · **I** 13 → [J278](01_catalog_k.md#j278) · **I** 14 → [J438](01_catalog_h.md#j438)
- **I** 15 → [J456](01_catalog_h.md#j456) · **I** 16 → [J482](01_catalog_h.md#j482) · **I** 17 → [J468](01_catalog_i.md#j468) · **I** 18 → [J506](01_catalog_a.md#j506) · **I** 19 → [J543](01_catalog_a.md#j543) · **I** 20 → [J570](01_catalog_h.md#j570) · **I** 21 → [J557](01_catalog_k.md#j557) · **I** 22 → [J620](01_catalog_k.md#j620) · **I** 23 → [J248](01_catalog_k.md#j248) · **I** 24 → [J249](01_catalog_h.md#j249)
- **P** 26 → [J260](01_catalog_h.md#j260)
- Вне lib · `dart:async`, `dio`, `flutter_riverpod`, `riverpod_annotation`.

<a id="j260"></a>
### J260 · [`lib/providers/map_providers.g.dart`](../../lib/providers/map_providers.g.dart)

часть · [J259](01_catalog_h.md#j259) · генерация · 247 строк · 18 объявл. · из main NW

- `var` — `mapDataProvider:13`, `mapSearchQueryProvider:64`, `mapFilterProvider:116`, `filteredMapDataProvider:168`, `mapSectionsProvider:209`.
- `class` — `MapDataProvider:15`, `_$MapData:45` (`AnyNotifier`), `MapSearchQueryProvider:66`, `_$MapSearchQuery:97` (`AnyNotifier`), `MapFilterProvider:118`, `_$MapFilter:149` (`AnyNotifier`), `FilteredMapDataProvider:170`, `MapSectionsProvider:211`.
- `function` — `_$mapDataHash:43`, `_$mapSearchQueryHash:95`, `_$mapFilterHash:147`, `_$filteredMapDataHash:206`, `_$mapSectionsHash:247`.
- `part of` на строке 3 → [J259](01_catalog_h.md#j259).

<a id="j261"></a>
### J261 · [`lib/providers/map_tile_provider.dart`](../../lib/providers/map_tile_provider.dart)

библиотека · 242 строк · 14 объявл. · из main NW

- `enum` — `MapTileSource:13`, `_ResolvedTile:22`.
- `class` — `MapTileConfig:35`, `MapTileDisplayInfo:53`, `MapTileSourceNotifier:150` (`AnyNotifier`), `PersistedBoolMapNotifier:196` (`AnyNotifier`).
- `var` — `mapTileDisplayOptions:65`, `_mapTileStorageKey:147`, `mapShowPipesProvider:228`, `mapShowUsersOnMapProvider:233`, `mapUnreadShakeEnabledProvider:238`.
- `function` — `_configFor:77`, `resolveMapTileConfig:126`, `resolvedMapTileSource:186`.
- **I** 3 → [J536](01_catalog_a.md#j536) · **I** 4 → [J269](01_catalog_k.md#j269) · **P** 6 → [J262](01_catalog_h.md#j262)
- Вне lib · `flutter_riverpod`, `riverpod_annotation`.

<a id="j262"></a>
### J262 · [`lib/providers/map_tile_provider.g.dart`](../../lib/providers/map_tile_provider.g.dart)

часть · [J261](01_catalog_h.md#j261) · генерация · 105 строк · 7 объявл. · из main NW

- `var` — `mapTileSourceProvider:13`, `resolvedMapTileSourceProvider:66`.
- `class` — `MapTileSourceNotifierProvider:15`, `_$MapTileSourceNotifier:47` (`AnyNotifier`), `ResolvedMapTileSourceProvider:68`.
- `function` — `_$mapTileSourceNotifierHash:44`, `_$resolvedMapTileSourceHash:104`.
- `part of` на строке 3 → [J261](01_catalog_h.md#j261).

<a id="j349"></a>
### J349 · [`lib/screens/map_screen.dart`](../../lib/screens/map_screen.dart)

библиотека · 8 798 строк · 7 объявл. · из main NW

- `class` — `MapScreen:102` (`ConsumerStatefulWidget`), `MapScreenState:111` (`ConsumerState`), `_UnreadShakeWrapper:8520` (`StatefulWidget`), `_UnreadShakeWrapperState:8529` (`State`), `_MyLocationDot:8584` (`StatefulWidget`), `_MyLocationDotState:8593` (`State`), `_CollapsedSheetPill:8662` (`StatelessWidget`).
- **I** 5 → [J467](01_catalog_i.md#j467) · **I** 14 → [J020](01_catalog_f.md#j020) · **I** 15 → [J022](01_catalog_f.md#j022) · **I** 16 → [J069](01_catalog_f.md#j069) · **I** 17 → [J073](01_catalog_f.md#j073) · **I** 18 → [J245](01_catalog_h.md#j245) · **I** 19 → [J241](01_catalog_k.md#j241) · **I** 20 → [J337](01_catalog_i.md#j337) · **I** 21 → [J301](01_catalog_h.md#j301) · **I** 22 → [J338](01_catalog_i.md#j338)
- **I** 23 → [J339](01_catalog_i.md#j339) · **I** 24 → [J288](01_catalog_a.md#j288) · **I** 25 → [J363](01_catalog_a.md#j363) · **I** 26 → [J414](01_catalog_a.md#j414) · **I** 27 → [J316](01_catalog_p.md#j316) · **I** 28 → [J340](01_catalog_i.md#j340) · **I** 29 → [J403](01_catalog_d.md#j403) · **I+** 29 → [J419](01_catalog_k.md#j419) · **I** 30 → [J317](01_catalog_d.md#j317) · **I** 31 → [J265](01_catalog_k.md#j265)
- **I** 32 → [J244](01_catalog_h.md#j244) · **I** 33 → [J249](01_catalog_h.md#j249) · **I** 34 → [J259](01_catalog_h.md#j259) · **I** 35 → [J611](01_catalog_h.md#j611) · **I+** 36 → [J612](01_catalog_h.md#j612) · **I** 37 → [J264](01_catalog_h.md#j264) · **I** 38 → [J255](01_catalog_i.md#j255) · **I** 39 → [J203](01_catalog_h.md#j203) · **I** 40 → [J211](01_catalog_h.md#j211) · **I** 41 → [J219](01_catalog_h.md#j219)
- **I** 42 → [J218](01_catalog_h.md#j218) · **I** 43 → [J764](01_catalog_h.md#j764) · **I** 44 → [J767](01_catalog_h.md#j767) · **I** 45 → [J783](01_catalog_h.md#j783) · **I** 46 → [J634](01_catalog_h.md#j634) · **I** 47 → [J635](01_catalog_h.md#j635) · **I** 48 → [J716](01_catalog_h.md#j716) · **I** 49 → [J718](01_catalog_h.md#j718) · **I** 50 → [J215](01_catalog_i.md#j215) · **I** 51 → [J227](01_catalog_a.md#j227)
- **I** 52 → [J482](01_catalog_h.md#j482) · **I** 53 → [J506](01_catalog_a.md#j506) · **I** 54 → [J543](01_catalog_a.md#j543) · **I** 55 → [J172](01_catalog_h.md#j172) · **I** 56 → [J173](01_catalog_h.md#j173) · **I** 57 → [J185](01_catalog_h.md#j185) · **I** 58 → [J272](01_catalog_a.md#j272) · **I** 59 → [J830](01_catalog_a.md#j830) · **I** 60 → [J558](01_catalog_k.md#j558) · **I** 61 → [J561](01_catalog_h.md#j561)
- **I** 62 → [J566](01_catalog_h.md#j566) · **I** 63 → [J567](01_catalog_k.md#j567) · **I** 64 → [J583](01_catalog_h.md#j583) · **I** 65 → [J584](01_catalog_h.md#j584) · **I** 66 → [J590](01_catalog_i.md#j590) · **I** 67 → [J588](01_catalog_i.md#j588) · **I** 68 → [J696](01_catalog_h.md#j696) · **I** 69 → [J697](01_catalog_h.md#j697) · **I** 70 → [J698](01_catalog_h.md#j698) · **I** 71 → [J699](01_catalog_h.md#j699)
- **I** 72 → [J700](01_catalog_h.md#j700) · **I** 73 → [J701](01_catalog_h.md#j701) · **I** 74 → [J702](01_catalog_h.md#j702) · **I** 75 → [J703](01_catalog_h.md#j703) · **I** 76 → [J704](01_catalog_h.md#j704) · **I** 77 → [J261](01_catalog_h.md#j261) · **I** 78 → [J441](01_catalog_i.md#j441) · **I** 79 → [J753](01_catalog_k.md#j753) · **I** 80 → [J766](01_catalog_h.md#j766) · **I** 81 → [J647](01_catalog_h.md#j647)
- **I** 82 → [J648](01_catalog_h.md#j648) · **I** 83 → [J649](01_catalog_h.md#j649) · **I** 84 → [J665](01_catalog_h.md#j665) · **I** 85 → [J714](01_catalog_h.md#j714) · **I** 86 → [J713](01_catalog_h.md#j713) · **I** 87 → [J706](01_catalog_h.md#j706) · **I** 89 → [J438](01_catalog_h.md#j438) · **I** 90 → [J446](01_catalog_h.md#j446) · **I** 91 → [J257](01_catalog_i.md#j257) · **I** 92 → [J271](01_catalog_a.md#j271)
- **I** 93 → [J278](01_catalog_k.md#j278) · **I** 94 → [J248](01_catalog_k.md#j248) · **I** 95 → [J600](01_catalog_k.md#j600) · **I** 96 → [J817](01_catalog_k.md#j817) · **I** 97 → [J779](01_catalog_k.md#j779) · **I** 98 → [J763](01_catalog_h.md#j763) · **I** 99 → [J302](01_catalog_h.md#j302) · **I** 100 → [J321](01_catalog_h.md#j321)
- Вне lib · `dart:async`, `dart:convert`, `dart:math`, `dio`, `flutter`, `flutter_map`, `flutter_riverpod`, `flutter_slidable`, `geolocator`, `latlong2`, `url_launcher`.

<a id="j501"></a>
### J501 · [`lib/services/offline_tile_warmer.dart`](../../lib/services/offline_tile_warmer.dart)

библиотека · 295 строк · 4 объявл. · из main NW

- `var` — `offlineTileWarmerProvider:17`.
- `class` — `TileWarmProgress:34`, `TileXYZ:44`, `OfflineTileWarmer:64`.
- **I** 9 → [J004](01_catalog_k.md#j004) · **I** 10 → [J218](01_catalog_h.md#j218) · **I** 11 → [J245](01_catalog_h.md#j245) · **I** 12 → [J248](01_catalog_k.md#j248) · **I** 13 → [J261](01_catalog_h.md#j261) · **I** 14 → [J557](01_catalog_k.md#j557) · **I** 15 → [J435](01_catalog_k.md#j435)
- Вне lib · `connectivity_plus`, `crypto`, `dart:async`, `dart:convert`, `dart:math`, `flutter`, `flutter_riverpod`, `shared_preferences`.

<a id="j611"></a>
### J611 · [`lib/utils/reload_map_stub.dart`](../../lib/utils/reload_map_stub.dart)

библиотека · 2 строк · 1 объявл. · из main N

- `function` — `reloadMapTab:2`.

<a id="j612"></a>
### J612 · [`lib/utils/reload_map_web.dart`](../../lib/utils/reload_map_web.dart)

библиотека · 5 строк · 1 объявл. · из main W

- `function` — `reloadMapTab:5`.
- Вне lib · `web`.

<a id="j763"></a>
### J763 · [`lib/widgets/map_floating_menu.dart`](../../lib/widgets/map_floating_menu.dart)

библиотека · 521 строк · 3 объявл. · из main NW

- `class` — `MapMenuEntry:15`, `MapFloatingMenu:43` (`StatefulWidget`), `_MapFloatingMenuState:61` (`State`).
- **I** 7 → [J558](01_catalog_k.md#j558) · **I** 8 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:math`, `dart:ui`, `flutter`.

<a id="j764"></a>
### J764 · [`lib/widgets/map_house_rows.dart`](../../lib/widgets/map_house_rows.dart)

библиотека · 268 строк · 6 объявл. · из main NW

- `var` — `mapHasGisPairsProvider:13`.
- `typedef` — `MapHouseCardBuilder:25`, `_Pair:27`.
- `class` — `MapHouseRows:36`, `_HousePair:158` (`ConsumerStatefulWidget`), `_HousePairState:173` (`ConsumerState`).
- **I** 4 → [J173](01_catalog_h.md#j173) · **I** 5 → [J169](01_catalog_h.md#j169) · **I** 6 → [J219](01_catalog_h.md#j219) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J506](01_catalog_a.md#j506)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j765"></a>
### J765 · [`lib/widgets/map_markers.dart`](../../lib/widgets/map_markers.dart)

библиотека · 122 строк · 2 объявл. · из main —

- `class` — `BoilerHouseMarkerWidget:4` (`StatelessWidget`), `LocationMarkerWidget:78` (`StatelessWidget`).
- **I** 2 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`.

<a id="j766"></a>
### J766 · [`lib/widgets/map_trackpad_zoom_wrapper.dart`](../../lib/widgets/map_trackpad_zoom_wrapper.dart)

библиотека · 95 строк · 1 объявл. · из main NW

- `class` — `MapTrackpadZoomWrapper:17` (`StatelessWidget`).
- Вне lib · `dart:math`, `flutter`, `flutter_map`.

<a id="j767"></a>
### J767 · [`lib/widgets/merged_map_house.dart`](../../lib/widgets/merged_map_house.dart)

библиотека · 164 строк · 6 объявл. · из main NW

- `var` — `mergedPrimaryProvider:16`.
- `class` — `MergedPrimaryRow:30` (`ConsumerWidget`).
- `function` — `combinedIncidents:61`, `originalMapHouse:73`, `_atPoint:88`, `mergedMapMarkers:110`.
- **I** 5 → [J173](01_catalog_h.md#j173) · **I** 6 → [J174](01_catalog_h.md#j174) · **I** 7 → [J215](01_catalog_i.md#j215) · **I** 8 → [J218](01_catalog_h.md#j218) · **I** 9 → [J219](01_catalog_h.md#j219) · **I** 10 → [J259](01_catalog_h.md#j259) · **I** 11 → [J482](01_catalog_h.md#j482) · **I** 12 → [J583](01_catalog_h.md#j583)
- Вне lib · `flutter`, `flutter_riverpod`, `latlong2`.

<a id="h02"></a>
## H02 · Адресная книга, дома, подъезды и карточка объекта

Файлов 34, самостоятельных библиотек 33, частей 1. [Связи области](01_matrix.md#h02).

<a id="j218"></a>
### J218 · [`lib/models/location_directory.dart`](../../lib/models/location_directory.dart)

библиотека · 25 строк · 4 объявл. · из main NW

- `var` — `gisPlaceholderLatitude:3`, `gisPlaceholderLongitude:4`.
- `function` — `hasHouseCoordinates:6`.
- `class` — `LocationDirectory:11`.

<a id="j219"></a>
### J219 · [`lib/models/location_models.dart`](../../lib/models/location_models.dart)

библиотека · 722 строк · 15 объявл. · из main NW

- `var` — `noBoilerBalanceReason:7`, `kHouseBuildingKindKey:700`.
- `function` — `houseBalance:11`, `resolveHouseBuildingKind:702`, `houseRegistryLabel:706`, `houseRegistryText:709`, `resolveHouseDefaultHeightM:716`.
- `class` — `SavedLocationResponse:30`, `SavedLocationCreate:156`, `SavedLocationUpdate:253`, `AccountResponse:366`, `AccountCreate:494`, `AccountUpdate:554`.
- `enum` — `HouseDirectorySort:662`, `HouseBuildingKind:676`.
- **I** 2 → [J555](01_catalog_k.md#j555) · **I** 3 → [J215](01_catalog_i.md#j215) · **P** 5 → [J220](01_catalog_h.md#j220)
- Вне lib · `json_annotation`.

<a id="j220"></a>
### J220 · [`lib/models/location_models.g.dart`](../../lib/models/location_models.g.dart)

часть · [J219](01_catalog_h.md#j219) · генерация · 561 строк · 12 объявл. · из main NW

- `function` — `_$SavedLocationResponseFromJson:9`, `_$SavedLocationResponseToJson:69`, `_$SavedLocationCreateFromJson:125`, `_$SavedLocationCreateToJson:170`, `_$SavedLocationUpdateFromJson:215`, `_$SavedLocationUpdateToJson:260`, `_$AccountResponseFromJson:305`, `_$AccountResponseToJson:363`, `_$AccountCreateFromJson:420`, `_$AccountCreateToJson:444`, `_$AccountUpdateFromJson:468`, `_$AccountUpdateToJson:516`.
- `part of` на строке 3 → [J219](01_catalog_h.md#j219).

<a id="j249"></a>
### J249 · [`lib/providers/house_directory_providers.dart`](../../lib/providers/house_directory_providers.dart)

библиотека · 55 строк · 4 объявл. · из main NW

- `var` — `canFetchHousesProvider:12`, `houseKindCountsProvider:40`.
- `function` — `watchHouseDirectoryChanges:21`.
- `typedef` — `_Scope:36`.
- **I** 3 → [J219](01_catalog_h.md#j219) · **I** 4 → [J227](01_catalog_a.md#j227) · **I** 5 → [J482](01_catalog_h.md#j482) · **I** 6 → [J506](01_catalog_a.md#j506) · **I** 7 → [J519](01_catalog_k.md#j519) · **I** 8 → [J248](01_catalog_k.md#j248)
- Вне lib · `flutter_riverpod`.

<a id="j291"></a>
### J291 · [`lib/screens/address_book_screen.dart`](../../lib/screens/address_book_screen.dart)

библиотека · 1 273 строк · 3 объявл. · из main NW

- `var` — `_searchCount:31`.
- `class` — `AddressBookScreen:45` (`ConsumerStatefulWidget`), `_AddressBookScreenState:52` (`ConsumerState`).
- **I** 1 → [J173](01_catalog_h.md#j173) · **I** 7 → [J219](01_catalog_h.md#j219) · **I** 8 → [J227](01_catalog_a.md#j227) · **I** 9 → [J437](01_catalog_k.md#j437) · **I** 10 → [J482](01_catalog_h.md#j482) · **I** 11 → [J506](01_catalog_a.md#j506) · **I** 12 → [J519](01_catalog_k.md#j519) · **I** 13 → [J543](01_catalog_a.md#j543) · **I** 14 → [J577](01_catalog_d.md#j577) · **I** 15 → [J666](01_catalog_b.md#j666)
- **I** 16 → [J558](01_catalog_k.md#j558) · **I** 17 → [J609](01_catalog_k.md#j609) · **I** 18 → [J610](01_catalog_k.md#j610) · **I** 19 → [J714](01_catalog_h.md#j714) · **I** 20 → [J249](01_catalog_h.md#j249) · **I** 21 → [J634](01_catalog_h.md#j634) · **I** 22 → [J635](01_catalog_h.md#j635) · **I** 23 → [J767](01_catalog_h.md#j767) · **I** 24 → [J753](01_catalog_k.md#j753) · **I** 25 → [J354](01_catalog_b.md#j354)
- **I** 27 → [J570](01_catalog_h.md#j570)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`, `latlong2`.

<a id="j323"></a>
### J323 · [`lib/screens/entrance_assignment_screen.dart`](../../lib/screens/entrance_assignment_screen.dart)

библиотека · 1 094 строк · 4 объявл. · из main NW

- `function` — `houseAddressBar:14`.
- `class` — `EntranceAssignmentScreen:56` (`ConsumerStatefulWidget`), `_Row:76`, `_EntranceAssignmentScreenState:93` (`ConsumerState`).
- **I** 6 → [J208](01_catalog_d.md#j208) · **I** 7 → [J437](01_catalog_k.md#j437) · **I** 8 → [J558](01_catalog_k.md#j558) · **I** 9 → [J610](01_catalog_k.md#j610) · **I** 10 → [J712](01_catalog_h.md#j712) · **I** 11 → [J753](01_catalog_k.md#j753)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j331"></a>
### J331 · [`lib/screens/house_structure_screen.dart`](../../lib/screens/house_structure_screen.dart)

библиотека · 1 690 строк · 9 объявл. · из main NW

- `class` — `HouseStructureScreen:32` (`ConsumerStatefulWidget`), `_HouseStructureScreenState:57` (`ConsumerState`), `_EntranceDialog:1060` (`StatefulWidget`), `_EntranceDialogState:1156` (`State`), `_LiftDialog:1427` (`StatefulWidget`), `_LiftDialogState:1444` (`State`).
- `var` — `_structureYearMin:1081`, `_structureYearMax:1082`.
- `function` — `_showHouseYearPicker:1084`.
- **I** 6 → [J208](01_catalog_d.md#j208) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J452](01_catalog_d.md#j452) · **I** 9 → [J506](01_catalog_a.md#j506) · **I** 10 → [J519](01_catalog_k.md#j519) · **I** 11 → [J558](01_catalog_k.md#j558) · **I** 12 → [J610](01_catalog_k.md#j610) · **I** 13 → [J712](01_catalog_h.md#j712) · **I** 14 → [J753](01_catalog_k.md#j753) · **I** 15 → [J814](01_catalog_k.md#j814)
- **I** 16 → [J294](01_catalog_i.md#j294) · **I** 17 → [J323](01_catalog_h.md#j323) · **I** 18 → [J327](01_catalog_d.md#j327)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j410"></a>
### J410 · [`lib/screens/settings/house_export_screen.dart`](../../lib/screens/settings/house_export_screen.dart)

библиотека · 427 строк · 2 объявл. · из main NW

- `class` — `HouseExportScreen:17` (`ConsumerStatefulWidget`), `_HouseExportScreenState:25` (`ConsumerState`).
- **I** 7 → [J006](01_catalog_k.md#j006) · **I** 8 → [J219](01_catalog_h.md#j219) · **I** 9 → [J227](01_catalog_a.md#j227) · **I** 10 → [J248](01_catalog_k.md#j248) · **I** 11 → [J460](01_catalog_i.md#j460) · **I** 12 → [J506](01_catalog_a.md#j506) · **I** 13 → [J511](01_catalog_p.md#j511) · **I** 14 → [J543](01_catalog_a.md#j543) · **I** 15 → [J622](01_catalog_k.md#j622)
- Вне lib · `dio`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j457"></a>
### J457 · [`lib/services/house_incidents_pdf_service.dart`](../../lib/services/house_incidents_pdf_service.dart)

библиотека · 1 116 строк · 4 объявл. · из main NW

- `enum` — `HouseIncidentPdfField:19`, `HouseIncidentsPdfScope:130`.
- `class` — `HouseIncidentsPdfService:145`, `_MetaEntry:1106`.
- **I** 11 → [J203](01_catalog_h.md#j203) · **I** 12 → [J215](01_catalog_i.md#j215) · **I** 13 → [J219](01_catalog_h.md#j219) · **I** 14 → [J602](01_catalog_k.md#j602) · **I** 15 → [J615](01_catalog_k.md#j615) · **I** 16 → [J447](01_catalog_k.md#j447)
- Вне lib · `dart:typed_data`, `dart:ui`, `flutter`, `path_provider`, `pdf`, `share_plus`, `universal_io`.

<a id="j482"></a>
### J482 · [`lib/services/location_service.dart`](../../lib/services/location_service.dart)

библиотека · 876 строк · 4 объявл. · из main NW

- `var` — `locationServiceProvider:26`.
- `typedef` — `_HouseVersion:65`, `_MapSnapshot:66`.
- `class` — `LocationService:73`.
- **I** 3 → [J583](01_catalog_h.md#j583) · **I** 7 → [J219](01_catalog_h.md#j219) · **I** 8 → [J218](01_catalog_h.md#j218) · **I** 9 → [J215](01_catalog_i.md#j215) · **I** 10 → [J278](01_catalog_k.md#j278) · **I** 11 → [J248](01_catalog_k.md#j248) · **I** 12 → [J265](01_catalog_k.md#j265) · **I** 13 → [J435](01_catalog_k.md#j435) · **I** 14 → [J437](01_catalog_k.md#j437) · **I** 15 → [J494](01_catalog_k.md#j494)
- **I** 16 → [J519](01_catalog_k.md#j519) · **I** 17 → [J506](01_catalog_a.md#j506) · **I** 18 → [J544](01_catalog_a.md#j544) · **I** 19 → [J493](01_catalog_k.md#j493) · **I** 20 → [J539](01_catalog_k.md#j539) · **I** 21 → [J498](01_catalog_k.md#j498) · **I** 22 → [J543](01_catalog_a.md#j543) · **I** 23 → [J555](01_catalog_k.md#j555) · **I** 24 → [J600](01_catalog_k.md#j600)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`, `latlong2`.

<a id="j554"></a>
### J554 · [`lib/utils/address_search_helper.dart`](../../lib/utils/address_search_helper.dart)

библиотека · 598 строк · 44 объявл. · из main NW

- `class` — `AddressSearchQuery:3`, `AddressSearchTerm:95`, `AddressSearchHelper:484`.
- `var` — `_letters:116`, `_unit:117`, `_corp:119`, `_building:120`, `_house:121`, `_gap:122`, `_mark:123`, `_partStart:124`, `_partEnd:125`, `_suffixEnd:126`, `_singleLetter:128`, `_letterGap:129`.
- `var` — `_numberEnd:131`, `_streetNumber:132`, `_streetOrder:135`, `_streetBefore:136`, `_ordinal:140`, `_numberedStreet:141`, `_cities:143`, `_locality:164`, `_numbers:166`, `_streetSuffix:172`, `_word:175`, `_zeroes:176`.
- `var` — `_prefix:177`, `_aliases:180`, `_expanded:183`, `_ignore:194`, `_kinds:232`, `_latin:248`, `_russian:249`, `_keys:257`, `_layout:258`, `_english:259`.
- `function` — `_letter:250`, `_spell:260`, `_glob:263`, `_oneEdit:270`, `_textTerm:282`, `_numberTerm:326`, `_parse:383`.

<a id="j563"></a>
### J563 · [`lib/utils/building_cad.dart`](../../lib/utils/building_cad.dart)

библиотека · 227 строк · 14 объявл. · из main NW

- `class` — `_Plane:12`.
- `function` — `_dot:29`, `_cross:30`, `_normal:31`, `buildRotatedRectangleFrom3Points:37`, `_intersects:52`, `detectPolygonSelfIntersections:71`, `normalizePolygonWinding:95`, `longestBuildingWallIndex:116`, `orthogonalizeBuildingPolygon:134`, `rotateBuildingPolygon:194`, `slideBuildingWall:206`, `pipeTurnAngleDeg:221`.
- `typedef` — `BuildingRectangle:33`.
- **I** 10 → [J583](01_catalog_h.md#j583)
- Вне lib · `dart:math`, `dart:ui`, `latlong2`.

<a id="j564"></a>
### J564 · [`lib/utils/building_form_data.dart`](../../lib/utils/building_form_data.dart)

библиотека · 81 строк · 1 объявл. · из main NW

- `function` — `buildingDataForForm:8`.
- **I** 3 → [J555](01_catalog_k.md#j555) · **I** 4 → [J583](01_catalog_h.md#j583)
- Вне lib · `latlong2`.

<a id="j566"></a>
### J566 · [`lib/utils/compact_house_address.dart`](../../lib/utils/compact_house_address.dart)

библиотека · 227 строк · 16 объявл. · из main NW

- `class` — `CompactHouseAddress:3`.
- `var` — `_streetNames:18`, `_streets:47`, `_parts:66`, `_postal:86`, `_region:87`, `_city:91`, `_settlement:95`, `_village:99`, `_house:100`, `_inlineHouse:104`, `_personalName:108`.
- `function` — `_streetName:115`, `_prefix:148`, `_abbreviate:153`, `compactHouseAddress:165`.

<a id="j570"></a>
### J570 · [`lib/utils/directory_search.dart`](../../lib/utils/directory_search.dart)

библиотека · 80 строк · 3 объявл. · из main NW

- `typedef` — `DirectoryRow:6`.
- `function` — `accountAddress:10`.
- `extension` — `DirectorySearch:20`.
- **I** 1 → [J219](01_catalog_h.md#j219) · **I** 2 → [J554](01_catalog_h.md#j554) · **E** 4 → [J554](01_catalog_h.md#j554)

<a id="j585"></a>
### J585 · [`lib/utils/house_row_search.dart`](../../lib/utils/house_row_search.dart)

библиотека · 30 строк · 1 объявл. · из main NW

- `class` — `HouseRowSearch:5`.
- **I** 1 → [J219](01_catalog_h.md#j219) · **I** 2 → [J570](01_catalog_h.md#j570)

<a id="j613"></a>
### J613 · [`lib/utils/roof_geometry.dart`](../../lib/utils/roof_geometry.dart)

библиотека · 241 строк · 13 объявл. · из main NW

- `function` — `_cross:7`, `_dot:8`, `screenRingBounds:10`, `signedScreenArea:26`, `screenPolygonCentroid:34`, `visibleBuildingWalls:57`, `_intersects:79`, `_parallelRing:93`, `_validInset:113`, `inwardOffsetScreenPolygon:139`, `isHippedRoofFootprint:151`.
- `typedef` — `BuildingWall:48`.
- `class` — `PitchedRoofGeometry:167`.
- Вне lib · `dart:math`, `dart:ui`.

<a id="j634"></a>
### J634 · [`lib/widgets/address_directory_controls.dart`](../../lib/widgets/address_directory_controls.dart)

библиотека · 405 строк · 6 объявл. · из main NW

- `var` — `directoryBlue:10`, `directoryNumber:11`.
- `enum` — `_SortOption:13`.
- `class` — `AddressHouseSearchField:41` (`StatelessWidget`), `AddressDirectoryControls:136` (`StatelessWidget`), `_DirectorySummary:265` (`StatelessWidget`).
- **I** 6 → [J219](01_catalog_h.md#j219) · **I** 7 → [J597](01_catalog_k.md#j597) · **I** 8 → [J716](01_catalog_h.md#j716)
- Вне lib · `dart:math`, `flutter`, `intl`.

<a id="j635"></a>
### J635 · [`lib/widgets/address_directory_row.dart`](../../lib/widgets/address_directory_row.dart)

библиотека · 812 строк · 14 объявл. · из main NW

- `typedef` — `_Sort:11`, `_Kind:12`.
- `class` — `AddressColumns:16`, `AddressDirectoryHeader:61` (`StatelessWidget`), `HouseAddressSummary:170` (`StatelessWidget`), `_AddressReference:491` (`StatelessWidget`), `AddressDirectoryRow:558` (`StatelessWidget`), `_CopyValue:791` (`StatefulWidget`), `_CopyValueState:798` (`State`).
- `function` — `_accent:144`, `_shortKind:155`, `_value:161`, `_area:163`, `showAddressDetails:653`.
- **I** 1 → [J173](01_catalog_h.md#j173) · **I** 5 → [J219](01_catalog_h.md#j219) · **I** 6 → [J566](01_catalog_h.md#j566) · **I** 7 → [J597](01_catalog_k.md#j597) · **I** 8 → [J634](01_catalog_h.md#j634) · **I** 9 → [J718](01_catalog_h.md#j718)
- Вне lib · `flutter`.

<a id="j641"></a>
### J641 · [`lib/widgets/address_reference_lookup.dart`](../../lib/widgets/address_reference_lookup.dart)

библиотека · 423 строк · 4 объявл. · из main NW

- `typedef` — `ReferencePage:9`, `ReferenceSearch:10`.
- `class` — `AddressReferenceLookup:15` (`StatefulWidget`), `_AddressReferenceLookupState:36` (`State`).
- **I** 5 → [J194](01_catalog_d.md#j194) · **I** 6 → [J558](01_catalog_k.md#j558) · **I** 7 → [J598](01_catalog_k.md#j598)
- Вне lib · `dart:async`, `flutter`.

<a id="j705"></a>
### J705 · [`lib/widgets/house_detail/house_boiler_card.dart`](../../lib/widgets/house_detail/house_boiler_card.dart)

библиотека · 548 строк · 2 объявл. · из main NW

- `class` — `HouseBoilerCard:13` (`StatelessWidget`), `_ResourceStatusChip:422` (`StatelessWidget`).
- **I** 4 → [J203](01_catalog_h.md#j203) · **I** 5 → [J215](01_catalog_i.md#j215) · **I** 6 → [J219](01_catalog_h.md#j219) · **I** 7 → [J558](01_catalog_k.md#j558) · **I** 8 → [J590](01_catalog_i.md#j590) · **I** 9 → [J646](01_catalog_k.md#j646) · **I** 10 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j706"></a>
### J706 · [`lib/widgets/house_detail/house_detail_sheet.dart`](../../lib/widgets/house_detail/house_detail_sheet.dart)

библиотека · 1 027 строк · 3 объявл. · из main NW

- `function` — `showHouseDetailSheet:38`.
- `class` — `_HouseDetailSheet:68` (`ConsumerStatefulWidget`), `_HouseDetailSheetState:95` (`ConsumerState`).
- **I** 6 → [J020](01_catalog_f.md#j020) · **I** 7 → [J199](01_catalog_a.md#j199) · **I** 8 → [J203](01_catalog_h.md#j203) · **I** 9 → [J215](01_catalog_i.md#j215) · **I** 10 → [J219](01_catalog_h.md#j219) · **I** 11 → [J227](01_catalog_a.md#j227) · **I** 12 → [J259](01_catalog_h.md#j259) · **I** 13 → [J286](01_catalog_b.md#j286) · **I** 14 → [J294](01_catalog_i.md#j294) · **I** 15 → [J331](01_catalog_h.md#j331)
- **I** 16 → [J354](01_catalog_b.md#j354) · **I** 17 → [J482](01_catalog_h.md#j482) · **I** 18 → [J506](01_catalog_a.md#j506) · **I** 19 → [J519](01_catalog_k.md#j519) · **I** 20 → [J543](01_catalog_a.md#j543) · **I** 21 → [J545](01_catalog_a.md#j545) · **I** 22 → [J558](01_catalog_k.md#j558) · **I** 23 → [J572](01_catalog_k.md#j572) · **I** 24 → [J715](01_catalog_i.md#j715) · **I** 25 → [J753](01_catalog_k.md#j753)
- **I** 26 → [J705](01_catalog_h.md#j705) · **I** 27 → [J707](01_catalog_h.md#j707) · **I** 28 → [J708](01_catalog_h.md#j708) · **I** 29 → [J709](01_catalog_h.md#j709) · **I** 30 → [J168](01_catalog_h.md#j168) · **I** 31 → [J169](01_catalog_h.md#j169) · **I** 32 → [J174](01_catalog_h.md#j174) · **I** 33 → [J248](01_catalog_k.md#j248) · **I** 34 → [J173](01_catalog_h.md#j173) · **I** 35 → [J710](01_catalog_h.md#j710)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j707"></a>
### J707 · [`lib/widgets/house_detail/house_incidents_card.dart`](../../lib/widgets/house_detail/house_incidents_card.dart)

библиотека · 824 строк · 4 объявл. · из main NW

- `enum` — `_HouseIncidentFilter:16`.
- `class` — `HouseIncidentsCard:20` (`ConsumerStatefulWidget`), `_HouseIncidentsCardState:40` (`ConsumerState`), `_IncidentListItem:524` (`ConsumerWidget`).
- **I** 4 → [J199](01_catalog_a.md#j199) · **I** 5 → [J203](01_catalog_h.md#j203) · **I** 6 → [J215](01_catalog_i.md#j215) · **I** 7 → [J219](01_catalog_h.md#j219) · **I** 8 → [J337](01_catalog_i.md#j337) · **I** 9 → [J543](01_catalog_a.md#j543) · **I** 10 → [J545](01_catalog_a.md#j545) · **I** 11 → [J558](01_catalog_k.md#j558) · **I** 12 → [J646](01_catalog_k.md#j646) · **I** 13 → [J753](01_catalog_k.md#j753)
- **I** 14 → [J708](01_catalog_h.md#j708)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j708"></a>
### J708 · [`lib/widgets/house_detail/house_incidents_pdf_sheet.dart`](../../lib/widgets/house_detail/house_incidents_pdf_sheet.dart)

библиотека · 637 строк · 5 объявл. · из main NW

- `function` — `showHouseIncidentsPdfSheet:24`, `managementForIncidentsPdf:48`.
- `enum` — `_ExportAction:46`.
- `class` — `_HouseIncidentsPdfSheet:69` (`ConsumerStatefulWidget`), `_HouseIncidentsPdfSheetState:87` (`ConsumerState`).
- **I** 10 → [J203](01_catalog_h.md#j203) · **I** 11 → [J215](01_catalog_i.md#j215) · **I** 12 → [J219](01_catalog_h.md#j219) · **I** 13 → [J227](01_catalog_a.md#j227) · **I** 14 → [J173](01_catalog_h.md#j173) · **I** 15 → [J506](01_catalog_a.md#j506) · **I** 16 → [J447](01_catalog_k.md#j447) · **I** 17 → [J457](01_catalog_h.md#j457) · **I** 18 → [J558](01_catalog_k.md#j558) · **I** 19 → [J602](01_catalog_k.md#j602)
- **I** 20 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`, `flutter_riverpod`, `shared_preferences`, `universal_io`, `url_launcher`.

<a id="j709"></a>
### J709 · [`lib/widgets/house_detail/house_info_card.dart`](../../lib/widgets/house_detail/house_info_card.dart)

библиотека · 861 строк · 4 объявл. · из main NW

- `class` — `HouseInfoCard:13` (`StatelessWidget`), `_HouseMetric:683`, `_MetricTile:697` (`StatelessWidget`), `_TechCopyRow:778` (`StatelessWidget`).
- **I** 3 → [J218](01_catalog_h.md#j218) · **I** 4 → [J219](01_catalog_h.md#j219) · **I** 5 → [J558](01_catalog_k.md#j558) · **I** 6 → [J577](01_catalog_d.md#j577) · **I** 7 → [J646](01_catalog_k.md#j646) · **I** 8 → [J753](01_catalog_k.md#j753) · **I** 9 → [J792](01_catalog_k.md#j792) · **I** 10 → [J578](01_catalog_d.md#j578)
- Вне lib · `flutter`.

<a id="j710"></a>
### J710 · [`lib/widgets/house_detail/house_media_docs.dart`](../../lib/widgets/house_detail/house_media_docs.dart)

библиотека · 1 409 строк · 5 объявл. · из main NW

- `class` — `HousePhotosCard:35` (`ConsumerStatefulWidget`), `_HousePhotosCardState:44` (`ConsumerState`), `_HouseDocumentsSheet:598` (`ConsumerStatefulWidget`), `_HouseDocumentsSheetState:612` (`ConsumerState`).
- `function` — `showHouseDocumentsSheet:580`.
- **I** 1 → [J780](01_catalog_k.md#j780) · **I** 14 → [J215](01_catalog_i.md#j215) · **I** 15 → [J219](01_catalog_h.md#j219) · **I** 16 → [J227](01_catalog_a.md#j227) · **I** 17 → [J259](01_catalog_h.md#j259) · **I** 18 → [J278](01_catalog_k.md#j278) · **I** 19 → [J437](01_catalog_k.md#j437) · **I** 20 → [J447](01_catalog_k.md#j447) · **I** 21 → [J482](01_catalog_h.md#j482) · **I** 22 → [J506](01_catalog_a.md#j506)
- **I** 23 → [J519](01_catalog_k.md#j519) · **I** 24 → [J609](01_catalog_k.md#j609) · **I** 25 → [J558](01_catalog_k.md#j558) · **I** 26 → [J595](01_catalog_k.md#j595) · **I** 27 → [J602](01_catalog_k.md#j602) · **I** 28 → [J621](01_catalog_k.md#j621) · **I** 29 → [J646](01_catalog_k.md#j646) · **I** 30 → [J687](01_catalog_k.md#j687) · **I** 31 → [J711](01_catalog_h.md#j711) · **I** 32 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:async`, `dart:ui`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `image_picker`, `universal_io`, `url_launcher`.

<a id="j711"></a>
### J711 · [`lib/widgets/house_document_upload_dialog.dart`](../../lib/widgets/house_document_upload_dialog.dart)

библиотека · 584 строк · 6 объявл. · из main NW

- `var` — `kDefaultHouseDocumentTypes:7`.
- `function` — `fetchHouseDocumentTypes:18`, `_iconForDocumentType:36`, `showHouseDocumentUploadDialog:49`.
- `class` — `_HouseDocumentUploadDialog:66` (`StatefulWidget`), `_HouseDocumentUploadDialogState:80` (`State`).
- **I** 3 → [J558](01_catalog_k.md#j558) · **I** 4 → [J753](01_catalog_k.md#j753)
- Вне lib · `dio`, `flutter`.

<a id="j712"></a>
### J712 · [`lib/widgets/house_field_label.dart`](../../lib/widgets/house_field_label.dart)

библиотека · 14 строк · 1 объявл. · из main NW

- `function` — `houseFieldLabel:4`.
- Вне lib · `flutter`.

<a id="j713"></a>
### J713 · [`lib/widgets/house_footprint_dialog.dart`](../../lib/widgets/house_footprint_dialog.dart)

библиотека · 543 строк · 2 объявл. · из main NW

- `class` — `HouseFootprintDialog:13` (`ConsumerStatefulWidget`), `_HouseFootprintDialogState:23` (`ConsumerState`).
- **I** 5 → [J218](01_catalog_h.md#j218) · **I** 6 → [J219](01_catalog_h.md#j219) · **I** 7 → [J248](01_catalog_k.md#j248) · **I** 8 → [J438](01_catalog_h.md#j438) · **I** 9 → [J583](01_catalog_h.md#j583)
- Вне lib · `flutter`, `flutter_riverpod`, `latlong2`.

<a id="j714"></a>
### J714 · [`lib/widgets/house_form_dialog.dart`](../../lib/widgets/house_form_dialog.dart)

библиотека · 4 336 строк · 8 объявл. · из main NW

- `class` — `HouseFormDialog:43` (`ConsumerStatefulWidget`), `_HouseFormDialogState:67` (`ConsumerState`), `_HouseNotesField:3833` (`StatefulWidget`), `_HouseNotesFieldState:3846` (`State`), `_IosFormInputRow:4006` (`StatefulWidget`), `_IosFormInputRowState:4044` (`State`), `_Option:4253`, `_SectionHeader:4263` (`StatelessWidget`).
- **I** 1 → [J168](01_catalog_h.md#j168) · **I** 2 → [J173](01_catalog_h.md#j173) · **I** 10 → [J208](01_catalog_d.md#j208) · **I** 11 → [J219](01_catalog_h.md#j219) · **I** 12 → [J227](01_catalog_a.md#j227) · **I** 13 → [J235](01_catalog_a.md#j235) · **I** 14 → [J452](01_catalog_d.md#j452) · **I** 15 → [J482](01_catalog_h.md#j482) · **I** 16 → [J506](01_catalog_a.md#j506) · **I** 17 → [J519](01_catalog_k.md#j519)
- **I** 18 → [J543](01_catalog_a.md#j543) · **I** 19 → [J545](01_catalog_a.md#j545) · **I** 20 → [J437](01_catalog_k.md#j437) · **I** 21 → [J558](01_catalog_k.md#j558) · **I** 22 → [J564](01_catalog_h.md#j564) · **I** 23 → [J572](01_catalog_k.md#j572) · **I** 24 → [J579](01_catalog_d.md#j579) · **I** 25 → [J577](01_catalog_d.md#j577) · **I** 26 → [J610](01_catalog_k.md#j610) · **I** 27 → [J265](01_catalog_k.md#j265)
- **I** 28 → [J327](01_catalog_d.md#j327) · **I** 29 → [J331](01_catalog_h.md#j331) · **I** 30 → [J674](01_catalog_k.md#j674) · **I** 31 → [J711](01_catalog_h.md#j711) · **I** 32 → [J717](01_catalog_h.md#j717) · **I** 33 → [J762](01_catalog_h.md#j762) · **I** 34 → [J721](01_catalog_h.md#j721) · **I** 35 → [J719](01_catalog_h.md#j719) · **I** 36 → [J720](01_catalog_h.md#j720) · **I** 37 → [J753](01_catalog_k.md#j753)
- **I** 38 → [J760](01_catalog_k.md#j760) · **I** 39 → [J278](01_catalog_k.md#j278) · **I** 40 → [J248](01_catalog_k.md#j248) · **I** 41 → [J600](01_catalog_k.md#j600)
- Вне lib · `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `latlong2`.

<a id="j716"></a>
### J716 · [`lib/widgets/house_kind_filter.dart`](../../lib/widgets/house_kind_filter.dart)

библиотека · 300 строк · 4 объявл. · из main NW

- `function` — `houseKindsOf:13`.
- `class` — `HouseKindFilter:17` (`ConsumerStatefulWidget`), `_HouseKindFilterState:51` (`ConsumerState`), `_KindChip:204` (`StatelessWidget`).
- **I** 9 → [J219](01_catalog_h.md#j219) · **I** 10 → [J249](01_catalog_h.md#j249)
- Вне lib · `dart:ui`, `flutter`, `flutter_riverpod`, `intl`.

<a id="j717"></a>
### J717 · [`lib/widgets/house_selection_dialog.dart`](../../lib/widgets/house_selection_dialog.dart)

библиотека · 1 173 строк · 10 объявл. · из main NW

- `var` — `houseMenuLimit:16`, `billingHouseMenuLimit:17`.
- `function` — `firstHouseMenuPage:21`, `directoryHouseTitle:42`, `directoryHouseSubtitle:52`, `pickActiveHouse:63`, `showPagedHouseFilter:78`.
- `class` — `HousePickerButton:418` (`StatelessWidget`), `HouseSelectionDialog:452` (`ConsumerStatefulWidget`), `_HouseSelectionDialogState:461` (`ConsumerState`).
- **I** 5 → [J219](01_catalog_h.md#j219) · **I** 6 → [J482](01_catalog_h.md#j482) · **I** 7 → [J543](01_catalog_a.md#j543) · **I** 8 → [J495](01_catalog_k.md#j495) · **I** 9 → [J566](01_catalog_h.md#j566) · **I** 10 → [J558](01_catalog_k.md#j558) · **I** 11 → [J610](01_catalog_k.md#j610) · **I** 12 → [J716](01_catalog_h.md#j716) · **I** 13 → [J753](01_catalog_k.md#j753) · **I** 14 → [J783](01_catalog_h.md#j783)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j718"></a>
### J718 · [`lib/widgets/house_type_illustration.dart`](../../lib/widgets/house_type_illustration.dart)

библиотека · 224 строк · 3 объявл. · из main NW

- `class` — `HouseTypeIllustration:8` (`StatelessWidget`), `_HousePainter:59`, `_HouseDrawing:89`.
- **I** 5 → [J219](01_catalog_h.md#j219)
- Вне lib · `dart:ui`, `flutter`.

<a id="j783"></a>
### J783 · [`lib/widgets/paged_house_list.dart`](../../lib/widgets/paged_house_list.dart)

библиотека · 223 строк · 2 объявл. · из main NW

- `class` — `PagedHouseList:16` (`ConsumerStatefulWidget`), `_PagedHouseListState:40` (`ConsumerState`).
- **I** 7 → [J173](01_catalog_h.md#j173) · **I** 8 → [J219](01_catalog_h.md#j219) · **I** 9 → [J249](01_catalog_h.md#j249) · **I** 10 → [J482](01_catalog_h.md#j482) · **I** 11 → [J610](01_catalog_k.md#j610) · **I** 12 → [J764](01_catalog_h.md#j764)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`.

<a id="h03"></a>
## H03 · Работы, планы и фиксация по дому

Файлов 4, самостоятельных библиотек 4, частей 0. [Связи области](01_matrix.md#h03).

<a id="j580"></a>
### J580 · [`lib/utils/gis_work_values.dart`](../../lib/utils/gis_work_values.dart)

библиотека · 59 строк · 2 объявл. · из main NW

- `enum` — `GisWorkNumber:4`.
- `function` — `gisWorkReady:42`.
- Вне lib · `flutter`.

<a id="j719"></a>
### J719 · [`lib/widgets/house_work_plans_screen.dart`](../../lib/widgets/house_work_plans_screen.dart)

библиотека · 1 932 строк · 11 объявл. · из main NW

- `class` — `_PlanItem:18`, `_CatalogNode:62`, `HouseWorkPlansScreen:80` (`ConsumerStatefulWidget`), `_HouseWorkPlansScreenState:95` (`ConsumerState`), `_PlanAutoFillDialog:924` (`StatelessWidget`), `_PlanCard:1049` (`StatefulWidget`), `_PlanCardState:1069` (`State`), `_MonthMultiDateDialog:1491` (`StatefulWidget`), `_MonthMultiDateDialogState:1510` (`State`), `_CatalogPicker:1726` (`StatefulWidget`), `_CatalogPickerState:1743` (`State`).
- **I** 10 → [J437](01_catalog_k.md#j437) · **I** 11 → [J519](01_catalog_k.md#j519) · **I** 12 → [J558](01_catalog_k.md#j558) · **I** 13 → [J610](01_catalog_k.md#j610) · **I** 14 → [J753](01_catalog_k.md#j753) · **I** 15 → [J760](01_catalog_k.md#j760)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j720"></a>
### J720 · [`lib/widgets/house_work_reports_screen.dart`](../../lib/widgets/house_work_reports_screen.dart)

библиотека · 2 315 строк · 11 объявл. · из main NW

- `class` — `_ReportItem:19`, `_CatalogNode:88`, `HouseWorkReportsScreen:106` (`ConsumerStatefulWidget`), `_HouseWorkReportsScreenState:121` (`ConsumerState`), `_ReportAutoFillDialog:1313` (`StatelessWidget`), `_PeriodPickerDialog:1398` (`StatefulWidget`), `_PeriodPickerDialogState:1413` (`State`), `_PeriodYearGrid:1723` (`StatefulWidget`), `_PeriodYearGridState:1749` (`State`), `_CatalogPickerSheet:1879` (`StatefulWidget`), `_CatalogPickerSheetState:1896` (`State`).
- **I** 10 → [J437](01_catalog_k.md#j437) · **I** 11 → [J519](01_catalog_k.md#j519) · **I** 12 → [J558](01_catalog_k.md#j558) · **I** 13 → [J580](01_catalog_h.md#j580) · **I** 14 → [J610](01_catalog_k.md#j610) · **I** 15 → [J753](01_catalog_k.md#j753) · **I** 16 → [J760](01_catalog_k.md#j760)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j721"></a>
### J721 · [`lib/widgets/house_works_screen.dart`](../../lib/widgets/house_works_screen.dart)

библиотека · 1 642 строк · 9 объявл. · из main NW

- `class` — `_WorkItem:19`, `_CatalogNode:65`, `HouseWorksScreen:83` (`ConsumerStatefulWidget`), `_HouseWorksScreenState:97` (`ConsumerState`), `_AutoFillConfirmDialog:830` (`StatelessWidget`), `_WorkCard:961` (`StatefulWidget`), `_WorkCardState:977` (`State`), `_CatalogPicker:1205` (`StatefulWidget`), `_CatalogPickerState:1222` (`State`).
- **I** 10 → [J437](01_catalog_k.md#j437) · **I** 11 → [J519](01_catalog_k.md#j519) · **I** 12 → [J558](01_catalog_k.md#j558) · **I** 13 → [J580](01_catalog_h.md#j580) · **I** 14 → [J610](01_catalog_k.md#j610) · **I** 15 → [J753](01_catalog_k.md#j753) · **I** 16 → [J760](01_catalog_k.md#j760)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="h04"></a>
## H04 · Справочник управляющих компаний

Файлов 8, самостоятельных библиотек 7, частей 1. [Связи области](01_matrix.md#h04).

<a id="j221"></a>
### J221 · [`lib/models/management_company_models.dart`](../../lib/models/management_company_models.dart)

библиотека · 86 строк · 3 объявл. · из main NW

- `class` — `ManagementCompanyResponse:6`, `ManagementCompanyCreate:41`, `ManagementCompanyUpdate:65`.
- **P** 3 → [J222](01_catalog_h.md#j222)
- Вне lib · `json_annotation`.

<a id="j222"></a>
### J222 · [`lib/models/management_company_models.g.dart`](../../lib/models/management_company_models.g.dart)

часть · [J221](01_catalog_h.md#j221) · генерация · 91 строк · 6 объявл. · из main NW

- `function` — `_$ManagementCompanyResponseFromJson:9`, `_$ManagementCompanyResponseToJson:29`, `_$ManagementCompanyCreateFromJson:45`, `_$ManagementCompanyCreateToJson:57`, `_$ManagementCompanyUpdateFromJson:69`, `_$ManagementCompanyUpdateToJson:81`.
- `part of` на строке 3 → [J221](01_catalog_h.md#j221).

<a id="j258"></a>
### J258 · [`lib/providers/management_company_providers.dart`](../../lib/providers/management_company_providers.dart)

библиотека · 59 строк · 3 объявл. · из main —

- `function` — `_companyUpdates:12`.
- `var` — `managementCompaniesProvider:49`, `managementCompanyDetailProvider:55`.
- **I** 4 → [J006](01_catalog_k.md#j006) · **I** 5 → [J221](01_catalog_h.md#j221) · **I** 6 → [J483](01_catalog_h.md#j483) · **I** 7 → [J519](01_catalog_k.md#j519) · **I** 8 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:async`, `flutter_riverpod`.

<a id="j346"></a>
### J346 · [`lib/screens/management_company_detail_screen.dart`](../../lib/screens/management_company_detail_screen.dart)

библиотека · 519 строк · 2 объявл. · из main —

- `class` — `ManagementCompanyDetailScreen:14` (`ConsumerStatefulWidget`), `_ManagementCompanyDetailScreenState:24` (`ConsumerState`).
- **I** 6 → [J221](01_catalog_h.md#j221) · **I** 7 → [J258](01_catalog_h.md#j258) · **I** 8 → [J483](01_catalog_h.md#j483) · **I** 9 → [J519](01_catalog_k.md#j519) · **I** 10 → [J558](01_catalog_k.md#j558) · **I** 11 → [J753](01_catalog_k.md#j753) · **I** 12 → [J347](01_catalog_h.md#j347)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j347"></a>
### J347 · [`lib/screens/management_company_form_screen.dart`](../../lib/screens/management_company_form_screen.dart)

библиотека · 469 строк · 2 объявл. · из main —

- `class` — `ManagementCompanyFormScreen:14` (`ConsumerStatefulWidget`), `_ManagementCompanyFormScreenState:25` (`ConsumerState`).
- **I** 3 → [J221](01_catalog_h.md#j221) · **I** 4 → [J248](01_catalog_k.md#j248) · **I** 5 → [J265](01_catalog_k.md#j265) · **I** 6 → [J278](01_catalog_k.md#j278) · **I** 7 → [J483](01_catalog_h.md#j483) · **I** 8 → [J519](01_catalog_k.md#j519) · **I** 9 → [J558](01_catalog_k.md#j558) · **I** 10 → [J598](01_catalog_k.md#j598) · **I** 11 → [J753](01_catalog_k.md#j753) · **I** 12 → [J760](01_catalog_k.md#j760)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j348"></a>
### J348 · [`lib/screens/management_company_list_screen.dart`](../../lib/screens/management_company_list_screen.dart)

библиотека · 366 строк · 2 объявл. · из main —

- `class` — `ManagementCompanyListScreen:13` (`ConsumerStatefulWidget`), `_ManagementCompanyListScreenState:21` (`ConsumerState`).
- **I** 3 → [J221](01_catalog_h.md#j221) · **I** 4 → [J227](01_catalog_a.md#j227) · **I** 5 → [J258](01_catalog_h.md#j258) · **I** 6 → [J483](01_catalog_h.md#j483) · **I** 7 → [J506](01_catalog_a.md#j506) · **I** 8 → [J558](01_catalog_k.md#j558) · **I** 9 → [J753](01_catalog_k.md#j753) · **I** 10 → [J346](01_catalog_h.md#j346) · **I** 11 → [J347](01_catalog_h.md#j347)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j483"></a>
### J483 · [`lib/services/management_company_service.dart`](../../lib/services/management_company_service.dart)

библиотека · 84 строк · 2 объявл. · из main NW

- `var` — `managementCompanyServiceProvider:10`.
- `class` — `ManagementCompanyService:15`.
- **I** 3 → [J221](01_catalog_h.md#j221) · **I** 4 → [J437](01_catalog_k.md#j437) · **I** 5 → [J495](01_catalog_k.md#j495) · **I** 6 → [J539](01_catalog_k.md#j539) · **I** 7 → [J555](01_catalog_k.md#j555) · **I** 8 → [J600](01_catalog_k.md#j600)
- Вне lib · `dio`, `flutter_riverpod`.

<a id="j762"></a>
### J762 · [`lib/widgets/management_company_selection_dialog.dart`](../../lib/widgets/management_company_selection_dialog.dart)

библиотека · 305 строк · 2 объявл. · из main NW

- `class` — `ManagementCompanySelectionDialog:10` (`ConsumerStatefulWidget`), `_ManagementCompanySelectionDialogState:18` (`ConsumerState`).
- **I** 3 → [J437](01_catalog_k.md#j437) · **I** 4 → [J539](01_catalog_k.md#j539) · **I** 5 → [J558](01_catalog_k.md#j558) · **I** 6 → [J610](01_catalog_k.md#j610) · **I** 7 → [J753](01_catalog_k.md#j753) · **I** 8 → [J570](01_catalog_h.md#j570)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="h05"></a>
## H05 · Реестр УК, мониторинг и размещение ГИС

Файлов 30, самостоятельных библиотек 16, частей 14. [Связи области](01_matrix.md#h05).

<a id="j162"></a>
### J162 · [`lib/management_registry/gis_manual_dialog.dart`](../../lib/management_registry/gis_manual_dialog.dart)

библиотека · 1 236 строк · 12 объявл. · из main NW

- `function` — `_allowed:15`, `showGisManualDialog:20`, `_text:38`, `_date:40`, `_details:51`.
- `class` — `_GisDialog:56` (`ConsumerStatefulWidget`), `_GisDialogState:68` (`ConsumerState`), `_Search:928` (`StatefulWidget`), `_SearchState:937` (`State`), `_SearchResultsScroll:1200` (`StatefulWidget`), `_SearchResultsScrollState:1209` (`State`).
- `enum` — `_Action:66`.
- **I** 8 → [J227](01_catalog_a.md#j227) · **I** 9 → [J248](01_catalog_k.md#j248) · **I** 10 → [J506](01_catalog_a.md#j506) · **I** 11 → [J753](01_catalog_k.md#j753) · **I** 12 → [J173](01_catalog_h.md#j173) · **I** 13 → [J188](01_catalog_h.md#j188)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`, `intl`.

<a id="j163"></a>
### J163 · [`lib/management_registry/gis_placement.dart`](../../lib/management_registry/gis_placement.dart)

библиотека · 58 строк · 5 объявл. · из main NW

- `function` — `gisPlacement:5`, `gisPlacementManual:23`, `gisPlacementLabel:26`, `gisPlacementSource:32`, `gisAssociationOnly:55`.
- **I** 1 → [J188](01_catalog_h.md#j188)

<a id="j164"></a>
### J164 · [`lib/management_registry/gis_placement_card.dart`](../../lib/management_registry/gis_placement_card.dart)

часть · [J170](01_catalog_h.md#j170) · 209 строк · 1 объявл. · из main NW

- `class` — `_GisPlacementCard:5` (`ConsumerWidget`).
- `part of` на строке 1 → [J170](01_catalog_h.md#j170).

<a id="j165"></a>
### J165 · [`lib/management_registry/gis_placement_dialog.dart`](../../lib/management_registry/gis_placement_dialog.dart)

библиотека · 348 строк · 5 объявл. · из main NW

- `function` — `_allowed:13`, `showGisPlacementDialog:19`.
- `enum` — `_Choice:43`.
- `class` — `_PlacementDialog:53` (`ConsumerStatefulWidget`), `_PlacementDialogState:64` (`ConsumerState`).
- **I** 6 → [J227](01_catalog_a.md#j227) · **I** 7 → [J248](01_catalog_k.md#j248) · **I** 8 → [J506](01_catalog_a.md#j506) · **I** 9 → [J163](01_catalog_h.md#j163) · **I** 10 → [J173](01_catalog_h.md#j173) · **I** 11 → [J188](01_catalog_h.md#j188)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`, `intl`.

<a id="j166"></a>
### J166 · [`lib/management_registry/gis_report_screen.dart`](../../lib/management_registry/gis_report_screen.dart)

библиотека · 2 714 строк · 48 объявл. · из main NW

- `var` — `_basisLabels:27`, `_associations:28`, `_unconfirmedLabel:29`, `_resultLabels:30`, `_registryResults:37`, `_reasons:42`, `_workLabels:47`, `_linkFilters:52`, `_possibleFilter:59`, `_placementFilters:61`, `_localFilters:67`, `_quickKeys:74`.
- `var` — `_manualAbsenceLabel:84`, `_newExport:108`, `registryGisReportProvider:111`, `_formula:417`.
- `function` — `_placementCard:76`, `_manual:79`, `_manualAbsent:81`, `_emptyCompany:88`, `_originalResult:99`, `_text:148`, `_day:153`, `_normalize:160`, `_gisAssociation:166`, `_status:168`, `_issue:178`, `_linked:183`.
- `function` — `_confirmed:188`, `_linkLabel:196`, `_assignmentLabel:209`, `_reason:229`, `_basis:245`, `_gisOnly:251`, `_terms:371`, `_matches:374`, `_localMatch:404`, `_cell:420`, `registryGisCsv:428`, `_canRead:577`.
- `function` — `_canExport:581`, `_color:586`, `_resultIcon:605`.
- `class` — `GisCompanyGroup:256`, `GisReportSelection:285`, `RegistryGisReportScreen:615` (`ConsumerWidget`), `_Report:705` (`ConsumerStatefulWidget`), `_ReportState:720` (`ConsumerState`).
- **I** 8 → [J227](01_catalog_a.md#j227) · **I** 9 → [J248](01_catalog_k.md#j248) · **I** 10 → [J447](01_catalog_k.md#j447) · **I** 11 → [J482](01_catalog_h.md#j482) · **I** 12 → [J506](01_catalog_a.md#j506) · **I** 13 → [J519](01_catalog_k.md#j519) · **I** 14 → [J543](01_catalog_a.md#j543) · **I** 15 → [J558](01_catalog_k.md#j558) · **I** 16 → [J598](01_catalog_k.md#j598) · **I** 17 → [J753](01_catalog_k.md#j753)
- **I** 18 → [J162](01_catalog_h.md#j162) · **I** 19 → [J163](01_catalog_h.md#j163) · **I** 20 → [J165](01_catalog_h.md#j165) · **I** 21 → [J170](01_catalog_h.md#j170) · **I** 22 → [J171](01_catalog_h.md#j171) · **I** 23 → [J172](01_catalog_h.md#j172) · **I** 24 → [J173](01_catalog_h.md#j173) · **I** 25 → [J188](01_catalog_h.md#j188)
- Вне lib · `dart:async`, `dart:convert`, `flutter`, `flutter_riverpod`.

<a id="j167"></a>
### J167 · [`lib/management_registry/house_duplicates_screen.dart`](../../lib/management_registry/house_duplicates_screen.dart)

библиотека · 1 008 строк · 9 объявл. · из main NW

- `var` — `_numbers:16`.
- `function` — `_text:18`, `_normalize:19`.
- `enum` — `_Status:25`.
- `class` — `_Pair:43`, `HouseDuplicatesScreen:75` (`ConsumerWidget`), `_Directory:108` (`ConsumerStatefulWidget`), `_DirectoryState:117` (`ConsumerState`), `_Comparison:681` (`StatelessWidget`).
- **I** 6 → [J227](01_catalog_a.md#j227) · **I** 7 → [J248](01_catalog_k.md#j248) · **I** 8 → [J506](01_catalog_a.md#j506) · **I** 9 → [J558](01_catalog_k.md#j558) · **I** 10 → [J753](01_catalog_k.md#j753) · **I** 11 → [J169](01_catalog_h.md#j169) · **I** 12 → [J172](01_catalog_h.md#j172) · **I** 13 → [J173](01_catalog_h.md#j173) · **I** 14 → [J188](01_catalog_h.md#j188)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`, `intl`.

<a id="j168"></a>
### J168 · [`lib/management_registry/house_management.dart`](../../lib/management_registry/house_management.dart)

библиотека · 516 строк · 3 объявл. · из main NW

- `function` — `_day:13`.
- `class` — `HouseManagement:16` (`ConsumerStatefulWidget`), `_HouseManagementState:26` (`ConsumerState`).
- **I** 4 → [J219](01_catalog_h.md#j219) · **I** 5 → [J227](01_catalog_a.md#j227) · **I** 6 → [J248](01_catalog_k.md#j248) · **I** 7 → [J506](01_catalog_a.md#j506) · **I** 8 → [J170](01_catalog_h.md#j170) · **I** 9 → [J171](01_catalog_h.md#j171) · **I** 10 → [J173](01_catalog_h.md#j173) · **I** 11 → [J188](01_catalog_h.md#j188)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j169"></a>
### J169 · [`lib/management_registry/house_merge_dialog.dart`](../../lib/management_registry/house_merge_dialog.dart)

библиотека · 1 050 строк · 12 объявл. · из main NW

- `function` — `_allowed:13`, `showHouseMergeDialog:17`, `_management:49`, `_singleValueIndex:65`, `_display:172`.
- `typedef` — `_Source:39`, `_Field:64`, `_Change:71`.
- `class` — `_Preview:78`, `_MergeDialog:201` (`ConsumerStatefulWidget`), `_MergeDialogState:211` (`ConsumerState`).
- `var` — `_decimal:169`.
- **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J506](01_catalog_a.md#j506) · **I** 10 → [J173](01_catalog_h.md#j173) · **I** 11 → [J188](01_catalog_h.md#j188)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`, `intl`.

<a id="j170"></a>
### J170 · [`lib/management_registry/management_registry_screen.dart`](../../lib/management_registry/management_registry_screen.dart)

библиотека · 1 690 строк · 7 объявл. · из main NW

- `enum` — `_Section:55`.
- `function` — `registryImportForComparison:70`, `continueRegistryComparison:96`.
- `class` — `_ReviewRequest:89`, `ManagementRegistryScreen:117` (`ConsumerWidget`), `_Workspace:165` (`ConsumerStatefulWidget`), `_WorkspaceState:172` (`ConsumerState`).
- **I** 10 → [J006](01_catalog_k.md#j006) · **I** 11 → [J227](01_catalog_a.md#j227) · **I** 12 → [J248](01_catalog_k.md#j248) · **I** 13 → [J292](01_catalog_d.md#j292) · **I+** 14 → [J419](01_catalog_k.md#j419) · **I** 16 → [J447](01_catalog_k.md#j447) · **I** 17 → [J506](01_catalog_a.md#j506) · **I** 18 → [J558](01_catalog_k.md#j558) · **I** 19 → [J598](01_catalog_k.md#j598) · **I** 20 → [J753](01_catalog_k.md#j753)
- **I** 21 → [J162](01_catalog_h.md#j162) · **I** 22 → [J163](01_catalog_h.md#j163) · **I** 23 → [J165](01_catalog_h.md#j165) · **I** 24 → [J166](01_catalog_h.md#j166) · **I** 25 → [J167](01_catalog_h.md#j167) · **I** 26 → [J171](01_catalog_h.md#j171) · **I** 27 → [J172](01_catalog_h.md#j172) · **I** 28 → [J173](01_catalog_h.md#j173) · **I** 38 → [J188](01_catalog_h.md#j188) · **P** 40 → [J178](01_catalog_h.md#j178)
- **P** 41 → [J176](01_catalog_h.md#j176) · **P** 42 → [J164](01_catalog_h.md#j164) · **P** 43 → [J179](01_catalog_h.md#j179) · **P** 44 → [J180](01_catalog_h.md#j180) · **P** 45 → [J182](01_catalog_h.md#j182) · **P** 46 → [J184](01_catalog_h.md#j184) · **P** 47 → [J175](01_catalog_h.md#j175) · **P** 48 → [J183](01_catalog_h.md#j183) · **P** 49 → [J181](01_catalog_h.md#j181) · **P** 50 → [J187](01_catalog_h.md#j187)
- **P** 51 → [J186](01_catalog_h.md#j186) · **P** 52 → [J189](01_catalog_h.md#j189) · **P** 53 → [J177](01_catalog_h.md#j177)
- Вне lib · `dart:async`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `shared_preferences`.

<a id="j171"></a>
### J171 · [`lib/management_registry/map_link_dialog.dart`](../../lib/management_registry/map_link_dialog.dart)

библиотека · 1 461 строк · 11 объявл. · из main NW

- `function` — `_mayLink:19`, `_mayCreate:24`, `_assigned:26`, `_linkError:30`, `chooseRegistryLink:53`, `confirmPossibleRegistryLink:71`, `_presentRegistryLink:101`.
- `typedef` — `_Linked:49`.
- `class` — `_LinkDialog:158` (`ConsumerStatefulWidget`), `_LinkDialogState:181` (`ConsumerState`).
- `enum` — `_Stage:179`.
- **I** 7 → [J219](01_catalog_h.md#j219) · **I** 8 → [J227](01_catalog_a.md#j227) · **I** 9 → [J248](01_catalog_k.md#j248) · **I** 10 → [J506](01_catalog_a.md#j506) · **I** 11 → [J558](01_catalog_k.md#j558) · **I** 12 → [J598](01_catalog_k.md#j598) · **I** 13 → [J753](01_catalog_k.md#j753) · **I** 14 → [J170](01_catalog_h.md#j170) · **I** 15 → [J172](01_catalog_h.md#j172) · **I** 16 → [J169](01_catalog_h.md#j169)
- **I** 17 → [J188](01_catalog_h.md#j188)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j172"></a>
### J172 · [`lib/management_registry/map_navigation.dart`](../../lib/management_registry/map_navigation.dart)

библиотека · 55 строк · 3 объявл. · из main NW

- `class` — `RegistryMapTarget:10`.
- `var` — `registryMapTargetProvider:14`.
- `function` — `openRegistryLocation:16`.
- **I** 3 → [J219](01_catalog_h.md#j219) · **I** 4 → [J227](01_catalog_a.md#j227) · **I** 5 → [J482](01_catalog_h.md#j482) · **I** 6 → [J506](01_catalog_a.md#j506) · **I** 7 → [J543](01_catalog_a.md#j543)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j173"></a>
### J173 · [`lib/management_registry/map_registry.dart`](../../lib/management_registry/map_registry.dart)

библиотека · 463 строк · 17 объявл. · из main NW

- `var` — `gisUnconfirmedStatus:19`, `gisPossibleLabel:20`, `gisIssuesLabel:21`, `gisIssueLabels:22`, `gisUnconfirmedLabel:49`, `gisUnconfirmedReason:50`, `_collection:344`, `_stream:347`, `registryMapProvider:450`.
- `function` — `registryGisPossible:28`, `registryGisRecordLabel:33`, `registryGisUnconfirmed:53`, `registryCompanyLabel:207`, `loadRegistryChanges:247`, `readsRegistryMap:340`, `reloadRegistryMap:461`.
- `class` — `RegistryMapSnapshot:59`.
- **I** 6 → [J006](01_catalog_k.md#j006) · **I** 7 → [J219](01_catalog_h.md#j219) · **I** 8 → [J227](01_catalog_a.md#j227) · **I** 9 → [J248](01_catalog_k.md#j248) · **I** 10 → [J495](01_catalog_k.md#j495) · **I** 11 → [J506](01_catalog_a.md#j506) · **I** 12 → [J519](01_catalog_k.md#j519) · **I** 13 → [J543](01_catalog_a.md#j543) · **I** 14 → [J188](01_catalog_h.md#j188) · **I** 15 → [J174](01_catalog_h.md#j174)
- Вне lib · `dart:async`, `dio`, `flutter_riverpod`.

<a id="j174"></a>
### J174 · [`lib/management_registry/merged_house.dart`](../../lib/management_registry/merged_house.dart)

библиотека · 241 строк · 1 объявл. · из main NW

- `class` — `MergedHouse:9`.
- **I** 3 → [J218](01_catalog_h.md#j218) · **I** 4 → [J219](01_catalog_h.md#j219) · **I** 5 → [J188](01_catalog_h.md#j188)
- Вне lib · `flutter`.

<a id="j175"></a>
### J175 · [`lib/management_registry/registry_address_check.dart`](../../lib/management_registry/registry_address_check.dart)

часть · [J170](01_catalog_h.md#j170) · 624 строк · 7 объявл. · из main NW

- `var` — `_newAddressCheckHint:3`.
- `class` — `_ImportStages:6` (`StatelessWidget`), `_AddressCheckPanel:428` (`StatelessWidget`).
- `function` — `_formatMetricValue:118`, `_importMetrics:135`, `_addressNotices:390`.
- `typedef` — `_MetricAccent:133`.
- `part of` на строке 1 → [J170](01_catalog_h.md#j170).

<a id="j176"></a>
### J176 · [`lib/management_registry/registry_cards.dart`](../../lib/management_registry/registry_cards.dart)

часть · [J170](01_catalog_h.md#j170) · 1 661 строк · 12 объявл. · из main NW

- `function` — `_terminationDetails:3`, `_cardLine:12`, `_rowMeta:15`, `_houseBadges:36`, `_companyBadges:71`, `_importHeading:116`.
- `class` — `_RegistryRow:155` (`StatelessWidget`), `RegistryGisCandidate:412` (`ConsumerWidget`), `RegistryPossibleGisMatch:520` (`ConsumerWidget`), `RegistryGisCard:914` (`ConsumerWidget`), `_Detail:1351` (`ConsumerStatefulWidget`), `_DetailState:1375` (`ConsumerState`).
- `part of` на строке 1 → [J170](01_catalog_h.md#j170).

<a id="j177"></a>
### J177 · [`lib/management_registry/registry_city.dart`](../../lib/management_registry/registry_city.dart)

часть · [J170](01_catalog_h.md#j170) · 421 строк · 3 объявл. · из main NW

- `class` — `_CityBar:5` (`StatelessWidget`), `_RegistryCityPicker:89` (`ConsumerStatefulWidget`), `_RegistryCityPickerState:98` (`ConsumerState`).
- `part of` на строке 1 → [J170](01_catalog_h.md#j170).

<a id="j178"></a>
### J178 · [`lib/management_registry/registry_common.dart`](../../lib/management_registry/registry_common.dart)

часть · [J170](01_catalog_h.md#j170) · 736 строк · 48 объявл. · из main NW

- `var` — `_bases:3`, `_states:4`, `_houseStates:10`, `_companyStates:15`, `_sortNames:26`, `_stages:31`, `_strong:152`, `_gap:157`.
- `function` — `_source:44`, `_text:55`, `_integer:59`, `_map:60`, `_items:65`, `_iso:67`, `_today:68`, `_date:69`, `_exclusive:80`, `_documentEnd:88`, `_effectiveEnd:95`, `registryTemporaryTerm:98`.
- `function` — `_period:110`, `_doc:117`, `_basis:122`, `_name:125`, `_line:128`, `_color:134`, `_muted:147`, `_busy:158`, `_empty:164`, `_message:179`, `_error:195`, `_toast:201`.
- `function` — `_accentText:207`, `_badge:212`, `_info:248`, `_panel:280`, `_values:306`, `_page:330`, `_open:338`, `_chooseDate:517`, `_day:527`, `_field:572`, `_dropdown:597`, `_confirm:633`.
- `function` — `_dialog:663`, `_formDialog:696`.
- `class` — `_Load:371` (`ConsumerWidget`), `_Pager:398` (`StatelessWidget`).
- `part of` на строке 1 → [J170](01_catalog_h.md#j170).

<a id="j179"></a>
### J179 · [`lib/management_registry/registry_company_card.dart`](../../lib/management_registry/registry_company_card.dart)

часть · [J170](01_catalog_h.md#j170) · 1 742 строк · 4 объявл. · из main NW

- `enum` — `_CompanyTab:3`.
- `function` — `_houseCount:14`.
- `class` — `_CompanyCard:26` (`StatefulWidget`), `_CompanyCardState:43` (`State`).
- `part of` на строке 1 → [J170](01_catalog_h.md#j170).

<a id="j180"></a>
### J180 · [`lib/management_registry/registry_company_history.dart`](../../lib/management_registry/registry_company_history.dart)

часть · [J170](01_catalog_h.md#j170) · 1 904 строк · 19 объявл. · из main NW

- `var` — `_periodLabels:5`.
- `function` — `_periodState:17`, `_historyDocument:23`, `_historyDates:34`, `_historyAddress:59`, `_hasNextCompany:68`, `_historyMeta:72`, `_managementSteps:97`, `_succession:281`, `_compareEvents:415`, `_factDetail:1044`.
- `class` — `_CompanyHistory:433` (`StatefulWidget`), `_CompanyHistoryState:442` (`State`), `_HouseRecordsGroup:845` (`StatefulWidget`), `_HouseRecordsGroupState:858` (`State`), `_CompanyUpdates:1072` (`StatefulWidget`), `_CompanyUpdatesState:1086` (`State`), `_ChangeGroup:1715` (`StatefulWidget`), `_ChangeGroupState:1734` (`State`).
- `part of` на строке 1 → [J170](01_catalog_h.md#j170).

<a id="j181"></a>
### J181 · [`lib/management_registry/registry_curation.dart`](../../lib/management_registry/registry_curation.dart)

часть · [J170](01_catalog_h.md#j170) · 357 строк · 10 объявл. · из main NW

- `var` — `_issueStates:3`.
- `class` — `_IssueFilters:10` (`StatefulWidget`), `_IssueFiltersState:25` (`State`), `_GroupAction:227` (`StatelessWidget`), `_IssueClaim:302` (`ConsumerStatefulWidget`), `_IssueClaimState:317` (`ConsumerState`).
- `function` — `_canCurate:212`, `_canGroup:218`, `_groupOf:224`, `_chosenRows:275`.
- `part of` на строке 1 → [J170](01_catalog_h.md#j170).

<a id="j182"></a>
### J182 · [`lib/management_registry/registry_edits.dart`](../../lib/management_registry/registry_edits.dart)

часть · [J170](01_catalog_h.md#j170) · 3 083 строк · 17 объявл. · из main NW

- `function` — `_canDecide:3`, `_currentGrant:6`, `_editHouse:22`, `_evidence:60`, `_affected:72`, `_decisionConfirmValues:98`, `_decisionConfirm:172`, `_accessChanged:1052`, `_editCompany:1583`, `_companyAction:1619`.
- `class` — `_DecisionForm:41` (`ConsumerStatefulWidget`), `_DecisionFormState:252` (`ConsumerState`), `_CompanyPicker:1055` (`ConsumerStatefulWidget`), `_CompanyPickerState:1064` (`ConsumerState`), `_TextCommand:1659` (`ConsumerStatefulWidget`), `_TextCommandState:1685` (`ConsumerState`).
- `var` — `_operations:50`.
- `part of` на строке 1 → [J170](01_catalog_h.md#j170).

<a id="j183"></a>
### J183 · [`lib/management_registry/registry_history.dart`](../../lib/management_registry/registry_history.dart)

часть · [J170](01_catalog_h.md#j170) · 523 строк · 7 объявл. · из main NW

- `function` — `_publicationTime:3`, `_canExport:11`, `_exportHouses:16`.
- `class` — `_RevisionHistory:75` (`StatefulWidget`), `_RevisionHistoryState:81` (`State`), `_VersionDiff:429` (`StatefulWidget`), `_VersionDiffState:441` (`State`).
- `part of` на строке 1 → [J170](01_catalog_h.md#j170).

<a id="j184"></a>
### J184 · [`lib/management_registry/registry_imports.dart`](../../lib/management_registry/registry_imports.dart)

часть · [J170](01_catalog_h.md#j170) · 4 246 строк · 20 объявл. · из main NW

- `function` — `_startUpload:3`, `_fields:738`, `_stats:771`, `_groupedChanges:2053`, `_sheetRow:2062`, `_changeTile:2738`, `_historyDiffPanels:2886`, `_tableDialog:3075`.
- `class` — `_Upload:9` (`ConsumerStatefulWidget`), `_UploadState:17` (`ConsumerState`), `_AdminHelp:509` (`StatelessWidget`), `_ImportCard:845` (`ConsumerStatefulWidget`), `_ImportCardState:858` (`ConsumerState`), `_Changes:2067` (`StatefulWidget`), `_ChangesState:2079` (`State`), `_PreviewIssueTile:2547` (`StatefulWidget`), `_PreviewIssueTileState:2556` (`State`), `_OriginalRows:3108` (`ConsumerStatefulWidget`), `_OriginalRowsState:3116` (`ConsumerState`).
- `var` — `_labels:652`.
- `part of` на строке 1 → [J170](01_catalog_h.md#j170).

<a id="j185"></a>
### J185 · [`lib/management_registry/registry_map_filter.dart`](../../lib/management_registry/registry_map_filter.dart)

библиотека · 231 строк · 7 объявл. · из main NW

- `var` — `_bases:7`, `registryPointFilterProvider:51`.
- `class` — `RegistryPointFilter:14`, `_Filter:40` (`AnyNotifier`), `RegistryPointFilterButton:54` (`ConsumerWidget`), `_FilterDialog:86` (`ConsumerStatefulWidget`), `_FilterDialogState:94` (`ConsumerState`).
- **I** 4 → [J006](01_catalog_k.md#j006) · **I** 5 → [J173](01_catalog_h.md#j173)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j186"></a>
### J186 · [`lib/management_registry/registry_monitor.dart`](../../lib/management_registry/registry_monitor.dart)

часть · [J170](01_catalog_h.md#j170) · 1 716 строк · 18 объявл. · из main NW

- `var` — `_dueRequest:4`, `_subscriptions:9`.
- `function` — `_tracksHouses:11`, `_sendFeedback:1136`.
- `class` — `_DeadlineButton:15` (`ConsumerWidget`), `_DeadlineBoard:46` (`StatefulWidget`), `_DeadlineBoardState:53` (`State`), `_SubscriptionFeed:425` (`ConsumerStatefulWidget`), `_SubscriptionFeedState:431` (`ConsumerState`), `_SubscriptionSettings:784` (`StatelessWidget`), `_SubscriptionForm:794` (`ConsumerStatefulWidget`), `_SubscriptionFormState:802` (`ConsumerState`), `_FeedbackForm:1143` (`ConsumerStatefulWidget`), `_FeedbackFormState:1150` (`ConsumerState`), `_FeedbackBoard:1338` (`StatelessWidget`), `_QualityBoard:1474` (`StatelessWidget`).
- `class` — `_PagedList:1577` (`StatefulWidget`), `_PagedListState:1593` (`State`).
- `part of` на строке 1 → [J170](01_catalog_h.md#j170).

<a id="j187"></a>
### J187 · [`lib/management_registry/registry_review.dart`](../../lib/management_registry/registry_review.dart)

часть · [J170](01_catalog_h.md#j170) · 1 245 строк · 15 объявл. · из main NW

- `var` — `_reviewSources:3`, `_reviewCategories:10`, `_summaryFields:27`, `_missingCounts:34`, `_wrongTotal:35`, `_licenseCheck:36`.
- `function` — `_reviewSource:21`, `_reviewHelp:235`, `_reviewIntro:286`, `_issuePage:555`.
- `class` — `_Review:38`, `_ReviewFiltersBar:351` (`StatelessWidget`), `_IssueCard:582` (`ConsumerWidget`), `_SummaryValues:1031` (`StatelessWidget`), `_ReviewEvidence:1094` (`ConsumerWidget`).
- `part of` на строке 1 → [J170](01_catalog_h.md#j170).

<a id="j188"></a>
### J188 · [`lib/management_registry/registry_service.dart`](../../lib/management_registry/registry_service.dart)

библиотека · 437 строк · 12 объявл. · из main NW

- `typedef` — `RegistryData:18`, `RegistryRequest:131`.
- `var` — `registryBasisLabels:20`, `registryServiceProvider:78`, `registryAccessProvider:86`, `_registryUpdates:103`, `registryRevisionProvider:113`, `registryPageProvider:141`.
- `class` — `RegistryAccess:27`, `RegistryService:194`.
- `function` — `registryRequest:136`, `refreshRegistry:188`.
- **I** 10 → [J006](01_catalog_k.md#j006) · **I** 11 → [J248](01_catalog_k.md#j248) · **I** 12 → [J437](01_catalog_k.md#j437) · **I** 13 → [J493](01_catalog_k.md#j493) · **I** 14 → [J519](01_catalog_k.md#j519) · **I** 15 → [J530](01_catalog_k.md#j530) · **I** 16 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:async`, `dart:convert`, `dart:typed_data`, `dio`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j189"></a>
### J189 · [`lib/management_registry/registry_workspace.dart`](../../lib/management_registry/registry_workspace.dart)

часть · [J170](01_catalog_h.md#j170) · 803 строк · 9 объявл. · из main NW

- `enum` — `_RegistryTask:3`.
- `class` — `_RegistryNavigation:7` (`StatelessWidget`), `_RegistryTools:147` (`StatefulWidget`), `_RegistryToolsState:155` (`State`), `_ScrollableHeaderArea:302` (`StatefulWidget`), `_ScrollableHeaderAreaState:310` (`State`), `_DialogScrollArea:439` (`StatefulWidget`), `_DialogScrollAreaState:453` (`State`), `_RegistryGuide:567` (`ConsumerWidget`).
- `part of` на строке 1 → [J170](01_catalog_h.md#j170).

<a id="j373"></a>
### J373 · [`lib/screens/registry_access_screen.dart`](../../lib/screens/registry_access_screen.dart)

библиотека · 1 037 строк · 9 объявл. · из main NW

- `typedef` — `_Map:11`.
- `function` — `_names:13`, `_actionLabels:20`, `_date:23`.
- `class` — `_Operator:27`, `RegistryAccessScreen:35` (`ConsumerStatefulWidget`), `_RegistryAccessState:43` (`ConsumerState`), `_ConfirmGrant:820` (`StatefulWidget`), `_ConfirmGrantState:832` (`State`).
- **I** 5 → [J006](01_catalog_k.md#j006) · **I** 6 → [J526](01_catalog_h.md#j526) · **I** 7 → [J543](01_catalog_a.md#j543) · **I** 8 → [J558](01_catalog_k.md#j558) · **I** 9 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`, `flutter_riverpod`, `intl`.

<a id="j526"></a>
### J526 · [`lib/services/registry_access_service.dart`](../../lib/services/registry_access_service.dart)

библиотека · 99 строк · 6 объявл. · из main NW

- `var` — `registryActionLabels:10`, `registryAccessServiceProvider:26`, `registryAccessSummaryProvider:31`.
- `function` — `registryStatusLabel:20`, `registryAccessError:77`.
- `class` — `RegistryAccessService:39`.
- **I** 4 → [J006](01_catalog_k.md#j006) · **I** 5 → [J437](01_catalog_k.md#j437) · **I** 6 → [J493](01_catalog_k.md#j493) · **I** 7 → [J530](01_catalog_k.md#j530) · **I** 8 → [J543](01_catalog_a.md#j543)
- Вне lib · `dio`, `flutter_riverpod`.

<a id="h06"></a>
## H06 · Котельные, телеметрия и цифровой двойник

Файлов 30, самостоятельных библиотек 29, частей 1. [Связи области](01_matrix.md#h06).

<a id="j203"></a>
### J203 · [`lib/models/boiler_house_models.dart`](../../lib/models/boiler_house_models.dart)

библиотека · 121 строк · 3 объявл. · из main NW

- `class` — `BoilerHouseResponse:8`, `BoilerHouseCreate:56`, `BoilerHouseUpdate:87`.
- **I** 2 → [J555](01_catalog_k.md#j555) · **I** 3 → [J215](01_catalog_i.md#j215) · **P** 5 → [J204](01_catalog_h.md#j204)
- Вне lib · `json_annotation`.

<a id="j204"></a>
### J204 · [`lib/models/boiler_house_models.g.dart`](../../lib/models/boiler_house_models.g.dart)

часть · [J203](01_catalog_h.md#j203) · генерация · 106 строк · 6 объявл. · из main NW

- `function` — `_$BoilerHouseResponseFromJson:9`, `_$BoilerHouseResponseToJson:32`, `_$BoilerHouseCreateFromJson:54`, `_$BoilerHouseCreateToJson:68`, `_$BoilerHouseUpdateFromJson:82`, `_$BoilerHouseUpdateToJson:95`.
- `part of` на строке 3 → [J203](01_catalog_h.md#j203).

<a id="j234"></a>
### J234 · [`lib/models/telemetry_models.dart`](../../lib/models/telemetry_models.dart)

библиотека · 2 809 строк · 39 объявл. · из main NW

- `function` — `_asDouble:9`, `_asInt:15`, `_asDate:22`.
- `class` — `UnitTelemetryModel:29`, `BoilerTelemetryLatestModel:255`, `BoilerTelemetryEventModel:515`, `TelemetryEventsJournalModel:614`, `BoilerTelemetryConfigModel:656`, `BoilerTelemetrySampleModel:751`, `BoilerTelemetryDeviceModel:857`, `TelemetryOverviewModel:898`, `BoilerHouseComparisonItemModel:966`, `BoilerDigitalTwinModel:1077`, `TelemetryScenarioInfo:1156`, `TelemetryFormat:1231`.
- `class` — `TelemetryAlertResolver:1348`, `BoilerEfficiencyBenchmarkModel:1428`, `EfficiencyDailyPointModel:1482`, `BoilerEfficiencyReportModel:1532`, `BoilerEfficiencySummaryItemModel:1652`, `MaintenanceTaskModel:1718`, `MaintenanceUnitProgressModel:1820`, `VerificationDueModel:1870`, `MaintenanceHistoryItemModel:1914`, `BoilerHouseMaintenanceOverviewModel:1946`, `IncidentTelemetryVerificationModel:2010`, `AppealVerificationItemModel:2140`.
- `class` — `BoilerHouseAppealsModel:2204`, `CommissioningPointModel:2259`, `BoilerTelemetryCommissioningModel:2313`, `DataQualityIssueModel:2367`, `TelemetryDataQualityModel:2393`, `PilotKpiMonitoringModel:2453`, `PilotKpiAppealsModel:2491`, `PilotKpiOperationsModel:2541`, `PilotKpiEfficiencyModel:2567`, `PilotKpiBoilerHouseRowModel:2616`, `PilotKpiReportModel:2674`, `IncidentTelemetryVerificationSummaryModel:2731`.
- **I** 7 → [J215](01_catalog_i.md#j215)
- Вне lib · `flutter`.

<a id="j244"></a>
### J244 · [`lib/providers/boiler_digital_twin_provider.dart`](../../lib/providers/boiler_digital_twin_provider.dart)

библиотека · 738 строк · 11 объявл. · из main NW

- `var` — `twinEvents:22`, `telemetryAlertsProvider:40`, `telemetryOverviewProvider:45`, `mapTelemetryRefreshProvider:51`, `incidentVerificationsSummaryProvider:213`, `boilerDigitalTwinProvider:309`.
- `function` — `_watchChanges:28`.
- `class` — `TelemetryOverviewNotifier:55` (`AnyNotifier`), `IncidentVerificationsSummaryNotifier:219` (`AnyNotifier`), `BoilerDigitalTwinState:268`, `BoilerDigitalTwinNotifier:314` (`AnyNotifier`).
- **I** 11 → [J006](01_catalog_k.md#j006) · **I** 12 → [J234](01_catalog_h.md#j234) · **I** 13 → [J446](01_catalog_h.md#j446) · **I** 14 → [J519](01_catalog_k.md#j519) · **I** 15 → [J521](01_catalog_k.md#j521) · **I** 16 → [J542](01_catalog_h.md#j542) · **I** 17 → [J543](01_catalog_a.md#j543) · **I** 18 → [J435](01_catalog_k.md#j435) · **I** 19 → [J572](01_catalog_k.md#j572) · **I** 20 → [J248](01_catalog_k.md#j248)
- Вне lib · `dart:async`, `flutter_riverpod`.

<a id="j301"></a>
### J301 · [`lib/screens/boiler_digital_twin_screen.dart`](../../lib/screens/boiler_digital_twin_screen.dart)

библиотека · 2 210 строк · 9 объявл. · из main NW

- `class` — `BoilerDigitalTwinScreen:39` (`ConsumerStatefulWidget`), `_BoilerDigitalTwinScreenState:57` (`ConsumerState`), `_StatusAndScenarioBar:1366` (`StatelessWidget`), `_TopKpiCardsRow:1479` (`StatelessWidget`), `_KpiGlassTile:1596` (`StatelessWidget`), `_StripMetric:1718`, `_PipelineStripCard:1730` (`StatelessWidget`), `_RecentEventsCard:1985` (`StatefulWidget`), `_RecentEventsCardState:2008` (`State`).
- **I** 17 → [J227](01_catalog_a.md#j227) · **I** 18 → [J234](01_catalog_h.md#j234) · **I** 19 → [J244](01_catalog_h.md#j244) · **I** 20 → [J506](01_catalog_a.md#j506) · **I** 21 → [J558](01_catalog_k.md#j558) · **I** 22 → [J652](01_catalog_h.md#j652) · **I** 23 → [J654](01_catalog_h.md#j654) · **I** 24 → [J655](01_catalog_h.md#j655) · **I** 25 → [J656](01_catalog_h.md#j656) · **I** 26 → [J657](01_catalog_h.md#j657)
- **I** 27 → [J658](01_catalog_h.md#j658) · **I** 28 → [J659](01_catalog_h.md#j659) · **I** 29 → [J660](01_catalog_h.md#j660) · **I** 30 → [J662](01_catalog_h.md#j662) · **I** 31 → [J663](01_catalog_h.md#j663) · **I** 32 → [J664](01_catalog_h.md#j664) · **I** 33 → [J681](01_catalog_h.md#j681) · **I** 34 → [J753](01_catalog_k.md#j753) · **I** 35 → [J302](01_catalog_h.md#j302) · **I** 36 → [J321](01_catalog_h.md#j321)
- **I** 37 → [J337](01_catalog_i.md#j337)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j302"></a>
### J302 · [`lib/screens/boiler_houses_comparison_screen.dart`](../../lib/screens/boiler_houses_comparison_screen.dart)

библиотека · 1 627 строк · 6 объявл. · из main NW

- `class` — `BoilerHousesComparisonScreen:32` (`ConsumerStatefulWidget`), `_BoilerHousesComparisonScreenState:47` (`ConsumerState`), `_ColHeader:1442` (`StatelessWidget`), `_SortableHeader:1464` (`StatelessWidget`), `_SummaryKpiCard:1519` (`StatelessWidget`), `_MiniMetric:1586` (`StatelessWidget`).
- **I** 20 → [J234](01_catalog_h.md#j234) · **I** 21 → [J248](01_catalog_k.md#j248) · **I** 22 → [J572](01_catalog_k.md#j572) · **I** 23 → [J244](01_catalog_h.md#j244) · **I** 24 → [J521](01_catalog_k.md#j521) · **I** 25 → [J542](01_catalog_h.md#j542) · **I** 26 → [J610](01_catalog_k.md#j610) · **I** 27 → [J558](01_catalog_k.md#j558) · **I** 28 → [J753](01_catalog_k.md#j753) · **I** 29 → [J301](01_catalog_h.md#j301)
- **I** 30 → [J570](01_catalog_h.md#j570)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`, `intl`.

<a id="j321"></a>
### J321 · [`lib/screens/digital_twin_pilot_kpi_screen.dart`](../../lib/screens/digital_twin_pilot_kpi_screen.dart)

библиотека · 1 260 строк · 6 объявл. · из main NW

- `class` — `DigitalTwinPilotKpiScreen:31` (`ConsumerStatefulWidget`), `_DigitalTwinPilotKpiScreenState:48` (`ConsumerState`), `_PilotKeyedSegmentedControl:861` (`StatelessWidget`), `_PilotHeroTile:939` (`StatelessWidget`), `_KpiSectionCard:1011` (`StatelessWidget`), `_BoilerHouseKpiRow:1079` (`StatelessWidget`).
- **I** 16 → [J572](01_catalog_k.md#j572) · **I** 21 → [J234](01_catalog_h.md#j234) · **I** 22 → [J447](01_catalog_k.md#j447) · **I** 23 → [J244](01_catalog_h.md#j244) · **I** 24 → [J446](01_catalog_h.md#j446) · **I** 25 → [J542](01_catalog_h.md#j542) · **I** 26 → [J610](01_catalog_k.md#j610) · **I** 27 → [J558](01_catalog_k.md#j558) · **I** 28 → [J657](01_catalog_h.md#j657) · **I** 29 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j438"></a>
### J438 · [`lib/services/boiler_house_service.dart`](../../lib/services/boiler_house_service.dart)

библиотека · 482 строк · 5 объявл. · из main NW

- `var` — `boilerHouseServiceProvider:17`.
- `class` — `BoilerHouseService:24`, `FootprintRequest:409`, `BuildingFootprintDetectionResult:426`, `ReassignManagerResult:455`.
- **I** 5 → [J203](01_catalog_h.md#j203) · **I** 6 → [J215](01_catalog_i.md#j215) · **I** 7 → [J278](01_catalog_k.md#j278) · **I** 8 → [J583](01_catalog_h.md#j583) · **I** 9 → [J437](01_catalog_k.md#j437) · **I** 10 → [J493](01_catalog_k.md#j493) · **I** 11 → [J539](01_catalog_k.md#j539) · **I** 12 → [J498](01_catalog_k.md#j498) · **I** 13 → [J445](01_catalog_k.md#j445) · **I** 14 → [J555](01_catalog_k.md#j555)
- **I** 15 → [J600](01_catalog_k.md#j600)
- Вне lib · `dart:math`, `dio`, `flutter_riverpod`, `latlong2`.

<a id="j542"></a>
### J542 · [`lib/services/telemetry_service.dart`](../../lib/services/telemetry_service.dart)

библиотека · 773 строк · 2 объявл. · из main NW

- `var` — `telemetryServiceProvider:20`.
- `class` — `TelemetryService:27`.
- **I** 12 → [J004](01_catalog_k.md#j004) · **I** 13 → [J234](01_catalog_h.md#j234) · **I** 14 → [J600](01_catalog_k.md#j600) · **I** 15 → [J437](01_catalog_k.md#j437) · **I** 16 → [J445](01_catalog_k.md#j445) · **I** 17 → [J493](01_catalog_k.md#j493) · **I** 18 → [J495](01_catalog_k.md#j495)
- Вне lib · `dart:convert`, `dio`, `drift`, `flutter_riverpod`.

<a id="j561"></a>
### J561 · [`lib/utils/boiler_hover_scope.dart`](../../lib/utils/boiler_hover_scope.dart)

библиотека · 148 строк · 2 объявл. · из main NW

- `class` — `BoilerHoverScope:9`.
- `function` — `computeBoilerHoverScope:50`.
- **I** 5 → [J211](01_catalog_h.md#j211) · **I** 6 → [J219](01_catalog_h.md#j219)

<a id="j562"></a>
### J562 · [`lib/utils/boiler_thermal_math.dart`](../../lib/utils/boiler_thermal_math.dart)

библиотека · 631 строк · 6 объявл. · из main NW

- `class` — `DirectHeatBalanceResult:18`, `HydraulicBalanceResult:45`, `TempCurveDeviationResult:75`, `ElectricalInputMetrics:102`, `ElectricalBalanceResult:123`, `BoilerThermalMath:147`.
- **I** 15 → [J234](01_catalog_h.md#j234)
- Вне lib · `dart:math`.

<a id="j647"></a>
### J647 · [`lib/widgets/boiler_house/boiler_3d_map_layer.dart`](../../lib/widgets/boiler_house/boiler_3d_map_layer.dart)

библиотека · 2 243 строк · 39 объявл. · из main NW

- `var` — `_postalCodePartRe:29`, `_regionPartRe:30`, `_cityPartRe:34`, `_ringBounds:726`.
- `function` — `formatMapStreetAddress:38`, `formatMapBoilerRoofLabel:65`, `doBuildingFootprintsOverlapSameBuilding:79`, `_buildingStatusPriority:103`, `_projectPoint:109`, `_validCenter:114`, `_smoothstep:117`, `_blendFootprint:124`, `_projectFootprint:165`, `_chimneyAnchor:281`, `computeBoiler3DScreenGeometry:339`, `computeHouse3DScreenGeometry:396`.
- `function` — `findHouse3DAtScreenPoint:439`, `findBoiler3DAtScreenPoint:489`, `_emitting:717`, `_geoBox:728`, `_pathFromPoints:1724`, `_solidVolume:1729`, `_paintPitchedRoof:1746`.
- `typedef` — `_Footprint:163`, `Building3DHit:597`, `_MapItem:706`, `_LabelKey:987`.
- `class` — `_ScreenBuilding:230`, `Boiler3DScreenGeometry:306`, `House3DScreenGeometry:365`, `Boiler3DBuildingLayer:537` (`StatefulWidget`), `Boiler3DBuildingLayerState:604` (`State`), `_BuildingScene:731`, `_EffectsPainter:939`, `_TextCache:989`, `RoofLabelGrid:1018`, `_BuildingPalette:1050`, `_Boiler3DBuildingPainter:1074`, `_OverlayPainter:1815`.
- **I** 22 → [J203](01_catalog_h.md#j203) · **I** 23 → [J219](01_catalog_h.md#j219) · **I** 24 → [J234](01_catalog_h.md#j234) · **I** 25 → [J583](01_catalog_h.md#j583) · **I** 26 → [J584](01_catalog_h.md#j584) · **I** 27 → [J650](01_catalog_h.md#j650)
- Вне lib · `dart:math`, `flutter`, `flutter_map`, `latlong2`.

<a id="j648"></a>
### J648 · [`lib/widgets/boiler_house/boiler_house_detail_sheet.dart`](../../lib/widgets/boiler_house/boiler_house_detail_sheet.dart)

библиотека · 1 710 строк · 8 объявл. · из main NW

- `function` — `isTechnicalAdditionalDataKey:49`, `showBoilerHouseDetailSheet:59`.
- `class` — `BoilerHouseDetailSheet:95` (`ConsumerStatefulWidget`), `_BoilerHouseDetailSheetState:128` (`ConsumerState`), `_CardHeaderRow:1242` (`StatelessWidget`), `_KpiBox:1280` (`StatelessWidget`), `_NetworkStatCell:1333` (`StatelessWidget`), `_BoilerHouseEquipmentCard:1383` (`StatelessWidget`).
- **I** 8 → [J173](01_catalog_h.md#j173) · **I** 9 → [J174](01_catalog_h.md#j174) · **I** 10 → [J764](01_catalog_h.md#j764) · **I** 11 → [J767](01_catalog_h.md#j767) · **I** 12 → [J783](01_catalog_h.md#j783) · **I** 13 → [J716](01_catalog_h.md#j716) · **I** 14 → [J780](01_catalog_k.md#j780) · **I** 20 → [J203](01_catalog_h.md#j203) · **I** 21 → [J206](01_catalog_h.md#j206) · **I** 22 → [J215](01_catalog_i.md#j215)
- **I** 23 → [J219](01_catalog_h.md#j219) · **I** 24 → [J227](01_catalog_a.md#j227) · **I** 25 → [J234](01_catalog_h.md#j234) · **I** 26 → [J244](01_catalog_h.md#j244) · **I** 27 → [J259](01_catalog_h.md#j259) · **I** 28 → [J278](01_catalog_k.md#j278) · **I** 29 → [J519](01_catalog_k.md#j519) · **I** 30 → [J610](01_catalog_k.md#j610) · **I** 31 → [J301](01_catalog_h.md#j301) · **I** 32 → [J446](01_catalog_h.md#j446)
- **I** 33 → [J447](01_catalog_k.md#j447) · **I** 34 → [J506](01_catalog_a.md#j506) · **I** 35 → [J558](01_catalog_k.md#j558) · **I** 36 → [J583](01_catalog_h.md#j583) · **I** 37 → [J584](01_catalog_h.md#j584) · **I** 38 → [J646](01_catalog_k.md#j646) · **I** 39 → [J681](01_catalog_h.md#j681) · **I** 40 → [J687](01_catalog_k.md#j687) · **I** 41 → [J753](01_catalog_k.md#j753) · **I** 42 → [J649](01_catalog_h.md#j649)
- **I** 43 → [J566](01_catalog_h.md#j566) · **I** 44 → [J570](01_catalog_h.md#j570)
- Вне lib · `flutter`, `flutter_riverpod`, `url_launcher`.

<a id="j649"></a>
### J649 · [`lib/widgets/boiler_house/boiler_house_mini_card.dart`](../../lib/widgets/boiler_house/boiler_house_mini_card.dart)

библиотека · 831 строк · 8 объявл. · из main NW

- `function` — `isNetworkEditorBlockingBoilerTap:24`, `boilerHouseDisplayTitle:29`, `formatNetworkLength:38`.
- `class` — `BoilerHouseMetrics:47`, `BoilerHouseMiniCard:221` (`StatelessWidget`), `_MiniMetricTile:615` (`StatelessWidget`), `_MiniBoilerEquipmentStrip:682` (`StatelessWidget`), `_MiniTelemetryStrip:778` (`StatelessWidget`).
- **I** 9 → [J203](01_catalog_h.md#j203) · **I** 10 → [J206](01_catalog_h.md#j206) · **I** 11 → [J211](01_catalog_h.md#j211) · **I** 12 → [J215](01_catalog_i.md#j215) · **I** 13 → [J219](01_catalog_h.md#j219) · **I** 14 → [J234](01_catalog_h.md#j234) · **I** 15 → [J259](01_catalog_h.md#j259) · **I** 16 → [J264](01_catalog_h.md#j264) · **I** 17 → [J558](01_catalog_k.md#j558) · **I** 18 → [J584](01_catalog_h.md#j584)
- **I** 19 → [J590](01_catalog_i.md#j590)
- Вне lib · `dart:math`, `flutter`.

<a id="j650"></a>
### J650 · [`lib/widgets/boiler_house/boiler_map_telemetry.dart`](../../lib/widgets/boiler_house/boiler_map_telemetry.dart)

библиотека · 54 строк · 2 объявл. · из main NW

- `function` — `mapTelemetryCaption:6`.
- `class` — `BoilerMapTelemetryChip:21` (`StatelessWidget`).
- **I** 3 → [J234](01_catalog_h.md#j234)
- Вне lib · `flutter`.

<a id="j651"></a>
### J651 · [`lib/widgets/boiler_house/digital_twin/boiler_3d_scene_layouts.dart`](../../lib/widgets/boiler_house/digital_twin/boiler_3d_scene_layouts.dart)

библиотека · 553 строк · 2 объявл. · из main NW

- `class` — `Boiler3DSlot:17`, `Boiler3DSceneLayout:47`.
- **I** 13 → [J234](01_catalog_h.md#j234) · **I** 14 → [J661](01_catalog_h.md#j661)
- Вне lib · `dart:math`, `dart:ui`.

<a id="j652"></a>
### J652 · [`lib/widgets/boiler_house/digital_twin/boiler_digital_twin_canvas.dart`](../../lib/widgets/boiler_house/digital_twin/boiler_digital_twin_canvas.dart)

библиотека · 2 311 строк · 9 объявл. · из main NW

- `class` — `BoilerDigitalTwinCanvas:29` (`StatefulWidget`), `_BoilerDigitalTwinCanvasState:51` (`State`), `_Boiler3DLiveOverlayPainter:1101`, `_ViewModeTogglePill:1406` (`StatelessWidget`), `_SceneTopStatusBadge:1492` (`StatelessWidget`), `_CollapsedAlertChip:1575` (`StatelessWidget`), `_PipeLegendChip:1626` (`StatelessWidget`), `_TwinAlertGlassBanner:1693` (`StatelessWidget`), `_BoilerHall25DPainter:1886`.
- **I** 23 → [J234](01_catalog_h.md#j234) · **I** 24 → [J558](01_catalog_k.md#j558) · **I** 25 → [J753](01_catalog_k.md#j753) · **I** 26 → [J651](01_catalog_h.md#j651) · **I** 27 → [J661](01_catalog_h.md#j661)
- Вне lib · `dart:math`, `dart:ui`, `flutter`.

<a id="j653"></a>
### J653 · [`lib/widgets/boiler_house/digital_twin/boiler_live_telemetry_banner.dart`](../../lib/widgets/boiler_house/digital_twin/boiler_live_telemetry_banner.dart)

библиотека · 319 строк · 2 объявл. · из main NW

- `class` — `BoilerLiveTelemetryBanner:21` (`ConsumerWidget`), `_LiveMetricChip:270` (`StatelessWidget`).
- **I** 14 → [J234](01_catalog_h.md#j234) · **I** 15 → [J244](01_catalog_h.md#j244) · **I** 16 → [J301](01_catalog_h.md#j301) · **I** 17 → [J558](01_catalog_k.md#j558) · **I** 18 → [J753](01_catalog_k.md#j753) · **I** 19 → [J663](01_catalog_h.md#j663)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j654"></a>
### J654 · [`lib/widgets/boiler_house/digital_twin/ios_telemetry_trend_sheet.dart`](../../lib/widgets/boiler_house/digital_twin/ios_telemetry_trend_sheet.dart)

библиотека · 3 063 строк · 21 объявл. · из main NW

- `function` — `showIosTelemetryTrendSheet:30`, `_drawDashedPath:2289`, `_drawTimeAxis:2299`, `_paintRightAnnotations:2335`.
- `class` — `IosTelemetryTrendSheet:64` (`ConsumerStatefulWidget`), `_IosTelemetryTrendSheetState:90` (`ConsumerState`), `_SectionTitle:1564` (`StatelessWidget`), `_SurfaceCard:1589` (`StatelessWidget`), `_ChartStatusBox:1609` (`StatelessWidget`), `_ParamRowData:1621`, `_ParamCard:1633` (`StatelessWidget`), `_ResponsiveGrid:1780` (`StatelessWidget`), `_LeakStatusBanner:1831` (`StatelessWidget`), `_MathVerificationStrip:1886` (`StatelessWidget`), `_DualTempChartCard:1982` (`StatelessWidget`), `_SplitFlowChartCard:2112` (`StatelessWidget`).
- `class` — `_LegendItem:2217` (`StatelessWidget`), `_TrendSeries:2269`, `_RightAnnotatedChartPainter:2380`, `_SplitFlowChartPainter:2554`, `_IosTrendChartPainter:2901`.
- **I** 16 → [J572](01_catalog_k.md#j572) · **I** 23 → [J234](01_catalog_h.md#j234) · **I** 24 → [J244](01_catalog_h.md#j244) · **I** 25 → [J542](01_catalog_h.md#j542) · **I** 26 → [J558](01_catalog_k.md#j558) · **I** 27 → [J562](01_catalog_h.md#j562) · **I** 28 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:math`, `flutter`, `flutter_riverpod`.

<a id="j655"></a>
### J655 · [`lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart`](../../lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart)

библиотека · 3 041 строк · 3 объявл. · из main NW

- `function` — `showTelemetrySettingsSheet:23`.
- `class` — `TelemetrySettingsSheet:43` (`ConsumerStatefulWidget`), `_TelemetrySettingsSheetState:59` (`ConsumerState`).
- **I** 14 → [J234](01_catalog_h.md#j234) · **I** 15 → [J244](01_catalog_h.md#j244) · **I** 16 → [J542](01_catalog_h.md#j542) · **I** 17 → [J446](01_catalog_h.md#j446) · **I** 18 → [J610](01_catalog_k.md#j610) · **I** 19 → [J760](01_catalog_k.md#j760) · **I** 20 → [J558](01_catalog_k.md#j558) · **I** 21 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:convert`, `flutter`, `flutter_riverpod`.

<a id="j656"></a>
### J656 · [`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart`](../../lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart)

библиотека · 1 807 строк · 11 объявл. · из main NW

- `function` — `_formatSlaMinutes:23`.
- `class` — `TwinAppealsTab:31` (`ConsumerStatefulWidget`), `_TwinAppealsTabState:53` (`ConsumerState`), `_AppealFilterPill:655` (`StatelessWidget`), `_AppealSlaTile:725` (`StatelessWidget`), `_FiveStepProgressStrip:791` (`StatelessWidget`), `_AppealCard:876` (`StatelessWidget`), `_EvidenceChip:1188` (`StatelessWidget`), `IncidentTelemetryVerificationCard:1229` (`ConsumerStatefulWidget`), `_IncidentTelemetryVerificationCardState:1259` (`ConsumerState`), `_InlineChoicePill:1754` (`StatelessWidget`).
- **I** 9 → [J572](01_catalog_k.md#j572) · **I** 14 → [J234](01_catalog_h.md#j234) · **I** 15 → [J244](01_catalog_h.md#j244) · **I** 16 → [J446](01_catalog_h.md#j446) · **I** 17 → [J542](01_catalog_h.md#j542) · **I** 18 → [J610](01_catalog_k.md#j610) · **I** 19 → [J558](01_catalog_k.md#j558) · **I** 20 → [J753](01_catalog_k.md#j753) · **I** 21 → [J570](01_catalog_h.md#j570)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j657"></a>
### J657 · [`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart`](../../lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart)

библиотека · 2 571 строк · 13 объявл. · из main NW

- `class` — `TwinEfficiencyTab:32` (`ConsumerStatefulWidget`), `_TwinEfficiencyTabState:71` (`ConsumerState`), `DailyEfficiencyChart:1406` (`StatefulWidget`), `_DailyEfficiencyChartState:1416` (`State`), `_IosKeyedSegmentedControl:1698` (`StatelessWidget`), `_IosActionPillButton:1787` (`StatelessWidget`), `_EfficiencyKpiCard:1850` (`StatelessWidget`), `_BalanceStatTile:1991` (`StatelessWidget`), `_DailyEfficiencyChartPainter:2078`, `_BenchmarksEditorDialog:2291` (`StatefulWidget`), `_BenchmarksEditorDialogState:2304` (`State`).
- `enum` — `_EfficiencyChartMetric:54`, `_EfficiencyViewMode:66`.
- **I** 16 → [J572](01_catalog_k.md#j572) · **I** 23 → [J234](01_catalog_h.md#j234) · **I** 24 → [J447](01_catalog_k.md#j447) · **I** 25 → [J244](01_catalog_h.md#j244) · **I** 26 → [J446](01_catalog_h.md#j446) · **I** 27 → [J542](01_catalog_h.md#j542) · **I** 28 → [J610](01_catalog_k.md#j610) · **I** 29 → [J558](01_catalog_k.md#j558) · **I** 30 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:math`, `flutter`, `flutter_riverpod`.

<a id="j658"></a>
### J658 · [`lib/widgets/boiler_house/digital_twin/twin_equipment_tab.dart`](../../lib/widgets/boiler_house/digital_twin/twin_equipment_tab.dart)

библиотека · 864 строк · 6 объявл. · из main NW

- `class` — `TwinEquipmentTab:19` (`StatefulWidget`), `_TwinEquipmentTabState:37` (`State`), `_EquipFilterBar:467` (`StatelessWidget`), `_PowerBalanceTile:547` (`StatelessWidget`), `_EquipmentUnitCard:610` (`StatelessWidget`), `_UnitActionChip:809` (`StatelessWidget`).
- **I** 15 → [J234](01_catalog_h.md#j234) · **I** 16 → [J558](01_catalog_k.md#j558) · **I** 17 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j659"></a>
### J659 · [`lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart`](../../lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart)

библиотека · 1 586 строк · 7 объявл. · из main NW

- `class` — `TwinEventsJournalTab:31` (`ConsumerStatefulWidget`), `_TwinEventsJournalTabState:63` (`ConsumerState`), `_LevelFilterCard:1049` (`StatelessWidget`), `_SlaPill:1139` (`StatelessWidget`), `_JournalDesktopRow:1187` (`StatelessWidget`), `_JournalMobileCard:1370` (`StatelessWidget`), `_EventActionsWrap:1515` (`StatelessWidget`).
- **I** 12 → [J572](01_catalog_k.md#j572) · **I** 20 → [J234](01_catalog_h.md#j234) · **I** 21 → [J244](01_catalog_h.md#j244) · **I** 22 → [J447](01_catalog_k.md#j447) · **I** 23 → [J446](01_catalog_h.md#j446) · **I** 24 → [J542](01_catalog_h.md#j542) · **I** 25 → [J610](01_catalog_k.md#j610) · **I** 26 → [J558](01_catalog_k.md#j558) · **I** 27 → [J674](01_catalog_k.md#j674) · **I** 28 → [J753](01_catalog_k.md#j753)
- **I** 29 → [J570](01_catalog_h.md#j570)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j660"></a>
### J660 · [`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart`](../../lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart)

библиотека · 1 557 строк · 12 объявл. · из main NW

- `class` — `TwinMaintenanceTab:27` (`ConsumerStatefulWidget`), `_TwinMaintenanceTabState:45` (`ConsumerState`), `_CompleteTaskResult:704`, `_CompleteMaintenanceDialog:716` (`StatefulWidget`), `_CompleteMaintenanceDialogState:724` (`State`), `_CreateTaskResult:878`, `_CreateMaintenanceTaskDialog:898` (`StatefulWidget`), `_CreateMaintenanceTaskDialogState:919` (`State`), `_MaintCounterCard:1176` (`StatelessWidget`), `_UnitRuntimeBarRow:1239` (`StatelessWidget`), `_MaintenanceTaskRow:1329` (`StatelessWidget`), `_VerificationRow:1471` (`StatelessWidget`).
- **I** 14 → [J572](01_catalog_k.md#j572) · **I** 19 → [J234](01_catalog_h.md#j234) · **I** 20 → [J244](01_catalog_h.md#j244) · **I** 21 → [J446](01_catalog_h.md#j446) · **I** 22 → [J542](01_catalog_h.md#j542) · **I** 23 → [J610](01_catalog_k.md#j610) · **I** 24 → [J558](01_catalog_k.md#j558) · **I** 25 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j661"></a>
### J661 · [`lib/widgets/boiler_house/digital_twin/twin_node_popover.dart`](../../lib/widgets/boiler_house/digital_twin/twin_node_popover.dart)

библиотека · 1 300 строк · 8 объявл. · из main NW

- `enum` — `TwinPipeKind:14`.
- `class` — `TwinNodePopoverCard:63` (`StatelessWidget`), `TwinPipePopoverCard:650` (`StatelessWidget`), `_DarkInfoPair:1054` (`StatelessWidget`), `_DarkGlassCloseButton:1092` (`StatelessWidget`), `_DarkActionButton:1125` (`StatelessWidget`), `_GlassCloseButton:1185` (`StatelessWidget`), `_GlassActionButton:1220` (`StatelessWidget`).
- **I** 10 → [J234](01_catalog_h.md#j234) · **I** 11 → [J558](01_catalog_k.md#j558) · **I** 12 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:ui`, `flutter`.

<a id="j662"></a>
### J662 · [`lib/widgets/boiler_house/digital_twin/twin_object_detail_dialog.dart`](../../lib/widgets/boiler_house/digital_twin/twin_object_detail_dialog.dart)

библиотека · 1 465 строк · 6 объявл. · из main NW

- `function` — `showTwinObjectDetailDialog:25`.
- `class` — `TwinObjectDetailView:67` (`ConsumerStatefulWidget`), `_TwinObjectDetailViewState:93` (`ConsumerState`), `_PassportPairRow:1186` (`StatelessWidget`), `_AccentCalloutTile:1280` (`StatelessWidget`), `_LiveParamPillRow:1342` (`StatelessWidget`).
- **I** 18 → [J206](01_catalog_h.md#j206) · **I** 19 → [J234](01_catalog_h.md#j234) · **I** 20 → [J244](01_catalog_h.md#j244) · **I** 21 → [J446](01_catalog_h.md#j446) · **I** 22 → [J661](01_catalog_h.md#j661)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j663"></a>
### J663 · [`lib/widgets/boiler_house/digital_twin/twin_shell_sections.dart`](../../lib/widgets/boiler_house/digital_twin/twin_shell_sections.dart)

библиотека · 1 127 строк · 9 объявл. · из main NW

- `enum` — `TwinSection:19`.
- `class` — `TwinNavigationRail:35` (`StatelessWidget`), `_SidebarActionTile:162` (`StatelessWidget`), `_NavTile:233` (`StatelessWidget`), `TwinCompactNavBar:341` (`StatefulWidget`), `_TwinCompactNavBarState:361` (`State`), `TwinDesktopSummaryPanel:525` (`StatelessWidget`), `_HeroKpiTile:870` (`StatelessWidget`), `_SideContourRow:1013` (`StatelessWidget`).
- **I** 14 → [J234](01_catalog_h.md#j234) · **I** 15 → [J558](01_catalog_k.md#j558) · **I** 16 → [J562](01_catalog_h.md#j562) · **I** 17 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j664"></a>
### J664 · [`lib/widgets/boiler_house/digital_twin/twin_training_network.dart`](../../lib/widgets/boiler_house/digital_twin/twin_training_network.dart)

библиотека · 227 строк · 3 объявл. · из main NW

- `class` — `TwinTrainingNetwork:9` (`StatefulWidget`), `_TwinTrainingNetworkState:18` (`State`), `_TrainingPipesPainter:177`.
- **I** 3 → [J234](01_catalog_h.md#j234) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j665"></a>
### J665 · [`lib/widgets/boiler_house_form_dialog.dart`](../../lib/widgets/boiler_house_form_dialog.dart)

библиотека · 1 064 строк · 2 объявл. · из main NW

- `class` — `BoilerHouseFormDialog:28` (`ConsumerStatefulWidget`), `_BoilerHouseFormDialogState:44` (`ConsumerState`).
- **I** 1 → [J780](01_catalog_k.md#j780) · **I** 7 → [J203](01_catalog_h.md#j203) · **I** 8 → [J215](01_catalog_i.md#j215) · **I** 9 → [J235](01_catalog_a.md#j235) · **I** 10 → [J248](01_catalog_k.md#j248) · **I** 11 → [J259](01_catalog_h.md#j259) · **I** 12 → [J265](01_catalog_k.md#j265) · **I** 13 → [J278](01_catalog_k.md#j278) · **I** 14 → [J438](01_catalog_h.md#j438) · **I** 15 → [J519](01_catalog_k.md#j519)
- **I** 16 → [J545](01_catalog_a.md#j545) · **I** 17 → [J558](01_catalog_k.md#j558) · **I** 18 → [J564](01_catalog_h.md#j564) · **I** 19 → [J583](01_catalog_h.md#j583) · **I** 20 → [J584](01_catalog_h.md#j584) · **I** 21 → [J595](01_catalog_k.md#j595) · **I** 22 → [J598](01_catalog_k.md#j598) · **I** 23 → [J610](01_catalog_k.md#j610) · **I** 24 → [J687](01_catalog_k.md#j687) · **I** 25 → [J753](01_catalog_k.md#j753)
- **I** 26 → [J760](01_catalog_k.md#j760)
- Вне lib · `flutter`, `flutter_riverpod`, `image_picker`, `latlong2`.

<a id="h07"></a>
## H07 · Тепловые сети и редактор схем

Файлов 14, самостоятельных библиотек 14, частей 0. [Связи области](01_matrix.md#h07).

<a id="j211"></a>
### J211 · [`lib/models/heating_network_models.dart`](../../lib/models/heating_network_models.dart)

библиотека · 2 047 строк · 50 объявл. · из main NW

- `var` — `kAllowedDnMm:9`, `kQuickDnMm:15`, `kAllowedPipeCounts:18`.
- `enum` — `NetworkNodeType:20`, `CompensatorType:45`, `CasingMaterial:63`, `CrossingUtilityType:81`, `NetworkDocumentType:101`, `PipeInspectionType:117`, `PipeInspectionResult:133`, `CorrosionState:150`, `NetworkNodeCondition:169`, `ValveType:188`, `ValveState:205`, `ValveLineRole:223`.
- `enum` — `PipeContour:242`, `TemporaryRepairType:275`, `ChamberStructureState:300`, `NetworkRole:317`, `PipeMaterial:335`, `InsulationType:356`, `LayingMethod:378`, `OdkStatus:398`, `SurfaceType:415`, `SegmentCondition:434`, `PressureClass:453`, `TempSchedule:471`.
- `enum` — `OwnerBalance:490`.
- `class` — `ValveItem:509`, `NodeEquipment:598`, `AbrisItem:661`, `CrossingItem:688`, `NetworkNodeModel:714`, `PipeSegmentModel:894`, `HeatingNetworkPhotoModel:1286`, `PipeInspectionModel:1339`, `NetworkBatchSyncResult:1432`, `DownstreamLocationModel:1490`, `DownstreamImpactModel:1528`, `EmergencySegmentAnalyticsModel:1590`.
- `class` — `TemporaryRepairItemModel:1659`, `Summary1TepBreakdownRow:1720`, `Summary1TepBoilerHouseRow:1752`, `Summary1TepNodeCountRow:1790`, `Summary1TepModel:1810`, `SegmentHeatLoadModel:1903`, `BoilerHouseHeatLoadSummaryModel:1959`, `NetworkLoadsAnalyticsModel:1991`.
- `function` — `_toInt:2035`, `_toDouble:2042`.
- Вне lib · `latlong2`.

<a id="j264"></a>
### J264 · [`lib/providers/network_editor_controller.dart`](../../lib/providers/network_editor_controller.dart)

библиотека · 2 119 строк · 15 объявл. · из main NW

- `function` — `defaultAimModeForPlatform:33`, `areNodesInSameComponent:115`, `shouldComputeSegmentHover:148`, `computeSnapActionHint:164`.
- `class` — `PipeBrushPreset:49`, `NetworkEditorState:254`, `PendingEdgeCut:530`, `SegmentDraftResult:540`, `NetworkEditorController:556` (`AnyNotifier`).
- `enum` — `NetworkEditorTool:218`, `AimInputMode:231`, `BuildingDrawingMode:239`.
- `typedef` — `BuildingSnapshot:241`, `VertexSnapshot:252`.
- `var` — `networkEditorProvider:2116`.
- **I** 19 → [J006](01_catalog_k.md#j006) · **I** 20 → [J203](01_catalog_h.md#j203) · **I** 21 → [J211](01_catalog_h.md#j211) · **I** 22 → [J219](01_catalog_h.md#j219) · **I** 23 → [J248](01_catalog_k.md#j248) · **I** 24 → [J278](01_catalog_k.md#j278) · **I** 25 → [J456](01_catalog_h.md#j456) · **I** 26 → [J519](01_catalog_k.md#j519) · **I** 27 → [J541](01_catalog_k.md#j541) · **I** 28 → [J583](01_catalog_h.md#j583)
- **I** 29 → [J584](01_catalog_h.md#j584)
- Вне lib · `dart:collection`, `dart:math`, `flutter`, `flutter_riverpod`, `latlong2`, `uuid`.

<a id="j456"></a>
### J456 · [`lib/services/heating_network_service.dart`](../../lib/services/heating_network_service.dart)

библиотека · 602 строк · 3 объявл. · из main NW

- `var` — `heatingNetworkServiceProvider:19`.
- `typedef` — `_NetworkSnapshot:26`.
- `class` — `HeatingNetworkService:28`.
- **I** 11 → [J211](01_catalog_h.md#j211) · **I** 12 → [J215](01_catalog_i.md#j215) · **I** 13 → [J278](01_catalog_k.md#j278) · **I** 14 → [J600](01_catalog_k.md#j600) · **I** 15 → [J437](01_catalog_k.md#j437) · **I** 16 → [J445](01_catalog_k.md#j445) · **I** 17 → [J493](01_catalog_k.md#j493)
- Вне lib · `dart:typed_data`, `dio`, `flutter_riverpod`.

<a id="j583"></a>
### J583 · [`lib/utils/heating_network_geometry.dart`](../../lib/utils/heating_network_geometry.dart)

библиотека · 1 446 строк · 54 объявл. · из main NW

- `var` — `kEarthRadiusM:20`, `kDefaultSegmentHitRadiusPt:21`, `kDefaultNodeHitRadiusPt:22`, `kDefaultSnapRadiusPt:23`, `kBoilerBuildingPolygonKey:857`, `kBoilerBuildingHeightMKey:858`, `kDefaultBoilerBuildingHeightM:859`, `_parsedBuildingRings:950`.
- `class` — `ProjectedCutPoint:25`, `SplitPolylineResult:41`, `NetworkHitCandidate:53`, `SnapTarget:74`, `SchematicConnectionHit:731`, `OrthoSnapResult:792`, `OsmBuildingMatch:1176`.
- `enum` — `NetworkHitKind:51`, `SnapTargetKind:72`.
- `function` — `haversineDistanceM:99`, `calculatePolylineLengthM:114`, `singlePipeLengthM:124`, `computeBBox:129`, `_toLocalMeters:148`, `projectPointOntoPolyline:156`, `_appendDistinct:200`, `splitPolylineAtPoints:207`, `distancePointToSegmentPx:269`, `hitTestNetworkAtScreenPoint:281`, `findSnapTargetAtScreenPoint:320`, `_valveMatchesContour:441`.
- `function` — `_extractValveBlocksForNode:454`, `findDownstreamImpactLocal:497`, `findDownstreamHouseIdsLocal:706`, `hitTestSchematicLinesAtScreenPoint:747`, `snapScreenPointToOrthoAngles:806`, `metersToScreenPixels:842`, `supplyReturnOffsetMetersForZoom:863`, `offsetPolylineMeters:877`, `cachedBuildingPolygon:952`, `isOsmBuildingFootprint:958`, `buildingPolygonForMap:963`, `parseBoilerBuildingPolygon:980`.
- `function` — `parseBoilerBuildingHeightM:1018`, `serializeBoilerBuildingPolygon:1033`, `polygonCentroid:1041`, `polygonAreaM2:1098`, `pointInPolygon:1119`, `pointInScreenPolygon:1137`, `defaultBoilerBuildingFootprint:1156`, `minDistanceToGeoRingM:1192`, `_extractOsmHeightM:1222`, `parseOsmMapBuildingsJson:1243`, `relocatedBuildingEntry:1339`, `snapToParallelWallOrSegment:1361`.
- `function` — `segmentReversedByFlow:1409`.
- **I** 13 → [J203](01_catalog_h.md#j203) · **I** 14 → [J211](01_catalog_h.md#j211) · **I** 15 → [J219](01_catalog_h.md#j219) · **E** 17 → [J563](01_catalog_h.md#j563) · **E** 18 → [J613](01_catalog_h.md#j613)
- Вне lib · `dart:collection`, `dart:math`, `dart:ui`, `latlong2`.

<a id="j584"></a>
### J584 · [`lib/utils/heating_network_styles.dart`](../../lib/utils/heating_network_styles.dart)

библиотека · 352 строк · 10 объявл. · из main NW

- `enum` — `NetworkColorMode:14`.
- `class` — `HeatingNetworkPalette:26`, `LegendSwatch:90`, `PipeVisualStyle:97`.
- `function` — `strokeWidthForDn:120`, `patternForLayingMethod:128`, `resolveNormalPipeColor:164`, `brightenPipeColorForHover:234`, `resolvePipeStyle:244`, `legendSwatchesForMode:321`.
- **I** 12 → [J211](01_catalog_h.md#j211)
- Вне lib · `flutter`, `flutter_map`.

<a id="j696"></a>
### J696 · [`lib/widgets/heating_network/network_editor_overlay.dart`](../../lib/widgets/heating_network/network_editor_overlay.dart)

библиотека · 3 205 строк · 21 объявл. · из main NW

- `function` — `buildNetworkEditorMapLayers:28`, `showNetworkDrawingHelpSheet:2349`.
- `class` — `_SnapPulseRing:672` (`StatefulWidget`), `_SnapPulseRingState:680` (`State`), `NetworkEditorOverlay:724` (`StatelessWidget`), `_QuickPipeBrushPicker:2001` (`StatelessWidget`), `PipeLineSampleSwatch:2185` (`StatelessWidget`), `_PipeLineSamplePainter:2218`, `_VisualDrawStepper:2278` (`StatelessWidget`), `_NetworkDrawingHelpSheet:2358` (`StatefulWidget`), `_NetworkDrawingHelpSheetState:2366` (`State`), `_HelpStepCard:2565` (`StatelessWidget`), `_IosSegmentTab:2648` (`StatelessWidget`), `_IosMiniToggle:2724` (`StatelessWidget`).
- `class` — `_HairlineDivider:2789` (`StatelessWidget`), `_IosDockButton:2804` (`StatelessWidget`), `_IosDockIconButton:2874` (`StatelessWidget`), `_IosBrushChip:2916` (`StatelessWidget`), `_CrosshairPainter:2988`, `_Interactive3DHandle:3023` (`StatefulWidget`), `_Interactive3DHandleState:3065` (`State`).
- **I** 17 → [J211](01_catalog_h.md#j211) · **I** 18 → [J219](01_catalog_h.md#j219) · **I** 19 → [J264](01_catalog_h.md#j264) · **I** 20 → [J558](01_catalog_k.md#j558) · **I** 21 → [J583](01_catalog_h.md#j583) · **I** 22 → [J584](01_catalog_h.md#j584) · **I** 23 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:async`, `flutter`, `flutter_map`, `latlong2`.

<a id="j697"></a>
### J697 · [`lib/widgets/heating_network/network_legend_pill.dart`](../../lib/widgets/heating_network/network_legend_pill.dart)

библиотека · 448 строк · 4 объявл. · из main NW

- `class` — `NetworkLegendPill:15` (`StatefulWidget`), `_NetworkLegendPillState:49` (`State`), `_LegendColorDots:380` (`StatelessWidget`), `_LegendLineSampleRow:412` (`StatelessWidget`).
- **I** 10 → [J211](01_catalog_h.md#j211) · **I** 11 → [J584](01_catalog_h.md#j584) · **I** 12 → [J753](01_catalog_k.md#j753) · **I** 13 → [J696](01_catalog_h.md#j696)
- Вне lib · `dart:math`, `flutter`.

<a id="j698"></a>
### J698 · [`lib/widgets/heating_network/network_map_layers.dart`](../../lib/widgets/heating_network/network_map_layers.dart)

библиотека · 1 431 строк · 15 объявл. · из main NW

- `function` — `_pipeJoints:21`, `buildHeatingNetworkPolylines:53`, `buildHeatingNetworkNodeMarkers:322`, `_buildNodeGlyph:439`, `segmentIntersectsBounds:1072`, `polylineMidpoint:1092`, `resolveIncidentDefectPoint:1119`, `buildEmergencyDefectMarkers:1146`, `buildTemporaryRepairMarkers:1237`.
- `class` — `PipeSegmentLabelsLayer:678` (`StatelessWidget`), `_PipeSegmentLabelsPainter:737`, `EmergencyPipePulseLayer:978` (`StatefulWidget`), `_EmergencyPipePulseLayerState:1000` (`State`), `ProtectionZoneLayer:1332` (`StatelessWidget`), `_ProtectionZonePainter:1366`.
- **I** 14 → [J211](01_catalog_h.md#j211) · **I** 15 → [J215](01_catalog_i.md#j215) · **I** 16 → [J583](01_catalog_h.md#j583) · **I** 17 → [J584](01_catalog_h.md#j584)
- Вне lib · `dart:math`, `flutter`, `flutter_map`, `latlong2`.

<a id="j699"></a>
### J699 · [`lib/widgets/heating_network/network_node_sheet.dart`](../../lib/widgets/heating_network/network_node_sheet.dart)

библиотека · 1 569 строк · 6 объявл. · из main NW

- `class` — `NetworkNodeSheetResult:25`, `NetworkNodeSheet:35` (`ConsumerStatefulWidget`), `_NetworkNodeSheetState:57` (`ConsumerState`).
- `function` — `_nodeTypePlainDescription:1508`, `_nodeHeaderIcon:1533`, `_nodeHeaderColor:1556`.
- **I** 16 → [J211](01_catalog_h.md#j211) · **I** 17 → [J248](01_catalog_k.md#j248) · **I** 18 → [J278](01_catalog_k.md#j278) · **I** 19 → [J456](01_catalog_h.md#j456) · **I** 20 → [J519](01_catalog_k.md#j519) · **I** 21 → [J610](01_catalog_k.md#j610) · **I** 22 → [J584](01_catalog_h.md#j584) · **I** 23 → [J760](01_catalog_k.md#j760)
- Вне lib · `file_picker`, `flutter`, `flutter_riverpod`, `image_picker`, `url_launcher`, `uuid`.

<a id="j700"></a>
### J700 · [`lib/widgets/heating_network/pipe_segment_mini_card.dart`](../../lib/widgets/heating_network/pipe_segment_mini_card.dart)

библиотека · 518 строк · 3 объявл. · из main NW

- `class` — `PipeSegmentMiniCard:16` (`StatelessWidget`), `_PropPill:443` (`StatelessWidget`), `_InfoLine:485` (`StatelessWidget`).
- **I** 9 → [J211](01_catalog_h.md#j211) · **I** 10 → [J558](01_catalog_k.md#j558) · **I** 11 → [J584](01_catalog_h.md#j584) · **I** 12 → [J696](01_catalog_h.md#j696)
- Вне lib · `dart:math`, `flutter`.

<a id="j701"></a>
### J701 · [`lib/widgets/heating_network/pipe_segment_sheet.dart`](../../lib/widgets/heating_network/pipe_segment_sheet.dart)

библиотека · 3 333 строк · 10 объявл. · из main NW

- `class` — `PipeSegmentSheetResult:28`, `PipeSegmentSheet:38` (`ConsumerStatefulWidget`), `_PipeSegmentSheetState:70` (`ConsumerState`), `_SectionTitle:2841` (`StatelessWidget`), `_HorizontalMouseScroll:2878` (`StatefulWidget`), `_HorizontalMouseScrollState:2887` (`State`), `_QuickSegmentPresetChip:2938` (`StatelessWidget`), `_LengthNudgeButton:2992` (`StatelessWidget`), `_AddInspectionDialog:3030` (`StatefulWidget`), `_AddInspectionDialogState:3047` (`State`).
- **I** 17 → [J211](01_catalog_h.md#j211) · **I** 18 → [J248](01_catalog_k.md#j248) · **I** 19 → [J278](01_catalog_k.md#j278) · **I** 20 → [J447](01_catalog_k.md#j447) · **I** 21 → [J456](01_catalog_h.md#j456) · **I** 22 → [J519](01_catalog_k.md#j519) · **I** 23 → [J610](01_catalog_k.md#j610) · **I** 24 → [J584](01_catalog_h.md#j584) · **I** 25 → [J760](01_catalog_k.md#j760) · **I** 26 → [J696](01_catalog_h.md#j696)
- Вне lib · `flutter`, `flutter_riverpod`, `image_picker`, `uuid`.

<a id="j702"></a>
### J702 · [`lib/widgets/heating_network/schematic_line_mini_card.dart`](../../lib/widgets/heating_network/schematic_line_mini_card.dart)

библиотека · 178 строк · 1 объявл. · из main NW

- `class` — `SchematicLineMiniCard:15` (`StatelessWidget`).
- **I** 10 → [J558](01_catalog_k.md#j558) · **I** 11 → [J583](01_catalog_h.md#j583) · **I** 12 → [J584](01_catalog_h.md#j584) · **I** 13 → [J649](01_catalog_h.md#j649)
- Вне lib · `dart:math`, `flutter`.

<a id="j703"></a>
### J703 · [`lib/widgets/heating_network/segment_end_node_picker.dart`](../../lib/widgets/heating_network/segment_end_node_picker.dart)

библиотека · 366 строк · 6 объявл. · из main NW

- `class` — `SegmentEndNodeOption:17`, `SegmentEndNodePickerSheet:94` (`StatefulWidget`), `_SegmentEndNodePickerSheetState:102` (`State`), `_OptionRow:257` (`StatelessWidget`).
- `var` — `kSegmentEndNodeOptions:33`.
- `function` — `showSegmentEndNodePicker:83`.
- **I** 12 → [J211](01_catalog_h.md#j211) · **I** 13 → [J558](01_catalog_k.md#j558) · **I** 14 → [J584](01_catalog_h.md#j584)
- Вне lib · `flutter`.

<a id="j704"></a>
### J704 · [`lib/widgets/heating_network/temporary_repair_mini_card.dart`](../../lib/widgets/heating_network/temporary_repair_mini_card.dart)

библиотека · 240 строк · 1 объявл. · из main NW

- `class` — `TemporaryRepairMiniCard:14` (`StatelessWidget`).
- **I** 9 → [J211](01_catalog_h.md#j211) · **I** 10 → [J215](01_catalog_i.md#j215) · **I** 11 → [J558](01_catalog_k.md#j558) · **I** 12 → [J584](01_catalog_h.md#j584)
- Вне lib · `dart:math`, `flutter`.

<a id="h08"></a>
## H08 · Оборудование, компоненты и дефекты

Файлов 6, самостоятельных библиотек 6, частей 0. [Связи области](01_matrix.md#h08).

<a id="j206"></a>
### J206 · [`lib/models/equipment_models.dart`](../../lib/models/equipment_models.dart)

библиотека · 1 797 строк · 21 объявл. · из main NW

- `var` — `kMwToGcalH:5`.
- `function` — `mwToGcalH:7`, `gcalHToMw:10`, `_toDouble:254`, `_toInt:260`, `_toMap:267`.
- `class` — `EquipmentCatalogs:14`, `EquipmentUnitBrief:280`, `BoilerEquipmentUnitModel:335`, `EquipmentComponentModel:490`, `EquipmentChangeDiffItem:681`, `EquipmentChangeLogModel:728`, `EquipmentDocumentModel:805`, `IncidentEquipmentDefectModel:872`, `IncidentEquipmentUnitImpact:999`, `IncidentEquipmentDefectDraft:1168`, `OfflineIncidentPowerImpact:1347`, `BoilerHouseEquipmentSummaryModel:1366`.
- `class` — `EquipmentUnitDetailModel:1658`, `ComponentReplaceResponseModel:1704`, `EquipmentBatchSyncResult:1741`.
- Вне lib · `dart:convert`, `flutter`.

<a id="j446"></a>
### J446 · [`lib/services/equipment_service.dart`](../../lib/services/equipment_service.dart)

библиотека · 644 строк · 6 объявл. · из main NW

- `var` — `equipmentServiceProvider:23`, `equipmentEvents:44`, `boilerHouseEquipmentSummaryProvider:60`.
- `function` — `affectsBoilerHouse:32`, `affectsEquipmentUnit:49`.
- `class` — `EquipmentService:81`.
- **I** 12 → [J006](01_catalog_k.md#j006) · **I** 13 → [J206](01_catalog_h.md#j206) · **I** 14 → [J215](01_catalog_i.md#j215) · **I** 15 → [J278](01_catalog_k.md#j278) · **I** 16 → [J600](01_catalog_k.md#j600) · **I** 17 → [J437](01_catalog_k.md#j437) · **I** 18 → [J445](01_catalog_k.md#j445) · **I** 19 → [J493](01_catalog_k.md#j493) · **I** 20 → [J519](01_catalog_k.md#j519) · **I** 21 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:typed_data`, `dio`, `flutter_riverpod`, `uuid`.

<a id="j680"></a>
### J680 · [`lib/widgets/equipment/component_replace_dialog.dart`](../../lib/widgets/equipment/component_replace_dialog.dart)

библиотека · 912 строк · 4 объявл. · из main NW

- `function` — `showComponentReplaceDialog:16`, `computeReplacePreviewDelta:36`.
- `class` — `_ComponentReplaceDialog:70` (`ConsumerStatefulWidget`), `_ComponentReplaceDialogState:88` (`ConsumerState`).
- **I** 10 → [J206](01_catalog_h.md#j206) · **I** 11 → [J446](01_catalog_h.md#j446) · **I** 12 → [J519](01_catalog_k.md#j519) · **I** 13 → [J610](01_catalog_k.md#j610)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j681"></a>
### J681 · [`lib/widgets/equipment/equipment_unit_detail_sheet.dart`](../../lib/widgets/equipment/equipment_unit_detail_sheet.dart)

библиотека · 3 157 строк · 11 объявл. · из main NW

- `function` — `showEquipmentUnitDetailSheet:28`, `showCreateEquipmentUnitDialog:51`.
- `class` — `EquipmentUnitDetailSheet:61` (`ConsumerStatefulWidget`), `_EquipmentUnitDetailSheetState:80` (`ConsumerState`), `_SmallTag:2167` (`StatelessWidget`), `_CreateEquipmentUnitDialog:2194` (`ConsumerStatefulWidget`), `_CreateEquipmentUnitDialogState:2204` (`ConsumerState`), `_EditUnitPassportDialog:2569` (`ConsumerStatefulWidget`), `_EditUnitPassportDialogState:2579` (`ConsumerState`), `_ComponentFormDialog:2839` (`ConsumerStatefulWidget`), `_ComponentFormDialogState:2855` (`ConsumerState`).
- **I** 17 → [J206](01_catalog_h.md#j206) · **I** 18 → [J227](01_catalog_a.md#j227) · **I** 19 → [J446](01_catalog_h.md#j446) · **I** 20 → [J506](01_catalog_a.md#j506) · **I** 21 → [J519](01_catalog_k.md#j519) · **I** 22 → [J610](01_catalog_k.md#j610) · **I** 23 → [J558](01_catalog_k.md#j558) · **I** 24 → [J753](01_catalog_k.md#j753) · **I** 25 → [J680](01_catalog_h.md#j680)
- Вне lib · `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `url_launcher`, `uuid`.

<a id="j682"></a>
### J682 · [`lib/widgets/equipment/incident_equipment_defect_picker.dart`](../../lib/widgets/equipment/incident_equipment_defect_picker.dart)

библиотека · 2 055 строк · 6 объявл. · из main NW

- `class` — `IncidentEquipmentDefectPicker:30` (`ConsumerStatefulWidget`), `_IncidentEquipmentDefectPickerState:91` (`ConsumerState`), `_PerUnitIncidentCard:905` (`StatefulWidget`), `_PerUnitIncidentCardState:951` (`State`), `_SelectedBoilerSpecsPreview:1569` (`StatelessWidget`), `_DefectDraftCard:1686` (`StatelessWidget`).
- **I** 25 → [J206](01_catalog_h.md#j206) · **I** 26 → [J446](01_catalog_h.md#j446) · **I** 27 → [J558](01_catalog_k.md#j558) · **I** 28 → [J681](01_catalog_h.md#j681)
- Вне lib · `flutter`, `flutter_riverpod`, `uuid`.

<a id="j683"></a>
### J683 · [`lib/widgets/equipment/incident_equipment_defects_card.dart`](../../lib/widgets/equipment/incident_equipment_defects_card.dart)

библиотека · 798 строк · 2 объявл. · из main NW

- `class` — `IncidentEquipmentDefectsCard:22` (`ConsumerStatefulWidget`), `_IncidentEquipmentDefectsCardState:39` (`ConsumerState`).
- **I** 13 → [J206](01_catalog_h.md#j206) · **I** 14 → [J215](01_catalog_i.md#j215) · **I** 15 → [J446](01_catalog_h.md#j446) · **I** 16 → [J558](01_catalog_k.md#j558) · **I** 17 → [J646](01_catalog_k.md#j646) · **I** 18 → [J753](01_catalog_k.md#j753) · **I** 19 → [J680](01_catalog_h.md#j680) · **I** 20 → [J681](01_catalog_h.md#j681)
- Вне lib · `flutter`, `flutter_riverpod`.
