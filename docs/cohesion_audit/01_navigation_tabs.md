# Вкладки, разделы и встроенная навигация

[Карта навигации](01_navigation.md) · Этап 1 · `784e49c`

Встроенные разделы могут переключаться внутри уже созданной страницы. Затем приведены все вызовы контейнеров вкладок и переключателей, включая фильтры, и методы построения частей интерфейса по имени. Эти списки фиксируют границы UI, без вывода о числе доступных пользователю страниц.

## Переключение содержимого

| Компонент | Содержимое и точки выбора |
| --- | --- |
| `MainTabsScreen` | `lib/screens/main_tabs_screen.dart:25`–28 список MapScreen, IncidentListScreen, SettingsScreen. IndexedStack на 88, NavigationBar на 125. Выбор home у MyApp задан отдельно. |
| `SettingsScreen` | `lib/screens/settings_screen.dart:2266`–2312 выбор категории меняет состояние split view либо открывает SettingsCategoryScreen. При поиске используются action и подсветка. `lib/screens/settings/settings_category_screen.dart:69` SettingsCategoryBody. |
| `FinanceHome` | `lib/finance/destinations.dart:7` и `lib/finance/finance_home.dart:155`–170 сопоставляют MoneyPage с содержимым. `lib/finance/finance_home.dart:267`–316 выбор и отдельная ветвь AdvanceDestination, JournalScreen сохраняет JournalPosition. |
| Подотчёт | `lib/finance/advances/hub.dart:208`–230 компоненты секций, 436 переключение, 453 меню, 527 кнопки, 548–599 сборка очереди и карточки. `lib/finance/advances/case_screen.dart:218`–235, 311–320, 391–392 фильтры очереди и подтипы согласования. |
| Банк и отчёты | `lib/finance/bank/widgets.dart:907` и `lib/finance/bank/screens.dart:327` операции, версии, расхождения, проверка дня. `lib/finance/reports/screens.dart:106`, 787–808 график, записи и остатки. `lib/finance/activity/preview.dart:3`, 141–196 сводка, месяцы, категории, дома и направления. |
| Годовые формы | `lib/finance/annual/screens.dart:598` и 1040–1047 комплект, динамические report.sections, пояснения, проверка, история. Выбор _details, _Sheet, _checks и _history в `lib/finance/annual/pages.dart:19`. Главы отчёта дома в `lib/finance/building_year/guidance.dart:3` и переход по ключу в `lib/finance/building_year/screens.dart:496`. |
| Реестр управления | `lib/management_registry/management_registry_screen.dart:55`, 223, 273, 855–859 дома, организации, загрузки и замечания. Строки разделов в `lib/management_registry/registry_cards.dart:395`. У организации дома, лицензии, профиль и история в `lib/management_registry/registry_company_card.dart:235`–239. |
| Цифровой двойник | `lib/screens/boiler_digital_twin_screen.dart:691` и 749–867 выбор overview, params и компонентов TwinEquipmentTab, TwinEventsJournalTab, TwinEfficiencyTab, TwinMaintenanceTab, TwinAppealsTab. `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:665` ручные данные, пороги, устройства, визуализация, ввод в эксплуатацию, качество данных. |
| Дом и оборудование | `lib/widgets/house_form_dialog.dart:1821`, 2195, 2324 основное, ГИС, документы и работы. `lib/widgets/equipment/equipment_unit_detail_sheet.dart:774` паспорт, схема, компоненты, история. `lib/widgets/incident_type_picker.dart:130` группы ресурсов и управления. |
| Лицевой счёт, касса | `lib/screens/account_dossier_360_screen.dart:420`–443 обзор и оплаты, жалобы ГИС, действия. `lib/screens/cashier_detail/cashier_unified_history.dart:299`–331 и 440–465 ledger, months, journal. Режимы операции и оплаты в `lib/screens/cashier_detail/cashier_operation_panel.dart:31`–33. |
| Платежи и контроль | `lib/screens/activity_monitor_screen.dart:602` список по каждой _ActivityCategory. `lib/screens/receipt_reconcile_screen.dart:695` пакет и история. `lib/screens/month_readiness_screen.dart:216`, 301 и 346–352 issues, balances, volumes. `lib/screens/off_balance_screen.dart:827` счета, документы и дома. |
| ГИС и счётчики | `lib/screens/gis_screen.dart:1311`, 3315 и 3590–3769 шесть разделов _GisSectionTab. `lib/screens/meters/meters_screen.dart:82`, 428–470 ИПУ, ОДПУ, поверка и ГИС. `lib/widgets/meters/meter_gis_exchange_sheet.dart:521` экспорт, импорт и история. |
| Импорт и сопоставление | `lib/models/import_policy_models.dart:1144`–1167 ImportScenario и stepIndex, `lib/screens/import_center/import_center_screen.dart:2392` и 2427 выбор сценария. `lib/screens/address_compare_screen.dart:3775` подготовка, статус сессии, проверка и выгрузка. |
| Отчёты | `lib/screens/reports_screen.dart:683` каталог, 965–972 отдельные переходы и 1156–1168 построители benefit_stats, monthly, debt_aging, house_summary, turnover, debtors, receipts. |
| WhatsApp | `lib/screens/whatsapp_broadcast_screen.dart:2582`, 2750–2766 получатели, диалоги, ежемесячный отчёт, кампании. На 7196–7202 счета и кампании отчёта, на 11416 и 11856 получатели и события карточки. |
| Pulse AI | `lib/widgets/pulse_search/workspace.dart:102`–124 основной поиск и settingsOnly, 186–189 переход к _Panel, 202–209 меню. SearchPanel в `lib/models/pulse_search.dart:182`. Очередь проверки в `lib/screens/pulse_review_queue_screen.dart:61`, 432 и 537–552 open, pending, accepted, completed. |


## Перечисления разделов и режимов

| Объявление | Перечисление | Значения |
| --- | --- | --- |
| `lib/finance/activity/preview.dart:3` | `_View` | `summary, months, categories, houses, directions` |
| `lib/finance/advances/assist.dart:13` | `_Mode` | `memo, letter, similar, variance, overdue, search` |
| `lib/finance/advances/hub.dart:93` | `_Section` | `purchases, expense, forms, cash, bank, access, activity, records, legacy, reports, annual, export, staff, tasks, assist, history, transition` |
| `lib/finance/advances/tasks.dart:27` | `_View` | `pending, late, news` |
| `lib/finance/building_year/guidance.dart:5` | `_Chapter` | `home, maintenance, repairs, management, claims, payments` |
| `lib/finance/destinations.dart:7` | `MoneyPage` | `overview, journal, purchases, payroll, tasks, tools, shifts, bank, reports, accounts, periods, readiness, purchaseSettings, settings` |
| `lib/finance/payroll/contract.dart:382` | `_Change` | `terms, exceptions, opening, end, adjustments` |
| `lib/finance/payroll/directory.dart:30` | `_Filter` | `all, due, late, act, review, closed, ended, empty` |
| `lib/finance/receipts/receipt_ui.dart:6` | `ReceiptTone` | `cash, bank, review, info` |
| `lib/finance/receipts/shifts.dart:696` | `_Action` | `close, receive, review` |
| `lib/finance/receipts/shifts.dart:711` | `_ShiftDraft` | `read, save, delete` |
| `lib/finance/reports/presentation.dart:270` | `_Destination` | `day, house, source, category, reconciliation, purchases, payroll, annual` |
| `lib/finance/reports/rso_editor.dart:3` | `_RsoMode` | `create, edit, link, unlink, assign, resolve` |
| `lib/finance/reports/screens.dart:106` | `_View` | `chart, entries, balances` |
| `lib/finance/tasks/obligations.dart:105` | `_Filter` | `open, overdue, incoming, closed` |
| `lib/finance/tasks/summary.dart:5` | `_Filter` | `all, overdue, today, tomorrow` |
| `lib/help/accountant_guide.dart:7` | `AccountantTopic` | `start, tariffs, account, house, billing, receipts, gis, errors` |
| `lib/help/accountant_guide.dart:31` | `GuideDestination` | `rules, readings, billing, receipts, gis` |
| `lib/management_registry/gis_manual_dialog.dart:66` | `_Action` | `company, missing, reset` |
| `lib/management_registry/gis_placement_dialog.dart:43` | `_Choice` | `placed, absent, reset` |
| `lib/management_registry/house_duplicates_screen.dart:25` | `_Status` | `review, candidate, linked, blocked, merged, dismissed` |
| `lib/management_registry/management_registry_screen.dart:55` | `_Section` | `houses, organizations, imports, issues` |
| `lib/management_registry/map_link_dialog.dart:179` | `_Stage` | `search, create, link, unlink` |
| `lib/management_registry/registry_company_card.dart:3` | `_CompanyTab` | `houses, licenses, profile, history` |
| `lib/management_registry/registry_workspace.dart:3` | `_RegistryTask` | `houses, companies, map, imports, issues, gis` |
| `lib/models/import_policy_models.dart:1144` | `ImportScenario` | `mkdTemplate, accountsTable, gisAccountsTemplate, gisPortalBundle, gisExtraTemplates, billingXls, legacyMigration` |
| `lib/models/pulse_query_result.dart:4` | `PulseQueryView` | `auto, number, table, bar, line, pie, list` |
| `lib/models/pulse_query_result.dart:19` | `QueryMode` | `off, local, external, chromium` |
| `lib/models/pulse_search.dart:182` | `SearchPanel` | `history, saved, dashboard, schedules, alerts, notifications, settings` |
| `lib/screens/accounts_bulk_screen.dart:27` | `_Source` | `range, list, file` |
| `lib/screens/accounts_mass_screen.dart:31` | `_Mode` | `byHouses, fromFile, clear` |
| `lib/screens/accounts_mass_screen.dart:2197` | `_Preset` | `withoutAccounts, all, none` |
| `lib/screens/activity_monitor_screen.dart:29` | `_ActivityCategory` | `chronic, irregular, stable, promised, legalInWork, courtDecision` |
| `lib/screens/billing_screen.dart:35` | `_CloseAction` | `review, confirm` |
| `lib/screens/cashier_detail/cashier_operation_panel.dart:31` | `CashierPanelMode` | `pay, recalc, charge, correct, undoRedo` |
| `lib/screens/cashier_detail/cashier_operation_panel.dart:33` | `CashierPaySubMode` | `smart, byService, manual` |
| `lib/screens/gis_contact_transfer_screen.dart:24` | `_Mode` | `download, upload` |
| `lib/screens/gis_screen.dart:151` | `_GisSectionTab` | `housesAndAccounts, billingPd, paymentsAndKvit, appeals, houseWorks, meters` |
| `lib/screens/incident_ai_settings_screen.dart:20` | `_KeyAction` | `keep, replace, remove` |
| `lib/screens/legal_info_screen.dart:12` | `LegalInfoMode` | `privacy, support, terms` |
| `lib/screens/month_readiness_screen.dart:40` | `_Section` | `issues, balances, volumes` |
| `lib/screens/organizations_screen.dart:17` | `_OrganizationFilter` | `all, active, inactive` |
| `lib/screens/qr_payments/sber_connection_screen.dart:141` | `_Edit` | `credentials, certificate` |
| `lib/screens/reports/payments_register_screen.dart:63` | `_TimeFilterMode` | `month, range` |
| `lib/screens/reports/payments_register_screen.dart:65` | `_DateBasis` | `paymentDate, billingPeriod` |
| `lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:66` | `_EfficiencyViewMode` | `boiler, rating` |
| `lib/widgets/boiler_house/digital_twin/twin_shell_sections.dart:19` | `TwinSection` | `overview, equipment, params, journal, efficiency, maintenance, appeals` |
| `lib/widgets/import_preview_manager.dart:14` | `PreviewViewMode` | `byHouse, flat` |
| `lib/widgets/meters/meter_help_sheet.dart:12` | `MeterHelpSection` | `overview, setup, meters, readings, gis, checklist, faq` |

## Контейнеры и переключатели · 122

В последней колонке приведены значения сегментов, построители дочерних страниц или начало выражения. Длинные списки сокращены знаком …

### finance

| Место | Контекст | Механизм | Варианты / построение |
| --- | --- | --- | --- |
| `lib/finance/finance_calendar.dart:112` | `_CalendarState.build` | `SegmentedButton` | `const [ ButtonSegment(value: 7, label: Text('7 дней')), ButtonSegment(value: 30, label: Text('30 дней')), ]` |
| `lib/finance/finance_home.dart:332` | `_TabsState.build` | `NavigationRail` | `NavigationRail( selectedIndex: current, onDestinationSelected: change, indicatorColor: activeColor.withAlpha(28), labelType: NavigationRailLabelType.all, scrollable: true, destinations: [ for (final p in p…` |
| `lib/finance/finance_home.dart:364` | `_TabsState.build` | `NavigationBar` | `NavigationBar( indicatorColor: activeColor.withAlpha(28), labelTextStyle: WidgetStateProperty.resolveWith( (states) => Theme.of(context).textTheme.labelSmall?.copyWith( fontSize: slot < 82 ? 10.5 : 11.5, c…` |

### finance/annual

| Место | Контекст | Механизм | Варианты / построение |
| --- | --- | --- | --- |
| `lib/finance/annual/screens.dart:612` | `_ArchiveState._show` | `TabController` | `TabController(length: count, vsync: this, initialIndex: index)` |
| `lib/finance/annual/screens.dart:1027` | `_ArchiveState.build` | `TabBar` | `[ _tab(CupertinoIcons.folder, 'Комплект'), for (final section in report.sections) _tab(_formIcon(section['key']), _formName(section)), _tab(CupertinoIcons.text_alignleft, 'Пояснения'), _tab(CupertinoIcons.checkmark_shield, 'Проверка'), _tab(CupertinoIcons.clock, 'История'), ]` |

### finance/bank

| Место | Контекст | Механизм | Варианты / построение |
| --- | --- | --- | --- |
| `lib/finance/bank/screens.dart:148` | `_BankHomeState.initState` | `TabController` | `TabController(length: 4, vsync: this)` |
| `lib/finance/bank/screens.dart:327` | `_BankHomeState.build` | `TabBarView` | `[ _operations(data, account), _list( versions, 'Здесь появятся версии реестра и изменения строк после импорта оплат 2BD9.', (v) => _version(v, accounts), ), _issues(issues, data), _DayCheck( key: ValueKey(( account?['id'], day ?? data['today'], )), day: day ?? data['today'], onDay: (s) => setState(() => day = s), session: session, account: account, today: data['today'], onSaved: _reload, openCandidate: (id) => _detail(data, id), ), ]` |

### management_registry

| Место | Контекст | Механизм | Варианты / построение |
| --- | --- | --- | --- |
| `lib/management_registry/gis_report_screen.dart:1006` | `_ReportState._scopeControls` | `IosSegmentedControl` | `const {false: 'По реестру УК', true: 'Дома на карте'}` |

### screens

| Место | Контекст | Механизм | Варианты / построение |
| --- | --- | --- | --- |
| `lib/screens/account_dossier_360_screen.dart:419` | `_AccountDossier360ScreenState.build` | `IosSegmentedControl` | `{ 0: 'Обзор и оплаты', 1: 'Жалобы ГИС (${data.appealsSummary.totalCount})', 2: 'Действия (${data.orgActions.timeline.length})', }` |
| `lib/screens/account_gis_screen.dart:1097` | `_AccountGisScreenState._tristate` | `IosSegmentedControl` | `const {'null': '—', 'yes': 'Да', 'no': 'Нет'}` |
| `lib/screens/accounts_bulk_screen.dart:412` | `_AccountsBulkScreenState.build` | `IosSegmentedControl` | `const { _Source.range: 'Диапазон', _Source.list: 'Списком', _Source.file: 'Из файла', }` |
| `lib/screens/accounts_mass_screen.dart:899` | `_AccountsMassScreenState._buildModeSwitch` | `IosSegmentedControl` | `{ _Mode.byHouses: 'По домам', _Mode.fromFile: 'Из файла', if (canDelete) _Mode.clear: 'Очистка', }` |
| `lib/screens/activity_monitor_screen.dart:77` | `_ActivityMonitorScreenState.initState` | `TabController` | `TabController( length: _ActivityCategory.values.length, vsync: this, )` |
| `lib/screens/activity_monitor_screen.dart:602` | `_ActivityMonitorScreenState.build` | `TabBarView` | `[ for (final category in _ActivityCategory.values) _buildList( _getList(category.id), category.color(context), isWide, pad, ), ]` |
| `lib/screens/address_compare_screen.dart:3730` | `_AddressCompareScreenState.build` | `SegmentedButton` | `'Проверка', index, label, children, child, maxLines, style, height, fontWeight, selected` |
| `lib/screens/address_compare_screen.dart:4020` | `_AddressCompareScreenState._buildStep1Setup` | `SegmentedButton` | `'houses', size, label, 'apartments', size, label` |
| `lib/screens/address_compare_screen.dart:5223` | `_AddressCompareScreenState._buildStep2Review` | `SegmentedButton` | `label, 'Таблица', 'Карточки', 'По улицам', value, size, label` |
| `lib/screens/announcement_editor_screen.dart:1321` | `_AnnouncementEditorScreenState._buildFormBody` | `IosSegmentedControl` | `audienceSegments` |
| `lib/screens/announcement_editor_screen.dart:1382` | `_AnnouncementEditorScreenState._buildFormBody` | `IosSegmentedControl` | `prioritySegments` |
| `lib/screens/boiler_digital_twin_screen.dart:591` | `_BoilerDigitalTwinScreenState.build` | `TwinCompactNavBar` | `TwinCompactNavBar( active: _activeSection, activeAlertsCount: twin.activeEvents.length, activeIncidentsCount: twin.activeIncidentsCount, onSelect: _selectSection, onOpenComparison: _openComparison, )` |
| `lib/screens/boiler_digital_twin_screen.dart:681` | `_BoilerDigitalTwinScreenState.build` | `TwinNavigationRail` | `TwinNavigationRail( active: _activeSection, width: sidebarWidth, activeAlertsCount: twin.activeEvents.length, activeIncidentsCount: twin.activeIncidentsCount, onSelect: _selectSection, onOpenComparison: _o…` |
| `lib/screens/boiler_digital_twin_screen.dart:691` | `_BoilerDigitalTwinScreenState.build` | `IndexedStack` | `[ for (final sec in TwinSection.values) TickerMode( enabled: sec == _activeSection, child: _visitedSections.contains(sec) ? _buildSectionViewport( section: sec, context: context, twin: twin, latest: latest…` |
| `lib/screens/boiler_digital_twin_screen.dart:1261` | `_BoilerDigitalTwinScreenState._showScenarioSheet` | `IosSegmentedControl` | `const {1: '24 ч', 7: '7 дн'}` |
| `lib/screens/debt_notices_screen.dart:2905` | `_MassSendAnnouncementsDialogState.build` | `SegmentedButton` | `'drafts', style, 'all', style` |
| `lib/screens/debt_notices_screen.dart:2991` | `_MassSendAnnouncementsDialogState.build` | `SegmentedButton` | `'info', style, 'warning', style, 'urgent', style` |
| `lib/screens/digital_twin_pilot_kpi_screen.dart:447` | `_DigitalTwinPilotKpiScreenState._buildHeaderCard` | `_PilotKeyedSegmentedControl` | `_periods` |
| `lib/screens/gis_contact_transfer_screen.dart:327` | `_GisContactTransferScreenState.build` | `SegmentedButton` | `const [ ButtonSegment( value: _Mode.download, label: Text('Выгрузка'), icon: Icon(Icons.download_rounded), ), ButtonSegment( value: _Mode.upload, label: Text('Загрузка'), icon: Icon(Icons.upload_rounded), …` |
| `lib/screens/incident_form_screen.dart:1298` | `_IncidentFormScreenState._buildForm` | `IosSegmentedControl` | `const { AudienceType.broadcast: 'Всем', AudienceType.roleBased: 'По ролям', AudienceType.userBased: 'Выбранным', }` |
| `lib/screens/incident_list_screen.dart:426` | `_IncidentListScreenState.build` | `IosSegmentedControl` | `segments` |
| `lib/screens/incident_reports_screen.dart:1103` | `_IncidentReportsScreenState._periodCard` | `IosSegmentedControl` | `const { null: 'Все', 'active': 'Активные', 'finished': 'Завершённые', }` |
| `lib/screens/incident_reports_screen.dart:1230` | `_IncidentReportsScreenState._emergencyNetworkAnalyticsCard` | `IosSegmentedControl` | `{ 0: 'Порывы', 1: clampsCount > 0 ? 'Хомуты ($clampsCount)' : 'Хомуты', 2: '1-ТЕП', 3: 'Нагрузки', }` |
| `lib/screens/incident_reports_screen.dart:1242` | `_IncidentReportsScreenState._emergencyNetworkAnalyticsCard` | `IosSegmentedControl` | `const { 1: '1 год', 3: '3 года', 5: '5 лет', }` |
| `lib/screens/main_tabs_screen.dart:88` | `_MainTabsScreenState.build` | `IndexedStack` | `[ for (var i = 0; i < _screens.length; i++) TickerMode(enabled: i == _currentIndex, child: _screens[i]), ]` |
| `lib/screens/main_tabs_screen.dart:125` | `_MainTabsScreenState.build` | `NavigationBar` | `NavigationBar( selectedIndex: _currentIndex, onDestinationSelected: (index) => setState(() => _currentIndex = index), height: navHeight, destinations: [ const NavigationDestination( icon: Icon(Icons.map_ou…` |
| `lib/screens/map_screen.dart:6772` | `MapScreenState._buildListSlivers` | `IosSegmentedControl` | `{ false: count == null ? 'Все' : 'Все ($count)', true: 'С инцидентами ($incidentHousesCount)', }` |
| `lib/screens/off_balance_screen.dart:714` | `_OffBalanceScreenState.build` | `ReviewFilterPillBar` | `ReviewFilterPillBar( activeKey: _activeTab, tabs: tabs, onSelected: _selectTab, wrap: compact, )` |
| `lib/screens/organizations_screen.dart:510` | `_OrganizationsScreenState._buildSearchAndFilterBar` | `IosSegmentedControl` | `const { _OrganizationFilter.all: 'Все', _OrganizationFilter.active: 'Активные', _OrganizationFilter.inactive: 'Отключённые', }` |
| `lib/screens/payment_documents_screen.dart:2788` | `_PaymentDocumentsScreenState._showCourtOrderSettings` | `IosSegmentedControl` | `const { 'zip': 'ZIP (отдельные)', 'single': 'Один DOCX', }` |
| `lib/screens/permission_editor_screen.dart:1186` | `_PermissionAuditSheetState.build` | `IosSegmentedControl` | `{ true: widget.userName, false: 'Все пользователи', }` |
| `lib/screens/pulse_review_queue_screen.dart:546` | `_PulseReviewQueueScreenState.build` | `IosSegmentedControl` | `segments` |
| `lib/screens/receipt_generation_screen.dart:858` | `_ReceiptGenerationScreenState._buildConfigForm` | `IosSegmentedControl` | `const { 'by_house': 'По дому', 'by_account': 'По Л/С', }` |
| `lib/screens/receipt_generation_screen.dart:1100` | `_ReceiptGenerationScreenState._buildConfigForm` | `SegmentedButton` | `'auto', child, maxLines, softWrap, style, fontWeight, 'portrait', child, maxLines, softWrap, style, fontWeight, 'landscape', child, maxLines, softWrap, style, fontWeight` |
| `lib/screens/receipt_reconcile_screen.dart:78` | `_ReceiptReconcileScreenState.initState` | `TabController` | `TabController( length: 2, vsync: this, initialIndex: widget.initialTabIndex.clamp(0, 1), )` |
| `lib/screens/receipt_reconcile_screen.dart:666` | `_ReceiptReconcileScreenState.build` | `TabBar` | `const [ Tab( key: Key('reconcile_tab_batch'), icon: Icon(Icons.document_scanner_rounded, size: 18), child: FittedBox(fit: BoxFit.scaleDown, child: Text('Новая сверка')), ), Tab( key: Key('reconcile_tab_history'), icon: Icon(Icons.history_rounded, size: 18), text: 'История', ), ]` |
| `lib/screens/receipt_reconcile_screen.dart:695` | `_ReceiptReconcileScreenState.build` | `TabBarView` | `[ _buildBatchTab( context, canScan: canScan, canApply: canApply, canUndo: canUndo, ), _buildHistoryTab( context, canRead: canRead, canUndo: canUndo, ), ]` |
| `lib/screens/reports_screen.dart:483` | `_ReportsScreenState._buildFilters` | `IosSegmentedControl` | `const {false: 'Один месяц', true: 'Диапазон'}` |
| `lib/screens/reports_screen.dart:5229` | `_HouseDetailViewState._results` | `SegmentedButton` | `'all', style, 'paid', style, 'unpaid', style, 'chronic', style` |
| `lib/screens/tariffs_screen.dart:855` | `_TariffsScreenState._editTariff` | `SegmentedButton` | `const [ ButtonSegment<bool>( value: false, label: Text('Единая ставка'), icon: Icon(Icons.payments_rounded, size: 16), ), ButtonSegment<bool>( value: true, label: Text('По месяцам'), icon: Icon(Icons.calen…` |
| `lib/screens/whatsapp_broadcast_screen.dart:2748` | `_WhatsappBroadcastScreenState.build` | `IosSegmentedControl` | `tabs` |
| `lib/screens/whatsapp_broadcast_screen.dart:7191` | `_WhatsappBroadcastScreenState._buildMonthlyReportTab` | `IosSegmentedControl` | `{ 'accounts': 'По абонентам (${rep.total})', 'campaigns': 'Кампании месяца (${rep.campaigns.length})', }` |
| `lib/screens/whatsapp_broadcast_screen.dart:10568` | `_WhatsappComposerSheetState.build` | `IosSegmentedControl` | `{ 'two_step': '2 шага', 'opted_in_only': _allowGisOwnerMatchWithoutConsent ? 'Согласие или ГИС' : 'Только с согласием', }` |
| `lib/screens/whatsapp_broadcast_screen.dart:11849` | `_WhatsappCampaignDetailSheetState.build` | `IosSegmentedControl` | `{ 'recipients': 'Получатели${detail != null ? ' (${detail.recipientsTotal})' : ''}', 'events': 'События${detail != null ? ' (${detail.events.length})' : ''}', }` |
| `lib/screens/whatsapp_broadcast_screen.dart:13116` | `_WhatsappProxySheetState.build` | `IosSegmentedControl` | `const { 'auto': 'Авто (рек.)', 'http': 'HTTP(S)', 'socks5': 'SOCKS5', }` |

### screens/cashier_detail

| Место | Контекст | Механизм | Варианты / построение |
| --- | --- | --- | --- |
| `lib/screens/cashier_detail/cashier_operation_panel.dart:1391` | `_CashierOperationPanelState._buildPayForm` | `SegmentedButton` | `CashierPaySubMode.smart, textAlign, style, CashierPaySubMode.byService, textAlign, style, CashierPaySubMode.manual, style` |
| `lib/screens/cashier_detail/cashier_operation_panel.dart:1439` | `_CashierOperationPanelState._buildPayForm` | `IosSegmentedControl` | `const { 'cashier': 'Касса', 'bank': 'Банк', }` |
| `lib/screens/cashier_detail/cashier_operation_panel.dart:1690` | `_CashierOperationPanelState._buildRecalcForm` | `SegmentedButton` | `const [ ButtonSegment(value: true, label: Text('− Списание', style: TextStyle(fontSize: 12))), ButtonSegment(value: false, label: Text('+ Доначисление', style: TextStyle(fontSize: 12))), ]` |
| `lib/screens/cashier_detail/cashier_operation_panel.dart:1846` | `_CashierOperationPanelState._buildUndoRedoForm` | `SegmentedButton` | `const [ ButtonSegment(value: 'undo', label: Text('Предпросмотр Undo', style: TextStyle(fontSize: 11.5))), ButtonSegment(value: 'redo', label: Text('Предпросмотр Redo', style: TextStyle(fontSize: 11.5))), ]` |
| `lib/screens/cashier_detail/cashier_receipt_dialog.dart:536` | `_CashierReceiptDialogState.build` | `SegmentedButton` | `'document', style, 'operation', style` |
| `lib/screens/cashier_detail/cashier_receipt_dialog.dart:737` | `_CashierReceiptDialogState._buildMobileDialog` | `SegmentedButton` | `'document', maxLines, overflow, style, 'operation', maxLines, overflow, style` |
| `lib/screens/cashier_detail/cashier_receipt_dialog.dart:781` | `_CashierReceiptDialogState._buildMobileDialog` | `SegmentedButton` | `0, size, label, style, 1, size, label, style` |
| `lib/screens/cashier_detail/cashier_unified_history.dart:439` | `_CashierUnifiedHistoryState._buildHistoryCard` | `CupertinoSlidingSegmentedControl` | `CupertinoSlidingSegmentedControl<String>( key: const Key('history_tabs'), groupValue: _activeTab, thumbColor: Color.lerp(cs.primary, cs.onSurface, 0.12)!, proportionalWidth: true, children: { 'ledger': seg…` |

### screens/import_center

| Место | Контекст | Механизм | Варианты / построение |
| --- | --- | --- | --- |
| `lib/screens/import_center/import_center_screen.dart:2424` | `_ImportCenterScreenState._step2ModeSwitch` | `SegmentedButton` | `ImportScenario.accountsTable, icon, size, ImportScenario.gisAccountsTemplate, icon, size` |
| `lib/screens/import_center/import_center_screen.dart:2443` | `_ImportCenterScreenState._step3ModeSwitch` | `SegmentedButton` | `ImportScenario.gisPortalBundle, icon, size, ImportScenario.gisExtraTemplates, icon, size` |

### screens/meters

| Место | Контекст | Механизм | Варианты / построение |
| --- | --- | --- | --- |
| `lib/screens/meters/meter_bulk_readings_screen.dart:1085` | `_MeterBulkReadingsScreenState._buildToolbar` | `SegmentedButton` | `const [ ButtonSegment(value: 'ipu', label: Text('ИПУ')), ButtonSegment(value: 'odpu', label: Text('ОДПУ')), ButtonSegment(value: 'all', label: Text('Все')), ]` |
| `lib/screens/meters/meters_screen.dart:82` | `_MetersScreenState.initState` | `TabController` | `TabController( length: 4, vsync: this, initialIndex: widget.initialTab.clamp(0, 3), )` |
| `lib/screens/meters/meters_screen.dart:428` | `_MetersScreenState.build` | `TabBar` | `[ Tab( key: const Key('meters_tab_ipu'), text: compactBar ? 'ИПУ' : 'ИПУ (${_stats.ipuActive})', ), Tab( key: const Key('meters_tab_odpu'), text: compactBar ? 'ОДПУ' : 'ОДПУ (${_stats.odpuActive})', ), Tab( key: const Key('meters_tab_verification'), text: compactBar ? 'Поверка' : 'Поверка (${_stats.verificationDue})', ), Tab( key: const Key('meters_tab_gis'), text: compactBar ? 'ГИС' : 'ГИС: действия (${_stats.gisNeedsAction})', ), ]` |

### screens/reports

| Место | Контекст | Механизм | Варианты / построение |
| --- | --- | --- | --- |
| `lib/screens/reports/custom_report_screen.dart:707` | `_CustomReportScreenState._buildConfigurator` | `SegmentedButton` | `false, textAlign, style, true, textAlign, style` |
| `lib/screens/reports/custom_report_screen.dart:725` | `_CustomReportScreenState._buildConfigurator` | `SegmentedButton` | `'all', style, 'cashier', style, 'xls', style` |
| `lib/screens/reports/payments_register_screen.dart:1244` | `_PaymentsRegisterScreenState._buildFilterDock` | `IosSegmentedControl` | `const { _TimeFilterMode.month: 'Месяц', _TimeFilterMode.range: 'Период (от — до)', }` |
| `lib/screens/reports/payments_register_screen.dart:1390` | `_PaymentsRegisterScreenState._buildFilterDock` | `IosSegmentedControl` | `const { _DateBasis.paymentDate: 'Дата оплаты', _DateBasis.billingPeriod: 'Расч. месяц', }` |
| `lib/screens/reports/payments_register_screen.dart:1405` | `_PaymentsRegisterScreenState._buildFilterDock` | `IosSegmentedControl` | `const { 'all': 'Все способы', 'cashier': 'Касса', 'bank': 'Банк', }` |
| `lib/screens/reports/report_scope.dart:331` | `_ObjectSheetState.build` | `IosSegmentedControl` | `const { false: 'Котельные и дома', true: 'Список домов', }` |
| `lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:446` | `_AgingBucketPaymentsSheetState.build` | `SegmentedButton` | `0, size, label, maxLines, softWrap, overflow, 1, size, label, maxLines, softWrap, overflow` |
| `lib/screens/reports/report_sections/cashier_sections.dart:28` | `_sourceSwitcherRow` | `SegmentedButton` | `'all', style, 'cashier', style, 'xls', style` |
| `lib/screens/reports/sales_registry_screen.dart:563` | `_SalesRegistryScreenState._controls` | `IosSegmentedControl` | `const { SalesEntity.houses: 'Дома', SalesEntity.premises: 'Помещения', }` |
| `lib/screens/reports/sales_registry_screen.dart:576` | `_SalesRegistryScreenState._controls` | `IosSegmentedControl` | `const { SalesScope.all: 'Все записи', SalesScope.missing: 'Нет в ГИС ЖКХ', }` |

### widgets

| Место | Контекст | Механизм | Варианты / построение |
| --- | --- | --- | --- |
| `lib/widgets/address_matcher_setup_widgets.dart:147` | `_SourceSelectorCardState.build.buildAdaptiveSegments` | `SegmentedButton` | `[ for (final opt in options) ButtonSegment( value: opt.value, label: Text( opt.label, softWrap: true, style: const TextStyle( fontFeatures: [FontFeature.tabularFigures()], ), ), icon: Icon(opt.icon, size: …` |
| `lib/widgets/address_matcher_setup_widgets.dart:1417` | `_AlgorithmSettingsSheetState.build` | `SegmentedButton` | `0, size, label, softWrap, textAlign, 1, size, label, softWrap, textAlign` |
| `lib/widgets/fullscreen_image_viewer.dart:100` | `_FullscreenImageViewerState.build` | `PageView.builder` | `PageView.builder( controller: _pageController, itemCount: _photos.length, onPageChanged: (index) { setState(() { _currentIndex = index; }); }, itemBuilder: (context, index) { final imageUrl = _photos[index…` |
| `lib/widgets/gis_appeals_actions.dart:156` | `pickGisAppealsExportRange` | `IosSegmentedControl` | `const { 0: 'Этот мес.', 1: 'Прошлый', 2: '3 мес.', 3: 'Свой', }` |
| `lib/widgets/gis_payment_docs_actions.dart:168` | `pickGisPaymentDocsExportOptions` | `IosSegmentedControl` | `const { false: 'За всё время', true: 'За месяц', }` |
| `lib/widgets/house_form_dialog.dart:1794` | `_HouseFormDialogState._buildDialog` | `IosSegmentedControl` | `{ 0: 'Основное', 1: hasGisIssues ? 'ГИС · ошибка' : 'ГИС ($_gisFilledCount/$_gisTotalCount)', 2: _documents.isNotEmpty ? 'Файлы (${_documents.length})' : (isVeryNarrow ? 'Файлы' : 'Файлы и работы'), }` |
| `lib/widgets/house_form_dialog.dart:1821` | `_HouseFormDialogState._buildDialog` | `IndexedStack` | `[ // ═══ ВКЛАДКА 0: ОСНОВНОЕ ═══ SingleChildScrollView( keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, padding: tabPadding, child: Column( crossAxisAlignment: CrossAxisAlignment.start, …` |
| `lib/widgets/house_form_dialog.dart:3256` | `_HouseFormDialogState._buildTristateRow` | `IosSegmentedControl` | `const {'null': '—', 'yes': 'Да', 'no': 'Нет'}` |
| `lib/widgets/house_incident_form_dialog.dart:276` | `_HouseIncidentFormDialogState._buildDialog` | `IosSegmentedControl` | `const { IncidentStatus.open: 'Открыт', IncidentStatus.inProgress: 'В работе', IncidentStatus.resolved: 'Решен', IncidentStatus.closed: 'Закрыт', }` |
| `lib/widgets/house_incident_form_dialog.dart:664` | `_HouseIncidentFormDialogState._buildDialog` | `IosSegmentedControl` | `const { AudienceType.broadcast: 'Всем', AudienceType.roleBased: 'По ролям', AudienceType.userBased: 'Людям', }` |
| `lib/widgets/import_preview_manager.dart:649` | `_ImportPreviewManagerState.build` | `ReviewFilterPillBar` | `ReviewFilterPillBar( tabs: tabs, activeKey: _activeFilter, onSelected: (key) => setState(() { _activeFilter = key; _selectedItemKey = null; }), )` |
| `lib/widgets/import_preview_manager.dart:699` | `_ImportPreviewManagerState.build` | `SegmentedButton` | `PreviewViewMode.byHouse, size, label, style, PreviewViewMode.flat, size, label, style` |
| `lib/widgets/import_preview_manager.dart:2306` | `_MissingHouseControls.build` | `SegmentedButton` | `'skip', size, label, style, 'create', size, label, style` |
| `lib/widgets/incident_filter_sheet.dart:90` | `IncidentFilterSheet.build` | `IosSegmentedControl` | `const { IncidentPeriod.allTime: 'Всё время', IncidentPeriod.today: 'Сегодня', IncidentPeriod.thisWeek: 'Неделя', }` |
| `lib/widgets/incident_print_sheet.dart:266` | `_IncidentPrintSheetState._options` | `IosSegmentedControl` | `{ false: 'Все · ${widget.incidents.length}', true: 'По фильтру · ${filtered.length}', }` |
| `lib/widgets/incident_print_sheet.dart:284` | `_IncidentPrintSheetState._options` | `IosSegmentedControl` | `const {true: 'Таблица', false: 'Карточки'}` |
| `lib/widgets/incident_type_picker.dart:84` | `_IncidentTypePickerState.initState` | `TabController` | `TabController( length: 2, initialIndex: isManagement ? 1 : 0, vsync: this, )` |
| `lib/widgets/incident_type_picker.dart:130` | `_IncidentTypePickerState.build` | `TabBarView` | `[ _groupList(IncidentTypeCatalog.resourceGroups), _groupList(IncidentTypeCatalog.managementGroups), ]` |
| `lib/widgets/incident_type_picker.dart:323` | `_IncidentTypePickerState._buildTabSelector` | `IosSegmentedControl` | `const { 0: 'Ресурсоснабжение', 1: 'Управляющая компания', }` |
| `lib/widgets/incident_type_picker.dart:337` | `_IncidentTypePickerState._buildTabSelector` | `TabBar` | `const [ Tab( child: Text( 'Ресурсоснабжение', textAlign: TextAlign.center, maxLines: 2, softWrap: true, ), ), Tab( child: Text( 'Управляющая компания', textAlign: TextAlign.center, maxLines: 2, softWrap: true, ), ), ]` |
| `lib/widgets/pulse_assistant_composer.dart:401` | `_PulseAssistantComposerState.build` | `SegmentedButton` | `const [ ButtonSegment(value: false, label: Text('Автоподбор')), ButtonSegment(value: true, label: Text('Поиск по базе')), ]` |

### widgets/boiler_house

| Место | Контекст | Механизм | Варианты / построение |
| --- | --- | --- | --- |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:126` | `_TelemetrySettingsSheetState.initState` | `TabController` | `TabController(length: 6, vsync: this, initialIndex: widget.initialTab.clamp(0, 5))` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:628` | `_TelemetrySettingsSheetState.build` | `TabBar` | `const [ Tab(text: 'Замер смены'), Tab(text: 'Уставки и график'), Tab(text: 'Контроллеры (API)'), Tab(text: 'Схема 2.5D/3D'), Tab(text: 'Дооснащение (4 этапа)'), Tab(text: 'Качество данных'), ]` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:665` | `_TelemetrySettingsSheetState.build` | `TabBarView` | `[ _buildManualTab(accent), _buildThresholdsTab(accent), _buildDevicesTab(accent, onSurface), _buildVisualTab(accent, onSurface), _buildCommissioningTab(accent, onSurface), _buildDataQualityTab(accent, onSurface), ]` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:1042` | `_TelemetrySettingsSheetState._buildThresholdsTab` | `IosSegmentedControl` | `const { '95_70': '95 / 70', '105_70': '105 / 70', '115_70': '115 / 70', }` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:1060` | `_TelemetrySettingsSheetState._buildThresholdsTab` | `IosSegmentedControl` | `const { 'kgf': 'кгс/см²', 'bar': 'бар', 'mpa': 'МПа', }` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:1863` | `_TelemetrySettingsSheetState._buildVisualTab` | `IosSegmentedControl` | `const { 'auto_25d': 'Авто 3D-разрез', 'custom_image': 'Свой 3D-рендер (URL)', }` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:2989` | `_TelemetrySettingsSheetState._buildDataQualityTab` | `IosSegmentedControl` | `{ 'owen': 'ПЛК210', if (peJson.isNotEmpty) 'pe': 'ПЭ210', 'lers': 'ЛЭРС', 'curl': 'curl', 'python': 'Python', }` |
| `lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:542` | `_TwinEfficiencyTabState._buildHeaderBar` | `_IosKeyedSegmentedControl` | `_periods` |
| `lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:599` | `_TwinEfficiencyTabState._buildHeaderBar` | `_IosKeyedSegmentedControl` | `const { _EfficiencyViewMode.boiler: 'Котельная', _EfficiencyViewMode.rating: 'Рейтинг сети', }` |
| `lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:1492` | `_DailyEfficiencyChartState.build` | `_IosKeyedSegmentedControl` | `{ for (final m in _EfficiencyChartMetric.values) m: m.shortLabel, }` |
| `lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart:472` | `_TwinEventsJournalTabState.build` | `IosSegmentedControl` | `const { false: 'Эта котельная', true: 'Все котельные', }` |
| `lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart:680` | `_TwinEventsJournalTabState.build` | `IosSegmentedControl` | `const { 'all': 'Все', '24h': '24 ч', '7d': '7 д', '30d': '30 д', }` |
| `lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:469` | `_TwinMaintenanceTabState.build` | `IosSegmentedControl` | `labels` |
| `lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:1074` | `_CreateMaintenanceTaskDialogState.build` | `IosSegmentedControl` | `const { 'to_hours': 'Моточасы', 'to_calendar': 'Календарь', 'verification': 'Поверка', 'seasonal_prep': 'К сезону', }` |

### widgets/equipment

| Место | Контекст | Механизм | Варианты / построение |
| --- | --- | --- | --- |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:103` | `_EquipmentUnitDetailSheetState.initState` | `TabController` | `TabController(length: 4, vsync: this)` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:717` | `_EquipmentUnitDetailSheetState.build` | `TabBar` | `[ const Tab(text: 'Паспорт'), Tab(text: 'Схема (${_detail?.documents.length ?? 0})'), Tab( text: 'Запчасти (${_detail?.components.length ?? 0})', ), Tab( text: 'История (${_detail?.changeLogs.length ?? 0})', ), ]` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:774` | `_EquipmentUnitDetailSheetState.build` | `TabBarView` | `[ _buildPassportTab( context, _detail!.unit, canWrite, canDelete, ), _buildSchematicTab( context, _detail!, canWrite, canDelete, ), _buildComponentsTab( context, _detail!, canWrite, canDelete, ), _buildHistoryTab(context, _detail!.changeLogs), ]` |

### widgets/house_detail

| Место | Контекст | Механизм | Варианты / построение |
| --- | --- | --- | --- |
| `lib/widgets/house_detail/house_incidents_card.dart:277` | `_HouseIncidentsCardState.build` | `IosSegmentedControl` | `{ _HouseIncidentFilter.active: 'Активные ($activeCount)', _HouseIncidentFilter.all: 'Все ($totalCount)', _HouseIncidentFilter.resolved: 'Завершённые ($resolvedCount)', }` |
| `lib/widgets/house_detail/house_incidents_pdf_sheet.dart:487` | `_HouseIncidentsPdfSheetState.build` | `IosSegmentedControl` | `{ HouseIncidentsPdfScope.active: 'Активные ($activeCount)', HouseIncidentsPdfScope.all: 'Все ($allCount)', HouseIncidentsPdfScope.resolved: 'Завершённые ($resolvedCount)', }` |

### widgets/meters

| Место | Контекст | Механизм | Варианты / построение |
| --- | --- | --- | --- |
| `lib/widgets/meters/meter_form_sheet.dart:1962` | `_MeterFormSheetState.build` | `SegmentedButton` | `const [ ButtonSegment(value: 1, label: Text('1 тариф')), ButtonSegment(value: 2, label: Text('2 тарифа')), ButtonSegment(value: 3, label: Text('3 тарифа')), ]` |
| `lib/widgets/meters/meter_gis_exchange_sheet.dart:171` | `_MeterGisExchangeSheetState.initState` | `TabController` | `TabController( length: 3, vsync: this, initialIndex: widget.initialTab.clamp(0, 2), )` |
| `lib/widgets/meters/meter_gis_exchange_sheet.dart:487` | `_MeterGisExchangeSheetState.build` | `TabBar` | `const [ Tab( key: Key('gis_wizard_tab_export'), text: 'Выгрузка в ГИС', ), Tab( key: Key('gis_wizard_tab_import'), text: 'Загрузка из ГИС', ), Tab( key: Key('gis_wizard_tab_history'), text: 'История и действия', ), ]` |
| `lib/widgets/meters/meter_gis_exchange_sheet.dart:521` | `_MeterGisExchangeSheetState.build` | `TabBarView` | `[ _buildExportTab(), _buildImportTab(), _buildHistoryTab(), ]` |
| `lib/widgets/meters/meter_gis_exchange_sheet.dart:629` | `_MeterGisExchangeSheetState._buildExportTab.buildModeSelector` | `SegmentedButton` | `[ for (final (value, label) in modeItems) ButtonSegment(value: value, label: Text(label)), ]` |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart:237` | `_QuickCreateMeterSheetState.build` | `SegmentedButton` | `const [ ButtonSegment(value: 1, label: Text('1 тариф')), ButtonSegment(value: 2, label: Text('2 тарифа')), ButtonSegment(value: 3, label: Text('3 тарифа')), ]` |

## Методы построения вкладок, шагов, панелей и разделов

Список по именам методов с возвращаемым типом Widget, коллекцией виджетов, Tab или Scaffold. Включает и вспомогательные части.

### finance

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/finance/finance_setup.dart:246` | `syncedBody` | `Widget` |

### finance/advances

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/finance/advances/hub.dart:548` | `_WorkspaceState._content` | `Widget` |

### finance/annual

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/finance/annual/bundle_views.dart:103` | `_BundleViews._historyPanel` | `Widget` |
| `lib/finance/annual/pages.dart:3` | `_tab` | `Tab` |
| `lib/finance/annual/pages.dart:19` | `_Pages._page` | `Widget` |

### finance/bank

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/finance/bank/widgets.dart:642` | `_EditorState._page` | `Widget` |

### finance/building_year

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/finance/building_year/screens.dart:770` | `_PageState._section` | `Widget` |

### finance/journal

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/finance/journal/forms.dart:515` | `_EditState._page` | `Widget` |

### finance/payroll

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/finance/payroll/screens.dart:155` | `_WorkspaceState._pages` | `Widget` |

### finance/purchases

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/finance/purchases/documents.dart:341` | `_PurchaseDocumentsState._content` | `Widget` |
| `lib/finance/purchases/documents.dart:1139` | `_UploadState._body` | `Widget` |
| `lib/finance/purchases/incident_block.dart:733` | `_CompletionState._content` | `Widget` |

### finance/reports

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/finance/reports/rso_editor.dart:667` | `_RsoEditorState._body` | `Widget` |
| `lib/finance/reports/rso_page.dart:225` | `_RsoState._body` | `Widget` |

### management_registry

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/management_registry/gis_manual_dialog.dart:408` | `_GisDialogState._body` | `Widget` |
| `lib/management_registry/gis_placement_dialog.dart:150` | `_PlacementDialogState._body` | `Widget` |
| `lib/management_registry/house_merge_dialog.dart:698` | `_MergeDialogState._content` | `Widget` |
| `lib/management_registry/registry_common.dart:280` | `_panel` | `Widget` |
| `lib/management_registry/registry_common.dart:330` | `_page` | `Widget` |
| `lib/management_registry/registry_company_history.dart:97` | `_managementSteps` | `Widget` |
| `lib/management_registry/registry_company_history.dart:1128` | `_CompanyUpdatesState._buildDialogBody` | `Widget` |
| `lib/management_registry/registry_imports.dart:1320` | `_ImportCardState.validationPanel` | `Widget` |
| `lib/management_registry/registry_imports.dart:1921` | `_ImportCardState.resultPanel` | `Widget` |
| `lib/management_registry/registry_imports.dart:2082` | `_ChangesState._previewDetailPanels` | `List<Widget>` |
| `lib/management_registry/registry_imports.dart:2161` | `_ChangesState._previewDetailPanels.buildSection` | `Widget` |
| `lib/management_registry/registry_imports.dart:2886` | `_historyDiffPanels` | `List<Widget>` |
| `lib/management_registry/registry_imports.dart:2964` | `_historyDiffPanels.buildSection` | `Widget` |
| `lib/management_registry/registry_imports.dart:3330` | `_OriginalRowsState._detailSection` | `Widget` |

### screens

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/screens/account_dossier_360_screen.dart:808` | `_AccountDossier360ScreenState._buildOverviewTab` | `List<Widget>` |
| `lib/screens/account_dossier_360_screen.dart:1123` | `_AccountDossier360ScreenState._buildAppealsTab` | `List<Widget>` |
| `lib/screens/account_dossier_360_screen.dart:1398` | `_AccountDossier360ScreenState._buildActionsTab` | `List<Widget>` |
| `lib/screens/accounts_list_screen.dart:1441` | `_AccountsListScreenState._buildAccountCardBody` | `Widget` |
| `lib/screens/accounts_mass_screen.dart:840` | `_AccountsMassScreenState._buildBody` | `Widget` |
| `lib/screens/accounts_mass_screen.dart:1411` | `_AccountsMassScreenState._buildFileSection` | `Widget` |
| `lib/screens/address_book_screen.dart:1025` | `_AddressBookScreenState._buildBody` | `Widget` |
| `lib/screens/address_compare_screen.dart:3571` | `_AddressCompareScreenState._registryNextStep` | `Widget` |
| `lib/screens/address_compare_screen.dart:3888` | `_AddressCompareScreenState._buildStep1Setup` | `Widget` |
| `lib/screens/address_compare_screen.dart:4713` | `_AddressCompareScreenState._buildStep2MatchModeBar` | `Widget` |
| `lib/screens/address_compare_screen.dart:4813` | `_AddressCompareScreenState._buildStep2Review` | `Widget` |
| `lib/screens/address_compare_screen.dart:5959` | `_AddressCompareScreenState._buildStep3Export` | `Widget` |
| `lib/screens/announcement_editor_screen.dart:1276` | `_AnnouncementEditorScreenState._buildFormBody` | `Widget` |
| `lib/screens/backups_screen.dart:848` | `_BackupsScreenState._buildOfflineBody` | `Widget` |
| `lib/screens/benefits_screen.dart:260` | `_BenefitsScreenState._buildBody` | `Widget` |
| `lib/screens/boiler_digital_twin_screen.dart:731` | `_BoilerDigitalTwinScreenState._buildSectionViewport` | `Widget` |
| `lib/screens/boiler_digital_twin_screen.dart:796` | `_BoilerDigitalTwinScreenState._buildScrollableSectionBody` | `Widget` |
| `lib/screens/cashier_help_screen.dart:204` | `CashierHelpScreen._section` | `Widget` |
| `lib/screens/cashier_help_screen.dart:312` | `CashierHelpScreen._step` | `Widget` |
| `lib/screens/charge_preview_screen.dart:293` | `_ChargePreviewScreenState._body` | `Widget` |
| `lib/screens/debt_notices_screen.dart:881` | `_DebtNoticesScreenState._buildGuideBanner` | `Widget` |
| `lib/screens/debt_notices_screen.dart:1021` | `_DebtNoticesScreenState._buildBody` | `Widget` |
| `lib/screens/debt_recovery_guide_screen.dart:639` | `_DebtRecoveryGuideScreenState._section` | `Widget` |
| `lib/screens/debt_recovery_guide_screen.dart:694` | `_DebtRecoveryGuideScreenState._step` | `Widget` |
| `lib/screens/gis_params_screen.dart:696` | `_GisParamsScreenState._buildSection` | `Widget` |
| `lib/screens/gis_screen.dart:3305` | `_GisScreenState._buildSectionTabBar` | `Widget` |
| `lib/screens/gis_screen.dart:3359` | `_GisScreenState._sectionTabs` | `Widget` |
| `lib/screens/gis_screen.dart:3425` | `_GisScreenState._buildStepGuideCard` | `Widget` |
| `lib/screens/gis_screen.dart:3584` | `_GisScreenState._buildActiveSectionContent` | `List<Widget>` |
| `lib/screens/house_structure_screen.dart:327` | `_HouseStructureScreenState._entrancesSection` | `Widget` |
| `lib/screens/house_structure_screen.dart:449` | `_HouseStructureScreenState._liftsSection` | `Widget` |
| `lib/screens/incident_ai_settings_screen.dart:437` | `_SettingsState._appealBriefSection` | `Widget` |
| `lib/screens/incident_ai_settings_screen.dart:474` | `_SettingsState._section` | `Widget` |
| `lib/screens/incident_ai_settings_screen.dart:490` | `_SettingsState._keySection` | `Widget` |
| `lib/screens/incident_form_screen.dart:1775` | `_IncidentFormScreenState._buildSection` | `Widget` |
| `lib/screens/incident_form_screen.dart:1786` | `_IncidentFormScreenState._buildBoilerSection` | `Widget` |
| `lib/screens/incident_reports_screen.dart:1408` | `_IncidentReportsScreenState._summary1TepTabBody` | `Widget` |
| `lib/screens/incident_reports_screen.dart:1654` | `_IncidentReportsScreenState._networkLoadsTabBody` | `Widget` |
| `lib/screens/management_company_detail_screen.dart:373` | `_ManagementCompanyDetailScreenState._buildSectionHeader` | `Widget` |
| `lib/screens/management_company_form_screen.dart:376` | `_ManagementCompanyFormScreenState._buildSectionHeader` | `Widget` |
| `lib/screens/month_readiness_screen.dart:215` | `_MonthReadinessState._body` | `Widget` |
| `lib/screens/off_balance_screen.dart:905` | `_OffBalanceScreenState._buildHousesTab` | `Widget` |
| `lib/screens/off_balance_screen.dart:1088` | `_OffBalanceScreenState._buildAccountsTab` | `Widget` |
| `lib/screens/off_balance_screen.dart:1177` | `_OffBalanceScreenState._buildDocumentsTab` | `Widget` |
| `lib/screens/org_requisites_screen.dart:286` | `_OrgRequisitesScreenState._buildBody` | `Widget` |
| `lib/screens/organization_form_screen.dart:790` | `_OrganizationFormScreenState._buildMainInfoSection` | `Widget` |
| `lib/screens/organization_form_screen.dart:906` | `_OrganizationFormScreenState._buildFunctionSection` | `Widget` |
| `lib/screens/organization_form_screen.dart:931` | `_OrganizationFormScreenState._buildStatusSection` | `Widget` |
| `lib/screens/organization_form_screen.dart:1033` | `_OrganizationFormScreenState._buildFirstAdminSection` | `Widget` |
| `lib/screens/pulse_review_queue_screen.dart:664` | `_PulseReviewQueueScreenState._buildBody` | `Widget` |
| `lib/screens/receipt_diagnostics_screen.dart:519` | `_ReceiptDiagnosticsScreenState._buildReportBody` | `Widget` |
| `lib/screens/receipt_diagnostics_screen.dart:1258` | `_OrgPeriodShiftDialogState.build.buildStepRow` | `Widget` |
| `lib/screens/receipt_generation_screen.dart:1373` | `_ReceiptGenerationScreenState._buildRightPreviewPanel` | `Widget` |
| `lib/screens/receipt_reconcile_screen.dart:716` | `_ReceiptReconcileScreenState._buildBatchTab` | `Widget` |
| `lib/screens/receipt_reconcile_screen.dart:1120` | `_ReceiptReconcileScreenState._buildHistoryTab` | `Widget` |
| `lib/screens/registry_access_screen.dart:619` | `_RegistryAccessState._section` | `Widget` |
| `lib/screens/resident_dossier_screen.dart:1079` | `_ResidentDossierScreenState._buildDocumentsSection` | `Widget` |
| `lib/screens/resident_dossier_screen.dart:1305` | `_ResidentDossierScreenState._buildFormSections` | `Widget` |
| `lib/screens/sync_queue_screen.dart:118` | `_syncSectionHeader` | `Widget` |
| `lib/screens/tariffs_screen.dart:324` | `_TariffsScreenState._buildBody` | `Widget` |
| `lib/screens/whatsapp_broadcast_screen.dart:3128` | `_WhatsappBroadcastScreenState._buildRecipientsTab` | `Widget` |
| `lib/screens/whatsapp_broadcast_screen.dart:4736` | `_WhatsappBroadcastScreenState._buildCampaignsTab` | `Widget` |
| `lib/screens/whatsapp_broadcast_screen.dart:6052` | `_WhatsappBroadcastScreenState._buildDialogsTab` | `Widget` |
| `lib/screens/whatsapp_broadcast_screen.dart:6745` | `_WhatsappBroadcastScreenState._buildMonthlyReportTab` | `Widget` |
| `lib/screens/whatsapp_broadcast_screen.dart:12578` | `_WhatsappProxySheetState._buildGuideBullet` | `Widget` |
| `lib/screens/work_location_settings.dart:780` | `_WorkLocationPolicyScreenState.build.buildSectionCard` | `Widget` |

### screens/cashier_detail

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:1450` | `_CashierDetailScreenState._buildLoadedBody` | `Widget` |
| `lib/screens/cashier_detail/cashier_receipt_dialog.dart:3519` | `_CashierReceiptDialogState._miniPeriodAndDebtSection` | `Widget` |
| `lib/screens/cashier_detail/cashier_unified_history.dart:129` | `_CashierUnifiedHistoryState._wrapTabScrollBody` | `Widget` |
| `lib/screens/cashier_detail/cashier_unified_history.dart:299` | `_CashierUnifiedHistoryState._buildHistoryCard.buildTabContent` | `Widget` |
| `lib/screens/cashier_detail/cashier_unified_history.dart:581` | `_CashierUnifiedHistoryState._buildLedgerTab` | `Widget` |
| `lib/screens/cashier_detail/cashier_unified_history.dart:984` | `_CashierUnifiedHistoryState._buildMonthsTab` | `Widget` |
| `lib/screens/cashier_detail/cashier_unified_history.dart:1051` | `_CashierUnifiedHistoryState._buildJournalTab` | `Widget` |

### screens/meters

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/screens/meters/meters_screen.dart:679` | `_MetersScreenState._buildTabGuideHint` | `Widget` |

### screens/reports

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:525` | `_AgingBucketPaymentsSheetState._buildResidentsTab` | `Widget` |
| `lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:982` | `_AgingBucketPaymentsSheetState._buildPaymentsTab` | `Widget` |

### services

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/services/receipt_pdf_generator.dart:3234` | `ReceiptPdfGenerator._qrSection` | `pw.Widget` |

### widgets

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/widgets/address_matcher_setup_widgets.dart:1488` | `_AlgorithmSettingsSheetState._buildIntegrationsSection` | `Widget` |
| `lib/widgets/address_matcher_setup_widgets.dart:2684` | `_AlgorithmSettingsSheetState._buildRulesAndDictSection` | `Widget` |
| `lib/widgets/ai_report_sheet.dart:1158` | `_AiReportSheetState._reportBody` | `List<Widget>` |
| `lib/widgets/ai_report_sheet.dart:1219` | `_AiReportSheetState._content` | `List<Widget>` |
| `lib/widgets/boiler_house_form_dialog.dart:938` | `_BoilerHouseFormDialogState._buildPhotosSection` | `Widget` |
| `lib/widgets/house_form_dialog.dart:2728` | `_HouseFormDialogState._buildGisDetailsSection` | `Widget` |
| `lib/widgets/house_form_dialog.dart:3321` | `_HouseFormDialogState._buildSection` | `Widget` |
| `lib/widgets/house_incident_form_dialog.dart:1587` | `_HouseIncidentFormDialogState._buildPhotosSection` | `Widget` |
| `lib/widgets/house_incident_form_dialog.dart:1812` | `_HouseIncidentFormDialogState._buildBoilerSection` | `Widget` |
| `lib/widgets/house_work_reports_screen.dart:795` | `_HouseWorkReportsScreenState._body` | `Widget` |
| `lib/widgets/incident_card.dart:677` | `_IncidentCardState._buildSections` | `List<Widget>` |
| `lib/widgets/incident_card.dart:1094` | `_IncidentCardState._buildDescriptionSection` | `Widget` |
| `lib/widgets/incident_card.dart:1160` | `_IncidentCardState._buildLastChatMessageSection` | `Widget` |
| `lib/widgets/incident_type_picker.dart:305` | `_IncidentTypePickerState._buildTabSelector` | `Widget` |
| `lib/widgets/map_floating_menu.dart:224` | `_MapFloatingMenuState._buildDropdownPanel` | `Widget` |
| `lib/widgets/receipt_reconcile_sheet.dart:1402` | `_ReceiptReconcileSheetState._buildStepHeader` | `Widget` |
| `lib/widgets/receipt_reconcile_sheet.dart:1486` | `_ReceiptReconcileSheetState._buildStep1UploadCard` | `Widget` |
| `lib/widgets/receipt_reconcile_sheet.dart:1700` | `_ReceiptReconcileSheetState._buildStep2ScanAndFieldsCard` | `Widget` |
| `lib/widgets/receipt_reconcile_sheet.dart:2311` | `_ReceiptReconcileSheetState._buildStep3DiffCard` | `Widget` |
| `lib/widgets/receipt_reconcile_sheet.dart:2933` | `_ReceiptReconcileSheetState._buildStep4ActionsCard` | `Widget` |
| `lib/widgets/websocket_diagnostics_sheet.dart:693` | `_WebSocketDiagnosticsSheetState._buildBody` | `Widget` |

### widgets/boiler_house

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:466` | `_TelemetrySettingsSheetState.build.buildTabScrollHint` | `Widget` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:683` | `_TelemetrySettingsSheetState._buildManualTab` | `Widget` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:886` | `_TelemetrySettingsSheetState._buildThresholdsTab` | `Widget` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:1284` | `_TelemetrySettingsSheetState._buildDevicesTab` | `Widget` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:1817` | `_TelemetrySettingsSheetState._buildVisualTab` | `Widget` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:2060` | `_TelemetrySettingsSheetState._buildCommissioningTab` | `Widget` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:2618` | `_TelemetrySettingsSheetState._buildDataQualityTab` | `Widget` |

### widgets/equipment

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:523` | `_EquipmentUnitDetailSheetState.build.buildTabScrollHint` | `Widget` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:806` | `_EquipmentUnitDetailSheetState._buildPassportTab` | `Widget` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:974` | `_EquipmentUnitDetailSheetState._buildSchematicTab` | `Widget` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:1562` | `_EquipmentUnitDetailSheetState._buildComponentsTab` | `Widget` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:1956` | `_EquipmentUnitDetailSheetState._buildHistoryTab` | `Widget` |

### widgets/heating_network

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/widgets/heating_network/network_editor_overlay.dart:1306` | `NetworkEditorOverlay._floorStepper` | `Widget` |

### widgets/meters

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/widgets/meters/meter_form_sheet.dart:1044` | `_MeterFormSheetState._buildSectionHeader` | `Widget` |
| `lib/widgets/meters/meter_gis_exchange_sheet.dart:536` | `_MeterGisExchangeSheetState._buildExportTab` | `Widget` |
| `lib/widgets/meters/meter_gis_exchange_sheet.dart:1211` | `_MeterGisExchangeSheetState._buildImportTab` | `Widget` |
| `lib/widgets/meters/meter_gis_exchange_sheet.dart:1767` | `_MeterGisExchangeSheetState._buildHistoryTab` | `Widget` |
| `lib/widgets/meters/meter_help_sheet.dart:1121` | `_MeterHelpSheetState._buildSectionBody` | `Widget` |

### widgets/pulse_search

| Определение | Метод | Тип |
| --- | --- | --- |
| `lib/widgets/pulse_search/results.dart:183` | `_ResultsState._content` | `Widget` |
