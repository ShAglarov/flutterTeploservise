/// Каталог всех ключей разрешений.
/// Зеркалирует backend: app/core/permission_registry.py
/// и iOS: Services/PermissionKey.swift
///
/// Использование:
/// ```dart
/// if (await permissionService.hasPermission(PermissionKey.incidentCreate)) { ... }
/// ```
class PermissionKey {
  PermissionKey._();

  // ─── Котельные ───
  static const boilerHouseRead = 'boiler_house.read';
  static const boilerHouseCreate = 'boiler_house.create';
  static const boilerHouseUpdate = 'boiler_house.update';
  static const boilerHouseDelete = 'boiler_house.delete';
  static const boilerHouseExport = 'boiler_house.export';
  static const boilerHouseImport = 'boiler_house.import';

  // ─── Адреса ───
  static const savedLocationRead = 'saved_location.read';
  static const savedLocationCreate = 'saved_location.create';
  static const savedLocationUpdate = 'saved_location.update';
  static const savedLocationDelete = 'saved_location.delete';

  // ─── Лицевые счета ───
  static const accountRead = 'account.read';
  static const accountCreate = 'account.create';
  static const accountUpdate = 'account.update';
  static const accountDelete = 'account.delete';
  static const accountImport = 'account.import';
  static const accountExport = 'account.export';
  static const accountAssign = 'account.assign';

  // ─── Инциденты ───
  static const incidentRead = 'incident.read';
  static const incidentCreate = 'incident.create';
  static const incidentUpdate = 'incident.update';
  static const incidentDelete = 'incident.delete';
  static const incidentApprove = 'incident.approve';

  // ─── Комментарии к инцидентам ───
  static const incidentCommentRead = 'incident_comment.read';
  static const incidentCommentCreate = 'incident_comment.create';
  static const incidentCommentDelete = 'incident_comment.delete';

  // ─── Фотографии ───
  static const photoCreate = 'photo.create';
  static const photoDelete = 'photo.delete';

  // ─── Управляющие компании ───
  static const managementCompanyRead = 'management_company.read';
  static const managementCompanyCreate = 'management_company.create';
  static const managementCompanyUpdate = 'management_company.update';
  static const managementCompanyDelete = 'management_company.delete';
  static const managementCompanyImport = 'management_company.import';
  static const managementCompanyExport = 'management_company.export';

  // ─── Поиск Pulse и аналитика ───
  static const pulseSearchRead = 'pulse_search.read';
  static const pulseSearchContacts = 'pulse_search.contacts';
  static const pulseSearchDocuments = 'pulse_search.documents';
  static const pulseSearchMessages = 'pulse_search.messages';
  static const pulseSearchIdentity = 'pulse_search.identity';
  static const pulseSearchAudit = 'pulse_search.audit';
  static const pulseSearchExport = 'pulse_search.export';
  static const pulseSearchExternalRaw = 'pulse_search.external_raw';
  static const pulseSearchSave = 'pulse_search.save';
  static const pulseSearchShare = 'pulse_search.share';
  static const pulseSearchManage = 'pulse_search.manage';
  static const pulseAnalyticsDashboard = 'pulse_analytics.dashboard';
  static const pulseAnalyticsSchedule = 'pulse_analytics.schedule';
  static const pulseAnalyticsAlerts = 'pulse_analytics.alerts';

  // ─── Отчёты ───
  static const reportRead = 'report.read';
  static const reportCreate = 'report.create';
  static const reportApprove = 'report.approve';

  // ─── Журнал работы ───
  static const operationLogRead = 'operation_log.read';
  static const operationLogCreate = 'operation_log.create';
  static const operationLogUpdate = 'operation_log.update';

  // ─── Жильцы ───
  static const residentRead = 'resident.read';
  static const residentCreate = 'resident.create';
  static const residentUpdate = 'resident.update';
  static const residentDelete = 'resident.delete';

  // ─── Досье и документы жильцов ───
  static const residentDossierRead = 'resident_dossier.read';
  static const residentDossierUpdate = 'resident_dossier.update';
  static const residentDossierVerify = 'resident_dossier.verify';
  static const residentDossierDelete = 'resident_dossier.delete';

  // ─── Объявления жильцам ───
  static const announcementRead = 'announcement.read';
  static const announcementCreate = 'announcement.create';
  static const announcementUpdate = 'announcement.update';
  static const announcementDelete = 'announcement.delete';

  // ─── Судебно-претензионная работа ───
  static const legalCaseRead = 'legal_case.read';
  static const legalCaseUpdate = 'legal_case.update';
  static const legalCaseUploadDecision = 'legal_case.upload_decision';

  // ─── Сверка по чекам и диагностика ───
  static const receiptReconcileRead = 'receipt_reconcile.read';
  static const receiptReconcileScan = 'receipt_reconcile.scan';
  static const receiptReconcileApply = 'receipt_reconcile.apply';
  static const receiptReconcileUndo = 'receipt_reconcile.undo';

  // Сверка банковских переводов по QR доступна в том числе РСО.
  static const qrPaymentsReconcile = 'qr_payments.reconcile';

  // ─── Приборы учёта (ИПУ / ОДПУ) ───
  static const meterRead = 'meter.read';
  static const meterWrite = 'meter.write';
  static const meterReadings = 'meter.readings';
  static const meterGisExchange = 'meter.gis_exchange';
  static const meterSettings = 'meter.settings';

  // ─── Тепловые сети (ГИС-трассы) ───
  static const heatingNetworkRead = 'heating_network.read';
  static const heatingNetworkWrite = 'heating_network.write';

  // ─── Оборудование котельных и запчасти ───
  static const equipmentRead = 'equipment.read';
  static const equipmentWrite = 'equipment.write';
  static const equipmentDelete = 'equipment.delete';

  // ─── Финансовые полномочия УК выдаются отдельно от ролей ───
  static const financeRead = 'finance.read';
  static const financeManage = 'finance.manage';
  static const financePost = 'finance.post';
  static const financeCorrect = 'finance.correct';
  static const financeExport = 'finance.export';
  static const financeClose = 'finance.close';
  static const financeReopen = 'finance.reopen';
  static const financeReconcile = 'finance.reconcile';
  static const financeCashier = 'finance.cashier';
  static const purchaseRead = 'purchase.read';
  static const purchaseCreate = 'purchase.create';
  static const purchaseApprove = 'purchase.approve';
  static const purchaseBuy = 'purchase.buy';
  static const purchaseDocuments = 'purchase.documents';
  static const payrollRead = 'payroll.read';
  static const payrollManage = 'payroll.manage';
  static const payrollPay = 'payroll.pay';
  static const payrollExport = 'payroll.export';

  static const financeKeys = <String>{
    financeRead, financeManage, financePost, financeCorrect, financeExport,
    financeClose, financeReopen, financeReconcile, financeCashier,
    purchaseRead, purchaseCreate, purchaseApprove, purchaseBuy, purchaseDocuments,
    payrollRead, payrollManage, payrollPay, payrollExport,
  };

  // Подотчёт доступен также РСО. Не даёт доступа к финансам УК.
  static const advanceCreate = 'advance.create';
  static const advanceBuy = 'advance.buy';
  static const advanceApprove = 'advance.approve';
  static const advanceCash = 'advance.cash';
  static const advanceAccount = 'advance.account';
  static const advanceBank = 'advance.bank';
  static const advanceRead = 'advance.read';
  static const advanceMaterial = 'advance.material';
  static const advanceRecords = 'advance.records';
  static const advanceExport = 'advance.export';
  static const advanceManage = 'advance.manage';

  static const advanceKeys = <String>{
    advanceCreate, advanceBuy, advanceApprove, advanceCash, advanceAccount,
    advanceBank, advanceRead, advanceMaterial, advanceRecords, advanceExport,
    advanceManage,
  };
  static const financialAssignments = <String>{...financeKeys, ...advanceKeys};

  /// Совместимость с матрицами УК до появления отдельного раздела.
  /// Явный запрет действует даже при наличии старых прав на закупки.
  static Set<String> effectiveAdvanceRights(
    Map<String, bool> permissions,
    String organizationFunction,
  ) {
    if (!const {'uk', 'both', 'rso'}.contains(organizationFunction)) return {};
    const legacy = {
      advanceCreate: [purchaseCreate],
      advanceBuy: [purchaseBuy],
      advanceApprove: [purchaseApprove],
      advanceManage: [financeManage],
      advanceCash: [financeCashier, financePost],
    };
    return {
      for (final key in advanceKeys)
        if (permissions[key] ??
            (organizationFunction != 'rso' &&
                legacy[key]?.every((k) => permissions[k] == true) == true))
          key,
    };
  }

  // ─── Пользователи ───
  static const userRead = 'user.read';
  static const userCreate = 'user.create';
  static const userUpdate = 'user.update';
  static const userDelete = 'user.delete';
  static const userManagePermissions = 'user.manage_permissions';
  static const userExport = 'user.export';

  // ─── Системные ───
  static const actionLogRead = 'action_log.read';
  static const analyticsRead = 'analytics.read';
  static const dataImport = 'data.import';
  static const dataExport = 'data.export';
  static const syncManage = 'sync.manage';

  // ─── Скоуп ───
  static const scopeAllObjects = 'scope.all_objects';
  static const scopeAllIncidents = 'scope.all_incidents';

  /// Остались в старых назначениях и истории. Отдельных действий в Pulse нет.
  static const legacyOnly = <String>{
    boilerHouseImport, managementCompanyImport, incidentApprove, reportCreate, reportApprove,
    operationLogRead, operationLogUpdate, syncManage,
  };

  /// Все ключи.
  static const List<String> allKeys = [
    boilerHouseRead, boilerHouseCreate, boilerHouseUpdate, boilerHouseDelete,
    boilerHouseExport, boilerHouseImport,
    savedLocationRead, savedLocationCreate, savedLocationUpdate, savedLocationDelete,
    accountRead, accountCreate, accountUpdate, accountDelete,
    accountImport, accountExport, accountAssign,
    incidentRead, incidentCreate, incidentUpdate, incidentDelete, incidentApprove,
    incidentCommentRead, incidentCommentCreate, incidentCommentDelete,
    photoCreate, photoDelete,
    residentRead, residentCreate, residentUpdate, residentDelete,
    residentDossierRead, residentDossierUpdate, residentDossierVerify, residentDossierDelete,
    announcementRead, announcementCreate, announcementUpdate, announcementDelete,
    legalCaseRead, legalCaseUpdate, legalCaseUploadDecision,
    receiptReconcileRead, receiptReconcileScan, receiptReconcileApply, receiptReconcileUndo,
    qrPaymentsReconcile,
    meterRead, meterWrite, meterReadings, meterGisExchange, meterSettings,
    heatingNetworkRead, heatingNetworkWrite,
    equipmentRead, equipmentWrite, equipmentDelete,
    ...financeKeys,
    ...advanceKeys,
    managementCompanyRead, managementCompanyCreate, managementCompanyUpdate,
    managementCompanyDelete, managementCompanyImport, managementCompanyExport,
    pulseSearchRead, pulseSearchContacts, pulseSearchDocuments,
    pulseSearchMessages, pulseSearchIdentity, pulseSearchAudit,
    pulseSearchExport, pulseSearchExternalRaw, pulseSearchSave,
    pulseSearchShare, pulseSearchManage, pulseAnalyticsDashboard,
    pulseAnalyticsSchedule, pulseAnalyticsAlerts,
    reportRead, reportCreate, reportApprove,
    operationLogRead, operationLogCreate, operationLogUpdate,
    userRead, userCreate, userUpdate, userDelete,
    userManagePermissions, userExport,
    actionLogRead, analyticsRead, dataImport, dataExport, syncManage,
    scopeAllObjects, scopeAllIncidents,
  ];
}
