# 01 · Интеграции и документы · D

[К инвентаризации](01_inventory_and_map.md) · [Реестр файлов](01_files.md) · [Матрица](01_matrix.md) · [Прямые импорты](01_boundary_imports.md)

Здесь собраны все файлы соответствующих функциональных областей из разных каталогов. В каждой записи указан полный путь. Идентификаторы J постоянны для этого снимка. Номер после имени обозначает строку объявления. Для класса в скобках приведён выбранный базовый тип из разрешённой иерархии Flutter, Riverpod или Drift, если он найден.

Связи указаны по строкам директив. I — import, E — export, P — part, знак + указывает на условную альтернативу. Обратная принадлежность part of указана у части. Внешние библиотеки сгруппированы по пакету. Служебные методы и поля классов в перечень верхнеуровневых объявлений не входят.

[D01 ГИС ЖКХ, выгрузки, исполнители и досудебная работа](#d01) · [D02 Центр импорта и файлы XLS](#d02) · [D03 Сравнение и сопоставление адресов](#d03) · [D04 Общие отчёты, секции и реестры продаж](#d04)

<a id="d01"></a>
## D01 · ГИС ЖКХ, выгрузки, исполнители и досудебная работа

Файлов 28, самостоятельных библиотек 27, частей 1. [Связи области](01_matrix.md#d01).

<a id="j208"></a>
### J208 · [`lib/models/gis_details_models.dart`](../../lib/models/gis_details_models.dart)

библиотека · 458 строк · 11 объявл. · из main NW

- `class` — `GisParamDef:18`, `GisParamGroup:60`, `GisParamValue:89`, `GisParamSaveResult:114`, `GisGroupProgress:141`, `GisHouseSummary:170`, `Entrance:202`, `Lift:240`, `GisRoom:278`, `AccountBasis:340`, `PdExtraRow:418`.
- **I** 16 → [J555](01_catalog_k.md#j555)

<a id="j209"></a>
### J209 · [`lib/models/gis_pretrial_models.dart`](../../lib/models/gis_pretrial_models.dart)

библиотека · 124 строк · 7 объявл. · из main NW

- `var` — `gisAnswerSeparator:7`.
- `function` — `composeGisAnswer:10`, `_amount:53`.
- `class` — `GisPretrialAccount:20`, `GisPretrialWarning:38`, `GisPretrialServiceItem:58`, `GisPretrialPreview:70`.
- **I** 3 → [J555](01_catalog_k.md#j555) · **P** 5 → [J210](01_catalog_d.md#j210)
- Вне lib · `json_annotation`.

<a id="j210"></a>
### J210 · [`lib/models/gis_pretrial_models.g.dart`](../../lib/models/gis_pretrial_models.g.dart)

часть · [J209](01_catalog_d.md#j209) · генерация · 73 строк · 4 объявл. · из main NW

- `function` — `_$GisPretrialAccountFromJson:9`, `_$GisPretrialWarningFromJson:17`, `_$GisPretrialServiceItemFromJson:24`, `_$GisPretrialPreviewFromJson:31`.
- `part of` на строке 3 → [J209](01_catalog_d.md#j209).

<a id="j283"></a>
### J283 · [`lib/screens/account_gis_screen.dart`](../../lib/screens/account_gis_screen.dart)

библиотека · 1 146 строк · 2 объявл. · из main NW

- `class` — `AccountGisScreen:31` (`ConsumerStatefulWidget`), `_AccountGisScreenState:40` (`ConsumerState`).
- **I** 5 → [J219](01_catalog_h.md#j219) · **I** 6 → [J227](01_catalog_a.md#j227) · **I** 7 → [J208](01_catalog_d.md#j208) · **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J265](01_catalog_k.md#j265) · **I** 10 → [J274](01_catalog_b.md#j274) · **I** 11 → [J452](01_catalog_d.md#j452) · **I** 12 → [J482](01_catalog_h.md#j482) · **I** 13 → [J280](01_catalog_b.md#j280) · **I** 14 → [J506](01_catalog_a.md#j506)
- **I** 15 → [J519](01_catalog_k.md#j519) · **I** 16 → [J558](01_catalog_k.md#j558) · **I** 17 → [J577](01_catalog_d.md#j577) · **I** 18 → [J579](01_catalog_d.md#j579) · **I** 19 → [J600](01_catalog_k.md#j600) · **I** 20 → [J610](01_catalog_k.md#j610) · **I** 21 → [J753](01_catalog_k.md#j753) · **I** 22 → [J760](01_catalog_k.md#j760) · **I** 23 → [J792](01_catalog_k.md#j792) · **I** 24 → [J578](01_catalog_d.md#j578)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j325"></a>
### J325 · [`lib/screens/gis_contact_transfer_screen.dart`](../../lib/screens/gis_contact_transfer_screen.dart)

библиотека · 787 строк · 3 объявл. · из main NW

- `enum` — `_Mode:24`.
- `class` — `GisContactTransferScreen:26` (`ConsumerStatefulWidget`), `_GisContactTransferScreenState:81` (`ConsumerState`).
- **I** 10 → [J006](01_catalog_k.md#j006) · **I** 11 → [J248](01_catalog_k.md#j248) · **I** 12 → [J437](01_catalog_k.md#j437) · **I** 13 → [J451](01_catalog_d.md#j451) · **I** 14 → [J506](01_catalog_a.md#j506) · **I** 15 → [J543](01_catalog_a.md#j543) · **I** 16 → [J545](01_catalog_a.md#j545) · **I** 17 → [J558](01_catalog_k.md#j558) · **I** 18 → [J572](01_catalog_k.md#j572) · **I** 19 → [J621](01_catalog_k.md#j621)
- **I** 20 → [J622](01_catalog_k.md#j622) · **I** 21 → [J632](01_catalog_b.md#j632) · **I** 22 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:typed_data`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `intl`.

<a id="j326"></a>
### J326 · [`lib/screens/gis_executors_screen.dart`](../../lib/screens/gis_executors_screen.dart)

библиотека · 559 строк · 3 объявл. · из main NW

- `class` — `GisExecutorsScreen:11` (`ConsumerWidget`), `_ExecutorDialog:351` (`ConsumerStatefulWidget`), `_ExecutorDialogState:359` (`ConsumerState`).
- **I** 5 → [J453](01_catalog_d.md#j453) · **I** 6 → [J558](01_catalog_k.md#j558) · **I** 7 → [J572](01_catalog_k.md#j572) · **I** 8 → [J753](01_catalog_k.md#j753)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j327"></a>
### J327 · [`lib/screens/gis_params_screen.dart`](../../lib/screens/gis_params_screen.dart)

библиотека · 1 258 строк · 2 объявл. · из main NW

- `class` — `GisParamsScreen:20` (`ConsumerStatefulWidget`), `_GisParamsScreenState:38` (`ConsumerState`).
- **I** 6 → [J208](01_catalog_d.md#j208) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J265](01_catalog_k.md#j265) · **I** 9 → [J506](01_catalog_a.md#j506) · **I** 10 → [J452](01_catalog_d.md#j452) · **I** 11 → [J558](01_catalog_k.md#j558) · **I** 12 → [J572](01_catalog_k.md#j572) · **I** 13 → [J579](01_catalog_d.md#j579) · **I** 14 → [J610](01_catalog_k.md#j610) · **I** 15 → [J753](01_catalog_k.md#j753)
- **I** 16 → [J760](01_catalog_k.md#j760) · **I** 17 → [J814](01_catalog_k.md#j814)
- Вне lib · `dart:math`, `flutter`, `flutter_riverpod`.

<a id="j328"></a>
### J328 · [`lib/screens/gis_screen.dart`](../../lib/screens/gis_screen.dart)

библиотека · 4 405 строк · 13 объявл. · из main NW

- `var` — `gisImportAllowedExtensions:48`, `gisTemplatesProvider:54`, `gisBoilerHousesProvider:102`, `_gisOfflineSummary:196`.
- `function` — `gisArchiveHint:50`.
- `class` — `_PeriodRange:120`, `_AcknowledgmentOptions:129`, `GisScreen:143` (`ConsumerStatefulWidget`), `_GisScreenState:247` (`ConsumerState`), `_TemplateCard:3984` (`StatelessWidget`), `_GisTemplatesStatusBox:4269` (`StatefulWidget`), `_GisTemplatesStatusBoxState:4288` (`State`).
- `enum` — `_GisSectionTab:151`.
- **I** 7 → [J006](01_catalog_k.md#j006) · **I** 8 → [J203](01_catalog_h.md#j203) · **I** 9 → [J212](01_catalog_d.md#j212) · **I** 10 → [J227](01_catalog_a.md#j227) · **I** 11 → [J248](01_catalog_k.md#j248) · **I** 12 → [J495](01_catalog_k.md#j495) · **I** 13 → [J500](01_catalog_k.md#j500) · **I** 14 → [J437](01_catalog_k.md#j437) · **I** 15 → [J438](01_catalog_h.md#j438) · **I** 16 → [J447](01_catalog_k.md#j447)
- **I** 17 → [J454](01_catalog_d.md#j454) · **I** 18 → [J455](01_catalog_d.md#j455) · **I** 19 → [J506](01_catalog_a.md#j506) · **I** 20 → [J519](01_catalog_k.md#j519) · **I** 21 → [J543](01_catalog_a.md#j543) · **I** 22 → [J558](01_catalog_k.md#j558) · **I** 23 → [J572](01_catalog_k.md#j572) · **I** 24 → [J621](01_catalog_k.md#j621) · **I** 25 → [J690](01_catalog_d.md#j690) · **I** 26 → [J691](01_catalog_d.md#j691)
- **I** 27 → [J694](01_catalog_d.md#j694) · **I** 28 → [J674](01_catalog_k.md#j674) · **I** 29 → [J689](01_catalog_d.md#j689) · **I** 30 → [J753](01_catalog_k.md#j753) · **I** 31 → [J769](01_catalog_b.md#j769) · **I** 32 → [J770](01_catalog_b.md#j770) · **I** 33 → [J777](01_catalog_k.md#j777) · **I** 34 → [J284](01_catalog_a.md#j284) · **I** 35 → [J286](01_catalog_b.md#j286) · **I** 36 → [J291](01_catalog_h.md#j291)
- **I** 37 → [J329](01_catalog_d.md#j329) · **I** 38 → [J339](01_catalog_i.md#j339) · **I** 39 → [J360](01_catalog_b.md#j360) · **I** 40 → [J375](01_catalog_d.md#j375) · **I** 41 → [J326](01_catalog_d.md#j326) · **I** 42 → [J332](01_catalog_d.md#j332) · **I** 43 → [J352](01_catalog_b.md#j352) · **I** 44 → [J357](01_catalog_a.md#j357)
- Вне lib · `dio`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j329"></a>
### J329 · [`lib/screens/gis_transfer_screen.dart`](../../lib/screens/gis_transfer_screen.dart)

библиотека · 21 строк · 1 объявл. · из main NW

- `class` — `GisTransferScreen:10` (`StatelessWidget`).
- **I** 3 → [J212](01_catalog_d.md#j212) · **I** 4 → [J332](01_catalog_d.md#j332)
- Вне lib · `flutter`.

<a id="j451"></a>
### J451 · [`lib/services/gis_contact_transfer_service.dart`](../../lib/services/gis_contact_transfer_service.dart)

библиотека · 241 строк · 5 объявл. · из main NW

- `extension` — `GisContactPermissions:12`.
- `typedef` — `GisContactExport:27`, `GisContactSample:33`.
- `class` — `GisContactReport:47`, `GisContactTransferService:113`.
- **I** 6 → [J227](01_catalog_a.md#j227) · **I** 7 → [J621](01_catalog_k.md#j621) · **I** 8 → [J493](01_catalog_k.md#j493) · **I** 9 → [J506](01_catalog_a.md#j506) · **I** 10 → [J530](01_catalog_k.md#j530)
- Вне lib · `dart:convert`, `dart:typed_data`, `dio`.

<a id="j452"></a>
### J452 · [`lib/services/gis_details_service.dart`](../../lib/services/gis_details_service.dart)

библиотека · 271 строк · 3 объявл. · из main NW

- `var` — `gisDetailsServiceProvider:19`, `gisCatalogProvider:25`.
- `class` — `GisDetailsService:30`.
- **I** 13 → [J006](01_catalog_k.md#j006) · **I** 14 → [J208](01_catalog_d.md#j208) · **I** 15 → [J437](01_catalog_k.md#j437) · **I** 16 → [J493](01_catalog_k.md#j493) · **I** 17 → [J530](01_catalog_k.md#j530)
- Вне lib · `dio`, `flutter_riverpod`.

<a id="j453"></a>
### J453 · [`lib/services/gis_executor_service.dart`](../../lib/services/gis_executor_service.dart)

библиотека · 125 строк · 4 объявл. · из main NW

- `class` — `GisExecutor:15`, `GisExecutorService:90`.
- `var` — `gisExecutorServiceProvider:71`, `gisExecutorsProvider:78`.
- **I** 4 → [J006](01_catalog_k.md#j006) · **I** 5 → [J600](01_catalog_k.md#j600) · **I** 6 → [J437](01_catalog_k.md#j437) · **I** 7 → [J519](01_catalog_k.md#j519) · **I** 8 → [J543](01_catalog_a.md#j543)
- Вне lib · `dio`, `flutter_riverpod`.

<a id="j454"></a>
### J454 · [`lib/services/gis_pd_components.dart`](../../lib/services/gis_pd_components.dart)

библиотека · 165 строк · 6 объявл. · из main NW

- `class` — `GisPdTemplate:12`, `GisPdCatalog:43`, `GisPdComponents:91`, `GisPdComponentsState:156` (`AnyNotifier`).
- `var` — `gisPdSessionProvider:144`, `gisPdComponentsProvider:151`.
- **I** 7 → [J006](01_catalog_k.md#j006) · **I** 8 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:convert`, `dart:typed_data`, `dio`, `flutter_riverpod`.

<a id="j455"></a>
### J455 · [`lib/services/gis_service.dart`](../../lib/services/gis_service.dart)

библиотека · 921 строк · 6 объявл. · из main NW

- `var` — `gisServiceProvider:21`.
- `class` — `GisTemplateInfo:27`, `GisPreflight:55`, `GisImportResult:103`, `GisExportResult:151`, `GisService:202`.
- **I** 10 → [J212](01_catalog_d.md#j212) · **I** 11 → [J587](01_catalog_d.md#j587) · **I** 12 → [J615](01_catalog_k.md#j615) · **I** 13 → [J621](01_catalog_k.md#j621) · **I** 15 → [J437](01_catalog_k.md#j437) · **I** 16 → [J454](01_catalog_d.md#j454) · **I** 17 → [J493](01_catalog_k.md#j493) · **I** 18 → [J530](01_catalog_k.md#j530) · **I** 19 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:typed_data`, `dio`, `flutter`, `flutter_riverpod`, `path`, `path_provider`, `universal_io`.

<a id="j576"></a>
### J576 · [`lib/utils/gis_appeal_time.dart`](../../lib/utils/gis_appeal_time.dart)

библиотека · 8 строк · 3 объявл. · из main NW

- `var` — `_minute:3`, `_second:4`.
- `function` — `gisAppealTime:7`.
- Вне lib · `intl`.

<a id="j577"></a>
### J577 · [`lib/utils/gis_dictionaries.dart`](../../lib/utils/gis_dictionaries.dart)

библиотека · 149 строк · 10 объявл. · из main NW

- `var` — `gisStates:11`, `gisLifecycleStages:18`, `gisHostelTypes:29`, `gisTimezones:45`, `gisPremisesCharacteristics:89`, `gisPremisesTypes:96`, `gisAccountTypes:103`, `gisDocumentTypes:114`.
- `class` — `GisTimezone:69`.
- `function` — `gisBoolLabel:146`.

<a id="j578"></a>
### J578 · [`lib/utils/gis_registry.dart`](../../lib/utils/gis_registry.dart)

библиотека · 60 строк · 4 объявл. · из main NW

- `function` — `gisRegistrySourceLabel:5`, `gisPremiseTitle:21`, `gisPremiseRowTitle:42`.
- `extension` — `AccountRegistryLabels:50`.
- **I** 1 → [J219](01_catalog_h.md#j219)

<a id="j579"></a>
### J579 · [`lib/utils/gis_validators.dart`](../../lib/utils/gis_validators.dart)

библиотека · 244 строк · 23 объявл. · из main NW

- `var` — `gisYearMin:17`, `gisYearMax:18`, `gisMaxIntDigits:21`, `gisMaxAreaFractionDigits:25`, `gisMaxAreaIntDigits:26`, `gisMaxStringLength:29`.
- `function` — `gisOktmoError:36`, `gisYearError:47`, `gisIntError:59`, `gisDecimalError:71`, `gisGuidError:91`, `gisDateError:104`, `parseGisDate:115`, `_buildDate:141`, `formatGisDate:149`, `gisIntFormatters:155`, `parseGisDecimal:196`, `gisJkuError:203`.
- `function` — `gisTenantAllowed:211`, `gisAccountAreaError:214`, `gisShareError:223`, `gisEgrpError:234`.
- `class` — `GisDecimalFormatter:165`.
- Вне lib · `flutter`.

<a id="j688"></a>
### J688 · [`lib/widgets/gis_appeal_deadline.dart`](../../lib/widgets/gis_appeal_deadline.dart)

библиотека · 170 строк · 4 объявл. · из main NW

- `function` — `gisJournalBadge:10`.
- `class` — `GisAppealDeadline:30` (`StatelessWidget`), `_DeadlinePulse:124` (`StatefulWidget`), `_DeadlinePulseState:132` (`State`).
- **I** 5 → [J215](01_catalog_i.md#j215) · **I** 6 → [J558](01_catalog_k.md#j558) · **I** 7 → [J576](01_catalog_d.md#j576)
- Вне lib · `dart:async`, `flutter`.

<a id="j689"></a>
### J689 · [`lib/widgets/gis_appeal_sync.dart`](../../lib/widgets/gis_appeal_sync.dart)

библиотека · 128 строк · 4 объявл. · из main NW

- `function` — `_receivesChanges:16`.
- `var` — `appealBriefRefreshProvider:21`, `_pendingBriefsProvider:31`.
- `class` — `GisAppealSync:76`.
- **I** 6 → [J006](01_catalog_k.md#j006) · **I** 7 → [J212](01_catalog_d.md#j212) · **I** 8 → [J227](01_catalog_a.md#j227) · **I** 9 → [J248](01_catalog_k.md#j248) · **I** 10 → [J444](01_catalog_k.md#j444) · **I** 11 → [J455](01_catalog_d.md#j455) · **I** 12 → [J506](01_catalog_a.md#j506) · **I** 13 → [J521](01_catalog_k.md#j521) · **I** 14 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j690"></a>
### J690 · [`lib/widgets/gis_appeals_actions.dart`](../../lib/widgets/gis_appeals_actions.dart)

библиотека · 847 строк · 12 объявл. · из main NW

- `class` — `GisAppealsExportRange:21`, `_SheetDateRow:313` (`StatelessWidget`), `GisExchangeBar:645` (`StatelessWidget`), `GisAppealsExchangeBar:738` (`StatelessWidget`), `_CompactPillAction:773` (`StatelessWidget`).
- `function` — `_dmy:35`, `gisErrorText:41`, `pickGisAppealsExportRange:68`, `pickAndOpenGisAppealsImport:381`, `gisAnswersCancelled:435`, `runGisAppealsExport:441`.
- `var` — `gisAnswersArchiveHint:432`.
- **I** 9 → [J212](01_catalog_d.md#j212) · **I** 10 → [J227](01_catalog_a.md#j227) · **I** 11 → [J328](01_catalog_d.md#j328) · **I** 12 → [J332](01_catalog_d.md#j332) · **I** 13 → [J447](01_catalog_k.md#j447) · **I** 14 → [J455](01_catalog_d.md#j455) · **I** 15 → [J558](01_catalog_k.md#j558) · **I** 16 → [J621](01_catalog_k.md#j621) · **I** 17 → [J689](01_catalog_d.md#j689) · **I** 18 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:convert`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j691"></a>
### J691 · [`lib/widgets/gis_kvit_checklist_card.dart`](../../lib/widgets/gis_kvit_checklist_card.dart)

библиотека · 216 строк · 4 объявл. · из main NW

- `class` — `GisKvitStep:7`, `GisKvitChecklistCard:72` (`StatelessWidget`).
- `var` — `gisKvitSteps:25`, `gisKvitStep2Warning:67`.
- **I** 3 → [J558](01_catalog_k.md#j558) · **I** 4 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j692"></a>
### J692 · [`lib/widgets/gis_payment_docs_actions.dart`](../../lib/widgets/gis_payment_docs_actions.dart)

библиотека · 702 строк · 8 объявл. · из main NW

- `var` — `_xlsImportAllowedExtensions:20`, `_monthNamesRu:22`.
- `function` — `_formatMonthYear:38`, `pickAndOpenPaymentDocsXlsImport:54`, `pickGisPaymentDocsExportOptions:95`, `runGisPaymentDocsExport:356`, `_downloadPdProblems:666`.
- `class` — `GisPaymentDocsExportOptions:43`.
- **I** 6 → [J212](01_catalog_d.md#j212) · **I** 7 → [J332](01_catalog_d.md#j332) · **I** 8 → [J447](01_catalog_k.md#j447) · **I** 9 → [J454](01_catalog_d.md#j454) · **I** 10 → [J455](01_catalog_d.md#j455) · **I** 11 → [J543](01_catalog_a.md#j543) · **I** 12 → [J558](01_catalog_k.md#j558) · **I** 13 → [J621](01_catalog_k.md#j621) · **I** 14 → [J690](01_catalog_d.md#j690) · **I** 15 → [J693](01_catalog_d.md#j693)
- **I** 16 → [J694](01_catalog_d.md#j694) · **I** 17 → [J753](01_catalog_k.md#j753) · **I** 18 → [J777](01_catalog_k.md#j777)
- Вне lib · `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j693"></a>
### J693 · [`lib/widgets/gis_pd_components.dart`](../../lib/widgets/gis_pd_components.dart)

библиотека · 288 строк · 6 объявл. · из main NW

- `function` — `gisComponentProblem:10`, `configureGisPdComponents:29`.
- `var` — `gisPdPickerProvider:15`.
- `class` — `GisPdComponentsControl:36` (`ConsumerWidget`), `_ComponentsDialog:75` (`ConsumerStatefulWidget`), `_ComponentsDialogState:82` (`ConsumerState`).
- **I** 6 → [J454](01_catalog_d.md#j454) · **I** 7 → [J455](01_catalog_d.md#j455) · **I** 8 → [J690](01_catalog_d.md#j690)
- Вне lib · `dio`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j694"></a>
### J694 · [`lib/widgets/gis_preflight_card.dart`](../../lib/widgets/gis_preflight_card.dart)

библиотека · 268 строк · 6 объявл. · из main NW

- `typedef` — `GisPdPeriod:16`, `GisPdSelection:17`.
- `function` — `gisPdFilters:20`.
- `class` — `GisComponentTotalsCheck:29` (`StatelessWidget`), `GisPreflightCard:89` (`StatelessWidget`).
- `var` — `gisPreflightProvider:51`.
- **I** 5 → [J006](01_catalog_k.md#j006) · **I** 6 → [J454](01_catalog_d.md#j454) · **I** 7 → [J455](01_catalog_d.md#j455) · **I** 8 → [J519](01_catalog_k.md#j519) · **I** 9 → [J543](01_catalog_a.md#j543) · **I** 10 → [J558](01_catalog_k.md#j558) · **I** 11 → [J690](01_catalog_d.md#j690) · **I** 12 → [J693](01_catalog_d.md#j693) · **I** 13 → [J753](01_catalog_k.md#j753) · **I** 14 → [J777](01_catalog_k.md#j777)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j737"></a>
### J737 · [`lib/widgets/incident_detail/gis_appeal_card.dart`](../../lib/widgets/incident_detail/gis_appeal_card.dart)

библиотека · 2 117 строк · 2 объявл. · из main NW

- `class` — `GisAppealCard:35` (`ConsumerStatefulWidget`), `_GisAppealCardState:53` (`ConsumerState`).
- **I** 6 → [J215](01_catalog_i.md#j215) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J265](01_catalog_k.md#j265) · **I** 10 → [J278](01_catalog_k.md#j278) · **I** 11 → [J600](01_catalog_k.md#j600) · **I** 12 → [J326](01_catalog_d.md#j326) · **I** 13 → [J453](01_catalog_d.md#j453) · **I** 14 → [J468](01_catalog_i.md#j468) · **I** 15 → [J506](01_catalog_a.md#j506)
- **I** 16 → [J519](01_catalog_k.md#j519) · **I** 17 → [J558](01_catalog_k.md#j558) · **I** 18 → [J576](01_catalog_d.md#j576) · **I** 19 → [J726](01_catalog_i.md#j726) · **I** 20 → [J751](01_catalog_i.md#j751) · **I** 21 → [J753](01_catalog_k.md#j753) · **I** 22 → [J760](01_catalog_k.md#j760) · **I** 23 → [J739](01_catalog_d.md#j739) · **I** 24 → [J738](01_catalog_d.md#j738)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j738"></a>
### J738 · [`lib/widgets/incident_detail/gis_pretrial_confirmation.dart`](../../lib/widgets/incident_detail/gis_pretrial_confirmation.dart)

библиотека · 543 строк · 4 объявл. · из main NW

- `typedef` — `GisPretrialConfirmation:8`.
- `function` — `showGisPretrialConfirmation:11`.
- `class` — `_GisPretrialConfirmationDialog:34` (`StatefulWidget`), `_GisPretrialConfirmationDialogState:54` (`State`).
- **I** 3 → [J209](01_catalog_d.md#j209) · **I** 4 → [J215](01_catalog_i.md#j215) · **I** 5 → [J558](01_catalog_k.md#j558) · **I** 6 → [J597](01_catalog_k.md#j597)
- Вне lib · `flutter`.

<a id="j739"></a>
### J739 · [`lib/widgets/incident_detail/gis_pretrial_panel.dart`](../../lib/widgets/incident_detail/gis_pretrial_panel.dart)

библиотека · 854 строк · 7 объявл. · из main NW

- `typedef` — `_PreviewKey:22`.
- `var` — `_previewProvider:30`.
- `class` — `GisPretrialDraft:62`, `GisPretrialReview:112`, `GisPretrialPanel:235` (`ConsumerWidget`), `_AccountDialog:733` (`ConsumerStatefulWidget`), `_AccountDialogState:748` (`ConsumerState`).
- **I** 8 → [J006](01_catalog_k.md#j006) · **I** 9 → [J209](01_catalog_d.md#j209) · **I** 10 → [J215](01_catalog_i.md#j215) · **I** 11 → [J227](01_catalog_a.md#j227) · **I** 12 → [J248](01_catalog_k.md#j248) · **I** 13 → [J360](01_catalog_b.md#j360) · **I** 14 → [J468](01_catalog_i.md#j468) · **I** 15 → [J506](01_catalog_a.md#j506) · **I** 16 → [J519](01_catalog_k.md#j519) · **I** 17 → [J558](01_catalog_k.md#j558)
- **I** 18 → [J597](01_catalog_k.md#j597) · **I** 19 → [J753](01_catalog_k.md#j753) · **I** 20 → [J791](01_catalog_k.md#j791)
- Вне lib · `crypto`, `dart:async`, `dart:convert`, `flutter`, `flutter_riverpod`.

<a id="d02"></a>
## D02 · Центр импорта и файлы XLS

Файлов 11, самостоятельных библиотек 11, частей 0. [Связи области](01_matrix.md#d02).

<a id="j212"></a>
### J212 · [`lib/models/import_policy_models.dart`](../../lib/models/import_policy_models.dart)

библиотека · 2 079 строк · 33 объявл. · из main NW

- `enum` — `FieldUpdateMode:4`, `ImportScenario:1144`.
- `class` — `EntityFieldPolicy:41`, `MissingEntityPolicy:108`, `MissingHouseAction:178`, `ItemOverrides:217`, `ImportUpdatePolicy:443`, `ImportFieldMeta:572`, `ImportFieldGroupMeta:602`, `ImportEntityCatalog:624`, `ImportPresetMeta:652`, `ImportPolicySchema:682`, `SavedPolicyProfile:1107`, `ImportOverviewStats:1194`.
- `class` — `MissingHouseItem:1236`, `CreatedHouseItem:1258`, `AmbiguousHouseItem:1286`, `KeyCollisionItem:1333`, `PreviewFieldChange:1356`, `PreviewHouseCandidate:1400`, `PreviewOwnerInfo:1426`, `PreviewConflictDetails:1460`, `PreviewItem:1526`, `PreviewMeta:1597`, `XlsDiagnosticItem:1677`, `XlsDiagnosticsSummary:1711`.
- `class` — `XlsInspectResult:1771`, `ImportExecutionResult:1849`.
- `var` — `_baosnaPeriodFilenameRe:1642`, `_bd9MonthFilenameRe:1644`.
- `function` — `_filenameBasename:1647`, `tryParseBaosnaPeriodFromFilename:1653`, `tryParseBd9MonthFromFilename:1666`.
- Вне lib · `dart:convert`.

<a id="j318"></a>
### J318 · [`lib/screens/data_import_screen.dart`](../../lib/screens/data_import_screen.dart)

библиотека · 19 строк · 1 объявл. · из main NW

- `class` — `DataImportScreen:9` (`StatelessWidget`).
- **I** 3 → [J212](01_catalog_d.md#j212) · **I** 4 → [J332](01_catalog_d.md#j332)
- Вне lib · `flutter`.

<a id="j332"></a>
### J332 · [`lib/screens/import_center/import_center_screen.dart`](../../lib/screens/import_center/import_center_screen.dart)

библиотека · 4 411 строк · 2 объявл. · из main NW

- `class` — `ImportCenterScreen:54` (`ConsumerStatefulWidget`), `_ImportCenterScreenState:88` (`ConsumerState`).
- **I** 8 → [J006](01_catalog_k.md#j006) · **I** 9 → [J212](01_catalog_d.md#j212) · **I** 10 → [J248](01_catalog_k.md#j248) · **I** 11 → [J499](01_catalog_k.md#j499) · **I** 12 → [J333](01_catalog_d.md#j333) · **I** 13 → [J227](01_catalog_a.md#j227) · **I** 14 → [J424](01_catalog_b.md#j424) · **I** 15 → [J425](01_catalog_b.md#j425) · **I** 16 → [J437](01_catalog_k.md#j437) · **I** 17 → [J539](01_catalog_k.md#j539)
- **I** 18 → [J443](01_catalog_d.md#j443) · **I** 19 → [J444](01_catalog_k.md#j444) · **I** 20 → [J447](01_catalog_k.md#j447) · **I** 21 → [J455](01_catalog_d.md#j455) · **I** 22 → [J458](01_catalog_d.md#j458) · **I** 23 → [J459](01_catalog_d.md#j459) · **I** 24 → [J506](01_catalog_a.md#j506) · **I** 25 → [J540](01_catalog_k.md#j540) · **I** 26 → [J543](01_catalog_a.md#j543) · **I** 27 → [J558](01_catalog_k.md#j558)
- **I** 28 → [J572](01_catalog_k.md#j572) · **I** 29 → [J577](01_catalog_d.md#j577) · **I** 30 → [J598](01_catalog_k.md#j598) · **I** 31 → [J610](01_catalog_k.md#j610) · **I** 32 → [J621](01_catalog_k.md#j621) · **I** 33 → [J675](01_catalog_k.md#j675) · **I** 34 → [J677](01_catalog_b.md#j677) · **I** 35 → [J684](01_catalog_b.md#j684) · **I** 36 → [J689](01_catalog_d.md#j689) · **I** 37 → [J722](01_catalog_d.md#j722)
- **I** 38 → [J753](01_catalog_k.md#j753) · **I** 39 → [J769](01_catalog_b.md#j769) · **I** 40 → [J356](01_catalog_a.md#j356) · **I** 41 → [J370](01_catalog_b.md#j370) · **I** 42 → [J372](01_catalog_b.md#j372) · **I** 43 → [J775](01_catalog_b.md#j775) · **I** 44 → [J777](01_catalog_k.md#j777) · **I** 45 → [J810](01_catalog_d.md#j810) · **I** 46 → [J292](01_catalog_d.md#j292) · **I+** 46 → [J419](01_catalog_k.md#j419)
- Вне lib · `dart:async`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j333"></a>
### J333 · [`lib/screens/import_center/offline_import_checks.dart`](../../lib/screens/import_center/offline_import_checks.dart)

библиотека · 160 строк · 2 объявл. · из main NW

- `var` — `_checks:10`.
- `class` — `OfflineImportChecks:20` (`ConsumerWidget`).
- **I** 4 → [J004](01_catalog_k.md#j004) · **I** 5 → [J212](01_catalog_d.md#j212) · **I** 6 → [J276](01_catalog_k.md#j276) · **I** 7 → [J506](01_catalog_a.md#j506) · **I** 8 → [J621](01_catalog_k.md#j621)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j334"></a>
### J334 · [`lib/screens/import_xls_screen.dart`](../../lib/screens/import_xls_screen.dart)

библиотека · 20 строк · 1 объявл. · из main NW

- `class` — `ImportXlsScreen:10` (`StatelessWidget`).
- **I** 3 → [J212](01_catalog_d.md#j212) · **I** 4 → [J332](01_catalog_d.md#j332)
- Вне lib · `flutter`.

<a id="j443"></a>
### J443 · [`lib/services/data_import_service.dart`](../../lib/services/data_import_service.dart)

библиотека · 195 строк · 5 объявл. · из main NW

- `var` — `dataImportServiceProvider:8`.
- `class` — `ImportPreview:13`, `ImportEntityResult:39`, `ImportResult:79`, `DataImportService:114`.
- **I** 4 → [J212](01_catalog_d.md#j212) · **I** 5 → [J621](01_catalog_k.md#j621) · **I** 6 → [J437](01_catalog_k.md#j437)
- Вне lib · `dio`, `flutter_riverpod`.

<a id="j458"></a>
### J458 · [`lib/services/import_center_service.dart`](../../lib/services/import_center_service.dart)

библиотека · 380 строк · 6 объявл. · из main NW

- `var` — `importPolicyStorageProvider:16`, `importCenterServiceProvider:20`, `importPolicySchemaProvider:30`, `importOverviewStatsProvider:36`.
- `class` — `ImportPolicyStorage:44`, `ImportCenterService:145`.
- **I** 7 → [J006](01_catalog_k.md#j006) · **I** 8 → [J212](01_catalog_d.md#j212) · **I** 9 → [J621](01_catalog_k.md#j621) · **I** 10 → [J425](01_catalog_b.md#j425) · **I** 11 → [J437](01_catalog_k.md#j437) · **I** 12 → [J443](01_catalog_d.md#j443) · **I** 13 → [J455](01_catalog_d.md#j455) · **I** 14 → [J459](01_catalog_d.md#j459)
- Вне lib · `dart:convert`, `dio`, `flutter_riverpod`, `shared_preferences`.

<a id="j459"></a>
### J459 · [`lib/services/import_xls_service.dart`](../../lib/services/import_xls_service.dart)

библиотека · 156 строк · 3 объявл. · из main NW

- `var` — `importXlsServiceProvider:9`.
- `class` — `XlsHistoryEntry:14`, `ImportXlsService:41`.
- **I** 4 → [J212](01_catalog_d.md#j212) · **I** 5 → [J587](01_catalog_d.md#j587) · **I** 6 → [J621](01_catalog_k.md#j621) · **I** 7 → [J437](01_catalog_k.md#j437)
- Вне lib · `dio`, `flutter_riverpod`.

<a id="j587"></a>
### J587 · [`lib/utils/import_registry_name.dart`](../../lib/utils/import_registry_name.dart)

библиотека · 15 строк · 3 объявл. · из main NW

- `var` — `importRegistryNameLimit:1`, `importRegistryNameBreaks:2`.
- `function` — `importRegistryName:5`.

<a id="j722"></a>
### J722 · [`lib/widgets/import_preview_manager.dart`](../../lib/widgets/import_preview_manager.dart)

библиотека · 2 683 строк · 19 объявл. · из main NW

- `enum` — `PreviewViewMode:14`.
- `class` — `PreviewFilterKeys:17`, `PreviewLiveSummary:27`, `ImportPreviewManager:54` (`StatefulWidget`), `_ImportPreviewManagerState:86` (`State`), `ImportPreviewFullScreenPage:1027` (`StatefulWidget`), `_ImportPreviewFullScreenPageState:1055` (`State`), `_HousePreviewGroup:1124`, `_HousePreviewGroupBuilder:1154`, `_PreviewRowTile:1292` (`StatelessWidget`), `_HouseGroupCard:1498` (`StatelessWidget`), `_PreviewDetailPanel:1657` (`StatelessWidget`), `_FieldDiffRow:1938` (`StatelessWidget`).
- `class` — `_AmbiguousHouseControls:2116` (`StatelessWidget`), `_MissingHouseControls:2275` (`StatelessWidget`), `_ConflictComparisonBox:2382` (`StatelessWidget`), `_StickySummaryBar:2589` (`StatelessWidget`).
- `function` — `_previewStatusStyle:1175`, `_hasManualOverrideForItem:1273`.
- **I** 5 → [J212](01_catalog_d.md#j212) · **I** 6 → [J558](01_catalog_k.md#j558) · **I** 7 → [J640](01_catalog_d.md#j640) · **I** 8 → [J753](01_catalog_k.md#j753) · **I** 9 → [J775](01_catalog_b.md#j775) · **I** 10 → [J813](01_catalog_k.md#j813) · **I** 11 → [J570](01_catalog_h.md#j570)
- Вне lib · `dart:async`, `flutter`.

<a id="j810"></a>
### J810 · [`lib/widgets/registry_name_field.dart`](../../lib/widgets/registry_name_field.dart)

библиотека · 64 строк · 1 объявл. · из main NW

- `class` — `RegistryNameField:8` (`StatelessWidget`).
- **I** 5 → [J587](01_catalog_d.md#j587)
- Вне lib · `flutter`, `path`.

<a id="d03"></a>
## D03 · Сравнение и сопоставление адресов

Файлов 10, самостоятельных библиотек 10, частей 0. [Связи области](01_matrix.md#d03).

<a id="j194"></a>
### J194 · [`lib/models/address_matcher_models.dart`](../../lib/models/address_matcher_models.dart)

библиотека · 1 336 строк · 29 объявл. · из main NW

- `class` — `MatcherSheetInfo:3`, `InspectedFileInfo:38`, `ServerDbBoilerHouse:78`, `ServerDbSummary:91`, `MatcherTemplatesSummary:119`, `ServerDbPreview:146`, `MatcherSideState:172`, `ScoreHistogramBucket:400`, `MatcherStats:422`, `MatcherSessionInfo:489`, `MatcherCandidate:598`, `MatcherPulseResult:640`.
- `class` — `MatcherRowItem:713`, `MatcherStreetGroup:836`, `MatcherItemsPage:872`, `MatcherReferenceItem:903`, `MatcherUnmatchedReferenceItem:922`, `MatcherUnmatchedReferencePage:945`, `EnrichmentEstimate:973`, `LearnedStreetRule:1037`, `CustomAbbreviation:1059`, `MatcherRulesData:1081`, `ExportColumnMeta:1116`, `ExportPreviewRow:1151`.
- `class` — `ExportSchemaData:1182`, `ExportConfigPayload:1303`.
- `typedef` — `PulseSuggestion:711`.
- `var` — `maxPulseSelectedRows:971`.
- `enum` — `ExportPreset:1110`.

<a id="j292"></a>
### J292 · [`lib/screens/address_compare_screen.dart`](../../lib/screens/address_compare_screen.dart)

библиотека · 6 379 строк · 2 объявл. · из main NW

- `class` — `AddressCompareScreen:47` (`ConsumerStatefulWidget`), `_AddressCompareScreenState:80` (`ConsumerState`).
- **I** 13 → [J170](01_catalog_h.md#j170) · **I** 15 → [J194](01_catalog_d.md#j194) · **I** 16 → [J227](01_catalog_a.md#j227) · **I** 17 → [J248](01_catalog_k.md#j248) · **I** 18 → [J428](01_catalog_d.md#j428) · **I** 19 → [J447](01_catalog_k.md#j447) · **I** 20 → [J506](01_catalog_a.md#j506) · **I** 21 → [J519](01_catalog_k.md#j519) · **I** 22 → [J521](01_catalog_k.md#j521) · **I** 23 → [J536](01_catalog_a.md#j536)
- **I** 24 → [J543](01_catalog_a.md#j543) · **I** 25 → [J558](01_catalog_k.md#j558) · **I** 26 → [J567](01_catalog_k.md#j567) · **I** 27 → [J610](01_catalog_k.md#j610) · **I** 28 → [J674](01_catalog_k.md#j674) · **I** 29 → [J636](01_catalog_d.md#j636) · **I** 30 → [J637](01_catalog_d.md#j637) · **I** 31 → [J638](01_catalog_d.md#j638) · **I** 32 → [J639](01_catalog_d.md#j639) · **I** 33 → [J640](01_catalog_d.md#j640)
- **I** 34 → [J641](01_catalog_h.md#j641) · **I** 35 → [J642](01_catalog_p.md#j642) · **I** 36 → [J753](01_catalog_k.md#j753) · **I** 37 → [J813](01_catalog_k.md#j813) · **I** 38 → [J343](01_catalog_d.md#j343)
- Вне lib · `dart:async`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `path`, `universal_io`.

<a id="j343"></a>
### J343 · [`lib/screens/local_address_compare_screen.dart`](../../lib/screens/local_address_compare_screen.dart)

библиотека · 349 строк · 2 объявл. · из main NW

- `class` — `LocalAddressCompareScreen:12` (`ConsumerStatefulWidget`), `_LocalAddressCompareScreenState:27` (`ConsumerState`).
- **I** 6 → [J004](01_catalog_k.md#j004) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J447](01_catalog_k.md#j447) · **I** 9 → [J476](01_catalog_d.md#j476) · **I** 10 → [J506](01_catalog_a.md#j506)
- Вне lib · `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j428"></a>
### J428 · [`lib/services/address_matcher_service.dart`](../../lib/services/address_matcher_service.dart)

библиотека · 656 строк · 3 объявл. · из main NW

- `var` — `addressMatcherServiceProvider:15`.
- `class` — `PulseScopeNotConfirmed:20`, `AddressMatcherService:25`.
- **I** 9 → [J194](01_catalog_d.md#j194) · **I** 10 → [J615](01_catalog_k.md#j615) · **I** 11 → [J437](01_catalog_k.md#j437) · **I** 12 → [J493](01_catalog_k.md#j493) · **I** 13 → [J530](01_catalog_k.md#j530)
- Вне lib · `dart:typed_data`, `dio`, `flutter_riverpod`, `path`, `path_provider`, `universal_io`.

<a id="j476"></a>
### J476 · [`lib/services/local_address_compare.dart`](../../lib/services/local_address_compare.dart)

библиотека · 633 строк · 45 объявл. · из main NW

- `class` — `AddressTable:8`.
- `var` — `maxAddressFileBytes:133`, `_unitMarker:366`, `_fieldPrefix:368`, `_reverseUnit:374`, `_bareUnit:377`, `_quotes:382`, `_finalDot:383`, `_unit:384`, `_localityMarker:392`, `_locality:394`, `_afterInitial:399`, `_knownCity:400`.
- `var` — `_region:405`, `_street:408`, `_quarter:409`, `_nameSpace:410`, `_streetKind:411`, `_house:414`, `_missingHouse:421`, `_spaces:424`, `_separators:425`, `_letters:426`, `_zeroes:427`, `_decimal:428`.
- `var` — `_dash:429`, `_lookalikes:430`, `_cyrillic:431`.
- `function` — `readAddressTable:135`, `_decodeCsv:149`, `_csv:169`, `_attr:218`, `_xlsx:221`, `_letter:433`, `_number:439`, `_prepare:442`, `_unitValue:454`, `_withUnit:467`, `_key:491`, `compareLocalAddresses:560`.
- `function` — `exportLocalMatches:620`.
- `enum` — `AddressMatch:346`.
- `typedef` — `LocalMatch:356`, `_Key:489`.
- `extension` — `LocalMatchLabel:358`.
- Вне lib · `archive`, `dart:convert`, `dart:typed_data`, `xml`.

<a id="j636"></a>
### J636 · [`lib/widgets/address_matcher_export_widgets.dart`](../../lib/widgets/address_matcher_export_widgets.dart)

библиотека · 1 239 строк · 5 объявл. · из main NW

- `enum` — `ExportColumnGroup:8`.
- `class` — `ResolvedExportColumn:10`, `ExportColumnsConfigurator:101` (`StatefulWidget`), `_ExportColumnsConfiguratorState:157` (`State`).
- `function` — `resolveExportPreviewColumns:25`.
- **I** 3 → [J194](01_catalog_d.md#j194) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j637"></a>
### J637 · [`lib/widgets/address_matcher_pulse.dart`](../../lib/widgets/address_matcher_pulse.dart)

библиотека · 1 245 строк · 9 объявл. · из main NW

- `typedef` — `PulseAddressLaunch:8`.
- `enum` — `_PulseScope:15`.
- `class` — `PulseAddressDialog:25` (`StatefulWidget`), `_PulseAddressDialogState:49` (`State`), `PulseAddressAdvice:791` (`StatelessWidget`), `_PulseComments:883` (`StatelessWidget`), `_ConfirmPulseAddressDialog:945` (`StatefulWidget`), `_ConfirmPulseAddressDialogState:959` (`State`).
- `function` — `confirmPulseAddress:930`.
- **I** 5 → [J194](01_catalog_d.md#j194) · **I** 6 → [J558](01_catalog_k.md#j558)
- Вне lib · `dart:async`, `flutter`.

<a id="j638"></a>
### J638 · [`lib/widgets/address_matcher_review_widgets.dart`](../../lib/widgets/address_matcher_review_widgets.dart)

библиотека · 930 строк · 4 объявл. · из main NW

- `class` — `ResultsRowTile:12` (`StatelessWidget`), `ModerationCardView:336` (`StatefulWidget`), `_ModerationCardViewState:374` (`State`), `StreetGroupCard:741` (`StatelessWidget`).
- **I** 4 → [J194](01_catalog_d.md#j194) · **I** 5 → [J558](01_catalog_k.md#j558) · **I** 6 → [J637](01_catalog_d.md#j637) · **I** 7 → [J641](01_catalog_h.md#j641) · **I** 8 → [J640](01_catalog_d.md#j640) · **I** 9 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j639"></a>
### J639 · [`lib/widgets/address_matcher_setup_widgets.dart`](../../lib/widgets/address_matcher_setup_widgets.dart)

библиотека · 3 284 строк · 4 объявл. · из main NW

- `class` — `SourceSelectorCard:12` (`StatefulWidget`), `_SourceSelectorCardState:56` (`State`), `AlgorithmSettingsSheet:1134` (`StatefulWidget`), `_AlgorithmSettingsSheetState:1233` (`State`).
- **I** 5 → [J194](01_catalog_d.md#j194) · **I** 6 → [J558](01_catalog_k.md#j558) · **I** 7 → [J567](01_catalog_k.md#j567) · **I** 8 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j640"></a>
### J640 · [`lib/widgets/address_matcher_widgets.dart`](../../lib/widgets/address_matcher_widgets.dart)

библиотека · 1 637 строк · 11 объявл. · из main NW

- `class` — `AddressMatcherLabels:13`, `AddressStatusBadge:119` (`StatelessWidget`), `StepHeader:151` (`StatelessWidget`), `_StepPill:235` (`StatelessWidget`), `LlmRelationChip:339` (`StatelessWidget`), `StructuralDiffChips:382` (`StatelessWidget`), `AddressDiffText:463` (`StatelessWidget`), `ScoreHistogramBar:588` (`StatelessWidget`), `QuickEditRowPanel:713` (`StatefulWidget`), `QuickEditRowPanelState:756` (`State`).
- `typedef` — `QuickEditAddressDrawer:703`.
- **I** 4 → [J194](01_catalog_d.md#j194) · **I** 5 → [J558](01_catalog_k.md#j558) · **I** 6 → [J637](01_catalog_d.md#j637) · **I** 7 → [J641](01_catalog_h.md#j641) · **I** 8 → [J753](01_catalog_k.md#j753) · **I** 9 → [J813](01_catalog_k.md#j813)
- Вне lib · `flutter`.

<a id="d04"></a>
## D04 · Общие отчёты, секции и реестры продаж

Файлов 36, самостоятельных библиотек 34, частей 2. [Связи области](01_matrix.md#d04).

<a id="j317"></a>
### J317 · [`lib/screens/custom_report_screen.dart`](../../lib/screens/custom_report_screen.dart)

экспорт · 5 строк · 0 объявл. · из main NW

Нет объявлений верхнего уровня. Файл перенаправляет экспорты.
- **E** 5 → [J374](01_catalog_d.md#j374)

<a id="j374"></a>
### J374 · [`lib/screens/reports/custom_report_screen.dart`](../../lib/screens/reports/custom_report_screen.dart)

библиотека · 1 863 строк · 3 объявл. · из main NW

- `class` — `CustomReportScreen:20` (`ConsumerStatefulWidget`), `_CustomReportScreenState:27` (`ConsumerState`), `_ReportRefresh:1846`.
- **I** 5 → [J437](01_catalog_k.md#j437) · **I** 6 → [J447](01_catalog_k.md#j447) · **I** 7 → [J753](01_catalog_k.md#j753) · **I** 8 → [J558](01_catalog_k.md#j558) · **I** 9 → [J610](01_catalog_k.md#j610) · **I** 10 → [J303](01_catalog_b.md#j303) · **I** 11 → [J401](01_catalog_d.md#j401) · **I** 12 → [J382](01_catalog_d.md#j382) · **I** 13 → [J381](01_catalog_d.md#j381) · **I** 14 → [J393](01_catalog_d.md#j393)
- Вне lib · `dart:typed_data`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j375"></a>
### J375 · [`lib/screens/reports/payments_register_screen.dart`](../../lib/screens/reports/payments_register_screen.dart)

библиотека · 1 971 строк · 4 объявл. · из main NW

- `class` — `PaymentsRegisterScreen:32` (`ConsumerStatefulWidget`), `_PaymentsRegisterScreenState:67` (`ConsumerState`).
- `enum` — `_TimeFilterMode:63`, `_DateBasis:65`.
- **I** 11 → [J437](01_catalog_k.md#j437) · **I** 12 → [J447](01_catalog_k.md#j447) · **I** 13 → [J543](01_catalog_a.md#j543) · **I** 14 → [J506](01_catalog_a.md#j506) · **I** 15 → [J227](01_catalog_a.md#j227) · **I** 16 → [J558](01_catalog_k.md#j558) · **I** 17 → [J610](01_catalog_k.md#j610) · **I** 18 → [J753](01_catalog_k.md#j753) · **I** 19 → [J303](01_catalog_b.md#j303) · **I** 20 → [J379](01_catalog_d.md#j379)
- **I** 21 → [J380](01_catalog_d.md#j380) · **I** 22 → [J382](01_catalog_d.md#j382) · **I** 23 → [J400](01_catalog_d.md#j400)
- Вне lib · `dart:async`, `dart:typed_data`, `dio`, `flutter`, `flutter_riverpod`, `pdf`.

<a id="j376"></a>
### J376 · [`lib/screens/reports/report_export.dart`](../../lib/screens/reports/report_export.dart)

библиотека · 1 410 строк · 1 объявл. · из main NW

- `class` — `ReportExporter:11`.
- **I** 8 → [J400](01_catalog_d.md#j400)
- Вне lib · `dart:convert`, `dart:typed_data`, `flutter`, `path_provider`, `pdf`, `universal_io`.

<a id="j377"></a>
### J377 · [`lib/screens/reports/report_fetchers.dart`](../../lib/screens/reports/report_fetchers.dart)

библиотека · 542 строк · 2 объявл. · из main NW

- `mixin` — `ReportFetchers:7`.
- `function` — `loadGroupedPayments:521`.
- **I** 2 → [J400](01_catalog_d.md#j400) · **I** 3 → [J379](01_catalog_d.md#j379)
- Вне lib · `dio`.

<a id="j378"></a>
### J378 · [`lib/screens/reports/report_models.dart`](../../lib/screens/reports/report_models.dart)

библиотека · 202 строк · 6 объявл. · из main NW

- `class` — `SectionDef:4`.
- `var` — `sectionDefinitions:15`, `sectionGroups:149`, `reportPresets:159`, `derivedSections:180`.
- `function` — `defaultSections:183`.
- Вне lib · `flutter`.

<a id="j379"></a>
### J379 · [`lib/screens/reports/report_pages.dart`](../../lib/screens/reports/report_pages.dart)

библиотека · 97 строк · 3 объявл. · из main NW

- `typedef` — `ReportRow:6`.
- `class` — `ReportPages:9`.
- `function` — `reportDateSuffix:92`.
- Вне lib · `dart:math`, `dio`, `flutter`.

<a id="j380"></a>
### J380 · [`lib/screens/reports/report_pdf_tables.dart`](../../lib/screens/reports/report_pdf_tables.dart)

библиотека · 17 строк · 1 объявл. · из main NW

- `function` — `reportPdfTables:7`.
- Вне lib · `dart:math`, `pdf`.

<a id="j381"></a>
### J381 · [`lib/screens/reports/report_presets.dart`](../../lib/screens/reports/report_presets.dart)

библиотека · 259 строк · 4 объявл. · из main NW

- `var` — `_endpoint:8`, `_savedPresets:9`.
- `class` — `ReportPresetBar:16` (`ConsumerStatefulWidget`), `_ReportPresetBarState:32` (`ConsumerState`).
- **I** 4 → [J437](01_catalog_k.md#j437) · **I** 5 → [J506](01_catalog_a.md#j506) · **I** 6 → [J610](01_catalog_k.md#j610)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j382"></a>
### J382 · [`lib/screens/reports/report_scope.dart`](../../lib/screens/reports/report_scope.dart)

библиотека · 414 строк · 5 объявл. · из main NW

- `var` — `_balanceLabels:13`.
- `class` — `ReportScope:21`, `ReportScopePicker:76` (`ConsumerWidget`), `_ObjectSheet:215` (`StatefulWidget`), `_ObjectSheetState:231` (`State`).
- **I** 5 → [J437](01_catalog_k.md#j437) · **I** 6 → [J543](01_catalog_a.md#j543) · **I** 7 → [J566](01_catalog_h.md#j566) · **I** 8 → [J558](01_catalog_k.md#j558) · **I** 9 → [J753](01_catalog_k.md#j753) · **I** 10 → [J570](01_catalog_h.md#j570) · **I** 11 → [J679](01_catalog_b.md#j679)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j383"></a>
### J383 · [`lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart`](../../lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart)

библиотека · 1 710 строк · 3 объявл. · из main NW

- `function` — `showAgingBucketPaymentsSheet:14`.
- `class` — `AgingBucketPaymentsSheet:61` (`ConsumerStatefulWidget`), `_AgingBucketPaymentsSheetState:104` (`ConsumerState`).
- **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J610](01_catalog_k.md#j610) · **I** 6 → [J753](01_catalog_k.md#j753) · **I** 7 → [J400](01_catalog_d.md#j400) · **I** 8 → [J377](01_catalog_d.md#j377) · **I** 9 → [J570](01_catalog_h.md#j570)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j384"></a>
### J384 · [`lib/screens/reports/report_sections/best_payers_section.dart`](../../lib/screens/reports/report_sections/best_payers_section.dart)

библиотека · 115 строк · 1 объявл. · из main NW

- `class` — `BestPayersSection:8` (`StatelessWidget`).
- **I** 2 → [J753](01_catalog_k.md#j753) · **I** 3 → [J558](01_catalog_k.md#j558) · **I** 4 → [J400](01_catalog_d.md#j400) · **I** 5 → [J394](01_catalog_d.md#j394)
- Вне lib · `flutter`.

<a id="j385"></a>
### J385 · [`lib/screens/reports/report_sections/cashier_sections.dart`](../../lib/screens/reports/report_sections/cashier_sections.dart)

библиотека · 984 строк · 13 объявл. · из main NW

- `function` — `_money:12`, `_sourceLabel:14`, `_sourceSwitcherRow:20`, `_date:45`.
- `class` — `_Metric:54` (`StatelessWidget`), `CashierShiftSection:92` (`StatelessWidget`), `PaymentsRegisterSection:242` (`StatelessWidget`), `CashierPerformanceSection:397` (`StatelessWidget`), `PaymentStructureSection:471` (`StatelessWidget`), `CollectionSummarySection:584` (`StatelessWidget`), `DebtDistributionSection:854` (`StatelessWidget`), `_RegisterRows:960` (`StatefulWidget`), `_RegisterRowsState:970` (`State`).
- **I** 2 → [J753](01_catalog_k.md#j753) · **I** 3 → [J558](01_catalog_k.md#j558) · **I** 4 → [J400](01_catalog_d.md#j400) · **I** 5 → [J394](01_catalog_d.md#j394)
- Вне lib · `flutter`.

<a id="j386"></a>
### J386 · [`lib/screens/reports/report_sections/comparison_section.dart`](../../lib/screens/reports/report_sections/comparison_section.dart)

библиотека · 84 строк · 1 объявл. · из main NW

- `class` — `ComparisonSection:7` (`StatelessWidget`).
- **I** 2 → [J558](01_catalog_k.md#j558) · **I** 3 → [J400](01_catalog_d.md#j400) · **I** 4 → [J394](01_catalog_d.md#j394)
- Вне lib · `flutter`.

<a id="j387"></a>
### J387 · [`lib/screens/reports/report_sections/debt_aging_section.dart`](../../lib/screens/reports/report_sections/debt_aging_section.dart)

библиотека · 638 строк · 1 объявл. · из main NW

- `class` — `DebtAgingSection:10` (`StatelessWidget`).
- **I** 3 → [J753](01_catalog_k.md#j753) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J597](01_catalog_k.md#j597) · **I** 6 → [J400](01_catalog_d.md#j400) · **I** 7 → [J394](01_catalog_d.md#j394)
- Вне lib · `dart:math`, `flutter`.

<a id="j388"></a>
### J388 · [`lib/screens/reports/report_sections/dynamics_section.dart`](../../lib/screens/reports/report_sections/dynamics_section.dart)

библиотека · 276 строк · 1 объявл. · из main NW

- `class` — `DynamicsSection:10` (`StatelessWidget`).
- **I** 3 → [J753](01_catalog_k.md#j753) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J400](01_catalog_d.md#j400) · **I** 6 → [J394](01_catalog_d.md#j394)
- Вне lib · `dart:math`, `flutter`.

<a id="j389"></a>
### J389 · [`lib/screens/reports/report_sections/executive_summary_section.dart`](../../lib/screens/reports/report_sections/executive_summary_section.dart)

библиотека · 398 строк · 3 объявл. · из main NW

- `class` — `ExecutiveInsightsCard:12` (`StatelessWidget`), `_InsightItem:256`.
- `function` — `showFinanceGlossarySheet:264`.
- **I** 2 → [J753](01_catalog_k.md#j753) · **I** 3 → [J558](01_catalog_k.md#j558) · **I** 4 → [J400](01_catalog_d.md#j400)
- Вне lib · `flutter`.

<a id="j390"></a>
### J390 · [`lib/screens/reports/report_sections/overpayments_section.dart`](../../lib/screens/reports/report_sections/overpayments_section.dart)

библиотека · 97 строк · 1 объявл. · из main NW

- `class` — `OverpaymentsSection:7` (`StatelessWidget`).
- **I** 2 → [J753](01_catalog_k.md#j753) · **I** 3 → [J400](01_catalog_d.md#j400) · **I** 4 → [J394](01_catalog_d.md#j394)
- Вне lib · `flutter`.

<a id="j391"></a>
### J391 · [`lib/screens/reports/report_sections/payments_section.dart`](../../lib/screens/reports/report_sections/payments_section.dart)

библиотека · 137 строк · 1 объявл. · из main NW

- `class` — `PaymentsSection:8` (`StatelessWidget`).
- **I** 2 → [J753](01_catalog_k.md#j753) · **I** 3 → [J558](01_catalog_k.md#j558) · **I** 4 → [J400](01_catalog_d.md#j400) · **I** 5 → [J394](01_catalog_d.md#j394)
- Вне lib · `flutter`.

<a id="j392"></a>
### J392 · [`lib/screens/reports/report_sections/recalc_section.dart`](../../lib/screens/reports/report_sections/recalc_section.dart)

библиотека · 123 строк · 1 объявл. · из main NW

- `class` — `RecalcSection:8` (`StatelessWidget`).
- **I** 2 → [J753](01_catalog_k.md#j753) · **I** 3 → [J558](01_catalog_k.md#j558) · **I** 4 → [J400](01_catalog_d.md#j400) · **I** 5 → [J394](01_catalog_d.md#j394)
- Вне lib · `flutter`.

<a id="j393"></a>
### J393 · [`lib/screens/reports/report_sections/report_sections.dart`](../../lib/screens/reports/report_sections/report_sections.dart)

экспорт · 19 строк · 0 объявл. · из main NW

Нет объявлений верхнего уровня. Файл перенаправляет экспорты.
- **E** 4 → [J394](01_catalog_d.md#j394) · **E** 5 → [J396](01_catalog_d.md#j396) · **E** 6 → [J398](01_catalog_d.md#j398) · **E** 7 → [J397](01_catalog_d.md#j397) · **E** 8 → [J391](01_catalog_d.md#j391) · **E** 9 → [J388](01_catalog_d.md#j388) · **E** 10 → [J395](01_catalog_d.md#j395) · **E** 11 → [J390](01_catalog_d.md#j390) · **E** 12 → [J384](01_catalog_d.md#j384) · **E** 13 → [J399](01_catalog_d.md#j399)
- **E** 14 → [J392](01_catalog_d.md#j392) · **E** 15 → [J387](01_catalog_d.md#j387) · **E** 16 → [J383](01_catalog_d.md#j383) · **E** 17 → [J386](01_catalog_d.md#j386) · **E** 18 → [J385](01_catalog_d.md#j385) · **E** 19 → [J389](01_catalog_d.md#j389)

<a id="j394"></a>
### J394 · [`lib/screens/reports/report_sections/section_card.dart`](../../lib/screens/reports/report_sections/section_card.dart)

библиотека · 404 строк · 4 объявл. · из main NW

- `class` — `ReportSectionCard:7` (`StatelessWidget`), `ChannelsReconciliationBlock:98` (`StatelessWidget`), `BalanceAdjustmentBlock:228` (`StatefulWidget`), `_BalanceAdjustmentBlockState:246` (`State`).
- **I** 2 → [J558](01_catalog_k.md#j558) · **I** 3 → [J753](01_catalog_k.md#j753) · **I** 4 → [J400](01_catalog_d.md#j400)
- Вне lib · `flutter`.

<a id="j395"></a>
### J395 · [`lib/screens/reports/report_sections/services_section.dart`](../../lib/screens/reports/report_sections/services_section.dart)

библиотека · 132 строк · 1 объявл. · из main NW

- `class` — `ServicesSection:9` (`StatelessWidget`).
- **I** 3 → [J753](01_catalog_k.md#j753) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J400](01_catalog_d.md#j400) · **I** 6 → [J394](01_catalog_d.md#j394)
- Вне lib · `dart:math`, `flutter`.

<a id="j396"></a>
### J396 · [`lib/screens/reports/report_sections/summary_section.dart`](../../lib/screens/reports/report_sections/summary_section.dart)

библиотека · 427 строк · 1 объявл. · из main NW

- `class` — `SummarySection:8` (`StatelessWidget`).
- **I** 2 → [J753](01_catalog_k.md#j753) · **I** 3 → [J558](01_catalog_k.md#j558) · **I** 4 → [J400](01_catalog_d.md#j400) · **I** 5 → [J394](01_catalog_d.md#j394)
- Вне lib · `flutter`.

<a id="j397"></a>
### J397 · [`lib/screens/reports/report_sections/top_debtors_section.dart`](../../lib/screens/reports/report_sections/top_debtors_section.dart)

библиотека · 147 строк · 1 объявл. · из main NW

- `class` — `TopDebtorsSection:8` (`StatelessWidget`).
- **I** 2 → [J753](01_catalog_k.md#j753) · **I** 3 → [J558](01_catalog_k.md#j558) · **I** 4 → [J400](01_catalog_d.md#j400) · **I** 5 → [J394](01_catalog_d.md#j394)
- Вне lib · `flutter`.

<a id="j398"></a>
### J398 · [`lib/screens/reports/report_sections/top_houses_section.dart`](../../lib/screens/reports/report_sections/top_houses_section.dart)

библиотека · 139 строк · 1 объявл. · из main NW

- `class` — `TopHousesSection:9` (`StatelessWidget`).
- **I** 3 → [J753](01_catalog_k.md#j753) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J400](01_catalog_d.md#j400) · **I** 6 → [J394](01_catalog_d.md#j394)
- Вне lib · `dart:math`, `flutter`.

<a id="j399"></a>
### J399 · [`lib/screens/reports/report_sections/trend_section.dart`](../../lib/screens/reports/report_sections/trend_section.dart)

библиотека · 88 строк · 1 объявл. · из main NW

- `class` — `TrendSection:8` (`StatelessWidget`).
- **I** 2 → [J753](01_catalog_k.md#j753) · **I** 3 → [J558](01_catalog_k.md#j558) · **I** 4 → [J400](01_catalog_d.md#j400) · **I** 5 → [J394](01_catalog_d.md#j394)
- Вне lib · `flutter`.

<a id="j400"></a>
### J400 · [`lib/screens/reports/report_utils.dart`](../../lib/screens/reports/report_utils.dart)

библиотека · 497 строк · 28 объявл. · из main NW

- `function` — `formatPeriod:7`, `fmtMoney:19`, `fmtMoneyExact:27`, `fmtRub:44`, `extractBillingPeriod:48`, `pickDefaultReportPeriod:59`, `classifyReceiptStatus:78`, `receiptStatusLabel:97`, `_round2:118`, `aggregateTurnoverDocsRange:126`, `filterItems:244`, `reportPaymentDates:257`.
- `function` — `registerDate:273`, `_fmtIsoShortDate:277`, `paymentRegisterWhen:284`, `paymentPeriodLabel:306`, `filterReportRows:314`, `filterReportResults:324`, `amountCents:342`, `summarizePayments:344`, `analyticFileName:365`, `monthlyRates:385`, `monthlyIntervalTotals:399`, `monthlyIntervalLabel:432`.
- `function` — `balanceCheckLabel:439`, `reportHighlights:456`, `debtorPaymentLabel:488`.
- `var` — `_kStandardServiceKeys:108`.
- **I** 4 → [J570](01_catalog_h.md#j570)

<a id="j401"></a>
### J401 · [`lib/screens/reports/reports.dart`](../../lib/screens/reports/reports.dart)

экспорт · 9 строк · 0 объявл. · из main NW

Нет объявлений верхнего уровня. Файл перенаправляет экспорты.
- **E** 4 → [J378](01_catalog_d.md#j378) · **E** 5 → [J400](01_catalog_d.md#j400) · **E** 6 → [J377](01_catalog_d.md#j377) · **E** 7 → [J376](01_catalog_d.md#j376) · **E** 8 → [J374](01_catalog_d.md#j374) · **E** 9 → [J375](01_catalog_d.md#j375)

<a id="j402"></a>
### J402 · [`lib/screens/reports/sales_registry_screen.dart`](../../lib/screens/reports/sales_registry_screen.dart)

библиотека · 894 строк · 3 объявл. · из main NW

- `class` — `SalesRegistryScreen:23` (`ConsumerStatefulWidget`), `_SalesRegistryScreenState:44` (`ConsumerState`), `_SalesTile:753` (`StatelessWidget`).
- **I** 10 → [J006](01_catalog_k.md#j006) · **I** 11 → [J227](01_catalog_a.md#j227) · **I** 12 → [J248](01_catalog_k.md#j248) · **I** 13 → [J506](01_catalog_a.md#j506) · **I** 14 → [J511](01_catalog_p.md#j511) · **I** 15 → [J531](01_catalog_d.md#j531) · **I** 16 → [J543](01_catalog_a.md#j543) · **I** 17 → [J558](01_catalog_k.md#j558) · **I** 18 → [J566](01_catalog_h.md#j566) · **I** 19 → [J615](01_catalog_k.md#j615)
- **I** 20 → [J622](01_catalog_k.md#j622) · **I** 21 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:async`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `intl`.

<a id="j403"></a>
### J403 · [`lib/screens/reports_screen.dart`](../../lib/screens/reports_screen.dart)

библиотека · 5 383 строк · 5 объявл. · из main NW

- `class` — `ReportsScreen:38` (`ConsumerStatefulWidget`), `_ReportsScreenState:49` (`ConsumerState`), `_HouseDetailView:4897` (`ConsumerStatefulWidget`), `_HouseDetailViewState:4924` (`ConsumerState`), `_ReportItem:5369`.
- **I** 9 → [J196](01_catalog_p.md#j196) · **I** 10 → [J248](01_catalog_k.md#j248) · **I** 11 → [J437](01_catalog_k.md#j437) · **I** 12 → [J447](01_catalog_k.md#j447) · **I** 13 → [J506](01_catalog_a.md#j506) · **I** 14 → [J519](01_catalog_k.md#j519) · **I** 15 → [J643](01_catalog_p.md#j643) · **I** 16 → [J753](01_catalog_k.md#j753) · **I** 17 → [J558](01_catalog_k.md#j558) · **I** 18 → [J572](01_catalog_k.md#j572)
- **I** 19 → [J598](01_catalog_k.md#j598) · **I** 20 → [J597](01_catalog_k.md#j597) · **I** 21 → [J610](01_catalog_k.md#j610) · **I** 22 → [J299](01_catalog_b.md#j299) · **I** 23 → [J293](01_catalog_p.md#j293) · **I** 24 → [J303](01_catalog_b.md#j303) · **I** 25 → [J375](01_catalog_d.md#j375) · **I** 26 → [J402](01_catalog_d.md#j402) · **I** 27 → [J383](01_catalog_d.md#j383) · **I** 28 → [J387](01_catalog_d.md#j387)
- **I** 29 → [J389](01_catalog_d.md#j389) · **I** 30 → [J379](01_catalog_d.md#j379) · **I** 31 → [J380](01_catalog_d.md#j380) · **I** 32 → [J382](01_catalog_d.md#j382) · **I** 33 → [J400](01_catalog_d.md#j400)
- Вне lib · `dart:async`, `dart:typed_data`, `dio`, `flutter`, `flutter_riverpod`, `pdf`.

<a id="j477"></a>
### J477 · [`lib/services/local_benefit_summary.dart`](../../lib/services/local_benefit_summary.dart)

часть · [J481](01_catalog_d.md#j481) · 179 строк · 1 объявл. · из main NW

- `function` — `_benefitSummary:3`.
- `part of` на строке 1 → [J481](01_catalog_d.md#j481).

<a id="j479"></a>
### J479 · [`lib/services/local_report_exports.dart`](../../lib/services/local_report_exports.dart)

библиотека · 474 строк · 8 объявл. · из main NW

- `typedef` — `_Row:17`, `_Query:18`.
- `function` — `localReportExport:23`, `_archive:126`, `_day:156`, `_register:164`, `_incidentPdf:301`, `_documentPdf:383`.
- **I** 10 → [J205](01_catalog_b.md#j205) · **I** 11 → [J481](01_catalog_d.md#j481) · **I** 12 → [J493](01_catalog_k.md#j493) · **I** 13 → [J500](01_catalog_k.md#j500) · **I** 14 → [J523](01_catalog_b.md#j523) · **I** 15 → [J495](01_catalog_k.md#j495)
- Вне lib · `archive`, `dart:convert`, `dart:typed_data`, `flutter`, `pdf`.

<a id="j480"></a>
### J480 · [`lib/services/local_report_queries.dart`](../../lib/services/local_report_queries.dart)

часть · [J481](01_catalog_d.md#j481) · 140 строк · 3 объявл. · из main NW

- `function` — `_archiveIndex:5`, `_reportDocuments:52`, `_archiveRow:118`.
- `part of` на строке 1 → [J481](01_catalog_d.md#j481).

<a id="j481"></a>
### J481 · [`lib/services/local_reports_engine.dart`](../../lib/services/local_reports_engine.dart)

библиотека · 1 025 строк · 14 объявл. · из main NW

- `typedef` — `_Row:12`, `_Query:13`.
- `function` — `_int:15`, `_cents:16`, `_sum:17`, `_pct:19`, `_date:21`, `_month:25`, `_monthIndex:30`, `_range:35`, `_backfill:38`, `_page:39`, `_group:43`.
- `class` — `LocalReportsEngine:53`.
- **I** 4 → [J618](01_catalog_b.md#j618) · **I** 5 → [J495](01_catalog_k.md#j495) · **I** 6 → [J478](01_catalog_i.md#j478) · **I** 7 → [J570](01_catalog_h.md#j570) · **P** 9 → [J477](01_catalog_d.md#j477) · **P** 10 → [J480](01_catalog_d.md#j480)
- Вне lib · `dart:convert`, `dart:math`, `drift`.

<a id="j531"></a>
### J531 · [`lib/services/sales_registry_service.dart`](../../lib/services/sales_registry_service.dart)

библиотека · 166 строк · 8 объявл. · из main NW

- `var` — `salesRegistryServiceProvider:13`.
- `enum` — `SalesEntity:17`, `SalesScope:19`.
- `class` — `RegistrySource:21`, `SalesFilter:44`, `SalesRow:65`, `SalesRegistryService:86`.
- `typedef` — `SalesPage:84`.
- **I** 7 → [J437](01_catalog_k.md#j437) · **I** 8 → [J493](01_catalog_k.md#j493) · **I** 9 → [J511](01_catalog_p.md#j511) · **I** 10 → [J522](01_catalog_k.md#j522) · **I** 11 → [J530](01_catalog_k.md#j530)
- Вне lib · `dart:typed_data`, `dio`, `flutter`, `flutter_riverpod`.
