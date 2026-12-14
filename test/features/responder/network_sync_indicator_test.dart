import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/shell/global_header.dart';
import 'package:resqflood_app/features/responder/shell/network_sync_indicator.dart';
import 'package:resqflood_app/services/connectivity_service.dart';

class FakeConnectivityService extends ConnectivityService {
  final StreamController<bool> controller = StreamController<bool>.broadcast(
    sync: true,
  );

  @override
  Stream<bool> get connectionStream => controller.stream;

  Future<void> dispose() async {
    await controller.close();
  }
}

void main() {
  group('NetworkSyncIndicator', () {
    late FakeConnectivityService connectivity;
    late ValueNotifier<DateTime?> lastSyncAt;

    setUp(() {
      connectivity = FakeConnectivityService();
      lastSyncAt = ValueNotifier<DateTime?>(null);
    });

    tearDown(() async {
      await connectivity.dispose();
      lastSyncAt.dispose();
    });

    Widget buildIndicator() {
      return MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            title: NetworkSyncIndicator(
              connectivityService: connectivity,
              lastSyncAt: lastSyncAt,
            ),
          ),
        ),
      );
    }

    testWidgets('shows checking connection before first event', (tester) async {
      await tester.pumpWidget(buildIndicator());

      expect(find.text('Checking connection'), findsOneWidget);
      expect(find.text('Last sync: Never'), findsOneWidget);
    });

    testWidgets('shows Online when a network is available', (tester) async {
      await tester.pumpWidget(buildIndicator());

      connectivity.controller.add(true);
      await tester.pump();

      expect(find.text('Online'), findsOneWidget);
      expect(find.text('Offline'), findsNothing);
    });

    testWidgets('changes to Offline when the network disconnects', (
      tester,
    ) async {
      await tester.pumpWidget(buildIndicator());

      connectivity.controller.add(true);
      await tester.pump();

      expect(find.text('Online'), findsOneWidget);

      connectivity.controller.add(false);
      await tester.pump();

      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('Online'), findsNothing);
    });

    testWidgets('displays the last successful sync timestamp', (tester) async {
      await tester.pumpWidget(buildIndicator());

      expect(find.text('Last sync: Never'), findsOneWidget);

      lastSyncAt.value = DateTime(2026, 12, 13, 14, 5);
      await tester.pump();

      expect(find.text('Last sync: 13/12/2026 14:05'), findsOneWidget);
    });

    testWidgets('updates Last Sync when the timestamp changes', (tester) async {
      await tester.pumpWidget(buildIndicator());

      lastSyncAt.value = DateTime(2026, 12, 13, 10, 30);
      await tester.pump();

      expect(find.text('Last sync: 13/12/2026 10:30'), findsOneWidget);

      lastSyncAt.value = DateTime(2026, 12, 13, 15, 45);
      await tester.pump();

      expect(find.text('Last sync: 13/12/2026 15:45'), findsOneWidget);
    });
  });

  group('GlobalHeader', () {
    testWidgets('displays the title and network indicator', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: const GlobalHeader(
              title: 'Priority Queue',
              panicButton: SizedBox.shrink(),
              networkIndicator: Text('Network status'),
            ),
            body: const SizedBox.shrink(),
          ),
        ),
      );

      expect(find.text('Priority Queue'), findsOneWidget);
      expect(find.text('Network status'), findsOneWidget);
    });

    testWidgets('calls the profile action when tapped', (tester) async {
      var profilePressed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: GlobalHeader(
              title: 'Responder Command',
              panicButton: const SizedBox.shrink(),
              networkIndicator: const SizedBox.shrink(),
              onProfilePressed: () {
                profilePressed = true;
              },
            ),
            body: const SizedBox.shrink(),
          ),
        ),
      );

      await tester.tap(find.byTooltip('Responder Profile'));
      await tester.pump();

      expect(profilePressed, isTrue);
    });
  });
}
