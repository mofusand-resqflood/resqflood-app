import 'package:resqflood_app/services/dispatch_match_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/needs/needs_screen.dart';
import 'package:resqflood_app/features/shelter/pledge/new_aid_pledge_sheet.dart';
import 'package:resqflood_app/features/shelter/shelter_shell.dart';
import 'package:resqflood_app/models/aid_pledge.dart';
import 'package:resqflood_app/services/needs_service.dart';
import 'package:resqflood_app/services/pledge_service.dart';

void main() {
  setUp(() {
    PledgeService.instance.clearLocalCache();
  });

  group('RQF-427 AidPledge model & PledgeService', () {
    test('PledgeService.create saves pledge with status Offered and validates fields', () async {
      final service = PledgeService();
      final delivery = DateTime(2026, 12, 16, 14, 30);

      final created = await service.create(
        AidPledge(
          aidType: 'Bottled Water (1.5L)',
          category: 'Food & Water',
          quantity: 250,
          unit: 'cartons',
          targetArea: 'Shah Alam, Selangor',
          destinationPps: 'SMK Shah Alam Shelter',
          deliveryTime: delivery,
          convoyRequirements: const [
            AidPledge.convoy4wdHighClearance,
            AidPledge.convoyWaterproofWrap,
          ],
          notes: 'Stage at Gate B',
          status: 'draft',
        ),
      );

      expect(created.id, isNotNull);
      expect(created.status, AidPledge.statusOffered);
      expect(created.aidType, 'Bottled Water (1.5L)');
      expect(created.category, 'Food & Water');
      expect(created.quantity, 250);
      expect(created.unit, 'cartons');
      expect(created.targetArea, 'Shah Alam, Selangor');
      expect(created.destinationPps, 'SMK Shah Alam Shelter');
      expect(created.deliveryTime, delivery);
      expect(
        created.convoyRequirements,
        containsAll([
          AidPledge.convoy4wdHighClearance,
          AidPledge.convoyWaterproofWrap,
        ]),
      );
      expect(created.notes, 'Stage at Gate B');
      expect(service.pledges.length, 1);

      expect(AidPledge.toDbStatus(AidPledge.statusOffered), 'pledged');
      expect(AidPledge.fromDbStatus('pledged'), AidPledge.statusOffered);

      await expectLater(
        () => service.create(
          AidPledge(
            aidType: '',
            category: 'Food & Water',
            quantity: 10,
            unit: 'cartons',
            targetArea: 'Shah Alam',
            destinationPps: 'SMK Shah Alam Shelter',
            deliveryTime: delivery,
          ),
        ),
        throwsArgumentError,
      );
    });
  });

  group('RQF-427 NewAidPledgeSheet fields & validation', () {
    testWidgets(
      'renders all fields, validates required inputs, and registers Offered pledge',
      (tester) async {
        AidPledge? captured;
        final service = PledgeService(
          overrideCreate: (pledge) async {
            captured = pledge;
            return pledge;
          },
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: NewAidPledgeSheet(pledgeService: service)),
          ),
        );

        // Verify all form fields exist
        expect(find.byKey(const Key('pledge_aid_type_field')), findsOneWidget);
        expect(find.byKey(const Key('pledge_category_field')), findsOneWidget);
        expect(find.byKey(const Key('pledge_quantity_field')), findsOneWidget);
        expect(find.byKey(const Key('pledge_unit_field')), findsOneWidget);
        expect(
          find.byKey(const Key('pledge_target_area_field')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('pledge_destination_pps_field')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('pledge_delivery_time_field')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('pledge_convoy_4wd_chip')), findsOneWidget);
        expect(
          find.byKey(const Key('pledge_convoy_waterproof_chip')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('pledge_notes_field')), findsOneWidget);

        // Submit empty form -> validation errors shown, service not called
        await tester.ensureVisible(
          find.byKey(const Key('pledge_submit_button')),
        );
        await tester.tap(find.byKey(const Key('pledge_submit_button')));
        await tester.pumpAndSettle();

        expect(captured, isNull);
        expect(find.text('Please enter the aid type.'), findsOneWidget);
        expect(find.text('Enter a quantity > 0.'), findsOneWidget);

        // Fill valid values & toggle both convoy requirements
        await tester.enterText(
          find.byKey(const Key('pledge_aid_type_field')),
          'Medical First-Aid Kits',
        );
        await tester.enterText(
          find.byKey(const Key('pledge_quantity_field')),
          '40',
        );
        await tester.enterText(
          find.byKey(const Key('pledge_target_area_field')),
          'Klang, Selangor',
        );
        await tester.enterText(
          find.byKey(const Key('pledge_destination_pps_field')),
          'Dewan Klang',
        );

        await tester.ensureVisible(
          find.byKey(const Key('pledge_convoy_4wd_chip')),
        );
        await tester.tap(find.byKey(const Key('pledge_convoy_4wd_chip')));
        await tester.tap(
          find.byKey(const Key('pledge_convoy_waterproof_chip')),
        );
        await tester.enterText(
          find.byKey(const Key('pledge_notes_field')),
          'Deliver before nightfall',
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('pledge_submit_button')),
        );
        await tester.tap(find.byKey(const Key('pledge_submit_button')));
        await tester.pumpAndSettle();

        expect(captured, isNotNull);
        expect(captured!.status, AidPledge.statusOffered);
        expect(captured!.aidType, 'Medical First-Aid Kits');
        expect(captured!.quantity, 40);
        expect(captured!.targetArea, 'Klang, Selangor');
        expect(captured!.destinationPps, 'Dewan Klang');
        expect(
          captured!.convoyRequirements,
          containsAll([
            AidPledge.convoy4wdHighClearance,
            AidPledge.convoyWaterproofWrap,
          ]),
        );
        expect(captured!.notes, 'Deliver before nightfall');
      },
    );
  });

  group('RQF-427 Three entry points with pre-filled values', () {
    testWidgets(
      'Entry point 1: + button opens sheet with pre-filled values and creates Offered pledge',
      (tester) async {
        await tester.pumpWidget(const MaterialApp(home: ShelterShell()));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('shelter_new_pledge_button')));
        await tester.pumpAndSettle();

        expect(find.text('Register New Aid Pledge'), findsOneWidget);
        expect(find.text('Pre-filled from Quick Pledge (+)'), findsOneWidget);
        expect(find.text('Shah Alam, Selangor'), findsOneWidget);
        expect(find.text('SMK Shah Alam Shelter'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('pledge_aid_type_field')),
          'Canned Food Boxes',
        );
        await tester.enterText(
          find.byKey(const Key('pledge_quantity_field')),
          '75',
        );

        await tester.ensureVisible(
          find.byKey(const Key('pledge_submit_button')),
        );
        await tester.tap(find.byKey(const Key('pledge_submit_button')));
        await tester.pumpAndSettle();

        expect(PledgeService.instance.pledges.length, 1);
        expect(
          PledgeService.instance.pledges.first.status,
          AidPledge.statusOffered,
        );
        expect(
          PledgeService.instance.pledges.first.aidType,
          'Canned Food Boxes',
        );
      },
    );

    testWidgets(
      'Entry point 2: Home quick action and Top Need card open pre-filled sheet',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(home: ShelterShell(topNeedSectors: kSampleSectors)),
        );
        await tester.pumpAndSettle();

        // 2a. Home Quick Action ("New Pledge")
        // RQF-410: the alert banner and metrics grid sit above it now.
        await tester.ensureVisible(
          find.byKey(const Key('home_quick_pledge_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home_quick_pledge_button')));
        await tester.pumpAndSettle();

        expect(find.text('Pre-filled from Home Quick Action'), findsOneWidget);
        expect(find.text('Ready-to-Eat Meals'), findsOneWidget);
        expect(find.text('150'), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const Key('pledge_submit_button')),
        );
        await tester.tap(find.byKey(const Key('pledge_submit_button')));
        await tester.pumpAndSettle();

        expect(PledgeService.instance.pledges.length, 1);
        expect(
          PledgeService.instance.pledges.first.status,
          AidPledge.statusOffered,
        );

        // 2b. Home Top Priority Need ("Pledge Now")
        // Let the "Aid pledge registered" snack bar go so it cannot cover the card.
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();

        // RQF-411: the card now ranks the sample sectors; with no database the
        // rule-based fallback picks Sector 4 (largest unmet need).
        await tester.ensureVisible(
          find.byKey(const Key('home_top_need_pledge_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home_top_need_pledge_button')));
        await tester.pumpAndSettle();

        expect(find.text('Pre-filled from Home Top Need'), findsOneWidget);
        expect(find.text('Drinking Water'), findsOneWidget);
        expect(find.text('120'), findsOneWidget);

        // The destination PPS is not part of a sector need, so the manager picks it.
        await tester.ensureVisible(
          find.byKey(const Key('pledge_destination_pps_field')),
        );
        await tester.enterText(
          find.byKey(const Key('pledge_destination_pps_field')),
          'SMK Shah Alam Shelter',
        );

        await tester.ensureVisible(
          find.byKey(const Key('pledge_submit_button')),
        );
        await tester.tap(find.byKey(const Key('pledge_submit_button')));
        await tester.pumpAndSettle();

        expect(PledgeService.instance.pledges.length, 2);
        expect(
          PledgeService.instance.pledges.first.status,
          AidPledge.statusOffered,
        );
      },
    );

    testWidgets(
      'Entry point 3: Needs tab Offer Help opens sheet with the area selected',
      (tester) async {
        // RQF-414: the Needs tab reads the privacy view, so the test uses a fake.
        final needs = NeedsService(
          rowLoader: (_) async => [
            {
              'shelter_id': 'shelter-klang',
              'destination_pps': 'Dewan Klang',
              'target_area': 'Klang, Selangor',
              'zone': null,
              'severity': 'critical',
              'evacuee_count': 200,
              'household_count': 0,
              'water_level_m': null,
              'road_access': 'limited',
              'blocked_road_count': 2,
              'need_food_water': 0,
              'supplied_food_water': 0,
              'need_medical': 0,
              'supplied_medical': 0,
              'need_bedding': 200,
              'supplied_bedding': 0,
              'stock_match_pct': 0,
            },
          ],
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: NeedsScreen(needsService: needs)),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('needs_pledge_button_shelter-klang')),
        );
        await tester.tap(
          find.byKey(const Key('needs_pledge_button_shelter-klang')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Pre-filled from Area Needs'), findsOneWidget);
        expect(
          find.widgetWithText(TextFormField, 'Klang, Selangor'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(TextFormField, 'Dewan Klang'),
          findsOneWidget,
        );

        // The area is selected. The manager types what they will send.
        await tester.enterText(
          find.byKey(const Key('pledge_aid_type_field')),
          'Blankets',
        );
        await tester.enterText(
          find.byKey(const Key('pledge_quantity_field')),
          '200',
        );

        await tester.ensureVisible(
          find.byKey(const Key('pledge_submit_button')),
        );
        await tester.tap(find.byKey(const Key('pledge_submit_button')));
        await tester.pumpAndSettle();

        expect(PledgeService.instance.pledges.length, 1);
        final saved = PledgeService.instance.pledges.first;
        expect(saved.status, AidPledge.statusOffered);
        expect(saved.aidType, 'Blankets');
        expect(saved.targetArea, 'Klang, Selangor');
        expect(saved.destinationPps, 'Dewan Klang');
      },
    );
  });
}
