# 01 · Абоненты и расчёты · B

[К инвентаризации](01_inventory_and_map.md) · [Реестр файлов](01_files.md) · [Матрица](01_matrix.md) · [Прямые импорты](01_boundary_imports.md)

Здесь собраны все файлы соответствующих функциональных областей из разных каталогов. В каждой записи указан полный путь. Идентификаторы J постоянны для этого снимка. Номер после имени обозначает строку объявления. Для класса в скобках приведён выбранный базовый тип из разрешённой иерархии Flutter, Riverpod или Drift, если он найден.

Связи указаны по строкам директив. I — import, E — export, P — part, знак + указывает на условную альтернативу. Обратная принадлежность part of указана у части. Внешние библиотеки сгруппированы по пакету. Служебные методы и поля классов в перечень верхнеуровневых объявлений не входят.

[B01 Лицевые счета и массовые изменения](#b01) · [B02 Досье, жильцы и регистрация](#b02) · [B03 Начисления, тарифы, перерасчёты и закрытие месяца](#b03) · [B04 Льготы и субсидии](#b04) · [B05 Приборы учёта и показания](#b05) · [B06 Карточка кассира и операции по ЛС](#b06) · [B07 Платёжные документы, квитанции и сверка](#b07) · [B08 QR-платежи, счета и подключение Сбера](#b08) · [B09 Задолженность и юридические дела](#b09) · [B10 Финансовый аудит начислений](#b10)

<a id="b01"></a>
## B01 · Лицевые счета и массовые изменения

Файлов 14, самостоятельных библиотек 14, частей 0. [Связи области](01_matrix.md#b01).

<a id="j274"></a>
### J274 · [`lib/repositories/offline_accounts.dart`](../../lib/repositories/offline_accounts.dart)

библиотека · 89 строк · 3 объявл. · из main NW

- `var` — `offlineAccountsProvider:6`, `offlinePendingField:14`.
- `class` — `OfflineAccounts:21`.
- **I** 2 → [J219](01_catalog_h.md#j219) · **I** 3 → [J495](01_catalog_k.md#j495) · **I** 4 → [J278](01_catalog_k.md#j278)
- Вне lib · `flutter_riverpod`.

<a id="j275"></a>
### J275 · [`lib/repositories/offline_bulk_accounts.dart`](../../lib/repositories/offline_bulk_accounts.dart)

библиотека · 220 строк · 2 объявл. · из main NW

- `var` — `offlineBulkAccountsProvider:13`.
- `class` — `OfflineBulkAccounts:26`.
- **I** 3 → [J219](01_catalog_h.md#j219) · **I** 4 → [J227](01_catalog_a.md#j227) · **I** 5 → [J248](01_catalog_k.md#j248) · **I** 6 → [J265](01_catalog_k.md#j265) · **I** 7 → [J495](01_catalog_k.md#j495) · **I** 8 → [J506](01_catalog_a.md#j506) · **I** 9 → [J598](01_catalog_k.md#j598) · **I** 10 → [J600](01_catalog_k.md#j600) · **I** 11 → [J274](01_catalog_b.md#j274)
- Вне lib · `flutter_riverpod`.

<a id="j280"></a>
### J280 · [`lib/screens/account_details_screen.dart`](../../lib/screens/account_details_screen.dart)

библиотека · 1 223 строк · 5 объявл. · из main NW

- `class` — `AccountDetailsScreen:34` (`ConsumerStatefulWidget`), `_AccountDetailsScreenState:77` (`ConsumerState`).
- `var` — `_basisTypes:55`, `_socialTypes:62`.
- `function` — `_editableBasis:68`.
- **I** 5 → [J208](01_catalog_d.md#j208) · **I** 6 → [J217](01_catalog_b.md#j217) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J447](01_catalog_k.md#j447) · **I** 9 → [J452](01_catalog_d.md#j452) · **I** 10 → [J475](01_catalog_b.md#j475) · **I** 11 → [J506](01_catalog_a.md#j506) · **I** 12 → [J519](01_catalog_k.md#j519) · **I** 13 → [J558](01_catalog_k.md#j558) · **I** 14 → [J579](01_catalog_d.md#j579)
- **I** 15 → [J610](01_catalog_k.md#j610) · **I** 16 → [J674](01_catalog_k.md#j674) · **I** 17 → [J753](01_catalog_k.md#j753) · **I** 18 → [J757](01_catalog_b.md#j757) · **I** 19 → [J758](01_catalog_b.md#j758) · **I** 20 → [J791](01_catalog_k.md#j791) · **I** 21 → [J281](01_catalog_b.md#j281) · **I** 22 → [J284](01_catalog_a.md#j284) · **I** 23 → [J407](01_catalog_b.md#j407) · **I** 24 → [J294](01_catalog_i.md#j294)
- **I** 25 → [J327](01_catalog_d.md#j327) · **I** 26 → [J404](01_catalog_b.md#j404)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j282"></a>
### J282 · [`lib/screens/account_form_screen.dart`](../../lib/screens/account_form_screen.dart)

библиотека · 2 227 строк · 5 объявл. · из main NW

- `class` — `AccountFormScreen:44` (`ConsumerStatefulWidget`), `_AccountFormScreenState:63` (`ConsumerState`), `_Option:2050`, `_AccountExtraServicesSheet:2065` (`ConsumerStatefulWidget`), `_AccountExtraServicesSheetState:2075` (`ConsumerState`).
- **I** 6 → [J219](01_catalog_h.md#j219) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J236](01_catalog_i.md#j236) · **I** 9 → [J437](01_catalog_k.md#j437) · **I** 10 → [J452](01_catalog_d.md#j452) · **I** 11 → [J482](01_catalog_h.md#j482) · **I** 12 → [J546](01_catalog_i.md#j546) · **I** 13 → [J274](01_catalog_b.md#j274) · **I** 14 → [J248](01_catalog_k.md#j248) · **I** 15 → [J265](01_catalog_k.md#j265)
- **I** 16 → [J600](01_catalog_k.md#j600) · **I** 17 → [J506](01_catalog_a.md#j506) · **I** 18 → [J519](01_catalog_k.md#j519) · **I** 19 → [J527](01_catalog_k.md#j527) · **I** 20 → [J558](01_catalog_k.md#j558) · **I** 21 → [J577](01_catalog_d.md#j577) · **I** 22 → [J579](01_catalog_d.md#j579) · **I** 23 → [J610](01_catalog_k.md#j610) · **I** 24 → [J614](01_catalog_k.md#j614) · **I** 25 → [J632](01_catalog_b.md#j632)
- **I** 26 → [J753](01_catalog_k.md#j753) · **I** 27 → [J760](01_catalog_k.md#j760) · **I** 28 → [J792](01_catalog_k.md#j792) · **I** 29 → [J280](01_catalog_b.md#j280) · **I** 30 → [J407](01_catalog_b.md#j407) · **I** 31 → [J281](01_catalog_b.md#j281) · **I** 32 → [J283](01_catalog_d.md#j283) · **I** 33 → [J284](01_catalog_a.md#j284) · **I** 34 → [J294](01_catalog_i.md#j294) · **I** 35 → [J313](01_catalog_b.md#j313)
- **I** 36 → [J404](01_catalog_b.md#j404) · **I** 37 → [J578](01_catalog_d.md#j578)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j285"></a>
### J285 · [`lib/screens/accounts_bulk_screen.dart`](../../lib/screens/accounts_bulk_screen.dart)

библиотека · 1 192 строк · 7 объявл. · из main NW

- `enum` — `_Source:27`.
- `var` — `_entranceNotSet:31`, `_characteristicAuto:32`, `_numberPresets:1186`.
- `class` — `AccountsBulkScreen:39` (`ConsumerStatefulWidget`), `_AccountsBulkScreenState:53` (`ConsumerState`), `_NumberPreset:1177`.
- **I** 7 → [J208](01_catalog_d.md#j208) · **I** 8 → [J212](01_catalog_d.md#j212) · **I** 9 → [J227](01_catalog_a.md#j227) · **I** 10 → [J425](01_catalog_b.md#j425) · **I** 11 → [J437](01_catalog_k.md#j437) · **I** 12 → [J452](01_catalog_d.md#j452) · **I** 13 → [J506](01_catalog_a.md#j506) · **I** 14 → [J519](01_catalog_k.md#j519) · **I** 15 → [J558](01_catalog_k.md#j558) · **I** 16 → [J610](01_catalog_k.md#j610)
- **I** 17 → [J577](01_catalog_d.md#j577) · **I** 18 → [J579](01_catalog_d.md#j579) · **I** 19 → [J621](01_catalog_k.md#j621) · **I** 20 → [J600](01_catalog_k.md#j600) · **I** 21 → [J675](01_catalog_k.md#j675) · **I** 22 → [J684](01_catalog_b.md#j684) · **I** 23 → [J753](01_catalog_k.md#j753) · **I** 24 → [J810](01_catalog_d.md#j810)
- Вне lib · `dio`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j286"></a>
### J286 · [`lib/screens/accounts_list_screen.dart`](../../lib/screens/accounts_list_screen.dart)

библиотека · 2 123 строк · 5 объявл. · из main NW

- `class` — `AccountsListScreen:52` (`ConsumerStatefulWidget`), `_AccountsListScreenState:62` (`ConsumerState`), `_FilterChipsStrip:2079` (`StatefulWidget`), `_FilterChipsStripState:2088` (`State`).
- `function` — `_formatArea:2119`.
- **I** 5 → [J217](01_catalog_b.md#j217) · **I** 6 → [J219](01_catalog_h.md#j219) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J482](01_catalog_h.md#j482) · **I** 9 → [J274](01_catalog_b.md#j274) · **I** 10 → [J248](01_catalog_k.md#j248) · **I** 11 → [J265](01_catalog_k.md#j265) · **I** 12 → [J267](01_catalog_k.md#j267) · **I** 13 → [J600](01_catalog_k.md#j600) · **I** 14 → [J506](01_catalog_a.md#j506)
- **I** 15 → [J519](01_catalog_k.md#j519) · **I** 16 → [J538](01_catalog_k.md#j538) · **I** 17 → [J541](01_catalog_k.md#j541) · **I** 18 → [J543](01_catalog_a.md#j543) · **I** 19 → [J208](01_catalog_d.md#j208) · **I** 20 → [J437](01_catalog_k.md#j437) · **I** 21 → [J717](01_catalog_h.md#j717) · **I** 22 → [J452](01_catalog_d.md#j452) · **I** 23 → [J493](01_catalog_k.md#j493) · **I** 24 → [J558](01_catalog_k.md#j558)
- **I** 25 → [J572](01_catalog_k.md#j572) · **I** 26 → [J577](01_catalog_d.md#j577) · **I** 27 → [J598](01_catalog_k.md#j598) · **I** 28 → [J609](01_catalog_k.md#j609) · **I** 29 → [J610](01_catalog_k.md#j610) · **I** 30 → [J632](01_catalog_b.md#j632) · **I** 31 → [J666](01_catalog_b.md#j666) · **I** 32 → [J753](01_catalog_k.md#j753) · **I** 33 → [J757](01_catalog_b.md#j757) · **I** 34 → [J758](01_catalog_b.md#j758)
- **I** 35 → [J779](01_catalog_k.md#j779) · **I** 36 → [J792](01_catalog_k.md#j792) · **I** 37 → [J812](01_catalog_k.md#j812) · **I** 38 → [J281](01_catalog_b.md#j281) · **I** 39 → [J282](01_catalog_b.md#j282) · **I** 40 → [J285](01_catalog_b.md#j285) · **I** 41 → [J283](01_catalog_d.md#j283) · **I** 42 → [J354](01_catalog_b.md#j354) · **I** 43 → [J294](01_catalog_i.md#j294) · **I** 44 → [J322](01_catalog_b.md#j322)
- **I** 45 → [J325](01_catalog_d.md#j325) · **I** 46 → [J360](01_catalog_b.md#j360) · **I** 47 → [J570](01_catalog_h.md#j570) · **I** 48 → [J578](01_catalog_d.md#j578)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j287"></a>
### J287 · [`lib/screens/accounts_mass_screen.dart`](../../lib/screens/accounts_mass_screen.dart)

библиотека · 2 259 строк · 7 объявл. · из main NW

- `enum` — `_Mode:31`, `_Preset:2197`.
- `class` — `AccountsMassScreen:55` (`ConsumerStatefulWidget`), `_AccountsMassScreenState:63` (`ConsumerState`), `_BulkHousePicker:2203` (`StatefulWidget`), `_BulkHousePickerState:2211` (`State`).
- `var` — `groupsExpandedByDefault:2201`.
- **I** 9 → [J212](01_catalog_d.md#j212) · **I** 10 → [J227](01_catalog_a.md#j227) · **I** 11 → [J425](01_catalog_b.md#j425) · **I** 12 → [J447](01_catalog_k.md#j447) · **I** 13 → [J506](01_catalog_a.md#j506) · **I** 14 → [J527](01_catalog_k.md#j527) · **I** 15 → [J543](01_catalog_a.md#j543) · **I** 16 → [J570](01_catalog_h.md#j570) · **I** 17 → [J558](01_catalog_k.md#j558) · **I** 18 → [J609](01_catalog_k.md#j609)
- **I** 19 → [J610](01_catalog_k.md#j610) · **I** 20 → [J577](01_catalog_d.md#j577) · **I** 21 → [J621](01_catalog_k.md#j621) · **I** 22 → [J600](01_catalog_k.md#j600) · **I** 23 → [J675](01_catalog_k.md#j675) · **I** 24 → [J684](01_catalog_b.md#j684) · **I** 25 → [J712](01_catalog_h.md#j712) · **I** 26 → [J753](01_catalog_k.md#j753) · **I** 27 → [J810](01_catalog_d.md#j810) · **I** 28 → [J332](01_catalog_d.md#j332)
- Вне lib · `dart:async`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j354"></a>
### J354 · [`lib/screens/off_balance_screen.dart`](../../lib/screens/off_balance_screen.dart)

библиотека · 1 329 строк · 2 объявл. · из main NW

- `class` — `OffBalanceScreen:35` (`ConsumerStatefulWidget`), `_OffBalanceScreenState:47` (`ConsumerState`).
- **I** 5 → [J219](01_catalog_h.md#j219) · **I** 6 → [J227](01_catalog_a.md#j227) · **I** 7 → [J248](01_catalog_k.md#j248) · **I** 8 → [J437](01_catalog_k.md#j437) · **I** 9 → [J717](01_catalog_h.md#j717) · **I** 10 → [J716](01_catalog_h.md#j716) · **I** 11 → [J438](01_catalog_h.md#j438) · **I** 12 → [J482](01_catalog_h.md#j482) · **I** 13 → [J506](01_catalog_a.md#j506) · **I** 14 → [J543](01_catalog_a.md#j543)
- **I** 15 → [J558](01_catalog_k.md#j558) · **I** 16 → [J572](01_catalog_k.md#j572) · **I** 17 → [J597](01_catalog_k.md#j597) · **I** 18 → [J600](01_catalog_k.md#j600) · **I** 19 → [J610](01_catalog_k.md#j610) · **I** 20 → [J753](01_catalog_k.md#j753) · **I** 21 → [J813](01_catalog_k.md#j813) · **I** 22 → [J280](01_catalog_b.md#j280) · **I** 23 → [J313](01_catalog_b.md#j313) · **I** 24 → [J570](01_catalog_h.md#j570)
- **I** 25 → [J585](01_catalog_h.md#j585)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j425"></a>
### J425 · [`lib/services/accounts_bulk_service.dart`](../../lib/services/accounts_bulk_service.dart)

библиотека · 721 строк · 11 объявл. · из main NW

- `var` — `accountsBulkServiceProvider:21`.
- `class` — `BulkHouse:26`, `BulkResult:82`, `BulkHouseResult:166`, `TemplateField:203`, `ParsedApartments:230`, `HousesInfo:286`, `ClearResult:294`, `DedupeResult:330`, `BulkReplaceUnsupported:363`, `AccountsBulkService:373`.
- **I** 9 → [J212](01_catalog_d.md#j212) · **I** 10 → [J275](01_catalog_b.md#j275) · **I** 11 → [J587](01_catalog_d.md#j587) · **I** 12 → [J615](01_catalog_k.md#j615) · **I** 13 → [J621](01_catalog_k.md#j621) · **I** 14 → [J437](01_catalog_k.md#j437)
- Вне lib · `dart:typed_data`, `dio`, `flutter_riverpod`, `path`, `path_provider`, `universal_io`.

<a id="j632"></a>
### J632 · [`lib/widgets/account_phone_dialog.dart`](../../lib/widgets/account_phone_dialog.dart)

библиотека · 1 301 строк · 9 объявл. · из main NW

- `var` — `gisApplicantPhoneHint:13`, `gisOwnerMatchHint:15`.
- `class` — `AccountPhoneEditResult:22`, `_AccountExtraPhoneEditorDialog:52` (`StatefulWidget`), `_AccountExtraPhoneEditorDialogState:68` (`State`), `_AccountPhoneDialog:620` (`StatefulWidget`), `_AccountPhoneDialogState:637` (`State`).
- `function` — `showAccountExtraPhoneEditorDialog:36`, `showAccountPhoneDialog:602`.
- **I** 5 → [J236](01_catalog_i.md#j236) · **I** 6 → [J546](01_catalog_i.md#j546) · **I** 7 → [J614](01_catalog_k.md#j614) · **I** 8 → [J753](01_catalog_k.md#j753) · **E** 10 → [J614](01_catalog_k.md#j614)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j633"></a>
### J633 · [`lib/widgets/account_update_options_card.dart`](../../lib/widgets/account_update_options_card.dart)

библиотека · 164 строк · 1 объявл. · из main —

- `class` — `AccountUpdateOptionsCard:14` (`StatelessWidget`).
- **I** 2 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j666"></a>
### J666 · [`lib/widgets/bulk_fields_sheet.dart`](../../lib/widgets/bulk_fields_sheet.dart)

библиотека · 635 строк · 7 объявл. · из main NW

- `class` — `BulkField:13`.
- `typedef` — `BulkSubmit:70`.
- `function` — `showBulkFieldsSheet:82`, `_showBulkYearPicker:341`, `_fieldRow:416`, `_resultCard:572`, `_message:620`.
- **I** 3 → [J558](01_catalog_k.md#j558) · **I** 4 → [J579](01_catalog_d.md#j579) · **I** 5 → [J753](01_catalog_k.md#j753)
- Вне lib · `dio`, `flutter`.

<a id="j684"></a>
### J684 · [`lib/widgets/field_update_policy_card.dart`](../../lib/widgets/field_update_policy_card.dart)

библиотека · 623 строк · 7 объявл. · из main NW

- `class` — `FieldUpdatePolicyCard:14` (`StatelessWidget`), `_EntityPolicySection:264` (`StatelessWidget`), `_GroupPolicyBlock:344` (`StatelessWidget`), `_FieldPolicyRow:423` (`StatelessWidget`), `_ModeTriToggle:494` (`StatelessWidget`), `_SaveProfileDialog:580` (`StatefulWidget`), `_SaveProfileDialogState:587` (`State`).
- **I** 3 → [J212](01_catalog_d.md#j212) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j775"></a>
### J775 · [`lib/widgets/missing_house_policy_card.dart`](../../lib/widgets/missing_house_policy_card.dart)

библиотека · 252 строк · 2 объявл. · из main NW

- `class` — `BoilerHouseOption:8`, `MissingHousePolicyCard:21` (`StatelessWidget`).
- **I** 3 → [J212](01_catalog_d.md#j212) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="b02"></a>
## B02 · Досье, жильцы и регистрация

Файлов 11, самостоятельных библиотек 11, частей 0. [Связи области](01_matrix.md#b02).

<a id="j190"></a>
### J190 · [`lib/models/account_dossier_360_models.dart`](../../lib/models/account_dossier_360_models.dart)

библиотека · 647 строк · 13 объявл. · из main NW

- `class` — `AccountDossier360Response:4`, `PossibleOtherResidentItem:47`, `Account360Header:82`, `Account360ResidentProfile:171`, `Account360MonthRow:252`, `Account360PaymentItem:287`, `Account360PaymentDiscipline:316`, `Account360ThemeCount:378`, `Account360AppealsSummary:392`, `Account360AppealItem:448`, `Account360TimelineItem:537`, `Account360OrgActions:566`.
- `class` — `GisAppealsEnrichResult:618`.
- **I** 1 → [J555](01_catalog_k.md#j555) · **I** 2 → [J236](01_catalog_i.md#j236)

<a id="j233"></a>
### J233 · [`lib/models/resident_dossier_models.dart`](../../lib/models/resident_dossier_models.dart)

библиотека · 454 строк · 14 объявл. · из main NW

- `class` — `DossierCodeLabel:4`, `DossierAccountBrief:82`, `ResidentDossierProfile:113`, `ResidentDocumentItem:236`, `DossierCompleteness:295`, `ResidentDossierBundle:324`, `DossierQueueItem:382`, `DossierQueuePage:424`.
- `var` — `kDefaultDocTypes:15`, `kDefaultOwnershipTypes:27`.
- `function` — `dossierReviewStatusLabel:34`, `dossierReviewStatusColor:47`, `docStatusLabel:60`, `docStatusColor:71`.
- **I** 2 → [J555](01_catalog_k.md#j555)
- Вне lib · `flutter`.

<a id="j268"></a>
### J268 · [`lib/providers/resident_registration_providers.dart`](../../lib/providers/resident_registration_providers.dart)

библиотека · 33 строк · 1 объявл. · из main NW

- `var` — `pendingResidentRegistrationsCountProvider:10`.
- **I** 3 → [J437](01_catalog_k.md#j437) · **I** 4 → [J519](01_catalog_k.md#j519) · **I** 5 → [J543](01_catalog_a.md#j543)
- Вне lib · `flutter_riverpod`.

<a id="j281"></a>
### J281 · [`lib/screens/account_dossier_360_screen.dart`](../../lib/screens/account_dossier_360_screen.dart)

библиотека · 1 786 строк · 2 объявл. · из main NW

- `class` — `AccountDossier360Screen:23` (`ConsumerStatefulWidget`), `_AccountDossier360ScreenState:40` (`ConsumerState`).
- **I** 6 → [J190](01_catalog_b.md#j190) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J424](01_catalog_b.md#j424) · **I** 9 → [J506](01_catalog_a.md#j506) · **I** 10 → [J519](01_catalog_k.md#j519) · **I** 11 → [J610](01_catalog_k.md#j610) · **I** 12 → [J558](01_catalog_k.md#j558) · **I** 13 → [J632](01_catalog_b.md#j632) · **I** 14 → [J753](01_catalog_k.md#j753) · **I** 15 → [J337](01_catalog_i.md#j337)
- **I** 16 → [J404](01_catalog_b.md#j404)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j322"></a>
### J322 · [`lib/screens/dossier_review_queue_screen.dart`](../../lib/screens/dossier_review_queue_screen.dart)

библиотека · 368 строк · 2 объявл. · из main NW

- `class` — `DossierReviewQueueScreen:14` (`ConsumerStatefulWidget`), `_DossierReviewQueueScreenState:22` (`ConsumerState`).
- **I** 6 → [J233](01_catalog_b.md#j233) · **I** 7 → [J528](01_catalog_b.md#j528) · **I** 8 → [J558](01_catalog_k.md#j558) · **I** 9 → [J610](01_catalog_k.md#j610) · **I** 10 → [J753](01_catalog_k.md#j753) · **I** 11 → [J404](01_catalog_b.md#j404)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j404"></a>
### J404 · [`lib/screens/resident_dossier_screen.dart`](../../lib/screens/resident_dossier_screen.dart)

библиотека · 1 645 строк · 2 объявл. · из main NW

- `class` — `ResidentDossierScreen:23` (`ConsumerStatefulWidget`), `_ResidentDossierScreenState:38` (`ConsumerState`).
- **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J233](01_catalog_b.md#j233) · **I** 9 → [J506](01_catalog_a.md#j506) · **I** 10 → [J519](01_catalog_k.md#j519) · **I** 11 → [J528](01_catalog_b.md#j528) · **I** 12 → [J558](01_catalog_k.md#j558) · **I** 13 → [J572](01_catalog_k.md#j572) · **I** 14 → [J571](01_catalog_b.md#j571) · **I** 15 → [J610](01_catalog_k.md#j610) · **I** 16 → [J753](01_catalog_k.md#j753)
- **I** 17 → [J760](01_catalog_k.md#j760) · **I** 18 → [J791](01_catalog_k.md#j791) · **I** 19 → [J281](01_catalog_b.md#j281) · **I** 20 → [J294](01_catalog_i.md#j294)
- Вне lib · `dart:typed_data`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j405"></a>
### J405 · [`lib/screens/residents_management_screen.dart`](../../lib/screens/residents_management_screen.dart)

библиотека · 1 524 строк · 2 объявл. · из main NW

- `class` — `ResidentsManagementScreen:19` (`ConsumerStatefulWidget`), `_ResidentsManagementScreenState:32` (`ConsumerState`).
- **I** 4 → [J217](01_catalog_b.md#j217) · **I** 5 → [J227](01_catalog_a.md#j227) · **I** 6 → [J268](01_catalog_b.md#j268) · **I** 7 → [J437](01_catalog_k.md#j437) · **I** 8 → [J506](01_catalog_a.md#j506) · **I** 9 → [J558](01_catalog_k.md#j558) · **I** 10 → [J610](01_catalog_k.md#j610) · **I** 11 → [J614](01_catalog_k.md#j614) · **I** 12 → [J676](01_catalog_a.md#j676) · **I** 13 → [J753](01_catalog_k.md#j753)
- **I** 14 → [J757](01_catalog_b.md#j757) · **I** 15 → [J758](01_catalog_b.md#j758) · **I** 16 → [J811](01_catalog_b.md#j811)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j424"></a>
### J424 · [`lib/services/account_dossier_360_service.dart`](../../lib/services/account_dossier_360_service.dart)

библиотека · 83 строк · 3 объявл. · из main NW

- `class` — `AccountDossier360Service:12`.
- `function` — `gisAppealsEnrichError:69`.
- `var` — `accountDossier360ServiceProvider:80`.
- **I** 4 → [J190](01_catalog_b.md#j190) · **I** 5 → [J598](01_catalog_k.md#j598) · **I** 6 → [J437](01_catalog_k.md#j437) · **I** 7 → [J493](01_catalog_k.md#j493) · **I** 8 → [J522](01_catalog_k.md#j522) · **I** 9 → [J530](01_catalog_k.md#j530) · **I** 10 → [J543](01_catalog_a.md#j543)
- Вне lib · `dio`, `flutter_riverpod`.

<a id="j528"></a>
### J528 · [`lib/services/resident_dossier_service.dart`](../../lib/services/resident_dossier_service.dart)

библиотека · 149 строк · 3 объявл. · из main NW

- `class` — `ResidentDossierService:11`.
- `var` — `residentDossierServiceProvider:126`, `pendingDossiersCountProvider:131`.
- **I** 6 → [J233](01_catalog_b.md#j233) · **I** 7 → [J437](01_catalog_k.md#j437) · **I** 8 → [J519](01_catalog_k.md#j519) · **I** 9 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:typed_data`, `dio`, `flutter_riverpod`.

<a id="j571"></a>
### J571 · [`lib/utils/dossier_validators.dart`](../../lib/utils/dossier_validators.dart)

библиотека · 123 строк · 1 объявл. · из main NW

- `class` — `DossierValidators:5`.

<a id="j811"></a>
### J811 · [`lib/widgets/resident_form_sheet.dart`](../../lib/widgets/resident_form_sheet.dart)

библиотека · 1 666 строк · 10 объявл. · из main NW

- `function` — `showResidentFormSheet:19`, `_showSearchablePickerSheet:1490`.
- `class` — `ResidentFormSheet:32` (`ConsumerStatefulWidget`), `_ResidentFormSheetState:43` (`ConsumerState`), `_ResidentSectionLabel:1295` (`StatelessWidget`), `_ResidentFormCard:1352` (`StatelessWidget`), `_ResidentFormDivider:1380` (`StatelessWidget`), `_ResidentFormInput:1399` (`StatelessWidget`), `_SearchablePickerSheet:1521` (`StatefulWidget`), `_SearchablePickerSheetState:1549` (`State`).
- **I** 6 → [J437](01_catalog_k.md#j437) · **I** 7 → [J519](01_catalog_k.md#j519) · **I** 8 → [J558](01_catalog_k.md#j558) · **I** 9 → [J614](01_catalog_k.md#j614) · **I** 10 → [J676](01_catalog_a.md#j676) · **I** 11 → [J753](01_catalog_k.md#j753) · **I** 12 → [J760](01_catalog_k.md#j760) · **I** 13 → [J570](01_catalog_h.md#j570) · **I** 14 → [J679](01_catalog_b.md#j679)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="b03"></a>
## B03 · Начисления, тарифы, перерасчёты и закрытие месяца

Файлов 18, самостоятельных библиотек 18, частей 0. [Связи области](01_matrix.md#b03).

<a id="j296"></a>
### J296 · [`lib/screens/archives_screen.dart`](../../lib/screens/archives_screen.dart)

библиотека · 665 строк · 4 объявл. · из main NW

- `class` — `ArchivesScreen:15` (`ConsumerStatefulWidget`), `_ArchivesScreenState:22` (`ConsumerState`), `_PeriodDetailSheet:330` (`StatefulWidget`), `_PeriodDetailSheetState:345` (`State`).
- **I** 5 → [J437](01_catalog_k.md#j437) · **I** 6 → [J447](01_catalog_k.md#j447) · **I** 7 → [J558](01_catalog_k.md#j558) · **I** 8 → [J572](01_catalog_k.md#j572) · **I** 9 → [J597](01_catalog_k.md#j597) · **I** 10 → [J610](01_catalog_k.md#j610) · **I** 11 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:typed_data`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j300"></a>
### J300 · [`lib/screens/billing_screen.dart`](../../lib/screens/billing_screen.dart)

библиотека · 2 763 строк · 4 объявл. · из main NW

- `typedef` — `_PreviewSummary:31`.
- `enum` — `_CloseAction:35`.
- `class` — `BillingScreen:40` (`ConsumerStatefulWidget`), `_BillingScreenState:47` (`ConsumerState`).
- **I** 7 → [J219](01_catalog_h.md#j219) · **I** 8 → [J437](01_catalog_k.md#j437) · **I** 9 → [J486](01_catalog_b.md#j486) · **I** 10 → [J529](01_catalog_b.md#j529) · **I** 11 → [J543](01_catalog_a.md#j543) · **I** 12 → [J284](01_catalog_a.md#j284) · **I** 13 → [J315](01_catalog_b.md#j315) · **I** 14 → [J353](01_catalog_b.md#j353) · **I** 15 → [J248](01_catalog_k.md#j248) · **I** 16 → [J355](01_catalog_b.md#j355)
- **I** 17 → [J558](01_catalog_k.md#j558) · **I** 18 → [J572](01_catalog_k.md#j572) · **I** 19 → [J610](01_catalog_k.md#j610) · **I** 20 → [J667](01_catalog_b.md#j667) · **I** 21 → [J677](01_catalog_b.md#j677) · **I** 22 → [J717](01_catalog_h.md#j717) · **I** 23 → [J716](01_catalog_h.md#j716) · **I** 24 → [J674](01_catalog_k.md#j674) · **I** 25 → [J753](01_catalog_k.md#j753) · **I** 26 → [J777](01_catalog_k.md#j777)
- **I** 27 → [J815](01_catalog_b.md#j815) · **I** 28 → [J585](01_catalog_h.md#j585)
- Вне lib · `dart:async`, `dart:convert`, `dio`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j315"></a>
### J315 · [`lib/screens/charge_preview_screen.dart`](../../lib/screens/charge_preview_screen.dart)

библиотека · 460 строк · 2 объявл. · из main NW

- `class` — `ChargePreviewScreen:22` (`ConsumerStatefulWidget`), `_ChargePreviewScreenState:38` (`ConsumerState`).
- **I** 4 → [J223](01_catalog_b.md#j223) · **I** 5 → [J227](01_catalog_a.md#j227) · **I** 6 → [J248](01_catalog_k.md#j248) · **I** 7 → [J437](01_catalog_k.md#j437) · **I** 8 → [J506](01_catalog_a.md#j506) · **I** 9 → [J529](01_catalog_b.md#j529) · **I** 10 → [J558](01_catalog_k.md#j558) · **I** 11 → [J572](01_catalog_k.md#j572) · **I** 12 → [J610](01_catalog_k.md#j610) · **I** 13 → [J668](01_catalog_b.md#j668)
- **I** 14 → [J753](01_catalog_k.md#j753) · **I** 15 → [J777](01_catalog_k.md#j777) · **I** 16 → [J815](01_catalog_b.md#j815) · **I** 17 → [J284](01_catalog_a.md#j284) · **I** 18 → [J280](01_catalog_b.md#j280) · **I** 19 → [J350](01_catalog_b.md#j350)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j324"></a>
### J324 · [`lib/screens/extra_services_screen.dart`](../../lib/screens/extra_services_screen.dart)

библиотека · 980 строк · 4 объявл. · из main NW

- `class` — `ExtraServicesScreen:19` (`ConsumerStatefulWidget`), `_ExtraServicesScreenState:27` (`ConsumerState`), `_SubscribersSheet:613` (`ConsumerStatefulWidget`), `_SubscribersSheetState:622` (`ConsumerState`).
- **I** 3 → [J437](01_catalog_k.md#j437) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J572](01_catalog_k.md#j572) · **I** 6 → [J598](01_catalog_k.md#j598) · **I** 7 → [J600](01_catalog_k.md#j600) · **I** 8 → [J609](01_catalog_k.md#j609) · **I** 9 → [J610](01_catalog_k.md#j610) · **I** 10 → [J717](01_catalog_h.md#j717) · **I** 11 → [J674](01_catalog_k.md#j674) · **I** 12 → [J753](01_catalog_k.md#j753)
- **I** 13 → [J759](01_catalog_b.md#j759) · **I** 14 → [J760](01_catalog_k.md#j760) · **I** 15 → [J679](01_catalog_b.md#j679)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j353"></a>
### J353 · [`lib/screens/month_readiness_screen.dart`](../../lib/screens/month_readiness_screen.dart)

библиотека · 521 строк · 3 объявл. · из main NW

- `class` — `MonthReadinessScreen:24` (`ConsumerStatefulWidget`), `_MonthReadinessState:42` (`ConsumerState`).
- `enum` — `_Section:40`.
- **I** 5 → [J223](01_catalog_b.md#j223) · **I** 6 → [J227](01_catalog_a.md#j227) · **I** 7 → [J248](01_catalog_k.md#j248) · **I** 8 → [J437](01_catalog_k.md#j437) · **I** 9 → [J482](01_catalog_h.md#j482) · **I** 10 → [J486](01_catalog_b.md#j486) · **I** 11 → [J506](01_catalog_a.md#j506) · **I** 12 → [J529](01_catalog_b.md#j529) · **I** 13 → [J543](01_catalog_a.md#j543) · **I** 14 → [J558](01_catalog_k.md#j558)
- **I** 15 → [J572](01_catalog_k.md#j572) · **I** 16 → [J610](01_catalog_k.md#j610) · **I** 17 → [J753](01_catalog_k.md#j753) · **I** 18 → [J280](01_catalog_b.md#j280) · **I** 19 → [J283](01_catalog_d.md#j283) · **I** 20 → [J313](01_catalog_b.md#j313) · **I** 21 → [J351](01_catalog_b.md#j351) · **I** 22 → [J407](01_catalog_b.md#j407)
- Вне lib · `flutter`, `flutter_riverpod`, `intl`.

<a id="j355"></a>
### J355 · [`lib/screens/offline_billing_dialog.dart`](../../lib/screens/offline_billing_dialog.dart)

библиотека · 153 строк · 2 объявл. · из main NW

- `function` — `_formatCents:13`, `showOfflineBillingDialog:17`.
- **I** 4 → [J227](01_catalog_a.md#j227) · **I** 5 → [J265](01_catalog_k.md#j265) · **I** 6 → [J276](01_catalog_k.md#j276) · **I** 7 → [J490](01_catalog_b.md#j490) · **I** 8 → [J495](01_catalog_k.md#j495) · **I** 9 → [J506](01_catalog_a.md#j506) · **I** 10 → [J572](01_catalog_k.md#j572) · **I** 11 → [J596](01_catalog_b.md#j596)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j406"></a>
### J406 · [`lib/screens/resource_rule_form.dart`](../../lib/screens/resource_rule_form.dart)

библиотека · 629 строк · 10 объявл. · из main NW

- `var` — `resourceRuleKinds:19`, `ownerRuleLabels:24`, `currentGapLabels:30`, `_fixedResources:38`, `_extraResources:45`, `_bases:46`, `houseModeLabels:52`.
- `function` — `billingUnit:59`.
- `class` — `ResourceRuleForm:64` (`ConsumerStatefulWidget`), `_ResourceRuleFormState:81` (`ConsumerState`).
- **I** 4 → [J223](01_catalog_b.md#j223) · **I** 5 → [J227](01_catalog_a.md#j227) · **I** 6 → [J248](01_catalog_k.md#j248) · **I** 7 → [J437](01_catalog_k.md#j437) · **I** 8 → [J506](01_catalog_a.md#j506) · **I** 9 → [J529](01_catalog_b.md#j529) · **I** 10 → [J543](01_catalog_a.md#j543) · **I** 11 → [J558](01_catalog_k.md#j558) · **I** 12 → [J572](01_catalog_k.md#j572) · **I** 13 → [J596](01_catalog_b.md#j596)
- **I** 14 → [J717](01_catalog_h.md#j717) · **I** 15 → [J753](01_catalog_k.md#j753) · **I** 16 → [J777](01_catalog_k.md#j777) · **I** 17 → [J284](01_catalog_a.md#j284)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j407"></a>
### J407 · [`lib/screens/resource_rules_screen.dart`](../../lib/screens/resource_rules_screen.dart)

библиотека · 356 строк · 2 объявл. · из main NW

- `class` — `ResourceRulesScreen:19` (`ConsumerStatefulWidget`), `_ResourceRulesScreenState:29` (`ConsumerState`).
- **I** 4 → [J227](01_catalog_a.md#j227) · **I** 5 → [J248](01_catalog_k.md#j248) · **I** 6 → [J437](01_catalog_k.md#j437) · **I** 7 → [J506](01_catalog_a.md#j506) · **I** 8 → [J529](01_catalog_b.md#j529) · **I** 9 → [J543](01_catalog_a.md#j543) · **I** 10 → [J558](01_catalog_k.md#j558) · **I** 11 → [J572](01_catalog_k.md#j572) · **I** 12 → [J610](01_catalog_k.md#j610) · **I** 13 → [J668](01_catalog_b.md#j668)
- **I** 14 → [J753](01_catalog_k.md#j753) · **I** 15 → [J777](01_catalog_k.md#j777) · **I** 16 → [J284](01_catalog_a.md#j284) · **I** 17 → [J406](01_catalog_b.md#j406)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j417"></a>
### J417 · [`lib/screens/tariffs_screen.dart`](../../lib/screens/tariffs_screen.dart)

библиотека · 1 447 строк · 3 объявл. · из main NW

- `class` — `TariffsScreen:27` (`ConsumerStatefulWidget`), `_TariffsScreenState:34` (`ConsumerState`), `_IsoDisplayDateController:1430` (`ChangeNotifier`).
- **I** 4 → [J219](01_catalog_h.md#j219) · **I** 5 → [J529](01_catalog_b.md#j529) · **I** 6 → [J284](01_catalog_a.md#j284) · **I** 7 → [J407](01_catalog_b.md#j407) · **I** 8 → [J437](01_catalog_k.md#j437) · **I** 9 → [J555](01_catalog_k.md#j555) · **I** 10 → [J558](01_catalog_k.md#j558) · **I** 11 → [J560](01_catalog_b.md#j560) · **I** 12 → [J600](01_catalog_k.md#j600) · **I** 13 → [J618](01_catalog_b.md#j618)
- **I** 14 → [J572](01_catalog_k.md#j572) · **I** 15 → [J609](01_catalog_k.md#j609) · **I** 16 → [J610](01_catalog_k.md#j610) · **I** 17 → [J717](01_catalog_h.md#j717) · **I** 18 → [J716](01_catalog_h.md#j716) · **I** 19 → [J674](01_catalog_k.md#j674) · **I** 20 → [J753](01_catalog_k.md#j753) · **I** 21 → [J759](01_catalog_b.md#j759) · **I** 22 → [J760](01_catalog_k.md#j760) · **I** 23 → [J585](01_catalog_h.md#j585)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j486"></a>
### J486 · [`lib/services/month_readiness.dart`](../../lib/services/month_readiness.dart)

библиотека · 81 строк · 1 объявл. · из main NW

- `class` — `MonthReadiness:9`.
- **I** 3 → [J493](01_catalog_k.md#j493) · **I** 4 → [J529](01_catalog_b.md#j529) · **I** 5 → [J530](01_catalog_k.md#j530) · **I** 6 → [J543](01_catalog_a.md#j543)
- Вне lib · `dio`.

<a id="j490"></a>
### J490 · [`lib/services/offline_billing.dart`](../../lib/services/offline_billing.dart)

библиотека · 234 строк · 2 объявл. · из main NW

- `typedef` — `_Row:9`.
- `class` — `OfflineBilling:13`.
- **I** 4 → [J227](01_catalog_a.md#j227) · **I** 5 → [J276](01_catalog_k.md#j276) · **I** 6 → [J596](01_catalog_b.md#j596) · **I** 7 → [J495](01_catalog_k.md#j495)
- Вне lib · `dart:convert`, `drift`.

<a id="j491"></a>
### J491 · [`lib/services/offline_billing_history.dart`](../../lib/services/offline_billing_history.dart)

библиотека · 264 строк · 2 объявл. · из main NW

- `typedef` — `_Row:7`.
- `class` — `OfflineBillingHistory:11`.
- **I** 4 → [J597](01_catalog_k.md#j597) · **I** 5 → [J495](01_catalog_k.md#j495)
- Вне lib · `dart:convert`, `dart:math`, `drift`.

<a id="j529"></a>
### J529 · [`lib/services/resource_billing_service.dart`](../../lib/services/resource_billing_service.dart)

библиотека · 268 строк · 11 объявл. · из main NW

- `typedef` — `BillingRow:9`.
- `var` — `basicBillingServices:11`, `billingPolicyLabels:20`.
- `function` — `billingModeLabel:27`, `billingNumber:38`, `billingRows:46`, `billingDetails:50`, `billingDate:58`, `billingSelection:60`.
- `class` — `ChargePreview:79`, `ResourceBillingService:131`.
- **I** 4 → [J596](01_catalog_b.md#j596) · **I** 5 → [J493](01_catalog_k.md#j493) · **I** 6 → [J530](01_catalog_k.md#j530) · **I** 7 → [J543](01_catalog_a.md#j543)
- Вне lib · `dio`, `uuid`.

<a id="j560"></a>
### J560 · [`lib/utils/billing_input.dart`](../../lib/utils/billing_input.dart)

библиотека · 53 строк · 9 объявл. · из main NW

- `var` — `_decimal:7`, `_integer:10`.
- `function` — `billingDecimal:12`, `billingPositiveInt:18`, `validateBillingCount:25`, `validateBillingAmount:28`, `validateBillingPercent:32`, `validateBillingDates:37`, `validateBillingForm:43`.
- **I** 3 → [J597](01_catalog_k.md#j597)
- Вне lib · `flutter`.

<a id="j618"></a>
### J618 · [`lib/utils/tariff_rates.dart`](../../lib/utils/tariff_rates.dart)

библиотека · 127 строк · 9 объявл. · из main NW

- `var` — `tariffMonthShortNames:4`, `tariffMonthNames:19`.
- `function` — `parseMonthlyRates:36`, `serializeMonthlyRates:53`, `resolveTariffRate:69`, `meanMonthlyRate:83`, `formatTariffRateCompact:90`, `formatTariffHeadline:97`, `sortedMonthlyRateEntries:116`.

<a id="j668"></a>
### J668 · [`lib/widgets/charge_breakdown.dart`](../../lib/widgets/charge_breakdown.dart)

библиотека · 420 строк · 6 объявл. · из main NW

- `function` — `chargeLabel:12`, `chargeMode:19`, `showChargeBreakdown:148`.
- `class` — `ChargeBreakdownCard:27` (`StatelessWidget`), `_ChargeBreakdownDialog:176` (`StatefulWidget`), `_ChargeBreakdownDialogState:191` (`State`).
- **I** 4 → [J223](01_catalog_b.md#j223) · **I** 5 → [J437](01_catalog_k.md#j437) · **I** 6 → [J529](01_catalog_b.md#j529) · **I** 7 → [J558](01_catalog_k.md#j558) · **I** 8 → [J572](01_catalog_k.md#j572) · **I** 9 → [J596](01_catalog_b.md#j596) · **I** 10 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j759"></a>
### J759 · [`lib/widgets/live_billing_form.dart`](../../lib/widgets/live_billing_form.dart)

библиотека · 85 строк · 2 объявл. · из main NW

- `class` — `LiveBillingForm:11` (`ConsumerStatefulWidget`), `_LiveBillingFormState:36` (`ConsumerState`).
- **I** 4 → [J437](01_catalog_k.md#j437) · **I** 5 → [J519](01_catalog_k.md#j519) · **I** 6 → [J600](01_catalog_k.md#j600) · **I** 7 → [J760](01_catalog_k.md#j760)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j815"></a>
### J815 · [`lib/widgets/skipped_charges_report.dart`](../../lib/widgets/skipped_charges_report.dart)

библиотека · 264 строк · 4 объявл. · из main NW

- `function` — `showSkippedCharges:8`.
- `class` — `_SkippedChargesDialog:20` (`StatefulWidget`), `_SkippedChargesDialogState:33` (`State`), `SkippedChargesReport:250` (`StatelessWidget`).
- **I** 3 → [J529](01_catalog_b.md#j529) · **I** 4 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`.

<a id="b04"></a>
## B04 · Льготы и субсидии

Файлов 2, самостоятельных библиотек 2, частей 0. [Связи области](01_matrix.md#b04).

<a id="j299"></a>
### J299 · [`lib/screens/benefits_screen.dart`](../../lib/screens/benefits_screen.dart)

библиотека · 1 082 строк · 2 объявл. · из main NW

- `class` — `BenefitsScreen:18` (`ConsumerStatefulWidget`), `_BenefitsScreenState:25` (`ConsumerState`).
- **I** 4 → [J437](01_catalog_k.md#j437) · **I** 5 → [J558](01_catalog_k.md#j558) · **I** 6 → [J560](01_catalog_b.md#j560) · **I** 7 → [J572](01_catalog_k.md#j572) · **I** 8 → [J600](01_catalog_k.md#j600) · **I** 9 → [J609](01_catalog_k.md#j609) · **I** 10 → [J610](01_catalog_k.md#j610) · **I** 11 → [J674](01_catalog_k.md#j674) · **I** 12 → [J753](01_catalog_k.md#j753) · **I** 13 → [J759](01_catalog_b.md#j759)
- **I** 14 → [J760](01_catalog_k.md#j760)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j415"></a>
### J415 · [`lib/screens/subsidies_screen.dart`](../../lib/screens/subsidies_screen.dart)

библиотека · 1 580 строк · 2 объявл. · из main NW

- `class` — `SubsidiesScreen:21` (`ConsumerStatefulWidget`), `_SubsidiesScreenState:28` (`ConsumerState`).
- **I** 5 → [J437](01_catalog_k.md#j437) · **I** 6 → [J717](01_catalog_h.md#j717) · **I** 7 → [J558](01_catalog_k.md#j558) · **I** 8 → [J560](01_catalog_b.md#j560) · **I** 9 → [J597](01_catalog_k.md#j597) · **I** 10 → [J600](01_catalog_k.md#j600) · **I** 11 → [J609](01_catalog_k.md#j609) · **I** 12 → [J610](01_catalog_k.md#j610) · **I** 13 → [J674](01_catalog_k.md#j674) · **I** 14 → [J753](01_catalog_k.md#j753)
- **I** 15 → [J759](01_catalog_b.md#j759) · **I** 16 → [J760](01_catalog_k.md#j760) · **I** 17 → [J777](01_catalog_k.md#j777)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="b05"></a>
## B05 · Приборы учёта и показания

Файлов 14, самостоятельных библиотек 14, частей 0. [Связи области](01_matrix.md#b05).

<a id="j223"></a>
### J223 · [`lib/models/meter_models.dart`](../../lib/models/meter_models.dart)

библиотека · 1 772 строк · 36 объявл. · из main NW

- `function` — `_asInt:15`, `_asStr:22`, `_asNumStr:28`, `_asBool:34`, `_asStringList:45`.
- `class` — `MeterUiHelper:54`, `MeterValueModel:270`, `MeterResourceModel:407`, `MeterAccountModel:542`, `MeterRoomModel:583`, `MeterLinkModel:609`, `MeterModel:634`, `AccountMetersSummary:846`, `MeterListPage:884`, `MeterStatsModel:911`, `MeterSettingsModel:967`, `MeterValuePreview:1019`.
- `class` — `MeterBalanceResource:1075`, `MeterHouseBalance:1128`, `MeterBulkSheetRow:1154`, `MeterBulkSheet:1243`, `MeterBulkSaveItemResult:1283`, `MeterBulkSaveResult:1322`, `MeterValidationIssue:1350`, `MeterValidationReport:1394`, `MeterGisBatchModel:1451`, `MeterGisImportRow:1500`, `MeterGisImportReport:1529`, `MeterGisManualAction:1582`.
- `class` — `MeterGisTemplateInfo:1632`, `MeterExportDownloadResult:1661`, `MeterReplaceResult:1679`, `MeterVerifyResult:1708`, `MeterArchiveResult:1728`, `AccountMetersChipSummary:1749`.
- `typedef` — `MeterPreviousReading:399`.
- **I** 11 → [J596](01_catalog_b.md#j596)
- Вне lib · `dart:typed_data`, `flutter`.

<a id="j263"></a>
### J263 · [`lib/providers/meter_providers.dart`](../../lib/providers/meter_providers.dart)

библиотека · 72 строк · 8 объявл. · из main NW

- `function` — `affectsMeter:13`, `affectsMeterAccount:27`, `_watchMeterChanges:38`.
- `var` — `meterServiceProvider:47`, `accountMetersProvider:51`, `meterStatsProvider:57`, `meterSettingsProvider:62`, `meterCatalogProvider:68`.
- **I** 6 → [J006](01_catalog_k.md#j006) · **I** 7 → [J223](01_catalog_b.md#j223) · **I** 8 → [J437](01_catalog_k.md#j437) · **I** 9 → [J484](01_catalog_b.md#j484) · **I** 10 → [J519](01_catalog_k.md#j519)
- Вне lib · `flutter_riverpod`.

<a id="j350"></a>
### J350 · [`lib/screens/meters/meter_bulk_readings_screen.dart`](../../lib/screens/meters/meter_bulk_readings_screen.dart)

библиотека · 1 528 строк · 3 объявл. · из main NW

- `class` — `MeterBulkReadingsScreen:38` (`ConsumerStatefulWidget`), `_BulkRowEditors:57`, `_MeterBulkReadingsScreenState:140` (`ConsumerState`).
- **I** 18 → [J223](01_catalog_b.md#j223) · **I** 19 → [J227](01_catalog_a.md#j227) · **I** 20 → [J248](01_catalog_k.md#j248) · **I** 21 → [J263](01_catalog_b.md#j263) · **I** 22 → [J484](01_catalog_b.md#j484) · **I** 23 → [J529](01_catalog_b.md#j529) · **I** 24 → [J315](01_catalog_b.md#j315) · **I** 25 → [J506](01_catalog_a.md#j506) · **I** 26 → [J558](01_catalog_k.md#j558) · **I** 27 → [J610](01_catalog_k.md#j610)
- **I** 28 → [J596](01_catalog_b.md#j596) · **I** 29 → [J717](01_catalog_h.md#j717) · **I** 30 → [J753](01_catalog_k.md#j753) · **I** 31 → [J781](01_catalog_p.md#j781) · **I** 32 → [J770](01_catalog_b.md#j770) · **I** 33 → [J772](01_catalog_b.md#j772) · **I** 34 → [J774](01_catalog_b.md#j774) · **I** 35 → [J777](01_catalog_k.md#j777) · **I** 36 → [J815](01_catalog_b.md#j815)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j351"></a>
### J351 · [`lib/screens/meters/meter_detail_screen.dart`](../../lib/screens/meters/meter_detail_screen.dart)

библиотека · 1 819 строк · 2 объявл. · из main NW

- `class` — `MeterDetailScreen:26` (`ConsumerStatefulWidget`), `_MeterDetailScreenState:35` (`ConsumerState`).
- **I** 11 → [J191](01_catalog_a.md#j191) · **I** 12 → [J223](01_catalog_b.md#j223) · **I** 13 → [J227](01_catalog_a.md#j227) · **I** 14 → [J263](01_catalog_b.md#j263) · **I** 15 → [J484](01_catalog_b.md#j484) · **I** 16 → [J506](01_catalog_a.md#j506) · **I** 17 → [J519](01_catalog_k.md#j519) · **I** 18 → [J558](01_catalog_k.md#j558) · **I** 19 → [J610](01_catalog_k.md#j610) · **I** 20 → [J753](01_catalog_k.md#j753)
- **I** 21 → [J768](01_catalog_b.md#j768) · **I** 22 → [J770](01_catalog_b.md#j770) · **I** 23 → [J771](01_catalog_b.md#j771) · **I** 24 → [J772](01_catalog_b.md#j772)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j352"></a>
### J352 · [`lib/screens/meters/meters_screen.dart`](../../lib/screens/meters/meters_screen.dart)

библиотека · 1 131 строк · 2 объявл. · из main NW

- `class` — `MetersScreen:40` (`ConsumerStatefulWidget`), `_MetersScreenState:49` (`ConsumerState`).
- **I** 19 → [J223](01_catalog_b.md#j223) · **I** 20 → [J227](01_catalog_a.md#j227) · **I** 21 → [J263](01_catalog_b.md#j263) · **I** 22 → [J484](01_catalog_b.md#j484) · **I** 23 → [J519](01_catalog_k.md#j519) · **I** 24 → [J506](01_catalog_a.md#j506) · **I** 25 → [J558](01_catalog_k.md#j558) · **I** 26 → [J609](01_catalog_k.md#j609) · **I** 27 → [J610](01_catalog_k.md#j610) · **I** 28 → [J717](01_catalog_h.md#j717)
- **I** 29 → [J753](01_catalog_k.md#j753) · **I** 30 → [J768](01_catalog_b.md#j768) · **I** 31 → [J769](01_catalog_b.md#j769) · **I** 32 → [J770](01_catalog_b.md#j770) · **I** 33 → [J772](01_catalog_b.md#j772) · **I** 34 → [J773](01_catalog_b.md#j773) · **I** 35 → [J774](01_catalog_b.md#j774) · **I** 36 → [J350](01_catalog_b.md#j350) · **I** 37 → [J351](01_catalog_b.md#j351) · **I** 38 → [J570](01_catalog_h.md#j570)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j484"></a>
### J484 · [`lib/services/meter_service.dart`](../../lib/services/meter_service.dart)

библиотека · 776 строк · 4 объявл. · из main NW

- `class` — `MeterApiError:22`, `MeterService:90`.
- `function` — `extractMeterError:38`, `parseContentDispositionFilename:73`.
- **I** 13 → [J191](01_catalog_a.md#j191) · **I** 14 → [J223](01_catalog_b.md#j223) · **I** 15 → [J600](01_catalog_k.md#j600) · **I** 16 → [J615](01_catalog_k.md#j615) · **I** 17 → [J621](01_catalog_k.md#j621) · **I** 18 → [J447](01_catalog_k.md#j447) · **I** 19 → [J539](01_catalog_k.md#j539) · **I** 20 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:typed_data`, `dio`, `uuid`.

<a id="j596"></a>
### J596 · [`lib/utils/meter_number.dart`](../../lib/utils/meter_number.dart)

библиотека · 297 строк · 3 объявл. · из main NW

- `enum` — `MeterDeltaErrorCode:8`.
- `class` — `MeterDeltaError:15`, `MeterNumber:25`.

<a id="j768"></a>
### J768 · [`lib/widgets/meters/meter_form_sheet.dart`](../../lib/widgets/meters/meter_form_sheet.dart)

библиотека · 2 777 строк · 7 объявл. · из main NW

- `var` — `kMeterUnitsByResource:28`.
- `function` — `showMeterFormSheet:57`.
- `class` — `MeterFormSheet:90` (`ConsumerStatefulWidget`), `_ResourceDraft:108`, `_RoomDraft:141`, `_LinkDraft:155`, `_MeterFormSheetState:164` (`ConsumerState`).
- **I** 15 → [J223](01_catalog_b.md#j223) · **I** 16 → [J263](01_catalog_b.md#j263) · **I** 17 → [J484](01_catalog_b.md#j484) · **I** 18 → [J558](01_catalog_k.md#j558) · **I** 19 → [J596](01_catalog_b.md#j596) · **I** 20 → [J610](01_catalog_k.md#j610) · **I** 21 → [J519](01_catalog_k.md#j519) · **I** 22 → [J717](01_catalog_h.md#j717) · **I** 23 → [J760](01_catalog_k.md#j760) · **I** 24 → [J770](01_catalog_b.md#j770)
- **I** 25 → [J570](01_catalog_h.md#j570)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j769"></a>
### J769 · [`lib/widgets/meters/meter_gis_exchange_sheet.dart`](../../lib/widgets/meters/meter_gis_exchange_sheet.dart)

библиотека · 2 244 строк · 3 объявл. · из main NW

- `function` — `showMeterGisExchangeSheet:28`.
- `class` — `MeterGisExchangeSheet:61` (`ConsumerStatefulWidget`), `_MeterGisExchangeSheetState:85` (`ConsumerState`).
- **I** 16 → [J223](01_catalog_b.md#j223) · **I** 17 → [J263](01_catalog_b.md#j263) · **I** 18 → [J351](01_catalog_b.md#j351) · **I** 19 → [J484](01_catalog_b.md#j484) · **I** 20 → [J610](01_catalog_k.md#j610) · **I** 21 → [J558](01_catalog_k.md#j558) · **I** 22 → [J621](01_catalog_k.md#j621) · **I** 23 → [J717](01_catalog_h.md#j717) · **I** 24 → [J753](01_catalog_k.md#j753) · **I** 25 → [J777](01_catalog_k.md#j777)
- **I** 26 → [J770](01_catalog_b.md#j770)
- Вне lib · `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j770"></a>
### J770 · [`lib/widgets/meters/meter_help_sheet.dart`](../../lib/widgets/meters/meter_help_sheet.dart)

библиотека · 1 848 строк · 15 объявл. · из main NW

- `enum` — `MeterHelpSection:12`.
- `extension` — `MeterHelpSectionMeta:22`.
- `class` — `MeterFieldHint:57` (`StatelessWidget`), `MeterActionHint:86` (`StatelessWidget`), `MeterHelpButton:118` (`StatelessWidget`), `_HelpTopic:222`, `_FaqEntry:246`, `_RoleRow:261`, `MeterHelpSheet:686` (`StatefulWidget`), `_MeterHelpSheetState:698` (`State`).
- `function` — `showMeterHelpSheet:178`.
- `var` — `_kRolesTable:275`, `_kTopics:319`, `_kFaqEntries:581`, `_kChecklistCopyText:661`.
- **I** 8 → [J558](01_catalog_k.md#j558) · **I** 9 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j771"></a>
### J771 · [`lib/widgets/meters/meter_lifecycle_dialogs.dart`](../../lib/widgets/meters/meter_lifecycle_dialogs.dart)

библиотека · 2 051 строк · 10 объявл. · из main NW

- `function` — `showQuickCreateMeterSheet:21`, `showVerifyMeterDialog:478`, `showReplaceMeterDialog:1137`.
- `class` — `_QuickCreateMeterSheet:45` (`ConsumerStatefulWidget`), `_QuickCreateMeterSheetState:61` (`ConsumerState`), `_VerifyMeterDialog:488` (`ConsumerStatefulWidget`), `_MeterOperationState:499` (`ConsumerState`), `_VerifyMeterDialogState:601` (`ConsumerState`), `_ReplaceMeterDialog:1147` (`ConsumerStatefulWidget`), `_ReplaceMeterDialogState:1157` (`ConsumerState`).
- **I** 10 → [J223](01_catalog_b.md#j223) · **I** 11 → [J263](01_catalog_b.md#j263) · **I** 12 → [J484](01_catalog_b.md#j484) · **I** 13 → [J519](01_catalog_k.md#j519) · **I** 14 → [J610](01_catalog_k.md#j610) · **I** 15 → [J558](01_catalog_k.md#j558) · **I** 16 → [J596](01_catalog_b.md#j596) · **I** 17 → [J770](01_catalog_b.md#j770)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j772"></a>
### J772 · [`lib/widgets/meters/meter_reading_sheet.dart`](../../lib/widgets/meters/meter_reading_sheet.dart)

библиотека · 1 364 строк · 6 объявл. · из main NW

- `typedef` — `BulkReadingContext:20`.
- `function` — `showMeterReadingSheet:28`.
- `class` — `MeterReadingSheet:54` (`ConsumerStatefulWidget`), `_MeterReadingSheetState:72` (`ConsumerState`), `_TariffEval:1328`, `_LiveComputation:1344`.
- **I** 9 → [J223](01_catalog_b.md#j223) · **I** 10 → [J263](01_catalog_b.md#j263) · **I** 11 → [J484](01_catalog_b.md#j484) · **I** 12 → [J519](01_catalog_k.md#j519) · **I** 13 → [J610](01_catalog_k.md#j610) · **I** 14 → [J558](01_catalog_k.md#j558) · **I** 15 → [J596](01_catalog_b.md#j596) · **I** 16 → [J777](01_catalog_k.md#j777) · **I** 17 → [J770](01_catalog_b.md#j770)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j773"></a>
### J773 · [`lib/widgets/meters/meter_settings_dialog.dart`](../../lib/widgets/meters/meter_settings_dialog.dart)

библиотека · 753 строк · 3 объявл. · из main NW

- `function` — `showMeterSettingsDialog:15`.
- `class` — `_MeterSettingsDialog:22` (`ConsumerStatefulWidget`), `_MeterSettingsDialogState:30` (`ConsumerState`).
- **I** 7 → [J223](01_catalog_b.md#j223) · **I** 8 → [J263](01_catalog_b.md#j263) · **I** 9 → [J484](01_catalog_b.md#j484) · **I** 10 → [J596](01_catalog_b.md#j596) · **I** 11 → [J610](01_catalog_k.md#j610) · **I** 12 → [J760](01_catalog_k.md#j760) · **I** 13 → [J770](01_catalog_b.md#j770)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j774"></a>
### J774 · [`lib/widgets/meters/meter_verification_badge.dart`](../../lib/widgets/meters/meter_verification_badge.dart)

библиотека · 150 строк · 2 объявл. · из main NW

- `class` — `MeterVerificationBadge:9` (`StatelessWidget`), `MeterGisBadge:82` (`StatelessWidget`).
- **I** 6 → [J223](01_catalog_b.md#j223) · **I** 7 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`.

<a id="b06"></a>
## B06 · Карточка кассира и операции по ЛС

Файлов 14, самостоятельных библиотек 14, частей 0. [Связи области](01_matrix.md#b06).

<a id="j205"></a>
### J205 · [`lib/models/cashier_detail_models.dart`](../../lib/models/cashier_detail_models.dart)

библиотека · 2 414 строк · 30 объявл. · из main NW

- `function` — `_toDouble:11`, `_toInt:13`, `_round2:15`, `_formatAdvanceMonthsLabelRu:1555`, `_buildLocalAdvanceBreakdown:1583`, `_buildFallbackInfoQrs:1816`.
- `class` — `CashierServiceRow:18`, `CashierTotals:85`, `CashierPenaltyItem:127`, `CashierPenaltiesSummary:149`, `CashierUndoSummary:174`, `CashierAdvanceState:221`, `CashierPeriodRow:236`, `CashierLedgerEvent:281`, `CashierOperationItem:338`, `CashierOperationsPage:429`, `CashierDocumentDetails:466`, `ServiceDiffRow:947`.
- `class` — `AffectedFuturePeriod:989`, `OperationPreviewResult:1017`, `PaidMonthBreakdown:1133`, `AdvanceCoveredMonth:1161`, `AdvanceBreakdown:1183`, `PaymentPeriodDisplayItem:1231`, `PaymentPeriodDisplay:1271`, `ReceiptDebtItem:1700`, `BalanceAfterPayment:1733`, `ReceiptServiceLine:1758`, `ReceiptInfoQr:1798`, `ReceiptDataModel:1876`.
- **I** 3 → [J004](01_catalog_k.md#j004) · **I** 4 → [J555](01_catalog_k.md#j555) · **I** 5 → [J276](01_catalog_k.md#j276) · **I** 6 → [J582](01_catalog_b.md#j582) · **I** 7 → [J596](01_catalog_b.md#j596) · **I** 8 → [J597](01_catalog_k.md#j597) · **I** 9 → [J217](01_catalog_b.md#j217)
- Вне lib · `dart:convert`.

<a id="j303"></a>
### J303 · [`lib/screens/cashier_detail/cashier_detail_screen.dart`](../../lib/screens/cashier_detail/cashier_detail_screen.dart)

библиотека · 2 211 строк · 2 объявл. · из main NW

- `class` — `CashierDetailScreen:60` (`ConsumerStatefulWidget`), `_CashierDetailScreenState:69` (`ConsumerState`).
- **I** 8 → [J004](01_catalog_k.md#j004) · **I** 9 → [J129](01_catalog_f.md#j129) · **I** 10 → [J205](01_catalog_b.md#j205) · **I** 11 → [J223](01_catalog_b.md#j223) · **I** 12 → [J227](01_catalog_a.md#j227) · **I** 13 → [J529](01_catalog_b.md#j529) · **I** 14 → [J668](01_catalog_b.md#j668) · **I** 15 → [J315](01_catalog_b.md#j315) · **I** 16 → [J248](01_catalog_k.md#j248) · **I** 17 → [J276](01_catalog_k.md#j276)
- **I** 18 → [J439](01_catalog_b.md#j439) · **I** 19 → [J447](01_catalog_k.md#j447) · **I** 20 → [J475](01_catalog_b.md#j475) · **I** 21 → [J495](01_catalog_k.md#j495) · **I** 22 → [J504](01_catalog_k.md#j504) · **I** 23 → [J523](01_catalog_b.md#j523) · **I** 24 → [J506](01_catalog_a.md#j506) · **I** 25 → [J519](01_catalog_k.md#j519) · **I** 26 → [J524](01_catalog_b.md#j524) · **I** 27 → [J558](01_catalog_k.md#j558)
- **I** 28 → [J572](01_catalog_k.md#j572) · **I** 29 → [J597](01_catalog_k.md#j597) · **I** 30 → [J598](01_catalog_k.md#j598) · **I** 31 → [J610](01_catalog_k.md#j610) · **I** 32 → [J632](01_catalog_b.md#j632) · **I** 33 → [J677](01_catalog_b.md#j677) · **I** 34 → [J753](01_catalog_k.md#j753) · **I** 35 → [J755](01_catalog_k.md#j755) · **I** 36 → [J758](01_catalog_b.md#j758) · **I** 37 → [J791](01_catalog_k.md#j791)
- **I** 38 → [J809](01_catalog_b.md#j809) · **I** 39 → [J812](01_catalog_k.md#j812) · **I** 40 → [J816](01_catalog_k.md#j816) · **I** 41 → [J281](01_catalog_b.md#j281) · **I** 42 → [J284](01_catalog_a.md#j284) · **I** 43 → [J294](01_catalog_i.md#j294) · **I** 44 → [J314](01_catalog_a.md#j314) · **I** 45 → [J361](01_catalog_b.md#j361) · **I** 46 → [J404](01_catalog_b.md#j404) · **I** 47 → [J304](01_catalog_b.md#j304)
- **I** 48 → [J305](01_catalog_b.md#j305) · **I** 49 → [J307](01_catalog_b.md#j307) · **I** 50 → [J310](01_catalog_b.md#j310) · **I** 51 → [J311](01_catalog_b.md#j311) · **I** 52 → [J312](01_catalog_b.md#j312)
- Вне lib · `dart:async`, `dart:typed_data`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j304"></a>
### J304 · [`lib/screens/cashier_detail/cashier_header_kpi.dart`](../../lib/screens/cashier_detail/cashier_header_kpi.dart)

библиотека · 979 строк · 1 объявл. · из main NW

- `class` — `CashierHeaderKpi:16` (`StatelessWidget`).
- **I** 4 → [J205](01_catalog_b.md#j205) · **I** 5 → [J217](01_catalog_b.md#j217) · **I** 6 → [J223](01_catalog_b.md#j223) · **I** 7 → [J558](01_catalog_k.md#j558) · **I** 8 → [J597](01_catalog_k.md#j597) · **I** 9 → [J632](01_catalog_b.md#j632) · **I** 10 → [J753](01_catalog_k.md#j753) · **I** 11 → [J757](01_catalog_b.md#j757) · **I** 12 → [J813](01_catalog_k.md#j813)
- Вне lib · `flutter`.

<a id="j305"></a>
### J305 · [`lib/screens/cashier_detail/cashier_meters_card.dart`](../../lib/screens/cashier_detail/cashier_meters_card.dart)

библиотека · 601 строк · 2 объявл. · из main NW

- `class` — `CashierMetersCard:25` (`ConsumerStatefulWidget`), `_CashierMetersCardState:53` (`ConsumerState`).
- **I** 13 → [J223](01_catalog_b.md#j223) · **I** 14 → [J263](01_catalog_b.md#j263) · **I** 15 → [J484](01_catalog_b.md#j484) · **I** 16 → [J519](01_catalog_k.md#j519) · **I** 17 → [J558](01_catalog_k.md#j558) · **I** 18 → [J610](01_catalog_k.md#j610) · **I** 19 → [J753](01_catalog_k.md#j753) · **I** 20 → [J770](01_catalog_b.md#j770) · **I** 21 → [J771](01_catalog_b.md#j771) · **I** 22 → [J772](01_catalog_b.md#j772)
- **I** 23 → [J774](01_catalog_b.md#j774)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j306"></a>
### J306 · [`lib/screens/cashier_detail/cashier_month_card.dart`](../../lib/screens/cashier_detail/cashier_month_card.dart)

библиотека · 306 строк · 1 объявл. · из main NW

- `class` — `CashierMonthCard:9` (`StatelessWidget`).
- **I** 3 → [J205](01_catalog_b.md#j205) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J597](01_catalog_k.md#j597) · **I** 6 → [J813](01_catalog_k.md#j813)
- Вне lib · `flutter`.

<a id="j307"></a>
### J307 · [`lib/screens/cashier_detail/cashier_operation_panel.dart`](../../lib/screens/cashier_detail/cashier_operation_panel.dart)

библиотека · 1 992 строк · 5 объявл. · из main NW

- `class` — `_AllocationMismatch:27`, `CashierOperationPanel:39` (`ConsumerStatefulWidget`), `_CashierOperationPanelState:76` (`ConsumerState`).
- `enum` — `CashierPanelMode:31`, `CashierPaySubMode:33`.
- **I** 8 → [J070](01_catalog_f.md#j070) · **I** 9 → [J129](01_catalog_f.md#j129) · **I** 10 → [J128](01_catalog_f.md#j128) · **I** 11 → [J205](01_catalog_b.md#j205) · **I** 12 → [J248](01_catalog_k.md#j248) · **I** 13 → [J276](01_catalog_k.md#j276) · **I** 14 → [J439](01_catalog_b.md#j439) · **I** 15 → [J265](01_catalog_k.md#j265) · **I** 16 → [J600](01_catalog_k.md#j600) · **I** 17 → [J558](01_catalog_k.md#j558)
- **I** 18 → [J572](01_catalog_k.md#j572) · **I** 19 → [J597](01_catalog_k.md#j597) · **I** 20 → [J598](01_catalog_k.md#j598) · **I** 21 → [J569](01_catalog_k.md#j569) · **I** 22 → [J753](01_catalog_k.md#j753) · **I** 23 → [J781](01_catalog_p.md#j781) · **I** 24 → [J308](01_catalog_b.md#j308) · **I** 25 → [J309](01_catalog_b.md#j309)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j308"></a>
### J308 · [`lib/screens/cashier_detail/cashier_payment_period.dart`](../../lib/screens/cashier_detail/cashier_payment_period.dart)

библиотека · 214 строк · 3 объявл. · из main NW

- `function` — `_month:8`, `_label:13`.
- `class` — `CashierPaymentPeriod:18` (`StatelessWidget`).
- **I** 3 → [J205](01_catalog_b.md#j205) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J597](01_catalog_k.md#j597) · **I** 6 → [J777](01_catalog_k.md#j777)
- Вне lib · `flutter`.

<a id="j309"></a>
### J309 · [`lib/screens/cashier_detail/cashier_preview_diff_box.dart`](../../lib/screens/cashier_detail/cashier_preview_diff_box.dart)

библиотека · 431 строк · 1 объявл. · из main NW

- `class` — `CashierPreviewDiffBox:12` (`StatelessWidget`).
- **I** 3 → [J205](01_catalog_b.md#j205) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J597](01_catalog_k.md#j597) · **I** 6 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j310"></a>
### J310 · [`lib/screens/cashier_detail/cashier_receipt_dialog.dart`](../../lib/screens/cashier_detail/cashier_receipt_dialog.dart)

библиотека · 3 655 строк · 2 объявл. · из main NW

- `class` — `CashierReceiptDialog:34` (`ConsumerStatefulWidget`), `_CashierReceiptDialogState:65` (`ConsumerState`).
- **I** 6 → [J128](01_catalog_f.md#j128) · **I** 7 → [J129](01_catalog_f.md#j129) · **I** 8 → [J205](01_catalog_b.md#j205) · **I** 9 → [J248](01_catalog_k.md#j248) · **I** 10 → [J439](01_catalog_b.md#j439) · **I** 11 → [J447](01_catalog_k.md#j447) · **I** 12 → [J495](01_catalog_k.md#j495) · **I** 13 → [J507](01_catalog_k.md#j507) · **I** 14 → [J523](01_catalog_b.md#j523) · **I** 15 → [J519](01_catalog_k.md#j519)
- **I** 16 → [J610](01_catalog_k.md#j610) · **I** 17 → [J558](01_catalog_k.md#j558) · **I** 18 → [J572](01_catalog_k.md#j572) · **I** 19 → [J597](01_catalog_k.md#j597) · **I** 20 → [J598](01_catalog_k.md#j598) · **I** 21 → [J645](01_catalog_b.md#j645) · **I** 22 → [J753](01_catalog_k.md#j753) · **I** 23 → [J789](01_catalog_k.md#j789) · **I** 24 → [J790](01_catalog_k.md#j790) · **I** 25 → [J366](01_catalog_b.md#j366)
- Вне lib · `flutter`, `flutter_riverpod`, `printing`, `qr_flutter`.

<a id="j311"></a>
### J311 · [`lib/screens/cashier_detail/cashier_services_table.dart`](../../lib/screens/cashier_detail/cashier_services_table.dart)

библиотека · 703 строк · 2 объявл. · из main NW

- `class` — `CashierServicesTable:18` (`StatefulWidget`), `_CashierServicesTableState:46` (`State`).
- **I** 3 → [J205](01_catalog_b.md#j205) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J597](01_catalog_k.md#j597) · **I** 6 → [J776](01_catalog_k.md#j776) · **I** 7 → [J753](01_catalog_k.md#j753) · **I** 8 → [J755](01_catalog_k.md#j755)
- Вне lib · `flutter`.

<a id="j312"></a>
### J312 · [`lib/screens/cashier_detail/cashier_unified_history.dart`](../../lib/screens/cashier_detail/cashier_unified_history.dart)

библиотека · 1 456 строк · 3 объявл. · из main NW

- `extension` — `_JournalLine:18`.
- `class` — `CashierUnifiedHistory:58` (`StatefulWidget`), `_CashierUnifiedHistoryState:104` (`State`).
- **I** 4 → [J128](01_catalog_f.md#j128) · **I** 5 → [J191](01_catalog_a.md#j191) · **I** 6 → [J205](01_catalog_b.md#j205) · **I** 7 → [J558](01_catalog_k.md#j558) · **I** 8 → [J573](01_catalog_b.md#j573) · **I** 9 → [J597](01_catalog_k.md#j597) · **I** 10 → [J685](01_catalog_k.md#j685) · **I** 11 → [J686](01_catalog_b.md#j686) · **I** 12 → [J753](01_catalog_k.md#j753) · **I** 13 → [J755](01_catalog_k.md#j755)
- **I** 14 → [J776](01_catalog_k.md#j776) · **I** 15 → [J813](01_catalog_k.md#j813) · **I** 16 → [J306](01_catalog_b.md#j306)
- Вне lib · `flutter`.

<a id="j313"></a>
### J313 · [`lib/screens/cashier_detail_screen.dart`](../../lib/screens/cashier_detail_screen.dart)

экспорт · 1 строк · 0 объявл. · из main NW

Нет объявлений верхнего уровня. Файл перенаправляет экспорты.
- **E** 1 → [J303](01_catalog_b.md#j303)

<a id="j439"></a>
### J439 · [`lib/services/cashier_service.dart`](../../lib/services/cashier_service.dart)

библиотека · 270 строк · 3 объявл. · из main NW

- `var` — `cashierServiceProvider:11`.
- `class` — `CashierDetailsLoadResult:16`, `CashierService:29`.
- **I** 7 → [J205](01_catalog_b.md#j205) · **I** 8 → [J437](01_catalog_k.md#j437) · **I** 9 → [J493](01_catalog_k.md#j493)
- Вне lib · `dart:typed_data`, `dio`, `flutter_riverpod`, `uuid`.

<a id="j667"></a>
### J667 · [`lib/widgets/cashier_financial_guard.dart`](../../lib/widgets/cashier_financial_guard.dart)

библиотека · 184 строк · 2 объявл. · из main NW

- `class` — `ShiftCloseCheckResult:11`, `CashierFinancialGuard:30`.
- **I** 4 → [J276](01_catalog_k.md#j276) · **I** 5 → [J504](01_catalog_k.md#j504) · **I** 6 → [J558](01_catalog_k.md#j558) · **I** 7 → [J753](01_catalog_k.md#j753) · **I** 8 → [J816](01_catalog_k.md#j816)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="b07"></a>
## B07 · Платёжные документы, квитанции и сверка

Файлов 14, самостоятельных библиотек 13, частей 1. [Связи области](01_matrix.md#b07).

<a id="j225"></a>
### J225 · [`lib/models/payment_document_models.dart`](../../lib/models/payment_document_models.dart)

библиотека · 225 строк · 3 объявл. · из main —

- `class` — `PaymentDocument:6`, `ImportResult:175`, `ImportStatistics:196`.
- **P** 3 → [J226](01_catalog_b.md#j226)
- Вне lib · `json_annotation`.

<a id="j226"></a>
### J226 · [`lib/models/payment_document_models.g.dart`](../../lib/models/payment_document_models.g.dart)

часть · [J225](01_catalog_b.md#j225) · генерация · 156 строк · 6 объявл. · из main —

- `function` — `_$PaymentDocumentFromJson:9`, `_$PaymentDocumentToJson:66`, `_$ImportResultFromJson:117`, `_$ImportResultToJson:126`, `_$ImportStatisticsFromJson:134`, `_$ImportStatisticsToJson:147`.
- `part of` на строке 3 → [J225](01_catalog_b.md#j225).

<a id="j232"></a>
### J232 · [`lib/models/receipt_reconcile_models.dart`](../../lib/models/receipt_reconcile_models.dart)

библиотека · 1 496 строк · 31 объявл. · из main NW

- `var` — `kReceiptReconcileMaxFileBytes:7`, `kReceiptReconcileAllowedExtensions:10`.
- `function` — `receiptServiceLabelRu:19`, `_asMap:204`, `_asList:210`.
- `enum` — `ReceiptReconcileStatus:51`, `ReceiptReconcileScenario:119`, `ReceiptRoundingMode:179`.
- `class` — `ReceiptServiceLine:216`, `ReceiptMathCorrection:269`, `ReceiptWarningItem:310`, `ReceiptMathValidation:345`, `ReceiptDiffServiceBalance:391`, `ReceiptDiffSnapshot:426`, `ReceiptPlannedStep:485`, `ReceiptDiffState:510`, `ReceiptReconcileItemModel:615`, `ReceiptReconcileBatchModel:951`, `ReceiptScanResponse:1019`, `ReceiptReconcileBatchListResponse:1040`.
- `class` — `ReceiptReconcileItemListResponse:1071`, `ReceiptPreviewResponse:1100`, `ReceiptApplyResponse:1116`, `ReceiptBatchApplyItemResult:1146`, `ReceiptBatchApplyResponse:1176`, `ReceiptUndoResponse:1210`, `ReceiptFileDownload:1234`, `OrgAnomalyItem:1251`, `OrgDiagnosticsReport:1308`, `OrgPeriodShiftPreview:1362`, `OrgPeriodShiftResult:1447`.
- **I** 3 → [J555](01_catalog_k.md#j555) · **I** 4 → [J558](01_catalog_k.md#j558)
- Вне lib · `dart:typed_data`, `flutter`.

<a id="j360"></a>
### J360 · [`lib/screens/payment_documents_screen.dart`](../../lib/screens/payment_documents_screen.dart)

библиотека · 4 517 строк · 16 объявл. · из main NW

- `function` — `sanitizeExportField:61`, `detectExportExtension:76`, `formatDownloadProgress:104`, `exportMimeTypeForExt:114`, `formatPaymentExportError:132`, `formatRuDate:214`, `parseRuDate:218`, `validateLegalExportParams:252`, `computeDefaultDosudebDeadline:312`, `buildOrgRequisitesExportText:322`, `computeDefaultCourtOrderPeriod:343`, `defaultPaymentDocumentsSortOrder:397`.
- `function` — `formatLastPaymentDateRu:410`, `buildPaymentDocumentsQueryParams:425`.
- `class` — `PaymentDocumentsScreen:463` (`ConsumerStatefulWidget`), `_PaymentDocumentsScreenState:481` (`ConsumerState`).
- **I** 12 → [J217](01_catalog_b.md#j217) · **I** 13 → [J227](01_catalog_a.md#j227) · **I** 14 → [J668](01_catalog_b.md#j668) · **I** 15 → [J248](01_catalog_k.md#j248) · **I** 16 → [J265](01_catalog_k.md#j265) · **I** 17 → [J276](01_catalog_k.md#j276) · **I** 18 → [J437](01_catalog_k.md#j437) · **I** 19 → [J539](01_catalog_k.md#j539) · **I** 20 → [J447](01_catalog_k.md#j447) · **I** 21 → [J493](01_catalog_k.md#j493)
- **I** 22 → [J504](01_catalog_k.md#j504) · **I** 23 → [J506](01_catalog_a.md#j506) · **I** 24 → [J519](01_catalog_k.md#j519) · **I** 25 → [J538](01_catalog_k.md#j538) · **I** 26 → [J543](01_catalog_a.md#j543) · **I** 27 → [J544](01_catalog_a.md#j544) · **I** 28 → [J558](01_catalog_k.md#j558) · **I** 29 → [J572](01_catalog_k.md#j572) · **I** 30 → [J592](01_catalog_k.md#j592) · **I** 31 → [J597](01_catalog_k.md#j597)
- **I** 32 → [J598](01_catalog_k.md#j598) · **I** 33 → [J600](01_catalog_k.md#j600) · **I** 34 → [J602](01_catalog_k.md#j602) · **I** 35 → [J609](01_catalog_k.md#j609) · **I** 36 → [J610](01_catalog_k.md#j610) · **I** 37 → [J685](01_catalog_k.md#j685) · **I** 38 → [J690](01_catalog_d.md#j690) · **I** 39 → [J692](01_catalog_d.md#j692) · **I** 40 → [J753](01_catalog_k.md#j753) · **I** 41 → [J757](01_catalog_b.md#j757)
- **I** 42 → [J758](01_catalog_b.md#j758) · **I** 43 → [J777](01_catalog_k.md#j777) · **I** 44 → [J776](01_catalog_k.md#j776) · **I** 45 → [J812](01_catalog_k.md#j812) · **I** 46 → [J816](01_catalog_k.md#j816) · **I** 47 → [J785](01_catalog_b.md#j785) · **I** 48 → [J284](01_catalog_a.md#j284) · **I** 49 → [J313](01_catalog_b.md#j313) · **I** 50 → [J314](01_catalog_a.md#j314) · **I** 51 → [J354](01_catalog_b.md#j354)
- **I** 52 → [J368](01_catalog_b.md#j368) · **I** 53 → [J370](01_catalog_b.md#j370) · **I** 54 → [J372](01_catalog_b.md#j372) · **I** 55 → [J570](01_catalog_h.md#j570) · **I** 56 → [J679](01_catalog_b.md#j679) · **I** 57 → [J717](01_catalog_h.md#j717)
- Вне lib · `dart:async`, `dart:convert`, `dart:typed_data`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `path_provider`, `share_plus`, `universal_io`.

<a id="j361"></a>
### J361 · [`lib/screens/pd_extra_screen.dart`](../../lib/screens/pd_extra_screen.dart)

библиотека · 1 210 строк · 10 объявл. · из main NW

- `var` — `_reasonKey:21`, `_reasonTitle:22`, `_reasonHint:23`, `_penaltyKinds:54`, `_energyNames:62`, `_services:71`.
- `class` — `PdExtraScreen:32` (`ConsumerStatefulWidget`), `_PdExtraScreenState:80` (`ConsumerState`), `_RecalcReasonDialog:1075` (`ConsumerStatefulWidget`), `_RecalcReasonDialogState:1090` (`ConsumerState`).
- **I** 5 → [J208](01_catalog_d.md#j208) · **I** 6 → [J227](01_catalog_a.md#j227) · **I** 7 → [J248](01_catalog_k.md#j248) · **I** 8 → [J265](01_catalog_k.md#j265) · **I** 9 → [J452](01_catalog_d.md#j452) · **I** 10 → [J506](01_catalog_a.md#j506) · **I** 11 → [J519](01_catalog_k.md#j519) · **I** 12 → [J558](01_catalog_k.md#j558) · **I** 13 → [J572](01_catalog_k.md#j572) · **I** 14 → [J598](01_catalog_k.md#j598)
- **I** 15 → [J600](01_catalog_k.md#j600) · **I** 16 → [J610](01_catalog_k.md#j610) · **I** 17 → [J753](01_catalog_k.md#j753) · **I** 18 → [J760](01_catalog_k.md#j760) · **I** 19 → [J777](01_catalog_k.md#j777)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j370"></a>
### J370 · [`lib/screens/receipt_diagnostics_screen.dart`](../../lib/screens/receipt_diagnostics_screen.dart)

библиотека · 1 866 строк · 9 объявл. · из main NW

- `class` — `_AnomalyClassMeta:17`, `ReceiptDiagnosticsScreen:205` (`ConsumerStatefulWidget`), `_ReceiptDiagnosticsScreenState:220` (`ConsumerState`), `OrgPeriodShiftDialog:1067` (`ConsumerStatefulWidget`), `_OrgPeriodShiftDialogState:1084` (`ConsumerState`).
- `var` — `_kAnomalyClasses:33`.
- `function` — `_metaForAnomaly:85`, `_paymentPeriodDetails:98`, `_diagnosticDetails:121`.
- **I** 3 → [J227](01_catalog_a.md#j227) · **I** 4 → [J232](01_catalog_b.md#j232) · **I** 5 → [J506](01_catalog_a.md#j506) · **I** 6 → [J524](01_catalog_b.md#j524) · **I** 7 → [J558](01_catalog_k.md#j558) · **I** 8 → [J597](01_catalog_k.md#j597) · **I** 9 → [J610](01_catalog_k.md#j610) · **I** 10 → [J753](01_catalog_k.md#j753) · **I** 11 → [J809](01_catalog_b.md#j809) · **I** 12 → [J313](01_catalog_b.md#j313)
- **I** 13 → [J372](01_catalog_b.md#j372) · **I** 14 → [J570](01_catalog_h.md#j570)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j371"></a>
### J371 · [`lib/screens/receipt_generation_screen.dart`](../../lib/screens/receipt_generation_screen.dart)

библиотека · 1 875 строк · 5 объявл. · из main NW

- `function` — `resolveBatchReceiptItemInfoQrs:40`.
- `class` — `ReceiptGenerationScreen:92` (`ConsumerStatefulWidget`), `_ReceiptGenerationScreenState:100` (`ConsumerState`), `_HousePickerSheet:1752` (`StatefulWidget`), `_HousePickerSheetState:1767` (`State`).
- **I** 11 → [J205](01_catalog_b.md#j205) · **I** 12 → [J437](01_catalog_k.md#j437) · **I** 13 → [J493](01_catalog_k.md#j493) · **I** 14 → [J717](01_catalog_h.md#j717) · **I** 15 → [J716](01_catalog_h.md#j716) · **I** 16 → [J482](01_catalog_h.md#j482) · **I** 17 → [J447](01_catalog_k.md#j447) · **I** 18 → [J507](01_catalog_k.md#j507) · **I** 19 → [J519](01_catalog_k.md#j519) · **I** 20 → [J566](01_catalog_h.md#j566)
- **I** 21 → [J558](01_catalog_k.md#j558) · **I** 22 → [J572](01_catalog_k.md#j572) · **I** 23 → [J597](01_catalog_k.md#j597) · **I** 24 → [J610](01_catalog_k.md#j610) · **I** 25 → [J645](01_catalog_b.md#j645) · **I** 26 → [J753](01_catalog_k.md#j753) · **I** 27 → [J789](01_catalog_k.md#j789) · **I** 28 → [J790](01_catalog_k.md#j790) · **I** 29 → [J813](01_catalog_k.md#j813) · **I** 30 → [J585](01_catalog_h.md#j585)
- **I** 31 → [J219](01_catalog_h.md#j219) · **I** 32 → [J284](01_catalog_a.md#j284)
- Вне lib · `dart:math`, `dart:typed_data`, `dio`, `flutter`, `flutter_riverpod`, `pdf`, `printing`, `qr_flutter`.

<a id="j372"></a>
### J372 · [`lib/screens/receipt_reconcile_screen.dart`](../../lib/screens/receipt_reconcile_screen.dart)

библиотека · 1 452 строк · 2 объявл. · из main NW

- `class` — `ReceiptReconcileScreen:22` (`ConsumerStatefulWidget`), `_ReceiptReconcileScreenState:40` (`ConsumerState`).
- **I** 6 → [J227](01_catalog_a.md#j227) · **I** 7 → [J232](01_catalog_b.md#j232) · **I** 8 → [J506](01_catalog_a.md#j506) · **I** 9 → [J519](01_catalog_k.md#j519) · **I** 10 → [J524](01_catalog_b.md#j524) · **I** 11 → [J558](01_catalog_k.md#j558) · **I** 12 → [J597](01_catalog_k.md#j597) · **I** 13 → [J609](01_catalog_k.md#j609) · **I** 14 → [J753](01_catalog_k.md#j753) · **I** 15 → [J791](01_catalog_k.md#j791)
- **I** 16 → [J808](01_catalog_b.md#j808) · **I** 17 → [J809](01_catalog_b.md#j809) · **I** 18 → [J370](01_catalog_b.md#j370)
- Вне lib · `dart:async`, `desktop_drop`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="j523"></a>
### J523 · [`lib/services/receipt_pdf_generator.dart`](../../lib/services/receipt_pdf_generator.dart)

библиотека · 3 441 строк · 1 объявл. · из main NW

- `class` — `ReceiptPdfGenerator:16`.
- **I** 5 → [J205](01_catalog_b.md#j205) · **I** 6 → [J582](01_catalog_b.md#j582) · **I** 7 → [J596](01_catalog_b.md#j596) · **I** 8 → [J597](01_catalog_k.md#j597) · **I** 9 → [J601](01_catalog_b.md#j601) · **I** 10 → [J507](01_catalog_k.md#j507)
- Вне lib · `flutter`, `pdf`.

<a id="j524"></a>
### J524 · [`lib/services/receipt_reconcile_service.dart`](../../lib/services/receipt_reconcile_service.dart)

библиотека · 369 строк · 2 объявл. · из main NW

- `var` — `receiptReconcileServiceProvider:8`.
- `class` — `ReceiptReconcileService:14`.
- **I** 4 → [J232](01_catalog_b.md#j232) · **I** 5 → [J437](01_catalog_k.md#j437)
- Вне lib · `dart:typed_data`, `dio`, `flutter_riverpod`.

<a id="j679"></a>
### J679 · [`lib/widgets/document_house_options.dart`](../../lib/widgets/document_house_options.dart)

библиотека · 337 строк · 6 объявл. · из main NW

- `var` — `documentHousePath:14`, `reportHousePath:15`.
- `class` — `DocumentHouseOptions:19` (`ChangeNotifier`), `_DocumentHouseSheet:231` (`StatefulWidget`), `_DocumentHouseSheetState:249` (`State`).
- `function` — `pickDocumentHouse:211`.
- **I** 6 → [J219](01_catalog_h.md#j219) · **I** 7 → [J543](01_catalog_a.md#j543) · **I** 8 → [J566](01_catalog_h.md#j566) · **I** 9 → [J570](01_catalog_h.md#j570) · **I** 10 → [J585](01_catalog_h.md#j585) · **I** 11 → [J716](01_catalog_h.md#j716) · **I** 12 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:async`, `dio`, `flutter`.

<a id="j785"></a>
### J785 · [`lib/widgets/payment_document_actions.dart`](../../lib/widgets/payment_document_actions.dart)

библиотека · 473 строк · 11 объявл. · из main NW

- `enum` — `DocumentAction:6`.
- `typedef` — `DocumentActionGroups:52`.
- `function` — `documentActions:54`, `_actionRow:86`, `_heading:127`, `documentPopup:139`, `showDocumentActions:159`.
- `var` — `documentExports:72`, `baosnaFormats:82`.
- `class` — `_DocumentActionsSheet:189` (`StatefulWidget`), `_DocumentActionsSheetState:204` (`State`).
- **I** 3 → [J227](01_catalog_a.md#j227) · **I** 4 → [J506](01_catalog_a.md#j506)
- Вне lib · `flutter`.

<a id="j808"></a>
### J808 · [`lib/widgets/receipt_file_drop_zone.dart`](../../lib/widgets/receipt_file_drop_zone.dart)

библиотека · 343 строк · 7 объявл. · из main NW

- `function` — `_isIgnoredSystemFilename:11`, `_fileExtensionLower:22`, `_resolveDropItemName:29`, `extractReceiptFilesFromDropItems:90`.
- `class` — `DroppedReceiptExtractionResult:38`, `ReceiptFileDropZone:176` (`StatefulWidget`), `_ReceiptFileDropZoneState:205` (`State`).
- **I** 6 → [J232](01_catalog_b.md#j232) · **I** 7 → [J558](01_catalog_k.md#j558) · **I** 8 → [J809](01_catalog_b.md#j809)
- Вне lib · `dart:typed_data`, `desktop_drop`, `flutter`.

<a id="j809"></a>
### J809 · [`lib/widgets/receipt_reconcile_sheet.dart`](../../lib/widgets/receipt_reconcile_sheet.dart)

библиотека · 3 524 строк · 8 объявл. · из main NW

- `function` — `confirmReceiptUndo:19`, `showReceiptReconcileSheet:305`.
- `class` — `PickedReceiptFile:296`, `_EditableServiceRow:343`, `ReceiptReconcileSheet:362` (`ConsumerStatefulWidget`), `_ReceiptReconcileSheetState:391` (`ConsumerState`), `_ReconcileDateField:3249` (`StatefulWidget`), `_ReconcileDateFieldState:3284` (`State`).
- **I** 8 → [J227](01_catalog_a.md#j227) · **I** 9 → [J232](01_catalog_b.md#j232) · **I** 10 → [J506](01_catalog_a.md#j506) · **I** 11 → [J519](01_catalog_k.md#j519) · **I** 12 → [J524](01_catalog_b.md#j524) · **I** 13 → [J558](01_catalog_k.md#j558) · **I** 14 → [J753](01_catalog_k.md#j753) · **I** 15 → [J791](01_catalog_k.md#j791) · **I** 16 → [J808](01_catalog_b.md#j808)
- Вне lib · `dart:async`, `dart:convert`, `dart:typed_data`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="b08"></a>
## B08 · QR-платежи, счета и подключение Сбера

Файлов 13, самостоятельных библиотек 13, частей 0. [Связи области](01_matrix.md#b08).

<a id="j365"></a>
### J365 · [`lib/screens/qr_payments/decision_screen.dart`](../../lib/screens/qr_payments/decision_screen.dart)

библиотека · 447 строк · 5 объявл. · из main NW

- `var` — `_choices:13`, `_directions:19`.
- `class` — `QrDecisionScreen:25` (`ConsumerStatefulWidget`), `_QrDecisionScreenState:34` (`ConsumerState`), `QrDecisionCard:392` (`ConsumerWidget`).
- **I** 4 → [J070](01_catalog_f.md#j070) · **I** 5 → [J082](01_catalog_f.md#j082) · **I** 6 → [J132](01_catalog_f.md#j132) · **I** 7 → [J227](01_catalog_a.md#j227) · **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J506](01_catalog_a.md#j506) · **I** 10 → [J516](01_catalog_b.md#j516) · **I** 11 → [J597](01_catalog_k.md#j597)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j366"></a>
### J366 · [`lib/screens/qr_payments/invoice_status.dart`](../../lib/screens/qr_payments/invoice_status.dart)

библиотека · 186 строк · 2 объявл. · из main NW

- `class` — `QrInvoiceStatus:12` (`ConsumerStatefulWidget`), `_QrInvoiceStatusState:38` (`ConsumerState`).
- **I** 6 → [J248](01_catalog_k.md#j248) · **I** 7 → [J516](01_catalog_b.md#j516) · **I** 8 → [J598](01_catalog_k.md#j598)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j367"></a>
### J367 · [`lib/screens/qr_payments/qr_guidance.dart`](../../lib/screens/qr_payments/qr_guidance.dart)

библиотека · 95 строк · 1 объявл. · из main NW

- `class` — `QrBankNotice:11` (`ConsumerWidget`).
- **I** 4 → [J506](01_catalog_a.md#j506) · **I** 5 → [J535](01_catalog_b.md#j535) · **I** 6 → [J543](01_catalog_a.md#j543) · **I** 7 → [J369](01_catalog_b.md#j369)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j368"></a>
### J368 · [`lib/screens/qr_payments/review_screen.dart`](../../lib/screens/qr_payments/review_screen.dart)

библиотека · 518 строк · 4 объявл. · из main NW

- `class` — `QrReviewScreen:15` (`ConsumerStatefulWidget`), `_QrReviewScreenState:22` (`ConsumerState`), `_MatchScreen:272` (`ConsumerStatefulWidget`), `_MatchScreenState:281` (`ConsumerState`).
- **I** 4 → [J070](01_catalog_f.md#j070) · **I** 5 → [J082](01_catalog_f.md#j082) · **I** 6 → [J227](01_catalog_a.md#j227) · **I** 7 → [J248](01_catalog_k.md#j248) · **I** 8 → [J506](01_catalog_a.md#j506) · **I** 9 → [J516](01_catalog_b.md#j516) · **I** 10 → [J543](01_catalog_a.md#j543) · **I** 11 → [J597](01_catalog_k.md#j597) · **I** 12 → [J365](01_catalog_b.md#j365) · **I** 13 → [J367](01_catalog_b.md#j367)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j369"></a>
### J369 · [`lib/screens/qr_payments/sber_connection_screen.dart`](../../lib/screens/qr_payments/sber_connection_screen.dart)

библиотека · 837 строк · 17 объявл. · из main NW

- `var` — `sberCertificatePickerProvider:14`, `_sberNoticeProvider:26`.
- `function` — `_notice:36`, `_localTime:391`.
- `class` — `SberSettingsNotice:43` (`ConsumerWidget`), `SberConnectionScreen:89` (`ConsumerStatefulWidget`), `_SberConnectionScreenState:97` (`ConsumerState`), `_Connection:134` (`StatefulWidget`), `_ConnectionState:143` (`State`), `_StatusCard:319` (`StatelessWidget`), `_AccessDetails:394` (`StatelessWidget`), `_CredentialsForm:515` (`ConsumerStatefulWidget`), `_CredentialsFormState:529` (`ConsumerState`), `_RenewalConsent:773` (`StatelessWidget`).
- `enum` — `_Edit:141`.
- `typedef` — `_Keys:511`, `_Submit:512`.
- **I** 9 → [J248](01_catalog_k.md#j248) · **I** 10 → [J506](01_catalog_a.md#j506) · **I** 11 → [J535](01_catalog_b.md#j535) · **I** 12 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:async`, `dart:typed_data`, `file_picker`, `flutter`, `flutter_riverpod`, `intl`.

<a id="j505"></a>
### J505 · [`lib/services/payment_push.dart`](../../lib/services/payment_push.dart)

библиотека · 139 строк · 8 объявл. · из main NW

- `var` — `paymentPushType:13`, `paymentPushTitle:14`, `paymentPushBody:15`.
- `function` — `paymentPushEnvelope:19`, `paymentAudience:60`, `paymentDestinationAllowed:70`, `checkedPaymentDestination:86`.
- `typedef` — `PaymentDestination:68`.
- **I** 5 → [J227](01_catalog_a.md#j227) · **I** 6 → [J437](01_catalog_k.md#j437) · **I** 7 → [J493](01_catalog_k.md#j493) · **I** 8 → [J506](01_catalog_a.md#j506) · **I** 9 → [J522](01_catalog_k.md#j522) · **I** 10 → [J530](01_catalog_k.md#j530)
- Вне lib · `dart:convert`, `dio`.

<a id="j516"></a>
### J516 · [`lib/services/qr_payments_service.dart`](../../lib/services/qr_payments_service.dart)

библиотека · 466 строк · 11 объявл. · из main NW

- `var` — `qrPaymentsProvider:19`.
- `enum` — `InvoiceStatus:45`.
- `class` — `QrInvoice:47`, `QrBankTransfer:113`, `QrResolution:134`, `QrDecision:188`, `QrPaymentsService:229`.
- `typedef` — `QrDecisionPage:223`, `QrTransferPage:225`.
- `function` — `isQrBankDisconnected:419`, `qrFailure:426`.
- **I** 8 → [J227](01_catalog_a.md#j227) · **I** 9 → [J568](01_catalog_k.md#j568) · **I** 10 → [J437](01_catalog_k.md#j437) · **I** 11 → [J493](01_catalog_k.md#j493) · **I** 12 → [J506](01_catalog_a.md#j506) · **I** 13 → [J522](01_catalog_k.md#j522) · **I** 14 → [J530](01_catalog_k.md#j530) · **I** 15 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:convert`, `dio`, `flutter`, `flutter_riverpod`, `uuid`.

<a id="j533"></a>
### J533 · [`lib/services/sber_connection_http_io.dart`](../../lib/services/sber_connection_http_io.dart)

библиотека · 36 строк · 1 объявл. · из main N

- `class` — `SberHttp:3`.
- Вне lib · `dio`.

<a id="j534"></a>
### J534 · [`lib/services/sber_connection_http_web.dart`](../../lib/services/sber_connection_http_web.dart)

библиотека · 53 строк · 1 объявл. · из main W

- `class` — `SberHttp:8`.
- Вне lib · `dart:async`, `dart:js_interop`, `web`.

<a id="j535"></a>
### J535 · [`lib/services/sber_connection_service.dart`](../../lib/services/sber_connection_service.dart)

библиотека · 379 строк · 12 объявл. · из main NW

- `var` — `sberCertificateLimit:17`, `sberReminderType:18`, `sberHttpFactoryProvider:91`, `sberConnectionProvider:95`, `_expired:143`, `_invalid:146`, `_changed:149`.
- `function` — `canManageSber:20`.
- `class` — `SberConnectionError:25`, `SberConnectionStatus:32`, `SberConnectionService:68`, `_Service:153`.
- **I** 7 → [J248](01_catalog_k.md#j248) · **I** 8 → [J437](01_catalog_k.md#j437) · **I** 9 → [J445](01_catalog_k.md#j445) · **I** 10 → [J506](01_catalog_a.md#j506) · **I** 11 → [J533](01_catalog_b.md#j533) · **I+** 12 → [J534](01_catalog_b.md#j534) · **I** 13 → [J536](01_catalog_a.md#j536) · **I** 14 → [J537](01_catalog_k.md#j537) · **I** 15 → [J543](01_catalog_a.md#j543)
- Вне lib · `dart:convert`, `dart:typed_data`, `flutter`, `flutter_riverpod`.

<a id="j582"></a>
### J582 · [`lib/utils/gost_qr_builder.dart`](../../lib/utils/gost_qr_builder.dart)

библиотека · 132 строк · 3 объявл. · из main NW

- `function` — `receiptQrBytes:7`.
- `class` — `OfflineQrResult:20`, `GostQrBuilder:35`.
- **I** 3 → [J568](01_catalog_k.md#j568)
- Вне lib · `dart:convert`, `dart:typed_data`.

<a id="j601"></a>
### J601 · [`lib/utils/pdf_qr.dart`](../../lib/utils/pdf_qr.dart)

библиотека · 87 строк · 2 объявл. · из main NW

- `function` — `pdfQrCode:24`, `pdfUrlQrCode:53`.
- Вне lib · `dart:typed_data`, `pdf`, `qr_flutter`.

<a id="j645"></a>
### J645 · [`lib/widgets/bank_qr_image.dart`](../../lib/widgets/bank_qr_image.dart)

библиотека · 48 строк · 1 объявл. · из main NW

- `class` — `BankQrImage:10` (`StatelessWidget`).
- **I** 6 → [J582](01_catalog_b.md#j582)
- Вне lib · `dart:typed_data`, `flutter`, `qr_flutter`.

<a id="b09"></a>
## B09 · Задолженность и юридические дела

Файлов 7, самостоятельных библиотек 7, частей 0. [Связи области](01_matrix.md#b09).

<a id="j217"></a>
### J217 · [`lib/models/legal_case_models.dart`](../../lib/models/legal_case_models.dart)

библиотека · 730 строк · 14 объявл. · из main NW

- `var` — `kLegalDecisionMaxFileBytes:7`, `kLegalDecisionAllowedExtensions:10`.
- `enum` — `LegalCaseStage:23`, `LegalRecoveryStatus:77`, `LegalDeliveryMethod:104`, `LegalRecoveryMethod:126`.
- `function` — `_isPreviewableMimeOrName:147`.
- `class` — `LegalCaseSummary:165`, `LegalCaseEventItem:418`, `LegalCaseDetail:542`, `LegalCaseListItem:608`, `LegalCaseCounts:638`, `LegalCaseListResponse:680`, `LegalDecisionFileDownload:718`.
- **I** 3 → [J555](01_catalog_k.md#j555) · **I** 4 → [J558](01_catalog_k.md#j558)
- Вне lib · `dart:typed_data`, `flutter`.

<a id="j319"></a>
### J319 · [`lib/screens/debt_notices_screen.dart`](../../lib/screens/debt_notices_screen.dart)

библиотека · 3 162 строк · 15 объявл. · из main NW

- `var` — `_serviceLabels:34`, `_accountPickerPageSize:2509`.
- `function` — `_parseNoticeAmount:44`, `_noticeBreakdown:53`, `_noticeServiceLabel:64`, `_formatPeriod:69`, `_periodText:74`, `generateDebtNoticesPdf:86`, `_pdfInfoRow:207`.
- `class` — `DebtNoticesScreen:222` (`ConsumerStatefulWidget`), `_DebtNoticesScreenState:229` (`ConsumerState`), `_AccountPickerDialog:2492` (`StatefulWidget`), `_AccountPickerDialogState:2511` (`State`), `_MassSendAnnouncementsDialog:2711` (`StatefulWidget`), `_MassSendAnnouncementsDialogState:2739` (`State`).
- **I** 15 → [J217](01_catalog_b.md#j217) · **I** 16 → [J227](01_catalog_a.md#j227) · **I** 17 → [J437](01_catalog_k.md#j437) · **I** 18 → [J447](01_catalog_k.md#j447) · **I** 19 → [J506](01_catalog_a.md#j506) · **I** 20 → [J519](01_catalog_k.md#j519) · **I** 21 → [J558](01_catalog_k.md#j558) · **I** 22 → [J615](01_catalog_k.md#j615) · **I** 23 → [J609](01_catalog_k.md#j609) · **I** 24 → [J610](01_catalog_k.md#j610)
- **I** 25 → [J753](01_catalog_k.md#j753) · **I** 26 → [J757](01_catalog_b.md#j757) · **I** 27 → [J758](01_catalog_b.md#j758) · **I** 28 → [J777](01_catalog_k.md#j777) · **I** 29 → [J295](01_catalog_i.md#j295) · **I** 30 → [J320](01_catalog_b.md#j320) · **I** 31 → [J420](01_catalog_i.md#j420) · **I+** 31 → [J419](01_catalog_k.md#j419) · **I** 32 → [J570](01_catalog_h.md#j570)
- Вне lib · `dart:async`, `dio`, `flutter`, `flutter_riverpod`, `intl`, `path_provider`, `pdf`, `share_plus`, `universal_io`, `url_launcher`.

<a id="j320"></a>
### J320 · [`lib/screens/debt_recovery_guide_screen.dart`](../../lib/screens/debt_recovery_guide_screen.dart)

библиотека · 1 023 строк · 2 объявл. · из main NW

- `class` — `DebtRecoveryGuideScreen:16` (`ConsumerStatefulWidget`), `_DebtRecoveryGuideScreenState:24` (`ConsumerState`).
- **I** 3 → [J227](01_catalog_a.md#j227) · **I** 4 → [J506](01_catalog_a.md#j506) · **I** 5 → [J558](01_catalog_k.md#j558) · **I** 6 → [J753](01_catalog_k.md#j753) · **I** 7 → [J295](01_catalog_i.md#j295) · **I** 8 → [J322](01_catalog_b.md#j322) · **I** 9 → [J357](01_catalog_a.md#j357) · **I** 10 → [J360](01_catalog_b.md#j360) · **I** 11 → [J403](01_catalog_d.md#j403) · **I+** 11 → [J419](01_catalog_k.md#j419)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j475"></a>
### J475 · [`lib/services/legal_case_service.dart`](../../lib/services/legal_case_service.dart)

библиотека · 252 строк · 2 объявл. · из main NW

- `var` — `legalCaseServiceProvider:8`.
- `class` — `LegalCaseService:14`.
- **I** 4 → [J217](01_catalog_b.md#j217) · **I** 5 → [J437](01_catalog_k.md#j437)
- Вне lib · `dart:typed_data`, `dio`, `flutter_riverpod`.

<a id="j677"></a>
### J677 · [`lib/widgets/debt_backfill_dialog.dart`](../../lib/widgets/debt_backfill_dialog.dart)

библиотека · 1 428 строк · 4 объявл. · из main NW

- `function` — `pickDefaultDebtBackfillAnchor:22`, `showDebtBackfillDialog:45`.
- `class` — `DebtBackfillDialog:72` (`ConsumerStatefulWidget`), `_DebtBackfillDialogState:96` (`ConsumerState`).
- **I** 5 → [J437](01_catalog_k.md#j437) · **I** 6 → [J491](01_catalog_b.md#j491) · **I** 7 → [J495](01_catalog_k.md#j495) · **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J558](01_catalog_k.md#j558) · **I** 10 → [J572](01_catalog_k.md#j572) · **I** 11 → [J597](01_catalog_k.md#j597) · **I** 12 → [J753](01_catalog_k.md#j753) · **I** 13 → [J777](01_catalog_k.md#j777)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j757"></a>
### J757 · [`lib/widgets/legal_case_badge.dart`](../../lib/widgets/legal_case_badge.dart)

библиотека · 137 строк · 1 объявл. · из main NW

- `class` — `LegalCaseStatusBadge:12` (`StatelessWidget`).
- **I** 2 → [J217](01_catalog_b.md#j217) · **I** 3 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`.

<a id="j758"></a>
### J758 · [`lib/widgets/legal_case_sheet.dart`](../../lib/widgets/legal_case_sheet.dart)

библиотека · 2 067 строк · 4 объявл. · из main NW

- `class` — `PickedLegalFile:20`, `LegalCaseSheet:64` (`ConsumerStatefulWidget`), `_LegalCaseSheetState:92` (`ConsumerState`).
- `function` — `showLegalCaseSheet:29`.
- **I** 7 → [J217](01_catalog_b.md#j217) · **I** 8 → [J227](01_catalog_a.md#j227) · **I** 9 → [J447](01_catalog_k.md#j447) · **I** 10 → [J475](01_catalog_b.md#j475) · **I** 11 → [J506](01_catalog_a.md#j506) · **I** 12 → [J519](01_catalog_k.md#j519) · **I** 13 → [J558](01_catalog_k.md#j558) · **I** 14 → [J753](01_catalog_k.md#j753) · **I** 15 → [J757](01_catalog_b.md#j757) · **I** 16 → [J760](01_catalog_k.md#j760)
- **I** 17 → [J791](01_catalog_k.md#j791)
- Вне lib · `dart:async`, `dart:typed_data`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`.

<a id="b10"></a>
## B10 · Финансовый аудит начислений

Файлов 5, самостоятельных библиотек 3, частей 2. [Связи области](01_matrix.md#b10).

<a id="j297"></a>
### J297 · [`lib/screens/audit_finance_screen.dart`](../../lib/screens/audit_finance_screen.dart)

библиотека · 618 строк · 3 объявл. · из main NW

- `class` — `AuditFinanceScreen:19` (`ConsumerStatefulWidget`), `_AuditFinanceScreenState:28` (`ConsumerState`), `_FilterOption:614`.
- **I** 4 → [J191](01_catalog_a.md#j191) · **I** 5 → [J237](01_catalog_a.md#j237) · **I** 6 → [J426](01_catalog_a.md#j426) · **I** 7 → [J543](01_catalog_a.md#j543) · **I** 8 → [J207](01_catalog_f.md#j207) · **I** 9 → [J573](01_catalog_b.md#j573) · **I** 10 → [J558](01_catalog_k.md#j558) · **I** 11 → [J572](01_catalog_k.md#j572) · **I** 12 → [J610](01_catalog_k.md#j610) · **I** 13 → [J753](01_catalog_k.md#j753)
- **I** 14 → [J686](01_catalog_b.md#j686)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j573"></a>
### J573 · [`lib/utils/finance_audit.dart`](../../lib/utils/finance_audit.dart)

библиотека · 665 строк · 10 объявл. · из main NW

- `class` — `FinanceAudit:15`.
- `function` — `_text:633`, `_number:639`, `_rub:644`, `_period:646`, `_translated:654`, `_cashMessage:656`, `_meaningfulMessage:661`.
- `var` — `_russian:650`, `_operationNote:651`.
- **I** 3 → [J191](01_catalog_a.md#j191) · **I** 4 → [J207](01_catalog_f.md#j207) · **I** 5 → [J217](01_catalog_b.md#j217) · **I** 6 → [J223](01_catalog_b.md#j223) · **I** 7 → [J553](01_catalog_a.md#j553) · **I** 8 → [J597](01_catalog_k.md#j597) · **P** 10 → [J575](01_catalog_b.md#j575) · **P** 11 → [J574](01_catalog_b.md#j574)
- Вне lib · `intl`.

<a id="j574"></a>
### J574 · [`lib/utils/finance_audit_address.dart`](../../lib/utils/finance_audit_address.dart)

часть · [J573](01_catalog_b.md#j573) · 96 строк · 4 объявл. · из main NW

- `var` — `_addressKeys:3`, `_premisesSuffix:26`.
- `class` — `PaymentAuditAddress:16`.
- `function` — `_paymentAddress:31`.
- `part of` на строке 1 → [J573](01_catalog_b.md#j573).

<a id="j575"></a>
### J575 · [`lib/utils/finance_audit_labels.dart`](../../lib/utils/finance_audit_labels.dart)

часть · [J573](01_catalog_b.md#j573) · 242 строк · 23 объявл. · из main NW

- `var` — `_actions:3`, `_objects:39`, `_entities:61`, `_ignore:67`, `_markers:75`, `_pairKeys:77`, `_explanations:78`, `_periodKeys:80`, `_dates:84`, `_readingFields:85`, `_money:86`, `_serviceField:93`.
- `var` — `_components:94`, `_services:99`, `_stages:109`, `_recovery:110`, `_methods:111`, `_noticeTypes:115`, `_statuses:116`, `_scenarios:126`, `_sources:134`, `_modes:148`, `_labels:157`.
- `part of` на строке 1 → [J573](01_catalog_b.md#j573).

<a id="j686"></a>
### J686 · [`lib/widgets/finance_audit_card.dart`](../../lib/widgets/finance_audit_card.dart)

библиотека · 348 строк · 2 объявл. · из main NW

- `class` — `FinanceAuditCard:9` (`StatelessWidget`), `_PaymentFieldRow:304` (`StatelessWidget`).
- **I** 2 → [J553](01_catalog_a.md#j553) · **I** 3 → [J558](01_catalog_k.md#j558) · **I** 4 → [J573](01_catalog_b.md#j573) · **I** 5 → [J753](01_catalog_k.md#j753) · **I** 6 → [J756](01_catalog_k.md#j756)
- Вне lib · `flutter`.
