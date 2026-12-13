import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/tracking/widgets/i_am_safe_sheet.dart';

Future<void> _openSheet(
  WidgetTester tester, {
  required Future<void> Function() onSafeAtHome,
  required Future<void> Function() onArrivedAtPps,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => IAmSafeSheet(
                onSafeAtHome: onSafeAtHome,
                onArrivedAtPps: onArrivedAtPps,
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the two closing options', (tester) async {
    await _openSheet(
      tester,
      onSafeAtHome: () async {},
      onArrivedAtPps: () async {},
    );

    expect(find.text('Safe at Home'), findsOneWidget);
    expect(find.text('Arrived at PPS'), findsOneWidget);
  });

  testWidgets('Safe at Home asks for confirmation first', (tester) async {
    var confirmed = false;

    await _openSheet(
      tester,
      onSafeAtHome: () async => confirmed = true,
      onArrivedAtPps: () async {},
    );

    await tester.tap(find.text('Confirm I am safe at home'));
    await tester.pumpAndSettle();

    expect(find.text('Confirm you are safe at home?'), findsOneWidget);
    expect(confirmed, isFalse);

    await tester.tap(find.text('Yes, I am safe'));
    await tester.pumpAndSettle();

    expect(confirmed, isTrue);
  });

  testWidgets('Arrived at PPS asks for confirmation first', (tester) async {
    var confirmed = false;

    await _openSheet(
      tester,
      onSafeAtHome: () async {},
      onArrivedAtPps: () async => confirmed = true,
    );

    await tester.ensureVisible(find.text('Confirm arrival at PPS'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm arrival at PPS'));
    await tester.pumpAndSettle();

    expect(find.text('Confirm arrival at PPS?'), findsOneWidget);
    expect(confirmed, isFalse);

    await tester.tap(find.text('Confirm arrival'));
    await tester.pumpAndSettle();

    expect(confirmed, isTrue);
  });

  testWidgets('Not yet closes the dialog and changes nothing', (tester) async {
    var safeCalled = false;
    var ppsCalled = false;

    await _openSheet(
      tester,
      onSafeAtHome: () async => safeCalled = true,
      onArrivedAtPps: () async => ppsCalled = true,
    );

    await tester.tap(find.text('Confirm I am safe at home'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Not yet'));
    await tester.pumpAndSettle();

    expect(find.text('Confirm you are safe at home?'), findsNothing);
    expect(safeCalled, isFalse);
    expect(ppsCalled, isFalse);
  });
}
