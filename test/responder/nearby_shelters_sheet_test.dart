// ResQFlood | First Responder | Testing
//
// RQF-377: nearby shelters with remaining capacity. Full shelters are marked
// and need a warning, and the chosen PPS is used for "Transporting to PPS".
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:resqflood_app/features/responder/home/widgets/mission_status_buttons.dart';
import 'package:resqflood_app/features/responder/maps/widgets/nearby_shelters_sheet.dart';
import 'package:resqflood_app/models/shelter.dart';
import 'package:resqflood_app/services/location_broadcast_service.dart';
import 'package:resqflood_app/services/mission_service.dart';

import 'mission_status_order_test.dart' show FakeMissionBackend;

Shelter _shelter(
  String name, {
  int capacity = 100,
  int occupied = 75,
  String status = 'open',
  double distance = 1200,
}) => Shelter(
  id: name,
  name: name,
  address: '$name address',
  latitude: 3.07,
  longitude: 101.5,
  capacity: capacity,
  currentOccupancy: occupied,
  status: status,
  distance: distance,
);

final _open = _shelter('Dewan Seri Muda', occupied: 75, distance: 800);
final _nearlyFull = _shelter(
  'SK Bukit Jelutong',
  occupied: 97,
  status: 'nearly_full',
  distance: 1500,
);
final _full = _shelter(
  'Masjid Al-Hidayah',
  occupied: 100,
  status: 'full',
  distance: 2300,
);
final _closed = _shelter(
  'Dewan Sementara',
  occupied: 10,
  status: 'closed',
  distance: 3100,
);

/// Opens the sheet over a home page and records what it returns.
Future<List<Shelter?>> _openSheet(
  WidgetTester tester,
  List<Shelter> shelters,
) async {
  final results = <Shelter?>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                final picked = await showModalBottomSheet<Shelter>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => FractionallySizedBox(
                    heightFactor: 0.9,
                    child: NearbySheltersSheet(
                      loadShelters: () async => shelters,
                    ),
                  ),
                );
                results.add(picked);
              },
              child: const Text('open sheet'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open sheet'));
  await tester.pumpAndSettle();
  return results;
}

void main() {
  tearDown(ChosenPps.clear);

  group('RQF-377 nearby shelters sheet', () {
    testWidgets('lists shelters with remaining spaces', (tester) async {
      await _openSheet(tester, [_open, _nearlyFull, _full]);

      expect(find.text('Nearby Shelters'), findsOneWidget);
      expect(find.text('Dewan Seri Muda'), findsOneWidget);
      expect(find.text('25 spaces available'), findsOneWidget);
      expect(find.text('3 spaces available'), findsOneWidget);
    });

    testWidgets('marks full and closed shelters', (tester) async {
      await _openSheet(tester, [_open, _full, _closed]);

      // The full shelter and the closed shelter are both marked.
      expect(find.text('FULL / CLOSED'), findsNWidgets(2));
      expect(find.text('25 spaces available'), findsOneWidget);
    });

    testWidgets('keeps the order it was given (nearest first)', (tester) async {
      await _openSheet(tester, [_open, _nearlyFull, _full]);

      final first = tester.getTopLeft(find.text('Dewan Seri Muda')).dy;
      final second = tester.getTopLeft(find.text('SK Bukit Jelutong')).dy;
      final third = tester.getTopLeft(find.text('Masjid Al-Hidayah')).dy;
      expect(first, lessThan(second));
      expect(second, lessThan(third));
    });

    testWidgets('shows a message when there are no shelters', (tester) async {
      await _openSheet(tester, const []);
      expect(find.text('No shelters found.'), findsOneWidget);
    });

    testWidgets('returns an open shelter straight away', (tester) async {
      final results = await _openSheet(tester, [_open, _full]);

      await tester.tap(find.text('Dewan Seri Muda'));
      await tester.pumpAndSettle();

      expect(results.single?.name, 'Dewan Seri Muda');
      expect(find.text('Shelter Full'), findsNothing);
    });

    testWidgets('warns before choosing a full shelter and can cancel', (
      tester,
    ) async {
      final results = await _openSheet(tester, [_open, _full]);

      await tester.tap(find.text('Masjid Al-Hidayah'));
      await tester.pumpAndSettle();
      expect(find.text('Shelter Full'), findsOneWidget);
      expect(find.textContaining('FULL'), findsWidgets);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Nothing was chosen and the sheet is still open.
      expect(results, isEmpty);
      expect(find.text('Nearby Shelters'), findsOneWidget);
    });

    testWidgets('lets the responder proceed anyway to a full shelter', (
      tester,
    ) async {
      final results = await _openSheet(tester, [_open, _full]);

      await tester.tap(find.text('Masjid Al-Hidayah'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Proceed Anyway'));
      await tester.pumpAndSettle();

      expect(results.single?.name, 'Masjid Al-Hidayah');
    });

    testWidgets('warns for a closed shelter too', (tester) async {
      await _openSheet(tester, [_closed]);

      await tester.tap(find.text('Dewan Sementara'));
      await tester.pumpAndSettle();

      expect(find.text('Shelter Full'), findsOneWidget);
      expect(find.textContaining('CLOSED'), findsWidgets);
    });
  });

  group('RQF-377 chosen PPS', () {
    test('has no note until a PPS is chosen', () {
      expect(ChosenPps.note, isNull);
      ChosenPps.choose(_open);
      expect(
        ChosenPps.note,
        'Destination PPS: Dewan Seri Muda (25 spaces left).',
      );
      ChosenPps.clear();
      expect(ChosenPps.note, isNull);
    });

    test('never shows negative spaces for an over-full shelter', () {
      ChosenPps.choose(_shelter('Padat', capacity: 50, occupied: 60));
      expect(ChosenPps.note, 'Destination PPS: Padat (0 spaces left).');
    });

    Position position() => Position(
      longitude: 101.5183,
      latitude: 3.0738,
      timestamp: DateTime.utc(2026, 12, 21, 9),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

    Future<(FakeMissionBackend, LocationBroadcastService)> openButtons(
      WidgetTester tester,
      String status,
    ) async {
      final backend = FakeMissionBackend(status: status);
      final broadcast =
          LocationBroadcastService(
            positionReader: () async => position(),
            upsertWriter: (_) async {},
          )..configureTeam(
            teamId: 'TEAM-ALPHA',
            stationId: 'STN-01',
            responderId: 'responder-1',
          );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MissionStatusButtons(
                broadcastService: broadcast,
                requestId: FakeMissionBackend.requestId,
                requestStatus: status,
                missionService: MissionService(
                  backend: backend,
                  // RQF-447: Completed now saves the PPS drop-off.
                  recordDropoff: (_, dropoff) async => PpsDropoffResult(
                    shelterName: dropoff.shelterName,
                    result: 'not_scanned',
                    managerNotified: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return (backend, broadcast);
    }

    // The GPS broadcast starts a timer on the first step. Stop it so the
    // test ends cleanly.
    Future<void> stopBroadcast(LocationBroadcastService service) =>
        service.onMissionStatusUpdated(ResponderMissionStatus.completed);

    testWidgets('Transporting to PPS saves the chosen PPS in the history', (
      tester,
    ) async {
      ChosenPps.choose(_open);
      final (backend, broadcast) = await openButtons(tester, 'on_scene');

      await tester.tap(find.text('Transporting to PPS'));
      await tester.pumpAndSettle();

      await stopBroadcast(broadcast);
      expect(backend.status, 'transporting');
      expect(
        backend.caseUpdates.single['note'],
        contains('Transporting to PPS'),
      );
      expect(
        backend.caseUpdates.single['note'],
        contains('Destination PPS: Dewan Seri Muda (25 spaces left).'),
      );
    });

    testWidgets('Transporting to PPS works when no PPS was chosen', (
      tester,
    ) async {
      final (backend, broadcast) = await openButtons(tester, 'on_scene');

      await tester.tap(find.text('Transporting to PPS'));
      await tester.pumpAndSettle();

      await stopBroadcast(broadcast);
      expect(backend.status, 'transporting');
      expect(backend.caseUpdates.single['note'], 'Status: Transporting to PPS');
    });

    testWidgets('other steps do not carry the chosen PPS', (tester) async {
      ChosenPps.choose(_open);
      final (backend, broadcast) = await openButtons(tester, 'assigned');

      await tester.tap(find.text('En Route'));
      await tester.pumpAndSettle();

      await stopBroadcast(broadcast);
      expect(backend.caseUpdates.single['note'], 'Status: En Route');
    });

    testWidgets('Completed clears the chosen PPS', (tester) async {
      ChosenPps.choose(_open);
      await openButtons(tester, 'transporting');

      await tester.tap(find.text('Completed'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('mission_complete_confirm')));
      await tester.pumpAndSettle();

      expect(ChosenPps.note, isNull);
    });
  });
}
