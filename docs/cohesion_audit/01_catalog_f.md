# 01 · Финансовый контур · F

[К инвентаризации](01_inventory_and_map.md) · [Реестр файлов](01_files.md) · [Матрица](01_matrix.md) · [Прямые импорты](01_boundary_imports.md)

Здесь собраны все файлы соответствующих функциональных областей из разных каталогов. В каждой записи указан полный путь. Идентификаторы J постоянны для этого снимка. Номер после имени обозначает строку объявления. Для класса в скобках приведён выбранный базовый тип из разрешённой иерархии Flutter, Riverpod или Drift, если он найден.

Связи указаны по строкам директив. I — import, E — export, P — part, знак + указывает на условную альтернативу. Обратная принадлежность part of указана у части. Внешние библиотеки сгруппированы по пакету. Служебные методы и поля классов в перечень верхнеуровневых объявлений не входят.

[F00 Финансы, навигация, API, политика, календарь и синхронизация](#f00) · [F01 Денежный журнал и счета](#f01) · [F02 Приём платежей, кассовые смены и год кассы](#f02) · [F03 Банк, выписки и сверка](#f03) · [F04 Сотрудники, начисления и зарплата](#f04) · [F05 Закупки, согласование и бюджет](#f05) · [F06 Подотчёт, ТМЦ, акты и документы](#f06) · [F07 Финансовые задачи, обязательства и напоминания](#f07) · [F08 Финансовые отчёты и аналитика РСО](#f08) · [F09 Годовая финансово-хозяйственная деятельность](#f09) · [F10 Годовая отчётность и комплекты](#f10) · [F11 Годовой отчёт УК по дому](#f11)

<a id="f00"></a>
## F00 · Финансы, навигация, API, политика, календарь и синхронизация

Файлов 19, самостоятельных библиотек 17, частей 2. [Связи области](01_matrix.md#f00).

<a id="j069"></a>
### J069 · [`lib/finance/destinations.dart`](../../lib/finance/destinations.dart)

библиотека · 109 строк · 1 объявл. · из main NW

- `enum` — `MoneyPage:7`.
- **I** 3 → [J227](01_catalog_a.md#j227) · **I** 4 → [J506](01_catalog_a.md#j506)
- Вне lib · `flutter`.

<a id="j070"></a>
### J070 · [`lib/finance/finance_api.dart`](../../lib/finance/finance_api.dart)

библиотека · 391 строк · 8 объявл. · из main NW

- `var` — `financeApiProvider:33`, `_amount:379`.
- `class` — `FinanceApi:113`, `_SessionChanged:312`.
- `extension` — `FinanceFresh:290`.
- `function` — `financeError:316`, `formatMoney:366`, `parseMoney:383`.
- **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J265](01_catalog_k.md#j265) · **I** 10 → [J076](01_catalog_f.md#j076) · **I** 11 → [J080](01_catalog_f.md#j080) · **I** 12 → [J082](01_catalog_f.md#j082) · **I** 13 → [J083](01_catalog_f.md#j083) · **I** 19 → [J006](01_catalog_k.md#j006) · **I** 20 → [J437](01_catalog_k.md#j437) · **I** 21 → [J493](01_catalog_k.md#j493) · **I** 22 → [J506](01_catalog_a.md#j506)
- **I** 23 → [J522](01_catalog_k.md#j522) · **I** 24 → [J530](01_catalog_k.md#j530) · **I** 25 → [J543](01_catalog_a.md#j543) · **I** 26 → [J598](01_catalog_k.md#j598) · **P** 28 → [J077](01_catalog_f.md#j077) · **P** 29 → [J078](01_catalog_f.md#j078)
- Вне lib · `crypto`, `dart:async`, `dart:convert`, `dart:typed_data`, `dio`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j071"></a>
### J071 · [`lib/finance/finance_calendar.dart`](../../lib/finance/finance_calendar.dart)

библиотека · 336 строк · 7 объявл. · из main NW

- `typedef` — `_Row:10`.
- `function` — `_date:12`, `_money:13`, `_rows:14`.
- `class` — `FinanceCalendar:16` (`ConsumerWidget`), `_Calendar:40` (`StatefulWidget`), `_CalendarState:52` (`State`).
- **I** 4 → [J506](01_catalog_a.md#j506) · **I** 5 → [J070](01_catalog_f.md#j070) · **I** 6 → [J072](01_catalog_f.md#j072) · **I** 7 → [J075](01_catalog_f.md#j075) · **I** 8 → [J082](01_catalog_f.md#j082)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j072"></a>
### J072 · [`lib/finance/finance_guide.dart`](../../lib/finance/finance_guide.dart)

библиотека · 300 строк · 3 объявл. · из main NW

- `class` — `FinanceInsightRequest:11`, `FinanceGuide:74` (`ConsumerWidget`), `_GuideButton:263` (`StatelessWidget`).
- **I** 5 → [J227](01_catalog_a.md#j227) · **I** 6 → [J506](01_catalog_a.md#j506) · **I** 7 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j073"></a>
### J073 · [`lib/finance/finance_home.dart`](../../lib/finance/finance_home.dart)

библиотека · 429 строк · 9 объявл. · из main NW

- `function` — `financeRoute:35`, `_screen:155`.
- `class` — `FinanceHome:172` (`StatelessWidget`), `_SessionBoundary:184` (`ConsumerStatefulWidget`), `_SessionBoundaryState:192` (`ConsumerState`), `_Denied:229` (`StatelessWidget`), `_Tabs:245` (`ConsumerStatefulWidget`), `_TabsState:253` (`ConsumerState`), `_Tools:404` (`ConsumerWidget`).
- **I** 4 → [J227](01_catalog_a.md#j227) · **I** 5 → [J337](01_catalog_i.md#j337) · **I** 6 → [J303](01_catalog_b.md#j303) · **I** 7 → [J506](01_catalog_a.md#j506) · **I** 8 → [J543](01_catalog_a.md#j543) · **I** 9 → [J020](01_catalog_f.md#j020) · **I** 10 → [J021](01_catalog_f.md#j021) · **I** 11 → [J062](01_catalog_f.md#j062) · **I** 12 → [J069](01_catalog_f.md#j069) · **I** 13 → [J070](01_catalog_f.md#j070)
- **I** 14 → [J071](01_catalog_f.md#j071) · **I** 15 → [J143](01_catalog_f.md#j143) · **I** 16 → [J150](01_catalog_f.md#j150) · **I** 17 → [J072](01_catalog_f.md#j072) · **I** 18 → [J074](01_catalog_f.md#j074) · **I** 19 → [J075](01_catalog_f.md#j075) · **I** 20 → [J082](01_catalog_f.md#j082) · **I** 21 → [J081](01_catalog_f.md#j081) · **I** 22 → [J079](01_catalog_f.md#j079) · **I** 23 → [J155](01_catalog_f.md#j155)
- **I** 24 → [J056](01_catalog_f.md#j056) · **I** 25 → [J012](01_catalog_f.md#j012) · **I** 26 → [J068](01_catalog_f.md#j068) · **I** 27 → [J094](01_catalog_f.md#j094) · **I** 28 → [J107](01_catalog_f.md#j107) · **I** 29 → [J105](01_catalog_f.md#j105) · **I** 30 → [J123](01_catalog_f.md#j123) · **I** 31 → [J133](01_catalog_f.md#j133) · **I** 32 → [J153](01_catalog_f.md#j153) · **I** 33 → [J146](01_catalog_f.md#j146)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j074"></a>
### J074 · [`lib/finance/finance_insights.dart`](../../lib/finance/finance_insights.dart)

библиотека · 717 строк · 2 объявл. · из main NW

- `class` — `FinanceInsightsScreen:22` (`ConsumerStatefulWidget`), `_InsightsState:29` (`ConsumerState`).
- **I** 6 → [J196](01_catalog_p.md#j196) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J460](01_catalog_i.md#j460) · **I** 10 → [J506](01_catalog_a.md#j506) · **I** 11 → [J543](01_catalog_a.md#j543) · **I** 12 → [J545](01_catalog_a.md#j545) · **I** 13 → [J558](01_catalog_k.md#j558) · **I** 14 → [J695](01_catalog_a.md#j695) · **I** 15 → [J753](01_catalog_k.md#j753)
- **I** 16 → [J069](01_catalog_f.md#j069) · **I** 17 → [J072](01_catalog_f.md#j072) · **I** 18 → [J075](01_catalog_f.md#j075)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j075"></a>
### J075 · [`lib/finance/finance_links.dart`](../../lib/finance/finance_links.dart)

библиотека · 377 строк · 4 объявл. · из main NW

- `class` — `FinanceLink:13` (`StatelessWidget`), `FinanceTools:100` (`StatelessWidget`), `FinanceAnalysisLink:254` (`StatelessWidget`), `FinanceAnalysisMenu:267` (`StatelessWidget`).
- **I** 4 → [J227](01_catalog_a.md#j227) · **I** 5 → [J506](01_catalog_a.md#j506) · **I** 6 → [J558](01_catalog_k.md#j558) · **I** 7 → [J753](01_catalog_k.md#j753) · **I** 8 → [J069](01_catalog_f.md#j069) · **I** 9 → [J072](01_catalog_f.md#j072)
- Вне lib · `flutter`.

<a id="j076"></a>
### J076 · [`lib/finance/finance_live.dart`](../../lib/finance/finance_live.dart)

библиотека · 172 строк · 1 объявл. · из main NW

- `class` — `FinanceLive:9`.
- Вне lib · `dart:async`, `dart:math`, `dio`, `flutter`.

<a id="j077"></a>
### J077 · [`lib/finance/finance_offline.dart`](../../lib/finance/finance_offline.dart)

часть · [J070](01_catalog_f.md#j070) · 460 строк · 5 объявл. · из main NW

- `class` — `FinanceOfflineException:4`, `_LocalFinance:23` (`ChangeNotifier`).
- `function` — `_hash:12`, `_ordered:14`, `_needsOnlineConfirmation:449`.
- `part of` на строке 1 → [J070](01_catalog_f.md#j070).

<a id="j078"></a>
### J078 · [`lib/finance/finance_pending.dart`](../../lib/finance/finance_pending.dart)

часть · [J070](01_catalog_f.md#j070) · 239 строк · 1 объявл. · из main NW

- `class` — `_PendingFinance:5`.
- `part of` на строке 1 → [J070](01_catalog_f.md#j070).

<a id="j079"></a>
### J079 · [`lib/finance/finance_policy.dart`](../../lib/finance/finance_policy.dart)

библиотека · 375 строк · 3 объявл. · из main NW

- `var` — `_rules:9`.
- `class` — `FinancePolicy:32` (`ConsumerStatefulWidget`), `_PolicyState:38` (`ConsumerState`).
- **I** 5 → [J072](01_catalog_f.md#j072) · **I** 6 → [J081](01_catalog_f.md#j081) · **I** 7 → [J082](01_catalog_f.md#j082)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j080"></a>
### J080 · [`lib/finance/finance_queue.dart`](../../lib/finance/finance_queue.dart)

библиотека · 568 строк · 17 объявл. · из main NW

- `typedef` — `_Draft:11`.
- `class` — `FinanceQueue:15` (`ConsumerWidget`), `_Review:61` (`ConsumerStatefulWidget`), `_ReviewState:80` (`ConsumerState`).
- `var` — `_unknown:77`, `_unsafe:379`, `_money:392`, `_numbers:407`, `_labels:422`, `_codes:458`.
- `function` — `_destination:348`, `_time:370`, `_text:383`, `_title:390`, `_fields:473`, `_estimate:505`, `_details:521`.
- **I** 6 → [J506](01_catalog_a.md#j506) · **I** 7 → [J069](01_catalog_f.md#j069) · **I** 8 → [J070](01_catalog_f.md#j070) · **I** 9 → [J082](01_catalog_f.md#j082)
- Вне lib · `dart:convert`, `flutter`, `flutter_riverpod`.

<a id="j081"></a>
### J081 · [`lib/finance/finance_setup.dart`](../../lib/finance/finance_setup.dart)

библиотека · 866 строк · 3 объявл. · из main NW

- `class` — `FinanceSetup:11` (`ConsumerStatefulWidget`), `_FinanceSetupState:352` (`ConsumerState`).
- `mixin` — `FinanceSettingEditor:20`.
- **I** 5 → [J558](01_catalog_k.md#j558) · **I** 6 → [J577](01_catalog_d.md#j577) · **I** 7 → [J070](01_catalog_f.md#j070) · **I** 8 → [J072](01_catalog_f.md#j072) · **I** 9 → [J082](01_catalog_f.md#j082)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j082"></a>
### J082 · [`lib/finance/finance_sync.dart`](../../lib/finance/finance_sync.dart)

библиотека · 132 строк · 7 объявл. · из main NW

- `class` — `FinanceSync:6` (`ChangeNotifier`), `FinanceSyncBar:80` (`StatelessWidget`).
- `var` — `_bindings:29`.
- `function` — `bindFinanceSync:30`, `financeSyncFor:31`, `financeIsOffline:32`.
- `mixin` — `FinanceLiveState:34`.
- **I** 3 → [J070](01_catalog_f.md#j070)
- Вне lib · `dart:async`, `flutter`.

<a id="j083"></a>
### J083 · [`lib/finance/finance_vault.dart`](../../lib/finance/finance_vault.dart)

библиотека · 48 строк · 1 объявл. · из main NW

- `class` — `FinanceVault:10`.
- **I** 5 → [J084](01_catalog_f.md#j084) · **I+** 6 → [J085](01_catalog_f.md#j085)
- Вне lib · `crypto`, `dart:convert`.

<a id="j084"></a>
### J084 · [`lib/finance/finance_vault_memory.dart`](../../lib/finance/finance_vault_memory.dart)

библиотека · 49 строк · 1 объявл. · из main W

- `class` — `VaultStore:6`.
- Вне lib · `dart:convert`, `dart:typed_data`.

<a id="j085"></a>
### J085 · [`lib/finance/finance_vault_native.dart`](../../lib/finance/finance_vault_native.dart)

библиотека · 215 строк · 10 объявл. · из main N

- `var` — `_cacheBytes:13`, `_cacheCount:14`, `_tagBytes:15`, `_recordName:16`.
- `function` — `_randomBytes:18`, `_seal:43`, `_open:57`.
- `class` — `_Keys:26`, `VaultStore:71`.
- `typedef` — `_Record:41`.
- **I** 11 → [J536](01_catalog_a.md#j536)
- Вне lib · `archive`, `crypto`, `dart:convert`, `dart:io`, `dart:math`, `flutter`, `path`, `path_provider`.

<a id="j155"></a>
### J155 · [`lib/finance/year_reports.dart`](../../lib/finance/year_reports.dart)

библиотека · 222 строк · 1 объявл. · из main NW

- `class` — `YearReports:8` (`StatelessWidget`).
- **I** 3 → [J558](01_catalog_k.md#j558) · **I** 4 → [J056](01_catalog_f.md#j056) · **I** 5 → [J072](01_catalog_f.md#j072)
- Вне lib · `flutter`.

<a id="j207"></a>
### J207 · [`lib/models/finance_action.dart`](../../lib/models/finance_action.dart)

библиотека · 80 строк · 4 объявл. · из main NW

- `var` — `financeEntities:1`, `cashActions:25`, `legalActions:35`.
- `function` — `financeAction:49`.

<a id="f01"></a>
## F01 · Денежный журнал и счета

Файлов 9, самостоятельных библиотек 3, частей 6. [Связи области](01_matrix.md#f01).

<a id="j086"></a>
### J086 · [`lib/finance/journal/accounts.dart`](../../lib/finance/journal/accounts.dart)

часть · [J090](01_catalog_f.md#j090) · 1 834 строк · 34 объявл. · из main NW

- `var` — `_kinds:3`, `_details:10`, `_maxProofLength:1585`, `_proofTypes:1586`, `openingProofPickerProvider:1588`.
- `function` — `_stamp:20`, `_staffMember:22`, `_assignees:25`, `_needsStatement:29`, `_nextStep:31`, `_summary:39`, `_protectedRead:126`, `_transferKey:1176`, `_transferTitle:1179`, `_movement:1183`, `_periodScope:1187`, `_proofBytes:1599`.
- `mixin` — `_LiveRead:81`.
- `class` — `_DirectoryState:137` (`ConsumerState`), `AccountsScreen:337` (`ConsumerStatefulWidget`), `_AccountsState:344` (`ConsumerState`), `_History:617` (`ConsumerStatefulWidget`), `_HistoryState:625` (`ConsumerState`), `_AccountEdit:683` (`ConsumerStatefulWidget`), `_AccountEditState:692` (`ConsumerState`), `PeriodsScreen:1014` (`ConsumerStatefulWidget`), `_PeriodsState:1020` (`ConsumerState`), `_PeriodEdit:1204` (`ConsumerStatefulWidget`), `_PeriodEditState:1212` (`ConsumerState`), `_ProofUpload:1616` (`ConsumerStatefulWidget`).
- `class` — `_ProofUploadState:1624` (`ConsumerState`), `_ProofView:1719` (`ConsumerWidget`), `_ProofBody:1743` (`StatefulWidget`), `_ProofBodyState:1753` (`State`).
- `part of` на строке 1 → [J090](01_catalog_f.md#j090).

<a id="j087"></a>
### J087 · [`lib/finance/journal/bank_requisites.dart`](../../lib/finance/journal/bank_requisites.dart)

часть · [J090](01_catalog_f.md#j090) · 99 строк · 4 объявл. · из main NW

- `var` — `_rublesOnly:3`.
- `function` — `_shortNumber:5`.
- `class` — `_BankRequisites:13` (`StatefulWidget`), `_BankRequisitesState:22` (`State`).
- `part of` на строке 1 → [J090](01_catalog_f.md#j090).

<a id="j088"></a>
### J088 · [`lib/finance/journal/entry.dart`](../../lib/finance/journal/entry.dart)

часть · [J094](01_catalog_f.md#j094) · 288 строк · 2 объявл. · из main NW

- `class` — `_EntryPage:3` (`ConsumerStatefulWidget`), `_EntryPageState:13` (`ConsumerState`).
- `part of` на строке 1 → [J094](01_catalog_f.md#j094).

<a id="j089"></a>
### J089 · [`lib/finance/journal/filters.dart`](../../lib/finance/journal/filters.dart)

часть · [J094](01_catalog_f.md#j094) · 396 строк · 6 объявл. · из main NW

- `var` — `_filterLabels:3`, `_methods:24`, `_choices:37`.
- `function` — `_caption:46`.
- `class` — `_Filters:60` (`ConsumerStatefulWidget`), `_FiltersState:71` (`ConsumerState`).
- `part of` на строке 1 → [J094](01_catalog_f.md#j094).

<a id="j090"></a>
### J090 · [`lib/finance/journal/forms.dart`](../../lib/finance/journal/forms.dart)

библиотека · 1 374 строк · 14 объявл. · из main NW

- `typedef` — `_Row:22`, `_Records:23`.
- `function` — `_rows:25`, `_rubles:26`, `_day:27`, `_iso:28`, `_names:30`, `_bounded:35`, `_failure:43`.
- `var` — `_sessionChanged:56`.
- `class` — `_Intent:72`, `_EditState:95` (`ConsumerState`), `JournalForm:745` (`ConsumerStatefulWidget`), `_JournalFormState:761` (`ConsumerState`).
- **I** 12 → [J506](01_catalog_a.md#j506) · **I** 13 → [J070](01_catalog_f.md#j070) · **I** 14 → [J072](01_catalog_f.md#j072) · **I** 15 → [J082](01_catalog_f.md#j082) · **I** 16 → [J091](01_catalog_f.md#j091) · **I** 17 → [J094](01_catalog_f.md#j094) · **P** 19 → [J086](01_catalog_f.md#j086) · **P** 20 → [J087](01_catalog_f.md#j087)
- Вне lib · `crypto`, `dart:async`, `dart:typed_data`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `printing`, `uuid`.

<a id="j091"></a>
### J091 · [`lib/finance/journal/journal_ui.dart`](../../lib/finance/journal/journal_ui.dart)

библиотека · 196 строк · 7 объявл. · из main NW

- `function` — `movementColor:5`, `validateJournalFields:181`.
- `class` — `JournalIcon:15` (`StatelessWidget`), `JournalLabel:40` (`StatelessWidget`), `JournalHeading:57` (`StatelessWidget`), `JournalNote:101` (`StatelessWidget`), `JournalHelp:144` (`StatelessWidget`).
- Вне lib · `flutter`.

<a id="j092"></a>
### J092 · [`lib/finance/journal/operations.dart`](../../lib/finance/journal/operations.dart)

часть · [J094](01_catalog_f.md#j094) · 693 строк · 19 объявл. · из main NW

- `class` — `JournalPosition:4`, `JournalScreen:35` (`ConsumerStatefulWidget`), `_JournalScreenState:52` (`ConsumerState`), `_Operations:77` (`ConsumerStatefulWidget`), `_OperationsState:85` (`ConsumerState`), `_Totals:478` (`StatelessWidget`), `_Columns:558` (`StatelessWidget`), `_CompactEntry:618` (`StatelessWidget`).
- `var` — `_payrollCategory:10`.
- `function` — `_canViewPayouts:12`, `_balance:15`, `_periodNotice:20`, `_category:522`, `_source:524`, `_status:538`, `_stamp:539`, `_amount:541`, `_signed:542`, `_basis:544`.
- `part of` на строке 1 → [J094](01_catalog_f.md#j094).

<a id="j093"></a>
### J093 · [`lib/finance/journal/overview.dart`](../../lib/finance/journal/overview.dart)

часть · [J094](01_catalog_f.md#j094) · 501 строк · 3 объявл. · из main NW

- `class` — `OverviewScreen:3` (`ConsumerWidget`), `_Overview:21` (`ConsumerStatefulWidget`), `_OverviewState:27` (`ConsumerState`).
- `part of` на строке 1 → [J094](01_catalog_f.md#j094).

<a id="j094"></a>
### J094 · [`lib/finance/journal/screens.dart`](../../lib/finance/journal/screens.dart)

библиотека · 599 строк · 22 объявл. · из main NW

- `typedef` — `_Data:20`.
- `var` — `_accountKinds:22`, `_sources:29`, `_directions:37`, `_statuses:43`, `_kinds:50`, `_checkTitle:464`.
- `function` — `_rows:57`, `_day:58`, `_iso:59`, `_time:60`, `_periodLabel:66`, `_calendar:77`, `_open:100`.
- `mixin` — `_JournalAccess:105`.
- `class` — `_ReadState:136` (`ConsumerState`), `_Failure:333` (`StatelessWidget`), `_Section:354` (`StatelessWidget`), `_Field:388` (`StatelessWidget`), `_Unavailable:452` (`StatelessWidget`), `_ResultDialog:466` (`ConsumerStatefulWidget`), `_ResultDialogState:473` (`ConsumerState`).
- **I** 5 → [J506](01_catalog_a.md#j506) · **I** 6 → [J577](01_catalog_d.md#j577) · **I** 7 → [J070](01_catalog_f.md#j070) · **I** 8 → [J072](01_catalog_f.md#j072) · **I** 9 → [J082](01_catalog_f.md#j082) · **I** 10 → [J091](01_catalog_f.md#j091) · **I** 11 → [J090](01_catalog_f.md#j090) · **E** 13 → [J090](01_catalog_f.md#j090) · **P** 15 → [J093](01_catalog_f.md#j093) · **P** 16 → [J092](01_catalog_f.md#j092)
- **P** 17 → [J088](01_catalog_f.md#j088) · **P** 18 → [J089](01_catalog_f.md#j089)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="f02"></a>
## F02 · Приём платежей, кассовые смены и год кассы

Файлов 10, самостоятельных библиотек 4, частей 6. [Связи области](01_matrix.md#f02).

<a id="j125"></a>
### J125 · [`lib/finance/receipts/bank_proof.dart`](../../lib/finance/receipts/bank_proof.dart)

часть · [J133](01_catalog_f.md#j133) · 363 строк · 8 объявл. · из main NW

- `var` — `_proofMimes:3`, `_proofMaxBytes:8`, `_proofNotice:9`, `bankProofPickerProvider:13`.
- `function` — `_canViewProof:24`.
- `class` — `_BankProofCard:28` (`ConsumerWidget`), `_BankProofForm:112` (`ConsumerStatefulWidget`), `_BankProofFormState:121` (`ConsumerState`).
- `part of` на строке 1 → [J133](01_catalog_f.md#j133).

<a id="j126"></a>
### J126 · [`lib/finance/receipts/cash_year.dart`](../../lib/finance/receipts/cash_year.dart)

часть · [J133](01_catalog_f.md#j133) · 220 строк · 4 объявл. · из main NW

- `function` — `_yearAccounts:3`.
- `class` — `CashYearScreen:12` (`ConsumerWidget`), `_CashYear:32` (`StatefulWidget`), `_CashYearState:40` (`State`).
- `part of` на строке 1 → [J133](01_catalog_f.md#j133).

<a id="j127"></a>
### J127 · [`lib/finance/receipts/payment_draft.dart`](../../lib/finance/receipts/payment_draft.dart)

часть · [J133](01_catalog_f.md#j133) · 141 строк · 4 объявл. · из main NW

- `function` — `_draftKey:5`, `_finishPayment:116`.
- `class` — `_PaymentDraft:8` (`StatefulWidget`), `_PaymentDraftState:26` (`State`).
- `part of` на строке 1 → [J133](01_catalog_f.md#j133).

<a id="j128"></a>
### J128 · [`lib/finance/receipts/payment_reversal.dart`](../../lib/finance/receipts/payment_reversal.dart)

библиотека · 378 строк · 4 объявл. · из main NW

- `function` — `confirmPaymentReversal:14`.
- `class` — `_ConfirmReversal:95` (`ConsumerStatefulWidget`), `_ConfirmReversalState:115` (`ConsumerState`), `CashPaymentLink:361` (`ConsumerWidget`).
- **I** 5 → [J248](01_catalog_k.md#j248) · **I** 6 → [J506](01_catalog_a.md#j506) · **I** 7 → [J070](01_catalog_f.md#j070) · **I** 8 → [J082](01_catalog_f.md#j082) · **I** 9 → [J129](01_catalog_f.md#j129) · **I** 10 → [J132](01_catalog_f.md#j132)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j129"></a>
### J129 · [`lib/finance/receipts/payment_sources.dart`](../../lib/finance/receipts/payment_sources.dart)

библиотека · 535 строк · 18 объявл. · из main NW

- `var` — `cashierSessionProvider:15`, `cashierFinanceEnabledProvider:22`, `cashierStartNotice:27`, `cashierPauseNotice:32`, `_sourceReviewProvider:82`, `cashierPausedProvider:86`, `canInspectReceiptProvider:90`, `selectedShiftProvider:113`, `canAllocatePaymentProvider:125`, `paymentSourcesProvider:175`.
- `class` — `_CashierPaused:38` (`AnyNotifier`), `_SourceReview:61` (`AnyNotifier`), `_SelectedShift:103` (`AnyNotifier`), `PaymentSources:130`, `PaymentSourcePicker:215` (`ConsumerStatefulWidget`), `_PaymentSourcePickerState:240` (`ConsumerState`).
- `typedef` — `PaymentAllocation:117`.
- `function` — `acceptedCashierCents:196`.
- **I** 5 → [J205](01_catalog_b.md#j205) · **I** 6 → [J248](01_catalog_k.md#j248) · **I** 7 → [J506](01_catalog_a.md#j506) · **I** 8 → [J543](01_catalog_a.md#j543) · **I** 9 → [J597](01_catalog_k.md#j597) · **I** 10 → [J070](01_catalog_f.md#j070) · **I** 11 → [J082](01_catalog_f.md#j082) · **I** 12 → [J132](01_catalog_f.md#j132)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j130"></a>
### J130 · [`lib/finance/receipts/payments.dart`](../../lib/finance/receipts/payments.dart)

часть · [J133](01_catalog_f.md#j133) · 1 013 строк · 15 объявл. · из main NW

- `var` — `_paymentPath:3`, `_directions:4`.
- `function` — `_distributionLabel:11`, `_method:23`, `_paymentStatus:28`, `_paymentChanged:576`.
- `class` — `_PaymentSummary:46` (`StatelessWidget`), `_QrJourney:73` (`StatelessWidget`), `_PaymentList:126` (`ConsumerStatefulWidget`), `_PaymentListState:143` (`ConsumerState`), `_PaymentDetail:333` (`ConsumerWidget`), `_PaymentReview:598` (`StatefulWidget`), `_PaymentReviewState:607` (`State`), `_DirectionForm:822` (`StatefulWidget`), `_DirectionFormState:831` (`State`).
- `part of` на строке 1 → [J133](01_catalog_f.md#j133).

<a id="j131"></a>
### J131 · [`lib/finance/receipts/presentation.dart`](../../lib/finance/receipts/presentation.dart)

часть · [J133](01_catalog_f.md#j133) · 229 строк · 11 объявл. · из main NW

- `function` — `_toolbarHeight:3`, `_pageTitle:7`, `_heading:92`, `_total:105`, `_amount:113`, `_choices:168`, `_delta:188`.
- `class` — `_ButtonLabel:16` (`StatelessWidget`), `_Panel:32` (`StatelessWidget`), `_Fields:76` (`StatelessWidget`), `_DraftActions:194` (`StatelessWidget`).
- `part of` на строке 1 → [J133](01_catalog_f.md#j133).

<a id="j132"></a>
### J132 · [`lib/finance/receipts/receipt_ui.dart`](../../lib/finance/receipts/receipt_ui.dart)

библиотека · 167 строк · 4 объявл. · из main NW

- `enum` — `ReceiptTone:6`.
- `class` — `ReceiptLabel:26` (`StatelessWidget`), `ReceiptHint:59` (`StatelessWidget`), `ReceiptChoice:93` (`StatelessWidget`).
- **I** 3 → [J558](01_catalog_k.md#j558) · **I** 4 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j133"></a>
### J133 · [`lib/finance/receipts/screens.dart`](../../lib/finance/receipts/screens.dart)

библиотека · 512 строк · 16 объявл. · из main NW

- `typedef` — `_Row:34`.
- `function` — `_rows:35`, `_stamp:39`, `_unavailable:108`, `_inSession:119`, `_open:132`, `_confirm:137`.
- `class` — `CashShiftsScreen:49` (`ConsumerWidget`), `CashReceiptScreen:77` (`ConsumerStatefulWidget`), `_CashReceiptScreenState:85` (`ConsumerState`), `_Page:169` (`StatefulWidget`), `_PageState:191` (`State`), `_EditingStatus:347` (`Widget`), `_Warning:360` (`StatelessWidget`), `_Submit:409` (`StatefulWidget`), `_SubmitState:431` (`State`).
- **I** 11 → [J227](01_catalog_a.md#j227) · **I** 12 → [J276](01_catalog_k.md#j276) · **I** 13 → [J310](01_catalog_b.md#j310) · **I** 14 → [J360](01_catalog_b.md#j360) · **I** 15 → [J368](01_catalog_b.md#j368) · **I** 16 → [J416](01_catalog_k.md#j416) · **I** 17 → [J506](01_catalog_a.md#j506) · **I** 18 → [J558](01_catalog_k.md#j558) · **I** 19 → [J791](01_catalog_k.md#j791) · **I** 20 → [J020](01_catalog_f.md#j020)
- **I** 21 → [J070](01_catalog_f.md#j070) · **I** 22 → [J072](01_catalog_f.md#j072) · **I** 23 → [J082](01_catalog_f.md#j082) · **I** 24 → [J129](01_catalog_f.md#j129) · **I** 25 → [J132](01_catalog_f.md#j132) · **P** 27 → [J131](01_catalog_f.md#j131) · **P** 28 → [J134](01_catalog_f.md#j134) · **P** 29 → [J126](01_catalog_f.md#j126) · **P** 30 → [J130](01_catalog_f.md#j130) · **P** 31 → [J125](01_catalog_f.md#j125)
- **P** 32 → [J127](01_catalog_f.md#j127)
- Вне lib · `dart:async`, `dart:convert`, `dart:typed_data`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j134"></a>
### J134 · [`lib/finance/receipts/shifts.dart`](../../lib/finance/receipts/shifts.dart)

часть · [J133](01_catalog_f.md#j133) · 1 323 строк · 16 объявл. · из main NW

- `var` — `_shiftPath:3`.
- `function` — `_loadShift:5`, `_difference:37`, `_status:43`, `_pendingHere:55`, `_deviceNote:78`, `_localQueue:84`, `_mayAccept:101`.
- `class` — `_ShiftTile:106` (`StatelessWidget`), `_ShiftList:159` (`ConsumerStatefulWidget`), `_ShiftListState:167` (`ConsumerState`), `_ShiftDetail:412` (`ConsumerWidget`), `_ShiftForm:713` (`ConsumerStatefulWidget`), `_ShiftFormState:730` (`ConsumerState`).
- `enum` — `_Action:696`, `_ShiftDraft:711`.
- `part of` на строке 1 → [J133](01_catalog_f.md#j133).

<a id="f03"></a>
## F03 · Банк, выписки и сверка

Файлов 9, самостоятельных библиотек 1, частей 8. [Связи области](01_matrix.md#f03).

<a id="j057"></a>
### J057 · [`lib/finance/bank/confirmation.dart`](../../lib/finance/bank/confirmation.dart)

часть · [J062](01_catalog_f.md#j062) · 659 строк · 8 объявл. · из main NW

- `function` — `_draftAmount:5`, `_unfinishedMoney:14`, `_draftInput:17`, `_draftText:28`.
- `class` — `_Confirm:38` (`StatefulWidget`), `_ConfirmState:58` (`State`), `_Reverse:583` (`StatefulWidget`), `_ReverseState:598` (`State`).
- `part of` на строке 1 → [J062](01_catalog_f.md#j062).

<a id="j058"></a>
### J058 · [`lib/finance/bank/coverage.dart`](../../lib/finance/bank/coverage.dart)

часть · [J062](01_catalog_f.md#j062) · 84 строк · 2 объявл. · из main NW

- `function` — `_interval:3`.
- `class` — `_Coverage:8` (`StatelessWidget`).
- `part of` на строке 1 → [J062](01_catalog_f.md#j062).

<a id="j059"></a>
### J059 · [`lib/finance/bank/detail.dart`](../../lib/finance/bank/detail.dart)

часть · [J062](01_catalog_f.md#j062) · 1 072 строк · 7 объявл. · из main NW

- `function` — `_qrPayment:3`, `_salary:6`, `_unverifiedRecipient:9`, `_openDetail:16`.
- `typedef` — `_Directory:14`.
- `class` — `_Detail:53` (`StatefulWidget`), `_DetailState:78` (`State`).
- `part of` на строке 1 → [J062](01_catalog_f.md#j062).

<a id="j060"></a>
### J060 · [`lib/finance/bank/holds.dart`](../../lib/finance/bank/holds.dart)

часть · [J062](01_catalog_f.md#j062) · 434 строк · 10 объявл. · из main NW

- `var` — `_unallocated:3`, `_directions:4`, `_holdActions:5`.
- `function` — `_reservedCategory:14`, `_canSplit:305`.
- `class` — `_Hold:18` (`StatelessWidget`), `_Allocate:139` (`StatefulWidget`), `_AllocateState:156` (`State`), `_Exclude:314` (`StatefulWidget`), `_ExcludeState:322` (`State`).
- `part of` на строке 1 → [J062](01_catalog_f.md#j062).

<a id="j061"></a>
### J061 · [`lib/finance/bank/live.dart`](../../lib/finance/bank/live.dart)

часть · [J062](01_catalog_f.md#j062) · 66 строк · 5 объявл. · из main NW

- `class` — `_BankPage:5` (`StatelessWidget`), `_BankDraft:57`.
- `function` — `_syncState:28`, `_unavailable:34`, `_afterRequest:38`.
- `part of` на строке 1 → [J062](01_catalog_f.md#j062).

<a id="j062"></a>
### J062 · [`lib/finance/bank/screens.dart`](../../lib/finance/bank/screens.dart)

библиотека · 923 строк · 9 объявл. · из main NW

- `var` — `_sources:25`, `_statuses:26`, `_pageSize:32`.
- `typedef` — `_Session:34`.
- `function` — `_session:48`, `_open:68`.
- `class` — `BankScreen:101` (`ConsumerWidget`), `_BankHome:132` (`StatefulWidget`), `_BankHomeState:140` (`State`).
- **I** 8 → [J506](01_catalog_a.md#j506) · **I** 9 → [J558](01_catalog_k.md#j558) · **I** 10 → [J753](01_catalog_k.md#j753) · **I** 11 → [J069](01_catalog_f.md#j069) · **I** 12 → [J070](01_catalog_f.md#j070) · **I** 13 → [J072](01_catalog_f.md#j072) · **I** 14 → [J082](01_catalog_f.md#j082) · **P** 16 → [J061](01_catalog_f.md#j061) · **P** 17 → [J065](01_catalog_f.md#j065) · **P** 18 → [J064](01_catalog_f.md#j064)
- **P** 19 → [J058](01_catalog_f.md#j058) · **P** 20 → [J059](01_catalog_f.md#j059) · **P** 21 → [J057](01_catalog_f.md#j057) · **P** 22 → [J060](01_catalog_f.md#j060) · **P** 23 → [J063](01_catalog_f.md#j063)
- Вне lib · `dart:convert`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j063"></a>
### J063 · [`lib/finance/bank/split.dart`](../../lib/finance/bank/split.dart)

часть · [J062](01_catalog_f.md#j062) · 350 строк · 7 объявл. · из main NW

- `function` — `_hasSplit:3`, `_splitAccounts:8`, `_decisionTime:238`.
- `class` — `_Share:18`, `_Split:26` (`StatefulWidget`), `_SplitState:36` (`State`), `_SplitEvidence:243` (`StatelessWidget`).
- `part of` на строке 1 → [J062](01_catalog_f.md#j062).

<a id="j064"></a>
### J064 · [`lib/finance/bank/statement.dart`](../../lib/finance/bank/statement.dart)

часть · [J062](01_catalog_f.md#j062) · 766 строк · 8 объявл. · из main NW

- `typedef` — `_Imported:3`.
- `function` — `_draftMoneyText:6`.
- `class` — `_Statement:14` (`StatefulWidget`), `_StatementState:32` (`State`), `_DayCheck:258` (`StatefulWidget`), `_DayCheckState:280` (`State`), `_CheckForm:547` (`StatefulWidget`), `_CheckFormState:563` (`State`).
- `part of` на строке 1 → [J062](01_catalog_f.md#j062).

<a id="j065"></a>
### J065 · [`lib/finance/bank/widgets.dart`](../../lib/finance/bank/widgets.dart)

часть · [J062](01_catalog_f.md#j062) · 1 014 строк · 27 объявл. · из main NW

- `typedef` — `_Json:3`.
- `function` — `_rows:5`, `_date:8`, `_iso:13`, `_input:15`, `_present:310`, `_accountName:313`, `_active:317`, `_message:322`.
- `class` — `_Label:19` (`StatelessWidget`), `_Cue:35` (`StatelessWidget`), `_Section:75` (`StatelessWidget`), `_Fact:116` (`StatelessWidget`), `_Notice:145` (`StatelessWidget`), `_Day:168` (`StatelessWidget`), `_Money:193` (`StatelessWidget`), `_Field:241` (`StatelessWidget`), `_Choice:277` (`StatelessWidget`), `_RowCard:328` (`StatelessWidget`), `_Result:455` (`StatelessWidget`), `_Editor:487` (`ConsumerStatefulWidget`).
- `class` — `_EditorState:510` (`ConsumerState`), `_Reason:774` (`StatefulWidget`), `_ReasonState:786` (`State`), `_Filters:808` (`StatefulWidget`), `_FiltersState:816` (`State`), `_BankSections:907` (`StatelessWidget`).
- `part of` на строке 1 → [J062](01_catalog_f.md#j062).

<a id="f04"></a>
## F04 · Сотрудники, начисления и зарплата

Файлов 15, самостоятельных библиотек 3, частей 12. [Связи области](01_matrix.md#f04).

<a id="j095"></a>
### J095 · [`lib/finance/payroll/accrual.dart`](../../lib/finance/payroll/accrual.dart)

часть · [J107](01_catalog_f.md#j107) · 501 строк · 7 объявл. · из main NW

- `class` — `_Upload:3` (`StatefulWidget`), `_UploadState:13` (`State`), `_Document:104` (`StatefulWidget`), `_DocumentState:113` (`State`).
- `function` — `_calculationPreview:202`, `_confirmation:246`, `_decline:458`.
- `part of` на строке 1 → [J107](01_catalog_f.md#j107).

<a id="j096"></a>
### J096 · [`lib/finance/payroll/contract.dart`](../../lib/finance/payroll/contract.dart)

часть · [J107](01_catalog_f.md#j107) · 569 строк · 8 объявл. · из main NW

- `class` — `_NewContract:3` (`StatefulWidget`), `_NewContractState:12` (`State`).
- `function` — `_termDefaults:220`, `_termFields:234`, `_calendarDays:319`, `_terms:343`, `_changeForm:414`.
- `enum` — `_Change:382`.
- `part of` на строке 1 → [J107](01_catalog_f.md#j107).

<a id="j097"></a>
### J097 · [`lib/finance/payroll/directory.dart`](../../lib/finance/payroll/directory.dart)

часть · [J107](01_catalog_f.md#j107) · 658 строк · 6 объявл. · из main NW

- `class` — `_Data:3`, `_Directory:20` (`StatefulWidget`), `_DirectoryState:69` (`State`), `_Reassign:494` (`StatefulWidget`), `_ReassignState:502` (`State`).
- `enum` — `_Filter:30`.
- `part of` на строке 1 → [J107](01_catalog_f.md#j107).

<a id="j098"></a>
### J098 · [`lib/finance/payroll/employee.dart`](../../lib/finance/payroll/employee.dart)

часть · [J107](01_catalog_f.md#j107) · 498 строк · 2 объявл. · из main NW

- `class` — `_Employee:3` (`StatelessWidget`).
- `function` — `_period:428`.
- `part of` на строке 1 → [J107](01_catalog_f.md#j107).

<a id="j099"></a>
### J099 · [`lib/finance/payroll/forms.dart`](../../lib/finance/payroll/forms.dart)

часть · [J107](01_catalog_f.md#j107) · 506 строк · 10 объявл. · из main NW

- `class` — `_InputError:3`, `_AccessLost:90`, `_Editor:148` (`StatefulWidget`), `_EditorState:172` (`State`).
- `function` — `_rubles:8`, `_pickDate:11`, `_withSync:22`, `_unavailable:29`, `_currentContract:38`, `_ask:94`.
- `part of` на строке 1 → [J107](01_catalog_f.md#j107).

<a id="j100"></a>
### J100 · [`lib/finance/payroll/obligations.dart`](../../lib/finance/payroll/obligations.dart)

часть · [J107](01_catalog_f.md#j107) · 596 строк · 3 объявл. · из main NW

- `var` — `_kinds:3`.
- `class` — `_Register:9` (`StatefulWidget`), `_RegisterState:17` (`State`).
- `part of` на строке 1 → [J107](01_catalog_f.md#j107).

<a id="j101"></a>
### J101 · [`lib/finance/payroll/payment_action.dart`](../../lib/finance/payroll/payment_action.dart)

часть · [J105](01_catalog_f.md#j105) · 329 строк · 4 объявл. · из main NW

- `var` — `_titles:3`, `_actionIcons:12`.
- `class` — `_Action:21` (`StatefulWidget`), `_ActionState:37` (`State`).
- `part of` на строке 1 → [J105](01_catalog_f.md#j105).

<a id="j102"></a>
### J102 · [`lib/finance/payroll/payment_draft.dart`](../../lib/finance/payroll/payment_draft.dart)

часть · [J105](01_catalog_f.md#j105) · 667 строк · 5 объявл. · из main NW

- `class` — `_Draft:3` (`StatefulWidget`), `_Line:20`, `_DraftState:68` (`State`), `_Choice:640` (`StatelessWidget`).
- `function` — `_input:623`.
- `part of` на строке 1 → [J105](01_catalog_f.md#j105).

<a id="j103"></a>
### J103 · [`lib/finance/payroll/payment_recovery.dart`](../../lib/finance/payroll/payment_recovery.dart)

часть · [J105](01_catalog_f.md#j105) · 92 строк · 5 объявл. · из main NW

- `typedef` — `_Receipt:4`, `_StorageLock:5`.
- `var` — `payrollStorageLockProvider:7`.
- `function` — `_receiptScope:11`.
- `class` — `_Receipts:24`.
- `part of` на строке 1 → [J105](01_catalog_f.md#j105).

<a id="j104"></a>
### J104 · [`lib/finance/payroll/payment_review.dart`](../../lib/finance/payroll/payment_review.dart)

часть · [J105](01_catalog_f.md#j105) · 286 строк · 2 объявл. · из main NW

- `class` — `PaymentReviewScreen:4` (`ConsumerStatefulWidget`), `_PaymentReviewState:12` (`ConsumerState`).
- `part of` на строке 1 → [J105](01_catalog_f.md#j105).

<a id="j105"></a>
### J105 · [`lib/finance/payroll/payments.dart`](../../lib/finance/payroll/payments.dart)

библиотека · 1 203 строк · 26 объявл. · из main NW

- `typedef` — `_Json:22`, `_Rows:23`, `_Submit:24`.
- `function` — `_rows:26`, `_date:27`, `_amountText:28`, `_money:30`, `_timestamp:31`, `_online:40`, `_access:49`, `_status:727`, `_person:739`, `_sourceName:743`.
- `var` — `_paymentsPath:37`, `_accountsPath:38`, `_networkRequired:46`.
- `class` — `PayrollPaymentsScreen:64` (`ConsumerWidget`), `_Desk:129` (`StatefulWidget`), `_DeskState:171` (`State`), `_List:603` (`StatelessWidget`), `_Load:632` (`StatefulWidget`), `_LoadState:651` (`State`), `_History:747` (`StatefulWidget`), `_HistoryState:768` (`State`), `_Totals:1094` (`StatelessWidget`), `_Breakdown:1121` (`StatelessWidget`).
- **I** 9 → [J006](01_catalog_k.md#j006) · **I** 10 → [J506](01_catalog_a.md#j506) · **I** 11 → [J536](01_catalog_a.md#j536) · **I** 12 → [J543](01_catalog_a.md#j543) · **I** 13 → [J070](01_catalog_f.md#j070) · **I** 14 → [J082](01_catalog_f.md#j082) · **I** 15 → [J109](01_catalog_f.md#j109) · **P** 17 → [J102](01_catalog_f.md#j102) · **P** 18 → [J101](01_catalog_f.md#j101) · **P** 19 → [J104](01_catalog_f.md#j104)
- **P** 20 → [J103](01_catalog_f.md#j103)
- Вне lib · `crypto`, `dart:convert`, `dio`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j106"></a>
### J106 · [`lib/finance/payroll/report.dart`](../../lib/finance/payroll/report.dart)

часть · [J107](01_catalog_f.md#j107) · 170 строк · 2 объявл. · из main NW

- `class` — `_Report:3` (`StatefulWidget`), `_ReportState:12` (`State`).
- `part of` на строке 1 → [J107](01_catalog_f.md#j107).

<a id="j107"></a>
### J107 · [`lib/finance/payroll/screens.dart`](../../lib/finance/payroll/screens.dart)

библиотека · 349 строк · 20 объявл. · из main NW

- `typedef` — `_Row:29`.
- `function` — `_rows:31`, `_day:33`, `_month:38`, `_iso:39`, `_sum:40`, `_contractLabel:65`, `_person:67`, `_open:237`, `_message:345`.
- `var` — `_directions:43`, `_parts:49`, `_statuses:57`.
- `class` — `PayrollScreen:69` (`ConsumerWidget`), `_Workspace:115` (`StatefulWidget`), `_WorkspaceState:135` (`State`), `_Panel:240` (`StatelessWidget`), `_Totals:271` (`StatelessWidget`), `_Retry:321` (`StatelessWidget`).
- `mixin` — `_PayrollRead:184`.
- **I** 12 → [J506](01_catalog_a.md#j506) · **I** 13 → [J558](01_catalog_k.md#j558) · **I** 14 → [J070](01_catalog_f.md#j070) · **I** 15 → [J072](01_catalog_f.md#j072) · **I** 16 → [J082](01_catalog_f.md#j082) · **I** 17 → [J105](01_catalog_f.md#j105) · **I** 18 → [J109](01_catalog_f.md#j109) · **P** 20 → [J097](01_catalog_f.md#j097) · **P** 21 → [J098](01_catalog_f.md#j098) · **P** 22 → [J108](01_catalog_f.md#j108)
- **P** 23 → [J099](01_catalog_f.md#j099) · **P** 24 → [J096](01_catalog_f.md#j096) · **P** 25 → [J095](01_catalog_f.md#j095) · **P** 26 → [J106](01_catalog_f.md#j106) · **P** 27 → [J100](01_catalog_f.md#j100)
- Вне lib · `dart:async`, `dart:typed_data`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `printing`, `uuid`.

<a id="j108"></a>
### J108 · [`lib/finance/payroll/settlement.dart`](../../lib/finance/payroll/settlement.dart)

часть · [J107](01_catalog_f.md#j107) · 213 строк · 3 объявл. · из main NW

- `class` — `_Settlement:5` (`StatelessWidget`), `_ReviewPage:100` (`StatefulWidget`), `_ReviewPageState:110` (`State`).
- `part of` на строке 1 → [J107](01_catalog_f.md#j107).

<a id="j109"></a>
### J109 · [`lib/finance/payroll/ui.dart`](../../lib/finance/payroll/ui.dart)

библиотека · 225 строк · 5 объявл. · из main NW

- `class` — `PayrollHeading:6` (`StatelessWidget`), `PayrollNote:79` (`StatelessWidget`), `PayrollAction:120` (`StatelessWidget`), `PayrollButtonLabel:190` (`StatelessWidget`).
- `function` — `payrollField:207`.
- **I** 3 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`.

<a id="f05"></a>
## F05 · Закупки, согласование и бюджет

Файлов 15, самостоятельных библиотек 5, частей 10. [Связи области](01_matrix.md#f05).

<a id="j110"></a>
### J110 · [`lib/finance/purchases/act_template.dart`](../../lib/finance/purchases/act_template.dart)

часть · [J123](01_catalog_f.md#j123) · 160 строк · 2 объявл. · из main NW

- `class` — `_ActTemplate:3` (`StatefulWidget`), `_ActTemplateState:11` (`State`).
- `part of` на строке 1 → [J123](01_catalog_f.md#j123).

<a id="j111"></a>
### J111 · [`lib/finance/purchases/actions.dart`](../../lib/finance/purchases/actions.dart)

часть · [J123](01_catalog_f.md#j123) · 1 222 строк · 13 объявл. · из main NW

- `var` — `_methods:3`, `_explain:11`, `_actionLabels:23`, `_receipts:36`, `_reasonHints:38`, `_shortage:55`, `_controlled:56`, `_shortageWithAmount:57`.
- `function` — `_cashSummary:61`.
- `class` — `_Operation:77` (`StatefulWidget`), `_OperationState:97` (`State`), `_Expenses:1110` (`StatefulWidget`), `_ExpensesState:1119` (`State`).
- `part of` на строке 1 → [J123](01_catalog_f.md#j123).

<a id="j112"></a>
### J112 · [`lib/finance/purchases/budget.dart`](../../lib/finance/purchases/budget.dart)

часть · [J123](01_catalog_f.md#j123) · 496 строк · 6 объявл. · из main NW

- `var` — `_budgetPath:3`.
- `function` — `_budgetOffline:5`.
- `class` — `_Budgets:8` (`StatefulWidget`), `_BudgetsState:15` (`State`), `_BudgetForm:274` (`StatefulWidget`), `_BudgetFormState:284` (`State`).
- `part of` на строке 1 → [J123](01_catalog_f.md#j123).

<a id="j113"></a>
### J113 · [`lib/finance/purchases/budget_approval.dart`](../../lib/finance/purchases/budget_approval.dart)

часть · [J123](01_catalog_f.md#j123) · 283 строк · 4 объявл. · из main NW

- `function` — `_budgetShares:4`.
- `class` — `_ApprovalBudgets:28`, `_Overrun:170` (`StatefulWidget`), `_OverrunState:188` (`State`).
- `part of` на строке 1 → [J123](01_catalog_f.md#j123).

<a id="j114"></a>
### J114 · [`lib/finance/purchases/control_recipient.dart`](../../lib/finance/purchases/control_recipient.dart)

библиотека · 190 строк · 2 объявл. · из main NW

- `class` — `ControlRecipient:7` (`StatefulWidget`), `_ControlRecipientState:25` (`State`).
- **I** 3 → [J070](01_catalog_f.md#j070) · **I** 4 → [J082](01_catalog_f.md#j082)
- Вне lib · `flutter`.

<a id="j115"></a>
### J115 · [`lib/finance/purchases/detail.dart`](../../lib/finance/purchases/detail.dart)

часть · [J123](01_catalog_f.md#j123) · 743 строк · 2 объявл. · из main NW

- `class` — `_Detail:3` (`StatefulWidget`), `_DetailState:24` (`State`).
- `part of` на строке 1 → [J123](01_catalog_f.md#j123).

<a id="j116"></a>
### J116 · [`lib/finance/purchases/document_drafts.dart`](../../lib/finance/purchases/document_drafts.dart)

часть · [J117](01_catalog_f.md#j117) · 145 строк · 10 объявл. · из main NW

- `var` — `_maxBytes:3`, `_changed:4`, `_onlineOnly:6`.
- `function` — `_access:9`, `_authorized:14`, `_message:24`.
- `class` — `_FileError:19`, `_Page:29`, `_FileRoute:82` (`ConsumerStatefulWidget`), `_FileRouteState:93` (`ConsumerState`).
- `part of` на строке 1 → [J117](01_catalog_f.md#j117).

<a id="j117"></a>
### J117 · [`lib/finance/purchases/documents.dart`](../../lib/finance/purchases/documents.dart)

библиотека · 1 180 строк · 8 объявл. · из main NW

- `typedef` — `_Json:21`.
- `var` — `_labels:23`.
- `function` — `_date:36`, `_actTitle:38`.
- `class` — `PurchaseDocuments:42` (`ConsumerStatefulWidget`), `_PurchaseDocumentsState:56` (`ConsumerState`), `_Upload:448` (`ConsumerStatefulWidget`), `_UploadState:469` (`ConsumerState`).
- **I** 13 → [J506](01_catalog_a.md#j506) · **I** 14 → [J791](01_catalog_k.md#j791) · **I** 15 → [J070](01_catalog_f.md#j070) · **I** 16 → [J082](01_catalog_f.md#j082) · **I** 17 → [J121](01_catalog_f.md#j121) · **P** 19 → [J116](01_catalog_f.md#j116)
- Вне lib · `dart:convert`, `dart:typed_data`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `image_picker`, `uuid`.

<a id="j118"></a>
### J118 · [`lib/finance/purchases/drafts.dart`](../../lib/finance/purchases/drafts.dart)

часть · [J123](01_catalog_f.md#j123) · 338 строк · 7 объявл. · из main NW

- `function` — `_draftKey:5`, `_deleteDraft:41`, `_clearAfterDecision:46`, `_verifyAccess:295`, `_verifyOrder:306`.
- `class` — `_Draft:75`, `_DraftNotice:241` (`StatelessWidget`).
- `part of` на строке 1 → [J123](01_catalog_f.md#j123).

<a id="j119"></a>
### J119 · [`lib/finance/purchases/editor.dart`](../../lib/finance/purchases/editor.dart)

часть · [J123](01_catalog_f.md#j123) · 1 272 строк · 16 объявл. · из main NW

- `var` — `_kinds:3`, `_directions:8`.
- `function` — `_quantity:10`, `_parseQuantity:18`, `_lineAmount:40`, `_sum:51`, `_lineName:65`, `_lineText:72`.
- `class` — `_Editor:79` (`StatefulWidget`), `_EditorState:97` (`State`), `_LineEditor:764` (`StatefulWidget`), `_LineEditorState:779` (`State`), `_Catalog:1029` (`StatefulWidget`), `_CatalogState:1037` (`State`), `_NewProduct:1183` (`StatefulWidget`), `_NewProductState:1190` (`State`).
- `part of` на строке 1 → [J123](01_catalog_f.md#j123).

<a id="j120"></a>
### J120 · [`lib/finance/purchases/incident_block.dart`](../../lib/finance/purchases/incident_block.dart)

библиотека · 903 строк · 19 объявл. · из main NW

- `typedef` — `_Order:17`, `_Review:18`.
- `function` — `_snapshot:20`, `_denied:23`, `_decisions:26`, `_review:39`, `_controller:49`, `_pending:55`, `_hasAccess:57`, `_orders:64`, `_unavailable:69`, `canDeleteIncidentWithPurchases:387`, `_emergency:421`, `reviewIncidentPurchases:454`.
- `class` — `IncidentPurchaseBlock:74` (`ConsumerWidget`), `_OrdersCard:170` (`StatefulWidget`), `_OrdersCardState:193` (`State`), `_Completion:511` (`ConsumerStatefulWidget`), `_CompletionState:527` (`ConsumerState`).
- **I** 6 → [J248](01_catalog_k.md#j248) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J255](01_catalog_i.md#j255) · **I** 9 → [J506](01_catalog_a.md#j506) · **I** 10 → [J543](01_catalog_a.md#j543) · **I** 11 → [J070](01_catalog_f.md#j070) · **I** 12 → [J082](01_catalog_f.md#j082) · **I** 13 → [J114](01_catalog_f.md#j114) · **I** 14 → [J121](01_catalog_f.md#j121) · **I** 15 → [J123](01_catalog_f.md#j123)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j121"></a>
### J121 · [`lib/finance/purchases/presentation.dart`](../../lib/finance/purchases/presentation.dart)

библиотека · 141 строк · 4 объявл. · из main NW

- `class` — `PurchaseHeading:4` (`StatelessWidget`), `PurchaseNote:48` (`StatelessWidget`), `PurchaseEmpty:83` (`StatelessWidget`), `PurchaseButtonLabel:126` (`StatelessWidget`).
- Вне lib · `flutter`.

<a id="j122"></a>
### J122 · [`lib/finance/purchases/queue.dart`](../../lib/finance/purchases/queue.dart)

часть · [J123](01_catalog_f.md#j123) · 789 строк · 6 объявл. · из main NW

- `class` — `_Queue:3` (`StatefulWidget`), `_QueueState:19` (`State`), `_IncidentPicker:522` (`ConsumerStatefulWidget`), `_IncidentPickerState:529` (`ConsumerState`), `_Settings:621` (`StatefulWidget`), `_SettingsState:628` (`State`).
- `part of` на строке 1 → [J123](01_catalog_f.md#j123).

<a id="j123"></a>
### J123 · [`lib/finance/purchases/screens.dart`](../../lib/finance/purchases/screens.dart)

библиотека · 291 строк · 14 объявл. · из main NW

- `typedef` — `_Json:32`.
- `function` — `_rows:34`, `_confirmedOrder:37`, `_mustHide:48`, `_day:53`, `_two:59`, `_iso:60`, `_rubles:61`, `_open:63`.
- `class` — `PurchasesScreen:66` (`StatelessWidget`), `PurchaseSettingsScreen:87` (`StatelessWidget`), `_PurchaseWorkspace:163` (`ConsumerStatefulWidget`), `_PurchaseWorkspaceState:173` (`ConsumerState`), `_Session:268`.
- **I** 10 → [J006](01_catalog_k.md#j006) · **I** 11 → [J215](01_catalog_i.md#j215) · **I** 12 → [J255](01_catalog_i.md#j255) · **I** 13 → [J506](01_catalog_a.md#j506) · **I** 14 → [J536](01_catalog_a.md#j536) · **I** 15 → [J070](01_catalog_f.md#j070) · **I** 16 → [J072](01_catalog_f.md#j072) · **I** 17 → [J082](01_catalog_f.md#j082) · **I** 18 → [J114](01_catalog_f.md#j114) · **I** 19 → [J117](01_catalog_f.md#j117)
- **I** 20 → [J121](01_catalog_f.md#j121) · **P** 22 → [J111](01_catalog_f.md#j111) · **P** 23 → [J110](01_catalog_f.md#j110) · **P** 24 → [J112](01_catalog_f.md#j112) · **P** 25 → [J113](01_catalog_f.md#j113) · **P** 26 → [J115](01_catalog_f.md#j115) · **P** 27 → [J118](01_catalog_f.md#j118) · **P** 28 → [J119](01_catalog_f.md#j119) · **P** 29 → [J122](01_catalog_f.md#j122) · **P** 30 → [J124](01_catalog_f.md#j124)
- Вне lib · `dart:async`, `dart:convert`, `dio`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j124"></a>
### J124 · [`lib/finance/purchases/widgets.dart`](../../lib/finance/purchases/widgets.dart)

часть · [J123](01_catalog_f.md#j123) · 433 строк · 13 объявл. · из main NW

- `class` — `_Loading:3` (`StatelessWidget`), `_Section:31` (`StatelessWidget`), `_Field:59` (`StatelessWidget`), `_Choice:129` (`StatelessWidget`), `_Date:174` (`StatelessWidget`), `_Validation:226`, `_FormRefusal:232`, `_FormPage:249` (`StatefulWidget`), `_FormPageState:269` (`State`).
- `typedef` — `_Hint:57`.
- `function` — `_amount:239`, `_staff:419`, `_accounts:428`.
- `part of` на строке 1 → [J123](01_catalog_f.md#j123).

<a id="f06"></a>
## F06 · Подотчёт, ТМЦ, акты и документы

Файлов 35, самостоятельных библиотек 22, частей 13. [Связи области](01_matrix.md#f06).

<a id="j013"></a>
### J013 · [`lib/finance/advances/access.dart`](../../lib/finance/advances/access.dart)

библиотека · 507 строк · 9 объявл. · из main NW

- `class` — `AccessSection:7` (`StatelessWidget`), `_Desk:36` (`StatefulWidget`), `_DeskState:44` (`State`), `_Action:282` (`StatefulWidget`), `_ActionState:298` (`State`).
- `typedef` — `_Row:27`.
- `function` — `_rows:29`, `_failure:32`.
- `var` — `_actions:272`.
- **I** 3 → [J070](01_catalog_f.md#j070) · **I** 4 → [J018](01_catalog_f.md#j018)
- Вне lib · `flutter`.

<a id="j014"></a>
### J014 · [`lib/finance/advances/activity.dart`](../../lib/finance/advances/activity.dart)

библиотека · 410 строк · 21 объявл. · из main NW

- `var` — `_actions:18`, `_events:25`.
- `function` — `_rows:34`, `_money:38`, `_qty:39`, `_volume:47`, `_date:49`, `_iso:50`, `_error:51`, `_who:54`, `_location:65`, `_button:77`, `_stack:106`, `_actionsRow:111`.
- `function` — `_title:113`, `_hint:119`, `_box:131`, `_pair:138`.
- `class` — `ActivitySection:148` (`StatelessWidget`), `_Line:237` (`StatefulWidget`), `_LineState:251` (`State`).
- **I** 7 → [J006](01_catalog_k.md#j006) · **I** 8 → [J437](01_catalog_k.md#j437) · **I** 9 → [J506](01_catalog_a.md#j506) · **I** 10 → [J543](01_catalog_a.md#j543) · **I** 11 → [J070](01_catalog_f.md#j070) · **I** 12 → [J083](01_catalog_f.md#j083) · **I** 13 → [J018](01_catalog_f.md#j018) · **P** 15 → [J015](01_catalog_f.md#j015) · **P** 16 → [J016](01_catalog_f.md#j016)
- Вне lib · `dart:convert`, `flutter`, `flutter_riverpod`.

<a id="j015"></a>
### J015 · [`lib/finance/advances/activity_editor.dart`](../../lib/finance/advances/activity_editor.dart)

часть · [J014](01_catalog_f.md#j014) · 487 строк · 4 объявл. · из main NW

- `function` — `_units:3`, `_display:12`.
- `class` — `_Editor:19` (`StatefulWidget`), `_EditorState:38` (`State`).
- `part of` на строке 1 → [J014](01_catalog_f.md#j014).

<a id="j016"></a>
### J016 · [`lib/finance/advances/activity_summary.dart`](../../lib/finance/advances/activity_summary.dart)

часть · [J014](01_catalog_f.md#j014) · 293 строк · 3 объявл. · из main NW

- `class` — `_Summary:3` (`StatefulWidget`), `_SummaryState:10` (`State`), `_ReportLinks:270` (`ConsumerWidget`).
- `part of` на строке 1 → [J014](01_catalog_f.md#j014).

<a id="j017"></a>
### J017 · [`lib/finance/advances/annual.dart`](../../lib/finance/advances/annual.dart)

библиотека · 517 строк · 8 объявл. · из main NW

- `typedef` — `_Map:8`.
- `function` — `_list:10`, `_day:12`, `_sum:19`.
- `var` — `_kinds:27`, `_states:39`.
- `class` — `AnnualSection:57` (`StatefulWidget`), `_AnnualState:65` (`State`).
- **I** 6 → [J018](01_catalog_f.md#j018)
- Вне lib · `dart:async`, `flutter`.

<a id="j018"></a>
### J018 · [`lib/finance/advances/api.dart`](../../lib/finance/advances/api.dart)

библиотека · 457 строк · 6 объявл. · из main NW

- `typedef` — `AdvanceJson:21`, `AdvanceCommand:22`.
- `class` — `AdvanceScope:33`, `AdvanceException:91`, `AdvanceApi:126`.
- `var` — `advanceApiProvider:100`.
- **I** 12 → [J006](01_catalog_k.md#j006) · **I** 13 → [J437](01_catalog_k.md#j437) · **I** 14 → [J506](01_catalog_a.md#j506) · **I** 15 → [J543](01_catalog_a.md#j543) · **I** 16 → [J615](01_catalog_k.md#j615) · **I** 17 → [J622](01_catalog_k.md#j622) · **I** 18 → [J070](01_catalog_f.md#j070) · **I** 19 → [J083](01_catalog_f.md#j083)
- Вне lib · `crypto`, `dart:collection`, `dart:convert`, `dart:typed_data`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j019"></a>
### J019 · [`lib/finance/advances/assist.dart`](../../lib/finance/advances/assist.dart)

библиотека · 472 строк · 4 объявл. · из main NW

- `enum` — `_Mode:13`.
- `class` — `AssistSection:27` (`ConsumerWidget`), `_Assistant:75` (`StatefulWidget`), `_AssistantState:89` (`State`).
- **I** 8 → [J006](01_catalog_k.md#j006) · **I** 9 → [J083](01_catalog_f.md#j083) · **I** 10 → [J018](01_catalog_f.md#j018) · **I** 11 → [J020](01_catalog_f.md#j020)
- Вне lib · `dart:async`, `dart:convert`, `flutter`, `flutter_riverpod`.

<a id="j020"></a>
### J020 · [`lib/finance/advances/assist_links.dart`](../../lib/finance/advances/assist_links.dart)

библиотека · 243 строк · 9 объявл. · из main NW

- `var` — `advancePath:11`, `advanceTitle:12`, `advanceAssistantPath:13`, `_searchRoles:15`, `advanceMenuProvider:30`.
- `function` — `canSearchAdvances:25`, `canUseAssist:26`, `advanceMenu:59`, `advanceSearchGroup:73`.
- **I** 5 → [J227](01_catalog_a.md#j227) · **I** 6 → [J411](01_catalog_a.md#j411) · **I** 7 → [J506](01_catalog_a.md#j506) · **I** 8 → [J543](01_catalog_a.md#j543) · **I** 9 → [J018](01_catalog_f.md#j018)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j021"></a>
### J021 · [`lib/finance/advances/assist_navigation.dart`](../../lib/finance/advances/assist_navigation.dart)

библиотека · 276 строк · 5 объявл. · из main NW

- `class` — `AdvanceTarget:11`, `AdvanceDestination:129` (`ConsumerStatefulWidget`), `_DestinationState:136` (`ConsumerState`), `_Related:179` (`StatefulWidget`), `_RelatedState:194` (`State`).
- **I** 4 → [J543](01_catalog_a.md#j543) · **I** 5 → [J018](01_catalog_f.md#j018) · **I** 6 → [J020](01_catalog_f.md#j020) · **I** 7 → [J034](01_catalog_f.md#j034)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j022"></a>
### J022 · [`lib/finance/advances/assist_spotlight.dart`](../../lib/finance/advances/assist_spotlight.dart)

библиотека · 109 строк · 2 объявл. · из main NW

- `class` — `AdvanceSpotlight:13` (`ConsumerStatefulWidget`), `_SpotlightState:19` (`ConsumerState`).
- **I** 8 → [J543](01_catalog_a.md#j543) · **I** 9 → [J020](01_catalog_f.md#j020)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j023"></a>
### J023 · [`lib/finance/advances/bank.dart`](../../lib/finance/advances/bank.dart)

библиотека · 522 строк · 14 объявл. · из main NW

- `typedef` — `_Map:9`.
- `function` — `_list:10`, `_map:12`, `_date:13`, `_error:18`.
- `var` — `_statuses:22`, `_kinds:30`.
- `class` — `BankSection:36` (`StatelessWidget`), `_Order:167` (`StatelessWidget`), `_Queue:363` (`StatefulWidget`), `_QueueState:370` (`State`), `_Box:460` (`StatelessWidget`), `_Hint:479` (`StatelessWidget`), `_Action:500` (`StatelessWidget`).
- **I** 3 → [J070](01_catalog_f.md#j070) · **I** 4 → [J018](01_catalog_f.md#j018) · **I** 5 → [J033](01_catalog_f.md#j033) · **P** 7 → [J024](01_catalog_f.md#j024)
- Вне lib · `flutter`.

<a id="j024"></a>
### J024 · [`lib/finance/advances/bank_editor.dart`](../../lib/finance/advances/bank_editor.dart)

часть · [J023](01_catalog_f.md#j023) · 637 строк · 7 объявл. · из main NW

- `var` — `_titles:3`.
- `function` — `_edit:15`, `_rub:57`.
- `class` — `_Editor:41` (`StatefulWidget`), `_EditorState:60` (`State`), `_Lines:548` (`StatefulWidget`), `_LinesState:561` (`State`).
- `part of` на строке 1 → [J023](01_catalog_f.md#j023).

<a id="j025"></a>
### J025 · [`lib/finance/advances/case_screen.dart`](../../lib/finance/advances/case_screen.dart)

библиотека · 736 строк · 12 объявл. · из main NW

- `function` — `_fields:7`, `_rows:8`, `_text:11`, `_date:16`, `advanceQueues:218`.
- `var` — `_statuses:22`.
- `class` — `AdvanceCaseView:36`, `AdvanceQueue:238` (`StatefulWidget`), `_AdvanceQueueState:257` (`State`), `AdvanceCaseSummary:432` (`StatelessWidget`), `AdvanceArchive:525` (`StatefulWidget`), `_AdvanceArchiveState:533` (`State`).
- **I** 3 → [J070](01_catalog_f.md#j070) · **I** 4 → [J121](01_catalog_f.md#j121) · **I** 5 → [J018](01_catalog_f.md#j018)
- Вне lib · `flutter`.

<a id="j026"></a>
### J026 · [`lib/finance/advances/cash.dart`](../../lib/finance/advances/cash.dart)

библиотека · 382 строк · 12 объявл. · из main NW

- `typedef` — `_Row:12`.
- `function` — `_rows:13`, `_money:14`, `_date:15`, `_error:21`.
- `var` — `_kinds:25`, `_sources:30`.
- `class` — `CashSection:38` (`StatelessWidget`), `_Order:217` (`StatelessWidget`), `_Block:330` (`StatelessWidget`), `_Line:347` (`StatelessWidget`), `_Button:362` (`StatelessWidget`).
- **I** 4 → [J070](01_catalog_f.md#j070) · **I** 5 → [J132](01_catalog_f.md#j132) · **I** 6 → [J018](01_catalog_f.md#j018) · **I** 7 → [J033](01_catalog_f.md#j033) · **P** 9 → [J027](01_catalog_f.md#j027) · **P** 10 → [J028](01_catalog_f.md#j028)
- Вне lib · `flutter`, `uuid`.

<a id="j027"></a>
### J027 · [`lib/finance/advances/cash_actions.dart`](../../lib/finance/advances/cash_actions.dart)

часть · [J026](01_catalog_f.md#j026) · 499 строк · 4 объявл. · из main NW

- `var` — `_titles:3`.
- `function` — `_form:14`.
- `class` — `_CashForm:31` (`StatefulWidget`), `_CashFormState:41` (`State`).
- `part of` на строке 1 → [J026](01_catalog_f.md#j026).

<a id="j028"></a>
### J028 · [`lib/finance/advances/cash_desk.dart`](../../lib/finance/advances/cash_desk.dart)

часть · [J026](01_catalog_f.md#j026) · 343 строк · 2 объявл. · из main NW

- `class` — `_Desk:3` (`StatefulWidget`), `_DeskState:10` (`State`).
- `part of` на строке 1 → [J026](01_catalog_f.md#j026).

<a id="j029"></a>
### J029 · [`lib/finance/advances/expense.dart`](../../lib/finance/advances/expense.dart)

библиотека · 621 строк · 25 объявл. · из main NW

- `typedef` — `_Json:18`.
- `function` — `_rows:20`, `_int:23`, `_decimal:25`, `_rub:28`, `_date:38`, `_qty:41`, `_balance:45`, `_error:82`, `_message:86`, `_button:93`, `_buyer:105`, `_viewer:108`.
- `function` — `_canSubmit:114`, `_privateRoute:361`, `_file:383`, `_evidence:573`.
- `var` — `_states:51`, `_originals:60`, `_kinds:67`, `_methods:76`.
- `class` — `ExpenseSection:126` (`StatelessWidget`), `_Queue:279` (`StatefulWidget`), `_QueueState:286` (`State`), `_Report:411` (`StatelessWidget`).
- **I** 7 → [J537](01_catalog_k.md#j537) · **I** 8 → [J543](01_catalog_a.md#j543) · **I** 9 → [J791](01_catalog_k.md#j791) · **I** 10 → [J033](01_catalog_f.md#j033) · **I** 11 → [J083](01_catalog_f.md#j083) · **I** 12 → [J121](01_catalog_f.md#j121) · **I** 13 → [J018](01_catalog_f.md#j018) · **P** 15 → [J030](01_catalog_f.md#j030) · **P** 16 → [J031](01_catalog_f.md#j031)
- Вне lib · `dart:async`, `dart:convert`, `flutter`, `flutter_riverpod`.

<a id="j030"></a>
### J030 · [`lib/finance/advances/expense_form.dart`](../../lib/finance/advances/expense_form.dart)

часть · [J029](01_catalog_f.md#j029) · 588 строк · 5 объявл. · из main NW

- `function` — `_edit:3`.
- `class` — `_Action:16` (`StatefulWidget`), `_ActionState:53` (`State`).
- `var` — `_titles:31`, `_submitText:42`.
- `part of` на строке 1 → [J029](01_catalog_f.md#j029).

<a id="j031"></a>
### J031 · [`lib/finance/advances/expense_rows.dart`](../../lib/finance/advances/expense_rows.dart)

часть · [J029](01_catalog_f.md#j029) · 450 строк · 6 объявл. · из main NW

- `function` — `_scaled:4`, `_amount:25`, `_preview:34`, `_submitted:42`, `_reviewed:99`.
- `extension` — `_Rows:122`.
- `part of` на строке 1 → [J029](01_catalog_f.md#j029).

<a id="j032"></a>
### J032 · [`lib/finance/advances/export.dart`](../../lib/finance/advances/export.dart)

библиотека · 590 строк · 8 объявл. · из main NW

- `var` — `_basis:13`, `_financial:20`, `_sources:21`.
- `function` — `_size:31`, `_day:35`.
- `class` — `ExportSection:43` (`StatelessWidget`), `_Packages:73` (`StatefulWidget`), `_PackagesState:81` (`State`).
- **I** 9 → [J447](01_catalog_k.md#j447) · **I** 10 → [J602](01_catalog_k.md#j602) · **I** 11 → [J018](01_catalog_f.md#j018)
- Вне lib · `crypto`, `dart:async`, `flutter`, `intl`, `path_provider`, `universal_io`.

<a id="j033"></a>
### J033 · [`lib/finance/advances/forms.dart`](../../lib/finance/advances/forms.dart)

библиотека · 517 строк · 8 объявл. · из main NW

- `typedef` — `_Map:9`.
- `function` — `_rows:11`, `openAdvanceForms:15`.
- `class` — `_Session:40` (`ConsumerWidget`), `FormsSection:54` (`StatefulWidget`), `_FormsSectionState:64` (`State`), `_Compare:458` (`StatefulWidget`), `_CompareState:466` (`State`).
- **I** 4 → [J357](01_catalog_a.md#j357) · **I** 5 → [J543](01_catalog_a.md#j543) · **I** 6 → [J791](01_catalog_k.md#j791) · **I** 7 → [J018](01_catalog_f.md#j018)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j034"></a>
### J034 · [`lib/finance/advances/hub.dart`](../../lib/finance/advances/hub.dart)

библиотека · 680 строк · 6 объявл. · из main NW

- `var` — `_title:24`.
- `class` — `AdvanceHub:28` (`ConsumerStatefulWidget`), `_AdvanceHubState:50` (`ConsumerState`), `_Workspace:234` (`StatefulWidget`), `_WorkspaceState:244` (`State`).
- `enum` — `_Section:93`.
- **I** 4 → [J543](01_catalog_a.md#j543) · **I** 5 → [J121](01_catalog_f.md#j121) · **I** 6 → [J013](01_catalog_f.md#j013) · **I** 7 → [J014](01_catalog_f.md#j014) · **I** 8 → [J017](01_catalog_f.md#j017) · **I** 9 → [J018](01_catalog_f.md#j018) · **I** 10 → [J019](01_catalog_f.md#j019) · **I** 11 → [J023](01_catalog_f.md#j023) · **I** 12 → [J025](01_catalog_f.md#j025) · **I** 13 → [J026](01_catalog_f.md#j026)
- **I** 14 → [J029](01_catalog_f.md#j029) · **I** 15 → [J032](01_catalog_f.md#j032) · **I** 16 → [J033](01_catalog_f.md#j033) · **I** 17 → [J035](01_catalog_f.md#j035) · **I** 18 → [J036](01_catalog_f.md#j036) · **I** 19 → [J039](01_catalog_f.md#j039) · **I** 20 → [J042](01_catalog_f.md#j042) · **I** 21 → [J043](01_catalog_f.md#j043) · **I** 22 → [J045](01_catalog_f.md#j045)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j035"></a>
### J035 · [`lib/finance/advances/legacy.dart`](../../lib/finance/advances/legacy.dart)

библиотека · 490 строк · 7 объявл. · из main NW

- `typedef` — `_Json:6`.
- `class` — `LegacySection:9` (`StatelessWidget`), `_Catalogue:31` (`StatefulWidget`), `_CatalogueState:45` (`State`).
- `function` — `_iso:39`, `_day:40`, `_rows:42`.
- **I** 4 → [J018](01_catalog_f.md#j018)
- Вне lib · `flutter`.

<a id="j036"></a>
### J036 · [`lib/finance/advances/purchases.dart`](../../lib/finance/advances/purchases.dart)

библиотека · 613 строк · 22 объявл. · из main NW

- `typedef` — `_Map:15`.
- `var` — `_methods:16`, `_directions:21`, `_why:22`.
- `function` — `_list:32`, `_map:34`, `_panel:35`, `_day:36`, `_rub:42`, `_money:44`, `_error:45`, `_check:48`, `_price:52`, `_button:95`, `_field:108`, `_pick:132`.
- `function` — `_date:161`.
- `class` — `_Section:61` (`StatelessWidget`), `_Form:191` (`StatefulWidget`), `_FormState:201` (`State`), `PurchasesSection:288` (`StatefulWidget`), `_PurchasesSectionState:295` (`State`).
- **I** 5 → [J567](01_catalog_k.md#j567) · **I** 6 → [J543](01_catalog_a.md#j543) · **I** 7 → [J070](01_catalog_f.md#j070) · **I** 8 → [J083](01_catalog_f.md#j083) · **I** 9 → [J018](01_catalog_f.md#j018) · **I** 10 → [J033](01_catalog_f.md#j033) · **P** 12 → [J038](01_catalog_f.md#j038) · **P** 13 → [J037](01_catalog_f.md#j037)
- Вне lib · `dart:convert`, `flutter`.

<a id="j037"></a>
### J037 · [`lib/finance/advances/purchases_decision.dart`](../../lib/finance/advances/purchases_decision.dart)

часть · [J036](01_catalog_f.md#j036) · 560 строк · 4 объявл. · из main NW

- `class` — `_Decision:3` (`StatefulWidget`), `_DecisionState:11` (`State`), `_Numbering:513` (`StatefulWidget`), `_NumberingState:521` (`State`).
- `part of` на строке 1 → [J036](01_catalog_f.md#j036).

<a id="j038"></a>
### J038 · [`lib/finance/advances/purchases_editor.dart`](../../lib/finance/advances/purchases_editor.dart)

часть · [J036](01_catalog_f.md#j036) · 644 строк · 5 объявл. · из main NW

- `class` — `_Line:3`, `_Lines:83` (`StatelessWidget`), `_Editor:205` (`StatefulWidget`), `_EditorState:212` (`State`).
- `function` — `_total:80`.
- `part of` на строке 1 → [J036](01_catalog_f.md#j036).

<a id="j039"></a>
### J039 · [`lib/finance/advances/records.dart`](../../lib/finance/advances/records.dart)

библиотека · 387 строк · 10 объявл. · из main NW

- `var` — `_types:14`, `_actions:30`, `_tabs:44`.
- `function` — `_date:52`, `_money:57`, `_error:60`, `_list:64`.
- `class` — `_Notice:67` (`StatelessWidget`), `RecordsSection:92` (`StatefulWidget`), `_RecordsSectionState:108` (`State`).
- **I** 7 → [J537](01_catalog_k.md#j537) · **I** 8 → [J083](01_catalog_f.md#j083) · **I** 9 → [J018](01_catalog_f.md#j018) · **P** 11 → [J041](01_catalog_f.md#j041) · **P** 12 → [J040](01_catalog_f.md#j040)
- Вне lib · `dart:convert`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j040"></a>
### J040 · [`lib/finance/advances/records_detail.dart`](../../lib/finance/advances/records_detail.dart)

часть · [J039](01_catalog_f.md#j039) · 529 строк · 4 объявл. · из main NW

- `class` — `_RecordDetail:3` (`StatefulWidget`), `_RecordDetailState:22` (`State`), `_ActionDialog:367` (`StatefulWidget`), `_ActionDialogState:380` (`State`).
- `part of` на строке 1 → [J039](01_catalog_f.md#j039).

<a id="j041"></a>
### J041 · [`lib/finance/advances/records_editor.dart`](../../lib/finance/advances/records_editor.dart)

часть · [J039](01_catalog_f.md#j039) · 817 строк · 2 объявл. · из main NW

- `class` — `_RecordEditor:3` (`StatefulWidget`), `_RecordEditorState:21` (`State`).
- `part of` на строке 1 → [J039](01_catalog_f.md#j039).

<a id="j042"></a>
### J042 · [`lib/finance/advances/reports.dart`](../../lib/finance/advances/reports.dart)

библиотека · 718 строк · 12 объявл. · из main NW

- `typedef` — `_Map:6`.
- `function` — `_list:8`, `_iso:9`, `_date:10`.
- `var` — `_limit:11`, `_roles:12`.
- `class` — `ReportsSection:22` (`StatefulWidget`), `_ReportsState:30` (`State`), `_Choice:614` (`StatefulWidget`), `_ChoiceState:631` (`State`), `_Value:688` (`StatelessWidget`), `_Note:707` (`StatelessWidget`).
- **I** 3 → [J070](01_catalog_f.md#j070) · **I** 4 → [J018](01_catalog_f.md#j018)
- Вне lib · `flutter`.

<a id="j043"></a>
### J043 · [`lib/finance/advances/staff.dart`](../../lib/finance/advances/staff.dart)

библиотека · 550 строк · 22 объявл. · из main NW

- `typedef` — `_Row:9`.
- `function` — `_rows:11`, `_name:13`, `_money:16`, `_date:17`, `_contract:20`, `_error:22`, `_session:25`, `_heading:46`, `_stack:52`, `_box:57`, `_action:61`.
- `var` — `_rules:32`, `_days:37`.
- `class` — `StaffSection:68` (`StatelessWidget`), `_PermissionPanel:91` (`StatefulWidget`), `_PermissionPanelState:98` (`State`), `_Desk:194` (`StatefulWidget`), `_DeskState:201` (`State`), `StaffPersonButton:440` (`StatelessWidget`), `_Person:455` (`StatefulWidget`), `_PersonState:462` (`State`).
- **I** 4 → [J070](01_catalog_f.md#j070) · **I** 5 → [J018](01_catalog_f.md#j018) · **P** 7 → [J044](01_catalog_f.md#j044)
- Вне lib · `flutter`.

<a id="j044"></a>
### J044 · [`lib/finance/advances/staff_editor.dart`](../../lib/finance/advances/staff_editor.dart)

часть · [J043](01_catalog_f.md#j043) · 524 строк · 2 объявл. · из main NW

- `class` — `_Editor:3` (`StatefulWidget`), `_EditorState:19` (`State`).
- `part of` на строке 1 → [J043](01_catalog_f.md#j043).

<a id="j045"></a>
### J045 · [`lib/finance/advances/tasks.dart`](../../lib/finance/advances/tasks.dart)

библиотека · 360 строк · 5 объявл. · из main NW

- `typedef` — `_Map:16`.
- `class` — `TasksSection:18` (`StatefulWidget`), `_TasksState:29` (`State`), `_TaskCard:277` (`StatelessWidget`).
- `enum` — `_View:27`.
- **I** 8 → [J567](01_catalog_k.md#j567) · **I** 9 → [J753](01_catalog_k.md#j753) · **I** 10 → [J083](01_catalog_f.md#j083) · **I** 11 → [J018](01_catalog_f.md#j018) · **I** 12 → [J046](01_catalog_f.md#j046) · **P** 14 → [J047](01_catalog_f.md#j047)
- Вне lib · `dart:async`, `dart:convert`, `flutter`.

<a id="j046"></a>
### J046 · [`lib/finance/advances/tasks_push.dart`](../../lib/finance/advances/tasks_push.dart)

библиотека · 113 строк · 6 объявл. · из main NW

- `var` — `advancePushType:8`, `advancePushBody:9`.
- `function` — `advanceAudience:11`, `advanceEnvelope:20`, `advanceTaskRoute:63`, `checkedAdvanceDestination:88`.
- **I** 5 → [J227](01_catalog_a.md#j227) · **I** 6 → [J506](01_catalog_a.md#j506)
- Вне lib · `dart:convert`, `flutter`.

<a id="j047"></a>
### J047 · [`lib/finance/advances/tasks_settings.dart`](../../lib/finance/advances/tasks_settings.dart)

часть · [J045](01_catalog_f.md#j045) · 359 строк · 2 объявл. · из main NW

- `class` — `_Settings:3` (`StatefulWidget`), `_SettingsState:21` (`State`).
- `part of` на строке 1 → [J045](01_catalog_f.md#j045).

<a id="f07"></a>
## F07 · Финансовые задачи, обязательства и напоминания

Файлов 7, самостоятельных библиотек 3, частей 4. [Связи области](01_matrix.md#f07).

<a id="j148"></a>
### J148 · [`lib/finance/tasks/forms.dart`](../../lib/finance/tasks/forms.dart)

часть · [J153](01_catalog_f.md#j153) · 213 строк · 7 объявл. · из main NW

- `function` — `_ink:3`, `_alert:8`.
- `class` — `_Notice:13` (`StatelessWidget`), `_TaskDialog:55` (`StatelessWidget`), `_DialogActions:115` (`StatelessWidget`), `_Lookup:151` (`StatefulWidget`), `_LookupState:158` (`State`).
- `part of` на строке 1 → [J153](01_catalog_f.md#j153).

<a id="j149"></a>
### J149 · [`lib/finance/tasks/obligation_form.dart`](../../lib/finance/tasks/obligation_form.dart)

часть · [J150](01_catalog_f.md#j150) · 535 строк · 2 объявл. · из main NW

- `class` — `_Editor:3` (`ConsumerStatefulWidget`), `_EditorState:19` (`ConsumerState`).
- `part of` на строке 1 → [J150](01_catalog_f.md#j150).

<a id="j150"></a>
### J150 · [`lib/finance/tasks/obligations.dart`](../../lib/finance/tasks/obligations.dart)

библиотека · 594 строк · 20 объявл. · из main NW

- `typedef` — `_Map:18`.
- `var` — `_root:19`, `_blocked:20`, `_titles:21`.
- `function` — `_rows:28`, `_day:29`, `_rub:30`, `_amountText:31`, `_kind:33`, `_draftKey:35`, `_access:37`.
- `class` — `ObligationsScreen:45` (`ConsumerWidget`), `_NoAccess:62` (`StatelessWidget`), `_SessionGuard:72` (`ConsumerWidget`), `_Register:97` (`ConsumerStatefulWidget`), `_RegisterState:107` (`ConsumerState`), `_Panel:544` (`StatelessWidget`), `_Info:561` (`StatelessWidget`), `_Heading:580` (`StatelessWidget`).
- `enum` — `_Filter:105`.
- **I** 8 → [J506](01_catalog_a.md#j506) · **I** 9 → [J543](01_catalog_a.md#j543) · **I** 10 → [J558](01_catalog_k.md#j558) · **I** 11 → [J753](01_catalog_k.md#j753) · **I** 12 → [J070](01_catalog_f.md#j070) · **I** 13 → [J072](01_catalog_f.md#j072) · **I** 14 → [J082](01_catalog_f.md#j082) · **P** 16 → [J149](01_catalog_f.md#j149)
- Вне lib · `dart:async`, `dart:convert`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j151"></a>
### J151 · [`lib/finance/tasks/reminder.dart`](../../lib/finance/tasks/reminder.dart)

библиотека · 36 строк · 2 объявл. · из main NW

- `var` — `financeReminderType:6`.
- `function` — `financeReminderTarget:10`.
- **I** 1 → [J506](01_catalog_a.md#j506) · **I** 2 → [J069](01_catalog_f.md#j069) · **I** 3 → [J070](01_catalog_f.md#j070) · **I** 4 → [J082](01_catalog_f.md#j082)

<a id="j152"></a>
### J152 · [`lib/finance/tasks/schedule.dart`](../../lib/finance/tasks/schedule.dart)

часть · [J153](01_catalog_f.md#j153) · 320 строк · 3 объявл. · из main NW

- `class` — `_Schedule:3` (`StatefulWidget`), `_ScheduleState:20` (`State`), `_ReminderSwitch:288` (`StatelessWidget`).
- `part of` на строке 1 → [J153](01_catalog_f.md#j153).

<a id="j153"></a>
### J153 · [`lib/finance/tasks/screens.dart`](../../lib/finance/tasks/screens.dart)

библиотека · 660 строк · 8 объявл. · из main NW

- `typedef` — `_Row:26`.
- `var` — `_scheduleKey:27`, `_onlineOnly:28`, `_changed:30`, `_hint:32`.
- `class` — `FinanceTasksScreen:34` (`ConsumerWidget`), `_Desk:49` (`ConsumerStatefulWidget`), `_DeskState:57` (`ConsumerState`).
- **I** 7 → [J265](01_catalog_k.md#j265) · **I** 8 → [J276](01_catalog_k.md#j276) · **I** 9 → [J416](01_catalog_k.md#j416) · **I** 10 → [J506](01_catalog_a.md#j506) · **I** 11 → [J558](01_catalog_k.md#j558) · **I** 12 → [J577](01_catalog_d.md#j577) · **I** 13 → [J598](01_catalog_k.md#j598) · **I** 14 → [J753](01_catalog_k.md#j753) · **I** 15 → [J069](01_catalog_f.md#j069) · **I** 16 → [J070](01_catalog_f.md#j070)
- **I** 17 → [J072](01_catalog_f.md#j072) · **I** 18 → [J082](01_catalog_f.md#j082) · **I** 19 → [J107](01_catalog_f.md#j107) · **I** 20 → [J105](01_catalog_f.md#j105) · **P** 22 → [J148](01_catalog_f.md#j148) · **P** 23 → [J152](01_catalog_f.md#j152) · **P** 24 → [J154](01_catalog_f.md#j154)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j154"></a>
### J154 · [`lib/finance/tasks/summary.dart`](../../lib/finance/tasks/summary.dart)

часть · [J153](01_catalog_f.md#j153) · 522 строк · 9 объявл. · из main NW

- `function` — `_date:3`.
- `enum` — `_Filter:5`.
- `class` — `_Summary:26` (`StatelessWidget`), `_ActionGrid:153` (`StatelessWidget`), `_QuickAction:190` (`StatelessWidget`), `_DeadlineButton:223` (`StatelessWidget`), `_DeviceQueueCard:266` (`StatelessWidget`), `_TaskCard:322` (`StatelessWidget`), `_EmptyQueue:469` (`StatelessWidget`).
- `part of` на строке 1 → [J153](01_catalog_f.md#j153).

<a id="f08"></a>
## F08 · Финансовые отчёты и аналитика РСО

Файлов 13, самостоятельных библиотек 2, частей 11. [Связи области](01_matrix.md#f08).

<a id="j135"></a>
### J135 · [`lib/finance/reports/analytics.dart`](../../lib/finance/reports/analytics.dart)

часть · [J146](01_catalog_f.md#j146) · 346 строк · 3 объявл. · из main NW

- `typedef` — `_Drill:3`.
- `class` — `_Amount:7` (`StatelessWidget`), `_Analytics:111` (`StatelessWidget`).
- `part of` на строке 1 → [J146](01_catalog_f.md#j146).

<a id="j136"></a>
### J136 · [`lib/finance/reports/data.dart`](../../lib/finance/reports/data.dart)

часть · [J146](01_catalog_f.md#j146) · 189 строк · 16 объявл. · из main NW

- `typedef` — `_Json:3`.
- `function` — `_iso:5`, `_date:7`, `_period:9`, `_stamp:14`, `_signed:16`, `_items:19`.
- `class` — `_Totals:21`, `_Group:41`, `_Balance:47`, `_Account:62`, `_Check:75`, `_Entry:96`, `_PayrollSummary:109`, `_Movement:113`, `_Report:143`.
- `part of` на строке 1 → [J146](01_catalog_f.md#j146).

<a id="j137"></a>
### J137 · [`lib/finance/reports/filters.dart`](../../lib/finance/reports/filters.dart)

часть · [J146](01_catalog_f.md#j146) · 615 строк · 7 объявл. · из main NW

- `var` — `_accountKinds:3`, `_fixed:11`.
- `class` — `_Controls:42` (`StatelessWidget`), `_FilterForm:205` (`StatefulWidget`), `_FilterFormState:214` (`State`), `_Pick:496` (`StatefulWidget`), `_PickState:516` (`State`).
- `part of` на строке 1 → [J146](01_catalog_f.md#j146).

<a id="j138"></a>
### J138 · [`lib/finance/reports/operations.dart`](../../lib/finance/reports/operations.dart)

часть · [J146](01_catalog_f.md#j146) · 317 строк · 5 объявл. · из main NW

- `class` — `_Operations:3` (`StatelessWidget`), `_EntryPane:269` (`StatelessWidget`).
- `function` — `_openDocument:214`, `_entryBalances:229`, `_details:243`.
- `part of` на строке 1 → [J146](01_catalog_f.md#j146).

<a id="j139"></a>
### J139 · [`lib/finance/reports/preferences.dart`](../../lib/finance/reports/preferences.dart)

часть · [J146](01_catalog_f.md#j146) · 55 строк · 1 объявл. · из main NW

- `class` — `_ReportPreferences:5`.
- `part of` на строке 1 → [J146](01_catalog_f.md#j146).

<a id="j140"></a>
### J140 · [`lib/finance/reports/presentation.dart`](../../lib/finance/reports/presentation.dart)

часть · [J146](01_catalog_f.md#j146) · 436 строк · 11 объявл. · из main NW

- `function` — `_accent:3`, `_flowColour:8`, `_showPurchases:400`.
- `class` — `_Badge:15` (`StatelessWidget`), `_Panel:35` (`StatelessWidget`), `_Hint:89` (`StatelessWidget`), `_Action:121` (`StatelessWidget`), `_Views:181` (`StatelessWidget`), `_ReportPicker:281` (`ConsumerWidget`), `_SectionTitle:411` (`StatelessWidget`).
- `enum` — `_Destination:270`.
- `part of` на строке 1 → [J146](01_catalog_f.md#j146).

<a id="j141"></a>
### J141 · [`lib/finance/reports/purchases.dart`](../../lib/finance/reports/purchases.dart)

часть · [J146](01_catalog_f.md#j146) · 812 строк · 8 объявл. · из main NW

- `class` — `_PurchaseReport:3` (`ConsumerStatefulWidget`), `_SelectionChanged:28`, `_PurchasePage:32`, `_PurchaseReportState:63` (`ConsumerState`), `_PurchaseFilters:554` (`StatefulWidget`), `_PurchaseFiltersState:569` (`State`), `_PurchaseAmounts:695` (`StatelessWidget`), `_PurchaseDetails:762` (`StatelessWidget`).
- `part of` на строке 1 → [J146](01_catalog_f.md#j146).

<a id="j142"></a>
### J142 · [`lib/finance/reports/reconciliation.dart`](../../lib/finance/reports/reconciliation.dart)

часть · [J146](01_catalog_f.md#j146) · 209 строк · 2 объявл. · из main NW

- `class` — `_Reconciliation:3` (`StatefulWidget`), `_ReconciliationState:19` (`State`).
- `part of` на строке 1 → [J146](01_catalog_f.md#j146).

<a id="j143"></a>
### J143 · [`lib/finance/reports/rso.dart`](../../lib/finance/reports/rso.dart)

экспорт · 1 строк · 0 объявл. · из main NW

Нет объявлений верхнего уровня. Файл перенаправляет экспорты.
- **E** 1 → [J146](01_catalog_f.md#j146)

<a id="j144"></a>
### J144 · [`lib/finance/reports/rso_editor.dart`](../../lib/finance/reports/rso_editor.dart)

часть · [J146](01_catalog_f.md#j146) · 736 строк · 3 объявл. · из main NW

- `enum` — `_RsoMode:3`.
- `class` — `_RsoEditor:15` (`ConsumerStatefulWidget`), `_RsoEditorState:31` (`ConsumerState`).
- `part of` на строке 1 → [J146](01_catalog_f.md#j146).

<a id="j145"></a>
### J145 · [`lib/finance/reports/rso_page.dart`](../../lib/finance/reports/rso_page.dart)

часть · [J146](01_catalog_f.md#j146) · 655 строк · 9 объявл. · из main NW

- `var` — `_rsoPath:3`, `_rsoKinds:4`, `_rsoDocuments:9`.
- `function` — `_monthOf:15`, `_decimal:17`, `_rsoOnline:23`.
- `class` — `RsoReconciliationScreen:30` (`ConsumerWidget`), `_RsoPage:60` (`StatefulWidget`), `_RsoState:70` (`State`).
- `part of` на строке 1 → [J146](01_catalog_f.md#j146).

<a id="j146"></a>
### J146 · [`lib/finance/reports/screens.dart`](../../lib/finance/reports/screens.dart)

библиотека · 847 строк · 6 объявл. · из main NW

- `function` — `_canReadPayroll:29`.
- `class` — `ReportsScreen:37` (`ConsumerWidget`), `_Scoped:60` (`ConsumerWidget`), `_ReportPage:108` (`ConsumerStatefulWidget`), `_ReportPageState:124` (`ConsumerState`).
- `enum` — `_View:106`.
- **I** 10 → [J506](01_catalog_a.md#j506) · **I** 11 → [J558](01_catalog_k.md#j558) · **I** 12 → [J622](01_catalog_k.md#j622) · **I** 13 → [J070](01_catalog_f.md#j070) · **I** 14 → [J072](01_catalog_f.md#j072) · **I** 15 → [J082](01_catalog_f.md#j082) · **P** 17 → [J135](01_catalog_f.md#j135) · **P** 18 → [J136](01_catalog_f.md#j136) · **P** 19 → [J137](01_catalog_f.md#j137) · **P** 20 → [J139](01_catalog_f.md#j139)
- **P** 21 → [J140](01_catalog_f.md#j140) · **P** 22 → [J138](01_catalog_f.md#j138) · **P** 23 → [J141](01_catalog_f.md#j141) · **P** 24 → [J142](01_catalog_f.md#j142) · **P** 25 → [J147](01_catalog_f.md#j147) · **P** 26 → [J145](01_catalog_f.md#j145) · **P** 27 → [J144](01_catalog_f.md#j144)
- Вне lib · `dart:math`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j147"></a>
### J147 · [`lib/finance/reports/trend.dart`](../../lib/finance/reports/trend.dart)

часть · [J146](01_catalog_f.md#j146) · 152 строк · 1 объявл. · из main NW

- `class` — `_DailyTrend:5` (`StatelessWidget`).
- `part of` на строке 1 → [J146](01_catalog_f.md#j146).

<a id="f09"></a>
## F09 · Годовая финансово-хозяйственная деятельность

Файлов 6, самостоятельных библиотек 1, частей 5. [Связи области](01_matrix.md#f09).

<a id="j007"></a>
### J007 · [`lib/finance/activity/archive.dart`](../../lib/finance/activity/archive.dart)

часть · [J012](01_catalog_f.md#j012) · 490 строк · 2 объявл. · из main NW

- `class` — `_Archive:3` (`ConsumerStatefulWidget`), `_ArchiveState:23` (`ConsumerState`).
- `part of` на строке 1 → [J012](01_catalog_f.md#j012).

<a id="j008"></a>
### J008 · [`lib/finance/activity/data.dart`](../../lib/finance/activity/data.dart)

часть · [J012](01_catalog_f.md#j012) · 153 строк · 10 объявл. · из main NW

- `typedef` — `_Json:3`.
- `function` — `_rows:4`, `_date:6`, `_groups:41`.
- `class` — `_Flow:8`, `_Group:29`, `_Month:35`, `_Accrual:44`, `_House:69`, `_Report:92`.
- `part of` на строке 1 → [J012](01_catalog_f.md#j012).

<a id="j009"></a>
### J009 · [`lib/finance/activity/evidence.dart`](../../lib/finance/activity/evidence.dart)

часть · [J012](01_catalog_f.md#j012) · 129 строк · 4 объявл. · из main NW

- `class` — `_Periods:3` (`StatelessWidget`), `_Evidence:20` (`StatelessWidget`), `_MoreRows:106` (`StatefulWidget`), `_MoreRowsState:115` (`State`).
- `part of` на строке 1 → [J012](01_catalog_f.md#j012).

<a id="j010"></a>
### J010 · [`lib/finance/activity/preparation.dart`](../../lib/finance/activity/preparation.dart)

часть · [J012](01_catalog_f.md#j012) · 403 строк · 6 объявл. · из main NW

- `class` — `_LoadError:3` (`StatelessWidget`), `_YearPicker:49` (`StatelessWidget`), `_Preparation:145` (`StatefulWidget`), `_PreparationState:167` (`State`), `_SourceChecks:282` (`StatelessWidget`), `_Action:361` (`StatelessWidget`).
- `part of` на строке 1 → [J012](01_catalog_f.md#j012).

<a id="j011"></a>
### J011 · [`lib/finance/activity/preview.dart`](../../lib/finance/activity/preview.dart)

часть · [J012](01_catalog_f.md#j012) · 416 строк · 8 объявл. · из main NW

- `enum` — `_View:3`.
- `class` — `_Preview:15` (`StatefulWidget`), `_PreviewState:41` (`State`), `_Summary:219` (`StatelessWidget`), `_HouseCard:291` (`StatelessWidget`), `_Panel:344` (`StatelessWidget`), `_Amount:381` (`StatelessWidget`).
- `function` — `_flows:269`.
- `part of` на строке 1 → [J012](01_catalog_f.md#j012).

<a id="j012"></a>
### J012 · [`lib/finance/activity/screens.dart`](../../lib/finance/activity/screens.dart)

библиотека · 361 строк · 4 объявл. · из main NW

- `class` — `ActivityReportScreen:23` (`ConsumerWidget`), `_Page:72` (`ConsumerStatefulWidget`), `_PageState:82` (`ConsumerState`).
- `function` — `_denied:46`.
- **I** 9 → [J506](01_catalog_a.md#j506) · **I** 10 → [J543](01_catalog_a.md#j543) · **I** 11 → [J558](01_catalog_k.md#j558) · **I** 12 → [J622](01_catalog_k.md#j622) · **I** 13 → [J070](01_catalog_f.md#j070) · **I** 14 → [J072](01_catalog_f.md#j072) · **I** 15 → [J082](01_catalog_f.md#j082) · **P** 17 → [J008](01_catalog_f.md#j008) · **P** 18 → [J010](01_catalog_f.md#j010) · **P** 19 → [J011](01_catalog_f.md#j011)
- **P** 20 → [J007](01_catalog_f.md#j007) · **P** 21 → [J009](01_catalog_f.md#j009)
- Вне lib · `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="f10"></a>
## F10 · Годовая отчётность и комплекты

Файлов 9, самостоятельных библиотек 1, частей 8. [Связи области](01_matrix.md#f10).

<a id="j048"></a>
### J048 · [`lib/finance/annual/bundle_views.dart`](../../lib/finance/annual/bundle_views.dart)

часть · [J056](01_catalog_f.md#j056) · 906 строк · 6 объявл. · из main NW

- `function` — `_rubles:3`, `_who:10`, `_release:17`, `_freshLabel:20`.
- `class` — `_Options:35` (`StatelessWidget`).
- `extension` — `_BundleViews:72`.
- `part of` на строке 1 → [J056](01_catalog_f.md#j056).

<a id="j049"></a>
### J049 · [`lib/finance/annual/bundles.dart`](../../lib/finance/annual/bundles.dart)

часть · [J056](01_catalog_f.md#j056) · 666 строк · 5 объявл. · из main NW

- `var` — `_bundlePath:3`.
- `class` — `AnnualBundleScreen:5` (`ConsumerWidget`), `_BundlePage:36` (`ConsumerStatefulWidget`), `_Composition:44`, `_BundleState:97` (`ConsumerState`).
- `part of` на строке 1 → [J056](01_catalog_f.md#j056).

<a id="j050"></a>
### J050 · [`lib/finance/annual/conflicts.dart`](../../lib/finance/annual/conflicts.dart)

часть · [J056](01_catalog_f.md#j056) · 331 строк · 8 объявл. · из main NW

- `typedef` — `AnnualCell:4`, `_Change:5`.
- `function` — `_conflict:12`, `_differences:19`, `mergeAnnualReports:65`.
- `var` — `_blocks:17`.
- `class` — `_ConflictDialog:99` (`StatefulWidget`), `_ConflictDialogState:116` (`State`).
- `part of` на строке 1 → [J056](01_catalog_f.md#j056).

<a id="j051"></a>
### J051 · [`lib/finance/annual/data.dart`](../../lib/finance/annual/data.dart)

часть · [J056](01_catalog_f.md#j056) · 308 строк · 9 объявл. · из main NW

- `function` — `_rows:3`, `_modeLabel:5`, `_versionLabel:7`, `_date:10`, `_inRange:14`, `_parseAmount:18`, `_parseSheet:258`.
- `var` — `_amountLimit:12`.
- `class` — `_Report:32`.
- `part of` на строке 1 → [J056](01_catalog_f.md#j056).

<a id="j052"></a>
### J052 · [`lib/finance/annual/drafts.dart`](../../lib/finance/annual/drafts.dart)

часть · [J056](01_catalog_f.md#j056) · 163 строк · 2 объявл. · из main NW

- `extension` — `_RawReport:5`.
- `class` — `_DraftSlot:91`.
- `part of` на строке 1 → [J056](01_catalog_f.md#j056).

<a id="j053"></a>
### J053 · [`lib/finance/annual/editor.dart`](../../lib/finance/annual/editor.dart)

часть · [J056](01_catalog_f.md#j056) · 572 строк · 10 объявл. · из main NW

- `function` — `_display:3`, `_unit:6`, `_measure:9`.
- `var` — `_fieldHints:15`.
- `class` — `_Field:38` (`StatelessWidget`), `_Select:134` (`StatelessWidget`), `_Sheet:166` (`StatefulWidget`), `_SheetState:188` (`State`), `_Paste:430` (`StatefulWidget`), `_PasteState:443` (`State`).
- `part of` на строке 1 → [J056](01_catalog_f.md#j056).

<a id="j054"></a>
### J054 · [`lib/finance/annual/pages.dart`](../../lib/finance/annual/pages.dart)

часть · [J056](01_catalog_f.md#j056) · 659 строк · 2 объявл. · из main NW

- `function` — `_tab:3`.
- `extension` — `_Pages:10`.
- `part of` на строке 1 → [J056](01_catalog_f.md#j056).

<a id="j055"></a>
### J055 · [`lib/finance/annual/presentation.dart`](../../lib/finance/annual/presentation.dart)

часть · [J056](01_catalog_f.md#j056) · 262 строк · 10 объявл. · из main NW

- `function` — `_insets:3`, `_formIcon:8`, `_formName:16`, `_input:218`.
- `class` — `_Panel:24` (`StatelessWidget`), `_Heading:54` (`StatelessWidget`), `_Caption:102` (`StatelessWidget`), `_Tiles:121` (`StatelessWidget`), `_Tile:146` (`StatelessWidget`), `_Status:240` (`StatelessWidget`).
- `part of` на строке 1 → [J056](01_catalog_f.md#j056).

<a id="j056"></a>
### J056 · [`lib/finance/annual/screens.dart`](../../lib/finance/annual/screens.dart)

библиотека · 1 230 строк · 9 объявл. · из main NW

- `typedef` — `_Json:28`, `_Session:29`.
- `function` — `_session:31`.
- `class` — `AnnualReportScreen:43` (`ConsumerWidget`), `_Scoped:86` (`ConsumerWidget`), `_Notice:113` (`StatelessWidget`), `_Archive:156` (`ConsumerStatefulWidget`), `_ArchiveState:163` (`ConsumerState`).
- `var` — `_exportHelp:153`.
- **I** 11 → [J506](01_catalog_a.md#j506) · **I** 12 → [J543](01_catalog_a.md#j543) · **I** 13 → [J558](01_catalog_k.md#j558) · **I** 14 → [J622](01_catalog_k.md#j622) · **I** 15 → [J070](01_catalog_f.md#j070) · **I** 16 → [J072](01_catalog_f.md#j072) · **I** 17 → [J082](01_catalog_f.md#j082) · **P** 19 → [J050](01_catalog_f.md#j050) · **P** 20 → [J049](01_catalog_f.md#j049) · **P** 21 → [J048](01_catalog_f.md#j048)
- **P** 22 → [J052](01_catalog_f.md#j052) · **P** 23 → [J053](01_catalog_f.md#j053) · **P** 24 → [J051](01_catalog_f.md#j051) · **P** 25 → [J054](01_catalog_f.md#j054) · **P** 26 → [J055](01_catalog_f.md#j055)
- Вне lib · `dart:async`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="f11"></a>
## F11 · Годовой отчёт УК по дому

Файлов 3, самостоятельных библиотек 1, частей 2. [Связи области](01_matrix.md#f11).

<a id="j066"></a>
### J066 · [`lib/finance/building_year/drafts.dart`](../../lib/finance/building_year/drafts.dart)

часть · [J068](01_catalog_f.md#j068) · 102 строк · 5 объявл. · из main NW

- `function` — `_copy:3`, `_fingerprint:7`, `_validForm:50`, `_draftText:70`.
- `class` — `_DraftStore:21`.
- `part of` на строке 1 → [J068](01_catalog_f.md#j068).

<a id="j067"></a>
### J067 · [`lib/finance/building_year/guidance.dart`](../../lib/finance/building_year/guidance.dart)

часть · [J068](01_catalog_f.md#j068) · 144 строк · 9 объявл. · из main NW

- `enum` — `_Chapter:5`.
- `class` — `_Notice:21` (`StatelessWidget`).
- `var` — `_signed:58`, `_money:59`, `_quantity:67`.
- `function` — `_keyboard:69`, `_correction:85`, `_issueFor:108`.
- `typedef` — `_Issue:106`.
- `part of` на строке 1 → [J068](01_catalog_f.md#j068).

<a id="j068"></a>
### J068 · [`lib/finance/building_year/screens.dart`](../../lib/finance/building_year/screens.dart)

библиотека · 1 558 строк · 7 объявл. · из main NW

- `typedef` — `_Row:20`.
- `var` — `_base:22`, `_totals:1523`, `_labels:1524`.
- `class` — `BuildingYearScreen:24` (`ConsumerWidget`), `_Page:61` (`ConsumerStatefulWidget`), `_PageState:69` (`ConsumerState`).
- **I** 11 → [J506](01_catalog_a.md#j506) · **I** 12 → [J622](01_catalog_k.md#j622) · **I** 13 → [J070](01_catalog_f.md#j070) · **I** 14 → [J072](01_catalog_f.md#j072) · **I** 15 → [J082](01_catalog_f.md#j082) · **P** 17 → [J066](01_catalog_f.md#j066) · **P** 18 → [J067](01_catalog_f.md#j067)
- Вне lib · `crypto`, `dart:async`, `dart:convert`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`.
