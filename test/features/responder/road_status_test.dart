// RQF-378: road details, verify and report (with the offline queue).
import 'package:geolocator/geolocator.dart';

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:resqflood_app/features/responder/maps/road_report_screen.dart';
import 'package:resqflood_app/features/responder/maps/widgets/road_detail_sheet.dart';
import 'package:resqflood_app/models/road_status.dart';
import 'package:resqflood_app/services/road_status_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String _roadId = '11111111-2222-4333-8444-555555555555';

XFile _photo() => XFile.fromData(
  Uint8List.fromList([1, 2, 3]),
  name: 'road.jpg',
  mimeType: 'image/jpeg',
);

void main() {
  group('RoadStatus model', () {
    test('reads hazard tags and infrastructure metadata', () {
      final road = RoadStatus.fromJson({
        'id': _roadId,
        'road_name': 'Jalan Hazard',
        'status': 'verified',
        'hazard_type': 'fallen_power_line',
        'severity': 'critical',
        'infrastructure_tag': 'power_grid',
        'latitude': 3.1,
        'longitude': 101.6,
      });

      expect(road.isHazard, isTrue);
      expect(road.hazardType, 'fallen_power_line');
      expect(road.hazardLabel, 'Fallen Power Line');
      expect(road.severity, 'critical');
      expect(road.severityLabel, 'Critical');
      expect(road.infrastructureTag, 'power_grid');
      expect(road.infrastructureLabel, 'power grid');
    });

    test('reads the water level and obstacle columns', () {
      final road = RoadStatus.fromJson({
        'id': _roadId,
        'road_name': 'Jalan Test',
        'status': 'pending',
        'note': 'Be careful',
        'water_level': 'Waist Deep',
        'obstacle': 'Landslide',
        'latitude': 3.1,
        'longitude': 101.6,
      });

      expect(road.roadName, 'Jalan Test');
      expect(road.waterLevel, 'Waist Deep');
      expect(road.obstacle, 'Landslide');
      expect(road.isVerified, isFalse);
      expect(road.isImpassable, isTrue);
    });

    test('reads words in the note when a resident left the columns empty', () {
      final high = RoadStatus.fromJson({
        'id': _roadId,
        'road_name': 'Jalan Kebun',
        'status': 'verified',
        'note': 'Flood water 1m high',
      });
      expect(high.waterLevel, 'High (Impassable)');
      expect(high.isImpassable, isTrue);
      expect(high.isVerified, isTrue);

      final deep = RoadStatus.fromJson({
        'id': _roadId,
        'road_name': 'Jalan Pontian Lama',
        'status': 'verified',
        'note': 'Water about 1 m deep',
      });
      expect(deep.waterLevel, 'High (Impassable)');

      final tree = RoadStatus.fromJson({
        'id': _roadId,
        'road_name': 'Jalan Klang',
        'status': 'verified',
        'note': 'Tree fallen',
      });
      expect(tree.obstacle, 'Fallen Tree');
      expect(tree.isImpassable, isTrue);
    });

    test('a road with no water and no obstacle is passable', () {
      final road = RoadStatus.fromJson({
        'id': _roadId,
        'road_name': 'Jalan Aman',
        'status': 'pending',
        'note': 'Looks fine',
      });

      expect(road.waterLevel, 'None');
      expect(road.obstacle, 'None');
      expect(road.isImpassable, isFalse);
    });

    test('knee deep water alone is still passable', () {
      expect(
        RoadStatus.impassableFor(waterLevel: 'Knee Deep', obstacle: 'None'),
        isFalse,
      );
    });

    test('the saved note repeats the water level and obstacle', () {
      expect(
        RoadStatus.composeNote(
          waterLevel: 'Waist Deep',
          obstacle: 'Fallen Tree',
          note: ' Near the school ',
        ),
        'Water: Waist Deep. Obstacle: Fallen Tree. Near the school',
      );
      expect(RoadStatus.composeNote(waterLevel: 'None', obstacle: 'None'), '');
    });

    test(
      'the composed note reads back to the same water level and obstacle',
      () {
        final note = RoadStatus.composeNote(
          waterLevel: 'Waist Deep',
          obstacle: 'Landslide',
        );
        final road = RoadStatus.fromJson({
          'id': _roadId,
          'road_name': 'Jalan Test',
          'status': 'pending',
          'note': note,
        });

        expect(road.waterLevel, 'Waist Deep');
        expect(road.obstacle, 'Landslide');
      },
    );
  });

  group('RoadStatusService verify', () {
    test('verifies a real road id', () async {
      String? verified;
      final service = RoadStatusService(
        verifier: (id) async {
          verified = id;
        },
      );

      await service.verifyRoad(_roadId);

      expect(verified, _roadId);
    });

    test('refuses a sample road', () async {
      var called = false;
      final service = RoadStatusService(
        verifier: (_) async {
          called = true;
        },
      );

      await expectLater(
        service.verifyRoad('sample-road-1'),
        throwsA(isA<RoadStatusException>()),
      );
      expect(called, isFalse);
    });

    test('explains when the account is not allowed', () async {
      final service = RoadStatusService(
        verifier: (_) async =>
            throw PostgrestException(message: 'denied', code: '42501'),
      );

      await expectLater(
        service.verifyRoad(_roadId),
        throwsA(
          isA<RoadStatusException>().having(
            (e) => e.message,
            'message',
            contains('approved responders'),
          ),
        ),
      );
    });

    test('says so when there is no connection', () async {
      final service = RoadStatusService(
        verifier: (_) async => throw SocketException('no network'),
      );

      await expectLater(
        service.verifyRoad(_roadId),
        throwsA(
          isA<RoadStatusException>().having(
            (e) => e.message,
            'message',
            contains('offline'),
          ),
        ),
      );
    });
  });

  group('RoadStatusService report', () {
    test('sends a pending report with the water level and obstacle', () async {
      Map<String, dynamic>? sent;
      final service = RoadStatusService(
        userIdReader: () => 'user-1',
        rowInserter: (row) async {
          sent = row;
        },
        offlineQueuer: (_) async {
          fail('Should not be queued.');
        },
      );

      final result = await service.reportRoad(
        roadName: '  Jalan Test  ',
        latitude: 3.1,
        longitude: 101.6,
        waterLevel: 'Waist Deep',
        obstacle: 'Fallen Tree',
        note: 'Near the school',
      );

      expect(result.outcome, RoadReportOutcome.sent);
      expect(sent!['reporter_id'], 'user-1');
      expect(sent!['road_name'], 'Jalan Test');
      expect(sent!['status'], 'pending');
      expect(sent!['water_level'], 'Waist Deep');
      expect(sent!['obstacle'], 'Fallen Tree');
      expect(
        sent!['note'],
        'Water: Waist Deep. Obstacle: Fallen Tree. Near the school',
      );
      expect(sent!.containsKey('photo_path'), isFalse);
    });

    test(
      'saves the report in the offline queue when there is no network',
      () async {
        Map<String, dynamic>? queued;
        final service = RoadStatusService(
          userIdReader: () => 'user-1',
          rowInserter: (_) async => throw SocketException('no network'),
          offlineQueuer: (payload) async {
            queued = payload;
          },
        );

        final result = await service.reportRoad(
          roadName: 'Jalan Test',
          latitude: 3.1,
          longitude: 101.6,
          waterLevel: 'High (Impassable)',
        );

        expect(result.outcome, RoadReportOutcome.savedOffline);
        expect(queued!['road_name'], 'Jalan Test');
        expect(queued!['note'], 'Water: High (Impassable)');
        expect(queued!['latitude'], 3.1);
        expect(queued!['longitude'], 101.6);
      },
    );

    test('does not queue a report that the server refused', () async {
      var queued = false;
      final service = RoadStatusService(
        userIdReader: () => 'user-1',
        rowInserter: (_) async =>
            throw PostgrestException(message: 'not allowed'),
        offlineQueuer: (_) async {
          queued = true;
        },
      );

      await expectLater(
        service.reportRoad(
          roadName: 'Jalan Test',
          latitude: 3.1,
          longitude: 101.6,
        ),
        throwsA(isA<RoadStatusException>()),
      );
      expect(queued, isFalse);
    });

    test('adds the uploaded photo path to the report', () async {
      Map<String, dynamic>? sent;
      final service = RoadStatusService(
        userIdReader: () => 'user-1',
        photoUploader: (userId, bytes) async => '$userId/roads/photo.jpg',
        rowInserter: (row) async {
          sent = row;
        },
      );

      final result = await service.reportRoad(
        roadName: 'Jalan Test',
        latitude: 3.1,
        longitude: 101.6,
        photo: _photo(),
      );

      expect(result.photoDropped, isFalse);
      expect(sent!['photo_path'], 'user-1/roads/photo.jpg');
    });

    test('still sends the report when the photo cannot be uploaded', () async {
      Map<String, dynamic>? sent;
      final service = RoadStatusService(
        userIdReader: () => 'user-1',
        photoUploader: (_, _) async => throw SocketException('no network'),
        rowInserter: (row) async {
          sent = row;
        },
      );

      final result = await service.reportRoad(
        roadName: 'Jalan Test',
        latitude: 3.1,
        longitude: 101.6,
        photo: _photo(),
      );

      expect(result.outcome, RoadReportOutcome.sent);
      expect(result.photoDropped, isTrue);
      expect(sent!.containsKey('photo_path'), isFalse);
    });

    test('needs a road name and a signed-in user', () async {
      final signedIn = RoadStatusService(userIdReader: () => 'user-1');
      await expectLater(
        signedIn.reportRoad(roadName: '  ', latitude: 3.1, longitude: 101.6),
        throwsA(isA<RoadStatusException>()),
      );

      final signedOut = RoadStatusService(userIdReader: () => null);
      await expectLater(
        signedOut.reportRoad(
          roadName: 'Jalan Test',
          latitude: 3.1,
          longitude: 101.6,
        ),
        throwsA(isA<RoadStatusException>()),
      );
    });
  });

  group('RoadDetailSheet', () {
    Widget host(RoadStatus road, Future<void> Function() onVerify) {
      return MaterialApp(
        home: Scaffold(
          body: RoadDetailSheet(road: road, onVerify: onVerify),
        ),
      );
    }

    testWidgets('shows impassable, water level, obstacle and a verify button', (
      tester,
    ) async {
      var verifyTaps = 0;
      const road = RoadStatus(
        id: _roadId,
        roadName: 'Jalan Test',
        status: 'pending',
        note: 'Near the school',
        waterLevel: 'Waist Deep',
        obstacle: 'Fallen Tree',
      );

      await tester.pumpWidget(
        host(road, () async {
          verifyTaps++;
        }),
      );

      expect(find.text('Jalan Test'), findsOneWidget);
      expect(find.text('IMPASSABLE'), findsOneWidget);
      expect(find.text('Waist Deep'), findsOneWidget);
      expect(find.text('Fallen Tree'), findsOneWidget);
      expect(find.text('NOT VERIFIED'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('road_verify_button')));
      await tester.tap(find.byKey(const Key('road_verify_button')));
      await tester.pumpAndSettle();

      expect(verifyTaps, 1);
    });

    testWidgets('a verified passable road has a badge and no verify button', (
      tester,
    ) async {
      const road = RoadStatus(
        id: _roadId,
        roadName: 'Jalan Aman',
        status: 'verified',
      );

      await tester.pumpWidget(host(road, () async {}));

      expect(find.text('PASSABLE'), findsOneWidget);
      expect(find.byKey(const Key('road_verified_badge')), findsOneWidget);
      expect(find.byKey(const Key('road_verify_button')), findsNothing);
      expect(find.text('No additional notes'), findsOneWidget);
    });
  });

  group('RoadReportScreen', () {
    Widget host(RoadStatusService service) {
      return MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => RoadReportScreen(
                      service: service,
                      positionReader: () async => Position(
                        latitude: 3.05,
                        longitude: 101.45,
                        timestamp: DateTime(2027),
                        accuracy: 5,
                        altitude: 0,
                        altitudeAccuracy: 0,
                        heading: 0,
                        headingAccuracy: 0,
                        speed: 0,
                        speedAccuracy: 0,
                      ),
                    ),
                  ),
                ),
                child: const Text('open report'),
              ),
            ),
          ),
        ),
      );
    }

    // A tall screen shows the whole form, so no scrolling is needed.
    void tallScreen(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }

    Future<void> openReport(WidgetTester tester) async {
      await tester.tap(find.text('open report'));
      await tester.pumpAndSettle();
      // The screen asks for GPS, which has a 3 second limit. Let it end.
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
    }

    testWidgets('asks for a road name before sending', (tester) async {
      var inserted = false;
      final service = RoadStatusService(
        userIdReader: () => 'user-1',
        rowInserter: (_) async {
          inserted = true;
        },
      );

      tallScreen(tester);
      await tester.pumpWidget(host(service));
      await openReport(tester);

      await tester.tap(find.byKey(const Key('road_report_submit')));
      await tester.pump();

      expect(find.text('Please enter a road name.'), findsOneWidget);
      expect(inserted, isFalse);
    });

    testWidgets('sends the chosen water level and obstacle', (tester) async {
      Map<String, dynamic>? sent;
      final service = RoadStatusService(
        userIdReader: () => 'user-1',
        rowInserter: (row) async {
          sent = row;
        },
      );

      tallScreen(tester);
      await tester.pumpWidget(host(service));
      await openReport(tester);

      await tester.enterText(
        find.byKey(const Key('road_name_field')),
        'Jalan Test',
      );
      await tester.tap(find.text('Waist Deep'));
      await tester.tap(find.text('Fallen Tree'));
      await tester.pump();

      expect(
        find.descendant(
          of: find.byKey(const Key('road_report_result')),
          matching: find.text('IMPASSABLE'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('road_report_submit')));
      await tester.pumpAndSettle();

      expect(sent!['road_name'], 'Jalan Test');
      expect(sent!['water_level'], 'Waist Deep');
      expect(sent!['obstacle'], 'Fallen Tree');
      expect(sent!['status'], 'pending');
      expect(find.text('Road report submitted.'), findsOneWidget);
    });
  });
}
