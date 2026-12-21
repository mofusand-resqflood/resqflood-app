// RQF-428: the pledge overlap check. The overlap rule itself (same sector,
// same category, open pledges) runs in the pledge_overlap_check Edge Function
// and is tested in supabase/functions/pledge_overlap_check. These tests cover
// what the app does with the answer: the request it sends, the 3 overlapping
// pledges it shows, and that a failure never blocks the manager.
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/services/pledge_overlap_service.dart';

Map<String, dynamic> _entry(
  String id,
  String agency,
  num qty, {
  bool mine = false,
}) => {
  'id': id,
  'agency_name': agency,
  'sector': 'Shah Alam',
  'category': 'Food & Water',
  'item_name': 'Ready-to-Eat Meals',
  'quantity': qty,
  'unit': 'packs',
  'status': 'pledged',
  'mine': mine,
};

void main() {
  group('RQF-428 request sent to the overlap check', () {
    test(
      'sends sector and category, trimmed, and leaves out empty fields',
      () async {
        Map<String, dynamic>? sent;
        final service = PledgeOverlapService(
          remoteCall: (body) async {
            sent = body;
            return {'has_overlap': false, 'overlaps': [], 'recommendation': ''};
          },
        );

        await service.check(sector: '  Shah Alam  ', category: 'Food & Water');

        expect(sent, {'sector': 'Shah Alam', 'category': 'Food & Water'});
      },
    );

    test(
      'adds item, quantity and unit when the manager filled them in',
      () async {
        Map<String, dynamic>? sent;
        final service = PledgeOverlapService(
          remoteCall: (body) async {
            sent = body;
            return {'has_overlap': false};
          },
        );

        await service.check(
          sector: 'Klang',
          category: 'Medical',
          itemName: ' First Aid Kits ',
          quantity: 40,
          unit: 'boxes',
        );

        expect(sent, containsPair('item_name', 'First Aid Kits'));
        expect(sent, containsPair('quantity', 40));
        expect(sent, containsPair('unit', 'boxes'));
      },
    );
  });

  group('RQF-428 answer with 3 overlapping pledges', () {
    final answer = {
      'has_overlap': true,
      'overlaps': [
        _entry('p1', 'Red Crescent', 500),
        _entry('p2', 'Mercy Malaysia', 150),
        _entry('p3', 'Dewan MBPJ', 80, mine: true),
      ],
      'recommendation': 'Send part of this pledge to another sector.',
      'used_fallback': false,
    };

    test('reads all 3 pledges and the recommendation', () async {
      final service = PledgeOverlapService(remoteCall: (_) async => answer);
      final result = await service.check(
        sector: 'Shah Alam',
        category: 'Food & Water',
      );

      expect(result, isNotNull);
      expect(result!.hasOverlap, isTrue);
      expect(result.overlapCount, 3);
      expect(result.overlaps.map((e) => e.agencyName), [
        'Red Crescent',
        'Mercy Malaysia',
        'Dewan MBPJ',
      ]);
      expect(
        result.overlaps.map((e) => e.quantity).reduce((a, b) => a + b),
        730,
      );
      expect(result.overlaps.last.isMine, isTrue);
      expect(result.recommendation, contains('another sector'));
      expect(result.usedFallback, isFalse);
    });

    test('the rule answer (no AI) is marked as a fallback by default', () {
      final result = OverlapCheckResult.fromJson({
        'has_overlap': true,
        'overlaps': [_entry('p1', 'Red Crescent', 500)],
        'recommendation': 'Open pledges already cover this.',
      });
      expect(result.usedFallback, isTrue);
    });

    test('no overlap means an empty list and the manager can go on', () {
      final result = OverlapCheckResult.fromJson({
        'has_overlap': false,
        'overlaps': [],
        'recommendation': '',
      });
      expect(result.hasOverlap, isFalse);
      expect(result.overlapCount, 0);
    });
  });

  group('RQF-428 a failed check never blocks the pledge', () {
    test('a network error gives null, not an exception', () async {
      final service = PledgeOverlapService(
        remoteCall: (_) async => throw StateError('offline'),
      );
      expect(await service.check(sector: 'Klang', category: 'Medical'), isNull);
    });

    test('an empty or unreadable answer gives null', () async {
      expect(
        await PledgeOverlapService(remoteCall: (_) async => null)
            .check(sector: 'Klang', category: 'Medical'),
        isNull,
      );
      expect(
        await PledgeOverlapService(remoteCall: (_) async => {'oops': true})
            .check(sector: 'Klang', category: 'Medical'),
        isNull,
      );
    });
  });

  group('RQF-428 pledge entries', () {
    test('a missing agency name shows as "Another team"', () {
      final entry = OverlapPledgeEntry.fromJson({'id': 'x', 'quantity': 12});
      expect(entry.agencyName, 'Another team');
      expect(entry.quantity, 12);
    });

    test('whole quantities show without a decimal point', () {
      expect(
        OverlapPledgeEntry.fromJson({'quantity': 500}).quantityText,
        '500',
      );
      expect(
        OverlapPledgeEntry.fromJson({'quantity': 2.5}).quantityText,
        '2.5',
      );
    });
  });
}
