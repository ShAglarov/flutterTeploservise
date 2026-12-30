# План работ по сеансу и правам доступа

[Полный план и зависимости](04_unification_plan.md) · [Указатель по ID](04_traceability.md)

## 1.01 Согласовать онлайн-вход, автономный профиль и завершение сеанса

**Изменение** Через `Auth._changeSession` упорядочить смену учётных данных. До запроса зафиксировать сервер, имя и владельца по активному сеансу, включая случай пустого кэша профиля. После подтверждённой смены пароля заменить проверочное значение в `OfflineAuthVaultService` и удалить старый быстрый вход. После подтверждения удаления аккаунта независимо очистить его автономную запись, быстрый вход и настройки приватности, завершить выход даже при ошибке одного шага. При новом входе с `refresh_token == null` или пустой строкой удалить прежнее значение в обоих хранилищах.

**Файлы** `lib/providers/auth_providers.dart:84`, `lib/providers/auth_providers.dart:393`, `lib/providers/auth_providers.dart:551`, `lib/services/auth_service.dart:47`, `lib/services/offline_auth_vault_service.dart:286`, `lib/services/offline_auth_vault_service.dart:366`, `lib/services/saved_credentials_service.dart:64`, `lib/screens/profile_screen.dart:156`, `lib/screens/account_deletion_screen.dart:88`, `lib/screens/account_deletion_screen.dart:115`.

**Риск** Обычный выход должен сохранить автономный профиль и очереди. Не удалять одноимённые записи других серверов. При сбое замены отключить локальный вход для этой записи до подтверждённого входа с сетью. Сохранить отдельные правила ротации токенов уже открытого сеанса.

**Приёмка** Расширить `test/offline/offline_full_stack_test.dart:274`, `test/app_store_compliance_test.dart:438` и `test/offline/cold_start_and_dead_wifi_test.dart:193`. Добавить проверку смены пароля с отказом и с успехом. При отказе старый пароль работает без сети, после успеха принимается только новый. Повторить вход того же сотрудника без refresh-токена, выйти и войти автономно, старый токен не восстанавливается. Удалить один из двух одинаковых логинов при пустом кэше и таймауте очистки согласий. Выход завершён, только удалённый профиль недоступен обоими способами.

## 1.02 Привязать быстрый вход, ключи и согласия к владельцу и адресу

**Изменение** Сохранять в `SavedCredential` фактический нормализованный `currentBaseUrl` вместе с ID сервера. В `_loginWithSaved` после выбора сервера сверять адрес до подстановки пароля. Разделить ключи сравнения адресов и согласия по серверу, организации, сотруднику и провайдеру. При смене владельца очищать поля формы и отбрасывать поздние чтения. В `_startComparison` и при обогащении включать секреты только для выбранного провайдера с действующим согласием.

**Файлы** `lib/services/server_manager.dart:124`, `lib/services/server_manager.dart:278`, `lib/services/saved_credentials_service.dart:5`, `lib/screens/login_screen.dart:81`, `lib/screens/login_screen.dart:857`, `lib/services/secure_storage_service.dart:271`, `lib/services/secure_storage_service.dart:310`, `lib/services/secure_storage_service.dart:341`, `lib/services/secure_storage_service.dart:372`, `lib/screens/address_compare_screen.dart:386`, `lib/screens/address_compare_screen.dart:813`, `lib/screens/address_compare_screen.dart:2722`, `lib/screens/account_deletion_screen.dart:98`.

**Риск** Учесть адрес из `API_BASE_URL`. Переименование сервера без изменения адреса сохраняет быстрый вход. Для прежних записей без доказуемой привязки запросить повторный ввод и согласие, исключить автоматический перенос общих секретов первому вошедшему.

**Приёмка** Расширить `test/phase3_flutter_audit_test.dart:157`, `test/address_compare_test.dart:1506` и `test/address_compare_test.dart:1605`. Добавить переименование и замену URL при том же ID. Во втором случае нет автоподстановки и запроса со старым паролем. Поочерёдно сменить сотрудника, организацию и сервер. Поля чужих ключей пусты, требуется собственное согласие. В перехваченном `config` нет ключей отключённого провайдера или провайдера с отозванным согласием.

## 1.03 Отделить версию полномочий от результата их проверки

**Изменение** В `PermissionStateNotifier` применять единое правило версии для HTTP и WS в пределах сеанса, записывать в кэш и автономный профиль только принятый снимок в порядке публикации. Вместо глобальной `lastPermissionLoadError` публиковать для текущего сеанса состояние проверки и её результат даже при неизменных правах. В журнале действий по `permissionsStale` временно скрывать данные, после проверки сверять `actionLogRead`. Для одиночного `user_permission` при догрузке запрашивать актуальные права до транзакции Drift и фиксации курсора.

**Файлы** `lib/services/permission_service.dart:111`, `lib/services/permission_service.dart:179`, `lib/services/permission_service.dart:199`, `lib/services/permission_service.dart:249`, `lib/services/permission_service.dart:315`, `lib/services/offline_auth_vault_service.dart:325`, `lib/providers/auth_providers.dart:127`, `lib/screens/action_log_list_screen.dart:131`, `lib/screens/action_log_list_screen.dart:472`, `lib/services/data_sync_service.dart:248`, `lib/services/data_sync_service.dart:703`, `lib/services/sync_service.dart:142`, `lib/main.dart:615`, `lib/main.dart:897`.

**Риск** Сохранить идентичность равных снимков и фильтры журнала. Не понижать известную версию ответом без версии. При ошибке показывать возможность повтора, не подтверждать актуальность кэша и не продвигать курсор за неприменённое изменение. Отбрасывать завершения проверок предыдущего сеанса.

**Приёмка** Расширить `test/finance_permissions_refresh_test.dart:51`, `test/action_journal_test.dart:66` и `test/realtime/incremental_recovery_test.dart:103`. Добавить HTTP v4 после WS v5, в памяти и обоих хранилищах остаётся v5. После стороннего 403 и идентичного ответа журнал доступен с прежним фильтром, при реальном отзыве закрыт. Пропустить WS, вернуть только `user_permission` при кратком возврате. Сбой оставляет повтор доступным, после успеха меню отражает новые права без перезапуска.

## 1.04 Проверять сеанс и права до запуска обеих очередей

**Изменение** До `probeOnAppResume` запомнить эпоху сеанса, владельца и поколение `BackgroundProcessGate`. После ожидания и в подписке на связь не разрешать переход в `active` из `transitioning` или `login`, игнорировать устаревшие результаты. В `_resumeQueues` требовать успешной проверки прав и актуального профиля того же сотрудника и организации. Сбрасывать допуск к отправке при смене сеанса и потере связи. В `SyncWorker` и `OutboxSyncService` проверять его на старте и перед каждой отправкой, включая таймер, новую запись и ручной повтор.

**Файлы** `lib/main.dart:177`, `lib/main.dart:236`, `lib/main.dart:514`, `lib/main.dart:529`, `lib/main.dart:823`, `lib/providers/auth_providers.dart:536`, `lib/services/background_process_gate.dart:56`, `lib/services/user_service.dart:286`, `lib/services/reconnect_sync.dart:22`, `lib/services/sync_worker.dart:204`, `lib/services/sync_worker.dart:246`, `lib/services/outbox_sync_service.dart:169`, `lib/services/outbox_sync_service.dart:215`.

**Риск** Не заблокировать сам запрос профиля и прав при восстановлении связи. Разрешить переход из `offline` при неизменном владельце. При неопределённом результате оставлять записи ожидающими без роста числа попыток. Сохранить порядок отправки зависимых записей и объединять одновременные повторы.

**Приёмка** Расширить `test/offline/anti_freeze_parity_test.dart:222`, `test/offline/sync_worker_test.dart:151` и `test/offline/resilient_chat_and_unified_sync_test.dart:176`. Добавить завершение пробы после начала выхода и после входа другого сотрудника. Нет повторной активации прежнего сеанса, подключения WS или отправки от его имени. При загруженном кэше и ошибке проверки прав обе очереди сохраняют записи даже при ручном повторе. После успешной проверки каждая готовая запись уходит один раз, родитель раньше зависимого сообщения.

## 1.05 Публиковать функцию организации из одного места

**Изменение** В `CurrentOrganizationFunction` объединить обновление `TenantService`, сохранение режима и уведомление подписчиков. Использовать один метод при загрузке профиля, событии организации, успешном PATCH и при обнаружении уже изменившегося режима в `_updateCurrentOrgFunction`. В последней ветке применить актуальное значение, обновить зависимые представления и сообщить о конфликте без повторного PATCH.

**Файлы** `lib/services/tenant_service.dart:116`, `lib/services/tenant_service.dart:180`, `lib/screens/settings_screen.dart:5599`, `lib/screens/settings_screen.dart:5686`, `lib/services/user_service.dart:312`, `lib/services/user_service.dart:334`, `lib/providers/auth_providers.dart:146`, `lib/providers/map_providers.dart:189`, `lib/finance/finance_api.dart:33`, `lib/services/incident_ai_reply_service.dart:569`.

**Риск** Сверять организацию и поколение до применения и после ожидания, упорядочить сохранение. Поздний ответ по прежней организации не должен менять новую. При ошибке записи сохранить единый режим в памяти и показать, что настройка не сохранена. Явное поле `organization_function` в ответе отчёта сохраняет приоритет.

**Приёмка** Расширить `test/organization_function_test.dart:394`, `test/finance_map_menu_test.dart:47` и `test/ai_report_sheet_test.dart:302`. Добавить конфликт при переходе из УК в РСО и обратно, когда `getCurrent` уже вернул новый режим. Нет PATCH, видны сообщение о конфликте и одинаковый режим у карты, финансов и `previewReport` без поля функции. После перезапуска сохраняется тот же режим. Повторить через успешное сохранение, WS и профиль, затем завершить старый запрос после смены организации и убедиться, что её режим не изменился.

## 1.06 Согласовать права на инциденты и чат от карточки дома до отправки

**Изменение** Применять `incidentRead` к журналу, карточке и локальным подпискам, дополнительно `incidentCommentRead` к обеим лентам чата. При отзыве убрать прежние данные с экрана и остановить чтение. В доме и журнале проверять `incidentCreate` вместе с общим допуском к записи и повторять проверку в ветке создания `IncidentFormController.save`. Передавать результат `WriteOutcome` в диалог дома. Перед отправкой комментария в обеих очередях заново проверять владельца и `incidentCommentCreate`.

**Файлы** `lib/services/incident_push_navigation.dart:29`, `lib/screens/map_screen.dart:4123`, `lib/screens/incident_list_screen.dart:169`, `lib/providers/incident_providers.dart:97`, `lib/providers/incident_providers.dart:599`, `lib/widgets/house_detail/house_detail_sheet.dart:345`, `lib/widgets/house_detail/house_detail_sheet.dart:636`, `lib/widgets/house_incident_form_dialog.dart:125`, `lib/providers/incident_form_controller.dart:1360`, `lib/providers/incident_form_controller.dart:1571`, `lib/screens/incident_chat_screen.dart:93`, `lib/widgets/incident_detail/incident_chat_card.dart:84`, `lib/providers/chat_providers.dart:92`, `lib/providers/chat_providers.dart:302`, `lib/services/sync_worker.dart:806`, `lib/services/outbox_sync_service.dart:331`.

**Риск** Сохранить законное автономное чтение с подходящим снимком. При неизвестных правах отложить отправку, при подтверждённом запрете оставить запись для разбора без потери текста, вложения, временной связи или ключа повтора. Не применять право создания к редактированию.

**Приёмка** Расширить `test/incident_push_navigation_test.dart:95`, `test/incident_form_save_flow_test.dart:692`, `test/offline/resilient_chat_and_unified_sync_test.dart:176` и `test/offline/resilient_chat_and_unified_sync_test.dart:496`. Добавить отзыв чтения на открытых экранах при наличии данных в Drift. При отзыве права чата исчезают только сообщения, при отзыве чтения инцидентов закрываются и карточка, и журнал. Без права создания из дома и журнала нет POST и локальной записи. При `queued` видно одно уведомление об ожидании, при `sent` — о создании. Отозвать право комментария до восстановления сети, текст из `PendingChanges` и файл из outbox не отправляются и остаются для разбора.

## 2.01 Учитывать отзыв прав в открытых редакторах, медиа и симуляции

**Изменение** В открытых редакторах отслеживать `heatingNetworkWrite`, `userManagePermissions` и роль для смены функции организации соответственно. Повторять проверку после диалога и перед записью геометрии, PUT полномочий или PATCH функции. Для девяти условий в медиа дома, фото и вложениях инцидента и управлении жильцами требовать загруженный снимок и конкретное право также в обработчике. В `_ensureSimTimer` перед каждым шагом сверять сеанс, активность приложения и право записи. Останавливать таймер при сворачивании или отзыве.

**Файлы** `lib/screens/map_screen.dart:3381`, `lib/widgets/heating_network/network_editor_overlay.dart:1637`, `lib/providers/network_editor_controller.dart:1878`, `lib/providers/network_editor_controller.dart:1426`, `lib/screens/permission_editor_screen.dart:281`, `lib/screens/settings_screen.dart:823`, `lib/screens/settings_screen.dart:5673`, `lib/widgets/house_detail/house_media_docs.dart:245`, `lib/widgets/incident_detail/incident_photos_card.dart:307`, `lib/widgets/incident_detail/incident_attachments_card.dart:442`, `lib/screens/residents_management_screen.dart:147`, `lib/screens/boiler_digital_twin_screen.dart:150`, `lib/providers/boiler_digital_twin_provider.dart:589`.

**Риск** Сохранить проверку актуальности геометрии и версии организации. При утрате только права записи оставить разрешённое чтение. Сохранить альтернативы допуска для администратора организации и суперадминистратора, для тренажёра — `equipmentWrite` или `boilerHouseUpdate`. При возврате не размножать таймеры и не снимать ручную паузу.

**Приёмка** Расширить `test/realtime/network_editor_updates_test.dart:48`, `test/phase3_flutter_audit_test.dart:200`, `test/gis_incident_card_layout_test.dart:239`, `test/user_management_fixes_test.dart:415` и `test/twin_v2_regression_test.dart:173`. Добавить отзыв прав во время правки вершин и подтверждения обеих административных форм. Нет изменения Drift, новой записи очереди, PUT или PATCH. При незагруженных или отозванных правах недоступны шесть операций с медиа и три с жильцами, обработчики не отправляют запросы на изменение. После паузы или утраты обоих прав тренажёра за 10 секунд нет новых шагов. После разрешённого возобновления работает один таймер.
