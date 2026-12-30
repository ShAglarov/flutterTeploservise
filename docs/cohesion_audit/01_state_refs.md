# Указатель обращений к Riverpod

Обратный поиск по [каталогу провайдеров](01_state_riverpod.md). В 382 файлах имена встречаются за пределами строк их объявления. После имени идут все номера строк с токеном в данном файле, включая импорты с show, override, подписки, чтение и инвалидацию. Количество строк не равно количеству зависимостей или подписчиков. Для приватных имён учитывается файл объявления. Сгенерированные обёртки приведены в каталоге однократно. Индекс построен по синтаксису, без разрешения динамических вызовов.


## database

| Файл и первая ссылка | Провайдеры и строки |
|---|---|
| `lib/database/database.dart:1089` | `offlineIdentityProvider:1089` |

## finance

| Файл и первая ссылка | Провайдеры и строки |
|---|---|
| `lib/finance/activity/archive.dart:72` | `currentOrganizationProvider:72`<br>`currentOrganizationFunctionProvider:73`<br>`financeApiProvider:74`<br>`permissionStateProvider:77, 229, 396` |
| `lib/finance/activity/screens.dart:28` | `currentOrganizationProvider:28, 134`<br>`currentOrganizationFunctionProvider:30, 135`<br>`permissionStateProvider:31, 139, 283`<br>`financeApiProvider:34, 136` |
| `lib/finance/advances/activity_editor.dart:160` | `offlineIdentityProvider:160`<br>`dioProvider:174` |
| `lib/finance/advances/activity_summary.dart:275` | `currentOrganizationProvider:275`<br>`currentOrganizationFunctionProvider:276`<br>`permissionStateProvider:277` |
| `lib/finance/advances/api.dart:101` | `tenantSessionProvider:101`<br>`currentOrganizationFunctionProvider:102`<br>`permissionStateProvider:103`<br>`offlineIdentityProvider:104`<br>`currentOrganizationProvider:105`<br>`dioProvider:106` |
| `lib/finance/advances/assist.dart:50` | `offlineIdentityProvider:50` |
| `lib/finance/advances/assist_links.dart:33` | `currentOrganizationProvider:33, 60`<br>`tenantSessionProvider:34, 61`<br>`currentOrganizationFunctionProvider:35, 63`<br>`permissionStateProvider:36, 62`<br>`advanceApiProvider:38` |
| `lib/finance/advances/assist_navigation.dart:137` | `currentOrganizationProvider:137, 143`<br>`tenantSessionProvider:138, 144`<br>`advanceApiProvider:157` |
| `lib/finance/advances/assist_spotlight.dart:31` | `tenantSessionProvider:31, 62, 67, 83, 85`<br>`advanceMenuProvider:32, 81, 87` |
| `lib/finance/advances/expense.dart:368` | `tenantSessionProvider:368` |
| `lib/finance/advances/expense_form.dart:162` | `serverManagerProvider:162` |
| `lib/finance/advances/forms.dart:47` | `tenantSessionProvider:47` |
| `lib/finance/advances/hub.dart:52` | `advanceApiProvider:52, 56` |
| `lib/finance/advances/records_editor.dart:129` | `serverManagerProvider:129` |
| `lib/finance/annual/bundles.dart:9` | `currentOrganizationProvider:9, 107`<br>`currentOrganizationFunctionProvider:20, 108` |
| `lib/finance/annual/screens.dart:33` | `permissionStateProvider:33, 34`<br>`financeApiProvider:36` |
| `lib/finance/bank/screens.dart:49` | `permissionStateProvider:49`<br>`financeApiProvider:52` |
| `lib/finance/bank/widgets.dart:513` | `financeApiProvider:513, 514, 618, 633` |
| `lib/finance/building_year/screens.dart:29` | `permissionStateProvider:29, 130, 1378`<br>`financeApiProvider:46, 126` |
| `lib/finance/finance_api.dart:34` | `currentOrganizationProvider:34`<br>`currentOrganizationFunctionProvider:35`<br>`tenantSessionProvider:36`<br>`offlineIdentityProvider:37`<br>`permissionStateProvider:39, 58, 66, 79, 103`<br>`dioProvider:47`<br>`isOfflineProvider:98, 107`<br>`canReadOfflineProvider:99`<br>`canEditOfflineProvider:100` |
| `lib/finance/finance_calendar.dart:21` | `permissionStateProvider:21`<br>`financeApiProvider:27` |
| `lib/finance/finance_guide.dart:114` | `permissionStateProvider:114` |
| `lib/finance/finance_home.dart:193` | `currentOrganizationProvider:193, 197`<br>`tenantSessionProvider:194, 198`<br>`currentOrganizationFunctionProvider:199`<br>`permissionStateProvider:200`<br>`advanceMenuProvider:206`<br>`financeApiProvider:213, 420` |
| `lib/finance/finance_insights.dart:46` | `tenantSessionProvider:46, 63, 182`<br>`currentOrganizationProvider:47, 64, 183`<br>`isOfflineProvider:58, 409`<br>`permissionStateProvider:65, 185, 282, 293, 340`<br>`incidentAiReplyServiceProvider:197`<br>`currentOrganizationFunctionProvider:234`<br>`currentUserProvider:416, 417` |
| `lib/finance/finance_queue.dart:43` | `financeApiProvider:43, 87, 135`<br>`permissionStateProvider:217, 231` |
| `lib/finance/finance_setup.dart:22` | `financeApiProvider:22, 39` |
| `lib/finance/journal/accounts.dart:140` | `financeApiProvider:140, 178, 246, 1729`<br>`permissionStateProvider:143, 144, 181, 245, 349, 364, 762, 1344, 1728`<br>`openingProofPickerProvider:1644` |
| `lib/finance/journal/entry.dart:19` | `financeApiProvider:19`<br>`permissionStateProvider:29, 63` |
| `lib/finance/journal/filters.dart:259` | `permissionStateProvider:259, 316`<br>`financeApiProvider:273` |
| `lib/finance/journal/forms.dart:100` | `financeApiProvider:100, 120, 487`<br>`permissionStateProvider:115, 121, 122, 488, 951` |
| `lib/finance/journal/operations.dart:53` | `financeApiProvider:53, 64, 114, 162`<br>`permissionStateProvider:55, 60, 183, 247` |
| `lib/finance/journal/overview.dart:8` | `permissionStateProvider:8, 58`<br>`financeApiProvider:14, 32` |
| `lib/finance/journal/screens.dart:106` | `financeApiProvider:106, 167, 187, 198, 210, 220, 261, 268, 486, 507, 531, 546`<br>`permissionStateProvider:275, 543` |
| `lib/finance/payroll/payment_review.dart:14` | `financeApiProvider:14, 110, 130`<br>`permissionStateProvider:39, 112, 131` |
| `lib/finance/payroll/payments.dart:84` | `financeApiProvider:84`<br>`permissionStateProvider:85`<br>`currentOrganizationProvider:87`<br>`offlineIdentityProvider:90`<br>`payrollStorageLockProvider:117` |
| `lib/finance/payroll/screens.dart:77` | `financeApiProvider:77`<br>`permissionStateProvider:78` |
| `lib/finance/purchases/document_drafts.dart:10` | `financeApiProvider:10, 15`<br>`permissionStateProvider:11, 16` |
| `lib/finance/purchases/documents.dart:79` | `financeApiProvider:79` |
| `lib/finance/purchases/editor.dart:139` | `allIncidentsProvider:139, 140` |
| `lib/finance/purchases/incident_block.dart:90` | `permissionStateProvider:90, 393, 459, 471, 564, 702`<br>`currentOrganizationFunctionProvider:91, 394, 462, 469, 565, 703`<br>`financeApiProvider:120, 398, 405, 407, 465, 470, 563, 701`<br>`isOfflineProvider:122, 395, 474, 493, 558, 713`<br>`allIncidentsProvider:130` |
| `lib/finance/purchases/queue.dart:533` | `allIncidentsProvider:533, 568` |
| `lib/finance/purchases/screens.dart:176` | `financeApiProvider:176, 197`<br>`permissionStateProvider:207`<br>`offlineIdentityProvider:208` |
| `lib/finance/receipts/bank_proof.dart:36` | `permissionStateProvider:36, 92, 133, 189`<br>`financeApiProvider:132`<br>`bankProofPickerProvider:149` |
| `lib/finance/receipts/cash_year.dart:16` | `financeApiProvider:16`<br>`permissionStateProvider:17` |
| `lib/finance/receipts/payment_reversal.dart:21` | `financeApiProvider:21, 34, 43, 137, 174, 342`<br>`permissionStateProvider:45`<br>`isOfflineProvider:127, 192, 340`<br>`cashierFinanceEnabledProvider:188`<br>`canInspectReceiptProvider:368` |
| `lib/finance/receipts/payment_sources.dart:17` | `currentOrganizationProvider:17`<br>`tenantSessionProvider:18`<br>`currentOrganizationFunctionProvider:23, 92`<br>`permissionStateProvider:24, 91, 127`<br>`cashierSessionProvider:43`<br>`_sourceReviewProvider:45, 48, 54, 249, 306`<br>`financeApiProvider:66, 106, 178, 264, 299, 503, 514`<br>`cashierFinanceEnabledProvider:126`<br>`isOfflineProvider:179, 260, 265, 302, 303`<br>`cashierPausedProvider:190, 272, 307, 311`<br>`paymentSourcesProvider:262, 267, 301, 323, 466, 468, 517, 526`<br>`canAllocatePaymentProvider:335` |
| `lib/finance/receipts/payments.dart:153` | `permissionStateProvider:153, 156, 340` |
| `lib/finance/receipts/screens.dart:55` | `financeApiProvider:55, 86, 90, 121`<br>`permissionStateProvider:56, 91` |
| `lib/finance/receipts/shifts.dart:14` | `financeApiProvider:14, 742`<br>`cashierPausedProvider:26, 32`<br>`outboxActorScopeProvider:56`<br>`outboxActiveItemsProvider:57`<br>`permissionStateProvider:175, 420, 548` |
| `lib/finance/reports/presentation.dart:287` | `permissionStateProvider:287` |
| `lib/finance/reports/purchases.dart:87` | `permissionStateProvider:87, 102, 350`<br>`financeApiProvider:99` |
| `lib/finance/reports/rso_editor.dart:323` | `permissionStateProvider:323, 658` |
| `lib/finance/reports/rso_page.dart:36` | `permissionStateProvider:36`<br>`financeApiProvider:43` |
| `lib/finance/reports/screens.dart:42` | `permissionStateProvider:42, 68, 196, 229, 287, 617`<br>`financeApiProvider:49, 70, 226` |
| `lib/finance/tasks/obligation_form.dart:43` | `financeApiProvider:43`<br>`permissionStateProvider:44, 45` |
| `lib/finance/tasks/obligations.dart:38` | `permissionStateProvider:38, 123, 261`<br>`currentOrganizationFunctionProvider:40`<br>`financeApiProvider:54, 84, 121` |
| `lib/finance/tasks/screens.dart:39` | `financeApiProvider:39, 142, 241, 312, 401, 444, 455`<br>`permissionStateProvider:68, 234, 313, 347, 402, 504`<br>`canReadOfflineProvider:267`<br>`outboxActorScopeProvider:316, 351, 352`<br>`outboxActiveItemsProvider:361, 362, 576` |

## main.dart

| Файл и первая ссылка | Провайдеры и строки |
|---|---|
| `lib/main.dart:29` | `dioProvider:29, 603, 606, 628, 632`<br>`myWorkLocationProvider:47, 985, 986, 1004, 1005`<br>`serverManagerProvider:124`<br>`authProvider:125, 758, 872, 1068`<br>`offlineIdentityProvider:182, 185, 337, 343, 355, 652, 757, 1073`<br>`isOfflineProvider:184, 220, 230, 295, 311, 315, 320, 324, 473, 494, 519, 605, 631, 654, 667, 762, 820, 937, 968`<br>`permissionStateProvider:187, 197, 318, 581, 582, 614, 616, 621, 639, 641, 646, 650, 668, 671, 697, 698, 898, 900, 926`<br>`currentUserProvider:191, 198, 317, 908, 932`<br>`syncWorkerProvider:202, 383`<br>`outboxSyncServiceProvider:203, 391`<br>`serverReachabilityProvider:221, 515, 841, 939`<br>`backgroundProcessGateProvider:235, 310, 374, 476, 520, 528, 761, 823, 845, 852, 894, 904, 969, 995, 1078`<br>`mobilePushServiceProvider:249, 477, 777, 1077`<br>`workLocationServiceProvider:250, 478, 783, 982`<br>`realtimeServiceProvider:254, 460, 472, 536, 572, 789`<br>`syncServiceProvider:258, 497, 544, 814, 1008, 1047`<br>`boilerHouseServiceProvider:264`<br>`locationServiceProvider:271`<br>`incidentServiceProvider:278, 553, 1014`<br>`unreadCountsProvider:285, 561, 914, 1021, 1056`<br>`offlineCacheServiceProvider:321, 323`<br>`canReadOfflineProvider:322, 955, 970`<br>`offlineTileWarmerProvider:325`<br>`syncRepositoryProvider:341`<br>`offlineOutboxRepositoryProvider:352`<br>`appUpdateVersionProvider:372`<br>`dataSyncServiceProvider:496, 543, 813, 910, 1009`<br>`currentOrganizationFunctionProvider:601, 605, 627, 631, 653, 672, 695, 794`<br>`advanceApiProvider:619`<br>`tenantSessionProvider:651`<br>`sberConnectionProvider:676`<br>`financeApiProvider:700`<br>`allIncidentsProvider:787`<br>`windowsNotificationServiceProvider:791`<br>`secureStorageServiceProvider:863`<br>`mapDataProvider:1052`<br>`themeModeProvider:1088` |

## management_registry

| Файл и первая ссылка | Провайдеры и строки |
|---|---|
| `lib/management_registry/gis_manual_dialog.dart:23` | `permissionStateProvider:23, 86, 846`<br>`isOfflineProvider:24, 87, 847`<br>`registryServiceProvider:27, 35, 85, 845` |
| `lib/management_registry/gis_placement_card.dart:32` | `registryGisReportProvider:32, 194`<br>`registryPageProvider:33`<br>`isOfflineProvider:193` |
| `lib/management_registry/gis_placement_dialog.dart:28` | `permissionStateProvider:28, 73, 278`<br>`isOfflineProvider:29, 74, 279`<br>`registryServiceProvider:32, 40, 72, 277` |
| `lib/management_registry/gis_report_screen.dart:114` | `registryServiceProvider:114, 654, 2052, 2059`<br>`isOfflineProvider:115, 118, 122, 624, 821, 928, 2048`<br>`realtimeEventBusProvider:129`<br>`permissionStateProvider:622, 905`<br>`registryGisReportProvider:625, 626, 822, 939, 940, 2008, 2038, 2063`<br>`locationServiceProvider:2023`<br>`registryPageProvider:2064` |
| `lib/management_registry/house_duplicates_screen.dart:80` | `permissionStateProvider:80, 131, 137, 188`<br>`isOfflineProvider:81, 132, 193`<br>`registryServiceProvider:99, 130, 190`<br>`registryMapTargetProvider:456` |
| `lib/management_registry/house_management.dart:40` | `permissionStateProvider:40`<br>`registryMapProvider:42`<br>`isOfflineProvider:55`<br>`registryAccessProvider:71` |
| `lib/management_registry/house_merge_dialog.dart:24` | `permissionStateProvider:24, 246, 938`<br>`isOfflineProvider:25, 247, 939`<br>`registryServiceProvider:28, 36, 245, 370, 937` |
| `lib/management_registry/management_registry_screen.dart:74` | `isOfflineProvider:74, 242, 258, 733`<br>`registryServiceProvider:76, 81, 102, 160, 230, 352, 361, 408, 415`<br>`registryPageProvider:104, 246, 454`<br>`permissionStateProvider:195, 734`<br>`offlineIdentityProvider:233`<br>`registryAccessProvider:243, 416, 743`<br>`registryRevisionProvider:244, 720, 744` |
| `lib/management_registry/map_link_dialog.dart:111` | `permissionStateProvider:111, 337, 455`<br>`isOfflineProvider:112, 338, 456`<br>`registryServiceProvider:116, 133, 141, 336, 454`<br>`registryMapTargetProvider:323`<br>`registryAccessProvider:348, 374, 457`<br>`registryPageProvider:883` |
| `lib/management_registry/map_navigation.dart:27` | `permissionStateProvider:27`<br>`locationServiceProvider:32`<br>`registryMapTargetProvider:35` |
| `lib/management_registry/map_registry.dart:349` | `offlineCacheStoreProvider:349`<br>`isOfflineProvider:350`<br>`registryServiceProvider:351`<br>`realtimeEventBusProvider:376`<br>`registryRevisionProvider:383`<br>`permissionStateProvider:451`<br>`offlineIdentityProvider:452, 462`<br>`currentOrganizationProvider:455`<br>`_stream:458, 462` |
| `lib/management_registry/registry_cards.dart:450` | `isOfflineProvider:450, 491, 540, 988, 1325`<br>`registryMapTargetProvider:451, 504, 819, 898`<br>`permissionStateProvider:541, 990, 1379`<br>`registryGisReportProvider:556, 1308, 1326`<br>`registryPageProvider:1309` |
| `lib/management_registry/registry_city.dart:324` | `registryRevisionProvider:324, 407` |
| `lib/management_registry/registry_common.dart:353` | `registryServiceProvider:353, 384, 665, 677`<br>`registryPageProvider:379`<br>`registryAccessProvider:666, 672`<br>`isOfflineProvider:673`<br>`permissionStateProvider:675` |
| `lib/management_registry/registry_curation.dart:324` | `registryServiceProvider:324` |
| `lib/management_registry/registry_edits.dart:11` | `registryAccessProvider:11`<br>`registryServiceProvider:15, 585, 1710`<br>`isOfflineProvider:16`<br>`permissionStateProvider:18` |
| `lib/management_registry/registry_history.dart:23` | `registryServiceProvider:23, 28`<br>`isOfflineProvider:27`<br>`permissionStateProvider:31`<br>`registryAccessProvider:297`<br>`registryRevisionProvider:299` |
| `lib/management_registry/registry_imports.dart:72` | `registryServiceProvider:72, 129, 960, 989, 1018, 1024, 1061, 1126, 1159, 1270, 1295`<br>`registryPageProvider:166, 900, 943, 1068, 1072, 1086`<br>`isOfflineProvider:894, 1273`<br>`registryAccessProvider:1272, 3513`<br>`permissionStateProvider:1574` |
| `lib/management_registry/registry_map_filter.dart:43` | `offlineIdentityProvider:43, 69, 76, 105`<br>`registryMapProvider:44, 102`<br>`registryPointFilterProvider:60, 79` |
| `lib/management_registry/registry_monitor.dart:9` | `registryPageProvider:9, 23, 468, 474, 850, 851, 853`<br>`registryServiceProvider:442, 455, 837, 1174`<br>`isOfflineProvider:456` |
| `lib/management_registry/registry_review.dart:564` | `registryServiceProvider:564, 599, 836, 1110`<br>`registryAccessProvider:598, 1108`<br>`permissionStateProvider:601, 1109` |
| `lib/management_registry/registry_service.dart:79` | `currentOrganizationProvider:79`<br>`offlineIdentityProvider:80`<br>`dioProvider:81`<br>`isOfflineProvider:89, 116, 143`<br>`realtimeEventBusProvider:91, 105`<br>`registryServiceProvider:97, 128, 146`<br>`_registryUpdates:117, 157`<br>`registryAccessProvider:153, 182, 189`<br>`registryRevisionProvider:159, 190`<br>`registryPageProvider:191` |
| `lib/management_registry/registry_workspace.dart:573` | `permissionStateProvider:573`<br>`registryRevisionProvider:575` |

## providers

| Файл и первая ссылка | Провайдеры и строки |
|---|---|
| `lib/providers/action_log_providers.dart:13` | `offlineIdentityProvider:13, 35`<br>`currentOrganizationProvider:14, 36`<br>`realtimeEventBusProvider:15`<br>`actionLogServiceProvider:19, 37` |
| `lib/providers/activity_providers.dart:19` | `offlineIdentityProvider:19`<br>`activityServiceProvider:21, 69`<br>`realtimeServiceProvider:22`<br>`realtimeEventBusProvider:25` |
| `lib/providers/ai_analytics_provider.dart:12` | `tenantSessionProvider:12`<br>`currentOrganizationProvider:13`<br>`currentOrganizationFunctionProvider:14`<br>`offlineIdentityProvider:15`<br>`permissionStateProvider:16, 42`<br>`incidentAiReplyServiceProvider:19, 57`<br>`aiCatalogProvider:32, 43`<br>`isOfflineProvider:33, 41`<br>`aiAllOrganizationsProvider:51` |
| `lib/providers/app_update_provider.dart:23` | `installerMetadataClientProvider:23`<br>`webVersionProvider:47`<br>`iosUpdateChannelProvider:56`<br>`iosReleaseProvider:58`<br>`installerSupportedProvider:65`<br>`installerDownloadsProvider:67` |
| `lib/providers/auth_providers.dart:93` | `currentUserProvider:93, 140, 151, 356`<br>`mapDataProvider:94`<br>`mapSearchQueryProvider:95`<br>`mapFilterProvider:96`<br>`usersWithPresenceProvider:97`<br>`offlineIdentityProvider:102, 282, 416, 480`<br>`currentOrganizationProvider:103, 418, 485`<br>`currentOrganizationFunctionProvider:104, 147, 419, 487`<br>`realtimeEventBusProvider:111`<br>`tokenRefreshCoordinatorProvider:115, 195, 232, 302, 417, 439, 482, 557`<br>`permissionStateProvider:127, 212, 266, 283, 365, 408, 411, 465, 566`<br>`windowsNotificationServiceProvider:170`<br>`mobilePushServiceProvider:172`<br>`workLocationServiceProvider:183, 194, 542`<br>`secureStorageServiceProvider:189, 228, 388`<br>`backgroundProcessGateProvider:198, 536, 561`<br>`realtimeServiceProvider:203, 524, 547`<br>`offlineAuthVaultProvider:209, 371, 468, 552`<br>`serverReachabilityProvider:274, 319, 415, 444, 445`<br>`isOfflineProvider:346`<br>`noNetworkInterfaceProvider:443`<br>`authServiceProvider:459, 556`<br>`offlineCacheStoreProvider:553` |
| `lib/providers/boiler_digital_twin_provider.dart:29` | `realtimeEventBusProvider:29`<br>`realtimeServiceProvider:41, 103, 231, 332`<br>`telemetryOverviewProvider:52, 534, 568, 656`<br>`isOfflineProvider:66, 134, 341, 371, 465, 602`<br>`offlineIdentityProvider:101, 229, 330`<br>`currentOrganizationProvider:102, 230, 331`<br>`telemetryServiceProvider:122, 154, 248, 382, 406, 431, 524, 559, 608, 650, 679, 698, 711, 725`<br>`backgroundProcessGateProvider:134, 371` |
| `lib/providers/chat_providers.dart:32` | `offlineIdentityProvider:32, 44`<br>`syncRepositoryProvider:34, 45, 243, 297, 468, 481`<br>`offlineOutboxRepositoryProvider:46, 301, 448, 454`<br>`outboxActorScopeProvider:47, 300`<br>`realtimeServiceProvider:50, 227`<br>`effectiveConnectionStatusProvider:60`<br>`outboxSyncActivityProvider:130`<br>`isOfflineProvider:226, 239, 305, 379`<br>`commentServiceProvider:242, 384, 467, 486`<br>`chatFreshnessProvider:264`<br>`currentUserProvider:298`<br>`canEditOfflineProvider:303`<br>`permissionStateProvider:304`<br>`outboxSyncServiceProvider:449` |
| `lib/providers/connectivity_provider.dart:24` | `connectivityProvider:24`<br>`serverReachabilityProvider:32`<br>`noNetworkInterfaceProvider:41, 47`<br>`serverUnreachableProvider:42`<br>`connectionStatusProvider:50` |
| `lib/providers/house_directory_providers.dart:13` | `permissionStateProvider:13`<br>`isOfflineProvider:16, 22`<br>`realtimeEventBusProvider:24`<br>`locationServiceProvider:45` |
| `lib/providers/incident_form_controller.dart:1042` | `isOfflineProvider:1042, 1461, 1529`<br>`heatingNetworkServiceProvider:1047`<br>`currentOrganizationFunctionProvider:1073`<br>`writeAccessProvider:1360`<br>`incidentServiceProvider:1370`<br>`syncRepositoryProvider:1371`<br>`canEditOfflineProvider:1462, 1521`<br>`permissionStateProvider:1523`<br>`telemetryOverviewProvider:1579`<br>`incidentVerificationsSummaryProvider:1582`<br>`boilerDigitalTwinProvider:1593` |
| `lib/providers/incident_providers.dart:76` | `offlineIdentityProvider:76`<br>`syncRepositoryProvider:99, 600`<br>`filteredIncidentsProvider:219`<br>`usersMapProvider:220`<br>`currentOrganizationFunctionProvider:221, 504`<br>`incidentVerificationsSummaryProvider:223, 513`<br>`allIncidentsProvider:502`<br>`incidentFilterProvider:503`<br>`currentUserIdProvider:509`<br>`incidentServiceProvider:602`<br>`realtimeEventBusProvider:619` |
| `lib/providers/incident_writes.dart:24` | `incidentServiceProvider:24`<br>`syncRepositoryProvider:25, 65`<br>`isOfflineProvider:33, 60`<br>`canEditOfflineProvider:34, 61`<br>`permissionStateProvider:53`<br>`heatingNetworkServiceProvider:63` |
| `lib/providers/management_company_providers.dart:13` | `offlineIdentityProvider:13`<br>`currentOrganizationProvider:14`<br>`realtimeEventBusProvider:15`<br>`managementCompanyServiceProvider:51, 57` |
| `lib/providers/map_providers.dart:184` | `offlineIdentityProvider:184, 340`<br>`syncRepositoryProvider:188, 376, 725, 731`<br>`currentOrganizationFunctionProvider:189, 584, 708`<br>`canFetchHousesProvider:269`<br>`isOfflineProvider:301`<br>`permissionStateProvider:388`<br>`boilerHouseServiceProvider:405`<br>`locationServiceProvider:407, 565`<br>`incidentServiceProvider:409`<br>`heatingNetworkServiceProvider:411`<br>`mapDataProvider:500, 521, 550, 581, 710`<br>`mapSearchQueryProvider:516, 582`<br>`mapAddressSearchProvider:519, 615`<br>`registryMapProvider:523`<br>`mapFilterProvider:583`<br>`matchingHouseCountsProvider:602`<br>`mapHouseScoresProvider:605` |
| `lib/providers/map_tile_provider.dart:187` | `mapTileSourceProvider:187`<br>`isDarkModeProvider:188` |
| `lib/providers/meter_providers.dart:39` | `offlineIdentityProvider:39`<br>`realtimeEventBusProvider:40`<br>`dioProvider:48`<br>`meterServiceProvider:54, 59, 65, 71` |
| `lib/providers/network_editor_controller.dart:565` | `offlineIdentityProvider:565`<br>`realtimeEventBusProvider:569`<br>`syncRepositoryProvider:594, 1415, 1720, 1740, 1762, 1784, 1988`<br>`heatingNetworkServiceProvider:1695, 1972`<br>`isOfflineProvider:2018`<br>`syncWorkerProvider:2027` |
| `lib/providers/offline_edit_permission.dart:9` | `currentUserProvider:9, 19`<br>`usersWithPresenceProvider:22`<br>`isOfflineProvider:41`<br>`canEditOfflineProvider:43` |
| `lib/providers/organization_providers.dart:12` | `offlineIdentityProvider:12`<br>`realtimeEventBusProvider:13`<br>`organizationServiceProvider:21` |
| `lib/providers/pending_count_provider.dart:43` | `syncRepositoryProvider:43`<br>`syncWorkerProvider:50` |
| `lib/providers/resident_registration_providers.dart:12` | `currentOrganizationProvider:12`<br>`realtimeEventBusProvider:13`<br>`dioProvider:22` |
| `lib/providers/theme_provider.dart:57` | `themeControllerProvider:57, 72` |
| `lib/providers/user_presence_provider.dart:112` | `offlineIdentityProvider:112`<br>`currentOrganizationProvider:113`<br>`userServiceProvider:114, 163, 460`<br>`realtimeServiceProvider:212`<br>`realtimeEventBusProvider:214`<br>`backgroundProcessGateProvider:249`<br>`avatarCacheServiceProvider:412` |
| `lib/providers/work_location_requests.dart:14` | `offlineIdentityProvider:14, 70`<br>`currentUserProvider:15`<br>`_currentStaffProvider:28, 35`<br>`permissionStateProvider:30, 37`<br>`workLocationViewerProvider:71, 104, 128`<br>`workLocationServiceProvider:72, 121`<br>`isOfflineProvider:73, 113`<br>`usersWithPresenceProvider:80, 107` |

## repositories

| Файл и первая ссылка | Провайдеры и строки |
|---|---|
| `lib/repositories/offline_accounts.dart:8` | `syncRepositoryProvider:8`<br>`offlineCacheStoreProvider:9` |
| `lib/repositories/offline_bulk_accounts.dart:15` | `offlineCacheStoreProvider:15`<br>`offlineAccountsProvider:16`<br>`permissionStateProvider:18`<br>`canEditOfflineProvider:19`<br>`isOfflineProvider:20` |
| `lib/repositories/offline_outbox_repository.dart:82` | `currentOrganizationProvider:82`<br>`currentUserProvider:83`<br>`databaseProvider:88`<br>`offlineOutboxRepositoryProvider:93, 103, 114, 126`<br>`outboxActorScopeProvider:94, 104, 115, 127` |
| `lib/repositories/sync_repository.dart:29` | `databaseProvider:29`<br>`currentOrganizationFunctionProvider:32` |

## screens

| Файл и первая ссылка | Провайдеры и строки |
|---|---|
| `lib/screens/account_deletion_screen.dart:90` | `userServiceProvider:90`<br>`secureStorageServiceProvider:97`<br>`chatHiddenUsersProvider:100`<br>`savedCredentialsServiceProvider:102`<br>`authProvider:115` |
| `lib/screens/account_details_screen.dart:135` | `permissionStateProvider:135, 164, 364`<br>`gisDetailsServiceProvider:162, 968, 984, 1189, 1205`<br>`legalCaseServiceProvider:168, 205` |
| `lib/screens/account_dossier_360_screen.dart:109` | `accountDossier360ServiceProvider:109, 135, 156`<br>`permissionStateProvider:316` |
| `lib/screens/account_form_screen.dart:207` | `realtimeEventBusProvider:207`<br>`gisDetailsServiceProvider:252`<br>`locationServiceProvider:301`<br>`offlineAccountsProvider:302`<br>`isOfflineProvider:350, 382`<br>`canEditOfflineProvider:351, 383`<br>`permissionStateProvider:446`<br>`dioProvider:1150, 1171, 1415, 2103, 2128`<br>`whatsappBroadcastServiceProvider:1226` |
| `lib/screens/account_gis_screen.dart:149` | `realtimeEventBusProvider:149`<br>`gisDetailsServiceProvider:336`<br>`isOfflineProvider:529`<br>`canEditOfflineProvider:530`<br>`locationServiceProvider:531`<br>`offlineAccountsProvider:536`<br>`permissionStateProvider:597` |
| `lib/screens/accountant_help_screen.dart:105` | `permissionStateProvider:105` |
| `lib/screens/accounts_bulk_screen.dart:136` | `gisDetailsServiceProvider:136`<br>`accountsBulkServiceProvider:277, 297`<br>`dioProvider:863`<br>`permissionStateProvider:973` |
| `lib/screens/accounts_list_screen.dart:107` | `serverReachabilityProvider:107, 109`<br>`syncActivityProvider:123`<br>`gisDetailsServiceProvider:248`<br>`currentOrganizationProvider:271, 292`<br>`isOfflineProvider:275, 713, 2006`<br>`dioProvider:292, 329, 717`<br>`canEditOfflineProvider:672, 729, 2007`<br>`offlineAccountsProvider:677, 2003, 2009`<br>`permissionStateProvider:799, 809, 830, 861, 1313, 1384, 1467, 1481, 1528`<br>`locationServiceProvider:2008` |
| `lib/screens/accounts_mass_screen.dart:189` | `accountsBulkServiceProvider:189, 352, 388, 437, 482, 510, 601, 729, 1665`<br>`permissionStateProvider:474, 636, 797, 897, 1194, 1515`<br>`tenantSessionProvider:790` |
| `lib/screens/action_log_list_screen.dart:120` | `permissionStateProvider:120, 472`<br>`realtimeEventBusProvider:126`<br>`currentOrganizationProvider:204, 469`<br>`actionLogUsersProvider:214, 262, 483`<br>`actionLogServiceProvider:293, 317, 431`<br>`offlineIdentityProvider:466` |
| `lib/screens/activity_monitor_screen.dart:331` | `dioProvider:331, 380, 1526, 1590`<br>`permissionStateProvider:811, 993` |
| `lib/screens/add_server_screen.dart:80` | `serverManagerProvider:80` |
| `lib/screens/address_book_screen.dart:38` | `locationServiceProvider:38, 185, 199, 324, 358, 390, 531, 1196`<br>`currentOrganizationFunctionProvider:80, 657, 812, 813, 1143`<br>`houseKindCountsProvider:297, 796`<br>`_searchCount:298, 794`<br>`dioProvider:767`<br>`registryMapProvider:804`<br>`permissionStateProvider:811` |
| `lib/screens/address_compare_screen.dart:202` | `isOfflineProvider:202, 274, 352, 465, 868, 3539, 3615, 3633, 3889, 4324`<br>`permissionStateProvider:202, 3536, 3632`<br>`realtimeServiceProvider:312, 902`<br>`addressMatcherServiceProvider:362, 380, 544, 598, 680, 752, 791, 879, 1036, 1103, 1113, 1130, 1179, 1240, 1300, 1371, 1511, 1584, 1758, 1839, 1982, 2023, 2072, 2145, 2173, 2223, 2386, 2435, 2576, 2762, 2987, 3013, 3036, 3052, 3061, 3110, 3142, 3273, 4255, 5392`<br>`secureStorageServiceProvider:381, 2296, 2316, 2343, 2360, 2462, 2721, 2752` |
| `lib/screens/ai_analytics_screen.dart:60` | `aiAllOrganizationsProvider:60, 72, 117, 391, 658`<br>`isOfflineProvider:111, 378, 456, 512, 831, 995`<br>`aiCatalogProvider:112, 118, 377, 457, 486, 508, 612`<br>`permissionStateProvider:116, 174, 385, 509, 666`<br>`aiGlobalCatalogProvider:118, 392, 407`<br>`currentOrganizationFunctionProvider:190, 663`<br>`incidentAiReplyServiceProvider:460, 516, 538, 665, 778`<br>`tenantSessionProvider:656`<br>`currentOrganizationProvider:662`<br>`offlineIdentityProvider:664` |
| `lib/screens/announcement_editor_screen.dart:103` | `dioProvider:103`<br>`realtimeEventBusProvider:204`<br>`announcementServiceProvider:488, 786` |
| `lib/screens/announcements_management_screen.dart:54` | `announcementServiceProvider:54, 92, 141, 181, 620`<br>`permissionStateProvider:227` |
| `lib/screens/archives_screen.dart:48` | `dioProvider:48, 324` |
| `lib/screens/audit_finance_screen.dart:128` | `currentOrganizationProvider:128`<br>`actionLogUsersProvider:134, 146, 290`<br>`actionLogServiceProvider:185, 221, 263` |
| `lib/screens/backups_screen.dart:21` | `offlineIdentityProvider:21, 38`<br>`realtimeEventBusProvider:22`<br>`backupServiceProvider:33, 142, 512, 548, 576`<br>`fullDumpServiceProvider:39, 74, 107`<br>`isOfflineProvider:126, 648`<br>`outboxActorScopeProvider:127`<br>`offlineOutboxRepositoryProvider:131`<br>`backupsProvider:147, 516, 552, 578, 647, 677, 793`<br>`dataSyncServiceProvider:509, 545`<br>`syncServiceProvider:510, 546`<br>`fullDumpManifestPreviewProvider:678, 965` |
| `lib/screens/benefits_screen.dart:90` | `dioProvider:90, 121, 510, 642, 836, 1066` |
| `lib/screens/billing_screen.dart:116` | `dioProvider:116, 233, 333, 428, 490, 546, 627, 758, 944, 1099, 2629`<br>`isOfflineProvider:319, 529, 1267` |
| `lib/screens/boiler_digital_twin_screen.dart:147` | `boilerDigitalTwinProvider:147, 148`<br>`permissionStateProvider:149` |
| `lib/screens/boiler_houses_comparison_screen.dart:139` | `realtimeServiceProvider:139`<br>`isOfflineProvider:190, 232, 355`<br>`telemetryServiceProvider:233` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:149` | `cashierSessionProvider:149, 673, 728, 868`<br>`outboxSyncActivityProvider:152`<br>`cashierServiceProvider:312, 371, 389, 422, 500`<br>`permissionStateProvider:410, 437, 523, 786, 880, 1500, 1554`<br>`outboxDocItemsProvider:415, 679, 787, 897`<br>`isOfflineProvider:420, 468, 607, 894, 1499, 1628`<br>`offlineCacheStoreProvider:430`<br>`legalCaseServiceProvider:616`<br>`receiptReconcileServiceProvider:834`<br>`offlineOutboxRepositoryProvider:2202` |
| `lib/screens/cashier_detail/cashier_meters_card.dart:135` | `meterServiceProvider:135` |
| `lib/screens/cashier_detail/cashier_operation_panel.dart:484` | `cashierServiceProvider:484, 561`<br>`selectedShiftProvider:536, 1130, 1134, 1136, 1461`<br>`cashierFinanceEnabledProvider:548, 613, 935, 976, 1126, 1451`<br>`cashierPausedProvider:549, 1127`<br>`cashierSessionProvider:563, 565`<br>`paymentSourcesProvider:616, 627, 790, 797, 798, 936, 978, 1131, 1455`<br>`canAllocatePaymentProvider:617`<br>`isOfflineProvider:617, 626, 919, 1017, 1102, 1133`<br>`canInspectReceiptProvider:907, 977`<br>`financeApiProvider:908, 912, 1129, 1453`<br>`outboxActorScopeProvider:1015, 1063, 1064`<br>`canEditOfflineProvider:1025`<br>`offlineOutboxRepositoryProvider:1035, 1062` |
| `lib/screens/cashier_detail/cashier_receipt_dialog.dart:177` | `cashierSessionProvider:177, 474`<br>`printServiceProvider:222, 346, 367`<br>`offlineCacheStoreProvider:269`<br>`isOfflineProvider:287`<br>`cashierServiceProvider:306` |
| `lib/screens/charge_preview_screen.dart:85` | `dioProvider:85, 108`<br>`permissionStateProvider:151, 346`<br>`isOfflineProvider:348` |
| `lib/screens/command_palette.dart:64` | `offlineIdentityProvider:64, 73, 100`<br>`permissionStateProvider:65, 74, 101`<br>`currentOrganizationFunctionProvider:66, 75, 102`<br>`tenantSessionProvider:72`<br>`mapDataProvider:373`<br>`currentOrganizationProvider:427`<br>`advanceApiProvider:429`<br>`dioProvider:477` |
| `lib/screens/debt_notices_screen.dart:447` | `dioProvider:447, 473, 2004, 2100, 2275, 2407, 2433, 2452, 2474`<br>`permissionStateProvider:628, 734, 1184, 1187, 1532, 1535, 2046, 2128, 2172` |
| `lib/screens/debt_recovery_guide_screen.dart:139` | `permissionStateProvider:139` |
| `lib/screens/digital_twin_pilot_kpi_screen.dart:91` | `telemetryServiceProvider:91, 115, 141` |
| `lib/screens/dossier_review_queue_screen.dart:64` | `residentDossierServiceProvider:64` |
| `lib/screens/entrance_assignment_screen.dart:174` | `dioProvider:174, 296` |
| `lib/screens/extra_services_screen.dart:83` | `dioProvider:83, 545, 590, 649, 713, 786, 826` |
| `lib/screens/gis_contact_transfer_screen.dart:39` | `permissionStateProvider:39, 99, 168, 262, 270`<br>`currentOrganizationProvider:40, 166, 259, 269`<br>`isOfflineProvider:163, 279`<br>`dioProvider:178, 261`<br>`offlineIdentityProvider:260`<br>`currentUserProvider:278` |
| `lib/screens/gis_executors_screen.dart:21` | `gisExecutorsProvider:21, 59, 68, 331, 334, 424, 434`<br>`gisExecutorServiceProvider:260, 268, 301, 411` |
| `lib/screens/gis_params_screen.dart:145` | `gisDetailsServiceProvider:145, 186`<br>`writeAccessProvider:179, 344, 1143`<br>`permissionStateProvider:180, 343, 1141`<br>`gisCatalogProvider:345` |
| `lib/screens/gis_screen.dart:55` | `offlineIdentityProvider:55, 104, 197`<br>`currentOrganizationProvider:56, 105`<br>`realtimeEventBusProvider:57, 106`<br>`isOfflineProvider:90, 111, 1429, 3158`<br>`permissionStateProvider:91, 112, 198, 1428, 1720, 3724, 3756, 3770`<br>`gisServiceProvider:93, 290, 573, 597, 1687, 1867, 1883, 2055, 2078, 2099, 2126, 2250, 2323, 2518, 2551, 2578, 2690, 2774, 2885, 3157`<br>`offlineCacheStoreProvider:113, 199`<br>`boilerHouseServiceProvider:116`<br>`gisPreflightProvider:273, 1436`<br>`gisPdComponentsProvider:302, 575`<br>`_gisOfflineSummary:1275, 1307, 1472`<br>`gisTemplatesProvider:1426, 1471, 1495`<br>`tenantSessionProvider:1427`<br>`dioProvider:1562` |
| `lib/screens/hidden_users_screen.dart:14` | `chatHiddenUsersProvider:14, 106` |
| `lib/screens/house_structure_screen.dart:89` | `gisDetailsServiceProvider:89, 918, 947, 963, 981, 1012, 1023`<br>`permissionStateProvider:154` |
| `lib/screens/import_center/import_center_screen.dart:21` | `gisServiceProvider:21, 498`<br>`importCenterServiceProvider:263, 605, 616, 1058`<br>`importPolicyStorageProvider:431, 654, 2224, 2233`<br>`isOfflineProvider:455, 489, 531, 827, 3441`<br>`tenantSessionProvider:527`<br>`currentOrganizationProvider:528`<br>`offlineIdentityProvider:529`<br>`dioProvider:627`<br>`dataImportServiceProvider:834`<br>`accountsBulkServiceProvider:852`<br>`dataSyncServiceProvider:1231`<br>`syncServiceProvider:1232`<br>`importXlsServiceProvider:1783`<br>`permissionStateProvider:1956`<br>`accountDossier360ServiceProvider:3249` |
| `lib/screens/import_center/offline_import_checks.dart:11` | `outboxActorScopeProvider:11`<br>`offlineOutboxRepositoryProvider:15, 53, 61, 99`<br>`permissionStateProvider:82, 124`<br>`_checks:125` |
| `lib/screens/incident_chat_screen.dart:74` | `unreadCountsProvider:74`<br>`currentUserIdProvider:89`<br>`incidentChatProvider:93, 116, 552, 1504, 1543, 2164, 2190, 2221`<br>`isOfflineProvider:94`<br>`chatFreshnessProvider:95`<br>`permissionStateProvider:100`<br>`chatHiddenUsersProvider:1007, 2095, 2106`<br>`commentServiceProvider:2121`<br>`usersMapProvider:2254` |
| `lib/screens/incident_detail_screen.dart:136` | `unreadCountsProvider:136`<br>`realtimeEventBusProvider:139`<br>`incidentVerificationsSummaryProvider:175, 1026`<br>`telemetryOverviewProvider:178`<br>`boilerDigitalTwinProvider:182, 238`<br>`incidentServiceProvider:208`<br>`permissionStateProvider:218, 268, 1019, 1332, 1494`<br>`writeAccessProvider:279`<br>`singleIncidentProvider:1001, 1599`<br>`appealBriefRefreshProvider:1005`<br>`gisDeadlinePassedProvider:1009`<br>`currentOrganizationFunctionProvider:1020` |
| `lib/screens/incident_form_screen.dart:138` | `realtimeEventBusProvider:138`<br>`currentOrganizationFunctionProvider:154, 418, 532, 2153, 2206`<br>`incidentFormControllerProvider:156, 235, 256, 328, 367, 369, 380, 412, 2280, 2450, 2528`<br>`mapDataProvider:204, 370, 2205`<br>`usersProvider:371, 2437`<br>`permissionStateProvider:536`<br>`incidentVerificationsSummaryProvider:558` |
| `lib/screens/incident_list_screen.dart:77` | `incidentFilterProvider:77, 164, 165, 418, 422, 431, 542, 571, 758, 1138, 1167, 1212`<br>`unreadCountsProvider:79, 139, 744, 1184`<br>`incidentVerificationsSummaryProvider:107`<br>`telemetryOverviewProvider:110`<br>`boilerDigitalTwinProvider:114`<br>`isOfflineProvider:135, 1742`<br>`incidentServiceProvider:137, 1736`<br>`incidentScheduleManagerProvider:149`<br>`incidentViewModelsProvider:151`<br>`currentOrganizationFunctionProvider:152, 746, 1214, 1367, 1775, 1799`<br>`allIncidentsProvider:159, 502`<br>`currentUserProvider:163`<br>`permissionStateProvider:168, 745, 1213, 1312, 1366, 1598, 1649, 1697, 1818`<br>`incidentCardSettingsProvider:174, 1506`<br>`appealBriefRefreshProvider:1555`<br>`writeAccessProvider:1609, 1660, 1708`<br>`syncRepositoryProvider:1737`<br>`canEditOfflineProvider:1743` |
| `lib/screens/incident_reports_screen.dart:32` | `offlineIdentityProvider:32, 49, 65, 79, 93`<br>`currentOrganizationProvider:33, 50, 66, 80, 94`<br>`realtimeEventBusProvider:34, 51, 67, 81, 95`<br>`heatingNetworkServiceProvider:43, 60, 75, 89, 1369`<br>`incidentReportServiceProvider:103, 161, 180, 219`<br>`permissionStateProvider:110, 592, 593, 594, 1341`<br>`currentUserProvider:114, 118`<br>`usersProvider:116`<br>`isOfflineProvider:117, 480`<br>`currentOrganizationFunctionProvider:278, 342, 345, 591, 618, 1000`<br>`shiftsProvider:479, 503, 530, 553`<br>`emergencySegmentsAnalyticsProvider:504, 1166, 1272, 1816`<br>`activeTemporaryRepairsProvider:505, 1168, 1322, 1815`<br>`summary1TepProvider:506, 1409, 1476`<br>`networkHeatLoadsProvider:507, 1655, 1670`<br>`reportStaffProvider:773` |
| `lib/screens/ios_push_settings_screen.dart:27` | `mobilePushServiceProvider:27, 67`<br>`isOfflineProvider:68` |
| `lib/screens/legal_info_screen.dart:561` | `installerDownloadsProvider:561, 622`<br>`windowsStoreIdProvider:562` |
| `lib/screens/local_address_compare_screen.dart:88` | `permissionStateProvider:88, 131, 142, 200`<br>`databaseProvider:92` |
| `lib/screens/login_screen.dart:53` | `savedCredentialsServiceProvider:53, 80, 875, 891, 916`<br>`authProvider:68, 73, 123`<br>`serverStateProvider:76, 124`<br>`serverManagerProvider:77, 125, 859`<br>`installerDownloadsProvider:985, 1086`<br>`windowsStoreIdProvider:986` |
| `lib/screens/main_tabs_screen.dart:35` | `unreadCountsProvider:35, 41`<br>`allIncidentsProvider:42`<br>`permissionStateProvider:51`<br>`pendingResidentRegistrationsCountProvider:54`<br>`appUpdateVersionProvider:58` |
| `lib/screens/management_company_detail_screen.dart:45` | `realtimeEventBusProvider:45`<br>`managementCompanyServiceProvider:77, 132`<br>`managementCompaniesProvider:115, 134` |
| `lib/screens/management_company_form_screen.dart:84` | `realtimeEventBusProvider:84`<br>`isOfflineProvider:110`<br>`writeAccessProvider:111`<br>`managementCompanyServiceProvider:133`<br>`canEditOfflineProvider:172`<br>`syncRepositoryProvider:189` |
| `lib/screens/management_company_list_screen.dart:33` | `permissionStateProvider:33, 127, 296, 308, 333`<br>`managementCompanyServiceProvider:55`<br>`managementCompaniesProvider:57, 96, 156, 166, 188, 288` |
| `lib/screens/map_screen.dart:244` | `isOfflineProvider:244, 461, 496, 730, 1883, 2069, 3463, 3464, 4146, 8159, 8324, 8425, 8467`<br>`networkEditorProvider:431, 508, 539, 548, 620, 697, 702, 1296, 1299, 1301, 1373, 1411, 1449, 1583, 1585, 1595, 1605, 1638, 1673, 1750, 1791, 1804, 1805, 2009, 2014, 2180, 2214, 2228, 2235, 2261, 2262, 2275, 2304, 2330, 2331, 2813, 2814, 2846, 2847, 2906, 2924, 2935, 2958, 2959, 3044, 3052, 3068, 3117, 3121, 3210, 3359, 3386, 3662, 3666, 3669, 3672, 3675, 3678, 3681, 3684, 4252, 4257, 4259, 4260, 4267, 4268, 4275, 4277, 4278, 4279, 4288, 4292, 4294, 4296, 4298, 4919`<br>`permissionStateProvider:456, 1466, 1651, 1931, 2115, 2333, 2428, 2953, 2956, 3063, 3066, 3226, 3360, 4043, 4531, 5830, 5925, 6181`<br>`syncRepositoryProvider:465, 486, 1879, 2065, 8227`<br>`mapDataProvider:466, 512, 520, 1033, 1099, 1816, 1946, 2024, 2157, 2227, 2263, 2293, 2816, 2848, 2923, 2964, 3033, 3070, 3095, 3171, 3356, 5078, 5259, 5313, 5767, 5825, 6728, 7428, 7434, 7911, 8117`<br>`boilerHouseServiceProvider:533, 2066, 8177`<br>`registryMapProvider:613, 3354, 5361, 5991, 6732, 7421, 7502, 8113, 8122`<br>`registryMapTargetProvider:637`<br>`mapSearchQueryProvider:640, 1072, 1075, 1077, 3340, 5334, 5336, 6730, 6876, 6939, 6990`<br>`unreadCountsProvider:645, 4075, 4127`<br>`mapFilterProvider:1070, 3341, 3406, 5312, 5356, 5379, 5395, 5406, 5413, 5852, 6729, 6782, 6873, 6877, 6938, 6992, 6996, 7890`<br>`currentOrganizationFunctionProvider:1465, 1652, 1945, 1986, 2332, 3227, 3270, 3361, 4532, 4696, 5314, 5997, 6724, 7445, 8163`<br>`locationServiceProvider:1880, 8119, 8329, 8354`<br>`canEditOfflineProvider:1884, 2070`<br>`incidentScheduleManagerProvider:3352`<br>`registryPointFilterProvider:3353, 6731`<br>`filteredMapDataProvider:3357, 5768`<br>`mapSectionsProvider:3358`<br>`mapTelemetryRefreshProvider:3367`<br>`resolvedMapTileSourceProvider:3461, 8431`<br>`advanceMenuProvider:3466, 3467`<br>`mapShowPipesProvider:3775, 3779, 3788, 3801, 3804, 3854, 3873`<br>`telemetryOverviewProvider:3810, 3961, 5833`<br>`mapShowUsersOnMapProvider:4009`<br>`workLocationViewerProvider:4012`<br>`workLocationRequestsProvider:4015`<br>`usersWithPresenceProvider:4017`<br>`allIncidentsProvider:4062`<br>`mapUnreadShakeEnabledProvider:4134`<br>`appUpdateVersionProvider:4530`<br>`mapHasGisPairsProvider:4822, 7901`<br>`localMapHouseKindCountsProvider:5377`<br>`boilerHouseEquipmentSummaryProvider:5829`<br>`mapHouseScoresProvider:6739`<br>`matchingHouseCountsProvider:6941, 7882`<br>`houseKindCountsProvider:7874`<br>`writeAccessProvider:8149, 8313` |
| `lib/screens/meters/meter_bulk_readings_screen.dart:303` | `meterServiceProvider:303, 340, 590, 733, 768`<br>`isOfflineProvider:817, 913`<br>`permissionStateProvider:842, 871, 881` |
| `lib/screens/meters/meter_detail_screen.dart:105` | `meterServiceProvider:105, 626, 643, 665, 692`<br>`permissionStateProvider:710` |
| `lib/screens/meters/meters_screen.dart:186` | `meterServiceProvider:186, 209`<br>`permissionStateProvider:316` |
| `lib/screens/month_readiness_screen.dart:93` | `dioProvider:93`<br>`permissionStateProvider:111, 434`<br>`locationServiceProvider:124`<br>`isOfflineProvider:435`<br>`tenantSessionProvider:436` |
| `lib/screens/off_balance_screen.dart:130` | `dioProvider:130, 197, 252, 302`<br>`locationServiceProvider:358, 391, 456, 484`<br>`isOfflineProvider:381`<br>`boilerHouseServiceProvider:392`<br>`permissionStateProvider:606`<br>`currentOrganizationFunctionProvider:608` |
| `lib/screens/offline_billing_dialog.dart:28` | `offlineCacheStoreProvider:28`<br>`outboxActorScopeProvider:29, 117`<br>`offlineOutboxRepositoryProvider:30`<br>`canEditOfflineProvider:33`<br>`permissionStateProvider:35` |
| `lib/screens/operation_jobs_screen.dart:80` | `dioProvider:80`<br>`currentOrganizationProvider:285` |
| `lib/screens/org_requisites_screen.dart:59` | `dioProvider:59, 123, 154, 1016, 1154`<br>`permissionStateProvider:648`<br>`currentOrganizationFunctionProvider:649`<br>`realtimeEventBusProvider:1029` |
| `lib/screens/organization_form_screen.dart:103` | `realtimeEventBusProvider:103`<br>`organizationServiceProvider:320`<br>`currentOrganizationFunctionProvider:342`<br>`registryAccessSummaryProvider:633` |
| `lib/screens/organizations_screen.dart:34` | `organizationsProvider:34, 65, 157, 552`<br>`registryAccessSummaryProvider:35, 67` |
| `lib/screens/payment_documents_screen.dart:874` | `permissionStateProvider:874, 1227, 1265, 1657, 2909, 2922, 2989, 3896, 4424`<br>`serverReachabilityProvider:884, 886`<br>`outboxSyncActivityProvider:901`<br>`dioProvider:986, 1001, 1012, 1052, 1155, 1290, 1570, 2075, 4162, 4247, 4425`<br>`isOfflineProvider:1254, 1294, 4456`<br>`currentOrganizationFunctionProvider:2911, 2923, 2990`<br>`outboxSummaryProvider:3145`<br>`outboxActiveItemsProvider:3851`<br>`outboxActorScopeProvider:4438`<br>`offlineOutboxRepositoryProvider:4443`<br>`canEditOfflineProvider:4457` |
| `lib/screens/pd_extra_screen.dart:201` | `permissionStateProvider:201, 270, 995, 1061, 1125, 1157`<br>`gisDetailsServiceProvider:205, 1027, 1065, 1105, 1137`<br>`isOfflineProvider:229, 285, 1060, 1126, 1160`<br>`writeAccessProvider:287, 996, 1127, 1161`<br>`realtimeEventBusProvider:1114` |
| `lib/screens/permission_editor_screen.dart:68` | `currentUserIdProvider:68, 567`<br>`isOfflineProvider:123, 231, 273, 321, 334, 703, 725`<br>`dioProvider:130, 244, 272, 280, 324, 334, 467, 1149`<br>`currentOrganizationFunctionProvider:378, 576, 694, 792`<br>`permissionStateProvider:568` |
| `lib/screens/profile_screen.dart:42` | `deviceIdServiceProvider:42`<br>`userServiceProvider:156, 268`<br>`authProvider:205`<br>`avatarCacheServiceProvider:269`<br>`currentUserProvider:293, 413, 431`<br>`isOfflineProvider:417, 444`<br>`permissionStateProvider:583, 608`<br>`currentOrganizationFunctionProvider:620` |
| `lib/screens/pulse_review_queue_screen.dart:66` | `currentOrganizationProvider:66`<br>`tenantSessionProvider:69`<br>`isOfflineProvider:70, 168, 330, 379, 476`<br>`permissionStateProvider:73, 158, 335, 456`<br>`pulseReviewServiceProvider:117, 181, 280, 342, 395, 1147` |
| `lib/screens/qr_payments/decision_screen.dart:47` | `qrPaymentsProvider:47, 170`<br>`permissionStateProvider:50, 171, 397`<br>`isOfflineProvider:52, 172, 178`<br>`financeApiProvider:177` |
| `lib/screens/qr_payments/invoice_status.dart:52` | `qrPaymentsProvider:52, 59, 130`<br>`isOfflineProvider:54, 131, 140` |
| `lib/screens/qr_payments/qr_guidance.dart:37` | `permissionStateProvider:37`<br>`currentOrganizationFunctionProvider:38` |
| `lib/screens/qr_payments/review_screen.dart:37` | `qrPaymentsProvider:37, 46, 95, 106, 117, 292, 365`<br>`isOfflineProvider:47, 118, 130, 294, 366, 367`<br>`currentOrganizationFunctionProvider:121`<br>`permissionStateProvider:123`<br>`financeApiProvider:126` |
| `lib/screens/qr_payments/sber_connection_screen.dart:28` | `sberConnectionProvider:28, 98, 108`<br>`permissionStateProvider:52, 103`<br>`currentOrganizationFunctionProvider:53, 104, 698`<br>`currentOrganizationProvider:55`<br>`isOfflineProvider:56, 109`<br>`_sberNoticeProvider:59`<br>`sberCertificatePickerProvider:563` |
| `lib/screens/receipt_diagnostics_screen.dart:252` | `permissionStateProvider:252, 431`<br>`receiptReconcileServiceProvider:265, 1137, 1189` |
| `lib/screens/receipt_generation_screen.dart:206` | `printServiceProvider:206, 234, 548, 1241`<br>`dioProvider:240, 260, 296, 315, 347, 395, 474`<br>`locationServiceProvider:266` |
| `lib/screens/receipt_reconcile_screen.dart:108` | `realtimeEventBusProvider:108`<br>`permissionStateProvider:122, 195, 269, 543, 627`<br>`receiptReconcileServiceProvider:128, 207, 336, 410, 495, 518, 544` |
| `lib/screens/registry_access_screen.dart:100` | `registryAccessServiceProvider:100, 194, 221`<br>`registryAccessSummaryProvider:200`<br>`offlineIdentityProvider:214` |
| `lib/screens/reports/custom_report_screen.dart:187` | `dioProvider:187, 211, 1182, 1479, 1541, 1571` |
| `lib/screens/reports/payments_register_screen.dart:294` | `dioProvider:294, 565, 613`<br>`currentOrganizationFunctionProvider:872, 1068`<br>`permissionStateProvider:1069` |
| `lib/screens/reports/report_presets.dart:12` | `dioProvider:12, 62`<br>`_savedPresets:56, 185`<br>`permissionStateProvider:83` |
| `lib/screens/reports/report_scope.dart:87` | `currentOrganizationFunctionProvider:87`<br>`dioProvider:90, 101` |
| `lib/screens/reports/sales_registry_screen.dart:84` | `tenantSessionProvider:84`<br>`currentOrganizationProvider:85, 147, 336`<br>`offlineIdentityProvider:86`<br>`salesRegistryServiceProvider:87, 164, 254, 285`<br>`permissionStateProvider:88, 149, 168, 269, 289, 332`<br>`isOfflineProvider:95, 148, 337` |
| `lib/screens/reports_screen.dart:226` | `dioProvider:226, 1063, 3403, 4147, 4775, 4982`<br>`permissionStateProvider:684, 964`<br>`isOfflineProvider:1121, 5010` |
| `lib/screens/resident_dossier_screen.dart:87` | `realtimeEventBusProvider:87`<br>`residentDossierServiceProvider:256, 347, 417, 449, 490, 570, 596, 633, 690`<br>`permissionStateProvider:715` |
| `lib/screens/residents_management_screen.dart:79` | `dioProvider:79, 1110, 1169, 1198, 1224, 1379, 1466, 1505`<br>`permissionStateProvider:145`<br>`pendingResidentRegistrationsCountProvider:154, 1226, 1388, 1471` |
| `lib/screens/resource_rule_form.dart:469` | `dioProvider:469`<br>`permissionStateProvider:485`<br>`isOfflineProvider:487` |
| `lib/screens/resource_rules_screen.dart:55` | `dioProvider:55`<br>`permissionStateProvider:182`<br>`isOfflineProvider:184` |
| `lib/screens/server_list_screen.dart:46` | `serverManagerProvider:46, 171, 341`<br>`serverStateProvider:46` |
| `lib/screens/settings/house_export_screen.dart:48` | `tenantSessionProvider:48`<br>`currentOrganizationProvider:49, 96, 184`<br>`offlineIdentityProvider:50`<br>`incidentAiReplyServiceProvider:51, 108`<br>`permissionStateProvider:52, 89, 185`<br>`isOfflineProvider:95, 183` |
| `lib/screens/settings_screen.dart:173` | `dioProvider:173, 419, 449, 4139, 5611`<br>`printServiceProvider:212`<br>`dataSyncServiceProvider:423`<br>`authProvider:635`<br>`isOfflineProvider:644`<br>`canReadOfflineProvider:644`<br>`offlineCacheServiceProvider:645`<br>`fullDumpServiceProvider:671, 729`<br>`currentUserProvider:787, 2703, 2995, 3013, 3929, 5691, 5734`<br>`appUpdateVersionProvider:788`<br>`permissionStateProvider:789, 3662, 3925, 4078, 4244`<br>`syncQueueSummaryProvider:790, 2704`<br>`themeControllerProvider:797, 3265, 3315`<br>`pendingResidentRegistrationsCountProvider:808`<br>`pendingDossiersCountProvider:812`<br>`currentOrganizationFunctionProvider:820, 2877, 4077, 4389, 5596, 5601, 5676, 5689, 5733`<br>`mapShowPipesProvider:1871, 1872`<br>`mapUnreadShakeEnabledProvider:1890, 1892`<br>`myWorkLocationProvider:2025`<br>`installerDownloadsProvider:2219, 2248`<br>`windowsStoreIdProvider:2220`<br>`mapTileSourceProvider:3406, 3470`<br>`usersWithPresenceProvider:3595, 3652, 3686, 3718, 3956, 4155, 4210`<br>`workLocationViewerProvider:3732, 4216, 4231`<br>`mapShowUsersOnMapProvider:3744, 3746`<br>`workLocationManagerProvider:4217`<br>`workLocationRequestsProvider:4222, 4233`<br>`userServiceProvider:4980, 5193`<br>`usersProvider:5001`<br>`boilerHouseServiceProvider:5080`<br>`organizationServiceProvider:5594, 5677`<br>`currentOrganizationProvider:5595, 5598, 5616, 5630, 5675, 5685, 5687`<br>`mapFilterProvider:5692`<br>`mapDataProvider:5693` |
| `lib/screens/subsidies_screen.dart:109` | `dioProvider:109, 118, 182, 636, 1026, 1342, 1456` |
| `lib/screens/sync_queue_screen.dart:21` | `syncRepositoryProvider:21, 58, 62, 202, 953`<br>`pendingCountsProvider:27`<br>`outboxActiveItemsProvider:28, 90, 140`<br>`isOfflineProvider:62, 145, 155, 622`<br>`incidentServiceProvider:64`<br>`outboxActorScopeProvider:89, 150, 156, 200`<br>`offlineOutboxRepositoryProvider:91, 204, 401`<br>`_unsyncedChangesProvider:139`<br>`syncQueueSummaryProvider:141`<br>`syncActivityProvider:146`<br>`outboxSyncActivityProvider:147`<br>`syncWorkerProvider:152, 186, 946`<br>`outboxSyncServiceProvider:153`<br>`canReadOfflineProvider:245`<br>`offlineCacheFreshnessProvider:621`<br>`offlineCacheServiceProvider:623`<br>`offlineTileWarmerProvider:624` |
| `lib/screens/tariffs_screen.dart:140` | `dioProvider:140, 698, 1238, 1371, 1409` |
| `lib/screens/vpn_help_screen.dart:23` | `serverStateProvider:23` |
| `lib/screens/whatsapp_broadcast_screen.dart:247` | `permissionStateProvider:247, 346, 410, 460, 573, 655, 1385, 1389, 2564, 3938, 8581`<br>`realtimeTransportProvider:253, 999`<br>`isOfflineProvider:254, 342, 439, 577, 658, 859, 1390, 1396, 3941, 4539, 5644, 6084, 8894, 9001, 9035`<br>`pulseReviewServiceProvider:352`<br>`whatsappBroadcastServiceProvider:482, 505, 535, 627, 697, 739, 787, 809, 902, 974, 1371, 1403, 1422, 1444, 2242, 2486, 2497, 2515, 2526, 5475, 5492, 5546, 8083, 8802, 8904, 9046, 9489, 11431, 11798, 11813, 11830, 12437, 12467, 12511`<br>`dioProvider:791`<br>`whatsappDraftsProvider:846, 850, 858, 2599, 4539, 8977, 9080, 9426` |
| `lib/screens/whatsapp_dialog_chat_sheet.dart:107` | `realtimeTransportProvider:107`<br>`isOfflineProvider:108, 292, 528`<br>`whatsappBroadcastServiceProvider:184, 223, 313, 349, 383, 418, 461`<br>`whatsappDraftsProvider:245, 251, 273, 293, 316, 529` |
| `lib/screens/whatsapp_draft_editor.dart:38` | `whatsappDraftsProvider:38, 217`<br>`isOfflineProvider:220` |
| `lib/screens/work_location_settings.dart:52` | `offlineIdentityProvider:52, 99, 108, 572, 580, 664`<br>`isOfflineProvider:53, 672`<br>`workLocationServiceProvider:60, 105, 589, 642`<br>`myWorkLocationProvider:79, 106, 118`<br>`workLocationManagerProvider:571, 660`<br>`workLocationRequestsProvider:649` |

## services

| Файл и первая ссылка | Провайдеры и строки |
|---|---|
| `lib/services/account_dossier_360_service.dart:82` | `dioProvider:82` |
| `lib/services/accounts_bulk_service.dart:22` | `offlineBulkAccountsProvider:22`<br>`dioProvider:22` |
| `lib/services/action_log_service.dart:7` | `dioProvider:7` |
| `lib/services/activity_service.dart:8` | `dioProvider:8` |
| `lib/services/address_matcher_service.dart:16` | `dioProvider:16` |
| `lib/services/announcement_service.dart:110` | `dioProvider:110` |
| `lib/services/auth_service.dart:13` | `dioProvider:13`<br>`secureStorageServiceProvider:14`<br>`deviceIdServiceProvider:15` |
| `lib/services/backup_service.dart:7` | `dioProvider:7` |
| `lib/services/base_api_service.dart:29` | `serverManagerProvider:29`<br>`serverStateProvider:30`<br>`secureStorageServiceProvider:46, 231`<br>`realtimeEventBusProvider:47`<br>`deviceIdServiceProvider:48`<br>`serverReachabilityProvider:51, 61`<br>`tokenRefreshCoordinatorProvider:52`<br>`offlineCacheStoreProvider:55`<br>`isOfflineProvider:56`<br>`offlineIdentityProvider:63`<br>`permissionStateProvider:67`<br>`realtimeTransportProvider:173`<br>`offlineAuthVaultProvider:232` |
| `lib/services/boiler_house_service.dart:18` | `dioProvider:18`<br>`syncRepositoryProvider:19`<br>`deviceIdServiceProvider:20` |
| `lib/services/cashier_service.dart:12` | `dioProvider:12` |
| `lib/services/chat_hidden_users_service.dart:32` | `offlineIdentityProvider:32` |
| `lib/services/chat_read_service.dart:41` | `dioProvider:41`<br>`isOfflineProvider:42, 51`<br>`unreadCountsProvider:44`<br>`offlineCacheStoreProvider:49`<br>`syncRepositoryProvider:50`<br>`offlineIdentityProvider:82`<br>`realtimeServiceProvider:85`<br>`realtimeEventBusProvider:86`<br>`chatReadServiceProvider:156, 222` |
| `lib/services/comment_service.dart:10` | `dioProvider:10` |
| `lib/services/data_import_service.dart:9` | `dioProvider:9` |
| `lib/services/data_sync_service.dart:42` | `syncRepositoryProvider:42`<br>`realtimeServiceProvider:43`<br>`deviceIdServiceProvider:44`<br>`currentOrganizationProvider:52`<br>`currentUserProvider:156, 696`<br>`heatingNetworkServiceProvider:340, 1304`<br>`offlineCacheStoreProvider:346, 733, 748, 807, 862, 1095`<br>`dioProvider:379, 1194, 1546`<br>`currentUserIdProvider:669, 1782`<br>`avatarCacheServiceProvider:673, 683`<br>`offlineAuthVaultProvider:687`<br>`realtimeEventBusProvider:719, 1001`<br>`permissionStateProvider:990, 992, 1169, 1171`<br>`boilerHouseServiceProvider:1235, 1506`<br>`locationServiceProvider:1237, 1504`<br>`incidentServiceProvider:1239, 1502`<br>`commentServiceProvider:1266`<br>`equipmentServiceProvider:1336`<br>`telemetryServiceProvider:1387`<br>`offlineCacheServiceProvider:1437`<br>`unreadCountsProvider:1765, 1766, 1785`<br>`offlineIdentityProvider:1782` |
| `lib/services/device_id_service.dart:10` | `secureStorageServiceProvider:10` |
| `lib/services/equipment_service.dart:24` | `dioProvider:24`<br>`syncRepositoryProvider:25`<br>`deviceIdServiceProvider:26`<br>`offlineIdentityProvider:62`<br>`currentOrganizationProvider:63`<br>`realtimeEventBusProvider:64`<br>`equipmentServiceProvider:77` |
| `lib/services/full_dump_service.dart:21` | `dioProvider:21`<br>`databaseProvider:22` |
| `lib/services/gis_details_service.dart:20` | `dioProvider:20`<br>`offlineIdentityProvider:26`<br>`gisDetailsServiceProvider:27` |
| `lib/services/gis_executor_service.dart:72` | `dioProvider:72`<br>`offlineIdentityProvider:80`<br>`currentOrganizationProvider:81`<br>`realtimeEventBusProvider:82`<br>`gisExecutorServiceProvider:87` |
| `lib/services/gis_pd_components.dart:145` | `tenantSessionProvider:145`<br>`currentOrganizationProvider:146`<br>`offlineIdentityProvider:147`<br>`gisPdSessionProvider:159` |
| `lib/services/gis_service.dart:22` | `dioProvider:22` |
| `lib/services/heating_network_service.dart:20` | `dioProvider:20`<br>`syncRepositoryProvider:21`<br>`deviceIdServiceProvider:22` |
| `lib/services/import_center_service.dart:17` | `offlineIdentityProvider:17, 32, 38`<br>`dioProvider:22`<br>`gisServiceProvider:23`<br>`accountsBulkServiceProvider:24`<br>`importXlsServiceProvider:25`<br>`dataImportServiceProvider:26`<br>`importCenterServiceProvider:33, 39` |
| `lib/services/import_xls_service.dart:10` | `dioProvider:10` |
| `lib/services/incident_ai_reply_service.dart:24` | `dioProvider:24` |
| `lib/services/incident_report_service.dart:14` | `dioProvider:14` |
| `lib/services/incident_schedule_manager.dart:79` | `filteredIncidentsProvider:79`<br>`allIncidentsProvider:124, 169, 197, 240`<br>`syncRepositoryProvider:222` |
| `lib/services/incident_service.dart:18` | `dioProvider:18`<br>`syncRepositoryProvider:19`<br>`deviceIdServiceProvider:20` |
| `lib/services/incident_whatsapp.dart:51` | `incidentWhatsappProvider:51`<br>`permissionStateProvider:53, 120, 198`<br>`dioProvider:64, 139, 204`<br>`tenantSessionProvider:118, 196`<br>`currentOrganizationProvider:119, 197`<br>`isOfflineProvider:124, 195`<br>`realtimeEventBusProvider:129` |
| `lib/services/incident_whatsapp_delivery.dart:103` | `dioProvider:103`<br>`_lastDeliveries:104, 263`<br>`currentOrganizationProvider:212, 245`<br>`permissionStateProvider:214, 247`<br>`isOfflineProvider:215, 248`<br>`tenantSessionProvider:221, 254`<br>`incidentWhatsappProvider:223`<br>`_deliveryPage:265` |
| `lib/services/installer_downloads.dart:250` | `installerMetadataClientProvider:250` |
| `lib/services/ios_updates.dart:141` | `iosUpdateChannelProvider:141`<br>`installerMetadataClientProvider:144` |
| `lib/services/legal_case_service.dart:9` | `dioProvider:9` |
| `lib/services/location_service.dart:27` | `dioProvider:27`<br>`syncRepositoryProvider:28`<br>`backgroundProcessGateProvider:30`<br>`isOfflineProvider:31`<br>`currentOrganizationFunctionProvider:35`<br>`canReadOfflineProvider:41, 42`<br>`permissionStateProvider:45`<br>`offlineCacheServiceProvider:47`<br>`realtimeEventBusProvider:50` |
| `lib/services/management_company_service.dart:11` | `dioProvider:11`<br>`offlineCacheStoreProvider:12` |
| `lib/services/mobile_push_service.dart:23` | `offlineIdentityProvider:23`<br>`tokenRefreshCoordinatorProvider:24`<br>`dioProvider:39`<br>`deviceIdServiceProvider:40` |
| `lib/services/offline_auth_vault_service.dart:15` | `secureStorageServiceProvider:15` |
| `lib/services/offline_blob_store.dart:7` | `databaseProvider:7` |
| `lib/services/offline_cache_service.dart:84` | `backgroundProcessGateProvider:84`<br>`dioProvider:86`<br>`offlineCacheStoreProvider:87, 123`<br>`syncRepositoryProvider:88`<br>`permissionStateProvider:89, 90`<br>`currentUserProvider:93, 94`<br>`boilerHouseServiceProvider:97`<br>`locationServiceProvider:100`<br>`heatingNetworkServiceProvider:103`<br>`equipmentServiceProvider:106`<br>`incidentServiceProvider:109` |
| `lib/services/offline_cache_store.dart:20` | `databaseProvider:20`<br>`currentOrganizationProvider:21`<br>`currentOrganizationFunctionProvider:22` |
| `lib/services/offline_mutation_router.dart:425` | `offlineOutboxRepositoryProvider:425`<br>`offlineCacheStoreProvider:426`<br>`outboxActorScopeProvider:427`<br>`isOfflineProvider:428`<br>`canEditOfflineProvider:429`<br>`permissionStateProvider:430, 432` |
| `lib/services/offline_tile_warmer.dart:18` | `backgroundProcessGateProvider:18`<br>`databaseProvider:20`<br>`resolvedMapTileSourceProvider:21`<br>`isOfflineProvider:22` |
| `lib/services/organization_service.dart:9` | `dioProvider:9` |
| `lib/services/outbox_sync_service.dart:41` | `offlineOutboxRepositoryProvider:41`<br>`dioProvider:42`<br>`outboxActorScopeProvider:43`<br>`isOfflineProvider:44`<br>`serverReachabilityProvider:45`<br>`syncRepositoryProvider:46`<br>`canEditOfflineProvider:47, 51`<br>`permissionStateProvider:49`<br>`outboxSyncServiceProvider:62` |
| `lib/services/permission_service.dart:19` | `dioProvider:19`<br>`permissionServiceProvider:125, 161, 178, 207, 233`<br>`offlineAuthVaultProvider:183, 224` |
| `lib/services/pulse_review_service.dart:11` | `dioProvider:11`<br>`currentOrganizationProvider:12` |
| `lib/services/qr_payments_service.dart:20` | `currentOrganizationProvider:20`<br>`tenantSessionProvider:21`<br>`currentOrganizationFunctionProvider:22`<br>`permissionStateProvider:24`<br>`dioProvider:37` |
| `lib/services/realtime_service.dart:24` | `secureStorageServiceProvider:24`<br>`deviceIdServiceProvider:25`<br>`tokenRefreshCoordinatorProvider:26`<br>`backgroundProcessGateProvider:27`<br>`realtimeTransportProvider:31`<br>`serverReachabilityProvider:34` |
| `lib/services/receipt_reconcile_service.dart:9` | `dioProvider:9` |
| `lib/services/registry_access_service.dart:27` | `offlineIdentityProvider:27, 33`<br>`dioProvider:28`<br>`registryAccessServiceProvider:35` |
| `lib/services/resident_dossier_service.dart:127` | `dioProvider:127`<br>`currentOrganizationProvider:132`<br>`realtimeEventBusProvider:133`<br>`residentDossierServiceProvider:143` |
| `lib/services/sales_registry_service.dart:14` | `dioProvider:14` |
| `lib/services/sber_connection_service.dart:98` | `currentOrganizationProvider:98, 125`<br>`currentOrganizationFunctionProvider:99, 126`<br>`tenantSessionProvider:100`<br>`permissionStateProvider:102, 129`<br>`dioProvider:106, 127`<br>`tokenRefreshCoordinatorProvider:107`<br>`sberHttpFactoryProvider:109`<br>`secureStorageServiceProvider:115`<br>`deviceIdServiceProvider:116`<br>`isOfflineProvider:134` |
| `lib/services/server_manager.dart:355` | `serverManagerProvider:355` |
| `lib/services/server_reachability_service.dart:83` | `serverReachabilityProvider:83`<br>`realtimeServiceProvider:182` |
| `lib/services/sync_service.dart:13` | `dioProvider:13`<br>`syncRepositoryProvider:14`<br>`dataSyncServiceProvider:15`<br>`deviceIdServiceProvider:16`<br>`realtimeServiceProvider:17` |
| `lib/services/sync_worker.dart:35` | `syncRepositoryProvider:35`<br>`incidentServiceProvider:36`<br>`boilerHouseServiceProvider:37`<br>`locationServiceProvider:38`<br>`managementCompanyServiceProvider:39`<br>`commentServiceProvider:40`<br>`heatingNetworkServiceProvider:41`<br>`equipmentServiceProvider:42`<br>`offlineCacheStoreProvider:43`<br>`dioProvider:44`<br>`isOfflineProvider:45`<br>`serverReachabilityProvider:46` |
| `lib/services/telemetry_service.dart:21` | `dioProvider:21`<br>`databaseProvider:22`<br>`deviceIdServiceProvider:23` |
| `lib/services/user_service.dart:20` | `dioProvider:20`<br>`usersWithPresenceProvider:254`<br>`usersProvider:265`<br>`authServiceProvider:287`<br>`offlineIdentityProvider:288, 292`<br>`tokenRefreshCoordinatorProvider:289`<br>`serverReachabilityProvider:299, 300`<br>`currentOrganizationFunctionProvider:314, 336`<br>`offlineAuthVaultProvider:319`<br>`offlineCacheStoreProvider:325`<br>`currentUserProvider:347` |
| `lib/services/whatsapp_broadcast_service.dart:898` | `dioProvider:898` |
| `lib/services/whatsapp_drafts.dart:11` | `offlineIdentityProvider:11`<br>`permissionStateProvider:12`<br>`offlineCacheStoreProvider:19` |
| `lib/services/windows_notification_service.dart:32` | `wnsPushServiceProvider:32`<br>`backgroundProcessGateProvider:34` |
| `lib/services/wns_push_service.dart:14` | `dioProvider:14`<br>`deviceIdServiceProvider:15` |
| `lib/services/work_location_service.dart:104` | `dioProvider:104`<br>`deviceIdServiceProvider:105`<br>`offlineIdentityProvider:106` |
| `lib/services/write_receipt.dart:32` | `offlineOutboxRepositoryProvider:32`<br>`outboxActorScopeProvider:33`<br>`isOfflineProvider:34`<br>`canEditOfflineProvider:35` |

## utils

| Файл и первая ссылка | Провайдеры и строки |
|---|---|
| `lib/utils/chat_resilience.dart:84` | `offlineIdentityProvider:84`<br>`currentOrganizationProvider:85`<br>`tenantSessionProvider:87` |
| `lib/utils/realtime_screen_mixin.dart:22` | `realtimeEventBusProvider:22, 45` |

## widgets

| Файл и первая ссылка | Провайдеры и строки |
|---|---|
| `lib/widgets/account_phone_dialog.dart:116` | `whatsappBroadcastServiceProvider:116, 669, 716, 753` |
| `lib/widgets/ai_report_sheet.dart:18` | `dioProvider:18, 635`<br>`aiAllOrganizationsProvider:172`<br>`aiGlobalCatalogProvider:175, 208`<br>`tenantSessionProvider:206`<br>`currentOrganizationProvider:210`<br>`currentOrganizationFunctionProvider:211`<br>`offlineIdentityProvider:212`<br>`incidentAiReplyServiceProvider:213, 397, 653`<br>`permissionStateProvider:214, 254, 454, 612, 623, 778, 1004`<br>`isOfflineProvider:391`<br>`aiCatalogProvider:545, 667` |
| `lib/widgets/boiler_house/boiler_house_detail_sheet.dart:157` | `equipmentServiceProvider:157`<br>`mapDataProvider:244`<br>`permissionStateProvider:245`<br>`boilerPhotosProvider:257`<br>`boilerHouseEquipmentSummaryProvider:268, 869, 878, 889`<br>`telemetryOverviewProvider:272`<br>`registryMapProvider:310`<br>`syncRepositoryProvider:819` |
| `lib/widgets/boiler_house/digital_twin/boiler_live_telemetry_banner.dart:62` | `telemetryOverviewProvider:62` |
| `lib/widgets/boiler_house/digital_twin/ios_telemetry_trend_sheet.dart:160` | `telemetryServiceProvider:160`<br>`boilerDigitalTwinProvider:357, 362` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:170` | `boilerDigitalTwinProvider:170, 316, 342, 375, 2001`<br>`telemetryServiceProvider:300, 395, 1285, 1491, 1939, 1954, 1984, 2000` |
| `lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:107` | `telemetryServiceProvider:107, 135, 157, 1323, 1342, 1368, 1395`<br>`telemetryAlertsProvider:194, 1424`<br>`incidentVerificationsSummaryProvider:1311` |
| `lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:141` | `telemetryServiceProvider:141, 172, 252, 286` |
| `lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart:179` | `telemetryServiceProvider:179, 301, 334, 371`<br>`telemetryAlertsProvider:408` |
| `lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:112` | `telemetryServiceProvider:112, 143, 193` |
| `lib/widgets/boiler_house/digital_twin/twin_object_detail_dialog.dart:106` | `equipmentServiceProvider:106`<br>`boilerDigitalTwinProvider:214` |
| `lib/widgets/boiler_house_form_dialog.dart:89` | `realtimeEventBusProvider:89`<br>`boilerHouseServiceProvider:205, 240, 309, 342, 476, 492`<br>`isOfflineProvider:220, 419`<br>`syncRepositoryProvider:361, 517`<br>`writeAccessProvider:420`<br>`canEditOfflineProvider:499`<br>`usersProvider:855`<br>`boilerPhotosProvider:942` |
| `lib/widgets/cashier_financial_guard.dart:66` | `outboxActorScopeProvider:66, 126`<br>`offlineOutboxRepositoryProvider:67, 127`<br>`outboxSyncServiceProvider:115` |
| `lib/widgets/charge_breakdown.dart:158` | `dioProvider:158` |
| `lib/widgets/connectivity_banner.dart:101` | `outboxSyncActivityProvider:101, 131`<br>`syncActivityProvider:109, 133`<br>`effectiveConnectionStatusProvider:117, 127`<br>`outboxSummaryProvider:128`<br>`pendingCountsProvider:129`<br>`canEditOfflineProvider:161`<br>`serverReachabilityProvider:331` |
| `lib/widgets/create_user_sheet.dart:836` | `userServiceProvider:836, 1255`<br>`usersWithPresenceProvider:851, 1271`<br>`realtimeEventBusProvider:1115` |
| `lib/widgets/debt_backfill_dialog.dart:191` | `isOfflineProvider:191, 334, 335`<br>`offlineCacheStoreProvider:203`<br>`dioProvider:217, 247` |
| `lib/widgets/equipment/component_replace_dialog.dart:210` | `equipmentServiceProvider:210, 245` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:155` | `equipmentServiceProvider:155, 268, 360, 371, 1376, 1923, 2239, 2639, 2915`<br>`boilerHouseEquipmentSummaryProvider:186`<br>`permissionStateProvider:455` |
| `lib/widgets/equipment/incident_equipment_defect_picker.dart:159` | `equipmentServiceProvider:159`<br>`boilerHouseEquipmentSummaryProvider:409` |
| `lib/widgets/equipment/incident_equipment_defects_card.dart:64` | `equipmentServiceProvider:64, 173`<br>`boilerHouseEquipmentSummaryProvider:81, 181, 225` |
| `lib/widgets/gis_appeal_sync.dart:26` | `_pendingBriefsProvider:26`<br>`tenantSessionProvider:33`<br>`offlineIdentityProvider:34, 78, 90`<br>`currentOrganizationProvider:35, 79, 89`<br>`isOfflineProvider:36, 117`<br>`permissionStateProvider:38, 91`<br>`realtimeServiceProvider:47, 119`<br>`dataSyncServiceProvider:57, 121` |
| `lib/widgets/gis_appeals_actions.dart:456` | `gisServiceProvider:456` |
| `lib/widgets/gis_payment_docs_actions.dart:379` | `gisServiceProvider:379, 676`<br>`gisPdComponentsProvider:380, 441, 606` |
| `lib/widgets/gis_pd_components.dart:42` | `gisPdComponentsProvider:42, 60, 95, 280`<br>`gisPdSessionProvider:94, 107, 192`<br>`gisPdPickerProvider:117`<br>`gisServiceProvider:120` |
| `lib/widgets/gis_preflight_card.dart:53` | `offlineIdentityProvider:53`<br>`currentOrganizationProvider:54`<br>`tenantSessionProvider:55`<br>`realtimeEventBusProvider:59`<br>`gisServiceProvider:78`<br>`gisPdComponentsProvider:80` |
| `lib/widgets/heating_network/network_node_sheet.dart:106` | `syncRepositoryProvider:106, 314, 472`<br>`realtimeEventBusProvider:110`<br>`heatingNetworkServiceProvider:265, 305, 343, 465`<br>`isOfflineProvider:302, 462` |
| `lib/widgets/heating_network/pipe_segment_sheet.dart:157` | `syncRepositoryProvider:157, 389, 613, 639, 716`<br>`realtimeEventBusProvider:161`<br>`isOfflineProvider:368, 414, 593, 704`<br>`heatingNetworkServiceProvider:370, 423, 456, 600, 636, 661, 681, 707` |
| `lib/widgets/house_detail/house_detail_sheet.dart:112` | `realtimeEventBusProvider:112`<br>`locationServiceProvider:272, 365`<br>`mapDataProvider:363, 456`<br>`registryMapProvider:369, 475`<br>`currentOrganizationFunctionProvider:481`<br>`usersMapProvider:515`<br>`permissionStateProvider:522`<br>`isOfflineProvider:531` |
| `lib/widgets/house_detail/house_incidents_card.dart:116` | `usersMapProvider:116`<br>`currentOrganizationFunctionProvider:589` |
| `lib/widgets/house_detail/house_incidents_pdf_sheet.dart:167` | `permissionStateProvider:167`<br>`registryMapProvider:174` |
| `lib/widgets/house_detail/house_media_docs.dart:124` | `locationServiceProvider:124, 172`<br>`syncRepositoryProvider:203`<br>`housePhotosProvider:238`<br>`permissionStateProvider:243`<br>`realtimeEventBusProvider:625`<br>`dioProvider:649, 703, 767, 856` |
| `lib/widgets/house_footprint_dialog.dart:43` | `boilerHouseServiceProvider:43, 95`<br>`isOfflineProvider:99` |
| `lib/widgets/house_form_dialog.dart:273` | `realtimeEventBusProvider:273`<br>`gisDetailsServiceProvider:278, 3451`<br>`dioProvider:749, 909, 941, 1009`<br>`locationServiceProvider:1085, 1233, 1238, 1244, 1308, 1366`<br>`currentOrganizationFunctionProvider:1097, 1516, 1769`<br>`permissionStateProvider:1124, 1772`<br>`writeAccessProvider:1144`<br>`isOfflineProvider:1161, 1305`<br>`registryMapProvider:1180, 1910`<br>`canEditOfflineProvider:1306`<br>`syncRepositoryProvider:1452`<br>`usersProvider:3679` |
| `lib/widgets/house_incident_form_dialog.dart:49` | `incidentFormControllerProvider:49, 68, 69, 1320, 1499, 2114`<br>`currentOrganizationFunctionProvider:50, 120, 147, 1037, 2047`<br>`usersProvider:70, 1298`<br>`permissionStateProvider:146`<br>`mapDataProvider:155, 1817, 2046`<br>`usersWithPresenceProvider:915` |
| `lib/widgets/house_kind_filter.dart:109` | `houseKindCountsProvider:109` |
| `lib/widgets/house_selection_dialog.dart:537` | `locationServiceProvider:537`<br>`currentOrganizationFunctionProvider:590`<br>`offlineCacheStoreProvider:591` |
| `lib/widgets/house_work_plans_screen.dart:187` | `dioProvider:187, 294, 333` |
| `lib/widgets/house_work_reports_screen.dart:231` | `dioProvider:231, 359, 399` |
| `lib/widgets/house_works_screen.dart:181` | `dioProvider:181, 297, 333` |
| `lib/widgets/incident_ai_controls.dart:164` | `permissionStateProvider:164, 171, 216`<br>`currentOrganizationProvider:168`<br>`offlineIdentityProvider:169`<br>`incidentAiReplyServiceProvider:170, 231`<br>`isOfflineProvider:220` |
| `lib/widgets/incident_ai_dictation.dart:82` | `incidentDictationProvider:82` |
| `lib/widgets/incident_ai_reply.dart:112` | `isOfflineProvider:112`<br>`offlineIdentityProvider:127, 140, 381`<br>`currentOrganizationProvider:128, 141`<br>`incidentAiReplyServiceProvider:129, 142, 356`<br>`permissionStateProvider:143, 252` |
| `lib/widgets/incident_card_settings_sheet.dart:19` | `incidentCardSettingsProvider:19, 20`<br>`currentOrganizationFunctionProvider:21` |
| `lib/widgets/incident_detail/appeal_brief_button.dart:70` | `isOfflineProvider:70, 120, 229`<br>`permissionStateProvider:71, 86, 222, 225`<br>`offlineIdentityProvider:75, 83, 221`<br>`currentOrganizationProvider:76, 84, 219`<br>`syncRepositoryProvider:128, 138`<br>`incidentAiReplyServiceProvider:130`<br>`tenantSessionProvider:220` |
| `lib/widgets/incident_detail/boiler_house_info_card.dart:100` | `boilerHouseEquipmentSummaryProvider:100` |
| `lib/widgets/incident_detail/chat_attachment.dart:87` | `commentServiceProvider:87`<br>`offlineBlobStoreProvider:93` |
| `lib/widgets/incident_detail/chat_attachment_picker.dart:447` | `pulseRecorderFactory:447` |
| `lib/widgets/incident_detail/gis_appeal_card.dart:86` | `realtimeEventBusProvider:86`<br>`permissionStateProvider:318, 474, 1164`<br>`isOfflineProvider:328, 472, 1160`<br>`incidentServiceProvider:338, 378, 534`<br>`canEditOfflineProvider:455`<br>`syncRepositoryProvider:521`<br>`gisExecutorsProvider:1625, 1704` |
| `lib/widgets/incident_detail/gis_pretrial_panel.dart:32` | `offlineIdentityProvider:32`<br>`realtimeEventBusProvider:35`<br>`incidentServiceProvider:53, 311, 774`<br>`isOfflineProvider:144`<br>`_previewProvider:147, 152`<br>`permissionStateProvider:689` |
| `lib/widgets/incident_detail/incident_activity_card.dart:30` | `incidentActivityFeedProvider:30`<br>`usersMapProvider:32` |
| `lib/widgets/incident_detail/incident_attachments_card.dart:79` | `realtimeEventBusProvider:79`<br>`dioProvider:132, 173, 247, 291`<br>`permissionStateProvider:284, 440`<br>`incidentServiceProvider:287` |
| `lib/widgets/incident_detail/incident_chat_card.dart:84` | `incidentChatProvider:84, 238, 291, 995, 1009, 1744, 1775, 1823`<br>`currentUserIdProvider:85`<br>`permissionStateProvider:86`<br>`isOfflineProvider:234`<br>`chatFreshnessProvider:236`<br>`chatHiddenUsersProvider:640, 1506, 1517`<br>`commentServiceProvider:1532`<br>`usersMapProvider:1838` |
| `lib/widgets/incident_detail/incident_header_card.dart:72` | `usersMapProvider:72` |
| `lib/widgets/incident_detail/incident_photos_card.dart:133` | `incidentServiceProvider:133, 236`<br>`syncRepositoryProvider:134, 219, 242, 270`<br>`isOfflineProvider:135, 239`<br>`canEditOfflineProvider:136, 240`<br>`permissionStateProvider:137, 228, 305`<br>`writeAccessProvider:185` |
| `lib/widgets/incident_detail/incident_whatsapp.dart:42` | `currentOrganizationProvider:42`<br>`permissionStateProvider:43, 189`<br>`isOfflineProvider:47, 239`<br>`tenantSessionProvider:53`<br>`incidentWhatsappProvider:55, 88, 148, 186`<br>`whatsappBroadcastServiceProvider:903, 910, 962`<br>`incidentWhatsappResidentsProvider:1004`<br>`_groups:1072, 1083`<br>`_dialogs:1098, 1099` |
| `lib/widgets/incident_filter_sheet.dart:17` | `incidentFilterProvider:17, 18, 357, 519`<br>`currentOrganizationFunctionProvider:19`<br>`allIncidentsProvider:358` |
| `lib/widgets/incident_print_sheet.dart:43` | `permissionStateProvider:43, 107, 114, 148, 164, 213`<br>`currentOrganizationFunctionProvider:110, 119`<br>`isOfflineProvider:130, 240`<br>`syncRepositoryProvider:136`<br>`commentServiceProvider:139`<br>`usersMapProvider:150`<br>`printServiceProvider:178`<br>`incidentPdfSaveProvider:190` |
| `lib/widgets/ios_update_panel.dart:23` | `iosOpenUpdateProvider:23`<br>`iosReleaseProvider:41, 77, 156`<br>`iosUpdateChannelProvider:74` |
| `lib/widgets/legal_case_sheet.dart:188` | `realtimeEventBusProvider:188`<br>`legalCaseServiceProvider:422, 529, 697, 756, 797, 843, 912`<br>`permissionStateProvider:946` |
| `lib/widgets/live_billing_form.dart:65` | `dioProvider:65`<br>`realtimeEventBusProvider:70` |
| `lib/widgets/live_conflict_guard.dart:128` | `dioProvider:128` |
| `lib/widgets/logout_confirm.dart:11` | `pendingCountsProvider:11`<br>`outboxSummaryProvider:12` |
| `lib/widgets/management_company_selection_dialog.dart:54` | `dioProvider:54` |
| `lib/widgets/map_house_rows.dart:14` | `registryMapProvider:14`<br>`permissionStateProvider:186`<br>`isOfflineProvider:192` |
| `lib/widgets/merged_map_house.dart:19` | `mapDataProvider:19`<br>`locationServiceProvider:25`<br>`mergedPrimaryProvider:41` |
| `lib/widgets/meters/meter_form_sheet.dart:494` | `meterServiceProvider:494, 581, 602, 953` |
| `lib/widgets/meters/meter_gis_exchange_sheet.dart:226` | `meterServiceProvider:226, 253, 283, 373, 406, 430` |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart:131` | `meterServiceProvider:131, 555, 693, 1307` |
| `lib/widgets/meters/meter_reading_sheet.dart:144` | `meterServiceProvider:144, 159, 371` |
| `lib/widgets/meters/meter_settings_dialog.dart:113` | `meterServiceProvider:113, 187` |
| `lib/widgets/native_update_panel.dart:17` | `installerSupportedProvider:17, 87, 169`<br>`iosUpdateChannelProvider:78`<br>`installerDownloadsProvider:89, 160, 170`<br>`installActionProvider:209` |
| `lib/widgets/offline_guard.dart:58` | `isOfflineProvider:58, 68` |
| `lib/widgets/offline_photo_image.dart:18` | `offlineBlobStoreProvider:18`<br>`dioProvider:19, 80`<br>`_photoBytes:93` |
| `lib/widgets/paged_house_list.dart:112` | `locationServiceProvider:112, 160`<br>`canFetchHousesProvider:161` |
| `lib/widgets/paged_incident_houses.dart:127` | `dioProvider:127`<br>`incidentFormControllerProvider:138, 153` |
| `lib/widgets/pending_conflict_dialog.dart:18` | `syncRepositoryProvider:18`<br>`dioProvider:49`<br>`offlineOutboxRepositoryProvider:160, 227`<br>`outboxSyncServiceProvider:234` |
| `lib/widgets/pending_photo_image.dart:7` | `offlineBlobStoreProvider:7`<br>`_pendingPhoto:18` |
| `lib/widgets/permission_gate.dart:48` | `permissionStateProvider:48` |
| `lib/widgets/printer_selector_bar.dart:38` | `printServiceProvider:38, 57` |
| `lib/widgets/pulse_query/result_actions.dart:107` | `incidentAiReplyServiceProvider:107, 157`<br>`permissionStateProvider:169` |
| `lib/widgets/pulse_search/results.dart:434` | `permissionStateProvider:434`<br>`currentOrganizationFunctionProvider:537` |
| `lib/widgets/pulse_search/workspace.dart:60` | `dioProvider:60`<br>`permissionStateProvider:64` |
| `lib/widgets/pulse_table_export.dart:73` | `permissionStateProvider:73, 88` |
| `lib/widgets/pulse_voice_input.dart:81` | `dioProvider:81`<br>`pulseRecorderFactory:96` |
| `lib/widgets/receipt_reconcile_sheet.dart:478` | `realtimeEventBusProvider:478`<br>`receiptReconcileServiceProvider:560, 749, 828, 862, 922, 964`<br>`permissionStateProvider:1041` |
| `lib/widgets/resident_form_sheet.dart:170` | `realtimeEventBusProvider:170`<br>`dioProvider:205, 257, 309, 408` |
| `lib/widgets/resilient_ui.dart:107` | `outboxSummaryProvider:107` |
| `lib/widgets/sync_center_sheet.dart:17` | `syncRepositoryProvider:17, 55, 228`<br>`outboxActorScopeProvider:50`<br>`offlineOutboxRepositoryProvider:51, 100`<br>`syncWorkerProvider:57, 90`<br>`outboxSyncServiceProvider:59`<br>`outboxActiveItemsProvider:256`<br>`_syncCenterPendingChangesProvider:257`<br>`outboxSummaryProvider:258`<br>`pendingCountsProvider:259`<br>`isOfflineProvider:260`<br>`outboxSyncActivityProvider:261`<br>`syncActivityProvider:262` |
| `lib/widgets/sync_status_badge.dart:16` | `pendingCountsProvider:16` |
| `lib/widgets/user_profile_sheet.dart:18` | `usersWithPresenceProvider:18, 184` |
| `lib/widgets/web_update_panel.dart:40` | `openWebUpdateProvider:40`<br>`webVersionProvider:56, 85`<br>`appUpdateVersionProvider:57` |
| `lib/widgets/websocket_diagnostics_sheet.dart:261` | `realtimeServiceProvider:261, 542`<br>`realtimeEventBusProvider:275`<br>`syncRepositoryProvider:298`<br>`isOfflineProvider:312`<br>`dioProvider:313`<br>`realtimeTransportProvider:544`<br>`usersWithPresenceProvider:981` |
| `lib/widgets/whatsapp_audio.dart:37` | `currentOrganizationProvider:37, 251, 257`<br>`tenantSessionProvider:38, 250, 256`<br>`isOfflineProvider:140, 252, 258`<br>`_focus:144, 249`<br>`whatsappBroadcastServiceProvider:180`<br>`whatsappAudioPlayerFactory:199` |
| `lib/widgets/whatsapp_director_settings.dart:24` | `permissionStateProvider:24, 51, 69`<br>`tenantSessionProvider:25, 48`<br>`isOfflineProvider:28, 52, 70`<br>`whatsappBroadcastServiceProvider:40, 50, 68`<br>`currentOrganizationProvider:41, 49, 67` |
| `lib/widgets/whatsapp_groups_widgets.dart:642` | `permissionStateProvider:642`<br>`whatsappBroadcastServiceProvider:657, 1333, 1371` |
| `lib/widgets/whatsapp_subscription_link.dart:40` | `permissionStateProvider:40`<br>`isOfflineProvider:44`<br>`currentOrganizationProvider:47`<br>`_sharingOrg:75, 95, 116, 160` |
| `lib/widgets/windows_notification_banner.dart:13` | `windowsNotificationServiceProvider:13` |
| `lib/widgets/windows_notification_settings_panel.dart:62` | `windowsNotificationServiceProvider:62`<br>`realtimeServiceProvider:63` |
| `lib/widgets/work_location_result.dart:30` | `workLocationViewerProvider:30`<br>`usersWithPresenceProvider:32`<br>`workLocationRequestsProvider:43, 234, 248`<br>`resolvedMapTileSourceProvider:278` |
