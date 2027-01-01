import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/home/widgets/top_need_card.dart';
import 'package:resqflood_app/features/shelter/pledge/new_aid_pledge_sheet.dart';
import 'package:resqflood_app/services/dispatch_match_service.dart';

void main() {
  group('RQF-411 DispatchMatchService & TopNeedCard', () {
    test('5 sample sectors score Sector 4 as top critical need', () {
      expect(kSampleSectors.length, 5);
      final top = DispatchMatchService.computeScoredTopNeed(kSampleSectors);
      expect(top.area, 'Sector 4');
      expect(top.severity, 5);
      expect(top.stockMatchPercent, greaterThan(0));
      expect(top.usedFallback, isFalse);
    });

    test(
      'Falls back to rule-based largest unmet need when AI call fails',
      () async {
        final service = DispatchMatchService(
          invoker: (_) async => throw Exception('Edge function unavailable'),
        );

        final result = await service.getTopNeed(sectors: kSampleSectors);
        expect(result.usedFallback, isTrue);
        expect(result.area, 'Sector 4');
        expect(result.unmetTotal, 165);
      },
    );

    testWidgets(
      'TopNeedCard shows critical items, stock match %, and pre-fills pledge callback',
      (tester) async {
        TopNeedRecommendation? pledged;
        final rec = DispatchMatchService.computeScoredTopNeed(kSampleSectors);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: TopNeedCard(
                  recommendation: rec,
                  onPledge: (value) => pledged = value,
                ),
              ),
            ),
          ),
        );

        expect(find.byKey(const Key('top_need_card')), findsOneWidget);
        expect(find.text('Sector 4'), findsOneWidget);
        expect(find.text('Drinking Water · 120 bottles'), findsOneWidget);
        expect(find.text('Infant Nutrition · 45 packs'), findsOneWidget);
        expect(find.byKey(const Key('top_need_stock_match')), findsOneWidget);
        expect(find.text('${rec.stockMatchPercent}%'), findsOneWidget);

        await tester.tap(find.byKey(const Key('home_top_need_pledge_button')));
        await tester.pump();

        expect(pledged, isNotNull);
        expect(pledged!.area, 'Sector 4');
        expect(pledged!.pledgeItemsSummary, contains('Drinking Water'));
      },
    );

    test(
      'Pledge prefill carries the area, first item, quantity and all items',
      () {
        final prefill = DispatchMatchService.computeScoredTopNeed(
          kSampleSectors,
        ).toPledgePrefill();

        expect(prefill.targetArea, 'Sector 4');
        expect(prefill.aidType, 'Drinking Water');
        expect(prefill.quantity, 120);
        expect(prefill.unit, 'bottles');
        expect(prefill.category, 'Food & Water');
        expect(prefill.notes, contains('Infant Nutrition (45 packs)'));
      },
    );

    testWidgets('with no reported needs it does not invent one', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: TopNeedCard(sectors: [])),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('top_need_card_empty')), findsOneWidget);
      expect(find.text('Sector 4'), findsNothing);
    });

    testWidgets(
      'Pledge This Aid Now opens the pledge form with area and items pre-filled',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: TopNeedCard(
                  sectors: kSampleSectors,
                  service: DispatchMatchService(
                    invoker: (_) async => throw Exception('offline'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Rule-based'), findsOneWidget);

        await tester.tap(find.byKey(const Key('home_top_need_pledge_button')));
        await tester.pumpAndSettle();

        expect(find.byType(NewAidPledgeSheet), findsOneWidget);
        expect(find.text('Pre-filled from Home Top Need'), findsOneWidget);
        expect(find.text('Drinking Water'), findsOneWidget);
        expect(find.text('120'), findsOneWidget);
        // Once on the card and once in the pre-filled target area field.
        expect(find.text('Sector 4'), findsNWidgets(2));
      },
    );
  });
}
