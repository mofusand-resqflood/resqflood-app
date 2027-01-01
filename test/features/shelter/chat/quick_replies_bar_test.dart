import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/chat/widgets/quick_replies_bar.dart';

void main() {
  const replies = [
    'We are checking supplies.',
    'Please share the latest update.',
    'We will coordinate support.',
  ];

  testWidgets('shows exactly three suggested replies', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: QuickRepliesBar(replies: replies, onSelected: _ignore),
        ),
      ),
    );

    expect(find.byKey(const Key('quick_replies_bar')), findsOneWidget);
    expect(find.byType(ActionChip), findsNWidgets(3));

    for (final reply in replies) {
      expect(find.text(reply), findsOneWidget);
    }
  });

  testWidgets('tapping a suggestion returns its reply', (tester) async {
    String? selected;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickRepliesBar(
            replies: replies,
            onSelected: (reply) => selected = reply,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('quick_reply_1')));

    expect(selected, replies[1]);
  });

  testWidgets('hides when there are not exactly three replies', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: QuickRepliesBar(replies: ['Only one'], onSelected: _ignore),
        ),
      ),
    );

    expect(find.byKey(const Key('quick_replies_bar')), findsNothing);
  });

  testWidgets('does not allow selection when disabled', (tester) async {
    String? selected;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickRepliesBar(
            replies: replies,
            enabled: false,
            onSelected: (reply) => selected = reply,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('quick_reply_0')));
    expect(selected, isNull);
  });
}

void _ignore(String reply) {}
