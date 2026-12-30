# Этап 1. Регистрация и прямые обращения Riverpod

[Карта сервисов](01_services.md) · [Реализации](01_services_catalog.md) · [Клиенты](01_services_clients.md)

## Объявления

Верхний уровень библиотек, включая части с генерацией Riverpod. В таблице 248 имён. Из 247 объявлений провайдеров 114 находятся в сервисах и репозиториях. Ещё одно имя — `_subscriptions` в `lib/management_registry/registry_monitor.dart:9`. Оно указывает на экземпляр семейства `registryPageProvider` из `lib/management_registry/registry_service.dart:141` с аргументом `registryRequest('/subscriptions')`. Само семейство учтено один раз. Учитываются также фабрики и приватные провайдеры с именами без окончания Provider. Для сгенерированных имён дана строка объявления в `.g.dart`.

### `lib/database`

| Исходник | Имя и строка |
|---|---|
| `lib/database/database.dart` | `databaseProvider:1088` |
| `lib/database/offline_identity.dart` | `offlineIdentityProvider:17` |

### `lib/finance`

| Исходник | Имя и строка |
|---|---|
| `lib/finance/advances/api.dart` | `advanceApiProvider:100` |
| `lib/finance/advances/assist_links.dart` | `advanceMenuProvider:30` |
| `lib/finance/finance_api.dart` | `financeApiProvider:33` |
| `lib/finance/journal/accounts.dart` | `openingProofPickerProvider:1588` |
| `lib/finance/payroll/payment_recovery.dart` | `payrollStorageLockProvider:7` |
| `lib/finance/receipts/bank_proof.dart` | `bankProofPickerProvider:13` |
| `lib/finance/receipts/payment_sources.dart` | `cashierSessionProvider:15`, `cashierFinanceEnabledProvider:22`, `_sourceReviewProvider:82`, `cashierPausedProvider:86`, `canInspectReceiptProvider:90`, `selectedShiftProvider:113`, `canAllocatePaymentProvider:125`, `paymentSourcesProvider:175` |

### `lib/management_registry`

| Исходник | Имя и строка |
|---|---|
| `lib/management_registry/gis_report_screen.dart` | `registryGisReportProvider:111` |
| `lib/management_registry/map_navigation.dart` | `registryMapTargetProvider:14` |
| `lib/management_registry/map_registry.dart` | `_stream:347`, `registryMapProvider:450` |
| `lib/management_registry/registry_map_filter.dart` | `registryPointFilterProvider:51` |
| `lib/management_registry/registry_monitor.dart` | `_subscriptions:9` |
| `lib/management_registry/registry_service.dart` | `registryServiceProvider:78`, `registryAccessProvider:86`, `_registryUpdates:103`, `registryRevisionProvider:113`, `registryPageProvider:141` |

### `lib/providers`

| Исходник | Имя и строка |
|---|---|
| `lib/providers/action_log_providers.dart` | `actionLogListProvider:10`, `actionLogUsersProvider:33` |
| `lib/providers/activity_providers.g.dart` | `incidentActivityFeedProvider:13` |
| `lib/providers/ai_analytics_provider.dart` | `aiCatalogProvider:11`, `aiAllOrganizationsProvider:24`, `aiGlobalCatalogProvider:48` |
| `lib/providers/app_update_provider.dart` | `installerSupportedProvider:15`, `webVersionProvider:22`, `appUpdateVersionProvider:44` |
| `lib/providers/auth_providers.g.dart` | `authProvider:13` |
| `lib/providers/boiler_digital_twin_provider.dart` | `telemetryAlertsProvider:40`, `telemetryOverviewProvider:45`, `mapTelemetryRefreshProvider:51`, `incidentVerificationsSummaryProvider:213`, `boilerDigitalTwinProvider:309` |
| `lib/providers/chat_providers.dart` | `chatFreshnessProvider:30` |
| `lib/providers/chat_providers.g.dart` | `incidentChatProvider:13` |
| `lib/providers/connectivity_provider.dart` | `connectivityProvider:5`, `noNetworkInterfaceProvider:23`, `serverUnreachableProvider:31`, `isOfflineProvider:40`, `effectiveConnectionStatusProvider:46` |
| `lib/providers/house_directory_providers.dart` | `canFetchHousesProvider:12`, `houseKindCountsProvider:40` |
| `lib/providers/incident_card_settings.dart` | `incidentCardSettingsProvider:118` |
| `lib/providers/incident_form_controller.g.dart` | `incidentFormControllerProvider:13` |
| `lib/providers/incident_providers.dart` | `allIncidentsProvider:97`, `incidentViewModelsProvider:218`, `filteredIncidentsProvider:501` |
| `lib/providers/incident_providers.g.dart` | `incidentFilterProvider:13`, `singleIncidentProvider:65` |
| `lib/providers/management_company_providers.dart` | `managementCompaniesProvider:49`, `managementCompanyDetailProvider:55` |
| `lib/providers/map_providers.dart` | `mapAddressSearchProvider:515`, `mapHouseScoresProvider:518`, `localMapHouseKindCountsProvider:548`, `matchingHouseCountsProvider:563`, `housePhotosProvider:723`, `boilerPhotosProvider:729` |
| `lib/providers/map_providers.g.dart` | `mapDataProvider:13`, `mapSearchQueryProvider:64`, `mapFilterProvider:116`, `filteredMapDataProvider:168`, `mapSectionsProvider:209` |
| `lib/providers/map_tile_provider.dart` | `mapShowPipesProvider:228`, `mapShowUsersOnMapProvider:233`, `mapUnreadShakeEnabledProvider:238` |
| `lib/providers/map_tile_provider.g.dart` | `mapTileSourceProvider:13`, `resolvedMapTileSourceProvider:66` |
| `lib/providers/meter_providers.dart` | `meterServiceProvider:47`, `accountMetersProvider:51`, `meterStatsProvider:57`, `meterSettingsProvider:62`, `meterCatalogProvider:68` |
| `lib/providers/network_editor_controller.dart` | `networkEditorProvider:2116` |
| `lib/providers/offline_edit_permission.dart` | `canReadOfflineProvider:8`, `canEditOfflineProvider:18`, `writeAccessProvider:40` |
| `lib/providers/organization_providers.dart` | `organizationsProvider:10` |
| `lib/providers/pending_count_provider.dart` | `pendingCountsProvider:41`, `syncActivityProvider:49` |
| `lib/providers/resident_registration_providers.dart` | `pendingResidentRegistrationsCountProvider:10` |
| `lib/providers/theme_provider.g.dart` | `themeControllerProvider:13`, `themeModeProvider:67`, `isDarkModeProvider:114` |
| `lib/providers/user_presence_provider.dart` | `usersWithPresenceProvider:90` |
| `lib/providers/work_location_requests.dart` | `_currentStaffProvider:13`, `workLocationViewerProvider:27`, `workLocationManagerProvider:34`, `workLocationRequestsProvider:57` |

### `lib/repositories`

| Исходник | Имя и строка |
|---|---|
| `lib/repositories/offline_accounts.dart` | `offlineAccountsProvider:6` |
| `lib/repositories/offline_bulk_accounts.dart` | `offlineBulkAccountsProvider:13` |
| `lib/repositories/offline_outbox_repository.dart` | `outboxActorScopeProvider:81`, `offlineOutboxRepositoryProvider:87`, `outboxActiveItemsProvider:92`, `outboxSummaryProvider:102`, `outboxDocItemsProvider:112`, `outboxChatItemsProvider:124` |
| `lib/repositories/sync_repository.dart` | `syncRepositoryProvider:28` |

### `lib/screens`

| Исходник | Имя и строка |
|---|---|
| `lib/screens/address_book_screen.dart` | `_searchCount:31` |
| `lib/screens/backups_screen.dart` | `backupsProvider:19`, `fullDumpManifestPreviewProvider:36` |
| `lib/screens/gis_screen.dart` | `gisTemplatesProvider:54`, `gisBoilerHousesProvider:102`, `_gisOfflineSummary:196` |
| `lib/screens/import_center/offline_import_checks.dart` | `_checks:10` |
| `lib/screens/incident_reports_screen.dart` | `emergencySegmentsAnalyticsProvider:30`, `activeTemporaryRepairsProvider:47`, `summary1TepProvider:64`, `networkHeatLoadsProvider:78`, `shiftsProvider:92`, `reportStaffProvider:109` |
| `lib/screens/qr_payments/sber_connection_screen.dart` | `sberCertificatePickerProvider:14`, `_sberNoticeProvider:26` |
| `lib/screens/reports/report_presets.dart` | `_savedPresets:9` |
| `lib/screens/sync_queue_screen.dart` | `_unsyncedChangesProvider:20`, `syncQueueSummaryProvider:26` |
| `lib/screens/work_location_settings.dart` | `myWorkLocationProvider:49` |

### `lib/services`

| Исходник | Имя и строка |
|---|---|
| `lib/services/account_dossier_360_service.dart` | `accountDossier360ServiceProvider:80` |
| `lib/services/accounts_bulk_service.dart` | `accountsBulkServiceProvider:21` |
| `lib/services/action_log_service.dart` | `actionLogServiceProvider:6` |
| `lib/services/activity_service.dart` | `activityServiceProvider:7` |
| `lib/services/address_matcher_service.dart` | `addressMatcherServiceProvider:15` |
| `lib/services/announcement_service.dart` | `announcementServiceProvider:109` |
| `lib/services/auth_service.dart` | `authServiceProvider:12` |
| `lib/services/avatar_cache_service.dart` | `avatarCacheServiceProvider:8` |
| `lib/services/background_process_gate.dart` | `backgroundProcessGateProvider:21` |
| `lib/services/backup_service.dart` | `backupServiceProvider:6` |
| `lib/services/base_api_service.dart` | `dioProvider:27`, `tokenRefreshCoordinatorProvider:230` |
| `lib/services/boiler_house_service.dart` | `boilerHouseServiceProvider:17` |
| `lib/services/cashier_service.dart` | `cashierServiceProvider:11` |
| `lib/services/chat_hidden_users_service.dart` | `chatHiddenUsersProvider:114` |
| `lib/services/chat_read_service.dart` | `chatReadServiceProvider:40`, `unreadCountsProvider:56` |
| `lib/services/comment_service.dart` | `commentServiceProvider:9` |
| `lib/services/data_import_service.dart` | `dataImportServiceProvider:8` |
| `lib/services/data_sync_service.dart` | `dataSyncServiceProvider:40` |
| `lib/services/device_id_service.dart` | `deviceIdServiceProvider:9` |
| `lib/services/equipment_service.dart` | `equipmentServiceProvider:23`, `boilerHouseEquipmentSummaryProvider:60` |
| `lib/services/full_dump_service.dart` | `fullDumpServiceProvider:19` |
| `lib/services/gis_details_service.dart` | `gisDetailsServiceProvider:19`, `gisCatalogProvider:25` |
| `lib/services/gis_executor_service.dart` | `gisExecutorServiceProvider:71`, `gisExecutorsProvider:78` |
| `lib/services/gis_pd_components.dart` | `gisPdSessionProvider:144`, `gisPdComponentsProvider:151` |
| `lib/services/gis_service.dart` | `gisServiceProvider:21` |
| `lib/services/heating_network_service.dart` | `heatingNetworkServiceProvider:19` |
| `lib/services/import_center_service.dart` | `importPolicyStorageProvider:16`, `importCenterServiceProvider:20`, `importPolicySchemaProvider:30`, `importOverviewStatsProvider:36` |
| `lib/services/import_xls_service.dart` | `importXlsServiceProvider:9` |
| `lib/services/incident_ai_reply_service.dart` | `incidentAiReplyServiceProvider:23` |
| `lib/services/incident_dictation.dart` | `incidentDictationProvider:34` |
| `lib/services/incident_report_service.dart` | `incidentReportServiceProvider:13` |
| `lib/services/incident_schedule_manager.dart` | `gisDeadlinePassedProvider:18`, `incidentScheduleManagerProvider:235` |
| `lib/services/incident_service.dart` | `incidentServiceProvider:17` |
| `lib/services/incident_whatsapp.dart` | `incidentWhatsappResidentsProvider:46`, `incidentWhatsappProvider:104` |
| `lib/services/incident_whatsapp_delivery.dart` | `_lastDeliveries:94`, `_deliveryPage:99` |
| `lib/services/installer_downloads.dart` | `windowsStoreIdProvider:133`, `installerMetadataClientProvider:202`, `installerDownloadsProvider:243` |
| `lib/services/ios_updates.dart` | `iosUpdateChannelProvider:135`, `iosReleaseProvider:140`, `iosOpenUpdateProvider:147` |
| `lib/services/legal_case_service.dart` | `legalCaseServiceProvider:8` |
| `lib/services/location_service.dart` | `locationServiceProvider:26` |
| `lib/services/management_company_service.dart` | `managementCompanyServiceProvider:10` |
| `lib/services/mobile_push_service.dart` | `mobilePushServiceProvider:21` |
| `lib/services/offline_auth_vault_service.dart` | `offlineAuthVaultProvider:14` |
| `lib/services/offline_blob_store.dart` | `offlineBlobStoreProvider:6` |
| `lib/services/offline_cache_service.dart` | `offlineCacheServiceProvider:83`, `offlineCacheFreshnessProvider:122` |
| `lib/services/offline_cache_store.dart` | `offlineCacheStoreProvider:18` |
| `lib/services/offline_tile_warmer.dart` | `offlineTileWarmerProvider:17` |
| `lib/services/organization_service.dart` | `organizationServiceProvider:8` |
| `lib/services/outbox_sync_service.dart` | `outboxSyncServiceProvider:39`, `outboxSyncActivityProvider:61` |
| `lib/services/permission_service.dart` | `permissionServiceProvider:17`, `permissionStateProvider:25` |
| `lib/services/print_service.dart` | `printServiceProvider:282` |
| `lib/services/pulse_microphone.dart` | `pulseRecorderFactory:9` |
| `lib/services/pulse_review_service.dart` | `pulseReviewServiceProvider:10` |
| `lib/services/qr_payments_service.dart` | `qrPaymentsProvider:19` |
| `lib/services/realtime_event_bus.dart` | `realtimeEventBusProvider:396` |
| `lib/services/realtime_service.dart` | `realtimeServiceProvider:22` |
| `lib/services/realtime_transport.dart` | `realtimeTransportProvider:31` |
| `lib/services/receipt_reconcile_service.dart` | `receiptReconcileServiceProvider:8` |
| `lib/services/registry_access_service.dart` | `registryAccessServiceProvider:26`, `registryAccessSummaryProvider:31` |
| `lib/services/resident_dossier_service.dart` | `residentDossierServiceProvider:126`, `pendingDossiersCountProvider:131` |
| `lib/services/sales_registry_service.dart` | `salesRegistryServiceProvider:13` |
| `lib/services/saved_credentials_service.dart` | `savedCredentialsServiceProvider:89` |
| `lib/services/sber_connection_service.dart` | `sberHttpFactoryProvider:91`, `sberConnectionProvider:95` |
| `lib/services/secure_storage_service.dart` | `secureStorageServiceProvider:52` |
| `lib/services/server_manager.dart` | `serverManagerProvider:346`, `serverStateProvider:354` |
| `lib/services/server_reachability_service.dart` | `serverReachabilityProvider:76`, `connectionStatusProvider:82` |
| `lib/services/sync_service.dart` | `syncServiceProvider:12` |
| `lib/services/sync_worker.dart` | `syncWorkerProvider:33` |
| `lib/services/telemetry_service.dart` | `telemetryServiceProvider:20` |
| `lib/services/tenant_service.dart` | `currentOrganizationProvider:169`, `currentOrganizationFunctionProvider:185`, `tenantSessionProvider:191` |
| `lib/services/user_service.dart` | `userServiceProvider:19`, `usersProvider:253`, `usersMapProvider:264`, `currentUserProvider:286`, `currentUserIdProvider:346` |
| `lib/services/whatsapp_broadcast_service.dart` | `whatsappBroadcastServiceProvider:896` |
| `lib/services/whatsapp_drafts.dart` | `whatsappDraftsProvider:10` |
| `lib/services/windows_notification_service.dart` | `windowsNotificationServiceProvider:28` |
| `lib/services/wns_push_service.dart` | `wnsPushServiceProvider:13` |
| `lib/services/work_location_service.dart` | `workLocationServiceProvider:102` |

### `lib/widgets`

| Исходник | Имя и строка |
|---|---|
| `lib/widgets/gis_appeal_sync.dart` | `appealBriefRefreshProvider:21`, `_pendingBriefsProvider:31` |
| `lib/widgets/gis_pd_components.dart` | `gisPdPickerProvider:15` |
| `lib/widgets/gis_preflight_card.dart` | `gisPreflightProvider:51` |
| `lib/widgets/incident_detail/gis_pretrial_panel.dart` | `_previewProvider:30` |
| `lib/widgets/incident_detail/incident_whatsapp.dart` | `_dialogs:896`, `_groups:909` |
| `lib/widgets/incident_print_sheet.dart` | `incidentPdfSaveProvider:24` |
| `lib/widgets/map_house_rows.dart` | `mapHasGisPairsProvider:13` |
| `lib/widgets/merged_map_house.dart` | `mergedPrimaryProvider:16` |
| `lib/widgets/native_update_panel.dart` | `installActionProvider:19` |
| `lib/widgets/offline_photo_image.dart` | `_photoBytes:13` |
| `lib/widgets/pending_photo_image.dart` | `_pendingPhoto:6` |
| `lib/widgets/sync_center_sheet.dart` | `_syncCenterPendingChangesProvider:15` |
| `lib/widgets/web_update_panel.dart` | `openWebUpdateProvider:10` |
| `lib/widgets/whatsapp_audio.dart` | `_focus:46`, `whatsappAudioPlayerFactory:47` |
| `lib/widgets/whatsapp_subscription_link.dart` | `_sharingOrg:39` |

## Потребители

В 382 файлах зафиксированы 1 594 пары «файл — имя». Из них 1 592 относятся к именам объявленных провайдеров, ещё две — к `_subscriptions` в `lib/management_registry/management_registry_screen.dart:247` и `lib/management_registry/registry_monitor.dart:19`. Число после имени указывает строку первого вызова в файле. Для многострочного аргумента это строка метода. Например, в `lib/services/qr_payments_service.dart:23` начинается `ref.watch`, а имя `permissionStateProvider` находится в `lib/services/qr_payments_service.dart:24` и по этой строке указано в [индексе токенов](01_state_refs.md). Использован первый аргумент вызовов `read`, `watch`, `listen`, `listenManual`, `invalidate`, `refresh`, `exists` и `listenSelf` в синтаксическом дереве, включая семейства и доступ через `.notifier`, `.future`, `.select`. Исключены сгенерированные тела. Передача через переменную или обратный вызов не разворачивается.

### `lib/database`

| Файл обращения | Провайдер и строка |
|---|---|
| `lib/database/database.dart` | `offlineIdentityProvider:1089` |

### `lib/finance`

| Файл обращения | Провайдер и строка |
|---|---|
| `lib/finance/activity/archive.dart` | `currentOrganizationProvider:72`, `currentOrganizationFunctionProvider:73`, `financeApiProvider:74`, `permissionStateProvider:77` |
| `lib/finance/activity/screens.dart` | `currentOrganizationProvider:28`, `currentOrganizationFunctionProvider:30`, `permissionStateProvider:31`, `financeApiProvider:34` |
| `lib/finance/advances/activity_editor.dart` | `offlineIdentityProvider:160`, `dioProvider:174` |
| `lib/finance/advances/activity_summary.dart` | `currentOrganizationProvider:275`, `currentOrganizationFunctionProvider:276`, `permissionStateProvider:277` |
| `lib/finance/advances/api.dart` | `tenantSessionProvider:101`, `currentOrganizationFunctionProvider:102`, `permissionStateProvider:103`, `offlineIdentityProvider:104`, `currentOrganizationProvider:105`, `dioProvider:106` |
| `lib/finance/advances/assist.dart` | `offlineIdentityProvider:50` |
| `lib/finance/advances/assist_links.dart` | `currentOrganizationProvider:33`, `tenantSessionProvider:34`, `currentOrganizationFunctionProvider:35`, `permissionStateProvider:36`, `advanceApiProvider:38` |
| `lib/finance/advances/assist_navigation.dart` | `currentOrganizationProvider:137`, `tenantSessionProvider:138`, `advanceApiProvider:157` |
| `lib/finance/advances/assist_spotlight.dart` | `tenantSessionProvider:31`, `advanceMenuProvider:32` |
| `lib/finance/advances/expense.dart` | `tenantSessionProvider:368` |
| `lib/finance/advances/expense_form.dart` | `serverManagerProvider:162` |
| `lib/finance/advances/forms.dart` | `tenantSessionProvider:47` |
| `lib/finance/advances/hub.dart` | `advanceApiProvider:52` |
| `lib/finance/advances/records_editor.dart` | `serverManagerProvider:129` |
| `lib/finance/annual/bundles.dart` | `currentOrganizationProvider:9`, `currentOrganizationFunctionProvider:20` |
| `lib/finance/annual/screens.dart` | `permissionStateProvider:33`, `financeApiProvider:36` |
| `lib/finance/bank/screens.dart` | `permissionStateProvider:49`, `financeApiProvider:52` |
| `lib/finance/bank/widgets.dart` | `financeApiProvider:513` |
| `lib/finance/building_year/screens.dart` | `permissionStateProvider:29`, `financeApiProvider:46` |
| `lib/finance/finance_api.dart` | `currentOrganizationProvider:34`, `currentOrganizationFunctionProvider:35`, `tenantSessionProvider:36`, `offlineIdentityProvider:37`, `permissionStateProvider:38`, `dioProvider:47`, `isOfflineProvider:98`, `canReadOfflineProvider:99`, `canEditOfflineProvider:100` |
| `lib/finance/finance_calendar.dart` | `permissionStateProvider:21`, `financeApiProvider:27` |
| `lib/finance/finance_guide.dart` | `permissionStateProvider:114` |
| `lib/finance/finance_home.dart` | `currentOrganizationProvider:193`, `tenantSessionProvider:194`, `currentOrganizationFunctionProvider:199`, `permissionStateProvider:200`, `advanceMenuProvider:206`, `financeApiProvider:213` |
| `lib/finance/finance_insights.dart` | `tenantSessionProvider:46`, `currentOrganizationProvider:47`, `isOfflineProvider:58`, `permissionStateProvider:65`, `incidentAiReplyServiceProvider:197`, `currentOrganizationFunctionProvider:234`, `currentUserProvider:416` |
| `lib/finance/finance_queue.dart` | `financeApiProvider:43`, `permissionStateProvider:217` |
| `lib/finance/finance_setup.dart` | `financeApiProvider:22` |
| `lib/finance/journal/accounts.dart` | `financeApiProvider:140`, `permissionStateProvider:143`, `openingProofPickerProvider:1644` |
| `lib/finance/journal/entry.dart` | `financeApiProvider:19`, `permissionStateProvider:29` |
| `lib/finance/journal/filters.dart` | `permissionStateProvider:259`, `financeApiProvider:273` |
| `lib/finance/journal/forms.dart` | `financeApiProvider:100`, `permissionStateProvider:115` |
| `lib/finance/journal/operations.dart` | `financeApiProvider:53`, `permissionStateProvider:55` |
| `lib/finance/journal/overview.dart` | `permissionStateProvider:8`, `financeApiProvider:14` |
| `lib/finance/journal/screens.dart` | `financeApiProvider:106`, `permissionStateProvider:275` |
| `lib/finance/payroll/payment_review.dart` | `financeApiProvider:14`, `permissionStateProvider:39` |
| `lib/finance/payroll/payments.dart` | `financeApiProvider:84`, `permissionStateProvider:85`, `currentOrganizationProvider:87`, `offlineIdentityProvider:90`, `payrollStorageLockProvider:117` |
| `lib/finance/payroll/screens.dart` | `financeApiProvider:77`, `permissionStateProvider:78` |
| `lib/finance/purchases/document_drafts.dart` | `financeApiProvider:10`, `permissionStateProvider:11` |
| `lib/finance/purchases/documents.dart` | `financeApiProvider:79` |
| `lib/finance/purchases/editor.dart` | `allIncidentsProvider:139` |
| `lib/finance/purchases/incident_block.dart` | `permissionStateProvider:90`, `currentOrganizationFunctionProvider:91`, `financeApiProvider:120`, `isOfflineProvider:122`, `allIncidentsProvider:130` |
| `lib/finance/purchases/queue.dart` | `allIncidentsProvider:533` |
| `lib/finance/purchases/screens.dart` | `financeApiProvider:176`, `permissionStateProvider:207`, `offlineIdentityProvider:208` |
| `lib/finance/receipts/bank_proof.dart` | `permissionStateProvider:36`, `financeApiProvider:132`, `bankProofPickerProvider:149` |
| `lib/finance/receipts/cash_year.dart` | `financeApiProvider:16`, `permissionStateProvider:17` |
| `lib/finance/receipts/payment_reversal.dart` | `financeApiProvider:21`, `permissionStateProvider:45`, `isOfflineProvider:127`, `cashierFinanceEnabledProvider:188`, `canInspectReceiptProvider:368` |
| `lib/finance/receipts/payment_sources.dart` | `currentOrganizationProvider:17`, `tenantSessionProvider:18`, `currentOrganizationFunctionProvider:23`, `permissionStateProvider:24`, `cashierSessionProvider:43`, `_sourceReviewProvider:45`, `financeApiProvider:66`, `cashierFinanceEnabledProvider:126`, `isOfflineProvider:179`, `cashierPausedProvider:190`, `paymentSourcesProvider:262`, `canAllocatePaymentProvider:335` |
| `lib/finance/receipts/payments.dart` | `permissionStateProvider:153` |
| `lib/finance/receipts/screens.dart` | `financeApiProvider:55`, `permissionStateProvider:56` |
| `lib/finance/receipts/shifts.dart` | `financeApiProvider:14`, `cashierPausedProvider:26`, `outboxActorScopeProvider:56`, `outboxActiveItemsProvider:57`, `permissionStateProvider:175` |
| `lib/finance/reports/presentation.dart` | `permissionStateProvider:287` |
| `lib/finance/reports/purchases.dart` | `permissionStateProvider:87`, `financeApiProvider:99` |
| `lib/finance/reports/rso_editor.dart` | `permissionStateProvider:323` |
| `lib/finance/reports/rso_page.dart` | `permissionStateProvider:36`, `financeApiProvider:43` |
| `lib/finance/reports/screens.dart` | `permissionStateProvider:42`, `financeApiProvider:49` |
| `lib/finance/tasks/obligation_form.dart` | `financeApiProvider:43`, `permissionStateProvider:44` |
| `lib/finance/tasks/obligations.dart` | `permissionStateProvider:38`, `currentOrganizationFunctionProvider:40`, `financeApiProvider:54` |
| `lib/finance/tasks/screens.dart` | `financeApiProvider:39`, `permissionStateProvider:68`, `canReadOfflineProvider:267`, `outboxActorScopeProvider:316`, `outboxActiveItemsProvider:361` |

### `lib/main.dart`

| Файл обращения | Провайдер и строка |
|---|---|
| `lib/main.dart` | `authProvider:125`, `offlineIdentityProvider:182`, `isOfflineProvider:184`, `permissionStateProvider:187`, `currentUserProvider:191`, `syncWorkerProvider:202`, `outboxSyncServiceProvider:203`, `serverReachabilityProvider:221`, `backgroundProcessGateProvider:235`, `mobilePushServiceProvider:249`, `workLocationServiceProvider:250`, `realtimeServiceProvider:254`, `syncServiceProvider:258`, `boilerHouseServiceProvider:264`, `locationServiceProvider:271`, `incidentServiceProvider:278`, `unreadCountsProvider:285`, `offlineCacheServiceProvider:321`, `canReadOfflineProvider:322`, `offlineTileWarmerProvider:325`, `syncRepositoryProvider:341`, `offlineOutboxRepositoryProvider:352`, `appUpdateVersionProvider:372`, `dataSyncServiceProvider:496`, `currentOrganizationFunctionProvider:601`, `dioProvider:603`, `advanceApiProvider:619`, `tenantSessionProvider:651`, `sberConnectionProvider:676`, `financeApiProvider:700`, `allIncidentsProvider:787`, `windowsNotificationServiceProvider:791`, `secureStorageServiceProvider:863`, `myWorkLocationProvider:985`, `mapDataProvider:1052`, `themeModeProvider:1088` |

### `lib/management_registry`

| Файл обращения | Провайдер и строка |
|---|---|
| `lib/management_registry/gis_manual_dialog.dart` | `permissionStateProvider:23`, `isOfflineProvider:24`, `registryServiceProvider:27` |
| `lib/management_registry/gis_placement_card.dart` | `registryGisReportProvider:32`, `registryPageProvider:33`, `isOfflineProvider:193` |
| `lib/management_registry/gis_placement_dialog.dart` | `permissionStateProvider:28`, `isOfflineProvider:29`, `registryServiceProvider:32` |
| `lib/management_registry/gis_report_screen.dart` | `registryServiceProvider:114`, `isOfflineProvider:115`, `realtimeEventBusProvider:129`, `permissionStateProvider:622`, `registryGisReportProvider:625`, `locationServiceProvider:2023`, `registryPageProvider:2064` |
| `lib/management_registry/house_duplicates_screen.dart` | `permissionStateProvider:80`, `isOfflineProvider:81`, `registryServiceProvider:99`, `registryMapTargetProvider:456` |
| `lib/management_registry/house_management.dart` | `permissionStateProvider:40`, `registryMapProvider:42`, `isOfflineProvider:55`, `registryAccessProvider:71` |
| `lib/management_registry/house_merge_dialog.dart` | `permissionStateProvider:24`, `isOfflineProvider:25`, `registryServiceProvider:28` |
| `lib/management_registry/management_registry_screen.dart` | `isOfflineProvider:74`, `registryServiceProvider:76`, `registryPageProvider:103`, `permissionStateProvider:195`, `offlineIdentityProvider:233`, `registryAccessProvider:243`, `registryRevisionProvider:244`, `_subscriptions:247` |
| `lib/management_registry/map_link_dialog.dart` | `permissionStateProvider:111`, `isOfflineProvider:112`, `registryServiceProvider:116`, `registryMapTargetProvider:323`, `registryAccessProvider:348` |
| `lib/management_registry/map_navigation.dart` | `permissionStateProvider:27`, `locationServiceProvider:32`, `registryMapTargetProvider:35` |
| `lib/management_registry/map_registry.dart` | `offlineCacheStoreProvider:349`, `isOfflineProvider:350`, `registryServiceProvider:351`, `realtimeEventBusProvider:376`, `registryRevisionProvider:383`, `permissionStateProvider:451`, `offlineIdentityProvider:452`, `currentOrganizationProvider:455`, `_stream:458` |
| `lib/management_registry/registry_cards.dart` | `isOfflineProvider:450`, `registryMapTargetProvider:451`, `permissionStateProvider:541`, `registryGisReportProvider:556`, `registryPageProvider:1309` |
| `lib/management_registry/registry_city.dart` | `registryRevisionProvider:324` |
| `lib/management_registry/registry_common.dart` | `registryServiceProvider:353`, `registryAccessProvider:666`, `isOfflineProvider:673`, `permissionStateProvider:675` |
| `lib/management_registry/registry_curation.dart` | `registryServiceProvider:324` |
| `lib/management_registry/registry_edits.dart` | `registryAccessProvider:11`, `registryServiceProvider:15`, `isOfflineProvider:16`, `permissionStateProvider:18` |
| `lib/management_registry/registry_history.dart` | `registryServiceProvider:23`, `isOfflineProvider:27`, `permissionStateProvider:31`, `registryAccessProvider:297`, `registryRevisionProvider:299` |
| `lib/management_registry/registry_imports.dart` | `registryServiceProvider:72`, `registryPageProvider:166`, `isOfflineProvider:894`, `registryAccessProvider:1272`, `permissionStateProvider:1574` |
| `lib/management_registry/registry_map_filter.dart` | `offlineIdentityProvider:43`, `registryMapProvider:44`, `registryPointFilterProvider:60` |
| `lib/management_registry/registry_monitor.dart` | `_subscriptions:19`, `registryPageProvider:23`, `registryServiceProvider:442`, `isOfflineProvider:456` |
| `lib/management_registry/registry_review.dart` | `registryServiceProvider:564`, `registryAccessProvider:598`, `permissionStateProvider:601` |
| `lib/management_registry/registry_service.dart` | `currentOrganizationProvider:79`, `offlineIdentityProvider:80`, `dioProvider:81`, `isOfflineProvider:89`, `realtimeEventBusProvider:91`, `registryServiceProvider:97`, `_registryUpdates:117`, `registryAccessProvider:152`, `registryRevisionProvider:158`, `registryPageProvider:191` |
| `lib/management_registry/registry_workspace.dart` | `permissionStateProvider:573`, `registryRevisionProvider:575` |

### `lib/providers`

| Файл обращения | Провайдер и строка |
|---|---|
| `lib/providers/action_log_providers.dart` | `offlineIdentityProvider:13`, `currentOrganizationProvider:14`, `realtimeEventBusProvider:15`, `actionLogServiceProvider:19` |
| `lib/providers/activity_providers.dart` | `offlineIdentityProvider:19`, `activityServiceProvider:21`, `realtimeServiceProvider:22`, `realtimeEventBusProvider:25` |
| `lib/providers/ai_analytics_provider.dart` | `tenantSessionProvider:12`, `currentOrganizationProvider:13`, `currentOrganizationFunctionProvider:14`, `offlineIdentityProvider:15`, `permissionStateProvider:16`, `incidentAiReplyServiceProvider:19`, `aiCatalogProvider:32`, `isOfflineProvider:33`, `aiAllOrganizationsProvider:51` |
| `lib/providers/app_update_provider.dart` | `installerMetadataClientProvider:23`, `webVersionProvider:47`, `iosUpdateChannelProvider:56`, `iosReleaseProvider:58`, `installerSupportedProvider:65`, `installerDownloadsProvider:67` |
| `lib/providers/auth_providers.dart` | `currentUserProvider:93`, `mapDataProvider:94`, `mapSearchQueryProvider:95`, `mapFilterProvider:96`, `usersWithPresenceProvider:97`, `offlineIdentityProvider:102`, `currentOrganizationProvider:103`, `currentOrganizationFunctionProvider:104`, `realtimeEventBusProvider:111`, `tokenRefreshCoordinatorProvider:115`, `permissionStateProvider:127`, `windowsNotificationServiceProvider:170`, `mobilePushServiceProvider:172`, `workLocationServiceProvider:183`, `secureStorageServiceProvider:189`, `backgroundProcessGateProvider:198`, `realtimeServiceProvider:203`, `offlineAuthVaultProvider:209`, `serverReachabilityProvider:274`, `isOfflineProvider:346`, `noNetworkInterfaceProvider:443`, `authServiceProvider:459`, `offlineCacheStoreProvider:553` |
| `lib/providers/boiler_digital_twin_provider.dart` | `realtimeEventBusProvider:29`, `realtimeServiceProvider:41`, `telemetryOverviewProvider:52`, `isOfflineProvider:66`, `offlineIdentityProvider:101`, `currentOrganizationProvider:102`, `telemetryServiceProvider:122`, `backgroundProcessGateProvider:134` |
| `lib/providers/chat_providers.dart` | `offlineIdentityProvider:32`, `syncRepositoryProvider:34`, `offlineOutboxRepositoryProvider:46`, `outboxActorScopeProvider:47`, `realtimeServiceProvider:50`, `effectiveConnectionStatusProvider:60`, `outboxSyncActivityProvider:130`, `isOfflineProvider:226`, `commentServiceProvider:242`, `chatFreshnessProvider:264`, `currentUserProvider:298`, `canEditOfflineProvider:303`, `permissionStateProvider:304`, `outboxSyncServiceProvider:449` |
| `lib/providers/connectivity_provider.dart` | `connectivityProvider:24`, `serverReachabilityProvider:32`, `noNetworkInterfaceProvider:41`, `serverUnreachableProvider:42`, `connectionStatusProvider:50` |
| `lib/providers/house_directory_providers.dart` | `permissionStateProvider:13`, `isOfflineProvider:16`, `realtimeEventBusProvider:24`, `locationServiceProvider:45` |
| `lib/providers/incident_form_controller.dart` | `isOfflineProvider:1042`, `heatingNetworkServiceProvider:1047`, `currentOrganizationFunctionProvider:1073`, `writeAccessProvider:1360`, `incidentServiceProvider:1370`, `syncRepositoryProvider:1371`, `canEditOfflineProvider:1462`, `permissionStateProvider:1523`, `telemetryOverviewProvider:1579`, `incidentVerificationsSummaryProvider:1582`, `boilerDigitalTwinProvider:1593` |
| `lib/providers/incident_providers.dart` | `offlineIdentityProvider:76`, `syncRepositoryProvider:99`, `filteredIncidentsProvider:219`, `usersMapProvider:220`, `currentOrganizationFunctionProvider:221`, `incidentVerificationsSummaryProvider:223`, `allIncidentsProvider:502`, `incidentFilterProvider:503`, `currentUserIdProvider:509`, `incidentServiceProvider:602`, `realtimeEventBusProvider:619` |
| `lib/providers/incident_writes.dart` | `incidentServiceProvider:24`, `syncRepositoryProvider:25`, `isOfflineProvider:33`, `canEditOfflineProvider:34`, `permissionStateProvider:53`, `heatingNetworkServiceProvider:63` |
| `lib/providers/management_company_providers.dart` | `offlineIdentityProvider:13`, `currentOrganizationProvider:14`, `realtimeEventBusProvider:15`, `managementCompanyServiceProvider:51` |
| `lib/providers/map_providers.dart` | `offlineIdentityProvider:184`, `syncRepositoryProvider:188`, `currentOrganizationFunctionProvider:189`, `canFetchHousesProvider:269`, `isOfflineProvider:301`, `permissionStateProvider:388`, `boilerHouseServiceProvider:405`, `locationServiceProvider:407`, `incidentServiceProvider:409`, `heatingNetworkServiceProvider:411`, `mapDataProvider:500`, `mapSearchQueryProvider:516`, `mapAddressSearchProvider:519`, `registryMapProvider:523`, `mapFilterProvider:583`, `matchingHouseCountsProvider:602`, `mapHouseScoresProvider:605` |
| `lib/providers/map_tile_provider.dart` | `mapTileSourceProvider:187`, `isDarkModeProvider:188` |
| `lib/providers/meter_providers.dart` | `offlineIdentityProvider:39`, `realtimeEventBusProvider:40`, `dioProvider:48`, `meterServiceProvider:54` |
| `lib/providers/network_editor_controller.dart` | `offlineIdentityProvider:565`, `realtimeEventBusProvider:569`, `syncRepositoryProvider:594`, `heatingNetworkServiceProvider:1695`, `isOfflineProvider:2018`, `syncWorkerProvider:2027` |
| `lib/providers/offline_edit_permission.dart` | `currentUserProvider:9`, `usersWithPresenceProvider:22`, `isOfflineProvider:41`, `canEditOfflineProvider:43` |
| `lib/providers/organization_providers.dart` | `offlineIdentityProvider:12`, `realtimeEventBusProvider:13`, `organizationServiceProvider:21` |
| `lib/providers/pending_count_provider.dart` | `syncRepositoryProvider:43`, `syncWorkerProvider:50` |
| `lib/providers/resident_registration_providers.dart` | `currentOrganizationProvider:12`, `realtimeEventBusProvider:13`, `dioProvider:22` |
| `lib/providers/theme_provider.dart` | `themeControllerProvider:57` |
| `lib/providers/user_presence_provider.dart` | `offlineIdentityProvider:112`, `currentOrganizationProvider:113`, `userServiceProvider:114`, `realtimeServiceProvider:212`, `realtimeEventBusProvider:214`, `backgroundProcessGateProvider:249`, `avatarCacheServiceProvider:412` |
| `lib/providers/work_location_requests.dart` | `offlineIdentityProvider:14`, `currentUserProvider:15`, `_currentStaffProvider:28`, `permissionStateProvider:30`, `workLocationViewerProvider:71`, `workLocationServiceProvider:72`, `isOfflineProvider:73`, `usersWithPresenceProvider:80` |

### `lib/repositories`

| Файл обращения | Провайдер и строка |
|---|---|
| `lib/repositories/offline_accounts.dart` | `syncRepositoryProvider:8`, `offlineCacheStoreProvider:9` |
| `lib/repositories/offline_bulk_accounts.dart` | `offlineCacheStoreProvider:15`, `offlineAccountsProvider:16`, `permissionStateProvider:18`, `canEditOfflineProvider:19`, `isOfflineProvider:20` |
| `lib/repositories/offline_outbox_repository.dart` | `currentOrganizationProvider:82`, `currentUserProvider:83`, `databaseProvider:88`, `offlineOutboxRepositoryProvider:93`, `outboxActorScopeProvider:94` |
| `lib/repositories/sync_repository.dart` | `databaseProvider:29`, `currentOrganizationFunctionProvider:32` |

### `lib/screens`

| Файл обращения | Провайдер и строка |
|---|---|
| `lib/screens/account_deletion_screen.dart` | `userServiceProvider:90`, `secureStorageServiceProvider:97`, `chatHiddenUsersProvider:100`, `savedCredentialsServiceProvider:102`, `authProvider:115` |
| `lib/screens/account_details_screen.dart` | `permissionStateProvider:135`, `gisDetailsServiceProvider:162`, `legalCaseServiceProvider:168` |
| `lib/screens/account_dossier_360_screen.dart` | `accountDossier360ServiceProvider:109`, `permissionStateProvider:316` |
| `lib/screens/account_form_screen.dart` | `realtimeEventBusProvider:207`, `gisDetailsServiceProvider:252`, `locationServiceProvider:301`, `offlineAccountsProvider:302`, `isOfflineProvider:350`, `canEditOfflineProvider:351`, `permissionStateProvider:446`, `dioProvider:1150`, `whatsappBroadcastServiceProvider:1226` |
| `lib/screens/account_gis_screen.dart` | `realtimeEventBusProvider:149`, `gisDetailsServiceProvider:336`, `isOfflineProvider:529`, `canEditOfflineProvider:530`, `locationServiceProvider:531`, `offlineAccountsProvider:536`, `permissionStateProvider:597` |
| `lib/screens/accountant_help_screen.dart` | `permissionStateProvider:105` |
| `lib/screens/accounts_bulk_screen.dart` | `gisDetailsServiceProvider:136`, `accountsBulkServiceProvider:277`, `dioProvider:863`, `permissionStateProvider:973` |
| `lib/screens/accounts_list_screen.dart` | `serverReachabilityProvider:107`, `syncActivityProvider:122`, `gisDetailsServiceProvider:248`, `currentOrganizationProvider:271`, `isOfflineProvider:275`, `dioProvider:292`, `canEditOfflineProvider:672`, `offlineAccountsProvider:677`, `permissionStateProvider:799`, `locationServiceProvider:2008` |
| `lib/screens/accounts_mass_screen.dart` | `accountsBulkServiceProvider:189`, `permissionStateProvider:474`, `tenantSessionProvider:790` |
| `lib/screens/action_log_list_screen.dart` | `permissionStateProvider:120`, `realtimeEventBusProvider:126`, `currentOrganizationProvider:204`, `actionLogUsersProvider:214`, `actionLogServiceProvider:293`, `offlineIdentityProvider:466` |
| `lib/screens/activity_monitor_screen.dart` | `dioProvider:331`, `permissionStateProvider:811` |
| `lib/screens/add_server_screen.dart` | `serverManagerProvider:80` |
| `lib/screens/address_book_screen.dart` | `locationServiceProvider:38`, `currentOrganizationFunctionProvider:80`, `houseKindCountsProvider:297`, `_searchCount:298`, `dioProvider:767`, `registryMapProvider:804`, `permissionStateProvider:811` |
| `lib/screens/address_compare_screen.dart` | `isOfflineProvider:202`, `permissionStateProvider:202`, `realtimeServiceProvider:312`, `addressMatcherServiceProvider:362`, `secureStorageServiceProvider:381` |
| `lib/screens/ai_analytics_screen.dart` | `aiAllOrganizationsProvider:60`, `isOfflineProvider:111`, `aiCatalogProvider:112`, `permissionStateProvider:116`, `currentOrganizationFunctionProvider:190`, `aiGlobalCatalogProvider:392`, `incidentAiReplyServiceProvider:460`, `tenantSessionProvider:656`, `currentOrganizationProvider:662`, `offlineIdentityProvider:664` |
| `lib/screens/announcement_editor_screen.dart` | `dioProvider:103`, `realtimeEventBusProvider:204`, `announcementServiceProvider:488` |
| `lib/screens/announcements_management_screen.dart` | `announcementServiceProvider:54`, `permissionStateProvider:227` |
| `lib/screens/archives_screen.dart` | `dioProvider:48` |
| `lib/screens/audit_finance_screen.dart` | `currentOrganizationProvider:127`, `actionLogUsersProvider:134`, `actionLogServiceProvider:185` |
| `lib/screens/backups_screen.dart` | `offlineIdentityProvider:21`, `realtimeEventBusProvider:22`, `backupServiceProvider:33`, `fullDumpServiceProvider:39`, `isOfflineProvider:126`, `outboxActorScopeProvider:127`, `offlineOutboxRepositoryProvider:131`, `backupsProvider:147`, `dataSyncServiceProvider:509`, `syncServiceProvider:510`, `fullDumpManifestPreviewProvider:678` |
| `lib/screens/benefits_screen.dart` | `dioProvider:90` |
| `lib/screens/billing_screen.dart` | `dioProvider:116`, `isOfflineProvider:319` |
| `lib/screens/boiler_digital_twin_screen.dart` | `boilerDigitalTwinProvider:147`, `permissionStateProvider:149` |
| `lib/screens/boiler_houses_comparison_screen.dart` | `realtimeServiceProvider:139`, `isOfflineProvider:190`, `telemetryServiceProvider:233` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart` | `cashierSessionProvider:149`, `outboxSyncActivityProvider:151`, `cashierServiceProvider:312`, `permissionStateProvider:410`, `outboxDocItemsProvider:415`, `isOfflineProvider:420`, `offlineCacheStoreProvider:430`, `legalCaseServiceProvider:616`, `receiptReconcileServiceProvider:834`, `offlineOutboxRepositoryProvider:2202` |
| `lib/screens/cashier_detail/cashier_meters_card.dart` | `meterServiceProvider:135` |
| `lib/screens/cashier_detail/cashier_operation_panel.dart` | `cashierServiceProvider:484`, `selectedShiftProvider:536`, `cashierFinanceEnabledProvider:548`, `cashierPausedProvider:549`, `cashierSessionProvider:563`, `paymentSourcesProvider:616`, `canAllocatePaymentProvider:617`, `isOfflineProvider:617`, `canInspectReceiptProvider:907`, `financeApiProvider:908`, `outboxActorScopeProvider:1015`, `canEditOfflineProvider:1025`, `offlineOutboxRepositoryProvider:1035` |
| `lib/screens/cashier_detail/cashier_receipt_dialog.dart` | `cashierSessionProvider:177`, `printServiceProvider:222`, `offlineCacheStoreProvider:269`, `isOfflineProvider:287`, `cashierServiceProvider:306` |
| `lib/screens/charge_preview_screen.dart` | `dioProvider:85`, `permissionStateProvider:151`, `isOfflineProvider:348` |
| `lib/screens/command_palette.dart` | `offlineIdentityProvider:64`, `permissionStateProvider:65`, `currentOrganizationFunctionProvider:66`, `tenantSessionProvider:72`, `mapDataProvider:373`, `currentOrganizationProvider:427`, `advanceApiProvider:429`, `dioProvider:477` |
| `lib/screens/debt_notices_screen.dart` | `dioProvider:447`, `permissionStateProvider:628` |
| `lib/screens/debt_recovery_guide_screen.dart` | `permissionStateProvider:139` |
| `lib/screens/digital_twin_pilot_kpi_screen.dart` | `telemetryServiceProvider:91` |
| `lib/screens/dossier_review_queue_screen.dart` | `residentDossierServiceProvider:64` |
| `lib/screens/entrance_assignment_screen.dart` | `dioProvider:174` |
| `lib/screens/extra_services_screen.dart` | `dioProvider:83` |
| `lib/screens/gis_contact_transfer_screen.dart` | `permissionStateProvider:39`, `currentOrganizationProvider:40`, `isOfflineProvider:163`, `dioProvider:178`, `offlineIdentityProvider:260`, `currentUserProvider:278` |
| `lib/screens/gis_executors_screen.dart` | `gisExecutorsProvider:21`, `gisExecutorServiceProvider:260` |
| `lib/screens/gis_params_screen.dart` | `gisDetailsServiceProvider:145`, `writeAccessProvider:179`, `permissionStateProvider:180`, `gisCatalogProvider:345` |
| `lib/screens/gis_screen.dart` | `offlineIdentityProvider:55`, `currentOrganizationProvider:56`, `realtimeEventBusProvider:57`, `isOfflineProvider:90`, `permissionStateProvider:91`, `gisServiceProvider:93`, `offlineCacheStoreProvider:113`, `boilerHouseServiceProvider:116`, `gisPreflightProvider:273`, `gisPdComponentsProvider:302`, `_gisOfflineSummary:1275`, `gisTemplatesProvider:1426`, `tenantSessionProvider:1427`, `dioProvider:1562` |
| `lib/screens/hidden_users_screen.dart` | `chatHiddenUsersProvider:14` |
| `lib/screens/house_structure_screen.dart` | `gisDetailsServiceProvider:89`, `permissionStateProvider:154` |
| `lib/screens/import_center/import_center_screen.dart` | `importCenterServiceProvider:263`, `importPolicyStorageProvider:431`, `isOfflineProvider:455`, `gisServiceProvider:498`, `tenantSessionProvider:527`, `currentOrganizationProvider:528`, `offlineIdentityProvider:529`, `dioProvider:627`, `dataImportServiceProvider:834`, `accountsBulkServiceProvider:852`, `dataSyncServiceProvider:1231`, `syncServiceProvider:1232`, `importXlsServiceProvider:1783`, `permissionStateProvider:1956`, `accountDossier360ServiceProvider:3249` |
| `lib/screens/import_center/offline_import_checks.dart` | `outboxActorScopeProvider:11`, `offlineOutboxRepositoryProvider:15`, `permissionStateProvider:82`, `_checks:125` |
| `lib/screens/incident_chat_screen.dart` | `unreadCountsProvider:74`, `currentUserIdProvider:89`, `incidentChatProvider:93`, `isOfflineProvider:94`, `chatFreshnessProvider:95`, `permissionStateProvider:100`, `chatHiddenUsersProvider:1007`, `commentServiceProvider:2121`, `usersMapProvider:2254` |
| `lib/screens/incident_detail_screen.dart` | `unreadCountsProvider:136`, `realtimeEventBusProvider:139`, `incidentVerificationsSummaryProvider:175`, `telemetryOverviewProvider:178`, `boilerDigitalTwinProvider:182`, `incidentServiceProvider:208`, `permissionStateProvider:218`, `writeAccessProvider:279`, `singleIncidentProvider:1001`, `appealBriefRefreshProvider:1005`, `gisDeadlinePassedProvider:1009`, `currentOrganizationFunctionProvider:1020` |
| `lib/screens/incident_form_screen.dart` | `realtimeEventBusProvider:138`, `currentOrganizationFunctionProvider:154`, `incidentFormControllerProvider:155`, `mapDataProvider:204`, `usersProvider:371`, `permissionStateProvider:536`, `incidentVerificationsSummaryProvider:557` |
| `lib/screens/incident_list_screen.dart` | `incidentFilterProvider:77`, `unreadCountsProvider:79`, `incidentVerificationsSummaryProvider:107`, `telemetryOverviewProvider:110`, `boilerDigitalTwinProvider:114`, `isOfflineProvider:135`, `incidentServiceProvider:137`, `incidentScheduleManagerProvider:149`, `incidentViewModelsProvider:151`, `currentOrganizationFunctionProvider:152`, `allIncidentsProvider:159`, `currentUserProvider:163`, `permissionStateProvider:168`, `incidentCardSettingsProvider:174`, `appealBriefRefreshProvider:1555`, `writeAccessProvider:1609`, `syncRepositoryProvider:1737`, `canEditOfflineProvider:1743` |
| `lib/screens/incident_reports_screen.dart` | `offlineIdentityProvider:32`, `currentOrganizationProvider:33`, `realtimeEventBusProvider:34`, `heatingNetworkServiceProvider:43`, `incidentReportServiceProvider:103`, `permissionStateProvider:110`, `currentUserProvider:114`, `usersProvider:116`, `isOfflineProvider:117`, `currentOrganizationFunctionProvider:278`, `shiftsProvider:479`, `emergencySegmentsAnalyticsProvider:504`, `activeTemporaryRepairsProvider:505`, `summary1TepProvider:506`, `networkHeatLoadsProvider:507`, `reportStaffProvider:773` |
| `lib/screens/ios_push_settings_screen.dart` | `mobilePushServiceProvider:27`, `isOfflineProvider:68` |
| `lib/screens/legal_info_screen.dart` | `installerDownloadsProvider:561`, `windowsStoreIdProvider:562` |
| `lib/screens/local_address_compare_screen.dart` | `permissionStateProvider:88`, `databaseProvider:92` |
| `lib/screens/login_screen.dart` | `savedCredentialsServiceProvider:53`, `authProvider:68`, `serverStateProvider:76`, `serverManagerProvider:77`, `installerDownloadsProvider:985`, `windowsStoreIdProvider:986` |
| `lib/screens/main_tabs_screen.dart` | `unreadCountsProvider:35`, `allIncidentsProvider:42`, `permissionStateProvider:51`, `pendingResidentRegistrationsCountProvider:54`, `appUpdateVersionProvider:58` |
| `lib/screens/management_company_detail_screen.dart` | `realtimeEventBusProvider:45`, `managementCompanyServiceProvider:77`, `managementCompaniesProvider:115` |
| `lib/screens/management_company_form_screen.dart` | `realtimeEventBusProvider:84`, `isOfflineProvider:110`, `writeAccessProvider:111`, `managementCompanyServiceProvider:133`, `canEditOfflineProvider:172`, `syncRepositoryProvider:189` |
| `lib/screens/management_company_list_screen.dart` | `permissionStateProvider:33`, `managementCompanyServiceProvider:55`, `managementCompaniesProvider:57` |
| `lib/screens/map_screen.dart` | `isOfflineProvider:244`, `networkEditorProvider:431`, `permissionStateProvider:456`, `syncRepositoryProvider:465`, `mapDataProvider:466`, `boilerHouseServiceProvider:533`, `registryMapProvider:613`, `registryMapTargetProvider:637`, `mapSearchQueryProvider:640`, `unreadCountsProvider:645`, `mapFilterProvider:1070`, `currentOrganizationFunctionProvider:1465`, `locationServiceProvider:1880`, `canEditOfflineProvider:1884`, `incidentScheduleManagerProvider:3352`, `registryPointFilterProvider:3353`, `filteredMapDataProvider:3357`, `mapSectionsProvider:3358`, `mapTelemetryRefreshProvider:3367`, `resolvedMapTileSourceProvider:3461`, `advanceMenuProvider:3466`, `mapShowPipesProvider:3775`, `telemetryOverviewProvider:3810`, `mapShowUsersOnMapProvider:4009`, `workLocationViewerProvider:4012`, `workLocationRequestsProvider:4015`, `usersWithPresenceProvider:4017`, `allIncidentsProvider:4062`, `mapUnreadShakeEnabledProvider:4134`, `appUpdateVersionProvider:4530`, `mapHasGisPairsProvider:4822`, `localMapHouseKindCountsProvider:5377`, `boilerHouseEquipmentSummaryProvider:5829`, `mapHouseScoresProvider:6739`, `houseKindCountsProvider:7874`, `matchingHouseCountsProvider:7882`, `writeAccessProvider:8149` |
| `lib/screens/meters/meter_bulk_readings_screen.dart` | `meterServiceProvider:303`, `isOfflineProvider:817`, `permissionStateProvider:842` |
| `lib/screens/meters/meter_detail_screen.dart` | `meterServiceProvider:105`, `permissionStateProvider:710` |
| `lib/screens/meters/meters_screen.dart` | `meterServiceProvider:186`, `permissionStateProvider:316` |
| `lib/screens/month_readiness_screen.dart` | `dioProvider:93`, `permissionStateProvider:111`, `locationServiceProvider:124`, `isOfflineProvider:435`, `tenantSessionProvider:436` |
| `lib/screens/off_balance_screen.dart` | `dioProvider:130`, `locationServiceProvider:358`, `isOfflineProvider:381`, `boilerHouseServiceProvider:392`, `permissionStateProvider:606`, `currentOrganizationFunctionProvider:608` |
| `lib/screens/offline_billing_dialog.dart` | `offlineCacheStoreProvider:28`, `outboxActorScopeProvider:29`, `offlineOutboxRepositoryProvider:30`, `canEditOfflineProvider:33`, `permissionStateProvider:35` |
| `lib/screens/operation_jobs_screen.dart` | `dioProvider:80`, `currentOrganizationProvider:285` |
| `lib/screens/org_requisites_screen.dart` | `dioProvider:59`, `permissionStateProvider:648`, `currentOrganizationFunctionProvider:649`, `realtimeEventBusProvider:1029` |
| `lib/screens/organization_form_screen.dart` | `realtimeEventBusProvider:103`, `organizationServiceProvider:320`, `currentOrganizationFunctionProvider:342`, `registryAccessSummaryProvider:633` |
| `lib/screens/organizations_screen.dart` | `organizationsProvider:34`, `registryAccessSummaryProvider:35` |
| `lib/screens/payment_documents_screen.dart` | `permissionStateProvider:874`, `serverReachabilityProvider:884`, `outboxSyncActivityProvider:900`, `dioProvider:986`, `isOfflineProvider:1254`, `currentOrganizationFunctionProvider:2911`, `outboxSummaryProvider:3145`, `outboxActiveItemsProvider:3851`, `outboxActorScopeProvider:4438`, `offlineOutboxRepositoryProvider:4443`, `canEditOfflineProvider:4457` |
| `lib/screens/pd_extra_screen.dart` | `permissionStateProvider:201`, `gisDetailsServiceProvider:205`, `isOfflineProvider:229`, `writeAccessProvider:287`, `realtimeEventBusProvider:1114` |
| `lib/screens/permission_editor_screen.dart` | `currentUserIdProvider:68`, `isOfflineProvider:123`, `dioProvider:130`, `currentOrganizationFunctionProvider:378`, `permissionStateProvider:568` |
| `lib/screens/profile_screen.dart` | `deviceIdServiceProvider:42`, `userServiceProvider:156`, `authProvider:205`, `avatarCacheServiceProvider:269`, `currentUserProvider:293`, `isOfflineProvider:417`, `permissionStateProvider:583`, `currentOrganizationFunctionProvider:620` |
| `lib/screens/pulse_review_queue_screen.dart` | `currentOrganizationProvider:66`, `tenantSessionProvider:69`, `isOfflineProvider:70`, `permissionStateProvider:73`, `pulseReviewServiceProvider:117` |
| `lib/screens/qr_payments/decision_screen.dart` | `qrPaymentsProvider:47`, `permissionStateProvider:50`, `isOfflineProvider:52`, `financeApiProvider:177` |
| `lib/screens/qr_payments/invoice_status.dart` | `qrPaymentsProvider:52`, `isOfflineProvider:54` |
| `lib/screens/qr_payments/qr_guidance.dart` | `permissionStateProvider:37`, `currentOrganizationFunctionProvider:38` |
| `lib/screens/qr_payments/review_screen.dart` | `qrPaymentsProvider:37`, `isOfflineProvider:47`, `currentOrganizationFunctionProvider:121`, `permissionStateProvider:123`, `financeApiProvider:126` |
| `lib/screens/qr_payments/sber_connection_screen.dart` | `sberConnectionProvider:28`, `permissionStateProvider:52`, `currentOrganizationFunctionProvider:53`, `currentOrganizationProvider:55`, `isOfflineProvider:56`, `_sberNoticeProvider:59`, `sberCertificatePickerProvider:563` |
| `lib/screens/receipt_diagnostics_screen.dart` | `permissionStateProvider:252`, `receiptReconcileServiceProvider:265` |
| `lib/screens/receipt_generation_screen.dart` | `printServiceProvider:206`, `dioProvider:240`, `locationServiceProvider:266` |
| `lib/screens/receipt_reconcile_screen.dart` | `realtimeEventBusProvider:108`, `permissionStateProvider:122`, `receiptReconcileServiceProvider:128` |
| `lib/screens/registry_access_screen.dart` | `registryAccessServiceProvider:100`, `registryAccessSummaryProvider:200`, `offlineIdentityProvider:214` |
| `lib/screens/reports/custom_report_screen.dart` | `dioProvider:187` |
| `lib/screens/reports/payments_register_screen.dart` | `dioProvider:294`, `currentOrganizationFunctionProvider:872`, `permissionStateProvider:1069` |
| `lib/screens/reports/report_presets.dart` | `dioProvider:12`, `_savedPresets:56`, `permissionStateProvider:83` |
| `lib/screens/reports/report_scope.dart` | `currentOrganizationFunctionProvider:87`, `dioProvider:90` |
| `lib/screens/reports/sales_registry_screen.dart` | `tenantSessionProvider:84`, `currentOrganizationProvider:85`, `offlineIdentityProvider:86`, `salesRegistryServiceProvider:87`, `permissionStateProvider:88`, `isOfflineProvider:95` |
| `lib/screens/reports_screen.dart` | `dioProvider:226`, `permissionStateProvider:684`, `isOfflineProvider:1121` |
| `lib/screens/resident_dossier_screen.dart` | `realtimeEventBusProvider:87`, `residentDossierServiceProvider:256`, `permissionStateProvider:715` |
| `lib/screens/residents_management_screen.dart` | `dioProvider:79`, `permissionStateProvider:145`, `pendingResidentRegistrationsCountProvider:154` |
| `lib/screens/resource_rule_form.dart` | `dioProvider:469`, `permissionStateProvider:485`, `isOfflineProvider:487` |
| `lib/screens/resource_rules_screen.dart` | `dioProvider:55`, `permissionStateProvider:182`, `isOfflineProvider:184` |
| `lib/screens/server_list_screen.dart` | `serverStateProvider:46`, `serverManagerProvider:46` |
| `lib/screens/settings/house_export_screen.dart` | `tenantSessionProvider:48`, `currentOrganizationProvider:49`, `offlineIdentityProvider:50`, `incidentAiReplyServiceProvider:51`, `permissionStateProvider:52`, `isOfflineProvider:95` |
| `lib/screens/settings_screen.dart` | `dioProvider:173`, `printServiceProvider:212`, `dataSyncServiceProvider:423`, `authProvider:635`, `isOfflineProvider:644`, `canReadOfflineProvider:644`, `offlineCacheServiceProvider:645`, `fullDumpServiceProvider:671`, `currentUserProvider:787`, `appUpdateVersionProvider:788`, `permissionStateProvider:789`, `syncQueueSummaryProvider:790`, `themeControllerProvider:797`, `pendingResidentRegistrationsCountProvider:808`, `pendingDossiersCountProvider:812`, `currentOrganizationFunctionProvider:820`, `mapShowPipesProvider:1871`, `mapUnreadShakeEnabledProvider:1890`, `myWorkLocationProvider:2025`, `installerDownloadsProvider:2219`, `windowsStoreIdProvider:2220`, `mapTileSourceProvider:3406`, `usersWithPresenceProvider:3595`, `workLocationViewerProvider:3732`, `mapShowUsersOnMapProvider:3744`, `workLocationManagerProvider:4217`, `workLocationRequestsProvider:4222`, `userServiceProvider:4980`, `usersProvider:5001`, `boilerHouseServiceProvider:5080`, `organizationServiceProvider:5594`, `currentOrganizationProvider:5595`, `mapFilterProvider:5692`, `mapDataProvider:5693` |
| `lib/screens/subsidies_screen.dart` | `dioProvider:109` |
| `lib/screens/sync_queue_screen.dart` | `syncRepositoryProvider:21`, `pendingCountsProvider:27`, `outboxActiveItemsProvider:28`, `isOfflineProvider:62`, `incidentServiceProvider:64`, `outboxActorScopeProvider:89`, `offlineOutboxRepositoryProvider:91`, `_unsyncedChangesProvider:139`, `syncQueueSummaryProvider:141`, `syncActivityProvider:146`, `outboxSyncActivityProvider:147`, `syncWorkerProvider:152`, `outboxSyncServiceProvider:153`, `canReadOfflineProvider:245`, `offlineCacheFreshnessProvider:621`, `offlineCacheServiceProvider:623`, `offlineTileWarmerProvider:624` |
| `lib/screens/tariffs_screen.dart` | `dioProvider:140` |
| `lib/screens/vpn_help_screen.dart` | `serverStateProvider:23` |
| `lib/screens/whatsapp_broadcast_screen.dart` | `permissionStateProvider:246`, `realtimeTransportProvider:253`, `isOfflineProvider:254`, `pulseReviewServiceProvider:352`, `whatsappBroadcastServiceProvider:482`, `dioProvider:791`, `whatsappDraftsProvider:846` |
| `lib/screens/whatsapp_dialog_chat_sheet.dart` | `realtimeTransportProvider:107`, `isOfflineProvider:108`, `whatsappBroadcastServiceProvider:184`, `whatsappDraftsProvider:245` |
| `lib/screens/whatsapp_draft_editor.dart` | `whatsappDraftsProvider:38`, `isOfflineProvider:220` |
| `lib/screens/work_location_settings.dart` | `offlineIdentityProvider:52`, `isOfflineProvider:53`, `workLocationServiceProvider:60`, `myWorkLocationProvider:79`, `workLocationManagerProvider:571`, `workLocationRequestsProvider:649` |

### `lib/services`

| Файл обращения | Провайдер и строка |
|---|---|
| `lib/services/account_dossier_360_service.dart` | `dioProvider:82` |
| `lib/services/accounts_bulk_service.dart` | `dioProvider:22`, `offlineBulkAccountsProvider:22` |
| `lib/services/action_log_service.dart` | `dioProvider:7` |
| `lib/services/activity_service.dart` | `dioProvider:8` |
| `lib/services/address_matcher_service.dart` | `dioProvider:16` |
| `lib/services/announcement_service.dart` | `dioProvider:110` |
| `lib/services/auth_service.dart` | `dioProvider:13`, `secureStorageServiceProvider:14`, `deviceIdServiceProvider:15` |
| `lib/services/backup_service.dart` | `dioProvider:7` |
| `lib/services/base_api_service.dart` | `serverManagerProvider:29`, `serverStateProvider:30`, `secureStorageServiceProvider:46`, `realtimeEventBusProvider:47`, `deviceIdServiceProvider:48`, `serverReachabilityProvider:51`, `tokenRefreshCoordinatorProvider:52`, `offlineCacheStoreProvider:55`, `isOfflineProvider:56`, `offlineIdentityProvider:63`, `permissionStateProvider:67`, `realtimeTransportProvider:173`, `offlineAuthVaultProvider:232` |
| `lib/services/boiler_house_service.dart` | `dioProvider:18`, `syncRepositoryProvider:19`, `deviceIdServiceProvider:20` |
| `lib/services/cashier_service.dart` | `dioProvider:12` |
| `lib/services/chat_hidden_users_service.dart` | `offlineIdentityProvider:32` |
| `lib/services/chat_read_service.dart` | `dioProvider:41`, `isOfflineProvider:42`, `unreadCountsProvider:44`, `offlineCacheStoreProvider:49`, `syncRepositoryProvider:50`, `offlineIdentityProvider:82`, `realtimeServiceProvider:85`, `realtimeEventBusProvider:86`, `chatReadServiceProvider:156` |
| `lib/services/comment_service.dart` | `dioProvider:10` |
| `lib/services/data_import_service.dart` | `dioProvider:9` |
| `lib/services/data_sync_service.dart` | `syncRepositoryProvider:42`, `realtimeServiceProvider:43`, `deviceIdServiceProvider:44`, `currentOrganizationProvider:52`, `currentUserProvider:156`, `heatingNetworkServiceProvider:340`, `offlineCacheStoreProvider:346`, `dioProvider:379`, `currentUserIdProvider:669`, `avatarCacheServiceProvider:673`, `offlineAuthVaultProvider:687`, `realtimeEventBusProvider:719`, `permissionStateProvider:990`, `boilerHouseServiceProvider:1235`, `locationServiceProvider:1237`, `incidentServiceProvider:1239`, `commentServiceProvider:1266`, `equipmentServiceProvider:1336`, `telemetryServiceProvider:1387`, `offlineCacheServiceProvider:1437`, `unreadCountsProvider:1765`, `offlineIdentityProvider:1782` |
| `lib/services/device_id_service.dart` | `secureStorageServiceProvider:10` |
| `lib/services/equipment_service.dart` | `dioProvider:24`, `syncRepositoryProvider:25`, `deviceIdServiceProvider:26`, `offlineIdentityProvider:62`, `currentOrganizationProvider:63`, `realtimeEventBusProvider:64`, `equipmentServiceProvider:77` |
| `lib/services/full_dump_service.dart` | `dioProvider:21`, `databaseProvider:22` |
| `lib/services/gis_details_service.dart` | `dioProvider:20`, `offlineIdentityProvider:26`, `gisDetailsServiceProvider:27` |
| `lib/services/gis_executor_service.dart` | `dioProvider:72`, `offlineIdentityProvider:80`, `currentOrganizationProvider:81`, `realtimeEventBusProvider:82`, `gisExecutorServiceProvider:87` |
| `lib/services/gis_pd_components.dart` | `tenantSessionProvider:145`, `currentOrganizationProvider:146`, `offlineIdentityProvider:147`, `gisPdSessionProvider:159` |
| `lib/services/gis_service.dart` | `dioProvider:22` |
| `lib/services/heating_network_service.dart` | `dioProvider:20`, `syncRepositoryProvider:21`, `deviceIdServiceProvider:22` |
| `lib/services/import_center_service.dart` | `offlineIdentityProvider:17`, `dioProvider:22`, `gisServiceProvider:23`, `accountsBulkServiceProvider:24`, `importXlsServiceProvider:25`, `dataImportServiceProvider:26`, `importCenterServiceProvider:33` |
| `lib/services/import_xls_service.dart` | `dioProvider:10` |
| `lib/services/incident_ai_reply_service.dart` | `dioProvider:24` |
| `lib/services/incident_report_service.dart` | `dioProvider:14` |
| `lib/services/incident_schedule_manager.dart` | `filteredIncidentsProvider:79`, `allIncidentsProvider:124`, `syncRepositoryProvider:222` |
| `lib/services/incident_service.dart` | `dioProvider:18`, `syncRepositoryProvider:19`, `deviceIdServiceProvider:20` |
| `lib/services/incident_whatsapp.dart` | `permissionStateProvider:53`, `dioProvider:64`, `tenantSessionProvider:118`, `currentOrganizationProvider:119`, `isOfflineProvider:124`, `realtimeEventBusProvider:129` |
| `lib/services/incident_whatsapp_delivery.dart` | `dioProvider:103`, `_lastDeliveries:104`, `currentOrganizationProvider:212`, `permissionStateProvider:214`, `isOfflineProvider:215`, `tenantSessionProvider:221`, `incidentWhatsappProvider:223`, `_deliveryPage:264` |
| `lib/services/installer_downloads.dart` | `installerMetadataClientProvider:250` |
| `lib/services/ios_updates.dart` | `iosUpdateChannelProvider:141`, `installerMetadataClientProvider:144` |
| `lib/services/legal_case_service.dart` | `dioProvider:9` |
| `lib/services/location_service.dart` | `dioProvider:27`, `syncRepositoryProvider:28`, `backgroundProcessGateProvider:30`, `isOfflineProvider:31`, `currentOrganizationFunctionProvider:35`, `canReadOfflineProvider:41`, `permissionStateProvider:45`, `offlineCacheServiceProvider:47`, `realtimeEventBusProvider:50` |
| `lib/services/management_company_service.dart` | `dioProvider:11`, `offlineCacheStoreProvider:12` |
| `lib/services/mobile_push_service.dart` | `offlineIdentityProvider:23`, `tokenRefreshCoordinatorProvider:24`, `dioProvider:39`, `deviceIdServiceProvider:40` |
| `lib/services/offline_auth_vault_service.dart` | `secureStorageServiceProvider:15` |
| `lib/services/offline_blob_store.dart` | `databaseProvider:7` |
| `lib/services/offline_cache_service.dart` | `backgroundProcessGateProvider:84`, `dioProvider:86`, `offlineCacheStoreProvider:87`, `syncRepositoryProvider:88`, `permissionStateProvider:89`, `currentUserProvider:93`, `boilerHouseServiceProvider:97`, `locationServiceProvider:100`, `heatingNetworkServiceProvider:103`, `equipmentServiceProvider:106`, `incidentServiceProvider:109` |
| `lib/services/offline_cache_store.dart` | `databaseProvider:20`, `currentOrganizationProvider:21`, `currentOrganizationFunctionProvider:22` |
| `lib/services/offline_mutation_router.dart` | `offlineOutboxRepositoryProvider:425`, `offlineCacheStoreProvider:426`, `outboxActorScopeProvider:427`, `isOfflineProvider:428`, `canEditOfflineProvider:429`, `permissionStateProvider:430` |
| `lib/services/offline_tile_warmer.dart` | `backgroundProcessGateProvider:18`, `databaseProvider:20`, `resolvedMapTileSourceProvider:21`, `isOfflineProvider:22` |
| `lib/services/organization_service.dart` | `dioProvider:9` |
| `lib/services/outbox_sync_service.dart` | `offlineOutboxRepositoryProvider:41`, `dioProvider:42`, `outboxActorScopeProvider:43`, `isOfflineProvider:44`, `serverReachabilityProvider:45`, `syncRepositoryProvider:46`, `canEditOfflineProvider:47`, `permissionStateProvider:49`, `outboxSyncServiceProvider:62` |
| `lib/services/permission_service.dart` | `dioProvider:19`, `permissionServiceProvider:125`, `offlineAuthVaultProvider:183` |
| `lib/services/pulse_review_service.dart` | `dioProvider:11`, `currentOrganizationProvider:12` |
| `lib/services/qr_payments_service.dart` | `currentOrganizationProvider:20`, `tenantSessionProvider:21`, `currentOrganizationFunctionProvider:22`, `permissionStateProvider:23`, `dioProvider:37` |
| `lib/services/realtime_service.dart` | `secureStorageServiceProvider:24`, `deviceIdServiceProvider:25`, `tokenRefreshCoordinatorProvider:26`, `backgroundProcessGateProvider:27`, `realtimeTransportProvider:31`, `serverReachabilityProvider:34` |
| `lib/services/receipt_reconcile_service.dart` | `dioProvider:9` |
| `lib/services/registry_access_service.dart` | `offlineIdentityProvider:27`, `dioProvider:28`, `registryAccessServiceProvider:35` |
| `lib/services/resident_dossier_service.dart` | `dioProvider:127`, `currentOrganizationProvider:132`, `realtimeEventBusProvider:133`, `residentDossierServiceProvider:143` |
| `lib/services/sales_registry_service.dart` | `dioProvider:14` |
| `lib/services/sber_connection_service.dart` | `currentOrganizationProvider:98`, `currentOrganizationFunctionProvider:99`, `tenantSessionProvider:100`, `permissionStateProvider:101`, `dioProvider:106`, `tokenRefreshCoordinatorProvider:107`, `sberHttpFactoryProvider:109`, `secureStorageServiceProvider:115`, `deviceIdServiceProvider:116`, `isOfflineProvider:134` |
| `lib/services/server_manager.dart` | `serverManagerProvider:355` |
| `lib/services/server_reachability_service.dart` | `serverReachabilityProvider:83`, `realtimeServiceProvider:182` |
| `lib/services/sync_service.dart` | `dioProvider:13`, `syncRepositoryProvider:14`, `dataSyncServiceProvider:15`, `deviceIdServiceProvider:16`, `realtimeServiceProvider:17` |
| `lib/services/sync_worker.dart` | `syncRepositoryProvider:35`, `incidentServiceProvider:36`, `boilerHouseServiceProvider:37`, `locationServiceProvider:38`, `managementCompanyServiceProvider:39`, `commentServiceProvider:40`, `heatingNetworkServiceProvider:41`, `equipmentServiceProvider:42`, `offlineCacheStoreProvider:43`, `dioProvider:44`, `isOfflineProvider:45`, `serverReachabilityProvider:46` |
| `lib/services/telemetry_service.dart` | `dioProvider:21`, `databaseProvider:22`, `deviceIdServiceProvider:23` |
| `lib/services/user_service.dart` | `dioProvider:20`, `usersWithPresenceProvider:254`, `usersProvider:265`, `authServiceProvider:287`, `offlineIdentityProvider:288`, `tokenRefreshCoordinatorProvider:289`, `serverReachabilityProvider:299`, `currentOrganizationFunctionProvider:314`, `offlineAuthVaultProvider:319`, `offlineCacheStoreProvider:325`, `currentUserProvider:347` |
| `lib/services/whatsapp_broadcast_service.dart` | `dioProvider:898` |
| `lib/services/whatsapp_drafts.dart` | `offlineIdentityProvider:11`, `permissionStateProvider:12`, `offlineCacheStoreProvider:19` |
| `lib/services/windows_notification_service.dart` | `wnsPushServiceProvider:32`, `backgroundProcessGateProvider:34` |
| `lib/services/wns_push_service.dart` | `dioProvider:14`, `deviceIdServiceProvider:15` |
| `lib/services/work_location_service.dart` | `dioProvider:104`, `deviceIdServiceProvider:105`, `offlineIdentityProvider:106` |
| `lib/services/write_receipt.dart` | `offlineOutboxRepositoryProvider:32`, `outboxActorScopeProvider:33`, `isOfflineProvider:34`, `canEditOfflineProvider:35` |

### `lib/utils`

| Файл обращения | Провайдер и строка |
|---|---|
| `lib/utils/chat_resilience.dart` | `offlineIdentityProvider:84`, `currentOrganizationProvider:85`, `tenantSessionProvider:87` |
| `lib/utils/realtime_screen_mixin.dart` | `realtimeEventBusProvider:22` |

### `lib/widgets`

| Файл обращения | Провайдер и строка |
|---|---|
| `lib/widgets/account_phone_dialog.dart` | `whatsappBroadcastServiceProvider:116` |
| `lib/widgets/ai_report_sheet.dart` | `aiAllOrganizationsProvider:172`, `aiGlobalCatalogProvider:175`, `tenantSessionProvider:206`, `currentOrganizationProvider:210`, `currentOrganizationFunctionProvider:211`, `offlineIdentityProvider:212`, `incidentAiReplyServiceProvider:213`, `permissionStateProvider:214`, `isOfflineProvider:391`, `aiCatalogProvider:545`, `dioProvider:635` |
| `lib/widgets/boiler_house/boiler_house_detail_sheet.dart` | `equipmentServiceProvider:157`, `mapDataProvider:244`, `permissionStateProvider:245`, `boilerPhotosProvider:257`, `boilerHouseEquipmentSummaryProvider:268`, `telemetryOverviewProvider:272`, `registryMapProvider:310`, `syncRepositoryProvider:819` |
| `lib/widgets/boiler_house/digital_twin/boiler_live_telemetry_banner.dart` | `telemetryOverviewProvider:62` |
| `lib/widgets/boiler_house/digital_twin/ios_telemetry_trend_sheet.dart` | `telemetryServiceProvider:160`, `boilerDigitalTwinProvider:357` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart` | `boilerDigitalTwinProvider:170`, `telemetryServiceProvider:300` |
| `lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart` | `telemetryServiceProvider:107`, `telemetryAlertsProvider:194`, `incidentVerificationsSummaryProvider:1311` |
| `lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart` | `telemetryServiceProvider:141` |
| `lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart` | `telemetryServiceProvider:179`, `telemetryAlertsProvider:408` |
| `lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart` | `telemetryServiceProvider:112` |
| `lib/widgets/boiler_house/digital_twin/twin_object_detail_dialog.dart` | `equipmentServiceProvider:106`, `boilerDigitalTwinProvider:214` |
| `lib/widgets/boiler_house_form_dialog.dart` | `realtimeEventBusProvider:89`, `boilerHouseServiceProvider:205`, `isOfflineProvider:220`, `syncRepositoryProvider:361`, `writeAccessProvider:420`, `canEditOfflineProvider:499`, `usersProvider:855`, `boilerPhotosProvider:942` |
| `lib/widgets/cashier_financial_guard.dart` | `outboxActorScopeProvider:66`, `offlineOutboxRepositoryProvider:67`, `outboxSyncServiceProvider:115` |
| `lib/widgets/charge_breakdown.dart` | `dioProvider:158` |
| `lib/widgets/connectivity_banner.dart` | `outboxSyncActivityProvider:101`, `syncActivityProvider:109`, `effectiveConnectionStatusProvider:117`, `outboxSummaryProvider:128`, `pendingCountsProvider:129`, `canEditOfflineProvider:161`, `serverReachabilityProvider:331` |
| `lib/widgets/create_user_sheet.dart` | `userServiceProvider:836`, `usersWithPresenceProvider:851`, `realtimeEventBusProvider:1115` |
| `lib/widgets/debt_backfill_dialog.dart` | `isOfflineProvider:191`, `offlineCacheStoreProvider:203`, `dioProvider:217` |
| `lib/widgets/equipment/component_replace_dialog.dart` | `equipmentServiceProvider:210` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart` | `equipmentServiceProvider:155`, `boilerHouseEquipmentSummaryProvider:186`, `permissionStateProvider:455` |
| `lib/widgets/equipment/incident_equipment_defect_picker.dart` | `equipmentServiceProvider:159`, `boilerHouseEquipmentSummaryProvider:409` |
| `lib/widgets/equipment/incident_equipment_defects_card.dart` | `equipmentServiceProvider:64`, `boilerHouseEquipmentSummaryProvider:80` |
| `lib/widgets/gis_appeal_sync.dart` | `_pendingBriefsProvider:26`, `tenantSessionProvider:33`, `offlineIdentityProvider:34`, `currentOrganizationProvider:35`, `isOfflineProvider:36`, `permissionStateProvider:38`, `realtimeServiceProvider:47`, `dataSyncServiceProvider:57` |
| `lib/widgets/gis_appeals_actions.dart` | `gisServiceProvider:456` |
| `lib/widgets/gis_payment_docs_actions.dart` | `gisServiceProvider:379`, `gisPdComponentsProvider:380` |
| `lib/widgets/gis_pd_components.dart` | `gisPdComponentsProvider:42`, `gisPdSessionProvider:94`, `gisPdPickerProvider:117`, `gisServiceProvider:120` |
| `lib/widgets/gis_preflight_card.dart` | `offlineIdentityProvider:53`, `currentOrganizationProvider:54`, `tenantSessionProvider:55`, `realtimeEventBusProvider:59`, `gisServiceProvider:78`, `gisPdComponentsProvider:80` |
| `lib/widgets/heating_network/network_node_sheet.dart` | `syncRepositoryProvider:106`, `realtimeEventBusProvider:110`, `heatingNetworkServiceProvider:265`, `isOfflineProvider:302` |
| `lib/widgets/heating_network/pipe_segment_sheet.dart` | `syncRepositoryProvider:157`, `realtimeEventBusProvider:161`, `isOfflineProvider:368`, `heatingNetworkServiceProvider:370` |
| `lib/widgets/house_detail/house_detail_sheet.dart` | `realtimeEventBusProvider:112`, `locationServiceProvider:272`, `mapDataProvider:363`, `registryMapProvider:369`, `currentOrganizationFunctionProvider:481`, `usersMapProvider:515`, `permissionStateProvider:522`, `isOfflineProvider:531` |
| `lib/widgets/house_detail/house_incidents_card.dart` | `usersMapProvider:116`, `currentOrganizationFunctionProvider:589` |
| `lib/widgets/house_detail/house_incidents_pdf_sheet.dart` | `permissionStateProvider:167`, `registryMapProvider:174` |
| `lib/widgets/house_detail/house_media_docs.dart` | `locationServiceProvider:124`, `syncRepositoryProvider:203`, `housePhotosProvider:238`, `permissionStateProvider:243`, `realtimeEventBusProvider:625`, `dioProvider:649` |
| `lib/widgets/house_footprint_dialog.dart` | `boilerHouseServiceProvider:43`, `isOfflineProvider:99` |
| `lib/widgets/house_form_dialog.dart` | `realtimeEventBusProvider:273`, `gisDetailsServiceProvider:278`, `dioProvider:749`, `locationServiceProvider:1085`, `currentOrganizationFunctionProvider:1097`, `permissionStateProvider:1124`, `writeAccessProvider:1144`, `isOfflineProvider:1161`, `registryMapProvider:1180`, `canEditOfflineProvider:1306`, `syncRepositoryProvider:1452`, `usersProvider:3679` |
| `lib/widgets/house_incident_form_dialog.dart` | `incidentFormControllerProvider:49`, `currentOrganizationFunctionProvider:50`, `usersProvider:70`, `permissionStateProvider:146`, `mapDataProvider:155`, `usersWithPresenceProvider:915` |
| `lib/widgets/house_kind_filter.dart` | `houseKindCountsProvider:108` |
| `lib/widgets/house_selection_dialog.dart` | `locationServiceProvider:537`, `currentOrganizationFunctionProvider:590`, `offlineCacheStoreProvider:591` |
| `lib/widgets/house_work_plans_screen.dart` | `dioProvider:187` |
| `lib/widgets/house_work_reports_screen.dart` | `dioProvider:231` |
| `lib/widgets/house_works_screen.dart` | `dioProvider:181` |
| `lib/widgets/incident_ai_controls.dart` | `permissionStateProvider:164`, `currentOrganizationProvider:168`, `offlineIdentityProvider:169`, `incidentAiReplyServiceProvider:170`, `isOfflineProvider:220` |
| `lib/widgets/incident_ai_dictation.dart` | `incidentDictationProvider:82` |
| `lib/widgets/incident_ai_reply.dart` | `isOfflineProvider:112`, `offlineIdentityProvider:127`, `currentOrganizationProvider:128`, `incidentAiReplyServiceProvider:129`, `permissionStateProvider:143` |
| `lib/widgets/incident_card_settings_sheet.dart` | `incidentCardSettingsProvider:19`, `currentOrganizationFunctionProvider:21` |
| `lib/widgets/incident_detail/appeal_brief_button.dart` | `isOfflineProvider:70`, `permissionStateProvider:71`, `offlineIdentityProvider:75`, `currentOrganizationProvider:76`, `syncRepositoryProvider:128`, `incidentAiReplyServiceProvider:130`, `tenantSessionProvider:220` |
| `lib/widgets/incident_detail/boiler_house_info_card.dart` | `boilerHouseEquipmentSummaryProvider:100` |
| `lib/widgets/incident_detail/chat_attachment.dart` | `commentServiceProvider:87`, `offlineBlobStoreProvider:93` |
| `lib/widgets/incident_detail/chat_attachment_picker.dart` | `pulseRecorderFactory:447` |
| `lib/widgets/incident_detail/gis_appeal_card.dart` | `realtimeEventBusProvider:86`, `permissionStateProvider:318`, `isOfflineProvider:328`, `incidentServiceProvider:338`, `canEditOfflineProvider:455`, `syncRepositoryProvider:521`, `gisExecutorsProvider:1625` |
| `lib/widgets/incident_detail/gis_pretrial_panel.dart` | `offlineIdentityProvider:32`, `realtimeEventBusProvider:35`, `incidentServiceProvider:53`, `isOfflineProvider:144`, `_previewProvider:147`, `permissionStateProvider:689` |
| `lib/widgets/incident_detail/incident_activity_card.dart` | `incidentActivityFeedProvider:29`, `usersMapProvider:32` |
| `lib/widgets/incident_detail/incident_attachments_card.dart` | `realtimeEventBusProvider:79`, `dioProvider:132`, `permissionStateProvider:284`, `incidentServiceProvider:287` |
| `lib/widgets/incident_detail/incident_chat_card.dart` | `incidentChatProvider:84`, `currentUserIdProvider:85`, `permissionStateProvider:86`, `isOfflineProvider:234`, `chatFreshnessProvider:236`, `chatHiddenUsersProvider:640`, `commentServiceProvider:1532`, `usersMapProvider:1838` |
| `lib/widgets/incident_detail/incident_header_card.dart` | `usersMapProvider:72` |
| `lib/widgets/incident_detail/incident_photos_card.dart` | `incidentServiceProvider:133`, `syncRepositoryProvider:134`, `isOfflineProvider:135`, `canEditOfflineProvider:136`, `permissionStateProvider:137`, `writeAccessProvider:185` |
| `lib/widgets/incident_detail/incident_whatsapp.dart` | `currentOrganizationProvider:42`, `permissionStateProvider:43`, `isOfflineProvider:47`, `tenantSessionProvider:53`, `incidentWhatsappProvider:55`, `whatsappBroadcastServiceProvider:903`, `_groups:1072`, `_dialogs:1098` |
| `lib/widgets/incident_filter_sheet.dart` | `incidentFilterProvider:17`, `currentOrganizationFunctionProvider:19`, `allIncidentsProvider:358` |
| `lib/widgets/incident_print_sheet.dart` | `permissionStateProvider:43`, `currentOrganizationFunctionProvider:110`, `isOfflineProvider:130`, `syncRepositoryProvider:136`, `commentServiceProvider:139`, `usersMapProvider:150`, `printServiceProvider:178`, `incidentPdfSaveProvider:190` |
| `lib/widgets/ios_update_panel.dart` | `iosOpenUpdateProvider:23`, `iosReleaseProvider:41`, `iosUpdateChannelProvider:74` |
| `lib/widgets/legal_case_sheet.dart` | `realtimeEventBusProvider:188`, `legalCaseServiceProvider:422`, `permissionStateProvider:946` |
| `lib/widgets/live_billing_form.dart` | `dioProvider:65`, `realtimeEventBusProvider:70` |
| `lib/widgets/live_conflict_guard.dart` | `dioProvider:128` |
| `lib/widgets/logout_confirm.dart` | `pendingCountsProvider:11`, `outboxSummaryProvider:12` |
| `lib/widgets/management_company_selection_dialog.dart` | `dioProvider:54` |
| `lib/widgets/map_house_rows.dart` | `registryMapProvider:14`, `permissionStateProvider:185`, `isOfflineProvider:192` |
| `lib/widgets/merged_map_house.dart` | `mapDataProvider:18`, `locationServiceProvider:25` |
| `lib/widgets/meters/meter_form_sheet.dart` | `meterServiceProvider:494` |
| `lib/widgets/meters/meter_gis_exchange_sheet.dart` | `meterServiceProvider:226` |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart` | `meterServiceProvider:131` |
| `lib/widgets/meters/meter_reading_sheet.dart` | `meterServiceProvider:144` |
| `lib/widgets/meters/meter_settings_dialog.dart` | `meterServiceProvider:113` |
| `lib/widgets/native_update_panel.dart` | `iosUpdateChannelProvider:78`, `installerSupportedProvider:87`, `installerDownloadsProvider:89`, `installActionProvider:209` |
| `lib/widgets/offline_guard.dart` | `isOfflineProvider:58` |
| `lib/widgets/offline_photo_image.dart` | `offlineBlobStoreProvider:18`, `dioProvider:19`, `_photoBytes:93` |
| `lib/widgets/paged_house_list.dart` | `locationServiceProvider:112`, `canFetchHousesProvider:161` |
| `lib/widgets/paged_incident_houses.dart` | `dioProvider:127`, `incidentFormControllerProvider:138` |
| `lib/widgets/pending_conflict_dialog.dart` | `syncRepositoryProvider:18`, `dioProvider:49`, `offlineOutboxRepositoryProvider:160`, `outboxSyncServiceProvider:234` |
| `lib/widgets/pending_photo_image.dart` | `offlineBlobStoreProvider:7`, `_pendingPhoto:18` |
| `lib/widgets/permission_gate.dart` | `permissionStateProvider:48` |
| `lib/widgets/printer_selector_bar.dart` | `printServiceProvider:38` |
| `lib/widgets/pulse_query/result_actions.dart` | `incidentAiReplyServiceProvider:107`, `permissionStateProvider:169` |
| `lib/widgets/pulse_search/results.dart` | `permissionStateProvider:434`, `currentOrganizationFunctionProvider:537` |
| `lib/widgets/pulse_search/workspace.dart` | `dioProvider:60`, `permissionStateProvider:64` |
| `lib/widgets/pulse_table_export.dart` | `permissionStateProvider:73` |
| `lib/widgets/pulse_voice_input.dart` | `dioProvider:81`, `pulseRecorderFactory:96` |
| `lib/widgets/receipt_reconcile_sheet.dart` | `realtimeEventBusProvider:478`, `receiptReconcileServiceProvider:560`, `permissionStateProvider:1041` |
| `lib/widgets/resident_form_sheet.dart` | `realtimeEventBusProvider:170`, `dioProvider:205` |
| `lib/widgets/resilient_ui.dart` | `outboxSummaryProvider:107` |
| `lib/widgets/sync_center_sheet.dart` | `syncRepositoryProvider:17`, `outboxActorScopeProvider:50`, `offlineOutboxRepositoryProvider:51`, `syncWorkerProvider:57`, `outboxSyncServiceProvider:59`, `outboxActiveItemsProvider:256`, `_syncCenterPendingChangesProvider:257`, `outboxSummaryProvider:258`, `pendingCountsProvider:259`, `isOfflineProvider:260`, `outboxSyncActivityProvider:261`, `syncActivityProvider:262` |
| `lib/widgets/sync_status_badge.dart` | `pendingCountsProvider:16` |
| `lib/widgets/user_profile_sheet.dart` | `usersWithPresenceProvider:18` |
| `lib/widgets/web_update_panel.dart` | `openWebUpdateProvider:40`, `webVersionProvider:56`, `appUpdateVersionProvider:57` |
| `lib/widgets/websocket_diagnostics_sheet.dart` | `realtimeServiceProvider:261`, `realtimeEventBusProvider:275`, `syncRepositoryProvider:298`, `isOfflineProvider:312`, `dioProvider:313`, `realtimeTransportProvider:544`, `usersWithPresenceProvider:981` |
| `lib/widgets/whatsapp_audio.dart` | `currentOrganizationProvider:37`, `tenantSessionProvider:38`, `isOfflineProvider:140`, `_focus:144`, `whatsappBroadcastServiceProvider:180`, `whatsappAudioPlayerFactory:199` |
| `lib/widgets/whatsapp_director_settings.dart` | `permissionStateProvider:24`, `tenantSessionProvider:25`, `isOfflineProvider:28`, `whatsappBroadcastServiceProvider:40`, `currentOrganizationProvider:41` |
| `lib/widgets/whatsapp_groups_widgets.dart` | `permissionStateProvider:642`, `whatsappBroadcastServiceProvider:657` |
| `lib/widgets/whatsapp_subscription_link.dart` | `permissionStateProvider:40`, `isOfflineProvider:44`, `currentOrganizationProvider:47`, `_sharingOrg:75` |
| `lib/widgets/windows_notification_banner.dart` | `windowsNotificationServiceProvider:13` |
| `lib/widgets/windows_notification_settings_panel.dart` | `windowsNotificationServiceProvider:62`, `realtimeServiceProvider:63` |
| `lib/widgets/work_location_result.dart` | `workLocationViewerProvider:30`, `usersWithPresenceProvider:31`, `workLocationRequestsProvider:42`, `resolvedMapTileSourceProvider:278` |
