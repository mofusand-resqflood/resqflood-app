import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/core/app_routes.dart';
import 'package:resqflood_app/features/resident/dashboard/widgets/network_status_banner.dart';
import 'package:resqflood_app/features/resident/dashboard/widgets/quick_actions_grid.dart';
import 'package:resqflood_app/features/resident/dashboard/widgets/sos_button.dart';

// RQF-305: banner, quick actions and SOS button on the resident Home screen.
Widget _app(Widget child) {
  return MaterialApp(
    onGenerateRoute: (settings) => MaterialPageRoute<void>(
      settings: settings,
      builder: (_) => Scaffold(body: Text('ROUTE ${settings.name}')),
    ),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  group('RQF-305 NetworkStatusBanner', () {
    testWidgets('shows Online and no queued items', (tester) async {
      await tester.pumpWidget(
        _app(const NetworkStatusBanner(isOnline: true, queuedCount: 0)),
      );

      expect(find.text('Online'), findsOneWidget);
      expect(find.text('No items waiting to send'), findsOneWidget);
    });

    testWidgets('shows Offline and the number of queued items', (tester) async {
      await tester.pumpWidget(
        _app(const NetworkStatusBanner(isOnline: false, queuedCount: 3)),
      );

      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('3 items waiting to send'), findsOneWidget);
    });

    testWidgets('shows Checking until the first reading', (tester) async {
      await tester.pumpWidget(
        _app(const NetworkStatusBanner(isOnline: null, queuedCount: 0)),
      );

      expect(find.text('Checking connection...'), findsOneWidget);
      expect(find.text('Offline'), findsNothing);
    });
  });

  group('RQF-305 SosButton', () {
    testWidgets('is large and opens the SOS form', (tester) async {
      await tester.pumpWidget(_app(const SosButton()));

      final size = tester.getSize(find.byType(ElevatedButton));
      expect(size.height, greaterThanOrEqualTo(72));

      await tester.tap(find.text('SOS - REQUEST HELP'));
      await tester.pumpAndSettle();

      expect(find.text('ROUTE ${AppRoutes.sosForm}'), findsOneWidget);
    });
  });

  group('RQF-305 QuickActionsGrid', () {
    testWidgets('shows exactly four tiles', (tester) async {
      await tester.pumpWidget(_app(const QuickActionsGrid()));

      expect(find.text('Photo depth'), findsOneWidget);
      expect(find.text('Nearby shelters'), findsOneWidget);
      expect(find.text('Report a road'), findsOneWidget);
      expect(find.text('Ask Bantu'), findsOneWidget);
      expect(find.byType(InkWell), findsNWidgets(4));
    });

    testWidgets('Photo depth opens the SOS form', (tester) async {
      await tester.pumpWidget(_app(const QuickActionsGrid()));

      await tester.tap(find.text('Photo depth'));
      await tester.pumpAndSettle();

      expect(find.text('ROUTE ${AppRoutes.sosForm}'), findsOneWidget);
    });

    testWidgets('Report a road opens the report screen route', (tester) async {
      await tester.pumpWidget(_app(const QuickActionsGrid()));

      await tester.tap(find.text('Report a road'));
      await tester.pumpAndSettle();

      expect(find.text('ROUTE ${AppRoutes.reportBlockedRoad}'), findsOneWidget);
    });

    testWidgets('Nearby shelters switches to the Nearby tab', (tester) async {
      var nearby = 0;
      var ask = 0;
      await tester.pumpWidget(
        _app(
          QuickActionsGrid(
            onOpenNearby: () => nearby++,
            onOpenAsk: () => ask++,
          ),
        ),
      );

      await tester.tap(find.text('Nearby shelters'));
      await tester.pump();

      expect(nearby, 1);
      expect(ask, 0);
      // No placeholder route is opened.
      expect(find.text('ROUTE ${AppRoutes.nearby}'), findsNothing);
    });

    testWidgets('Ask Bantu switches to the Ask tab', (tester) async {
      var nearby = 0;
      var ask = 0;
      await tester.pumpWidget(
        _app(
          QuickActionsGrid(
            onOpenNearby: () => nearby++,
            onOpenAsk: () => ask++,
          ),
        ),
      );

      await tester.tap(find.text('Ask Bantu'));
      await tester.pump();

      expect(ask, 1);
      expect(nearby, 0);
      expect(find.text('ROUTE ${AppRoutes.chatbot}'), findsNothing);
    });

    testWidgets('without tab callbacks the tiles open their named route', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const QuickActionsGrid()));

      await tester.tap(find.text('Nearby shelters'));
      await tester.pumpAndSettle();

      expect(find.text('ROUTE ${AppRoutes.nearby}'), findsOneWidget);
    });
  });
}
