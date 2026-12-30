# Этап 1. Инфраструктура в других модулях

[Карта сервисов](01_services.md) · [Регистрация и потребители](01_services_di.md) · [Вызовы клиентов](01_services_clients.md)

В этом указателе 135 файлов с реализациями вне двух основных каталогов. Дополнительные обращения из представлений перечислены в индексах клиентов и Riverpod. Для Drift показан вход в базу, список таблиц находится в аннотации `lib/database/database.dart:967` и прилегающем блоке.

Строки после имён относятся к файлу в заголовке. Для каждой реализации показаны точки входа и до двух входящих директив из разных разделов. Знак `?` у директивы обозначает условную ветвь. У частей библиотеки указан родитель через `part`. Ссылки Riverpod ведут к первому вызову доступа для каждого имени в этом файле. Перечень методов служит указателем, конструкторы и вспомогательные члены классов выборочно опущены.

## Drift и контекст локальных данных (5)

### `lib/database/database.dart`

Регистрация AppDatabase и схема локальных таблиц.

- Riverpod `databaseProvider:1088`
- Класс `AppDatabase:996` → `schemaVersion:1038`, `migration:1041`, `_upgradeTableColumns:1071`
- Доступ к провайдерам `offlineIdentityProvider:1089`
- Подключение из `import` `lib/providers/chat_providers.dart:10`, `import` `lib/models/cashier_detail_models.dart:3`

### `lib/database/offline_identity.dart`

Выбор локального профиля по серверу, пользователю и организации.

- Riverpod `offlineIdentityProvider:17`
- Класс `OfflineIdentityNotifier:22` → `clear:35`, `subject:41`, `serverKey:51`, `activate:56`, `copyLegacyOutbox:97`
- Подключение из `import` `lib/main.dart:57`, `import` `lib/providers/action_log_providers.dart:2`

### `lib/database/connection.dart`

Платформенный выбор исполнителя запросов.

- Функции `openAppDatabaseConnection:5`
- Подключение из `import` `lib/database/database.dart:4`

### `lib/database/connection_native.dart`

Файл SQLite и фоновый исполнитель Drift.

- Функции `openAppDatabaseConnection:8`, `openNativeCache:24`
- Подключение из `import` `lib/database/connection.dart:2`

### `lib/database/connection_web.dart`

База WasmDatabase через sqlite3.wasm и drift_worker.js.

- Функции `openAppDatabaseConnection:6`
- Подключение из `import?` `lib/database/connection.dart:3`

## Финансовые клиенты и синхронизация (28)

### `lib/finance/finance_api.dart`

Сеанс запросов к /finance, удалённое и локальное чтение, загрузка байтов.

- Riverpod `financeApiProvider:33`
- Класс `FinanceApi:113` → `enableOffline:119`, `close:148`, `_request:170`, `_remote:190`, `get:267`, `post:270`, `put:273`, `patch:276`, `delete:279`, `bytes:281`
- Расширение `FinanceFresh:290` → `startFinanceSync:292`, `getFresh:297`
- Типы `_SessionChanged:312`
- Функции `financeError:316`, `formatMoney:366`, `parseMoney:383`
- Доступ к провайдерам `currentOrganizationProvider:34`, `currentOrganizationFunctionProvider:35`, `tenantSessionProvider:36`, `offlineIdentityProvider:37`, `permissionStateProvider:38`, `dioProvider:47`, `isOfflineProvider:98`, `canReadOfflineProvider:99`, `canEditOfflineProvider:100`
- Подключение из `import` `lib/main.dart:9`, `import` `lib/screens/cashier_detail/cashier_operation_panel.dart:8`

### `lib/finance/finance_offline.dart`

Снимки, проверка доступа, черновики и опрос изменений.

- Класс `_LocalFinance:23` → `offline:81`, `pending:83`, `denied:85`, `snapshotTime:87`, `notify:96`, `network:112`, `_poll:120`, `_refresh:175`, `reconnect:189`, `openQueue:198`, `readDraft:214`, `saveDraft:223`
  - `deleteDraft:231`, `request:255`, `_revalidate:334`, `_fetch:359`, `_snapshot:408`, `_readOffline:423`
- Типы `FinanceOfflineException:4`
- Подключение из `part` `lib/finance/finance_api.dart:28`

### `lib/finance/finance_pending.dart`

Сохранение и отправка отложенных финансовых операций.

- Класс `_PendingFinance:5` → `refreshCount:13`, `save:60`, `load:122`, `discard:152`, `submit:153`, `_act:155`
- Подключение из `part` `lib/finance/finance_api.dart:29`

### `lib/finance/finance_sync.dart`

Связь API с синхронизацией через Expando и подписка виджетов.

- Класс `FinanceSync:6` → `changes:8`, `changed:9`, `offline:13`, `snapshotTime:14`, `denied:15`, `pending:16`, `readDraft:17`, `saveDraft:18`, `deleteDraft:19`, `openQueue:20`, `reconnect:21`
- Примесь `FinanceLiveState:34` → `watchFinance:42`
- Типы `FinanceSyncBar:80`
- Функции `bindFinanceSync:30`, `financeSyncFor:31`, `financeIsOffline:32`
- Подключение из `import` `lib/screens/qr_payments/decision_screen.dart:5`, `import` `lib/finance/activity/screens.dart:15`

### `lib/finance/finance_live.dart`

Опрос с учётом жизненного цикла приложения и доступности сети.

- Класс `FinanceLive:9` → `start:43`, `didChangeAppLifecycleState:54`, `setOffline:63`, `_poll:98`, `close:164`
- Подключение из `import` `lib/finance/finance_api.dart:10`

### `lib/finance/finance_queue.dart`

Просмотр очереди и обработка отложенных изменений.

- Класс `_ReviewState:80` → `_act:111`, `_open:213`
- Типы `FinanceQueue:15`
- Доступ к провайдерам `financeApiProvider:43`, `permissionStateProvider:217`
- Подключение из `import` `lib/finance/finance_api.dart:11`

### `lib/finance/finance_vault.dart`

Последовательный доступ к записям области FinanceVault.

- Класс `FinanceVault:10` → `_run:24`, `read:37`, `write:40`, `remove:43`, `clear:45`, `keys:47`
- Подключение из `import` `lib/finance/advances/activity.dart:12`

### `lib/finance/finance_vault_memory.dart`

Хранение записей в памяти.

- Класс `VaultStore:6` → `read:11`, `write:18`, `keys:35`, `remove:41`, `clear:46`
- Подключение из `import` `lib/finance/finance_vault.dart:5`

### `lib/finance/finance_vault_native.dart`

Файловое хранилище и работа с ключами через appSecureStorage.

- Класс `_Keys:26` → `name:37`
- Класс `VaultStore:71` → `_folder:76`, `_records:90`, `_keys:99`, `_load:115`, `read:131`, `write:139`, `_trim:163`, `keys:179`, `remove:200`, `clear:208`
- Подключение из `import?` `lib/finance/finance_vault.dart:6`

### `lib/finance/finance_setup.dart`

Общая работа с настройками, локальным черновиком и отправкой.

- Примесь `FinanceSettingEditor:20` → `sync:29`, `draftName:31`, `currentDescription:32`, `inputs:33`, `fill:34`, `fetch:35`, `validSession:37`, `dirty:41`, `conflict:42`, `canSubmit:43`, `load:55`, `_storeDraft:101`
  - `_restore:144`, `commit:196`, `localControls:261`
- Класс `_FinanceSetupState:352` → `zoneError:360`, `pickZone:369`, `draftName:430`, `currentDescription:433`, `inputs:437`, `fill:443`, `day:460`, `fetch:463`, `save:479`, `dates:520`, `checks:536`, `settings:724`
- Типы `FinanceSetup:11`
- Доступ к провайдерам `financeApiProvider:22`
- Подключение из `import` `lib/finance/finance_home.dart:21`

### `lib/finance/advances/api.dart`

Подотчёт, команды, загрузка файлов и учёт запросов через отдельный FinanceApi.

- Riverpod `advanceApiProvider:100`
- Класс `AdvanceScope:33` → `state:55`, `can:56`, `refresh:58`, `open:59`, `upload:60`, `command:62`
- Класс `AdvanceApi:126` → `close:148`, `_run:171`, `get:188`, `post:204`, `bytes:207`, `save:210`, `upload:239`, `command:320`, `_send:369`, `_lookup:430`, `_forget:443`, `_finish:452`
- Типы `AdvanceException:91`
- Доступ к провайдерам `tenantSessionProvider:101`, `currentOrganizationFunctionProvider:102`, `permissionStateProvider:103`, `offlineIdentityProvider:104`, `currentOrganizationProvider:105`, `dioProvider:106`
- Подключение из `import` `lib/main.dart:11`, `import` `lib/screens/command_palette.dart:9`

### `lib/finance/advances/assist_links.dart`

Получение набора прав меню подотчёта.

- Riverpod `advanceMenuProvider:30`
- Функции `canSearchAdvances:25`, `canUseAssist:26`, `advanceMenu:59`, `advanceSearchGroup:73`
- Доступ к провайдерам `currentOrganizationProvider:33`, `tenantSessionProvider:34`, `currentOrganizationFunctionProvider:35`, `permissionStateProvider:36`, `advanceApiProvider:38`
- Подключение из `import` `lib/screens/ai_analytics_screen.dart:7`, `import` `lib/widgets/house_detail/house_detail_sheet.dart:6`

### `lib/finance/advances/assist_spotlight.dart`

Передача поисковых записей и получение выбранного перехода по системному каналу.

- Класс `_SpotlightState:19` → `enabled:21`, `_sync:51`, `_take:61`
- Типы `AdvanceSpotlight:13`
- Доступ к провайдерам `tenantSessionProvider:31`, `advanceMenuProvider:32`
- Подключение из `import` `lib/screens/map_screen.dart:15`

### `lib/finance/advances/tasks_push.dart`

Проверка цели уведомления по задаче подотчёта.

- Функции `advanceAudience:11`, `advanceEnvelope:20`, `advanceTaskRoute:63`, `checkedAdvanceDestination:88`
- Подключение из `import` `lib/main.dart:12`, `import` `lib/services/mobile_push_service.dart:12`

### `lib/finance/tasks/reminder.dart`

Загрузка и проверка адресата финансового напоминания.

- Функции `financeReminderTarget:10`
- Подключение из `import` `lib/main.dart:10`

### `lib/finance/journal/accounts.dart`

Обновление справочников журнала, выбор и чтение файла подтверждения.

- Riverpod `openingProofPickerProvider:1588`
- Примесь `_LiveRead:81` → `_fetch:88`, `_refresh:90`
- Класс `_DirectoryState:137` → `title:163`, `path:164`, `empty:165`, `permitted:166`, `guide:172`, `action:173`, `_fetch:190`, `open:221`, `_visit:228`, `showPeriods:241`
- Класс `_AccountsState:344` → `permitted:346`, `showPeriods:352`, `title:354`, `path:356`, `empty:358`, `_fetch:363`, `action:426`
- Класс `_HistoryState:625` → `permitted:627`, `title:630`, `path:632`, `empty:634`
- Класс `_AccountEditState:692` → `permitted:709`, `confirmLabel:714`, `title:717`, `load:727`, `refreshLive:755`, `inputs:816`, `prepare:952`
- Класс `_PeriodsState:1020` → `title:1022`, `path:1024`, `empty:1026`, `action:1038`
- Класс `_PeriodEditState:1212` → `title:1233`, `permitted:1235`, `reviewIssue:1238`, `load:1256`, `refreshLive:1265`, `_check:1269`, `_submit:1314`, `_pickDay:1332`, `inputs:1459`, `prepare:1536`
- Класс `_ProofUploadState:1624` → `title:1628`, `confirmLabel:1630`, `permitted:1632`, `load:1635`, `_select:1637`, `inputs:1677`, `prepare:1697`
- Класс `_ProofBodyState:1753` → `_fetch:1770`
- Типы `AccountsScreen:337`, `PeriodsScreen:1014`
- Функции `_proofBytes:1599`
- Доступ к провайдерам `financeApiProvider:140`, `permissionStateProvider:143`, `openingProofPickerProvider:1644`
- Подключение из `part` `lib/finance/journal/forms.dart:19`

### `lib/finance/payroll/screens.dart`

Общая загрузка и обновление данных зарплаты.

- Примесь `_PayrollRead:184` → `_load:190`, `_refresh:198`
- Типы `PayrollScreen:69`
- Функции `_open:237`
- Доступ к провайдерам `financeApiProvider:77`, `permissionStateProvider:78`
- Подключение из `import` `lib/finance/finance_home.dart:28`

### `lib/finance/payroll/payment_recovery.dart`

Блокировка хранилища и восстановление идентификаторов платежа.

- Riverpod `payrollStorageLockProvider:7`
- Класс `_Receipts:24` → `_read:34`, `_write:53`, `load:64`, `reserve:67`, `clear:80`
- Подключение из `part` `lib/finance/payroll/payments.dart:20`

### `lib/finance/purchases/screens.dart`

Контекст закупки и загрузка актуального заказа.

- Класс `_PurchaseWorkspaceState:173` → `_retryContext:179`
- Класс `_Session:268` → `liveOrder:277`, `can:287`, `today:290`
- Типы `PurchasesScreen:66`, `PurchaseSettingsScreen:87`
- Функции `_open:63`
- Доступ к провайдерам `financeApiProvider:176`, `permissionStateProvider:207`, `offlineIdentityProvider:208`
- Подключение из `import` `lib/finance/finance_home.dart:30`

### `lib/finance/purchases/drafts.dart`

Хранение черновика и проверка прав и заказа.

- Класс `_Draft:75` → `restore:97`, `changed:193`, `flush:200`, `clear:218`
- Класс `_DraftNotice:241` → `_discard:245`
- Функции `_deleteDraft:41`, `_clearAfterDecision:46`, `_verifyAccess:295`, `_verifyOrder:306`
- Подключение из `part` `lib/finance/purchases/screens.dart:27`

### `lib/finance/purchases/incident_block.dart`

Связь закупок с обращением и проверка перед удалением.

- Класс `_OrdersCardState:193` → `_reload:216`, `_open:248`
- Класс `_CompletionState:527` → `_liveUpdate:575`, `_run:594`, `_refresh:615`, `_save:652`
- Типы `IncidentPurchaseBlock:74`
- Функции `_review:39`, `_orders:64`, `canDeleteIncidentWithPurchases:387`, `_emergency:421`, `reviewIncidentPurchases:454`
- Доступ к провайдерам `permissionStateProvider:90`, `currentOrganizationFunctionProvider:91`, `financeApiProvider:120`, `isOfflineProvider:122`, `allIncidentsProvider:130`
- Подключение из `import` `lib/screens/incident_detail_screen.dart:6`

### `lib/finance/annual/drafts.dart`

Черновик годового отчёта.

- Расширение `_RawReport:5` → `raw:6`, `draft:18`, `restored:30`, `applyRaw:44`
- Класс `_DraftSlot:91` → `key:101`, `_serial:107`, `read:117`, `_ensureCurrent:134`, `write:143`, `writeSnapshot:145`, `remove:157`
- Подключение из `part` `lib/finance/annual/screens.dart:22`

### `lib/finance/building_year/drafts.dart`

Черновик по дому и году.

- Класс `_DraftStore:21` → `forApi:26`, `_run:33`, `read:44`, `save:45`, `remove:47`
- Подключение из `part` `lib/finance/building_year/screens.dart:17`

### `lib/finance/bank/live.dart`

Состояние синхронизации, действия после запроса и банковский черновик.

- Типы `_BankPage:5`, `_BankDraft:57`
- Функции `_afterRequest:38`
- Подключение из `part` `lib/finance/bank/screens.dart:16`

### `lib/finance/receipts/payment_sources.dart`

Сеанс кассы, выбор смены и получение источников оплаты.

- Riverpod `cashierSessionProvider:15`, `cashierFinanceEnabledProvider:22`, `_sourceReviewProvider:82`, `cashierPausedProvider:86`, `canInspectReceiptProvider:90`, `selectedShiftProvider:113`, `canAllocatePaymentProvider:125`, `paymentSourcesProvider:175`
- Класс `_CashierPaused:38` → `updateFrom:51`
- Класс `_SourceReview:61` → `requireCheck:70`, `clear:75`
- Класс `_SelectedShift:103` → `select:110`
- Класс `_PaymentSourcePickerState:240` → `_refresh:259`
- Типы `PaymentSources:130`, `PaymentSourcePicker:215`
- Функции `acceptedCashierCents:196`
- Доступ к провайдерам `currentOrganizationProvider:17`, `tenantSessionProvider:18`, `currentOrganizationFunctionProvider:23`, `permissionStateProvider:24`, `cashierSessionProvider:43`, `_sourceReviewProvider:45`, `financeApiProvider:66`, `cashierFinanceEnabledProvider:126`, `isOfflineProvider:179`, `cashierPausedProvider:190`, `paymentSourcesProvider:262`, `canAllocatePaymentProvider:335`
- Подключение из `import` `lib/screens/cashier_detail/cashier_detail_screen.dart:9`, `import` `lib/finance/receipts/payment_reversal.dart:9`

### `lib/finance/receipts/payment_draft.dart`

Чтение, запись и очистка черновика платежа.

- Класс `_PaymentDraftState:26` → `_read:40`, `_run:44`, `_save:59`, `_delete:67`
- Типы `_PaymentDraft:8`
- Функции `_finishPayment:116`
- Подключение из `part` `lib/finance/receipts/screens.dart:32`

### `lib/finance/receipts/bank_proof.dart`

Выбор и отправка подтверждения платежа.

- Riverpod `bankProofPickerProvider:13`
- Класс `_BankProofFormState:121` → `active:130`, `_select:142`
- Типы `_BankProofCard:28`, `_BankProofForm:112`
- Доступ к провайдерам `permissionStateProvider:36`, `financeApiProvider:132`, `bankProofPickerProvider:149`
- Подключение из `part` `lib/finance/receipts/screens.dart:31`

### `lib/finance/reports/preferences.dart`

Чтение и сохранение настроек отчёта.

- Класс `_ReportPreferences:5` → `read:31`, `write:46`
- Подключение из `part` `lib/finance/reports/screens.dart:20`

## Реестр управления (6)

### `lib/management_registry/registry_service.dart`

Клиент /management-registry, права, редакция, страницы и запись.

- Riverpod `registryServiceProvider:78`, `registryAccessProvider:86`, `_registryUpdates:103`, `registryRevisionProvider:113`, `registryPageProvider:141`
- Класс `RegistryAccess:27` → `allows:39`, `source:41`, `covers:46`, `canPublish:51`, `canImport:52`, `canUploadGji:55`, `canUpload:56`, `canEditCompanies:57`, `canAssign:59`, `canDecideFor:60`, `sameGrant:66`
- Класс `RegistryService:194` → `close:199`, `get:238`, `submit:254`, `original:279`, `markSubscriptionsRead:290`, `feedback:293`, `subscriptions:299`, `_readerCommand:309`, `adminTemplate:324`, `exportHouses:331`, `_xlsx:338`, `saveGisManual:366`
  - `saveGisPlacement:369`, `houseDuplicates:372`, `classifyHouseDuplicate:375`, `houseMergePreview:389`, `saveHouseMerge:394`, `linkLocation:416`
- Функции `registryRequest:136`, `refreshRegistry:188`
- Доступ к провайдерам `currentOrganizationProvider:79`, `offlineIdentityProvider:80`, `dioProvider:81`, `isOfflineProvider:89`, `realtimeEventBusProvider:91`, `registryServiceProvider:97`, `_registryUpdates:117`, `registryAccessProvider:152`, `registryRevisionProvider:158`, `registryPageProvider:191`
- Подключение из `import` `lib/management_registry/gis_manual_dialog.dart:13`

### `lib/management_registry/map_registry.dart`

Снимок для карты, загрузка изменений, поток и перезагрузка.

- Riverpod `_stream:347`, `registryMapProvider:450`
- Класс `RegistryMapSnapshot:59` → `mergeFor:89`, `directoryRows:97`, `displayAssignment:124`, `company:164`, `assignmentSource:169`, `gisCompanyFallback:178`, `gisRecordLabel:187`, `discrepancyLabel:190`, `discrepancy:201`, `gisUnconfirmed:203`
- Функции `registryGisPossible:28`, `registryGisRecordLabel:33`, `registryGisUnconfirmed:53`, `registryCompanyLabel:207`, `loadRegistryChanges:247`, `readsRegistryMap:340`, `reloadRegistryMap:461`
- Доступ к провайдерам `offlineCacheStoreProvider:349`, `isOfflineProvider:350`, `registryServiceProvider:351`, `realtimeEventBusProvider:376`, `registryRevisionProvider:383`, `permissionStateProvider:451`, `offlineIdentityProvider:452`, `currentOrganizationProvider:455`, `_stream:458`
- Подключение из `import` `lib/providers/map_providers.dart:1`, `import` `lib/screens/address_book_screen.dart:1`

### `lib/management_registry/gis_report_screen.dart`

Периодическое обновление сводки ГИС и экспорт CSV.

- Riverpod `registryGisReportProvider:111`
- Класс `GisCompanyGroup:256` → `issues:268`, `unchecked:270`, `add:272`
- Класс `GisReportSelection:285` → `workCounts:362`, `checked:367`, `rows:368`
- Класс `_ReportState:720` → `didChangeAppLifecycleState:818`, `_export:886`, `_openHouse:2002`, `_link:2011`, `_editGis:2047`
- Типы `RegistryGisReportScreen:615`
- Функции `registryGisCsv:428`
- Доступ к провайдерам `registryServiceProvider:114`, `isOfflineProvider:115`, `realtimeEventBusProvider:129`, `permissionStateProvider:622`, `registryGisReportProvider:625`, `locationServiceProvider:2023`, `registryPageProvider:2064`
- Подключение из `import` `lib/management_registry/management_registry_screen.dart:24`

### `lib/management_registry/registry_monitor.dart`

Подписки и обратная связь по дому.

- Именованный экземпляр `_subscriptions:9` для `/subscriptions` относится к семейству `registryPageProvider` из `lib/management_registry/registry_service.dart:141`. Отдельного объявления провайдера здесь нет.
- Класс `_SubscriptionFeedState:431` → `request:436`, `read:440`
- Класс `_SubscriptionFormState:802` → `save:818`
- Класс `_FeedbackFormState:1150` → `send:1160`
- Функции `_sendFeedback:1136`
- Доступ к провайдерам `_subscriptions:19`, `registryPageProvider:23`, `registryServiceProvider:442`, `isOfflineProvider:456`
- Подключение из `part` `lib/management_registry/management_registry_screen.dart:51`

### `lib/management_registry/registry_common.dart`

Выбор страницы реестра и переход по номеру.

- Класс `_Pager:398` → `_jump:410`
- Функции `registryTemporaryTerm:98`, `_chooseDate:517`, `_confirm:633`, `_dialog:663`
- Доступ к провайдерам `registryServiceProvider:353`, `registryAccessProvider:666`, `isOfflineProvider:673`, `permissionStateProvider:675`
- Подключение из `part` `lib/management_registry/management_registry_screen.dart:40`

### `lib/management_registry/management_registry_screen.dart`

Обновление реестра и передача импорта на сравнение.

- Перечисление `_Section:55` → `route:64`, `directory:65`
- Класс `_WorkspaceState:172` → `states:189`, `local:194`, `directId:198`, `activeFilters:202`, `didChangeAppLifecycleState:254`, `change:273`, `setQuery:295`, `_restoreCity:334`, `_chooseCity:350`, `_guide:406`, `_dateFilter:441`, `filters:452`
  - `export:716`
- Типы `_ReviewRequest:89`, `ManagementRegistryScreen:117`, `_Workspace:165`
- Функции `registryImportForComparison:70`, `continueRegistryComparison:96`
- Доступ к провайдерам `isOfflineProvider:74`, `registryServiceProvider:76`, `registryPageProvider:103`, `permissionStateProvider:195`, `offlineIdentityProvider:233`, `registryAccessProvider:243`, `registryRevisionProvider:244`, `_subscriptions:247`
- Подключение из `import` `lib/screens/address_compare_screen.dart:13`, `import` `lib/management_registry/gis_report_screen.dart:21`

## Провайдеры как источники данных (26)

### `lib/providers/connectivity_provider.dart`

Поток интерфейсов подключения и объединённый признак недоступности.

- Riverpod `connectivityProvider:5`, `noNetworkInterfaceProvider:23`, `serverUnreachableProvider:31`, `isOfflineProvider:40`, `effectiveConnectionStatusProvider:46`
- Доступ к провайдерам `connectivityProvider:24`, `serverReachabilityProvider:32`, `noNetworkInterfaceProvider:41`, `serverUnreachableProvider:42`, `connectionStatusProvider:50`
- Подключение из `import` `lib/main.dart:61`, `import` `lib/finance/finance_api.dart:8`

### `lib/providers/app_update_provider.dart`

Проверка версии по платформе и получение веб-версии.

- Riverpod `installerSupportedProvider:15`, `webVersionProvider:22`, `appUpdateVersionProvider:44`
- Доступ к провайдерам `installerMetadataClientProvider:23`, `webVersionProvider:47`, `iosUpdateChannelProvider:56`, `iosReleaseProvider:58`, `installerSupportedProvider:65`, `installerDownloadsProvider:67`
- Подключение из `import` `lib/main.dart:16`, `import` `lib/screens/main_tabs_screen.dart:4`

### `lib/providers/cached_tile_provider.dart`

Клиенты онлайн- и офлайн-тайлов, кэш Hive и повтор запросов.

- Класс `OfflineTileProvider:14` → `supportsCancelLoading:35`, `getImageWithCancelLoadingSupport:38`
- Класс `_RetryTile:52` → `onError:60`
- Класс `CachedTileProviderManager:114` → `offlineTileProvider:131`, `onlineProvider:135`, `init:159`, `_clearAndReinit:182`, `tileProvider:208`, `prefetchTile:221`
- Подключение из `import` `lib/main.dart:35`, `import` `lib/screens/map_screen.dart:18`

### `lib/providers/map_tile_provider.dart`

Сохранение выбранного источника и настроек карты.

- Riverpod `mapShowPipesProvider:228`, `mapShowUsersOnMapProvider:233`, `mapUnreadShakeEnabledProvider:238`
- Генерация `lib/providers/map_tile_provider.g.dart` → `mapTileSourceProvider:13`, `resolvedMapTileSourceProvider:66`
- Класс `MapTileSourceNotifier:150` → `_load:157`, `setSource:171`
- Класс `PersistedBoolMapNotifier:196` → `_load:211`, `setValue:220`
- Типы `MapTileSource:13`, `MapTileConfig:35`, `MapTileDisplayInfo:53`
- Функции `resolveMapTileConfig:126`, `resolvedMapTileSource:186`
- Доступ к провайдерам `mapTileSourceProvider:187`, `isDarkModeProvider:188`
- Подключение из `import` `lib/screens/map_screen.dart:77`, `import` `lib/services/offline_tile_warmer.dart:13`

### `lib/providers/map_providers.dart`

Обновление карты, выборка домов, фотографий и статусов.

- Riverpod `mapAddressSearchProvider:515`, `mapHouseScoresProvider:518`, `localMapHouseKindCountsProvider:548`, `matchingHouseCountsProvider:563`, `housePhotosProvider:723`, `boilerPhotosProvider:729`
- Генерация `lib/providers/map_providers.g.dart` → `mapDataProvider:13`, `mapSearchQueryProvider:64`, `mapFilterProvider:116`, `filteredMapDataProvider:168`, `mapSectionsProvider:209`
- Класс `MapDataState:28` → `colorStatusForBoilerHouse:121`, `colorStatusForLocation:126`
- Класс `MapData:159` → `reconcileAfterSync:337`, `_fetchInitialData:344`, `_bounded:359`, `_loadCollections:373`, `computeConnectedLocationIds:454`
- Класс `MapSearchQuery:483` → `input:492`, `update:508`
- Класс `MapFilter:535` → `setSection:539`, `setHouseKind:540`, `toggleOnlyIncidents:543`
- Типы `MapFilterState:132`, `MapIncidentHighlights:796`
- Функции `filteredMapData:580`, `mapSections:707`, `maxIncidentColorStatus:735`, `isThermalOrSupplyIncident:742`, `isBoilerOnlyIncident:757`, `computeIncidentColorStatus:769`, `computeMapIncidentHighlights:821`
- Доступ к провайдерам `offlineIdentityProvider:184`, `syncRepositoryProvider:188`, `currentOrganizationFunctionProvider:189`, `canFetchHousesProvider:269`, `isOfflineProvider:301`, `permissionStateProvider:388`, `boilerHouseServiceProvider:405`, `locationServiceProvider:407`, `incidentServiceProvider:409`, `heatingNetworkServiceProvider:411`, `mapDataProvider:500`, `mapSearchQueryProvider:516`, `mapAddressSearchProvider:519`, `registryMapProvider:523`, `mapFilterProvider:583`, `matchingHouseCountsProvider:602`, `mapHouseScoresProvider:605`
- Подключение из `import` `lib/main.dart:67`, `import` `lib/screens/command_palette.dart:14`

### `lib/providers/house_directory_providers.dart`

Подписка на изменения справочника и загрузка счётчиков домов.

- Riverpod `canFetchHousesProvider:12`, `houseKindCountsProvider:40`
- Функции `watchHouseDirectoryChanges:21`
- Доступ к провайдерам `permissionStateProvider:13`, `isOfflineProvider:16`, `realtimeEventBusProvider:24`, `locationServiceProvider:45`
- Подключение из `import` `lib/screens/address_book_screen.dart:20`, `import` `lib/widgets/house_kind_filter.dart:10`

### `lib/providers/management_company_providers.dart`

Потоки списка и деталей управляющих компаний.

- Riverpod `managementCompaniesProvider:49`, `managementCompanyDetailProvider:55`
- Функции `_companyUpdates:12`
- Доступ к провайдерам `offlineIdentityProvider:13`, `currentOrganizationProvider:14`, `realtimeEventBusProvider:15`, `managementCompanyServiceProvider:51`
- Подключение из `import` `lib/screens/management_company_detail_screen.dart:7`

### `lib/providers/meter_providers.dart`

Создание MeterService и загрузка сводки, настроек и каталога.

- Riverpod `meterServiceProvider:47`, `accountMetersProvider:51`, `meterStatsProvider:57`, `meterSettingsProvider:62`, `meterCatalogProvider:68`
- Функции `affectsMeter:13`, `affectsMeterAccount:27`
- Доступ к провайдерам `offlineIdentityProvider:39`, `realtimeEventBusProvider:40`, `dioProvider:48`, `meterServiceProvider:54`
- Подключение из `import` `lib/screens/cashier_detail/cashier_meters_card.dart:14`, `import` `lib/widgets/meters/meter_form_sheet.dart:16`

### `lib/providers/boiler_digital_twin_provider.dart`

Опрос телеметрии, уведомления, проверки и сценарии двойника.

- Riverpod `telemetryAlertsProvider:40`, `telemetryOverviewProvider:45`, `mapTelemetryRefreshProvider:51`, `incidentVerificationsSummaryProvider:213`, `boilerDigitalTwinProvider:309`
- Класс `TelemetryOverviewNotifier:55` → `_initLoad:118`, `poll:133`, `refresh:148`
- Класс `IncidentVerificationsSummaryNotifier:219` → `refresh:243`, `upsertFromVerification:256`
- Класс `BoilerDigitalTwinNotifier:314` → `_pollIfIdle:370`, `_loadInitial:403`, `refresh:426`, `startScenario:507`, `stopScenario:552`, `toggleAutoTick:579`, `submitManualMeasurement:646`, `clearError:669`, `updateConfig:675`, `acknowledgeEvent:694`, `escalateEvent:708`, `createIncidentFromEvent:720`
- Типы `BoilerDigitalTwinState:268`
- Доступ к провайдерам `realtimeEventBusProvider:29`, `realtimeServiceProvider:41`, `telemetryOverviewProvider:52`, `isOfflineProvider:66`, `offlineIdentityProvider:101`, `currentOrganizationProvider:102`, `telemetryServiceProvider:122`, `backgroundProcessGateProvider:134`
- Подключение из `import` `lib/screens/boiler_digital_twin_screen.dart:19`, `import` `lib/widgets/boiler_house/boiler_house_detail_sheet.dart:26`

### `lib/providers/incident_providers.dart`

Подписка на обращения и загрузка отдельной карточки.

- Riverpod `allIncidentsProvider:97`, `incidentViewModelsProvider:218`, `filteredIncidentsProvider:501`
- Генерация `lib/providers/incident_providers.g.dart` → `incidentFilterProvider:13`, `singleIncidentProvider:65`
- Класс `IncidentFilter:73` → `setQuickFilter:80`, `setOverdueOnly:82`, `setPeriod:83`, `updateSearchQuery:84`, `setGisTopic:85`, `reset:86`, `setTelemetryFilter:89`, `setStoppedHotWater:91`, `setStoppedHeating:93`
- Класс `_ThrottleWithTrailingStreamTransformer:106` → `bind:111`
- Типы `IncidentQuickFilter:22`, `IncidentPeriod:23`, `IncidentTelemetryFilter:24`, `IncidentFilterState:26`, `IncidentViewModel:163`
- Функции `singleIncident:599`
- Доступ к провайдерам `offlineIdentityProvider:76`, `syncRepositoryProvider:99`, `filteredIncidentsProvider:219`, `usersMapProvider:220`, `currentOrganizationFunctionProvider:221`, `incidentVerificationsSummaryProvider:223`, `allIncidentsProvider:502`, `incidentFilterProvider:503`, `currentUserIdProvider:509`, `incidentServiceProvider:602`, `realtimeEventBusProvider:619`
- Подключение из `import` `lib/main.dart:66`, `import` `lib/finance/purchases/incident_block.dart:8`

### `lib/providers/incident_writes.dart`

Закрытие обращения и завершение ремонта.

- Функции `setIncidentClosed:15`, `resolveIncidentRepair:52`
- Доступ к провайдерам `incidentServiceProvider:24`, `syncRepositoryProvider:25`, `isOfflineProvider:33`, `canEditOfflineProvider:34`, `permissionStateProvider:53`, `heatingNetworkServiceProvider:63`
- Подключение из `import` `lib/screens/incident_detail_screen.dart:13`

### `lib/providers/incident_form_controller.dart`

Подготовка и сохранение изменений обращения.

- Генерация `lib/providers/incident_form_controller.g.dart` → `incidentFormControllerProvider:13`
- Класс `IncidentFormController:31` → `updateTitle:147`, `updateDescription:148`, `updateStatus:149`, `updateSeverity:161`, `updateStopHotWater:187`, `updateStopHeating:220`, `updateTemporaryRepair:253`, `updateTemporaryRepairType:260`, `updateBoilerHouse:266`, `toggleUnitImpact:352`, `removeUnitImpact:404`, `updateUnitImpactMode:421`
  - `updateUnitImpactPowerLoss:470`, `updateUnitImpactRootCause:547`, `rebindUnitImpactsFromPassport:560`, `updateEquipmentUnit:759`, `updateBoilerStopped:772`, `updateBoilerOperatingMode:798`, `updatePowerLoss:848`, `updateRootCauseSummary:904`, `addEquipmentDefect:911`, `updateEquipmentDefect:917`, `removeEquipmentDefect:924`, `updatePipeSegment:931`
  - `updateNetworkNode:951`, `applyNetworkPreset:971`, `pickDownstreamAffectedHouses:1002`, `updateCreatedAt:1135`, `updateResolvedAt:1136`, `updateStartedAt:1137`, `updateFinishedAt:1141`, `updateAutoResolveOnFinish:1151`, `updateAssignedTo:1152`, `updateNotificationConfig:1168`, `updateNotificationRoles:1173`, `setError:1182`
  - `toggleHouse:1186`, `toggleAllHouses:1196`, `toggleBoiler:1214`, `updateSupplyFullyStopped:1265`, `addPhoto:1300`, `addPhotoBytes:1305`, `pendingPhotoBytes:1312`, `removePhoto:1315`, `save:1324`
- Доступ к провайдерам `isOfflineProvider:1042`, `heatingNetworkServiceProvider:1047`, `currentOrganizationFunctionProvider:1073`, `writeAccessProvider:1360`, `incidentServiceProvider:1370`, `syncRepositoryProvider:1371`, `canEditOfflineProvider:1462`, `permissionStateProvider:1523`, `telemetryOverviewProvider:1579`, `incidentVerificationsSummaryProvider:1582`, `boilerDigitalTwinProvider:1593`
- Подключение из `import` `lib/screens/incident_form_screen.dart:9`, `import` `lib/widgets/house_incident_form_dialog.dart:12`

### `lib/providers/chat_providers.dart`

История чата, совмещение с очередью и отправка.

- Riverpod `chatFreshnessProvider:30`
- Генерация `lib/providers/chat_providers.g.dart` → `incidentChatProvider:13`
- Класс `IncidentChat:38` → `mergeServerAndOutboxComments:151`, `_initialize:221`, `catchUp:237`, `sendComment:281`, `retryPendingMessage:447`, `deletePendingMessage:453`, `editComment:458`, `deleteComment:476`
- Доступ к провайдерам `offlineIdentityProvider:32`, `syncRepositoryProvider:34`, `offlineOutboxRepositoryProvider:46`, `outboxActorScopeProvider:47`, `realtimeServiceProvider:50`, `effectiveConnectionStatusProvider:60`, `outboxSyncActivityProvider:130`, `isOfflineProvider:226`, `commentServiceProvider:242`, `chatFreshnessProvider:264`, `currentUserProvider:298`, `canEditOfflineProvider:303`, `permissionStateProvider:304`, `outboxSyncServiceProvider:449`
- Подключение из `import` `lib/screens/incident_chat_screen.dart:10`, `import` `lib/widgets/incident_detail/incident_chat_card.dart:7`

### `lib/providers/organization_providers.dart`

Загрузка организаций.

- Riverpod `organizationsProvider:10`
- Доступ к провайдерам `offlineIdentityProvider:12`, `realtimeEventBusProvider:13`, `organizationServiceProvider:21`
- Подключение из `import` `lib/screens/organizations_screen.dart:5`

### `lib/providers/resident_registration_providers.dart`

Число заявок на регистрацию жителей.

- Riverpod `pendingResidentRegistrationsCountProvider:10`
- Доступ к провайдерам `currentOrganizationProvider:12`, `realtimeEventBusProvider:13`, `dioProvider:22`
- Подключение из `import` `lib/screens/main_tabs_screen.dart:6`

### `lib/providers/action_log_providers.dart`

Журнал и список авторов.

- Riverpod `actionLogListProvider:10`, `actionLogUsersProvider:33`
- Типы `ActionLogFilter:42`
- Доступ к провайдерам `offlineIdentityProvider:13`, `currentOrganizationProvider:14`, `realtimeEventBusProvider:15`, `actionLogServiceProvider:19`
- Подключение из `import` `lib/screens/action_log_list_screen.dart:13`

### `lib/providers/activity_providers.dart`

Данные ленты активности обращения.

- Генерация `lib/providers/activity_providers.g.dart` → `incidentActivityFeedProvider:13`
- Класс `IncidentActivityFeed:12` → `_refresh:64`
- Доступ к провайдерам `offlineIdentityProvider:19`, `activityServiceProvider:21`, `realtimeServiceProvider:22`, `realtimeEventBusProvider:25`
- Подключение из `import` `lib/widgets/incident_detail/incident_activity_card.dart:6`

### `lib/providers/ai_analytics_provider.dart`

Загрузка каталогов аналитики.

- Riverpod `aiCatalogProvider:11`, `aiAllOrganizationsProvider:24`, `aiGlobalCatalogProvider:48`
- Класс `AiAllOrganizations:29` → `select:37`
- Доступ к провайдерам `tenantSessionProvider:12`, `currentOrganizationProvider:13`, `currentOrganizationFunctionProvider:14`, `offlineIdentityProvider:15`, `permissionStateProvider:16`, `incidentAiReplyServiceProvider:19`, `aiCatalogProvider:32`, `isOfflineProvider:33`, `aiAllOrganizationsProvider:51`
- Подключение из `import` `lib/screens/ai_analytics_screen.dart:14`, `import` `lib/widgets/ai_report_sheet.dart:13`

### `lib/providers/auth_providers.dart`

Вход, выход и смена сервера.

- Генерация `lib/providers/auth_providers.g.dart` → `authProvider:13`
- Класс `Auth:77` → `_changeSession:84`, `_unregisterPush:169`, `resetForServerSwitch:178`, `_resetSession:193`, `_hasNetworkInterface:217`, `_checkAuth:226`, `_tryOfflineLogin:370`, `login:433`, `_login:436`, `logout:518`, `_logout:521`
- Типы `AuthStatus:36`, `AuthState:42`
- Доступ к провайдерам `currentUserProvider:93`, `mapDataProvider:94`, `mapSearchQueryProvider:95`, `mapFilterProvider:96`, `usersWithPresenceProvider:97`, `offlineIdentityProvider:102`, `currentOrganizationProvider:103`, `currentOrganizationFunctionProvider:104`, `realtimeEventBusProvider:111`, `tokenRefreshCoordinatorProvider:115`, `permissionStateProvider:127`, `windowsNotificationServiceProvider:170`, `mobilePushServiceProvider:172`, `workLocationServiceProvider:183`, `secureStorageServiceProvider:189`, `backgroundProcessGateProvider:198`, `realtimeServiceProvider:203`, `offlineAuthVaultProvider:209`, `serverReachabilityProvider:274`, `isOfflineProvider:346`, `noNetworkInterfaceProvider:443`, `authServiceProvider:459`, `offlineCacheStoreProvider:553`
- Подключение из `import` `lib/main.dart:33`, `import` `lib/screens/account_deletion_screen.dart:4`

### `lib/providers/user_presence_provider.dart`

Состояние пользователей и обновление присутствия.

- Riverpod `usersWithPresenceProvider:90`
- Класс `UsersState:28` → `isUserOnline:56`, `lastSeenFor:69`
- Класс `UsersNotifier:97` → `_init:140`, `loadUsers:155`, `refresh:454`, `toggleUserActive:457`
- Типы `UserPresence:18`
- Доступ к провайдерам `offlineIdentityProvider:112`, `currentOrganizationProvider:113`, `userServiceProvider:114`, `realtimeServiceProvider:212`, `realtimeEventBusProvider:214`, `backgroundProcessGateProvider:249`, `avatarCacheServiceProvider:412`
- Подключение из `import` `lib/screens/map_screen.dart:92`, `import` `lib/services/user_service.dart:9`

### `lib/providers/work_location_requests.dart`

Запрос координат и доступ к результатам.

- Riverpod `_currentStaffProvider:13`, `workLocationViewerProvider:27`, `workLocationManagerProvider:34`, `workLocationRequestsProvider:57`
- Класс `WorkLocationRequest:44` → `waiting:49`, `visiblePoint:51`
- Класс `WorkLocationRequests:62` → `clear:97`, `request:103`
- Функции `canLocateStaffMember:41`
- Доступ к провайдерам `offlineIdentityProvider:14`, `currentUserProvider:15`, `_currentStaffProvider:28`, `permissionStateProvider:30`, `workLocationViewerProvider:71`, `workLocationServiceProvider:72`, `isOfflineProvider:73`, `usersWithPresenceProvider:80`
- Подключение из `import` `lib/screens/map_screen.dart:58`, `import` `lib/widgets/work_location_result.dart:9`

### `lib/providers/pending_count_provider.dart`

Счётчики и поток работы отправителя изменений.

- Riverpod `pendingCountsProvider:41`, `syncActivityProvider:49`
- Класс `PendingCounts:6` → `unsynced:25`, `problems:28`, `isEmpty:30`
- Функции `pluralChanges:54`
- Доступ к провайдерам `syncRepositoryProvider:43`, `syncWorkerProvider:50`
- Подключение из `import` `lib/screens/accounts_list_screen.dart:12`, `import` `lib/widgets/connectivity_banner.dart:5`

### `lib/providers/offline_edit_permission.dart`

Условия доступа к локальному чтению и записи.

- Riverpod `canReadOfflineProvider:8`, `canEditOfflineProvider:18`, `writeAccessProvider:40`
- Доступ к провайдерам `currentUserProvider:9`, `usersWithPresenceProvider:22`, `isOfflineProvider:41`, `canEditOfflineProvider:43`
- Подключение из `import` `lib/main.dart:60`, `import` `lib/finance/finance_api.dart:9`

### `lib/providers/network_editor_controller.dart`

Операции редактора с сетью и локальное сохранение.

- Riverpod `networkEditorProvider:2116`
- Класс `PipeBrushPreset:49` → `previewColor:74`, `previewStrokeWidth:91`, `shortLabel:93`
- Класс `NetworkEditorState:254` → `draftHouseFloors:272`, `isDraftRectangle:273`, `maxBuildingHeightM:274`, `liveDraftLengthM:332`, `trailingRubberSegmentLengthM:343`, `committedDraftLengthM:351`, `isDrawingAny3DBuilding:354`, `canUndo:357`, `canRedo:364`, `buildingSnapshot:367`, `vertexSnapshot:376`, `previewRectangle:386`
  - `previewBuildingPoints:394`, `liveDraftBuildingAreaM2:401`, `hasInvalidBuildingEdges:404`, `canSaveBuilding:408`, `scissorsPreview:418`
- Класс `NetworkEditorController:556` → `_currentGeometry:593`, `beginInteractiveDrag:612`, `endInteractiveDrag:617`, `handleShortcut:647`, `enterEditor:678`, `exitEditor:692`, `toggleOrthoSnap:706`, `startFromBoilerHouse:716`, `setActiveBrush:747`, `toggleBrushPicker:754`, `toggleHideSchematicLines:758`, `cancelCurrentChain:763`
  - `clearAimCursor:800`, `setTool:814`, `startDrawBoilerBuilding:845`, `startDrawHouseBuilding:874`, `setDraftHouseKind:911`, `setBuildingMode:926`, `setDraftBuildingPolygon:939`, `moveBuildingVertex:959`, `insertBuildingVertex:973`, `removeBuildingVertex:979`, `translateBuilding:985`, `rotateBuilding:992`
  - `slideWall:999`, `orthogonalizeBuilding:1011`, `repairCrossedQuadrilateral:1016`, `closeBuildingContour:1030`, `addBuildingVertex:1042`, `setBuildingHeightM:1071`, `setHouseFloors:1077`, `clearBuildingDraft:1084`, `toggleAimMode:1099`, `updateAim:1108`, `addDrawPoint:1144`, `startContinueFromNode:1178`
  - `undoLastStep:1199`, `redoLastStep:1200`, `buildFinishedSegmentDraft:1246`, `saveSegmentAndNodes:1383`, `commitJunctionAndContinue:1456`, `startBranchFromSegmentEdge:1493`, `completeSegmentToSnap:1520`, `_splitSegmentForTee:1684`, `saveNode:1736`, `deleteSegment:1760`, `deleteNode:1771`, `placeStandaloneChamber:1793`
  - `startEditVertices:1823`, `moveIntermediateVertex:1841`, `insertIntermediateVertex:1857`, `removeIntermediateVertex:1863`, `commitEditedVertices:1878`, `startScissors:1913`, `addScissorsCutPoint:1930`, `executeScissorsSplit:1953`
- Типы `NetworkEditorTool:218`, `AimInputMode:231`, `BuildingDrawingMode:239`, `PendingEdgeCut:530`, `SegmentDraftResult:540`
- Функции `defaultAimModeForPlatform:33`, `areNodesInSameComponent:115`, `shouldComputeSegmentHover:148`, `computeSnapActionHint:164`
- Доступ к провайдерам `offlineIdentityProvider:565`, `realtimeEventBusProvider:569`, `syncRepositoryProvider:594`, `heatingNetworkServiceProvider:1695`, `isOfflineProvider:2018`, `syncWorkerProvider:2027`
- Подключение из `import` `lib/screens/map_screen.dart:37`, `import` `lib/widgets/boiler_house/boiler_house_mini_card.dart:16`

### `lib/providers/incident_card_settings.dart`

Сохранение видимости полей карточки в SharedPreferences.

- Riverpod `incidentCardSettingsProvider:118`
- Класс `IncidentCardSettings:123` → `_restore:134`, `_persist:157`, `isVisible:168`, `toggle:170`, `resetToDefaults:177`, `hiddenCount:183`
- Типы `IncidentCardField:14`
- Подключение из `import` `lib/screens/incident_list_screen.dart:11`, `import` `lib/widgets/incident_card_settings_sheet.dart:4`

### `lib/providers/theme_provider.dart`

Хранение выбора темы через SecureStorageService.

- Генерация `lib/providers/theme_provider.g.dart` → `themeControllerProvider:13`, `themeModeProvider:67`, `isDarkModeProvider:114`
- Класс `ThemeController:19` → `_load:26`, `setTheme:40`
- Типы `ThemePreference:11`
- Функции `themeMode:56`, `isDarkMode:71`
- Доступ к провайдерам `themeControllerProvider:57`
- Подключение из `import` `lib/main.dart:15`, `import` `lib/screens/settings_screen.dart:24`

## Адаптеры и общие функции (41)

### `lib/utils/secure_http.dart`

Создание HttpClient и HttpOverrides.

- Класс `SecureHttp:21` → `allowInsecureCertificates:30`, `buildSecurityContext:33`, `applyTo:46`, `createClient:61`
- Класс `SecureHttpOverrides:72` → `createHttpClient:74`
- Подключение из `import` `lib/utils/platform_info_io.dart:7`

### `lib/utils/ws_connector.dart`

Выбор WebSocket-коннектора.

- Функции `connectWebSocket:5`
- Подключение из `import` `lib/services/realtime_service.dart:9`

### `lib/utils/ws_connector_io.dart`

IOWebSocketChannel с выделенным клиентом.

- Функции `connectWebSocket:5`
- Подключение из `import` `lib/utils/ws_connector.dart:2`

### `lib/utils/ws_connector_web.dart`

WebSocketChannel браузера.

- Функции `connectWebSocket:3`
- Подключение из `import?` `lib/utils/ws_connector.dart:3`

### `lib/utils/platform_info.dart`

Общий интерфейс доступа к платформе.

- Класс `AppPlatform:6` → `isWeb:9`, `isIOS:10`, `isAndroid:11`, `isMacOS:13`, `isWindows:15`, `isLinux:17`, `isMobile:20`, `isDesktop:21`, `pathSeparator:23`, `localHostname:24`, `operatingSystem:25`, `operatingSystemVersion:26`
  - `environment:27`, `directoryExistsSync:29`, `fileExistsSync:30`, `fileExists:31`, `fileLength:32`, `deleteFileIfExists:33`, `revealFileInExplorer:36`, `openFolderNative:38`, `initGlobalHttpOverrides:41`, `initMacOsWindow:42`
- Подключение из `import` `lib/main.dart:14`, `import` `lib/providers/app_update_provider.dart:9`

### `lib/utils/platform_info_io.dart`

Файловые операции, настройка HTTP и окна.

- Функции `pathSeparator:9`, `localHostname:10`, `operatingSystem:11`, `operatingSystemVersion:12`, `environment:13`, `directoryExistsSync:15`, `fileExistsSync:23`, `fileExists:31`, `fileLength:39`, `deleteFileIfExists:47`, `normalizeWindowsPath:60`, `windowsRevealExplorerArgs:76`, `revealFileInExplorer:190`, `openFolderNative:215`, `initGlobalHttpOverrides:233`, `initMacOsWindow:237`
- Подключение из `import` `lib/utils/platform_info.dart:2`

### `lib/utils/platform_info_web.dart`

Реализация функций платформы в браузере.

- Функции `pathSeparator:1`, `localHostname:2`, `operatingSystem:3`, `operatingSystemVersion:4`, `environment:5`, `directoryExistsSync:7`, `fileExistsSync:8`, `fileExists:9`, `fileLength:10`, `deleteFileIfExists:11`, `revealFileInExplorer:12`, `openFolderNative:13`, `initGlobalHttpOverrides:14`, `initMacOsWindow:15`
- Подключение из `import?` `lib/utils/platform_info.dart:3`

### `lib/utils/io_error_checks.dart`

Выбор реализации проверок ошибок ввода-вывода.

- Функции `isSocketException:4`, `isHandshakeException:5`, `isHttpException:6`, `createOfflineException:7`
- Подключение из `import` `lib/screens/payment_documents_screen.dart:30`, `import` `lib/services/offline_cache_interceptor.dart:11`

### `lib/utils/io_error_checks_io.dart`

Проверки исключений IO.

- Функции `isSocketException:3`, `isHandshakeException:4`, `isHttpException:5`, `createOfflineException:6`
- Подключение из `import` `lib/utils/io_error_checks.dart:1`

### `lib/utils/io_error_checks_web.dart`

Реализация проверок в браузере.

- Функции `isSocketException:1`, `isHandshakeException:2`, `isHttpException:3`, `createOfflineException:4`
- Подключение из `import?` `lib/utils/io_error_checks.dart:2`

### `lib/utils/api_json.dart`

Преобразование полей и идентификаторов ответа API.

- Функции `readApiIdentifier:3`, `parseApiCount:14`, `asDoubleOrNull:24`, `asIntOrNull:42`, `requireApiInt:55`
- Подключение из `import` `lib/models/account_dossier_360_models.dart:1`, `import` `lib/screens/tariffs_screen.dart:9`

### `lib/utils/constants.dart`

Константы приложения и адреса серверов.

- Типы `AppConstants:1`
- Подключение из `import` `lib/main.dart:17`, `import` `lib/providers/auth_providers.dart:29`

### `lib/utils/app_logger.dart`

Вывод диагностических сообщений.

- Функции `logDebug:14`
- Подключение из `import` `lib/main.dart:69`, `import` `lib/providers/auth_providers.dart:30`

### `lib/utils/network_errors.dart`

Распознавание сетевых ответов и ошибок доставки.

- Функции `isNetworkError:21`, `wasNotDelivered:58`, `isServerUnavailableStatus:84`, `isPermanentError:89`, `humanizeError:102`
- Подключение из `import` `lib/providers/auth_providers.dart:32`, `import` `lib/finance/finance_api.dart:26`

### `lib/utils/error_message_mapper.dart`

Преобразование исключений в сообщения.

- Класс `ErrorMessageMapper:15` → `map:46`
- Подключение из `import` `lib/providers/auth_providers.dart:31`, `import` `lib/screens/accounts_list_screen.dart:25`

### `lib/utils/delivery_retry.dart`

Обработка повторов доставки и планирование следующего запуска.

- Класс `DeliveryWakeup:48` → `schedule:52`, `cancel:63`
- Функции `alreadyCommitted:12`, `retryAfter:20`, `retryPause:30`, `serverStillReachable:35`
- Подключение из `import` `lib/screens/cashier_detail/cashier_operation_panel.dart:21`, `import` `lib/services/outbox_sync_service.dart:13`

### `lib/utils/offline_write.dart`

Запись с учётом доступности сети и пометки повторной отправки.

- Типы `WriteOutcome:6`, `OfflineWriteNotPermitted:15`
- Функции `offlineAwareWrite:41`, `serverVersionOf:70`, `isOfflineReplay:81`, `asOfflineReplay:82`, `offlineWriteOptions:89`
- Подключение из `import` `lib/providers/chat_providers.dart:23`, `import` `lib/repositories/offline_bulk_accounts.dart:10`

### `lib/utils/offline_files.dart`

Каталог ожидающих отправки фотографий.

- Функции `pendingPhotosDirectory:10`
- Подключение из `import` `lib/main.dart:65`

### `lib/utils/chat_resilience.dart`

Файлы вложений и хранилище черновиков чата.

- Класс `ChatDraftStorage:80` → `watchScope:83`, `load:97`, `save:111`, `clear:128`
- Класс `ChatDraftController:146` → `_restore:158`, `showText:171`, `confirmSent:194`
- Функции `checkChatAttachment:23`, `pendingChatAttachmentsDirectory:38`, `copyChatAttachmentToPermanentStorage:53`
- Доступ к провайдерам `offlineIdentityProvider:84`, `currentOrganizationProvider:85`, `tenantSessionProvider:87`
- Подключение из `import` `lib/main.dart:64`, `import` `lib/providers/chat_providers.dart:21`

### `lib/utils/single_flight_cache.dart`

Объединение параллельных загрузок и кэш результата.

- Класс `SingleFlightCache:18` → `hasFreshValue:33`, `isInFlight:38`, `run:40`, `_execute:60`, `invalidate:78`
- Подключение из `import` `lib/repositories/sync_repository.dart:22`

### `lib/utils/image_cache_budget.dart`

Настройка кэша изображений.

- Функции `configureImageCache:5`
- Подключение из `import` `lib/main.dart:13`

### `lib/utils/realtime_list_patcher.dart`

Применение изменений к спискам.

- Класс `RealtimeListPatcher:14` → `canPatchWindow:34`, `pruneSelection:49`, `apply:70`, `applyMaps:172`
- Подключение из `import` `lib/screens/accounts_list_screen.dart:28`, `import` `lib/widgets/house_detail/house_media_docs.dart:24`

### `lib/utils/realtime_screen_mixin.dart`

Подписка экрана на события и сущности.

- Примесь `RealtimeScreenMixin:9` → `subscribeRealtime:13`, `subscribeRealtimeEntity:38`
- Доступ к провайдерам `realtimeEventBusProvider:22`
- Подключение из `import` `lib/screens/account_details_screen.dart:15`, `import` `lib/widgets/boiler_house/boiler_house_detail_sheet.dart:30`

### `lib/utils/ui_update_coalescer.dart`

Группировка отложенных обновлений интерфейса.

- Класс `UIUpdateCoalescer:7` → `hasPending:15`, `schedule:19`, `flushNow:27`, `cancel:39`
- Подключение из `import` `lib/providers/map_providers.dart:22`

### `lib/utils/upload_file.dart`

Адаптер файла для multipart-запроса.

- Класс `UploadFile:10` → `hasBytes:21`, `key:24`, `toMultipartFile:26`, `fromPath:33`, `fromPlatformFile:39`, `fromXFile:48`
- Подключение из `import` `lib/screens/accounts_bulk_screen.dart:19`, `import` `lib/services/accounts_bulk_service.dart:13`

### `lib/utils/media_permission_helper.dart`

Обработка разрешений при выборе медиа.

- Функции `handleMediaPickerError:12`, `isMediaPermissionDeniedError:50`
- Подключение из `import` `lib/screens/profile_screen.dart:20`, `import` `lib/widgets/boiler_house_form_dialog.dart:21`

### `lib/utils/web_download.dart`

Выбор реализации скачивания.

- Функции `triggerWebDownload:6`
- Подключение из `import` `lib/finance/activity/screens.dart:12`, `import` `lib/screens/gis_contact_transfer_screen.dart:20`

### `lib/utils/web_download_io.dart`

Реализация интерфейса скачивания для IO.

- Функции `triggerWebDownload:3`
- Подключение из `import` `lib/utils/web_download.dart:2`

### `lib/utils/web_download_web.dart`

Скачивание в браузере.

- Функции `triggerWebDownload:5`
- Подключение из `import?` `lib/utils/web_download.dart:3`

### `lib/utils/web_print.dart`

Выбор реализации печати.

- Функции `printPdfOnWeb:14`
- Подключение из `import` `lib/services/print_service.dart:12`, `import` `lib/widgets/private_document_viewer.dart:12`

### `lib/utils/web_print_io.dart`

Реализация интерфейса браузерной печати для IO.

- Функции `printPdfOnWeb:6`
- Подключение из `import` `lib/utils/web_print.dart:3`

### `lib/utils/web_print_web.dart`

Передача PDF на печать из браузера.

- Функции `printPdfOnWeb:18`
- Подключение из `import?` `lib/utils/web_print.dart:4`

### `lib/utils/web_print_outcome.dart`

Результат браузерной печати.

- Типы `WebPrintOutcome:2`
- Подключение из `import` `lib/utils/web_print.dart:5`

### `lib/utils/private_doc_web_viewer.dart`

Выбор реализации просмотра закрытого PDF.

- Экспорт `lib/utils/private_doc_web_viewer_stub.dart:1`, `lib/utils/private_doc_web_viewer_web.dart:2`
- Подключение из `import` `lib/widgets/private_document_viewer.dart:11`

### `lib/utils/private_doc_web_viewer_stub.dart`

Базовая реализация просмотра.

- Типы `WebPdfBlobPreview:5`
- Подключение из `export` `lib/utils/private_doc_web_viewer.dart:1`

### `lib/utils/private_doc_web_viewer_web.dart`

Отображение PDF через браузерный Blob.

- Типы `WebPdfBlobPreview:12`
- Подключение из `export?` `lib/utils/private_doc_web_viewer.dart:2`

### `lib/utils/reload_map_stub.dart`

Базовая реализация перезагрузки карты.

- Функции `reloadMapTab:2`
- Подключение из `import` `lib/screens/map_screen.dart:35`

### `lib/utils/reload_map_web.dart`

Перезагрузка вкладки с картой.

- Функции `reloadMapTab:5`
- Подключение из `import?` `lib/screens/map_screen.dart:36`

### `lib/utils/gost_qr_builder.dart`

Подготовка данных QR квитанции.

- Класс `OfflineQrResult:20` → `isValid:27`
- Типы `GostQrBuilder:35`
- Функции `receiptQrBytes:7`
- Подключение из `import` `lib/models/cashier_detail_models.dart:6`, `import` `lib/services/offline_resolver_domains.dart:7`

### `lib/utils/pdf_qr.dart`

Формирование QR для PDF.

- Функции `pdfQrCode:24`, `pdfUrlQrCode:53`
- Подключение из `import` `lib/services/receipt_pdf_generator.dart:9`

### `lib/utils/cp1251.dart`

Кодирование файлов в Windows-1251.

- Функции `cp1251Encode:60`
- Подключение из `import` `lib/services/qr_payments_service.dart:9`, `import` `lib/utils/gost_qr_builder.dart:3`

## Источники и адаптеры в экранах и виджетах (29)

### `lib/screens/reports/report_fetchers.dart`

Методы запросов и расчёта показателей отчётов.

- Примесь `ReportFetchers:7` → `periodFrom:9`, `periodTo:10`, `selectedLocationId:11`, `boilerHouseId:12`, `offBalance:13`, `byPaymentDate:14`, `topN:15`, `debtThreshold:16`, `paymentSource:17`, `courtMinDebt:18`, `courtMinMonths:19`, `onlyOverdue:20`
  - `reportResult:21`, `auxData:30`, `clearReportCaches:33`, `reportFilters:39`, `periodRangeParams:49`, `_fetchSharedOverview:57`, `fetchSummary:89`, `fetchCollectionSummary:93`, `fetchTopHouses:97`, `fetchLocationComparison:111`, `fetchTopDebtors:140`, `_loadMonthlyDynamicsRaw:157`
  - `fetchMonthlyDynamics:173`, `_loadByServicesRaw:177`, `fetchByServices:194`, `fetchOverpayments:198`, `fetchBestPayers:215`, `fetchDebtAging:230`, `computePaymentTrend:244`, `computeRecalcAnalysis:297`, `computeLocationComparison:325`, `cashierDateParams:363`, `loadCashierSection:377`, `_fetchCashierSection:395`
  - `fetchCashierShift:399`, `fetchPaymentsRegister:400`, `fetchCashierPerformance:401`, `fetchPaymentStructure:402`, `fetchLastPayments:403`, `fetchDebtDistribution:405`, `fetchSectionBatch:418`, `fetchSection:458`
- Функции `loadGroupedPayments:521`
- Подключение из `import` `lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:8`

### `lib/screens/reports/report_pages.dart`

Постраничное получение данных и снимок для PDF.

- Класс `ReportPages:9` → `fetch:20`, `checkPage:51`, `forPdf:62`
- Функции `reportDateSuffix:92`
- Подключение из `import` `lib/screens/reports/payments_register_screen.dart:20`

### `lib/screens/reports/report_export.dart`

Экспорт отчётов в CSV и PDF.

- Класс `ReportExporter:11` → `exportPdfBytes:36`, `exportPdf:118`, `exportCsvBytes:874`, `exportCsv:1392`
- Подключение из `export` `lib/screens/reports/reports.dart:7`

### `lib/screens/reports/report_pdf_tables.dart`

Сборка табличного содержимого PDF.

- Функции `reportPdfTables:7`
- Подключение из `import` `lib/screens/reports/payments_register_screen.dart:21`

### `lib/screens/reports/report_presets.dart`

Загрузка и изменение сохранённых параметров отчётов.

- Riverpod `_savedPresets:9`
- Класс `_ReportPresetBarState:32` → `didChangeAppLifecycleState:52`, `_mutate:58`, `_edit:82`, `_delete:157`
- Типы `ReportPresetBar:16`
- Доступ к провайдерам `dioProvider:12`, `_savedPresets:56`, `permissionStateProvider:83`
- Подключение из `import` `lib/screens/reports/custom_report_screen.dart:13`

### `lib/screens/reports/report_scope.dart`

Параметры запроса и выбор объектов отчёта.

- Класс `ReportScope:21` → `label:36`, `balanceLabel:45`, `balanceDescription:47`, `query:53`
- Класс `ReportScopePicker:76` → `_select:86`
- Типы `_ObjectSheet:215`
- Доступ к провайдерам `currentOrganizationFunctionProvider:87`, `dioProvider:90`
- Подключение из `import` `lib/widgets/ai_report_sheet.dart:15`, `import` `lib/screens/ai_analytics_screen.dart:26`

### `lib/screens/import_center/offline_import_checks.dart`

Поток отложенных проверок импорта.

- Riverpod `_checks:10`
- Класс `OfflineImportChecks:20` → `_open:48`, `_remove:94`
- Доступ к провайдерам `outboxActorScopeProvider:11`, `offlineOutboxRepositoryProvider:15`, `permissionStateProvider:82`, `_checks:125`
- Подключение из `import` `lib/screens/import_center/import_center_screen.dart:12`

### `lib/screens/debt_notices_screen.dart`

Генерация PDF уведомлений о задолженности.

- Класс `_DebtNoticesScreenState:229` → `_openLegalCaseForNotice:428`, `_preloadAccounts:444`, `_load:455`, `_generatePdfForNotices:1800`, `_exportSinglePdf:1825`, `_exportSelectedPdf:1850`, `_shareSelectedPdf:1876`, `_shareSingleWhatsApp:1902`, `_shareSelectedWhatsApp:1960`, `_massDelete:1990`, `_openMassSendAnnouncementsDialog:2042`, `_massCreate:2166`
  - `_edit:2320`, `_updateStatus:2431`, `_pickAccount:2445`, `_delete:2463`
- Класс `_AccountPickerDialogState:2511` → `_loadAccounts:2552`, `_nextPage:2593`
- Класс `_MassSendAnnouncementsDialogState:2739` → `_doSend:2797`
- Типы `DebtNoticesScreen:222`
- Функции `generateDebtNoticesPdf:86`
- Доступ к провайдерам `dioProvider:447`, `permissionStateProvider:628`
- Подключение из `import` `lib/screens/settings_screen.dart:95`

### `lib/widgets/house_detail/house_incidents_pdf_sheet.dart`

Настройки полей PDF обращений в SharedPreferences.

- Класс `_HouseIncidentsPdfSheetState:87` → `_restoreSavedFields:112`, `_persistSelectedFields:134`, `_generatePdfBytes:166`, `_generateTempPdf:185`, `_handleSave:193`, `_handleShare:229`, `_fallbackSaveAfterShareUnavailable:267`
- Типы `_ExportAction:46`, `_HouseIncidentsPdfSheet:69`
- Функции `showHouseIncidentsPdfSheet:24`, `managementForIncidentsPdf:48`
- Доступ к провайдерам `permissionStateProvider:167`, `registryMapProvider:174`
- Подключение из `import` `lib/widgets/house_detail/house_detail_sheet.dart:28`

### `lib/widgets/incident_ai_reply.dart`

Локальное сохранение выбора движка, режима и закладки ответа ИИ.

- Класс `IncidentAiReplyButton:45` → `allowed:72`
- Класс `_IncidentAiReplyButtonState:81` → `_open:108`
- Класс `_IncidentAiReplySheetState:293` → `whatsapp:338`, `allowed:373`, `initialize:378`, `_readPreferences:402`, `_selectEngine:427`, `_changeMode:449`, `_writeBookmark:474`, `cancel:520`, `onAccessLost:531`, `_openReviewDraft:627`, `_resume:686`, `_submitDictation:753`
  - `_refine:794`, `_generate:874`
- Доступ к провайдерам `isOfflineProvider:112`, `offlineIdentityProvider:127`, `currentOrganizationProvider:128`, `incidentAiReplyServiceProvider:129`, `permissionStateProvider:143`
- Подключение из `import` `lib/screens/incident_chat_screen.dart:25`, `import` `lib/widgets/incident_detail/gis_appeal_card.dart:19`

### `lib/screens/gis_screen.dart`

Сводка ГИС из локальной базы, шаблоны и список котельных.

- Riverpod `gisTemplatesProvider:54`, `gisBoilerHousesProvider:102`, `_gisOfflineSummary:196`
- Класс `_GisScreenState:247` → `_openRequisites:277`, `_export:287`, `_showExportResult:394`, `_downloadPdProblems:569`, `_downloadBlank:594`, `_pickPaymentsRange:696`, `_pickAcknowledgmentOptions:714`, `_pickMonthOrAll:1013`, `_pickPeriod:1196`, `_pickPdPeriodFrom:1214`, `_pickPdPeriodTo:1234`, `_showWorksSummary:1550`
  - `_bindWorksTemplate:1862`, `_bindPlanTemplate:2050`, `_deleteWorksTemplate:2067`, `_deletePlanTemplate:2088`, `_uploadPlanTemplates:2109`, `_pickPlanTemplateHouse:2249`, `_chooseReportBinding:2501`, `_bindReportTemplate:2526`, `_deleteReportTemplate:2540`, `_uploadReportTemplates:2561`, `_pickReportTemplateHouse:2689`, `_uploadWorksTemplates:2757`
  - `_pickTemplateHouse:2884`, `_importPortalPaymentDocumentsBatch:3139`
- Класс `_GisTemplatesStatusBoxState:4288` → `_load:4308`
- Типы `GisScreen:143`
- Функции `gisArchiveHint:50`
- Доступ к провайдерам `offlineIdentityProvider:55`, `currentOrganizationProvider:56`, `realtimeEventBusProvider:57`, `isOfflineProvider:90`, `permissionStateProvider:91`, `gisServiceProvider:93`, `offlineCacheStoreProvider:113`, `boilerHouseServiceProvider:116`, `gisPreflightProvider:273`, `gisPdComponentsProvider:302`, `_gisOfflineSummary:1275`, `gisTemplatesProvider:1426`, `tenantSessionProvider:1427`, `dioProvider:1562`
- Подключение из `import` `lib/widgets/gis_appeals_actions.dart:11`, `import` `lib/screens/accountant_help_screen.dart:12`

### `lib/screens/local_address_compare_screen.dart`

Загрузка местных данных и запуск вычислений сопоставления адресов.

- Класс `_LocalAddressCompareScreenState:27` → `_run:51`, `_pick:69`, `_houses:86`, `_compare:109`, `_export:139`
- Типы `LocalAddressCompareScreen:12`
- Доступ к провайдерам `permissionStateProvider:88`, `databaseProvider:92`
- Подключение из `import` `lib/screens/address_compare_screen.dart:38`

### `lib/widgets/chat_media_io.dart`

Создание аудио- и видеоплееров для локальных файлов.

- Функции `_temporaryMedia:12`, `createChatPlayer:33`, `createChatAudio:46`
- Подключение из `import` `lib/widgets/incident_detail/chat_player.dart:6`

### `lib/widgets/chat_media_web.dart`

Создание плееров для браузера.

- Функции `createChatPlayer:9`, `createChatAudio:21`
- Подключение из `import?` `lib/widgets/incident_detail/chat_player.dart:7`

### `lib/widgets/whatsapp_audio.dart`

Фабрика плеера и управление звуком WhatsApp.

- Riverpod `_focus:46`, `whatsappAudioPlayerFactory:47`
- Класс `_WhatsappAudioControlState:72` → `_close:102`, `_toggle:135`
- Типы `_Focus:42`, `WhatsappAudioControl:51`
- Функции `whatsappAudioCaption:18`, `whatsappAudioOwner:36`
- Доступ к провайдерам `currentOrganizationProvider:37`, `tenantSessionProvider:38`, `isOfflineProvider:140`, `_focus:144`, `whatsappBroadcastServiceProvider:180`, `whatsappAudioPlayerFactory:199`
- Подключение из `import` `lib/screens/whatsapp_dialog_chat_sheet.dart:17`, `import` `lib/widgets/whatsapp_groups_widgets.dart:15`

### `lib/widgets/cashier_financial_guard.dart`

Проверка очереди кассы перед закрытием смены и сменой организации.

- Класс `ShiftCloseCheckResult:11` → `blockMessage:22`
- Класс `CashierFinancialGuard:30` → `evaluateShiftClose:34`, `checkBeforeShiftClose:62`, `confirmOrganizationSwitch:122`
- Доступ к провайдерам `outboxActorScopeProvider:66`, `offlineOutboxRepositoryProvider:67`, `outboxSyncServiceProvider:115`
- Подключение из `import` `lib/screens/billing_screen.dart:20`

### `lib/widgets/document_house_options.dart`

Загрузка домов для выбора параметров документов.

- Класс `DocumentHouseOptions:19` → `selectedKind:30`, `_readKinds:58`, `firstPage:84`, `search:103`, `_load:133`
- Типы `_DocumentHouseSheet:231`
- Функции `pickDocumentHouse:211`
- Подключение из `import` `lib/screens/extra_services_screen.dart:15`, `import` `lib/widgets/resident_form_sheet.dart:14`

### `lib/widgets/house_document_upload_dialog.dart`

Загрузка типов документов дома.

- Типы `_HouseDocumentUploadDialog:66`
- Функции `fetchHouseDocumentTypes:18`, `showHouseDocumentUploadDialog:49`
- Подключение из `import` `lib/widgets/house_detail/house_media_docs.dart:31`

### `lib/widgets/house_selection_dialog.dart`

Загрузка первой страницы и выбор активного дома.

- Класс `_HouseSelectionDialogState:461` → `_loadHouses:508`, `_loadFromLocalDb:587`, `_loadMore:635`
- Типы `HousePickerButton:418`, `HouseSelectionDialog:452`
- Функции `firstHouseMenuPage:21`, `directoryHouseTitle:42`, `directoryHouseSubtitle:52`, `pickActiveHouse:63`, `showPagedHouseFilter:78`
- Доступ к провайдерам `locationServiceProvider:537`, `currentOrganizationFunctionProvider:590`, `offlineCacheStoreProvider:591`
- Подключение из `import` `lib/screens/accounts_list_screen.dart:21`, `import` `lib/widgets/house_form_dialog.dart:32`

### `lib/widgets/gis_appeal_sync.dart`

Синхронизация обращений ГИС и обновление краткого описания.

- Riverpod `appealBriefRefreshProvider:21`, `_pendingBriefsProvider:31`
- Класс `GisAppealSync:76` → `allowed:86`, `afterImport:93`, `afterExport:105`, `_refresh:112`
- Доступ к провайдерам `_pendingBriefsProvider:26`, `tenantSessionProvider:33`, `offlineIdentityProvider:34`, `currentOrganizationProvider:35`, `isOfflineProvider:36`, `permissionStateProvider:38`, `realtimeServiceProvider:47`, `dataSyncServiceProvider:57`
- Подключение из `import` `lib/screens/gis_screen.dart:29`, `import` `lib/widgets/gis_appeals_actions.dart:17`

### `lib/widgets/gis_appeals_actions.dart`

Запуск экспорта обращений ГИС.

- Типы `GisAppealsExportRange:21`, `GisExchangeBar:645`, `GisAppealsExchangeBar:738`
- Функции `gisErrorText:41`, `pickGisAppealsExportRange:68`, `pickAndOpenGisAppealsImport:381`, `gisAnswersCancelled:435`, `runGisAppealsExport:441`
- Доступ к провайдерам `gisServiceProvider:456`
- Подключение из `import` `lib/screens/gis_screen.dart:25`, `import` `lib/widgets/gis_payment_docs_actions.dart:14`

### `lib/widgets/gis_payment_docs_actions.dart`

Экспорт платёжных документов ГИС и получение списка замечаний.

- Типы `GisPaymentDocsExportOptions:43`
- Функции `pickAndOpenPaymentDocsXlsImport:54`, `pickGisPaymentDocsExportOptions:95`, `runGisPaymentDocsExport:356`, `_downloadPdProblems:666`
- Доступ к провайдерам `gisServiceProvider:379`, `gisPdComponentsProvider:380`
- Подключение из `import` `lib/screens/payment_documents_screen.dart:39`

### `lib/widgets/live_conflict_guard.dart`

Загрузка версии и применение изменений при редактировании.

- Класс `LiveConflictController:19` → `baseVersion:67`, `dirtyFields:68`, `isDirty:69`, `conflictingFields:70`, `lastServerData:71`, `hasConflict:72`, `isDeletedRemotely:73`, `hasWarning:74`, `canSave:75`, `reloadFailed:76`, `lastActorName:77`, `lastRemoteUpdateAt:78`
  - `setBaseVersion:81`, `attach:88`, `reload:116`, `markDirty:150`, `markClean:154`, `resetDirty:158`, `buildConcurrencyHeaders:177`, `handleHttpConflict:188`, `applySnapshot:244`, `handleRemoteEvent:251`, `acceptServerValues:365`, `keepMyInput:388`
- Типы `LiveConflictBanner:439`
- Доступ к провайдерам `dioProvider:128`
- Подключение из `import` `lib/screens/account_form_screen.dart:27`, `import` `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:19`

### `lib/widgets/offline_photo_image.dart`

Асинхронная загрузка байтов фотографии.

- Riverpod `_photoBytes:13`
- Типы `OfflinePhotoImage:52`
- Доступ к провайдерам `offlineBlobStoreProvider:18`, `dioProvider:19`, `_photoBytes:93`
- Подключение из `import` `lib/widgets/boiler_house/boiler_house_detail_sheet.dart:14`

### `lib/widgets/pending_photo_image.dart`

Чтение ожидающей отправки фотографии из OfflineBlobStore.

- Riverpod `_pendingPhoto:6`
- Типы `PendingPhotoImage:11`
- Доступ к провайдерам `offlineBlobStoreProvider:7`, `_pendingPhoto:18`
- Подключение из `import` `lib/widgets/fullscreen_image_viewer.dart:7`

### `lib/widgets/pending_conflict_dialog.dart`

Обработка повторной отправки обеих очередей.

- Функции `retryWithConflictReview:13`, `retryOutboxWithReview:155`
- Доступ к провайдерам `syncRepositoryProvider:18`, `dioProvider:49`, `offlineOutboxRepositoryProvider:160`, `outboxSyncServiceProvider:234`
- Подключение из `import` `lib/screens/sync_queue_screen.dart:18`, `import` `lib/widgets/sync_center_sheet.dart:13`

### `lib/widgets/pulse_search/workspace.dart`

Сеанс поиска с собственным PulseSearchService.

- Класс `_WorkspaceState:58` → `_fetch:63`
- Класс `_Session:162` → `open:168`, `openPanel:186`
- Типы `PulseSearchWorkspace:36`
- Функции `_confirm:250`
- Доступ к провайдерам `dioProvider:60`, `permissionStateProvider:64`
- Подключение из `import` `lib/screens/ai_analytics_screen.dart:24`

### `lib/widgets/pulse_table_export.dart`

Сохранение результатов поиска и выгрузка таблицы.

- Класс `PulseTableExport:46` → `cancel:50`, `show:59`
- Класс `_ExportDialogState:148` → `_submit:156`
- Типы `_ExportDialog:134`
- Функции `savePulseResult:19`
- Доступ к провайдерам `permissionStateProvider:73`
- Подключение из `import` `lib/widgets/ai_report_sheet.dart:29`

### `lib/widgets/receipt_file_drop_zone.dart`

Извлечение файлов из операции перетаскивания.

- Класс `DroppedReceiptExtractionResult:38` → `hasSkippedOrErrors:51`, `buildNoticeMessage:57`
- Класс `_ReceiptFileDropZoneState:205` → `_handleDrop:211`
- Типы `ReceiptFileDropZone:176`
- Функции `extractReceiptFilesFromDropItems:90`
- Подключение из `import` `lib/screens/receipt_reconcile_screen.dart:16`, `import` `lib/widgets/receipt_reconcile_sheet.dart:16`
