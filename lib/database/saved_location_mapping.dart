import 'dart:convert';

import '../models/incident_models.dart' show PhotoInfo;
import '../models/location_models.dart';
import 'database.dart';

/// Дом из Drift для наблюдаемого каталога и офлайн-ответов API.
/// Фото передаются только при отдельной загрузке из housePhotos.
SavedLocationResponse savedLocationResponse(
  SavedLocationDb loc, {
  required bool isRsoOnly,
  List<PhotoInfo>? photos,
}) {
  final balance = houseBalance(
    isRsoOnly: isRsoOnly,
    boilerHouseId: loc.boilerHouseId,
    isOffBalance: loc.isOffBalance,
    manual: loc.offBalanceManual,
    reason: loc.offBalanceReason,
    since: loc.offBalanceSince,
  );
  return SavedLocationResponse(
    id: loc.backendId ?? 0,
    name: loc.name ?? '',
    latitude: loc.latitude ?? 0.0,
    longitude: loc.longitude ?? 0.0,
    managementCompanyId: loc.managementCompany,
    managementCompanyName: loc.managementCompanyName,
    boilerHouseId: loc.boilerHouseId,
    floors: loc.floors,
    residentsCount: loc.residentsCount,
    rooms: loc.rooms,
    totalArea: loc.totalArea,
    yearBuilt: loc.yearBuilt,
    fiasHouseGuid: loc.fiasHouseGuid,
    fiasAOGuid: loc.fiasAOGuid,
    locationUUID: loc.locationUUID,
    accountsCount: loc.accounts,
    providesHeating: loc.providesHeating,
    providesHotWater: loc.providesHotWater,
    heatLoadHeatingGcalH: loc.heatLoadHeatingGcalH,
    heatLoadDhwGcalH: loc.heatLoadDhwGcalH,
    createdAt: loc.updatedAt?.toIso8601String() ?? DateTime.now().toIso8601String(),
    updatedAt: loc.serverRevision ?? loc.updatedAt?.toUtc().toIso8601String().replaceFirst('.000Z', 'Z'),
    // Характеристики и поля ГИС — без них карточка дома открывалась
    // пустой, хотя на сервере значения были сохранены.
    cadastralNumber: loc.cadastralNumber,
    commissioningDate: loc.commissioningDate?.toIso8601String(),
    stoveType: loc.stoveType,
    housingType: loc.housingType,
    entrancesCount: loc.entrancesCount,
    nonlivingCount: loc.nonlivingCount,
    nonlivingArea: loc.nonlivingArea,
    gisOktmo: loc.gisOktmo,
    gisState: loc.gisState,
    gisLifecycleStage: loc.gisLifecycleStage,
    undergroundFloors: loc.undergroundFloors,
    gisTimezone: loc.gisTimezone,
    gisCulturalHeritage: loc.gisCulturalHeritage,
    gisFederalProperty: loc.gisFederalProperty,
    gisMunicipalProperty: loc.gisMunicipalProperty,
    gisHostelType: loc.gisHostelType,
    gisStatus: loc.gisStatus,
    isOffBalance: balance.off,
    offBalanceReason: balance.reason,
    offBalanceManual: loc.offBalanceManual,
    offBalanceSince: balance.since,
    gisHouseKind: loc.gisHouseKind,
    gisUniqueNumber: loc.gisUniqueNumber,
    additionalData: () {
      final rawJson = loc.additionalDataJson;
      if (rawJson == null || rawJson.isEmpty) return null;
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
      return null;
    }(),
    photos: photos,
  );
}
