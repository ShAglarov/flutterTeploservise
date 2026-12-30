# Этап 1. Сервисы, репозитории и инфраструктура Pulse

Срез Flutter `784e49c2734164c09f3b37bc73c765685fdbd0a3`, версия `5.1.155+5001155` по `pubspec.yaml:5`. Входной перечень Git содержит **830 Dart-файлов** в `lib/` и **1 манифест**. Синтаксически разобраны все 830, включая 19 файлов с окончаниями `.g.dart` и `.freezed.dart`. В полном перечне 132 файла объявляют `part of` и рассматриваются вместе со своими библиотеками.

| Где искать | Охват |
|---|---|
| [Сервисы и репозитории](01_services_catalog.md) | 129 из 129 файлов `lib/services/` и 6 из 6 файлов `lib/repositories/`. Назначение, классы, функции, объявления Riverpod и подключающие модули |
| [Инфраструктура в других каталогах](01_services_modules.md) | 135 дополнительных файлов. Drift, финансы, реестр, асинхронные источники, адаптеры, отчёты, медиа и платформенные функции |
| [Регистрация и потребители Riverpod](01_services_di.md) | 247 объявлений провайдеров и 1 именованный экземпляр семейства. Всего 248 имён и 1 593 пары «файл — имя» в 382 файлах |
| [Конструкторы, клиенты и фоновые вызовы](01_services_clients.md) | Места создания объектов, 1 037 выражений обращения к клиентам в 225 файлах и отдельная таблица таймеров, изолятов и фоновых обработчиков |
| [Пакеты и платформы](01_services_plugins.md) | 50 зависимостей приложения, 11 каналов Flutter и 28 условных директив |

Пути отсчитываются от корня репозитория. Номер после пути или символа означает строку исходника. Числа в таблице относятся к разным представлениям одного дерева и пересекаются. Например, регистрация `meterServiceProvider` находится в `lib/providers/meter_providers.dart:47`, вызов конструктора `MeterService` в том же файле на строке 48.

В подсчёте Riverpod отдельно указан `_subscriptions` в `lib/management_registry/registry_monitor.dart:9`. Это экземпляр семейства `registryPageProvider` из `lib/management_registry/registry_service.dart:141` для запроса `/subscriptions`. В число 247 объявлений он не входит.

## Запуск и выбор контекста

| Точка | Связь |
|---|---|
| `lib/main.dart:77` | `main` вызывает настройку HTTP, `TenantService.restore`, `configureImageCache`, `CachedTileProviderManager.instance.init` и `AppPlatform.initMacOsWindow` на строках 81–93 |
| `lib/main.dart:101` | `ServerManagerNotifier` получает функции чтения и записи `SecureStorageService`. После `init` вызываются `_syncConstants` и `UserCacheService.preload`. Слушатель повторяет обновление адресов при смене состояния |
| `lib/main.dart:122` | Корневой `ProviderScope` передаёт экземпляр через `serverManagerProvider.overrideWith` и привязывает сброс сеанса к `authProvider.notifier.resetForServerSwitch`. Объявления сервера и потока состояния находятся в `lib/services/server_manager.dart:346` и `lib/services/server_manager.dart:354` |
| `lib/screens/legal_info_screen.dart:75` | Для содержимого раздела поддержки создаётся вложенный `ProviderScope` |
| `lib/database/offline_identity.dart:17` | `offlineIdentityProvider` и `OfflineIdentityNotifier.activate` на строке 56 определяют локальный контекст. В `lib/database/database.dart:1088` провайдер базы следит за ним, вызывает `AppDatabase.scoped(identity.org, identity.suffix)` и регистрирует закрытие |
| `lib/database/connection.dart:5` | `openAppDatabaseConnection` делегирует открытие файла и `NativeDatabase.createInBackground` в `lib/database/connection_native.dart:24` либо `WasmDatabase.open` в `lib/database/connection_web.dart:10`. Таблицы объявлены в `lib/database/database.dart:967`, реализация Drift `_$AppDatabase` в `lib/database/database.g.dart:36298` |
| `lib/repositories/sync_repository.dart:28` и `lib/repositories/offline_outbox_repository.dart:87` | Оба провайдера получают `databaseProvider`. Для выборок OfflineOutbox `outboxActorScopeProvider` на строке 81 передаёт организацию и пользователя |

## Транспорт и подключение клиентов

`dioProvider` в `lib/services/base_api_service.dart:27` берёт адрес через `serverManagerProvider` и `serverStateProvider`. В `BaseOptions` на строках 35–43 заданы 12 секунд на соединение, 15 на отправку и 30 на получение. Порядок добавления в `dio.interceptors` приведён по вызовам `add`.

| Строка регистрации | Перехватчик | Реализация |
|---|---|---|
| `lib/services/base_api_service.dart:139` | `RequestTraceInterceptor` | `lib/services/request_trace.dart:8` |
| `lib/services/base_api_service.dart:140` | `AuthInterceptor` | `lib/services/base_api_service.dart:445` |
| `lib/services/base_api_service.dart:148` | `RetryInterceptor` | `lib/services/retry_interceptor.dart:30` |
| `lib/services/base_api_service.dart:167` | `ReachabilityInterceptor` | `lib/services/base_api_service.dart:181` |
| `lib/services/base_api_service.dart:168` | `OfflineMutationInterceptor.fromRef` | `lib/services/offline_mutation_router.dart:399` |
| `lib/services/base_api_service.dart:169` | `WriteReceiptInterceptor.fromRef` | `lib/services/write_receipt.dart:18` |
| `lib/services/base_api_service.dart:170` | `OfflineCacheInterceptor`, экземпляр создаётся на строке 54 | `lib/services/offline_cache_interceptor.dart:38` |

`RealtimeAdapter` оборачивает HTTP-адаптер Dio в `lib/services/base_api_service.dart:172`. Его `fetch` в `lib/services/realtime_transport.dart:443` выбирает HTTP или `RealtimeTransport.request` с учётом параметров запроса и состояния соединения. `RealtimeService.connect` вызывает `connectWebSocket` в `lib/services/realtime_service.dart:470`. Реализации используют `IOWebSocketChannel.connect` в `lib/utils/ws_connector_io.dart:12` и `WebSocketChannel.connect` в `lib/utils/ws_connector_web.dart:7`.

### Все 14 выражений создания Dio

| Контекст | Место вызова конструктора |
|---|---|
| Общий клиент, обновление токена, повтор после авторизации | `lib/services/base_api_service.dart:34`, `lib/services/base_api_service.dart:373`, `lib/services/base_api_service.dart:504` |
| Проверка сервера, проба VPN и клиент периодических проб | `lib/services/server_manager.dart:299`, `lib/services/server_reachability_service.dart:26`, `lib/services/server_reachability_service.dart:449` |
| Получение билета WebSocket в `_fetchWsTicket` | `lib/services/realtime_service.dart:352` |
| Тайлы карты и отдельный запрос контуров OSM | `lib/providers/cached_tile_provider.dart:32`, `lib/providers/cached_tile_provider.dart:139`, `lib/services/boiler_house_service.dart:356` |
| Фоновая геопозиция устройства | `lib/services/work_location_device.dart:163` |
| Клиент Сбера для IO | `lib/services/sber_connection_http_io.dart:8` |
| Метаданные обновления и загрузка установщика | `lib/services/installer_downloads.dart:203`, `lib/services/native_installer_io.dart:51` |

На IO глобальный `SecureHttpOverrides` назначается в `lib/utils/platform_info_io.dart:234`, создание клиента описано в `lib/utils/secure_http.dart:62` и `lib/utils/secure_http.dart:74`. Установщик использует `createInstallerHttpClient` в `lib/services/installer_http_io.dart:9`. В браузере `SberHttp.send` обращается к `web.window.fetch` в `lib/services/sber_connection_http_web.dart:42`.

## Регистрация фоновых процессов и потоков

| Владелец | Подключённые объекты |
|---|---|
| `_MyAppState.initState`, `lib/main.dart:367` | Подписка на версию, перевод фонового режима в `login` и два `listenManual` на строках 382 и 390. При замене отправителя предыдущий получает `stop`, новый получает `start` |
| `SyncWorker`, `lib/services/sync_worker.dart:33` | Провайдер получает SyncRepository, доменные сервисы, кэш и Dio. Периодический вызов на строке 169 с интервалом 60 секунд |
| `OutboxSyncService`, `lib/services/outbox_sync_service.dart:39` | Провайдер получает OfflineOutboxRepository, SyncRepository, Dio и функции проверки контекста. Интервал 30 секунд на строке 86, таймер на строке 134 |
| `_resumeQueues`, `lib/main.dart:177` | После проверки профиля и прав вызывает `syncAfterReconnect` на строке 201. В `lib/services/reconnect_sync.dart:9` сначала обрабатываются изменения SyncWorker, затем при сохранении связи отправляется OfflineOutbox |
| `_initializeSyncPipeline`, `lib/main.dart:752` | Вызывается из `build` на строке 1085. Подключает уведомления, `DataSyncService.start` на строке 891, `transport.bind` на 893 и обработку `applyCommittedScopes` на 910. Участок 1043–1056 содержит подключение, инкрементальную синхронизацию, обновление карты и непрочитанных сообщений |
| `SyncService.start`, `lib/services/sync_service.dart:50` | Подписки на `connectionState` и `recoveryRequests`. Публикация доменного события из DataSyncService в `lib/services/data_sync_service.dart:719` использует `RealtimeEventBus` из `lib/services/realtime_event_bus.dart:265` |
| События сеанса | `lib/main.dart:858` получает принудительный выход, `lib/main.dart:920` изменения прав, `lib/main.dart:977` политику геопозиции, `lib/main.dart:993` повторное подключение. `didChangeAppLifecycleState` в `lib/main.dart:449` обрабатывает смену состояния приложения |
| Подписчики чата и телеметрии | `lib/services/chat_read_service.dart:87` слушает `onChatRead`, `lib/providers/chat_providers.dart:55` слушает `onReconnect`. Обзор и двойник слушают `onBoilerTelemetry` и `onBoilerTelemetryAlert` в `lib/providers/boiler_digital_twin_provider.dart:107` и `lib/providers/boiler_digital_twin_provider.dart:354` |
| Кэш и приостановка | `_warmOfflineCache` в `lib/main.dart:309` вызывает прогрев данных и тайлов. Периодический запуск в `lib/main.dart:966` использует интервал из `lib/services/offline_cache_service.dart:176`. Обработчики `BackgroundProcessGate.registerPauseHook` зарегистрированы в `lib/services/offline_cache_service.dart:112`, `lib/services/offline_tile_warmer.dart:25`, `lib/services/realtime_service.dart:37` и `lib/services/windows_notification_service.dart:35` |
| Уведомления | `lib/main.dart:782` и `lib/main.dart:793` запускают мобильный и настольный сервисы. В `lib/services/mobile_push_service.dart:225` регистрируется `handleBackgroundLocationMessage` из `lib/services/work_location_device.dart:123`. Обработка нажатия начинается в `lib/main.dart:587` |

## Клиенты отдельных модулей

- **Финансы.** `financeApiProvider` в `lib/finance/finance_api.dart:33` получает контекст, права и Dio. На строках 92–108 при выполнении условий подключаются два FinanceVault. В `lib/finance/finance_api.dart:141` регистрируется привязка к FinanceSync. Метод `_remote` на строке 190 использует префикс `/finance`. `FinanceLive` создаётся в `lib/finance/finance_offline.dart:34`, опрос `/changes` задан на строках 120–126. `_PendingFinance.submit` расположен в `lib/finance/finance_pending.dart:153`.
- **Подотчёт.** `advanceApiProvider` в `lib/finance/advances/api.dart:100` передаёт Dio, идентификаторы и хранилище квитанций запроса в AdvanceApi. В конструкторе на строке 134 создаётся отдельный FinanceApi. Обработчик уведомления в `lib/main.dart:619` вызывает `post('/tasks/open', …)`.
- **Реестр.** `registryServiceProvider` в `lib/management_registry/registry_service.dart:78` создаёт RegistryService из Dio. Доступ, обновления, ревизия и страницы определены на строках 86, 103, 113 и 141. Корень API задан на строке 198. Связанные источники карты и отчёта ГИС находятся в `lib/management_registry/map_registry.dart:450` и `lib/management_registry/gis_report_screen.dart:111`.
- **Прямое создание.** Примеры с передачей Dio включают `MeterService` в `lib/providers/meter_providers.dart:48`, `PulseSearchService` в `lib/widgets/pulse_search/workspace.dart:60`, `UserService` в `lib/screens/settings_screen.dart:4140`, `GisContactTransferService` в `lib/screens/gis_contact_transfer_screen.dart:178` и `ResourceBillingService` в `lib/widgets/charge_breakdown.dart:158`.

## Границы описи

Основа описи — список отслеживаемых файлов, синтаксические деревья Dart, директивы библиотек, объявления, выражения вызовов и чтение исходников. Имена получателей сопоставлены по синтаксису без разрешения динамических типов. Директивы показывают статическую связь библиотек. Фактический выбор платформы, число экземпляров и выполнение конкретной ветви в работающем приложении не проверялись. Область ограничена `lib/` и `pubspec.yaml`. Нативные обработчики за пределами Dart, серверная реализация, сборки и тесты в этот этап не входят.
