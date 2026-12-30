# Этап 4. Инфраструктура и общие сервисы

[Полный план и зависимости](04_unification_plan.md) · [Указатель по ID](04_traceability.md)

Связи с [реестром разрывов](02_cohesion_gaps.md) и [трассировками](03_e2e_flows_trace.md). Номера после стрелки указывают предыдущие задачи, от которых зависит работа.

- 1.07 → 1.02. C3-05, C3-06. F01.
- 1.08 → 1.01. C3-02, C4-13, C4-14. F01 и F07.
- 1.09 → 1.07, 1.08. C3-07, C3-08, C3-09, C3-10. F01.
- 1.10 → 1.08. C3-03. F02.
- 1.11 → 1.03. C3-01.
- 2.02 → 1.04, 1.09. C3-04. F06.
- 3.01 → 1.08, 2.02. C3-11, C7-19, C7-23.

## 1.07 Привязать проверку доступности к выбранному серверу

**Изменение** В `ServerReachabilityNotifier` отслеживать тот же нормализованный URL, что и `dioProvider`. При смене адреса сбрасывать результат, таймеры и клиент пробы, проверять новый адрес. Связать `_inFlightProbe` с адресом и номером попытки. В `probeNow(force: true)` запускать свежую пробу. В `ServerManagerNotifier.checkConnection` вызвать `probeVpnServer` с нормализованным адресом. Эта функция уже использует `_pingOnce` без авторизации и перенаправлений.

**Файлы** `lib/services/server_reachability_service.dart:11`, `lib/services/server_reachability_service.dart:44`, `lib/services/server_reachability_service.dart:157`, `lib/services/server_reachability_service.dart:361`, `lib/services/server_reachability_service.dart:385`, `lib/services/server_manager.dart:294`, `lib/services/base_api_service.dart:30`, `lib/screens/add_server_screen.dart:64`, `lib/providers/auth_providers.dart:444`.

**Риск** Запоздалый результат A или его обработчик завершения может пометить B доступным либо убрать его активную пробу. Проверять адрес и номер попытки при публикации, таймауте и освобождении запроса, включая переход A → B → A. Редактирование адреса в форме должно обесценивать предыдущую проверку без смены активного сервера.

**Приёмка** Сохранить проверки старого API, HTML и зависания в `test/vpn_server_probe_test.dart:49`, `test/vpn_server_probe_test.dart:64`, `test/offline/cold_start_and_dead_wifi_test.dart:211`. Добавить задержанный успех A после выбора недоступного B и принудительную повторную проверку B. Баннер и вход используют последний ответ B. В форме 503, редирект и HTML при HTTP 200 не дают зелёной отметки. Успех дают JSON с `ok: true` и резервный `/health` с `status: ok` только после 404 основного пути.

## 1.08 Согласовать обработку 401 и результата обновления токена

**Изменение** Использовать `TokenRefreshCoordinator` и единое завершение текущего сеанса по подтверждённому отказу для HTTP, билета WS и подключения Сбера. После успеха разрешить один повтор безопасного чтения или запроса билета. В `AuthInterceptor._retryWithToken` копировать исходные RequestOptions, клонировать FormData, сохранять запрет редиректов, отмену и обработчики прогресса. Проводить ответ через общую обработку доступности, кэша и квитанции ровно один раз. В `qrFailure` различать `authRefreshNoReplayExtraKey` и `authRefreshOfflineExtraKey` по образцу `FinanceApi`.

**Файлы** `lib/services/base_api_service.dart:332`, `lib/services/base_api_service.dart:480`, `lib/services/base_api_service.dart:493`, `lib/services/base_api_service.dart:710`, `lib/services/offline_cache_interceptor.dart:187`, `lib/services/write_receipt.dart:132`, `lib/services/realtime_service.dart:368`, `lib/services/realtime_service.dart:442`, `lib/services/sber_connection_service.dart:107`, `lib/services/sber_connection_service.dart:315`, `lib/finance/finance_api.dart:241`, `lib/services/qr_payments_service.dart:426`, `lib/screens/qr_payments/decision_screen.dart:143`.

**Риск** Повтор может повторно вызвать авторизацию или отправить банковскую команду дважды. Сохранить отдельный транспорт Сбера, проверку адреса и прав, запрет повтора записей Сбера и QR, блокировку `_uncertain` и проверку поколения перед применением ответа. После отказа обновления билета исключить подключение по отвергнутому токену. Сетевой сбой обновления сохраняет сеанс.

**Приёмка** Сохранить `test/finance_auth_refresh_test.dart:76`, `test/realtime/auth_session_switch_test.dart:152`, `test/sber_connection_service_test.dart:312`, `test/qr_payments_test.dart:521`. Добавить одновременные 401 для GET вложения, билета и статуса Сбера. Одно обновление, по одному разрешённому повтору, запрет редиректов сохранён, вложение доступно офлайн и записано один раз. При отказе обновления один выход без WS по старому токену. При обрыве выхода нет. Для POST Сбера и QR по одной отправке, QR различает восстановленный сеанс с необходимостью сверки и недоступную сеть.

## 1.09 Ограничить ожидание WebSocket и восстанавливать историю через HTTP

**Изменение** Ограничить ожидание `RealtimeService.connect` на этапе `ready` общим сроком 15 секунд для Web и IO. При таймауте закрыть канал этой попытки, снять блокировку и запустить штатное переподключение. В `SyncService` явно указать `httpOnlyExtraKey` для `/sync/incremental`. В `RealtimeTransport._consume` направлять некорректную страницу в `_retryReplay` с последнего сохранённого курсора. Для `force_logout` сразу вызвать `_flushAcks` перед очисткой канала.

**Файлы** `lib/services/realtime_service.dart:470`, `lib/services/realtime_service.dart:481`, `lib/services/realtime_service.dart:558`, `lib/services/realtime_service.dart:624`, `lib/utils/ws_connector_web.dart:7`, `lib/utils/ws_connector_io.dart:12`, `lib/services/realtime_transport.dart:219`, `lib/services/realtime_transport.dart:315`, `lib/services/realtime_transport.dart:455`, `lib/services/sync_service.dart:117`, `lib/main.dart:1043`.

**Риск** Старый канал может завершить подключение после нового. Ограничить его действия поколением подключения, отменять отложенный повтор при смене организации. Не подтверждать неприменённую страницу v3. Ошибка отправки ACK не должна задерживать выход или разрешать переподключение после него.

**Приёмка** Расширить `test/offline/anti_freeze_parity_test.dart:222`, `test/realtime/committed_transport_test.dart:236`, `test/realtime/committed_transport_test.dart:345`, `test/realtime/incremental_recovery_test.dart:83`. Добавить зависший `ready` на обеих платформах и поздний успех старого канала. Через 15 секунд ожидание завершено, начальная синхронизация продолжается. При активном RPC запрос истории и его повтор идут только по HTTP. Для `through > head` отсутствует `applied`, после паузы приходит один `resume` с прежним курсором. Для `force_logout` с ID открытый канал получает один пакет ACK до закрытия, выход происходит и при ошибке записи.

## 1.10 Передать повторы отправки чата очереди

**Изменение** В `OutboxSyncService._sendChatMessage` собрать общие Options для текста и вложения по образцу обычной операции очереди. Передавать `retrySkipExtraKey`, `offlineReplayExtraKey`, исходные `Idempotency-Key`, `client_message_id` и признак отложенной записи. Задержку 409 с Retry-After и 503 рассчитывать один раз через `_handleFailure` и `retryAfter`. Сохранять срок в `nextRetryAt` и признак серверной паузы в данных команды. Учитывать его в том числе при ручном запуске.

**Файлы** `lib/providers/chat_providers.dart:354`, `lib/services/outbox_sync_service.dart:354`, `lib/services/outbox_sync_service.dart:448`, `lib/services/outbox_sync_service.dart:486`, `lib/services/outbox_sync_service.dart:496`, `lib/services/outbox_sync_service.dart:581`, `lib/services/retry_interceptor.dart:71`, `lib/utils/delivery_retry.dart:20`, `lib/repositories/offline_outbox_repository.dart:403`.

**Риск** Ручная синхронизация с `ignoreSchedule` может обойти паузу сервера. Для чата отличать обязательный срок сервера от локальной задержки. Сохранить порядок сообщений, повторное создание multipart из копии вложения и удаление копии только после сохранения подтверждения. Не менять повторы остальных запросов Dio.

**Приёмка** Сохранить `test/offline/resilient_chat_and_unified_sync_test.dart:176`, `test/offline/resilient_chat_and_unified_sync_test.dart:320` и `test/offline/resilient_chat_and_unified_sync_test.dart:569`. Добавить для текста и файла ответы 409 и 503 с Retry-After 60 при подключённом `RetryInterceptor`. За первые 59 секунд, включая перезапуск, восстановление сети и ручную синхронизацию, отправлен один POST. После истечения срока и успешного ответа на повтор с теми же ключами в истории одно сообщение, очередь пуста, вложение очищено. Обычный 409 без Retry-After не запускает этот повтор.

## 1.11 Связать локальную копию решения суда с версией карточки

**Изменение** Для активного решения привязать оба варианта ключа `inline` к ЛС, номеру цикла и `decisionFileUploadedAt` в контексте текущей базы. Передавать версию показанной карточки в `downloadDecisionFile` через локальный параметр запроса и сверять её с актуальной записью перед сохранением и выдачей байтов. При замене, удалении или смене цикла в `DataSyncService` вместе с обновлением карточки сбрасывать устаревшие ключи. Для нового снимка после восстановления сверять версию при чтении даже без отдельного события. `OfflineDocumentFiles.cacheUpload` связывает подтверждённые байты с серверной версией.

**Файлы** `lib/models/legal_case_models.dart:338`, `lib/services/legal_case_service.dart:126`, `lib/services/data_sync_service.dart:798`, `lib/services/offline_cache_store.dart:205`, `lib/services/offline_cache_interceptor.dart:268`, `lib/services/offline_cache_interceptor.dart:306`, `lib/services/offline_blob_store.dart:106`, `lib/services/offline_document_files.dart:61`, `lib/services/offline_document_files.dart:161`, `lib/widgets/legal_case_sheet.dart:793`, `lib/screens/account_details_screen.dart:216`, `lib/screens/cashier_detail/cashier_detail_screen.dart:627`.

**Риск** Общая очистка может удалить ожидающий загрузки файл или архив. Сохранить приоритет своей очереди, проверку прав и адресацию архивов по ID события. Старые копии без подтверждаемой версии считать недоступными до загрузки. Отмена локальной замены возвращает прежнюю копию только при совпадении версии.

**Приёмка** Расширить `test/realtime/legal_case_data_sync_test.dart:42`, `test/offline/universal_mutation_outbox_test.dart:661` и `test/legal_case_models_and_sheet_test.dart:305`. Для отмены подготовить подтверждённую копию A с версией. Добавить проверку просмотра и экспорта после замены A на B с тем же именем с другого устройства. Задержать ответ A до получения события о B. До скачивания B без сети оба действия сообщают об отсутствии актуальной копии, после скачивания соответствующего варианта открывают B. Проверить удаление, смену цикла, отмену собственной загрузки, независимость архива и запрет чтения после отзыва права.

## 2.02 Обновлять открытый список после фонового GET

**Изменение** В `OfflineCacheInterceptor._firstPaint` связать первый локальный ответ с результатом `revalidate` по контексту сеанса, нормализованному пути, параметрам, версии снимка и номеру запроса. Передать успешный результат действующему владельцу списка через общий механизм подписки. Использовать тот же разбор и присвоение состояния, что при обычном GET. Подключить тарифы, допуслуги, объявления и кампании WhatsApp. Для остальных путей из `_initialLists` проверить, кто уже получает изменения из Drift.

**Файлы** `lib/services/offline_cache_interceptor.dart:49`, `lib/services/offline_cache_interceptor.dart:149`, `lib/services/offline_cache_interceptor.dart:252`, `lib/services/base_api_service.dart:58`, `lib/screens/tariffs_screen.dart:131`, `lib/screens/extra_services_screen.dart:73`, `lib/screens/announcements_management_screen.dart:44`, `lib/screens/whatsapp_broadcast_screen.dart:964`.

**Риск** Ранний ответ может прийти до подписки, поздний — затереть новый фильтр или событие. Регистрировать получателя до запуска GET, отбрасывать устаревшие ответы и снимать подписку при закрытии. Сохранить первый локальный показ, ручное обновление, пагинацию и ожидающие правки. Не запускать второй GET из уведомления о первом.

**Приёмка** Сохранить `test/offline/cold_start_and_dead_wifi_test.dart:281` и `test/tariffs_and_auth_recovery_test.dart:256`. Добавить проверку открытого экрана с тарифом 42 в Drift и 49 в отложенном ответе. Без жеста, WS и повторного GET видно сначала 42, затем 49. Повторить смену данных для трёх остальных экранов. После смены фильтра, сеанса или более нового события старый ответ не отображается. При сетевой ошибке локальные строки остаются. Для каждого из 18 путей зафиксировать проверенного получателя обновления либо условие, исключающее локальный первый показ.

## 3.01 Объединить доступ к пользовательским сервисам и условной записи

**Изменение** В настройках получать `UserService` через `userServiceProvider`, как в профиле. Убрать из `UserService` три метода геопозиции после переноса проверок запроса на `WorkLocationRequests.request` и `WorkLocationService.request`. Сохранить проверку `getUserActivity`. Объединить две реализации `_concurrencyOptions` в общем помощнике рядом с `offlineWriteOptions`, сохранив заголовок версии, таймауты и тип ответа.

**Файлы** `lib/screens/settings_screen.dart:4140`, `lib/screens/profile_screen.dart:268`, `lib/services/user_service.dart:19`, `lib/services/user_service.dart:208`, `lib/services/user_service.dart:219`, `lib/services/user_service.dart:227`, `lib/providers/work_location_requests.dart:136`, `lib/services/work_location_service.dart:347`, `lib/services/legal_case_service.dart:19`, `lib/services/receipt_reconcile_service.dart:19`, `lib/utils/offline_write.dart:89`.

**Риск** Запросы собственной геопозиции и запрос точки сотрудника имеют разные контракты. Перед удалением проверить отсутствие потребителей старых методов. Не заменять чтение координат новой отправкой запроса. Оставить обновление аватара в каждом экране, исключить добавление заголовков повтора в обычную условную запись.

**Приёмка** Обновить `test/new_backend_features_test.dart:265`, сохранить `test/work_location_service_test.dart:145`, `test/work_location_ui_test.dart:184`, `test/legal_case_models_and_sheet_test.dart:305` и `test/receipt_reconcile_core_test.dart:630`. Добавить подмену `userServiceProvider` в обоих экранах и проверить по одной загрузке файла или байтов через подмену. Для геопозиции один POST, затем GET по тому же `request_id` до получения точки, просроченная точка скрыта. Для обоих сервисов проверить отсутствие заголовка при пустой версии, точное значение `If-Unmodified-Since` при заданной и передачу 409 вызывающей форме. Для загрузки решения сохранить 120 секунд на отправку и 90 на ответ, для условной записи сверки — 90 на ответ.
