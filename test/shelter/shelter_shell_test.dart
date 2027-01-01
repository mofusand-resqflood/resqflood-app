import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/pledge/new_aid_pledge_sheet.dart';
import 'package:resqflood_app/features/shelter/shelter_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _tabs = ['Home', 'Needs', 'Stock', 'Check-in', 'Deliver', 'Chat'];

Widget _buildShell({int unreadChatCount = 0}) {
  return MaterialApp(
    home: ShelterShell(
      onSignOut: () async {},
      unreadChatCount: unreadChatCount,
    ),
  );
}

Finder _navLabel(String label) {
  return find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(label),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('RQF-409 ShelterShell', () {
    testWidgets(
      'shows the six tabs: Home, Needs, Stock, Check-in, Deliver, Chat',
      (tester) async {
        await tester.pumpWidget(_buildShell());
        await tester.pump();

        for (final tab in _tabs) {
          expect(_navLabel(tab), findsOneWidget);
        }
      },
    );

    testWidgets('keeps all six tabs mounted in one IndexedStack', (
      tester,
    ) async {
      await tester.pumpWidget(_buildShell());
      await tester.pump();

      final stack = find.byType(IndexedStack).first;
      expect(tester.widget<IndexedStack>(stack).children.length, 6);
      expect(tester.widget<IndexedStack>(stack).index, 0);

      await tester.tap(_navLabel('Deliver'));
      await tester.pump();

      expect(tester.widget<IndexedStack>(stack).children.length, 6);
      expect(tester.widget<IndexedStack>(stack).index, 4);

      await tester.tap(_navLabel('Home'));
      await tester.pump();

      expect(tester.widget<IndexedStack>(stack).index, 0);
    });

    testWidgets('shows the + button on every tab', (tester) async {
      await tester.pumpWidget(_buildShell());
      await tester.pump();

      for (final tab in _tabs) {
        await tester.tap(_navLabel(tab));
        await tester.pump();

        expect(
          find.byKey(const Key('shelter_new_pledge_button')),
          findsOneWidget,
        );
      }
    });

    testWidgets('the + button opens the New Aid Pledge form', (tester) async {
      await tester.pumpWidget(_buildShell());
      await tester.pump();

      await tester.tap(_navLabel('Stock'));
      await tester.pump();

      expect(find.byType(NewAidPledgeSheet), findsNothing);

      await tester.tap(find.byKey(const Key('shelter_new_pledge_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(NewAidPledgeSheet), findsOneWidget);
    });

    testWidgets('shows no Chat badge when there are no unread messages', (
      tester,
    ) async {
      await tester.pumpWidget(_buildShell());
      await tester.pump();

      expect(find.byType(Badge), findsNothing);
    });

    testWidgets('shows the unread count on the Chat tab', (tester) async {
      await tester.pumpWidget(_buildShell(unreadChatCount: 4));
      await tester.pump();

      expect(find.byType(Badge), findsWidgets);
      expect(
        find.descendant(of: find.byType(Badge), matching: find.text('4')),
        findsWidgets,
      );
    });

    testWidgets('caps the Chat badge at 99+', (tester) async {
      await tester.pumpWidget(_buildShell(unreadChatCount: 120));
      await tester.pump();

      expect(
        find.descendant(of: find.byType(Badge), matching: find.text('99+')),
        findsWidgets,
      );
    });
  });
}
