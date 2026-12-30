# Состояние экранов и подтверждение записей

[Полный план и зависимости](04_unification_plan.md) · [Указатель по ID](04_traceability.md)

## 1.12 Разделить отмену создания ЛС и удаление подтверждённого счёта

**Изменение** В `_confirmDelete` сохранить снимок команды создания временного ЛС. Для списка и экрана очереди вынести в `SyncRepository` общую проверку по образцу `cancelPendingChange`. В одной транзакции с повторным чтением разрешать отмену только для той же команды в статусе `pending` без `firstAttemptField` и `lastAttemptAt`. Удалять её вместе с локальной записью. Из `OfflineAccounts.delete` возвращать фактический исход вместо безусловного `sent`.

**Файлы** `lib/screens/accounts_list_screen.dart:1981`, `lib/screens/accounts_list_screen.dart:2002`, `lib/screens/sync_queue_screen.dart:59`, `lib/repositories/offline_accounts.dart:75`, `lib/repositories/sync_repository.dart:2537`, `lib/repositories/sync_repository.dart:2594`, `lib/repositories/sync_repository.dart:2810`, `lib/services/sync_worker.dart:980`.

**Риск** После захвата или потери ответа сервер мог принять создание. Сохранить команду и ключ повтора, объяснить ожидание сверки. При смене ID или состава правок обновить список и запросить новое подтверждение. Блокировать отмену при зависимых операциях до их разбора.

**Приёмка** К `test/offline/offline_cache_test.dart:179` и `test/offline/sync_worker_test.dart:374` добавить гонку с открытым диалогом. До захвата отмена убирает строку и команду, POST отсутствует. При удержанном ответе 201, после потери ответа и после замены ID старое подтверждение не сообщает об удалении и не отправляет DELETE. После сверки виден один серверный ЛС, удалить его можно новым действием.

## 2.03 Сохранить правки ЛС при обновлении списка, конфликте и замене ID

**Изменение** При подтверждении POST в одной транзакции сохранить соответствие временного и серверного ID для текущего владельца, перенести очередь через `remapPendingEntityId`, обновить базовую версию и наложить более поздние правки на ответ. В `OfflineAccounts.update` разрешать ID открытой формы перед записью. В `_loadAccounts` и при событиях объединять страницу с локальными созданиями и изменениями по ID с учётом дома, поиска и страницы. Для `conflict` показывать действие разбора и отдельно серверную версию.

**Файлы** `lib/screens/account_form_screen.dart:357`, `lib/repositories/offline_accounts.dart:55`, `lib/repositories/sync_repository.dart:2780`, `lib/repositories/sync_repository.dart:2821`, `lib/services/sync_worker.dart:474`, `lib/services/sync_worker.dart:986`, `lib/services/offline_cache_store.dart:274`, `lib/screens/accounts_list_screen.dart:226`, `lib/screens/accounts_list_screen.dart:385`, `lib/widgets/pending_conflict_dialog.dart:48`.

**Риск** Правку можно включить в создание только до первой попытки. Позже сохранить отдельный PUT. При отсутствии и родительской команды, и соответствия ID оставить ввод в форме и предложить перечитать ЛС. Сохранять локальную версию до решения конфликта.

**Приёмка** Расширить `test/offline/offline_pd_accounts_e2e_test.dart:437` и `test/offline/sync_worker_test.dart:193`. Удержать отправку и вернуть старый GET. В общем списке и по дому видны подходящие локальные ЛС и новое ФИО без дублей. Сохранить форму, открытую до подтверждения POST, после замены ID. Уходит один PUT на серверный ID с актуальной версией. При 409 и 412 список и очередь показывают конфликт, обе версии доступны, до решения повторов нет.

## 2.04 Обновлять открытый выбор ЛС в уведомлениях о долге

**Изменение** Передавать из `_preloadAccounts` в `_AccountPickerDialogState` наблюдаемую страницу с номером версии. После события `account` повторять текущий поиск, сбрасывать устаревшие страницы и игнорировать ответы предыдущей версии. Перед `onPick` после запроса платёжных документов заново сверять выбранный ID и подпись с актуальным результатом.

**Файлы** `lib/screens/debt_notices_screen.dart:311`, `lib/screens/debt_notices_screen.dart:444`, `lib/screens/debt_notices_screen.dart:2451`, `lib/screens/debt_notices_screen.dart:2533`, `lib/screens/debt_notices_screen.dart:2575`, `lib/screens/debt_notices_screen.dart:2593`, `lib/screens/debt_notices_screen.dart:2675`, `lib/screens/debt_notices_screen.dart:2695`.

**Риск** Отсутствие ЛС на первой странице не доказывает удаление. Для удалённого поиска сверять по ID, при подтверждённом удалении предложить повторный выбор. Сохранить ввод, расчёт долга и периода по документам выбранного ЛС.

**Приёмка** В `test/debt_notices_mass_announcements_test.dart:113` добавить короткий список и список свыше 200 ЛС. Не закрывая выбор, изменить ФИО и номер, доставить событие и затем старую страницу. Пустой и введённый запросы отражают обновление, выбор возвращает новую подпись и прежние сумму и период при неизменных документах. Удалить ЛС во время загрузки документов и убедиться, что он не подставлен.

## 2.05 Согласовать поля дома и последнее измерение котельной при чтении без сети

**Изменение** Из `_mapLocationToResponse` выделить общее преобразование `SavedLocationDb` для репозитория и `_locationsToApi`, включая все 17 пропускаемых полей. Принятые реальные кадры WebSocket сводки и двойника и ответы HTTP проводить через `TelemetryService.cacheLatestLocally`. Перед публикацией и записью сверять область, котельную и актуальность запроса. В транзакции сравнивать `measuredAt` с сохранённым временем, одинаковый кадр записывать один раз.

**Файлы** `lib/repositories/sync_repository.dart:2240`, `lib/repositories/sync_repository.dart:3434`, `lib/services/offline_cache_store.dart:1269`, `lib/services/location_service.dart:456`, `lib/providers/boiler_digital_twin_provider.dart:180`, `lib/providers/boiler_digital_twin_provider.dart:434`, `lib/providers/boiler_digital_twin_provider.dart:474`, `lib/services/telemetry_service.dart:40`, `lib/services/telemetry_service.dart:83`, `lib/services/telemetry_service.dart:182`.

**Риск** Сохранить ключи ФИАС, отдельную загрузку фото и фильтры карты. Исключить тренажёр из записи реальных измерений, сохранять число тревог при отсутствии его в кадре и учитывать более свежий снимок начальной загрузки.

**Приёмка** К `test/large_house_directory_test.dart:227` добавить сравнение заполненных 17 полей через репозиторий и офлайн-ответы списка и карточки без объекта на карте. В `test/offline/operations_after_bootstrap_test.dart:339` и `test/twin_v2_regression_test.dart:214` добавить свежий реальный кадр, его повтор, запоздалый HTTP и учебный кадр. После открытия без сети в сводке проверить последний реальный замер с отметкой офлайн и сохранённое число тревог. В двойнике сверить только замер в `latest`. Число тревог двойника определяется по `twin.activeEvents.length`.

## 2.06 Объединить создание инцидента и сохранить открытую карточку при замене ID

**Изменение** Перенести из обеих форм сброс котельной и флагов остановки отопления и горячей воды без РСО в `IncidentFormController.save`. Подключить карту и журнал к одному потоку `watchAllIncidents` на область до их отдельных ограничителей частоты. Сверить контракт `local_uuid` в POST и событиях, при поддержке провести его через `IncidentCreate`. В `acknowledgeIncident` вместе с `resolveTemporaryId` фиксировать связь ID, по которой карточка и чат переключатся на серверный ID до обработки исчезновения временной строки.

**Файлы** `lib/screens/incident_form_screen.dart:411`, `lib/widgets/house_incident_form_dialog.dart:118`, `lib/providers/incident_form_controller.dart:1324`, `lib/models/incident_models.dart:579`, `lib/services/incident_service.dart:93`, `lib/services/sync_worker.dart:739`, `lib/providers/map_providers.dart:220`, `lib/providers/incident_providers.dart:97`, `lib/repositories/sync_repository.dart:293`, `lib/repositories/sync_repository.dart:838`, `lib/repositories/sync_repository.dart:1115`, `lib/repositories/sync_repository.dart:1591`, `lib/screens/incident_detail_screen.dart:1001`.

**Риск** Без общего UUID сопоставлять записи только по подтверждению POST. До него возможны две строки. Сохранить тело и ключ уже начатой отправки, проверки прав и отдельное подтверждение закрытия. При действительном удалении карточка по-прежнему закрывается.

**Приёмка** В `test/map_ui_and_uk_incidents_test.dart:60` сравнить создание из дома и полной формы с РСО и без неё. К `test/offline/sync_worker_test.dart:245` и `test/offline/sync_repository_offline_test.dart:115` добавить открытые карту, журнал и карточку, событие до и после ответа и повтор события. При общем UUID дубля нет с первого события, без него после ответа остаётся одна строка 500. Карточка остаётся открытой, комментарий 77 привязан к 500. Для одного уведомления Drift счётчик показывает одну сборку общего списка.

## 2.07 Согласовать черновик и статус отправки в карточке и полном чате

**Изменение** Связать оба `ChatDraftController` с одним версионируемым черновиком сотрудника, организации и инцидента, перенести его при замене ID. Объединить `_send` и показ выбранного файла через `PendingChatAttachment`. Очищать только отправленную версию. В `incidentChatProvider` дополнить чтение `activeChatItems` статусом зависимого текста из `PendingChanges` по `temp_comment_id`, включить изменения статуса в `chatChanges` и сравнение результатов. Убрать невостребованную обёртку `outboxChatItemsProvider`.

**Файлы** `lib/utils/chat_resilience.dart:146`, `lib/screens/incident_chat_screen.dart:1711`, `lib/screens/incident_chat_screen.dart:2177`, `lib/widgets/incident_detail/incident_chat_card.dart:926`, `lib/widgets/incident_detail/incident_chat_card.dart:1731`, `lib/widgets/incident_detail/chat_attachment_picker.dart:373`, `lib/providers/chat_providers.dart:86`, `lib/providers/chat_providers.dart:311`, `lib/providers/chat_providers.dart:447`, `lib/repositories/offline_outbox_repository.dart:124`, `lib/repositories/sync_repository.dart:780`, `lib/models/incident_models.dart:1072`.

**Риск** При ошибке сохранить новый ввод и доступ к исходному черновику. Отделить редактирование реплики от нового текста. Действия повтора и удаления направлять владельцу исходной команды с проверкой прав, исключить постановку копии во вторую очередь.

**Приёмка** К `test/incident_chat_drafts_test.dart:100` и `test/incident_chat_compact_test.dart:685` добавить переход из карточки в полный чат с текстом и файлом. После отправки и возврата поля очищены от отправленного, новый ввод за время ожидания сохранён. В `test/offline/resilient_chat_and_unified_sync_test.dart:686` добавить текст временного инцидента и ответ 422 после замены ID. Оба вида и центр показывают отказ вместо ожидания. При успешной доставке вложения без эха в каждом виде одна реплика.

## 2.08 Различать сохранение и подтверждение показания, требовать ревизию начисления

**Изменение** Использовать `accountMetersProvider`, `meterStatsProvider` и `meterSettingsProvider` в кассе, реестре и настройках, убрать дублирующие загрузки этих данных и неиспользуемый `meterCatalogProvider`. В `_watchMeterChanges` сохранить проверку `affectsMeterAccount` и добавить `affectsMeter` по приборам текущего ЛС из последней сводки. В `meterStatsProvider` добавить события `meter_settings` и `meter_gis_batch`. Временное показание пометить как ожидающее отправки. После подтверждения той же команды в `acceptMutation` один раз предложить «Проверить начисление» через `previewAfterReading`. В `BillingScreen` разрешать применение только по `ChargePreview.toCommand` из готовой сверки или предпросмотра для текущего выбора. При отсутствии ревизии предложить повторную проверку.

**Файлы** `lib/providers/meter_providers.dart:41`, `lib/providers/meter_providers.dart:51`, `lib/providers/meter_providers.dart:58`, `lib/providers/meter_providers.dart:68`, `lib/screens/meters/meters_screen.dart:101`, `lib/screens/meters/meters_screen.dart:186`, `lib/widgets/meters/meter_settings_dialog.dart:113`, `lib/screens/cashier_detail/cashier_meters_card.dart:103`, `lib/screens/cashier_detail/cashier_meters_card.dart:136`, `lib/screens/cashier_detail/cashier_meters_card.dart:179`, `lib/services/offline_mutation_router.dart:760`, `lib/repositories/outbox_projection.dart:229`, `lib/screens/cashier_detail/cashier_detail_screen.dart:1495`, `lib/screens/billing_screen.dart:347`, `lib/screens/billing_screen.dart:429`, `lib/services/resource_billing_service.dart:125`.

**Риск** Сохранить введённую сумму, проверку статуса показания, ЛС, периода, ресурса, сеанса, прав и связи. Не запускать начисление автоматически. При смене выбора или 409 сбросить сверку. Для отложенного расчёта сохранить отдельную проверку снимка и ключ повтора.

**Приёмка** К `test/meters_core_and_cashier_test.dart:895` добавить отложенное показание, подтверждение и повтор события. Предложение появляется один раз только для открытого подходящего ЛС. В варианте `test/meters_core_and_cashier_test.dart:1034` подать `meter_value` с известным `meter_id` 101 без родителя и `account_id`. Приборы обновляются один раз, сумма сохранена, платёжный документ повторно не загружается. Отдельно подать `meter_settings` и `meter_gis_batch`. Для каждого события статистика загружается один раз, для первого настройки также обновляются один раз. В `test/management_workflows_test.dart:443` добавить валидный ответ `summary` по образцу `test/management_workflows_test.dart:423`. Отмена обходится без POST, подтверждение отправляет один POST с `location_id` 42 и полученной `preview_revision`. Отдельно проверить отсутствие предпросмотра и отказ `summary` с 404, 405 либо с `connectionError` из-за отсутствия маршрута (`test/management_workflows_test.dart:29`). До новой сверки и подтверждения POST начисления отсутствует. Проверить ревизию и 409 в `test/resource_billing_test.dart:202` и `test/resource_billing_test.dart:231`, блокировки и повтор с той же ревизией в `test/offline/offline_billing_test.dart:180` и `test/offline/offline_billing_test.dart:206`.
