# Pulse · Этап 1. Экраны, маршруты и точки входа

Срез `784e49c2734164c09f3b37bc73c765685fdbd0a3`, версия `5.1.155+5001155` из `pubspec.yaml:5`. Список Git сопоставлен с синтаксическим разбором всех **830 из 830 файлов** в `lib/`, включая части библиотек, условные реализации и сгенерированный Dart. В `pubspec.yaml:41`–42 и 63 указаны windows_notification, url_launcher и firebase_messaging. Пути со строками даны от корня репозитория.

| Раздел | Содержание |
| --- | --- |
| [Экраны и места создания](01_navigation_screens.md) | 132 класса виджетов на Screen, 12 на Page, 5 на View и 6 на Tab. Отдельно 223 других класса, включая оболочки, секции и вложенные компоненты. |
| [Операции Navigator](01_navigation_transitions.md) | 264 прямых push, 92 pushNamed, один pushReplacement, 28 removeRoute и 3 popUntil. Конструкторы маршрутов и передача страниц в обобщённые функции. |
| [Вкладки и встроенные разделы](01_navigation_tabs.md) | Контейнеры, переключатели, перечисления режимов и методы построения содержимого. |
| [Меню и адаптивные входы](01_navigation_menus.md) | Все 60 мест создания меню, включая выбор раздела ГИС на узком экране. |
| [Каталоги и быстрые действия](01_navigation_entries.md) | Категории, пункты SettingsEntry, пути из финансового поиска, переходы через callback, справка, исходящие ссылки. |
| [Диалоги, листы и селекторы](01_navigation_modals.md) | Места показа, отдельные классы форм и диалогов, функции-обёртки. |

Единицы подсчёта — объявления и вызовы в исходниках. У одного пользовательского экрана может быть несколько классов и несколько способов открытия. Исследованы выражения Dart, без запуска приложения, платформенных обработчиков вне `lib/` и проверки фактической достижимости. Обычные возвраты pop и maybePop по отдельности не каталогизированы. В `lib/finance/journal/accounts.dart:232` вызов `push()` относится к параметру функции на 228 и не увеличивает число вызовов Navigator.

## Запуск и выбор навигатора

1. `lib/main.dart:77` → `runApp` на 121 → ProviderScope и MyApp на 129. В `lib/main.dart:1090` создаётся MaterialApp. В builder на 1106–1117 авторизованная ветвь подключает OperatorShortcuts и _SafeAreaBannerOverlay. На 1119–1120 задаются onGenerateRoute и home.
2. `_getHome` в `lib/main.dart:1124`–1138 выбирает начальный Scaffold с индикатором, MapScreen с _mapKey при authenticated или LoginScreen. Отдельное объявление MainTabsScreen со списком страниц в `lib/screens/main_tabs_screen.dart:15`–28 учтено в реестре вкладок.
3. `lib/screens/login_screen.dart:105`–132 показывает ServerPickerSheet и открывает AddServerScreen, включая случай пустого списка серверов при первом построении. На 388 открывается VpnHelpScreen, на 438, 472, 506 — варианты LegalInfoScreen.
4. `lib/screens/map_screen.dart:3930`, 4050 и 4120 открывают карточку инцидента, журнал действий и список инцидентов. В меню на 4947–5059 находятся профиль, поиск, категория documents, подотчёт, FinanceHome, отчёты и настройки. Действия узла и участка сети на 3131–3155 создают IncidentFormScreen. Переходы к двойнику и обратно к инциденту на 8042–8100.
5. В `lib/main.dart:1119` генератор подключается при authenticated. Вызов `financeRoute` в `lib/finance/finance_home.dart:35`–45 возвращает null для отсутствующего имени или имени вне префикса `/finance/`. Внутри префикса создаётся MaterialPageRoute. Неизвестный либо не разрешённый вариант ведёт в _Denied на 43, 101, 120, 122 и 229. Условия _SessionBoundary перечислены на 192–225. FinanceHome без initial допускает отдельную ветвь подотчёта на 176–178 и 204–211.

### Четыре вложенных Navigator

| Место onGenerateRoute | Начальная страница и обработка имён |
| --- | --- |
| `lib/finance/advances/hub.dart:72`–88 | Для `/` строит _Workspace. Для прочих имён вызывает генератор корневого Navigator. _WorkspaceState._push добавляет другой _Workspace на 286–288. |
| `lib/finance/payroll/screens.dart:160`–177 | FinanceInsightRequest.route передаёт корневому генератору, иначе возвращает _Directory с userId и onExit. |
| `lib/finance/purchases/screens.dart:228`–245 | FinanceInsightRequest.route передаёт корневому генератору. Иначе вызывает widget.root. У PurchasesScreen это _Queue или _Detail по purchaseId на 78–83, у PurchaseSettingsScreen отдельный Scaffold на 91–100. |
| `lib/widgets/pulse_search/workspace.dart:96`–146 | _Panel с SearchPanel.settings для settingsOnly, иначе Scaffold с compose и кнопками поиска. _Session.open и openPanel на 174–189 создают собственные страницы результатов и панелей. |

Каждый вложенный стек обёрнут в NavigatorPopHandler. Вызов генератора корневого навигатора возвращает Route вызывающему стеку. Явное обращение к rootNavigator при push отмечено в колонке получателя в [списке переходов](01_navigation_transitions.md).

## Имена, обрабатываемые financeRoute

В таблице 35 базовых имён, включая базу подотчёта. Разбор MoneyPage находится в `lib/finance/finance_home.dart:48`–76, проверка обязательных ID на 77–101, специальные ветви на 92–122, выбор страницы на 123–169. Для аргумента int больше нуля знак ! означает обязательный ID, ? — необязательный. Проверка MoneyPage.allowed и сборка списка вкладок находятся в `lib/finance/destinations.dart:27`–109. Константы analysis и insights определены в `lib/finance/finance_links.dart:270` и `lib/finance/finance_guide.dart:23`.

| Имя | Класс | Аргумент или особое условие | Ветвь построения | Объявление класса |
| --- | --- | --- | --- | --- |
| `/finance/overview` | `OverviewScreen` | — | `lib/finance/finance_home.dart:156` | `lib/finance/journal/overview.dart:3` |
| `/finance/journal` | `JournalScreen` | `accountId?` | `lib/finance/finance_home.dart:141` | `lib/finance/journal/operations.dart:35` |
| `/finance/entry` | `JournalScreen` | `entryId!` | `lib/finance/finance_home.dart:137` | `lib/finance/journal/operations.dart:35` |
| `/finance/purchase` | `PurchasesScreen` | `purchaseId!` | `lib/finance/finance_home.dart:147` | `lib/finance/purchases/screens.dart:66` |
| `/finance/purchases` | `PurchasesScreen` | — | `lib/finance/finance_home.dart:158` | `lib/finance/purchases/screens.dart:66` |
| `/finance/purchaseSettings` | `PurchaseSettingsScreen` | — | `lib/finance/finance_home.dart:168` | `lib/finance/purchases/screens.dart:87` |
| `/finance/employee` | `PayrollScreen` | `userId!` | `lib/finance/finance_home.dart:142` | `lib/finance/payroll/screens.dart:69` |
| `/finance/payout-entry` | `PayrollPaymentsScreen` | `entryId!` | `lib/finance/finance_home.dart:143` | `lib/finance/payroll/payments.dart:64` |
| `/finance/payout` | `PayrollScreen` | `paymentId!` | `lib/finance/finance_home.dart:144` | `lib/finance/payroll/screens.dart:69` |
| `/finance/payroll` | `PayrollScreen` | — | `lib/finance/finance_home.dart:159` | `lib/finance/payroll/screens.dart:69` |
| `/finance/payment` | `CashReceiptScreen` | `paymentId!` | `lib/finance/finance_home.dart:145` | `lib/finance/receipts/screens.dart:77` |
| `/finance/receipt` | `CashReceiptScreen` | `paymentId!` | `lib/finance/finance_home.dart:146` | `lib/finance/receipts/screens.dart:77` |
| `/finance/cash-year` | `CashYearScreen` | — | `lib/finance/finance_home.dart:139` | `lib/finance/receipts/cash_year.dart:12` |
| `/finance/shifts` | `CashShiftsScreen` | `shiftId?` | `lib/finance/finance_home.dart:140` | `lib/finance/receipts/screens.dart:49` |
| `/finance/bank` | `BankScreen` | `candidateId?` | `lib/finance/finance_home.dart:138` | `lib/finance/bank/screens.dart:101` |
| `/finance/calendar` | `FinanceCalendar` | `initialDays = 30 при id == 30, иначе 7` | `lib/finance/finance_home.dart:125` | `lib/finance/finance_calendar.dart:16` |
| `/finance/obligations` | `ObligationsScreen` | `obligationId?` | `lib/finance/finance_home.dart:128` | `lib/finance/tasks/obligations.dart:45` |
| `/finance/rso` | `RsoReconciliationScreen` | `invoiceId?` | `lib/finance/finance_home.dart:129` | `lib/finance/reports/rso_page.dart:30` |
| `/finance/annual` | `AnnualReportScreen` | — | `lib/finance/finance_home.dart:130` | `lib/finance/annual/screens.dart:43` |
| `/finance/activity` | `ActivityReportScreen` | — | `lib/finance/finance_home.dart:131` | `lib/finance/activity/screens.dart:23` |
| `/finance/building-year` | `BuildingYearScreen` | — | `lib/finance/finance_home.dart:132` | `lib/finance/building_year/screens.dart:24` |
| `/finance/year` | `YearReports` | `canManage, canExport из прав` | `lib/finance/finance_home.dart:133` | `lib/finance/year_reports.dart:8` |
| `/finance/reports` | `ReportsScreen` | `финансовая библиотека` | `lib/finance/finance_home.dart:166` | `lib/finance/reports/screens.dart:37` |
| `/finance/accounts` | `AccountsScreen` | — | `lib/finance/finance_home.dart:162` | `lib/finance/journal/accounts.dart:337` |
| `/finance/counts` | `AccountsScreen` | `financeCashier` | `lib/finance/finance_home.dart:104` | `lib/finance/journal/accounts.dart:337` |
| `/finance/periods` | `PeriodsScreen` | — | `lib/finance/finance_home.dart:163` | `lib/finance/journal/accounts.dart:1014` |
| `/finance/policy` | `FinancePolicy` | — | `lib/finance/finance_home.dart:124` | `lib/finance/finance_policy.dart:32` |
| `/finance/settings` | `FinanceSetup` | — | `lib/finance/finance_home.dart:169` | `lib/finance/finance_setup.dart:11` |
| `/finance/readiness` | `FinanceSetup` | `readiness = true` | `lib/finance/finance_home.dart:167` | `lib/finance/finance_setup.dart:11` |
| `/finance/tasks` | `FinanceTasksScreen` | — | `lib/finance/finance_home.dart:160` | `lib/finance/tasks/screens.dart:34` |
| `/finance/document` | `CashierDetailScreen` | `docId!, accountRead` | `lib/finance/finance_home.dart:108` | `lib/screens/cashier_detail/cashier_detail_screen.dart:60` |
| `/finance/incident` | `IncidentDetailScreen` | `incidentId!, incidentRead` | `lib/finance/finance_home.dart:112` | `lib/screens/incident_detail_screen.dart:53` |
| `/finance/analysis` | `FinanceAnalysisMenu` | `available(access)` | `lib/finance/finance_home.dart:94` | `lib/finance/finance_links.dart:267` |
| `/finance/insights` | `FinanceInsightsScreen` | `FinanceInsightRequest, allowed(access)` | `lib/finance/finance_home.dart:99` | `lib/finance/finance_insights.dart:22` |
| `/finance/advances` | `AdvanceDestination` | `AdvanceTarget, варианты ниже` | `lib/finance/finance_home.dart:43` | `lib/finance/advances/assist_navigation.dart:129` |

### Подотчёт и параметры ссылки

- `lib/finance/advances/assist_links.dart:11`–13 задаёт advancePath и advanceAssistantPath. В `lib/finance/advances/assist_navigation.dart:54`–117 AdvanceTarget.parse принимает `/finance/advances` или `/finance/advances/<purchase_id>`, необязательную завершающую косую черту и query. Допустимая длина имени до 512, фрагмент исключён. Идентификаторы от 1 до 2147483647. Источники параметров — сегмент пути, query, целое arguments как purchase_id либо карта arguments.
- Ключи из `lib/finance/advances/assist_navigation.dart:17`–51 — section, purchase_id, incident_id, record_id, house_id, work_id, organization_id, buyer_id, shift_id. На 105–116 record_id и work_id связаны с records. Для buyer_id, shift_id или house_id вне records выделен режим одного фильтра без section, с возможным organization_id.
- `lib/finance/advances/assist_navigation.dart:120`–175 связывает AdvanceDestination с организацией и сеансом. Ветка фильтра создаёт _Related, строка 249 открывает найденную заявку. Остальные параметры получает AdvanceHub. В `lib/finance/advances/hub.dart:252`–258 начальный раздел определяется аргументами. На 548–599 собирается AdvanceQueue либо содержимое выбранной секции с данными AdvanceCaseView.

| section | Содержимое | Реализация |
| --- | --- | --- |
| Без section и без карточки либо mine, approval, issue, return, reimburse, check, overdue при наличии ключа в advanceQueues и отсутствии покупки | AdvanceQueue с initial | `lib/finance/advances/hub.dart:551`–563, `lib/finance/advances/case_screen.dart:218`–235 |
| purchases, expense, forms, cash, bank | PurchasesSection, ExpenseSection, FormsSection, CashSection, BankSection соответственно | `lib/finance/advances/hub.dart:209`–213 |
| access, activity, records | AccessSection, ActivitySection, RecordsSection | `lib/finance/advances/hub.dart:214`–222 |
| legacy, reports, annual, export | LegacySection, ReportsSection, AnnualSection, ExportSection | `lib/finance/advances/hub.dart:223`–226 |
| staff, tasks, assist | StaffSection, TasksSection, AssistSection | `lib/finance/advances/hub.dart:227`–229 |
| history, transition | AdvanceArchive | `lib/finance/advances/hub.dart:230` |

### Где собираются динамические имена

| Выражение или источник | Преобразование |
| --- | --- |
| `/finance/${page.name}` | FinanceTools в `lib/finance/finance_links.dart:114`, поиск настроек в `lib/screens/settings/finance_search.dart:26`–46 и _sourceRoute в `lib/finance/finance_insights.dart:333`–347. Точные варианты переопределений поиска приведены в [каталоге](01_navigation_entries.md). |
| `/finance/$path`, `/finance/$destination` | `lib/finance/finance_calendar.dart:83`, 309–333 переводят событие в obligations, purchase, rso или payroll. `lib/finance/finance_insights.dart:285`–331 создаёт ссылки calendar, payroll и rso. В `lib/finance/year_reports.dart:47`–55, 137–169 для bundles создаётся AnnualBundleScreen напрямую, остальные значения annual, activity, building-year. |
| `/finance/${target.$2}`, `/finance/${item['target']}` | Очередь в `lib/finance/finance_queue.dart:222` и 348–366 сопоставляет area с путём. Для итогов периода набор bank, shifts, payment, accounts, journal, payroll задан в `lib/finance/journal/accounts.dart:1351`–1368 и использован на 1417. |
| `/finance/$name` | `lib/finance/journal/screens.dart:241`–242 принимает source из `lib/finance/journal/entry.dart:227`–256, `lib/finance/journal/overview.dart:266`–277 и 447–480, `lib/finance/journal/operations.dart:199`. |
| Путь в аргументе функции | `lib/finance/activity/screens.dart:271` и `lib/finance/activity/preparation.dart:344`–351, `lib/finance/annual/bundle_views.dart:299`–443, `lib/finance/bank/detail.dart:197` и 997–1010, `lib/finance/purchases/detail.dart:153`, 446, 553. |
| Задачи, обязательства, QR и архив | По источнику задачи выбираются имя и id либо готовая страница в `lib/finance/tasks/screens.dart:281`–309. Другие вызовы с переменной route в `lib/finance/tasks/obligations.dart:254`, 391–512 и `lib/screens/qr_payments/decision_screen.dart:154`, 246–287. Пара путь и аргумент в `lib/finance/advances/legacy.dart:269`–284. |

## Имена, указанные при непосредственном открытии

Эти имена присваиваются через RouteSettings при создании страницы или диалога. Сопоставление с экраном происходит в самом вызывающем коде.

| Имя | Построение |
| --- | --- |
| `/commands` | showOperatorPalette → showDialog → SettingsScreen с catalogBuilder → _Palette в `lib/screens/command_palette.dart:56`–105. |
| `/help/accountant/${topic.name}` | openAccountantHelp → AccountantHelpScreen(initialTopic) в `lib/screens/accountant_help_screen.dart:19`–26. Темы start, tariffs, account, house, billing, receipts, gis, errors определены в `lib/help/accountant_guide.dart:7`–24. |
| `/accountant/${destination.name}` | `lib/help/accountant_guide.dart:31`–36 и `lib/screens/accountant_help_screen.dart:100`–139. rules → ResourceRulesScreen, readings → MeterBulkReadingsScreen, billing → BillingScreen, receipts → ReceiptGenerationScreen, gis → OfflineGuard с GisScreen. |
| `/confirmed-payment` | `lib/main.dart:647`–665 → Consumer с PaymentDocumentsScreen, CashShiftsScreen или CashReceiptScreen. |
| `/settings/sber` | `lib/main.dart:684`–687 → SberConnectionScreen. |

Содержание справки бухгалтера подключено в `lib/help/accountant_guide.dart:1`–4 через `lib/help/accountant_account.dart:1`, `lib/help/accountant_output.dart:1`, `lib/help/accountant_setup.dart:1` и `lib/help/accountant_workflow.dart:1`. Поиск findAccountantHelp на 122, смена темы и прокрутка к статье в `lib/screens/accountant_help_screen.dart:80`–96, оглавление на 142. Другие формы помощи — CashierHelpScreen в `lib/screens/cashier_help_screen.dart:7`, DebtRecoveryGuideScreen и _open в `lib/screens/debt_recovery_guide_screen.dart:16`, 86, VpnHelpScreen и VpnGuide в `lib/screens/vpn_help_screen.dart:17`, 32, MeterHelpSheet через showMeterHelpSheet в `lib/widgets/meters/meter_help_sheet.dart:178`, FinanceGuide с переходом на insights в `lib/finance/finance_guide.dart:175` и _RegistryGuide в `lib/management_registry/registry_workspace.dart:567`.

## Внешние события и быстрые действия

| Сигнал | Приём и адресация |
| --- | --- |
| Android и iOS | `lib/services/mobile_push_service.dart:43`, 119–120, 183–187, 225–230. Android использует onMessageOpenedApp и getInitialMessage, iOS — EventChannel pulse/notification_opens. Подписка notificationOpens в `lib/main.dart:777`–782. |
| Windows | `lib/main.dart:791`–809 передаёт события и onOpen. `lib/services/windows_notification_service.dart:53`, 99–110 принимает activated по идентификатору, 139–161 и 181–214 связывают уведомление с callback. Нажатие на баннер в `lib/widgets/windows_notification_banner.dart:38`–43. |
| new_comment, incident_created, incident_updated, incident_resolved | `lib/services/incident_push_navigation.dart:9`–34, 42–65 → chat для комментария, incident для остальных. `lib/main.dart:705`–717 строит IncidentChatScreen или IncidentDetailScreen с incidentId. |
| resident_registration_request, boiler_telemetry_alert, boiler_telemetry_escalation | Ветви desktop в `lib/services/incident_push_navigation.dart:49`–87 → ResidentsManagementScreen с PENDING или BoilerDigitalTwinScreen с boilerHouseId и TwinSection.journal в `lib/main.dart:718`–723. |
| advance_tasks | `lib/main.dart:599`–625 и `lib/finance/advances/tasks_push.dart:63`–112 проверяют ticket через /tasks/open и преобразуют ответ в RouteSettings для подотчёта. Возможны purchases, expense, cash, bank, records, activity, export. Тот же преобразователь для выбора задачи в `lib/finance/advances/tasks.dart:140`–156. |
| finance_payment_confirmed | `lib/services/payment_push.dart:13`, 96–136 и `lib/main.dart:626`–665. Для cashier с paymentId открывается чек, без него смены. При выборе документов — PaymentDocumentsScreen. |
| sber_connection | `lib/services/sber_connection_service.dart:18`, `lib/main.dart:666`–690 → checkReminder и страница подключения Сбера. |
| finance_tasks | `lib/finance/tasks/reminder.dart:6`–35 → /tasks/reminders/check и при available путь /finance/tasks. В `lib/main.dart:691`–703 вызывается financeRoute. |
| Spotlight на iOS | AdvanceSpotlight в `lib/screens/map_screen.dart:4520`. Канал pulse/advance_search, методы open, replace, take, поиск ключа по advanceSearchGroup и root pushNamed(entry.routeName) в `lib/finance/advances/assist_spotlight.dart:20`–48, 53–64 и 79–95. |

`_MyAppState._openPush` в `lib/main.dart:587`–595, 727–744 проверяет текущий сеанс и последовательность открытия, берёт корневой Navigator через _mapKey, сравнивает текущий маршрут, добавляет новый и удаляет предыдущий активный. Очистка подписки и маршрута на 403–411. Внутренние ссылки подотчёта разбираются на уровне RouteSettings. В Dart-части не найдены отдельные регистрации initialRoute, didPushRoute, app_links или quick_actions. Исходящие URI, например dgis в `lib/screens/profile_screen.dart:830`–839, вынесены в [индекс ссылок](01_navigation_entries.md).

### Действия внутри приложения

- Ctrl/Cmd+K и клавиша / вне EditableText связаны с палитрой в `lib/widgets/operator_shortcuts.dart:17`–43, `lib/main.dart:1109`–1111, `lib/screens/map_screen.dart:4912`–4928 и 4957. _Palette формирует результаты меню и каталога на `lib/screens/command_palette.dart:178`–259, локальные и поисковые результаты на 268–447. На 497–519 выбор возвращает callback из диалога, на 96–104 он вызывается с исходным context.
- В `lib/widgets/house_detail/house_detail_sheet.dart:863`–1020 _buildQuickActions объединяет счета, документы, подотчёт по house_id, records, структуру дома, объявление, инциденты и действия карты. Alt/Cmd с цифрами переключает TwinSection в `lib/screens/boiler_digital_twin_screen.dart:223`–236. В _openComparison на 100–115 вызывается pushReplacement для BoilerDigitalTwinScreen. Нажатия клавиш редактора карты передаются в `lib/screens/map_screen.dart:1296` → `lib/providers/network_editor_controller.dart:647`.
- Реестр создаёт ManagementRegistryScreen._detail по импорту в `lib/management_registry/management_registry_screen.dart:106`–112 либо по идентификатору и территории в `lib/management_registry/registry_common.dart:354`–365. Ветви руководства и RegistryGisReportScreen в `lib/management_registry/management_registry_screen.dart:396`–436. Возврат на карту через openRegistryLocation в `lib/management_registry/map_navigation.dart:16`–34 и registryMapTargetProvider.show в `lib/screens/map_screen.dart:619`–638, отвязка на 752. Поле _Section.route из `lib/management_registry/management_registry_screen.dart:64` используется в запросе `lib/management_registry/registry_cards.dart:1384`.
- Для веб-сборки условные импорты в `lib/screens/settings_screen.dart:84`, 89 и 102 выбирают обёртки из `lib/screens/web_modules.dart:6`–62. DeferredPage связывает ReportsScreen, AddressCompareScreen и WhatsappBroadcastScreen с отложенными реализациями из screens. Класс финансовых отчётов объявлен отдельно в `lib/finance/reports/screens.dart:37`. Реэкспорт кассовой карточки находится в `lib/screens/cashier_detail_screen.dart:1`.
- В `lib/finance/tasks/summary.dart:113`–126 кнопки «Напоминания» и «Найти оплату» получают edit и findPayment. В `lib/finance/tasks/screens.dart:622`–624 им соответствуют _edit и _operation, на 431–450 создаются _Schedule и _Lookup. Кнопки секций подотчёта собирает _shortcuts в `lib/finance/advances/hub.dart:486`–541.
- Ctrl/Cmd+Enter вызывает SubmitShortcut при текущем маршруте в `lib/widgets/operator_shortcuts.dart:62`–73. Привязки к save и submit находятся в `lib/screens/meters/meter_bulk_readings_screen.dart:1009` и `lib/screens/cashier_detail/cashier_operation_panel.dart:1369`. Ctrl/Cmd+F фокусирует поиск в `lib/screens/address_book_screen.dart:882`–885.
