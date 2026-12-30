# Каталоги, быстрые действия и внешние ссылки

[Карта навигации](01_navigation.md) · Этап 1 · `784e49c`

Пункты меню учитываются как декларации. Проверки видимости, прав и текущего режима выполняются в исходниках. У встроенных настроек приведён тип виджета либо начало callback. Многоточие обозначает сокращённый фрагмент, полный код находится в указанной строке.

## Каталог настроек

`SettingsEntry.navigation` выбирает `routeName` или `page`, `action` использует также `onTap` в `lib/screens/settings/settings_catalog.dart:25`–39. Использование в `lib/screens/settings/settings_category_screen.dart:180`. Палитра запрашивает `entry.navigation` в `lib/screens/command_palette.dart:237`–259.

### `'downloads'` · `'Скачать приложение'`

`lib/screens/settings/settings_catalog.dart:167`

| Объявление | ID | Заголовок | Страница / действие |
| --- | --- | --- | --- |
| `lib/screens/settings/settings_catalog.dart:179` | `'download_windows_app'` | `'Скачать для Windows'` | `onTap → onWindows` |
| `lib/screens/settings/settings_catalog.dart:189` | `'download_android_app'` | `'Скачать для Android'` | `onTap → onAndroid` |
| `lib/screens/settings/settings_catalog.dart:200` | `'download_windows_msix'` | `'Скачать для Windows (MSIX)'` | `onTap → onMsix` |
| `lib/screens/settings/settings_catalog.dart:210` | `'download_windows_store'` | `'Microsoft Store'` | `onTap → onStore` |
| `lib/screens/settings/settings_catalog.dart:220` | `'check_installer_versions'` | `'Проверить версии ещё раз'` | `onTap → onRetry` |

### `'billing'` · `'Биллинг и начисления'`

`lib/screens/settings_screen.dart:828`

| Объявление | ID | Заголовок | Страница / действие |
| --- | --- | --- | --- |
| `lib/screens/settings_screen.dart:844` | `'tariffs'` | `'Тарифы'` | `page: const TariffsScreen()` |
| `lib/screens/settings_screen.dart:855` | `'extra_services'` | `'Дополнительные услуги'` | `page: const ExtraServicesScreen()` |
| `lib/screens/settings_screen.dart:872` | `'billing_run'` | `'Начисления'` | `page: const BillingScreen()` |
| `lib/screens/settings_screen.dart:885` | `'debt_backfill'` | `'Распределить долг по месяцам'` | `onTap → () => _openDebtBackfillFromSettings(hostContext)` |
| `lib/screens/settings_screen.dart:898` | `'receipts'` | `'Квитанции'` | `page: const ReceiptGenerationScreen()` |
| `lib/screens/settings_screen.dart:909` | `'receipt_default_style'` | `'Вид чека по умолчанию'` | `onTap → () => _showDefaultReceiptStyleDialog(hostContext)` |
| `lib/screens/settings_screen.dart:920` | `'archives'` | `'Архив начислений'` | `page: const OfflineGuard(feature: 'Архивы', child: ArchivesScreen())` |
| `lib/screens/settings_screen.dart:936` | `'org_requisites'` | `'Реквизиты организаций'` | `page: const OrgRequisitesScreen()` |
| `lib/screens/settings_screen.dart:952` | `'cashier_help'` | `'Инструкция кассира'` | `page: const CashierHelpScreen()` |
| `lib/screens/settings_screen.dart:961` | `'accountant_help'` | `'Инструкция бухгалтера (начисления, ПУ, нормативы и ГИС)'` | `onTap → () => openAccountantHelp(hostContext)` |

### `'documents'` · `'Документы и оплаты'`

`lib/screens/settings_screen.dart:978`

| Объявление | ID | Заголовок | Страница / действие |
| --- | --- | --- | --- |
| `lib/screens/settings_screen.dart:995` | `'uk_finance'` | `'Доходы и расходы'` | `page: FinanceHome()` |
| `lib/screens/settings_screen.dart:1004` | `'payment_documents'` | `'Платёжные документы'` | `page: const PaymentDocumentsScreen()` |
| `lib/screens/settings_screen.dart:1019` | `'sber_connection'` | `'СберБизнес API'` | `page: const SberConnectionScreen()` |
| `lib/screens/settings_screen.dart:1033` | `'qr_payments_review'` | `'Сверка переводов по QR'` | `page: const QrReviewScreen()` |
| `lib/screens/settings_screen.dart:1042` | `'off_balance'` | `'Снятые с баланса'` | `page: const OfflineGuard( feature: 'Снятые с баланса', child: OffBalanceScreen(), )` |
| `lib/screens/settings_screen.dart:1059` | `'activity_monitor'` | `'Монитор активности'` | `page: const OfflineGuard( feature: 'Монитор активности', child: ActivityMonitorScreen(), )` |
| `lib/screens/settings_screen.dart:1073` | `'audit_finance'` | `'Аудит операций'` | `page: const OfflineGuard( feature: 'Аудит финансов', child: AuditFinanceScreen(), )` |
| `lib/screens/settings_screen.dart:1095` | `'import_xls'` | `'Импорт начислений XLS'` | `page: const OfflineGuard(feature: 'Импорт', child: ImportXlsScreen())` |
| `lib/screens/settings_screen.dart:1114` | `'fix_declared_periods'` | `'Пересчитать периоды оплаты'` | `onTap → () => _fixDeclaredPeriods(hostContext)` |
| `lib/screens/settings_screen.dart:1127` | `'delete_all_docs'` | `'Удалить все документы'` | `onTap → () => _confirmDeleteAllDocs(hostContext)` |

### `'subscribers'` · `'Абоненты и льготы'`

`lib/screens/settings_screen.dart:1145`

| Объявление | ID | Заголовок | Страница / действие |
| --- | --- | --- | --- |
| `lib/screens/settings_screen.dart:1163` | `'accounts_list'` | `'Лицевые счета'` | `page: const AccountsListScreen()` |
| `lib/screens/settings_screen.dart:1175` | `'gis_contact_transfer'` | `'Телефоны из ГИС ЖКХ'` | `page: const GisContactTransferScreen()` |
| `lib/screens/settings_screen.dart:1188` | `'accounts_mass'` | `'Лицевые счета по квартирам'` | `page: const OfflineGuard( feature: 'Лицевые счета по квартирам', child: AccountsMassScreen(), )` |
| `lib/screens/settings_screen.dart:1209` | `'benefits'` | `'Льготы'` | `page: const BenefitsScreen()` |
| `lib/screens/settings_screen.dart:1220` | `'subsidies'` | `'Субсидии'` | `page: const SubsidiesScreen()` |
| `lib/screens/settings_screen.dart:1232` | `'meter_readings'` | `'Приборы учёта и показания'` | `page: const MetersScreen()` |
| `lib/screens/settings_screen.dart:1245` | `'meter_bulk_readings'` | `'Ведомость показаний'` | `page: const MeterBulkReadingsScreen()` |
| `lib/screens/settings_screen.dart:1261` | `'debt_notices'` | `'Уведомления о задолженности'` | `page: const DebtNoticesScreen()` |

### `'analytics'` · `perms.hasReportAccess ? 'Отчёты и аналитика' : 'ИИ-аналитика'`

`lib/screens/settings_screen.dart:1278`

| Объявление | ID | Заголовок | Страница / действие |
| --- | --- | --- | --- |
| `lib/screens/settings_screen.dart:1293` | `'ai_analytics'` | `'ИИ-аналитика'` | `page: const OfflineGuard(feature: 'ИИ-аналитика', child: AiAnalyticsScreen())` |
| `lib/screens/settings_screen.dart:1313` | `'reports'` | `'Реестры и отчёты'` | `page: const OfflineGuard(feature: 'Отчёты', child: ReportsScreen())` |
| `lib/screens/settings_screen.dart:1324` | `'custom_reports'` | `'Конструктор отчётов'` | `page: const OfflineGuard( feature: 'Конструктор отчётов', child: CustomReportScreen(), )` |
| `lib/screens/settings_screen.dart:1344` | `'report_sales_registry'` | `SalesRegistryScreen.title` | `page: const SalesRegistryScreen()` |
| `lib/screens/settings_screen.dart:1362` | `'report_turnover'` | `'Оборотная ведомость'` | `page: const OfflineGuard( feature: 'Отчёты', child: ReportsScreen(initialReportType: 'turnover'), )` |
| `lib/screens/settings_screen.dart:1377` | `'report_debtors'` | `'Список неплательщиков'` | `page: const OfflineGuard( feature: 'Отчёты', child: ReportsScreen(initialReportType: 'debtors'), )` |
| `lib/screens/settings_screen.dart:1393` | `'report_house_summary'` | `'Сводка по домам'` | `page: const OfflineGuard( feature: 'Отчёты', child: ReportsScreen(initialReportType: 'house_summary'), )` |
| `lib/screens/settings_screen.dart:1408` | `'report_monthly'` | `'Помесячная динамика'` | `page: const OfflineGuard( feature: 'Отчёты', child: ReportsScreen(initialReportType: 'monthly'), )` |
| `lib/screens/settings_screen.dart:1424` | `'report_debt_aging'` | `'Старение долгов и дисциплина'` | `page: const OfflineGuard( feature: 'Отчёты', child: ReportsScreen(initialReportType: 'debt_aging'), )` |
| `lib/screens/settings_screen.dart:1439` | `'report_payments_register'` | `'Реестр оплат'` | `page: const OfflineGuard( feature: 'Реестр оплат', child: PaymentsRegisterScreen(), )` |
| `lib/screens/settings_screen.dart:1456` | `'report_receipts'` | `'Реестр квитанций'` | `page: const OfflineGuard( feature: 'Отчёты', child: ReportsScreen(initialReportType: 'receipts'), )` |
| `lib/screens/settings_screen.dart:1471` | `'report_benefit_stats'` | `'Статистика льгот'` | `page: const OfflineGuard( feature: 'Отчёты', child: ReportsScreen(initialReportType: 'benefit_stats'), )` |
| `lib/screens/settings_screen.dart:1486` | `'report_export_xlsx'` | `'Экспорт в Excel'` | `page: const OfflineGuard( feature: 'Отчёты', child: ReportsScreen(initialReportType: 'export_xlsx'), )` |

### `'gis_exchange'` · `'ГИС ЖКХ и обмен данными'`

`lib/screens/settings_screen.dart:1509`

| Объявление | ID | Заголовок | Страница / действие |
| --- | --- | --- | --- |
| `lib/screens/settings_screen.dart:1527` | `'houses_export'` | `HouseExportScreen.title` | `page: const HouseExportScreen()` |
| `lib/screens/settings_screen.dart:1545` | `'incident_ai_settings'` | `IncidentAiSettingsScreen.title` | `page: const IncidentAiSettingsScreen()` |
| `lib/screens/settings_screen.dart:1566` | `'import_center'` | `'Загрузка МКД и счетов'` | `page: const OfflineGuard( feature: 'Загрузка МКД и счетов', child: ImportCenterScreen(), )` |
| `lib/screens/settings_screen.dart:1581` | `'gis_jkh'` | `'Интеграция с ГИС ЖКХ'` | `page: const OfflineGuard(feature: 'ГИС ЖКХ', child: GisScreen())` |
| `lib/screens/settings_screen.dart:1593` | `'data_import'` | `'Перенос из старой системы'` | `page: const OfflineGuard( feature: 'Перенос из старой системы', child: DataImportScreen(), )` |

### `'people_orgs'` · `'Люди и справочники'`

`lib/screens/settings_screen.dart:1614`

| Объявление | ID | Заголовок | Страница / действие |
| --- | --- | --- | --- |
| `lib/screens/settings_screen.dart:1633` | `'users_management'` | `'Управление пользователями'` | `page: const UserManagementScreen()` |
| `lib/screens/settings_screen.dart:1645` | `'residents_management'` | `'Управление жильцами'` | `page: const ResidentsManagementScreen()` |
| `lib/screens/settings_screen.dart:1660` | `'resident_dossiers'` | `'Досье и документы жильцов'` | `page: const DossierReviewQueueScreen()` |
| `lib/screens/settings_screen.dart:1673` | `'resident_announcements'` | `'Объявления жильцам'` | `page: const AnnouncementsManagementScreen()` |
| `lib/screens/settings_screen.dart:1685` | `'whatsapp_broadcast'` | `'WhatsApp-рассылка'` | `page: const WhatsappBroadcastScreen()` |
| `lib/screens/settings_screen.dart:1705` | `'address_book'` | `'База адресов'` | `page: const AddressBookScreen()` |
| `lib/screens/settings_screen.dart:1717` | `'address_compare'` | `'Сравнение адресов'` | `page: const OfflineGuard( feature: 'Сравнение адресов', child: AddressCompareScreen(), )` |
| `lib/screens/settings_screen.dart:1733` | `'house_duplicates'` | `'Дубли домов'` | `page: const HouseDuplicatesScreen()` |
| `lib/screens/settings_screen.dart:1745` | `'management_companies'` | `'Управляющие компании'` | `page: const ManagementRegistryScreen()` |
| `lib/screens/settings_screen.dart:1765` | `'organization_function'` | `'Функция организации'` | `page: OrganizationFunctionScreen( organizationName: organizationName, canChange: canChangeOrgFunction, )` |
| `lib/screens/settings_screen.dart:1790` | `'organizations'` | `'Организации'` | `page: const OrganizationsScreen()` |
| `lib/screens/settings_screen.dart:1801` | `'full_server_dump'` | `'Полный дамп БД сервера (.zip)'` | `onTap → () => _handleFullServerDump(hostContext)` |

### `'appearance'` · `'Оформление и карта'`

`lib/screens/settings_screen.dart:1819`

| Объявление | ID | Заголовок | Страница / действие |
| --- | --- | --- | --- |
| `lib/screens/settings_screen.dart:1838` | `'app_theme'` | `'Тема приложения'` | `customBuilder → (ctx) => _buildThemeSelector(ctx, r)` |
| `lib/screens/settings_screen.dart:1856` | `'show_pipes'` | `'Показать трубы'` | `customBuilder → (ctx) => _buildToggleRow( ctx, icon: Icons.route_rounded, iconColor: Colors.teal, title: '…` |
| `lib/screens/settings_screen.dart:1875` | `'map_unread_shake'` | `'Анимация новых сообщений на карте'` | `customBuilder → (ctx) => _buildToggleRow( ctx, icon: Icons.vibration_rounded, iconColor: AppTheme.orange(c…` |
| `lib/screens/settings_screen.dart:1895` | `'map_tile'` | `'Подложка карты'` | `customBuilder → (ctx) => _buildMapTileSelector(ctx, r)` |

### `'sync_network'` · `'Синхронизация и сеть'`

`lib/screens/settings_screen.dart:1911`

| Объявление | ID | Заголовок | Страница / действие |
| --- | --- | --- | --- |
| `lib/screens/settings_screen.dart:1935` | `'sync_queue'` | `'Очередь синхронизации'` | `page: const SyncQueueScreen()` |
| `lib/screens/settings_screen.dart:1955` | `'full_sync'` | `'Загрузить все данные с сервера'` | `onTap → () => _handleFullSync(hostContext)` |
| `lib/screens/settings_screen.dart:1967` | `'local_db_dump'` | `kIsWeb ? 'Выгрузить локальные данные (.zip)' : 'Выгрузить локальную БД (.zip)'` | `onTap → () => _handleLocalDatabaseDump(hostContext)` |
| `lib/screens/settings_screen.dart:1988` | `'vpn_help'` | `'Настроить исключение VPN'` | `page: const VpnHelpScreen()` |
| `lib/screens/settings_screen.dart:2006` | `'ws_diagnostics'` | `'Диагностика WebSocket'` | `onTap → () => _showWebSocketStatsDialog(hostContext)` |

### `'work_location'` · `'Геопозиция по графику'`

`lib/screens/settings_screen.dart:2026`

| Объявление | ID | Заголовок | Страница / действие |
| --- | --- | --- | --- |
| `lib/screens/settings_screen.dart:2036` | `'work_location_status'` | `'Геопозиция по графику'` | `customBuilder → WorkLocationInfoPanel` |

### `'ios_notifications'` · `'Уведомления iPhone'`

`lib/screens/settings_screen.dart:2050`

| Объявление | ID | Заголовок | Страница / действие |
| --- | --- | --- | --- |
| `lib/screens/settings_screen.dart:2060` | `'ios_push_registration'` | `'Уведомления iPhone'` | `customBuilder → IosPushSettingsPanel` |

### `'windows_notifications'` · `'Уведомления Windows'`

`lib/screens/settings_screen.dart:2074`

| Объявление | ID | Заголовок | Страница / действие |
| --- | --- | --- | --- |
| `lib/screens/settings_screen.dart:2084` | `'windows_notification_settings'` | `'Уведомления Windows'` | `customBuilder → WindowsNotificationSettingsPanel` |

### `'app_updates'` · `kIsWeb ? 'Обновление сайта' : 'Обновление приложения'`

`lib/screens/settings_screen.dart:2098`

| Объявление | ID | Заголовок | Страница / действие |
| --- | --- | --- | --- |
| `lib/screens/settings_screen.dart:2116` | `'update_pulse'` | `'Обновить Pulse'` | `customBuilder → WebUpdatePanel, NativeUpdatePanel` |

### `'about_legal'` · `'О приложении и приватность'`

`lib/screens/settings_screen.dart:2133`

| Объявление | ID | Заголовок | Страница / действие |
| --- | --- | --- | --- |
| `lib/screens/settings_screen.dart:2148` | `'privacy_policy'` | `'Политика конфиденциальности'` | `page: const LegalInfoScreen(mode: LegalInfoMode.privacy)` |
| `lib/screens/settings_screen.dart:2159` | `'terms_of_use'` | `'Условия использования'` | `page: const LegalInfoScreen(mode: LegalInfoMode.terms)` |
| `lib/screens/settings_screen.dart:2170` | `'hidden_chat_users'` | `'Скрытые пользователи'` | `page: const HiddenUsersScreen()` |
| `lib/screens/settings_screen.dart:2181` | `'app_support'` | `'Поддержка'` | `page: const LegalInfoScreen(mode: LegalInfoMode.support)` |
| `lib/screens/settings_screen.dart:2198` | `'delete_my_account'` | `'Удаление аккаунта'` | `page: const AccountDeletionScreen()` |

### Объявления за пределами конструкторов категорий

| Объявление | ID | Заголовок | Страница / действие |
| --- | --- | --- | --- |
| `lib/finance/advances/assist_links.dart:92` | `'advance_${section.isEmpty ? "home" : section}'` | `title` | `routeName: section.isEmpty ? advancePath : '$advancePath?section=$section'` |
| `lib/screens/settings/finance_search.dart:39` | `'uk_finance_${path.split('/').last}'` | `title ?? page.label` | `routeName: path` |
| `lib/screens/settings/finance_search.dart:362` | `'uk_finance_analysis'` | `'Финансы в Pulse AI'` | `routeName: FinanceAnalysisMenu.route` |

## Финансовые пункты поиска

`lib/screens/settings/finance_search.dart:26`–51 формирует путь по `MoneyPage.name` либо явно указанному маршруту. В `lib/finance/advances/assist_links.dart:85`–102 имя секции становится параметром `section`.

| Вызов | Страница / раздел | Заголовок | Итоговый путь |
| --- | --- | --- | --- |
| `lib/finance/advances/assist_links.dart:107` | `home` | `advanceTitle` | `/finance/advances` |
| `lib/finance/advances/assist_links.dart:137` | `records` | `'Документы организации'` | `/finance/advances?section=records` |
| `lib/finance/advances/assist_links.dart:146` | `mine` | `'Мои заявки'` | `/finance/advances?section=mine` |
| `lib/finance/advances/assist_links.dart:154` | `approval` | `'На согласовании'` | `/finance/advances?section=approval` |
| `lib/finance/advances/assist_links.dart:162` | `issue` | `'К выдаче'` | `/finance/advances?section=issue` |
| `lib/finance/advances/assist_links.dart:170` | `return` | `cash ? 'Принять остаток' : 'Возврат подотчёта'` | `/finance/advances?section=return` |
| `lib/finance/advances/assist_links.dart:178` | `check` | `'Проверить авансовые отчёты'` | `/finance/advances?section=check` |
| `lib/finance/advances/assist_links.dart:185` | `reimburse` | `'Возмещение'` | `/finance/advances?section=reimburse` |
| `lib/finance/advances/assist_links.dart:192` | `overdue` | `'Просрочено'` | `/finance/advances?section=overdue` |
| `lib/finance/advances/assist_links.dart:201` | `forms` | `'Документы по заявке'` | `/finance/advances?section=forms` |
| `lib/finance/advances/assist_links.dart:209` | `export` | `'Выгрузка документов'` | `/finance/advances?section=export` |
| `lib/finance/advances/assist_links.dart:217` | `assist` | `'Подотчёт в Pulse AI'` | `/finance/advances?section=assist` |
| `lib/finance/advances/assist_links.dart:234` | `tasks` | `'Задачи по подотчёту'` | `/finance/advances?section=tasks` |
| `lib/screens/settings/finance_search.dart:53` | `overview` | `'Обзор финансов'` | `/finance/overview` |
| `lib/screens/settings/finance_search.dart:59` | `reports` | `'Платёжный календарь'` | `/finance/calendar` |
| `lib/screens/settings/finance_search.dart:67` | `reports` | `'Обязательства и поступления'` | `/finance/obligations` |
| `lib/screens/settings/finance_search.dart:75` | `reports` | `'Сверка с РСО'` | `/finance/rso` |
| `lib/screens/settings/finance_search.dart:83` | `journal` | `'Журнал операций'` | `/finance/journal` |
| `lib/screens/settings/finance_search.dart:97` | `shifts` | `'Касса и смены'` | `/finance/shifts` |
| `lib/screens/settings/finance_search.dart:121` | `shifts` | `'Касса за год'` | `/finance/cash-year` |
| `lib/screens/settings/finance_search.dart:136` | `accounts` | `page.label` | `/finance/accounts` |
| `lib/screens/settings/finance_search.dart:146` | `shifts` | `'Пересчёт наличных'` | `/finance/counts` |
| `lib/screens/settings/finance_search.dart:155` | `bank` | `page.label` | `/finance/bank` |
| `lib/screens/settings/finance_search.dart:173` | `tasks` | `'Задачи и напоминания'` | `/finance/tasks` |
| `lib/screens/settings/finance_search.dart:180` | `purchases` | `'Закупки и инциденты'` | `/finance/purchases` |
| `lib/screens/settings/finance_search.dart:195` | `payroll` | `staff ? 'Штат и ГПХ' : 'Выплаты сотрудникам'` | `/finance/payroll` |
| `lib/screens/settings/finance_search.dart:222` | `reports` | `export ? 'Отчёты и выгрузка' : 'Отчёты и сверка итогов'` | `/finance/reports` |
| `lib/screens/settings/finance_search.dart:238` | `reports` | `'Годовые отчёты'` | `/finance/year` |
| `lib/screens/settings/finance_search.dart:255` | `reports` | `'Годовая бухгалтерская отчётность'` | `/finance/annual` |
| `lib/screens/settings/finance_search.dart:280` | `reports` | `'Финансово-хозяйственная деятельность'` | `/finance/activity` |
| `lib/screens/settings/finance_search.dart:298` | `reports` | `'Годовой отчёт по дому'` | `/finance/building-year` |
| `lib/screens/settings/finance_search.dart:319` | `periods` | `page.label` | `/finance/periods` |
| `lib/screens/settings/finance_search.dart:327` | `readiness` | `page.label` | `/finance/readiness` |
| `lib/screens/settings/finance_search.dart:332` | `settings` | `page.label` | `/finance/settings` |
| `lib/screens/settings/finance_search.dart:338` | `settings` | `'Правила организации'` | `/finance/policy` |
| `lib/screens/settings/finance_search.dart:346` | `purchaseSettings` | `page.label` | `/finance/purchaseSettings` |

## Команды и вызовы обработчиков

Здесь собраны передача управления карте, открытие справки, разделы поиска и быстрые переходы из подотчёта. Указано вызываемое выражение, включая переменные.

### finance/advances

| Вызов | Контекст | Выражение |
| --- | --- | --- |
| `lib/finance/advances/activity_summary.dart:72` | `_SummaryState._open` | `scope.open(id)` |
| `lib/finance/advances/annual.dart:458` | `_AnnualState._case` | `scope.open(row['purchase_id'])` |
| `lib/finance/advances/assist.dart:291` | `_AssistantState._open` | `scope.open(id)` |
| `lib/finance/advances/bank.dart:275` | `_Order.build` | `openAdvanceForms( context, scope, kind: 'payment', ref: order['id'].toString(), )` |
| `lib/finance/advances/bank.dart:432` | `_QueueState.build` | `widget.scope.open(item['id'])` |
| `lib/finance/advances/case_screen.dart:420` | `_AdvanceQueueState.build` | `widget.scope.open(row.id)` |
| `lib/finance/advances/cash.dart:225` | `_Order._print` | `openAdvanceForms( context, scope, kind: book ? 'ko4' : row['series'] == 'ПКО' ? 'pko' : 'rko', ref: book ? "${row['account_id']}:${row['date']}" : row['id'…` |
| `lib/finance/advances/cash_desk.dart:151` | `_DeskState._open` | `scope.open(id)` |
| `lib/finance/advances/expense.dart:547` | `_Report.build` | `openAdvanceForms( context, scope, kind: 'ao1', ref: r['id'].toString(), )` |
| `lib/finance/advances/export.dart:472` | `_PackagesState._job` | `widget.scope.open(pid)` |
| `lib/finance/advances/forms.dart:437` | `_FormsSectionState.build` | `scope.open(r['id'] as int)` |
| `lib/finance/advances/purchases.dart:428` | `_PurchasesSectionState.build` | `s.open(other['id'])` |
| `lib/finance/advances/purchases.dart:541` | `_PurchasesSectionState.build` | `openAdvanceForms( context, s, kind: application ? 'application' : batch && buyer ? 'extract' : 'order', )` |
| `lib/finance/advances/purchases.dart:578` | `_PurchasesSectionState.build` | `openAdvanceForms(context, s, kind: 'extract')` |
| `lib/finance/advances/purchases_editor.dart:408` | `_EditorState._save` | `open(id)` |
| `lib/finance/advances/reports.dart:479` | `_ReportsState._row` | `scope.open(row['purchase_id'])` |
| `lib/finance/advances/staff.dart:529` | `_PersonState.build` | `b.scope.open(row['id'])` |

### finance/journal

| Вызов | Контекст | Выражение |
| --- | --- | --- |
| `lib/finance/journal/entry.dart:227` | `_EntryPageState.content` | `source('incident', row['incident_id'])` |
| `lib/finance/journal/entry.dart:231` | `_EntryPageState.content` | `source('payment', id)` |
| `lib/finance/journal/entry.dart:236` | `_EntryPageState.content` | `source('purchase', id)` |
| `lib/finance/journal/entry.dart:240` | `_EntryPageState.content` | `source('shifts', details['shift_id'] as int?)` |
| `lib/finance/journal/entry.dart:248` | `_EntryPageState.content` | `source('bank', details['candidate_id'] as int?)` |
| `lib/finance/journal/entry.dart:256` | `_EntryPageState.content` | `source('payout-entry', row['id'])` |
| `lib/finance/journal/operations.dart:199` | `_OperationsState.buildScreen` | `source('bank')` |
| `lib/finance/journal/overview.dart:266` | `_OverviewState.content` | `source('bank')` |
| `lib/finance/journal/overview.dart:269` | `_OverviewState.content` | `source('shifts')` |
| `lib/finance/journal/overview.dart:277` | `_OverviewState.content` | `source('purchases')` |
| `lib/finance/journal/overview.dart:447` | `_OverviewState.content` | `source('bank')` |
| `lib/finance/journal/overview.dart:454` | `_OverviewState.content` | `source('shifts')` |
| `lib/finance/journal/overview.dart:468` | `_OverviewState.content` | `source('purchases')` |
| `lib/finance/journal/overview.dart:473` | `_OverviewState.content` | `source('payroll')` |
| `lib/finance/journal/overview.dart:480` | `_OverviewState.content` | `source('reports')` |

### management_registry

| Вызов | Контекст | Выражение |
| --- | --- | --- |
| `lib/management_registry/gis_report_screen.dart:2567` | `_ReportState._house` | `openRegistryLocation( this.context, ref, row['location_id'] as int, )` |
| `lib/management_registry/house_duplicates_screen.dart:551` | `_DirectoryState.build` | `openRegistryLocation(context, ref, id)` |
| `lib/management_registry/map_link_dialog.dart:324` | `_LinkDialogState._openLinked` | `openRegistryLocation(context, ref, id)` |
| `lib/management_registry/registry_cards.dart:453` | `RegistryGisCandidate.build` | `openRegistryLocation(context, ref, location)` |
| `lib/management_registry/registry_cards.dart:506` | `RegistryGisCandidate.build` | `openRegistryLocation(context, ref, location)` |
| `lib/management_registry/registry_cards.dart:825` | `RegistryPossibleGisMatch.build` | `openRegistryLocation(context, ref, alternate)` |
| `lib/management_registry/registry_cards.dart:900` | `RegistryPossibleGisMatch.build` | `openRegistryLocation(context, ref, alternate)` |
| `lib/management_registry/registry_cards.dart:1611` | `_DetailState.build` | `openRegistryLocation(context, ref, id)` |

### screens

| Вызов | Контекст | Выражение |
| --- | --- | --- |
| `lib/screens/account_details_screen.dart:399` | `_AccountDetailsScreenState.build` | `AccountantHelpButton(AccountantTopic.account)` |
| `lib/screens/account_form_screen.dart:539` | `_AccountFormScreenState.build` | `const AccountantHelpButton(AccountantTopic.account)` |
| `lib/screens/accountant_help_screen.dart:39` | `AccountantHelpButton.build` | `openAccountantHelp(context, topic: topic)` |
| `lib/screens/address_compare_screen.dart:4560` | `_AddressCompareScreenState._buildRecentSessionTile.open` | `continueRegistryComparison(context, ref, s.sessionId, importId)` |
| `lib/screens/billing_screen.dart:1241` | `_BillingScreenState.build` | `AccountantHelpButton(AccountantTopic.billing)` |
| `lib/screens/charge_preview_screen.dart:357` | `_ChargePreviewScreenState.build` | `const AccountantHelpButton(AccountantTopic.billing)` |
| `lib/screens/command_palette.dart:265` | `_PaletteState._house` | `widget.onHouse(house)` |
| `lib/screens/command_palette.dart:301` | `_PaletteState._local` | `widget.onBoiler(b)` |
| `lib/screens/gis_screen.dart:1454` | `_GisScreenState.build` | `const AccountantHelpButton(AccountantTopic.gis)` |
| `lib/screens/gis_screen.dart:3825` | `_GisScreenState._buildActiveSectionContent` | `MeterHelpButton( initialSection: MeterHelpSection.gis, label: 'Открыть полную инструкцию по ПУ и ГИС ЖКХ', )` |
| `lib/screens/ios_push_settings_screen.dart:58` | `_IosPushSettingsPanelState._openSettings` | `openIosNotificationSettings()` |
| `lib/screens/map_screen.dart:885` | `MapScreenState._locateMe` | `Geolocator.openLocationSettings()` |
| `lib/screens/map_screen.dart:908` | `MapScreenState._locateMe` | `Geolocator.openAppSettings()` |
| `lib/screens/map_screen.dart:926` | `MapScreenState._locateMe` | `Geolocator.openAppSettings()` |
| `lib/screens/map_screen.dart:4921` | `MapScreenState.openCommandPalette` | `showOperatorPalette( context, ref, onHouse: (loc) => _showHouseDetailSheet(loc, canUseMap: canUseMap), onBoiler: (bh) => _showBoilerHouseDetailSheet(bh, ca…` |
| `lib/screens/map_screen.dart:8069` | `MapScreenState._showBoilerHouseDetailSheet` | `showBoilerHouseDetailSheet( context, initialBoilerHouse: bh, onOpenHouse: (loc) => _showHouseDetailSheet(loc, canUseMap: canUseMap), onEditBoilerHouse: _ed…` |
| `lib/screens/map_screen.dart:8133` | `MapScreenState._showHouseDetailSheet` | `showHouseDetailSheet( context, initialLocation: initialLoc, onEditLocation: _editLocation, onDraw3DBuilding: (loc) { if (canUseMap?.call() == false) return…` |
| `lib/screens/payment_documents_screen.dart:2942` | `_PaymentDocumentsScreenState._selectDocumentAction` | `openAccountantHelp(context, topic: AccountantTopic.account)` |
| `lib/screens/payment_documents_screen.dart:3154` | `_PaymentDocumentsScreenState.build` | `showSyncCenterSheet(ctx)` |
| `lib/screens/receipt_generation_screen.dart:739` | `_ReceiptGenerationScreenState.build` | `const AccountantHelpButton(AccountantTopic.receipts)` |
| `lib/screens/reports_screen.dart:362` | `_ReportsScreenState.build` | `showFinanceGlossarySheet(context)` |
| `lib/screens/resource_rule_form.dart:494` | `_ResourceRuleFormState.build` | `const AccountantHelpButton(AccountantTopic.tariffs)` |
| `lib/screens/resource_rules_screen.dart:246` | `_ResourceRulesScreenState.build` | `const AccountantHelpButton(AccountantTopic.tariffs)` |
| `lib/screens/settings_screen.dart:971` | `_SettingsScreenState._buildCatalog` | `openAccountantHelp(hostContext)` |
| `lib/screens/tariffs_screen.dart:195` | `_TariffsScreenState.build` | `const AccountantHelpButton(AccountantTopic.tariffs)` |
| `lib/screens/work_location_settings.dart:86` | `_WorkLocationInfoPanelState._openSettings` | `Geolocator.openAppSettings()` |

### screens/cashier_detail

| Вызов | Контекст | Выражение |
| --- | --- | --- |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:1063` | `_CashierDetailScreenState._buildAppBarActions` | `openAccountantHelp(context, topic: AccountantTopic.account)` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:2067` | `_CashierDetailScreenState._buildPendingOutboxCard` | `showSyncCenterSheet(context)` |
| `lib/screens/cashier_detail/cashier_meters_card.dart:369` | `_CashierMetersCardState.build` | `showMeterHelpSheet( context, initialSection: showReadingsHelp ? MeterHelpSection.readings : MeterHelpSection.meters, )` |

### screens/meters

| Вызов | Контекст | Выражение |
| --- | --- | --- |
| `lib/screens/meters/meter_bulk_readings_screen.dart:920` | `_MeterBulkReadingsScreenState.build` | `const MeterHelpButton(initialSection: MeterHelpSection.readings)` |
| `lib/screens/meters/meter_detail_screen.dart:384` | `_MeterDetailScreenState._onArchive` | `const MeterHelpButton( initialSection: MeterHelpSection.meters, compact: true, )` |
| `lib/screens/meters/meter_detail_screen.dart:721` | `_MeterDetailScreenState.build` | `const MeterHelpButton(initialSection: MeterHelpSection.meters)` |
| `lib/screens/meters/meters_screen.dart:342` | `_MetersScreenState.build` | `const MeterHelpButton(initialSection: MeterHelpSection.overview)` |
| `lib/screens/meters/meters_screen.dart:407` | `_MetersScreenState.build` | `showMeterHelpSheet(context)` |
| `lib/screens/meters/meters_screen.dart:474` | `_MetersScreenState.build` | `const MeterHelpButton(compact: true)` |

### screens/reports

| Вызов | Контекст | Выражение |
| --- | --- | --- |
| `lib/screens/reports/custom_report_screen.dart:321` | `_CustomReportScreenState.build` | `showFinanceGlossarySheet(context)` |
| `lib/screens/reports/report_sections/executive_summary_section.dart:47` | `ExecutiveInsightsCard.build` | `showFinanceGlossarySheet(context)` |

### utils

| Вызов | Контекст | Выражение |
| --- | --- | --- |
| `lib/utils/media_permission_helper.dart:34` | `handleMediaPickerError` | `Geolocator.openAppSettings()` |

### widgets

| Вызов | Контекст | Выражение |
| --- | --- | --- |
| `lib/widgets/cashier_financial_guard.dart:116` | `CashierFinancialGuard.checkBeforeShiftClose` | `showSyncCenterSheet(context)` |
| `lib/widgets/cashier_financial_guard.dart:171` | `CashierFinancialGuard.confirmOrganizationSwitch` | `showSyncCenterSheet(context)` |
| `lib/widgets/connectivity_banner.dart:94` | `_ConnectivityBannerState._openQueue` | `showSyncCenterSheet(context)` |
| `lib/widgets/logout_confirm.dart:122` | `_LogoutConfirmDialogState.build` | `showSyncCenterSheet(widget.hostContext)` |
| `lib/widgets/resilient_ui.dart:120` | `CashierOutboxHeaderChip.build` | `showSyncCenterSheet(context)` |

### widgets/meters

| Вызов | Контекст | Выражение |
| --- | --- | --- |
| `lib/widgets/meters/meter_form_sheet.dart:1301` | `_MeterFormSheetState.build` | `const MeterHelpButton( initialSection: MeterHelpSection.meters, compact: true, )` |
| `lib/widgets/meters/meter_gis_exchange_sheet.dart:476` | `_MeterGisExchangeSheetState.build` | `const MeterHelpButton( initialSection: MeterHelpSection.gis, compact: true, )` |
| `lib/widgets/meters/meter_help_sheet.dart:141` | `MeterHelpButton.build` | `showMeterHelpSheet( context, initialSection: initialSection, )` |
| `lib/widgets/meters/meter_help_sheet.dart:152` | `MeterHelpButton.build` | `showMeterHelpSheet( context, initialSection: initialSection, )` |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart:197` | `_QuickCreateMeterSheetState.build` | `const MeterHelpButton( initialSection: MeterHelpSection.meters, compact: true, )` |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart:867` | `_VerifyMeterDialogState.build` | `const MeterHelpButton( initialSection: MeterHelpSection.meters, compact: true, )` |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart:1546` | `_ReplaceMeterDialogState.build` | `const MeterHelpButton( initialSection: MeterHelpSection.meters, compact: true, )` |
| `lib/widgets/meters/meter_reading_sheet.dart:772` | `_MeterReadingSheetState.build` | `const MeterHelpButton( initialSection: MeterHelpSection.readings, compact: true, )` |
| `lib/widgets/meters/meter_settings_dialog.dart:501` | `_MeterSettingsDialogState.build` | `const MeterHelpButton( initialSection: MeterHelpSection.setup, compact: true, )` |

### widgets/pulse_search

| Вызов | Контекст | Выражение |
| --- | --- | --- |
| `lib/widgets/pulse_search/panels.dart:141` | `_PanelState._open` | `session.open(context, { key: id, }, heading: (notification ? item['title'] : item['name']) as String)` |
| `lib/widgets/pulse_search/panels.dart:199` | `_PanelState.build` | `session.openPanel(context, SearchPanel.saved)` |
| `lib/widgets/pulse_search/panels.dart:506` | `_MetricState.build` | `widget.session.open( context, _request, heading: widget.item['name'] as String, )` |
| `lib/widgets/pulse_search/results.dart:111` | `_ResultsState._ask` | `session.open( context, { 'question': question, 'continuation': ?_pages.first.continuation, 'google_raw': catalog.raw, }, heading: question, selectedSource:…` |
| `lib/widgets/pulse_search/results.dart:123` | `_ResultsState._suggestion` | `session.open(context, { 'question': question, 'source': ?widget.selectedSource, 'local_only': true, 'google_raw': false, }, heading: question)` |
| `lib/widgets/pulse_search/results.dart:164` | `_ResultsState._drill` | `session.open( context, {'continuation': _pages.first.continuation, 'row': ?row}, action: 'drilldown', heading: 'Записи для расчёта', selectedSource: widget…` |
| `lib/widgets/pulse_search/results.dart:504` | `_RecordState.build` | `session.open( context, { 'continuation': widget.token, 'kind': reference.kind, 'id': reference.id, 'source': link.id, }, heading: link.title, action: 'rela…` |
| `lib/widgets/pulse_search/workspace.dart:124` | `_WorkspaceState.build` | `session.openPanel(inner, panel)` |
| `lib/widgets/pulse_search/workspace.dart:146` | `_WorkspaceState.build` | `session.open(inner, { 'question': task.question, 'source': ?source, 'view': task.view.name, 'google_raw': catalog.raw, }, heading: task.question)` |
| `lib/widgets/pulse_search/workspace.dart:209` | `_Menu.build` | `session.openPanel(context, panel)` |

### Запуск

| Вызов | Контекст | Выражение |
| --- | --- | --- |
| `lib/main.dart:1110` | `_MyAppState.build` | `_mapKey.currentState?.openCommandPalette()` |

## Исходящие ссылки и системные окна

Здесь `launchUrl`, вызовы окон браузера и системных настроек разделены с внутренними именами Flutter. Значения URI могут поступать из переменных.

| Место | Контекст | Вызов |
| --- | --- | --- |
| `lib/screens/debt_notices_screen.dart:1918` | `_DebtNoticesScreenState._shareSingleWhatsApp` | `launchUrl(waUrl, mode: LaunchMode.externalApplication)` |
| `lib/screens/debt_notices_screen.dart:1943` | `_DebtNoticesScreenState._shareSingleWhatsApp` | `launchUrl(waUrl, mode: LaunchMode.externalApplication)` |
| `lib/screens/ios_push_settings_screen.dart:58` | `_IosPushSettingsPanelState._openSettings` | `openIosNotificationSettings()` |
| `lib/screens/legal_info_screen.dart:35` | `LegalInfoScreen._openExternalUrl` | `launchUrl(uri, mode: LaunchMode.externalApplication)` |
| `lib/screens/login_screen.dart:543` | `_LoginScreenState._openInstallerDownload` | `launchUrl(uri, mode: LaunchMode.externalApplication)` |
| `lib/screens/map_screen.dart:885` | `MapScreenState._locateMe` | `Geolocator.openLocationSettings()` |
| `lib/screens/map_screen.dart:908` | `MapScreenState._locateMe` | `Geolocator.openAppSettings()` |
| `lib/screens/map_screen.dart:926` | `MapScreenState._locateMe` | `Geolocator.openAppSettings()` |
| `lib/screens/map_screen.dart:6343` | `MapScreenState._open2GIS` | `launchUrl(url, mode: LaunchMode.externalApplication)` |
| `lib/screens/org_requisites_screen.dart:177` | `_OrgRequisitesScreenState._openExternalUrl` | `launchUrl(uri, mode: LaunchMode.externalApplication)` |
| `lib/screens/profile_screen.dart:834` | `_ProfileScreenState._open2GIS` | `launchUrl(deepLink, mode: LaunchMode.externalApplication)` |
| `lib/screens/profile_screen.dart:836` | `_ProfileScreenState._open2GIS` | `launchUrl(webFallback, mode: LaunchMode.externalApplication)` |
| `lib/screens/profile_screen.dart:839` | `_ProfileScreenState._open2GIS` | `launchUrl(webFallback, mode: LaunchMode.externalApplication)` |
| `lib/screens/settings_screen.dart:2255` | `_SettingsScreenState._downloadApp` | `launchUrl(uri, mode: LaunchMode.externalApplication)` |
| `lib/screens/vpn_help_screen.dart:30` | `_launchHapp` | `launchUrl(Uri.parse('happ://'), mode: LaunchMode.externalApplication)` |
| `lib/screens/work_location_settings.dart:86` | `_WorkLocationInfoPanelState._openSettings` | `Geolocator.openAppSettings()` |
| `lib/services/ios_updates.dart:148` | — | `launchUrl(uri, mode: LaunchMode.externalApplication)` |
| `lib/utils/media_permission_helper.dart:34` | `handleMediaPickerError` | `Geolocator.openAppSettings()` |
| `lib/utils/reload_map_web.dart:5` | `reloadMapTab` | `web.window.location.reload()` |
| `lib/utils/web_print_web.dart:45` | `printPdfOnWeb.openOrDownloadFallback` | `web.window.open(pdfUrl, '_blank')` |
| `lib/widgets/ai_report_sheet.dart:785` | `_AiReportSheetState._phoneAction` | `launchUrl(Uri(scheme: 'tel', path: normalized))` |
| `lib/widgets/boiler_house/boiler_house_detail_sheet.dart:212` | `_BoilerHouseDetailSheetState._open2Gis` | `launchUrl(uri, mode: LaunchMode.externalApplication)` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:1357` | `_EquipmentUnitDetailSheetState._buildSchematicTab` | `launchUrl(uri, mode: LaunchMode.externalApplication)` |
| `lib/widgets/heating_network/network_node_sheet.dart:359` | `_NetworkNodeSheetState._openDocumentUrl` | `launchUrl(uri, mode: LaunchMode.externalApplication)` |
| `lib/widgets/house_detail/house_incidents_pdf_sheet.dart:300` | `_HouseIncidentsPdfSheetState._showSavedSnackBar` | `launchUrl(Uri.file(savedPath))` |
| `lib/widgets/house_detail/house_media_docs.dart:818` | `_HouseDocumentsSheetState._downloadDocument` | `launchUrl(Uri.file(savePath))` |
| `lib/widgets/incident_detail/incident_attachments_card.dart:383` | `_IncidentAttachmentsCardState._open` | `launchUrl(Uri.file(file.path))` |
| `lib/widgets/pulse_search/results.dart:390` | `_Fields.build` | `launchUrl(Uri(scheme: 'tel', path: number))` |
| `lib/widgets/web_update_panel.dart:11` | — | `launchUrl(url, webOnlyWindowName: '_self')` |
| `lib/widgets/windows_notification_settings_panel.dart:145` | `_WindowsNotificationSettingsPanelState.build` | `launchUrl( Uri.parse('ms-settings:notifications'), mode: LaunchMode.externalApplication, )` |
