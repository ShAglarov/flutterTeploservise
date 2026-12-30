# Волна 3. Дизайн-система, формы и состояния экранов

[Полный план и зависимости](04_unification_plan.md) · [Указатель по ID](04_traceability.md)

| Задача | Зависит от | Разрывы |
|---|---|---|
| 3.02 | 2.08 | C6-02, C6-11 |
| 3.03 | 2.02, 2.04 | C6-03, C6-04, C6-06 |
| 3.04 | 2.05 | C6-05, C6-07, C6-09, C6-10 |
| 3.05 | 3.04 | C6-08, C6-12, C6-13, C7-24 |
| 3.06 | 1.03, 2.13 | C5-02, C4-09 |
| 3.07 | 2.02 | C5-03, C5-04, C5-05, C5-06 |
| 3.08 | 1.08, 3.07 | C5-07, C5-08 |

## 3.02 Точные суммы и границы долга

**Изменение** Использовать `parseMoney` для разбора сумм и добавить обратное форматирование без потери копеек. В `_showDebtRangePicker` и WhatsApp различать пустую границу и ошибку, сверять порядок заполненных границ. Для массовых уведомлений требовать единственный порог `min_debt` от нуля. В `_Money` и `_Field(money: true)` показывать ошибку у поля после ввода и при отправке. Оставить итоговую проверку `_amount` и озвучивание отказа формы.

**Файлы** `lib/finance/finance_api.dart:383`, `lib/screens/payment_documents_screen.dart:457`, `lib/screens/payment_documents_screen.dart:3517`, `lib/screens/payment_documents_screen.dart:4173`, `lib/screens/whatsapp_broadcast_screen.dart:1010`, `lib/services/whatsapp_broadcast_service.dart:147`, `lib/screens/debt_notices_screen.dart:44`, `lib/screens/debt_notices_screen.dart:2260`, `lib/screens/debt_notices_screen.dart:2278`, `lib/finance/bank/widgets.dart:227`, `lib/finance/bank/statement.dart:140`, `lib/finance/purchases/widgets.dart:101`, `lib/finance/purchases/widgets.dart:239`, `lib/finance/purchases/budget.dart:368`.

**Риск** Сохранить рубли и имена параметров каждого API. У документов это `min_debt` и `max_debt`, у получателей WhatsApp — `debt_min` и `debt_max`. В финансовых командах использовать копейки. Знак определяет направление операции, минимум при правке бюджета равен `held_cents + net_cents`.

**Приёмка** Расширить `test/payment_documents_query_test.dart:121`, `test/whatsapp_broadcast_screen_test.dart:85`, `test/whatsapp_broadcast_screen_test.dart:210`, `test/whatsapp_broadcast_screen_test.dart:211` и `test/debt_notices_mass_announcements_test.dart:191`. Добавить «100,75» и «100.75» во всех трёх формах. Проверить 100,75 ₽ в запросах и после повторного применения в документах. Документы и WhatsApp опускают пустую границу и отклоняют диапазон 200–100. Пустой порог блокирует POST `/debt-notices/mass-create`, ноль передаётся явно. Добавить к `test/finance_bank_screen_test.dart:863` и `test/finance_purchases_budget_test.dart:195` проверку «1,234» с ошибкой у поля без записи. После исправления на «1,23» у списания `amount_cents = -123`, у нового бюджета `amount_cents = 123`. При правке бюджета из `test/finance_purchases_budget_test.dart:55` сумма ниже 1 600 000 копеек блокирует POST, «32000,01» передаёт 3 200 001 копейку.

## 3.03 Сброс фильтров, очистка поиска и подгрузка списков

**Изменение** В списке и обеих панелях инцидентов вызывать `IncidentFilter.reset()` с сохранением быстрого фильтра. Полный сброс оставить команде «Показать все инциденты». В `_loadRecipients` и `_loadMonthlyReport` отменять соответствующий таймер при немедленной загрузке после очистки. В субсидиях, счётчиках и архиве вести `skip` или `offset` по числу полученных строк до исключения повторов по ID, как в `_loadDocuments`. При пустой странице или полном повторе до `total` остановить подгрузку и предложить обновить список.

**Файлы** `lib/providers/incident_providers.dart:86`, `lib/screens/incident_list_screen.dart:901`, `lib/screens/incident_list_screen.dart:1167`, `lib/widgets/incident_filter_sheet.dart:69`, `lib/widgets/incident_filter_sheet.dart:265`, `lib/widgets/ios_ui.dart:494`, `lib/screens/whatsapp_broadcast_screen.dart:877`, `lib/screens/whatsapp_broadcast_screen.dart:2232`, `lib/screens/subsidies_screen.dart:184`, `lib/screens/meters/meters_screen.dart:195`, `lib/screens/archives_screen.dart:382`, `lib/screens/payment_documents_screen.dart:1182`.

**Риск** Удаление общего `onChanged` нарушит очистку других полей. Сохранить оба события и проверку версии ответа. Сбрасывать смещение при смене выборки. В архиве сверить наличие стабильного ID, не объединять разные документы по номеру ЛС.

**Приёмка** Расширить `test/incident_list_gis_buttons_test.dart:195`, `test/incident_list_gis_buttons_test.dart:264`, `test/whatsapp_broadcast_screen_test.dart:909`, `test/meters_ui_and_gis_wizard_test.dart:256` и `test/billing_compact_pages_test.dart:440`. Добавить сценарий с фильтром «Мои», темой и поиском. Все три сброса очищают тему и поиск, сохраняя один и тот же набор «Моих». Полная команда снимает и ограничение по объекту. В получателях и месячном отчёте WhatsApp очистка даёт один вызов загрузчика за 500 мс. В трёх списках страницы с ID `[1, 2]` и `[2, 3]` дают три строки и следующее смещение 4. При завышенном `total` пустой ответ или полный повтор не добавляют строк и убирают «Загрузить ещё».

## 3.04 Яркость карты и контраст интерфейса

**Изменение** В режиме «Система» подписать `isDarkMode` на смену яркости ОС через `WidgetsBindingObserver` с отпиской при уничтожении. Пересчитывать `resolvedMapTileSource`. В `AppTheme` определить роли для подсказки `IosSearchBar`, вторичного текста и предупреждения об остановке котла. Разобрать 44 локальных `_secondaryTextColor` по роли и фону, перевести совпадающие пары на общие цвета, документировать необходимые исключения.

**Файлы** `lib/providers/theme_provider.dart:71`, `lib/providers/map_tile_provider.dart:186`, `lib/screens/map_screen.dart:3461`, `lib/utils/app_theme.dart:164`, `lib/utils/app_theme.dart:411`, `lib/widgets/ios_ui.dart:477`, `lib/screens/accounts_list_screen.dart:1015`, `lib/screens/account_details_screen.dart:265`, `lib/screens/benefits_screen.dart:161`, `lib/screens/payment_documents_screen.dart:2977`, `lib/screens/management_company_form_screen.dart:228`, `lib/widgets/equipment/incident_equipment_defects_card.dart:316`.

**Риск** Простая замена локальных цветов на `onSurfaceVariant` может снизить контраст. Сравнить текст с фактическим фоном после смешивания прозрачных слоёв на телефоне и компьютере. Сохранить значок и текст предупреждения, палитры графиков, печати и слоёв карты.

**Приёмка** Расширить `test/map_tile_provider_test.dart:5`, `test/settings_navigation_and_search_test.dart:586` и `test/incident_actions_layout_test.dart:62`. Добавить смену яркости без закрытия карты. В системном режиме три подложки меняют фильтр, «Минимализм» меняет URL, «Спутник» остаётся прежним. Явная тема сохраняется. В обеих темах проверить расчётный контраст подсказки ЛС, предупреждения и обычного вторичного текста не ниже 4,5 к 1 на целевых поверхностях. Для каждого локального исключения указать фон и результат замера.

## 3.05 Доступные кнопки, подписи полей и подтверждения

**Изменение** Для трёх `IosCircleIconButton` задать подсказки «Уменьшить число котлов», «Увеличить число котлов» и «Закрыть фото». Расширить область нажатия счётчика без увеличения значков. Свести четыре финансовые подписи с иконками к одному виджету с `Flexible`, повторяющуюся отделку панелей и секций к `IosGlassCard` с настраиваемыми отступами. Вынести два `_confirm` годовой отчётности в общий диалог со `_Scoped`. Объединить шесть проверок ширины полей в функцию, измеряющую обычную и поднятую подписи с учётом масштаба, направления, стилей и отступов.

**Файлы** `lib/widgets/ios_ui.dart:93`, `lib/widgets/ios_ui.dart:294`, `lib/screens/incident_form_screen.dart:1852`, `lib/screens/incident_form_screen.dart:1867`, `lib/widgets/user_profile_sheet.dart:164`, `lib/finance/payroll/ui.dart:190`, `lib/finance/purchases/presentation.dart:126`, `lib/finance/receipts/presentation.dart:16`, `lib/finance/bank/widgets.dart:19`, `lib/finance/annual/presentation.dart:24`, `lib/finance/payroll/screens.dart:240`, `lib/finance/reports/presentation.dart:35`, `lib/finance/tasks/obligations.dart:544`, `lib/finance/activity/preview.dart:344`, `lib/finance/advances/purchases.dart:61`, `lib/finance/journal/screens.dart:354`, `lib/finance/purchases/widgets.dart:31`, `lib/finance/bank/widgets.dart:75`, `lib/finance/receipts/presentation.dart:32`, `lib/finance/annual/screens.dart:551`, `lib/finance/annual/bundles.dart:307`, `lib/screens/announcement_editor_screen.dart:1048`, `lib/screens/entrance_assignment_screen.dart:421`, `lib/screens/meters/meter_detail_screen.dart:206`, `lib/widgets/meters/meter_form_sheet.dart:978`, `lib/widgets/meters/meter_lifecycle_dialogs.dart:711`, `lib/widgets/meters/meter_lifecycle_dialogs.dart:1334`.

**Риск** Двойное озвучивание, переполнение строки и потеря правок при смене организации. Оставить одно семантическое имя, раздельные области касания и проверку `_active` после ответа. Правила сохранения черновика оставить в `_discard` и `_leave`.

**Приёмка** Расширить `test/incident_form_save_flow_test.dart:325`, `test/entrance_assignment_safety_test.dart:131`, `test/finance_ux_payroll_test.dart:300`, `test/finance_annual_screen_test.dart:562` и `test/finance_annual_bundles_test.dart:407`. Добавить проверку озвучивания уменьшения и увеличения числа котлов, границ 1–20 и закрытия фото. На ширине 320 при масштабе 150% проверить перенос четырёх подписей кнопок, отступы карточек и все шесть вариантов подписей полей до и после фокуса без обрезания. При сбое записи черновика оба окна предлагают «Выйти без сохранения». Отмена сохраняет ввод, смена УК исключает подтверждение для прежнего сеанса.

## 3.06 Выбор категории льготы и право создания

**Изменение** В `_BenefitsScreenState._loadCategories` различать загрузку, пустой справочник и сбой с повтором. Показывать состояние в фильтре и форме. Убрать подстановку `veteran` при создании. Включать расчёт по нормативам и сохранение новой льготы только после выбора действительной категории. Для тарифов, дополнительных услуг, льгот и субсидий проверять `accountCreate` при показе команды, открытии формы и непосредственно перед POST создания, включая отзыв права и смену организации. Без сети дополнительно проверять допуск к автономной записи.

**Файлы** `lib/screens/benefits_screen.dart:88`, `lib/screens/benefits_screen.dart:193`, `lib/screens/benefits_screen.dart:456`, `lib/screens/benefits_screen.dart:512`, `lib/screens/benefits_screen.dart:643`, `lib/screens/tariffs_screen.dart:700`, `lib/screens/extra_services_screen.dart:547`, `lib/screens/subsidies_screen.dart:1027`, `lib/services/offline_mutation_router.dart:507`, `lib/services/offline_mutation_router.dart:554`.

**Риск** Распространение проверки создания на правку заблокирует разрешённый PUT. Сохранить исходный код категории существующей льготы и проверку версии. Различать POST расчёта и POST создания. Оставить серверную проверку и контроль очереди в `OfflineMutationRouter`.

**Приёмка** Расширить `test/billing_input_and_scope_test.dart:125`, `test/billing_input_and_scope_test.dart:159`, `test/billing_input_and_scope_test.dart:303`, `test/billing_input_and_scope_test.dart:312` и `test/offline/universal_mutation_outbox_test.dart:174`. Добавить отказ справочника, пустой ответ и успешный повтор. До выбора категории нет запросов расчёта и создания. После выбора ЛС и категории нажатие расчёта даёт один POST `/benefits/calculate-by-norms` с `account_id` и `category` в параметрах запроса. Сохранение даёт ровно один POST `/benefits/` с выбранным кодом в теле. Без права или после его отзыва до сохранения нет POST создания на `/tariffs/`, `/extra-services/`, `/benefits/` или `/subsidies/` и нет локальной команды. Проверить обе ситуации со связью и без неё. При разрешённом создании и запрещённой автономной записи онлайн-путь остаётся доступен, офлайн видна причина ограничения.

## 3.07 Загрузка, пустая выдача и частичный результат

**Изменение** В `_HouseFormDialogState._loadDocuments` отделить первое чтение от обновления после загрузки или удаления файла. В субсидиях показывать строки сразу, `_loadStatsOnly` обновлять независимо с признаком устаревшей сводки. В льготах, тарифах и субсидиях снимать `_error` при успешном полном `_load`, включая `silent: true`. В `ReceiptGenerationScreen` дать шаблонам, домам, реквизитам и периодам независимые состояния и повтор. Если период или реквизиты ещё загружаются либо недоступны, перед `_fetchPdfBytes` предложить повтор или явное согласие на параметры сервера.

**Файлы** `lib/widgets/house_form_dialog.dart:907`, `lib/widgets/house_form_dialog.dart:919`, `lib/widgets/house_form_dialog.dart:1007`, `lib/screens/subsidies_screen.dart:107`, `lib/screens/subsidies_screen.dart:191`, `lib/screens/benefits_screen.dart:104`, `lib/screens/tariffs_screen.dart:131`, `lib/screens/receipt_generation_screen.dart:237`, `lib/screens/receipt_generation_screen.dart:257`, `lib/screens/receipt_generation_screen.dart:293`, `lib/screens/receipt_generation_screen.dart:312`, `lib/screens/receipt_generation_screen.dart:473`.

**Риск** Устаревший ответ может вернуть старые итоги или сменить параметры печати. Проверять версию запроса и область данных перед публикацией. Сохранить четыре встроенных шаблона, локальную печать и выбор ЛС без обязательного выбора дома.

**Приёмка** Расширить `test/house_note_form_test.dart:167`, `test/billing_compact_pages_test.dart:440`, `test/billing_input_and_scope_test.dart:483` и `test/monthly_tariffs_test.dart:174`. Добавить сбой первого GET файлов и сбой после успешного изменения. «Документов пока нет» появляется только после успешного пустого ответа, повтор выполняет один GET без повторной записи. При отказе статистики в начале и после события видны строки и предупреждение. После первичной ошибки успешная фоновая загрузка показывает строки в каждом из трёх списков. Поочерёдно задержать и отклонить каждый справочник печати. До явного согласия запрос PDF без ожидаемых параметров не уходит. Повтор загружает только нужный справочник, доступные шаблоны остаются. После выбора запрос PDF содержит точные `period` и `org_id`.

## 3.08 Понятные ошибки и доступная отмена без повторной записи

**Изменение** В окне документов ЛС и обеих ветках ошибки субсидий заменить строку исключения на результат `ErrorMessageMapper.map`. Сохранить текущий запрос окна ЛС между перестроениями `FutureBuilder`. Повторять только неудавшееся чтение, сохраняя фильтры, страницу и строки. В `AutoDismissScaffoldMessengerState.showSnackBar` защитить уведомление с действием от вытеснения. До его закрытия удерживать последнее обычное сообщение, действия показывать по очереди. Перед `_undoRestore` сверять сеанс, организацию, актуальный `safetyBackupId` и занятость.

**Файлы** `lib/screens/account_form_screen.dart:1414`, `lib/screens/account_form_screen.dart:1434`, `lib/screens/subsidies_screen.dart:220`, `lib/screens/subsidies_screen.dart:222`, `lib/utils/error_message_mapper.dart:46`, `lib/finance/finance_api.dart:316`, `lib/widgets/auto_dismiss_scaffold_messenger.dart:49`, `lib/screens/backups_screen.dart:517`, `lib/screens/backups_screen.dart:541`.

**Риск** Автоповтор после неопределённого результата записи может повторно изменить данные. Сохранить специальное сообщение `financeError` о необходимости сверки. Очищать отложенные действия при смене сеанса, сохранить таймер обычных сообщений и ручное закрытие с экранным диктором.

**Приёмка** Расширить `test/offline/resilient_cashier_test.dart:532`, `test/auto_dismiss_scaffold_messenger_test.dart:41`, `test/auto_dismiss_scaffold_messenger_test.dart:105`, `test/auto_dismiss_scaffold_messenger_test.dart:186` и `test/staff_compact_layout_test.dart:371`. Добавить одинаковый сетевой сбой для документов ЛС, списка субсидий и следующей страницы. Видно понятное сообщение без технических подробностей, повтор даёт один GET без POST. При тайм-ауте финансовой записи видна просьба сверить журнал, второго POST нет. После восстановления сразу показать второе уведомление. Действие «Вернуть как было» доступно не менее шести секунд, с диктором до явного выбора. Двойное нажатие вызывает одно восстановление, устаревшее действие ни одного. Два обычных сообщения по-прежнему заменяют друг друга.
