// RQF-314: Send Rescue Request online, Send by SMS Instead only when offline.
import 'dart:async';

import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/sos/widgets/send_options_bar.dart';
import 'package:resqflood_app/models/sos_request.dart';

/// Answers each connectivity check from a list, then repeats the last answer.
class _FakeConnectivity extends ConnectivityPlatform {
  _FakeConnectivity(this.answers);

  final List<List<ConnectivityResult>> answers;
  int checks = 0;

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async {
    final index = checks < answers.length ? checks : answers.length - 1;
    checks++;
    return answers[index];
  }

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream<List<ConnectivityResult>>.empty();
}

/// A check that never finishes: connectivity is not known yet.
class _PendingConnectivity extends ConnectivityPlatform {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() =>
      Completer<List<ConnectivityResult>>().future;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream<List<ConnectivityResult>>.empty();
}

const _online = [ConnectivityResult.wifi];
const _offline = [ConnectivityResult.none];

Future<void> _open(
  WidgetTester tester,
  ConnectivityPlatform platform, {
  Future<SosRequest?> Function()? buildRequest,
}) async {
  ConnectivityPlatform.instance = platform;
  await tester.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SendOptionsBar(buildRequest: buildRequest ?? () async => null),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  late ConnectivityPlatform original;

  setUp(() => original = ConnectivityPlatform.instance);
  tearDown(() => ConnectivityPlatform.instance = original);

  group('RQF-314 send options', () {
    testWidgets('online: only Send Rescue Request is offered', (tester) async {
      await _open(tester, _FakeConnectivity([_online]));
      expect(find.text('Send Rescue Request'), findsOneWidget);
      expect(find.text('Send by SMS Instead'), findsNothing);
    });

    testWidgets('offline: the request is saved for sync and SMS is offered', (
      tester,
    ) async {
      await _open(tester, _FakeConnectivity([_offline]));
      expect(find.text('Save Rescue Request for Sync'), findsOneWidget);
      expect(find.text('Send by SMS Instead'), findsOneWidget);
      expect(
        find.textContaining('No network connection detected'),
        findsOneWidget,
      );
    });

    testWidgets('unknown connection is not called offline', (tester) async {
      await _open(tester, _PendingConnectivity());
      expect(find.text('Send Rescue Request'), findsOneWidget);
      expect(find.text('Send by SMS Instead'), findsNothing);
    });

    testWidgets('GPS and photo buttons are there', (tester) async {
      await _open(tester, _FakeConnectivity([_online]));
      expect(find.text('Add GPS'), findsOneWidget);
      expect(find.text('Optional photo'), findsOneWidget);
    });
  });

  group('RQF-314 sending', () {
    testWidgets('an invalid form sends nothing and shows no case ID', (
      tester,
    ) async {
      var asked = 0;
      await _open(
        tester,
        _FakeConnectivity([_online]),
        buildRequest: () async {
          asked++;
          return null; // the form says it is not valid
        },
      );
      await tester.tap(find.text('Send Rescue Request'));
      await tester.pumpAndSettle();
      expect(asked, 1);
      expect(find.textContaining('Case ID:'), findsNothing);
    });

    testWidgets('SMS is refused when the network came back', (tester) async {
      await _open(
        tester,
        // First check: offline (button shows). Next check, on tap: online.
        _FakeConnectivity([_offline, _online]),
      );
      await tester.tap(find.text('Send by SMS Instead'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('A network connection is now available'),
        findsOneWidget,
      );
      expect(find.text('Open SMS application?'), findsNothing);
    });
  });
}
