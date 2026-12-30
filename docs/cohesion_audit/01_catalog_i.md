# 01 · Инциденты и коммуникации · I

[К инвентаризации](01_inventory_and_map.md) · [Реестр файлов](01_files.md) · [Матрица](01_matrix.md) · [Прямые импорты](01_boundary_imports.md)

Здесь собраны все файлы соответствующих функциональных областей из разных каталогов. В каждой записи указан полный путь. Идентификаторы J постоянны для этого снимка. Номер после имени обозначает строку объявления. Для класса в скобках приведён выбранный базовый тип из разрешённой иерархии Flutter, Riverpod или Drift, если он найден.

Связи указаны по строкам директив. I — import, E — export, P — part, знак + указывает на условную альтернативу. Обратная принадлежность part of указана у части. Внешние библиотеки сгруппированы по пакету. Служебные методы и поля классов в перечень верхнеуровневых объявлений не входят.

[I01 Инциденты, обращения и их карточки](#i01) · [I02 Чат по инциденту и прочтение сообщений](#i02) · [I03 ИИ-ответы на обращения и диктовка](#i03) · [I04 Печать и отчёты по инцидентам](#i04) · [I05 WhatsApp, рассылки, доставки и черновики](#i05) · [I06 Объявления](#i06)

<a id="i01"></a>
## I01 · Инциденты, обращения и их карточки

Файлов 39, самостоятельных библиотек 35, частей 4. [Связи области](01_matrix.md#i01).

<a id="j215"></a>
### J215 · [`lib/models/incident_models.dart`](../../lib/models/incident_models.dart)

библиотека · 1 126 строк · 15 объявл. · из main NW

- `function` — `isWithdrawnGisStatus:7`, `incidentSeverityCode:12`.
- `enum` — `IncidentStatus:21`, `AudienceType:57`.
- `class` — `NotificationConfig:86`, `SavedLocationInfo:103`, `AffectedHouseDetail:138`, `BoilerHouseSummary:160`, `IncidentResponse:192`, `PhotoInfo:539`, `AffectedHouseCreate:559`, `IncidentCreate:579`, `IncidentUpdate:662`, `IncidentCommentAuthor:943`, `IncidentComment:983`.
- **I** 2 → [J555](01_catalog_k.md#j555) · **I** 3 → [J206](01_catalog_h.md#j206) · **P** 5 → [J216](01_catalog_i.md#j216)
- Вне lib · `json_annotation`.

<a id="j216"></a>
### J216 · [`lib/models/incident_models.g.dart`](../../lib/models/incident_models.g.dart)

часть · [J215](01_catalog_i.md#j215) · генерация · 681 строк · 24 объявл. · из main NW

- `function` — `_$NotificationConfigFromJson:9`, `_$NotificationConfigToJson:20`, `_$SavedLocationInfoFromJson:33`, `_$SavedLocationInfoToJson:46`, `_$AffectedHouseDetailFromJson:59`, `_$AffectedHouseDetailToJson:73`, `_$BoilerHouseSummaryFromJson:84`, `_$BoilerHouseSummaryToJson:98`, `_$IncidentResponseFromJson:112`, `_$IncidentResponseToJson:246`, `_$PhotoInfoFromJson:344`, `_$PhotoInfoToJson:351`.
- `function` — `_$AffectedHouseCreateFromJson:358`, `_$AffectedHouseCreateToJson:367`, `_$IncidentCreateFromJson:377`, `_$IncidentCreateToJson:437`, `_$IncidentUpdateFromJson:477`, `_$IncidentUpdateToJson:555`, `_$IncidentCommentAuthorFromJson:613`, `_$IncidentCommentAuthorToJson:624`, `_$IncidentCommentFromJson:635`, `_$IncidentCommentToJson:663`.
- `var` — `_$AudienceTypeEnumMap:27`, `_$IncidentStatusEnumMap:337`.
- `part of` на строке 3 → [J215](01_catalog_i.md#j215).

<a id="j250"></a>
### J250 · [`lib/providers/incident_card_settings.dart`](../../lib/providers/incident_card_settings.dart)

библиотека · 184 строк · 5 объявл. · из main NW

- `class` — `IncidentCardField:14`, `IncidentCardSettings:123` (`AnyNotifier`).
- `var` — `kIncidentCardFields:34`, `kIncidentCardFieldDefaults:110`, `incidentCardSettingsProvider:118`.
- **I** 7 → [J557](01_catalog_k.md#j557)
- Вне lib · `dart:convert`, `flutter`, `flutter_riverpod`, `shared_preferences`.

<a id="j251"></a>
### J251 · [`lib/providers/incident_form_controller.dart`](../../lib/providers/incident_form_controller.dart)

библиотека · 1 624 строк · 1 объявл. · из main NW

- `class` — `IncidentFormController:31` (`AnyNotifier`).
- **I** 6 → [J206](01_catalog_h.md#j206) · **I** 7 → [J215](01_catalog_i.md#j215) · **I** 8 → [J211](01_catalog_h.md#j211) · **I** 9 → [J219](01_catalog_h.md#j219) · **I** 10 → [J456](01_catalog_h.md#j456) · **I** 11 → [J468](01_catalog_i.md#j468) · **I** 12 → [J543](01_catalog_a.md#j543) · **I** 13 → [J244](01_catalog_h.md#j244) · **I** 14 → [J265](01_catalog_k.md#j265) · **I** 15 → [J248](01_catalog_k.md#j248)
- **I** 16 → [J278](01_catalog_k.md#j278) · **I** 17 → [J581](01_catalog_k.md#j581) · **I** 18 → [J583](01_catalog_h.md#j583) · **I** 19 → [J227](01_catalog_a.md#j227) · **I** 20 → [J506](01_catalog_a.md#j506) · **I** 21 → [J600](01_catalog_k.md#j600) · **I** 22 → [J253](01_catalog_i.md#j253) · **I** 23 → [J557](01_catalog_k.md#j557) · **E** 24 → [J253](01_catalog_i.md#j253) · **P** 26 → [J252](01_catalog_i.md#j252)
- Вне lib · `dart:typed_data`, `dio`, `flutter`, `riverpod_annotation`, `uuid`.

<a id="j252"></a>
### J252 · [`lib/providers/incident_form_controller.g.dart`](../../lib/providers/incident_form_controller.g.dart)

часть · [J251](01_catalog_i.md#j251) · генерация · 109 строк · 5 объявл. · из main NW

- `var` — `incidentFormControllerProvider:13`.
- `class` — `IncidentFormControllerProvider:15`, `IncidentFormControllerFamily:65`, `_$IncidentFormController:90` (`AnyNotifier`).
- `function` — `_$incidentFormControllerHash:62`.
- `part of` на строке 3 → [J251](01_catalog_i.md#j251).

<a id="j253"></a>
### J253 · [`lib/providers/incident_form_state.dart`](../../lib/providers/incident_form_state.dart)

библиотека · 77 строк · 1 объявл. · из main NW

- `class` — `IncidentFormState:8`.
- **I** 2 → [J206](01_catalog_h.md#j206) · **I** 3 → [J215](01_catalog_i.md#j215) · **P** 5 → [J254](01_catalog_i.md#j254)
- Вне lib · `freezed_annotation`.

<a id="j254"></a>
### J254 · [`lib/providers/incident_form_state.freezed.dart`](../../lib/providers/incident_form_state.freezed.dart)

часть · [J253](01_catalog_i.md#j253) · генерация · 476 строк · 8 объявл. · из main NW

- `function` — `_$identity:13`.
- `mixin` — `_$IncidentFormState:15`.
- `class` — `$IncidentFormStateCopyWith:64`, `_$IncidentFormStateCopyWithImpl:76`, `_IncidentFormState:272`, `_$IncidentFormStateCopyWith:401`, `__$IncidentFormStateCopyWithImpl:413`.
- `extension` — `IncidentFormStatePatterns:140`.
- `part of` на строке 6 → [J253](01_catalog_i.md#j253).

<a id="j255"></a>
### J255 · [`lib/providers/incident_providers.dart`](../../lib/providers/incident_providers.dart)

библиотека · 642 строк · 14 объявл. · из main NW

- `enum` — `IncidentQuickFilter:22`, `IncidentPeriod:23`, `IncidentTelemetryFilter:24`.
- `class` — `IncidentFilterState:26`, `IncidentFilter:73` (`AnyNotifier`), `_ThrottleWithTrailingStreamTransformer:106`, `IncidentViewModel:163`.
- `var` — `allIncidentsProvider:97`, `incidentViewModelsProvider:218`, `filteredIncidentsProvider:501`.
- `function` — `_journalAddress:247`, `_createViewModel:263`, `_computeColorStatus:474`, `singleIncident:599`.
- **I** 4 → [J006](01_catalog_k.md#j006) · **I** 5 → [J215](01_catalog_i.md#j215) · **I** 6 → [J234](01_catalog_h.md#j234) · **I** 7 → [J244](01_catalog_h.md#j244) · **I** 8 → [J278](01_catalog_k.md#j278) · **I** 9 → [J468](01_catalog_i.md#j468) · **I** 10 → [J519](01_catalog_k.md#j519) · **I** 11 → [J543](01_catalog_a.md#j543) · **I** 13 → [J545](01_catalog_a.md#j545) · **I** 14 → [J235](01_catalog_a.md#j235)
- **I** 15 → [J576](01_catalog_d.md#j576) · **I** 16 → [J590](01_catalog_i.md#j590) · **I** 17 → [J589](01_catalog_i.md#j589) · **I** 18 → [J570](01_catalog_h.md#j570) · **P** 20 → [J256](01_catalog_i.md#j256)
- Вне lib · `dart:async`, `flutter_riverpod`, `riverpod_annotation`.

<a id="j256"></a>
### J256 · [`lib/providers/incident_providers.g.dart`](../../lib/providers/incident_providers.g.dart)

часть · [J255](01_catalog_i.md#j255) · генерация · 139 строк · 8 объявл. · из main NW

- `var` — `incidentFilterProvider:13`, `singleIncidentProvider:65`.
- `class` — `IncidentFilterProvider:15`, `_$IncidentFilter:46` (`AnyNotifier`), `SingleIncidentProvider:67`, `SingleIncidentFamily:123`.
- `function` — `_$incidentFilterHash:44`, `_$singleIncidentHash:121`.
- `part of` на строке 3 → [J255](01_catalog_i.md#j255).

<a id="j257"></a>
### J257 · [`lib/providers/incident_writes.dart`](../../lib/providers/incident_writes.dart)

библиотека · 67 строк · 2 объявл. · из main NW

- `function` — `setIncidentClosed:15`, `resolveIncidentRepair:52`.
- **I** 3 → [J215](01_catalog_i.md#j215) · **I** 4 → [J227](01_catalog_a.md#j227) · **I** 5 → [J278](01_catalog_k.md#j278) · **I** 6 → [J456](01_catalog_h.md#j456) · **I** 7 → [J468](01_catalog_i.md#j468) · **I** 8 → [J506](01_catalog_a.md#j506) · **I** 9 → [J600](01_catalog_k.md#j600) · **I** 10 → [J248](01_catalog_k.md#j248) · **I** 11 → [J265](01_catalog_k.md#j265)
- Вне lib · `flutter_riverpod`.

<a id="j337"></a>
### J337 · [`lib/screens/incident_detail_screen.dart`](../../lib/screens/incident_detail_screen.dart)

библиотека · 1 614 строк · 3 объявл. · из main NW

- `class` — `_SheetHouseItem:46`, `IncidentDetailScreen:53` (`ConsumerStatefulWidget`), `_IncidentDetailScreenState:62` (`ConsumerState`).
- **I** 5 → [J211](01_catalog_h.md#j211) · **I** 6 → [J120](01_catalog_f.md#j120) · **I** 7 → [J215](01_catalog_i.md#j215) · **I** 8 → [J227](01_catalog_a.md#j227) · **I** 9 → [J244](01_catalog_h.md#j244) · **I** 10 → [J255](01_catalog_i.md#j255) · **I** 11 → [J265](01_catalog_k.md#j265) · **I** 12 → [J441](01_catalog_i.md#j441) · **I** 13 → [J257](01_catalog_i.md#j257) · **I** 14 → [J467](01_catalog_i.md#j467)
- **I** 15 → [J468](01_catalog_i.md#j468) · **I** 16 → [J506](01_catalog_a.md#j506) · **I** 17 → [J519](01_catalog_k.md#j519) · **I** 18 → [J543](01_catalog_a.md#j543) · **I** 19 → [J558](01_catalog_k.md#j558) · **I** 20 → [J559](01_catalog_i.md#j559) · **I** 21 → [J600](01_catalog_k.md#j600) · **I** 22 → [J653](01_catalog_h.md#j653) · **I** 23 → [J656](01_catalog_h.md#j656) · **I** 24 → [J663](01_catalog_h.md#j663)
- **I** 25 → [J683](01_catalog_h.md#j683) · **I** 26 → [J688](01_catalog_d.md#j688) · **I** 27 → [J689](01_catalog_d.md#j689) · **I** 28 → [J730](01_catalog_i.md#j730) · **I** 29 → [J731](01_catalog_i.md#j731) · **I** 30 → [J733](01_catalog_i.md#j733) · **I** 31 → [J737](01_catalog_d.md#j737) · **I** 32 → [J740](01_catalog_i.md#j740) · **I** 33 → [J741](01_catalog_i.md#j741) · **I** 34 → [J742](01_catalog_i.md#j742)
- **I** 35 → [J743](01_catalog_i.md#j743) · **I** 36 → [J744](01_catalog_i.md#j744) · **I** 37 → [J745](01_catalog_i.md#j745) · **I** 38 → [J746](01_catalog_i.md#j746) · **I** 39 → [J750](01_catalog_i.md#j750) · **I** 40 → [J753](01_catalog_k.md#j753) · **I** 41 → [J301](01_catalog_h.md#j301) · **I** 42 → [J336](01_catalog_i.md#j336) · **I** 43 → [J338](01_catalog_i.md#j338) · **I** 44 → [J570](01_catalog_h.md#j570)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j338"></a>
### J338 · [`lib/screens/incident_form_screen.dart`](../../lib/screens/incident_form_screen.dart)

библиотека · 2 640 строк · 3 объявл. · из main NW

- `class` — `IncidentFormScreen:33` (`ConsumerStatefulWidget`), `_IncidentFormScreenState:72` (`ConsumerState`), `_TypeField:2595` (`StatelessWidget`).
- **I** 4 → [J211](01_catalog_h.md#j211) · **I** 5 → [J120](01_catalog_f.md#j120) · **I** 6 → [J215](01_catalog_i.md#j215) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J244](01_catalog_h.md#j244) · **I** 9 → [J251](01_catalog_i.md#j251) · **I** 10 → [J259](01_catalog_h.md#j259) · **I** 11 → [J784](01_catalog_i.md#j784) · **I** 12 → [J506](01_catalog_a.md#j506) · **I** 13 → [J543](01_catalog_a.md#j543)
- **I** 14 → [J646](01_catalog_k.md#j646) · **I** 15 → [J653](01_catalog_h.md#j653) · **I** 16 → [J682](01_catalog_h.md#j682) · **I** 17 → [J698](01_catalog_h.md#j698) · **I** 18 → [J752](01_catalog_i.md#j752) · **I** 19 → [J753](01_catalog_k.md#j753) · **I** 20 → [J716](01_catalog_h.md#j716) · **I** 21 → [J566](01_catalog_h.md#j566) · **I** 22 → [J558](01_catalog_k.md#j558) · **I** 23 → [J576](01_catalog_d.md#j576)
- **I** 24 → [J591](01_catalog_i.md#j591) · **I** 25 → [J519](01_catalog_k.md#j519) · **I** 26 → [J545](01_catalog_a.md#j545) · **I** 27 → [J235](01_catalog_a.md#j235) · **I** 28 → [J760](01_catalog_k.md#j760) · **I** 30 → [J570](01_catalog_h.md#j570) · **I** 31 → [J219](01_catalog_h.md#j219)
- Вне lib · `flutter`, `flutter_riverpod`, `freezed_annotation`, `intl`.

<a id="j339"></a>
### J339 · [`lib/screens/incident_list_screen.dart`](../../lib/screens/incident_list_screen.dart)

библиотека · 1 837 строк · 2 объявл. · из main NW

- `class` — `IncidentListScreen:38` (`ConsumerStatefulWidget`), `_IncidentListScreenState:56` (`ConsumerState`).
- **I** 4 → [J120](01_catalog_f.md#j120) · **I** 5 → [J215](01_catalog_i.md#j215) · **I** 6 → [J588](01_catalog_i.md#j588) · **I** 7 → [J727](01_catalog_i.md#j727) · **I** 8 → [J227](01_catalog_a.md#j227) · **I** 9 → [J244](01_catalog_h.md#j244) · **I** 10 → [J248](01_catalog_k.md#j248) · **I** 11 → [J250](01_catalog_i.md#j250) · **I** 12 → [J255](01_catalog_i.md#j255) · **I** 13 → [J257](01_catalog_i.md#j257)
- **I** 14 → [J265](01_catalog_k.md#j265) · **I** 15 → [J278](01_catalog_k.md#j278) · **I** 16 → [J441](01_catalog_i.md#j441) · **I** 17 → [J467](01_catalog_i.md#j467) · **I** 18 → [J468](01_catalog_i.md#j468) · **I** 19 → [J506](01_catalog_a.md#j506) · **I** 20 → [J543](01_catalog_a.md#j543) · **I** 21 → [J545](01_catalog_a.md#j545) · **I** 22 → [J558](01_catalog_k.md#j558) · **I** 23 → [J559](01_catalog_i.md#j559)
- **I** 24 → [J600](01_catalog_k.md#j600) · **I** 25 → [J690](01_catalog_d.md#j690) · **I** 26 → [J688](01_catalog_d.md#j688) · **I** 27 → [J689](01_catalog_d.md#j689) · **I** 28 → [J728](01_catalog_i.md#j728) · **I** 29 → [J729](01_catalog_i.md#j729) · **I** 30 → [J749](01_catalog_i.md#j749) · **I** 31 → [J750](01_catalog_i.md#j750) · **I** 32 → [J752](01_catalog_i.md#j752) · **I** 33 → [J753](01_catalog_k.md#j753)
- **I** 34 → [J301](01_catalog_h.md#j301) · **I** 35 → [J337](01_catalog_i.md#j337) · **I** 36 → [J338](01_catalog_i.md#j338)
- Вне lib · `flutter`, `flutter_riverpod`, `flutter_slidable`.

<a id="j465"></a>
### J465 · [`lib/services/incident_push_navigation.dart`](../../lib/services/incident_push_navigation.dart)

библиотека · 89 строк · 5 объявл. · из main NW

- `typedef` — `IncidentPushTarget:7`, `PushTarget:38`.
- `function` — `incidentPushTarget:9`, `pushTarget:42`.
- `enum` — `PushDestination:36`.
- **I** 1 → [J227](01_catalog_a.md#j227) · **I** 2 → [J485](01_catalog_k.md#j485) · **I** 3 → [J506](01_catalog_a.md#j506)

<a id="j467"></a>
### J467 · [`lib/services/incident_schedule_manager.dart`](../../lib/services/incident_schedule_manager.dart)

библиотека · 248 строк · 4 объявл. · из main NW

- `function` — `_gisWait:10`.
- `var` — `gisDeadlinePassedProvider:18`, `incidentScheduleManagerProvider:235`.
- `class` — `IncidentScheduleManager:30`.
- **I** 4 → [J215](01_catalog_i.md#j215) · **I** 5 → [J255](01_catalog_i.md#j255) · **I** 6 → [J278](01_catalog_k.md#j278)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j468"></a>
### J468 · [`lib/services/incident_service.dart`](../../lib/services/incident_service.dart)

библиотека · 476 строк · 3 объявл. · из main NW

- `var` — `incidentServiceProvider:17`.
- `typedef` — `_IncidentSnapshot:24`.
- `class` — `IncidentService:26`.
- **I** 7 → [J209](01_catalog_d.md#j209) · **I** 8 → [J215](01_catalog_i.md#j215) · **I** 9 → [J278](01_catalog_k.md#j278) · **I** 10 → [J437](01_catalog_k.md#j437) · **I** 11 → [J493](01_catalog_k.md#j493) · **I** 12 → [J539](01_catalog_k.md#j539) · **I** 13 → [J498](01_catalog_k.md#j498) · **I** 14 → [J445](01_catalog_k.md#j445) · **I** 15 → [J600](01_catalog_k.md#j600)
- Вне lib · `crypto`, `dart:convert`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j559"></a>
### J559 · [`lib/utils/appeal_brief.dart`](../../lib/utils/appeal_brief.dart)

библиотека · 92 строк · 13 объявл. · из main NW

- `typedef` — `AppealBrief:3`, `GeneratedAppealBrief:5`.
- `function` — `preparingAppealBrief:12`, `_plain:22`, `_comparison:45`, `_isExcerpt:50`, `appealBrief:67`.
- `var` — `_spaces:15`, `_htmlBreak:16`, `_htmlTag:20`, `_request:35`, `_greeting:39`, `_sentenceBoundary:43`.

<a id="j588"></a>
### J588 · [`lib/utils/incident_alarm_groups.dart`](../../lib/utils/incident_alarm_groups.dart)

библиотека · 169 строк · 10 объявл. · из main NW

- `class` — `IncidentAlarmGroup:5`.
- `var` — `_socialName:29`.
- `function` — `socialSiteIds:35`, `isCriticalSignal:43`, `_time:54`, `_houses:58`, `_isSource:66`, `groupIncidentAlarms:76`, `mayCollapseAlarm:135`, `alarmImpactLabel:152`.
- **I** 1 → [J215](01_catalog_i.md#j215) · **I** 2 → [J590](01_catalog_i.md#j590)

<a id="j589"></a>
### J589 · [`lib/utils/incident_search.dart`](../../lib/utils/incident_search.dart)

библиотека · 36 строк · 4 объявл. · из main NW

- `var` — `_spaces:3`.
- `function` — `incidentTopicLabel:5`, `incidentTopicKey:8`.
- `class` — `IncidentTextSearch:13`.
- **I** 1 → [J215](01_catalog_i.md#j215)

<a id="j590"></a>
### J590 · [`lib/utils/incident_service_impact.dart`](../../lib/utils/incident_service_impact.dart)

библиотека · 180 строк · 4 объявл. · из main NW

- `function` — `isIncidentHotWaterStopped:23`, `isIncidentHeatingStopped:27`.
- `class` — `IncidentOutageSummary:31`, `HouseOutageSummary:97`.
- **I** 19 → [J211](01_catalog_h.md#j211) · **I** 20 → [J215](01_catalog_i.md#j215)

<a id="j591"></a>
### J591 · [`lib/utils/incident_types.dart`](../../lib/utils/incident_types.dart)

библиотека · 210 строк · 2 объявл. · из main NW

- `class` — `IncidentTypeCatalog:17`, `IncidentTypeGroup:200`.
- Вне lib · `flutter`.

<a id="j715"></a>
### J715 · [`lib/widgets/house_incident_form_dialog.dart`](../../lib/widgets/house_incident_form_dialog.dart)

библиотека · 2 238 строк · 2 объявл. · из main NW

- `class` — `HouseIncidentFormDialog:30` (`ConsumerStatefulWidget`), `_HouseIncidentFormDialogState:40` (`ConsumerState`).
- **I** 7 → [J199](01_catalog_a.md#j199) · **I** 8 → [J215](01_catalog_i.md#j215) · **I** 9 → [J219](01_catalog_h.md#j219) · **I** 10 → [J227](01_catalog_a.md#j227) · **I** 11 → [J235](01_catalog_a.md#j235) · **I** 12 → [J251](01_catalog_i.md#j251) · **I** 13 → [J259](01_catalog_h.md#j259) · **I** 14 → [J784](01_catalog_i.md#j784) · **I** 15 → [J271](01_catalog_a.md#j271) · **I** 16 → [J506](01_catalog_a.md#j506)
- **I** 17 → [J543](01_catalog_a.md#j543) · **I** 18 → [J545](01_catalog_a.md#j545) · **I** 19 → [J566](01_catalog_h.md#j566) · **I** 20 → [J558](01_catalog_k.md#j558) · **I** 21 → [J595](01_catalog_k.md#j595) · **I** 22 → [J591](01_catalog_i.md#j591) · **I** 23 → [J653](01_catalog_h.md#j653) · **I** 24 → [J682](01_catalog_h.md#j682) · **I** 25 → [J752](01_catalog_i.md#j752) · **I** 26 → [J753](01_catalog_k.md#j753)
- **I** 27 → [J716](01_catalog_h.md#j716) · **I** 28 → [J570](01_catalog_h.md#j570)
- Вне lib · `flutter`, `flutter_riverpod`, `image_picker`, `intl`, `universal_io`.

<a id="j727"></a>
### J727 · [`lib/widgets/incident_alarm_summary.dart`](../../lib/widgets/incident_alarm_summary.dart)

библиотека · 74 строк · 1 объявл. · из main NW

- `class` — `IncidentAlarmSummary:5` (`StatelessWidget`).
- **I** 3 → [J588](01_catalog_i.md#j588)
- Вне lib · `flutter`.

<a id="j728"></a>
### J728 · [`lib/widgets/incident_card.dart`](../../lib/widgets/incident_card.dart)

библиотека · 1 250 строк · 2 объявл. · из main NW

- `class` — `IncidentCard:9` (`StatefulWidget`), `_IncidentCardState:95` (`State`).
- **I** 2 → [J215](01_catalog_i.md#j215) · **I** 3 → [J559](01_catalog_i.md#j559) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J688](01_catalog_d.md#j688) · **I** 6 → [J732](01_catalog_i.md#j732) · **I** 7 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j729"></a>
### J729 · [`lib/widgets/incident_card_settings_sheet.dart`](../../lib/widgets/incident_card_settings_sheet.dart)

библиотека · 398 строк · 3 объявл. · из main NW

- `class` — `IncidentCardSettingsSheet:14` (`ConsumerWidget`), `_WideFieldsHeader:225` (`StatelessWidget`), `_CompactFieldsHeader:330` (`StatelessWidget`).
- **I** 4 → [J250](01_catalog_i.md#j250) · **I** 5 → [J543](01_catalog_a.md#j543) · **I** 6 → [J558](01_catalog_k.md#j558) · **I** 7 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j730"></a>
### J730 · [`lib/widgets/incident_detail/affected_houses_card.dart`](../../lib/widgets/incident_detail/affected_houses_card.dart)

библиотека · 209 строк · 2 объявл. · из main NW

- `class` — `_HouseRowItem:8`, `AffectedHousesCard:15` (`StatelessWidget`).
- **I** 3 → [J215](01_catalog_i.md#j215) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J646](01_catalog_k.md#j646) · **I** 6 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j731"></a>
### J731 · [`lib/widgets/incident_detail/appeal_brief_button.dart`](../../lib/widgets/incident_detail/appeal_brief_button.dart)

библиотека · 289 строк · 2 объявл. · из main NW

- `class` — `AppealBriefButton:18` (`ConsumerStatefulWidget`), `_AppealBriefButtonState:27` (`ConsumerState`).
- **I** 5 → [J006](01_catalog_k.md#j006) · **I** 6 → [J215](01_catalog_i.md#j215) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J278](01_catalog_k.md#j278) · **I** 10 → [J460](01_catalog_i.md#j460) · **I** 11 → [J506](01_catalog_a.md#j506) · **I** 12 → [J543](01_catalog_a.md#j543) · **I** 13 → [J559](01_catalog_i.md#j559) · **I** 14 → [J695](01_catalog_a.md#j695)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j732"></a>
### J732 · [`lib/widgets/incident_detail/appeal_topic.dart`](../../lib/widgets/incident_detail/appeal_topic.dart)

библиотека · 30 строк · 1 объявл. · из main NW

- `class` — `AppealTopic:5` (`StatelessWidget`).
- **I** 2 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j733"></a>
### J733 · [`lib/widgets/incident_detail/boiler_house_info_card.dart`](../../lib/widgets/incident_detail/boiler_house_info_card.dart)

библиотека · 390 строк · 1 объявл. · из main NW

- `class` — `BoilerHouseInfoCard:14` (`ConsumerWidget`).
- **I** 4 → [J206](01_catalog_h.md#j206) · **I** 5 → [J215](01_catalog_i.md#j215) · **I** 6 → [J234](01_catalog_h.md#j234) · **I** 7 → [J446](01_catalog_h.md#j446) · **I** 8 → [J558](01_catalog_k.md#j558) · **I** 9 → [J646](01_catalog_k.md#j646) · **I** 10 → [J653](01_catalog_h.md#j653) · **I** 11 → [J681](01_catalog_h.md#j681) · **I** 12 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j740"></a>
### J740 · [`lib/widgets/incident_detail/incident_activity_card.dart`](../../lib/widgets/incident_detail/incident_activity_card.dart)

библиотека · 1 082 строк · 3 объявл. · из main NW

- `class` — `IncidentActivityCard:13` (`ConsumerStatefulWidget`), `_IncidentActivityCardState:23` (`ConsumerState`), `_ActivityMeta:1072`.
- **I** 5 → [J192](01_catalog_a.md#j192) · **I** 6 → [J238](01_catalog_a.md#j238) · **I** 7 → [J545](01_catalog_a.md#j545) · **I** 8 → [J558](01_catalog_k.md#j558) · **I** 9 → [J646](01_catalog_k.md#j646) · **I** 10 → [J753](01_catalog_k.md#j753) · **I** 11 → [J818](01_catalog_a.md#j818)
- Вне lib · `flutter`, `flutter_riverpod`, `intl`.

<a id="j741"></a>
### J741 · [`lib/widgets/incident_detail/incident_attachments_card.dart`](../../lib/widgets/incident_detail/incident_attachments_card.dart)

библиотека · 1 218 строк · 2 объявл. · из main NW

- `class` — `IncidentAttachmentsCard:40` (`ConsumerStatefulWidget`), `_IncidentAttachmentsCardState:59` (`ConsumerState`).
- **I** 15 → [J227](01_catalog_a.md#j227) · **I** 16 → [J437](01_catalog_k.md#j437) · **I** 17 → [J447](01_catalog_k.md#j447) · **I** 18 → [J468](01_catalog_i.md#j468) · **I** 19 → [J506](01_catalog_a.md#j506) · **I** 20 → [J519](01_catalog_k.md#j519) · **I** 21 → [J530](01_catalog_k.md#j530) · **I** 22 → [J543](01_catalog_a.md#j543) · **I** 23 → [J558](01_catalog_k.md#j558) · **I** 24 → [J600](01_catalog_k.md#j600)
- **I** 25 → [J602](01_catalog_k.md#j602) · **I** 26 → [J609](01_catalog_k.md#j609) · **I** 27 → [J615](01_catalog_k.md#j615) · **I** 28 → [J753](01_catalog_k.md#j753) · **I** 29 → [J743](01_catalog_i.md#j743)
- Вне lib · `dart:async`, `dart:typed_data`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `intl`, `path_provider`, `share_plus`, `universal_io`, `url_launcher`.

<a id="j743"></a>
### J743 · [`lib/widgets/incident_detail/incident_dark_action_theme.dart`](../../lib/widgets/incident_detail/incident_dark_action_theme.dart)

библиотека · 106 строк · 1 объявл. · из main NW

- `class` — `IncidentDarkActions:10`.
- **I** 3 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`.

<a id="j744"></a>
### J744 · [`lib/widgets/incident_detail/incident_description_card.dart`](../../lib/widgets/incident_detail/incident_description_card.dart)

библиотека · 223 строк · 1 объявл. · из main NW

- `class` — `IncidentDescriptionCard:9` (`StatelessWidget`).
- **I** 3 → [J559](01_catalog_i.md#j559) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J646](01_catalog_k.md#j646) · **I** 6 → [J753](01_catalog_k.md#j753) · **I** 7 → [J732](01_catalog_i.md#j732)
- Вне lib · `flutter`.

<a id="j745"></a>
### J745 · [`lib/widgets/incident_detail/incident_header_card.dart`](../../lib/widgets/incident_detail/incident_header_card.dart)

библиотека · 701 строк · 2 объявл. · из main NW

- `class` — `_TimelineEntry:16`, `IncidentHeaderCard:30` (`ConsumerWidget`).
- **I** 4 → [J215](01_catalog_i.md#j215) · **I** 5 → [J235](01_catalog_a.md#j235) · **I** 6 → [J545](01_catalog_a.md#j545) · **I** 7 → [J558](01_catalog_k.md#j558) · **I** 8 → [J576](01_catalog_d.md#j576) · **I** 9 → [J590](01_catalog_i.md#j590) · **I** 10 → [J646](01_catalog_k.md#j646) · **I** 11 → [J688](01_catalog_d.md#j688) · **I** 12 → [J753](01_catalog_k.md#j753) · **I** 13 → [J819](01_catalog_a.md#j819)
- **I** 14 → [J743](01_catalog_i.md#j743)
- Вне lib · `flutter`, `flutter_riverpod`, `intl`.

<a id="j746"></a>
### J746 · [`lib/widgets/incident_detail/incident_photos_card.dart`](../../lib/widgets/incident_detail/incident_photos_card.dart)

библиотека · 859 строк · 2 объявл. · из main NW

- `class` — `IncidentPhotosCard:26` (`ConsumerStatefulWidget`), `_IncidentPhotosCardState:40` (`ConsumerState`).
- **I** 1 → [J780](01_catalog_k.md#j780) · **I** 10 → [J215](01_catalog_i.md#j215) · **I** 11 → [J227](01_catalog_a.md#j227) · **I** 12 → [J248](01_catalog_k.md#j248) · **I** 13 → [J265](01_catalog_k.md#j265) · **I** 14 → [J278](01_catalog_k.md#j278) · **I** 15 → [J468](01_catalog_i.md#j468) · **I** 16 → [J506](01_catalog_a.md#j506) · **I** 17 → [J543](01_catalog_a.md#j543) · **I** 18 → [J558](01_catalog_k.md#j558)
- **I** 19 → [J595](01_catalog_k.md#j595) · **I** 21 → [J600](01_catalog_k.md#j600) · **I** 22 → [J687](01_catalog_k.md#j687) · **I** 23 → [J787](01_catalog_k.md#j787) · **I** 24 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:ui`, `flutter`, `flutter_riverpod`, `image_picker`, `universal_io`, `uuid`.

<a id="j749"></a>
### J749 · [`lib/widgets/incident_filter_sheet.dart`](../../lib/widgets/incident_filter_sheet.dart)

библиотека · 752 строк · 6 объявл. · из main NW

- `class` — `IncidentFilterSheet:10` (`ConsumerWidget`), `_FilterSectionHeader:319` (`StatelessWidget`), `_TopicFilter:350` (`ConsumerWidget`), `_TelemetryFilterPill:528` (`StatelessWidget`), `_WideFilterHeader:599` (`StatelessWidget`), `_CompactFilterHeader:684` (`StatelessWidget`).
- **I** 3 → [J215](01_catalog_i.md#j215) · **I** 4 → [J255](01_catalog_i.md#j255) · **I** 5 → [J543](01_catalog_a.md#j543) · **I** 6 → [J558](01_catalog_k.md#j558) · **I** 7 → [J589](01_catalog_i.md#j589) · **I** 8 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j751"></a>
### J751 · [`lib/widgets/incident_text_editor.dart`](../../lib/widgets/incident_text_editor.dart)

библиотека · 534 строк · 7 объявл. · из main NW

- `function` — `restoreUnsentChatText:8`, `_copyText:54`.
- `class` — `IncidentComposerBar:20` (`StatelessWidget`), `IncidentTextActions:82` (`StatefulWidget`), `_IncidentTextActionsState:104` (`State`), `_Editor:227` (`StatefulWidget`), `_EditorState:243` (`State`).
- **I** 4 → [J543](01_catalog_a.md#j543) · **I** 5 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`.

<a id="j752"></a>
### J752 · [`lib/widgets/incident_type_picker.dart`](../../lib/widgets/incident_type_picker.dart)

библиотека · 587 строк · 2 объявл. · из main NW

- `class` — `IncidentTypePicker:18` (`StatefulWidget`), `_IncidentTypePickerState:58` (`State`).
- **I** 3 → [J224](01_catalog_a.md#j224) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J591](01_catalog_i.md#j591) · **I** 6 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j784"></a>
### J784 · [`lib/widgets/paged_incident_houses.dart`](../../lib/widgets/paged_incident_houses.dart)

библиотека · 222 строк · 3 объявл. · из main NW

- `class` — `IncidentHouseSheet:17` (`StatelessWidget`), `PagedIncidentHouses:79` (`ConsumerStatefulWidget`), `_PagedIncidentHousesState:98` (`ConsumerState`).
- **I** 4 → [J215](01_catalog_i.md#j215) · **I** 5 → [J251](01_catalog_i.md#j251) · **I** 6 → [J437](01_catalog_k.md#j437) · **I** 7 → [J539](01_catalog_k.md#j539) · **I** 8 → [J566](01_catalog_h.md#j566) · **I** 9 → [J558](01_catalog_k.md#j558) · **I** 10 → [J753](01_catalog_k.md#j753) · **I** 11 → [J716](01_catalog_h.md#j716) · **I** 12 → [J783](01_catalog_h.md#j783) · **I** 13 → [J219](01_catalog_h.md#j219)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="i02"></a>
## I02 · Чат по инциденту и прочтение сообщений

Файлов 16, самостоятельных библиотек 15, частей 1. [Связи области](01_matrix.md#i02).

<a id="j246"></a>
### J246 · [`lib/providers/chat_providers.dart`](../../lib/providers/chat_providers.dart)

библиотека · 490 строк · 2 объявл. · из main NW

- `var` — `chatFreshnessProvider:30`.
- `class` — `IncidentChat:38` (`AnyNotifier`).
- **I** 9 → [J006](01_catalog_k.md#j006) · **I** 10 → [J004](01_catalog_k.md#j004) · **I** 11 → [J215](01_catalog_i.md#j215) · **I** 12 → [J227](01_catalog_a.md#j227) · **I** 13 → [J506](01_catalog_a.md#j506) · **I** 14 → [J276](01_catalog_k.md#j276) · **I** 15 → [J278](01_catalog_k.md#j278) · **I** 16 → [J442](01_catalog_i.md#j442) · **I** 17 → [J504](01_catalog_k.md#j504) · **I** 18 → [J521](01_catalog_k.md#j521)
- **I** 19 → [J538](01_catalog_k.md#j538) · **I** 20 → [J545](01_catalog_a.md#j545) · **I** 21 → [J565](01_catalog_i.md#j565) · **I** 22 → [J598](01_catalog_k.md#j598) · **I** 23 → [J600](01_catalog_k.md#j600) · **I** 24 → [J248](01_catalog_k.md#j248) · **I** 25 → [J265](01_catalog_k.md#j265) · **P** 27 → [J247](01_catalog_i.md#j247)
- Вне lib · `dart:async`, `dart:developer`, `dart:typed_data`, `flutter`, `flutter_riverpod`, `riverpod_annotation`, `universal_io`, `uuid`.

<a id="j247"></a>
### J247 · [`lib/providers/chat_providers.g.dart`](../../lib/providers/chat_providers.g.dart)

часть · [J246](01_catalog_i.md#j246) · генерация · 104 строк · 5 объявл. · из main NW

- `var` — `incidentChatProvider:13`.
- `class` — `IncidentChatProvider:15`, `IncidentChatFamily:55`, `_$IncidentChat:80` (`AnyNotifier`).
- `function` — `_$incidentChatHash:53`.
- `part of` на строке 3 → [J246](01_catalog_i.md#j246).

<a id="j330"></a>
### J330 · [`lib/screens/hidden_users_screen.dart`](../../lib/screens/hidden_users_screen.dart)

библиотека · 140 строк · 1 объявл. · из main NW

- `class` — `HiddenUsersScreen:9` (`ConsumerWidget`).
- **I** 3 → [J440](01_catalog_i.md#j440) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j336"></a>
### J336 · [`lib/screens/incident_chat_screen.dart`](../../lib/screens/incident_chat_screen.dart)

библиотека · 2 479 строк · 7 объявл. · из main NW

- `class` — `IncidentChatScreen:39` (`ConsumerWidget`), `_IncidentChatScreenBody:49` (`ConsumerStatefulWidget`), `_IncidentChatScreenState:59` (`ConsumerState`), `ChatCopyFeedback:2276` (`ChangeNotifier`), `ChatPendingClock:2307` (`StatelessWidget`), `IncidentChatHistory:2329` (`StatefulWidget`), `_IncidentChatHistoryState:2349` (`State`).
- **I** 8 → [J215](01_catalog_i.md#j215) · **I** 9 → [J227](01_catalog_a.md#j227) · **I** 10 → [J246](01_catalog_i.md#j246) · **I** 11 → [J248](01_catalog_k.md#j248) · **I** 12 → [J440](01_catalog_i.md#j440) · **I** 13 → [J441](01_catalog_i.md#j441) · **I** 14 → [J442](01_catalog_i.md#j442) · **I** 15 → [J470](01_catalog_i.md#j470) · **I** 16 → [J506](01_catalog_a.md#j506) · **I** 17 → [J543](01_catalog_a.md#j543)
- **I** 18 → [J545](01_catalog_a.md#j545) · **I** 19 → [J558](01_catalog_k.md#j558) · **I** 20 → [J565](01_catalog_i.md#j565) · **I** 21 → [J572](01_catalog_k.md#j572) · **I** 22 → [J600](01_catalog_k.md#j600) · **I** 23 → [J671](01_catalog_i.md#j671) · **I** 24 → [J672](01_catalog_i.md#j672) · **I** 25 → [J726](01_catalog_i.md#j726) · **I** 26 → [J734](01_catalog_i.md#j734) · **I** 27 → [J735](01_catalog_i.md#j735)
- **I** 28 → [J747](01_catalog_i.md#j747) · **I** 29 → [J748](01_catalog_i.md#j748) · **I** 30 → [J751](01_catalog_i.md#j751) · **I** 31 → [J753](01_catalog_k.md#j753) · **I** 32 → [J812](01_catalog_k.md#j812) · **I** 33 → [J818](01_catalog_a.md#j818) · **I** 34 → [J819](01_catalog_a.md#j819)
- Вне lib · `dart:async`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j440"></a>
### J440 · [`lib/services/chat_hidden_users_service.dart`](../../lib/services/chat_hidden_users_service.dart)

библиотека · 117 строк · 2 объявл. · из main NW

- `class` — `ChatHiddenUsersNotifier:12` (`AnyNotifier`).
- `var` — `chatHiddenUsersProvider:114`.
- **I** 4 → [J215](01_catalog_i.md#j215) · **I** 5 → [J006](01_catalog_k.md#j006)
- Вне lib · `dart:convert`, `flutter_riverpod`, `shared_preferences`.

<a id="j441"></a>
### J441 · [`lib/services/chat_read_service.dart`](../../lib/services/chat_read_service.dart)

библиотека · 333 строк · 5 объявл. · из main NW

- `class` — `UnreadCountItem:13`, `UnreadCountsNotifier:60` (`AnyNotifier`), `ChatReadService:261`.
- `var` — `chatReadServiceProvider:40`, `unreadCountsProvider:56`.
- **I** 4 → [J006](01_catalog_k.md#j006) · **I** 5 → [J248](01_catalog_k.md#j248) · **I** 6 → [J278](01_catalog_k.md#j278) · **I** 7 → [J495](01_catalog_k.md#j495) · **I** 8 → [J437](01_catalog_k.md#j437) · **I** 9 → [J519](01_catalog_k.md#j519) · **I** 10 → [J521](01_catalog_k.md#j521)
- Вне lib · `dart:async`, `dio`, `flutter_riverpod`.

<a id="j442"></a>
### J442 · [`lib/services/comment_service.dart`](../../lib/services/comment_service.dart)

библиотека · 191 строк · 2 объявл. · из main NW

- `var` — `commentServiceProvider:9`.
- `class` — `CommentService:14`.
- **I** 4 → [J215](01_catalog_i.md#j215) · **I** 5 → [J437](01_catalog_k.md#j437) · **I** 6 → [J493](01_catalog_k.md#j493) · **I** 7 → [J600](01_catalog_k.md#j600)
- Вне lib · `dio`, `flutter_riverpod`, `universal_io`.

<a id="j565"></a>
### J565 · [`lib/utils/chat_resilience.dart`](../../lib/utils/chat_resilience.dart)

библиотека · 209 строк · 9 объявл. · из main NW

- `var` — `chatAudioExtensions:14`, `chatVideoExtensions:15`, `chatAttachmentExtensions:16`.
- `function` — `checkChatAttachment:23`, `pendingChatAttachmentsDirectory:38`, `copyChatAttachmentToPermanentStorage:53`.
- `typedef` — `ChatDraftScope:73`.
- `class` — `ChatDraftStorage:80`, `ChatDraftController:146` (`ChangeNotifier`).
- **I** 10 → [J006](01_catalog_k.md#j006) · **I** 11 → [J543](01_catalog_a.md#j543) · **I** 12 → [J602](01_catalog_k.md#j602)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`, `path_provider`, `shared_preferences`, `universal_io`, `uuid`.

<a id="j669"></a>
### J669 · [`lib/widgets/chat_media_io.dart`](../../lib/widgets/chat_media_io.dart)

библиотека · 70 строк · 3 объявл. · из main N

- `function` — `_temporaryMedia:12`, `createChatPlayer:33`, `createChatAudio:46`.
- **I** 8 → [J615](01_catalog_k.md#j615)
- Вне lib · `audioplayers`, `dart:io`, `flutter`, `path_provider`, `video_player`.

<a id="j670"></a>
### J670 · [`lib/widgets/chat_media_web.dart`](../../lib/widgets/chat_media_web.dart)

библиотека · 34 строк · 2 объявл. · из main W

- `function` — `createChatPlayer:9`, `createChatAudio:21`.
- Вне lib · `audioplayers`, `dart:js_interop`, `dart:typed_data`, `video_player`, `web`.

<a id="j671"></a>
### J671 · [`lib/widgets/chat_report_dialog.dart`](../../lib/widgets/chat_report_dialog.dart)

библиотека · 433 строк · 3 объявл. · из main NW

- `function` — `showChatReportDialog:6`.
- `class` — `_ChatReportDialog:16` (`StatefulWidget`), `_ChatReportDialogState:25` (`State`).
- **I** 2 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`.

<a id="j672"></a>
### J672 · [`lib/widgets/chat_scroll_physics.dart`](../../lib/widgets/chat_scroll_physics.dart)

библиотека · 178 строк · 5 объявл. · из main NW

- `class` — `ChatScrollPhysics:7`, `ChatScrollController:44` (`ChangeNotifier`), `_ChatPosition:75` (`ChangeNotifier`), `ChatMessageEntrance:107` (`StatefulWidget`), `_ChatMessageEntranceState:121` (`State`).
- Вне lib · `flutter`.

<a id="j734"></a>
### J734 · [`lib/widgets/incident_detail/chat_attachment.dart`](../../lib/widgets/incident_detail/chat_attachment.dart)

библиотека · 372 строк · 3 объявл. · из main NW

- `extension` — `ChatAttachmentDetails:22`.
- `class` — `ChatAttachment:53` (`ConsumerStatefulWidget`), `_ChatAttachmentState:73` (`ConsumerState`).
- **I** 8 → [J215](01_catalog_i.md#j215) · **I** 9 → [J442](01_catalog_i.md#j442) · **I** 10 → [J447](01_catalog_k.md#j447) · **I** 11 → [J492](01_catalog_k.md#j492) · **I** 12 → [J543](01_catalog_a.md#j543) · **I** 13 → [J565](01_catalog_i.md#j565) · **I** 14 → [J572](01_catalog_k.md#j572) · **I** 15 → [J602](01_catalog_k.md#j602) · **I** 16 → [J615](01_catalog_k.md#j615) · **I** 17 → [J780](01_catalog_k.md#j780)
- **I** 18 → [J787](01_catalog_k.md#j787) · **I** 19 → [J791](01_catalog_k.md#j791) · **I** 20 → [J736](01_catalog_i.md#j736)
- Вне lib · `dart:typed_data`, `flutter`, `flutter_riverpod`, `path`, `universal_io`.

<a id="j735"></a>
### J735 · [`lib/widgets/incident_detail/chat_attachment_picker.dart`](../../lib/widgets/incident_detail/chat_attachment_picker.dart)

библиотека · 508 строк · 7 объявл. · из main NW

- `enum` — `_Source:17`.
- `class` — `ChatAttachmentButton:19` (`StatelessWidget`), `_AttachmentSourceSheet:143` (`StatefulWidget`), `_AttachmentSourceSheetState:150` (`State`), `PendingChatAttachment:373` (`StatelessWidget`), `_RecordVoice:423` (`ConsumerStatefulWidget`), `_RecordVoiceState:430` (`ConsumerState`).
- **I** 9 → [J510](01_catalog_p.md#j510) · **I** 10 → [J543](01_catalog_a.md#j543) · **I** 11 → [J558](01_catalog_k.md#j558) · **I** 12 → [J565](01_catalog_i.md#j565) · **I** 13 → [J595](01_catalog_k.md#j595) · **I** 14 → [J602](01_catalog_k.md#j602) · **I** 15 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:typed_data`, `file_picker`, `flutter`, `flutter_riverpod`, `image_picker`.

<a id="j736"></a>
### J736 · [`lib/widgets/incident_detail/chat_player.dart`](../../lib/widgets/incident_detail/chat_player.dart)

библиотека · 118 строк · 3 объявл. · из main NW

- `function` — `showChatPlayer:11`, `_time:117`.
- `var` — `_cannotPlay:113`.
- **I** 6 → [J669](01_catalog_i.md#j669) · **I+** 7 → [J670](01_catalog_i.md#j670)
- Вне lib · `dart:typed_data`, `flutter`, `video_player`.

<a id="j742"></a>
### J742 · [`lib/widgets/incident_detail/incident_chat_card.dart`](../../lib/widgets/incident_detail/incident_chat_card.dart)

библиотека · 1 886 строк · 3 объявл. · из main NW

- `class` — `IncidentChatCard:34` (`ConsumerWidget`), `_IncidentChatCardBody:44` (`ConsumerStatefulWidget`), `_IncidentChatCardState:54` (`ConsumerState`).
- **I** 5 → [J215](01_catalog_i.md#j215) · **I** 6 → [J227](01_catalog_a.md#j227) · **I** 7 → [J246](01_catalog_i.md#j246) · **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J336](01_catalog_i.md#j336) · **I** 10 → [J440](01_catalog_i.md#j440) · **I** 11 → [J442](01_catalog_i.md#j442) · **I** 12 → [J470](01_catalog_i.md#j470) · **I** 13 → [J506](01_catalog_a.md#j506) · **I** 14 → [J543](01_catalog_a.md#j543)
- **I** 15 → [J545](01_catalog_a.md#j545) · **I** 16 → [J558](01_catalog_k.md#j558) · **I** 17 → [J565](01_catalog_i.md#j565) · **I** 18 → [J572](01_catalog_k.md#j572) · **I** 19 → [J600](01_catalog_k.md#j600) · **I** 20 → [J646](01_catalog_k.md#j646) · **I** 21 → [J671](01_catalog_i.md#j671) · **I** 22 → [J726](01_catalog_i.md#j726) · **I** 23 → [J751](01_catalog_i.md#j751) · **I** 24 → [J753](01_catalog_k.md#j753)
- **I** 25 → [J812](01_catalog_k.md#j812) · **I** 26 → [J818](01_catalog_a.md#j818) · **I** 27 → [J819](01_catalog_a.md#j819) · **I** 28 → [J734](01_catalog_i.md#j734) · **I** 29 → [J735](01_catalog_i.md#j735) · **I** 30 → [J743](01_catalog_i.md#j743) · **I** 31 → [J747](01_catalog_i.md#j747) · **I** 32 → [J748](01_catalog_i.md#j748)
- Вне lib · `file_picker`, `flutter`, `flutter_riverpod`.

<a id="i03"></a>
## I03 · ИИ-ответы на обращения и диктовка

Файлов 11, самостоятельных библиотек 11, частей 0. [Связи области](01_matrix.md#i03).

<a id="j213"></a>
### J213 · [`lib/models/incident_ai_letter_diff.dart`](../../lib/models/incident_ai_letter_diff.dart)

библиотека · 91 строк · 6 объявл. · из main NW

- `enum` — `LetterChange:4`.
- `typedef` — `LetterFragment:6`.
- `var` — `_words:8`, `_lines:9`, `_maxCells:10`.
- `function` — `compareLetters:14`.
- Вне lib · `dart:math`, `dart:typed_data`.

<a id="j214"></a>
### J214 · [`lib/models/incident_ai_reply.dart`](../../lib/models/incident_ai_reply.dart)

библиотека · 354 строк · 7 объявл. · из main NW

- `enum` — `IncidentAiEngine:6`, `IncidentAiTone:23`.
- `class` — `IncidentAiAvailability:32`, `IncidentAiSettings:56`, `IncidentAiLetterVersion:213`, `IncidentAiLetter:248`, `IncidentAiDraft:298`.
- **I** 3 → [J608](01_catalog_p.md#j608) · **I** 4 → [J228](01_catalog_p.md#j228)
- Вне lib · `uuid`.

<a id="j335"></a>
### J335 · [`lib/screens/incident_ai_settings_screen.dart`](../../lib/screens/incident_ai_settings_screen.dart)

библиотека · 685 строк · 4 объявл. · из main NW

- `class` — `IncidentAiSettingsScreen:12` (`ConsumerStatefulWidget`), `_KeyEdit:22`, `_SettingsState:46` (`ConsumerState`).
- `enum` — `_KeyAction:20`.
- **I** 4 → [J214](01_catalog_i.md#j214) · **I** 5 → [J228](01_catalog_p.md#j228) · **I** 6 → [J460](01_catalog_i.md#j460) · **I** 7 → [J506](01_catalog_a.md#j506) · **I** 8 → [J558](01_catalog_k.md#j558) · **I** 9 → [J723](01_catalog_i.md#j723) · **I** 10 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j460"></a>
### J460 · [`lib/services/incident_ai_reply_service.dart`](../../lib/services/incident_ai_reply_service.dart)

библиотека · 1 060 строк · 6 объявл. · из main NW

- `var` — `incidentAiReplyServiceProvider:23`.
- `class` — `AiReplyTarget:29`, `IncidentDraftReview:38`, `IncidentAiReplyService:49`, `IncidentAiVerificationFrame:916`, `_GoogleVerification:934`.
- **I** 11 → [J195](01_catalog_p.md#j195) · **I** 12 → [J196](01_catalog_p.md#j196) · **I** 13 → [J214](01_catalog_i.md#j214) · **I** 14 → [J219](01_catalog_h.md#j219) · **I** 15 → [J559](01_catalog_i.md#j559) · **I** 16 → [J608](01_catalog_p.md#j608) · **I** 17 → [J437](01_catalog_k.md#j437) · **I** 18 → [J493](01_catalog_k.md#j493) · **I** 19 → [J522](01_catalog_k.md#j522) · **I** 20 → [J530](01_catalog_k.md#j530)
- **I** 21 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:async`, `dart:convert`, `dart:math`, `dart:typed_data`, `dio`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j461"></a>
### J461 · [`lib/services/incident_dictation.dart`](../../lib/services/incident_dictation.dart)

библиотека · 245 строк · 5 объявл. · из main NW

- `class` — `IncidentDictation:11`, `_Recording:38`, `_DeviceDictation:51`.
- `var` — `_dictation:31`, `incidentDictationProvider:34`.
- **I** 7 → [J602](01_catalog_k.md#j602) · **I** 8 → [J462](01_catalog_i.md#j462) · **I+** 9 → [J463](01_catalog_i.md#j463)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`, `speech_to_text`.

<a id="j462"></a>
### J462 · [`lib/services/incident_dictation_stub.dart`](../../lib/services/incident_dictation_stub.dart)

библиотека · 1 строк · 1 объявл. · из main N

- `function` — `createBrowserDictation:1`.

<a id="j463"></a>
### J463 · [`lib/services/incident_dictation_web.dart`](../../lib/services/incident_dictation_web.dart)

библиотека · 138 строк · 2 объявл. · из main W

- `function` — `createBrowserDictation:12`.
- `class` — `_BrowserDictation:16`.
- **I** 10 → [J461](01_catalog_i.md#j461)
- Вне lib · `dart:async`, `dart:convert`, `flutter`, `speech_to_text`, `web`.

<a id="j723"></a>
### J723 · [`lib/widgets/incident_ai_controls.dart`](../../lib/widgets/incident_ai_controls.dart)

библиотека · 343 строк · 7 объявл. · из main NW

- `function` — `incidentAiPulseNotice:15`.
- `var` — `incidentAiGroqNotice:19`.
- `class` — `IncidentAiDot:22` (`StatelessWidget`), `IncidentAiEnginePicker:39` (`StatelessWidget`), `IncidentAiTonePicker:91` (`StatelessWidget`), `IncidentAiState:146` (`ConsumerState`).
- `extension` — `IncidentAiPermissions:127`.
- **I** 5 → [J006](01_catalog_k.md#j006) · **I** 6 → [J214](01_catalog_i.md#j214) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J460](01_catalog_i.md#j460) · **I** 10 → [J506](01_catalog_a.md#j506) · **I** 11 → [J543](01_catalog_a.md#j543) · **I** 12 → [J558](01_catalog_k.md#j558) · **I** 13 → [J753](01_catalog_k.md#j753)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j724"></a>
### J724 · [`lib/widgets/incident_ai_dictation.dart`](../../lib/widgets/incident_ai_dictation.dart)

библиотека · 622 строк · 7 объявл. · из main NW

- `get` — `showIncidentDictation:10`.
- `enum` — `_Phase:13`.
- `class` — `IncidentAiDictation:17` (`ConsumerStatefulWidget`), `_IncidentAiDictationState:81` (`ConsumerState`), `_RecordingBar:469` (`StatefulWidget`), `_RecordingBarState:488` (`State`), `_Levels:589` (`StatelessWidget`).
- **I** 7 → [J461](01_catalog_i.md#j461) · **I** 8 → [J602](01_catalog_k.md#j602)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j725"></a>
### J725 · [`lib/widgets/incident_ai_letter.dart`](../../lib/widgets/incident_ai_letter.dart)

библиотека · 244 строк · 3 объявл. · из main NW

- `class` — `IncidentAiLetterDiff:10` (`StatelessWidget`), `IncidentAiLetterDialog:83` (`StatelessWidget`), `_Turn:205` (`StatelessWidget`).
- **I** 3 → [J213](01_catalog_i.md#j213) · **I** 4 → [J214](01_catalog_i.md#j214) · **I** 5 → [J558](01_catalog_k.md#j558) · **I** 6 → [J724](01_catalog_i.md#j724)
- Вне lib · `flutter`.

<a id="j726"></a>
### J726 · [`lib/widgets/incident_ai_reply.dart`](../../lib/widgets/incident_ai_reply.dart)

библиотека · 1 661 строк · 11 объявл. · из main NW

- `enum` — `_Insertion:23`.
- `typedef` — `_ChosenDraft:25`, `WhatsappReplySource:30`.
- `var` — `_changedQuestion:36`, `_changedIncident:38`, `_whatsappLimit:40`, `_shortenReply:41`.
- `class` — `IncidentAiReplyButton:45` (`ConsumerStatefulWidget`), `_IncidentAiReplyButtonState:81` (`ConsumerState`), `_IncidentAiReplySheet:275` (`ConsumerStatefulWidget`), `_IncidentAiReplySheetState:293` (`ConsumerState`).
- **I** 9 → [J006](01_catalog_k.md#j006) · **I** 10 → [J214](01_catalog_i.md#j214) · **I** 11 → [J248](01_catalog_k.md#j248) · **I** 12 → [J460](01_catalog_i.md#j460) · **I** 13 → [J506](01_catalog_a.md#j506) · **I** 14 → [J543](01_catalog_a.md#j543) · **I** 15 → [J558](01_catalog_k.md#j558) · **I** 16 → [J695](01_catalog_a.md#j695) · **I** 17 → [J723](01_catalog_i.md#j723) · **I** 18 → [J724](01_catalog_i.md#j724)
- **I** 19 → [J725](01_catalog_i.md#j725) · **I** 20 → [J751](01_catalog_i.md#j751) · **I** 21 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`, `shared_preferences`, `uuid`.

<a id="i04"></a>
## I04 · Печать и отчёты по инцидентам

Файлов 5, самостоятельных библиотек 5, частей 0. [Связи области](01_matrix.md#i04).

<a id="j340"></a>
### J340 · [`lib/screens/incident_reports_screen.dart`](../../lib/screens/incident_reports_screen.dart)

библиотека · 2 122 строк · 8 объявл. · из main NW

- `var` — `emergencySegmentsAnalyticsProvider:30`, `activeTemporaryRepairsProvider:47`, `summary1TepProvider:64`, `networkHeatLoadsProvider:78`, `shiftsProvider:92`, `reportStaffProvider:109`.
- `class` — `IncidentReportsScreen:128` (`ConsumerStatefulWidget`), `_IncidentReportsScreenState:138` (`ConsumerState`).
- **I** 8 → [J006](01_catalog_k.md#j006) · **I** 9 → [J196](01_catalog_p.md#j196) · **I** 10 → [J199](01_catalog_a.md#j199) · **I** 11 → [J211](01_catalog_h.md#j211) · **I** 12 → [J227](01_catalog_a.md#j227) · **I** 13 → [J248](01_catalog_k.md#j248) · **I** 14 → [J257](01_catalog_i.md#j257) · **I** 15 → [J600](01_catalog_k.md#j600) · **I** 16 → [J447](01_catalog_k.md#j447) · **I** 17 → [J456](01_catalog_h.md#j456)
- **I** 18 → [J466](01_catalog_i.md#j466) · **I** 19 → [J506](01_catalog_a.md#j506) · **I** 20 → [J519](01_catalog_k.md#j519) · **I** 21 → [J543](01_catalog_a.md#j543) · **I** 22 → [J545](01_catalog_a.md#j545) · **I** 23 → [J558](01_catalog_k.md#j558) · **I** 24 → [J584](01_catalog_h.md#j584) · **I** 25 → [J643](01_catalog_p.md#j643) · **I** 26 → [J743](01_catalog_i.md#j743) · **I** 27 → [J753](01_catalog_k.md#j753)
- **I** 28 → [J777](01_catalog_k.md#j777)
- Вне lib · `dart:typed_data`, `dio`, `flutter`, `flutter_riverpod`, `intl`.

<a id="j464"></a>
### J464 · [`lib/services/incident_print_pdf.dart`](../../lib/services/incident_print_pdf.dart)

библиотека · 603 строк · 1 объявл. · из main NW

- `class` — `IncidentPrintPdf:16`.
- **I** 8 → [J206](01_catalog_h.md#j206) · **I** 9 → [J211](01_catalog_h.md#j211) · **I** 10 → [J215](01_catalog_i.md#j215) · **I** 11 → [J576](01_catalog_d.md#j576) · **I** 12 → [J590](01_catalog_i.md#j590)
- Вне lib · `dart:typed_data`, `flutter`, `intl`, `pdf`.

<a id="j466"></a>
### J466 · [`lib/services/incident_report_service.dart`](../../lib/services/incident_report_service.dart)

библиотека · 280 строк · 4 объявл. · из main NW

- `var` — `incidentReportServiceProvider:13`.
- `class` — `ShiftInfo:18`, `ReportSummary:49`, `IncidentReportService:111`.
- **I** 9 → [J615](01_catalog_k.md#j615) · **I** 11 → [J437](01_catalog_k.md#j437)
- Вне lib · `dart:typed_data`, `dio`, `flutter_riverpod`, `path`, `path_provider`, `universal_io`.

<a id="j478"></a>
### J478 · [`lib/services/local_incident_reports.dart`](../../lib/services/local_incident_reports.dart)

библиотека · 180 строк · 1 объявл. · из main NW

- `function` — `localIncidentReport:5`.
- **I** 1 → [J495](01_catalog_k.md#j495)

<a id="j750"></a>
### J750 · [`lib/widgets/incident_print_sheet.dart`](../../lib/widgets/incident_print_sheet.dart)

библиотека · 457 строк · 5 объявл. · из main NW

- `function` — `canPrintIncidents:20`, `showIncidentPrintSheet:35`.
- `var` — `incidentPdfSaveProvider:24`.
- `class` — `_IncidentPrintSheet:73` (`ConsumerStatefulWidget`), `_IncidentPrintSheetState:90` (`ConsumerState`).
- **I** 6 → [J215](01_catalog_i.md#j215) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J278](01_catalog_k.md#j278) · **I** 10 → [J442](01_catalog_i.md#j442) · **I** 11 → [J447](01_catalog_k.md#j447) · **I** 12 → [J464](01_catalog_i.md#j464) · **I** 13 → [J506](01_catalog_a.md#j506) · **I** 14 → [J507](01_catalog_k.md#j507) · **I** 15 → [J543](01_catalog_a.md#j543)
- **I** 16 → [J545](01_catalog_a.md#j545) · **I** 17 → [J558](01_catalog_k.md#j558) · **I** 18 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:typed_data`, `flutter`, `flutter_riverpod`.

<a id="i05"></a>
## I05 · WhatsApp, рассылки, доставки и черновики

Файлов 17, самостоятельных библиотек 17, частей 0. [Связи области](01_matrix.md#i05).

<a id="j236"></a>
### J236 · [`lib/models/whatsapp_broadcast_models.dart`](../../lib/models/whatsapp_broadcast_models.dart)

библиотека · 1 785 строк · 35 объявл. · из main NW

- `function` — `_toDouble:6`, `_toInt:12`, `accountPhoneRelationLabel:138`, `_paymentExclusions:489`, `_messageAudio:1176`.
- `class` — `WhatsappProxyConfig:19`, `WhatsappSessionStatus:59`, `AccountPhoneItem:147`, `WhatsappRecipientItem:225`, `WhatsappRecipientsPage:350`, `WhatsappScheduleEstimate:414`, `WhatsappPreviewSample:439`, `WhatsappPreviewResponse:499`, `WhatsappCampaignEventItem:581`, `WhatsappCampaignItem:618`, `WhatsappCampaignRecipientLog:765`, `WhatsappCampaignDetail:832`.
- `class` — `WhatsappMonthlyDeliveryItem:871`, `WhatsappMonthlyAccountRow:914`, `WhatsappMonthlySummary:999`, `WhatsappMonthlyReport:1036`, `WhatsappBotSummary:1094`, `WhatsappDialogMessage:1186`, `WhatsappDialogItem:1235`, `WhatsappDialogsPage:1402`, `WhatsappGroupDecision:1432`, `WhatsappGroupChatItem:1455`, `WhatsappGroupsPage:1580`, `WhatsappGroupMessageItem:1623`.
- `class` — `WhatsappGroupSessionItem:1686`, `WhatsappGroupActivity:1751`.
- `var` — `kAccountPhoneRelationPresets:125`, `whatsappPaymentPurpose:485`.
- `typedef` — `WhatsappPaymentExclusions:487`, `WhatsappAudio:1174`.
- **I** 4 → [J608](01_catalog_p.md#j608)

<a id="j420"></a>
### J420 · [`lib/screens/whatsapp_broadcast_screen.dart`](../../lib/screens/whatsapp_broadcast_screen.dart)

библиотека · 13 499 строк · 16 объявл. · из main NW

- `var` — `_kWaGreen:38`, `_kWaDarkGreen:39`.
- `function` — `_canRequestPayments:41`, `_formatWaNetworkError:47`.
- `class` — `WhatsappBroadcastScreen:73` (`ConsumerStatefulWidget`), `_WhatsappBroadcastScreenState:100` (`ConsumerState`), `_WhatsappQrSheet:7984` (`StatefulWidget`), `_WhatsappQrSheetState:7993` (`State`), `_WhatsappComposerSheet:8469` (`StatefulWidget`), `_WhatsappComposerSheetState:8518` (`State`), `_WhatsappCampaignDetailSheet:11393` (`ConsumerStatefulWidget`), `_WhatsappCampaignDetailSheetState:11409` (`ConsumerState`), `_ParsedProxyPreview:12214`, `_WhatsappProxySheet:12232` (`StatefulWidget`), `_WhatsappProxySheetState:12245` (`State`).
- `typedef` — `_GisPolicy:98`.
- **I** 10 → [J227](01_catalog_a.md#j227) · **I** 11 → [J229](01_catalog_p.md#j229) · **I** 12 → [J248](01_catalog_k.md#j248) · **I** 13 → [J513](01_catalog_p.md#j513) · **I** 14 → [J547](01_catalog_i.md#j547) · **I** 15 → [J364](01_catalog_p.md#j364) · **I** 16 → [J422](01_catalog_i.md#j422) · **I** 17 → [J236](01_catalog_i.md#j236) · **I** 18 → [J506](01_catalog_a.md#j506) · **I** 19 → [J522](01_catalog_k.md#j522)
- **I** 20 → [J543](01_catalog_a.md#j543) · **I** 21 → [J546](01_catalog_i.md#j546) · **I** 22 → [J558](01_catalog_k.md#j558) · **I** 23 → [J597](01_catalog_k.md#j597) · **I** 24 → [J598](01_catalog_k.md#j598) · **I** 25 → [J608](01_catalog_p.md#j608) · **I** 26 → [J610](01_catalog_k.md#j610) · **I** 27 → [J632](01_catalog_b.md#j632) · **I** 28 → [J753](01_catalog_k.md#j753) · **I** 29 → [J824](01_catalog_i.md#j824)
- **I** 30 → [J825](01_catalog_i.md#j825) · **I** 31 → [J827](01_catalog_i.md#j827) · **I** 32 → [J826](01_catalog_i.md#j826) · **I** 33 → [J421](01_catalog_i.md#j421) · **I** 34 → [J570](01_catalog_h.md#j570) · **I** 35 → [J717](01_catalog_h.md#j717) · **I** 36 → [J437](01_catalog_k.md#j437)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`, `qr_flutter`.

<a id="j421"></a>
### J421 · [`lib/screens/whatsapp_dialog_chat_sheet.dart`](../../lib/screens/whatsapp_dialog_chat_sheet.dart)

библиотека · 1 536 строк · 4 объявл. · из main NW

- `var` — `_kDialogWaGreen:22`, `_kDialogWaDarkGreen:23`.
- `class` — `WhatsappDialogChatSheet:27` (`ConsumerStatefulWidget`), `_WhatsappDialogChatSheetState:48` (`ConsumerState`).
- **I** 8 → [J236](01_catalog_i.md#j236) · **I** 9 → [J248](01_catalog_k.md#j248) · **I** 10 → [J547](01_catalog_i.md#j547) · **I** 11 → [J546](01_catalog_i.md#j546) · **I** 12 → [J558](01_catalog_k.md#j558) · **I** 13 → [J610](01_catalog_k.md#j610) · **I** 14 → [J522](01_catalog_k.md#j522) · **I** 15 → [J598](01_catalog_k.md#j598) · **I** 16 → [J726](01_catalog_i.md#j726) · **I** 17 → [J822](01_catalog_i.md#j822)
- **I** 18 → [J672](01_catalog_i.md#j672) · **I** 19 → [J823](01_catalog_i.md#j823) · **I** 20 → [J404](01_catalog_b.md#j404)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j422"></a>
### J422 · [`lib/screens/whatsapp_draft_editor.dart`](../../lib/screens/whatsapp_draft_editor.dart)

библиотека · 537 строк · 2 объявл. · из main NW

- `class` — `WhatsappDraftEditor:9` (`ConsumerStatefulWidget`), `_WhatsappDraftEditorState:22` (`ConsumerState`).
- **I** 4 → [J248](01_catalog_k.md#j248) · **I** 5 → [J547](01_catalog_i.md#j547) · **I** 6 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j469"></a>
### J469 · [`lib/services/incident_whatsapp.dart`](../../lib/services/incident_whatsapp.dart)

библиотека · 211 строк · 10 объявл. · из main NW

- `typedef` — `IncidentWhatsappScope:16`, `WhatsappParticipant:18`, `IncidentWhatsappSettings:29`, `WhatsappResident:38`.
- `var` — `incidentWhatsappResidentsProvider:46`, `incidentWhatsappProvider:104`.
- `function` — `incidentWhatsappOnlineOnly:82`, `canReadIncidentWhatsapp:93`, `canManageIncidentWhatsapp:97`.
- `class` — `IncidentWhatsapp:112` (`AnyNotifier`).
- **I** 6 → [J227](01_catalog_a.md#j227) · **I** 7 → [J248](01_catalog_k.md#j248) · **I** 8 → [J437](01_catalog_k.md#j437) · **I** 9 → [J493](01_catalog_k.md#j493) · **I** 10 → [J506](01_catalog_a.md#j506) · **I** 11 → [J519](01_catalog_k.md#j519) · **I** 12 → [J522](01_catalog_k.md#j522) · **I** 13 → [J530](01_catalog_k.md#j530) · **I** 14 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:async`, `dio`, `flutter_riverpod`.

<a id="j470"></a>
### J470 · [`lib/services/incident_whatsapp_delivery.dart`](../../lib/services/incident_whatsapp_delivery.dart)

библиотека · 271 строк · 9 объявл. · из main NW

- `typedef` — `WhatsappGroupProgress:15`, `_Page:88`, `_Summaries:89`.
- `function` — `_groupProgress:17`, `expectsWhatsappDelivery:202`, `watchWhatsappDelivery:231`.
- `class` — `WhatsappDeliverySummary:32`.
- `var` — `_lastDeliveries:94`, `_deliveryPage:99`.
- **I** 7 → [J215](01_catalog_i.md#j215) · **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J437](01_catalog_k.md#j437) · **I** 10 → [J469](01_catalog_i.md#j469) · **I** 11 → [J506](01_catalog_a.md#j506) · **I** 12 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j502"></a>
### J502 · [`lib/services/offline_whatsapp.dart`](../../lib/services/offline_whatsapp.dart)

библиотека · 435 строк · 3 объявл. · из main NW

- `typedef` — `_Row:4`, `_Query:5`.
- `class` — `OfflineWhatsapp:9`.
- **I** 1 → [J554](01_catalog_h.md#j554) · **I** 2 → [J495](01_catalog_k.md#j495)

<a id="j546"></a>
### J546 · [`lib/services/whatsapp_broadcast_service.dart`](../../lib/services/whatsapp_broadcast_service.dart)

библиотека · 899 строк · 2 объявл. · из main NW

- `class` — `WhatsappBroadcastService:16`.
- `var` — `whatsappBroadcastServiceProvider:896`.
- **I** 7 → [J236](01_catalog_i.md#j236) · **I** 8 → [J437](01_catalog_k.md#j437) · **I** 9 → [J539](01_catalog_k.md#j539) · **I** 10 → [J493](01_catalog_k.md#j493) · **I** 11 → [J499](01_catalog_k.md#j499) · **I** 12 → [J522](01_catalog_k.md#j522) · **I** 13 → [J530](01_catalog_k.md#j530)
- Вне lib · `dart:typed_data`, `dio`, `flutter_riverpod`, `uuid`.

<a id="j547"></a>
### J547 · [`lib/services/whatsapp_drafts.dart`](../../lib/services/whatsapp_drafts.dart)

библиотека · 67 строк · 3 объявл. · из main NW

- `var` — `whatsappDraftsProvider:10`.
- `typedef` — `WhatsappDraft:24`.
- `class` — `WhatsappDrafts:26`.
- **I** 3 → [J006](01_catalog_k.md#j006) · **I** 4 → [J227](01_catalog_a.md#j227) · **I** 5 → [J495](01_catalog_k.md#j495) · **I** 6 → [J506](01_catalog_a.md#j506)
- Вне lib · `flutter_riverpod`.

<a id="j747"></a>
### J747 · [`lib/widgets/incident_detail/incident_whatsapp.dart`](../../lib/widgets/incident_detail/incident_whatsapp.dart)

библиотека · 1 887 строк · 13 объявл. · из main NW

- `var` — `_notice:15`, `_routing:20`, `_closed:26`, `_dialogs:896`, `_groups:909`.
- `class` — `IncidentWhatsappButton:30` (`ConsumerWidget`), `_Panel:121` (`ConsumerStatefulWidget`), `_PanelState:129` (`ConsumerState`), `_Failure:882` (`StatelessWidget`), `_Picker:925` (`ConsumerStatefulWidget`), `_PickerState:945` (`ConsumerState`), `_IncidentPhoneFormatter:1856`.
- `enum` — `_Source:914`.
- **I** 4 → [J227](01_catalog_a.md#j227) · **I** 5 → [J236](01_catalog_i.md#j236) · **I** 6 → [J248](01_catalog_k.md#j248) · **I** 7 → [J469](01_catalog_i.md#j469) · **I** 8 → [J506](01_catalog_a.md#j506) · **I** 9 → [J543](01_catalog_a.md#j543) · **I** 10 → [J546](01_catalog_i.md#j546) · **I** 11 → [J572](01_catalog_k.md#j572) · **I** 12 → [J614](01_catalog_k.md#j614) · **I** 13 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j748"></a>
### J748 · [`lib/widgets/incident_detail/whatsapp_delivery_badge.dart`](../../lib/widgets/incident_detail/whatsapp_delivery_badge.dart)

библиотека · 200 строк · 2 объявл. · из main NW

- `class` — `WhatsappDeliverySlot:7` (`StatelessWidget`), `WhatsappDeliveryBadge:39` (`StatelessWidget`).
- **I** 3 → [J470](01_catalog_i.md#j470)
- Вне lib · `flutter`.

<a id="j822"></a>
### J822 · [`lib/widgets/whatsapp_audio.dart`](../../lib/widgets/whatsapp_audio.dart)

библиотека · 308 строк · 9 объявл. · из main NW

- `var` — `_marker:15`, `_focus:46`, `whatsappAudioPlayerFactory:47`.
- `function` — `whatsappAudioCaption:18`, `whatsappAudioOwner:36`.
- `typedef` — `WhatsappAudioOwner:34`.
- `class` — `_Focus:42`, `WhatsappAudioControl:51` (`ConsumerStatefulWidget`), `_WhatsappAudioControlState:72` (`ConsumerState`).
- **I** 9 → [J236](01_catalog_i.md#j236) · **I** 10 → [J248](01_catalog_k.md#j248) · **I** 11 → [J543](01_catalog_a.md#j543) · **I** 12 → [J546](01_catalog_i.md#j546) · **I** 13 → [J669](01_catalog_i.md#j669) · **I+** 13 → [J670](01_catalog_i.md#j670)
- Вне lib · `audioplayers`, `dart:async`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j823"></a>
### J823 · [`lib/widgets/whatsapp_chat_scroll.dart`](../../lib/widgets/whatsapp_chat_scroll.dart)

библиотека · 71 строк · 2 объявл. · из main NW

- `class` — `WhatsappChatArrival:7`, `WhatsappChatNotice:39` (`StatelessWidget`).
- **I** 3 → [J672](01_catalog_i.md#j672)
- Вне lib · `flutter`.

<a id="j824"></a>
### J824 · [`lib/widgets/whatsapp_director_settings.dart`](../../lib/widgets/whatsapp_director_settings.dart)

библиотека · 635 строк · 4 объявл. · из main NW

- `function` — `_canManage:12`.
- `class` — `WhatsappDirectorSettings:17` (`ConsumerWidget`), `_DirectorDialog:85` (`StatefulWidget`), `_DirectorDialogState:95` (`State`).
- **I** 5 → [J227](01_catalog_a.md#j227) · **I** 6 → [J248](01_catalog_k.md#j248) · **I** 7 → [J506](01_catalog_a.md#j506) · **I** 8 → [J543](01_catalog_a.md#j543) · **I** 9 → [J546](01_catalog_i.md#j546) · **I** 10 → [J614](01_catalog_k.md#j614)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j825"></a>
### J825 · [`lib/widgets/whatsapp_groups_widgets.dart`](../../lib/widgets/whatsapp_groups_widgets.dart)

библиотека · 1 990 строк · 12 объявл. · из main NW

- `var` — `_kGroupWaGreen:20`, `_kGroupWaDarkGreen:21`, `_groupPulseTime:22`.
- `function` — `confirmWhatsappGroupPulse:25`.
- `class` — `_WhatsappGroupPulseDialog:39` (`StatefulWidget`), `_WhatsappGroupPulseDialogState:53` (`State`), `WhatsappGroupPulseStatus:393` (`StatelessWidget`), `WhatsappGroupDecisions:492` (`StatelessWidget`), `WhatsappGroupSettingsSheet:541` (`ConsumerStatefulWidget`), `_WhatsappGroupSettingsSheetState:558` (`ConsumerState`), `WhatsappGroupActivitySheet:1267` (`ConsumerStatefulWidget`), `_WhatsappGroupActivitySheetState:1282` (`ConsumerState`).
- **I** 5 → [J227](01_catalog_a.md#j227) · **I** 6 → [J236](01_catalog_i.md#j236) · **I** 7 → [J506](01_catalog_a.md#j506) · **I** 8 → [J543](01_catalog_a.md#j543) · **I** 9 → [J546](01_catalog_i.md#j546) · **I** 10 → [J558](01_catalog_k.md#j558) · **I** 11 → [J598](01_catalog_k.md#j598) · **I** 12 → [J608](01_catalog_p.md#j608) · **I** 13 → [J610](01_catalog_k.md#j610) · **I** 14 → [J753](01_catalog_k.md#j753)
- **I** 15 → [J822](01_catalog_i.md#j822) · **I** 16 → [J672](01_catalog_i.md#j672) · **I** 17 → [J823](01_catalog_i.md#j823) · **I** 18 → [J717](01_catalog_h.md#j717)
- Вне lib · `flutter`, `flutter_riverpod`, `intl`.

<a id="j826"></a>
### J826 · [`lib/widgets/whatsapp_payment_preview.dart`](../../lib/widgets/whatsapp_payment_preview.dart)

библиотека · 227 строк · 5 объявл. · из main NW

- `class` — `WhatsappPaymentPreview:6` (`StatelessWidget`), `_ScheduleNote:81` (`StatelessWidget`), `_PaymentTotals:102` (`StatelessWidget`), `_PaymentExample:151` (`StatelessWidget`).
- `function` — `confirmWhatsappPayment:184`.
- **I** 3 → [J236](01_catalog_i.md#j236) · **I** 4 → [J597](01_catalog_k.md#j597)
- Вне lib · `flutter`.

<a id="j827"></a>
### J827 · [`lib/widgets/whatsapp_subscription_link.dart`](../../lib/widgets/whatsapp_subscription_link.dart)

библиотека · 184 строк · 6 объявл. · из main NW

- `var` — `_message:12`, `_sharingOrg:39`.
- `function` — `whatsappSubscriptionUrl:15`.
- `class` — `WhatsappSubscriptionLink:50` (`ConsumerStatefulWidget`), `_WhatsappSubscriptionLinkState:65` (`ConsumerState`), `_SubscriptionDialog:110` (`ConsumerWidget`).
- **I** 6 → [J227](01_catalog_a.md#j227) · **I** 7 → [J236](01_catalog_i.md#j236) · **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J506](01_catalog_a.md#j506) · **I** 10 → [J543](01_catalog_a.md#j543)
- Вне lib · `flutter`, `flutter_riverpod`, `qr_flutter`.

<a id="i06"></a>
## I06 · Объявления

Файлов 4, самостоятельных библиотек 4, частей 0. [Связи области](01_matrix.md#i06).

<a id="j198"></a>
### J198 · [`lib/models/announcement_models.dart`](../../lib/models/announcement_models.dart)

библиотека · 214 строк · 8 объявл. · из main NW

- `function` — `announcementPriorityLabel:3`, `announcementPriorityColor:14`, `announcementPriorityIcon:25`, `formatRemainingTime:36`.
- `class` — `StaffAnnouncementItem:46`, `StaffAnnouncementsPage:123`, `AnnouncementViewItem:151`, `AnnouncementViewsPage:186`.
- Вне lib · `flutter`.

<a id="j294"></a>
### J294 · [`lib/screens/announcement_editor_screen.dart`](../../lib/screens/announcement_editor_screen.dart)

библиотека · 1 699 строк · 2 объявл. · из main NW

- `class` — `AnnouncementEditorScreen:19` (`ConsumerStatefulWidget`), `_AnnouncementEditorScreenState:42` (`ConsumerState`).
- **I** 4 → [J198](01_catalog_i.md#j198) · **I** 5 → [J432](01_catalog_i.md#j432) · **I** 6 → [J437](01_catalog_k.md#j437) · **I** 7 → [J519](01_catalog_k.md#j519) · **I** 8 → [J566](01_catalog_h.md#j566) · **I** 9 → [J558](01_catalog_k.md#j558) · **I** 10 → [J572](01_catalog_k.md#j572) · **I** 11 → [J753](01_catalog_k.md#j753) · **I** 12 → [J760](01_catalog_k.md#j760) · **I** 13 → [J420](01_catalog_i.md#j420)
- **I+** 13 → [J419](01_catalog_k.md#j419) · **I** 14 → [J783](01_catalog_h.md#j783) · **I** 15 → [J716](01_catalog_h.md#j716) · **I** 16 → [J219](01_catalog_h.md#j219)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j295"></a>
### J295 · [`lib/screens/announcements_management_screen.dart`](../../lib/screens/announcements_management_screen.dart)

библиотека · 693 строк · 4 объявл. · из main NW

- `class` — `AnnouncementsManagementScreen:15` (`ConsumerStatefulWidget`), `_AnnouncementsManagementScreenState:23` (`ConsumerState`), `_AnnouncementViewsSheet:573` (`ConsumerStatefulWidget`), `_AnnouncementViewsSheetState:589` (`ConsumerState`).
- **I** 4 → [J198](01_catalog_i.md#j198) · **I** 5 → [J227](01_catalog_a.md#j227) · **I** 6 → [J432](01_catalog_i.md#j432) · **I** 7 → [J506](01_catalog_a.md#j506) · **I** 8 → [J558](01_catalog_k.md#j558) · **I** 9 → [J610](01_catalog_k.md#j610) · **I** 10 → [J753](01_catalog_k.md#j753) · **I** 11 → [J294](01_catalog_i.md#j294) · **I** 12 → [J420](01_catalog_i.md#j420) · **I+** 12 → [J419](01_catalog_k.md#j419)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j432"></a>
### J432 · [`lib/services/announcement_service.dart`](../../lib/services/announcement_service.dart)

библиотека · 111 строк · 2 объявл. · из main NW

- `class` — `AnnouncementService:8`.
- `var` — `announcementServiceProvider:109`.
- **I** 4 → [J198](01_catalog_i.md#j198) · **I** 5 → [J437](01_catalog_k.md#j437) · **I** 6 → [J539](01_catalog_k.md#j539)
- Вне lib · `dio`, `flutter_riverpod`.
