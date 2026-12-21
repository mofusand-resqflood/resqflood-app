// RQF-364: duplicate clustering. Reports from the same area (within 75 m) and
// within 3 hours of each other are linked, so one rescue covers them.
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/services/dispatch_service.dart';

const _lat = 1.5000;
const _lon = 103.7000;
final _t0 = DateTime.utc(2026, 12, 21, 8);

/// A point [metres] metres north of the base point.
double _north(double metres) => _lat + metres / 111195;

DispatchCandidateCase _case(
  String id, {
  double metresNorth = 0,
  Duration after = Duration.zero,
  bool gps = true,
}) => DispatchCandidateCase(
  id: id,
  caseRef: 'RQ-$id',
  title: 'Case $id',
  priority: 'P2',
  createdAt: _t0.add(after),
  latitude: gps ? _north(metresNorth) : null,
  longitude: gps ? _lon : null,
);

void main() {
  group('RQF-364 duplicate cluster (75 m, 3 hours)', () {
    test('the rule is 75 metres and 3 hours', () {
      expect(DispatchService.duplicateRadiusMeters, 75);
      expect(DispatchService.duplicateTimeWindow, const Duration(hours: 3));
    });

    test('haversine: 0.001 degrees of latitude is about 111 m', () {
      final d = DispatchService.haversineMeters(_lat, _lon, _lat + 0.001, _lon);
      expect(d, closeTo(111.2, 0.5));
    });

    test('a report 50 m away, 1 hour later, is a duplicate', () {
      final target = _case('a');
      final other = _case(
        'b',
        metresNorth: 50,
        after: const Duration(hours: 1),
      );
      expect(DispatchService.findDuplicateCluster(target, [target, other]), [
        'b',
      ]);
    });

    test('a report 100 m away is not a duplicate', () {
      final target = _case('a');
      final far = _case('b', metresNorth: 100);
      expect(
        DispatchService.findDuplicateCluster(target, [target, far]),
        isEmpty,
      );
    });

    test('a report 4 hours earlier or later is not a duplicate', () {
      final target = _case('a');
      final later = _case(
        'b',
        metresNorth: 10,
        after: const Duration(hours: 4),
      );
      final earlier = _case(
        'c',
        metresNorth: 10,
        after: const Duration(hours: -4),
      );
      expect(
        DispatchService.findDuplicateCluster(target, [target, later, earlier]),
        isEmpty,
      );
    });

    test('exactly 3 hours apart still counts', () {
      final target = _case('a');
      final edge = _case('b', metresNorth: 10, after: const Duration(hours: 3));
      expect(DispatchService.findDuplicateCluster(target, [target, edge]), [
        'b',
      ]);
    });

    test('the case is never a duplicate of itself', () {
      final target = _case('a');
      expect(DispatchService.findDuplicateCluster(target, [target]), isEmpty);
    });

    test(
      'a case without GPS finds no duplicates, and is skipped by others',
      () {
        final noGps = _case('a', gps: false);
        final placed = _case('b');
        expect(
          DispatchService.findDuplicateCluster(noGps, [noGps, placed]),
          isEmpty,
        );
        expect(
          DispatchService.findDuplicateCluster(placed, [placed, noGps]),
          isEmpty,
        );
      },
    );

    test('three nearby reports form one cluster of 3', () {
      final target = _case('a');
      final all = [
        target,
        _case('b', metresNorth: 20),
        _case('c', metresNorth: 40, after: const Duration(minutes: 30)),
        _case('d', metresNorth: 60, after: const Duration(hours: 2)),
        _case('far', metresNorth: 500),
      ];
      expect(DispatchService.findDuplicateCluster(target, all), [
        'b',
        'c',
        'd',
      ]);
    });
  });
}
