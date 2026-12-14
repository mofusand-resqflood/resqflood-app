import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/sos/widgets/victim_category_chips.dart';
import 'package:resqflood_app/models/household_profile.dart';
import 'package:resqflood_app/models/offline_item.dart';
import 'package:resqflood_app/models/sos_request.dart';
import 'package:resqflood_app/services/sos_service.dart';

SosService _service() {
  return SosService.forTesting(
    currentUserId: () => 'resident-123',
    addToQueue: ({
      required String requestType,
      required String payload,
      String? clientId,
    }) async => 1,
    getAllItems: () async => <OfflineItem>[],
    syncPendingItems: () async {},
  );
}

SosRequest _request({List<String> victimCategories = const []}) {
  return SosRequest(
    emergencyType: 'Evacuation',
    description: 'Water is rising',
    location: 'Jalan Merdeka, Kedah',
    peopleAffected: 3,
    medicalEmergency: false,
    victimCategories: victimCategories,
    createdAt: DateTime(2026, 12, 13, 12),
  );
}

void main() {
  group('RQF-309 household profile pre-selects chips', () {
    test('empty household selects nothing', () {
      expect(
        VictimCategoryChips.fromHousehold(const HouseholdProfile()),
        isEmpty,
      );
    });

    test('only adults selects nothing', () {
      expect(
        VictimCategoryChips.fromHousehold(const HouseholdProfile(adults: 2)),
        isEmpty,
      );
    });

    test('elderly and children select Elderly and Child', () {
      expect(
        VictimCategoryChips.fromHousehold(
          const HouseholdProfile(adults: 2, elderly: 1, children: 2),
        ),
        ['elderly', 'child'],
      );
    });

    test('disabled selects Disabled', () {
      expect(
        VictimCategoryChips.fromHousehold(const HouseholdProfile(disabled: 1)),
        ['disabled'],
      );
    });

    test('a full household selects all three it can know about', () {
      expect(
        VictimCategoryChips.fromHousehold(
          const HouseholdProfile(
            adults: 2,
            elderly: 1,
            children: 1,
            disabled: 1,
          ),
        ),
        ['elderly', 'child', 'disabled'],
      );
    });
  });

  group('RQF-309 categories merge into the request data', () {
    test('selected categories are added to the SOS payload', () {
      final prepared = _service().prepare(
        _request(victimCategories: const ['child', 'elderly']),
      );

      expect(prepared.payload['victim_categories'], ['elderly', 'child']);
      expect(
        (prepared.toQueueJson()['payload']
            as Map<String, dynamic>)['victim_categories'],
        ['elderly', 'child'],
      );
    });

    test('no selection sends an empty list', () {
      final prepared = _service().prepare(_request());

      expect(prepared.payload['victim_categories'], isEmpty);
    });

    test('duplicates are removed and the order is fixed', () {
      final prepared = _service().prepare(
        _request(victimCategories: const ['pets', 'elderly', 'pets']),
      );

      expect(prepared.payload['victim_categories'], ['elderly', 'pets']);
    });

    test('an unknown category is rejected', () {
      expect(
        () => _service().prepare(
          _request(victimCategories: const ['elderly', 'robots']),
        ),
        throwsArgumentError,
      );
    });
  });
}
