# Диалоги, листы и селекторы

[Карта навигации](01_navigation.md) · Этап 1 · `784e49c`

Дополнительный индекс поверхностей, которые открываются поверх текущего содержимого. В отдельные страницы они не пересчитываются. Конструкторы DialogRoute и вызовы push для них перечислены в [операциях Navigator](01_navigation_transitions.md).

## Вызовы показа

Последняя колонка даёт функцию показа и вложенные классы диалогов и листов, если они указаны непосредственно в этом выражении. Для встроенной разметки ориентиром служит контекст.

### finance

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/finance/finance_guide.dart:188` | `FinanceGuide._help` | `showModalBottomSheet` | — |
| `lib/finance/finance_insights.dart:355` | `_InsightsState._period` | `showDialog` | — |
| `lib/finance/finance_insights.dart:384` | `_InsightsState._period` | `showDateRangePicker` | — |
| `lib/finance/finance_policy.dart:117` | `_PolicyState.pickDate` | `showDatePicker` | — |
| `lib/finance/finance_policy.dart:148` | `_PolicyState.submit` | `showDialog` | — |
| `lib/finance/finance_queue.dart:124` | `_ReviewState._act` | `showDialog` | — |
| `lib/finance/finance_setup.dart:104` | `_storeDraft` | `showDialog` | — |
| `lib/finance/finance_setup.dart:163` | `_restore` | `showDialog` | — |
| `lib/finance/finance_setup.dart:373` | `_FinanceSetupState.pickZone` | `showModalBottomSheet` | — |
| `lib/finance/finance_setup.dart:482` | `_FinanceSetupState.save` | `showDialog` | — |
| `lib/finance/finance_setup.dart:524` | `_FinanceSetupState.dates` | `showDateRangePicker` | — |

### finance/advances

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/finance/advances/activity_editor.dart:111` | `_EditorState._pickDate` | `showDatePicker` | — |
| `lib/finance/advances/annual.dart:194` | `_AnnualState._chooseDate` | `showDatePicker` | — |
| `lib/finance/advances/assist.dart:212` | `_AssistantState._period` | `showDateRangePicker` | — |
| `lib/finance/advances/bank_editor.dart:23` | `_edit` | `showModalBottomSheet` | `_Editor` |
| `lib/finance/advances/bank_editor.dart:111` | `_EditorState._pick` | `showModalBottomSheet` | `_Lines` |
| `lib/finance/advances/bank_editor.dart:282` | `_EditorState._day` | `showDatePicker` | — |
| `lib/finance/advances/case_screen.dart:554` | `_AdvanceArchiveState._review` | `showDialog` | — |
| `lib/finance/advances/cash_desk.dart:103` | `_DeskState._day` | `showDatePicker` | — |
| `lib/finance/advances/cash_desk.dart:116` | `_DeskState._expire` | `showDialog` | — |
| `lib/finance/advances/expense_rows.dart:210` | `_Rows._copyReceipt` | `showDialog` | — |
| `lib/finance/advances/export.dart:265` | `_PackagesState._pickPeriod` | `showDateRangePicker` | — |
| `lib/finance/advances/forms.dart:198` | `_FormsSectionState._revise` | `showDialog` | `_Compare` |
| `lib/finance/advances/hub.dart:454` | `_WorkspaceState._menu` | `showModalBottomSheet` | `PurchaseHeading` |
| `lib/finance/advances/legacy.dart:155` | `_CatalogueState._dates` | `showDateRangePicker` | — |
| `lib/finance/advances/purchases.dart:175` | `_date` | `showDatePicker` | — |
| `lib/finance/advances/records.dart:216` | `_RecordsSectionState._new` | `showModalBottomSheet` | — |
| `lib/finance/advances/records_detail.dart:48` | `_RecordDetailState._act` | `showDialog` | `_ActionDialog` |
| `lib/finance/advances/records_editor.dart:446` | `_RecordEditorState._field` | `showDatePicker` | — |
| `lib/finance/advances/reports.dart:218` | `_ReportsState._chooseDate` | `showDatePicker` | — |
| `lib/finance/advances/tasks_settings.dart:119` | `_SettingsState._time` | `showTimePicker` | — |

### finance/annual

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/finance/annual/bundles.dart:308` | `_BundleState._confirm` | `showDialog` | — |
| `lib/finance/annual/bundles.dart:455` | `_BundleState._mark` | `showDialog` | — |
| `lib/finance/annual/screens.dart:343` | `_ArchiveState._resolve` | `showDialog` | `_ConflictDialog` |
| `lib/finance/annual/screens.dart:552` | `_ArchiveState._confirm` | `showDialog` | — |

### finance/bank

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/finance/bank/widgets.dart:178` | `_Day.build` | `showDatePicker` | — |

### finance/building_year

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/finance/building_year/screens.dart:450` | `_PageState._discard` | `showDialog` | — |
| `lib/finance/building_year/screens.dart:850` | `_PageState._removeWork` | `showDialog` | — |

### finance/journal

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/finance/journal/accounts.dart:1333` | `_PeriodEditState._pickDay` | `showDatePicker` | — |
| `lib/finance/journal/forms.dart:341` | `_EditState.dateField` | `showDatePicker` | — |
| `lib/finance/journal/journal_ui.dart:153` | `JournalHelp.build` | `showModalBottomSheet` | `JournalHeading` |
| `lib/finance/journal/screens.dart:83` | `_calendar` | `showDateRangePicker` | — |
| `lib/finance/journal/screens.dart:262` | `_ReadState.checkResult` | `showDialog` | `_ResultDialog` |

### finance/payroll

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/finance/payroll/forms.dart:12` | `_pickDate` | `showDatePicker` | — |
| `lib/finance/payroll/forms.dart:105` | `_ask` | `showDialog` | — |
| `lib/finance/payroll/payment_action.dart:94` | `_ActionState._pickDay` | `showDatePicker` | — |

### finance/purchases

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/finance/purchases/actions.dart:410` | `_OperationState._pickTime` | `showTimePicker` | — |
| `lib/finance/purchases/documents.dart:165` | `_PurchaseDocumentsState._verify` | `showDialog` | — |
| `lib/finance/purchases/documents.dart:665` | `_UploadState._review` | `showDialog` | — |
| `lib/finance/purchases/documents.dart:1020` | `_UploadState._documentFields` | `showDatePicker` | — |
| `lib/finance/purchases/drafts.dart:136` | `_Draft.restore` | `showDialog` | — |
| `lib/finance/purchases/drafts.dart:246` | `_DraftNotice._discard` | `showDialog` | — |
| `lib/finance/purchases/incident_block.dart:422` | `_emergency` | `showDialog` | — |
| `lib/finance/purchases/incident_block.dart:498` | `reviewIncidentPurchases` | `showDialog` | `_Completion` |
| `lib/finance/purchases/widgets.dart:201` | `_Date.build` | `showDatePicker` | — |

### finance/receipts

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/finance/receipts/bank_proof.dart:265` | `_BankProofFormState.build` | `showDatePicker` | — |
| `lib/finance/receipts/payment_reversal.dart:60` | `confirmPaymentReversal` | `showDialog` | `_ConfirmReversal` |
| `lib/finance/receipts/payments.dart:504` | `_PaymentDetail.build` | `showDialog` | `CashierReceiptDialog` |
| `lib/finance/receipts/payments.dart:737` | `_PaymentReviewState.build` | `showDatePicker` | — |
| `lib/finance/receipts/screens.dart:143` | `_confirm` | `showDialog` | — |

### finance/reports

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/finance/reports/filters.dart:61` | `_Controls._calendar` | `showDateRangePicker` | — |
| `lib/finance/reports/purchases.dart:277` | `_PurchaseReportState._calendar` | `showDateRangePicker` | — |
| `lib/finance/reports/rso_editor.dart:425` | `_RsoEditorState._day` | `showDatePicker` | — |
| `lib/finance/reports/screens.dart:187` | `_ReportPageState._selectReport` | `showModalBottomSheet` | `_ReportPicker` |

### finance/tasks

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/finance/tasks/obligation_form.dart:142` | `_EditorState._date` | `showDatePicker` | — |
| `lib/finance/tasks/schedule.dart:85` | `_ScheduleState._time` | `showTimePicker` | — |
| `lib/finance/tasks/screens.dart:396` | `_DeskState._dialog` | `showDialog` | `_TaskDialog` |

### management_registry

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/management_registry/gis_manual_dialog.dart:28` | `showGisManualDialog` | `showDialog` | `_GisDialog` |
| `lib/management_registry/gis_placement_dialog.dart:33` | `showGisPlacementDialog` | `showDialog` | `_PlacementDialog` |
| `lib/management_registry/house_duplicates_screen.dart:184` | `_DirectoryState._confirm` | `showDialog` | — |
| `lib/management_registry/house_merge_dialog.dart:29` | `showHouseMergeDialog` | `showDialog` | `_MergeDialog` |
| `lib/management_registry/house_merge_dialog.dart:330` | `_MergeDialogState._save` | `showDialog` | — |
| `lib/management_registry/management_registry_screen.dart:481` | `_WorkspaceState.filters` | `showDialog` | — |
| `lib/management_registry/map_link_dialog.dart:117` | `_presentRegistryLink` | `showDialog` | `_LinkDialog` |
| `lib/management_registry/map_link_dialog.dart:350` | `_LinkDialogState._submit` | `showDialog` | — |
| `lib/management_registry/registry_common.dart:518` | `_chooseDate` | `showDatePicker` | — |
| `lib/management_registry/registry_common.dart:667` | `_dialog` | `showDialog` | — |
| `lib/management_registry/registry_map_filter.dart:70` | `RegistryPointFilterButton.build` | `showDialog` | `_FilterDialog` |

### screens

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/screens/account_details_screen.dart:762` | `_AccountDetailsScreenState._editRoom.pickEgrpDate` | `showDatePicker` | — |
| `lib/screens/account_details_screen.dart:1110` | `_AccountDetailsScreenState._editBasis` | `showDatePicker` | — |
| `lib/screens/account_details_screen.dart:1127` | `_AccountDetailsScreenState._editBasis` | `showDatePicker` | — |
| `lib/screens/account_form_screen.dart:1133` | `_AccountFormScreenState._openExtraServices` | `showModalBottomSheet` | `_AccountExtraServicesSheet` |
| `lib/screens/account_form_screen.dart:1408` | `_AccountFormScreenState._openPaymentHistory` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/account_form_screen.dart:1836` | `_AccountFormScreenState._pickOne` | `showModalBottomSheet` | `IosSheetHeader`, `IosGroupedSection` |
| `lib/screens/account_gis_screen.dart:428` | `_AccountGisScreenState._dateField` | `showDatePicker` | — |
| `lib/screens/accountant_help_screen.dart:144` | `_AccountantHelpScreenState._contents` | `showModalBottomSheet` | `_Directory` |
| `lib/screens/accounts_bulk_screen.dart:227` | `_AccountsBulkScreenState._generate` | `showDialog` | — |
| `lib/screens/accounts_mass_screen.dart:535` | `_AccountsMassScreenState._clear` | `showDialog` | `IosSquircleIcon` |
| `lib/screens/accounts_mass_screen.dart:671` | `_AccountsMassScreenState._confirm` | `showDialog` | — |
| `lib/screens/accounts_mass_screen.dart:1636` | `_AccountsMassScreenState._buildDefaultHousePicker` | `showModalBottomSheet` | `_BulkHousePicker` |
| `lib/screens/accounts_mass_screen.dart:1671` | `_AccountsMassScreenState._showTemplateFields` | `showModalBottomSheet` | `IosSheetHeader`, `IosStatusPill` |
| `lib/screens/action_log_list_screen.dart:992` | `_ActionLogListScreenState._showLogDetails` | `showModalBottomSheet` | `IosSheetHeader`, `IosGroupedSection`, `IosGroupedSection`, `IosGroupedSection` |
| `lib/screens/activity_monitor_screen.dart:996` | `_ActivityMonitorScreenState._showResidentDetails` | `showModalBottomSheet` | `IosSheetHeader`, `PaymentDocumentsScreen` |
| `lib/screens/activity_monitor_screen.dart:1390` | `_ActivityMonitorScreenState._addPromise` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/activity_monitor_screen.dart:1424` | `_ActivityMonitorScreenState._addPromise` | `showDatePicker` | — |
| `lib/screens/address_book_screen.dart:465` | `_AddressBookScreenState._deleteReview` | `showDialog` | — |
| `lib/screens/address_book_screen.dart:648` | `_AddressBookScreenState._openAddDialog` | `showDialog` | `HouseFormDialog` |
| `lib/screens/address_book_screen.dart:668` | `_AddressBookScreenState._openEditDialog` | `showDialog` | `HouseFormDialog` |
| `lib/screens/address_book_screen.dart:1151` | `_AddressBookScreenState._moveToOffBalance` | `showDialog` | — |
| `lib/screens/address_compare_screen.dart:475` | `_AddressCompareScreenState._showOversizedFileDialog` | `showDialog` | — |
| `lib/screens/address_compare_screen.dart:1276` | `_AddressCompareScreenState._chooseRegistrySource` | `showDialog` | — |
| `lib/screens/address_compare_screen.dart:1673` | `_AddressCompareScreenState._openQuickEdit` | `showModalBottomSheet` | — |
| `lib/screens/address_compare_screen.dart:1946` | `_AddressCompareScreenState._confirmMissing` | `showDialog` | — |
| `lib/screens/address_compare_screen.dart:1964` | `_AddressCompareScreenState._decisionError` | `showDialog` | — |
| `lib/screens/address_compare_screen.dart:2479` | `_AddressCompareScreenState._openSettingsSheet` | `showModalBottomSheet` | `AlgorithmSettingsSheet` |
| `lib/screens/address_compare_screen.dart:2593` | `_AddressCompareScreenState._openPulseCheck` | `showDialog` | `PulseAddressDialog` |
| `lib/screens/address_compare_screen.dart:2663` | `_AddressCompareScreenState._openAiOrDaDataPicker` | `showDialog` | `IosSquircleIcon`, `IosSquircleIcon` |
| `lib/screens/address_compare_screen.dart:2777` | `_AddressCompareScreenState._openLaunchConfirmDialog` | `showDialog` | — |
| `lib/screens/address_compare_screen.dart:3241` | `_AddressCompareScreenState._exportXlsx` | `showDialog` | — |
| `lib/screens/ai_analytics_screen.dart:591` | `AiAnalyticsScreen._direct` | `showModalBottomSheet` | `_Objects` |
| `lib/screens/ai_analytics_screen.dart:743` | `_SelectionState._pick` | `showDatePicker` | — |
| `lib/screens/ai_analytics_screen.dart:794` | `_SelectionState._chooseObject` | `showModalBottomSheet` | `_Objects` |
| `lib/screens/announcement_editor_screen.dart:247` | `_AnnouncementEditorScreenState._pickDateTime` | `showDatePicker` | — |
| `lib/screens/announcement_editor_screen.dart:254` | `_AnnouncementEditorScreenState._pickDateTime` | `showTimePicker` | — |
| `lib/screens/announcement_editor_screen.dart:282` | `_AnnouncementEditorScreenState._pickLocations` | `showDialog` | — |
| `lib/screens/announcement_editor_screen.dart:479` | `_AnnouncementEditorScreenState._pickAccount` | `showDialog` | — |
| `lib/screens/announcements_management_screen.dart:111` | `_AnnouncementsManagementScreenState._extend` | `showModalBottomSheet` | — |
| `lib/screens/announcements_management_screen.dart:161` | `_AnnouncementsManagementScreenState._delete` | `showDialog` | — |
| `lib/screens/announcements_management_screen.dart:200` | `_AnnouncementsManagementScreenState._showViews` | `showModalBottomSheet` | `_AnnouncementViewsSheet` |
| `lib/screens/archives_screen.dart:317` | `_ArchivesScreenState._showPeriodDetails` | `showModalBottomSheet` | `_PeriodDetailSheet` |
| `lib/screens/backups_screen.dart:342` | `_BackupsScreenState._restore` | `showDialog` | — |
| `lib/screens/benefits_screen.dart:740` | `_BenefitsScreenState._edit` | `showDatePicker` | — |
| `lib/screens/benefits_screen.dart:763` | `_BenefitsScreenState._edit` | `showDatePicker` | — |
| `lib/screens/billing_screen.dart:355` | `_BillingScreenState._runMassCharge` | `showDialog` | `IosSquircleIcon` |
| `lib/screens/billing_screen.dart:444` | `_BillingScreenState._undoMassCharge` | `showDialog` | `IosSquircleIcon` |
| `lib/screens/billing_screen.dart:557` | `_BillingScreenState._closePeriod` | `showDialog` | `IosSquircleIcon` |
| `lib/screens/billing_screen.dart:665` | `_BillingScreenState._undoClosePeriod` | `showDialog` | `IosSquircleIcon` |
| `lib/screens/billing_screen.dart:698` | `_BillingScreenState._undoClosePeriod` | `showDialog` | `IosSquircleIcon` |
| `lib/screens/billing_screen.dart:818` | `_BillingScreenState._deleteSelectedPeriods` | `showDialog` | `IosSquircleIcon` |
| `lib/screens/billing_screen.dart:1013` | `_BillingScreenState._undoDebtBackfill` | `showDialog` | `IosSquircleIcon` |
| `lib/screens/billing_screen.dart:1043` | `_BillingScreenState._undoDebtBackfill` | `showDialog` | `IosSquircleIcon` |
| `lib/screens/boiler_digital_twin_screen.dart:1165` | `_BoilerDigitalTwinScreenState._handleEventIncidentAction` | `showDialog` | — |
| `lib/screens/boiler_digital_twin_screen.dart:1207` | `_BoilerDigitalTwinScreenState._showScenarioSheet` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/command_palette.dart:67` | `showOperatorPalette` | `showDialog` | `SettingsScreen` |
| `lib/screens/debt_notices_screen.dart:1541` | `_DebtNoticesScreenState._showDetailSheet` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/debt_notices_screen.dart:2058` | `_DebtNoticesScreenState._openMassSendAnnouncementsDialog` | `showDialog` | `IosSquircleIcon` |
| `lib/screens/debt_notices_screen.dart:2096` | `_DebtNoticesScreenState._openMassSendAnnouncementsDialog` | `showDialog` | `_MassSendAnnouncementsDialog` |
| `lib/screens/debt_notices_screen.dart:2176` | `_DebtNoticesScreenState._massCreate` | `showDialog` | `IosSquircleIcon` |
| `lib/screens/debt_notices_screen.dart:2330` | `_DebtNoticesScreenState._edit` | `showDialog` | — |
| `lib/screens/debt_notices_screen.dart:2449` | `_DebtNoticesScreenState._pickAccount` | `showDialog` | `_AccountPickerDialog` |
| `lib/screens/entrance_assignment_screen.dart:328` | `_EntranceAssignmentScreenState._run` | `showDialog` | — |
| `lib/screens/extra_services_screen.dart:601` | `_ExtraServicesScreenState._showSubscribers` | `showModalBottomSheet` | `_SubscribersSheet` |
| `lib/screens/extra_services_screen.dart:688` | `_SubscribersSheetState._confirmChange` | `showDialog` | — |
| `lib/screens/gis_executors_screen.dart:272` | `GisExecutorsScreen._tile` | `showDialog` | — |
| `lib/screens/gis_executors_screen.dart:344` | `GisExecutorsScreen._edit` | `showDialog` | `_ExecutorDialog` |
| `lib/screens/gis_params_screen.dart:283` | `_GisParamsScreenState._confirmLeave` | `showDialog` | — |
| `lib/screens/gis_screen.dart:405` | `_GisScreenState._showExportResult` | `showDialog` | `IosSheetHeader` |
| `lib/screens/gis_screen.dart:721` | `_GisScreenState._pickAcknowledgmentOptions` | `showDialog` | `IosSheetHeader` |
| `lib/screens/gis_screen.dart:823` | `_GisScreenState._pickAcknowledgmentOptions` | `showDatePicker` | — |
| `lib/screens/gis_screen.dart:850` | `_GisScreenState._pickAcknowledgmentOptions` | `showDatePicker` | — |
| `lib/screens/gis_screen.dart:1022` | `_GisScreenState._pickMonthOrAll` | `showDialog` | `IosSheetHeader` |
| `lib/screens/gis_screen.dart:1084` | `_GisScreenState._pickMonthOrAll` | `showDatePicker` | — |
| `lib/screens/gis_screen.dart:1111` | `_GisScreenState._pickMonthOrAll` | `showDatePicker` | — |
| `lib/screens/gis_screen.dart:1551` | `_GisScreenState._showWorksSummary` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/gis_screen.dart:2141` | `_GisScreenState._uploadPlanTemplates` | `showDialog` | — |
| `lib/screens/gis_screen.dart:2592` | `_GisScreenState._uploadReportTemplates` | `showDialog` | — |
| `lib/screens/gis_screen.dart:2788` | `_GisScreenState._uploadWorksTemplates` | `showDialog` | — |
| `lib/screens/gis_screen.dart:3178` | `_GisScreenState._importPortalPaymentDocumentsBatch` | `showDialog` | — |
| `lib/screens/house_structure_screen.dart:906` | `_HouseStructureScreenState._editEntrance` | `showDialog` | `_EntranceDialog` |
| `lib/screens/house_structure_screen.dart:936` | `_HouseStructureScreenState._duplicateEntrance` | `showDialog` | `_EntranceDialog` |
| `lib/screens/house_structure_screen.dart:971` | `_HouseStructureScreenState._editLift` | `showDialog` | `_LiftDialog` |
| `lib/screens/house_structure_screen.dart:1001` | `_HouseStructureScreenState._duplicateLift` | `showDialog` | `_LiftDialog` |
| `lib/screens/house_structure_screen.dart:1104` | `_showHouseYearPicker` | `showDialog` | — |
| `lib/screens/incident_chat_screen.dart:2008` | `_IncidentChatScreenState._showMessageActions` | `showModalBottomSheet` | — |
| `lib/screens/incident_chat_screen.dart:2257` | `_IncidentChatScreenState._openUserProfile` | `showModalBottomSheet` | `UserProfileSheet` |
| `lib/screens/incident_detail_screen.dart:342` | `_IncidentDetailScreenState._showAllAffectedHouses` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/incident_form_screen.dart:1052` | `_IncidentFormScreenState._buildForm` | `showDatePicker` | — |
| `lib/screens/incident_form_screen.dart:1059` | `_IncidentFormScreenState._buildForm` | `showTimePicker` | — |
| `lib/screens/incident_form_screen.dart:1089` | `_IncidentFormScreenState._buildForm` | `showDatePicker` | — |
| `lib/screens/incident_form_screen.dart:1096` | `_IncidentFormScreenState._buildForm` | `showTimePicker` | — |
| `lib/screens/incident_form_screen.dart:1134` | `_IncidentFormScreenState._buildForm` | `showDatePicker` | — |
| `lib/screens/incident_form_screen.dart:1141` | `_IncidentFormScreenState._buildForm` | `showTimePicker` | — |
| `lib/screens/incident_form_screen.dart:1188` | `_IncidentFormScreenState._buildForm` | `showDatePicker` | — |
| `lib/screens/incident_form_screen.dart:1195` | `_IncidentFormScreenState._buildForm` | `showTimePicker` | — |
| `lib/screens/incident_form_screen.dart:2208` | `_IncidentFormScreenState._showHouseSelector` | `showModalBottomSheet` | `PagedIncidentHouses` |
| `lib/screens/incident_form_screen.dart:2268` | `_IncidentFormScreenState._showHouseSelector` | `showModalBottomSheet` | `IncidentHouseSheet` |
| `lib/screens/incident_form_screen.dart:2440` | `_IncidentFormScreenState._showUserSelector` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/incident_form_screen.dart:2518` | `_IncidentFormScreenState._showRoleSelector` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/incident_list_screen.dart:323` | `_IncidentListScreenState.build` | `showModalBottomSheet` | `IncidentCardSettingsSheet` |
| `lib/screens/incident_list_screen.dart:345` | `_IncidentListScreenState.build` | `showModalBottomSheet` | `IncidentFilterSheet` |
| `lib/screens/incident_reports_screen.dart:246` | `_IncidentReportsScreenState._showSummary` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/incident_reports_screen.dart:378` | `_IncidentReportsScreenState._pickRange` | `showDateRangePicker` | — |
| `lib/screens/incident_reports_screen.dart:928` | `_IncidentReportsScreenState._pickAiShift` | `showDatePicker` | — |
| `lib/screens/legal_info_screen.dart:490` | `LegalInfoScreen._buildSupportContent` | `showDialog` | — |
| `lib/screens/login_screen.dart:106` | `_LoginScreenState._openServerList` | `showModalBottomSheet` | `ServerPickerSheet` |
| `lib/screens/map_screen.dart:314` | `MapScreenState._openDigitalTwinHubMenu` | `showModalBottomSheet` | `IosSheetHeader`, `IosGroupedSection` |
| `lib/screens/map_screen.dart:487` | `MapScreenState.showHouseFootprintDialog` | `showDialog` | `HouseFootprintDialog` |
| `lib/screens/map_screen.dart:1970` | `MapScreenState._onFinishHouseBuilding` | `showDialog` | `HouseFormDialog` |
| `lib/screens/map_screen.dart:2134` | `MapScreenState._saveBuilding` | `showDialog` | `BoilerHouseFormDialog` |
| `lib/screens/map_screen.dart:2713` | `MapScreenState._showNetworkHitDisambiguationMenu` | `showModalBottomSheet` | — |
| `lib/screens/map_screen.dart:2972` | `MapScreenState._openSegmentSheet` | `showModalBottomSheet` | `PipeSegmentSheet` |
| `lib/screens/map_screen.dart:3080` | `MapScreenState._openNodeSheet` | `showModalBottomSheet` | `NetworkNodeSheet` |
| `lib/screens/map_screen.dart:3238` | `MapScreenState._onMapLongPress` | `showDialog` | `BoilerHouseFormDialog` |
| `lib/screens/map_screen.dart:3260` | `MapScreenState._onMapLongPress` | `showDialog` | `HouseFormDialog` |
| `lib/screens/map_screen.dart:8198` | `MapScreenState._editBoilerHouse` | `showDialog` | `BoilerHouseFormDialog` |
| `lib/screens/map_screen.dart:8233` | `MapScreenState._deleteLocation` | `showDialog` | — |
| `lib/screens/map_screen.dart:8389` | `MapScreenState._editLocation` | `showDialog` | `HouseFormDialog` |
| `lib/screens/off_balance_screen.dart:334` | `_OffBalanceScreenState._toggleHouseOffBalance` | `showDialog` | — |
| `lib/screens/off_balance_screen.dart:402` | `_OffBalanceScreenState._assignBoilerHouse` | `showDialog` | — |
| `lib/screens/offline_billing_dialog.dart:60` | `showOfflineBillingDialog` | `showDialog` | — |
| `lib/screens/org_requisites_screen.dart:108` | `_OrgRequisitesScreenState._openForm` | `showDialog` | `_OrgRequisitesFormDialog` |
| `lib/screens/payment_documents_screen.dart:1554` | `_PaymentDocumentsScreenState._submitLegalExport` | `showDialog` | — |
| `lib/screens/payment_documents_screen.dart:1670` | `_PaymentDocumentsScreenState._showDosudebSettings` | `showDialog` | `IosCircleIconButton`, `IosCircleIconButton` |
| `lib/screens/payment_documents_screen.dart:1683` | `_PaymentDocumentsScreenState._showDosudebSettings` | `showDialog` | `IosCircleIconButton`, `IosCircleIconButton` |
| `lib/screens/payment_documents_screen.dart:1707` | `_PaymentDocumentsScreenState._showDosudebSettings.openOrgForm` | `showDialog` | — |
| `lib/screens/payment_documents_screen.dart:1780` | `_PaymentDocumentsScreenState._showDosudebSettings.openOrgForm` | `showDialog` | — |
| `lib/screens/payment_documents_screen.dart:2199` | `_PaymentDocumentsScreenState._showCourtOrderSettings.pickCourtDate` | `showDatePicker` | — |
| `lib/screens/payment_documents_screen.dart:2212` | `_PaymentDocumentsScreenState._showCourtOrderSettings` | `showDialog` | — |
| `lib/screens/payment_documents_screen.dart:4095` | `_PaymentDocumentsScreenState._showPeriodPicker` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/payment_documents_screen.dart:4177` | `_PaymentDocumentsScreenState._showDebtRangePicker` | `showDialog` | — |
| `lib/screens/payment_documents_screen.dart:4295` | `_PaymentDocumentsScreenState._showCreateDocumentDialog` | `showDialog` | `IosSquircleIcon`, `CashierDetailScreen` |
| `lib/screens/pd_extra_screen.dart:618` | `_PdExtraScreenState._editReason` | `showDialog` | `_RecalcReasonDialog` |
| `lib/screens/pd_extra_screen.dart:835` | `_PdExtraScreenState._edit` | `showDialog` | — |
| `lib/screens/pd_extra_screen.dart:1040` | `_PdExtraScreenState._delete` | `showDialog` | — |
| `lib/screens/permission_editor_screen.dart:246` | `_PermissionEditorScreenState._save` | `showDialog` | — |
| `lib/screens/permission_editor_screen.dart:366` | `_PermissionEditorScreenState._resetToPreset` | `showDialog` | — |
| `lib/screens/permission_editor_screen.dart:441` | `_PermissionEditorScreenState._showAuditLog` | `showModalBottomSheet` | `_PermissionAuditSheet` |
| `lib/screens/permission_editor_screen.dart:458` | `_PermissionEditorScreenState._showPresetsSheet` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/profile_screen.dart:73` | `_ProfileScreenState._showChangePasswordDialog` | `showDialog` | — |
| `lib/screens/pulse_review_queue_screen.dart:347` | `_PulseReviewQueueScreenState._runBatch` | `showDialog` | `PulseReviewBatchDialog` |
| `lib/screens/pulse_review_queue_screen.dart:934` | `_PulseReviewQueueScreenState._recordCheck` | `showDialog` | — |
| `lib/screens/pulse_review_queue_screen.dart:992` | `_PulseReviewQueueScreenState._reopen` | `showDialog` | — |
| `lib/screens/receipt_diagnostics_screen.dart:353` | `_ReceiptDiagnosticsScreenState._openOrgPeriodShiftDialog` | `showDialog` | `OrgPeriodShiftDialog` |
| `lib/screens/receipt_generation_screen.dart:647` | `_ReceiptGenerationScreenState._showHouseSearch` | `showModalBottomSheet` | `_HousePickerSheet` |
| `lib/screens/receipt_generation_screen.dart:665` | `_ReceiptGenerationScreenState._openMobilePreviewSheet` | `showModalBottomSheet` | — |
| `lib/screens/registry_access_screen.dart:171` | `_RegistryAccessState._save` | `showDialog` | `_ConfirmGrant` |
| `lib/screens/registry_access_screen.dart:430` | `_RegistryAccessState._pickDate` | `showDatePicker` | — |
| `lib/screens/reports_screen.dart:4829` | `_ReportsScreenState._showPeriodPicker` | `showDialog` | `IosStatusPill` |
| `lib/screens/resident_dossier_screen.dart:368` | `_ResidentDossierScreenState._pickDate` | `showDatePicker` | — |
| `lib/screens/resident_dossier_screen.dart:466` | `_ResidentDossierScreenState._clearDossier` | `showDialog` | — |
| `lib/screens/resident_dossier_screen.dart:504` | `_ResidentDossierScreenState._uploadDocument` | `showDialog` | — |
| `lib/screens/resident_dossier_screen.dart:610` | `_ResidentDossierScreenState._deleteDoc` | `showDialog` | — |
| `lib/screens/resident_dossier_screen.dart:648` | `_ResidentDossierScreenState._askCommentDialog` | `showDialog` | — |
| `lib/screens/residents_management_screen.dart:1025` | `_ResidentsManagementScreenState._openLegalCaseForResident` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/residents_management_screen.dart:1272` | `_ResidentsManagementScreenState._approveResident` | `showDialog` | — |
| `lib/screens/residents_management_screen.dart:1415` | `_ResidentsManagementScreenState._rejectResident` | `showDialog` | — |
| `lib/screens/server_list_screen.dart:226` | `ServerListScreen._confirmDelete` | `showDialog` | `IosSquircleIcon` |
| `lib/screens/settings_screen.dart:218` | `_SettingsScreenState._showDefaultReceiptStyleDialog` | `showDialog` | — |
| `lib/screens/settings_screen.dart:452` | `_SettingsScreenState._fixDeclaredPeriods` | `showDialog` | — |
| `lib/screens/settings_screen.dart:491` | `_SettingsScreenState._fixDeclaredPeriods` | `showDialog` | — |
| `lib/screens/settings_screen.dart:585` | `_SettingsScreenState._fixDeclaredPeriods` | `showDialog` | — |
| `lib/screens/settings_screen.dart:649` | `_SettingsScreenState._handleFullServerDump` | `showDialog` | — |
| `lib/screens/settings_screen.dart:705` | `_SettingsScreenState._handleLocalDatabaseDump` | `showDialog` | — |
| `lib/screens/settings_screen.dart:4725` | `UserProfileScreen._showUserAccountActivity` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/settings_screen.dart:5020` | `UserProfileScreen._showReassignDialog` | `showDialog` | — |
| `lib/screens/settings_screen.dart:5633` | `_OrganizationFunctionScreenState._updateCurrentOrgFunction` | `showDialog` | — |
| `lib/screens/subsidies_screen.dart:780` | `_SubsidiesScreenState._showMassAssignDialog` | `showDatePicker` | — |
| `lib/screens/subsidies_screen.dart:864` | `_SubsidiesScreenState._showMassAssignDialog` | `showDialog` | — |
| `lib/screens/subsidies_screen.dart:986` | `_SubsidiesScreenState._showCreateDialog` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/subsidies_screen.dart:1295` | `_SubsidiesScreenState._showEditDialog` | `showModalBottomSheet` | `LiveBillingForm` |
| `lib/screens/sync_queue_screen.dart:403` | `SyncQueueScreen._deleteOutboxItem` | `showDialog` | — |
| `lib/screens/sync_queue_screen.dart:962` | `_ChangeTile._delete` | `showDialog` | — |
| `lib/screens/tariffs_screen.dart:1221` | `_TariffsScreenState._pickDate` | `showDatePicker` | — |
| `lib/screens/whatsapp_broadcast_screen.dart:412` | `_WhatsappBroadcastScreenState._openConversationFromReview` | `showModalBottomSheet` | `WhatsappDialogChatSheet` |
| `lib/screens/whatsapp_broadcast_screen.dart:587` | `_WhatsappBroadcastScreenState._togglePulseDm` | `showDialog` | — |
| `lib/screens/whatsapp_broadcast_screen.dart:667` | `_WhatsappBroadcastScreenState._toggleGisOwnerMatchDirect` | `showDialog` | — |
| `lib/screens/whatsapp_broadcast_screen.dart:769` | `_WhatsappBroadcastScreenState._openDialogChat` | `showModalBottomSheet` | `WhatsappDialogChatSheet` |
| `lib/screens/whatsapp_broadcast_screen.dart:851` | `_WhatsappBroadcastScreenState._openDraft` | `showDialog` | `WhatsappDraftEditor` |
| `lib/screens/whatsapp_broadcast_screen.dart:1057` | `_WhatsappBroadcastScreenState._openQrConnectSheet` | `showModalBottomSheet` | `_WhatsappQrSheet` |
| `lib/screens/whatsapp_broadcast_screen.dart:1073` | `_WhatsappBroadcastScreenState._openProxySettingsSheet` | `showModalBottomSheet` | `_WhatsappProxySheet` |
| `lib/screens/whatsapp_broadcast_screen.dart:1089` | `_WhatsappBroadcastScreenState._disconnectWhatsapp` | `showDialog` | — |
| `lib/screens/whatsapp_broadcast_screen.dart:1423` | `_WhatsappBroadcastScreenState._syncResidentPhones` | `showDialog` | — |
| `lib/screens/whatsapp_broadcast_screen.dart:1560` | `_WhatsappBroadcastScreenState._reviewSelected` | `showDialog` | — |
| `lib/screens/whatsapp_broadcast_screen.dart:1992` | `_WhatsappBroadcastScreenState._onToggleRecipientCheckbox` | `showDialog` | — |
| `lib/screens/whatsapp_broadcast_screen.dart:2297` | `_WhatsappBroadcastScreenState._openComposerForMonthlyMissing` | `showModalBottomSheet` | `_WhatsappComposerSheet` |
| `lib/screens/whatsapp_broadcast_screen.dart:2371` | `_WhatsappBroadcastScreenState._openComposer` | `showModalBottomSheet` | `_WhatsappComposerSheet` |
| `lib/screens/whatsapp_broadcast_screen.dart:2543` | `_WhatsappBroadcastScreenState._openCampaignDetailSheet` | `showModalBottomSheet` | `_WhatsappCampaignDetailSheet` |
| `lib/screens/whatsapp_broadcast_screen.dart:5600` | `_WhatsappBroadcastScreenState._openGroupSettingsSheet` | `showModalBottomSheet` | `WhatsappGroupSettingsSheet` |
| `lib/screens/whatsapp_broadcast_screen.dart:5620` | `_WhatsappBroadcastScreenState._openGroupActivitySheet` | `showModalBottomSheet` | `WhatsappGroupActivitySheet` |
| `lib/screens/whatsapp_broadcast_screen.dart:7776` | `_WhatsappBroadcastScreenState._buildMonthlyAccountCard` | `showModalBottomSheet` | `_WhatsappCampaignDetailSheet` |
| `lib/screens/whatsapp_draft_editor.dart:72` | `_WhatsappDraftEditorState._confirmDelete` | `showDialog` | — |
| `lib/screens/work_location_settings.dart:609` | `_WorkLocationPolicyScreenState._pick` | `showTimePicker` | — |

### screens/cashier_detail

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:717` | `_CashierDetailScreenState._openReceiptDialog` | `showDialog` | `CashierReceiptDialog` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:744` | `_CashierDetailScreenState._openMobileOperationSheet` | `showModalBottomSheet` | `CashierOperationPanel` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:2170` | `_CashierDetailScreenState._confirmCancelLocalOutboxOp` | `showDialog` | — |
| `lib/screens/cashier_detail/cashier_operation_panel.dart:523` | `_CashierOperationPanelState._pickPaymentDate` | `showDatePicker` | — |

### screens/import_center

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/screens/import_center/import_center_screen.dart:672` | `_ImportCenterScreenState._confirmSourceChange` | `showDialog` | — |
| `lib/screens/import_center/import_center_screen.dart:1309` | `_ImportCenterScreenState._handlePeriodMismatch409` | `showDialog` | — |
| `lib/screens/import_center/import_center_screen.dart:1409` | `_ImportCenterScreenState._handleCashierOpsConflict409` | `showDialog` | — |
| `lib/screens/import_center/import_center_screen.dart:1505` | `_ImportCenterScreenState._confirmApplyIfNeeded` | `showDialog` | — |
| `lib/screens/import_center/import_center_screen.dart:1568` | `_ImportCenterScreenState._confirmApplyIfNeeded` | `showDialog` | — |
| `lib/screens/import_center/import_center_screen.dart:1750` | `_ImportCenterScreenState._showMissingDependencyDialog` | `showDialog` | — |
| `lib/screens/import_center/import_center_screen.dart:1770` | `_ImportCenterScreenState._showXlsHistory` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/import_center/offline_import_checks.dart:100` | `OfflineImportChecks._remove` | `showDialog` | — |

### screens/meters

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/screens/meters/meter_bulk_readings_screen.dart:843` | `_MeterBulkReadingsScreenState._confirmExit` | `showDialog` | — |
| `lib/screens/meters/meter_bulk_readings_screen.dart:1107` | `_MeterBulkReadingsScreenState._buildToolbar` | `showDatePicker` | — |
| `lib/screens/meters/meter_detail_screen.dart:286` | `_MeterDetailScreenState._onArchive` | `showDialog` | — |
| `lib/screens/meters/meter_detail_screen.dart:476` | `_MeterDetailScreenState._onArchive` | `showDatePicker` | — |
| `lib/screens/meters/meters_screen.dart:715` | `_MetersScreenState._editFilters` | `showDialog` | `HousePickerButton` |

### screens/qr_payments

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/screens/qr_payments/sber_connection_screen.dart:208` | `_ConnectionState._disconnect` | `showDialog` | — |

### screens/reports

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/screens/reports/custom_report_screen.dart:931` | `_CustomReportScreenState._showTopNInput` | `showDialog` | — |
| `lib/screens/reports/custom_report_screen.dart:998` | `_CustomReportScreenState._showPeriodPicker` | `showModalBottomSheet` | `IosSheetHeader`, `IosStatusPill` |
| `lib/screens/reports/custom_report_screen.dart:1101` | `_CustomReportScreenState._orderSections` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/reports/custom_report_screen.dart:1422` | `_CustomReportScreenState._export` | `showDialog` | — |
| `lib/screens/reports/custom_report_screen.dart:1680` | `_CustomReportScreenState._showPersonDetail` | `showModalBottomSheet` | `IosSheetHeader`, `CashierDetailScreen` |
| `lib/screens/reports/payments_register_screen.dart:404` | `_PaymentsRegisterScreenState._pickCalendarDate` | `showDatePicker` | — |
| `lib/screens/reports/payments_register_screen.dart:455` | `_PaymentsRegisterScreenState._showMonthPickerSheet` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/screens/reports/payments_register_screen.dart:758` | `_PaymentsRegisterScreenState._openPaymentDetailSheet` | `showModalBottomSheet` | `IosSheetHeader`, `IosGroupedSection`, `IosGroupedSection`, `IosGroupedSection`, `CashierDetailScreen` |
| `lib/screens/reports/report_presets.dart:88` | `_ReportPresetBarState._edit` | `showDialog` | — |
| `lib/screens/reports/report_presets.dart:158` | `_ReportPresetBarState._delete` | `showDialog` | — |
| `lib/screens/reports/report_scope.dart:96` | `ReportScopePicker._select` | `showModalBottomSheet` | `_ObjectSheet` |
| `lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:33` | `showAgingBucketPaymentsSheet` | `showModalBottomSheet` | `AgingBucketPaymentsSheet` |
| `lib/screens/reports/report_sections/executive_summary_section.dart:344` | `showFinanceGlossarySheet` | `showModalBottomSheet` | `IosSheetHeader` |

### widgets

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/widgets/account_phone_dialog.dart:42` | `showAccountExtraPhoneEditorDialog` | `showDialog` | `_AccountExtraPhoneEditorDialog` |
| `lib/widgets/account_phone_dialog.dart:609` | `showAccountPhoneDialog` | `showDialog` | `_AccountPhoneDialog` |
| `lib/widgets/address_directory_row.dart:687` | `showAddressDetails` | `showModalBottomSheet` | `HouseTypeIllustration` |
| `lib/widgets/address_matcher_pulse.dart:935` | `confirmPulseAddress` | `showDialog` | `_ConfirmPulseAddressDialog` |
| `lib/widgets/address_reference_lookup.dart:178` | `_AddressReferenceLookupState._pick` | `showDialog` | — |
| `lib/widgets/ai_data_consent_dialog.dart:24` | `showAiDataConsentDialog` | `showDialog` | `_AiDataConsentDialog` |
| `lib/widgets/ai_report_sheet.dart:43` | `showAiReport` | `showModalBottomSheet` | `_AiReportSheet` |
| `lib/widgets/ai_report_sheet.dart:100` | `_showDirectSheet` | `showModalBottomSheet` | — |
| `lib/widgets/ai_report_sheet.dart:679` | `_AiReportSheetState._saveRecords` | `showDialog` | — |
| `lib/widgets/boiler_house_form_dialog.dart:268` | `_BoilerHouseFormDialogState._pickAndUploadPhoto` | `showModalBottomSheet` | `IosSheetHeader`, `IosGroupedSection` |
| `lib/widgets/bulk_fields_sheet.dart:99` | `showBulkFieldsSheet` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/widgets/bulk_fields_sheet.dart:354` | `_showBulkYearPicker` | `showDialog` | — |
| `lib/widgets/cashier_financial_guard.dart:81` | `CashierFinancialGuard.checkBeforeShiftClose` | `showDialog` | `IosSquircleIcon` |
| `lib/widgets/cashier_financial_guard.dart:142` | `CashierFinancialGuard.confirmOrganizationSwitch` | `showDialog` | `IosSquircleIcon` |
| `lib/widgets/charge_breakdown.dart:166` | `showChargeBreakdown` | `showDialog` | `_ChargeBreakdownDialog` |
| `lib/widgets/chat_report_dialog.dart:10` | `showChatReportDialog` | `showDialog` | `_ChatReportDialog` |
| `lib/widgets/controlled_dialog.dart:11` | `showControlledDialog` | `showDialog` | — |
| `lib/widgets/create_user_sheet.dart:612` | `_pickUserRoleSheet` | `showModalBottomSheet` | `IosSheetHeader`, `IosSquircleIcon` |
| `lib/widgets/create_user_sheet.dart:734` | `showCreateUserSheet` | `showModalBottomSheet` | `CreateUserSheet` |
| `lib/widgets/create_user_sheet.dart:1032` | `showEditUserSheet` | `showModalBottomSheet` | `EditUserSheet` |
| `lib/widgets/create_user_sheet.dart:1506` | `showAdminChangePasswordSheet` | `showModalBottomSheet` | `AdminChangePasswordSheet` |
| `lib/widgets/debt_backfill_dialog.dart:55` | `showDebtBackfillDialog` | `showDialog` | `DebtBackfillDialog` |
| `lib/widgets/document_house_options.dart:218` | `pickDocumentHouse` | `showModalBottomSheet` | `_DocumentHouseSheet` |
| `lib/widgets/field_update_policy_card.dart:64` | `FieldUpdatePolicyCard._promptSaveProfile` | `showDialog` | `_SaveProfileDialog` |
| `lib/widgets/finance_audit_card.dart:176` | `FinanceAuditCard.showDetails` | `showModalBottomSheet` | `IosSheetHeader` |
| `lib/widgets/gis_appeals_actions.dart:98` | `pickGisAppealsExportRange.pickDate` | `showDatePicker` | — |
| `lib/widgets/gis_appeals_actions.dart:106` | `pickGisAppealsExportRange` | `showModalBottomSheet` | `IosSheetHeader`, `IosGroupedSection` |
| `lib/widgets/gis_appeals_actions.dart:496` | `runGisAppealsExport` | `showModalBottomSheet` | `IosSheetHeader`, `IosStatusPill`, `IosStatusPill` |
| `lib/widgets/gis_payment_docs_actions.dart:119` | `pickGisPaymentDocsExportOptions` | `showModalBottomSheet` | `IosSheetHeader`, `IosGroupedSection` |
| `lib/widgets/gis_payment_docs_actions.dart:389` | `runGisPaymentDocsExport` | `showDialog` | — |
| `lib/widgets/gis_payment_docs_actions.dart:481` | `runGisPaymentDocsExport` | `showModalBottomSheet` | `IosSheetHeader`, `IosStatusPill`, `IosStatusPill`, `IosStatusPill` |
| `lib/widgets/gis_pd_components.dart:30` | `configureGisPdComponents` | `showDialog` | `_ComponentsDialog` |
| `lib/widgets/house_document_upload_dialog.dart:57` | `showHouseDocumentUploadDialog` | `showDialog` | `_HouseDocumentUploadDialog` |
| `lib/widgets/house_form_dialog.dart:575` | `_HouseFormDialogState._showYearBuiltPicker` | `showDialog` | — |
| `lib/widgets/house_form_dialog.dart:659` | `_HouseFormDialogState._pickCommissioningDate` | `showDatePicker` | — |
| `lib/widgets/house_form_dialog.dart:1426` | `_HouseFormDialogState._save` | `showDialog` | — |
| `lib/widgets/house_form_dialog.dart:1473` | `_HouseFormDialogState._selectManagementCompany` | `showDialog` | `ManagementCompanySelectionDialog` |
| `lib/widgets/house_form_dialog.dart:1490` | `_HouseFormDialogState._selectFromDatabase` | `showDialog` | `HouseSelectionDialog` |
| `lib/widgets/house_form_dialog.dart:2945` | `_HouseFormDialogState._pickOne` | `showModalBottomSheet` | `IosSheetHeader`, `IosGroupedSection` |
| `lib/widgets/house_incident_form_dialog.dart:401` | `_HouseIncidentFormDialogState._buildDialog` | `showDatePicker` | — |
| `lib/widgets/house_incident_form_dialog.dart:409` | `_HouseIncidentFormDialogState._buildDialog` | `showTimePicker` | — |
| `lib/widgets/house_incident_form_dialog.dart:435` | `_HouseIncidentFormDialogState._buildDialog` | `showDatePicker` | — |
| `lib/widgets/house_incident_form_dialog.dart:443` | `_HouseIncidentFormDialogState._buildDialog` | `showTimePicker` | — |
| `lib/widgets/house_incident_form_dialog.dart:1085` | `_HouseIncidentFormDialogState._showAssigneeSelector` | `showModalBottomSheet` | `IosSheetHeader`, `IosGroupedSection` |
| `lib/widgets/house_incident_form_dialog.dart:1303` | `_HouseIncidentFormDialogState._showUserSelector` | `showModalBottomSheet` | `IosSheetHeader`, `IosGroupedSection` |
| `lib/widgets/house_incident_form_dialog.dart:1485` | `_HouseIncidentFormDialogState._showRoleSelector` | `showModalBottomSheet` | `IosSheetHeader`, `IosGroupedSection` |
| `lib/widgets/house_incident_form_dialog.dart:1750` | `_HouseIncidentFormDialogState._pickPhoto` | `showModalBottomSheet` | `IosSheetHeader`, `IosGroupedSection` |
| `lib/widgets/house_incident_form_dialog.dart:2049` | `_HouseIncidentFormDialogState._showHouseSelector` | `showModalBottomSheet` | `PagedIncidentHouses` |
| `lib/widgets/house_incident_form_dialog.dart:2097` | `_HouseIncidentFormDialogState._showHouseSelector` | `showModalBottomSheet` | `IncidentHouseSheet` |
| `lib/widgets/house_selection_dialog.dart:64` | `pickActiveHouse` | `showDialog` | `HouseSelectionDialog` |
| `lib/widgets/house_selection_dialog.dart:87` | `showPagedHouseFilter` | `showDialog` | — |
| `lib/widgets/house_selection_dialog.dart:436` | `HousePickerButton.build` | `showDialog` | `HouseSelectionDialog` |
| `lib/widgets/house_work_plans_screen.dart:349` | `_HouseWorkPlansScreenState._autoFill` | `showDialog` | `_PlanAutoFillDialog` |
| `lib/widgets/house_work_plans_screen.dart:387` | `_HouseWorkPlansScreenState._pickYear` | `showDialog` | — |
| `lib/widgets/house_work_plans_screen.dart:902` | `_HouseWorkPlansScreenState._showCatalogPicker` | `showModalBottomSheet` | `_CatalogPicker` |
| `lib/widgets/house_work_plans_screen.dart:1148` | `_PlanCardState._pickMonthDates` | `showDialog` | `_MonthMultiDateDialog` |
| `lib/widgets/house_work_reports_screen.dart:411` | `_HouseWorkReportsScreenState._autoFill` | `showDialog` | `_ReportAutoFillDialog` |
| `lib/widgets/house_work_reports_screen.dart:776` | `_HouseWorkReportsScreenState._pickMonthYear` | `showDialog` | `_PeriodPickerDialog` |
| `lib/widgets/house_work_reports_screen.dart:1267` | `_HouseWorkReportsScreenState._showCatalogPicker` | `showModalBottomSheet` | `_CatalogPickerSheet` |
| `lib/widgets/house_works_screen.dart:351` | `_HouseWorksScreenState._autoFill` | `showDialog` | `_AutoFillConfirmDialog` |
| `lib/widgets/house_works_screen.dart:808` | `_HouseWorksScreenState._showCatalogPicker` | `showModalBottomSheet` | `_CatalogPicker` |
| `lib/widgets/import_preview_manager.dart:430` | `_ImportPreviewManagerState._showMobileDetailSheet` | `showModalBottomSheet` | `_PreviewDetailPanel` |
| `lib/widgets/incident_ai_reply.dart:148` | `_IncidentAiReplyButtonState._open` | `showModalBottomSheet` | `_IncidentAiReplySheet` |
| `lib/widgets/incident_ai_reply.dart:167` | `_IncidentAiReplyButtonState._open` | `showDialog` | — |
| `lib/widgets/incident_print_sheet.dart:53` | `showIncidentPrintSheet` | `showModalBottomSheet` | — |
| `lib/widgets/incident_type_picker.dart:40` | `IncidentTypePicker.show` | `showModalBottomSheet` | `IncidentTypePicker` |
| `lib/widgets/incident_type_picker.dart:552` | `_IncidentTypePickerState._askCustom` | `showDialog` | — |
| `lib/widgets/ios_ui.dart:1109` | `showIosConfirmDialog` | `showDialog` | `IosSquircleIcon` |
| `lib/widgets/legal_case_sheet.dart:37` | `showLegalCaseSheet` | `showModalBottomSheet` | `LegalCaseSheet` |
| `lib/widgets/legal_case_sheet.dart:507` | `_LegalCaseSheetState._pickDate` | `showDatePicker` | — |
| `lib/widgets/legal_case_sheet.dart:672` | `_LegalCaseSheetState._confirmStartNewCycle` | `showDialog` | — |
| `lib/widgets/legal_case_sheet.dart:888` | `_LegalCaseSheetState._confirmDeleteDecisionFile` | `showDialog` | — |
| `lib/widgets/logout_confirm.dart:14` | `confirmLogout` | `showDialog` | `_LogoutConfirmDialog` |
| `lib/widgets/month_year_picker_dialog.dart:54` | `showMonthYearPickerDialog` | `showDialog` | `_MonthYearPickerDialog` |
| `lib/widgets/native_update_panel.dart:43` | `downloadAndroidApk` | `showDialog` | — |
| `lib/widgets/native_update_panel.dart:151` | `NativeUpdatePanel.build` | `showDialog` | `_InstallDialog` |
| `lib/widgets/payment_document_actions.dart:166` | `showDocumentActions` | `showModalBottomSheet` | `_DocumentActionsSheet` |
| `lib/widgets/pending_conflict_dialog.dart:101` | `retryWithConflictReview` | `showDialog` | — |
| `lib/widgets/pending_conflict_dialog.dart:180` | `retryOutboxWithReview` | `showDialog` | — |
| `lib/widgets/pulse_assistant_composer.dart:175` | `_PulseAssistantComposerState._pickSource` | `showModalBottomSheet` | — |
| `lib/widgets/pulse_voice_input.dart:112` | `_PulseVoiceInputState._input` | `showDialog` | — |
| `lib/widgets/receipt_reconcile_sheet.dart:25` | `confirmReceiptUndo` | `showDialog` | — |
| `lib/widgets/receipt_reconcile_sheet.dart:315` | `showReceiptReconcileSheet` | `showModalBottomSheet` | `ReceiptReconcileSheet` |
| `lib/widgets/receipt_reconcile_sheet.dart:1004` | `_ReceiptReconcileSheetState._addServiceRowDialog` | `showModalBottomSheet` | — |
| `lib/widgets/receipt_reconcile_sheet.dart:3413` | `_ReconcileDateFieldState._pickDate` | `showDatePicker` | — |
| `lib/widgets/resident_form_sheet.dart:23` | `showResidentFormSheet` | `showModalBottomSheet` | `ResidentFormSheet` |
| `lib/widgets/resident_form_sheet.dart:377` | `_ResidentFormSheetState._pickPromiseDate` | `showDatePicker` | — |
| `lib/widgets/resident_form_sheet.dart:1502` | `_showSearchablePickerSheet` | `showModalBottomSheet` | `_SearchablePickerSheet` |
| `lib/widgets/select_with_custom_input.dart:412` | `_SelectWithCustomInputState._openPicker` | `showModalBottomSheet` | `_ValuePickerSheet` |
| `lib/widgets/select_with_custom_input.dart:758` | `_GisValueFieldState._pickDate` | `showDatePicker` | — |
| `lib/widgets/select_with_custom_input.dart:789` | `_GisValueFieldState._pickYear` | `showDialog` | — |
| `lib/widgets/skipped_charges_report.dart:11` | `showSkippedCharges` | `showDialog` | `_SkippedChargesDialog` |
| `lib/widgets/sync_center_sheet.dart:22` | `showSyncCenterSheet` | `showModalBottomSheet` | `SyncCenterSheet` |
| `lib/widgets/sync_center_sheet.dart:114` | `_SyncCenterSheetState._deleteOutboxItem` | `showDialog` | — |
| `lib/widgets/sync_center_sheet.dart:146` | `_SyncCenterSheetState._deleteOutboxItem` | `showDialog` | `IosSquircleIcon` |
| `lib/widgets/sync_center_sheet.dart:229` | `_SyncCenterSheetState._deletePendingChange` | `showDialog` | — |
| `lib/widgets/web_update_panel.dart:18` | `WebUpdatePanel._confirm` | `showDialog` | — |
| `lib/widgets/websocket_diagnostics_sheet.dart:24` | `showWebSocketDiagnosticsSheet` | `showModalBottomSheet` | `WebSocketDiagnosticsSheet` |
| `lib/widgets/whatsapp_director_settings.dart:42` | `WhatsappDirectorSettings._open` | `showDialog` | `_DirectorDialog` |
| `lib/widgets/whatsapp_groups_widgets.dart:30` | `confirmWhatsappGroupPulse` | `showDialog` | `_WhatsappGroupPulseDialog` |
| `lib/widgets/whatsapp_payment_preview.dart:191` | `confirmWhatsappPayment` | `showDialog` | `_ScheduleNote`, `_PaymentTotals` |
| `lib/widgets/whatsapp_subscription_link.dart:84` | `_WhatsappSubscriptionLinkState._open` | `showDialog` | `_SubscriptionDialog` |
| `lib/widgets/work_location_result.dart:15` | `showWorkLocation` | `showModalBottomSheet` | `WorkLocationResult` |

### widgets/boiler_house

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/widgets/boiler_house/boiler_house_detail_sheet.dart:73` | `showBoilerHouseDetailSheet` | `showModalBottomSheet` | `BoilerHouseDetailSheet` |
| `lib/widgets/boiler_house/digital_twin/ios_telemetry_trend_sheet.dart:40` | `showIosTelemetryTrendSheet` | `showModalBottomSheet` | `IosTelemetryTrendSheet` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:29` | `showTelemetrySettingsSheet` | `showModalBottomSheet` | `TelemetrySettingsSheet` |
| `lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:224` | `_TwinEfficiencyTabState._pickCustomRange` | `showDateRangePicker` | — |
| `lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:277` | `_TwinEfficiencyTabState._openBenchmarksDialog` | `showDialog` | `_BenchmarksEditorDialog` |
| `lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:132` | `_TwinMaintenanceTabState._handleCompleteTask` | `showDialog` | `_CompleteMaintenanceDialog` |
| `lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:177` | `_TwinMaintenanceTabState._openCreateTaskDialog` | `showDialog` | `_CreateMaintenanceTaskDialog` |
| `lib/widgets/boiler_house/digital_twin/twin_object_detail_dialog.dart:36` | `showTwinObjectDetailDialog` | `showGeneralDialog` | `TwinObjectDetailView` |

### widgets/equipment

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/widgets/equipment/component_replace_dialog.dart:23` | `showComponentReplaceDialog` | `showDialog` | `_ComponentReplaceDialog` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:35` | `showEquipmentUnitDetailSheet` | `showModalBottomSheet` | `EquipmentUnitDetailSheet` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:55` | `showCreateEquipmentUnitDialog` | `showDialog` | `_CreateEquipmentUnitDialog` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:207` | `_EquipmentUnitDetailSheetState._uploadDocument` | `showDialog` | — |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:295` | `_EquipmentUnitDetailSheetState._openComponentForm` | `showDialog` | `_ComponentFormDialog` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:330` | `_EquipmentUnitDetailSheetState._editUnitPassport` | `showDialog` | `_EditUnitPassportDialog` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:341` | `_EquipmentUnitDetailSheetState._deleteUnit` | `showDialog` | — |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:1069` | `_EquipmentUnitDetailSheetState._buildSchematicTab` | `showDialog` | — |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:1484` | `_EquipmentUnitDetailSheetState._showPinQuickSheet` | `showModalBottomSheet` | — |
| `lib/widgets/equipment/incident_equipment_defect_picker.dart:273` | `_IncidentEquipmentDefectPickerState._addCustomPartDialog` | `showDialog` | — |
| `lib/widgets/equipment/incident_equipment_defects_card.dart:99` | `_IncidentEquipmentDefectsCardState._markDefectRepaired` | `showDialog` | — |

### widgets/heating_network

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/widgets/heating_network/network_editor_overlay.dart:2350` | `showNetworkDrawingHelpSheet` | `showModalBottomSheet` | `_NetworkDrawingHelpSheet` |
| `lib/widgets/heating_network/network_node_sheet.dart:234` | `_NetworkNodeSheetState._pickLastServiceDate` | `showDatePicker` | — |
| `lib/widgets/heating_network/network_node_sheet.dart:367` | `_NetworkNodeSheetState._showAbrisDialog` | `showDialog` | — |
| `lib/widgets/heating_network/network_node_sheet.dart:546` | `_NetworkNodeSheetState._showValveDialog` | `showDialog` | — |
| `lib/widgets/heating_network/pipe_segment_sheet.dart:485` | `_PipeSegmentSheetState._showCrossingDialog` | `showDialog` | — |
| `lib/widgets/heating_network/pipe_segment_sheet.dart:577` | `_PipeSegmentSheetState._showAddInspectionDialog` | `showDialog` | `_AddInspectionDialog` |
| `lib/widgets/heating_network/pipe_segment_sheet.dart:847` | `_PipeSegmentSheetState._showPipeYearPicker` | `showDialog` | — |
| `lib/widgets/heating_network/pipe_segment_sheet.dart:3082` | `_AddInspectionDialogState._pickInspectionDate` | `showDatePicker` | — |
| `lib/widgets/heating_network/segment_end_node_picker.dart:84` | `showSegmentEndNodePicker` | `showModalBottomSheet` | `SegmentEndNodePickerSheet` |

### widgets/house_detail

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/widgets/house_detail/house_detail_sheet.dart:49` | `showHouseDetailSheet` | `showModalBottomSheet` | `_HouseDetailSheet` |
| `lib/widgets/house_detail/house_detail_sheet.dart:164` | `_HouseDetailSheetState._confirmAndToggleOffBalance` | `showDialog` | — |
| `lib/widgets/house_detail/house_detail_sheet.dart:339` | `_HouseDetailSheetState._handleCreateIncident` | `showDialog` | `HouseIncidentFormDialog` |
| `lib/widgets/house_detail/house_detail_sheet.dart:372` | `_HouseDetailSheetState._openSource` | `showModalBottomSheet` | `_HouseDetailSheet` |
| `lib/widgets/house_detail/house_incidents_pdf_sheet.dart:31` | `showHouseIncidentsPdfSheet` | `showModalBottomSheet` | `_HouseIncidentsPdfSheet` |
| `lib/widgets/house_detail/house_media_docs.dart:64` | `_HousePhotosCardState._pickAndUpload` | `showModalBottomSheet` | `IosSheetHeader`, `IosGroupedSection` |
| `lib/widgets/house_detail/house_media_docs.dart:585` | `showHouseDocumentsSheet` | `showModalBottomSheet` | `_HouseDocumentsSheet` |
| `lib/widgets/house_detail/house_media_docs.dart:1358` | `_HouseDocumentsSheetState._showDocumentPreviewDialog` | `showDialog` | — |

### widgets/incident_detail

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/widgets/incident_detail/appeal_brief_button.dart:89` | `_AppealBriefButtonState._generate` | `showDialog` | — |
| `lib/widgets/incident_detail/chat_attachment_picker.dart:36` | `ChatAttachmentButton._pick` | `showModalBottomSheet` | `_AttachmentSourceSheet` |
| `lib/widgets/incident_detail/chat_attachment_picker.dart:48` | `ChatAttachmentButton._pick` | `showDialog` | `_RecordVoice` |
| `lib/widgets/incident_detail/chat_player.dart:23` | `showChatPlayer` | `showDialog` | — |
| `lib/widgets/incident_detail/gis_appeal_card.dart:417` | `_GisAppealCardState._confirmLoss` | `showDialog` | — |
| `lib/widgets/incident_detail/gis_pretrial_confirmation.dart:22` | `showGisPretrialConfirmation` | `showDialog` | `_GisPretrialConfirmationDialog` |
| `lib/widgets/incident_detail/gis_pretrial_confirmation.dart:394` | `_GisPretrialConfirmationDialogState.build` | `showDatePicker` | — |
| `lib/widgets/incident_detail/gis_pretrial_panel.dart:257` | `GisPretrialPanel._pickAccount` | `showDialog` | `_AccountDialog` |
| `lib/widgets/incident_detail/gis_pretrial_panel.dart:292` | `GisPretrialPanel._pickDate` | `showDatePicker` | — |
| `lib/widgets/incident_detail/incident_attachments_card.dart:218` | `_IncidentAttachmentsCardState._remove` | `showDialog` | — |
| `lib/widgets/incident_detail/incident_chat_card.dart:1427` | `_IncidentChatCardState._showMessageActions` | `showModalBottomSheet` | — |
| `lib/widgets/incident_detail/incident_chat_card.dart:1841` | `_IncidentChatCardState._openUserProfile` | `showModalBottomSheet` | `UserProfileSheet` |
| `lib/widgets/incident_detail/incident_header_card.dart:93` | `IncidentHeaderCard.build.showUserProfile` | `showModalBottomSheet` | `UserProfileSheet` |
| `lib/widgets/incident_detail/incident_photos_card.dart:61` | `_IncidentPhotosCardState._pickAndUpload` | `showModalBottomSheet` | `IosSheetHeader`, `IosGroupedSection` |
| `lib/widgets/incident_detail/incident_whatsapp.dart:89` | `IncidentWhatsappButton.build` | `showModalBottomSheet` | `_Panel` |
| `lib/widgets/incident_detail/incident_whatsapp.dart:163` | `_PanelState._confirm` | `showDialog` | — |
| `lib/widgets/incident_detail/whatsapp_delivery_badge.dart:121` | `WhatsappDeliveryBadge.build` | `showDialog` | — |

### widgets/meters

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/widgets/meters/meter_form_sheet.dart:64` | `showMeterFormSheet` | `showModalBottomSheet` | `MeterFormSheet` |
| `lib/widgets/meters/meter_form_sheet.dart:665` | `_MeterFormSheetState._pickDate` | `showDatePicker` | — |
| `lib/widgets/meters/meter_form_sheet.dart:682` | `_MeterFormSheetState._pickAccountDialog` | `showDialog` | — |
| `lib/widgets/meters/meter_gis_exchange_sheet.dart:37` | `showMeterGisExchangeSheet` | `showModalBottomSheet` | `MeterGisExchangeSheet` |
| `lib/widgets/meters/meter_help_sheet.dart:184` | `showMeterHelpSheet` | `showDialog` | `MeterHelpSheet` |
| `lib/widgets/meters/meter_help_sheet.dart:203` | `showMeterHelpSheet` | `showModalBottomSheet` | `MeterHelpSheet` |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart:27` | `showQuickCreateMeterSheet` | `showModalBottomSheet` | `_QuickCreateMeterSheet` |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart:302` | `_QuickCreateMeterSheetState.build` | `showDatePicker` | — |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart:353` | `_QuickCreateMeterSheetState.build` | `showDatePicker` | — |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart:482` | `showVerifyMeterDialog` | `showDialog` | `_VerifyMeterDialog` |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart:921` | `_VerifyMeterDialogState.build` | `showDatePicker` | — |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart:1141` | `showReplaceMeterDialog` | `showDialog` | `_ReplaceMeterDialog` |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart:1704` | `_ReplaceMeterDialogState.build` | `showDatePicker` | — |
| `lib/widgets/meters/meter_reading_sheet.dart:35` | `showMeterReadingSheet` | `showModalBottomSheet` | `MeterReadingSheet` |
| `lib/widgets/meters/meter_reading_sheet.dart:332` | `_MeterReadingSheetState._pickDate` | `showDatePicker` | — |
| `lib/widgets/meters/meter_settings_dialog.dart:16` | `showMeterSettingsDialog` | `showDialog` | `_MeterSettingsDialog` |

### widgets/pulse_query

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/widgets/pulse_query/result_actions.dart:112` | `_QueryActionsState._save` | `showDialog` | — |

### widgets/pulse_search

| Вызов | Контекст | Функция | Классы внутри выражения |
| --- | --- | --- | --- |
| `lib/widgets/pulse_search/panels.dart:62` | `_PanelState._edit` | `showDialog` | `_SaveDialog` |
| `lib/widgets/pulse_search/panels.dart:110` | `_PanelState._schedule` | `showDialog` | `_ScheduleDialog` |
| `lib/widgets/pulse_search/panels.dart:588` | `_ScheduleDialogState.build` | `showTimePicker` | — |
| `lib/widgets/pulse_search/results.dart:73` | `_ResultsState._save` | `showDialog` | `_SaveDialog` |
| `lib/widgets/pulse_search/results.dart:133` | `_ResultsState._drill` | `showModalBottomSheet` | — |
| `lib/widgets/pulse_search/workspace.dart:256` | `_confirm` | `showDialog` | — |

## Дополнительные классы форм, диалогов и панелей

Здесь классы с окончаниями Dialog, Form, Picker, Sheet, Overlay, Viewer, Popover и виджеты в начале выражений показа. Классы, уже попавшие в [каталог экранов](01_navigation_screens.md), повторно не указаны.

### finance/activity

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_YearPicker` | `lib/finance/activity/preparation.dart:49` | `lib/finance/activity/preparation.dart:205` `_PreparationState.build` |

### finance/advances

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_Lines` | `lib/finance/advances/bank_editor.dart:548` | `lib/finance/advances/bank_editor.dart:116` `_EditorState._pick` |
| `_Compare` | `lib/finance/advances/forms.dart:458` | `lib/finance/advances/forms.dart:200` `_FormsSectionState._revise` |
| `_ActionDialog` | `lib/finance/advances/records_detail.dart:367` | `lib/finance/advances/records_detail.dart:50` `_RecordDetailState._act` |

### finance/annual

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_ConflictDialog` | `lib/finance/annual/conflicts.dart:99` | `lib/finance/annual/screens.dart:347` `_ArchiveState._resolve` |

### finance/bank

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_CheckForm` | `lib/finance/bank/statement.dart:547` | `lib/finance/bank/statement.dart:323` `_DayCheckState._save` |

### finance/journal

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `JournalHeading` | `lib/finance/journal/journal_ui.dart:57` | `lib/finance/journal/accounts.dart:316` `_DirectoryState.build`<br>`lib/finance/journal/accounts.dart:1434` `_PeriodEditState._transfer`<br>`lib/finance/journal/accounts.dart:1499` `_PeriodEditState.inputs`<br>`lib/finance/journal/accounts.dart:1684` `_ProofUploadState.inputs`<br>`lib/finance/journal/bank_requisites.dart:61` `_BankRequisitesState.build`<br>`lib/finance/journal/entry.dart:138` `_EntryPageState.content`<br>`lib/finance/journal/filters.dart:321` `_FiltersState.build`<br>`lib/finance/journal/filters.dart:331` `_FiltersState.build`<br>`lib/finance/journal/filters.dart:342` `_FiltersState.build`<br>`lib/finance/journal/filters.dart:349` `_FiltersState.build`<br>`lib/finance/journal/forms.dart:552` `_EditState._page`<br>`lib/finance/journal/forms.dart:956` `_JournalFormState.inputs`<br>`lib/finance/journal/forms.dart:1018` `_JournalFormState.inputs`<br>`lib/finance/journal/forms.dart:1099` `_JournalFormState.inputs`<br>`lib/finance/journal/forms.dart:1133` `_JournalFormState.inputs`<br>`lib/finance/journal/journal_ui.dart:164` `JournalHelp.build`<br>`lib/finance/journal/operations.dart:378` `_OperationsState.operations`<br>`lib/finance/journal/operations.dart:384` `_OperationsState.operations`<br>`lib/finance/journal/screens.dart:375` `_Section.build` |
| `_ResultDialog` | `lib/finance/journal/screens.dart:466` | `lib/finance/journal/screens.dart:264` `_ReadState.checkResult` |

### finance/purchases

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_Completion` | `lib/finance/purchases/incident_block.dart:511` | `lib/finance/purchases/incident_block.dart:501` `reviewIncidentPurchases` |
| `PurchaseHeading` | `lib/finance/purchases/presentation.dart:4` | `lib/finance/advances/case_screen.dart:474` `AdvanceCaseSummary.build`<br>`lib/finance/advances/case_screen.dart:649` `_AdvanceArchiveState._transition`<br>`lib/finance/advances/expense_rows.dart:360` `_Rows._review`<br>`lib/finance/advances/expense_rows.dart:406` `_Rows._refund`<br>`lib/finance/advances/hub.dart:465` `_WorkspaceState._menu`<br>`lib/finance/advances/hub.dart:595` `_WorkspaceState._content`<br>`lib/finance/purchases/documents.dart:361` `_PurchaseDocumentsState._content`<br>`lib/finance/purchases/documents.dart:965` `_UploadState._documentFields`<br>`lib/finance/purchases/documents.dart:1050` `_UploadState._documentFields`<br>`lib/finance/purchases/incident_block.dart:291` `_OrdersCardState._card`<br>`lib/finance/purchases/screens.dart:139` `PurchaseSettingsScreen.build`<br>`lib/finance/purchases/widgets.dart:48` `_Section.build` |

### finance/receipts

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_BankProofForm` | `lib/finance/receipts/bank_proof.dart:112` | `lib/finance/receipts/bank_proof.dart:67` `_BankProofCard.build` |
| `_ConfirmReversal` | `lib/finance/receipts/payment_reversal.dart:95` | `lib/finance/receipts/payment_reversal.dart:64` `confirmPaymentReversal` |
| `PaymentSourcePicker` | `lib/finance/receipts/payment_sources.dart:215` | `lib/screens/cashier_detail/cashier_operation_panel.dart:1452` `_CashierOperationPanelState._buildPayForm` |
| `_DirectionForm` | `lib/finance/receipts/payments.dart:822` | `lib/finance/receipts/payments.dart:486` `_PaymentDetail.build` |

### finance/tasks

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_TaskDialog` | `lib/finance/tasks/forms.dart:55` | `lib/finance/tasks/forms.dart:171` `_LookupState.build`<br>`lib/finance/tasks/schedule.dart:120` `_ScheduleState.build`<br>`lib/finance/tasks/screens.dart:407` `_DeskState._dialog` |

### management_registry

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_GisDialog` | `lib/management_registry/gis_manual_dialog.dart:56` | `lib/management_registry/gis_manual_dialog.dart:31` `showGisManualDialog` |
| `_PlacementDialog` | `lib/management_registry/gis_placement_dialog.dart:53` | `lib/management_registry/gis_placement_dialog.dart:36` `showGisPlacementDialog` |
| `_MergeDialog` | `lib/management_registry/house_merge_dialog.dart:201` | `lib/management_registry/house_merge_dialog.dart:32` `showHouseMergeDialog` |
| `_LinkDialog` | `lib/management_registry/map_link_dialog.dart:158` | `lib/management_registry/map_link_dialog.dart:120` `_presentRegistryLink` |
| `_RegistryCityPicker` | `lib/management_registry/registry_city.dart:89` | `lib/management_registry/management_registry_screen.dart:355` `_WorkspaceState._chooseCity` |
| `_DecisionForm` | `lib/management_registry/registry_edits.dart:41` | `lib/management_registry/registry_edits.dart:30` `_editHouse` |
| `_CompanyPicker` | `lib/management_registry/registry_edits.dart:1055` | `lib/management_registry/registry_edits.dart:430` `_DecisionFormState.choose`<br>`lib/management_registry/registry_edits.dart:1630` `_companyAction` |
| `_FilterDialog` | `lib/management_registry/registry_map_filter.dart:86` | `lib/management_registry/registry_map_filter.dart:72` `RegistryPointFilterButton.build` |
| `_SubscriptionForm` | `lib/management_registry/registry_monitor.dart:794` | `lib/management_registry/registry_monitor.dart:790` `_SubscriptionSettings.build` |
| `_FeedbackForm` | `lib/management_registry/registry_monitor.dart:1143` | `lib/management_registry/registry_monitor.dart:1137` `_sendFeedback` |

### screens

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_AccountExtraServicesSheet` | `lib/screens/account_form_screen.dart:2065` | `lib/screens/account_form_screen.dart:1137` `_AccountFormScreenState._openExtraServices` |
| `_BulkHousePicker` | `lib/screens/accounts_mass_screen.dart:2203` | `lib/screens/accounts_mass_screen.dart:1640` `_AccountsMassScreenState._buildDefaultHousePicker` |
| `_AnnouncementViewsSheet` | `lib/screens/announcements_management_screen.dart:573` | `lib/screens/announcements_management_screen.dart:207` `_AnnouncementsManagementScreenState._showViews` |
| `_PeriodDetailSheet` | `lib/screens/archives_screen.dart:330` | `lib/screens/archives_screen.dart:321` `_ArchivesScreenState._showPeriodDetails` |
| `_AccountPickerDialog` | `lib/screens/debt_notices_screen.dart:2492` | `lib/screens/debt_notices_screen.dart:2450` `_DebtNoticesScreenState._pickAccount` |
| `_MassSendAnnouncementsDialog` | `lib/screens/debt_notices_screen.dart:2711` | `lib/screens/debt_notices_screen.dart:2099` `_DebtNoticesScreenState._openMassSendAnnouncementsDialog` |
| `_SubscribersSheet` | `lib/screens/extra_services_screen.dart:613` | `lib/screens/extra_services_screen.dart:605` `_ExtraServicesScreenState._showSubscribers` |
| `_ExecutorDialog` | `lib/screens/gis_executors_screen.dart:351` | `lib/screens/gis_executors_screen.dart:347` `GisExecutorsScreen._edit` |
| `_EntranceDialog` | `lib/screens/house_structure_screen.dart:1060` | `lib/screens/house_structure_screen.dart:908` `_HouseStructureScreenState._editEntrance`<br>`lib/screens/house_structure_screen.dart:938` `_HouseStructureScreenState._duplicateEntrance` |
| `_LiftDialog` | `lib/screens/house_structure_screen.dart:1427` | `lib/screens/house_structure_screen.dart:973` `_HouseStructureScreenState._editLift`<br>`lib/screens/house_structure_screen.dart:1003` `_HouseStructureScreenState._duplicateLift` |
| `_OrgRequisitesFormDialog` | `lib/screens/org_requisites_screen.dart:892` | `lib/screens/org_requisites_screen.dart:111` `_OrgRequisitesScreenState._openForm` |
| `_RecalcReasonDialog` | `lib/screens/pd_extra_screen.dart:1075` | `lib/screens/pd_extra_screen.dart:621` `_PdExtraScreenState._editReason` |
| `_PermissionAuditSheet` | `lib/screens/permission_editor_screen.dart:1105` | `lib/screens/permission_editor_screen.dart:447` `_PermissionEditorScreenState._showAuditLog` |
| `OrgPeriodShiftDialog` | `lib/screens/receipt_diagnostics_screen.dart:1067` | `lib/screens/receipt_diagnostics_screen.dart:356` `_ReceiptDiagnosticsScreenState._openOrgPeriodShiftDialog` |
| `_HousePickerSheet` | `lib/screens/receipt_generation_screen.dart:1752` | `lib/screens/receipt_generation_screen.dart:652` `_ReceiptGenerationScreenState._showHouseSearch` |
| `_ConfirmGrant` | `lib/screens/registry_access_screen.dart:820` | `lib/screens/registry_access_screen.dart:173` `_RegistryAccessState._save` |
| `_WhatsappQrSheet` | `lib/screens/whatsapp_broadcast_screen.dart:7984` | `lib/screens/whatsapp_broadcast_screen.dart:1061` `_WhatsappBroadcastScreenState._openQrConnectSheet` |
| `_WhatsappComposerSheet` | `lib/screens/whatsapp_broadcast_screen.dart:8469` | `lib/screens/whatsapp_broadcast_screen.dart:2301` `_WhatsappBroadcastScreenState._openComposerForMonthlyMissing`<br>`lib/screens/whatsapp_broadcast_screen.dart:2375` `_WhatsappBroadcastScreenState._openComposer` |
| `_WhatsappCampaignDetailSheet` | `lib/screens/whatsapp_broadcast_screen.dart:11393` | `lib/screens/whatsapp_broadcast_screen.dart:2547` `_WhatsappBroadcastScreenState._openCampaignDetailSheet`<br>`lib/screens/whatsapp_broadcast_screen.dart:7781` `_WhatsappBroadcastScreenState._buildMonthlyAccountCard` |
| `_WhatsappProxySheet` | `lib/screens/whatsapp_broadcast_screen.dart:12232` | `lib/screens/whatsapp_broadcast_screen.dart:1077` `_WhatsappBroadcastScreenState._openProxySettingsSheet` |
| `WhatsappDialogChatSheet` | `lib/screens/whatsapp_dialog_chat_sheet.dart:27` | `lib/screens/whatsapp_broadcast_screen.dart:416` `_WhatsappBroadcastScreenState._openConversationFromReview`<br>`lib/screens/whatsapp_broadcast_screen.dart:773` `_WhatsappBroadcastScreenState._openDialogChat` |

### screens/cashier_detail

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `CashierReceiptDialog` | `lib/screens/cashier_detail/cashier_receipt_dialog.dart:34` | `lib/finance/receipts/payments.dart:508` `_PaymentDetail.build`<br>`lib/screens/cashier_detail/cashier_detail_screen.dart:719` `_CashierDetailScreenState._openReceiptDialog` |

### screens/qr_payments

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_CredentialsForm` | `lib/screens/qr_payments/sber_connection_screen.dart:515` | `lib/screens/qr_payments/sber_connection_screen.dart:256` `_ConnectionState.build` |

### screens/reports

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `ReportScopePicker` | `lib/screens/reports/report_scope.dart:76` | `lib/screens/reports/custom_report_screen.dart:581` `_CustomReportScreenState._buildConfigurator`<br>`lib/screens/reports/payments_register_screen.dart:1379` `_PaymentsRegisterScreenState._buildFilterDock`<br>`lib/screens/reports_screen.dart:472` `_ReportsScreenState._buildFilters` |
| `_ObjectSheet` | `lib/screens/reports/report_scope.dart:215` | `lib/screens/reports/report_scope.dart:100` `ReportScopePicker._select` |
| `AgingBucketPaymentsSheet` | `lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:61` | `lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:37` `showAgingBucketPaymentsSheet` |

### widgets

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_AccountExtraPhoneEditorDialog` | `lib/widgets/account_phone_dialog.dart:52` | `lib/widgets/account_phone_dialog.dart:44` `showAccountExtraPhoneEditorDialog` |
| `_AccountPhoneDialog` | `lib/widgets/account_phone_dialog.dart:620` | `lib/widgets/account_phone_dialog.dart:611` `showAccountPhoneDialog` |
| `PulseAddressDialog` | `lib/widgets/address_matcher_pulse.dart:25` | `lib/screens/address_compare_screen.dart:2595` `_AddressCompareScreenState._openPulseCheck` |
| `_ConfirmPulseAddressDialog` | `lib/widgets/address_matcher_pulse.dart:945` | `lib/widgets/address_matcher_pulse.dart:937` `confirmPulseAddress` |
| `AlgorithmSettingsSheet` | `lib/widgets/address_matcher_setup_widgets.dart:1134` | `lib/screens/address_compare_screen.dart:2503` `_AddressCompareScreenState._openSettingsSheet` |
| `_AiDataConsentDialog` | `lib/widgets/ai_data_consent_dialog.dart:38` | `lib/widgets/ai_data_consent_dialog.dart:27` `showAiDataConsentDialog` |
| `_AiReportSheet` | `lib/widgets/ai_report_sheet.dart:108` | `lib/widgets/ai_report_sheet.dart:48` `showAiReport`<br>`lib/widgets/ai_report_sheet.dart:83` `showDirectPulse`<br>`lib/widgets/ai_report_sheet.dart:357` `_AiReportSheetState._suggestion` |
| `BoilerHouseFormDialog` | `lib/widgets/boiler_house_form_dialog.dart:28` | `lib/screens/map_screen.dart:2136` `MapScreenState._saveBuilding`<br>`lib/screens/map_screen.dart:3240` `MapScreenState._onMapLongPress`<br>`lib/screens/map_screen.dart:8200` `MapScreenState._editBoilerHouse` |
| `_ChargeBreakdownDialog` | `lib/widgets/charge_breakdown.dart:176` | `lib/widgets/charge_breakdown.dart:168` `showChargeBreakdown` |
| `_ChatReportDialog` | `lib/widgets/chat_report_dialog.dart:16` | `lib/widgets/chat_report_dialog.dart:12` `showChatReportDialog` |
| `_ControlledDialog` | `lib/widgets/controlled_dialog.dart:14` | `lib/widgets/controlled_dialog.dart:10` `showControlledDialog` |
| `CreateUserSheet` | `lib/widgets/create_user_sheet.dart:744` | `lib/widgets/create_user_sheet.dart:740` `showCreateUserSheet` |
| `EditUserSheet` | `lib/widgets/create_user_sheet.dart:1042` | `lib/widgets/create_user_sheet.dart:1038` `showEditUserSheet` |
| `AdminChangePasswordSheet` | `lib/widgets/create_user_sheet.dart:1519` | `lib/widgets/create_user_sheet.dart:1511` `showAdminChangePasswordSheet` |
| `DebtBackfillDialog` | `lib/widgets/debt_backfill_dialog.dart:72` | `lib/widgets/debt_backfill_dialog.dart:58` `showDebtBackfillDialog` |
| `_DocumentHouseSheet` | `lib/widgets/document_house_options.dart:231` | `lib/widgets/document_house_options.dart:222` `pickDocumentHouse` |
| `_SaveProfileDialog` | `lib/widgets/field_update_policy_card.dart:580` | `lib/widgets/field_update_policy_card.dart:66` `FieldUpdatePolicyCard._promptSaveProfile` |
| `_ComponentsDialog` | `lib/widgets/gis_pd_components.dart:75` | `lib/widgets/gis_pd_components.dart:32` `configureGisPdComponents` |
| `_HouseDocumentUploadDialog` | `lib/widgets/house_document_upload_dialog.dart:66` | `lib/widgets/house_document_upload_dialog.dart:59` `showHouseDocumentUploadDialog` |
| `HouseFootprintDialog` | `lib/widgets/house_footprint_dialog.dart:13` | `lib/screens/map_screen.dart:490` `MapScreenState.showHouseFootprintDialog` |
| `HouseFormDialog` | `lib/widgets/house_form_dialog.dart:43` | `lib/screens/address_book_screen.dart:650` `_AddressBookScreenState._openAddDialog`<br>`lib/screens/address_book_screen.dart:670` `_AddressBookScreenState._openEditDialog`<br>`lib/screens/map_screen.dart:1972` `MapScreenState._onFinishHouseBuilding`<br>`lib/screens/map_screen.dart:3262` `MapScreenState._onMapLongPress`<br>`lib/screens/map_screen.dart:8391` `MapScreenState._editLocation` |
| `HouseIncidentFormDialog` | `lib/widgets/house_incident_form_dialog.dart:30` | `lib/widgets/house_detail/house_detail_sheet.dart:341` `_HouseDetailSheetState._handleCreateIncident` |
| `HousePickerButton` | `lib/widgets/house_selection_dialog.dart:418` | `lib/screens/meters/meter_bulk_readings_screen.dart:1030` `_MeterBulkReadingsScreenState._buildToolbar`<br>`lib/screens/meters/meters_screen.dart:727` `_MetersScreenState._editFilters`<br>`lib/screens/meters/meters_screen.dart:886` `_MetersScreenState._buildFiltersBar`<br>`lib/screens/subsidies_screen.dart:697` `_SubsidiesScreenState._showMassAssignDialog`<br>`lib/widgets/meters/meter_form_sheet.dart:1602` `_MeterFormSheetState.build`<br>`lib/widgets/meters/meter_gis_exchange_sheet.dart:816` `_MeterGisExchangeSheetState._buildExportTab`<br>`lib/widgets/whatsapp_groups_widgets.dart:1081` `_WhatsappGroupSettingsSheetState.build` |
| `HouseSelectionDialog` | `lib/widgets/house_selection_dialog.dart:452` | `lib/widgets/house_form_dialog.dart:1492` `_HouseFormDialogState._selectFromDatabase`<br>`lib/widgets/house_selection_dialog.dart:66` `pickActiveHouse`<br>`lib/widgets/house_selection_dialog.dart:438` `HousePickerButton.build` |
| `HouseTypeIllustration` | `lib/widgets/house_type_illustration.dart:8` | `lib/screens/map_screen.dart:6087` `MapScreenState._buildHouseCallout`<br>`lib/screens/map_screen.dart:7492` `MapScreenState._buildLocationItem`<br>`lib/widgets/address_directory_row.dart:621` `AddressDirectoryRow.build`<br>`lib/widgets/address_directory_row.dart:702` `showAddressDetails` |
| `_PlanAutoFillDialog` | `lib/widgets/house_work_plans_screen.dart:924` | `lib/widgets/house_work_plans_screen.dart:351` `_HouseWorkPlansScreenState._autoFill` |
| `_MonthMultiDateDialog` | `lib/widgets/house_work_plans_screen.dart:1491` | `lib/widgets/house_work_plans_screen.dart:1150` `_PlanCardState._pickMonthDates` |
| `_CatalogPicker` | `lib/widgets/house_work_plans_screen.dart:1726` | `lib/widgets/house_work_plans_screen.dart:911` `_HouseWorkPlansScreenState._showCatalogPicker` |
| `_ReportAutoFillDialog` | `lib/widgets/house_work_reports_screen.dart:1313` | `lib/widgets/house_work_reports_screen.dart:413` `_HouseWorkReportsScreenState._autoFill` |
| `_PeriodPickerDialog` | `lib/widgets/house_work_reports_screen.dart:1398` | `lib/widgets/house_work_reports_screen.dart:778` `_HouseWorkReportsScreenState._pickMonthYear` |
| `_CatalogPickerSheet` | `lib/widgets/house_work_reports_screen.dart:1879` | `lib/widgets/house_work_reports_screen.dart:1276` `_HouseWorkReportsScreenState._showCatalogPicker` |
| `_AutoFillConfirmDialog` | `lib/widgets/house_works_screen.dart:830` | `lib/widgets/house_works_screen.dart:353` `_HouseWorksScreenState._autoFill` |
| `_CatalogPicker` | `lib/widgets/house_works_screen.dart:1205` | `lib/widgets/house_works_screen.dart:817` `_HouseWorksScreenState._showCatalogPicker` |
| `IncidentAiEnginePicker` | `lib/widgets/incident_ai_controls.dart:39` | `lib/screens/incident_ai_settings_screen.dart:258` `_SettingsState.build`<br>`lib/widgets/incident_ai_reply.dart:1434` `_IncidentAiReplySheetState._form` |
| `IncidentAiTonePicker` | `lib/widgets/incident_ai_controls.dart:91` | `lib/screens/incident_ai_settings_screen.dart:338` `_SettingsState.build`<br>`lib/widgets/incident_ai_reply.dart:1471` `_IncidentAiReplySheetState._form` |
| `IncidentAiLetterDialog` | `lib/widgets/incident_ai_letter.dart:83` | `lib/widgets/incident_ai_reply.dart:1305` `_IncidentAiReplySheetState._letterForm` |
| `_IncidentAiReplySheet` | `lib/widgets/incident_ai_reply.dart:275` | `lib/widgets/incident_ai_reply.dart:153` `_IncidentAiReplyButtonState._open` |
| `IncidentCardSettingsSheet` | `lib/widgets/incident_card_settings_sheet.dart:14` | `lib/screens/incident_list_screen.dart:327` `_IncidentListScreenState.build` |
| `IncidentFilterSheet` | `lib/widgets/incident_filter_sheet.dart:10` | `lib/screens/incident_list_screen.dart:349` `_IncidentListScreenState.build` |
| `_IncidentPrintSheet` | `lib/widgets/incident_print_sheet.dart:73` | `lib/widgets/incident_print_sheet.dart:47` `showIncidentPrintSheet` |
| `IncidentTypePicker` | `lib/widgets/incident_type_picker.dart:18` | `lib/widgets/incident_type_picker.dart:47` `IncidentTypePicker.show` |
| `IosSquircleIcon` | `lib/widgets/ios_ui.dart:17` | `lib/finance/finance_insights.dart:474` `_InsightsState.build`<br>`lib/finance/finance_links.dart:44` `FinanceLink.build`<br>`lib/finance/receipts/receipt_ui.dart:40` `ReceiptLabel.build`<br>`lib/finance/tasks/forms.dart:87` `_TaskDialog.build`<br>`lib/finance/tasks/obligations.dart:587` `_Heading.build`<br>`lib/finance/tasks/summary.dart:71` `_Summary.build`<br>`lib/finance/tasks/summary.dart:385` `_TaskCard.build`<br>`lib/finance/tasks/summary.dart:486` `_EmptyQueue.build`<br>`lib/screens/account_deletion_screen.dart:163` `_AccountDeletionScreenState.build`<br>`lib/screens/account_details_screen.dart:298` `_AccountDetailsScreenState._navTile`<br>`lib/screens/account_details_screen.dart:656` `_AccountDetailsScreenState._roomTile`<br>`lib/screens/account_details_screen.dart:706` `_AccountDetailsScreenState._basisTile`<br>`lib/screens/account_dossier_360_screen.dart:480` `_AccountDossier360ScreenState._buildHeroCard`<br>`lib/screens/account_form_screen.dart:1002` `_AccountFormScreenState._buildHouseBadge`<br>`lib/screens/account_form_screen.dart:1464` `_AccountFormScreenState._openPaymentHistory`<br>`lib/screens/account_form_screen.dart:1627` `_AccountFormScreenState._iconChip`<br>`lib/screens/account_gis_screen.dart:765` `_AccountGisScreenState.build`<br>`lib/screens/accounts_bulk_screen.dart:390` `_AccountsBulkScreenState.build`<br>`lib/screens/accounts_bulk_screen.dart:987` `_AccountsBulkScreenState._replaceSwitch`<br>`lib/screens/accounts_list_screen.dart:1567` `_AccountsListScreenState._buildAccountCardBody`<br>`lib/screens/accounts_list_screen.dart:1574` `_AccountsListScreenState._buildAccountCardBody`<br>`lib/screens/accounts_mass_screen.dart:540` `_AccountsMassScreenState._clear`<br>`lib/screens/accounts_mass_screen.dart:1128` `_AccountsMassScreenState._buildForceSwitch`<br>`lib/screens/accounts_mass_screen.dart:1163` `_AccountsMassScreenState._buildOrphansSwitch`<br>`lib/screens/accounts_mass_screen.dart:1544` `_AccountsMassScreenState._buildReplaceSwitch`<br>`lib/screens/action_log_list_screen.dart:932` `_ActionLogListScreenState._buildLogTile`<br>`lib/screens/activity_monitor_screen.dart:1040` `_ActivityMonitorScreenState._showResidentDetails`<br>`lib/screens/activity_monitor_screen.dart:1091` `_ActivityMonitorScreenState._showResidentDetails`<br>`lib/screens/activity_monitor_screen.dart:1439` `_ActivityMonitorScreenState._addPromise`<br>`lib/screens/add_server_screen.dart:175` `_AddServerScreenState.build`<br>`lib/screens/address_compare_screen.dart:2671` `_AddressCompareScreenState._openAiOrDaDataPicker`<br>`lib/screens/address_compare_screen.dart:2684` `_AddressCompareScreenState._openAiOrDaDataPicker`<br>`lib/screens/ai_analytics_screen.dart:236` `AiAnalyticsScreen.build`<br>`lib/screens/ai_analytics_screen.dart:315` `AiAnalyticsScreen.build`<br>`lib/screens/announcements_management_screen.dart:313` `_AnnouncementsManagementScreenState.build`<br>`lib/screens/announcements_management_screen.dart:448` `_AnnouncementsManagementScreenState._buildCard`<br>`lib/screens/archives_screen.dart:165` `_ArchivesScreenState._buildSummary`<br>`lib/screens/archives_screen.dart:227` `_ArchivesScreenState._buildPeriodCard`<br>`lib/screens/archives_screen.dart:566` `_PeriodDetailSheetState.build`<br>`lib/screens/backups_screen.dart:930` `_BackupsScreenState._fullDumpCard`<br>`lib/screens/backups_screen.dart:945` `_BackupsScreenState._fullDumpCard`<br>`lib/screens/backups_screen.dart:1090` `_BackupsScreenState._intro`<br>`lib/screens/backups_screen.dart:1152` `_BackupsScreenState._tile`<br>`lib/screens/backups_screen.dart:1187` `_BackupsScreenState._tile`<br>`lib/screens/backups_screen.dart:1302` `_BackupsScreenState._tile`<br>`lib/screens/backups_screen.dart:1351` `_BackupsScreenState._tile`<br>`lib/screens/benefits_screen.dart:370` `_BenefitsScreenState._card`<br>`lib/screens/billing_screen.dart:359` `_BillingScreenState._runMassCharge`<br>`lib/screens/billing_screen.dart:448` `_BillingScreenState._undoMassCharge`<br>`lib/screens/billing_screen.dart:561` `_BillingScreenState._closePeriod`<br>`lib/screens/billing_screen.dart:668` `_BillingScreenState._undoClosePeriod`<br>`lib/screens/billing_screen.dart:701` `_BillingScreenState._undoClosePeriod`<br>`lib/screens/billing_screen.dart:824` `_BillingScreenState._deleteSelectedPeriods`<br>`lib/screens/billing_screen.dart:1016` `_BillingScreenState._undoDebtBackfill`<br>`lib/screens/billing_screen.dart:1046` `_BillingScreenState._undoDebtBackfill`<br>`lib/screens/billing_screen.dart:1604` `_BillingScreenState._buildParamsCard`<br>`lib/screens/billing_screen.dart:1781` `_BillingScreenState._buildServicesCard`<br>`lib/screens/billing_screen.dart:1814` `_BillingScreenState._buildResultCard`<br>`lib/screens/billing_screen.dart:1929` `_BillingScreenState._buildBackfillResultCard`<br>`lib/screens/billing_screen.dart:1974` `_BillingScreenState._buildUndoBackfillResultCard`<br>`lib/screens/billing_screen.dart:2029` `_BillingScreenState._buildClosePeriodResultCard`<br>`lib/screens/billing_screen.dart:2074` `_BillingScreenState._buildUndoCloseResultCard`<br>`lib/screens/billing_screen.dart:2126` `_BillingScreenState._buildDeletePeriodsResultCard`<br>`lib/screens/billing_screen.dart:2170` `_BillingScreenState._buildUndoResultCard`<br>`lib/screens/billing_screen.dart:2209` `_BillingScreenState._buildErrorCard`<br>`lib/screens/billing_screen.dart:2682` `_BillingScreenState._selectLocation`<br>`lib/screens/billing_screen.dart:2710` `_BillingScreenState._selectLocation`<br>`lib/screens/boiler_digital_twin_screen.dart:624` `_BoilerDigitalTwinScreenState.build`<br>`lib/screens/boiler_digital_twin_screen.dart:1291` `_BoilerDigitalTwinScreenState._showScenarioSheet`<br>`lib/screens/boiler_digital_twin_screen.dart:1643` `_KpiGlassTile.build`<br>`lib/screens/boiler_digital_twin_screen.dart:1886` `_PipelineStripCard.build`<br>`lib/screens/boiler_digital_twin_screen.dart:1956` `_PipelineStripCard.build`<br>`lib/screens/boiler_houses_comparison_screen.dart:475` `_BoilerHousesComparisonScreenState.build`<br>`lib/screens/boiler_houses_comparison_screen.dart:556` `_BoilerHousesComparisonScreenState.build`<br>`lib/screens/boiler_houses_comparison_screen.dart:1546` `_SummaryKpiCard.build`<br>`lib/screens/cashier_detail/cashier_detail_screen.dart:1297` `_CashierDetailScreenState._buildMobileOverflowMenu.menuRow`<br>`lib/screens/cashier_detail/cashier_detail_screen.dart:2077` `_CashierDetailScreenState._buildPendingOutboxCard`<br>`lib/screens/cashier_detail/cashier_header_kpi.dart:939` `CashierHeaderKpi._residentCard`<br>`lib/screens/cashier_detail/cashier_meters_card.dart:287` `_CashierMetersCardState.build`<br>`lib/screens/cashier_detail/cashier_meters_card.dart:482` `_CashierMetersCardState._buildMeterRow`<br>`lib/screens/cashier_detail/cashier_operation_panel.dart:1202` `_CashierOperationPanelState.build`<br>`lib/screens/cashier_detail/cashier_receipt_dialog.dart:507` `_CashierReceiptDialogState.build`<br>`lib/screens/cashier_detail/cashier_receipt_dialog.dart:690` `_CashierReceiptDialogState._buildMobileDialog`<br>`lib/screens/cashier_detail/cashier_services_table.dart:122` `_CashierServicesTableState.build.content`<br>`lib/screens/cashier_detail/cashier_unified_history.dart:198` `_CashierUnifiedHistoryState.build.buildColumn`<br>`lib/screens/cashier_detail/cashier_unified_history.dart:336` `_CashierUnifiedHistoryState._buildHistoryCard`<br>`lib/screens/cashier_help_screen.dart:169` `CashierHelpScreen._intro`<br>`lib/screens/cashier_help_screen.dart:229` `CashierHelpScreen._section`<br>`lib/screens/debt_notices_screen.dart:893` `_DebtNoticesScreenState._buildGuideBanner`<br>`lib/screens/debt_notices_screen.dart:1225` `_DebtNoticesScreenState._buildCardHeader`<br>`lib/screens/debt_notices_screen.dart:1599` `_DebtNoticesScreenState._showDetailSheet`<br>`lib/screens/debt_notices_screen.dart:2061` `_DebtNoticesScreenState._openMassSendAnnouncementsDialog`<br>`lib/screens/debt_notices_screen.dart:2181` `_DebtNoticesScreenState._massCreate`<br>`lib/screens/debt_notices_screen.dart:2887` `_MassSendAnnouncementsDialogState.build`<br>`lib/screens/debt_recovery_guide_screen.dart:574` `_DebtRecoveryGuideScreenState._heroCard`<br>`lib/screens/debt_recovery_guide_screen.dart:667` `_DebtRecoveryGuideScreenState._section`<br>`lib/screens/digital_twin_pilot_kpi_screen.dart:393` `_DigitalTwinPilotKpiScreenState._buildHeaderCard`<br>`lib/screens/digital_twin_pilot_kpi_screen.dart:417` `_DigitalTwinPilotKpiScreenState._buildHeaderCard`<br>`lib/screens/digital_twin_pilot_kpi_screen.dart:747` `_DigitalTwinPilotKpiScreenState._buildBoilerHouseTableCard`<br>`lib/screens/digital_twin_pilot_kpi_screen.dart:965` `_PilotHeroTile.build`<br>`lib/screens/digital_twin_pilot_kpi_screen.dart:1035` `_KpiSectionCard.build`<br>`lib/screens/dossier_review_queue_screen.dart:246` `_DossierReviewQueueScreenState.build`<br>`lib/screens/entrance_assignment_screen.dart:542` `_EntranceAssignmentScreenState.build`<br>`lib/screens/extra_services_screen.dart:229` `_ExtraServicesScreenState._buildHint`<br>`lib/screens/extra_services_screen.dart:309` `_ExtraServicesScreenState._buildServiceCard`<br>`lib/screens/gis_executors_screen.dart:103` `GisExecutorsScreen.build`<br>`lib/screens/gis_executors_screen.dart:192` `GisExecutorsScreen._tile`<br>`lib/screens/gis_screen.dart:1609` `_GisScreenState._showWorksSummary`<br>`lib/screens/gis_screen.dart:1695` `_GisScreenState._worksExportEntry`<br>`lib/screens/gis_screen.dart:1891` `_GisScreenState._workPlansExportEntry`<br>`lib/screens/gis_screen.dart:2331` `_GisScreenState._workReportsExportEntry`<br>`lib/screens/gis_screen.dart:2964` `_GisScreenState._transferEntry`<br>`lib/screens/gis_screen.dart:3023` `_GisScreenState._noticesEntry`<br>`lib/screens/gis_screen.dart:3090` `_GisScreenState._portalPdBatchImportEntry`<br>`lib/screens/gis_screen.dart:3277` `_GisScreenState._executorsEntry`<br>`lib/screens/gis_screen.dart:3450` `_GisScreenState._buildStepGuideCard`<br>`lib/screens/gis_screen.dart:3843` `_GisScreenState._buildActiveSectionContent`<br>`lib/screens/gis_screen.dart:3949` `_GisScreenState._intro`<br>`lib/screens/hidden_users_screen.dart:83` `HiddenUsersScreen.build`<br>`lib/screens/house_structure_screen.dart:394` `_HouseStructureScreenState._entrancesSection`<br>`lib/screens/house_structure_screen.dart:506` `_HouseStructureScreenState._warningBanner`<br>`lib/screens/house_structure_screen.dart:558` `_HouseStructureScreenState._sectionHeader`<br>`lib/screens/house_structure_screen.dart:712` `_HouseStructureScreenState._entranceCard`<br>`lib/screens/house_structure_screen.dart:815` `_HouseStructureScreenState._liftCard`<br>`lib/screens/import_center/import_center_screen.dart:1833` `_ImportCenterScreenState._showXlsHistory`<br>`lib/screens/import_center/import_center_screen.dart:2496` `_ImportCenterScreenState._scenarioIntroCard`<br>`lib/screens/import_center/import_center_screen.dart:2515` `_ImportCenterScreenState._scenarioIntroCard`<br>`lib/screens/import_center/import_center_screen.dart:2571` `_ImportCenterScreenState._scenarioIntroCard`<br>`lib/screens/import_center/import_center_screen.dart:2596` `_ImportCenterScreenState._scenarioIntroCard`<br>`lib/screens/import_center/import_center_screen.dart:2619` `_ImportCenterScreenState._scenarioIntroCard`<br>`lib/screens/import_center/import_center_screen.dart:3628` `_ImportCenterScreenState._resultCard`<br>`lib/screens/incident_ai_settings_screen.dart:215` `_SettingsState.build`<br>`lib/screens/incident_chat_screen.dart:207` `_IncidentChatScreenState.build.buildEmptyChatState`<br>`lib/screens/incident_chat_screen.dart:245` `_IncidentChatScreenState.build.buildEmptyChatState`<br>`lib/screens/incident_detail_screen.dart:411` `_IncidentDetailScreenState._showAllAffectedHouses`<br>`lib/screens/incident_detail_screen.dart:616` `_IncidentDetailScreenState._buildNoBoilerHouseCard`<br>`lib/screens/incident_detail_screen.dart:772` `_IncidentDetailScreenState._buildAddAffectedHousesCard`<br>`lib/screens/incident_detail_screen.dart:940` `_IncidentDetailScreenState._buildTemporaryRepairCard`<br>`lib/screens/incident_detail_screen.dart:1255` `_IncidentDetailScreenState.build`<br>`lib/screens/incident_detail_screen.dart:1399` `_IncidentDetailScreenState.build`<br>`lib/screens/incident_form_screen.dart:570` `_IncidentFormScreenState._buildForm`<br>`lib/screens/incident_form_screen.dart:1047` `_IncidentFormScreenState._buildForm`<br>`lib/screens/incident_form_screen.dart:1073` `_IncidentFormScreenState._buildForm`<br>`lib/screens/incident_form_screen.dart:1110` `_IncidentFormScreenState._buildForm`<br>`lib/screens/incident_form_screen.dart:1163` `_IncidentFormScreenState._buildForm`<br>`lib/screens/incident_form_screen.dart:1179` `_IncidentFormScreenState._buildForm`<br>`lib/screens/incident_form_screen.dart:1217` `_IncidentFormScreenState._buildForm`<br>`lib/screens/incident_form_screen.dart:1238` `_IncidentFormScreenState._buildForm`<br>`lib/screens/incident_form_screen.dart:1265` `_IncidentFormScreenState._buildForm`<br>`lib/screens/incident_form_screen.dart:1320` `_IncidentFormScreenState._buildForm`<br>`lib/screens/incident_form_screen.dart:1335` `_IncidentFormScreenState._buildForm`<br>`lib/screens/incident_form_screen.dart:1537` `_IncidentFormScreenState._buildHeatingNetworkLinkBlock`<br>`lib/screens/incident_form_screen.dart:1691` `_IncidentFormScreenState._buildTemporaryRepairBlock`<br>`lib/screens/incident_form_screen.dart:1969` `_IncidentFormScreenState._buildBoilerSection`<br>`lib/screens/incident_form_screen.dart:2113` `_IncidentFormScreenState._buildBoilerStatusIndicator`<br>`lib/screens/incident_list_screen.dart:1411` `_IncidentListScreenState._buildIncidentCardWidget`<br>`lib/screens/incident_list_screen.dart:1425` `_IncidentListScreenState._buildIncidentCardWidget`<br>`lib/screens/incident_list_screen.dart:1439` `_IncidentListScreenState._buildIncidentCardWidget`<br>`lib/screens/incident_list_screen.dart:1453` `_IncidentListScreenState._buildIncidentCardWidget`<br>`lib/screens/incident_list_screen.dart:1468` `_IncidentListScreenState._buildIncidentCardWidget`<br>`lib/screens/incident_reports_screen.dart:646` `_IncidentReportsScreenState._currentShiftCard`<br>`lib/screens/incident_reports_screen.dart:983` `_IncidentReportsScreenState._shiftTile`<br>`lib/screens/incident_reports_screen.dart:1051` `_IncidentReportsScreenState._periodCard`<br>`lib/screens/incident_reports_screen.dart:1178` `_IncidentReportsScreenState._emergencyNetworkAnalyticsCard`<br>`lib/screens/legal_info_screen.dart:102` `LegalInfoScreen._buildTermsContent`<br>`lib/screens/legal_info_screen.dart:212` `LegalInfoScreen._buildPrivacyContent`<br>`lib/screens/legal_info_screen.dart:389` `LegalInfoScreen._buildSupportContent`<br>`lib/screens/login_screen.dart:632` `_LoginScreenState._buildServerIndicator`<br>`lib/screens/login_screen.dart:810` `_LoginScreenState._buildSavedAccountsList`<br>`lib/screens/management_company_detail_screen.dart:334` `_ManagementCompanyDetailScreenState._buildHeaderCard`<br>`lib/screens/management_company_detail_screen.dart:428` `_ManagementCompanyDetailScreenState._buildInfoRow`<br>`lib/screens/management_company_detail_screen.dart:490` `_ManagementCompanyDetailScreenState._buildStatCard`<br>`lib/screens/management_company_form_screen.dart:427` `_ManagementCompanyFormScreenState._buildTextField`<br>`lib/screens/management_company_list_screen.dart:223` `_ManagementCompanyListScreenState._buildCompanyCard`<br>`lib/screens/map_screen.dart:396` `MapScreenState._openDigitalTwinHubMenu`<br>`lib/screens/map_screen.dart:6672` `MapScreenState._buildSheetEmptyState`<br>`lib/screens/map_screen.dart:7082` `MapScreenState._buildBoilerHouseItem`<br>`lib/screens/map_screen.dart:7983` `MapScreenState._buildFilterHeader`<br>`lib/screens/meters/meter_detail_screen.dart:800` `_MeterDetailScreenState._buildErrorState`<br>`lib/screens/meters/meter_detail_screen.dart:1118` `_MeterDetailScreenState._buildPassportCard`<br>`lib/screens/meters/meters_screen.dart:1046` `_MetersScreenState._buildMeterCard`<br>`lib/screens/month_readiness_screen.dart:403` `_MonthReadinessState._buildStatusMessage`<br>`lib/screens/off_balance_screen.dart:875` `_OffBalanceScreenState._kpiTile`<br>`lib/screens/off_balance_screen.dart:994` `_OffBalanceScreenState._buildHousesTab`<br>`lib/screens/off_balance_screen.dart:1143` `_OffBalanceScreenState._buildAccountsTab`<br>`lib/screens/off_balance_screen.dart:1270` `_OffBalanceScreenState._buildDocumentsTab`<br>`lib/screens/operation_jobs_screen.dart:233` `_OperationJobsScreenState._buildScrollableState`<br>`lib/screens/org_requisites_screen.dart:497` `_OrgRequisitesScreenState._buildCard`<br>`lib/screens/org_requisites_screen.dart:1423` `_OrgRequisitesFormDialogState.build`<br>`lib/screens/org_requisites_screen.dart:1461` `_OrgRequisitesFormDialogState.build`<br>`lib/screens/organization_form_screen.dart:749` `_OrganizationFormScreenState._buildHeroCard`<br>`lib/screens/organization_form_screen.dart:767` `_OrganizationFormScreenState._buildHeroCard`<br>`lib/screens/organization_form_screen.dart:945` `_OrganizationFormScreenState._buildStatusSection`<br>`lib/screens/organization_form_screen.dart:1005` `_OrganizationFormScreenState._buildStatusSection`<br>`lib/screens/organization_form_screen.dart:1361` `_IosGroupedFieldRow.build`<br>`lib/screens/organization_form_screen.dart:1395` `_IosGroupedFieldRow.build`<br>`lib/screens/organizations_screen.dart:433` `_OrganizationsScreenState._buildSummaryCard`<br>`lib/screens/organizations_screen.dart:460` `_OrganizationsScreenState._buildSummaryCard`<br>`lib/screens/organizations_screen.dart:674` `_OrganizationTile.build`<br>`lib/screens/organizations_screen.dart:705` `_OrganizationTile.build`<br>`lib/screens/payment_documents_screen.dart:3622` `_PaymentDocumentsScreenState._statCard`<br>`lib/screens/payment_documents_screen.dart:4393` `_PaymentDocumentsScreenState._showCreateDocumentDialog`<br>`lib/screens/pd_extra_screen.dart:376` `_PdExtraScreenState.build`<br>`lib/screens/pd_extra_screen.dart:439` `_PdExtraScreenState.build`<br>`lib/screens/pd_extra_screen.dart:460` `_PdExtraScreenState.build`<br>`lib/screens/pd_extra_screen.dart:644` `_PdExtraScreenState._header`<br>`lib/screens/permission_editor_screen.dart:810` `_PermissionEditorScreenState._buildContent`<br>`lib/screens/pulse_review_queue_screen.dart:703` `_PulseReviewQueueScreenState._buildBody`<br>`lib/screens/pulse_review_queue_screen.dart:738` `_PulseReviewQueueScreenState._buildBody`<br>`lib/screens/pulse_review_queue_screen.dart:823` `_PulseReviewQueueScreenState._buildBody`<br>`lib/screens/pulse_review_queue_screen.dart:851` `_PulseReviewQueueScreenState._buildBody`<br>`lib/screens/receipt_generation_screen.dart:1846` `_HousePickerSheetState.build`<br>`lib/screens/reports/custom_report_screen.dart:788` `_CustomReportScreenState._sectionCheckbox`<br>`lib/screens/reports/payments_register_screen.dart:1814` `_PaymentsRegisterScreenState._buildPaymentTile`<br>`lib/screens/reports/report_sections/executive_summary_section.dart:32` `ExecutiveInsightsCard.build`<br>`lib/screens/reports/report_sections/executive_summary_section.dart:376` `showFinanceGlossarySheet`<br>`lib/screens/reports/report_sections/section_card.dart:46` `ReportSectionCard.build`<br>`lib/screens/reports/sales_registry_screen.dart:424` `_SalesRegistryScreenState._buildUnavailableState`<br>`lib/screens/reports_screen.dart:705` `_ReportsScreenState._buildReportCatalog`<br>`lib/screens/reports_screen.dart:886` `_ReportsScreenState._buildReportCategory`<br>`lib/screens/resident_dossier_screen.dart:1116` `_ResidentDossierScreenState._buildDocumentsSection`<br>`lib/screens/resident_dossier_screen.dart:1224` `_ResidentDossierScreenState._buildDocumentRow`<br>`lib/screens/residents_management_screen.dart:194` `_ResidentsManagementScreenState.build`<br>`lib/screens/residents_management_screen.dart:554` `_ResidentsManagementScreenState._buildCard`<br>`lib/screens/resource_rules_screen.dart:307` `_ResourceRulesScreenState._buildErrorState`<br>`lib/screens/server_list_screen.dart:86` `ServerListScreen.build`<br>`lib/screens/server_list_screen.dart:250` `ServerListScreen._confirmDelete`<br>`lib/screens/server_list_screen.dart:430` `_ServerTile.build`<br>`lib/screens/settings_screen.dart:3747` `_UserManagementScreenState._buildUserList`<br>`lib/screens/settings_screen.dart:4792` `UserProfileScreen._buildActionButton`<br>`lib/screens/settings_screen.dart:5265` `_UserAccountActivityListState.build`<br>`lib/screens/subsidies_screen.dart:502` `_SubsidiesScreenState._buildStatsBar`<br>`lib/screens/subsidies_screen.dart:561` `_SubsidiesScreenState._buildCard`<br>`lib/screens/subsidies_screen.dart:1121` `_SubsidiesScreenState._showCreateDialog`<br>`lib/screens/sync_queue_screen.dart:262` `SyncQueueScreen.build`<br>`lib/screens/sync_queue_screen.dart:349` `SyncQueueScreen.build`<br>`lib/screens/sync_queue_screen.dart:535` `_StatusCard.build`<br>`lib/screens/sync_queue_screen.dart:657` `_OfflineDataCard.build`<br>`lib/screens/sync_queue_screen.dart:861` `_ChangeTile.build`<br>`lib/screens/tariffs_screen.dart:385` `_TariffsScreenState._buildBody`<br>`lib/screens/tariffs_screen.dart:834` `_TariffsScreenState._editTariff`<br>`lib/screens/tariffs_screen.dart:1286` `_TariffsScreenState._selectLocation`<br>`lib/screens/tariffs_screen.dart:1314` `_TariffsScreenState._selectLocation`<br>`lib/screens/whatsapp_broadcast_screen.dart:2930` `_WhatsappBroadcastScreenState._buildSessionBanner`<br>`lib/screens/whatsapp_broadcast_screen.dart:2987` `_WhatsappBroadcastScreenState._buildSessionBanner`<br>`lib/screens/whatsapp_broadcast_screen.dart:3437` `_WhatsappBroadcastScreenState._buildRecipientsTab`<br>`lib/screens/whatsapp_broadcast_screen.dart:8173` `_WhatsappQrSheetState.build`<br>`lib/screens/whatsapp_broadcast_screen.dart:9395` `_WhatsappComposerSheetState.build`<br>`lib/screens/whatsapp_broadcast_screen.dart:12728` `_WhatsappProxySheetState.build`<br>`lib/widgets/account_phone_dialog.dart:992` `_AccountPhoneDialogState.build`<br>`lib/widgets/account_update_options_card.dart:68` `AccountUpdateOptionsCard.build`<br>`lib/widgets/address_matcher_setup_widgets.dart:279` `_SourceSelectorCardState.build`<br>`lib/widgets/boiler_house/boiler_house_detail_sheet.dart:436` `_BoilerHouseDetailSheetState.build`<br>`lib/widgets/boiler_house/boiler_house_detail_sheet.dart:577` `_BoilerHouseDetailSheetState.build`<br>`lib/widgets/boiler_house/boiler_house_detail_sheet.dart:663` `_BoilerHouseDetailSheetState.build`<br>`lib/widgets/boiler_house/boiler_house_detail_sheet.dart:1261` `_CardHeaderRow.build`<br>`lib/widgets/boiler_house/digital_twin/boiler_live_telemetry_banner.dart:151` `BoilerLiveTelemetryBanner.build`<br>`lib/widgets/boiler_house/digital_twin/ios_telemetry_trend_sheet.dart:659` `_IosTelemetryTrendSheetState.build`<br>`lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:559` `_TelemetrySettingsSheetState.build`<br>`lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:2925` `_TelemetrySettingsSheetState._buildDataQualityTab`<br>`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:555` `_TwinAppealsTabState._buildErrorCard`<br>`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:620` `_TwinAppealsTabState._buildHeaderTitle`<br>`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:1468` `_IncidentTelemetryVerificationCardState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:487` `_TwinEfficiencyTabState._buildHeaderBar`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:508` `_TwinEfficiencyTabState._buildHeaderBar`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:955` `_TwinEfficiencyTabState._buildResourceBalanceCard`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:1027` `_TwinEfficiencyTabState._buildErrorCard`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:1130` `_TwinEfficiencyTabState._buildOrgRatingView`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:1514` `_DailyEfficiencyChartState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:1537` `_DailyEfficiencyChartState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:1892` `_EfficiencyKpiCard.build`<br>`lib/widgets/boiler_house/digital_twin/twin_equipment_tab.dart:214` `_TwinEquipmentTabState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_equipment_tab.dart:333` `_TwinEquipmentTabState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_equipment_tab.dart:435` `_TwinEquipmentTabState._buildTitleBlock`<br>`lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart:256` `_TwinEventsJournalTabState._handleAckDialog`<br>`lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart:441` `_TwinEventsJournalTabState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart:1088` `_LevelFilterCard.build`<br>`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:267` `_TwinMaintenanceTabState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:421` `_TwinMaintenanceTabState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:480` `_TwinMaintenanceTabState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:567` `_TwinMaintenanceTabState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:624` `_TwinMaintenanceTabState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:651` `_TwinMaintenanceTabState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:1202` `_MaintCounterCard.build`<br>`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:1509` `_VerificationRow.build`<br>`lib/widgets/boiler_house/digital_twin/twin_shell_sections.dart:199` `_SidebarActionTile.build`<br>`lib/widgets/boiler_house/digital_twin/twin_shell_sections.dart:282` `_NavTile.build`<br>`lib/widgets/boiler_house/digital_twin/twin_shell_sections.dart:664` `TwinDesktopSummaryPanel.build`<br>`lib/widgets/boiler_house/digital_twin/twin_shell_sections.dart:922` `_HeroKpiTile.build`<br>`lib/widgets/boiler_house/digital_twin/twin_shell_sections.dart:1094` `_SideContourRow.build`<br>`lib/widgets/boiler_house/digital_twin/twin_training_network.dart:99` `_TwinTrainingNetworkState.build`<br>`lib/widgets/cashier_financial_guard.dart:86` `CashierFinancialGuard.checkBeforeShiftClose`<br>`lib/widgets/cashier_financial_guard.dart:147` `CashierFinancialGuard.confirmOrganizationSwitch`<br>`lib/widgets/create_user_sheet.dart:635` `_pickUserRoleSheet`<br>`lib/widgets/create_user_sheet.dart:677` `_buildRoleSelectorCard`<br>`lib/widgets/create_user_sheet.dart:1343` `_EditUserSheetState.build`<br>`lib/widgets/debt_backfill_dialog.dart:468` `_DebtBackfillDialogState.build`<br>`lib/widgets/equipment/equipment_unit_detail_sheet.dart:615` `_EquipmentUnitDetailSheetState.build`<br>`lib/widgets/equipment/incident_equipment_defects_card.dart:260` `_IncidentEquipmentDefectsCardState.build`<br>`lib/widgets/field_update_policy_card.dart:113` `FieldUpdatePolicyCard.build`<br>`lib/widgets/gis_appeals_actions.dart:215` `pickGisAppealsExportRange`<br>`lib/widgets/gis_appeals_actions.dart:244` `pickGisAppealsExportRange`<br>`lib/widgets/gis_appeals_actions.dart:337` `_SheetDateRow.build`<br>`lib/widgets/gis_kvit_checklist_card.dart:89` `GisKvitChecklistCard.build`<br>`lib/widgets/gis_payment_docs_actions.dart:207` `pickGisPaymentDocsExportOptions`<br>`lib/widgets/gis_payment_docs_actions.dart:285` `pickGisPaymentDocsExportOptions`<br>`lib/widgets/gis_preflight_card.dart:143` `GisPreflightCard.build`<br>`lib/widgets/heating_network/network_editor_overlay.dart:2430` `_NetworkDrawingHelpSheetState.build`<br>`lib/widgets/house_detail/house_boiler_card.dart:99` `HouseBoilerCard.build`<br>`lib/widgets/house_detail/house_boiler_card.dart:312` `HouseBoilerCard._buildIncidentsBanner`<br>`lib/widgets/house_detail/house_boiler_card.dart:376` `HouseBoilerCard._buildIncidentsBanner`<br>`lib/widgets/house_detail/house_incidents_card.dart:157` `_HouseIncidentsCardState.build`<br>`lib/widgets/house_detail/house_incidents_card.dart:463` `_HouseIncidentsCardState._buildEmptyState`<br>`lib/widgets/house_detail/house_incidents_pdf_sheet.dart:401` `_HouseIncidentsPdfSheetState._buildFieldRow`<br>`lib/widgets/house_detail/house_info_card.dart:266` `HouseInfoCard.build`<br>`lib/widgets/house_detail/house_info_card.dart:481` `HouseInfoCard.build`<br>`lib/widgets/house_detail/house_media_docs.dart:258` `_HousePhotosCardState.build`<br>`lib/widgets/house_detail/house_media_docs.dart:348` `_HousePhotosCardState._buildEmptyState`<br>`lib/widgets/house_detail/house_media_docs.dart:984` `_HouseDocumentsSheetState.build`<br>`lib/widgets/house_detail/house_media_docs.dart:1221` `_HouseDocumentsSheetState._buildDocumentRow`<br>`lib/widgets/house_document_upload_dialog.dart:289` `_HouseDocumentUploadDialogState.build`<br>`lib/widgets/house_form_dialog.dart:2428` `_HouseFormDialogState._buildDialog`<br>`lib/widgets/house_form_dialog.dart:2831` `_HouseFormDialogState._buildLinkRow`<br>`lib/widgets/house_form_dialog.dart:3009` `_HouseFormDialogState._pickOne`<br>`lib/widgets/house_form_dialog.dart:3053` `_HouseFormDialogState._promptCustomValue`<br>`lib/widgets/house_form_dialog.dart:3274` `_HouseFormDialogState._buildTristateRow`<br>`lib/widgets/house_form_dialog.dart:3304` `_HouseFormDialogState._buildTristateRow`<br>`lib/widgets/house_form_dialog.dart:3514` `_HouseFormDialogState._buildActionRow`<br>`lib/widgets/house_form_dialog.dart:3572` `_HouseFormDialogState._buildActionRow`<br>`lib/widgets/house_form_dialog.dart:3644` `_HouseFormDialogState._buildSwitchRow`<br>`lib/widgets/house_form_dialog.dart:3749` `_HouseFormDialogState._buildDocumentRow`<br>`lib/widgets/house_form_dialog.dart:3890` `_HouseNotesFieldState.build`<br>`lib/widgets/house_form_dialog.dart:4175` `_IosFormInputRowState.build`<br>`lib/widgets/house_form_dialog.dart:4221` `_IosFormInputRowState.build`<br>`lib/widgets/house_incident_form_dialog.dart:196` `_HouseIncidentFormDialogState._buildDialog`<br>`lib/widgets/house_incident_form_dialog.dart:253` `_HouseIncidentFormDialogState._buildDialog`<br>`lib/widgets/house_incident_form_dialog.dart:296` `_HouseIncidentFormDialogState._buildDialog`<br>`lib/widgets/house_incident_form_dialog.dart:468` `_HouseIncidentFormDialogState._buildDialog`<br>`lib/widgets/house_incident_form_dialog.dart:647` `_HouseIncidentFormDialogState._buildDialog`<br>`lib/widgets/house_incident_form_dialog.dart:874` `_HouseIncidentFormDialogState._buildAssigneeRow`<br>`lib/widgets/house_incident_form_dialog.dart:901` `_HouseIncidentFormDialogState._buildAssigneeRow`<br>`lib/widgets/house_incident_form_dialog.dart:942` `_HouseIncidentFormDialogState._buildRow`<br>`lib/widgets/house_incident_form_dialog.dart:990` `_HouseIncidentFormDialogState._buildToggleRow`<br>`lib/widgets/house_incident_form_dialog.dart:1170` `_HouseIncidentFormDialogState._showAssigneeSelector`<br>`lib/widgets/house_incident_form_dialog.dart:1221` `_HouseIncidentFormDialogState._showAssigneeSelector`<br>`lib/widgets/house_incident_form_dialog.dart:1607` `_HouseIncidentFormDialogState._buildPhotosSection`<br>`lib/widgets/house_incident_form_dialog.dart:2007` `_HouseIncidentFormDialogState._buildBoilerStatusBanner`<br>`lib/widgets/house_selection_dialog.dart:734` `_HouseSelectionDialogState.build`<br>`lib/widgets/house_selection_dialog.dart:818` `_HouseSelectionDialogState.build`<br>`lib/widgets/house_selection_dialog.dart:1025` `_HouseSelectionDialogState._buildHouseCard`<br>`lib/widgets/house_work_plans_screen.dart:654` `_HouseWorkPlansScreenState._errorState`<br>`lib/widgets/house_work_plans_screen.dart:695` `_HouseWorkPlansScreenState._errorState`<br>`lib/widgets/house_work_reports_screen.dart:888` `_HouseWorkReportsScreenState._errorState`<br>`lib/widgets/house_work_reports_screen.dart:931` `_HouseWorkReportsScreenState._errorState`<br>`lib/widgets/house_work_reports_screen.dart:1991` `_CatalogPickerSheetState.build`<br>`lib/widgets/house_work_reports_screen.dart:2143` `_CatalogPickerSheetState._emptySearchState`<br>`lib/widgets/house_work_reports_screen.dart:2180` `_CatalogPickerSheetState._emptySearchState`<br>`lib/widgets/house_works_screen.dart:663` `_HouseWorksScreenState._errorState`<br>`lib/widgets/house_works_screen.dart:706` `_HouseWorksScreenState._errorState`<br>`lib/widgets/house_works_screen.dart:1316` `_CatalogPickerState.build`<br>`lib/widgets/house_works_screen.dart:1469` `_CatalogPickerState._emptySearchState`<br>`lib/widgets/house_works_screen.dart:1506` `_CatalogPickerState._emptySearchState`<br>`lib/widgets/import_preview_manager.dart:598` `_ImportPreviewManagerState.build`<br>`lib/widgets/incident_ai_controls.dart:267` `IncidentAiState.initialStatus`<br>`lib/widgets/incident_ai_controls.dart:309` `IncidentAiState.initialStatus`<br>`lib/widgets/incident_card.dart:776` `_IncidentCardState._buildSections`<br>`lib/widgets/incident_card_settings_sheet.dart:148` `IncidentCardSettingsSheet.build`<br>`lib/widgets/incident_card_settings_sheet.dart:270` `_WideFieldsHeader.build`<br>`lib/widgets/incident_card_settings_sheet.dart:367` `_CompactFieldsHeader.build`<br>`lib/widgets/incident_detail/affected_houses_card.dart:77` `AffectedHousesCard.build`<br>`lib/widgets/incident_detail/boiler_house_info_card.dart:114` `BoilerHouseInfoCard.build`<br>`lib/widgets/incident_detail/chat_attachment_picker.dart:189` `_AttachmentSourceSheetState.build.choice`<br>`lib/widgets/incident_detail/gis_appeal_card.dart:665` `_GisAppealCardState.build`<br>`lib/widgets/incident_detail/gis_appeal_card.dart:776` `_GisAppealCardState.build`<br>`lib/widgets/incident_detail/gis_appeal_card.dart:1194` `_GisAppealCardState._answerEditor`<br>`lib/widgets/incident_detail/gis_appeal_card.dart:1669` `_GisAppealCardState._executorPicker`<br>`lib/widgets/incident_detail/gis_appeal_card.dart:1743` `_GisAppealCardState._executorPicker`<br>`lib/widgets/incident_detail/incident_activity_card.dart:43` `_IncidentActivityCardState.build`<br>`lib/widgets/incident_detail/incident_activity_card.dart:112` `_IncidentActivityCardState.build`<br>`lib/widgets/incident_detail/incident_activity_card.dart:151` `_IncidentActivityCardState._buildEmptyState`<br>`lib/widgets/incident_detail/incident_attachments_card.dart:542` `_IncidentAttachmentsCardState.build.buildHeader`<br>`lib/widgets/incident_detail/incident_attachments_card.dart:623` `_IncidentAttachmentsCardState.build.buildHeader`<br>`lib/widgets/incident_detail/incident_attachments_card.dart:1124` `_IncidentAttachmentsCardState._tile`<br>`lib/widgets/incident_detail/incident_chat_card.dart:144` `_IncidentChatCardState.build`<br>`lib/widgets/incident_detail/incident_chat_card.dart:189` `_IncidentChatCardState.build`<br>`lib/widgets/incident_detail/incident_chat_card.dart:402` `_IncidentChatCardState._buildEmptyState`<br>`lib/widgets/incident_detail/incident_description_card.dart:65` `IncidentDescriptionCard.build`<br>`lib/widgets/incident_detail/incident_header_card.dart:527` `IncidentHeaderCard.build`<br>`lib/widgets/incident_detail/incident_header_card.dart:661` `IncidentHeaderCard._buildMetaRow`<br>`lib/widgets/incident_detail/incident_photos_card.dart:401` `_IncidentPhotosCardState.build.buildHeader`<br>`lib/widgets/incident_detail/incident_photos_card.dart:444` `_IncidentPhotosCardState.build.buildHeader`<br>`lib/widgets/incident_filter_sheet.dart:107` `IncidentFilterSheet.build`<br>`lib/widgets/incident_filter_sheet.dart:146` `IncidentFilterSheet.build`<br>`lib/widgets/incident_filter_sheet.dart:175` `IncidentFilterSheet.build`<br>`lib/widgets/incident_filter_sheet.dart:640` `_WideFilterHeader.build`<br>`lib/widgets/incident_filter_sheet.dart:721` `_CompactFilterHeader.build`<br>`lib/widgets/incident_type_picker.dart:201` `_IncidentTypePickerState._buildHeader`<br>`lib/widgets/ios_ui.dart:368` `IosSheetHeader.build`<br>`lib/widgets/ios_ui.dart:721` `IosNavTile.build`<br>`lib/widgets/ios_ui.dart:887` `IosEmptyState.build`<br>`lib/widgets/ios_ui.dart:1116` `showIosConfirmDialog`<br>`lib/widgets/logout_confirm.dart:193` `_LogoutConfirmDialogState.build`<br>`lib/widgets/management_company_selection_dialog.dart:205` `_ManagementCompanySelectionDialogState._buildCompanyCard`<br>`lib/widgets/meters/meter_help_sheet.dart:849` `_MeterHelpSheetState.build`<br>`lib/widgets/missing_house_policy_card.dart:70` `MissingHousePolicyCard.build`<br>`lib/widgets/organization_function_selector.dart:127` `OrganizationFunctionSelector._buildOptionTile`<br>`lib/widgets/private_document_viewer.dart:370` `_PrivateDocumentViewerScreenState.build`<br>`lib/widgets/private_document_viewer.dart:472` `_PrivateDocumentViewerScreenState._buildContent`<br>`lib/widgets/receipt_reconcile_sheet.dart:1170` `_ReceiptReconcileSheetState._buildHeader`<br>`lib/widgets/resident_form_sheet.dart:573` `_ResidentFormSheetState.build`<br>`lib/widgets/resident_form_sheet.dart:1025` `_ResidentFormSheetState.build`<br>`lib/widgets/sync_center_sheet.dart:155` `_SyncCenterSheetState._deleteOutboxItem`<br>`lib/widgets/sync_center_sheet.dart:450` `_SyncCenterSheetState._buildOutboxCard`<br>`lib/widgets/sync_center_sheet.dart:606` `_SyncCenterSheetState._buildLegacyChangeCard`<br>`lib/widgets/websocket_diagnostics_sheet.dart:432` `_WebSocketDiagnosticsSheetState._buildHeader`<br>`lib/widgets/websocket_diagnostics_sheet.dart:1326` `_KpiCard.build`<br>`lib/widgets/websocket_diagnostics_sheet.dart:1410` `_EmptyBanner.build`<br>`lib/widgets/websocket_diagnostics_sheet.dart:1679` `_ReasonCard.build` |
| `IosSheetHeader` | `lib/widgets/ios_ui.dart:318` | `lib/screens/account_form_screen.dart:1419` `_AccountFormScreenState._openPaymentHistory`<br>`lib/screens/account_form_screen.dart:1846` `_AccountFormScreenState._pickOne`<br>`lib/screens/account_form_screen.dart:2159` `_AccountExtraServicesSheetState.build`<br>`lib/screens/accounts_mass_screen.dart:1680` `_AccountsMassScreenState._showTemplateFields`<br>`lib/screens/accounts_mass_screen.dart:2240` `_BulkHousePickerState.build`<br>`lib/screens/action_log_list_screen.dart:1010` `_ActionLogListScreenState._showLogDetails`<br>`lib/screens/activity_monitor_screen.dart:1021` `_ActivityMonitorScreenState._showResidentDetails`<br>`lib/screens/activity_monitor_screen.dart:1410` `_ActivityMonitorScreenState._addPromise`<br>`lib/screens/ai_analytics_screen.dart:1035` `_ObjectsState.build`<br>`lib/screens/announcements_management_screen.dart:650` `_AnnouncementViewsSheetState.build`<br>`lib/screens/archives_screen.dart:433` `_PeriodDetailSheetState.build`<br>`lib/screens/boiler_digital_twin_screen.dart:1232` `_BoilerDigitalTwinScreenState._showScenarioSheet`<br>`lib/screens/debt_notices_screen.dart:1557` `_DebtNoticesScreenState._showDetailSheet`<br>`lib/screens/extra_services_screen.dart:856` `_SubscribersSheetState.build`<br>`lib/screens/gis_screen.dart:416` `_GisScreenState._showExportResult`<br>`lib/screens/gis_screen.dart:734` `_GisScreenState._pickAcknowledgmentOptions`<br>`lib/screens/gis_screen.dart:1034` `_GisScreenState._pickMonthOrAll`<br>`lib/screens/gis_screen.dart:1566` `_GisScreenState._showWorksSummary`<br>`lib/screens/house_structure_screen.dart:1223` `_EntranceDialogState.build`<br>`lib/screens/house_structure_screen.dart:1504` `_LiftDialogState.build`<br>`lib/screens/import_center/import_center_screen.dart:1788` `_ImportCenterScreenState._showXlsHistory`<br>`lib/screens/incident_detail_screen.dart:366` `_IncidentDetailScreenState._showAllAffectedHouses`<br>`lib/screens/incident_form_screen.dart:2292` `_IncidentFormScreenState._showHouseSelector`<br>`lib/screens/incident_form_screen.dart:2461` `_IncidentFormScreenState._showUserSelector`<br>`lib/screens/incident_form_screen.dart:2539` `_IncidentFormScreenState._showRoleSelector`<br>`lib/screens/incident_reports_screen.dart:260` `_IncidentReportsScreenState._showSummary`<br>`lib/screens/map_screen.dart:336` `MapScreenState._openDigitalTwinHubMenu`<br>`lib/screens/payment_documents_screen.dart:4112` `_PaymentDocumentsScreenState._showPeriodPicker`<br>`lib/screens/permission_editor_screen.dart:471` `_PermissionEditorScreenState._showPresetsSheet`<br>`lib/screens/permission_editor_screen.dart:1179` `_PermissionAuditSheetState.build`<br>`lib/screens/receipt_generation_screen.dart:1797` `_HousePickerSheetState.build`<br>`lib/screens/reports/custom_report_screen.dart:1007` `_CustomReportScreenState._showPeriodPicker`<br>`lib/screens/reports/custom_report_screen.dart:1112` `_CustomReportScreenState._orderSections`<br>`lib/screens/reports/custom_report_screen.dart:1690` `_CustomReportScreenState._showPersonDetail`<br>`lib/screens/reports/payments_register_screen.dart:472` `_PaymentsRegisterScreenState._showMonthPickerSheet`<br>`lib/screens/reports/payments_register_screen.dart:784` `_PaymentsRegisterScreenState._openPaymentDetailSheet`<br>`lib/screens/reports/report_scope.dart:310` `_ObjectSheetState.build`<br>`lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:435` `_AgingBucketPaymentsSheetState.build`<br>`lib/screens/reports/report_sections/executive_summary_section.dart:359` `showFinanceGlossarySheet`<br>`lib/screens/residents_management_screen.dart:1031` `_ResidentsManagementScreenState._openLegalCaseForResident`<br>`lib/screens/settings_screen.dart:4743` `UserProfileScreen._showUserAccountActivity`<br>`lib/screens/subsidies_screen.dart:1001` `_SubsidiesScreenState._showCreateDialog`<br>`lib/screens/subsidies_screen.dart:1318` `_SubsidiesScreenState._showEditDialog`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:2456` `_BenchmarksEditorDialogState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:756` `_CompleteMaintenanceDialogState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:1029` `_CreateMaintenanceTaskDialogState.build`<br>`lib/widgets/boiler_house_form_dialog.dart:274` `_BoilerHouseFormDialogState._pickAndUploadPhoto`<br>`lib/widgets/bulk_fields_sheet.dart:187` `showBulkFieldsSheet`<br>`lib/widgets/create_user_sheet.dart:163` `IosFormSheetShell.build`<br>`lib/widgets/create_user_sheet.dart:619` `_pickUserRoleSheet`<br>`lib/widgets/document_house_options.dart:276` `_DocumentHouseSheetState.build`<br>`lib/widgets/finance_audit_card.dart:194` `FinanceAuditCard.showDetails`<br>`lib/widgets/gis_appeals_actions.dart:141` `pickGisAppealsExportRange`<br>`lib/widgets/gis_appeals_actions.dart:524` `runGisAppealsExport`<br>`lib/widgets/gis_payment_docs_actions.dart:153` `pickGisPaymentDocsExportOptions`<br>`lib/widgets/gis_payment_docs_actions.dart:510` `runGisPaymentDocsExport`<br>`lib/widgets/house_detail/house_detail_sheet.dart:622` `_HouseDetailSheetState.build`<br>`lib/widgets/house_detail/house_incidents_pdf_sheet.dart:475` `_HouseIncidentsPdfSheetState.build`<br>`lib/widgets/house_detail/house_media_docs.dart:76` `_HousePhotosCardState._pickAndUpload`<br>`lib/widgets/house_form_dialog.dart:2956` `_HouseFormDialogState._pickOne`<br>`lib/widgets/house_incident_form_dialog.dart:170` `_HouseIncidentFormDialogState._buildDialog`<br>`lib/widgets/house_incident_form_dialog.dart:1116` `_HouseIncidentFormDialogState._showAssigneeSelector`<br>`lib/widgets/house_incident_form_dialog.dart:1343` `_HouseIncidentFormDialogState._showUserSelector`<br>`lib/widgets/house_incident_form_dialog.dart:1515` `_HouseIncidentFormDialogState._showRoleSelector`<br>`lib/widgets/house_incident_form_dialog.dart:1762` `_HouseIncidentFormDialogState._pickPhoto`<br>`lib/widgets/house_incident_form_dialog.dart:2127` `_HouseIncidentFormDialogState._showHouseSelector`<br>`lib/widgets/house_work_plans_screen.dart:947` `_PlanAutoFillDialog.build`<br>`lib/widgets/house_work_plans_screen.dart:1797` `_CatalogPickerState.build`<br>`lib/widgets/house_work_reports_screen.dart:1330` `_ReportAutoFillDialog.build`<br>`lib/widgets/house_work_reports_screen.dart:1449` `_PeriodPickerDialogState.build`<br>`lib/widgets/house_works_screen.dart:859` `_AutoFillConfirmDialog.build`<br>`lib/widgets/incident_ai_reply.dart:992` `_IncidentAiReplySheetState.build`<br>`lib/widgets/incident_detail/chat_attachment_picker.dart:262` `_AttachmentSourceSheetState.build`<br>`lib/widgets/incident_detail/incident_photos_card.dart:73` `_IncidentPhotosCardState._pickAndUpload`<br>`lib/widgets/incident_detail/incident_whatsapp.dart:219` `_PanelState.build`<br>`lib/widgets/incident_print_sheet.dart:224` `_IncidentPrintSheetState.build`<br>`lib/widgets/incident_type_picker.dart:173` `_IncidentTypePickerState._buildHeader`<br>`lib/widgets/legal_case_sheet.dart:967` `_LegalCaseSheetState.build`<br>`lib/widgets/management_company_selection_dialog.dart:108` `_ManagementCompanySelectionDialogState.build`<br>`lib/widgets/paged_incident_houses.dart:158` `_PagedIncidentHousesState.build`<br>`lib/widgets/resident_form_sheet.dart:1598` `_SearchablePickerSheetState.build`<br>`lib/widgets/select_with_custom_input.dart:518` `_ValuePickerSheetState.build`<br>`lib/widgets/sync_center_sheet.dart:288` `_SyncCenterSheetState.build` |
| `IosStatusPill` | `lib/widgets/ios_ui.dart:797` | `lib/screens/account_details_screen.dart:624` `_AccountDetailsScreenState._header`<br>`lib/screens/account_dossier_360_screen.dart:516` `_AccountDossier360ScreenState._buildHeroCard`<br>`lib/screens/account_dossier_360_screen.dart:523` `_AccountDossier360ScreenState._buildHeroCard`<br>`lib/screens/account_dossier_360_screen.dart:530` `_AccountDossier360ScreenState._buildHeroCard`<br>`lib/screens/account_dossier_360_screen.dart:1187` `_AccountDossier360ScreenState._buildAppealsTab`<br>`lib/screens/account_dossier_360_screen.dart:1261` `_AccountDossier360ScreenState._buildAppealCard`<br>`lib/screens/account_dossier_360_screen.dart:1274` `_AccountDossier360ScreenState._buildAppealCard`<br>`lib/screens/account_dossier_360_screen.dart:1279` `_AccountDossier360ScreenState._buildAppealCard`<br>`lib/screens/account_dossier_360_screen.dart:1474` `_AccountDossier360ScreenState._buildActionsTab`<br>`lib/screens/account_dossier_360_screen.dart:1517` `_AccountDossier360ScreenState._buildActionsTab`<br>`lib/screens/account_form_screen.dart:1064` `_AccountFormScreenState._buildStatusRow`<br>`lib/screens/account_form_screen.dart:1574` `_AccountFormScreenState._header`<br>`lib/screens/account_gis_screen.dart:791` `_AccountGisScreenState.build`<br>`lib/screens/accounts_list_screen.dart:1743` `_AccountsListScreenState._buildAccountCardBody`<br>`lib/screens/accounts_list_screen.dart:1830` `_AccountsListScreenState._buildAccountCardBody`<br>`lib/screens/accounts_list_screen.dart:1855` `_AccountsListScreenState._buildAccountCardBody`<br>`lib/screens/accounts_mass_screen.dart:1712` `_AccountsMassScreenState._showTemplateFields`<br>`lib/screens/action_log_list_screen.dart:754` `_ActionLogListScreenState._buildFilterBar`<br>`lib/screens/announcements_management_screen.dart:478` `_AnnouncementsManagementScreenState._buildCard`<br>`lib/screens/announcements_management_screen.dart:496` `_AnnouncementsManagementScreenState._buildCard`<br>`lib/screens/announcements_management_screen.dart:509` `_AnnouncementsManagementScreenState._buildCard`<br>`lib/screens/announcements_management_screen.dart:516` `_AnnouncementsManagementScreenState._buildCard`<br>`lib/screens/announcements_management_screen.dart:521` `_AnnouncementsManagementScreenState._buildCard`<br>`lib/screens/announcements_management_screen.dart:682` `_AnnouncementViewsSheetState.build`<br>`lib/screens/archives_screen.dart:244` `_ArchivesScreenState._buildPeriodCard`<br>`lib/screens/backups_screen.dart:975` `_BackupsScreenState._fullDumpCard`<br>`lib/screens/backups_screen.dart:979` `_BackupsScreenState._fullDumpCard`<br>`lib/screens/backups_screen.dart:983` `_BackupsScreenState._fullDumpCard`<br>`lib/screens/backups_screen.dart:1236` `_BackupsScreenState._tile`<br>`lib/screens/benefits_screen.dart:402` `_BenefitsScreenState._card`<br>`lib/screens/benefits_screen.dart:413` `_BenefitsScreenState._card`<br>`lib/screens/boiler_digital_twin_screen.dart:1419` `_StatusAndScenarioBar.build`<br>`lib/screens/boiler_digital_twin_screen.dart:2042` `_RecentEventsCardState.build`<br>`lib/screens/boiler_houses_comparison_screen.dart:487` `_BoilerHousesComparisonScreenState.build`<br>`lib/screens/boiler_houses_comparison_screen.dart:1274` `_BoilerHousesComparisonScreenState._buildDesktopTable`<br>`lib/screens/boiler_houses_comparison_screen.dart:1279` `_BoilerHousesComparisonScreenState._buildDesktopTable`<br>`lib/screens/boiler_houses_comparison_screen.dart:1360` `_BoilerHousesComparisonScreenState._buildMobileCard`<br>`lib/screens/cashier_detail/cashier_detail_screen.dart:2095` `_CashierDetailScreenState._buildPendingOutboxCard`<br>`lib/screens/debt_notices_screen.dart:1207` `_DebtNoticesScreenState._buildCardHeader`<br>`lib/screens/debt_notices_screen.dart:1208` `_DebtNoticesScreenState._buildCardHeader`<br>`lib/screens/debt_notices_screen.dart:1263` `_DebtNoticesScreenState._buildCardHeader`<br>`lib/screens/digital_twin_pilot_kpi_screen.dart:759` `_DigitalTwinPilotKpiScreenState._buildBoilerHouseTableCard`<br>`lib/screens/digital_twin_pilot_kpi_screen.dart:1134` `_BoilerHouseKpiRow.build`<br>`lib/screens/digital_twin_pilot_kpi_screen.dart:1140` `_BoilerHouseKpiRow.build`<br>`lib/screens/digital_twin_pilot_kpi_screen.dart:1202` `_BoilerHouseKpiRow.build`<br>`lib/screens/dossier_review_queue_screen.dart:278` `_DossierReviewQueueScreenState.build`<br>`lib/screens/dossier_review_queue_screen.dart:287` `_DossierReviewQueueScreenState.build`<br>`lib/screens/dossier_review_queue_screen.dart:297` `_DossierReviewQueueScreenState.build`<br>`lib/screens/dossier_review_queue_screen.dart:305` `_DossierReviewQueueScreenState.build`<br>`lib/screens/extra_services_screen.dart:341` `_ExtraServicesScreenState._buildServiceCard`<br>`lib/screens/extra_services_screen.dart:345` `_ExtraServicesScreenState._buildServiceCard`<br>`lib/screens/gis_executors_screen.dart:216` `GisExecutorsScreen._tile`<br>`lib/screens/gis_executors_screen.dart:244` `GisExecutorsScreen._tile`<br>`lib/screens/gis_screen.dart:1640` `_GisScreenState._showWorksSummary`<br>`lib/screens/gis_screen.dart:3035` `_GisScreenState._noticesEntry`<br>`lib/screens/gis_screen.dart:3102` `_GisScreenState._portalPdBatchImportEntry`<br>`lib/screens/gis_screen.dart:3876` `_GisScreenState._buildActiveSectionContent`<br>`lib/screens/gis_screen.dart:4051` `_TemplateCard.build`<br>`lib/screens/gis_screen.dart:4067` `_TemplateCard.build`<br>`lib/screens/gis_screen.dart:4075` `_TemplateCard.build`<br>`lib/screens/house_structure_screen.dart:516` `_HouseStructureScreenState._warningBanner`<br>`lib/screens/house_structure_screen.dart:582` `_HouseStructureScreenState._sectionHeader`<br>`lib/screens/house_structure_screen.dart:689` `_HouseStructureScreenState._entranceCard`<br>`lib/screens/house_structure_screen.dart:696` `_HouseStructureScreenState._entranceCard`<br>`lib/screens/house_structure_screen.dart:797` `_HouseStructureScreenState._liftCard`<br>`lib/screens/import_center/import_center_screen.dart:1868` `_ImportCenterScreenState._showXlsHistory`<br>`lib/screens/import_center/import_center_screen.dart:2362` `_ImportCenterScreenState._overviewBanner`<br>`lib/screens/import_center/import_center_screen.dart:2366` `_ImportCenterScreenState._overviewBanner`<br>`lib/screens/import_center/import_center_screen.dart:2371` `_ImportCenterScreenState._overviewBanner`<br>`lib/screens/import_center/import_center_screen.dart:3079` `_ImportCenterScreenState._xlsOptionsCard`<br>`lib/screens/import_center/import_center_screen.dart:3086` `_ImportCenterScreenState._xlsOptionsCard`<br>`lib/screens/import_center/import_center_screen.dart:3088` `_ImportCenterScreenState._xlsOptionsCard`<br>`lib/screens/import_center/import_center_screen.dart:3413` `_ImportCenterScreenState._dumpPreviewCard`<br>`lib/screens/import_center/import_center_screen.dart:3668` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3671` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3677` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3683` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3689` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3695` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3701` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3707` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3713` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3719` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3724` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3730` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3736` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3742` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3747` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3753` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:3758` `_ImportCenterScreenState._resultCard`<br>`lib/screens/import_center/import_center_screen.dart:4262` `_ImportCenterScreenState._reconciliationSessionTile`<br>`lib/screens/import_center/import_center_screen.dart:4263` `_ImportCenterScreenState._reconciliationSessionTile`<br>`lib/screens/import_center/import_center_screen.dart:4264` `_ImportCenterScreenState._reconciliationSessionTile`<br>`lib/screens/import_center/import_center_screen.dart:4334` `_ImportCenterScreenState._xlsDiagnosticsCard`<br>`lib/screens/import_center/import_center_screen.dart:4339` `_ImportCenterScreenState._xlsDiagnosticsCard`<br>`lib/screens/import_center/import_center_screen.dart:4344` `_ImportCenterScreenState._xlsDiagnosticsCard`<br>`lib/screens/incident_chat_screen.dart:319` `_IncidentChatScreenState.build`<br>`lib/screens/incident_chat_screen.dart:353` `_IncidentChatScreenState.build`<br>`lib/screens/incident_detail_screen.dart:1075` `_IncidentDetailScreenState.build`<br>`lib/screens/incident_detail_screen.dart:1083` `_IncidentDetailScreenState.build`<br>`lib/screens/incident_form_screen.dart:750` `_IncidentFormScreenState._buildForm`<br>`lib/screens/incident_form_screen.dart:762` `_IncidentFormScreenState._buildForm`<br>`lib/screens/incident_form_screen.dart:807` `_IncidentFormScreenState._buildForm`<br>`lib/screens/incident_form_screen.dart:1275` `_IncidentFormScreenState._buildForm`<br>`lib/screens/incident_list_screen.dart:762` `_IncidentListScreenState._buildSummaryAndFiltersBar`<br>`lib/screens/incident_list_screen.dart:779` `_IncidentListScreenState._buildSummaryAndFiltersBar`<br>`lib/screens/incident_list_screen.dart:789` `_IncidentListScreenState._buildSummaryAndFiltersBar`<br>`lib/screens/incident_list_screen.dart:798` `_IncidentListScreenState._buildSummaryAndFiltersBar`<br>`lib/screens/incident_list_screen.dart:808` `_IncidentListScreenState._buildSummaryAndFiltersBar`<br>`lib/screens/incident_list_screen.dart:840` `_IncidentListScreenState._buildSummaryAndFiltersBar`<br>`lib/screens/map_screen.dart:7241` `MapScreenState._buildBoilerHouseItem`<br>`lib/screens/map_screen.dart:7248` `MapScreenState._buildBoilerHouseItem`<br>`lib/screens/map_screen.dart:7509` `MapScreenState._buildLocationItem`<br>`lib/screens/map_screen.dart:7932` `MapScreenState._buildFilterHeader`<br>`lib/screens/map_screen.dart:7943` `MapScreenState._buildFilterHeader`<br>`lib/screens/meters/meter_detail_screen.dart:1073` `_MeterDetailScreenState._buildPassportCard`<br>`lib/screens/meters/meter_detail_screen.dart:1164` `_MeterDetailScreenState._buildPassportCard`<br>`lib/screens/meters/meter_detail_screen.dart:1670` `_MeterDetailScreenState._buildValueRow`<br>`lib/screens/meters/meter_detail_screen.dart:1674` `_MeterDetailScreenState._buildValueRow`<br>`lib/screens/meters/meter_detail_screen.dart:1679` `_MeterDetailScreenState._buildValueRow`<br>`lib/screens/meters/meter_detail_screen.dart:1690` `_MeterDetailScreenState._buildValueRow`<br>`lib/screens/meters/meter_detail_screen.dart:1695` `_MeterDetailScreenState._buildValueRow`<br>`lib/screens/meters/meters_screen.dart:1072` `_MetersScreenState._buildMeterCard`<br>`lib/screens/off_balance_screen.dart:1015` `_OffBalanceScreenState._buildHousesTab`<br>`lib/screens/off_balance_screen.dart:1020` `_OffBalanceScreenState._buildHousesTab`<br>`lib/screens/org_requisites_screen.dart:239` `_OrgRequisitesScreenState.build`<br>`lib/screens/org_requisites_screen.dart:521` `_OrgRequisitesScreenState._buildCard`<br>`lib/screens/organization_form_screen.dart:676` `_OrganizationFormScreenState._buildHeroCard`<br>`lib/screens/organization_form_screen.dart:681` `_OrganizationFormScreenState._buildHeroCard`<br>`lib/screens/organization_form_screen.dart:688` `_OrganizationFormScreenState._buildHeroCard`<br>`lib/screens/organization_form_screen.dart:698` `_OrganizationFormScreenState._buildHeroCard`<br>`lib/screens/organizations_screen.dart:402` `_OrganizationsScreenState._buildSummaryCard`<br>`lib/screens/organizations_screen.dart:409` `_OrganizationsScreenState._buildSummaryCard`<br>`lib/screens/organizations_screen.dart:584` `_OrganizationTile.build`<br>`lib/screens/organizations_screen.dart:590` `_OrganizationTile.build`<br>`lib/screens/organizations_screen.dart:604` `_OrganizationTile.build`<br>`lib/screens/organizations_screen.dart:611` `_OrganizationTile.build`<br>`lib/screens/organizations_screen.dart:617` `_OrganizationTile.build`<br>`lib/screens/organizations_screen.dart:622` `_OrganizationTile.build`<br>`lib/screens/payment_documents_screen.dart:3068` `_PaymentDocumentsScreenState.build`<br>`lib/screens/payment_documents_screen.dart:3130` `_PaymentDocumentsScreenState.build`<br>`lib/screens/payment_documents_screen.dart:3908` `_PaymentDocumentsScreenState._buildDocumentCard`<br>`lib/screens/payment_documents_screen.dart:3997` `_PaymentDocumentsScreenState._buildDocumentCard`<br>`lib/screens/payment_documents_screen.dart:4046` `_PaymentDocumentsScreenState._buildDocumentCard`<br>`lib/screens/payment_documents_screen.dart:4052` `_PaymentDocumentsScreenState._buildDocumentCard`<br>`lib/screens/pd_extra_screen.dart:659` `_PdExtraScreenState._header`<br>`lib/screens/profile_screen.dart:527` `_ProfileScreenState._buildContent`<br>`lib/screens/profile_screen.dart:862` `_ProfileScreenState._buildPermissionRow`<br>`lib/screens/reports/custom_report_screen.dart:545` `_CustomReportScreenState._buildConfigurator`<br>`lib/screens/reports/custom_report_screen.dart:1027` `_CustomReportScreenState._showPeriodPicker`<br>`lib/screens/reports/custom_report_screen.dart:1402` `_CustomReportScreenState._filterChipWidget`<br>`lib/screens/reports/payments_register_screen.dart:807` `_PaymentsRegisterScreenState._openPaymentDetailSheet`<br>`lib/screens/reports/payments_register_screen.dart:825` `_PaymentsRegisterScreenState._openPaymentDetailSheet`<br>`lib/screens/reports/payments_register_screen.dart:1645` `_PaymentsRegisterScreenState._buildKpiSummary`<br>`lib/screens/reports/payments_register_screen.dart:1664` `_PaymentsRegisterScreenState._buildKpiSummary`<br>`lib/screens/reports/payments_register_screen.dart:1678` `_PaymentsRegisterScreenState._buildKpiSummary`<br>`lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:826` `_AgingBucketPaymentsSheetState._buildResidentsTab`<br>`lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:831` `_AgingBucketPaymentsSheetState._buildResidentsTab`<br>`lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:836` `_AgingBucketPaymentsSheetState._buildResidentsTab`<br>`lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:841` `_AgingBucketPaymentsSheetState._buildResidentsTab`<br>`lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:846` `_AgingBucketPaymentsSheetState._buildResidentsTab`<br>`lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:851` `_AgingBucketPaymentsSheetState._buildResidentsTab`<br>`lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:1609` `_AgingBucketPaymentsSheetState._buildPaymentsTab`<br>`lib/screens/reports/report_sections/best_payers_section.dart:94` `BestPayersSection.build`<br>`lib/screens/reports/report_sections/cashier_sections.dart:288` `PaymentsRegisterSection.build`<br>`lib/screens/reports/report_sections/cashier_sections.dart:293` `PaymentsRegisterSection.build`<br>`lib/screens/reports/report_sections/cashier_sections.dart:351` `PaymentsRegisterSection._entry`<br>`lib/screens/reports/report_sections/cashier_sections.dart:517` `PaymentStructureSection.build`<br>`lib/screens/reports/report_sections/cashier_sections.dart:522` `PaymentStructureSection.build`<br>`lib/screens/reports/report_sections/cashier_sections.dart:933` `DebtDistributionSection.build`<br>`lib/screens/reports/report_sections/cashier_sections.dart:938` `DebtDistributionSection.build`<br>`lib/screens/reports/report_sections/dynamics_section.dart:106` `DynamicsSection.build`<br>`lib/screens/reports/report_sections/dynamics_section.dart:107` `DynamicsSection.build`<br>`lib/screens/reports/report_sections/dynamics_section.dart:219` `DynamicsSection._pill`<br>`lib/screens/reports/report_sections/payments_section.dart:112` `PaymentsSection.build`<br>`lib/screens/reports/report_sections/section_card.dart:133` `ChannelsReconciliationBlock.build`<br>`lib/screens/reports/report_sections/section_card.dart:378` `_BalanceAdjustmentBlockState.build`<br>`lib/screens/reports/report_sections/services_section.dart:73` `ServicesSection.build`<br>`lib/screens/reports/report_sections/summary_section.dart:115` `SummarySection.build`<br>`lib/screens/reports/report_sections/top_debtors_section.dart:91` `TopDebtorsSection.build`<br>`lib/screens/reports/report_sections/top_debtors_section.dart:96` `TopDebtorsSection.build`<br>`lib/screens/reports/report_sections/top_debtors_section.dart:98` `TopDebtorsSection.build`<br>`lib/screens/reports/report_sections/top_debtors_section.dart:100` `TopDebtorsSection.build`<br>`lib/screens/reports/report_sections/trend_section.dart:77` `TrendSection.build`<br>`lib/screens/reports_screen.dart:515` `_ReportsScreenState._buildFilters`<br>`lib/screens/reports_screen.dart:2948` `_ReportsScreenState._badge`<br>`lib/screens/reports_screen.dart:4039` `_ReportsScreenState._buildBenefitStatsResult`<br>`lib/screens/reports_screen.dart:4844` `_ReportsScreenState._showPeriodPicker`<br>`lib/screens/reports_screen.dart:5147` `_HouseDetailViewState._results`<br>`lib/screens/reports_screen.dart:5152` `_HouseDetailViewState._results`<br>`lib/screens/reports_screen.dart:5157` `_HouseDetailViewState._results`<br>`lib/screens/reports_screen.dart:5162` `_HouseDetailViewState._results`<br>`lib/screens/resident_dossier_screen.dart:912` `_ResidentDossierScreenState._buildStatusAndCompletenessCard`<br>`lib/screens/resident_dossier_screen.dart:917` `_ResidentDossierScreenState._buildStatusAndCompletenessCard`<br>`lib/screens/resident_dossier_screen.dart:1255` `_ResidentDossierScreenState._buildDocumentRow`<br>`lib/screens/residents_management_screen.dart:299` `_ResidentsManagementScreenState.build`<br>`lib/screens/residents_management_screen.dart:582` `_ResidentsManagementScreenState._buildCard`<br>`lib/screens/server_list_screen.dart:462` `_ServerTile.build`<br>`lib/screens/server_list_screen.dart:473` `_ServerTile.build`<br>`lib/screens/settings_screen.dart:2936` `_SettingsScreenState._buildProfileHeroCard`<br>`lib/screens/settings_screen.dart:3870` `_UserManagementScreenState._buildUserTile`<br>`lib/screens/settings_screen.dart:4371` `UserProfileScreen.build`<br>`lib/screens/settings_screen.dart:4375` `UserProfileScreen.build`<br>`lib/screens/settings_screen.dart:5839` `_OrganizationFunctionScreenState.build`<br>`lib/screens/subsidies_screen.dart:335` `_SubsidiesScreenState.build`<br>`lib/screens/subsidies_screen.dart:341` `_SubsidiesScreenState.build`<br>`lib/screens/subsidies_screen.dart:575` `_SubsidiesScreenState._buildCard`<br>`lib/screens/sync_queue_screen.dart:893` `_ChangeTile.build`<br>`lib/screens/tariffs_screen.dart:398` `_TariffsScreenState._buildBody`<br>`lib/screens/tariffs_screen.dart:463` `_TariffsScreenState._buildTariffCard`<br>`lib/screens/tariffs_screen.dart:465` `_TariffsScreenState._buildTariffCard`<br>`lib/screens/tariffs_screen.dart:470` `_TariffsScreenState._buildTariffCard`<br>`lib/screens/whatsapp_broadcast_screen.dart:3323` `_WhatsappBroadcastScreenState._buildRecipientsTab`<br>`lib/screens/whatsapp_broadcast_screen.dart:3330` `_WhatsappBroadcastScreenState._buildRecipientsTab`<br>`lib/screens/whatsapp_broadcast_screen.dart:3338` `_WhatsappBroadcastScreenState._buildRecipientsTab`<br>`lib/screens/whatsapp_broadcast_screen.dart:3345` `_WhatsappBroadcastScreenState._buildRecipientsTab`<br>`lib/screens/whatsapp_broadcast_screen.dart:3352` `_WhatsappBroadcastScreenState._buildRecipientsTab`<br>`lib/screens/whatsapp_broadcast_screen.dart:5154` `_WhatsappBroadcastScreenState._buildCampaignCard`<br>`lib/screens/whatsapp_broadcast_screen.dart:5159` `_WhatsappBroadcastScreenState._buildCampaignCard`<br>`lib/screens/whatsapp_broadcast_screen.dart:5200` `_WhatsappBroadcastScreenState._buildCampaignCard`<br>`lib/screens/whatsapp_broadcast_screen.dart:5206` `_WhatsappBroadcastScreenState._buildCampaignCard`<br>`lib/screens/whatsapp_broadcast_screen.dart:7589` `_WhatsappBroadcastScreenState._buildMonthlyAccountCard`<br>`lib/screens/whatsapp_broadcast_screen.dart:7799` `_WhatsappBroadcastScreenState._buildMonthlyAccountCard`<br>`lib/screens/whatsapp_broadcast_screen.dart:7882` `_WhatsappBroadcastScreenState._buildMonthlyAccountCard`<br>`lib/screens/whatsapp_broadcast_screen.dart:11911` `_WhatsappCampaignDetailSheetState.build`<br>`lib/screens/whatsapp_broadcast_screen.dart:12099` `_WhatsappCampaignDetailSheetState.build`<br>`lib/widgets/boiler_house/boiler_house_detail_sheet.dart:459` `_BoilerHouseDetailSheetState.build`<br>`lib/widgets/boiler_house/boiler_house_detail_sheet.dart:607` `_BoilerHouseDetailSheetState.build`<br>`lib/widgets/boiler_house/boiler_house_detail_sheet.dart:1476` `_BoilerHouseEquipmentCard.build`<br>`lib/widgets/boiler_house/boiler_house_detail_sheet.dart:1482` `_BoilerHouseEquipmentCard.build`<br>`lib/widgets/boiler_house/boiler_house_detail_sheet.dart:1487` `_BoilerHouseEquipmentCard.build`<br>`lib/widgets/boiler_house/boiler_house_detail_sheet.dart:1493` `_BoilerHouseEquipmentCard.build`<br>`lib/widgets/boiler_house/boiler_house_detail_sheet.dart:1644` `_BoilerHouseEquipmentCard.build`<br>`lib/widgets/boiler_house/digital_twin/boiler_live_telemetry_banner.dart:193` `BoilerLiveTelemetryBanner.build`<br>`lib/widgets/boiler_house/digital_twin/ios_telemetry_trend_sheet.dart:595` `_IosTelemetryTrendSheetState.build`<br>`lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:2436` `_TelemetrySettingsSheetState._buildCommissioningTab`<br>`lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:2725` `_TelemetrySettingsSheetState._buildDataQualityTab`<br>`lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:2870` `_TelemetrySettingsSheetState._buildDataQualityTab`<br>`lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:2877` `_TelemetrySettingsSheetState._buildDataQualityTab`<br>`lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:2884` `_TelemetrySettingsSheetState._buildDataQualityTab`<br>`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:970` `_AppealCard.build`<br>`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:972` `_AppealCard.build`<br>`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:973` `_AppealCard.build`<br>`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:1100` `_AppealCard.build`<br>`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:1110` `_AppealCard.build`<br>`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:1115` `_AppealCard.build`<br>`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:1483` `_IncidentTelemetryVerificationCardState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:1485` `_IncidentTelemetryVerificationCardState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:1490` `_IncidentTelemetryVerificationCardState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:1626` `_IncidentTelemetryVerificationCardState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:1636` `_IncidentTelemetryVerificationCardState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart:1641` `_IncidentTelemetryVerificationCardState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:621` `_TwinEfficiencyTabState._buildHeaderBar`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:627` `_TwinEfficiencyTabState._buildHeaderBar`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:634` `_TwinEfficiencyTabState._buildHeaderBar`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:974` `_TwinEfficiencyTabState._buildResourceBalanceCard`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:1257` `_TwinEfficiencyTabState._buildOrgRatingView`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:1389` `_TwinEfficiencyTabState._buildOrgRatingView`<br>`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:1943` `_EfficiencyKpiCard.build`<br>`lib/widgets/boiler_house/digital_twin/twin_equipment_tab.dart:234` `_TwinEquipmentTabState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_equipment_tab.dart:349` `_TwinEquipmentTabState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_equipment_tab.dart:721` `_EquipmentUnitCard.build`<br>`lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart:1276` `_JournalDesktopRow.build`<br>`lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart:1278` `_JournalDesktopRow.build`<br>`lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart:1332` `_JournalDesktopRow.build`<br>`lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart:1425` `_JournalMobileCard.build`<br>`lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart:1426` `_JournalMobileCard.build`<br>`lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart:1428` `_JournalMobileCard.build`<br>`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:581` `_TwinMaintenanceTabState.build`<br>`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:1299` `_UnitRuntimeBarRow.build`<br>`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:1392` `_MaintenanceTaskRow.build`<br>`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:1541` `_VerificationRow.build`<br>`lib/widgets/boiler_house/digital_twin/twin_shell_sections.dart:718` `TwinDesktopSummaryPanel.build`<br>`lib/widgets/boiler_house/digital_twin/twin_shell_sections.dart:835` `TwinDesktopSummaryPanel.build`<br>`lib/widgets/charge_breakdown.dart:87` `ChargeBreakdownCard.build`<br>`lib/widgets/debt_backfill_dialog.dart:1071` `_DebtBackfillDialogState._buildPreviewSummary`<br>`lib/widgets/debt_backfill_dialog.dart:1072` `_DebtBackfillDialogState._buildPreviewSummary`<br>`lib/widgets/debt_backfill_dialog.dart:1073` `_DebtBackfillDialogState._buildPreviewSummary`<br>`lib/widgets/debt_backfill_dialog.dart:1074` `_DebtBackfillDialogState._buildPreviewSummary`<br>`lib/widgets/debt_backfill_dialog.dart:1078` `_DebtBackfillDialogState._buildPreviewSummary`<br>`lib/widgets/debt_backfill_dialog.dart:1086` `_DebtBackfillDialogState._buildPreviewSummary`<br>`lib/widgets/equipment/equipment_unit_detail_sheet.dart:504` `_EquipmentUnitDetailSheetState.build`<br>`lib/widgets/equipment/equipment_unit_detail_sheet.dart:1721` `_EquipmentUnitDetailSheetState._buildComponentCard`<br>`lib/widgets/equipment/equipment_unit_detail_sheet.dart:2048` `_EquipmentUnitDetailSheetState._buildHistoryTab`<br>`lib/widgets/equipment/incident_equipment_defects_card.dart:283` `_IncidentEquipmentDefectsCardState.build`<br>`lib/widgets/equipment/incident_equipment_defects_card.dart:535` `_IncidentEquipmentDefectsCardState.build`<br>`lib/widgets/equipment/incident_equipment_defects_card.dart:668` `_IncidentEquipmentDefectsCardState._buildDefectTile`<br>`lib/widgets/finance_audit_card.dart:67` `FinanceAuditCard.build`<br>`lib/widgets/gis_appeals_actions.dart:539` `runGisAppealsExport`<br>`lib/widgets/gis_appeals_actions.dart:547` `runGisAppealsExport`<br>`lib/widgets/gis_payment_docs_actions.dart:527` `runGisPaymentDocsExport`<br>`lib/widgets/gis_payment_docs_actions.dart:535` `runGisPaymentDocsExport`<br>`lib/widgets/gis_payment_docs_actions.dart:541` `runGisPaymentDocsExport`<br>`lib/widgets/house_detail/house_boiler_card.dart:120` `HouseBoilerCard.build`<br>`lib/widgets/house_detail/house_detail_sheet.dart:885` `_HouseDetailSheetState._buildQuickActions`<br>`lib/widgets/house_detail/house_detail_sheet.dart:974` `_HouseDetailSheetState._buildQuickActions`<br>`lib/widgets/house_detail/house_detail_sheet.dart:982` `_HouseDetailSheetState._buildQuickActions`<br>`lib/widgets/house_detail/house_incidents_card.dart:183` `_HouseIncidentsCardState.build`<br>`lib/widgets/house_detail/house_incidents_card.dart:189` `_HouseIncidentsCardState.build`<br>`lib/widgets/house_detail/house_incidents_card.dart:632` `_IncidentListItem.build`<br>`lib/widgets/house_detail/house_incidents_card.dart:638` `_IncidentListItem.build`<br>`lib/widgets/house_detail/house_incidents_card.dart:763` `_IncidentListItem.build`<br>`lib/widgets/house_detail/house_incidents_card.dart:769` `_IncidentListItem.build`<br>`lib/widgets/house_detail/house_incidents_card.dart:775` `_IncidentListItem.build`<br>`lib/widgets/house_detail/house_incidents_pdf_sheet.dart:558` `_HouseIncidentsPdfSheetState.build`<br>`lib/widgets/house_detail/house_info_card.dart:238` `HouseInfoCard.build`<br>`lib/widgets/house_detail/house_info_card.dart:244` `HouseInfoCard.build`<br>`lib/widgets/house_detail/house_info_card.dart:250` `HouseInfoCard.build`<br>`lib/widgets/house_detail/house_info_card.dart:256` `HouseInfoCard.build`<br>`lib/widgets/house_detail/house_media_docs.dart:279` `_HousePhotosCardState.build`<br>`lib/widgets/house_form_dialog.dart:2335` `_HouseFormDialogState._buildDialog`<br>`lib/widgets/house_form_dialog.dart:2857` `_HouseFormDialogState._buildLinkRow`<br>`lib/widgets/house_form_dialog.dart:4290` `_SectionHeader.build`<br>`lib/widgets/house_incident_form_dialog.dart:268` `_HouseIncidentFormDialogState._buildDialog`<br>`lib/widgets/house_incident_form_dialog.dart:603` `_HouseIncidentFormDialogState._buildDialog`<br>`lib/widgets/house_incident_form_dialog.dart:697` `_HouseIncidentFormDialogState._buildDialog`<br>`lib/widgets/house_incident_form_dialog.dart:727` `_HouseIncidentFormDialogState._buildDialog`<br>`lib/widgets/house_incident_form_dialog.dart:1623` `_HouseIncidentFormDialogState._buildPhotosSection`<br>`lib/widgets/house_selection_dialog.dart:788` `_HouseSelectionDialogState.build`<br>`lib/widgets/house_selection_dialog.dart:1133` `_HouseSelectionDialogState._buildHouseCard`<br>`lib/widgets/house_selection_dialog.dart:1139` `_HouseSelectionDialogState._buildHouseCard`<br>`lib/widgets/house_work_plans_screen.dart:568` `_HouseWorkPlansScreenState.build`<br>`lib/widgets/house_work_plans_screen.dart:572` `_HouseWorkPlansScreenState.build`<br>`lib/widgets/house_work_plans_screen.dart:579` `_HouseWorkPlansScreenState.build`<br>`lib/widgets/house_work_plans_screen.dart:811` `_HouseWorkPlansScreenState._yearSelector`<br>`lib/widgets/house_work_plans_screen.dart:1263` `_PlanCardState.build`<br>`lib/widgets/house_work_reports_screen.dart:620` `_HouseWorkReportsScreenState.build`<br>`lib/widgets/house_work_reports_screen.dart:624` `_HouseWorkReportsScreenState.build`<br>`lib/widgets/house_work_reports_screen.dart:631` `_HouseWorkReportsScreenState.build`<br>`lib/widgets/house_work_reports_screen.dart:740` `_HouseWorkReportsScreenState._periodSelector`<br>`lib/widgets/house_work_reports_screen.dart:751` `_HouseWorkReportsScreenState._periodSelector`<br>`lib/widgets/house_works_screen.dart:577` `_HouseWorksScreenState.build`<br>`lib/widgets/house_works_screen.dart:581` `_HouseWorksScreenState.build`<br>`lib/widgets/house_works_screen.dart:588` `_HouseWorksScreenState.build`<br>`lib/widgets/import_preview_manager.dart:2630` `_StickySummaryBar.build`<br>`lib/widgets/import_preview_manager.dart:2634` `_StickySummaryBar.build`<br>`lib/widgets/import_preview_manager.dart:2639` `_StickySummaryBar.build`<br>`lib/widgets/import_preview_manager.dart:2643` `_StickySummaryBar.build`<br>`lib/widgets/import_preview_manager.dart:2648` `_StickySummaryBar.build`<br>`lib/widgets/incident_card.dart:703` `_IncidentCardState._buildSections`<br>`lib/widgets/incident_card.dart:714` `_IncidentCardState._buildSections`<br>`lib/widgets/incident_card.dart:723` `_IncidentCardState._buildSections`<br>`lib/widgets/incident_card.dart:733` `_IncidentCardState._buildSections`<br>`lib/widgets/incident_card.dart:831` `_IncidentCardState._buildStatusBadge`<br>`lib/widgets/incident_card.dart:875` `_IncidentCardState._buildOverdueBadge`<br>`lib/widgets/incident_card.dart:886` `_IncidentCardState._buildTelemetryBadges`<br>`lib/widgets/incident_card.dart:895` `_IncidentCardState._buildTelemetryBadges`<br>`lib/widgets/incident_card.dart:906` `_IncidentCardState._buildTelemetryBadges`<br>`lib/widgets/incident_card.dart:915` `_IncidentCardState._buildTelemetryBadges`<br>`lib/widgets/incident_card.dart:924` `_IncidentCardState._buildTelemetryBadges`<br>`lib/widgets/incident_detail/affected_houses_card.dart:94` `AffectedHousesCard.build`<br>`lib/widgets/incident_detail/appeal_topic.dart:23` `AppealTopic.build`<br>`lib/widgets/incident_detail/boiler_house_info_card.dart:132` `BoilerHouseInfoCard.build`<br>`lib/widgets/incident_detail/boiler_house_info_card.dart:231` `BoilerHouseInfoCard.build`<br>`lib/widgets/incident_detail/boiler_house_info_card.dart:316` `BoilerHouseInfoCard._buildBoilerUnitRow`<br>`lib/widgets/incident_detail/gis_appeal_card.dart:691` `_GisAppealCardState.build`<br>`lib/widgets/incident_detail/gis_appeal_card.dart:699` `_GisAppealCardState.build`<br>`lib/widgets/incident_detail/gis_appeal_card.dart:704` `_GisAppealCardState.build`<br>`lib/widgets/incident_detail/incident_activity_card.dart:61` `_IncidentActivityCardState.build`<br>`lib/widgets/incident_detail/incident_attachments_card.dart:588` `_IncidentAttachmentsCardState.build.buildHeader`<br>`lib/widgets/incident_detail/incident_chat_card.dart:168` `_IncidentChatCardState.build`<br>`lib/widgets/incident_detail/incident_chat_card.dart:213` `_IncidentChatCardState.build`<br>`lib/widgets/incident_detail/incident_header_card.dart:269` `IncidentHeaderCard.build`<br>`lib/widgets/incident_detail/incident_header_card.dart:275` `IncidentHeaderCard.build`<br>`lib/widgets/incident_detail/incident_header_card.dart:292` `IncidentHeaderCard.build`<br>`lib/widgets/incident_detail/incident_header_card.dart:298` `IncidentHeaderCard.build`<br>`lib/widgets/incident_detail/incident_header_card.dart:304` `IncidentHeaderCard.build`<br>`lib/widgets/incident_detail/incident_header_card.dart:309` `IncidentHeaderCard.build`<br>`lib/widgets/incident_detail/incident_header_card.dart:315` `IncidentHeaderCard.build`<br>`lib/widgets/incident_detail/incident_header_card.dart:494` `IncidentHeaderCard.build`<br>`lib/widgets/incident_detail/incident_header_card.dart:500` `IncidentHeaderCard.build`<br>`lib/widgets/incident_detail/incident_header_card.dart:506` `IncidentHeaderCard.build`<br>`lib/widgets/incident_detail/incident_photos_card.dart:421` `_IncidentPhotosCardState.build.buildHeader`<br>`lib/widgets/management_company_selection_dialog.dart:269` `_ManagementCompanySelectionDialogState._buildCompanyCard`<br>`lib/widgets/management_company_selection_dialog.dart:275` `_ManagementCompanySelectionDialogState._buildCompanyCard`<br>`lib/widgets/meters/meter_gis_exchange_sheet.dart:1698` `_MeterGisExchangeSheetState._buildImportTab`<br>`lib/widgets/meters/meter_gis_exchange_sheet.dart:1699` `_MeterGisExchangeSheetState._buildImportTab`<br>`lib/widgets/meters/meter_gis_exchange_sheet.dart:1703` `_MeterGisExchangeSheetState._buildImportTab`<br>`lib/widgets/meters/meter_gis_exchange_sheet.dart:1707` `_MeterGisExchangeSheetState._buildImportTab`<br>`lib/widgets/meters/meter_help_sheet.dart:1622` `_MeterHelpSheetState._buildTopicCard`<br>`lib/widgets/meters/meter_help_sheet.dart:1627` `_MeterHelpSheetState._buildTopicCard`<br>`lib/widgets/sync_center_sheet.dart:470` `_SyncCenterSheetState._buildOutboxCard`<br>`lib/widgets/sync_center_sheet.dart:474` `_SyncCenterSheetState._buildOutboxCard`<br>`lib/widgets/sync_center_sheet.dart:638` `_SyncCenterSheetState._buildLegacyChangeCard`<br>`lib/widgets/sync_center_sheet.dart:639` `_SyncCenterSheetState._buildLegacyChangeCard`<br>`lib/widgets/user_profile_sheet.dart:89` `UserProfileSheet.build`<br>`lib/widgets/websocket_diagnostics_sheet.dart:560` `_WebSocketDiagnosticsSheetState._buildLocalClientCard`<br>`lib/widgets/websocket_diagnostics_sheet.dart:1383` `_SectionTitle.build`<br>`lib/widgets/websocket_diagnostics_sheet.dart:1553` `_OnlineUserCard.build`<br>`lib/widgets/websocket_diagnostics_sheet.dart:1641` `_OnlineUserCard.build`<br>`lib/widgets/websocket_diagnostics_sheet.dart:1717` `_ReasonCard.build`<br>`lib/widgets/websocket_diagnostics_sheet.dart:1782` `_DisconnectEventCard.build` |
| `LegalCaseSheet` | `lib/widgets/legal_case_sheet.dart:64` | `lib/widgets/legal_case_sheet.dart:49` `showLegalCaseSheet` |
| `LiveBillingForm` | `lib/widgets/live_billing_form.dart:11` | `lib/screens/benefits_screen.dart:546` `_BenefitsScreenState._edit`<br>`lib/screens/extra_services_screen.dart:397` `_ExtraServicesScreenState._editService`<br>`lib/screens/subsidies_screen.dart:1299` `_SubsidiesScreenState._showEditDialog`<br>`lib/screens/tariffs_screen.dart:740` `_TariffsScreenState._editTariff` |
| `_LogoutConfirmDialog` | `lib/widgets/logout_confirm.dart:25` | `lib/widgets/logout_confirm.dart:16` `confirmLogout` |
| `ManagementCompanySelectionDialog` | `lib/widgets/management_company_selection_dialog.dart:10` | `lib/widgets/house_form_dialog.dart:1475` `_HouseFormDialogState._selectManagementCompany` |
| `_MonthYearPickerDialog` | `lib/widgets/month_year_picker_dialog.dart:66` | `lib/widgets/month_year_picker_dialog.dart:56` `showMonthYearPickerDialog` |
| `_InstallDialog` | `lib/widgets/native_update_panel.dart:181` | `lib/widgets/native_update_panel.dart:154` `NativeUpdatePanel.build` |
| `IncidentHouseSheet` | `lib/widgets/paged_incident_houses.dart:17` | `lib/screens/incident_form_screen.dart:2289` `_IncidentFormScreenState._showHouseSelector`<br>`lib/widgets/house_incident_form_dialog.dart:2122` `_HouseIncidentFormDialogState._showHouseSelector`<br>`lib/widgets/paged_incident_houses.dart:155` `_PagedIncidentHousesState.build` |
| `PagedIncidentHouses` | `lib/widgets/paged_incident_houses.dart:79` | `lib/screens/incident_form_screen.dart:2211` `_IncidentFormScreenState._showHouseSelector`<br>`lib/widgets/house_incident_form_dialog.dart:2052` `_HouseIncidentFormDialogState._showHouseSelector` |
| `_DocumentActionsSheet` | `lib/widgets/payment_document_actions.dart:189` | `lib/widgets/payment_document_actions.dart:181` `showDocumentActions` |
| `PulseReviewBatchDialog` | `lib/widgets/pulse_review_batch_dialog.dart:8` | `lib/screens/pulse_review_queue_screen.dart:350` `_PulseReviewQueueScreenState._runBatch` |
| `ReceiptReconcileSheet` | `lib/widgets/receipt_reconcile_sheet.dart:362` | `lib/widgets/receipt_reconcile_sheet.dart:327` `showReceiptReconcileSheet` |
| `ResidentFormSheet` | `lib/widgets/resident_form_sheet.dart:32` | `lib/widgets/resident_form_sheet.dart:28` `showResidentFormSheet` |
| `_SearchablePickerSheet` | `lib/widgets/resident_form_sheet.dart:1521` | `lib/widgets/resident_form_sheet.dart:1507` `_showSearchablePickerSheet` |
| `_ValuePickerSheet` | `lib/widgets/select_with_custom_input.dart:460` | `lib/widgets/select_with_custom_input.dart:421` `_SelectWithCustomInputState._openPicker` |
| `_SkippedChargesDialog` | `lib/widgets/skipped_charges_report.dart:20` | `lib/widgets/skipped_charges_report.dart:13` `showSkippedCharges` |
| `SyncCenterSheet` | `lib/widgets/sync_center_sheet.dart:36` | `lib/widgets/sync_center_sheet.dart:26` `showSyncCenterSheet` |
| `WebSocketDiagnosticsSheet` | `lib/widgets/websocket_diagnostics_sheet.dart:224` | `lib/widgets/websocket_diagnostics_sheet.dart:28` `showWebSocketDiagnosticsSheet` |
| `_DirectorDialog` | `lib/widgets/whatsapp_director_settings.dart:85` | `lib/widgets/whatsapp_director_settings.dart:63` `WhatsappDirectorSettings._open` |
| `_WhatsappGroupPulseDialog` | `lib/widgets/whatsapp_groups_widgets.dart:39` | `lib/widgets/whatsapp_groups_widgets.dart:32` `confirmWhatsappGroupPulse` |
| `WhatsappGroupSettingsSheet` | `lib/widgets/whatsapp_groups_widgets.dart:541` | `lib/screens/whatsapp_broadcast_screen.dart:5604` `_WhatsappBroadcastScreenState._openGroupSettingsSheet` |
| `WhatsappGroupActivitySheet` | `lib/widgets/whatsapp_groups_widgets.dart:1267` | `lib/screens/whatsapp_broadcast_screen.dart:5624` `_WhatsappBroadcastScreenState._openGroupActivitySheet` |
| `_ScheduleNote` | `lib/widgets/whatsapp_payment_preview.dart:81` | `lib/widgets/whatsapp_payment_preview.dart:58` `WhatsappPaymentPreview.build`<br>`lib/widgets/whatsapp_payment_preview.dart:202` `confirmWhatsappPayment` |
| `_PaymentTotals` | `lib/widgets/whatsapp_payment_preview.dart:102` | `lib/widgets/whatsapp_payment_preview.dart:71` `WhatsappPaymentPreview.build`<br>`lib/widgets/whatsapp_payment_preview.dart:203` `confirmWhatsappPayment` |
| `_SubscriptionDialog` | `lib/widgets/whatsapp_subscription_link.dart:110` | `lib/widgets/whatsapp_subscription_link.dart:86` `_WhatsappSubscriptionLinkState._open` |
| `WorkLocationResult` | `lib/widgets/work_location_result.dart:24` | `lib/widgets/work_location_result.dart:20` `showWorkLocation` |

### widgets/boiler_house

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `BoilerHouseDetailSheet` | `lib/widgets/boiler_house/boiler_house_detail_sheet.dart:95` | `lib/widgets/boiler_house/boiler_house_detail_sheet.dart:79` `showBoilerHouseDetailSheet` |
| `IosTelemetryTrendSheet` | `lib/widgets/boiler_house/digital_twin/ios_telemetry_trend_sheet.dart:64` | `lib/screens/boiler_digital_twin_screen.dart:752` `_BoilerDigitalTwinScreenState._buildSectionViewport`<br>`lib/widgets/boiler_house/digital_twin/ios_telemetry_trend_sheet.dart:50` `showIosTelemetryTrendSheet` |
| `TelemetrySettingsSheet` | `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:43` | `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:35` `showTelemetrySettingsSheet` |
| `_BenchmarksEditorDialog` | `lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:2291` | `lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart:279` `_TwinEfficiencyTabState._openBenchmarksDialog` |
| `_CompleteMaintenanceDialog` | `lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:716` | `lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:134` `_TwinMaintenanceTabState._handleCompleteTask` |
| `_CreateMaintenanceTaskDialog` | `lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:898` | `lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart:179` `_TwinMaintenanceTabState._openCreateTaskDialog` |

### widgets/equipment

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_ComponentReplaceDialog` | `lib/widgets/equipment/component_replace_dialog.dart:70` | `lib/widgets/equipment/component_replace_dialog.dart:26` `showComponentReplaceDialog` |
| `EquipmentUnitDetailSheet` | `lib/widgets/equipment/equipment_unit_detail_sheet.dart:61` | `lib/widgets/equipment/equipment_unit_detail_sheet.dart:41` `showEquipmentUnitDetailSheet` |
| `_CreateEquipmentUnitDialog` | `lib/widgets/equipment/equipment_unit_detail_sheet.dart:2194` | `lib/widgets/equipment/equipment_unit_detail_sheet.dart:57` `showCreateEquipmentUnitDialog` |
| `_EditUnitPassportDialog` | `lib/widgets/equipment/equipment_unit_detail_sheet.dart:2569` | `lib/widgets/equipment/equipment_unit_detail_sheet.dart:332` `_EquipmentUnitDetailSheetState._editUnitPassport` |
| `_ComponentFormDialog` | `lib/widgets/equipment/equipment_unit_detail_sheet.dart:2839` | `lib/widgets/equipment/equipment_unit_detail_sheet.dart:297` `_EquipmentUnitDetailSheetState._openComponentForm` |
| `IncidentEquipmentDefectPicker` | `lib/widgets/equipment/incident_equipment_defect_picker.dart:30` | `lib/screens/incident_form_screen.dart:1880` `_IncidentFormScreenState._buildBoilerSection`<br>`lib/widgets/house_incident_form_dialog.dart:1842` `_HouseIncidentFormDialogState._buildBoilerSection` |

### widgets/heating_network

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_QuickPipeBrushPicker` | `lib/widgets/heating_network/network_editor_overlay.dart:2001` | `lib/widgets/heating_network/network_editor_overlay.dart:1477` `NetworkEditorOverlay._buildBottomActions` |
| `_NetworkDrawingHelpSheet` | `lib/widgets/heating_network/network_editor_overlay.dart:2358` | `lib/widgets/heating_network/network_editor_overlay.dart:2354` `showNetworkDrawingHelpSheet` |
| `NetworkNodeSheet` | `lib/widgets/heating_network/network_node_sheet.dart:35` | `lib/screens/map_screen.dart:3084` `MapScreenState._openNodeSheet` |
| `PipeSegmentSheet` | `lib/widgets/heating_network/pipe_segment_sheet.dart:38` | `lib/screens/map_screen.dart:2976` `MapScreenState._openSegmentSheet` |
| `_AddInspectionDialog` | `lib/widgets/heating_network/pipe_segment_sheet.dart:3030` | `lib/widgets/heating_network/pipe_segment_sheet.dart:579` `_PipeSegmentSheetState._showAddInspectionDialog` |
| `SegmentEndNodePickerSheet` | `lib/widgets/heating_network/segment_end_node_picker.dart:94` | `lib/widgets/heating_network/segment_end_node_picker.dart:90` `showSegmentEndNodePicker` |

### widgets/house_detail

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_HouseDetailSheet` | `lib/widgets/house_detail/house_detail_sheet.dart:68` | `lib/widgets/house_detail/house_detail_sheet.dart:55` `showHouseDetailSheet`<br>`lib/widgets/house_detail/house_detail_sheet.dart:378` `_HouseDetailSheetState._openSource` |
| `_HouseIncidentsPdfSheet` | `lib/widgets/house_detail/house_incidents_pdf_sheet.dart:69` | `lib/widgets/house_detail/house_incidents_pdf_sheet.dart:37` `showHouseIncidentsPdfSheet` |
| `_HouseDocumentsSheet` | `lib/widgets/house_detail/house_media_docs.dart:598` | `lib/widgets/house_detail/house_media_docs.dart:591` `showHouseDocumentsSheet` |

### widgets/incident_detail

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_AttachmentSourceSheet` | `lib/widgets/incident_detail/chat_attachment_picker.dart:143` | `lib/widgets/incident_detail/chat_attachment_picker.dart:40` `ChatAttachmentButton._pick` |
| `_RecordVoice` | `lib/widgets/incident_detail/chat_attachment_picker.dart:423` | `lib/widgets/incident_detail/chat_attachment_picker.dart:50` `ChatAttachmentButton._pick` |
| `_GisPretrialConfirmationDialog` | `lib/widgets/incident_detail/gis_pretrial_confirmation.dart:34` | `lib/widgets/incident_detail/gis_pretrial_confirmation.dart:24` `showGisPretrialConfirmation` |
| `_AccountDialog` | `lib/widgets/incident_detail/gis_pretrial_panel.dart:733` | `lib/widgets/incident_detail/gis_pretrial_panel.dart:259` `GisPretrialPanel._pickAccount` |
| `_Picker` | `lib/widgets/incident_detail/incident_whatsapp.dart:925` | `lib/widgets/incident_detail/incident_whatsapp.dart:253` `_PanelState.build` |

### widgets/meters

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `MeterFormSheet` | `lib/widgets/meters/meter_form_sheet.dart:90` | `lib/widgets/meters/meter_form_sheet.dart:79` `showMeterFormSheet` |
| `MeterGisExchangeSheet` | `lib/widgets/meters/meter_gis_exchange_sheet.dart:61` | `lib/widgets/meters/meter_gis_exchange_sheet.dart:49` `showMeterGisExchangeSheet` |
| `MeterHelpSheet` | `lib/widgets/meters/meter_help_sheet.dart:686` | `lib/widgets/meters/meter_help_sheet.dart:197` `showMeterHelpSheet`<br>`lib/widgets/meters/meter_help_sheet.dart:215` `showMeterHelpSheet` |
| `_QuickCreateMeterSheet` | `lib/widgets/meters/meter_lifecycle_dialogs.dart:45` | `lib/widgets/meters/meter_lifecycle_dialogs.dart:37` `showQuickCreateMeterSheet` |
| `_VerifyMeterDialog` | `lib/widgets/meters/meter_lifecycle_dialogs.dart:488` | `lib/widgets/meters/meter_lifecycle_dialogs.dart:484` `showVerifyMeterDialog` |
| `_ReplaceMeterDialog` | `lib/widgets/meters/meter_lifecycle_dialogs.dart:1147` | `lib/widgets/meters/meter_lifecycle_dialogs.dart:1143` `showReplaceMeterDialog` |
| `MeterReadingSheet` | `lib/widgets/meters/meter_reading_sheet.dart:54` | `lib/widgets/meters/meter_reading_sheet.dart:45` `showMeterReadingSheet` |
| `_MeterSettingsDialog` | `lib/widgets/meters/meter_settings_dialog.dart:22` | `lib/widgets/meters/meter_settings_dialog.dart:18` `showMeterSettingsDialog` |

### widgets/pulse_search

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_ScheduleDialog` | `lib/widgets/pulse_search/panels.dart:527` | `lib/widgets/pulse_search/panels.dart:113` `_PanelState._schedule` |
| `_SaveDialog` | `lib/widgets/pulse_search/results.dart:575` | `lib/widgets/pulse_search/panels.dart:65` `_PanelState._edit`<br>`lib/widgets/pulse_search/results.dart:76` `_ResultsState._save` |

### Запуск

| Класс | Объявление | Где создаётся |
| --- | --- | --- |
| `_SafeAreaBannerOverlay` | `lib/main.dart:1146` | `lib/main.dart:1111` `_MyAppState.build` |

## Именованные функции показа

Точки вызова обёрток с именами `show…`, включая специализированные селекторы и подтверждения.

### finance/journal

| Объявление | Функция | Вызовы с этим именем |
| --- | --- | --- |
| `lib/finance/journal/accounts.dart:241` | `_DirectoryState.showPeriods` | — |
| `lib/finance/journal/accounts.dart:352` | `_AccountsState.showPeriods` | — |

### management_registry

| Объявление | Функция | Вызовы с этим именем |
| --- | --- | --- |
| `lib/management_registry/gis_manual_dialog.dart:20` | `showGisManualDialog` | `lib/management_registry/gis_placement_card.dart:28`<br>`lib/management_registry/gis_report_screen.dart:2054`<br>`lib/management_registry/registry_cards.dart:1305` |
| `lib/management_registry/gis_placement_dialog.dart:19` | `showGisPlacementDialog` | `lib/management_registry/gis_placement_card.dart:29`<br>`lib/management_registry/gis_report_screen.dart:2055` |
| `lib/management_registry/house_merge_dialog.dart:17` | `showHouseMergeDialog` | `lib/management_registry/house_duplicates_screen.dart:416`<br>`lib/management_registry/map_link_dialog.dart:138`<br>`lib/widgets/house_detail/house_detail_sheet.dart:440`<br>`lib/widgets/map_house_rows.dart:221` |

### screens

| Объявление | Функция | Вызовы с этим именем |
| --- | --- | --- |
| `lib/screens/address_book_screen.dart:1065` | `_AddressBookScreenState._buildBody.showSources` | `lib/screens/address_book_screen.dart:1086` |
| `lib/screens/command_palette.dart:56` | `showOperatorPalette` | `lib/screens/map_screen.dart:4921` |
| `lib/screens/map_screen.dart:455` | `MapScreenState.showHouseFootprintDialog` | — |
| `lib/screens/offline_billing_dialog.dart:17` | `showOfflineBillingDialog` | `lib/screens/billing_screen.dart:295` |

### screens/cashier_detail

| Объявление | Функция | Вызовы с этим именем |
| --- | --- | --- |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:1485` | `_CashierDetailScreenState._buildLoadedBody.showCalculation` | — |

### screens/reports

| Объявление | Функция | Вызовы с этим именем |
| --- | --- | --- |
| `lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart:14` | `showAgingBucketPaymentsSheet` | `lib/screens/reports/custom_report_screen.dart:1572`<br>`lib/screens/reports_screen.dart:3405` |
| `lib/screens/reports/report_sections/executive_summary_section.dart:264` | `showFinanceGlossarySheet` | `lib/screens/reports/custom_report_screen.dart:321`<br>`lib/screens/reports/report_sections/executive_summary_section.dart:47`<br>`lib/screens/reports_screen.dart:362` |

### services

| Объявление | Функция | Вызовы с этим именем |
| --- | --- | --- |
| `lib/services/windows_notification_service.dart:281` | `WindowsNotificationService.showTest` | — |

### widgets

| Объявление | Функция | Вызовы с этим именем |
| --- | --- | --- |
| `lib/widgets/account_phone_dialog.dart:36` | `showAccountExtraPhoneEditorDialog` | `lib/screens/account_form_screen.dart:1204`<br>`lib/widgets/account_phone_dialog.dart:697` |
| `lib/widgets/account_phone_dialog.dart:602` | `showAccountPhoneDialog` | `lib/screens/account_dossier_360_screen.dart:180`<br>`lib/screens/accounts_list_screen.dart:1880`<br>`lib/screens/cashier_detail/cashier_detail_screen.dart:557`<br>`lib/screens/whatsapp_broadcast_screen.dart:1476` |
| `lib/widgets/address_directory_row.dart:653` | `showAddressDetails` | `lib/screens/address_book_screen.dart:1081` |
| `lib/widgets/ai_data_consent_dialog.dart:10` | `showAiDataConsentDialog` | `lib/screens/address_compare_screen.dart:2725` |
| `lib/widgets/ai_report_sheet.dart:31` | `showAiReport` | `lib/screens/ai_analytics_screen.dart:978`<br>`lib/screens/incident_reports_screen.dart:439`<br>`lib/screens/incident_reports_screen.dart:910`<br>`lib/screens/reports_screen.dart:1024` |
| `lib/widgets/ai_report_sheet.dart:73` | `showDirectPulse` | `lib/screens/ai_analytics_screen.dart:603` |
| `lib/widgets/bulk_fields_sheet.dart:82` | `showBulkFieldsSheet` | `lib/screens/accounts_list_screen.dart:659`<br>`lib/screens/address_book_screen.dart:756` |
| `lib/widgets/charge_breakdown.dart:148` | `showChargeBreakdown` | `lib/screens/cashier_detail/cashier_detail_screen.dart:1485`<br>`lib/screens/payment_documents_screen.dart:3986` |
| `lib/widgets/chat_report_dialog.dart:6` | `showChatReportDialog` | `lib/screens/incident_chat_screen.dart:2114`<br>`lib/widgets/incident_detail/incident_chat_card.dart:1525` |
| `lib/widgets/controlled_dialog.dart:5` | `showControlledDialog` | `lib/screens/account_details_screen.dart:776`<br>`lib/screens/account_details_screen.dart:1016`<br>`lib/screens/address_compare_screen.dart:1403`<br>`lib/screens/backups_screen.dart:158`<br>`lib/screens/benefits_screen.dart:543`<br>`lib/screens/benefits_screen.dart:847`<br>`lib/screens/billing_screen.dart:2644`<br>`lib/screens/extra_services_screen.dart:394`<br>`lib/screens/extra_services_screen.dart:758`<br>`lib/screens/gis_screen.dart:2254`<br>`lib/screens/gis_screen.dart:2694`<br>`lib/screens/gis_screen.dart:2889`<br>`lib/screens/subsidies_screen.dart:678`<br>`lib/screens/tariffs_screen.dart:731`<br>`lib/screens/tariffs_screen.dart:1248`<br>`lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart:250`<br>`lib/widgets/house_form_dialog.dart:3035` |
| `lib/widgets/create_user_sheet.dart:733` | `showCreateUserSheet` | `lib/screens/settings_screen.dart:4068` |
| `lib/widgets/create_user_sheet.dart:1028` | `showEditUserSheet` | `lib/screens/settings_screen.dart:4956` |
| `lib/widgets/create_user_sheet.dart:1501` | `showAdminChangePasswordSheet` | `lib/screens/residents_management_screen.dart:1194`<br>`lib/screens/settings_screen.dart:4976` |
| `lib/widgets/debt_backfill_dialog.dart:45` | `showDebtBackfillDialog` | `lib/screens/billing_screen.dart:985`<br>`lib/screens/cashier_detail/cashier_detail_screen.dart:1638`<br>`lib/screens/import_center/import_center_screen.dart:4086`<br>`lib/screens/settings_screen.dart:193` |
| `lib/widgets/finance_audit_card.dart:135` | `FinanceAuditCard.showDetails` | `lib/screens/cashier_detail/cashier_unified_history.dart:1255`<br>`lib/widgets/finance_audit_card.dart:57` |
| `lib/widgets/house_document_upload_dialog.dart:49` | `showHouseDocumentUploadDialog` | `lib/widgets/house_detail/house_media_docs.dart:704`<br>`lib/widgets/house_form_dialog.dart:942` |
| `lib/widgets/house_selection_dialog.dart:78` | `showPagedHouseFilter` | `lib/screens/billing_screen.dart:1644`<br>`lib/screens/billing_screen.dart:2633`<br>`lib/screens/resource_rule_form.dart:544`<br>`lib/screens/tariffs_screen.dart:1242`<br>`lib/screens/whatsapp_broadcast_screen.dart:3562` |
| `lib/widgets/incident_ai_dictation.dart:10` | `showIncidentDictation` | — |
| `lib/widgets/incident_print_sheet.dart:35` | `showIncidentPrintSheet` | `lib/screens/incident_detail_screen.dart:1098`<br>`lib/screens/incident_list_screen.dart:299` |
| `lib/widgets/ios_ui.dart:1098` | `showIosConfirmDialog` | `lib/screens/account_deletion_screen.dart:71`<br>`lib/screens/account_details_screen.dart:1214`<br>`lib/screens/accounts_list_screen.dart:1985`<br>`lib/screens/accounts_mass_screen.dart:457`<br>`lib/screens/address_book_screen.dart:345`<br>`lib/screens/address_book_screen.dart:424`<br>`lib/screens/address_book_screen.dart:683`<br>`lib/screens/backups_screen.dart:564`<br>`lib/screens/benefits_screen.dart:1056`<br>`lib/screens/cashier_detail/cashier_detail_screen.dart:483`<br>`lib/screens/debt_notices_screen.dart:1993`<br>`lib/screens/debt_notices_screen.dart:2464`<br>`lib/screens/extra_services_screen.dart:579`<br>`lib/screens/gis_screen.dart:2068`<br>`lib/screens/gis_screen.dart:2089`<br>`lib/screens/gis_screen.dart:2541`<br>`lib/screens/house_structure_screen.dart:1044`<br>`lib/screens/incident_ai_settings_screen.dart:160`<br>`lib/screens/incident_chat_screen.dart:2086`<br>`lib/screens/incident_chat_screen.dart:2146`<br>`lib/screens/incident_form_screen.dart:398`<br>`lib/screens/incident_list_screen.dart:1725`<br>`lib/screens/login_screen.dart:906`<br>`lib/screens/management_company_detail_screen.dart:121`<br>`lib/screens/management_company_list_screen.dart:44`<br>`lib/screens/map_screen.dart:8164`<br>`lib/screens/map_screen.dart:8301`<br>`lib/screens/map_screen.dart:8341`<br>`lib/screens/meters/meter_bulk_readings_screen.dart:175`<br>`lib/screens/meters/meter_detail_screen.dart:654`<br>`lib/screens/meters/meter_detail_screen.dart:681`<br>`lib/screens/org_requisites_screen.dart:141`<br>`lib/screens/org_requisites_screen.dart:1095`<br>`lib/screens/organization_form_screen.dart:209`<br>`lib/screens/permission_editor_screen.dart:715`<br>`lib/screens/receipt_diagnostics_screen.dart:1168`<br>`lib/screens/residents_management_screen.dart:1494`<br>`lib/screens/settings_screen.dart:406`<br>`lib/screens/settings_screen.dart:3943`<br>`lib/screens/subsidies_screen.dart:1331`<br>`lib/screens/tariffs_screen.dart:1397`<br>`lib/widgets/boiler_house_form_dialog.dart:330`<br>`lib/widgets/boiler_house_form_dialog.dart:390`<br>`lib/widgets/house_detail/house_media_docs.dart:159`<br>`lib/widgets/house_detail/house_media_docs.dart:844`<br>`lib/widgets/house_form_dialog.dart:994`<br>`lib/widgets/house_form_dialog.dart:1101`<br>`lib/widgets/house_form_dialog.dart:1714`<br>`lib/widgets/house_incident_form_dialog.dart:97`<br>`lib/widgets/house_work_plans_screen.dart:166`<br>`lib/widgets/house_work_reports_screen.dart:210`<br>`lib/widgets/house_works_screen.dart:160`<br>`lib/widgets/incident_detail/gis_pretrial_panel.dart:268`<br>`lib/widgets/incident_detail/incident_chat_card.dart:1497`<br>`lib/widgets/incident_detail/incident_chat_card.dart:1807`<br>`lib/widgets/incident_detail/incident_photos_card.dart:201` |
| `lib/widgets/legal_case_sheet.dart:29` | `showLegalCaseSheet` | `lib/screens/account_details_screen.dart:192`<br>`lib/screens/accounts_list_screen.dart:516`<br>`lib/screens/activity_monitor_screen.dart:295`<br>`lib/screens/cashier_detail/cashier_detail_screen.dart:586`<br>`lib/screens/debt_notices_screen.dart:431`<br>`lib/screens/payment_documents_screen.dart:694`<br>`lib/screens/residents_management_screen.dart:1003` |
| `lib/widgets/month_year_picker_dialog.dart:44` | `showMonthYearPickerDialog` | `lib/screens/ai_analytics_screen.dart:735`<br>`lib/screens/billing_screen.dart:2232`<br>`lib/screens/cashier_detail/cashier_payment_period.dart:73`<br>`lib/screens/debt_notices_screen.dart:2191`<br>`lib/screens/gis_screen.dart:878`<br>`lib/screens/gis_screen.dart:1139`<br>`lib/screens/gis_screen.dart:1198`<br>`lib/screens/gis_screen.dart:1216`<br>`lib/screens/gis_screen.dart:1236`<br>`lib/screens/gis_screen.dart:2511`<br>`lib/screens/import_center/import_center_screen.dart:869`<br>`lib/screens/incident_reports_screen.dart:404`<br>`lib/screens/meters/meter_bulk_readings_screen.dart:1073`<br>`lib/screens/payment_documents_screen.dart:4398`<br>`lib/screens/pd_extra_screen.dart:890`<br>`lib/screens/resource_rule_form.dart:152`<br>`lib/screens/subsidies_screen.dart:747`<br>`lib/screens/subsidies_screen.dart:1104`<br>`lib/widgets/debt_backfill_dialog.dart:156`<br>`lib/widgets/gis_payment_docs_actions.dart:183`<br>`lib/widgets/meters/meter_gis_exchange_sheet.dart:785` |
| `lib/widgets/payment_document_actions.dart:159` | `showDocumentActions` | `lib/screens/payment_documents_screen.dart:2905`<br>`lib/screens/payment_documents_screen.dart:2946` |
| `lib/widgets/receipt_reconcile_sheet.dart:305` | `showReceiptReconcileSheet` | `lib/screens/cashier_detail/cashier_detail_screen.dart:821`<br>`lib/screens/receipt_diagnostics_screen.dart:1043`<br>`lib/screens/receipt_reconcile_screen.dart:469` |
| `lib/widgets/resident_form_sheet.dart:19` | `showResidentFormSheet` | `lib/screens/residents_management_screen.dart:1150` |
| `lib/widgets/skipped_charges_report.dart:8` | `showSkippedCharges` | `lib/screens/meters/meter_bulk_readings_screen.dart:831`<br>`lib/widgets/skipped_charges_report.dart:259` |
| `lib/widgets/sync_center_sheet.dart:21` | `showSyncCenterSheet` | `lib/screens/cashier_detail/cashier_detail_screen.dart:2067`<br>`lib/screens/payment_documents_screen.dart:3154`<br>`lib/widgets/cashier_financial_guard.dart:116`<br>`lib/widgets/cashier_financial_guard.dart:171`<br>`lib/widgets/connectivity_banner.dart:94`<br>`lib/widgets/logout_confirm.dart:122`<br>`lib/widgets/resilient_ui.dart:120` |
| `lib/widgets/websocket_diagnostics_sheet.dart:23` | `showWebSocketDiagnosticsSheet` | `lib/screens/settings_screen.dart:3554` |
| `lib/widgets/work_location_result.dart:14` | `showWorkLocation` | `lib/screens/map_screen.dart:5648`<br>`lib/screens/settings_screen.dart:4235` |

### widgets/boiler_house

| Объявление | Функция | Вызовы с этим именем |
| --- | --- | --- |
| `lib/widgets/boiler_house/boiler_house_detail_sheet.dart:59` | `showBoilerHouseDetailSheet` | `lib/screens/map_screen.dart:8069` |
| `lib/widgets/boiler_house/digital_twin/ios_telemetry_trend_sheet.dart:30` | `showIosTelemetryTrendSheet` | `lib/screens/boiler_digital_twin_screen.dart:197`<br>`lib/screens/boiler_digital_twin_screen.dart:872`<br>`lib/screens/boiler_digital_twin_screen.dart:931`<br>`lib/screens/boiler_digital_twin_screen.dart:973`<br>`lib/screens/boiler_digital_twin_screen.dart:1016`<br>`lib/screens/boiler_digital_twin_screen.dart:1064`<br>`lib/screens/boiler_digital_twin_screen.dart:1108` |
| `lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart:23` | `showTelemetrySettingsSheet` | `lib/screens/boiler_digital_twin_screen.dart:413`<br>`lib/screens/boiler_digital_twin_screen.dart:460` |
| `lib/widgets/boiler_house/digital_twin/twin_object_detail_dialog.dart:25` | `showTwinObjectDetailDialog` | `lib/screens/boiler_digital_twin_screen.dart:188` |

### widgets/equipment

| Объявление | Функция | Вызовы с этим именем |
| --- | --- | --- |
| `lib/widgets/equipment/component_replace_dialog.dart:16` | `showComponentReplaceDialog` | `lib/widgets/equipment/equipment_unit_detail_sheet.dart:310`<br>`lib/widgets/equipment/incident_equipment_defects_card.dart:71` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:28` | `showEquipmentUnitDetailSheet` | `lib/screens/boiler_digital_twin_screen.dart:209`<br>`lib/screens/boiler_digital_twin_screen.dart:824`<br>`lib/widgets/boiler_house/boiler_house_detail_sheet.dart:884`<br>`lib/widgets/equipment/incident_equipment_defect_picker.dart:1633`<br>`lib/widgets/equipment/incident_equipment_defects_card.dart:453`<br>`lib/widgets/equipment/incident_equipment_defects_card.dart:582`<br>`lib/widgets/incident_detail/boiler_house_info_card.dart:272` |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:51` | `showCreateEquipmentUnitDialog` | `lib/widgets/boiler_house/boiler_house_detail_sheet.dart:872` |

### widgets/heating_network

| Объявление | Функция | Вызовы с этим именем |
| --- | --- | --- |
| `lib/widgets/heating_network/network_editor_overlay.dart:2349` | `showNetworkDrawingHelpSheet` | `lib/widgets/heating_network/network_editor_overlay.dart:911` |
| `lib/widgets/heating_network/segment_end_node_picker.dart:83` | `showSegmentEndNodePicker` | `lib/screens/map_screen.dart:2891` |

### widgets/house_detail

| Объявление | Функция | Вызовы с этим именем |
| --- | --- | --- |
| `lib/widgets/house_detail/house_detail_sheet.dart:38` | `showHouseDetailSheet` | `lib/screens/map_screen.dart:8133` |
| `lib/widgets/house_detail/house_incidents_pdf_sheet.dart:24` | `showHouseIncidentsPdfSheet` | `lib/widgets/house_detail/house_detail_sheet.dart:658`<br>`lib/widgets/house_detail/house_incidents_card.dart:86` |
| `lib/widgets/house_detail/house_media_docs.dart:580` | `showHouseDocumentsSheet` | `lib/widgets/house_detail/house_detail_sheet.dart:903` |

### widgets/incident_detail

| Объявление | Функция | Вызовы с этим именем |
| --- | --- | --- |
| `lib/widgets/incident_detail/chat_player.dart:11` | `showChatPlayer` | `lib/widgets/incident_detail/chat_attachment.dart:146` |
| `lib/widgets/incident_detail/gis_pretrial_confirmation.dart:11` | `showGisPretrialConfirmation` | `lib/widgets/incident_detail/gis_appeal_card.dart:310` |
| `lib/widgets/incident_detail/incident_header_card.dart:89` | `IncidentHeaderCard.build.showUserProfile` | `lib/widgets/incident_detail/incident_header_card.dart:444`<br>`lib/widgets/incident_detail/incident_header_card.dart:462` |

### widgets/meters

| Объявление | Функция | Вызовы с этим именем |
| --- | --- | --- |
| `lib/widgets/meters/meter_form_sheet.dart:57` | `showMeterFormSheet` | `lib/screens/meters/meter_detail_screen.dart:179`<br>`lib/screens/meters/meters_screen.dart:269` |
| `lib/widgets/meters/meter_gis_exchange_sheet.dart:28` | `showMeterGisExchangeSheet` | `lib/screens/gis_screen.dart:3902`<br>`lib/screens/import_center/import_center_screen.dart:1975`<br>`lib/screens/meters/meters_screen.dart:362`<br>`lib/screens/meters/meters_screen.dart:400`<br>`lib/screens/meters/meters_screen.dart:956` |
| `lib/widgets/meters/meter_help_sheet.dart:178` | `showMeterHelpSheet` | `lib/screens/cashier_detail/cashier_meters_card.dart:369`<br>`lib/screens/meters/meters_screen.dart:407`<br>`lib/widgets/meters/meter_help_sheet.dart:141`<br>`lib/widgets/meters/meter_help_sheet.dart:152` |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart:21` | `showQuickCreateMeterSheet` | `lib/screens/cashier_detail/cashier_meters_card.dart:191` |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart:478` | `showVerifyMeterDialog` | `lib/screens/cashier_detail/cashier_meters_card.dart:209`<br>`lib/screens/meters/meter_detail_screen.dart:189` |
| `lib/widgets/meters/meter_lifecycle_dialogs.dart:1137` | `showReplaceMeterDialog` | `lib/screens/cashier_detail/cashier_meters_card.dart:225`<br>`lib/screens/meters/meter_detail_screen.dart:199` |
| `lib/widgets/meters/meter_reading_sheet.dart:28` | `showMeterReadingSheet` | `lib/screens/cashier_detail/cashier_meters_card.dart:170`<br>`lib/screens/meters/meter_bulk_readings_screen.dart:604`<br>`lib/screens/meters/meter_detail_screen.dart:169`<br>`lib/screens/meters/meters_screen.dart:287` |
| `lib/widgets/meters/meter_settings_dialog.dart:15` | `showMeterSettingsDialog` | `lib/screens/meters/meters_screen.dart:374`<br>`lib/screens/meters/meters_screen.dart:405` |
