// ResQFlood | Resident | Testing
//
// RQF-324: a resident reports a blocked road with GPS, road name, note and an
// optional photo. The report is "pending" until verified, the photo is really
// uploaded, and the report is saved on the phone when there is no signal.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:resqflood_app/features/resident/nearby/report_blocked_road_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _userId = '11111111-1111-4111-8111-111111111111';

class _Calls {
  final uploads = <Uint8List>[];
  final inserts = <Map<String, dynamic>>[];
  final queued = <Map<String, dynamic>>[];
}

Future<_Calls> _open(
  WidgetTester tester, {
  bool withGps = true,
  String? userId = _userId,
  bool withPhoto = false,
  Object? uploadError,
  Object? insertError,
}) async {
  final calls = _Calls();
  final photo = XFile.fromData(
    Uint8List.fromList([1, 2, 3, 4]),
    path: 'flood_road.jpg',
    name: 'flood_road.jpg',
  );

  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReportBlockedRoadScreen(
                    locate: withGps
                        ? () async => const RoadReportPosition(3.0738, 101.5183)
                        : () async => throw Exception('GPS off'),
                    pickPhoto: () async => withPhoto ? photo : null,
                    currentUserId: () => userId,
                    uploadPhoto: (id, bytes) async {
                      if (uploadError != null) throw uploadError;
                      calls.uploads.add(bytes);
                      return '$id/roads/1.jpg';
                    },
                    insertReport: (row) async {
                      if (insertError != null) throw insertError;
                      calls.inserts.add(row);
                    },
                    queueReport: (payload) async => calls.queued.add(payload),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return calls;
}

Future<void> _fillAndSubmit(
  WidgetTester tester, {
  String road = 'Jalan Kebun',
  bool takePhoto = false,
}) async {
  await tester.enterText(find.widgetWithText(TextField, 'Road Name *'), road);
  await tester.enterText(
    find.widgetWithText(TextField, 'Additional Notes'),
    'Flood water 1m high',
  );
  if (takePhoto) {
    // RQF-341: the form is longer than the screen.
    await tester.ensureVisible(find.byIcon(Icons.camera_alt));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.camera_alt));
    await tester.pumpAndSettle();
  }
  // RQF-341: a message at the bottom can cover the button of the longer form.
  tester
      .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
      .removeCurrentSnackBar();
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Submit Report'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Submit Report'));
  await tester.pumpAndSettle();
}

void main() {
  group('RQF-324 report a blocked road', () {
    // RQF-341: the duplicate check reads the saved roads.
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('shows the GPS location when it is captured', (tester) async {
      await _open(tester);
      expect(find.textContaining('Location captured: 3.0738'), findsOneWidget);
    });

    testWidgets('sends a pending report online and closes the form', (
      tester,
    ) async {
      final calls = await _open(tester);
      await _fillAndSubmit(tester);

      expect(calls.inserts, hasLength(1));
      final row = calls.inserts.single;
      expect(row['reporter_id'], _userId);
      expect(row['road_name'], 'Jalan Kebun');
      expect(row['note'], 'Flood water 1m high');
      expect(row['latitude'], 3.0738);
      expect(row['longitude'], 101.5183);
      expect(row['status'], 'pending');
      expect(row.containsKey('photo_path'), isFalse);
      expect(row.containsKey('photo_url'), isFalse);
      expect(calls.queued, isEmpty);
      expect(find.text('Report a Blocked Road'), findsNothing);
      expect(find.textContaining('pending verification'), findsOneWidget);
    });

    testWidgets('uploads the photo and saves its storage path', (tester) async {
      final calls = await _open(tester, withPhoto: true);
      await _fillAndSubmit(tester, takePhoto: true);

      expect(calls.uploads, hasLength(1));
      expect(calls.uploads.single, [1, 2, 3, 4]);
      final row = calls.inserts.single;
      // The path starts with the user id, which the server rule requires.
      expect(row['photo_path'], '$_userId/roads/1.jpg');
      expect(row.containsKey('photo_url'), isFalse);
      expect(row['status'], 'pending');
    });

    testWidgets('still sends the report when the photo upload fails', (
      tester,
    ) async {
      final calls = await _open(
        tester,
        withPhoto: true,
        uploadError: const SocketException('no network'),
      );
      await _fillAndSubmit(tester, takePhoto: true);

      expect(calls.inserts, hasLength(1));
      expect(calls.inserts.single.containsKey('photo_path'), isFalse);
      expect(find.textContaining('photo could not be sent'), findsOneWidget);
    });

    testWidgets('saves the report on the phone when offline', (tester) async {
      final calls = await _open(
        tester,
        insertError: const SocketException('no network'),
      );
      await _fillAndSubmit(tester);

      expect(calls.inserts, isEmpty);
      expect(calls.queued, hasLength(1));
      final queued = calls.queued.single;
      expect(queued['road_name'], 'Jalan Kebun');
      expect(queued['note'], 'Flood water 1m high');
      expect(queued['latitude'], 3.0738);
      expect(queued['longitude'], 101.5183);
      expect(find.textContaining('saved locally'), findsOneWidget);
      expect(find.text('Report a Blocked Road'), findsNothing);
    });

    testWidgets('keeps an uploaded photo path in the offline copy', (
      tester,
    ) async {
      final calls = await _open(
        tester,
        withPhoto: true,
        insertError: const SocketException('no network'),
      );
      await _fillAndSubmit(tester, takePhoto: true);

      expect(calls.queued.single['photo_path'], '$_userId/roads/1.jpg');
    });

    testWidgets('does not queue a report the server refused', (tester) async {
      final calls = await _open(
        tester,
        insertError: const PostgrestException(message: 'row-level security'),
      );
      await _fillAndSubmit(tester);

      expect(calls.queued, isEmpty);
      expect(find.textContaining('was not accepted'), findsOneWidget);
      // The form stays open so the resident can try again.
      expect(find.text('Report a Blocked Road'), findsOneWidget);
    });

    testWidgets('needs a road name', (tester) async {
      final calls = await _open(tester);
      await _fillAndSubmit(tester, road: '   ');

      expect(find.text('Please enter a road name.'), findsOneWidget);
      expect(calls.inserts, isEmpty);
      expect(calls.queued, isEmpty);
    });

    testWidgets('waits for GPS before sending', (tester) async {
      final calls = await _open(tester, withGps: false);
      await _fillAndSubmit(tester);

      // No GPS point, so nothing is sent or queued.
      expect(find.text('Location not available'), findsOneWidget);
      expect(calls.inserts, isEmpty);
      expect(calls.queued, isEmpty);
    });

    testWidgets('asks the resident to sign in again when signed out', (
      tester,
    ) async {
      final calls = await _open(tester, userId: null);
      await _fillAndSubmit(tester);

      expect(find.textContaining('Sign in again'), findsOneWidget);
      expect(calls.inserts, isEmpty);
      expect(calls.queued, isEmpty);
    });
  });
}
