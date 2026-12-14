import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/pledge/new_aid_pledge_sheet.dart';

void main() {
  Future<void> openPledge(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              key: const Key('open_pledge_test_button'),
              onPressed: () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const NewAidPledgeSheet(),
                );
              },
              child: const Text('Open pledge'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open_pledge_test_button')));
    await tester.pumpAndSettle();
  }

  testWidgets('shows all required pledge form fields', (tester) async {
    await openPledge(tester);

    expect(find.text('New Aid Pledge'), findsOneWidget);
    expect(find.byKey(const Key('pledge_item_field')), findsOneWidget);
    expect(find.byKey(const Key('pledge_quantity_field')), findsOneWidget);
    expect(find.byKey(const Key('pledge_notes_field')), findsOneWidget);
    expect(find.byKey(const Key('submit_aid_pledge_button')), findsOneWidget);
  });

  testWidgets('requires an item name and valid positive quantity', (
    tester,
  ) async {
    await openPledge(tester);

    await tester.ensureVisible(
      find.byKey(const Key('submit_aid_pledge_button')),
    );
    await tester.tap(find.byKey(const Key('submit_aid_pledge_button')));
    await tester.pumpAndSettle();

    expect(find.text('Please enter an item name.'), findsOneWidget);
    expect(find.text('Enter a valid quantity.'), findsOneWidget);
  });

  testWidgets('accepts valid pledge details', (tester) async {
    await openPledge(tester);

    await tester.enterText(
      find.byKey(const Key('pledge_item_field')),
      'Drinking water',
    );
    await tester.enterText(
      find.byKey(const Key('pledge_quantity_field')),
      '100',
    );

    await tester.ensureVisible(
      find.byKey(const Key('submit_aid_pledge_button')),
    );
    await tester.tap(find.byKey(const Key('submit_aid_pledge_button')));
    await tester.pumpAndSettle();

    expect(find.text('New Aid Pledge'), findsNothing);
    expect(
      find.textContaining('Pledge prepared: 100 Units of Drinking water.'),
      findsOneWidget,
    );
  });
}
