import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/shelter_shell.dart';

void main() {
  Widget buildShell({int unreadChatCount = 0}) {
    return MaterialApp(
      home: ShelterShell(
        onSignOut: () async {},
        unreadChatCount: unreadChatCount,
      ),
    );
  }

  testWidgets('shows all five shelter navigation tabs', (tester) async {
    await tester.pumpWidget(buildShell());

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Needs'), findsOneWidget);
    expect(find.text('Stock'), findsOneWidget);
    expect(find.text('Deliver'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.byType(IndexedStack), findsOneWidget);
  });

  testWidgets('keeps Needs filter state when switching tabs', (tester) async {
    await tester.pumpWidget(buildShell());

    await tester.tap(find.text('Needs'));
    await tester.pump();

    expect(find.text('5 items'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Urgent'));
    await tester.pump();

    expect(find.text('2 items'), findsOneWidget);
    expect(find.text('Drinking Water'), findsOneWidget);
    expect(find.text('Blankets'), findsNothing);

    await tester.tap(find.text('Stock'));
    await tester.pump();

    await tester.tap(find.text('Needs'));
    await tester.pump();

    expect(find.text('2 items'), findsOneWidget);
    expect(find.text('Drinking Water'), findsOneWidget);
    expect(find.text('Blankets'), findsNothing);
  });

  testWidgets('shows the new pledge button on every tab', (tester) async {
    await tester.pumpWidget(buildShell());

    for (final tab in ['Home', 'Needs', 'Stock', 'Deliver', 'Chat']) {
      await tester.tap(find.text(tab));
      await tester.pump();

      expect(
        find.byKey(const Key('shelter_new_pledge_button')),
        findsOneWidget,
      );
    }
  });

  testWidgets('opens the new pledge form from a non-home tab', (
    tester,
  ) async {
    await tester.pumpWidget(buildShell());

    await tester.tap(find.text('Needs'));
    await tester.pump();

    await tester.tap(
      find.byKey(const Key('shelter_new_pledge_button')),
    );
    await tester.pumpAndSettle();

    expect(find.text('New Aid Pledge'), findsOneWidget);
  });

  testWidgets('shows the unread Chat badge when unread messages exist', (
    tester,
  ) async {
    await tester.pumpWidget(buildShell(unreadChatCount: 4));

    expect(find.byType(Badge), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
  });

  testWidgets('caps the unread Chat badge at 99+', (tester) async {
    await tester.pumpWidget(buildShell(unreadChatCount: 120));

    expect(find.text('99+'), findsOneWidget);
  });
}
