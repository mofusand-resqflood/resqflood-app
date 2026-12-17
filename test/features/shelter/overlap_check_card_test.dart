import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/pledge/widgets/overlap_check_card.dart';

void main() {
  group('OverlapCheckCard (RQF-428)', () {
    testWidgets('detects 3 overlapping open pledges in same sector and category',
            (tester) async {
          final existingPledges = [
            const OverlapPledgeEntry(
              id: 'p1',
              agencyName: 'Red Crescent',
              sector: 'Sector 4',
              category: 'Drinking Water',
              quantity: 100,
              unit: 'bottles',
              status: 'open',
            ),
            const OverlapPledgeEntry(
              id: 'p2',
              agencyName: 'Mercy Malaysia',
              sector: 'Sector 4',
              category: 'Drinking Water',
              quantity: 80,
              unit: 'bottles',
              status: 'pledged',
            ),
            const OverlapPledgeEntry(
              id: 'p3',
              agencyName: 'Local NGO',
              sector: 'Sector 4',
              category: 'Drinking Water',
              quantity: 60,
              unit: 'bottles',
              status: 'en_route',
            ),
            // Should NOT match (different sector)
            const OverlapPledgeEntry(
              id: 'p4',
              agencyName: 'Other Agency',
              sector: 'Sector 2',
              category: 'Drinking Water',
              quantity: 50,
              unit: 'bottles',
              status: 'open',
            ),
            // Should NOT match (closed status)
            const OverlapPledgeEntry(
              id: 'p5',
              agencyName: 'Completed Team',
              sector: 'Sector 4',
              category: 'Drinking Water',
              quantity: 40,
              unit: 'bottles',
              status: 'delivered',
            ),
          ];

          final result = OverlapCheckResult.evaluateRule(
            sector: 'Sector 4',
            category: 'Drinking Water',
            existingPledges: existingPledges,
            unit: 'bottles',
          );

          expect(result.hasOverlap, isTrue);
          expect(result.overlapCount, 3);
          expect(result.usedFallback, isTrue);

          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: OverlapCheckCard(result: result),
              ),
            ),
          );

          expect(find.text('Potential Overlap (3)'), findsOneWidget);
          expect(find.byKey(const Key('overlap_item_p1')), findsOneWidget);
          expect(find.byKey(const Key('overlap_item_p2')), findsOneWidget);
          expect(find.byKey(const Key('overlap_item_p3')), findsOneWidget);
          expect(find.byKey(const Key('overlap_item_p4')), findsNothing);
          expect(find.byKey(const Key('overlap_item_p5')), findsNothing);
          expect(find.textContaining('240 bottles'), findsOneWidget);
          expect(find.text('Fallback Rule'), findsOneWidget);
        });
  });
}