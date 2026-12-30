# Ось 7. Проверка охвата и имён без второго упоминания

[Выводы по оси 7](02_axis_7.md) · [Распределение исходных файлов по областям](01_files.md)

Файлы и объявления учтены с генерацией. Колонка «Публичные» охватывает именованные объявления верхнего уровня в исходниках без префикса подчёркивания, исключая расширения и файлы генерации. «Одиночные» — строго одно вхождение слова во всём `lib/` и отсутствие входящей привязки символа из другого файла. Последняя колонка считает различные файлы области, для которых есть совпадение последовательности строк с другой библиотекой. Формула отбора и её ограничения указаны в [основном документе](02_axis_7.md). Нули обозначают результат фильтра, а не оценку качества области.

| Область | Файлы | Объявления | Публичные | Одиночные | Файлы с совпадением |
|---|---:|---:|---:|---:|---:|
| A01 · Сессия, пользователи, профиль и права | 27 | 117 | 71 | 0 | 4 |
| A02 · Организации, реквизиты и выбор контекста | 8 | 34 | 19 | 0 | 1 |
| A03 · Настройки, справка и юридические сведения | 15 | 78 | 48 | 0 | 3 |
| A04 · Действия сотрудников, активность и присутствие | 11 | 35 | 16 | 0 | 1 |
| A05 · Рабочая геолокация и расписание | 5 | 48 | 30 | 0 | 0 |
| A06 · Резервные копии, выгрузки и фоновые задания | 6 | 32 | 23 | 1 | 2 |
| B01 · Лицевые счета и массовые изменения | 14 | 73 | 35 | 0 | 5 |
| B02 · Досье, жильцы и регистрация | 11 | 53 | 41 | 0 | 3 |
| B03 · Начисления, тарифы, перерасчёты и закрытие месяца | 18 | 80 | 51 | 1 | 7 |
| B04 · Льготы и субсидии | 2 | 4 | 2 | 0 | 2 |
| B05 · Приборы учёта и показания | 14 | 104 | 68 | 4 | 8 |
| B06 · Карточка кассира и операции по ЛС | 14 | 57 | 41 | 0 | 2 |
| B07 · Платёжные документы, квитанции и сверка | 14 | 117 | 74 | 0 | 8 |
| B08 · QR-платежи, счета и подключение Сбера | 13 | 68 | 43 | 0 | 1 |
| B09 · Задолженность и юридические дела | 7 | 42 | 25 | 0 | 4 |
| B10 · Финансовый аудит начислений | 5 | 42 | 4 | 0 | 1 |
| D01 · ГИС ЖКХ, выгрузки, исполнители и досудебная работа | 28 | 167 | 123 | 2 | 8 |
| D02 · Центр импорта и файлы XLS | 11 | 76 | 57 | 2 | 1 |
| D03 · Сравнение и сопоставление адресов | 10 | 114 | 64 | 1 | 4 |
| D04 · Общие отчёты, секции и реестры продаж | 36 | 134 | 80 | 2 | 8 |
| F00 · Финансы, навигация, API, политика, календарь и синхронизация | 19 | 88 | 36 | 0 | 0 |
| F01 · Денежный журнал и счета | 9 | 111 | 14 | 0 | 0 |
| F02 · Приём платежей, кассовые смены и год кассы | 10 | 100 | 23 | 0 | 0 |
| F03 · Банк, выписки и сверка | 9 | 83 | 1 | 0 | 0 |
| F04 · Сотрудники, начисления и зарплата | 15 | 108 | 9 | 0 | 1 |
| F05 · Закупки, согласование и бюджет | 15 | 126 | 11 | 0 | 1 |
| F06 · Подотчёт, ТМЦ, акты и документы | 35 | 283 | 46 | 0 | 0 |
| F07 · Финансовые задачи, обязательства и напоминания | 7 | 51 | 4 | 0 | 1 |
| F08 · Финансовые отчёты и аналитика РСО | 13 | 72 | 2 | 0 | 0 |
| F09 · Годовая финансово-хозяйственная деятельность | 6 | 34 | 1 | 0 | 1 |
| F10 · Годовая отчётность и комплекты | 9 | 61 | 4 | 0 | 1 |
| F11 · Годовой отчёт УК по дому | 3 | 21 | 1 | 0 | 0 |
| H01 · Карта, метки и тайлы | 14 | 93 | 53 | 1 | 0 |
| H02 · Адресная книга, дома, подъезды и карточка объекта | 34 | 236 | 97 | 0 | 12 |
| H03 · Работы, планы и фиксация по дому | 4 | 33 | 5 | 0 | 3 |
| H04 · Справочник управляющих компаний | 8 | 22 | 11 | 1 | 2 |
| H05 · Реестр УК, мониторинг и размещение ГИС | 30 | 357 | 64 | 0 | 3 |
| H06 · Котельные, телеметрия и цифровой двойник | 30 | 266 | 116 | 2 | 10 |
| H07 · Тепловые сети и редактор схем | 14 | 199 | 149 | 3 | 8 |
| H08 · Оборудование, компоненты и дефекты | 6 | 50 | 31 | 0 | 3 |
| I01 · Инциденты, обращения и их карточки | 39 | 179 | 87 | 0 | 9 |
| I02 · Чат по инциденту и прочтение сообщений | 16 | 62 | 38 | 0 | 3 |
| I03 · ИИ-ответы на обращения и диктовка | 11 | 59 | 32 | 0 | 0 |
| I04 · Печать и отчёты по инцидентам | 5 | 19 | 16 | 0 | 0 |
| I05 · WhatsApp, рассылки, доставки и черновики | 17 | 137 | 74 | 0 | 5 |
| I06 · Объявления | 4 | 16 | 12 | 0 | 2 |
| K01 · Запуск, оболочка и вкладки | 3 | 12 | 7 | 0 | 0 |
| K02 · Тема и общие UI-компоненты | 22 | 90 | 57 | 0 | 2 |
| K03 · HTTP, доступность сети и адрес сервера | 19 | 80 | 74 | 0 | 0 |
| K04 · Локальная БД и идентичность | 6 | 317 | 36 | 0 | 0 |
| K05 · Синхронизация, очередь, кэш и офлайн | 24 | 113 | 82 | 2 | 2 |
| K06 · События в реальном времени | 12 | 58 | 39 | 0 | 1 |
| K07 · Уведомления и платформенные push-сервисы | 6 | 28 | 19 | 0 | 0 |
| K08 · Файлы, медиа, печать и экспорт | 26 | 55 | 43 | 0 | 0 |
| K09 · Платформа, диагностика и форматирование | 10 | 89 | 64 | 0 | 1 |
| K10 · Обновления и установщики | 10 | 51 | 36 | 0 | 0 |
| P01 · Поиск, команды и голосовой помощник Pulse | 26 | 130 | 49 | 0 | 1 |
| P02 · Очередь проверки и пакетная обработка Pulse | 5 | 25 | 19 | 0 | 0 |
| P03 · ИИ-аналитика и отчёты | 10 | 65 | 26 | 0 | 2 |
| Всего | 830 | 5454 | 2403 | 22 | 147 |

## 22 одиночных имени

Проверены все 449 Dart-файлов вне `lib/` в каталогах `test/`, `integration_test/` и `tool/`. Указано одно место с упоминанием при наличии. Имя в тесте само по себе не подтверждает выполнение. Случаи с отдельным конструктором и совпадающими именами разобраны в [основном документе](02_axis_7.md).

| Область | Имя | Объявление | За пределами lib |
|---|---|---|---|
| A06 | `restoreAndVerifyLocalDumpZip` | `lib/services/full_dump_platform_native.dart:246` | `test/full_dump_service_test.dart:89` |
| B03 | `tariffMonthNames` | `lib/utils/tariff_rates.dart:19` | Нет |
| B05 | `accountMetersProvider` | `lib/providers/meter_providers.dart:51` | Нет |
| B05 | `meterStatsProvider` | `lib/providers/meter_providers.dart:57` | Нет |
| B05 | `meterSettingsProvider` | `lib/providers/meter_providers.dart:62` | Нет |
| B05 | `meterCatalogProvider` | `lib/providers/meter_providers.dart:68` | Нет |
| D01 | `gisBoilerHousesProvider` | `lib/screens/gis_screen.dart:102` | Нет |
| D01 | `gisBoolLabel` | `lib/utils/gis_dictionaries.dart:146` | Нет |
| D02 | `importPolicySchemaProvider` | `lib/services/import_center_service.dart:30` | Нет |
| D02 | `importOverviewStatsProvider` | `lib/services/import_center_service.dart:36` | `test/offline/session_scope_test.dart:224` |
| D03 | `QuickEditAddressDrawer` | `lib/widgets/address_matcher_widgets.dart:703` | Нет |
| D04 | `fmtMoney` | `lib/screens/reports/report_utils.dart:19` | Нет |
| D04 | `aggregateTurnoverDocsRange` | `lib/screens/reports/report_utils.dart:126` | `test/financial_reports_analytics_test.dart:451` |
| H01 | `isBoilerOnlyIncident` | `lib/providers/map_providers.dart:757` | `test/organization_function_test.dart:457` |
| H04 | `managementCompanyDetailProvider` | `lib/providers/management_company_providers.dart:55` | `test/realtime/company_live_read_test.dart:98` |
| H06 | `findHouse3DAtScreenPoint` | `lib/widgets/boiler_house/boiler_3d_map_layer.dart:439` | `test/boiler_3d_and_supply_return_test.dart:86` |
| H06 | `findBoiler3DAtScreenPoint` | `lib/widgets/boiler_house/boiler_3d_map_layer.dart:489` | Нет |
| H07 | `computeBBox` | `lib/utils/heating_network_geometry.dart:129` | Нет |
| H07 | `findDownstreamHouseIdsLocal` | `lib/utils/heating_network_geometry.dart:706` | `test/heating_network_sync_test.dart:349` |
| H07 | `defaultBoilerBuildingFootprint` | `lib/utils/heating_network_geometry.dart:1156` | `test/boiler_3d_and_supply_return_test.dart:72` |
| K05 | `outboxChatItemsProvider` | `lib/repositories/offline_outbox_repository.dart:124` | Нет |
| K05 | `offlineLostMessage` | `lib/utils/offline_write.dart:28` | Нет |

## Имена асинхронных методов

Дополнительный текстовый фильтр для 811 исходных файлов без генерации. Из 1 162 строк с отступом два пробела, необязательным `static`, типом `Future` или `Stream` с необязательным однострочным параметром типа без скобок, публичным именем и открывающей скобкой отобраны 55 имён, встретившихся ровно один раз в `lib/`. Строки с `@override` в предыдущих 28 символах исключены. Это фильтр кандидатов по написанию. Метод может быть доступен через интерфейс пакета или внешний клиент. Многострочные сигнатуры, другие отступы, скрытые за псевдонимом типы и одноимённые методы могут не пройти фильтр.

Колонка справа фиксирует первое текстовое совпадение вне `lib/` в той же выборке из 449 Dart-файлов. У 16 имён оно есть. Например, `previewValue` в `test/address_compare_test.dart:3003` — локальный Finder без связи с `MeterService.previewValue`. Эта колонка не является измерением покрытия тестами.

| Область | Метод | Объявление | Совпадение имени вне lib |
|---|---|---|---|
| A01 | `clearEverything` | `lib/services/secure_storage_service.dart:210` | Нет |
| A01 | `saveAddressMatcherCredentials` | `lib/services/secure_storage_service.dart:248` | `test/address_compare_test.dart:82` |
| A01 | `clearAddressMatcherCredentials` | `lib/services/secure_storage_service.dart:352` | `test/address_compare_test.dart:152` |
| A01 | `getSavedAt` | `lib/services/user_cache_service.dart:64` | `test/offline/offline_access_test.dart:39` |
| A01 | `deleteAvatar` | `lib/services/user_service.dart:70` | Нет |
| A01 | `blockUser` | `lib/services/user_service.dart:193` | Нет |
| A01 | `unblockUser` | `lib/services/user_service.dart:198` | Нет |
| A01 | `deleteUser` | `lib/services/user_service.dart:203` | Нет |
| A01 | `getActiveUserLocations` | `lib/services/user_service.dart:208` | `test/new_backend_features_test.dart:285` |
| A01 | `getLatestUserLocation` | `lib/services/user_service.dart:219` | `test/new_backend_features_test.dart:286` |
| A01 | `pingUserLocation` | `lib/services/user_service.dart:227` | `test/new_backend_features_test.dart:287` |
| A02 | `getOne` | `lib/services/organization_service.dart:49` | Нет |
| B01 | `previewFile` | `lib/services/accounts_bulk_service.dart:454` | Нет |
| B01 | `importRows` | `lib/services/accounts_bulk_service.dart:692` | `test/web_upload_and_export_test.dart:248` |
| B05 | `getVerificationDue` | `lib/services/meter_service.dart:263` | Нет |
| B05 | `previewValue` | `lib/services/meter_service.dart:474` | `test/address_compare_test.dart:3003` |
| B07 | `getBatches` | `lib/services/receipt_reconcile_service.dart:98` | Нет |
| B09 | `getLegalCases` | `lib/services/legal_case_service.dart:38` | Нет |
| B09 | `bulkMarkStage` | `lib/services/legal_case_service.dart:185` | Нет |
| D01 | `uploadWorksTemplates` | `lib/services/gis_service.dart:483` | Нет |
| D01 | `importPortalBundle` | `lib/services/gis_service.dart:546` | Нет |
| D01 | `uploadPlanTemplates` | `lib/services/gis_service.dart:816` | Нет |
| D01 | `uploadReportTemplates` | `lib/services/gis_service.dart:871` | Нет |
| D04 | `exportPdf` | `lib/screens/reports/report_export.dart:118` | Нет |
| D04 | `exportCsv` | `lib/screens/reports/report_export.dart:1392` | Нет |
| H01 | `showHouseFootprintDialog` | `lib/screens/map_screen.dart:455` | `test/map_house_panel_test.dart:311` |
| H02 | `getSavedLocationByUUID` | `lib/services/location_service.dart:470` | `test/directory_contract_test.dart:81` |
| H02 | `detectLocationBuildingFootprint` | `lib/services/location_service.dart:543` | Нет |
| H02 | `transferAccounts` | `lib/services/location_service.dart:710` | Нет |
| H02 | `countAccounts` | `lib/services/location_service.dart:793` | `test/directory_contract_test.dart:40` |
| H02 | `lookupAccount` | `lib/services/location_service.dart:801` | Нет |
| H02 | `getAccounts` | `lib/services/location_service.dart:816` | Нет |
| H02 | `batchCreateSavedLocations` | `lib/services/location_service.dart:861` | Нет |
| H04 | `countManagementCompanies` | `lib/services/management_company_service.dart:22` | `test/directory_contract_test.dart:45` |
| H06 | `countBoilerHouses` | `lib/services/boiler_house_service.dart:65` | `test/directory_contract_test.dart:44` |
| H06 | `detectBoilerHouseBuildingFootprint` | `lib/services/boiler_house_service.dart:390` | Нет |
| H06 | `fetchTrends` | `lib/services/telemetry_service.dart:262` | `test/offline/operations_after_bootstrap_test.dart:343` |
| H06 | `fetchEvents` | `lib/services/telemetry_service.dart:275` | Нет |
| H07 | `updateNode` | `lib/services/heating_network_service.dart:195` | Нет |
| H07 | `updateSegment` | `lib/services/heating_network_service.dart:220` | Нет |
| I01 | `batchUpdateIncidents` | `lib/services/incident_service.dart:365` | Нет |
| I01 | `batchCreateIncidents` | `lib/services/incident_service.dart:378` | Нет |
| I02 | `downloadAttachment` | `lib/services/comment_service.dart:129` | Нет |
| I04 | `downloadShiftPdf` | `lib/services/incident_report_service.dart:169` | Нет |
| I04 | `downloadPeriodPdf` | `lib/services/incident_report_service.dart:207` | Нет |
| I05 | `listAccountPhones` | `lib/services/whatsapp_broadcast_service.dart:473` | Нет |
| K05 | `hasUnsyncedForOrganization` | `lib/repositories/offline_outbox_repository.dart:439` | Нет |
| K05 | `markSyncing` | `lib/repositories/offline_outbox_repository.dart:476` | `test/offline/queue_cancellation_test.dart:145` |
| K05 | `clearAllCachedData` | `lib/repositories/sync_repository.dart:2010` | Нет |
| K05 | `clearAllDomainCacheTables` | `lib/repositories/sync_repository.dart:2024` | `test/realtime/data_sync_all_entities_test.dart:256` |
| K05 | `clearPendingQueue` | `lib/repositories/sync_repository.dart:2628` | Нет |
| K05 | `detachLocationFromIncidents` | `lib/repositories/sync_repository.dart:3064` | Нет |
| K05 | `watchRecords` | `lib/services/offline_cache_store.dart:438` | Нет |
| K05 | `collectionSavedAt` | `lib/services/offline_cache_store.dart:875` | Нет |
| K08 | `rasterPages` | `lib/services/print_service.dart:757` | Нет |
