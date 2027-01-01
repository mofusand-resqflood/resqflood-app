import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/home/home_screen.dart';
import 'package:resqflood_app/features/shelter/home/widgets/alert_banner.dart';
import 'package:resqflood_app/features/shelter/home/widgets/summary_metrics_grid.dart';
import 'package:resqflood_app/services/dashboard_metrics_service.dart';

const _mine = 'shelter-1';
const _other = 'shelter-2';

List<Map<String, dynamic>> get _pledges => [
  {'shelter_id': _mine, 'status': 'pledged'},
  {'shelter_id': _mine, 'status': 'pledged'},
  {'shelter_id': _mine, 'status': 'in_transit'},
  {'shelter_id': _mine, 'status': 'delivered'},
  {'shelter_id': _mine, 'status': 'cancelled'},
  {'shelter_id': _other, 'status': 'pledged'},
];

List<Map<String, dynamic>> get _households => [
  for (var i = 0; i < 10; i++) {'shelter_id': _mine},
  for (var i = 0; i < 4; i++) {'shelter_id': _other},
];

List<Map<String, dynamic>> get _shelters => [
  {'id': _mine, 'capacity': 300, 'current_occupancy': 120},
  {'id': _other, 'capacity': 100, 'current_occupancy': 100},
];

List<Map<String, dynamic>> get _stock => [
  {'shelter_id': _mine, 'quantity': 5, 'low_threshold': 20},
  {'shelter_id': _mine, 'quantity': 50, 'low_threshold': 20},
  {'shelter_id': _mine, 'quantity': 10, 'low_threshold': 10},
  {'shelter_id': _mine, 'quantity': 2, 'minimum_threshold': 5},
  {'shelter_id': _mine, 'quantity': 1, 'low_threshold': 4},
  {'shelter_id': _other, 'quantity': 0, 'low_threshold': 9},
];

DashboardMetrics _compute(String? shelterId) => DashboardMetrics.fromRows(
  shelterId: shelterId,
  pledges: _pledges,
  households: _households,
  shelters: _shelters,
  stockItems: _stock,
);

Future<void> _pumpGrid(
  WidgetTester tester,
  Stream<DashboardMetrics> stream, {
  void Function(ShelterMetricType)? onTap,
  Size size = const Size(800, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SummaryMetricsGrid(
            service: _FakeMetricsService(stream),
            onMetricTap: onTap,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

class _FakeMetricsService extends DashboardMetricsService {
  _FakeMetricsService(this._stream);
  final Stream<DashboardMetrics> _stream;

  @override
  Stream<DashboardMetrics> watchMetrics({String? shelterId}) => _stream;
}

Future<void> _pumpBanner(
  WidgetTester tester,
  List<Map<String, dynamic>> rows, {
  Size size = const Size(800, 600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: AlertBanner(
          alertStream: Stream.value(rows),
          clock: () => DateTime.utc(2026, 12, 17, 6),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('RQF-410 DashboardMetrics (sample data)', () {
    test('counts only the manager\'s shelter', () {
      final m = _compute(_mine);

      expect(m.activePledges, 3); // 2 pledged + 1 in transit
      expect(m.familiesAided, 10);
      expect(m.shelterCapacity, 300);
      expect(m.shelterOccupancy, 120);
      expect(m.bedsLeft, 180);
      expect(m.spacePercentage, 60);
      expect(m.isLowSpace, isFalse);
    });

    test('low stock uses the same rule as the Stock tab', () {
      // 5<20, 2<5 (older column) and 1<4 are low. 50>=20 and 10==10 are not.
      expect(_compute(_mine).lowStockItems, 3);
    });

    test('a full shelter is low on space', () {
      final m = _compute(_other);

      expect(m.bedsLeft, 0);
      expect(m.spacePercentage, 0);
      expect(m.isLowSpace, isTrue);
      expect(m.activePledges, 1);
      expect(m.familiesAided, 4);
      expect(m.lowStockItems, 1);
    });

    test('over-capacity never shows negative beds', () {
      const m = DashboardMetrics(shelterCapacity: 50, shelterOccupancy: 60);

      expect(m.bedsLeft, 0);
      expect(m.spacePercentage, 0);
    });

    test('no shelter means all zeros, not other shelters\' numbers', () {
      final m = _compute(null);

      expect(m.activePledges, 0);
      expect(m.familiesAided, 0);
      expect(m.shelterCapacity, 0);
      expect(m.lowStockItems, 0);
    });
  });

  group('RQF-410 watchMetrics (real time)', () {
    test('emits numbers, then new numbers when a table changes', () async {
      final pledgeSource = StreamController<List<Map<String, dynamic>>>();
      addTearDown(pledgeSource.close);

      final service = DashboardMetricsService(
        shelterResolver: () async => _mine,
        tableStream: (table) {
          switch (table) {
            case 'aid_pledges':
              return pledgeSource.stream;
            case 'households':
              return Stream.value(_households);
            case 'shelters':
              return Stream.value(_shelters);
            default:
              return Stream.value(_stock);
          }
        },
      );

      final results = <DashboardMetrics>[];
      final subscription = service.watchMetrics().listen(results.add);
      addTearDown(subscription.cancel);

      pledgeSource.add(_pledges);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(results.last.activePledges, 3);
      expect(results.last.familiesAided, 10);
      expect(results.last.lowStockItems, 3);

      // A manager registers one more pledge: the number goes up by itself.
      pledgeSource.add([
        ..._pledges,
        {'shelter_id': _mine, 'status': 'pledged'},
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(results.last.activePledges, 4);
    });
  });

  group('RQF-410 SummaryMetricsGrid', () {
    testWidgets('shows the four metrics', (tester) async {
      await _pumpGrid(tester, Stream.value(_compute(_mine)));

      expect(find.text('Active Pledges'), findsOneWidget);
      expect(find.text('3'), findsNWidgets(2)); // pledges and low stock
      expect(find.text('Families Aided'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);
      expect(find.text('Shelter Space'), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);
      expect(find.text('180 beds left'), findsOneWidget);
      expect(find.text('Low Stock Items'), findsOneWidget);
      expect(find.text('Needs restock'), findsOneWidget);
    });

    testWidgets('numbers update when the stream emits again', (tester) async {
      final source = StreamController<DashboardMetrics>();
      addTearDown(source.close);
      await _pumpGrid(tester, source.stream);

      source.add(const DashboardMetrics(activePledges: 2, familiesAided: 5));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);

      source.add(const DashboardMetrics(activePledges: 7, familiesAided: 9));
      await tester.pumpAndSettle();
      expect(find.text('7'), findsOneWidget);
      expect(find.text('9'), findsOneWidget);
      expect(find.text('2'), findsNothing);
    });

    testWidgets('each metric reports its own tap', (tester) async {
      final taps = <ShelterMetricType>[];
      await _pumpGrid(tester, Stream.value(_compute(_mine)), onTap: taps.add);

      await tester.tap(find.byKey(const Key('metric_active_pledges')));
      await tester.tap(find.byKey(const Key('metric_families_aided')));
      await tester.tap(find.byKey(const Key('metric_shelter_space')));
      await tester.tap(find.byKey(const Key('metric_low_stock')));

      expect(taps, [
        ShelterMetricType.pledges,
        ShelterMetricType.families,
        ShelterMetricType.space,
        ShelterMetricType.lowStock,
      ]);
    });

    testWidgets('fits a small phone screen', (tester) async {
      await _pumpGrid(
        tester,
        Stream.value(_compute(_mine)),
        size: const Size(320, 640),
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('RQF-410 AlertBanner', () {
    final now = DateTime.utc(2026, 12, 17, 6);

    Map<String, dynamic> alert(
      String title, {
      DateTime? publishedAt,
      DateTime? expiresAt,
      bool published = true,
    }) => {
      'title': title,
      'body': 'Details for $title',
      'is_published': published,
      'published_at': (publishedAt ?? now.subtract(const Duration(hours: 1)))
          .toIso8601String(),
      'expires_at': expiresAt?.toIso8601String(),
    };

    testWidgets('shows the newest valid alert', (tester) async {
      await _pumpBanner(tester, [
        alert(
          'Water levels rising',
          publishedAt: now.subtract(const Duration(hours: 5)),
        ),
        alert(
          'Flash Surge Alert, Sector 4',
          publishedAt: now.subtract(const Duration(minutes: 10)),
        ),
      ]);

      expect(find.text('LATEST COMMAND ALERT'), findsOneWidget);
      expect(find.text('Flash Surge Alert, Sector 4'), findsOneWidget);
      expect(find.text('Water levels rising'), findsNothing);
    });

    testWidgets('ignores unpublished, expired and future alerts', (
      tester,
    ) async {
      await _pumpBanner(tester, [
        alert('Draft alert', published: false),
        alert('Old alert', expiresAt: now.subtract(const Duration(hours: 1))),
        alert('Later alert', publishedAt: now.add(const Duration(hours: 2))),
        alert(
          'Valid alert',
          publishedAt: now.subtract(const Duration(hours: 3)),
        ),
      ]);

      expect(find.text('Valid alert'), findsOneWidget);
      expect(find.text('Draft alert'), findsNothing);
      expect(find.text('Old alert'), findsNothing);
      expect(find.text('Later alert'), findsNothing);
    });

    testWidgets('shows nothing when there is no valid alert', (tester) async {
      await _pumpBanner(tester, [alert('Draft alert', published: false)]);

      expect(find.text('LATEST COMMAND ALERT'), findsNothing);
    });

    testWidgets('a long alert does not overflow on a small screen', (
      tester,
    ) async {
      await _pumpBanner(tester, [
        alert('Flash Surge Alert, Sector 4 ' * 6),
      ], size: const Size(320, 640));

      expect(tester.takeException(), isNull);
    });
  });

  group('RQF-410 Home screen taps open the matching screen', () {
    testWidgets('each metric calls its own callback', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final opened = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeScreen(
              dashboardMetricsService: _FakeMetricsService(
                Stream.value(_compute(_mine)),
              ),
              onOpenPledges: () => opened.add('pledges'),
              onOpenNeedsTab: () => opened.add('needs'),
              onOpenStockTab: () => opened.add('stock'),
              onOpenHouseholds: () => opened.add('checkin-households'),
              onOpenOccupancy: () => opened.add('checkin-space'),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('metric_active_pledges')));
      await tester.tap(find.byKey(const Key('metric_families_aided')));
      await tester.tap(find.byKey(const Key('metric_shelter_space')));
      await tester.tap(find.byKey(const Key('metric_low_stock')));

      expect(opened, [
        'pledges',
        'checkin-households',
        'checkin-space',
        'stock',
      ]);
    });
  });
}
