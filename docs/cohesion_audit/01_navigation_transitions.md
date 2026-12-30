# Операции Navigator и передача страниц

[Карта навигации](01_navigation.md) · Этап 1 · `784e49c`

Колонка места указывает на токен вызова. Контекст — ближайшее именованное объявление в коде. Для прямого перехода указан тип и строка создания Route, затем встреченные классы или выражение builder. Вложенные вызовы могут открывать собственную страницу, поэтому каждому push отведена своя строка. У переменной route приведены её конструкторы в том же методе. Динамические имена сохранены вместе с аргументами. [Разбор путей и экранов](01_navigation.md).

## Именованные вызовы · 92

### finance

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/finance_calendar.dart:83` | `_CalendarState.open` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/$path', arguments: id)` |
| `lib/finance/finance_guide.dart:175` | `FinanceGuide.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed( FinanceInsightRequest.route, arguments: request, )` |
| `lib/finance/finance_insights.dart:301` | `_InsightsState._calendarSources.link` | `pushNamed` `Navigator.of(context)` | `Navigator.of( context, ).pushNamed('/finance/$destination', arguments: days)` |
| `lib/finance/finance_insights.dart:695` | `_InsightsState.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of( context, ).pushNamed('/finance/building-year')` |
| `lib/finance/finance_insights.dart:704` | `_InsightsState.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed(source)` |
| `lib/finance/finance_links.dart:114` | `FinanceTools.build.link` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/${page.name}')` |
| `lib/finance/finance_links.dart:165` | `FinanceTools.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/year')` |
| `lib/finance/finance_links.dart:213` | `FinanceTools.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/calendar')` |
| `lib/finance/finance_links.dart:220` | `FinanceTools.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/obligations')` |
| `lib/finance/finance_links.dart:226` | `FinanceTools.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/rso')` |
| `lib/finance/finance_links.dart:263` | `FinanceAnalysisLink.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed(FinanceAnalysisMenu.route)` |
| `lib/finance/finance_links.dart:363` | `FinanceAnalysisMenu.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed( FinanceInsightRequest.route, arguments: FinanceInsightRequest( entry.key, fromMenu: true, ), )` |
| `lib/finance/finance_queue.dart:222` | `_ReviewState._open` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/${target.$2}')` |
| `lib/finance/finance_setup.dart:693` | `_FinanceSetupState.checks` | `pushNamed` `Navigator` | `Navigator.pushNamed( context, '/finance/journal', arguments: row['id'], )` |
| `lib/finance/finance_setup.dart:815` | `_FinanceSetupState.settings` | `pushNamed` `Navigator` | `Navigator.pushNamed(context, '/finance/policy')` |
| `lib/finance/year_reports.dart:55` | `YearReports.build.report` | `pushNamed` `Navigator` | `Navigator.pushNamed(context, '/finance/$path')` |

### finance/activity

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/activity/archive.dart:397` | `_ArchiveState._version` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed( FinanceInsightRequest.route, arguments: request, )` |
| `lib/finance/activity/screens.dart:271` | `_PageState._openSource` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed(route)` |

### finance/advances

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/advances/activity.dart:226` | `ActivitySection.build` | `pushNamed` `Navigator` | `Navigator.pushNamed( context, '/finance/advances/${p['id']}', arguments: {'section': 'forms'}, )` |
| `lib/finance/advances/activity.dart:392` | `_LineState.build` | `pushNamed` `Navigator` | `Navigator.pushNamed( context, '/finance/advances/${scope.purchase!['id']}', arguments: { 'section': 'records', 'house_id': m['house_id'], 'work_id': m['work_id'], 'incident_id': m['incident_id'], }, )` |
| `lib/finance/advances/activity_summary.dart:284` | `_ReportLinks.build` | `pushNamed` `Navigator` | `Navigator.pushNamed(context, '/finance/activity')` |
| `lib/finance/advances/activity_summary.dart:289` | `_ReportLinks.build` | `pushNamed` `Navigator` | `Navigator.pushNamed(context, '/finance/building-year')` |
| `lib/finance/advances/assist.dart:455` | `_AssistantState.build` | `pushNamed` `Navigator` | `Navigator.pushNamed( context, advancePath, arguments: { 'section': mode == _Mode.memo ? 'purchases' : 'records', 'purchase_id': ?scope.purchase?['id'], }, )` |
| `lib/finance/advances/assist_navigation.dart:249` | `_RelatedState.build` | `pushNamed` `Navigator` | `Navigator.pushNamed( context, '$advancePath/${row['purchase_id']}', )` |
| `lib/finance/advances/assist_spotlight.dart:92` | `_SpotlightState._open` | `pushNamed` `Navigator.of(context, rootNavigator: true)` | `Navigator.of(context, rootNavigator: true).pushNamed(entry!.routeName!)` |
| `lib/finance/advances/cash.dart:137` | `CashSection.build` | `pushNamed` `Navigator` | `Navigator.pushNamed( context, '/finance/advances', arguments: {'section': 'access'}, )` |
| `lib/finance/advances/cash_desk.dart:180` | `_DeskState.build` | `pushNamed` `Navigator` | `Navigator.pushNamed( context, '/finance/advances', arguments: {'section': 'access'}, )` |
| `lib/finance/advances/expense.dart:345` | `_QueueState.build` | `pushNamed` `Navigator` | `Navigator.pushNamed( context, '/finance/advances/${p['id']}', arguments: {'section': 'expense'}, )` |
| `lib/finance/advances/forms.dart:223` | `_FormsSectionState._source` | `pushNamed` `Navigator.of(context)` | `Navigator.of( context, ).pushNamed('/finance/advances/$id', arguments: {'section': section})` |
| `lib/finance/advances/legacy.dart:199` | `_CatalogueState._records` | `pushNamed` `Navigator` | `Navigator.pushNamed( context, id == null ? '/finance/advances' : '/finance/advances/$id', arguments: { 'section': 'records', 'organization_id': ?scope.contextData['organization_id'], for (final k in ['incident_id', 'house_id', 'work_id']) k: ?row[k], }, )` |
| `lib/finance/advances/legacy.dart:284` | `_CatalogueState._openSource` | `pushNamed` `Navigator` | `Navigator.pushNamed(context, target.$1, arguments: target.$2)` |
| `lib/finance/advances/purchases.dart:378` | `_PurchasesSectionState.build.documents` | `pushNamed` `Navigator.of(context, rootNavigator: true)` | `Navigator.of(context, rootNavigator: true).pushNamed( '/finance/advances/${p['id']}', arguments: {'section': 'forms'}, )` |
| `lib/finance/advances/records_detail.dart:255` | `_RecordDetailState.build` | `pushNamed` `Navigator` | `Navigator.pushNamed( context, '/finance/advances/${data["purchase_id"]}', arguments: {'section': 'records', 'record_id': data['id']}, )` |
| `lib/finance/advances/tasks.dart:156` | `_TasksState._load` | `pushNamed` `Navigator.of(context)` | `Navigator.of( context, ).pushNamed(target.name!, arguments: target.arguments)` |
| `lib/finance/advances/tasks_settings.dart:315` | `_SettingsState.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed( '/finance/advances', arguments: const {'section': 'staff'}, )` |

### finance/annual

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/annual/bundle_views.dart:337` | `_BundleViews._editor` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed( '/finance/advances', arguments: const {'section': 'annual'}, )` |
| `lib/finance/annual/bundle_views.dart:443` | `_BundleViews._source` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed(path)` |

### finance/bank

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/bank/detail.dart:192` | `_DetailState._entry` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/entry', arguments: id)` |
| `lib/finance/bank/detail.dart:197` | `_DetailState._section` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed(path)` |
| `lib/finance/bank/detail.dart:335` | `_DetailState._evidence` | `pushNamed` `Navigator.of(context)` | `Navigator.of( context, ).pushNamed('/finance/document', arguments: d['payment_document_id'])` |
| `lib/finance/bank/detail.dart:342` | `_DetailState._evidence` | `pushNamed` `Navigator.of(context)` | `Navigator.of( context, ).pushNamed('/finance/payment', arguments: d['payment_id'])` |
| `lib/finance/bank/screens.dart:720` | `_BankHomeState._balance` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/accounts')` |
| `lib/finance/bank/statement.dart:451` | `_DayCheckState.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed( '/finance/entry', arguments: id, )` |

### finance/journal

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/journal/accounts.dart:561` | `_AccountsState.row` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed<void>('/finance/bank')` |
| `lib/finance/journal/accounts.dart:1091` | `_PeriodsState.row` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed<void>( '/finance/shifts', arguments: shift['shift_id'], )` |
| `lib/finance/journal/accounts.dart:1416` | `_PeriodEditState._problem` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed( '/finance/${item['target']}', arguments: argument, )` |
| `lib/finance/journal/forms.dart:620` | `_EditState._page` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/bank')` |
| `lib/finance/journal/forms.dart:999` | `_JournalFormState.inputs` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/purchases')` |
| `lib/finance/journal/forms.dart:1009` | `_JournalFormState.inputs` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/payroll')` |
| `lib/finance/journal/overview.dart:169` | `_OverviewState.content` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/calendar')` |
| `lib/finance/journal/screens.dart:242` | `_ReadState.source` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/$name', arguments: id)` |

### finance/payroll

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/payroll/obligations.dart:268` | `_RegisterState._line` | `pushNamed` `Navigator.of(context, rootNavigator: true)` | `Navigator.of( context, rootNavigator: true, ).pushNamed('/finance/entry', arguments: f['entry_id'])` |
| `lib/finance/payroll/payments.dart:1136` | `_Breakdown._entry` | `pushNamed` `Navigator.of(context, rootNavigator: true)` | `Navigator.of( context, rootNavigator: true, ).pushNamed('/finance/entry', arguments: id)` |

### finance/purchases

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/purchases/detail.dart:153` | `_DetailState._openExternal` | `pushNamed` `Navigator.of(context, rootNavigator: true)` | `Navigator.of( context, rootNavigator: true, ).pushNamed(route, arguments: id)` |
| `lib/finance/purchases/incident_block.dart:105` | `IncidentPurchaseBlock.build` | `pushNamed` `Navigator.of(context, rootNavigator: true)` | `Navigator.of(context, rootNavigator: true).pushNamed( '/finance/advances', arguments: { 'incident_id': incidentId, 'section': 'purchases', }, )` |

### finance/receipts

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/receipts/payment_reversal.dart:373` | `CashPaymentLink.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of( context, ).pushNamed('/finance/payment', arguments: paymentId)` |
| `lib/finance/receipts/payment_sources.dart:512` | `_PaymentSourcePickerState.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of( context, ).pushNamed('/finance/shifts', arguments: shiftId)` |
| `lib/finance/receipts/payments.dart:416` | `_PaymentDetail.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed( '/finance/document', arguments: row['payment_document_id'], )` |
| `lib/finance/receipts/payments.dart:443` | `_PaymentDetail.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed( '/finance/shifts', arguments: row['shift_id'], )` |
| `lib/finance/receipts/payments.dart:521` | `_PaymentDetail.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of( context, ).pushNamed('/finance/entry', arguments: row['entry_id'])` |
| `lib/finance/receipts/payments.dart:532` | `_PaymentDetail.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed( '/finance/bank', arguments: row['candidate_id'], )` |
| `lib/finance/receipts/payments.dart:564` | `_PaymentDetail.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed( '/finance/entry', arguments: event['entry_id'], )` |
| `lib/finance/receipts/shifts.dart:367` | `_ShiftListState.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of( context, ).pushNamed('/finance/counts')` |
| `lib/finance/receipts/shifts.dart:487` | `_ShiftDetail.build` | `pushNamed` `Navigator` | `Navigator.pushNamed(context, advancePath, arguments: {'shift_id': id})` |
| `lib/finance/receipts/shifts.dart:573` | `_ShiftDetail.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed( '/finance/journal', arguments: shift['account_id'], )` |
| `lib/finance/receipts/shifts.dart:659` | `_ShiftDetail.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of( context, ).pushNamed('/finance/entry', arguments: entry['id'])` |

### finance/reports

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/reports/operations.dart:223` | `_openDocument` | `pushNamed` `Navigator.of(context)` | `Navigator.of( context, ).pushNamed('/finance/payout-entry', arguments: row.id)` |
| `lib/finance/reports/operations.dart:226` | `_openDocument` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/entry', arguments: row.id)` |
| `lib/finance/reports/operations.dart:255` | `_details` | `pushNamed` `Navigator.of(context)` | `Navigator.of( context, ).pushNamed('/finance/incident', arguments: row.incident)` |
| `lib/finance/reports/purchases.dart:272` | `_PurchaseReportState._open` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/purchase', arguments: id)` |
| `lib/finance/reports/reconciliation.dart:142` | `_ReconciliationState.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/bank')` |
| `lib/finance/reports/reconciliation.dart:199` | `_ReconciliationState.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/payroll')` |
| `lib/finance/reports/screens.dart:199` | `_ReportPageState._selectReport` | `pushNamed` `Navigator` | `Navigator.pushNamed(context, '/finance/year')` |
| `lib/finance/reports/screens.dart:206` | `_ReportPageState._selectReport` | `pushNamed` `Navigator` | `Navigator.pushNamed(context, '/finance/payroll')` |

### finance/tasks

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/tasks/obligations.dart:254` | `_RegisterState._open` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed(route, arguments: id)` |
| `lib/finance/tasks/screens.dart:291` | `_DeskState._openSource` | `pushNamed` `navigator` | `navigator.pushNamed( route, arguments: row['source'] == 'issue' ? row['candidate_id'] as int? : id, )` |
| `lib/finance/tasks/screens.dart:476` | `_DeskState._operation` | `pushNamed` `Navigator.of(context)` | `Navigator.of( context, ).pushNamed('/finance/payment', arguments: result['payment_id'] as int)` |

### screens

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/screens/ai_analytics_screen.dart:286` | `AiAnalyticsScreen.build` | `pushNamed` `Navigator` | `Navigator.pushNamed(context, advanceAssistantPath)` |
| `lib/screens/command_palette.dart:447` | `_PaletteState._advanceLookup` | `pushNamed` `Navigator` | `Navigator.pushNamed( host, '$advancePath/$id', arguments: {'organization_id': org}, )` |
| `lib/screens/map_screen.dart:4978` | `MapScreenState._buildFloatingMenu` | `pushNamed` `Navigator` | `Navigator.pushNamed(context, advancePath)` |
| `lib/screens/settings_screen.dart:4083` | `_UserManagementScreenState._showCreateUserDialog` | `pushNamed` `Navigator` | `Navigator.pushNamed(context, '/finance/employee', arguments: createdUserId)` |
| `lib/screens/settings_screen.dart:4397` | `UserProfileScreen.build` | `pushNamed` `Navigator` | `Navigator.pushNamed(context, '/finance/employee', arguments: currentUser.id)` |
| `lib/screens/settings_screen.dart:4407` | `UserProfileScreen.build` | `pushNamed` `Navigator` | `Navigator.pushNamed(context, advancePath, arguments: {'buyer_id': currentUser.id})` |

### screens/qr_payments

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/screens/qr_payments/decision_screen.dart:154` | `_QrDecisionScreenState._open` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed(route, arguments: id)` |
| `lib/screens/qr_payments/decision_screen.dart:423` | `QrDecisionCard.build` | `pushNamed` `nav` | `nav.pushNamed('/finance/bank', arguments: item.statement)` |
| `lib/screens/qr_payments/decision_screen.dart:429` | `QrDecisionCard.build` | `pushNamed` `nav` | `nav.pushNamed('/finance/entry', arguments: item.entry)` |
| `lib/screens/qr_payments/decision_screen.dart:434` | `QrDecisionCard.build` | `pushNamed` `nav` | `nav.pushNamed( '/finance/payment', arguments: item.payment, )` |
| `lib/screens/qr_payments/invoice_status.dart:173` | `_QrInvoiceStatusState.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of( context, ).pushNamed('/finance/payment', arguments: id)` |

### screens/reports

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/screens/reports/payments_register_screen.dart:1074` | `_PaymentsRegisterScreenState.build` | `pushNamed` `Navigator.of(context)` | `Navigator.of(context).pushNamed('/finance/journal')` |

### screens/settings

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/screens/settings/settings_catalog.dart:27` | `SettingsEntry.navigation` | `pushNamed` `Navigator` | `Navigator.pushNamed(context, target)` |

### widgets/house_detail

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/widgets/house_detail/house_detail_sheet.dart:915` | `_HouseDetailSheetState._buildQuickActions` | `pushNamed` `Navigator` | `Navigator.pushNamed(sheetCtx, advancePath, arguments: {'house_id': loc.id})` |
| `lib/widgets/house_detail/house_detail_sheet.dart:923` | `_HouseDetailSheetState._buildQuickActions` | `pushNamed` `Navigator` | `Navigator.pushNamed(sheetCtx, advancePath, arguments: {'section': 'records', 'house_id': loc.id})` |

## Прямые переходы и замена · 265

### finance

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/finance_offline.dart:201` | `_LocalFinance.openQueue` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/finance_offline.dart:202`<br>`FinanceQueue` |
| `lib/finance/year_reports.dart:48` | `YearReports.build.report` | `push` `Navigator` | `MaterialPageRoute` `lib/finance/year_reports.dart:50`<br>`AnnualBundleScreen` |

### finance/advances

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/advances/access.dart:101` | `_DeskState._edit` | `push` `Navigator.of(context)` | `Navigator.of(context).push(route)`<br>`lib/finance/advances/access.dart:94` |
| `lib/finance/advances/cash_actions.dart:21` | `_form` | `push` `Navigator` | `MaterialPageRoute` `lib/finance/advances/cash_actions.dart:23`<br>`_CashForm` |
| `lib/finance/advances/expense.dart:363` | `_privateRoute` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/advances/expense.dart:364`<br>`page через Consumer, _privateRoute` |
| `lib/finance/advances/forms.dart:22` | `openAdvanceForms` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/advances/forms.dart:23`<br>`FormsSection` |
| `lib/finance/advances/forms.dart:161` | `_FormsSectionState._preview` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/advances/forms.dart:162`<br>`PrivateDocumentViewerScreen` |
| `lib/finance/advances/forms.dart:228` | `_FormsSectionState._requisites` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/advances/forms.dart:229`<br>`OrgRequisitesScreen` |
| `lib/finance/advances/hub.dart:286` | `_WorkspaceState._push` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/advances/hub.dart:287`<br>`_Workspace` |
| `lib/finance/advances/purchases.dart:299` | `_PurchasesSectionState.show` | `push` `Navigator` | `MaterialPageRoute` `lib/finance/advances/purchases.dart:301`<br>`(_) => page` |
| `lib/finance/advances/records.dart:199` | `_RecordsSectionState._edit` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/advances/records.dart:200`<br>`_RecordEditor` |

### finance/annual

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/annual/screens.dart:891` | `_ArchiveState._import` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/annual/screens.dart:892`<br>`_Paste` |

### finance/bank

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/bank/screens.dart:94` | `_open` | `push` `navigator` | `navigator.push(route)`<br>`lib/finance/bank/screens.dart:72` |

### finance/journal

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/journal/accounts.dart:224` | `_DirectoryState.open` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/journal/accounts.dart:224`<br>`(_) => screen` |
| `lib/finance/journal/screens.dart:101` | `_open` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/journal/screens.dart:101`<br>`(_) => page` |

### finance/payroll

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/payroll/payment_review.dart:106` | `_PaymentReviewState._showPayment` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/payroll/payment_review.dart:107`<br>`PayrollPaymentsScreen` |
| `lib/finance/payroll/screens.dart:238` | `_open` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/payroll/screens.dart:238`<br>`(_) => page` |

### finance/purchases

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/purchases/documents.dart:98` | `_PurchaseDocumentsState._open` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/purchases/documents.dart:99`<br>`_FileRoute` |
| `lib/finance/purchases/documents.dart:212` | `_PurchaseDocumentsState._upload` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/purchases/documents.dart:212`<br>`page = _Upload на 208` |
| `lib/finance/purchases/documents.dart:752` | `_UploadState._preview` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/purchases/documents.dart:753`<br>`_FileRoute` |
| `lib/finance/purchases/incident_block.dart:251` | `_OrdersCardState._open` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/purchases/incident_block.dart:252`<br>`PurchasesScreen` |
| `lib/finance/purchases/screens.dart:64` | `_open` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/purchases/screens.dart:64`<br>`(_) => page` |

### finance/receipts

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/receipts/screens.dart:135` | `_open` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/receipts/screens.dart:135`<br>`(_) => _inSession(api, page)` |

### finance/reports

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/reports/presentation.dart:401` | `_showPurchases` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/reports/presentation.dart:402`<br>`_PurchaseReport` |
| `lib/finance/reports/rso_page.dart:117` | `_RsoState._open` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/reports/rso_page.dart:118`<br>`_RsoPage` |
| `lib/finance/reports/rso_page.dart:129` | `_RsoState._editor` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/reports/rso_page.dart:130`<br>`_RsoEditor` |
| `lib/finance/reports/screens.dart:574` | `_ReportPageState._edit` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/reports/screens.dart:575`<br>`_FilterForm` |
| `lib/finance/reports/screens.dart:601` | `_ReportPageState._drill` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/reports/screens.dart:602`<br>`_ReportPage` |

### finance/tasks

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/tasks/obligations.dart:211` | `_RegisterState._edit` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/finance/tasks/obligations.dart:212`<br>`_SessionGuard` |
| `lib/finance/tasks/screens.dart:308` | `_DeskState._openSource` | `push` `navigator` | `MaterialPageRoute` `lib/finance/tasks/screens.dart:309`<br>`page из switch на 299, PayrollScreen / PaymentReviewScreen / SyncQueueScreen` |

### management_registry

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/management_registry/gis_placement_card.dart:196` | `_GisPlacementCard.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/management_registry/gis_placement_card.dart:197`<br>`RegistryGisReportScreen` |
| `lib/management_registry/gis_report_screen.dart:2003` | `_ReportState._openHouse` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/management_registry/gis_report_screen.dart:2004`<br>`ManagementRegistryScreen` |
| `lib/management_registry/house_management.dart:164` | `_HouseManagementState.build.open` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/management_registry/house_management.dart:165`<br>`ManagementRegistryScreen` |
| `lib/management_registry/house_management.dart:467` | `_HouseManagementState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/management_registry/house_management.dart:468`<br>`ManagementRegistryScreen` |
| `lib/management_registry/management_registry_screen.dart:106` | `continueRegistryComparison` | `push` `Navigator` | `MaterialPageRoute` `lib/management_registry/management_registry_screen.dart:108`<br>`ManagementRegistryScreen` |
| `lib/management_registry/management_registry_screen.dart:398` | `_WorkspaceState._showGis` | `push` `Navigator` | `MaterialPageRoute` `lib/management_registry/management_registry_screen.dart:400`<br>`RegistryGisReportScreen` |
| `lib/management_registry/management_registry_screen.dart:992` | `_WorkspaceState._navigation` | `push` `Navigator` | `MaterialPageRoute` `lib/management_registry/management_registry_screen.dart:994`<br>`HouseDuplicatesScreen` |
| `lib/management_registry/map_link_dialog.dart:146` | `_presentRegistryLink` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/management_registry/map_link_dialog.dart:147`<br>`ManagementRegistryScreen` |
| `lib/management_registry/map_link_dialog.dart:326` | `_LinkDialogState._openLinked` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/management_registry/map_link_dialog.dart:327`<br>`ManagementRegistryScreen` |
| `lib/management_registry/registry_cards.dart:493` | `RegistryGisCandidate.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/management_registry/registry_cards.dart:494`<br>`ManagementRegistryScreen` |
| `lib/management_registry/registry_cards.dart:1333` | `RegistryGisCard._comparison` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/management_registry/registry_cards.dart:1334`<br>`RegistryGisReportScreen` |
| `lib/management_registry/registry_common.dart:354` | `_open` | `push` `Navigator` | `MaterialPageRoute` `lib/management_registry/registry_common.dart:356`<br>`ManagementRegistryScreen` |
| `lib/management_registry/registry_imports.dart:1004` | `_ImportCardState.addresses` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/management_registry/registry_imports.dart:1005`<br>`AddressCompareScreen` |
| `lib/management_registry/registry_imports.dart:2029` | `_ImportCardState.resultPanel` | `push` `Navigator` | `MaterialPageRoute` `lib/management_registry/registry_imports.dart:2031`<br>`RegistryGisReportScreen` |
| `lib/management_registry/registry_review.dart:565` | `_issuePage` | `push` `Navigator` | `MaterialPageRoute` `lib/management_registry/registry_review.dart:567`<br>`_IssueCard` |

### screens

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/screens/account_details_screen.dart:209` | `_AccountDetailsScreenState._previewDecisionFile` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_details_screen.dart:210`<br>`PrivateDocumentViewerScreen` |
| `lib/screens/account_details_screen.dart:436` | `_AccountDetailsScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_details_screen.dart:437`<br>`ResourceRulesScreen` |
| `lib/screens/account_details_screen.dart:458` | `_AccountDetailsScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_details_screen.dart:459`<br>`AccountDossier360Screen` |
| `lib/screens/account_details_screen.dart:476` | `_AccountDetailsScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_details_screen.dart:477`<br>`ResidentDossierScreen` |
| `lib/screens/account_details_screen.dart:547` | `_AccountDetailsScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_details_screen.dart:548`<br>`AnnouncementEditorScreen` |
| `lib/screens/account_details_screen.dart:571` | `_AccountDetailsScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_details_screen.dart:572`<br>`GisParamsScreen` |
| `lib/screens/account_details_screen.dart:670` | `_AccountDetailsScreenState._roomTile` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_details_screen.dart:670`<br>`GisParamsScreen` |
| `lib/screens/account_dossier_360_screen.dart:616` | `_AccountDossier360ScreenState._buildHeroCard` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_dossier_360_screen.dart:617`<br>`ResidentDossierScreen` |
| `lib/screens/account_dossier_360_screen.dart:1328` | `_AccountDossier360ScreenState._buildAppealCard` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_dossier_360_screen.dart:1329`<br>`IncidentDetailScreen` |
| `lib/screens/account_form_screen.dart:627` | `_AccountFormScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_form_screen.dart:628`<br>`AccountDossier360Screen` |
| `lib/screens/account_form_screen.dart:643` | `_AccountFormScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_form_screen.dart:644`<br>`ResidentDossierScreen` |
| `lib/screens/account_form_screen.dart:658` | `_AccountFormScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_form_screen.dart:659`<br>`AnnouncementEditorScreen` |
| `lib/screens/account_form_screen.dart:934` | `_AccountFormScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_form_screen.dart:934`<br>`ResourceRulesScreen` |
| `lib/screens/account_form_screen.dart:1109` | `_AccountFormScreenState._openGis` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_form_screen.dart:1110`<br>`AccountGisScreen` |
| `lib/screens/account_form_screen.dart:1485` | `_AccountFormScreenState._openPaymentHistory` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_form_screen.dart:1486`<br>`CashierDetailScreen` |
| `lib/screens/account_form_screen.dart:1508` | `_AccountFormScreenState._openDetails` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_form_screen.dart:1508`<br>`AccountDetailsScreen` |
| `lib/screens/account_gis_screen.dart:956` | `_AccountGisScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/account_gis_screen.dart:956`<br>`AccountDetailsScreen` |
| `lib/screens/accountant_help_screen.dart:22` | `openAccountantHelp` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/accountant_help_screen.dart:23`<br>`AccountantHelpScreen` |
| `lib/screens/accountant_help_screen.dart:125` | `_AccountantHelpScreenState._open` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/accountant_help_screen.dart:126`<br>`switch GuideDestination, см. карту имён` |
| `lib/screens/accounts_list_screen.dart:815` | `_AccountsListScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/accounts_list_screen.dart:816`<br>`AnnouncementEditorScreen` |
| `lib/screens/accounts_list_screen.dart:836` | `_AccountsListScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/accounts_list_screen.dart:837`<br>`DossierReviewQueueScreen` |
| `lib/screens/accounts_list_screen.dart:850` | `_AccountsListScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/accounts_list_screen.dart:851`<br>`OffBalanceScreen` |
| `lib/screens/accounts_list_screen.dart:1176` | `_AccountsListScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/accounts_list_screen.dart:1177`<br>`GisContactTransferScreen` |
| `lib/screens/accounts_list_screen.dart:1499` | `_AccountsListScreenState._buildAccountCardBody` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/accounts_list_screen.dart:1501`<br>`AccountDossier360Screen` |
| `lib/screens/accounts_list_screen.dart:1549` | `_AccountsListScreenState._buildAccountCardBody` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/accounts_list_screen.dart:1551`<br>`PaymentDocumentsScreen` |
| `lib/screens/accounts_list_screen.dart:1817` | `_AccountsListScreenState._buildAccountCardBody` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/accounts_list_screen.dart:1819`<br>`AccountDossier360Screen` |
| `lib/screens/accounts_list_screen.dart:1842` | `_AccountsListScreenState._buildAccountCardBody` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/accounts_list_screen.dart:1844`<br>`AccountDossier360Screen` |
| `lib/screens/accounts_list_screen.dart:1915` | `_AccountsListScreenState._editAccount` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/accounts_list_screen.dart:1917`<br>`AccountFormScreen` |
| `lib/screens/accounts_list_screen.dart:1934` | `_AccountsListScreenState._bulkCreate` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/accounts_list_screen.dart:1936`<br>`AccountsBulkScreen` |
| `lib/screens/accounts_list_screen.dart:1962` | `_AccountsListScreenState._createAccount` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/accounts_list_screen.dart:1964`<br>`AccountFormScreen` |
| `lib/screens/accounts_list_screen.dart:2060` | `_AccountsListScreenState._openGis` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/accounts_list_screen.dart:2062`<br>`AccountGisScreen` |
| `lib/screens/accounts_mass_screen.dart:1493` | `_AccountsMassScreenState._buildUpdateFieldsCard` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/accounts_mass_screen.dart:1494`<br>`ImportCenterScreen` |
| `lib/screens/action_log_list_screen.dart:509` | `_ActionLogListScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/action_log_list_screen.dart:510`<br>`OperationJobsScreen` |
| `lib/screens/activity_monitor_screen.dart:1322` | `_ActivityMonitorScreenState._showResidentDetails` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/activity_monitor_screen.dart:1324`<br>`PaymentDocumentsScreen` |
| `lib/screens/address_book_screen.dart:641` | `_AddressBookScreenState._openOffBalance` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/address_book_screen.dart:642`<br>`OffBalanceScreen` |
| `lib/screens/address_compare_screen.dart:3795` | `_AddressCompareScreenState._localCompareButton.openLocalCompare` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/address_compare_screen.dart:3795`<br>`LocalAddressCompareScreen` |
| `lib/screens/address_compare_screen.dart:4547` | `_AddressCompareScreenState._buildRecentSessionTile.open` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/address_compare_screen.dart:4548`<br>`AddressCompareScreen` |
| `lib/screens/ai_analytics_screen.dart:333` | `AiAnalyticsScreen.build` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/ai_analytics_screen.dart:335`<br>`_Selection` |
| `lib/screens/ai_analytics_screen.dart:370` | `AiAnalyticsScreen._ask` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/ai_analytics_screen.dart:372`<br>`_OrganizationChoice, PulseAssistantComposer, PulseSearchWorkspace` |
| `lib/screens/ai_analytics_screen.dart:469` | `AiAnalyticsScreen._ask.compose` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/ai_analytics_screen.dart:471`<br>`_Selection` |
| `lib/screens/ai_analytics_screen.dart:501` | `AiAnalyticsScreen._houseCoordinates` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/ai_analytics_screen.dart:503`<br>`PulseHouseCoordinates` |
| `lib/screens/announcement_editor_screen.dart:835` | `_AnnouncementEditorScreenState._openInWhatsapp` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/announcement_editor_screen.dart:837`<br>`WhatsappBroadcastScreen` |
| `lib/screens/announcements_management_screen.dart:74` | `_AnnouncementsManagementScreenState._openWhatsappBroadcast` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/announcements_management_screen.dart:76`<br>`WhatsappBroadcastScreen` |
| `lib/screens/announcements_management_screen.dart:81` | `_AnnouncementsManagementScreenState._openEditor` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/announcements_management_screen.dart:83`<br>`AnnouncementEditorScreen` |
| `lib/screens/billing_screen.dart:129` | `_BillingScreenState._openPreview` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/billing_screen.dart:129`<br>`ChargePreviewScreen` |
| `lib/screens/billing_screen.dart:517` | `_BillingScreenState._openReadiness` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/billing_screen.dart:517`<br>`MonthReadinessScreen` |
| `lib/screens/boiler_digital_twin_screen.dart:92` | `_BoilerDigitalTwinScreenState._openIncident` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/boiler_digital_twin_screen.dart:93`<br>`IncidentDetailScreen` |
| `lib/screens/boiler_digital_twin_screen.dart:100` | `_BoilerDigitalTwinScreenState._openComparison` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/boiler_digital_twin_screen.dart:101`<br>`BoilerHousesComparisonScreen` |
| `lib/screens/boiler_digital_twin_screen.dart:108` | `_BoilerDigitalTwinScreenState._openComparison` | `pushReplacement` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/boiler_digital_twin_screen.dart:109`<br>`BoilerDigitalTwinScreen` |
| `lib/screens/boiler_digital_twin_screen.dart:124` | `_BoilerDigitalTwinScreenState._openPilotKpi` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/boiler_digital_twin_screen.dart:125`<br>`DigitalTwinPilotKpiScreen` |
| `lib/screens/boiler_digital_twin_screen.dart:128` | `_BoilerDigitalTwinScreenState._openPilotKpi` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/boiler_digital_twin_screen.dart:129`<br>`BoilerDigitalTwinScreen` |
| `lib/screens/boiler_houses_comparison_screen.dart:343` | `_BoilerHousesComparisonScreenState._openItem` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/boiler_houses_comparison_screen.dart:344`<br>`BoilerDigitalTwinScreen` |
| `lib/screens/charge_preview_screen.dart:125` | `_ChargePreviewScreenState._open` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/charge_preview_screen.dart:125`<br>`(_) => page` |
| `lib/screens/charge_preview_screen.dart:132` | `_ChargePreviewScreenState._previewHouse` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/charge_preview_screen.dart:133`<br>`ChargePreviewScreen` |
| `lib/screens/command_palette.dart:111` | `_Result._Result.page` | `push` `Navigator.of(host)` | `MaterialPageRoute` `lib/screens/command_palette.dart:111`<br>`(_) => page` |
| `lib/screens/debt_notices_screen.dart:647` | `_DebtNoticesScreenState._buildNormalAppBar` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/debt_notices_screen.dart:649`<br>`WhatsappBroadcastScreen` |
| `lib/screens/debt_notices_screen.dart:744` | `_DebtNoticesScreenState._buildSelectionAppBar.openBroadcast` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/debt_notices_screen.dart:746`<br>`WhatsappBroadcastScreen` |
| `lib/screens/debt_notices_screen.dart:875` | `_DebtNoticesScreenState._openDebtRecoveryGuide` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/debt_notices_screen.dart:877`<br>`DebtRecoveryGuideScreen` |
| `lib/screens/debt_notices_screen.dart:2149` | `_DebtNoticesScreenState._openMassSendAnnouncementsDialog` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/debt_notices_screen.dart:2151`<br>`AnnouncementsManagementScreen` |
| `lib/screens/debt_recovery_guide_screen.dart:87` | `_DebtRecoveryGuideScreenState._open` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/debt_recovery_guide_screen.dart:87`<br>`(_) => screen` |
| `lib/screens/dossier_review_queue_screen.dart:319` | `_DossierReviewQueueScreenState.build` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/dossier_review_queue_screen.dart:321`<br>`ResidentDossierScreen` |
| `lib/screens/gis_screen.dart:278` | `_GisScreenState._openRequisites` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/gis_screen.dart:280`<br>`OrgRequisitesScreen` |
| `lib/screens/gis_screen.dart:1306` | `_GisScreenState._offlineOverview.link` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/gis_screen.dart:1306`<br>`(_) => screen` |
| `lib/screens/gis_screen.dart:1460` | `_GisScreenState.build` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/gis_screen.dart:1462`<br>`GisExecutorsScreen` |
| `lib/screens/gis_screen.dart:1669` | `_GisScreenState._openImportCenterForKind` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/gis_screen.dart:1670`<br>`ImportCenterScreen` |
| `lib/screens/gis_screen.dart:2958` | `_GisScreenState._transferEntry` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/gis_screen.dart:2958`<br>`GisTransferScreen` |
| `lib/screens/gis_screen.dart:3270` | `_GisScreenState._executorsEntry` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/gis_screen.dart:3272`<br>`GisExecutorsScreen` |
| `lib/screens/gis_screen.dart:3911` | `_GisScreenState._buildActiveSectionContent` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/gis_screen.dart:3912`<br>`MetersScreen` |
| `lib/screens/house_structure_screen.dart:157` | `_HouseStructureScreenState.build.openAnnouncement` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/house_structure_screen.dart:157`<br>`AnnouncementEditorScreen` |
| `lib/screens/house_structure_screen.dart:612` | `_HouseStructureScreenState._openAssignment` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/house_structure_screen.dart:612`<br>`EntranceAssignmentScreen` |
| `lib/screens/house_structure_screen.dart:893` | `_HouseStructureScreenState._openLiftParams` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/house_structure_screen.dart:893`<br>`GisParamsScreen` |
| `lib/screens/incident_detail_screen.dart:192` | `_IncidentDetailScreenState._openDigitalTwin` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/incident_detail_screen.dart:194`<br>`BoilerDigitalTwinScreen` |
| `lib/screens/incident_detail_screen.dart:228` | `_IncidentDetailScreenState._openEdit` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/incident_detail_screen.dart:230`<br>`IncidentFormScreen` |
| `lib/screens/incident_detail_screen.dart:244` | `_IncidentDetailScreenState._openFullScreenChat` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/incident_detail_screen.dart:246`<br>`IncidentChatScreen` |
| `lib/screens/incident_list_screen.dart:120` | `_IncidentListScreenState._openDigitalTwin` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/incident_list_screen.dart:122`<br>`BoilerDigitalTwinScreen` |
| `lib/screens/incident_list_screen.dart:1266` | `_IncidentListScreenState._buildContent.buildEntry` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/incident_list_screen.dart:1266`<br>`IncidentDetailScreen` |
| `lib/screens/incident_list_screen.dart:1544` | `_IncidentListScreenState._buildIncidentCardWidget` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/incident_list_screen.dart:1546`<br>`IncidentDetailScreen` |
| `lib/screens/incident_list_screen.dart:1805` | `_IncidentListScreenState._createIncident` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/incident_list_screen.dart:1807`<br>`IncidentFormScreen` |
| `lib/screens/incident_list_screen.dart:1829` | `_IncidentListScreenState._editIncident` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/incident_list_screen.dart:1831`<br>`IncidentFormScreen` |
| `lib/screens/login_screen.dart:115` | `_LoginScreenState._openAddServerScreen` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/login_screen.dart:117`<br>`AddServerScreen` |
| `lib/screens/login_screen.dart:385` | `_LoginScreenState.build` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/login_screen.dart:387`<br>`VpnHelpScreen` |
| `lib/screens/login_screen.dart:436` | `_LoginScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/login_screen.dart:437`<br>`LegalInfoScreen` |
| `lib/screens/login_screen.dart:470` | `_LoginScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/login_screen.dart:471`<br>`LegalInfoScreen` |
| `lib/screens/login_screen.dart:504` | `_LoginScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/login_screen.dart:505`<br>`LegalInfoScreen` |
| `lib/screens/management_company_detail_screen.dart:108` | `_ManagementCompanyDetailScreenState._openEditForm` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/management_company_detail_screen.dart:110`<br>`ManagementCompanyFormScreen` |
| `lib/screens/management_company_list_screen.dart:80` | `_ManagementCompanyListScreenState._openDetail` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/management_company_list_screen.dart:82`<br>`ManagementCompanyDetailScreen` |
| `lib/screens/management_company_list_screen.dart:89` | `_ManagementCompanyListScreenState._openCreateForm` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/management_company_list_screen.dart:91`<br>`ManagementCompanyFormScreen` |
| `lib/screens/management_company_list_screen.dart:280` | `_ManagementCompanyListScreenState._buildCompanyCard` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/management_company_list_screen.dart:282`<br>`ManagementCompanyFormScreen` |
| `lib/screens/map_screen.dart:357` | `MapScreenState._openDigitalTwinHubMenu` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/map_screen.dart:358`<br>`BoilerHousesComparisonScreen` |
| `lib/screens/map_screen.dart:371` | `MapScreenState._openDigitalTwinHubMenu` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/map_screen.dart:372`<br>`DigitalTwinPilotKpiScreen` |
| `lib/screens/map_screen.dart:375` | `MapScreenState._openDigitalTwinHubMenu` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/map_screen.dart:376`<br>`BoilerDigitalTwinScreen` |
| `lib/screens/map_screen.dart:3136` | `MapScreenState._openCreateIncidentFromSegment` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/map_screen.dart:3137`<br>`IncidentFormScreen` |
| `lib/screens/map_screen.dart:3154` | `MapScreenState._openCreateIncidentFromNode` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/map_screen.dart:3155`<br>`IncidentFormScreen` |
| `lib/screens/map_screen.dart:3930` | `MapScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/map_screen.dart:3931`<br>`IncidentDetailScreen` |
| `lib/screens/map_screen.dart:4050` | `MapScreenState.build` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/map_screen.dart:4052`<br>`ActionLogListScreen` |
| `lib/screens/map_screen.dart:4120` | `MapScreenState.build` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/map_screen.dart:4122`<br>`IncidentListScreen` |
| `lib/screens/map_screen.dart:4947` | `MapScreenState._buildFloatingMenu` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/map_screen.dart:4949`<br>`ProfileScreen` |
| `lib/screens/map_screen.dart:4965` | `MapScreenState._buildFloatingMenu` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/map_screen.dart:4967`<br>`SettingsScreen` |
| `lib/screens/map_screen.dart:4985` | `MapScreenState._buildFloatingMenu` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/map_screen.dart:4987`<br>`FinanceHome` |
| `lib/screens/map_screen.dart:5003` | `MapScreenState._buildFloatingMenu` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/map_screen.dart:5005`<br>`IncidentReportsScreen` |
| `lib/screens/map_screen.dart:5021` | `MapScreenState._buildFloatingMenu` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/map_screen.dart:5023`<br>`ReportsScreen` |
| `lib/screens/map_screen.dart:5037` | `MapScreenState._buildFloatingMenu` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/map_screen.dart:5039`<br>`CustomReportScreen` |
| `lib/screens/map_screen.dart:5057` | `MapScreenState._buildFloatingMenu` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/map_screen.dart:5059`<br>`SettingsScreen` |
| `lib/screens/map_screen.dart:5936` | `MapScreenState._buildTemporaryRepairCallout` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/map_screen.dart:5937`<br>`IncidentDetailScreen` |
| `lib/screens/map_screen.dart:8047` | `MapScreenState._openBoilerDigitalTwin` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/map_screen.dart:8048`<br>`BoilerDigitalTwinScreen` |
| `lib/screens/map_screen.dart:8053` | `MapScreenState._openBoilerDigitalTwin` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/map_screen.dart:8054`<br>`IncidentDetailScreen` |
| `lib/screens/map_screen.dart:8090` | `MapScreenState._showBoilerHouseDetailSheet` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/map_screen.dart:8091`<br>`IncidentFormScreen` |
| `lib/screens/map_screen.dart:8099` | `MapScreenState._showBoilerHouseDetailSheet` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/map_screen.dart:8100`<br>`IncidentDetailScreen` |
| `lib/screens/map_screen.dart:8214` | `MapScreenState._showBoilerHouseIncidents` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/map_screen.dart:8216`<br>`IncidentListScreen` |
| `lib/screens/map_screen.dart:8406` | `MapScreenState._showLocationIncidents` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/map_screen.dart:8408`<br>`IncidentListScreen` |
| `lib/screens/month_readiness_screen.dart:141` | `_MonthReadinessState._open` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/month_readiness_screen.dart:141`<br>`(_) => page` |
| `lib/screens/off_balance_screen.dart:1163` | `_OffBalanceScreenState._buildAccountsTab` | `push` `Navigator.of(ctx)` | `MaterialPageRoute` `lib/screens/off_balance_screen.dart:1164`<br>`AccountDetailsScreen` |
| `lib/screens/off_balance_screen.dart:1318` | `_OffBalanceScreenState._buildDocumentsTab` | `push` `Navigator.of(ctx)` | `MaterialPageRoute` `lib/screens/off_balance_screen.dart:1319`<br>`CashierDetailScreen` |
| `lib/screens/org_requisites_screen.dart:654` | `_OrgRequisitesScreenState._buildCard` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/org_requisites_screen.dart:656`<br>`SberConnectionScreen` |
| `lib/screens/organization_form_screen.dart:645` | `_OrganizationFormScreenState._registryAccess` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/organization_form_screen.dart:646`<br>`RegistryAccessScreen` |
| `lib/screens/organizations_screen.dart:305` | `_OrganizationsScreenState.build` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/organizations_screen.dart:307`<br>`BackupsScreen` |
| `lib/screens/organizations_screen.dart:350` | `_OrganizationsScreenState.build` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/organizations_screen.dart:352`<br>`BackupsScreen` |
| `lib/screens/organizations_screen.dart:546` | `_OrganizationsScreenState._openForm` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/organizations_screen.dart:548`<br>`OrganizationFormScreen` |
| `lib/screens/payment_documents_screen.dart:2929` | `_PaymentDocumentsScreenState._selectDocumentAction` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/payment_documents_screen.dart:2930`<br>`QrReviewScreen` |
| `lib/screens/payment_documents_screen.dart:2939` | `_PaymentDocumentsScreenState._selectDocumentAction` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/payment_documents_screen.dart:2940`<br>`CashierHelpScreen` |
| `lib/screens/payment_documents_screen.dart:2957` | `_PaymentDocumentsScreenState._openReconcile` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/payment_documents_screen.dart:2959`<br>`ReceiptReconcileScreen` |
| `lib/screens/payment_documents_screen.dart:2962` | `_PaymentDocumentsScreenState._openDiagnostics` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/payment_documents_screen.dart:2964`<br>`ReceiptDiagnosticsScreen` |
| `lib/screens/payment_documents_screen.dart:2968` | `_PaymentDocumentsScreenState._openOffBalance` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/payment_documents_screen.dart:2970`<br>`OffBalanceScreen` |
| `lib/screens/payment_documents_screen.dart:3923` | `_PaymentDocumentsScreenState._buildDocumentCard` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/payment_documents_screen.dart:3923`<br>`CashierDetailScreen` |
| `lib/screens/payment_documents_screen.dart:4485` | `_PaymentDocumentsScreenState._showCreateDocumentDialog` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/payment_documents_screen.dart:4487`<br>`CashierDetailScreen` |
| `lib/screens/profile_screen.dart:219` | `_ProfileScreenState._showFullscreenAvatar` | `push` `Navigator.of(context)` | `PageRouteBuilder` `lib/screens/profile_screen.dart:220`<br>`Scaffold, просмотр аватара` |
| `lib/screens/profile_screen.dart:666` | `_ProfileScreenState._buildContent` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/profile_screen.dart:667`<br>`AccountDeletionScreen` |
| `lib/screens/receipt_diagnostics_screen.dart:468` | `_ReceiptDiagnosticsScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/receipt_diagnostics_screen.dart:469`<br>`ReceiptReconcileScreen` |
| `lib/screens/receipt_diagnostics_screen.dart:1030` | `_ReceiptDiagnosticsScreenState._buildAnomalyCard` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/receipt_diagnostics_screen.dart:1031`<br>`CashierDetailScreen` |
| `lib/screens/receipt_reconcile_screen.dart:496` | `_ReceiptReconcileScreenState._openScanPreview` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/receipt_reconcile_screen.dart:497`<br>`PrivateDocumentViewerScreen` |
| `lib/screens/receipt_reconcile_screen.dart:654` | `_ReceiptReconcileScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/receipt_reconcile_screen.dart:655`<br>`ReceiptDiagnosticsScreen` |
| `lib/screens/reports_screen.dart:115` | `_ReportsScreenState._openAccountCard` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/reports_screen.dart:117`<br>`CashierDetailScreen` |
| `lib/screens/reports_screen.dart:354` | `_ReportsScreenState.build` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/reports_screen.dart:354`<br>`AiAnalyticsScreen` |
| `lib/screens/reports_screen.dart:965` | `_ReportsScreenState._loadReport` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/reports_screen.dart:965`<br>`SalesRegistryScreen` |
| `lib/screens/reports_screen.dart:972` | `_ReportsScreenState._loadReport` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/reports_screen.dart:974`<br>`PaymentsRegisterScreen` |
| `lib/screens/reports_screen.dart:2748` | `_ReportsScreenState._buildHouseSummaryResult` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/reports_screen.dart:2748`<br>`_HouseDetailView` |
| `lib/screens/reports_screen.dart:4003` | `_ReportsScreenState._buildBenefitStatsResult` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/reports_screen.dart:4005`<br>`BenefitsScreen` |
| `lib/screens/reports_screen.dart:5283` | `_HouseDetailViewState._results` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/reports_screen.dart:5285`<br>`CashierDetailScreen` |
| `lib/screens/resident_dossier_screen.dart:682` | `_ResidentDossierScreenState._openDocViewer` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/resident_dossier_screen.dart:684`<br>`PrivateDocumentViewerScreen` |
| `lib/screens/resident_dossier_screen.dart:699` | `_ResidentDossierScreenState._sendPersonalAnnouncement` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/resident_dossier_screen.dart:701`<br>`AnnouncementEditorScreen` |
| `lib/screens/resident_dossier_screen.dart:769` | `_ResidentDossierScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/resident_dossier_screen.dart:770`<br>`AccountDossier360Screen` |
| `lib/screens/resource_rules_screen.dart:92` | `_ResourceRulesScreenState._create` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/resource_rules_screen.dart:93`<br>`ResourceRuleForm` |
| `lib/screens/server_list_screen.dart:210` | `ServerListScreen._openAddServer` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/server_list_screen.dart:212`<br>`AddServerScreen` |
| `lib/screens/server_list_screen.dart:217` | `ServerListScreen._openEditServer` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/server_list_screen.dart:219`<br>`AddServerScreen` |
| `lib/screens/settings_screen.dart:778` | `_SettingsScreenState._pushScreen` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/settings_screen.dart:780`<br>`(_) => screen` |
| `lib/screens/settings_screen.dart:2280` | `_SettingsScreenState._openCategory` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/settings_screen.dart:2282`<br>`SettingsCategoryScreen` |
| `lib/screens/settings_screen.dart:3976` | `_UserManagementScreenState._buildUserTile` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/settings_screen.dart:3978`<br>`UserProfileScreen` |
| `lib/screens/settings_screen.dart:4168` | `UserProfileScreen._showFullscreenAvatar` | `push` `Navigator.of(context)` | `PageRouteBuilder` `lib/screens/settings_screen.dart:4169`<br>`Scaffold, просмотр аватара` |
| `lib/screens/settings_screen.dart:4449` | `UserProfileScreen.build` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/settings_screen.dart:4451`<br>`ActionLogListScreen` |
| `lib/screens/settings_screen.dart:4477` | `UserProfileScreen.build` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/settings_screen.dart:4479`<br>`PermissionEditorScreen` |
| `lib/screens/settings_screen.dart:4572` | `UserProfileScreen.build` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/settings_screen.dart:4574`<br>`WorkLocationPolicyScreen` |
| `lib/screens/tariffs_screen.dart:202` | `_TariffsScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/tariffs_screen.dart:202`<br>`ResourceRulesScreen` |
| `lib/screens/whatsapp_broadcast_screen.dart:372` | `_WhatsappBroadcastScreenState._openPulseReviewQueue` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/whatsapp_broadcast_screen.dart:373`<br>`PulseReviewQueueScreen` |
| `lib/screens/whatsapp_dialog_chat_sheet.dart:738` | `_WhatsappDialogChatSheetState.build.buildHeaderExtras` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/whatsapp_dialog_chat_sheet.dart:739`<br>`ResidentDossierScreen` |

### screens/cashier_detail

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:530` | `_CashierDetailScreenState._openGisExtras` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/cashier_detail/cashier_detail_screen.dart:532`<br>`PdExtraScreen` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:547` | `_CashierDetailScreenState._openPeriodDoc` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/cashier_detail/cashier_detail_screen.dart:549`<br>`CashierDetailScreen` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:620` | `_CashierDetailScreenState._previewDecisionFile` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/cashier_detail/cashier_detail_screen.dart:621`<br>`PrivateDocumentViewerScreen` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:835` | `_CashierDetailScreenState._openReceiptScanViewer` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/cashier_detail/cashier_detail_screen.dart:836`<br>`PrivateDocumentViewerScreen` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:1001` | `_CashierDetailScreenState._openResidentDossier` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/cashier_detail/cashier_detail_screen.dart:1003`<br>`ResidentDossierScreen` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:1016` | `_CashierDetailScreenState._openDossier360` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/cashier_detail/cashier_detail_screen.dart:1018`<br>`AccountDossier360Screen` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:1032` | `_CashierDetailScreenState._openResidentAnnouncement` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/cashier_detail/cashier_detail_screen.dart:1034`<br>`AnnouncementEditorScreen` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:1143` | `_CashierDetailScreenState._buildAppBarActions` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/cashier_detail/cashier_detail_screen.dart:1145`<br>`CashierHelpScreen` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:1343` | `_CashierDetailScreenState._buildMobileOverflowMenu` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/cashier_detail/cashier_detail_screen.dart:1345`<br>`CashierHelpScreen` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:1503` | `_CashierDetailScreenState._buildLoadedBody.previewAfterReading` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/cashier_detail/cashier_detail_screen.dart:1503`<br>`ChargePreviewScreen` |

### screens/import_center

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/screens/import_center/import_center_screen.dart:1927` | `_ImportCenterScreenState._jobsButton` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/import_center/import_center_screen.dart:1928`<br>`OperationJobsScreen` |
| `lib/screens/import_center/import_center_screen.dart:1985` | `_ImportCenterScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/import_center/import_center_screen.dart:1986`<br>`ReceiptReconcileScreen` |
| `lib/screens/import_center/import_center_screen.dart:1996` | `_ImportCenterScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/import_center/import_center_screen.dart:1997`<br>`ReceiptDiagnosticsScreen` |
| `lib/screens/import_center/import_center_screen.dart:2302` | `_ImportCenterScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/import_center/import_center_screen.dart:2303`<br>`ImportPreviewFullScreenPage` |
| `lib/screens/import_center/import_center_screen.dart:4273` | `_ImportCenterScreenState._reconciliationSessionTile` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/import_center/import_center_screen.dart:4274`<br>`AddressCompareScreen` |

### screens/meters

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/screens/meters/meter_bulk_readings_screen.dart:820` | `_MeterBulkReadingsScreenState._previewHouse` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/meters/meter_bulk_readings_screen.dart:820`<br>`ChargePreviewScreen` |
| `lib/screens/meters/meter_detail_screen.dart:701` | `_MeterDetailScreenState._openOtherMeter` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/meters/meter_detail_screen.dart:702`<br>`MeterDetailScreen` |
| `lib/screens/meters/meters_screen.dart:301` | `_MetersScreenState._openDetail` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/meters/meters_screen.dart:302`<br>`MeterDetailScreen` |
| `lib/screens/meters/meters_screen.dart:348` | `_MetersScreenState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/meters/meters_screen.dart:349`<br>`MeterBulkReadingsScreen` |

### screens/qr_payments

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/screens/qr_payments/qr_guidance.dart:42` | `QrBankNotice.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/qr_payments/qr_guidance.dart:43`<br>`SberConnectionScreen` |
| `lib/screens/qr_payments/review_screen.dart:89` | `_QrReviewScreenState._open` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/qr_payments/review_screen.dart:91`<br>`QrDecisionScreen` |
| `lib/screens/qr_payments/review_screen.dart:100` | `_QrReviewScreenState._open` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/qr_payments/review_screen.dart:102`<br>`_MatchScreen` |
| `lib/screens/qr_payments/sber_connection_screen.dart:78` | `SberSettingsNotice.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/screens/qr_payments/sber_connection_screen.dart:79`<br>`SberConnectionScreen` |

### screens/reports

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/screens/reports/custom_report_screen.dart:1523` | `_CustomReportScreenState._openAccountDoc` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/reports/custom_report_screen.dart:1525`<br>`CashierDetailScreen` |
| `lib/screens/reports/custom_report_screen.dart:1792` | `_CustomReportScreenState._showPersonDetail` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/reports/custom_report_screen.dart:1794`<br>`CashierDetailScreen` |
| `lib/screens/reports/payments_register_screen.dart:980` | `_PaymentsRegisterScreenState._openPaymentDetailSheet` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/reports/payments_register_screen.dart:982`<br>`CashierDetailScreen` |

### screens/settings

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/screens/settings/settings_catalog.dart:30` | `SettingsEntry.navigation` | `push` `Navigator` | `MaterialPageRoute` `lib/screens/settings/settings_catalog.dart:32`<br>`(_) => destination` |

### widgets

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/widgets/boiler_house_form_dialog.dart:362` | `_BoilerHouseFormDialogState._openFullscreenPhoto` | `push` `Navigator` | `MaterialPageRoute` `lib/widgets/boiler_house_form_dialog.dart:364`<br>`FullscreenImageViewer` |
| `lib/widgets/gis_appeals_actions.dart:405` | `pickAndOpenGisAppealsImport` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/gis_appeals_actions.dart:406`<br>`ImportCenterScreen` |
| `lib/widgets/gis_payment_docs_actions.dart:70` | `pickAndOpenPaymentDocsXlsImport` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/gis_payment_docs_actions.dart:71`<br>`ImportCenterScreen` |
| `lib/widgets/house_form_dialog.dart:3384` | `_HouseFormDialogState._openWorks` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/house_form_dialog.dart:3384`<br>`HouseWorksScreen` |
| `lib/widgets/house_form_dialog.dart:3395` | `_HouseFormDialogState._openWorkPlans` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/house_form_dialog.dart:3395`<br>`HouseWorkPlansScreen` |
| `lib/widgets/house_form_dialog.dart:3406` | `_HouseFormDialogState._openWorkReports` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/house_form_dialog.dart:3406`<br>`HouseWorkReportsScreen` |
| `lib/widgets/house_form_dialog.dart:3417` | `_HouseFormDialogState._openStructure` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/house_form_dialog.dart:3417`<br>`HouseStructureScreen` |
| `lib/widgets/house_form_dialog.dart:3432` | `_HouseFormDialogState._openParams` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/house_form_dialog.dart:3432`<br>`GisParamsScreen` |
| `lib/widgets/incident_text_editor.dart:157` | `_IncidentTextActionsState._expand` | `push` `Navigator.of(context)` | `Navigator.of(context).push(route)`<br>`lib/widgets/incident_text_editor.dart:138` |
| `lib/widgets/legal_case_sheet.dart:800` | `_LegalCaseSheetState._openOrDownloadCurrentFile` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/legal_case_sheet.dart:801`<br>`PrivateDocumentViewerScreen` |
| `lib/widgets/legal_case_sheet.dart:846` | `_LegalCaseSheetState._openArchivedEventFile` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/legal_case_sheet.dart:847`<br>`PrivateDocumentViewerScreen` |
| `lib/widgets/pulse_table_export.dart:113` | `PulseTableExport.show` | `push` `Navigator.of(owner)` | `Navigator.of(owner).push(route)`<br>`lib/widgets/pulse_table_export.dart:75` |
| `lib/widgets/receipt_reconcile_sheet.dart:965` | `_ReceiptReconcileSheetState._openOriginalScan` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/receipt_reconcile_sheet.dart:966`<br>`PrivateDocumentViewerScreen` |
| `lib/widgets/sync_center_sheet.dart:334` | `_SyncCenterSheetState.build` | `push` `Navigator` | `MaterialPageRoute` `lib/widgets/sync_center_sheet.dart:336`<br>`SyncQueueScreen` |
| `lib/widgets/sync_status_badge.dart:35` | `SyncStatusBadge.build` | `push` `Navigator` | `MaterialPageRoute` `lib/widgets/sync_status_badge.dart:37`<br>`SyncQueueScreen` |
| `lib/widgets/user_profile_sheet.dart:135` | `UserProfileSheet._showFullscreenAvatar` | `push` `Navigator.of(context)` | `PageRouteBuilder` `lib/widgets/user_profile_sheet.dart:136`<br>`IosCircleIconButton` |

### widgets/boiler_house

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/widgets/boiler_house/boiler_house_detail_sheet.dart:565` | `_BoilerHouseDetailSheetState.build` | `push` `nav` | `MaterialPageRoute` `lib/widgets/boiler_house/boiler_house_detail_sheet.dart:566`<br>`BoilerDigitalTwinScreen` |
| `lib/widgets/boiler_house/boiler_house_detail_sheet.dart:820` | `_BoilerHouseDetailSheetState.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/boiler_house/boiler_house_detail_sheet.dart:821`<br>`FullscreenImageViewer` |
| `lib/widgets/boiler_house/digital_twin/boiler_live_telemetry_banner.dart:47` | `BoilerLiveTelemetryBanner._openDigitalTwin` | `push` `Navigator` | `MaterialPageRoute` `lib/widgets/boiler_house/digital_twin/boiler_live_telemetry_banner.dart:49`<br>`BoilerDigitalTwinScreen` |

### widgets/house_detail

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/widgets/house_detail/house_detail_sheet.dart:293` | `_HouseDetailSheetState._confirmAndToggleOffBalance` | `push` `navigator` | `MaterialPageRoute` `lib/widgets/house_detail/house_detail_sheet.dart:294`<br>`OffBalanceScreen` |
| `lib/widgets/house_detail/house_detail_sheet.dart:892` | `_HouseDetailSheetState._buildQuickActions` | `push` `navigator` | `MaterialPageRoute` `lib/widgets/house_detail/house_detail_sheet.dart:893`<br>`AccountsListScreen` |
| `lib/widgets/house_detail/house_detail_sheet.dart:937` | `_HouseDetailSheetState._buildQuickActions` | `push` `navigator` | `MaterialPageRoute` `lib/widgets/house_detail/house_detail_sheet.dart:938`<br>`HouseStructureScreen` |
| `lib/widgets/house_detail/house_detail_sheet.dart:958` | `_HouseDetailSheetState._buildQuickActions` | `push` `navigator` | `MaterialPageRoute` `lib/widgets/house_detail/house_detail_sheet.dart:959`<br>`AnnouncementEditorScreen` |
| `lib/widgets/house_detail/house_incidents_card.dart:96` | `_HouseIncidentsCardState._openIncidentDetail` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/house_detail/house_incidents_card.dart:97`<br>`IncidentDetailScreen` |
| `lib/widgets/house_detail/house_media_docs.dart:204` | `_HousePhotosCardState._openFullscreen` | `push` `Navigator` | `PageRouteBuilder` `lib/widgets/house_detail/house_media_docs.dart:206`<br>`FullscreenImageViewer` |

### widgets/incident_detail

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/widgets/incident_detail/chat_attachment.dart:131` | `_ChatAttachmentState._open` | `push` `Navigator` | `MaterialPageRoute` `lib/widgets/incident_detail/chat_attachment.dart:133`<br>`PrivateDocumentViewerScreen` |
| `lib/widgets/incident_detail/gis_appeal_card.dart:1777` | `_GisAppealCardState._executorPicker` | `push` `Navigator` | `MaterialPageRoute` `lib/widgets/incident_detail/gis_appeal_card.dart:1779`<br>`GisExecutorsScreen` |
| `lib/widgets/incident_detail/gis_pretrial_panel.dart:312` | `GisPretrialPanel._openPdf` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/incident_detail/gis_pretrial_panel.dart:313`<br>`PrivateDocumentViewerScreen` |
| `lib/widgets/incident_detail/gis_pretrial_panel.dart:695` | `GisPretrialPanel.build` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/incident_detail/gis_pretrial_panel.dart:696`<br>`PaymentDocumentsScreen` |
| `lib/widgets/incident_detail/incident_chat_card.dart:74` | `_IncidentChatCardState._openFullScreenChat` | `push` `Navigator` | `MaterialPageRoute` `lib/widgets/incident_detail/incident_chat_card.dart:76`<br>`IncidentChatScreen` |
| `lib/widgets/incident_detail/incident_photos_card.dart:272` | `_IncidentPhotosCardState._openFullscreen` | `push` `Navigator` | `PageRouteBuilder` `lib/widgets/incident_detail/incident_photos_card.dart:274`<br>`FullscreenImageViewer` |

### widgets/meters

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/widgets/meters/meter_gis_exchange_sheet.dart:1191` | `_MeterGisExchangeSheetState._buildExportTab` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/meters/meter_gis_exchange_sheet.dart:1192`<br>`MeterDetailScreen` |
| `lib/widgets/meters/meter_gis_exchange_sheet.dart:1890` | `_MeterGisExchangeSheetState._buildHistoryTab` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/meters/meter_gis_exchange_sheet.dart:1891`<br>`MeterDetailScreen` |

### widgets/pulse_search

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/widgets/pulse_search/results.dart:314` | `_ResultsState._content` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/pulse_search/results.dart:315`<br>`_Record` |
| `lib/widgets/pulse_search/results.dart:481` | `_RecordState.build` | `push` `Navigator` | `MaterialPageRoute` `lib/widgets/pulse_search/results.dart:483`<br>`full из switch на 453, _HouseInfo / MeterDetailScreen / BoilerDigitalTwinScreen / AccountDetailsScreen / IncidentDetailScreen` |
| `lib/widgets/pulse_search/suggestions.dart:55` | `_PulseSuggestionsState._select` | `push` `Navigator.of(context)` | `Navigator.of(context).push(editor)`<br>`lib/widgets/pulse_search/suggestions.dart:50` |
| `lib/widgets/pulse_search/workspace.dart:174` | `_Session.open` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/pulse_search/workspace.dart:175`<br>`_Results` |
| `lib/widgets/pulse_search/workspace.dart:189` | `_Session.openPanel` | `push` `Navigator.of(context)` | `MaterialPageRoute` `lib/widgets/pulse_search/workspace.dart:189`<br>`_Panel` |

### Запуск

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/main.dart:741` | `_MyAppState._openPush` | `push` `navigator` | `navigator.push(route)`<br>`lib/main.dart:647`<br>`lib/main.dart:684`<br>`lib/main.dart:713`<br>также financeRoute на 623 и 703 |

## Удаление маршрута и возврат до условия · 31

### finance/advances

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/advances/access.dart:55` | `_DeskState.dispose` | `removeRoute` `dialog.navigator` | `dialog.navigator?.removeRoute(dialog)` |

### finance/annual

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/annual/screens.dart:107` | `_Scoped._close` | `removeRoute` `route.navigator` | `route.navigator?.removeRoute(route)` |

### finance/bank

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/bank/screens.dart:80` | `_open.close` | `removeRoute` `navigator` | `navigator.removeRoute(route)` |

### finance/payroll

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/payroll/forms.dart:220` | `_EditorState._verify` | `popUntil` `Navigator.of(context)` | `Navigator.of(context).popUntil((route) => route == page)` |

### finance/purchases

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/purchases/incident_block.dart:707` | `_CompletionState.build` | `removeRoute` `Navigator.of(context)` | `Navigator.of(context).removeRoute(route!)` |

### finance/reports

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/finance/reports/screens.dart:100` | `_Scoped._close` | `removeRoute` `route.navigator` | `route.navigator?.removeRoute(route)` |

### screens

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/screens/account_deletion_screen.dart:118` | `_AccountDeletionScreenState._submitDeletion` | `popUntil` `Navigator.of(context)` | `Navigator.of(context).popUntil((route) => route.isFirst)` |
| `lib/screens/account_details_screen.dart:127` | `_AccountDetailsScreenState.initState` | `removeRoute` `Navigator.of(context)` | `Navigator.of(context).removeRoute(route)` |
| `lib/screens/account_dossier_360_screen.dart:94` | `_AccountDossier360ScreenState._handleDeleted` | `removeRoute` `Navigator.of(context)` | `Navigator.of(context).removeRoute(route)` |
| `lib/screens/action_log_list_screen.dart:412` | `_ActionLogListScreenState._clearLogs` | `removeRoute` `details.navigator` | `details.navigator?.removeRoute(details)` |
| `lib/screens/ai_analytics_screen.dart:588` | `AiAnalyticsScreen._direct` | `removeRoute` `route.navigator` | `route.navigator?.removeRoute(route)` |
| `lib/screens/ai_analytics_screen.dart:691` | `_SelectionState._expire` | `removeRoute` `picker.navigator` | `picker.navigator?.removeRoute(picker)` |
| `lib/screens/audit_finance_screen.dart:132` | `_AuditFinanceScreenState.initState` | `removeRoute` `details.navigator` | `details.navigator?.removeRoute(details)` |
| `lib/screens/map_screen.dart:624` | `MapScreenState._openRegistryHouse` | `popUntil` `Navigator.of(context)` | `Navigator.of(context).popUntil((r) => r == route \|\| r.isFirst)` |
| `lib/screens/permission_editor_screen.dart:94` | `_PermissionEditorScreenState.initState` | `removeRoute` `Navigator.of(context)` | `Navigator.of(context).removeRoute(route)` |

### screens/cashier_detail

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:134` | `_CashierDetailScreenState._handleRemoteDocumentDeleted` | `removeRoute` `nav` | `nav.removeRoute(sheet)` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:140` | `_CashierDetailScreenState._handleRemoteDocumentDeleted` | `removeRoute` `nav` | `nav.removeRoute(route)` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:872` | `_CashierDetailScreenState.build` | `removeRoute` `sheet.navigator` | `sheet.navigator?.removeRoute(sheet)` |
| `lib/screens/cashier_detail/cashier_detail_screen.dart:875` | `_CashierDetailScreenState.build` | `removeRoute` `route.navigator` | `route.navigator?.removeRoute(route)` |
| `lib/screens/cashier_detail/cashier_receipt_dialog.dart:479` | `_CashierReceiptDialogState.build` | `removeRoute` `route.navigator` | `route.navigator?.removeRoute(route)` |

### widgets

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/widgets/ai_report_sheet.dart:232` | `_AiReportSheetState._expire` | `removeRoute` `prompt.navigator` | `prompt.navigator?.removeRoute(prompt)` |
| `lib/widgets/fullscreen_image_viewer.dart:60` | `_FullscreenImageViewerState._updatePhotos` | `removeRoute` `Navigator.of(context)` | `Navigator.of(context).removeRoute(route)` |
| `lib/widgets/incident_text_editor.dart:112` | `_IncidentTextActionsState._dismiss` | `removeRoute` `route.navigator` | `route.navigator?.removeRoute(route)` |
| `lib/widgets/pulse_review_batch_dialog.dart:94` | `_PulseReviewBatchDialogState._apply` | `removeRoute` `Navigator.of(context)` | `Navigator.of(context).removeRoute(route, summary)` |
| `lib/widgets/pulse_table_export.dart:55` | `PulseTableExport.cancel` | `removeRoute` `route.navigator` | `route.navigator?.removeRoute(route)` |
| `lib/widgets/user_profile_sheet.dart:192` | `watchUserRemoval` | `removeRoute` `Navigator.of(context)` | `Navigator.of(context).removeRoute(route)` |

### widgets/boiler_house

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/widgets/boiler_house/boiler_house_detail_sheet.dart:141` | `_BoilerHouseDetailSheetState.initState` | `removeRoute` `Navigator.of(context)` | `Navigator.of(context).removeRoute(route)` |

### widgets/equipment

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/widgets/equipment/equipment_unit_detail_sheet.dart:131` | `_EquipmentUnitDetailSheetState._closeRemoved` | `removeRoute` `Navigator.of(context)` | `Navigator.of(context).removeRoute(route)` |

### widgets/pulse_search

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/widgets/pulse_search/suggestions.dart:35` | `_PulseSuggestionsState.dispose` | `removeRoute` `editor.navigator` | `editor.navigator?.removeRoute(editor)` |

### Запуск

| Вызов | Контекст | Метод и получатель | Маршрут / выражение |
| --- | --- | --- | --- |
| `lib/main.dart:411` | `_MyAppState._cancelSessionSubscriptions` | `removeRoute` `oldRoute.navigator` | `oldRoute.navigator?.removeRoute(oldRoute)` |
| `lib/main.dart:742` | `_MyAppState._openPush` | `removeRoute` `navigator` | `navigator.removeRoute(previous)` |

## Конструкторы вне аргумента push

Включены фабрики, генераторы и отложенные переменные.

| Место | Контекст | Тип | Назначение / построитель |
| --- | --- | --- | --- |
| `lib/finance/advances/access.dart:94` | `_DeskState._edit` | `DialogRoute` | `(context) => _Action(scope: original, verb: verb, row: entry, data: data)` |
| `lib/finance/advances/hub.dart:79` | `_AdvanceHubState.build` | `MaterialPageRoute` | `_Workspace` |
| `lib/finance/bank/screens.dart:72` | `_open` | `MaterialPageRoute` | `page через _syncState, _open на 68` |
| `lib/finance/finance_home.dart:40` | `financeRoute` | `MaterialPageRoute` | `см. карту имён и уведомлений` |
| `lib/finance/finance_home.dart:88` | `financeRoute` | `MaterialPageRoute` | `см. карту имён и уведомлений` |
| `lib/finance/payroll/screens.dart:168` | `_WorkspaceState._pages` | `MaterialPageRoute` | `_Directory` |
| `lib/finance/purchases/screens.dart:237` | `_PurchaseWorkspaceState.build` | `MaterialPageRoute` | `widget.root → _Queue / _Detail / Scaffold на 78–100` |
| `lib/main.dart:647` | `_MyAppState._openPush` | `MaterialPageRoute` | `см. карту имён и уведомлений` |
| `lib/main.dart:684` | `_MyAppState._openPush` | `MaterialPageRoute` | `см. карту имён и уведомлений` |
| `lib/main.dart:713` | `_MyAppState._openPush` | `MaterialPageRoute` | `см. карту имён и уведомлений` |
| `lib/widgets/incident_text_editor.dart:138` | `_IncidentTextActionsState._expand` | `DialogRoute` | `(context) => ScaffoldMessenger( child: _Editor( title: title, initial: original, limit: li…` |
| `lib/widgets/pulse_search/suggestions.dart:50` | `_PulseSuggestionsState._select` | `DialogRoute` | `(_) => _Editor(item, widget.maxLength)` |
| `lib/widgets/pulse_search/workspace.dart:96` | `_WorkspaceState.build` | `MaterialPageRoute` | `_Panel, _Menu` |
| `lib/widgets/pulse_table_export.dart:75` | `PulseTableExport.show` | `DialogRoute` | `(context) => _ExportDialog( format: format, personal: publicSubject == null, submit: (limi…` |

## Передача готовой страницы в функцию

Для обобщённых построителей перечислены вызовы с виджетом во вложенных аргументах. Для методов с одинаковыми именами область ограничена библиотекой. Каталог настроек приведён в [точках входа](01_navigation_entries.md).

### finance/advances

| Вызов | Контекст | Функция | Аргумент |
| --- | --- | --- | --- |
| `lib/finance/advances/expense.dart:392` | `_file` | `_privateRoute` | `PrivateDocumentViewerScreen` `lib/finance/advances/expense.dart:394` |
| `lib/finance/advances/expense_form.dart:10` | `_edit` | `_privateRoute` | `_Action` `lib/finance/advances/expense_form.dart:12` |
| `lib/finance/advances/purchases.dart:337` | `_PurchasesSectionState.build` | `show` | `_Editor` `lib/finance/advances/purchases.dart:337` |
| `lib/finance/advances/purchases.dart:345` | `_PurchasesSectionState.build` | `show` | `_Numbering` `lib/finance/advances/purchases.dart:345` |
| `lib/finance/advances/purchases.dart:371` | `_PurchasesSectionState.build.form` | `show` | `_Decision` `lib/finance/advances/purchases.dart:371` |
| `lib/finance/advances/purchases.dart:434` | `_PurchasesSectionState.build` | `show` | `_Editor` `lib/finance/advances/purchases.dart:434` |

### finance/bank

| Вызов | Контекст | Функция | Аргумент |
| --- | --- | --- | --- |
| `lib/finance/bank/detail.dart:25` | `_openDetail` | `_open` | `_BankPage` `lib/finance/bank/detail.dart:31` |
| `lib/finance/bank/screens.dart:241` | `_BankHomeState._statement` | `_open` | `_Statement` `lib/finance/bank/screens.dart:244` |
| `lib/finance/bank/screens.dart:619` | `_BankHomeState._tools` | `_open` | `_Filters` `lib/finance/bank/screens.dart:622` |
| `lib/finance/bank/screens.dart:896` | `_BankHomeState._issue` | `_open` | `_Reason` `lib/finance/bank/screens.dart:899` |
| `lib/finance/bank/statement.dart:320` | `_DayCheckState._save` | `_open` | `_CheckForm` `lib/finance/bank/statement.dart:323` |

### finance/journal

| Вызов | Контекст | Функция | Аргумент |
| --- | --- | --- | --- |
| `lib/finance/journal/accounts.dart:268` | `_DirectoryState.build` | `open` | `PeriodsScreen` `lib/finance/journal/accounts.dart:268` |
| `lib/finance/journal/accounts.dart:429` | `_AccountsState.action` | `open` | `_AccountEdit` `lib/finance/journal/accounts.dart:430` |
| `lib/finance/journal/accounts.dart:471` | `_AccountsState.row.edit` | `open` | `_AccountEdit` `lib/finance/journal/accounts.dart:472` |
| `lib/finance/journal/accounts.dart:551` | `_AccountsState.row` | `open` | `JournalScreen` `lib/finance/journal/accounts.dart:551` |
| `lib/finance/journal/accounts.dart:576` | `_AccountsState.row` | `open` | `_ProofView` `lib/finance/journal/accounts.dart:577` |
| `lib/finance/journal/accounts.dart:584` | `_AccountsState.row` | `open` | `_ProofUpload` `lib/finance/journal/accounts.dart:585` |
| `lib/finance/journal/accounts.dart:598` | `_AccountsState.row` | `open` | `_History` `lib/finance/journal/accounts.dart:598` |
| `lib/finance/journal/accounts.dart:1043` | `_PeriodsState.action` | `open` | `_PeriodEdit` `lib/finance/journal/accounts.dart:1043` |
| `lib/finance/journal/accounts.dart:1145` | `_PeriodsState.row` | `open` | `JournalScreen` `lib/finance/journal/accounts.dart:1146` |
| `lib/finance/journal/accounts.dart:1162` | `_PeriodsState.row` | `open` | `_PeriodEdit` `lib/finance/journal/accounts.dart:1162` |
| `lib/finance/journal/operations.dart:159` | `_OperationsState.filter` | `_open` | `_Filters` `lib/finance/journal/operations.dart:161` |
| `lib/finance/journal/screens.dart:248` | `_ReadState.form` | `_open` | `JournalForm` `lib/finance/journal/screens.dart:250` |
| `lib/finance/journal/screens.dart:254` | `_ReadState.form` | `_open` | `JournalScreen` `lib/finance/journal/screens.dart:254` |

### finance/payroll

| Вызов | Контекст | Функция | Аргумент |
| --- | --- | --- | --- |
| `lib/finance/payroll/accrual.dart:295` | `_confirmation` | `_open` | `_Document` `lib/finance/payroll/accrual.dart:297` |

### finance/purchases

| Вызов | Контекст | Функция | Аргумент |
| --- | --- | --- | --- |
| `lib/finance/purchases/actions.dart:283` | `_OperationState._handoff` | `_open` | `_Operation` `lib/finance/purchases/actions.dart:285` |
| `lib/finance/purchases/actions.dart:429` | `_OperationState._link` | `_open` | `_Expenses` `lib/finance/purchases/actions.dart:429` |
| `lib/finance/purchases/budget.dart:49` | `_BudgetsState._openForm` | `_open` | `_BudgetForm` `lib/finance/purchases/budget.dart:51` |
| `lib/finance/purchases/budget_approval.dart:147` | `_ApprovalBudgets._details` | `_open` | `_Overrun` `lib/finance/purchases/budget_approval.dart:149` |
| `lib/finance/purchases/detail.dart:158` | `_DetailState._related` | `_open` | `_Detail` `lib/finance/purchases/detail.dart:158` |
| `lib/finance/purchases/detail.dart:163` | `_DetailState._extra` | `_open` | `_Editor` `lib/finance/purchases/detail.dart:165` |
| `lib/finance/purchases/detail.dart:171` | `_DetailState._match` | `_open` | `_Catalog` `lib/finance/purchases/detail.dart:171` |
| `lib/finance/purchases/editor.dart:378` | `_EditorState._line` | `_open` | `_LineEditor` `lib/finance/purchases/editor.dart:380` |
| `lib/finance/purchases/editor.dart:868` | `_LineEditorState._pick` | `_open` | `_Catalog` `lib/finance/purchases/editor.dart:868` |
| `lib/finance/purchases/editor.dart:1060` | `_CatalogState._add` | `_open` | `_NewProduct` `lib/finance/purchases/editor.dart:1060` |
| `lib/finance/purchases/queue.dart:182` | `_QueueState._openDetail` | `_open` | `_Detail` `lib/finance/purchases/queue.dart:182` |
| `lib/finance/purchases/queue.dart:188` | `_QueueState._add` | `_open` | `_IncidentPicker` `lib/finance/purchases/queue.dart:188` |
| `lib/finance/purchases/queue.dart:192` | `_QueueState._add` | `_open` | `_Editor` `lib/finance/purchases/queue.dart:194` |
| `lib/finance/purchases/queue.dart:437` | `_QueueState.build` | `_open` | `_Budgets` `lib/finance/purchases/queue.dart:437` |
| `lib/finance/purchases/queue.dart:440` | `_QueueState.build` | `_open` | `_Catalog` `lib/finance/purchases/queue.dart:440` |
| `lib/finance/purchases/queue.dart:442` | `_QueueState.build` | `_open` | `_Settings` `lib/finance/purchases/queue.dart:442` |

### finance/receipts

| Вызов | Контекст | Функция | Аргумент |
| --- | --- | --- | --- |
| `lib/finance/receipts/bank_proof.dart:67` | `_BankProofCard.build` | `_open` | `_BankProofForm` `lib/finance/receipts/bank_proof.dart:67` |
| `lib/finance/receipts/bank_proof.dart:87` | `_BankProofCard.build` | `_open` | `PrivateDocumentViewerScreen` `lib/finance/receipts/bank_proof.dart:95` |
| `lib/finance/receipts/payments.dart:196` | `_PaymentListState.build` | `_open` | `QrReviewScreen` `lib/finance/receipts/payments.dart:196` |
| `lib/finance/receipts/payments.dart:318` | `_PaymentListState.build` | `_open` | `CashReceiptScreen` `lib/finance/receipts/payments.dart:321` |
| `lib/finance/receipts/payments.dart:401` | `_PaymentDetail.build` | `_open` | `_PaymentReview` `lib/finance/receipts/payments.dart:401` |
| `lib/finance/receipts/payments.dart:486` | `_PaymentDetail.build` | `_open` | `_DirectionForm` `lib/finance/receipts/payments.dart:486` |
| `lib/finance/receipts/shifts.dart:95` | `_localQueue` | `_open` | `SyncQueueScreen` `lib/finance/receipts/shifts.dart:95` |
| `lib/finance/receipts/shifts.dart:520` | `_ShiftDetail.build` | `_open` | `PrivateDocumentViewerScreen` `lib/finance/receipts/shifts.dart:523` |

### screens

| Вызов | Контекст | Функция | Аргумент |
| --- | --- | --- | --- |
| `lib/screens/charge_preview_screen.dart:173` | `_ChargePreviewScreenState._issue` | `_open` | `AccountDetailsScreen` `lib/screens/charge_preview_screen.dart:174` |
| `lib/screens/charge_preview_screen.dart:181` | `_ChargePreviewScreenState._issue` | `_open` | `MeterBulkReadingsScreen` `lib/screens/charge_preview_screen.dart:182` |
| `lib/screens/command_palette.dart:182` | `_PaletteState._menu` | `_Result.page` | `SettingsScreen` `lib/screens/command_palette.dart:186` |
| `lib/screens/command_palette.dart:191` | `_PaletteState._menu` | `_Result.page` | `ActionLogListScreen` `lib/screens/command_palette.dart:195` |
| `lib/screens/command_palette.dart:200` | `_PaletteState._menu` | `_Result.page` | `IncidentListScreen` `lib/screens/command_palette.dart:204` |
| `lib/screens/command_palette.dart:208` | `_PaletteState._menu` | `_Result.page` | `ProfileScreen` `lib/screens/command_palette.dart:212` |
| `lib/screens/command_palette.dart:217` | `_PaletteState._menu` | `_Result.page` | `IncidentReportsScreen` `lib/screens/command_palette.dart:223` |
| `lib/screens/command_palette.dart:229` | `_PaletteState._menu` | `_Result.page` | `SettingsScreen` `lib/screens/command_palette.dart:233` |
| `lib/screens/command_palette.dart:247` | `_PaletteState._menu` | `_Result.page` | `AccountantHelpScreen` `lib/screens/command_palette.dart:252`<br>`SettingsScreen` `lib/screens/command_palette.dart:253` |
| `lib/screens/command_palette.dart:280` | `_PaletteState._local` | `_Result.page` | `IncidentDetailScreen` `lib/screens/command_palette.dart:284` |
| `lib/screens/command_palette.dart:324` | `_PaletteState._accounts` | `_Result.page` | `PaymentDocumentsScreen` `lib/screens/command_palette.dart:328` |
| `lib/screens/command_palette.dart:331` | `_PaletteState._accounts` | `_Result.page` | `AccountDetailsScreen` `lib/screens/command_palette.dart:335` |
| `lib/screens/command_palette.dart:341` | `_PaletteState._accounts` | `_Result.page` | `AccountDossier360Screen` `lib/screens/command_palette.dart:345` |
| `lib/screens/command_palette.dart:411` | `_PaletteState._search` | `_Result.page` | `MeterDetailScreen` `lib/screens/command_palette.dart:415` |
| `lib/screens/debt_recovery_guide_screen.dart:187` | `_DebtRecoveryGuideScreenState.build` | `_open` | `OrgRequisitesScreen` `lib/screens/debt_recovery_guide_screen.dart:187` |
| `lib/screens/debt_recovery_guide_screen.dart:200` | `_DebtRecoveryGuideScreenState.build` | `_open` | `DossierReviewQueueScreen` `lib/screens/debt_recovery_guide_screen.dart:200` |
| `lib/screens/debt_recovery_guide_screen.dart:243` | `_DebtRecoveryGuideScreenState.build` | `_open` | `AnnouncementsManagementScreen` `lib/screens/debt_recovery_guide_screen.dart:243` |
| `lib/screens/debt_recovery_guide_screen.dart:275` | `_DebtRecoveryGuideScreenState.build` | `_open` | `PaymentDocumentsScreen` `lib/screens/debt_recovery_guide_screen.dart:275` |
| `lib/screens/debt_recovery_guide_screen.dart:507` | `_DebtRecoveryGuideScreenState.build` | `_open` | `OrgRequisitesScreen` `lib/screens/debt_recovery_guide_screen.dart:507` |
| `lib/screens/debt_recovery_guide_screen.dart:515` | `_DebtRecoveryGuideScreenState.build` | `_open` | `DossierReviewQueueScreen` `lib/screens/debt_recovery_guide_screen.dart:515` |
| `lib/screens/debt_recovery_guide_screen.dart:523` | `_DebtRecoveryGuideScreenState.build` | `_open` | `PaymentDocumentsScreen` `lib/screens/debt_recovery_guide_screen.dart:523` |
| `lib/screens/debt_recovery_guide_screen.dart:531` | `_DebtRecoveryGuideScreenState.build` | `_open` | `AnnouncementsManagementScreen` `lib/screens/debt_recovery_guide_screen.dart:531` |
| `lib/screens/debt_recovery_guide_screen.dart:539` | `_DebtRecoveryGuideScreenState.build` | `_open` | `ReportsScreen` `lib/screens/debt_recovery_guide_screen.dart:539` |
| `lib/screens/gis_screen.dart:1313` | `_GisScreenState._offlineOverview` | `link` | `AddressBookScreen` `lib/screens/gis_screen.dart:1313` |
| `lib/screens/gis_screen.dart:1314` | `_GisScreenState._offlineOverview` | `link` | `AccountsListScreen` `lib/screens/gis_screen.dart:1314` |
| `lib/screens/gis_screen.dart:1316` | `_GisScreenState._offlineOverview` | `link` | `PaymentDocumentsScreen` `lib/screens/gis_screen.dart:1316` |
| `lib/screens/gis_screen.dart:1317` | `_GisScreenState._offlineOverview` | `link` | `OrgRequisitesScreen` `lib/screens/gis_screen.dart:1317` |
| `lib/screens/gis_screen.dart:1319` | `_GisScreenState._offlineOverview` | `link` | `PaymentsRegisterScreen` `lib/screens/gis_screen.dart:1319` |
| `lib/screens/gis_screen.dart:1321` | `_GisScreenState._offlineOverview` | `link` | `IncidentListScreen` `lib/screens/gis_screen.dart:1321` |
| `lib/screens/gis_screen.dart:1323` | `_GisScreenState._offlineOverview` | `link` | `AddressBookScreen` `lib/screens/gis_screen.dart:1323` |
| `lib/screens/gis_screen.dart:1325` | `_GisScreenState._offlineOverview` | `link` | `MetersScreen` `lib/screens/gis_screen.dart:1325` |
| `lib/screens/settings_screen.dart:643` | `_SettingsScreenState._handleFullSync` | `_pushScreen` | `SyncQueueScreen` `lib/screens/settings_screen.dart:643` |
| `lib/screens/settings_screen.dart:2884` | `_SettingsScreenState._buildProfileHeroCard` | `_pushScreen` | `ProfileScreen` `lib/screens/settings_screen.dart:2884` |
| `lib/screens/settings_screen.dart:2986` | `_SettingsScreenState._buildSyncAlertBanner` | `_pushScreen` | `SyncQueueScreen` `lib/screens/settings_screen.dart:2986` |
| `lib/screens/settings_screen.dart:3078` | `_SettingsScreenState._buildSearchResultsList` | `_pushScreen` | `ProfileScreen` `lib/screens/settings_screen.dart:3078` |
