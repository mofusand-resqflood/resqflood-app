import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/tracking/widgets/safety_guidance_card.dart';
import 'package:resqflood_app/models/sos_request.dart';
import 'package:resqflood_app/services/safety_guidance_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'detects elderly, child, and pet victim cases from SOS request',
    () async {
      final request = SosRequest(
        id: 'sos-test-1',
        emergencyType: 'Flood Rescue',
        description: 'Trapped at home with my elderly grandmother, a 4 year old child, and our pet cat. Water is waist deep.',
        location: 'Taman Sri Muda',
        peopleAffected: 3,
        medicalEmergency: false,
        createdAt: DateTime(2026, 12, 10),
      );

      final plan = await SafetyGuidanceService.instance.loadOrCreatePlan(
        request: request,
      );

      expect(
        plan.victimTypes,
        containsAll([VictimType.elderly, VictimType.child, VictimType.pet]),
      );
      expect(plan.waterDepth, GuidanceWaterDepth.waist);
      expect(plan.items.any((i) => i.category == 'elderly'), isTrue);
      expect(plan.items.any((i) => i.category == 'child'), isTrue);
      expect(plan.items.any((i) => i.category == 'pet'), isTrue);
      expect(plan.items.any((i) => i.category == 'depth'), isTrue);
    },
  );

  test(
    'persists ticked checklist items offline in SharedPreferences',
    () async {
      final request = SosRequest(
        id: 'sos-offline-1',
        emergencyType: 'Flood',
        description: 'Elderly parent needs help',
        location: 'Shah Alam',
        peopleAffected: 2,
        medicalEmergency: true,
        createdAt: DateTime(2026, 12, 10),
      );

      final service = SafetyGuidanceService.instance;
      final initialPlan = await service.loadOrCreatePlan(request: request);
      final firstItemId = initialPlan.items.first.id;

      await service.toggleItem(initialPlan, firstItemId);

      // Reload from offline storage
      final reloadedPlan = await service.loadOrCreatePlan(request: request);
      expect(reloadedPlan.checkedIds, contains(firstItemId));
    },
  );

  test(
    'uses victim categories and water depth chosen in the SOS form',
    () async {
      final request = SosRequest(
        id: 'sos-form-1',
        emergencyType: 'Flood',
        description: 'Please help',
        location: 'Klang',
        peopleAffected: 3,
        medicalEmergency: false,
        createdAt: DateTime(2026, 12, 10),
        victimCategories: const ['elderly', 'pets'],
        waterDepth: 'chest',
      );

      final plan = await SafetyGuidanceService.instance.loadOrCreatePlan(
        request: request,
      );

      expect(plan.victimTypes, {VictimType.elderly, VictimType.pet});
      expect(plan.waterDepth, GuidanceWaterDepth.chest);
      expect(plan.items.any((i) => i.category == 'child'), isFalse);
    },
  );

  test('does not match keywords inside other words', () async {
    final request = SosRequest(
      id: 'sos-words-1',
      emergencyType: 'Flood',
      description:
          'A 4 year old boy at the school location, I was told to wait',
      location: 'Shah Alam',
      peopleAffected: 1,
      medicalEmergency: false,
      createdAt: DateTime(2026, 12, 10),
    );

    final plan = await SafetyGuidanceService.instance.loadOrCreatePlan(
      request: request,
    );

    expect(plan.victimTypes.contains(VictimType.elderly), isFalse);
    expect(plan.victimTypes.contains(VictimType.pet), isFalse);
  });

  testWidgets('SafetyGuidanceCard renders bilingual BM/EN and ticks items', (
    tester,
  ) async {
    final request = SosRequest(
      id: 'sos-widget-1',
      emergencyType: 'Flood',
      description: 'With child and pet dog',
      location: 'Klang',
      peopleAffected: 2,
      medicalEmergency: false,
      createdAt: DateTime(2026, 12, 10),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SafetyGuidanceCard(request: request),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AI SAFETY GUIDANCE'), findsOneWidget);
    expect(find.byType(Checkbox), findsWidgets);

    // Switch to Bahasa Melayu (BM)
    await tester.tap(find.text('BM'));
    await tester.pumpAndSettle();
    expect(find.text('PANDUAN KESELAMATAN AI'), findsOneWidget);

    // Tick first checkbox
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('1/'), findsOneWidget);
  });
}
