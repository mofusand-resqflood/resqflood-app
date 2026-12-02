import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:resqflood_app/features/resident/tracking/active_request_screen.dart';
import 'package:resqflood_app/features/resident/tracking/widgets/live_eta_map.dart';
import 'package:resqflood_app/models/live_eta.dart';
import 'package:resqflood_app/models/sos_request.dart';

void main() {
  final now = DateTime.now().toUtc();

  final request = SosRequest.fromJson({
    'id': 'case-a',
    'resident_id': 'resident-a',
    'assigned_team': 'team-a',
    'status': 'on_the_way',
    'latitude': 1.6,
    'longitude': 103.6,
    'created_at': now.toIso8601String(),
  }).withServerConfirmation(confirmedAt: now);

  final team = TeamPosition.fromJson({
    'team_id': 'team-a',
    'request_id': 'case-a',
    'responder_id': 'member-a',
    'latitude': 1.61,
    'longitude': 103.6,
    'recorded_at': now.toIso8601String(),
    'is_on_duty': true,
    'is_broadcasting': true,
    'mission_status': 'en_route',
  })!;

  final eta = EtaReading(minutes: 12, at: now);

  Future<void> pumpMap(WidgetTester tester, LiveEtaState state) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LiveEtaMap(tracking: state, showTiles: false),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();
  }

  testWidgets('draws resident/team markers with ETA and attribution', (
    tester,
  ) async {
    await pumpMap(
      tester,
      LiveEtaState(
        now: now,
        request: request,
        team: team,
        eta: eta,
        teamConnected: true,
        etaCurrent: true,
      ),
    );

    expect(find.byKey(const Key('resident_eta_marker')), findsOneWidget);
    expect(find.byKey(const Key('team_eta_marker')), findsOneWidget);
    expect(find.text('ETA: 12 min'), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('offline keeps ETA and colours last-known GPS grey', (
    tester,
  ) async {
    await pumpMap(
      tester,
      LiveEtaState(
        now: now,
        request: request.asCached(),
        team: team,
        eta: eta,
        online: false,
      ),
    );

    expect(find.text('Last-known ETA: 12 min'), findsOneWidget);
    expect(
      tester.widget<Icon>(find.byKey(const Key('team_eta_marker'))).color,
      Colors.grey,
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'cold offline cache shows ETA without inventing map coordinates',
    (tester) async {
      final cached = SosRequest.fromJson(
        request.toTrackingCache(),
        fromCache: true,
      );

      await pumpMap(
        tester,
        LiveEtaState(now: now, request: cached, eta: eta, online: false),
      );

      expect(find.text('Last-known ETA: 12 min'), findsOneWidget);
      expect(find.byKey(const Key('resident_eta_marker')), findsNothing);
      expect(find.byKey(const Key('team_eta_marker')), findsNothing);
      expect(
        find.textContaining('Map coordinates are unavailable'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('active request screen integrates the live map stream', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ActiveRequestScreen(
          showMapTiles: false,
          trackingStream: Stream.value(
            LiveEtaState(
              now: now,
              request: request,
              team: team,
              eta: eta,
              etaCurrent: true,
              teamConnected: true,
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();

    expect(find.byType(LiveEtaMap), findsOneWidget);
    expect(find.text('ETA: 12 min'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
