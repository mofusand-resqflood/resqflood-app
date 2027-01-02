// RQF-434: three occupancy levels, redirect and the diversion on both lists.
// No Supabase is used.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/nearby/widgets/open_shelters_list.dart';
import 'package:resqflood_app/features/responder/maps/widgets/nearby_shelters_sheet.dart';
import 'package:resqflood_app/features/shelter/occupancy/widgets/intake_forecast_card.dart';
import 'package:resqflood_app/models/shelter.dart';
import 'package:resqflood_app/services/intake_forecast_service.dart';
import 'package:resqflood_app/services/nearby_service.dart';

Map<String, dynamic> _row(
  String id,
  int occupied, {
  double latitude = 3,
  String status = 'open',
}) => {
  'id': id,
  'name': id == 'beta' ? 'Shelter Beta' : id,
  'capacity': 100,
  'current_occupancy': occupied,
  'status': status,
  'redirect_to': null,
  'latitude': latitude,
  'longitude': 101.0,
};

IntakeForecast _forecast(int occupied, {String? redirectTo}) {
  final own = _row('own', occupied)..['redirect_to'] = redirectTo;
  return IntakeForecastService.trendForecast(
    shelterId: 'own',
    shelters: [
      own,
      _row('beta', 40, latitude: 3.01),
      _row('far', 0, latitude: 3.5),
      _row('closed', 0, status: 'closed'),
    ],
    arrivals: 30,
  );
}

class _FakeForecast extends IntakeForecastService {
  _FakeForecast(this.occupied);

  final int occupied;
  String? sentTo;

  @override
  Future<IntakeForecast> fetchForecast({required String shelterId}) async =>
      _forecast(occupied, redirectTo: sentTo);

  @override
  Future<void> redirectArrivals({required String toShelterId}) async {
    sentTo = toShelterId;
  }
}

Shelter _shelter(String id, String name, {String? redirectTo}) => Shelter(
  id: id,
  name: name,
  address: 'Address',
  latitude: 3,
  longitude: 101,
  capacity: 100,
  currentOccupancy: 50,
  status: 'open',
  redirectTo: redirectTo,
);

final _shelters = [
  _shelter('own', 'Dewan MBPJ', redirectTo: 'beta'),
  _shelter('beta', 'Shelter Beta'),
];

class _FakeNearby extends NearbyService {
  @override
  Stream<List<Shelter>> getOpenShelters() => Stream.value(_shelters);
}

const _note = 'Arrivals diverted. Please go to Shelter Beta.';

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pumpAndSettle();
}

void main() {
  for (final (occupied, label) in [
    (20, 'Estimated full in 8.0 hour(s)'),
    (90, 'Estimated full in 1.0 hour(s)'),
    (100, 'Full now'),
  ]) {
    testWidgets('forecast at $occupied of 100', (tester) async {
      await _pump(
        tester,
        IntakeForecastCard(shelterId: 'own', service: _FakeForecast(occupied)),
      );

      expect(find.text(label), findsOneWidget);
      expect(find.textContaining('Shelter Beta'), findsOneWidget);
    });
  }

  testWidgets('Redirect Arrivals sets the diversion', (tester) async {
    final service = _FakeForecast(90);
    await _pump(tester, IntakeForecastCard(shelterId: 'own', service: service));

    await tester.tap(find.byKey(const Key('forecast_redirect_button')));
    await tester.pumpAndSettle();

    expect(service.sentTo, 'beta');
    expect(find.byKey(const Key('forecast_diversion')), findsOneWidget);
    expect(find.text('Diversion active'), findsOneWidget);
  });

  testWidgets('the resident list shows the diversion', (tester) async {
    await _pump(
      tester,
      SingleChildScrollView(
        child: OpenSheltersList(nearbyService: _FakeNearby()),
      ),
    );

    expect(find.text(_note), findsOneWidget);
  });

  testWidgets('the responder list shows the diversion', (tester) async {
    await _pump(
      tester,
      NearbySheltersSheet(loadShelters: () async => _shelters),
    );

    expect(find.text(_note), findsOneWidget);
  });

  test('the diversion survives the offline cache', () {
    final saved = Shelter.fromJson(_shelters.first.toJson());

    expect(saved.redirectTo, 'beta');
  });
}
