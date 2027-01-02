import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/pledge/new_aid_pledge_sheet.dart';
import 'package:resqflood_app/features/shelter/pledge/widgets/overlap_check_card.dart';
import 'package:resqflood_app/models/aid_pledge.dart';
import 'package:resqflood_app/services/pledge_overlap_service.dart';
import 'package:resqflood_app/services/pledge_service.dart';

Map<String, dynamic> _pledge(
  String id,
  String agency,
  num quantity, {
  String unit = 'packs',
  bool mine = false,
}) => {
  'id': id,
  'agency_name': agency,
  'sector': 'Shah Alam, Selangor',
  'category': 'Food & Water',
  'item_name': 'Ready-to-Eat Meals',
  'quantity': quantity,
  'unit': unit,
  'status': 'pledged',
  'mine': mine,
};

Map<String, dynamic> _threeOverlaps({bool fallback = false}) => {
  'has_overlap': true,
  'overlap_count': 3,
  'overlaps': [
    _pledge('p1', 'Red Crescent', 500),
    _pledge('p2', 'Mercy Malaysia', 150),
    _pledge('p3', 'Dewan MBPJ', 80, mine: true),
  ],
  'recommendation': fallback
      ? '3 open pledge(s) already cover Food & Water in Shah Alam, Selangor '
            '(730 packs from Red Crescent, Mercy Malaysia, Dewan MBPJ). '
            'Consider sending part of this pledge to another sector that '
            'still needs it.'
      : 'Supply overlaps here. Send part of it to Sector 4 instead.',
  'used_fallback': fallback,
};

const _noOverlap = {
  'has_overlap': false,
  'overlap_count': 0,
  'overlaps': [],
  'recommendation':
      'No other open pledges cover Food & Water in Klang. You can submit '
      'this pledge.',
  'used_fallback': true,
};

Future<void> _pumpCard(
  WidgetTester tester, {
  required PledgeOverlapService service,
  String sector = 'Shah Alam, Selangor',
}) async {
  tester.view.physicalSize = const Size(800, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: OverlapCheckCard(
            sector: sector,
            category: 'Food & Water',
            itemName: 'Ready-to-Eat Meals',
            quantity: 100,
            unit: 'packs',
            service: service,
            debounce: Duration.zero,
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('RQF-428 OverlapCheckCard', () {
    testWidgets('3 overlapping pledges are listed with the AI recommendation', (
      tester,
    ) async {
      Map<String, dynamic>? sent;
      final service = PledgeOverlapService(
        remoteCall: (body) async {
          sent = body;
          return _threeOverlaps();
        },
      );

      await _pumpCard(tester, service: service);
      await tester.pumpAndSettle();

      expect(find.text('Potential Overlap (3)'), findsOneWidget);
      expect(find.byKey(const Key('overlap_item_p1')), findsOneWidget);
      expect(find.byKey(const Key('overlap_item_p2')), findsOneWidget);
      expect(find.byKey(const Key('overlap_item_p3')), findsOneWidget);
      expect(find.text('Red Crescent · 500 packs'), findsOneWidget);
      expect(find.text('Your shelter · 80 packs'), findsOneWidget);
      expect(
        find.text('Supply overlaps here. Send part of it to Sector 4 instead.'),
        findsOneWidget,
      );
      expect(find.text('AI Check'), findsOneWidget);
      expect(find.textContaining('You can still submit'), findsOneWidget);

      // The server gets the sector and category the manager typed.
      expect(sent?['sector'], 'Shah Alam, Selangor');
      expect(sent?['category'], 'Food & Water');
      expect(sent?['quantity'], 100);
      expect(sent?['unit'], 'packs');
    });

    testWidgets('when the AI failed, the rule sentence and Rule Check show', (
      tester,
    ) async {
      final service = PledgeOverlapService(
        remoteCall: (_) async => _threeOverlaps(fallback: true),
      );

      await _pumpCard(tester, service: service);
      await tester.pumpAndSettle();

      expect(find.text('Potential Overlap (3)'), findsOneWidget);
      expect(find.text('Rule Check'), findsOneWidget);
      expect(find.textContaining('730 packs'), findsOneWidget);
    });

    testWidgets('no overlap says so', (tester) async {
      final service = PledgeOverlapService(remoteCall: (_) async => _noOverlap);

      await _pumpCard(tester, service: service, sector: 'Klang');
      await tester.pumpAndSettle();

      expect(find.text('No Pledge Overlap Detected'), findsOneWidget);
      expect(find.textContaining('No other open pledges'), findsOneWidget);
      expect(find.byKey(const Key('overlap_source_badge')), findsNothing);
    });

    testWidgets('nothing is checked until a target area is entered', (
      tester,
    ) async {
      var calls = 0;
      final service = PledgeOverlapService(
        remoteCall: (_) async {
          calls++;
          return _noOverlap;
        },
      );

      await _pumpCard(tester, service: service, sector: '  ');
      await tester.pumpAndSettle();

      expect(calls, 0);
      expect(find.textContaining('Enter the target area'), findsOneWidget);
    });

    testWidgets('a failed check says it is unavailable and allows submit', (
      tester,
    ) async {
      for (final remote in <OverlapRemoteCall>[
        (_) async => null,
        (_) async => throw StateError('offline'),
      ]) {
        await _pumpCard(
          tester,
          service: PledgeOverlapService(remoteCall: remote),
        );
        await tester.pumpAndSettle();

        expect(find.text('Overlap check unavailable'), findsOneWidget);
        expect(find.textContaining('You can still submit'), findsOneWidget);
      }
    });

    testWidgets('without a database connection the check is skipped', (
      tester,
    ) async {
      await _pumpCard(tester, service: PledgeOverlapService());
      await tester.pumpAndSettle();

      expect(find.text('Overlap check unavailable'), findsOneWidget);
    });

    testWidgets('an older, slower answer does not replace the newest one', (
      tester,
    ) async {
      final slow = Completer<Map<String, dynamic>?>();
      var call = 0;
      final service = PledgeOverlapService(
        remoteCall: (body) {
          call++;
          return call == 1 ? slow.future : Future.value(_noOverlap);
        },
      );

      Widget build(String sector) => MaterialApp(
        home: Scaffold(
          body: OverlapCheckCard(
            sector: sector,
            category: 'Food & Water',
            service: service,
            debounce: Duration.zero,
          ),
        ),
      );

      await tester.pumpWidget(build('Shah Alam'));
      // Let the first check start. Its answer is slow.
      await tester.pump(const Duration(milliseconds: 10));
      expect(call, 1);
      await tester.pumpWidget(build('Klang'));
      await tester.pumpAndSettle();
      expect(find.text('No Pledge Overlap Detected'), findsOneWidget);

      slow.complete(_threeOverlaps());
      await tester.pumpAndSettle();
      expect(find.text('No Pledge Overlap Detected'), findsOneWidget);
      expect(find.text('Potential Overlap (3)'), findsNothing);
    });
  });

  group('RQF-428 pledge form', () {
    testWidgets('overlap shows on the form and the manager can still submit', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      AidPledge? captured;
      final pledgeService = PledgeService(
        overrideCreate: (pledge) async {
          captured = pledge;
          return pledge;
        },
      );
      final overlapService = PledgeOverlapService(
        remoteCall: (_) async => _threeOverlaps(),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NewAidPledgeSheet(
              pledgeService: pledgeService,
              overlapService: overlapService,
            ),
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('pledge_aid_type_field')),
        'Ready-to-Eat Meals',
      );
      await tester.enterText(
        find.byKey(const Key('pledge_quantity_field')),
        '100',
      );
      await tester.enterText(
        find.byKey(const Key('pledge_target_area_field')),
        'Shah Alam, Selangor',
      );
      await tester.enterText(
        find.byKey(const Key('pledge_destination_pps_field')),
        'SMK Shah Alam Shelter',
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.text('Potential Overlap (3)'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('pledge_submit_button')));
      await tester.tap(find.byKey(const Key('pledge_submit_button')));
      await tester.pumpAndSettle();

      expect(captured, isNotNull);
      expect(captured?.aidType, 'Ready-to-Eat Meals');
      expect(captured?.status, AidPledge.statusOffered);
    });
  });
}
 