# Этап 1. Сервисы и репозитории

[Карта сервисов](01_services.md) · [Регистрация и потребители](01_services_di.md) · [Вызовы клиентов](01_services_clients.md)

Все 129 файлов `lib/services/` и 6 файлов `lib/repositories/`. Группировка по основной роли файла. В списках типов также приведены модели ответов, исключения и внутренние реализации, определённые рядом с сервисами.

Строки после имён относятся к файлу в заголовке. Для каждой реализации показаны точки входа и до двух входящих директив из разных разделов. Знак `?` у директивы обозначает условную ветвь. У частей библиотеки указан родитель через `part`. Ссылки Riverpod ведут к первому вызову доступа для каждого имени в этом файле. Перечень методов служит указателем, конструкторы и вспомогательные члены классов выборочно опущены.

## Репозитории и проекции (6)

### `lib/repositories/sync_repository.dart`

Снимки, курсоры, изменения PendingChanges, потоки обращений, чата и карты, локальные записи сетей и оборудования.

- Riverpod `syncRepositoryProvider:28`
- Класс `SnapshotLoader:50` → `invalidate:66`, `run:72`
- Класс `SyncRepository:134` → `openingMap:147`, `beginMapLoad:149`, `hasInstalledSnapshot:159`, `forgetSnapshot:162`, `snapshotVersion:174`, `invalidateSnapshot:175`, `applySnapshotIfCurrent:179`, `transaction:189`, `pendingIds:191`, `removeCachedEquipment:199`, `cachedEquipmentBoilers:210`, `applyAppealBrief:233`
  - `upsertIncidents:266`, `commentFromRow:479`, `saveConfirmedComment:521`, `upsertComments:527`, `installChatSnapshot:573`, `installEquipmentSnapshot:610`, `trackActiveChat:655`, `cachedChats:669`, `replaceChatHistory:682`, `getMaxCommentId:702`, `chatHistoryCursor:713`, `appendChatHistory:722`
  - `saveChatSyncedAt:732`, `getChatSyncedAt:748`, `deleteComment:759`, `chatChanges:780`, `commentRowsForIncident:784`, `commentsForIncident:789`, `watchComments:792`, `upsertIncidentPhotos:807`, `watchAllIncidents:838`, `watchIncidentById:962`, `saveIncidentOffline:1017`, `acknowledgeIncident:1115`
  - `resolveIncidentRepairOffline:1131`, `newTempId:1151`, `updateIncidentOffline:1173`, `deleteIncidentOffline:1363`, `addCommentOffline:1416`, `discardOfflineComment:1447`, `replaceOfflineComment:1462`, `savePhotoOffline:1471`, `savePhotoBytesOffline:1488`, `photoBlobs:1516`, `deleteIncidentPhotoOffline:1518`, `getPhotoBytes:1531`
  - `acknowledgePhotoBytes:1533`, `discardOfflinePhoto:1542`, `pendingPhotoPaths:1574`, `resolveTemporaryId:1591`, `eligibleFootprintRequests:1643`, `acceptBuildingNetworkVersions:1717`, `applyBuildingFootprint:1787`, `upsertBoilerHouses:1943`, `watchAllBoilerHouses:1986`, `clearSavedLocations:1998`, `clearAllCachedData:2010`, `clearAllDomainCacheTables:2024`
  - `saveLocationEditOffline:2080`, `upsertSavedLocations:2100`, `applyLocationPagesIfCurrent:2109`, `fillMissingRegistryNumbers:2164`, `deduplicateSavedLocations:2316`, `saveMapDirectory:2338`, `refreshLocalMapDirectory:2379`, `watchMapDirectory:2395`, `watchAllLocations:2408`, `priorityFor:2447`, `encodePayload:2467`, `decodePayload:2470`
  - `enqueueChange:2488`, `inserts:2517`, `getPendingChanges:2525`, `claimPending:2537`, `updatePendingStatus:2563`, `getPendingChangeById:2583`, `deletePendingChange:2588`, `cancelPendingChange:2594`, `clearPendingQueue:2628`, `purgeSyncedChanges:2651`, `retryPendingChange:2659`, `retryAllFailed:2668`
  - `resetStuckSyncing:2709`, `watchUnsyncedChanges:2715`, `watchPendingCounts:2725`, `rebasePending:2741`, `markPendingConflict:2758`, `incidentBaseVersion:2771`, `mergeIntoPendingCreate:2780`, `dropPendingFor:2810`, `remapPendingEntityId:2821`, `replayGeneration:2847`, `resetReplay:2851`, `getSyncCursor:2862`
  - `updateSyncCursor:2869`, `deleteIncident:2886`, `reconcileIncidents:2900`, `reconcileBoilerHouses:2924`, `reconcileSavedLocations:2952`, `deleteBoilerHouse:2984`, `deleteBoilerHouseCascade:2991`, `deleteSavedLocation:3029`, `getIncidentsForLocation:3040`, `detachLocationFromIncidents:3064`, `deleteIncidentPhoto:3068`, `upsertLocationPhotos:3089`
  - `upsertBoilerPhotos:3126`, `replaceBoilerPhotos:3140`, `watchHousePhotos:3152`, `watchBoilerPhotos:3167`, `deleteLocationPhoto:3182`, `deleteBoilerPhoto:3186`, `updateAutoResolveOnFinish:3516`, `touchIncidentForRefresh:3526`, `watchActiveNetworkNodes:3538`, `watchActivePipeSegments:3546`, `getActiveNetworkNodes:3554`, `getActivePipeSegments:3561`
  - `getPendingHeatingNetworkChanges:3574`, `upsertServerNetworkGraph:3611`, `upsertSingleServerNetworkNode:3695`, `deleteServerNetworkNodeById:3707`, `upsertSingleServerPipeSegment:3713`, `deleteServerPipeSegmentById:3746`, `activeSegment:3752`, `networkVersions:3765`, `networkBatchVersions:3769`, `saveLocalNetworkMutation:3786`, `splitSegmentOffline:3960`, `applyServerSplitResult:4158`
  - `reconcileBatchSyncResult:4238`, `queueNetworkPhotoUpload:4386`, `getPipeInspectionsLocal:4416`, `cachedInspectionSegments:4440`, `upsertServerPipeInspections:4446`, `upsertSinglePipeInspection:4493`, `savePipeInspectionOffline:4503`, `getPendingPipeInspections:4547`, `markPipeInspectionSynced:4556`, `deletePipeInspectionByBackendId:4573`, `deletePipeInspectionByLocalUuid:4579`, `getPipeSegmentBackendIdByUuid:4631`
  - `getNetworkNodeBackendIdByUuid:4638`, `hasPendingHeatingNetworkBatch:4645`, `getPendingNetworkPhotos:4655`, `markNetworkPhotoSynced:4661`
- Расширение `IncidentsCompanionExtension:4893` → `insertCompanionFromResponse:4894`
- Расширение `SyncRepositoryEquipmentExtension:4997` → `getUnitsForBoilerHouse:5002`, `getComponentsForBoilerHouse:5017`, `computeOfflineBoilerHouseSummary:5034`, `getOfflineUnitDetail:5104`, `cachedEquipmentDetails:5142`, `upsertBoilerHouseEquipmentSummary:5172`, `upsertUnitDetail:5203`, `upsertSingleEquipmentUnit:5231`, `deleteEquipmentUnitByBackendId:5239`, `upsertSingleEquipmentComponent:5246`, `deleteEquipmentComponentByBackendId:5254`, `upsertSingleEquipmentDocument:5260`
  - `deleteEquipmentDocumentByBackendId:5267`, `upsertSingleEquipmentChangeLog:5273`, `saveEquipmentUnitOffline:5280`, `saveEquipmentComponentOffline:5288`, `updateEquipmentUnitOffline:5297`, `deleteEquipmentUnitOffline:5319`, `updateEquipmentComponentOffline:5333`, `deleteEquipmentComponentOffline:5355`, `getPendingEquipmentChanges:5390`, `applyEquipmentBatchSyncResult:5417`, `getEquipmentUnitBackendIdByUuid:5545`, `getEquipmentComponentBackendIdByUuid:5552`
  - `hasPendingEquipmentBatch:5559`
- Типы `SnapshotSuperseded:40`
- Доступ к провайдерам `databaseProvider:29`, `currentOrganizationFunctionProvider:32`
- Подключение из `import` `lib/main.dart:63`, `import` `lib/providers/chat_providers.dart:15`

### `lib/repositories/offline_outbox_repository.dart`

Операции OfflineOutbox в контексте организации и пользователя, вложения, резервирование, повторы и наблюдение за очередью.

- Riverpod `outboxActorScopeProvider:81`, `offlineOutboxRepositoryProvider:87`, `outboxActiveItemsProvider:92`, `outboxSummaryProvider:102`, `outboxDocItemsProvider:112`, `outboxChatItemsProvider:124`
- Класс `OutboxOperationType:27` → `isMutation:43`, `isCashierOperation:44`, `isChatOperation:45`
- Класс `OutboxSummary:49` → `unsynced:65`, `hasProblems:66`, `isEmpty:67`
- Класс `OfflineOutboxRepository:140` → `blobs:146`, `staging:147`, `transaction:148`, `reserveForeground:180`, `discardRefused:196`, `finishForeground:202`, `enqueue:209`, `inserts:264`, `watchImportChecks:268`, `watchActiveItems:277`, `watchActiveItemsForDoc:291`, `watchActiveChatItemsForIncident:308`
  - `activeChatItems:316`, `watchSummary:333`, `getDuePending:380`, `dependencyRank:411`, `getUnsyncedForOrganization:420`, `hasUnsyncedForOrganization:439`, `getById:452`, `resetStuckSyncing:458`, `claim:468`, `markSyncing:476`, `markSynced:485`, `markPendingRetry:496`
  - `markFailedNeedsReview:513`, `retryItem:530`, `retryAllFailed:556`, `deleteItem:585`, `pendingChatAttachmentPaths:615`, `decodePayload:630`
- Типы `OutboxStatus:17`, `OutboxActorScope:71`
- Доступ к провайдерам `currentOrganizationProvider:82`, `currentUserProvider:83`, `databaseProvider:88`, `offlineOutboxRepositoryProvider:93`, `outboxActorScopeProvider:94`
- Подключение из `import` `lib/main.dart:62`, `import` `lib/providers/chat_providers.dart:14`

### `lib/repositories/outbox_projection.dart`

Подстановка идентификаторов, применение и отмена проекций OfflineOutbox, пересчёт кассы.

- Расширение `OutboxProjection:63` → `writePayload:64`, `resolveOutboxId:72`, `rebaseCashier:171`, `isBlocked:187`, `acceptMutation:203`, `undoProjection:319`
- Функции `unresolvedOutboxIds:29`
- Подключение из `part` `lib/repositories/offline_outbox_repository.dart:14`

### `lib/repositories/building_photo_projection.dart`

Локальное чтение и запись проекции фотографий зданий.

- Класс `BuildingPhotoProjection:7` → `handles:10`, `get:17`, `write:46`
- Подключение из `import` `lib/services/offline_mutation_router.dart:11`, `import` `lib/repositories/offline_outbox_repository.dart:7`

### `lib/repositories/offline_accounts.dart`

Создание, редактирование и удаление лицевых счетов без сети.

- Riverpod `offlineAccountsProvider:6`
- Класс `OfflineAccounts:21` → `create:28`, `update:55`, `delete:75`
- Доступ к провайдерам `syncRepositoryProvider:8`, `offlineCacheStoreProvider:9`
- Подключение из `import` `lib/screens/account_form_screen.dart:13`, `import` `lib/repositories/offline_bulk_accounts.dart:11`

### `lib/repositories/offline_bulk_accounts.dart`

Пакетное формирование лицевых счетов без сети.

- Riverpod `offlineBulkAccountsProvider:13`
- Класс `OfflineBulkAccounts:26` → `generate:66`
- Доступ к провайдерам `offlineCacheStoreProvider:15`, `offlineAccountsProvider:16`, `permissionStateProvider:18`, `canEditOfflineProvider:19`, `isOfflineProvider:20`
- Подключение из `import` `lib/services/accounts_bulk_service.dart:10`

## Сеть и сеанс (18)

### `lib/services/server_manager.dart`

Список серверов, выбор и проверка соединения, поток активной конфигурации.

- Riverpod `serverManagerProvider:346`, `serverStateProvider:354`
- Класс `ServerEntry:18` → `normalizeURL:33`, `displayURL:55`, `wsBaseUrl:67`
- Класс `ServerManagerState:107` → `activeServer:116`, `currentBaseUrl:124`, `currentWsBaseUrl:131`
- Класс `ServerManagerNotifier:153` → `state:163`, `stateStream:167`, `init:184`, `addServer:223`, `deleteServer:247`, `selectServer:265`, `updateServer:278`, `checkConnection:294`
- Доступ к провайдерам `serverManagerProvider:355`
- Подключение из `import` `lib/main.dart:34`, `import` `lib/finance/advances/expense.dart:7`

### `lib/services/server_reachability_service.dart`

Пробы сервера и VPN, реакция на смену сетевого интерфейса и возврат приложения.

- Riverpod `serverReachabilityProvider:76`, `connectionStatusProvider:82`
- Класс `ServerReachabilityNotifier:98` → `onHttpProbeSucceeded:148`, `onInterfaceTransition:152`, `hasNetworkInterface:154`, `build:157`, `handleConnectivityChanged:229`, `isReachable:271`, `connectionStatus:273`, `recordSuccessFast:287`, `reportSuccess:307`, `reportReconnecting:312`, `reportFailure:326`, `probeOnAppResume:340`
  - `probeNow:361`, `probeStartupFast:368`
- Типы `ConnectionStatus:59`, `ServerReachability:74`
- Функции `probeVpnServer:11`, `_pingOnce:44`
- Доступ к провайдерам `serverReachabilityProvider:83`, `realtimeServiceProvider:182`
- Подключение из `import` `lib/main.dart:54`, `import` `lib/providers/auth_providers.dart:21`

### `lib/services/base_api_service.dart`

Сборка общего Dio, отслеживание доступности, обновление токенов и обработка авторизации.

- Riverpod `dioProvider:27`, `tokenRefreshCoordinatorProvider:230`
- Класс `ReachabilityInterceptor:181` → `onResponse:187`, `onError:195`
- Класс `TokenRefreshCoordinator:244` → `generation:257`, `active:258`, `invalidateSession:260`, `prepareLogin:266`, `activateSession:271`, `rejectSession:279`, `isAccessTokenExpiringSoon:301`, `refreshToken:332`
- Класс `AuthInterceptor:445` → `onRequest:543`, `onResponse:597`, `onError:605`
- Типы `TokenRefreshResult:212`
- Доступ к провайдерам `serverManagerProvider:29`, `serverStateProvider:30`, `secureStorageServiceProvider:46`, `realtimeEventBusProvider:47`, `deviceIdServiceProvider:48`, `serverReachabilityProvider:51`, `tokenRefreshCoordinatorProvider:52`, `offlineCacheStoreProvider:55`, `isOfflineProvider:56`, `offlineIdentityProvider:63`, `permissionStateProvider:67`, `realtimeTransportProvider:173`, `offlineAuthVaultProvider:232`
- Подключение из `import` `lib/main.dart:29`, `import` `lib/providers/auth_providers.dart:15`

### `lib/services/request_trace.dart`

Идентификатор запроса и ссылка на ошибку сервера.

- Класс `RequestTraceInterceptor:8` → `onRequest:10`
- Функции `serverErrorWithReference:20`
- Подключение из `import` `lib/screens/account_form_screen.dart:19`, `import` `lib/utils/error_message_mapper.dart:2`

### `lib/services/retry_interceptor.dart`

Повтор запросов Dio и проверка ключа идемпотентности.

- Класс `RetryInterceptor:30` → `hasIdempotencyKey:60`, `canRetryRequest:71`, `isRetryableError:85`, `onError:152`
- Подключение из `import` `lib/finance/finance_api.dart:24`, `import` `lib/management_registry/registry_service.dart:15`

### `lib/services/write_receipt.dart`

Подтверждение записи через перехватчик запросов и ответов.

- Класс `WriteReceiptInterceptor:18` → `onRequest:47`, `confirm:132`, `onResponse:156`, `onError:165`
- Доступ к провайдерам `offlineOutboxRepositoryProvider:32`, `outboxActorScopeProvider:33`, `isOfflineProvider:34`, `canEditOfflineProvider:35`
- Подключение из `import` `lib/services/base_api_service.dart:15`

### `lib/services/snapshot_pagination.dart`

Чтение снимка и страниц справочника по курсору.

- Класс `SnapshotCursor:38` → `parameters:46`, `advance:53`
- Функции `readSnapshotPage:13`, `readServerSnapshot:76`, `readDirectoryRows:115`
- Подключение из `import` `lib/screens/import_center/import_center_screen.dart:17`, `import` `lib/widgets/management_company_selection_dialog.dart:4`

### `lib/services/device_id_service.dart`

Идентификатор и свойства устройства.

- Riverpod `deviceIdServiceProvider:9`
- Класс `DeviceIdService:54` → `getDeviceId:62`, `getDeviceInfo:91`
- Типы `DeviceInfoData:22`
- Доступ к провайдерам `secureStorageServiceProvider:10`
- Подключение из `import` `lib/screens/profile_screen.dart:14`, `import` `lib/services/auth_service.dart:5`

### `lib/services/secure_storage_service.dart`

Доступ к защищённому хранилищу, токенам, ключам интеграций и согласию на ИИ.

- Riverpod `secureStorageServiceProvider:52`
- Класс `AddressMatcherApiCredentials:20` → `hasDaDataKey:39`, `hasLlmKey:40`, `hasLlmBaseUrl:41`, `hasLlmModel:42`
- Класс `SecureStorageService:56` → `synchronized:74`, `readRaw:84`, `writeRaw:94`, `deleteRaw:104`, `saveAccessToken:182`, `getAccessToken:186`, `saveRefreshToken:190`, `getRefreshToken:194`, `clearAuthData:202`, `clearEverything:210`, `deleteAccessToken:223`, `deleteRefreshToken:227`
  - `saveDeviceId:231`, `getDeviceId:235`, `readSecret:240`, `writeSecret:242`, `deleteSecret:244`, `saveAddressMatcherCredentials:248`, `getAddressMatcherCredentials:271`, `saveAddressMatcherDaDataCredentials:294`, `clearAddressMatcherDaDataKeys:318`, `saveAddressMatcherLlmCredentials:326`, `clearAddressMatcherLlmKey:348`, `clearAddressMatcherCredentials:352`
  - `getAiDataConsent:372`, `setAiDataConsent:377`, `clearAiDataConsents:386`
- Данные `appSecureStorage:46`
- Подключение из `import` `lib/main.dart:52`, `import` `lib/providers/auth_providers.dart:19`

### `lib/services/saved_credentials_service.dart`

Список сохранённых данных для входа.

- Riverpod `savedCredentialsServiceProvider:89`
- Класс `SavedCredential:5` → `displayLabel:11`
- Класс `SavedCredentialsService:36` → `getAll:39`, `save:52`, `delete:64`, `deleteAll:71`, `find:75`
- Подключение из `import` `lib/screens/account_deletion_screen.dart:6`

### `lib/services/auth_service.dart`

Вход, текущий пользователь и выход.

- Riverpod `authServiceProvider:12`
- Класс `AuthService:19` → `login:26`, `getCurrentUser:79`, `logout:84`
- Доступ к провайдерам `dioProvider:13`, `secureStorageServiceProvider:14`, `deviceIdServiceProvider:15`
- Подключение из `import` `lib/providers/auth_providers.dart:8`, `import` `lib/services/user_service.dart:10`

### `lib/services/offline_auth_vault_service.dart`

Сохранение данных онлайн-входа и проверка входа без сети.

- Riverpod `offlineAuthVaultProvider:14`
- Класс `OfflineAuthVaultService:172` → `normalizeServerUrl:189`, `entryKey:192`, `hashPassword:201`, `saveOnlineLogin:259`, `updateUserProfile:302`, `updatePermissions:325`, `updateTokens:344`, `removeActiveEntry:366`, `verifyOfflineLogin:377`
- Типы `OfflineLoginStatus:23`, `OfflineLoginResult:30`, `OfflineAuthVaultEntry:65`
- Доступ к провайдерам `secureStorageServiceProvider:15`
- Подключение из `import` `lib/providers/auth_providers.dart:18`, `import` `lib/services/base_api_service.dart:11`

### `lib/services/tenant_service.dart`

Выбор организации, её функции и поколение сеанса.

- Riverpod `currentOrganizationProvider:169`, `currentOrganizationFunctionProvider:185`, `tenantSessionProvider:191`
- Класс `TenantService:26` → `sessionGeneration:37`, `currentOrganizationId:43`, `currentOrganizationFunction:46`, `isSuperadmin:52`, `restore:56`, `setOrganization:79`, `setOrganizationFunction:116`, `clear:128`, `belongsToCurrentOrg:140`
- Класс `CurrentOrganization:160` → `build:162`, `set:166`
- Класс `CurrentOrganizationFunction:176` → `build:178`, `set:180`
- Подключение из `import` `lib/main.dart:68`, `import` `lib/providers/action_log_providers.dart:6`

### `lib/services/permission_service.dart`

Снимок прав, серверная загрузка, локальная копия и изменения прав.

- Riverpod `permissionServiceProvider:17`, `permissionStateProvider:25`
- Класс `PermissionSnapshot:34` → `hasPermission:56`, `canReviewQrPayments:59`, `hasReportAccess:64`, `canSearchAiRecords:69`, `canSearchLegacyAiRecords:75`
- Класс `PermissionStateNotifier:97` → `build:103`, `restoreCached:139`, `ensureLoaded:145`, `restoreSnapshot:159`, `loadFromServer:169`, `applyDelta:199`, `clear:228`
- Класс `PermissionService:255` → `loadFromServer:268`, `saveToCache:315`, `loadCachedPermissions:332`, `clearCache:360`
- Доступ к провайдерам `dioProvider:19`, `permissionServiceProvider:125`, `offlineAuthVaultProvider:183`
- Подключение из `import` `lib/main.dart:53`, `import` `lib/providers/ai_analytics_provider.dart:7`

### `lib/services/user_cache_service.dart`

Предзагрузка профиля и проверка локального доступа.

- Класс `UserCacheService:21` → `current:23`, `preload:26`, `saveUser:37`, `getCachedUser:49`, `getSavedAt:64`, `clear:74`, `canUseOfflineRead:84`, `hasOfflineAccess:87`
- Подключение из `import` `lib/main.dart:56`, `import` `lib/providers/auth_providers.dart:27`

### `lib/services/user_service.dart`

Учётные записи, фото, статусы, пароли, активность и геопозиции.

- Riverpod `userServiceProvider:19`, `usersProvider:253`, `usersMapProvider:264`, `currentUserProvider:286`, `currentUserIdProvider:346`
- Класс `UserService:24` → `getAllUsers:29`, `uploadAvatar:38`, `uploadAvatarBytes:54`, `deleteAvatar:70`, `registerUser:77`, `updateUserByAdmin:109`, `changeUserPasswordByAdmin:150`, `changeMyPassword:160`, `deleteMyAccount:172`, `deactivateUser:183`, `activateUser:188`, `blockUser:193`
  - `unblockUser:198`, `deleteUser:203`, `getActiveUserLocations:208`, `getLatestUserLocation:219`, `pingUserLocation:227`, `getUserActivity:235`
- Доступ к провайдерам `dioProvider:20`, `usersWithPresenceProvider:254`, `usersProvider:265`, `authServiceProvider:287`, `offlineIdentityProvider:288`, `tokenRefreshCoordinatorProvider:289`, `serverReachabilityProvider:299`, `currentOrganizationFunctionProvider:314`, `offlineAuthVaultProvider:319`, `offlineCacheStoreProvider:325`, `currentUserProvider:347`
- Подключение из `import` `lib/main.dart:55`, `import` `lib/providers/auth_providers.dart:28`

### `lib/services/avatar_cache_service.dart`

Адрес аватара, удаление и очистка кэша изображений.

- Riverpod `avatarCacheServiceProvider:8`
- Класс `AvatarCacheService:12` → `buildAvatarUrl:15`, `invalidateAvatar:24`, `clearAll:30`
- Подключение из `import` `lib/providers/user_presence_provider.dart:6`, `import` `lib/screens/profile_screen.dart:17`

### `lib/services/organization_service.dart`

Организации и функция текущей организации.

- Riverpod `organizationServiceProvider:8`
- Класс `OrganizationService:17` → `getAll:22`, `getCurrent:32`, `updateCurrentFunction:37`, `getOne:49`, `create:54`, `update:59`
- Доступ к провайдерам `dioProvider:9`
- Подключение из `import` `lib/providers/organization_providers.dart:5`, `import` `lib/screens/organization_form_screen.dart:10`

## События, синхронизация и фоновые процессы (12)

### `lib/services/background_process_gate.dart`

Режим фоновой работы, смена поколения и обработчики приостановки.

- Riverpod `backgroundProcessGateProvider:21`
- Класс `BackgroundProcessGate:42` → `mode:54`, `generation:56`, `isBackgroundWorkAllowed:59`, `modeChanges:62`, `isGenerationCurrent:65`, `registerPauseHook:71`, `unregisterPauseHook:76`, `transitionTo:81`
- Типы `BackgroundProcessMode:6`
- Подключение из `import` `lib/main.dart:40`, `import` `lib/providers/auth_providers.dart:14`

### `lib/services/realtime_service.dart`

Подключение WebSocket, повторное подключение, подтверждения и тематические потоки событий.

- Riverpod `realtimeServiceProvider:22`
- Класс `RealtimeService:49` → `messages:81`, `onReconnect:86`, `onForceLogout:91`, `onPermissionUpdate:96`, `onChatRead:100`, `onDesktopNotification:103`, `onLocationPolicyChanged:106`, `onBoilerTelemetry:110`, `onBoilerTelemetryAlert:114`, `incomingEventsCount:128`, `ackedMessagesCount:129`, `ackBatchesCount:130`
  - `lastEventAt:131`, `onDiagnosticsChanged:132`, `connectionState:152`, `isConnected:154`, `pauseForGate:200`, `nudgedReconnect:222`, `handleNetworkInterfaceTransition:279`, `reconnectNow:307`, `connect:412`, `ackMessage:550`, `sendSwitchOrganization:579`, `disconnect:801`
  - `sendLastPong:885`
- Доступ к провайдерам `secureStorageServiceProvider:24`, `deviceIdServiceProvider:25`, `tokenRefreshCoordinatorProvider:26`, `backgroundProcessGateProvider:27`, `realtimeTransportProvider:31`, `serverReachabilityProvider:34`
- Подключение из `import` `lib/main.dart:41`, `import` `lib/providers/activity_providers.dart:5`

### `lib/services/realtime_transport.dart`

Повторное получение событий, подтверждения, диагностика и адаптер маршрутизации запросов Dio.

- Riverpod `realtimeTransportProvider:31`
- Класс `ReplayDiagnostics:67` → `phase:74`, `issue:75`, `received:76`, `applied:77`, `acknowledged:78`, `retries:79`, `lastReceived:80`, `lastApplied:81`, `lastApplyTime:82`
- Класс `RealtimeTransport:100` → `replayActive:124`, `canRoute:126`, `bind:129`, `open:134`, `switchOrganization:145`, `detach:151`, `handle:169`, `resume:238`, `request:400`
- Класс `RealtimeAdapter:424` → `fetch:443`, `close:559`
- Типы `ReplayPhase:39`, `ReplayIssue:52`
- Подключение из `import` `lib/finance/finance_api.dart:23`, `import` `lib/screens/whatsapp_broadcast_screen.dart:19`

### `lib/services/realtime_cursor.dart`

Хранение позиции потока через SharedPreferences.

- Функции `readCursor:3`, `saveCursor:6`
- Подключение из `import` `lib/services/realtime_transport.dart:13`

### `lib/services/realtime_cursor_web.dart`

Позиция потока для вкладки через sessionStorage и память.

- Функции `readCursor:7`, `saveCursor:16`
- Подключение из `import?` `lib/services/realtime_transport.dart:14`

### `lib/services/realtime_event_bus.dart`

Публикация доменных событий и подписки по сущностям.

- Riverpod `realtimeEventBusProvider:396`
- Перечисление `RealtimeAction:13` → `parse:24`
- Класс `RealtimeDomainEvent:80` → `isSystemReload:132`, `isBulkReload:135`, `matchesEntity:139`, `affectsId:150`
- Класс `RealtimeEventBus:265` → `all:274`, `remoteEvents:277`, `appEvents:280`, `fireAppEvent:282`, `publishForRemoteReaders:289`, `publish:295`, `onEntity:302`, `onEntitiesCoalesced:336`
- Типы `AppEvent:5`
- Подключение из `import` `lib/providers/action_log_providers.dart:5`, `import` `lib/management_registry/gis_report_screen.dart:13`

### `lib/services/realtime_scopes.dart`

Соответствие областей событий путям HTTP, идентификаторам и объединение обновлений.

- Класс `RealtimeRefreshPool:139` → `run:147`, `each:168`
- Функции `realtimeHttpPrefixes:42`, `realtimePointScope:118`, `realtimePointIds:131`
- Подключение из `import` `lib/services/data_sync_service.dart:20`

### `lib/services/data_sync_service.dart`

Применение событий и изменений по областям, пакетная обработка и перезагрузка данных.

- Riverpod `dataSyncServiceProvider:40`
- Класс `_SyncOrder:64` → `run:74`
- Класс `DataSyncService:92` → `lastWSActionLogId:106`, `recoveryRequests:108`, `onBatchApplied:138`, `enterBatchMode:142`, `exitBatchMode:149`, `syncCursorFromHttp:166`, `start:172`, `stop:216`, `processAction:231`, `applyCommittedScopes:976`, `performSystemReload:1057`
- Доступ к провайдерам `syncRepositoryProvider:42`, `realtimeServiceProvider:43`, `deviceIdServiceProvider:44`, `currentOrganizationProvider:52`, `currentUserProvider:156`, `heatingNetworkServiceProvider:340`, `offlineCacheStoreProvider:346`, `dioProvider:379`, `currentUserIdProvider:669`, `avatarCacheServiceProvider:673`, `offlineAuthVaultProvider:687`, `realtimeEventBusProvider:719`, `permissionStateProvider:990`, `boilerHouseServiceProvider:1235`, `locationServiceProvider:1237`, `incidentServiceProvider:1239`, `commentServiceProvider:1266`, `equipmentServiceProvider:1336`, `telemetryServiceProvider:1387`, `offlineCacheServiceProvider:1437`, `unreadCountsProvider:1765`, `offlineIdentityProvider:1782`
- Подключение из `import` `lib/main.dart:42`, `import` `lib/screens/backups_screen.dart:11`

### `lib/services/sync_service.dart`

Инкрементальная загрузка и проверка пропусков в журнале действий.

- Riverpod `syncServiceProvider:12`
- Класс `SyncService:28` → `start:50`, `incrementalSync:70`, `checkAndFillGap:201`
- Доступ к провайдерам `dioProvider:13`, `syncRepositoryProvider:14`, `dataSyncServiceProvider:15`, `deviceIdServiceProvider:16`, `realtimeServiceProvider:17`
- Подключение из `import` `lib/main.dart:43`, `import` `lib/screens/backups_screen.dart:14`

### `lib/services/sync_worker.dart`

Фоновая отправка PendingChanges с учётом зависимостей и повторов.

- Riverpod `syncWorkerProvider:33`
- Класс `SyncWorker:80` → `whenIdle:113`, `interruptedByNetwork:114`, `activity:148`, `start:150`, `stop:179`, `syncNow:202`, `syncPending:204`, `dependencyRank:285`, `sortByDependencyOrder:318`, `backoffFor:331`, `resolveIncidentEquipmentRefs:624`
- Типы `SyncActivity:55`, `_DependencyNotReady:66`, `_Outcome:1118`
- Доступ к провайдерам `syncRepositoryProvider:35`, `incidentServiceProvider:36`, `boilerHouseServiceProvider:37`, `locationServiceProvider:38`, `managementCompanyServiceProvider:39`, `commentServiceProvider:40`, `heatingNetworkServiceProvider:41`, `equipmentServiceProvider:42`, `offlineCacheStoreProvider:43`, `dioProvider:44`, `isOfflineProvider:45`, `serverReachabilityProvider:46`
- Подключение из `import` `lib/main.dart:37`, `import` `lib/providers/network_editor_controller.dart:27`

### `lib/services/outbox_sync_service.dart`

Фоновая отправка OfflineOutbox и поток состояния отправителя.

- Riverpod `outboxSyncServiceProvider:39`, `outboxSyncActivityProvider:61`
- Класс `OutboxSyncService:74` → `whenIdle:95`, `interruptedByNetwork:96`, `activity:119`, `start:121`, `stop:143`, `syncNow:165`, `syncPending:169`
- Типы `OutboxSyncActivity:27`, `_OutboxOutcome:663`
- Доступ к провайдерам `offlineOutboxRepositoryProvider:41`, `dioProvider:42`, `outboxActorScopeProvider:43`, `isOfflineProvider:44`, `serverReachabilityProvider:45`, `syncRepositoryProvider:46`, `canEditOfflineProvider:47`, `permissionStateProvider:49`, `outboxSyncServiceProvider:62`
- Подключение из `import` `lib/main.dart:39`, `import` `lib/providers/chat_providers.dart:17`

### `lib/services/reconnect_sync.dart`

Последовательный запуск двух отправителей после восстановления связи.

- Функции `syncAfterReconnect:9`
- Подключение из `import` `lib/main.dart:38`, `import` `lib/screens/sync_queue_screen.dart:14`

## Локальные данные, файлы и отчёты (19)

### `lib/services/offline_cache_interceptor.dart`

Перехват запросов и ответов, чтение HTTP-кэша и построение локальных ответов.

- Класс `OfflineCacheInterceptor:38` → `onRequest:82`, `onResponse:187`, `onError:211`, `lookup:277`, `normalizePath:384`, `normalizedQuery:399`, `cacheKey:409`
- Класс `OfflineResolver:432` → `sectionForPath:442`, `resolve:462`, `absorb:686`, `buildFallbackDocDetails:775`, `accountRecords:906`, `paymentDocRecords:916`, `idRecords:926`
- Подключение из `import` `lib/finance/finance_api.dart:21`, `import` `lib/management_registry/registry_service.dart:13`

### `lib/services/offline_cache_store.dart`

Хранилище HTTP-ответов, коллекций, ревизий, снимков справочников и признаков прогрева.

- Riverpod `offlineCacheStoreProvider:18`
- Класс `OfflineCacheStore:168` → `database:170`, `houseOffBalanceSql:180`, `documentOffBalanceSql:196`, `version:205`, `saveIfCurrent:207`, `warmSection:214`, `parentFor:225`, `pendingAccountIds:274`, `invalidateAllHttp:288`, `purgeRevoked:296`, `checkAccess:343`, `invalidateRecords:364`
  - `putHttp:393`, `getHttp:411`, `invalidateHttpByPathPrefix:422`, `invalidateHttpPrefixes:425`, `watchRecords:438`, `pruneHttp:447`, `putRecords:471`, `publishStaged:493`, `discardStaged:509`, `replaceRecords:515`, `pendingMutationIds:543`, `pendingCashierOperations:558`
  - `cashierOperations:589`, `installedProjections:625`, `matchesRevision:663`, `saveRevision:672`, `mergeRecord:680`, `deleteRecord:698`, `getRecord:704`, `getRecords:711`, `whatsappDeliveriesForMonth:725`, `countServerRecords:736`, `knownCollections:768`, `staleDocumentAccounts:794`
  - `replaceKeys:819`, `updateCompanyLabels:848`, `hasCollection:863`, `collectionSavedAt:875`, `getDefaultOrgRequisites:888`, `addressSearchSql:905`, `hasSavedLocations:1038`, `activeHouseOptions:1045`, `distinctHouseKinds:1082`, `houseKindCondition:1090`, `locationResponse:1143`, `getSavedLocationsAsApiJson:1243`
  - `getBoilerHousesAsApiJson:1323`, `markWarmed:1354`, `warmedAt:1362`, `watchWarmedAt:1369`, `ensureOwner:1378`, `clearAll:1406`
- Типы `OfflineCollections:27`, `OfflineRecord:151`
- Доступ к провайдерам `databaseProvider:20`, `currentOrganizationProvider:21`, `currentOrganizationFunctionProvider:22`
- Подключение из `import` `lib/providers/auth_providers.dart:25`, `import` `lib/management_registry/map_registry.dart:10`

### `lib/services/offline_cache_service.dart`

Загрузка исходного набора данных, обновление коллекций и изменений по домам.

- Riverpod `offlineCacheServiceProvider:83`, `offlineCacheFreshnessProvider:122`
- Класс `OfflineWarmProgress:59` → `fraction:80`
- Класс `OfflineCacheService:133` → `cancel:199`, `warmCache:216`, `isRunning:238`, `warmResilientEssentials:438`, `recordSmallLocationSnapshot:544`, `tryRefreshLocationDelta:593`, `warmLocations:608`, `refreshKnownCollections:1365`
- Типы `_IncompleteLocationDelta:44`, `_BootstrapDownload:50`
- Доступ к провайдерам `backgroundProcessGateProvider:84`, `dioProvider:86`, `offlineCacheStoreProvider:87`, `syncRepositoryProvider:88`, `permissionStateProvider:89`, `currentUserProvider:93`, `boilerHouseServiceProvider:97`, `locationServiceProvider:100`, `heatingNetworkServiceProvider:103`, `equipmentServiceProvider:106`, `incidentServiceProvider:109`
- Подключение из `import` `lib/main.dart:58`, `import` `lib/screens/settings_screen.dart:29`

### `lib/services/offline_resolver_domains.dart`

Чтение и пополнение локальных данных по маршрутам предметных областей.

- Класс `OfflineResolverDomains:20` → `resolve:222`, `applyPenalties:573`, `absorb:607`, `accountsInScope:673`, `paymentDocuments:790`
- Подключение из `import` `lib/screens/gis_screen.dart:13`, `import` `lib/services/local_report_exports.dart:13`

### `lib/services/offline_mutation_router.dart`

Сопоставление путей записи с локальными операциями и перехват запросов.

- Класс `_Route:30` → `isList:47`, `match:131`
- Класс `OfflineMutationInterceptor:399` → `onRequest:516`, `onError:591`
- Доступ к провайдерам `offlineOutboxRepositoryProvider:425`, `offlineCacheStoreProvider:426`, `outboxActorScopeProvider:427`, `isOfflineProvider:428`, `canEditOfflineProvider:429`, `permissionStateProvider:430`
- Подключение из `import` `lib/screens/import_center/import_center_screen.dart:11`, `import` `lib/services/base_api_service.dart:14`

### `lib/services/offline_blob_store.dart`

Сохранение и чтение двоичных данных.

- Riverpod `offlineBlobStoreProvider:6`
- Класс `OfflineBlobStore:21` → `put:41`, `get:80`, `delete:106`, `clearCache:113`
- Типы `OfflineBlob:10`
- Доступ к провайдерам `databaseProvider:7`
- Подключение из `import` `lib/repositories/offline_outbox_repository.dart:8`, `import` `lib/widgets/incident_detail/chat_attachment.dart:11`

### `lib/services/offline_file_staging_service.dart`

Разбор FormData, подготовка вложений к отправке и восстановление содержимого.

- Класс `OfflineFileStagingService:9` → `stage:14`, `restore:43`, `discard:69`
- Подключение из `import` `lib/repositories/offline_outbox_repository.dart:10`

### `lib/services/offline_media_cache.dart`

Адреса и кэш загруженных фотографий.

- Функции `applicationPhotoUrl:11`, `cacheUploadedMedia:40`
- Подключение из `import` `lib/widgets/offline_photo_image.dart:9`, `import` `lib/services/boiler_house_service.dart:12`

### `lib/services/offline_document_files.dart`

Метаданные и локальные файлы домов, жителей, обращений и судебных дел.

- Класс `OfflineDocumentFiles:13` → `mime:23`, `describe:35`, `pending:61`, `cacheUpload:136`
- Подключение из `import` `lib/services/offline_mutation_router.dart:17`

### `lib/services/offline_tile_warmer.dart`

Выбор координат и предварительная загрузка тайлов вокруг объектов.

- Riverpod `offlineTileWarmerProvider:17`
- Класс `OfflineTileWarmer:64` → `isRunning:96`, `cancel:100`, `warmAroundObjects:116`, `tileUrl:215`, `lonToX:226`, `latToY:228`, `tilesFor:238`
- Типы `TileWarmProgress:34`, `TileXYZ:44`
- Доступ к провайдерам `backgroundProcessGateProvider:18`, `databaseProvider:20`, `resolvedMapTileSourceProvider:21`, `isOfflineProvider:22`
- Подключение из `import` `lib/main.dart:59`, `import` `lib/screens/sync_queue_screen.dart:11`

### `lib/services/offline_billing.dart`

Предварительный расчёт начислений и постановка в очередь.

- Класс `OfflineBilling:13` → `revision:21`, `preview:35`, `blocksBilling:186`, `enqueue:191`
- Подключение из `import` `lib/screens/offline_billing_dialog.dart:7`, `import` `lib/services/offline_cache_service.dart:15`

### `lib/services/offline_billing_history.dart`

Периоды и оценка по локальной истории начислений.

- Класс `OfflineBillingHistory:11` → `periods:25`, `estimate:121`
- Подключение из `import` `lib/widgets/debt_backfill_dialog.dart:6`, `import` `lib/services/offline_resolver_domains.dart:10`

### `lib/services/offline_whatsapp.dart`

Локальные ответы для поддерживаемых путей WhatsApp.

- Класс `OfflineWhatsapp:9` → `supports:11`, `resolve:38`
- Подключение из `import` `lib/services/offline_cache_interceptor.dart:7`

### `lib/services/local_reports_engine.dart`

Расчёт локальных отчётов по данным кэша.

- Класс `LocalReportsEngine:53` → `resolve:100`
- Подключение из `import` `lib/services/local_report_exports.dart:11`

### `lib/services/local_report_queries.dart`

Чтение архива и документов для локальных отчётов.

- Функции `_archiveIndex:5`, `_reportDocuments:52`
- Подключение из `part` `lib/services/local_reports_engine.dart:10`

### `lib/services/local_benefit_summary.dart`

Сводка льгот для локального расчёта.

- Функции `_benefitSummary:3`
- Подключение из `part` `lib/services/local_reports_engine.dart:9`

### `lib/services/local_incident_reports.dart`

Отчёты по локальным обращениям и затронутым домам.

- Функции `localIncidentReport:5`
- Подключение из `import` `lib/services/local_reports_engine.dart:6`

### `lib/services/local_report_exports.dart`

Формирование файлов локальных отчётов, в том числе PDF.

- Функции `localReportExport:23`, `_incidentPdf:301`, `_documentPdf:383`
- Подключение из `import` `lib/services/offline_cache_interceptor.dart:8`

### `lib/services/local_address_compare.dart`

Чтение адресной таблицы, сопоставление и экспорт результата на устройстве.

- Класс `AddressTable:8` → `accountNumbers:92`, `addresses:99`
- Расширение `LocalMatchLabel:358` → `label:359`
- Типы `AddressMatch:346`
- Функции `readAddressTable:135`, `compareLocalAddresses:560`, `exportLocalMatches:620`
- Подключение из `import` `lib/screens/local_address_compare_screen.dart:9`

## Дома, организации и технические объекты (10)

### `lib/services/location_service.dart`

Карта, справочник домов, фотографии, перемещение и операции с лицевыми счетами.

- Riverpod `locationServiceProvider:26`
- Класс `LocationService:73` → `invalidateAllLocationsCache:108`, `countSavedLocations:147`, `houseKindCounts:166`, `directoryCounts:200`, `refreshMapLocations:288`, `getAllSavedLocations:346`, `mapHousePage:373`, `searchHouses:421`, `getSavedLocation:456`, `getSavedLocationByUUID:470`, `createSavedLocation:475`, `updateSavedLocation:515`
  - `detectLocationBuildingFootprint:543`, `assignBoilerHouse:561`, `setOffBalance:585`, `deleteSavedLocation:608`, `bulkDeleteLocations:638`, `deleteUnlinkedLocations:681`, `transferAccounts:710`, `mergeLocations:725`, `uploadLocationPhoto:742`, `uploadLocationPhotoBytes:749`, `deleteLocationPhoto:781`, `countAccounts:793`
  - `lookupAccount:801`, `getAccounts:816`, `getAccount:825`, `createAccount:830`, `updateAccount:835`, `deleteAccount:852`, `batchCreateSavedLocations:861`
- Доступ к провайдерам `dioProvider:27`, `syncRepositoryProvider:28`, `backgroundProcessGateProvider:30`, `isOfflineProvider:31`, `currentOrganizationFunctionProvider:35`, `canReadOfflineProvider:41`, `permissionStateProvider:45`, `offlineCacheServiceProvider:47`, `realtimeEventBusProvider:50`
- Подключение из `import` `lib/main.dart:51`, `import` `lib/providers/house_directory_providers.dart:5`

### `lib/services/management_company_service.dart`

Список и карточки управляющих компаний.

- Riverpod `managementCompanyServiceProvider:10`
- Класс `ManagementCompanyService:15` → `countManagementCompanies:22`, `getAllManagementCompanies:27`, `getManagementCompany:50`, `createManagementCompany:55`, `updateManagementCompany:61`, `deleteManagementCompany:78`
- Доступ к провайдерам `dioProvider:11`, `offlineCacheStoreProvider:12`
- Подключение из `import` `lib/providers/management_company_providers.dart:6`, `import` `lib/screens/management_company_detail_screen.dart:8`

### `lib/services/registry_access_service.dart`

Просмотр и изменение прав реестра управления.

- Riverpod `registryAccessServiceProvider:26`, `registryAccessSummaryProvider:31`
- Класс `RegistryAccessService:39` → `summary:51`, `read:59`, `change:67`
- Функции `registryStatusLabel:20`, `registryAccessError:77`
- Доступ к провайдерам `offlineIdentityProvider:27`, `dioProvider:28`, `registryAccessServiceProvider:35`
- Подключение из `import` `lib/screens/organization_form_screen.dart:11`

### `lib/services/sales_registry_service.dart`

Источники реестра сбыта, дома, помещения и выгрузка.

- Riverpod `salesRegistryServiceProvider:13`
- Класс `RegistrySource:21` → `hasMissing:39`
- Класс `SalesRegistryService:86` → `sources:110`, `read:123`, `download:143`
- Типы `SalesEntity:17`, `SalesScope:19`, `SalesFilter:44`, `SalesRow:65`
- Доступ к провайдерам `dioProvider:14`
- Подключение из `import` `lib/screens/reports/sales_registry_screen.dart:15`

### `lib/services/address_matcher_service.dart`

Сеансы сравнения адресов, решения по строкам, обогащение, правила и XLSX.

- Riverpod `addressMatcherServiceProvider:15`
- Класс `AddressMatcherService:25` → `getTemplatesAndServerSummary:35`, `uploadFile:42`, `inspectTemplate:72`, `previewServerDb:82`, `startComparison:100`, `rerunSession:118`, `listSessions:131`, `getSessionStatus:144`, `cancelSession:159`, `reclassify:163`, `getItems:183`, `patchRow:207`
  - `bulkUpdateRows:236`, `requeryRow:255`, `decideItem:268`, `undoDecision:290`, `redoDecision:296`, `searchReference:302`, `searchReferencePage:313`, `getUnmatchedReference:332`, `estimateEnrichment:376`, `getLlmStatus:411`, `testLlmConnection:416`, `testDaDataConnection:433`
  - `startEnrichment:451`, `getExportSchema:499`, `attachServerDbToSession:508`, `exportXlsxWithConfigBytes:517`, `exportXlsxWithConfig:541`, `exportXlsxBytes:558`, `exportXlsx:591`, `getRules:614`, `upsertAbbreviation:621`, `deleteAbbreviation:633`, `deleteStreetRule:639`
- Типы `PulseScopeNotConfirmed:20`
- Доступ к провайдерам `dioProvider:16`
- Подключение из `import` `lib/screens/address_compare_screen.dart:18`

### `lib/services/boiler_house_service.dart`

Котельные, назначение ответственных, снимки и контуры зданий.

- Riverpod `boilerHouseServiceProvider:17`
- Класс `BoilerHouseService:24` → `invalidateAllBoilerHousesCache:43`, `countBoilerHouses:65`, `getAllBoilerHouses:70`, `getBoilerHouse:86`, `createBoilerHouse:100`, `updateBoilerHouse:133`, `deleteBoilerHouse:159`, `reassignManager:174`, `getBoilerHousePhotos:189`, `uploadBoilerHousePhoto:203`, `uploadBoilerHousePhotoBytes:217`, `deleteBoilerHousePhoto:250`
  - `detectBuildingFootprintsBatch:268`, `detectBuildingFootprintAt:315`, `detectBoilerHouseBuildingFootprint:390`
- Типы `FootprintRequest:409`, `BuildingFootprintDetectionResult:426`, `ReassignManagerResult:455`
- Доступ к провайдерам `dioProvider:18`, `syncRepositoryProvider:19`, `deviceIdServiceProvider:20`
- Подключение из `import` `lib/main.dart:49`, `import` `lib/providers/map_providers.dart:14`

### `lib/services/equipment_service.dart`

Паспорта, агрегаты, компоненты, документы и пакетная синхронизация оборудования.

- Riverpod `equipmentServiceProvider:23`, `boilerHouseEquipmentSummaryProvider:60`
- Класс `EquipmentService:81` → `resolveMediaUrl:100`, `getBoilerHouseSummary:157`, `downloadBoilerHousePassportXlsx:182`, `getUnitDetail:194`, `createUnit:234`, `updateUnit:259`, `deleteUnit:293`, `createComponent:317`, `updateComponent:346`, `deleteComponent:381`, `replaceComponent:402`, `updateSchematicPin:467`
  - `uploadUnitDocumentBytes:496`, `setPrimarySchematic:529`, `deleteDocument:548`, `markDefectRepaired:564`, `batchSync:610`
- Функции `affectsBoilerHouse:32`, `affectsEquipmentUnit:49`
- Доступ к провайдерам `dioProvider:24`, `syncRepositoryProvider:25`, `deviceIdServiceProvider:26`, `offlineIdentityProvider:62`, `currentOrganizationProvider:63`, `realtimeEventBusProvider:64`, `equipmentServiceProvider:77`
- Подключение из `import` `lib/providers/boiler_digital_twin_provider.dart:13`, `import` `lib/screens/digital_twin_pilot_kpi_screen.dart:24`

### `lib/services/heating_network_service.dart`

Узлы, участки, осмотры, ремонты, анализ и выгрузки теплосети.

- Riverpod `heatingNetworkServiceProvider:19`
- Класс `HeatingNetworkService:28` → `invalidateCache:41`, `fetchFullNetwork:86`, `batchSync:150`, `updateNode:195`, `updateSegment:220`, `splitSegment:246`, `getDownstreamImpact:291`, `listTemporaryRepairs:310`, `resolveTemporaryRepair:329`, `getEmergencySegmentsAnalytics:352`, `getSegmentIncidentsHistory:373`, `listNodePhotos:394`
  - `listSegmentPhotos:410`, `uploadNodePhotoBytes:418`, `uploadSegmentPhotoBytes:438`, `deletePhoto:456`, `listSegmentInspections:470`, `createSegmentInspection:497`, `deleteSegmentInspection:517`, `getSummary1Tep:532`, `downloadSummary1TepXlsxBytes:540`, `downloadGeoJsonBytes:549`, `downloadKmlBytes:564`, `downloadSegmentWorkOrderPdfBytes:579`
  - `getNetworkHeatLoads:587`
- Доступ к провайдерам `dioProvider:20`, `syncRepositoryProvider:21`, `deviceIdServiceProvider:22`
- Подключение из `import` `lib/providers/incident_form_controller.dart:10`, `import` `lib/screens/incident_reports_screen.dart:17`

### `lib/services/telemetry_service.dart`

Телеметрия, двойник, устройства, сценарии, события, обслуживание и отчёты.

- Riverpod `telemetryServiceProvider:20`
- Класс `TelemetryService:27` → `ingestEndpointAbsoluteUrl:34`, `cacheLatestLocally:40`, `clearCachedLatest:65`, `getCachedLatest:112`, `getCachedOverview:117`, `fetchOverview:121`, `fetchComparison:141`, `fetchScenarios:152`, `fetchDigitalTwin:166`, `submitManualMeasurement:190`, `runScenario:205`, `fetchTrendsWithMeta:239`
  - `fetchTrends:262`, `fetchEvents:275`, `fetchEventsJournal:294`, `downloadEventsJournalXlsx:324`, `acknowledgeEvent:349`, `escalateEvent:365`, `createIncidentFromEvent:379`, `updateConfig:404`, `fetchDevices:419`, `createDevice:430`, `revokeDevice:447`, `fetchEfficiencyReport:457`
  - `updateEfficiencyBenchmarks:476`, `downloadEfficiencyXlsx:491`, `fetchEfficiencySummary:509`, `fetchMaintenanceOverview:533`, `createMaintenanceTask:544`, `completeMaintenanceTask:575`, `fetchBoilerHouseAppeals:596`, `fetchIncidentTelemetryVerification:613`, `verifyIncidentTelemetry:625`, `fetchIncidentVerificationsSummary:643`, `updateAppealTelemetryDecision:655`, `fetchCommissioning:680`
  - `updateCommissioning:689`, `fetchDataQuality:710`, `sendTestPacket:719`, `fetchPilotKpi:728`, `downloadPilotKpiXlsx:744`, `downloadPilotKpiPdf:759`
- Доступ к провайдерам `dioProvider:21`, `databaseProvider:22`, `deviceIdServiceProvider:23`
- Подключение из `import` `lib/providers/boiler_digital_twin_provider.dart:16`, `import` `lib/screens/boiler_houses_comparison_screen.dart:25`

### `lib/services/meter_service.dart`

Приборы учёта, показания, поверка, баланс и обмен с ГИС.

- Класс `MeterService:90` → `listLocations:114`, `pickerLocations:123`, `listLocationAccounts:153`, `listMeters:177`, `getMeter:219`, `listMeterAuditLogs:225`, `getByAccount:245`, `getStats:258`, `getVerificationDue:263`, `getCatalog:283`, `getSettings:288`, `updateSettings:293`
  - `createMeter:307`, `updateMeter:319`, `deleteMeter:334`, `verifyMeter:338`, `archiveMeter:359`, `restoreMeter:381`, `replaceMeter:392`, `listValues:407`, `addValue:433`, `previewValue:474`, `cancelValue:506`, `getBulkSheet:517`
  - `saveBulkValues:533`, `getBalance:558`, `validateGis:574`, `exportGisInfo:596`, `exportGisReadingsIpu:613`, `exportGisReadingsOdpu:634`, `downloadGisBlank:655`, `saveExportToDevice:698`, `importGis:707`, `listGisBatches:733`, `listGisManualActions:753`, `listGisTemplates:769`
- Типы `MeterApiError:22`
- Функции `extractMeterError:38`, `parseContentDispositionFilename:73`
- Подключение из `import` `lib/providers/meter_providers.dart:9`, `import` `lib/screens/cashier_detail/cashier_meters_card.dart:15`

## Обращения, коммуникации и журнал (15)

### `lib/services/incident_service.dart`

Обращения, массовые операции, файлы, привязка счёта и досудебная работа ГИС.

- Riverpod `incidentServiceProvider:17`
- Класс `IncidentService:26` → `getAllIncidents:36`, `getIncident:65`, `createIncident:93`, `updateIncident:117`, `getGisPretrialPreview:173`, `searchGisPretrialAccounts:185`, `downloadGisPretrialPdfPreview:198`, `downloadGisPretrialAttachment:207`, `linkIncidentAccount:261`, `confirmGisPretrial:273`, `resumeIncident:316`, `deleteIncident:345`
  - `batchUpdateIncidents:365`, `batchCreateIncidents:378`, `uploadIncidentPhoto:391`, `uploadIncidentPhotoBytes:399`, `deleteIncidentPhoto:455`
- Доступ к провайдерам `dioProvider:18`, `syncRepositoryProvider:19`, `deviceIdServiceProvider:20`
- Подключение из `import` `lib/main.dart:50`, `import` `lib/providers/incident_form_controller.dart:11`

### `lib/services/incident_schedule_manager.dart`

Таймеры начала и завершения обращений и контроль сроков ГИС.

- Riverpod `gisDeadlinePassedProvider:18`, `incidentScheduleManagerProvider:235`
- Класс `IncidentScheduleManager:30` → `updateSchedule:47`
- Доступ к провайдерам `filteredIncidentsProvider:79`, `allIncidentsProvider:124`, `syncRepositoryProvider:222`
- Подключение из `import` `lib/screens/incident_detail_screen.dart:14`

### `lib/services/incident_report_service.dart`

Смены, сводки и PDF за смену или период.

- Riverpod `incidentReportServiceProvider:13`
- Класс `IncidentReportService:111` → `getShifts:116`, `shiftSummary:124`, `periodSummary:133`, `downloadShiftPdfBytes:151`, `downloadShiftPdf:169`, `downloadPeriodPdfBytes:187`, `downloadPeriodPdf:207`
- Типы `ShiftInfo:18`, `ReportSummary:49`
- Доступ к провайдерам `dioProvider:14`
- Подключение из `import` `lib/screens/incident_reports_screen.dart:18`

### `lib/services/incident_print_pdf.dart`

Сборка PDF обращения.

- Класс `IncidentPrintPdf:16` → `buildPdfBytes:17`
- Подключение из `import` `lib/widgets/incident_print_sheet.dart:12`

### `lib/services/house_incidents_pdf_service.dart`

Отбор обращений дома, PDF, сохранение и отправка файла.

- Перечисление `HouseIncidentPdfField:19` → `label:34`, `shortLabel:53`, `defaultSelected:71`
- Перечисление `HouseIncidentsPdfScope:130` → `label:135`
- Класс `HouseIncidentsPdfService:145` → `isResolved:174`, `filterByScope:179`, `buildFileName:193`, `buildPdfBytes:205`, `writeTempPdf:359`, `sharePdf:372`, `savePdf:383`
- Типы `_MetaEntry:1106`
- Подключение из `import` `lib/widgets/house_detail/house_incidents_pdf_sheet.dart:17`

### `lib/services/comment_service.dart`

Комментарии, вложения, редактирование и жалобы.

- Riverpod `commentServiceProvider:9`
- Класс `CommentService:14` → `getComments:23`, `postComment:46`, `postCommentWithAttachment:68`, `postCommentWithAttachmentBytes:92`, `downloadAttachment:129`, `downloadAttachmentBytes:135`, `updateComment:157`, `deleteComment:175`, `reportComment:181`
- Доступ к провайдерам `dioProvider:10`
- Подключение из `import` `lib/providers/chat_providers.dart:16`, `import` `lib/screens/incident_chat_screen.dart:14`

### `lib/services/chat_read_service.dart`

Непрочитанные сообщения и отметка прочтения.

- Riverpod `chatReadServiceProvider:40`, `unreadCountsProvider:56`
- Класс `UnreadCountsNotifier:60` → `build:79`, `isIncidentOpen:108`, `enterIncident:112`, `leaveIncident:118`, `clearIncident:128`, `reset:139`, `fetchAll:152`, `markAsRead:208`, `handleIncomingComment:242`, `incrementUnread:251`
- Класс `ChatReadService:261` → `getUnreadCounts:307`, `markAsRead:322`
- Типы `UnreadCountItem:13`
- Доступ к провайдерам `dioProvider:41`, `isOfflineProvider:42`, `unreadCountsProvider:44`, `offlineCacheStoreProvider:49`, `syncRepositoryProvider:50`, `offlineIdentityProvider:82`, `realtimeServiceProvider:85`, `realtimeEventBusProvider:86`, `chatReadServiceProvider:156`
- Подключение из `import` `lib/main.dart:48`, `import` `lib/screens/incident_chat_screen.dart:13`

### `lib/services/chat_hidden_users_service.dart`

Локальный список скрытых авторов чата.

- Riverpod `chatHiddenUsersProvider:114`
- Класс `ChatHiddenUsersNotifier:12` → `authorKeyForComment:17`, `build:31`, `reload:37`, `isHidden:75`, `hideAuthor:80`, `unhideAuthor:95`, `clearAll:105`
- Доступ к провайдерам `offlineIdentityProvider:32`
- Подключение из `import` `lib/screens/account_deletion_screen.dart:5`, `import` `lib/widgets/incident_detail/incident_chat_card.dart:10`

### `lib/services/action_log_service.dart`

Журнал действий, пользователи журнала и запрос сброса буфера.

- Riverpod `actionLogServiceProvider:6`
- Класс `ActionLogService:11` → `getActionLogs:17`, `getActionLogUsers:50`, `requestFlush:59`
- Доступ к провайдерам `dioProvider:7`
- Подключение из `import` `lib/providers/action_log_providers.dart:4`, `import` `lib/screens/action_log_list_screen.dart:14`

### `lib/services/activity_service.dart`

Лента активности.

- Riverpod `activityServiceProvider:7`
- Класс `ActivityService:12` → `getActivities:17`
- Доступ к провайдерам `dioProvider:8`
- Подключение из `import` `lib/providers/activity_providers.dart:4`

### `lib/services/announcement_service.dart`

Объявления, аудитория, просмотры и сроки публикации.

- Riverpod `announcementServiceProvider:109`
- Класс `AnnouncementService:8` → `listAnnouncements:12`, `createAnnouncement:33`, `updateAnnouncement:42`, `stopAnnouncement:59`, `extendAnnouncement:63`, `deleteAnnouncement:77`, `getViews:81`, `fetchLocations:89`, `searchAccounts:93`
- Доступ к провайдерам `dioProvider:110`
- Подключение из `import` `lib/screens/announcement_editor_screen.dart:5`

### `lib/services/incident_whatsapp.dart`

Получатели и включение рассылки WhatsApp по обращению.

- Riverpod `incidentWhatsappResidentsProvider:46`, `incidentWhatsappProvider:104`
- Класс `IncidentWhatsapp:112` → `build:117`, `setEnabled:178`, `attach:184`, `detach:187`
- Функции `incidentWhatsappOnlineOnly:82`, `canReadIncidentWhatsapp:93`, `canManageIncidentWhatsapp:97`
- Доступ к провайдерам `permissionStateProvider:53`, `dioProvider:64`, `tenantSessionProvider:118`, `currentOrganizationProvider:119`, `isOfflineProvider:124`, `realtimeEventBusProvider:129`
- Подключение из `import` `lib/widgets/incident_detail/incident_whatsapp.dart:7`, `import` `lib/services/incident_whatsapp_delivery.dart:10`

### `lib/services/incident_whatsapp_delivery.dart`

Наблюдение за доставкой сообщений по обращению.

- Riverpod `_lastDeliveries:94`, `_deliveryPage:99`
- Класс `WhatsappDeliverySummary:32` → `total:46`
- Функции `expectsWhatsappDelivery:202`, `watchWhatsappDelivery:231`
- Доступ к провайдерам `dioProvider:103`, `_lastDeliveries:104`, `currentOrganizationProvider:212`, `permissionStateProvider:214`, `isOfflineProvider:215`, `tenantSessionProvider:221`, `incidentWhatsappProvider:223`, `_deliveryPage:264`
- Подключение из `import` `lib/screens/incident_chat_screen.dart:15`, `import` `lib/widgets/incident_detail/incident_chat_card.dart:12`

### `lib/services/whatsapp_broadcast_service.dart`

Сессия, прокси, адресаты, кампании, диалоги, группы и настройки бота.

- Riverpod `whatsappBroadcastServiceProvider:896`
- Класс `WhatsappBroadcastService:16` → `getSessionStatus:36`, `connectSession:46`, `disconnectSession:57`, `getProxyConfig:68`, `testProxy:78`, `updateProxyConfig:93`, `fetchRecipients:119`, `fetchMonthlyReport:166`, `previewCampaign:207`, `createCampaign:287`, `listCampaigns:379`, `getCampaignDetail:394`
  - `pauseCampaign:414`, `resumeCampaign:428`, `cancelCampaign:438`, `retryFailed:448`, `updateAccountPhone:459`, `listAccountPhones:473`, `accountPhonesSnapshot:477`, `addAccountExtraPhone:491`, `updateAccountExtraPhone:516`, `deleteAccountExtraPhone:543`, `syncResidentPhones:558`, `fetchBoilerHouses:566`
  - `fetchLocations:569`, `getDirectorPhone:595`, `updateDirectorPhone:603`, `getBotSettings:617`, `updateBotSettings:631`, `listDialogs:658`, `getDialogDetail:678`, `downloadAudio:698`, `replyDialog:748`, `updateDialogState:762`, `applyOwnerPhone:793`, `revertOwnerPhone:807`
  - `listGroups:817`, `syncGroups:824`, `updateGroupSettings:834`, `getGroupActivity:868`, `sendGroupMessage:881`
- Доступ к провайдерам `dioProvider:898`
- Подключение из `import` `lib/screens/account_form_screen.dart:12`, `import` `lib/widgets/account_phone_dialog.dart:6`

### `lib/services/whatsapp_drafts.dart`

Хранение и удаление черновиков WhatsApp.

- Riverpod `whatsappDraftsProvider:10`
- Класс `WhatsappDrafts:26` → `read:35`, `save:45`, `remove:57`, `removeSent:60`
- Доступ к провайдерам `offlineIdentityProvider:11`, `permissionStateProvider:12`, `offlineCacheStoreProvider:19`
- Подключение из `import` `lib/screens/whatsapp_broadcast_screen.dart:14`

## Платежи, жители и юридические данные (14)

### `lib/services/account_dossier_360_service.dart`

Досье счёта, дополнение данными ГИС и обработка совпадений жителей.

- Riverpod `accountDossier360ServiceProvider:80`
- Класс `AccountDossier360Service:12` → `fetchDossier360:19`, `enrichAccountsFromGisAppeals:28`, `handlePossibleOtherResidentAction:57`
- Функции `gisAppealsEnrichError:69`
- Доступ к провайдерам `dioProvider:82`
- Подключение из `import` `lib/screens/account_dossier_360_screen.dart:8`

### `lib/services/accounts_bulk_service.dart`

Шаблоны, загрузка, генерация счетов и обработка повторов адресов.

- Riverpod `accountsBulkServiceProvider:21`
- Класс `BulkHouse:26` → `hasAccounts:68`, `canGenerate:71`, `plannedCount:74`
- Класс `AccountsBulkService:373` → `freezeUpload:382`, `houses:405`, `templateFields:416`, `downloadTemplateBytes:425`, `downloadTemplate:445`, `previewFile:454`, `previewUploadFile:457`, `generateByHouses:470`, `generate:489`, `importFile:507`, `importUploadFileRaw:536`, `importUploadFile:613`
  - `clearByHouses:660`, `dedupeLocations:682`, `importRows:692`
- Типы `BulkResult:82`, `BulkHouseResult:166`, `TemplateField:203`, `ParsedApartments:230`, `HousesInfo:286`, `ClearResult:294`, `DedupeResult:330`, `BulkReplaceUnsupported:363`
- Доступ к провайдерам `dioProvider:22`, `offlineBulkAccountsProvider:22`
- Подключение из `import` `lib/screens/accounts_bulk_screen.dart:10`, `import` `lib/services/import_center_service.dart:10`

### `lib/services/resident_dossier_service.dart`

Очередь досье жителей, проверка и документы.

- Riverpod `residentDossierServiceProvider:126`, `pendingDossiersCountProvider:131`
- Класс `ResidentDossierService:11` → `getQueue:15`, `getDossier:33`, `saveDossier:40`, `reviewDossier:54`, `clearDossier:68`, `uploadDocument:72`, `downloadDocumentBytes:95`, `reviewDocument:103`, `deleteDocument:121`
- Доступ к провайдерам `dioProvider:127`, `currentOrganizationProvider:132`, `realtimeEventBusProvider:133`, `residentDossierServiceProvider:143`
- Подключение из `import` `lib/screens/dossier_review_queue_screen.dart:7`

### `lib/services/legal_case_service.dart`

Циклы судебных дел, стадии, решения и архив файлов.

- Riverpod `legalCaseServiceProvider:8`
- Класс `LegalCaseService:14` → `getLegalCases:38`, `getAccountLegalCase:62`, `updateAccountLegalCase:70`, `startNewCycle:85`, `uploadDecisionFile:101`, `downloadDecisionFile:126`, `downloadEventArchivedDecisionFile:149`, `deleteDecisionFile:172`, `bulkMarkStage:185`, `parseFilenameFromContentDisposition:226`
- Доступ к провайдерам `dioProvider:9`
- Подключение из `import` `lib/screens/account_details_screen.dart:10`, `import` `lib/widgets/legal_case_sheet.dart:10`

### `lib/services/resource_billing_service.dart`

Предпросмотр и применение начислений, правила и детализация.

- Класс `ChargePreview:79` → `readyOnly:95`, `readyCount:96`, `canPreviewReady:97`, `canApply:104`, `chargeChange:114`, `readinessText:121`, `toCommand:125`
- Класс `ResourceBillingService:131` → `summary:137`, `preview:171`, `apply:200`, `extraServices:213`, `breakdown:225`, `rules:233`, `addRule:242`
- Функции `billingModeLabel:27`, `billingNumber:38`, `billingRows:46`, `billingDetails:50`, `billingDate:58`, `billingSelection:60`
- Подключение из `import` `lib/screens/billing_screen.dart:10`, `import` `lib/widgets/charge_breakdown.dart:6`

### `lib/services/month_readiness.dart`

Загрузка и вычисление готовности месяца.

- Класс `MonthReadiness:9` → `counts:34`, `projection:36`, `load:41`
- Подключение из `import` `lib/screens/billing_screen.dart:9`

### `lib/services/cashier_service.dart`

Карточка кассы, оплата, корректировка, отмена и квитанции.

- Riverpod `cashierServiceProvider:11`
- Класс `CashierService:29` → `getDetails:35`, `getXlsDetails:47`, `getOperations:56`, `previewOperation:71`, `pay:96`, `payAuto:115`, `recalc:134`, `charge:153`, `correct:172`, `undo:191`, `redo:210`, `getReceiptData:229`
  - `downloadServerReceiptPdf:253`, `deleteDocument:264`
- Типы `CashierDetailsLoadResult:16`
- Доступ к провайдерам `dioProvider:12`
- Подключение из `import` `lib/screens/cashier_detail/cashier_detail_screen.dart:18`

### `lib/services/qr_payments_service.dart`

Выставление QR-счёта и сопоставление банковских переводов.

- Riverpod `qrPaymentsProvider:19`
- Класс `QrInvoice:47` → `canReceive:107`
- Класс `QrPaymentsService:229` → `close:241`, `latest:286`, `issue:297`, `find:306`, `reviews:315`, `history:327`, `options:342`, `resolve:350`, `match:390`
- Типы `InvoiceStatus:45`, `QrBankTransfer:113`, `QrResolution:134`, `QrDecision:188`
- Функции `isQrBankDisconnected:419`, `qrFailure:426`
- Доступ к провайдерам `currentOrganizationProvider:20`, `tenantSessionProvider:21`, `currentOrganizationFunctionProvider:22`, `permissionStateProvider:23`, `dioProvider:37`
- Подключение из `import` `lib/screens/qr_payments/decision_screen.dart:10`

### `lib/services/sber_connection_service.dart`

Контракт и реализация подключения Сбера, сертификаты и проверка напоминания.

- Riverpod `sberHttpFactoryProvider:91`, `sberConnectionProvider:95`
- Класс `SberConnectionStatus:32` → `canReplaceCertificate:64`
- Класс `SberConnectionService:68` → `status:69`, `connect:70`, `replaceCertificate:79`, `checkReminder:84`, `disconnect:85`
- Класс `_Service:153` → `status:172`, `checkReminder:178`, `replaceCertificate:202`, `connect:217`, `disconnect:252`
- Типы `SberConnectionError:25`
- Функции `canManageSber:20`
- Доступ к провайдерам `currentOrganizationProvider:98`, `currentOrganizationFunctionProvider:99`, `tenantSessionProvider:100`, `permissionStateProvider:101`, `dioProvider:106`, `tokenRefreshCoordinatorProvider:107`, `sberHttpFactoryProvider:109`, `secureStorageServiceProvider:115`, `deviceIdServiceProvider:116`, `isOfflineProvider:134`
- Подключение из `import` `lib/main.dart:32`, `import` `lib/screens/org_requisites_screen.dart:8`

### `lib/services/sber_connection_http_io.dart`

Транспорт подключения Сбера через отдельный Dio.

- Класс `SberHttp:3` → `allows:20`, `send:22`, `close:35`
- Подключение из `import` `lib/services/sber_connection_service.dart:11`

### `lib/services/sber_connection_http_web.dart`

Транспорт подключения Сбера через браузерный fetch.

- Класс `SberHttp:8` → `allows:11`, `send:16`, `close:52`
- Подключение из `import?` `lib/services/sber_connection_service.dart:12`

### `lib/services/receipt_reconcile_service.dart`

Сканирование и сверка квитанций, применение, отмена и сдвиг периода.

- Riverpod `receiptReconcileServiceProvider:8`
- Класс `ReceiptReconcileService:14` → `getDiagnostics:38`, `scanReceipts:61`, `getBatches:98`, `getItems:118`, `getItem:142`, `previewItem:150`, `applyItem:171`, `applyBatch:196`, `undoItem:208`, `downloadItemFile:227`, `previewOrgPeriodShift:263`, `applyOrgPeriodShift:286`
  - `parseFilenameFromContentDisposition:312`, `extractErrorMessage:340`, `isConflictError:366`
- Доступ к провайдерам `dioProvider:9`
- Подключение из `import` `lib/screens/cashier_detail/cashier_detail_screen.dart:26`, `import` `lib/widgets/receipt_reconcile_sheet.dart:12`

### `lib/services/receipt_pdf_generator.dart`

Формирование PDF квитанций и пакетная генерация.

- Класс `ReceiptPdfGenerator:16` → `pageFormatFor:59`, `generateLocalInvoice:77`, `generateBatch:99`, `generate:178`
- Подключение из `import` `lib/screens/cashier_detail/cashier_detail_screen.dart:23`, `import` `lib/services/local_report_exports.dart:14`

### `lib/services/print_service.dart`

Параметры, выбор принтера, печать и растеризация страниц.

- Riverpod `printServiceProvider:282`
- Перечисление `ReceiptPrintLayout:16` → `fromCode:90`
- Перечисление `ReceiptDisplayStyle:99` → `fromCode:150`
- Класс `PrintExecutionResult:236` → `isPrinted:249`, `isCancelled:250`, `isFailed:251`, `succeeded:252`
- Класс `PrintService:298` → `sanitizeNativeFormat:342`, `supportsDirectPrinterList:412`, `supportsNativeRasterPreview:415`, `platformPrintHint:418`, `getCapabilities:435`, `loadPreferences:458`, `savePreferences:490`, `listPrinters:524`, `printPdf:557`, `rasterPages:757`
- Типы `PrintPreferences:159`, `PrintOutcome:218`
- Подключение из `import` `lib/screens/cashier_detail/cashier_receipt_dialog.dart:13`, `import` `lib/widgets/incident_print_sheet.dart:14`

## Обмен, импорт и резервные копии (13)

### `lib/services/gis_service.dart`

Шаблоны и предварительная проверка ГИС, обмен домами, счетами, платежами, работами и отчётами.

- Riverpod `gisServiceProvider:21`
- Класс `GisImportResult:103` → `total:144`, `hasIssues:145`
- Класс `GisExportResult:151` → `warningsHidden:187`, `hasStats:190`, `exportNotice:191`, `hasIssues:196`, `isArchive:199`
- Класс `GisService:202` → `getTemplates:207`, `pdComponentCatalog:214`, `preflight:230`, `exportHouses:380`, `exportAccounts:383`, `exportPaymentDocuments:395`, `exportPaymentDocumentsProblems:411`, `exportAcknowledgments:432`, `exportPayments:452`, `exportAnswers:463`, `exportWorks:478`, `uploadWorksTemplates:483`
  - `uploadWorksTemplateFiles:487`, `worksTemplatesStatus:502`, `bindWorksTemplate:508`, `deleteWorksTemplate:518`, `searchTemplateHouses:523`, `downloadBlank:530`, `importPortalBundle:546`, `importPortalBundleFiles:563`, `importPaymentDocumentsBatch:633`, `import:660`, `importUploadRaw:683`, `importUpload:777`
  - `exportWorkPlans:805`, `planTemplatesStatus:810`, `uploadPlanTemplates:816`, `uploadPlanTemplateFiles:820`, `bindPlanTemplate:835`, `deletePlanTemplate:845`, `searchPlanHouses:850`, `exportWorkReports:860`, `reportTemplatesStatus:865`, `uploadReportTemplates:871`, `uploadReportTemplateFiles:875`, `bindReportTemplate:890`
  - `deleteReportTemplate:902`, `searchReportHouses:907`
- Типы `GisTemplateInfo:27`, `GisPreflight:55`
- Доступ к провайдерам `dioProvider:22`
- Подключение из `import` `lib/screens/gis_screen.dart:18`, `import` `lib/widgets/gis_appeal_sync.dart:11`

### `lib/services/gis_details_service.dart`

Справочник ГИС и данные домов, подъездов, лифтов, помещений и платёжных документов.

- Riverpod `gisDetailsServiceProvider:19`, `gisCatalogProvider:25`
- Класс `GisDetailsService:30` → `getCatalog:37`, `getParams:47`, `saveParams:66`, `getHouseSummary:90`, `getEntrances:98`, `createEntrance:106`, `updateEntrance:112`, `deleteEntrance:122`, `getLifts:127`, `createLift:135`, `updateLift:140`, `deleteLift:150`
  - `getRooms:154`, `createRoom:162`, `updateRoom:167`, `deleteRoom:180`, `getBases:184`, `createBasis:192`, `updateBasis:197`, `deleteBasis:211`, `getPdDocument:215`, `saveRecalcReason:223`, `getPdRows:246`, `createPdRow:254`
  - `updatePdRow:263`, `deletePdRow:269`
- Доступ к провайдерам `dioProvider:20`, `offlineIdentityProvider:26`, `gisDetailsServiceProvider:27`
- Подключение из `import` `lib/screens/account_details_screen.dart:9`, `import` `lib/widgets/house_form_dialog.dart:14`

### `lib/services/gis_contact_transfer_service.dart`

Права на перенос контактов ГИС, экспорт и импорт файла.

- Расширение `GisContactPermissions:12` → `canExportGisContacts:15`, `canImportGisContacts:19`, `canTransferGisContacts:23`
- Класс `GisContactReport:47` → `hasChanges:71`
- Класс `GisContactTransferService:113` → `export:133`, `importFile:203`
- Подключение из `import` `lib/screens/gis_contact_transfer_screen.dart:13`

### `lib/services/gis_executor_service.dart`

Справочник исполнителей ГИС.

- Riverpod `gisExecutorServiceProvider:71`, `gisExecutorsProvider:78`
- Класс `GisExecutor:15` → `subtitle:65`
- Класс `GisExecutorService:90` → `list:96`, `create:104`, `update:109`, `delete:122`
- Доступ к провайдерам `dioProvider:72`, `offlineIdentityProvider:80`, `currentOrganizationProvider:81`, `realtimeEventBusProvider:82`, `gisExecutorServiceProvider:87`
- Подключение из `import` `lib/screens/gis_executors_screen.dart:5`, `import` `lib/widgets/incident_detail/gis_appeal_card.dart:13`

### `lib/services/gis_pd_components.dart`

Каталог вариантов платёжного документа ГИС и выбранные компоненты сеанса.

- Riverpod `gisPdSessionProvider:144`, `gisPdComponentsProvider:151`
- Класс `GisPdTemplate:12` → `form:37`
- Класс `GisPdCatalog:43` → `accepts:51`
- Класс `GisPdComponents:91` → `problem:104`, `description:134`
- Класс `GisPdComponentsState:156` → `build:158`, `confirm:163`, `clear:164`
- Доступ к провайдерам `tenantSessionProvider:145`, `currentOrganizationProvider:146`, `offlineIdentityProvider:147`, `gisPdSessionProvider:159`
- Подключение из `import` `lib/screens/gis_screen.dart:17`, `import` `lib/widgets/gis_payment_docs_actions.dart:9`

### `lib/services/data_import_service.dart`

Предварительный просмотр и загрузка данных.

- Riverpod `dataImportServiceProvider:8`
- Класс `ImportPreview:13` → `formatRu:32`, `totalRecords:36`
- Класс `ImportEntityResult:39` → `nameRu:61`
- Класс `DataImportService:114` → `preview:119`, `previewUpload:122`, `upload:131`, `uploadFileRaw:137`, `uploadFile:177`
- Типы `ImportResult:79`
- Доступ к провайдерам `dioProvider:9`
- Подключение из `import` `lib/screens/import_center/import_center_screen.dart:18`, `import` `lib/services/import_center_service.dart:12`

### `lib/services/import_center_service.dart`

Сохранение политик и профилей, сводка, проверка XLS и запуск импорта.

- Riverpod `importPolicyStorageProvider:16`, `importCenterServiceProvider:20`, `importPolicySchemaProvider:30`, `importOverviewStatsProvider:36`
- Класс `ImportPolicyStorage:44` → `loadLastPolicy:52`, `saveLastPolicy:67`, `loadProfiles:80`, `saveProfile:98`, `deleteProfile:130`
- Класс `ImportCenterService:145` → `reloadScopes:167`, `getPolicySchema:186`, `getStatusOverview:200`, `inspectXls:210`, `execute:222`
- Доступ к провайдерам `offlineIdentityProvider:17`, `dioProvider:22`, `gisServiceProvider:23`, `accountsBulkServiceProvider:24`, `importXlsServiceProvider:25`, `dataImportServiceProvider:26`, `importCenterServiceProvider:33`
- Подключение из `import` `lib/screens/import_center/import_center_screen.dart:22`

### `lib/services/import_xls_service.dart`

Проверка XLS, импорт и журнал загрузок.

- Riverpod `importXlsServiceProvider:9`
- Класс `ImportXlsService:41` → `inspectXls:49`, `importXls:86`, `getHistory:149`
- Типы `XlsHistoryEntry:14`
- Доступ к провайдерам `dioProvider:10`
- Подключение из `import` `lib/screens/import_center/import_center_screen.dart:23`, `import` `lib/services/import_center_service.dart:14`

### `lib/services/file_export_helper.dart`

Запись и передача готовых файлов или массива байтов.

- Класс `FileExportHelper:17` → `exportCancelled:21`, `exportBytes:26`, `exportFile:49`
- Подключение из `import` `lib/finance/advances/export.dart:9`, `import` `lib/management_registry/gis_report_screen.dart:10`

### `lib/services/backup_service.dart`

Список, создание, восстановление и удаление резервных копий.

- Riverpod `backupServiceProvider:6`
- Класс `BackupInfo:11` → `isPreRestore:54`, `sizeLabel:56`, `dateLabel:64`
- Класс `BackupList:75` → `manual:97`, `preRestore:98`
- Класс `BackupService:124` → `list:129`, `create:134`, `restore:144`, `delete:153`
- Типы `RestoreResult:102`
- Доступ к провайдерам `dioProvider:7`
- Подключение из `import` `lib/screens/backups_screen.dart:7`

### `lib/services/full_dump_service.dart`

Манифест и выгрузка полного серверного или локального снимка.

- Riverpod `fullDumpServiceProvider:19`
- Класс `FullDumpManifestPreview:27` → `mediaSizeLabel:69`
- Класс `FullDumpService:103` → `fetchServerManifestPreview:112`, `downloadAndExportServerFullDump:126`, `exportLocalDatabaseDump:216`
- Типы `ServerFullDumpResult:84`
- Доступ к провайдерам `dioProvider:21`, `databaseProvider:22`
- Подключение из `import` `lib/screens/backups_screen.dart:12`

### `lib/services/full_dump_platform_native.dart`

Создание, проверка и восстановление локального ZIP со снимком SQLite.

- Типы `NativeLocalDumpPackage:28`
- Функции `verifySqliteDumpFile:46`, `_verifySnapshot:62`, `createVerifiedLocalDumpZip:128`, `restoreAndVerifyLocalDumpZip:246`, `_discoverDefaultLocalMediaDirs:322`, `exportLocalDatabaseDumpPlatform:341`
- Подключение из `import?` `lib/services/full_dump_service.dart:14`

### `lib/services/full_dump_platform_stub.dart`

Общие типы дампа, чтение таблиц Drift и платформенная реализация по умолчанию.

- Типы `LocalDumpVerificationException:11`, `LocalDumpArtifact:20`
- Функции `quoteSqliteIdentifier:32`, `inspectDriftTablesAndCounts:36`, `exportLocalDatabaseDumpPlatform:68`
- Подключение из `import` `lib/services/full_dump_platform_native.dart:14`

## Pulse, поиск, голос и экспорт (15)

### `lib/services/incident_ai_reply_service.dart`

Настройки ИИ, ответы, черновики, поиск координат, аналитика и отчёты.

- Riverpod `incidentAiReplyServiceProvider:23`
- Класс `IncidentAiReplyService:49` → `getProviders:80`, `normalizeGigachatKey:113`, `saveSettings:132`, `generate:175`, `generateFromNotes:214`, `refineLetter:247`, `openReviewDraft:293`, `getLetter:331`, `closeLetter:346`, `generateWhatsapp:357`, `analyticsCatalog:399`, `houseCoordinateIntent:422`
  - `houseCoordinates:445`, `startHouseCoordinates:462`, `cancelHouseCoordinates:476`, `analyticsFilters:488`, `analyzeFinance:510`, `previewReport:525`, `exportHouses:575`, `exportQuery:616`, `exportOrganizations:623`, `rateQuery:674`, `generateReport:683`, `generateAppealBrief:730`
  - `whatsappQuestionChanged:856`, `providerSettingsErrorMessage:876`, `generationErrorMessage:883`, `errorMessage:890`
- Класс `_GoogleVerification:934` → `stop:962`
- Типы `AiReplyTarget:29`, `IncidentDraftReview:38`, `IncidentAiVerificationFrame:916`
- Доступ к провайдерам `dioProvider:24`
- Подключение из `import` `lib/providers/ai_analytics_provider.dart:6`, `import` `lib/finance/finance_insights.dart:9`

### `lib/services/incident_dictation.dart`

Контракт диктовки и реализация распознавания речи устройства.

- Riverpod `incidentDictationProvider:34`
- Класс `IncidentDictation:11` → `level:13`, `start:16`, `stop:23`, `cancel:26`
- Класс `_DeviceDictation:51` → `level:62`, `start:76`, `stop:205`, `cancel:231`
- Типы `_Recording:38`
- Подключение из `import` `lib/widgets/incident_ai_dictation.dart:7`, `import` `lib/services/incident_dictation_web.dart:10`

### `lib/services/incident_dictation_stub.dart`

Фабрика браузерной диктовки для сборок без веб-реализации.

- Функции `createBrowserDictation:1`
- Подключение из `import` `lib/services/incident_dictation.dart:8`

### `lib/services/incident_dictation_web.dart`

Распознавание речи в браузере.

- Класс `_BrowserDictation:16` → `start:33`, `stop:105`, `cancel:120`
- Функции `createBrowserDictation:12`
- Подключение из `import?` `lib/services/incident_dictation.dart:9`

### `lib/services/pulse_microphone.dart`

Фабрика диктофона, запись, остановка и отмена.

- Riverpod `pulseRecorderFactory:9`
- Класс `PulseMicrophone:14` → `stop:31`, `cancel:35`, `record:40`
- Подключение из `import` `lib/widgets/incident_detail/chat_attachment_picker.dart:9`

### `lib/services/pulse_voice_service.dart`

Выбор, проверка и расшифровка аудиофайла.

- Класс `PulseVoiceService:12` → `pick:25`, `check:35`, `transcribe:44`
- Подключение из `import` `lib/widgets/pulse_assistant_composer.dart:12`

### `lib/services/pulse_intent.dart`

Локальное определение намерения, тем и формата ответа.

- Функции `predictPulseDirectorTopics:88`, `predictPulseFormat:118`, `isPulsePaymentPromise:134`, `isPulseHouseCoordinates:144`, `predictPulseTopics:170`, `predictPulseIntent:221`
- Подключение из `import` `lib/widgets/pulse_assistant_composer.dart:11`

### `lib/services/pulse_intent_weights.dart`

Словарь, маски тем и веса локального классификатора.

- Данные `_vocabulary:41`, `_topicMasks:237`, `_packed:246`
- Подключение из `part` `lib/services/pulse_intent.dart:6`

### `lib/services/pulse_search_service.dart`

Поиск, переходы по результатам, история, панели и экспорт в сеансе рабочего пространства.

- Класс `PulseSearchService:12` → `catalog:66`, `run:72`, `record:89`, `house:103`, `export:119`, `panel:140`, `put:143`, `add:145`, `remove:147`, `clearHistory:149`, `update:151`, `markRead:156`
- Функции `pulseSearchError:160`
- Подключение из `import` `lib/widgets/ai_report_sheet.dart:23`

### `lib/services/pulse_review_service.dart`

Сводка и очередь проверки, назначение, черновик, завершение и освобождение.

- Riverpod `pulseReviewServiceProvider:10`
- Класс `PulseReviewService:71` → `clearCache:88`, `cachedSummary:94`, `cachedQueue:99`, `fetchQueue:121`, `fetchSummary:151`, `accept:167`, `draft:187`, `release:202`, `reopenHazard:224`, `confirmHazard:249`, `complete:278`, `releaseStale:303`
  - `isUnavailable:322`, `isConflict:325`, `isForbidden:328`, `errorMessage:332`
- Типы `PulseReviewSessionChangedException:16`, `PulseReviewCompleteResult:23`, `PulseReviewReleaseStaleResult:33`
- Доступ к провайдерам `dioProvider:11`, `currentOrganizationProvider:12`
- Подключение из `import` `lib/screens/pulse_review_queue_screen.dart:13`, `import` `lib/widgets/pulse_review_batch_dialog.dart:5`

### `lib/services/pulse_review_batch.dart`

Подготовка и применение группового действия по очереди.

- Класс `PulseReviewBatch:11` → `count:29`, `prepare:37`, `apply:102`
- Типы `PulseReviewBatchAction:7`, `PulseReviewQueueChanged:140`
- Подключение из `import` `lib/screens/pulse_review_queue_screen.dart:12`, `import` `lib/widgets/pulse_review_batch_dialog.dart:4`

### `lib/services/pulse_query_export.dart`

Текстовое представление и PDF результата запроса.

- Типы `QueryFile:9`
- Функции `queryClipboard:22`, `buildQueryPdf:38`
- Подключение из `import` `lib/screens/reports/sales_registry_screen.dart:14`, `import` `lib/widgets/ai_report_sheet.dart:22`

### `lib/services/ai_record_export.dart`

Копирование и сохранение записи в CSV или PDF.

- Класс `AiRecordExport:15` → `clipboard:29`, `csv:42`, `pdf:55`
- Перечисление `AiRecordFile:110` → `save:118`
- Подключение из `import` `lib/widgets/ai_report_sheet.dart:16`

### `lib/services/ai_report_export.dart`

Сборка PDF, DOCX и Markdown из снимка отчёта.

- Перечисление `AiReportExport:11` → `build:25`
- Типы `_Style:37`
- Подключение из `import` `lib/widgets/ai_report_sheet.dart:17`

### `lib/services/ai_report_pdf.dart`

Разметка и формирование PDF отчёта.

- Функции `aiReportPdfHeader:9`, `aiReportPdfFooter:16`, `buildAiReportPdf:24`
- Подключение из `import` `lib/services/ai_report_export.dart:7`

## Уведомления, геопозиция и доставка версий (13)

### `lib/services/mobile_push_service.dart`

Регистрация мобильного устройства, получение токенов и открытие уведомлений.

- Riverpod `mobilePushServiceProvider:21`
- Класс `_AndroidPush:168` → `tokens:245`, `pause:277`
- Класс `MobilePushService:292` → `status:324`, `start:326`, `cancel:433`, `unregister:454`
- Типы `PushRegistrationStatus:51`, `IosNotificationPermission:62`
- Функции `iosNotificationPermission:72`, `openIosNotificationSettings:80`, `apnsTokens:94`, `_nativeNotification:108`, `_iosOpens:119`, `acceptsForegroundPush:126`
- Доступ к провайдерам `offlineIdentityProvider:23`, `tokenRefreshCoordinatorProvider:24`, `dioProvider:39`, `deviceIdServiceProvider:40`
- Подключение из `import` `lib/main.dart:45`, `import` `lib/providers/auth_providers.dart:9`

### `lib/services/windows_notification_service.dart`

Уведомления рабочего стола, баннер и системный трей.

- Riverpod `windowsNotificationServiceProvider:28`
- Класс `WindowsNotificationService:48` → `banner:61`, `failureReason:65`, `delivery:66`, `failed:67`, `trayEnabled:68`, `start:81`, `dismissBanner:275`, `showTest:281`, `setTray:345`, `stop:368`
- Типы `WindowsBanner:21`
- Доступ к провайдерам `wnsPushServiceProvider:32`, `backgroundProcessGateProvider:34`
- Подключение из `import` `lib/main.dart:44`, `import` `lib/providers/auth_providers.dart:11`

### `lib/services/wns_push_service.dart`

Регистрация и снятие регистрации канала WNS в Windows.

- Riverpod `wnsPushServiceProvider:13`
- Класс `WnsPushService:21` → `shouldHandlePush:38`, `registerIfWindows:45`, `unregisterIfWindows:106`
- Типы `WindowsDelivery:11`
- Доступ к провайдерам `dioProvider:14`, `deviceIdServiceProvider:15`
- Подключение из `import` `lib/providers/auth_providers.dart:10`, `import` `lib/services/windows_notification_service.dart:17`

### `lib/services/incident_push_navigation.dart`

Определение цели открытия обращения, чата, заявки жителя или журнала котельной.

- Типы `PushDestination:36`
- Функции `incidentPushTarget:9`, `pushTarget:42`
- Подключение из `import` `lib/main.dart:27`, `import` `lib/services/windows_notification_service.dart:13`

### `lib/services/payment_push.dart`

Проверка получателя, прав и цели платёжного уведомления.

- Функции `paymentPushEnvelope:19`, `paymentAudience:60`, `paymentDestinationAllowed:70`, `checkedPaymentDestination:86`
- Подключение из `import` `lib/main.dart:28`, `import` `lib/services/mobile_push_service.dart:17`

### `lib/services/work_location_device.dart`

Разрешения, привязка устройства и обработка фонового запроса координат.

- Функции `validWorkLocationApi:17`, `workLocationPermission:28`, `workLocationBinding:49`, `saveWorkLocationBinding:59`, `clearWorkLocationBinding:69`, `acceptsLocationRequest:78`, `handleBackgroundLocationMessage:123`, `handleWorkLocationRequest:129`
- Подключение из `import` `lib/services/mobile_push_service.dart:18`

### `lib/services/work_location_service.dart`

Политика геопозиции, состояние, запрос точки и завершение синхронизации.

- Riverpod `workLocationServiceProvider:102`
- Класс `WorkLocationService:156` → `policy:203`, `savePolicy:207`, `status:218`, `finishPendingSync:222`, `requestPermission:230`, `disconnect:329`, `request:347`, `pointActive:391`
- Типы `WorkLocationException:29`, `WorkLocationPolicy:40`, `WorkLocationState:68`, `WorkLocationPoint:88`
- Функции `mayRequestWorkLocation:19`, `mayManageWorkLocation:24`, `workLocationOptions:142`
- Доступ к провайдерам `dioProvider:104`, `deviceIdServiceProvider:105`, `offlineIdentityProvider:106`
- Подключение из `import` `lib/main.dart:46`, `import` `lib/providers/auth_providers.dart:12`

### `lib/services/installer_downloads.dart`

Каталог релизов, выбор установщика и планирование проверки версии.

- Riverpod `windowsStoreIdProvider:133`, `installerMetadataClientProvider:202`, `installerDownloadsProvider:243`
- Класс `InstallerDownload:112` → `size:123`, `sha256:124`, `isStore:126`, `withExtension:127`
- Класс `WindowsInstallers:137` → `hint:144`
- Расширение `InstallerDownloadState:153` → `windowsForSite:154`, `windows:162`, `android:164`, `windowsChoices:167`
- Типы `InstallerStep:42`, `InstallerDownloads:46`
- Функции `isNewerVersion:13`, `needsAndroidSignatureChange:28`, `scheduleVersionCheck:219`
- Доступ к провайдерам `installerMetadataClientProvider:250`
- Подключение из `import` `lib/providers/app_update_provider.dart:3`, `import` `lib/screens/legal_info_screen.dart:6`

### `lib/services/installer_http_io.dart`

Создание HTTP-клиента установщика и настройка TLS.

- Типы `_SystemHttp:7`
- Функции `createInstallerHttpClient:9`, `configureInstallerTls:12`
- Подключение из `import?` `lib/services/installer_downloads.dart:8`

### `lib/services/installer_http_web.dart`

Браузерная реализация настройки клиента установщика.

- Функции `configureInstallerTls:4`
- Подключение из `import` `lib/services/installer_downloads.dart:8`

### `lib/services/native_installer_io.dart`

Загрузка, проверка и передача установщика платформе.

- Функции `canInstall:13`, `_launch:22`, `installUpdate:45`, `downloadVerifiedInstaller:80`
- Подключение из `import?` `lib/providers/app_update_provider.dart:6`, `import?` `lib/widgets/native_update_panel.dart:10`

### `lib/services/native_installer_stub.dart`

Интерфейс установки для платформ без нативного обработчика.

- Функции `canInstall:5`, `installUpdate:7`
- Подключение из `import` `lib/providers/app_update_provider.dart:5`, `import` `lib/widgets/native_update_panel.dart:9`

### `lib/services/ios_updates.dart`

Сведения о сборке iOS, канал обновлений и открытие установщика.

- Riverpod `iosUpdateChannelProvider:135`, `iosReleaseProvider:140`, `iosOpenUpdateProvider:147`
- Класс `IosBuild:13` → `expired:49`, `updates:51`
- Класс `IosUpdateChannel:81` → `read:87`, `latest:108`, `page:124`, `installer:126`
- Типы `IosRelease:59`
- Доступ к провайдерам `iosUpdateChannelProvider:141`, `installerMetadataClientProvider:144`
- Подключение из `import` `lib/providers/app_update_provider.dart:4`, `import` `lib/widgets/ios_update_panel.dart:4`
