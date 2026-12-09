
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/tracking/widgets/i_am_safe_sheet.dart';

void main() {
testWidgets('Safe at Home requires confirmation', (tester) async {
var confirmed = false;

await tester.pumpWidget(
MaterialApp(
home: Scaffold(
body: Builder(
builder: (context) => ElevatedButton(
onPressed: () => showModalBottomSheet<void>(
context: context,
builder: (_) => IAmSafeSheet(
onSafeAtHome: () async => confirmed = true,
onArrivedAtPps: () async {},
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

await tester.tap(find.text('Confirm I am safe at home'));
await tester.pumpAndSettle();

expect(find.text('Confirm you are safe at home?'), findsOneWidget);
expect(confirmed, isFalse);

await tester.tap(find.text('Yes, I am safe'));
await tester.pumpAndSettle();

expect(confirmed, isTrue);
});

testWidgets('Arrived at PPS requires confirmation', (tester) async {
var confirmed = false;

await tester.pumpWidget(
MaterialApp(
home: Scaffold(
body: Builder(
builder: (context) => ElevatedButton(
onPressed: () => showModalBottomSheet<void>(
context: context,
builder: (_) => IAmSafeSheet(
onSafeAtHome: () async {},
onArrivedAtPps: () async => confirmed = true,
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

await tester.ensureVisible(find.text('Confirm arrival at PPS'));
await tester.pumpAndSettle();

await tester.tap(find.text('Confirm arrival at PPS'));
await tester.pumpAndSettle();await tester.pumpAndSettle();

expect(find.text('Confirm arrival at PPS?'), findsOneWidget);
expect(confirmed, isFalse);

await tester.tap(find.text('Confirm arrival'));
await tester.pumpAndSettle();

expect(confirmed, isTrue);
});
}
