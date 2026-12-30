# Касса, финансовые данные и сверка QR

[Полный план и зависимости](04_unification_plan.md) · [Указатель по ID](04_traceability.md)

## 1.14 Подтверждать отмену платежа только после удаления из очереди

**Изменение** В карточке документа, очереди и центре синхронизации использовать общий диалог со сверкой с кассой. Вернуть из `discardConfirmedOutboxItem` явный результат. Для платежа в транзакции `deleteItem` сверять владельца, идентификатор, ключ повтора и ожидаемый статус. Отключать отмену при отправке. Сообщать об удалении только при одной удалённой строке, иначе перечитывать состояние и объяснять отказ.

**Файлы** `lib/screens/cashier_detail/cashier_detail_screen.dart:2147`, `lib/screens/cashier_detail/cashier_detail_screen.dart:2202`, `lib/screens/sync_queue_screen.dart:81`, `lib/screens/sync_queue_screen.dart:423`, `lib/widgets/sync_center_sheet.dart:193`, `lib/repositories/offline_outbox_repository.dart:585`.

**Риск** Пока диалог открыт, может начаться отправка или смениться сотрудник. Повторить проверку сессии после диалога, исключить удаление отправляемой и подтверждённой записи. Сохранить отдельные правила импорта и чата.

**Приёмка** Для [C6-01](02_cohesion_gaps.md#c6-01) по образцу `test/settings_safety_test.dart:86` расширить проверку карточки в `test/offline/resilient_chat_and_unified_sync_test.dart:1084`. При долге 2 000 ₽ и платеже 1 500 ₽ в очереди виден остаток 500 ₽. Перед нажатием `confirm_cancel_local_outbox_btn` в `test/offline/resilient_chat_and_unified_sync_test.dart:1097` проверить, что кнопка отключена, отметить сверку с кассой и дождаться её включения. После подтверждения очередь пуста, долг снова 2 000 ₽, запроса `/undo` нет. Проверить обязательность отметки во всех трёх точках. Добавить начало отправки при открытом диалоге и смену владельца. В обоих случаях отмена не удаляет запись и не сообщает об успехе.

## 1.15 Одинаково учитывать платежи при отказе и повторной отправке

**Изменение** Вынести правила `OfflineCacheStore.pendingCashierOperations` в общий расчёт для списка ПД, карточки и истории. В пределах организации, сотрудника и документа учитывать только `pending` и `syncing`, исключая уже полученные с сервера `client_tx_id` по ключу повтора. Для ручного распределения суммировать строки, для автоматического брать `offline_accepted_cents` без сдачи. Оставить отклонённые записи видимыми для разбора без изменения долга.

**Файлы** `lib/services/offline_cache_store.dart:558`, `lib/services/outbox_sync_service.dart:631`, `lib/repositories/offline_outbox_repository.dart:277`, `lib/models/cashier_detail_models.dart:698`, `lib/screens/cashier_detail/cashier_detail_screen.dart:855`, `lib/screens/payment_documents_screen.dart:3862`.

**Риск** Серверная сумма может обновиться раньше очереди. Если у сводки нет ключей операций, сначала сверить её с деталями документа. Равные суммы разных платежей нельзя считать дублями.

**Приёмка** Для [F05A](03_e2e_flows_trace.md#f05a) дополнить `test/offline/resilient_cashier_test.dart:427` проверкой списка и карточки. После 422 платёж 500 ₽ по первому документу виден для разбора без уменьшения долга, 900 ₽ по второму успешно синхронизируются. В `test/offline/offline_bootstrap_domains_test.dart:493` проверить исключение чужих и уже подтверждённых операций в обоих представлениях. В оба сценария потери ответа из `test/finance_receipts_payment_test.dart:453` добавить получение подтверждённого ключа до очистки очереди. При внесении 1 500 ₽ до и после повтора учтено ровно 1 000 ₽ при сдаче 500 ₽ либо 1 500 ₽ при зачислении аванса.

## 2.14 Связать свежесть финансовых данных с запросом и подтверждением записи

**Изменение** В `_LocalFinance` привязать время снимка к владельцу, пути и нормализованным параметрам запроса. Передавать используемые ключи в `FinanceSyncBar` и проверки форм. Снимать признак устаревания только после успешного чтения соответствующего ключа. После подтверждения прямой или отложенной записи сохранить новую ревизию затронутых снимков, исключить выдачу старых копий и один раз вызвать `changed()`. Проверять исход операции через `getFresh` по исходному `request_id` в журнале и `request_key` в выплатах.

**Файлы** `lib/finance/finance_offline.dart:87`, `lib/finance/finance_offline.dart:175`, `lib/finance/finance_offline.dart:273`, `lib/finance/finance_offline.dart:371`, `lib/finance/finance_offline.dart:423`, `lib/finance/finance_vault.dart:40`, `lib/finance/finance_pending.dart:228`, `lib/finance/finance_api.dart:297`, `lib/finance/finance_sync.dart:91`, `lib/finance/journal/forms.dart:164`, `lib/finance/journal/forms.dart:399`, `lib/finance/payroll/payments.dart:43`, `lib/finance/payroll/payments.dart:364`.

**Риск** Запоздалый GET может вернуть старый снимок на диск. Проверять ревизию перед сохранением. Разделить обновление статуса очереди в `finally` и подтверждение записи. Оставить проверки прав и срока хранения. При неизвестном результате сохранить команду для сверки, не повторять POST из формы.

**Приёмка** Для [C1-10](02_cohesion_gaps.md#c1-10) добавить к `test/finance_offline_test.dart:162` сценарий с сохранённым обзором. Оборвать связь после подтверждения `/journal/manual` до обновления обзора. Наблюдается одно уведомление, после перезапуска прежний итог недоступен. Для [C1-11](02_cohesion_gaps.md#c1-11) расширить `test/finance_journal_live_forms_test.dart:264` и `test/finance_payroll_payments_test.dart:845`. Добавить два разных запроса A и B. Открыть A из снимка, после восстановления связи перечитать B и проверить исход операции B. Дата A остаётся только у A, проверка B выполняет один GET с прежним ключом без повторной записи.

## 2.15 Запускать обновления при прямом входе в сверку QR и освежать историю по возврату

**Изменение** На экранах сверки и решения при выполнении условий `canReview`, `hasUk` и `financeReconcile` вызывать идемпотентный `startFinanceSync()` у API текущей сессии перед `watchFinance`. Пока история скрыта, отмечать пропущенные события. При возврате из финансовой карточки через `ModalRoute.isCurrentOf` и `didChangeDependencies` запускать `_load()` с прежними `_history` и `_offset`. Объединять сигналы во время загрузки и возврат из `_open` в одно обновление.

**Файлы** `lib/screens/qr_payments/review_screen.dart:95`, `lib/screens/qr_payments/review_screen.dart:126`, `lib/screens/qr_payments/decision_screen.dart:88`, `lib/screens/qr_payments/decision_screen.dart:177`, `lib/screens/qr_payments/decision_screen.dart:423`, `lib/services/qr_payments_service.dart:19`, `lib/finance/finance_api.dart:292`, `lib/finance/finance_offline.dart:104`, `lib/finance/finance_sync.dart:42`.

**Риск** Два маршрута могут запустить параллельный опрос. Оставить один цикл на сессию и снимать подписку экрана при закрытии. После смены организации игнорировать поздние ответы. При доступе только к просмотру QR не запускать финансовый опрос.

**Приёмка** Расширить `test/finance_live_test.dart:49`, `test/qr_payments_test.dart:204` и `test/finance_76_receipts_test.dart:374`. Для [C1-14](02_cohesion_gaps.md#c1-14) добавить вход из настроек и ПД до посещения финансов. При праве решения работает один опрос, чужая правка сбрасывает выбор и отметку, сохраняя обоснование. Для [F07A](03_e2e_flows_trace.md#f07a) добавить вторую страницу истории со смещением 50. Открыть из неё проводку, получить несколько сигналов и вернуться. Видна та же страница после одного перечитывания. При смене сессии прежняя история не появляется.

## 2.16 Сохранить выбранную операцию в превью, печати и PDF чека

**Изменение** В `_loadReceipt` проверять ключ запроса по документу, режиму и группе либо идентификатору операции, сверяя доступные поля ответа. При отсутствии точной копии операции отключить печать и PDF, предложить явно выбрать месяц. Использовать `ReceiptDataModel.fromLocalDetails` только для документа. Передавать одну проверенную модель и общий упорядоченный отбор услуг в превью и генератор PDF.

**Файлы** `lib/screens/cashier_detail/cashier_receipt_dialog.dart:164`, `lib/screens/cashier_detail/cashier_receipt_dialog.dart:293`, `lib/screens/cashier_detail/cashier_receipt_dialog.dart:324`, `lib/screens/cashier_detail/cashier_receipt_dialog.dart:2387`, `lib/services/cashier_service.dart:229`, `lib/models/cashier_detail_models.dart:2138`, `lib/services/receipt_pdf_generator.dart:970`.

**Риск** Поздний ответ от предыдущего режима может заменить чек. Сбрасывать прежнюю модель при смене ключа, игнорировать запоздалый ответ, сохранить отметку об офлайне и скрытие QR.

**Приёмка** Для [F05B](03_e2e_flows_trace.md#f05b) дополнить `test/receipt_printing_and_batch_test.dart:1162` и `test/finance_76_receipts_test.dart:395`. На суммах из `test/receipt_printing_and_batch_test.dart:1203` добавить выбор операции без сети и при ошибке запроса. При наличии точной копии в превью, печати и PDF сумма 460,40 ₽, без неё вывод недоступен. При переключении на весь месяц итог чека меняется на 8 837,31 ₽. Для [C7-22](02_cohesion_gaps.md#c7-22) добавить к `test/receipt_printing_and_batch_test.dart:202` сравнение состава и порядка услуг в превью и PDF на суммах 0,004 и 0,005, при расшифровке и отрицательном перерасчёте.
