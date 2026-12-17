import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/home/widgets/alert_banner.dart';

void main() {
  testWidgets('AlertBanner displays an injected published alert', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AlertBanner(
          alertStream: Stream.value([
            {
              'title': 'Road closure',
              'body': 'River Road is closed.',
            },
          ]),
        ),
      ),
    );

    await tester.pump();

    expect(find.text('LATEST COMMAND ALERT'), findsOneWidget);
    expect(find.text('Road closure'), findsOneWidget);
    expect(find.text('River Road is closed.'), findsOneWidget);
  });

  testWidgets('AlertBanner is hidden when Supabase is not initialized', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AlertBanner(),
      ),
    );

    await tester.pump();

    expect(find.byType(AlertBanner), findsOneWidget);
    expect(find.text('LATEST COMMAND ALERT'), findsNothing);
  });
}
