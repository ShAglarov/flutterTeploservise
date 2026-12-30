import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/services/location_service.dart';

class AnnouncementHouses extends Fake implements LocationService {
  @override
  Future<Map<HouseBuildingKind, int>> houseKindCounts({
    int? boilerHouseId,
    bool assignedOnly = false,
    bool unassignedOnly = false,
  }) async => {for (final k in HouseBuildingKind.values) k: 3};

  @override
  Future<List<SavedLocationResponse>> mapHousePage({
    CancelToken? cancelToken,
    required int? boilerHouseId,
    bool assignedOnly = false,
    required String query,
    required int skip,
    required int afterId,
    required int limit,
    HouseBuildingKind? houseKind,
  }) async => [
    for (final id in [11, 12, 13])
      SavedLocationResponse(
        id: id,
        name: 'Мира, $id',
        latitude: 0,
        longitude: 0,
        createdAt: '',
        gisHouseKind: houseKind?.gisCode,
      ),
  ];
}
