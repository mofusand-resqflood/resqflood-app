// RQF-448: lookup with checked-in, checked-out and unknown household IDs.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/checkin/shelter_checkin_sheet.dart';
import 'package:resqflood_app/services/household_service.dart';

class _FakeHouseholds extends HouseholdService {
  _FakeHouseholds(this.json);

  final Map<String, dynamic>? json;

  @override
  Future<HouseholdShelterStatus> lookupShelterStatus(String code) async {
    final data = json;
    if (data == null) throw Exception('offline');
    return HouseholdShelterStatus.fromJson({'household_code': code, ...data});
  }
}

Future<void> _lookup(WidgetTester tester, Map<String, dynamic>? json) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: HouseholdStatusLookupCard(service: _FakeHouseholds(json)),
      ),
    ),
  );
  await tester.enterText(
    find.byKey(const Key('household_lookup_input')),
    'hh-8402',
  );
  await tester.tap(find.byKey(const Key('household_lookup_button')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the shelter of a checked-in household', (tester) async {
    await _lookup(tester, {'status': 'checked_in', 'shelter_name': 'Hall A'});
    expect(find.text('HH-8402: Checked In'), findsOneWidget);
    expect(find.text('Shelter: Hall A'), findsOneWidget);
  });

  testWidgets('shows the last shelter after check-out', (tester) async {
    await _lookup(tester, {'status': 'checked_out', 'shelter_name': 'Hall B'});
    expect(find.text('HH-8402: Checked Out'), findsOneWidget);
    expect(find.text('Last shelter: Hall B'), findsOneWidget);
  });

  testWidgets('says when the ID is unknown', (tester) async {
    await _lookup(tester, {'status': 'not_found'});
    expect(find.text('HH-8402: Not Found'), findsOneWidget);
  });

  testWidgets('says when there is no check-in in the district', (tester) async {
    await _lookup(tester, {'status': 'not_checked_in'});
    expect(find.text('No check-in found in your district.'), findsOneWidget);
  });

  testWidgets('shows a plain message when it fails', (tester) async {
    await _lookup(tester, null);
    expect(
      find.text('Lookup failed. Check your internet connection.'),
      findsOneWidget,
    );
  });
}
