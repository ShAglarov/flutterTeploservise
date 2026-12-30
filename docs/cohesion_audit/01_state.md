# Состояние и локальное хранение Pulse

Этап 1, срез `784e49c2734164c09f3b37bc73c765685fdbd0a3`. Входной перечень получен из Git. Синтаксически разобраны **830 из 830 файлов lib/**, включая 19 файлов генерации. Дополнительно прочитан `pubspec.yaml`. В описи используются пути от корня репозитория и строки этого среза. Сведения о связях описывают статические объявления, обращения и условия в исходниках.

| Раздел | Содержание |
|---|---|
| [Реестр Riverpod](01_state_riverpod.md) | 247 провайдеров и семейств, их владельцы, время жизни, содержание и прямые ссылки |
| [Где используются провайдеры](01_state_refs.md) | Указатель по 382 файлам, с номерами строк |
| [Drift и методы доступа](01_state_drift.md) | Версия 40, 27 таблиц Drift и одна таблица, создаваемая SQL, 56 констант коллекций, 55 секций bootstrap и индекс методов |
| [Офлайн и финансы](01_state_offline.md) | Обновление снимков, входящие события, PendingChanges, OfflineOutbox, отметки чтения, финансовая очередь и черновики |
| [Настройки и файлы](01_state_storage.md) | Все 15 файлов с прямым доступом к SharedPreferences, secure storage, хранилища платформ, тайлы, медиа, дампы и экспорт |

## Что считается самостоятельным владельцем состояния

В реестре учтены также провайдеры зависимостей без собственного изменяемого состояния. Среди 231 ручного объявления есть 131 Provider, 54 FutureProvider, 22 StreamProvider, 23 NotifierProvider и один AsyncNotifierProvider. Ещё 16 привязок сопоставлены по @ProviderFor с @riverpod или @Riverpod в восьми исходных библиотеках. Каждый исходный класс или функция вместе с переменной в .g.dart, базовым классом, обёртками и семейством учитывается один раз. Freezed-модель IncidentFormState в `lib/providers/incident_form_state.dart:8` и её сгенерированная часть представляют значение формы. Состоянием управляет IncidentFormController. Сгенерированные менеджеры Drift относятся к схеме доступа.

Именованный экземпляр семейства учитывается отдельно. В `lib/management_registry/registry_monitor.dart:9` переменная `_subscriptions` хранит результат `registryPageProvider(registryRequest('/subscriptions'))`. Семейство объявлено в `lib/management_registry/registry_service.dart:141`. В файле части библиотеки чтение и подписки находятся в `lib/management_registry/registry_monitor.dart:19`, на строках 318, 457 и 694, инвалидация на строках 467 и 473. Ещё одна инвалидация находится в `lib/management_registry/management_registry_screen.dart:247`. Поэтому счёт по именованным переменным вместе с этим экземпляром даёт 248, по самостоятельным провайдерам и семействам — 247.

В `pubspec.yaml:19` указаны flutter_riverpod и riverpod_annotation, генератор в `pubspec.yaml:78`. Для хранения используются flutter_secure_storage (`pubspec.yaml:22`), кэширование карты, Dio и Hive (`pubspec.yaml:24`), Drift, SQLite и path_provider (`pubspec.yaml:32`), cached_network_image, flutter_cache_manager и shared_preferences (`pubspec.yaml:43`). В lib нет объявлений владельцев на Bloc, Cubit, StateNotifier или ChangeNotifierProvider. Объявления ChangeNotifier, ValueNotifier, контроллеров Flutter, потоков и прикладных классов учтены ниже. Обычные реализации State и ConsumerState, не выделяющие самостоятельную прикладную логику, поля ввода и анимации как отдельные менеджеры не подсчитывались.

## Как связаны основные владельцы

- main восстанавливает TenantService, настраивает сервер и профиль, передаёт ServerManagerNotifier через ProviderScope.overrideWith (`lib/main.dart:87`, `lib/main.dart:122`). Дополнительный ProviderScope для поддержки есть в `lib/screens/legal_info_screen.dart:75`. Auth управляет AuthState, инициализацией, входом, восстановлением без сети и сбросом при смене сервера (`lib/providers/auth_providers.dart:77`, строки 178, 193, 226, 370 и 518). TokenRefreshCoordinator ведёт поколение и общий запрос обновления в `lib/services/base_api_service.dart:244`. OfflineIdentityNotifier управляет выбором БД, TenantService._sessionGeneration в `lib/services/tenant_service.dart:36` передаёт смену сеанса через tenantSessionProvider.
- PermissionStateNotifier в `lib/services/permission_service.dart:97` координирует загрузку снимка из кэша и сервера. UsersNotifier в `lib/providers/user_presence_provider.dart:97` ведёт UsersState, из него строятся usersProvider и usersMapProvider в `lib/services/user_service.dart:253`. Профиль и список пользователей связаны с доступом к офлайн-правке в `lib/providers/offline_edit_permission.dart:18`. WorkLocationRequests в `lib/providers/work_location_requests.dart:62` удерживает точки и таймеры по сотрудникам в памяти запросившего сеанса. WorkLocationService в `lib/services/work_location_service.dart:156` обслуживает политику, привязку и запросы.
- IncidentFilter и allIncidentsProvider в `lib/providers/incident_providers.dart:73` и `lib/providers/incident_providers.dart:97` участвуют в получении моделей списка. IncidentFormController.save в `lib/providers/incident_form_controller.dart:1324` связывает поля и фото с записью обращения. IncidentScheduleManager.updateSchedule в `lib/services/incident_schedule_manager.dart:47` управляет таймерами начала, завершения и срока ГИС, _touchIncidentsInDb на 220 обращается к репозиторию. Лента, переписка, чтение, скрытые авторы и WhatsApp представлены самостоятельными записями в реестре.
- MapData в `lib/providers/map_providers.dart:159` управляет MapDataState, reconcileAfterSync на 337 обновляет карту. NetworkEditorController в `lib/providers/network_editor_controller.dart:556` ведёт NetworkEditorState, историю действий, геометрию здания, узлы и сегменты. Команды saveSegmentAndNodes, saveNode и executeScissorsSplit находятся на 1383, 1736 и 1953. TelemetryOverviewNotifier, IncidentVerificationsSummaryNotifier и BoilerDigitalTwinNotifier в `lib/providers/boiler_digital_twin_provider.dart:55`, на 219 и 314 связывают карту и двойник со сводками, сценариями, измерениями и созданием обращения.
- MobilePushService в `lib/services/mobile_push_service.dart:292` управляет регистрацией, её состоянием и отменой. _AndroidPush на 168 передаёт открытия в поток. WindowsNotificationService в `lib/services/windows_notification_service.dart:48` ведёт доставку, сбой, флаг трея и баннер. Подписки приложения начинаются в `lib/main.dart:154`.

## Контроллеры, общее состояние форм и кэши в памяти

Пять прямых наследников ChangeNotifier в lib — ServerManagerNotifier, ReplayDiagnostics, FinanceSync, DocumentHouseOptions и LiveConflictController. _LocalFinance наследует FinanceSync. ChatCopyFeedback расширяет ValueNotifier. ChatDraftController и _IsoDisplayDateController наследуют TextEditingController. ChatScrollController и _ChatPosition расширяют ScrollController и ScrollPositionWithSingleContext.

В правой колонке даны примеры ссылок на символ или методы владельца. Подробные области финансов и офлайн-сервисов находятся в отдельных разделах выше.

| Символ | Границы и связи | Использование |
|---|---|---|
| `ServerManagerNotifier` `lib/services/server_manager.dart:153` | Выбор сервера, состояние и поток ServerManagerState для главного приложения | `lib/main.dart:101`<br>`lib/screens/add_server_screen.dart:64`<br>`lib/services/server_manager.dart:346` |
| `ReplayDiagnostics` `lib/services/realtime_transport.dart:67` | Фаза повтора, ошибки и счётчики RealtimeTransport для диагностики сокета | `lib/services/realtime_transport.dart:103`<br>`lib/widgets/websocket_diagnostics_sheet.dart:178` |
| `FinanceSync` `lib/finance/finance_sync.dart:6` | Сигналы ChangeNotifier, поток изменений, очередь и доступ к черновикам | `lib/finance/annual/bundles.dart:101`<br>`lib/finance/annual/drafts.dart:98`<br>`lib/finance/annual/screens.dart:203` |
| `_LocalFinance` `lib/finance/finance_offline.dart:23` | Реализация FinanceSync для FinanceApi с FinanceLive и _PendingFinance | `lib/finance/finance_api.dart:117`<br>`lib/finance/finance_pending.dart:7` |
| `DocumentHouseOptions` `lib/widgets/document_house_options.dart:19` | Поиск, выбор вида дома и страницы для фильтра платёжных документов и отчётов | `lib/screens/payment_documents_screen.dart:1002`<br>`lib/screens/reports/report_scope.dart:92`<br>`lib/widgets/document_house_options.dart:251` |
| `LiveConflictController` `lib/widgets/live_conflict_guard.dart:19` | Начальная версия, изменённые поля, снимок сервера и конфликт для редактирования карточек | `lib/screens/account_form_screen.dart:107`<br>`lib/screens/account_gis_screen.dart:43`<br>`lib/screens/announcement_editor_screen.dart:62` |
| `ChatCopyFeedback` `lib/screens/incident_chat_screen.dart:2276` | ID сообщения с индикацией копирования в чате | `lib/screens/incident_chat_screen.dart:62`<br>`lib/widgets/incident_detail/incident_chat_card.dart:57` |
| `ChatDraftController` `lib/utils/chat_resilience.dart:146` | Редактор черновика ChatDraftStorage, режим изменения сообщения | `lib/screens/incident_chat_screen.dart:60`<br>`lib/widgets/incident_detail/incident_chat_card.dart:55` |
| `_IsoDisplayDateController` `lib/screens/tariffs_screen.dart:1430` | Отображение даты тарифа в формате ДД.ММ.ГГГГ при хранении текста ISO | `lib/screens/tariffs_screen.dart:634` |
| `ChatScrollController` `lib/widgets/chat_scroll_physics.dart:44` | Позиционирование переписки и показ ответа | `lib/screens/incident_chat_screen.dart:2350`<br>`lib/screens/whatsapp_dialog_chat_sheet.dart:78`<br>`lib/widgets/chat_scroll_physics.dart:83` |
| `_ChatPosition` `lib/widgets/chat_scroll_physics.dart:75` | Пересчёт позиции при изменении размеров содержимого чата | `lib/widgets/chat_scroll_physics.dart:67` |
| `WhatsappChatArrival` `lib/widgets/whatsapp_chat_scroll.dart:7` | Отслеживание поступивших сообщений и признака показа в переписке | `lib/screens/whatsapp_dialog_chat_sheet.dart:164`<br>`lib/widgets/whatsapp_groups_widgets.dart:1313` |
| `_Focus` `lib/widgets/whatsapp_audio.dart:42` | Остановка активного проигрывателя при смене аудиосообщения | `lib/widgets/whatsapp_audio.dart:46` |
| `RealtimeScreenMixin` `lib/utils/realtime_screen_mixin.dart:9` | Подписки экрана на RealtimeEventBus и освобождение при dispose | `lib/screens/account_details_screen.dart:78`<br>`lib/screens/account_dossier_360_screen.dart:42`<br>`lib/screens/account_form_screen.dart:64` |
| `RealtimeListPatcher` `lib/utils/realtime_list_patcher.dart:14` | Локальное применение событий к окну строк и актуализация выбранных ID | `lib/screens/accounts_list_screen.dart:185`<br>`lib/screens/accounts_mass_screen.dart:217`<br>`lib/screens/address_book_screen.dart:95` |
| `UIUpdateCoalescer` `lib/utils/ui_update_coalescer.dart:7` | Отложенное обновление интерфейса и объединение частых событий | `lib/providers/map_providers.dart:171` |
| `DeliveryWakeup` `lib/utils/delivery_retry.dart:48` | Таймер следующей доставки для SyncWorker и OutboxSyncService | `lib/services/outbox_sync_service.dart:81`<br>`lib/services/sync_worker.dart:94` |
| `IncidentAiState` `lib/widgets/incident_ai_controls.dart:146` | Доступ, отмена и выполнение ИИ-запроса в формах ответа | `lib/screens/incident_ai_settings_screen.dart:46`<br>`lib/widgets/incident_ai_reply.dart:294` |
| `_GoogleVerification` `lib/services/incident_ai_reply_service.dart:934` | Состояние повторной проверки и таймер в сервисе ИИ | `lib/services/incident_ai_reply_service.dart:773` |
| `_DeviceDictation` `lib/services/incident_dictation.dart:51` | Запись, завершение и уровень для ввода обращения с устройства | `lib/services/incident_dictation.dart:33` |
| `_BrowserDictation` `lib/services/incident_dictation_web.dart:16` | Браузерная сессия распознавания речи и таймер | `lib/services/incident_dictation_web.dart:12` |
| `PulseMicrophone` `lib/services/pulse_microphone.dart:14` | Накопление аудио, остановка и отмена записи для Pulse | `lib/widgets/incident_detail/chat_attachment_picker.dart:432`<br>`lib/widgets/pulse_voice_input.dart:39` |
| `PulseTableExport` `lib/widgets/pulse_table_export.dart:46` | Запрос экспорта, диалог и отмена при изменении доступа | `lib/widgets/ai_report_sheet.dart:142`<br>`lib/widgets/pulse_query/result_actions.dart:37`<br>`lib/widgets/pulse_search/results.dart:22` |
| `PulseReviewService` `lib/services/pulse_review_service.dart:71` | Сводка и страницы очереди по статусам, очистка при изменении организации и поколения сеанса | `lib/screens/pulse_review_queue_screen.dart:203`<br>`lib/services/pulse_review_batch.dart:22`<br>`lib/services/pulse_review_service.dart:10` |
| `AccountDossier360Service` `lib/services/account_dossier_360_service.dart:12` | Объединение активного запроса обогащения ГИС в рамках сеанса | `lib/services/account_dossier_360_service.dart:81` |
| `DeviceIdService` `lib/services/device_id_service.dart:54` | ID устройства, сведения о платформе и разделяемая загрузка идентификатора | `lib/services/auth_service.dart:22`<br>`lib/services/base_api_service.dart:448`<br>`lib/services/boiler_house_service.dart:27` |
| `ReceiptPdfGenerator` `lib/services/receipt_pdf_generator.dart:16` | Сохранённые Future загрузки двух начертаний шрифта для PDF | `lib/screens/cashier_detail/cashier_detail_screen.dart:431`<br>`lib/screens/cashier_detail/cashier_receipt_dialog.dart:357`<br>`lib/services/local_report_exports.dart:45` |
| `ReportFetchers` `lib/screens/reports/report_fetchers.dart:7` | Кэш общей сводки и вспомогательных данных разделов конструктора отчётов | `lib/screens/reports/custom_report_screen.dart:28` |
| `_MeterOperationState` `lib/widgets/meters/meter_lifecycle_dialogs.dart:499` | Изменения прибора и последнего показания по событиям во время операции | `lib/widgets/meters/meter_lifecycle_dialogs.dart:601` |
| `_BulkRowEditors` `lib/screens/meters/meter_bulk_readings_screen.dart:57` | Поля строки массового ввода показаний, начальные значения и ошибка сервера | `lib/screens/meters/meter_bulk_readings_screen.dart:151` |
| `ImportPreviewManager` `lib/widgets/import_preview_manager.dart:54` | Сводка и фильтры предпросмотра импорта с полноэкранным режимом | `lib/screens/import_center/import_center_screen.dart:2291`<br>`lib/widgets/import_preview_manager.dart:86` |
| `GisReportSelection` `lib/management_registry/gis_report_screen.dart:285` | Выбранный набор и счётчики категорий отчёта ГИС реестра | `lib/management_registry/gis_report_screen.dart:726` |
| `RegistryMapTarget` `lib/management_registry/map_navigation.dart:10` | Передача команды показа выбранного адреса карте | `lib/management_registry/map_navigation.dart:14`<br>`lib/screens/map_screen.dart:610` |
| `MapHouseRows` `lib/widgets/map_house_rows.dart:36` | Представление пар адресов из RegistryMapSnapshot для отфильтрованных строк карты | `lib/screens/map_screen.dart:6912`<br>`lib/widgets/boiler_house/boiler_house_detail_sheet.dart:311`<br>`lib/widgets/paged_house_list.dart:165` |
| `_TextCache` `lib/widgets/boiler_house/boiler_3d_map_layer.dart:989` | Повторное использование разметки текста в 3D-слое котельных | `lib/widgets/boiler_house/boiler_3d_map_layer.dart:610` |
| `FinanceLiveState` `lib/finance/finance_sync.dart:34` | Подписка экрана на смену данных FinanceApi | `lib/finance/activity/screens.dart:82`<br>`lib/finance/annual/bundles.dart:98`<br>`lib/finance/annual/screens.dart:164` |
| `FinanceSettingEditor` `lib/finance/finance_setup.dart:20` | Общий цикл обновления, черновика и правки финансовых настроек | `lib/finance/finance_policy.dart:6`<br>`lib/finance/finance_setup.dart:353` |
| `_JournalAccess` `lib/finance/journal/screens.dart:105` | Признак доступа к журналу по FinanceSync | `lib/finance/journal/filters.dart:72`<br>`lib/finance/journal/screens.dart:138` |
| `_ReadState` `lib/finance/journal/screens.dart:136` | Запрос, загрузка, ошибка и отложенное обновление экранов журнала | `lib/finance/journal/entry.dart:13`<br>`lib/finance/journal/operations.dart:85`<br>`lib/finance/journal/overview.dart:27` |
| `_EditState` `lib/finance/journal/forms.dart:95` | Правка записи, ожидающее намерение и проверка результата операции журнала | `lib/finance/journal/accounts.dart:692`<br>`lib/finance/journal/forms.dart:761` |
| `_LiveRead` `lib/finance/journal/accounts.dart:81` | Обновления при просмотре финансовых справочников | `lib/finance/journal/accounts.dart:139`<br>`lib/finance/journal/bank_requisites.dart:25` |
| `_DirectoryState` `lib/finance/journal/accounts.dart:137` | Состояние каталогов счетов, истории и периодов | `lib/finance/journal/accounts.dart:344` |
| `_DirectoryState` `lib/finance/payroll/directory.dart:69` | Загрузка, поиск и отложенное обновление справочника зарплатного раздела | `lib/finance/payroll/directory.dart:27` |
| `_DirectoryState` `lib/management_registry/house_duplicates_screen.dart:117` | Поиск, просмотр и правка пар домов в реестре | `lib/management_registry/house_duplicates_screen.dart:114` |
| `JournalPosition` `lib/finance/journal/operations.dart:4` | Фильтры, страница и прокрутка списка операций | `lib/finance/finance_home.dart:256`<br>`lib/finance/journal/operations.dart:43` |
| `_PayrollRead` `lib/finance/payroll/screens.dart:184` | Загрузка расчётов, результат и повторный запрос после сигнала обновления | `lib/finance/payroll/accrual.dart:114`<br>`lib/finance/payroll/contract.dart:15`<br>`lib/finance/payroll/directory.dart:70` |
| `_EditingStatus` `lib/finance/receipts/screens.dart:347` | Передача признака изменения данных через InheritedWidget форме платежа | `lib/finance/receipts/payment_draft.dart:77`<br>`lib/finance/receipts/screens.dart:309` |
| `AdvanceScope` `lib/finance/advances/api.dart:33` | Права, состояние заявки, действия и обновление текущей версии подотчёта | `lib/finance/advances/access.dart:10`<br>`lib/finance/advances/activity.dart:54`<br>`lib/finance/advances/activity_editor.dart:28` |
| `_DraftSlot` `lib/finance/annual/drafts.dart:91` | Сериализация сохранения годового отчёта или комплекта через FinanceSync | `lib/finance/annual/bundles.dart:111`<br>`lib/finance/annual/screens.dart:205` |
| `_DraftStore` `lib/finance/building_year/drafts.dart:21` | Последовательное выполнение операций с черновиком годового отчёта по дому | `lib/finance/building_year/screens.dart:78` |
| `_ReportPreferences` `lib/finance/reports/preferences.dart:5` | Чтение и сохранение фильтров финансовых отчётов | `lib/finance/reports/screens.dart:138` |
| `_Receipts` `lib/finance/payroll/payment_recovery.dart:24` | Восстановление идентификаторов зарплатных платежей | `lib/finance/payroll/payments.dart:117` |
| `_BankDraft` `lib/finance/bank/live.dart:57` | Ключ и обратные вызовы сохранения и восстановления банковского ввода | `lib/finance/bank/confirmation.dart:358`<br>`lib/finance/bank/holds.dart:163`<br>`lib/finance/bank/split.dart:198` |

### Привязанные к представлению данные

- MapScreenState удерживает индексы обращений, маркеры и полилинии, выбор и статусы объектов в `lib/screens/map_screen.dart:149`, геометрию сети и параметры масштаба в `lib/screens/map_screen.dart:254`. Кэш геометрии _parsedBuildingRings в `lib/utils/heating_network_geometry.dart:950` и _ringBounds в `lib/widgets/boiler_house/boiler_3d_map_layer.dart:726` использует Expando. Словарь _pictures в `lib/widgets/house_type_illustration.dart:66` хранит ui.Picture по виду дома и флагу.
- _cachedAccounts в `lib/screens/debt_notices_screen.dart:242` хранит список для работы с претензиями. _overviewCacheKey, _overviewCache и _auxData в `lib/screens/reports/report_fetchers.dart:24` сбрасывает clearReportCaches. _history в `lib/widgets/ai_report_sheet.dart:139` содержит вопросы и ответы. _Session в `lib/widgets/pulse_search/workspace.dart:162` передаёт API, каталог и обновление в панели поиска.
- В финансовых формах _Session в `lib/finance/purchases/screens.dart:268` удерживает доступ и офлайн-идентичность закупки. _Draft в `lib/finance/purchases/drafts.dart:75` координирует автосохранение. _Report и _Composition в `lib/finance/annual/data.dart:32` и `lib/finance/annual/bundles.dart:44` ведут редактируемый годовой отчёт и состав комплекта. _Share в `lib/finance/bank/split.dart:18` и _Line в `lib/finance/payroll/payment_draft.dart:20` удерживают ввод распределения и строки расчёта соответственно.

## Локальные сигналы и состояние страниц

Прямые вхождения ValueNotifier, StreamController и PageStorageKey сгруппированы по владельцу. Включены типы полей и параметров, чтобы видеть передачу сигнала между частями формы. PageStorageKey отмечает привязку состояния виджета к странице.

| Файл | Владелец, тип и строки |
|---|---|
| `lib/finance/annual/screens.dart:178` | `_ArchiveState._checksKey · PageStorageKey:178, 178`<br>`_ArchiveState._show · PageStorageKey:624`<br>`_ArchiveState._submit · PageStorageKey:738` |
| `lib/finance/bank/detail.dart:20` | `_openDetail · ValueNotifier:20`<br>`_Detail.directory · ValueNotifier:67` |
| `lib/finance/bank/screens.dart:160` | `_BankHomeState.directory · ValueNotifier:160` |
| `lib/finance/bank/statement.dart:282` | `_DayCheckState._formTotals · ValueNotifier:282`<br>`_DayCheckState._save · ValueNotifier:316`<br>`_CheckForm.totals · ValueNotifier:556` |
| `lib/finance/finance_setup.dart:652` | `_FinanceSetupState.checks · PageStorageKey:652` |
| `lib/finance/finance_sync.dart:7` | `FinanceSync._events · StreamController:7` |
| `lib/finance/journal/accounts.dart:283` | `_DirectoryState.build · PageStorageKey:283`<br>`_AccountsState.row · PageStorageKey:505`<br>`_HistoryState.row · PageStorageKey:658`<br>`_PeriodsState.row · PageStorageKey:1066` |
| `lib/finance/payroll/directory.dart:219` | `_DirectoryState._directory · PageStorageKey:219` |
| `lib/finance/payroll/employee.dart:42` | `_Employee.build · PageStorageKey:42`<br>`_Employee._contract · PageStorageKey:250`<br>`_Employee._periodMonth · PageStorageKey:348` |
| `lib/finance/payroll/obligations.dart:148` | `_RegisterState._summary · PageStorageKey:148`<br>`_RegisterState._history · PageStorageKey:199` |
| `lib/finance/purchases/documents.dart:58` | `_PurchaseDocumentsState._editing · ValueNotifier:58`<br>`_PurchaseDocumentsState._upload · ValueNotifier:207`<br>`_Upload.live · ValueNotifier:458` |
| `lib/finance/purchases/drafts.dart:89` | `_Draft.message · ValueNotifier:89` |
| `lib/finance/tasks/screens.dart:61` | `_DeskState._dialogChanged · ValueNotifier:61`<br>`_DeskState._dialog · ValueNotifier:391` |
| `lib/management_registry/management_registry_screen.dart:1569` | `_WorkspaceState._results · PageStorageKey:1569` |
| `lib/management_registry/map_registry.dart:367` | `_stream · StreamController:367` |
| `lib/providers/chat_providers.dart:66` | `IncidentChat.build · StreamController:66` |
| `lib/providers/incident_providers.dart:113` | `_ThrottleWithTrailingStreamTransformer.bind · StreamController:113, 129` |
| `lib/providers/management_company_providers.dart:16` | `_companyUpdates · StreamController:16` |
| `lib/screens/boiler_digital_twin_screen.dart:770` | `_BoilerDigitalTwinScreenState._buildSectionViewport · PageStorageKey:770` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:95` | `_CashierDetailScreenState._metersChipNotifier · ValueNotifier:95, 96`<br>`_CashierDetailScreenState._metersExpandTrigger · ValueNotifier:97, 97`<br>`_CashierDetailScreenState._panelRevision · ValueNotifier:103` |
| `lib/screens/cashier_detail/cashier_meters_card.dart:32` | `CashierMetersCard.expandTrigger · ValueNotifier:32` |
| `lib/screens/cashier_detail/cashier_unified_history.dart:676` | `_CashierUnifiedHistoryState._buildLedgerTab · PageStorageKey:676` |
| `lib/screens/import_center/import_center_screen.dart:152` | `_ImportCenterScreenState._uploadProgress · ValueNotifier:152`<br>`_ImportCenterScreenState._stepPipelineBar · PageStorageKey:2400` |
| `lib/screens/incident_chat_screen.dart:2276` | `ChatCopyFeedback · ValueNotifier:2276` |
| `lib/screens/month_readiness_screen.dart:235` | `_MonthReadinessState._body · PageStorageKey:235` |
| `lib/screens/organization_form_screen.dart:50` | `_OrganizationFormScreenState._dirtyNotifier · ValueNotifier:50, 50` |
| `lib/screens/payment_documents_screen.dart:3457` | `_PaymentDocumentsScreenState._buildFilterChips · PageStorageKey:3457` |
| `lib/screens/reports_screen.dart:686` | `_ReportsScreenState._buildReportCatalog · PageStorageKey:686` |
| `lib/screens/settings_screen.dart:2718` | `_SettingsScreenState._buildMainList · PageStorageKey:2718` |
| `lib/screens/whatsapp_broadcast_screen.dart:176` | `_WhatsappBroadcastScreenState._gisPolicy · ValueNotifier:176` |
| `lib/services/background_process_gate.dart:48` | `BackgroundProcessGate._modeController · StreamController:48` |
| `lib/services/data_sync_service.dart:107` | `DataSyncService._recovery · StreamController:107`<br>`DataSyncService._batchAppliedController · StreamController:135` |
| `lib/services/incident_dictation.dart:58` | `_DeviceDictation._level · ValueNotifier:58` |
| `lib/services/incident_dictation_web.dart:24` | `_BrowserDictation.level · ValueNotifier:24` |
| `lib/services/incident_whatsapp_delivery.dart:105` | `_deliveryPage · StreamController:105` |
| `lib/services/mobile_push_service.dart:172` | `MobilePushService._status · ValueNotifier:323`<br>`_AndroidPush.opens · StreamController:172` |
| `lib/services/offline_cache_service.dart:147` | `OfflineCacheService.progress · ValueNotifier:147, 147` |
| `lib/services/offline_tile_warmer.dart:92` | `OfflineTileWarmer.progress · ValueNotifier:92` |
| `lib/services/outbox_sync_service.dart:100` | `OutboxSyncService._activityController · StreamController:100` |
| `lib/services/realtime_event_bus.dart:266` | `RealtimeEventBus._controller · StreamController:266`<br>`RealtimeEventBus._remoteReaders · StreamController:269`<br>`RealtimeEventBus._remoteEvents · StreamController:270`<br>`RealtimeEventBus._appEventController · StreamController:271`<br>`RealtimeEventBus.onEntitiesCoalesced · StreamController:343, 357` |
| `lib/services/realtime_service.dart:65` | `RealtimeService._messageController · StreamController:65, 65`<br>`RealtimeService._reconnectController · StreamController:85`<br>`RealtimeService._forceLogoutController · StreamController:90`<br>`RealtimeService._permissionUpdateController · StreamController:95`<br>`RealtimeService._chatReadController · StreamController:99`<br>`RealtimeService._desktopNotifications · StreamController:102`<br>`RealtimeService._locationPolicy · StreamController:105`<br>`RealtimeService._boilerTelemetryController · StreamController:109`<br>`RealtimeService._boilerTelemetryAlertController · StreamController:113`<br>`RealtimeService._diagnosticsController · StreamController:127`<br>`RealtimeService._connectionStateController · StreamController:151`<br>`RealtimeService._emit · StreamController:296` |
| `lib/services/server_manager.dart:166` | `ServerManagerNotifier._stateController · StreamController:166` |
| `lib/services/server_reachability_service.dart:142` | `ServerReachabilityNotifier._httpProbeSucceededController · StreamController:142, 143`<br>`ServerReachabilityNotifier._interfaceTransitionController · StreamController:144, 145`<br>`ServerReachabilityNotifier.build · StreamController:160, 163` |
| `lib/services/sync_worker.dart:118` | `SyncWorker._activityController · StreamController:118` |
| `lib/services/tenant_service.dart:36` | `TenantService._sessionGeneration · ValueNotifier:36` |
| `lib/services/windows_notification_service.dart:57` | `WindowsNotificationService._delivery · ValueNotifier:57`<br>`WindowsNotificationService._failed · ValueNotifier:58`<br>`WindowsNotificationService._trayEnabled · ValueNotifier:59`<br>`WindowsNotificationService._banner · ValueNotifier:60` |
| `lib/widgets/house_form_dialog.dart:77` | `_HouseFormDialogState._dirtyNotifier · ValueNotifier:77, 77` |
