# 01 · Поиск, анализ и проверка · P

[К инвентаризации](01_inventory_and_map.md) · [Реестр файлов](01_files.md) · [Матрица](01_matrix.md) · [Прямые импорты](01_boundary_imports.md)

Здесь собраны все файлы соответствующих функциональных областей из разных каталогов. В каждой записи указан полный путь. Идентификаторы J постоянны для этого снимка. Номер после имени обозначает строку объявления. Для класса в скобках приведён выбранный базовый тип из разрешённой иерархии Flutter, Riverpod или Drift, если он найден.

Связи указаны по строкам директив. I — import, E — export, P — part, знак + указывает на условную альтернативу. Обратная принадлежность part of указана у части. Внешние библиотеки сгруппированы по пакету. Служебные методы и поля классов в перечень верхнеуровневых объявлений не входят.

[P01 Поиск, команды и голосовой помощник Pulse](#p01) · [P02 Очередь проверки и пакетная обработка Pulse](#p02) · [P03 ИИ-аналитика и отчёты](#p03)

<a id="p01"></a>
## P01 · Поиск, команды и голосовой помощник Pulse

Файлов 26, самостоятельных библиотек 23, частей 3. [Связи области](01_matrix.md#p01).

<a id="j228"></a>
### J228 · [`lib/models/pulse_query_result.dart`](../../lib/models/pulse_query_result.dart)

библиотека · 170 строк · 8 объявл. · из main NW

- `enum` — `PulseQueryView:4`, `PulseQueryKind:17`, `QueryMode:19`.
- `class` — `QueryColumn:34`, `QueryClarification:53`, `PulseQueryResult:82`.
- `function` — `_questions:68`, `_matrix:77`.
- Вне lib · `intl`.

<a id="j230"></a>
### J230 · [`lib/models/pulse_search.dart`](../../lib/models/pulse_search.dart)

библиотека · 217 строк · 7 объявл. · из main NW

- `typedef` — `SearchRef:6`, `SearchSource:7`.
- `class` — `PulseSearchCatalog:9`, `PulseSearchItem:76`, `PulseSearchGroup:120`, `PulseSearchResult:136`.
- `enum` — `SearchPanel:182`.
- **I** 1 → [J196](01_catalog_p.md#j196) · **I** 2 → [J227](01_catalog_a.md#j227) · **I** 3 → [J228](01_catalog_p.md#j228) · **I** 4 → [J231](01_catalog_p.md#j231)

<a id="j231"></a>
### J231 · [`lib/models/pulse_suggestion.dart`](../../lib/models/pulse_suggestion.dart)

библиотека · 150 строк · 2 объявл. · из main NW

- `class` — `PulseSuggestion:3`, `SuggestionParameter:100`.

<a id="j316"></a>
### J316 · [`lib/screens/command_palette.dart`](../../lib/screens/command_palette.dart)

библиотека · 629 строк · 6 объявл. · из main NW

- `typedef` — `_Open:34`.
- `function` — `canUseMapFromPalette:38`, `showOperatorPalette:56`.
- `class` — `_Result:107`, `_Palette:120` (`ConsumerStatefulWidget`), `_PaletteState:143` (`ConsumerState`).
- **I** 8 → [J006](01_catalog_k.md#j006) · **I** 9 → [J018](01_catalog_f.md#j018) · **I** 10 → [J020](01_catalog_f.md#j020) · **I** 11 → [J203](01_catalog_h.md#j203) · **I** 12 → [J219](01_catalog_h.md#j219) · **I** 13 → [J227](01_catalog_a.md#j227) · **I** 14 → [J259](01_catalog_h.md#j259) · **I** 15 → [J437](01_catalog_k.md#j437) · **I** 16 → [J506](01_catalog_a.md#j506) · **I** 17 → [J543](01_catalog_a.md#j543)
- **I** 18 → [J570](01_catalog_h.md#j570) · **I** 19 → [J589](01_catalog_i.md#j589) · **I** 20 → [J779](01_catalog_k.md#j779) · **I** 21 → [J280](01_catalog_b.md#j280) · **I** 22 → [J281](01_catalog_b.md#j281) · **I** 23 → [J284](01_catalog_a.md#j284) · **I** 24 → [J288](01_catalog_a.md#j288) · **I** 25 → [J337](01_catalog_i.md#j337) · **I** 26 → [J339](01_catalog_i.md#j339) · **I** 27 → [J340](01_catalog_i.md#j340)
- **I** 28 → [J351](01_catalog_b.md#j351) · **I** 29 → [J360](01_catalog_b.md#j360) · **I** 30 → [J363](01_catalog_a.md#j363) · **I** 31 → [J411](01_catalog_a.md#j411) · **I** 32 → [J414](01_catalog_a.md#j414)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j508"></a>
### J508 · [`lib/services/pulse_intent.dart`](../../lib/services/pulse_intent.dart)

библиотека · 294 строк · 33 объявл. · из main NW

- `var` — `_words:8`, `_maintenanceAbbreviation:9`, `_weights:12`, `_support:13`, `_row:14`, `_sentences:15`, `_parts:16`, `_plannedWorks:20`, `_forecast:24`, `_newTask:29`, `_consumption:33`, `_usageTotal:37`.
- `var` — `_heat:40`, `_resources:41`, `_appeals:42`, `_debt:43`, `_recovery:46`, `_promiseContext:47`, `_promise:50`, `_noDeadlinePromise:53`, `_byAccount:57`, `_collection:58`, `_summary:62`, `_details:72`.
- `var` — `_recordList:81`, `_person:82`.
- `function` — `predictPulseDirectorTopics:88`, `predictPulseFormat:118`, `isPulsePaymentPromise:134`, `isPulseHouseCoordinates:144`, `predictPulseTopics:170`, `predictPulseIntent:221`, `_classify:236`.
- **I** 4 → [J196](01_catalog_p.md#j196) · **P** 6 → [J509](01_catalog_p.md#j509)
- Вне lib · `dart:convert`, `dart:math`.

<a id="j509"></a>
### J509 · [`lib/services/pulse_intent_weights.dart`](../../lib/services/pulse_intent_weights.dart)

часть · [J508](01_catalog_p.md#j508) · 340 строк · 9 объявл. · из main NW

- `var` — `_prefix:4`, `_longPrefixes:5`, `_shortStems:12`, `_width:22`, `_scale:23`, `_kinds:24`, `_vocabulary:41`, `_topicMasks:237`, `_packed:246`.
- `part of` на строке 2 → [J508](01_catalog_p.md#j508).

<a id="j510"></a>
### J510 · [`lib/services/pulse_microphone.dart`](../../lib/services/pulse_microphone.dart)

библиотека · 124 строк · 2 объявл. · из main NW

- `var` — `pulseRecorderFactory:9`.
- `class` — `PulseMicrophone:14`.
- Вне lib · `dart:async`, `dart:typed_data`, `file_picker`, `flutter_riverpod`, `record`.

<a id="j511"></a>
### J511 · [`lib/services/pulse_query_export.dart`](../../lib/services/pulse_query_export.dart)

библиотека · 136 строк · 3 объявл. · из main NW

- `enum` — `QueryFile:9`.
- `function` — `queryClipboard:22`, `buildQueryPdf:38`.
- **I** 7 → [J196](01_catalog_p.md#j196)
- Вне lib · `dart:typed_data`, `flutter`, `pdf`.

<a id="j514"></a>
### J514 · [`lib/services/pulse_search_service.dart`](../../lib/services/pulse_search_service.dart)

библиотека · 186 строк · 2 объявл. · из main NW

- `class` — `PulseSearchService:12`.
- `function` — `pulseSearchError:160`.
- **I** 5 → [J230](01_catalog_p.md#j230) · **I** 6 → [J219](01_catalog_h.md#j219) · **I** 7 → [J493](01_catalog_k.md#j493) · **I** 8 → [J530](01_catalog_k.md#j530)
- Вне lib · `dart:typed_data`, `dio`.

<a id="j515"></a>
### J515 · [`lib/services/pulse_voice_service.dart`](../../lib/services/pulse_voice_service.dart)

библиотека · 103 строк · 1 объявл. · из main NW

- `class` — `PulseVoiceService:12`.
- **I** 6 → [J196](01_catalog_p.md#j196) · **I** 7 → [J493](01_catalog_k.md#j493) · **I** 8 → [J530](01_catalog_k.md#j530) · **I** 9 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:typed_data`, `dio`, `file_picker`.

<a id="j608"></a>
### J608 · [`lib/utils/pulse_ai.dart`](../../lib/utils/pulse_ai.dart)

библиотека · 34 строк · 4 объявл. · из main NW

- `var` — `pulseAiName:3`, `_searchProvider:5`.
- `function` — `pulseAiStatus:12`, `pulseAiMessage:17`.

<a id="j781"></a>
### J781 · [`lib/widgets/operator_shortcuts.dart`](../../lib/widgets/operator_shortcuts.dart)

библиотека · 76 строк · 2 объявл. · из main NW

- `class` — `OperatorShortcuts:6` (`StatelessWidget`), `SubmitShortcut:51` (`StatelessWidget`).
- Вне lib · `flutter`.

<a id="j793"></a>
### J793 · [`lib/widgets/pulse_assistant_composer.dart`](../../lib/widgets/pulse_assistant_composer.dart)

библиотека · 818 строк · 2 объявл. · из main NW

- `class` — `PulseAssistantComposer:19` (`ConsumerStatefulWidget`), `_PulseAssistantComposerState:69` (`ConsumerState`).
- **I** 6 → [J195](01_catalog_p.md#j195) · **I** 7 → [J196](01_catalog_p.md#j196) · **I** 8 → [J228](01_catalog_p.md#j228) · **I** 9 → [J230](01_catalog_p.md#j230) · **I** 10 → [J460](01_catalog_i.md#j460) · **I** 11 → [J508](01_catalog_p.md#j508) · **I** 12 → [J515](01_catalog_p.md#j515) · **I** 13 → [J807](01_catalog_p.md#j807) · **I** 14 → [J801](01_catalog_p.md#j801) · **I** 15 → [J753](01_catalog_k.md#j753)
- Вне lib · `dio`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j794"></a>
### J794 · [`lib/widgets/pulse_house_coordinates.dart`](../../lib/widgets/pulse_house_coordinates.dart)

библиотека · 313 строк · 4 объявл. · из main NW

- `enum` — `_Action:13`.
- `class` — `PulseHouseCoordinates:17` (`StatefulWidget`), `_PulseHouseCoordinatesState:26` (`State`), `_Progress:240` (`StatelessWidget`).
- **I** 6 → [J195](01_catalog_p.md#j195) · **I** 7 → [J460](01_catalog_i.md#j460) · **I** 8 → [J543](01_catalog_a.md#j543) · **I** 9 → [J544](01_catalog_a.md#j544) · **I** 10 → [J558](01_catalog_k.md#j558) · **I** 11 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:async`, `dio`, `flutter`.

<a id="j795"></a>
### J795 · [`lib/widgets/pulse_query/number_card.dart`](../../lib/widgets/pulse_query/number_card.dart)

библиотека · 45 строк · 1 объявл. · из main NW

- `class` — `QueryNumberCard:5` (`StatelessWidget`).
- **I** 3 → [J228](01_catalog_p.md#j228)
- Вне lib · `flutter`.

<a id="j796"></a>
### J796 · [`lib/widgets/pulse_query/result_actions.dart`](../../lib/widgets/pulse_query/result_actions.dart)

библиотека · 246 строк · 2 объявл. · из main NW

- `class` — `QueryActions:18` (`ConsumerStatefulWidget`), `_QueryActionsState:36` (`ConsumerState`).
- **I** 9 → [J196](01_catalog_p.md#j196) · **I** 10 → [J227](01_catalog_a.md#j227) · **I** 11 → [J460](01_catalog_i.md#j460) · **I** 12 → [J506](01_catalog_a.md#j506) · **I** 13 → [J511](01_catalog_p.md#j511) · **I** 14 → [J806](01_catalog_p.md#j806)
- Вне lib · `dart:ui`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j797"></a>
### J797 · [`lib/widgets/pulse_query/result_chart.dart`](../../lib/widgets/pulse_query/result_chart.dart)

библиотека · 278 строк · 1 объявл. · из main NW

- `class` — `QueryChart:9` (`StatelessWidget`).
- **I** 7 → [J228](01_catalog_p.md#j228)
- Вне lib · `dart:math`, `fl_chart`, `flutter`, `intl`.

<a id="j798"></a>
### J798 · [`lib/widgets/pulse_query/result_table.dart`](../../lib/widgets/pulse_query/result_table.dart)

библиотека · 186 строк · 2 объявл. · из main NW

- `class` — `QueryTable:5` (`StatefulWidget`), `_QueryTableState:21` (`State`).
- **I** 3 → [J228](01_catalog_p.md#j228)
- Вне lib · `flutter`.

<a id="j799"></a>
### J799 · [`lib/widgets/pulse_query/result_view.dart`](../../lib/widgets/pulse_query/result_view.dart)

библиотека · 287 строк · 2 объявл. · из main NW

- `class` — `PulseQueryResultView:10` (`StatefulWidget`), `_PulseQueryResultViewState:50` (`State`).
- **I** 3 → [J196](01_catalog_p.md#j196) · **I** 4 → [J228](01_catalog_p.md#j228) · **I** 5 → [J795](01_catalog_p.md#j795) · **I** 6 → [J796](01_catalog_p.md#j796) · **I** 7 → [J797](01_catalog_p.md#j797) · **I** 8 → [J798](01_catalog_p.md#j798)
- Вне lib · `flutter`.

<a id="j801"></a>
### J801 · [`lib/widgets/pulse_search/notice.dart`](../../lib/widgets/pulse_search/notice.dart)

библиотека · 52 строк · 1 объявл. · из main NW

- `class` — `SearchNotice:5` (`StatelessWidget`).
- **I** 3 → [J230](01_catalog_p.md#j230)
- Вне lib · `flutter`.

<a id="j802"></a>
### J802 · [`lib/widgets/pulse_search/panels.dart`](../../lib/widgets/pulse_search/panels.dart)

часть · [J805](01_catalog_p.md#j805) · 655 строк · 8 объявл. · из main NW

- `class` — `_Panel:3` (`StatefulWidget`), `_PanelState:12` (`State`), `_Metric:448` (`StatefulWidget`), `_MetricState:460` (`State`), `_ScheduleDialog:527` (`StatefulWidget`), `_ScheduleDialogState:534` (`State`).
- `var` — `_weekdays:519`, `_comparisons:520`.
- `part of` на строке 1 → [J805](01_catalog_p.md#j805).

<a id="j803"></a>
### J803 · [`lib/widgets/pulse_search/results.dart`](../../lib/widgets/pulse_search/results.dart)

часть · [J805](01_catalog_p.md#j805) · 629 строк · 9 объявл. · из main NW

- `class` — `_Results:3` (`StatefulWidget`), `_ResultsState:20` (`State`), `_Fields:337` (`StatelessWidget`), `_Record:419` (`ConsumerStatefulWidget`), `_RecordState:428` (`ConsumerState`), `_HouseInfo:524` (`ConsumerStatefulWidget`), `_HouseInfoState:532` (`ConsumerState`), `_SaveDialog:575` (`StatefulWidget`), `_SaveDialogState:584` (`State`).
- `part of` на строке 1 → [J805](01_catalog_p.md#j805).

<a id="j804"></a>
### J804 · [`lib/widgets/pulse_search/suggestions.dart`](../../lib/widgets/pulse_search/suggestions.dart)

библиотека · 261 строк · 4 объявл. · из main NW

- `class` — `PulseSuggestions:7` (`StatefulWidget`), `_PulseSuggestionsState:25` (`State`), `_Editor:128` (`StatefulWidget`), `_EditorState:137` (`State`).
- **I** 4 → [J231](01_catalog_p.md#j231)
- Вне lib · `flutter`.

<a id="j805"></a>
### J805 · [`lib/widgets/pulse_search/workspace.dart`](../../lib/widgets/pulse_search/workspace.dart)

библиотека · 292 строк · 9 объявл. · из main NW

- `class` — `PulseSearchWorkspace:36` (`ConsumerStatefulWidget`), `_WorkspaceState:58` (`ConsumerState`), `_Session:162`, `_Menu:202` (`StatelessWidget`), `_Failure:227` (`StatelessWidget`), `_Body:276` (`StatelessWidget`).
- `function` — `_icon:192`, `_notice:246`, `_confirm:250`.
- **I** 1 → [J168](01_catalog_h.md#j168) · **I** 9 → [J196](01_catalog_p.md#j196) · **I** 10 → [J219](01_catalog_h.md#j219) · **I** 11 → [J227](01_catalog_a.md#j227) · **I** 12 → [J228](01_catalog_p.md#j228) · **I** 13 → [J230](01_catalog_p.md#j230) · **I** 14 → [J280](01_catalog_b.md#j280) · **I** 15 → [J337](01_catalog_i.md#j337) · **I** 16 → [J301](01_catalog_h.md#j301) · **I** 17 → [J351](01_catalog_b.md#j351)
- **I** 18 → [J437](01_catalog_k.md#j437) · **I** 19 → [J506](01_catalog_a.md#j506) · **I** 20 → [J511](01_catalog_p.md#j511) · **I** 21 → [J514](01_catalog_p.md#j514) · **I** 22 → [J543](01_catalog_a.md#j543) · **I** 23 → [J709](01_catalog_h.md#j709) · **I** 24 → [J795](01_catalog_p.md#j795) · **I** 25 → [J797](01_catalog_p.md#j797) · **I** 26 → [J799](01_catalog_p.md#j799) · **I** 27 → [J806](01_catalog_p.md#j806)
- **I** 28 → [J801](01_catalog_p.md#j801) · **I** 29 → [J804](01_catalog_p.md#j804) · **P** 31 → [J803](01_catalog_p.md#j803) · **P** 32 → [J802](01_catalog_p.md#j802)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`, `intl`, `url_launcher`.

<a id="j806"></a>
### J806 · [`lib/widgets/pulse_table_export.dart`](../../lib/widgets/pulse_table_export.dart)

библиотека · 259 строк · 4 объявл. · из main NW

- `function` — `savePulseResult:19`.
- `class` — `PulseTableExport:46`, `_ExportDialog:134` (`StatefulWidget`), `_ExportDialogState:148` (`State`).
- **I** 10 → [J447](01_catalog_k.md#j447) · **I** 11 → [J506](01_catalog_a.md#j506) · **I** 12 → [J511](01_catalog_p.md#j511) · **I** 13 → [J514](01_catalog_p.md#j514) · **I** 14 → [J543](01_catalog_a.md#j543) · **I** 15 → [J622](01_catalog_k.md#j622)
- Вне lib · `dart:convert`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j807"></a>
### J807 · [`lib/widgets/pulse_voice_input.dart`](../../lib/widgets/pulse_voice_input.dart)

библиотека · 273 строк · 2 объявл. · из main NW

- `class` — `PulseVoiceInput:13` (`ConsumerStatefulWidget`), `_PulseVoiceInputState:37` (`ConsumerState`).
- **I** 6 → [J196](01_catalog_p.md#j196) · **I** 7 → [J437](01_catalog_k.md#j437) · **I** 8 → [J510](01_catalog_p.md#j510) · **I** 9 → [J515](01_catalog_p.md#j515) · **I** 10 → [J543](01_catalog_a.md#j543) · **I** 11 → [J724](01_catalog_i.md#j724)
- Вне lib · `dio`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="p02"></a>
## P02 · Очередь проверки и пакетная обработка Pulse

Файлов 5, самостоятельных библиотек 5, частей 0. [Связи области](01_matrix.md#p02).

<a id="j229"></a>
### J229 · [`lib/models/pulse_review.dart`](../../lib/models/pulse_review.dart)

библиотека · 466 строк · 9 объявл. · из main NW

- `enum` — `PulseReviewPriority:1`, `PulseReviewStatus:32`, `HazardResult:73`.
- `class` — `PulseReviewMilestone:54`, `PulseHazard:84`, `PulseOperatorDraft:127`, `PulseReviewTask:154`, `PulseReviewSummary:383`, `PulseReviewQueuePage:430`.

<a id="j364"></a>
### J364 · [`lib/screens/pulse_review_queue_screen.dart`](../../lib/screens/pulse_review_queue_screen.dart)

библиотека · 1 418 строк · 6 объявл. · из main NW

- `class` — `PulseReviewQueueScreen:21` (`ConsumerStatefulWidget`), `_PulseReviewQueueScreenState:38` (`ConsumerState`), `_OperatorDraft:1250` (`StatefulWidget`), `_OperatorDraftState:1266` (`State`), `_SummaryStrip:1344` (`StatelessWidget`), `_Pill:1394` (`StatelessWidget`).
- **I** 8 → [J227](01_catalog_a.md#j227) · **I** 9 → [J229](01_catalog_p.md#j229) · **I** 10 → [J248](01_catalog_k.md#j248) · **I** 11 → [J506](01_catalog_a.md#j506) · **I** 12 → [J512](01_catalog_p.md#j512) · **I** 13 → [J513](01_catalog_p.md#j513) · **I** 14 → [J543](01_catalog_a.md#j543) · **I** 15 → [J558](01_catalog_k.md#j558) · **I** 16 → [J610](01_catalog_k.md#j610) · **I** 17 → [J753](01_catalog_k.md#j753)
- **I** 18 → [J800](01_catalog_p.md#j800)
- Вне lib · `dart:async`, `dart:math`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j512"></a>
### J512 · [`lib/services/pulse_review_batch.dart`](../../lib/services/pulse_review_batch.dart)

библиотека · 142 строк · 3 объявл. · из main NW

- `enum` — `PulseReviewBatchAction:7`.
- `class` — `PulseReviewBatch:11`, `PulseReviewQueueChanged:140`.
- **I** 3 → [J229](01_catalog_p.md#j229) · **I** 4 → [J513](01_catalog_p.md#j513) · **I** 5 → [J543](01_catalog_a.md#j543)
- Вне lib · `dio`.

<a id="j513"></a>
### J513 · [`lib/services/pulse_review_service.dart`](../../lib/services/pulse_review_service.dart)

библиотека · 359 строк · 5 объявл. · из main NW

- `var` — `pulseReviewServiceProvider:10`.
- `class` — `PulseReviewSessionChangedException:16`, `PulseReviewCompleteResult:23`, `PulseReviewReleaseStaleResult:33`, `PulseReviewService:71`.
- **I** 4 → [J229](01_catalog_p.md#j229) · **I** 5 → [J437](01_catalog_k.md#j437) · **I** 6 → [J493](01_catalog_k.md#j493) · **I** 7 → [J530](01_catalog_k.md#j530) · **I** 8 → [J543](01_catalog_a.md#j543)
- Вне lib · `dio`, `flutter_riverpod`.

<a id="j800"></a>
### J800 · [`lib/widgets/pulse_review_batch_dialog.dart`](../../lib/widgets/pulse_review_batch_dialog.dart)

библиотека · 221 строк · 2 объявл. · из main NW

- `class` — `PulseReviewBatchDialog:8` (`StatefulWidget`), `_PulseReviewBatchDialogState:24` (`State`).
- **I** 4 → [J512](01_catalog_p.md#j512) · **I** 5 → [J513](01_catalog_p.md#j513) · **I** 6 → [J597](01_catalog_k.md#j597)
- Вне lib · `dio`, `flutter`.

<a id="p03"></a>
## P03 · ИИ-аналитика и отчёты

Файлов 10, самостоятельных библиотек 10, частей 0. [Связи области](01_matrix.md#p03).

<a id="j195"></a>
### J195 · [`lib/models/ai_analytics.dart`](../../lib/models/ai_analytics.dart)

библиотека · 135 строк · 5 объявл. · из main NW

- `class` — `AiAnalyticsCatalog:6`, `HouseCoordinatesJob:50`, `AnalysisType:105`.
- `enum` — `HouseCoordinateIntent:46`, `HouseCoordinatesStatus:48`.
- **I** 1 → [J608](01_catalog_p.md#j608) · **I** 2 → [J224](01_catalog_a.md#j224) · **I** 3 → [J228](01_catalog_p.md#j228)

<a id="j196"></a>
### J196 · [`lib/models/ai_report.dart`](../../lib/models/ai_report.dart)

библиотека · 342 строк · 5 объявл. · из main NW

- `enum` — `AssistantFormat:7`, `AiReportStyle:224`.
- `class` — `AssistantTask:19`, `AiReportPreview:53`, `AiReportResult:232`.
- **I** 1 → [J608](01_catalog_p.md#j608) · **I** 2 → [J615](01_catalog_k.md#j615) · **I** 3 → [J197](01_catalog_p.md#j197) · **I** 4 → [J228](01_catalog_p.md#j228) · **I** 5 → [J231](01_catalog_p.md#j231)

<a id="j197"></a>
### J197 · [`lib/models/ai_report_labels.dart`](../../lib/models/ai_report_labels.dart)

библиотека · 205 строк · 18 объявл. · из main NW

- `function` — `restoreReportLabels:3`, `_numberedHouses:112`, `_readLabel:186`.
- `var` — `_streetAndNumber:107`, `_quotes:131`, `_plural:132`, `_object:145`, `_separator:150`, `_code:153`, `_initials:157`, `_siteBeforeHouse:158`, `_afterU:163`, `_afterPo:167`, `_company:172`, `_address:175`.
- `var` — `_number:179`, `_boilerPrefix:180`, `_houseNumberPrefix:181`.

<a id="j240"></a>
### J240 · [`lib/providers/ai_analytics_provider.dart`](../../lib/providers/ai_analytics_provider.dart)

библиотека · 59 строк · 4 объявл. · из main NW

- `var` — `aiCatalogProvider:11`, `aiAllOrganizationsProvider:24`, `aiGlobalCatalogProvider:48`.
- `class` — `AiAllOrganizations:29` (`AnyNotifier`).
- **I** 4 → [J006](01_catalog_k.md#j006) · **I** 5 → [J195](01_catalog_p.md#j195) · **I** 6 → [J460](01_catalog_i.md#j460) · **I** 7 → [J506](01_catalog_a.md#j506) · **I** 8 → [J543](01_catalog_a.md#j543) · **I** 9 → [J248](01_catalog_k.md#j248)
- Вне lib · `dio`, `flutter_riverpod`.

<a id="j293"></a>
### J293 · [`lib/screens/ai_analytics_screen.dart`](../../lib/screens/ai_analytics_screen.dart)

библиотека · 1 076 строк · 10 объявл. · из main NW

- `function` — `_canUpdateAllHouses:29`, `canOpenAiAnalytics:35`, `_reports:80`.
- `class` — `_OrganizationChoice:55` (`ConsumerWidget`), `AiAnalyticsScreen:106` (`ConsumerWidget`), `_Selection:618` (`ConsumerStatefulWidget`), `_SelectionState:634` (`ConsumerState`), `_Objects:1013` (`StatefulWidget`), `_ObjectsState:1021` (`State`).
- `var` — `_icons:89`.
- **I** 6 → [J006](01_catalog_k.md#j006) · **I** 7 → [J020](01_catalog_f.md#j020) · **I** 8 → [J075](01_catalog_f.md#j075) · **I** 9 → [J195](01_catalog_p.md#j195) · **I** 10 → [J196](01_catalog_p.md#j196) · **I** 11 → [J227](01_catalog_a.md#j227) · **I** 12 → [J228](01_catalog_p.md#j228) · **I** 13 → [J230](01_catalog_p.md#j230) · **I** 14 → [J240](01_catalog_p.md#j240) · **I** 15 → [J248](01_catalog_k.md#j248)
- **I** 16 → [J460](01_catalog_i.md#j460) · **I** 17 → [J506](01_catalog_a.md#j506) · **I** 18 → [J543](01_catalog_a.md#j543) · **I** 19 → [J558](01_catalog_k.md#j558) · **I** 20 → [J643](01_catalog_p.md#j643) · **I** 21 → [J753](01_catalog_k.md#j753) · **I** 22 → [J777](01_catalog_k.md#j777) · **I** 23 → [J793](01_catalog_p.md#j793) · **I** 24 → [J805](01_catalog_p.md#j805) · **I** 25 → [J794](01_catalog_p.md#j794)
- **I** 26 → [J382](01_catalog_d.md#j382) · **I** 27 → [J570](01_catalog_h.md#j570)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j429"></a>
### J429 · [`lib/services/ai_record_export.dart`](../../lib/services/ai_record_export.dart)

библиотека · 133 строк · 2 объявл. · из main NW

- `class` — `AiRecordExport:15`.
- `enum` — `AiRecordFile:110`.
- **I** 10 → [J196](01_catalog_p.md#j196) · **I** 11 → [J622](01_catalog_k.md#j622)
- Вне lib · `dart:convert`, `dart:typed_data`, `file_picker`, `flutter`, `pdf`.

<a id="j430"></a>
### J430 · [`lib/services/ai_report_export.dart`](../../lib/services/ai_report_export.dart)

библиотека · 172 строк · 9 объявл. · из main NW

- `enum` — `AiReportExport:11`, `_Style:37`.
- `typedef` — `_Paragraph:39`.
- `function` — `_content:41`, `_markdown:93`, `_xml:114`, `_docx:120`.
- `var` — `_punctuation:92`, `_invalid:113`.
- **I** 6 → [J196](01_catalog_p.md#j196) · **I** 7 → [J431](01_catalog_p.md#j431)
- Вне lib · `archive`, `dart:convert`, `dart:typed_data`.

<a id="j431"></a>
### J431 · [`lib/services/ai_report_pdf.dart`](../../lib/services/ai_report_pdf.dart)

библиотека · 197 строк · 3 объявл. · из main NW

- `function` — `aiReportPdfHeader:9`, `aiReportPdfFooter:16`, `buildAiReportPdf:24`.
- **I** 7 → [J196](01_catalog_p.md#j196)
- Вне lib · `dart:typed_data`, `flutter`, `pdf`.

<a id="j642"></a>
### J642 · [`lib/widgets/ai_data_consent_dialog.dart`](../../lib/widgets/ai_data_consent_dialog.dart)

библиотека · 385 строк · 4 объявл. · из main NW

- `function` — `showAiDataConsentDialog:10`.
- `class` — `_AiDataConsentDialog:38` (`StatefulWidget`), `_AiDataConsentDialogState:53` (`State`), `_ConsentInfoItem:327` (`StatelessWidget`).
- **I** 2 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`.

<a id="j643"></a>
### J643 · [`lib/widgets/ai_report_sheet.dart`](../../lib/widgets/ai_report_sheet.dart)

библиотека · 1 561 строк · 5 объявл. · из main NW

- `function` — `showAiReport:31`, `showDirectPulse:73`, `_showDirectSheet:99`.
- `class` — `_AiReportSheet:108` (`ConsumerStatefulWidget`), `_AiReportSheetState:135` (`ConsumerState`).
- **I** 8 → [J006](01_catalog_k.md#j006) · **I** 9 → [J195](01_catalog_p.md#j195) · **I** 10 → [J196](01_catalog_p.md#j196) · **I** 11 → [J227](01_catalog_a.md#j227) · **I** 12 → [J228](01_catalog_p.md#j228) · **I** 13 → [J240](01_catalog_p.md#j240) · **I** 14 → [J248](01_catalog_k.md#j248) · **I** 15 → [J382](01_catalog_d.md#j382) · **I** 16 → [J429](01_catalog_p.md#j429) · **I** 17 → [J430](01_catalog_p.md#j430)
- **I** 18 → [J437](01_catalog_k.md#j437) · **I** 19 → [J447](01_catalog_k.md#j447) · **I** 20 → [J460](01_catalog_i.md#j460) · **I** 21 → [J506](01_catalog_a.md#j506) · **I** 22 → [J511](01_catalog_p.md#j511) · **I** 23 → [J514](01_catalog_p.md#j514) · **I** 24 → [J543](01_catalog_a.md#j543) · **I** 25 → [J558](01_catalog_k.md#j558) · **I** 26 → [J695](01_catalog_a.md#j695) · **I** 27 → [J799](01_catalog_p.md#j799)
- **I** 28 → [J804](01_catalog_p.md#j804) · **I** 29 → [J806](01_catalog_p.md#j806)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`, `url_launcher`.
