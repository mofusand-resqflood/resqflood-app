import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:resqflood_app/features/resident/sos/sos_form_screen.dart';
import 'package:resqflood_app/features/resident/sos/widgets/gps_location_tile.dart';
import 'package:resqflood_app/services/location_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeGeolocatorPlatform extends GeolocatorPlatform {
  bool servicesEnabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission requestedPermission = LocationPermission.whileInUse;
  Position? currentPosition;
  Position? lastKnownPosition;
  Object? currentError;

  int currentPositionCalls = 0;
  int requestPermissionCalls = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => servicesEnabled;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    requestPermissionCalls++;
    permission = requestedPermission;
    return permission;
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => lastKnownPosition;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    currentPositionCalls++;
    if (currentError != null) throw currentError!;
    if (currentPosition == null) {
      throw TimeoutException('No GPS fix');
    }
    return currentPosition!;
  }

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

class FakeConnectivityPlatform extends ConnectivityPlatform {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [
    ConnectivityResult.wifi,
  ];

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream<List<ConnectivityResult>>.empty();
}

class FakeLocationService extends LocationService {
  FakeLocationService(this.results);

  final List<LocationResult> results;
  int calls = 0;

  @override
  Future<LocationResult> getCurrentLocation({
    bool requestPermission = true,
  }) async {
    final index = calls.clamp(0, results.length - 1);
    calls++;
    return results[index];
  }

  @override
  Future<bool> openSettingsFor(LocationIssue issue) async => true;
}

Position makePosition({
  double latitude = 1.5371,
  double longitude = 103.6590,
  double accuracy = 12,
}) {
  return Position(
    latitude: latitude,
    longitude: longitude,
    timestamp: DateTime.utc(2026, 11, 18, 10),
    accuracy: accuracy,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

ResidentLocation makeLocation({
  double latitude = 1.5371,
  double longitude = 103.6590,
  double accuracy = 12,
  bool lastKnown = false,
}) {
  return ResidentLocation(
    latitude: latitude,
    longitude: longitude,
    accuracyMeters: accuracy,
    capturedAt: DateTime.utc(2026, 11, 18, 10),
    isLastKnown: lastKnown,
  );
}

void seedCache() {
  SharedPreferences.setMockInitialValues({
    'resident_last_latitude': 1.4927,
    'resident_last_longitude': 103.7414,
    'resident_last_accuracy': 30.0,
    'resident_last_captured_at': DateTime.utc(
      2026,
      11,
      18,
      8,
    ).millisecondsSinceEpoch,
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeGeolocatorPlatform geo;
  late GeolocatorPlatform originalGeo;
  late ConnectivityPlatform originalConnectivity;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    originalGeo = GeolocatorPlatform.instance;
    originalConnectivity = ConnectivityPlatform.instance;

    geo = FakeGeolocatorPlatform()..currentPosition = makePosition();

    GeolocatorPlatform.instance = geo;
    ConnectivityPlatform.instance = FakeConnectivityPlatform();
  });

  tearDown(() {
    GeolocatorPlatform.instance = originalGeo;
    ConnectivityPlatform.instance = originalConnectivity;
  });

  group('Location models', () {
    test('asLastKnown preserves the fix and marks it cached', () {
      final fresh = makeLocation();
      final cached = fresh.asLastKnown();

      expect(cached.isLastKnown, isTrue);
      expect(cached.latitude, fresh.latitude);
      expect(cached.longitude, fresh.longitude);
      expect(cached.accuracyMeters, fresh.accuracyMeters);
      expect(cached.capturedAt, fresh.capturedAt);
    });

    test('LocationResult reports whether a fix exists', () {
      expect(
        const LocationResult(
          location: null,
          issue: LocationIssue.permissionDenied,
        ).hasLocation,
        isFalse,
      );

      expect(
        LocationResult(
          location: makeLocation(lastKnown: true),
          issue: LocationIssue.permissionDenied,
        ).hasLocation,
        isTrue,
      );
    });
  });

  group('LocationService', () {
    test('requests permission and captures a fresh GPS fix', () async {
      geo
        ..permission = LocationPermission.denied
        ..requestedPermission = LocationPermission.whileInUse;

      final result = await LocationService().getCurrentLocation();

      expect(geo.requestPermissionCalls, 1);
      expect(geo.currentPositionCalls, 1);
      expect(result.issue, isNull);
      expect(result.location!.isLastKnown, isFalse);
      expect(result.location!.latitude, closeTo(1.5371, 0.000001));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble('resident_last_latitude'), 1.5371);
      expect(prefs.getDouble('resident_last_longitude'), 103.6590);
    });

    test('services disabled uses cached location', () async {
      seedCache();
      geo.servicesEnabled = false;

      final result = await LocationService().getCurrentLocation();

      expect(result.issue, LocationIssue.locationServicesDisabled);
      expect(result.location!.isLastKnown, isTrue);
      expect(result.location!.latitude, closeTo(1.4927, 0.000001));
      expect(geo.currentPositionCalls, 0);
    });

    test('services disabled with no cache returns no location', () async {
      geo.servicesEnabled = false;

      final result = await LocationService().getCurrentLocation();

      expect(result.issue, LocationIssue.locationServicesDisabled);
      expect(result.hasLocation, isFalse);
    });

    test('permission denied uses cached location', () async {
      seedCache();
      geo
        ..permission = LocationPermission.denied
        ..requestedPermission = LocationPermission.denied;

      final result = await LocationService().getCurrentLocation();

      expect(result.issue, LocationIssue.permissionDenied);
      expect(result.location!.isLastKnown, isTrue);
      expect(result.location!.latitude, closeTo(1.4927, 0.000001));
      expect(geo.currentPositionCalls, 0);
    });

    test('permission denied without cache returns no location', () async {
      geo
        ..permission = LocationPermission.denied
        ..requestedPermission = LocationPermission.denied;

      final result = await LocationService().getCurrentLocation();

      expect(result.issue, LocationIssue.permissionDenied);
      expect(result.hasLocation, isFalse);
      expect(geo.currentPositionCalls, 0);
    });

    test(
      'permanent permission denial uses cache without prompting again',
      () async {
        seedCache();
        geo.permission = LocationPermission.deniedForever;

        final result = await LocationService().getCurrentLocation();

        expect(result.issue, LocationIssue.permissionDeniedForever);
        expect(result.location!.isLastKnown, isTrue);
        expect(geo.requestPermissionCalls, 0);
        expect(geo.currentPositionCalls, 0);
      },
    );

    test('GPS failure falls back to app cache', () async {
      seedCache();
      geo.currentError = TimeoutException('GPS timeout');

      final result = await LocationService().getCurrentLocation();

      expect(result.issue, LocationIssue.currentLocationUnavailable);
      expect(result.location!.isLastKnown, isTrue);
      expect(result.location!.latitude, closeTo(1.4927, 0.000001));
    });

    test('GPS failure without cache returns no location', () async {
      geo.currentError = TimeoutException('GPS timeout');

      final result = await LocationService().getCurrentLocation();

      expect(result.issue, LocationIssue.currentLocationUnavailable);
      expect(result.hasLocation, isFalse);
    });
  });

  group('GpsLocationTile', () {
    testWidgets('displays coordinates and accuracy', (tester) async {
      final service = FakeLocationService([
        LocationResult(location: makeLocation()),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: GpsLocationTile(locationService: service)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your location'), findsOneWidget);
      expect(find.text('Latitude: 1.537100'), findsOneWidget);
      expect(find.text('Longitude: 103.659000'), findsOneWidget);
      expect(find.textContaining('12 m'), findsOneWidget);
      expect(find.byTooltip('Retry location'), findsOneWidget);
      expect(service.calls, 1);
    });

    testWidgets('retry starts another location attempt', (tester) async {
      final service = FakeLocationService([
        LocationResult(location: makeLocation()),
        LocationResult(location: makeLocation(latitude: 1.55, accuracy: 8)),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: GpsLocationTile(locationService: service)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Retry location'));
      await tester.pumpAndSettle();

      expect(service.calls, 2);
      expect(find.text('Latitude: 1.550000'), findsOneWidget);
      expect(find.text('Latitude: 1.537100'), findsNothing);
    });

    testWidgets('displays cached location and failure explanation', (
      tester,
    ) async {
      final service = FakeLocationService([
        LocationResult(
          location: makeLocation(
            latitude: 1.4927,
            longitude: 103.7414,
            accuracy: 30,
            lastKnown: true,
          ),
          issue: LocationIssue.locationServicesDisabled,
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: GpsLocationTile(locationService: service)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Latitude: 1.492700'), findsOneWidget);
      expect(find.textContaining('Using last known location'), findsOneWidget);
      expect(find.textContaining('Location services are off.'), findsOneWidget);
      expect(find.text('Open settings'), findsOneWidget);
    });

    testWidgets('shows permission denial when no fix is available', (
      tester,
    ) async {
      final service = FakeLocationService([
        const LocationResult(
          location: null,
          issue: LocationIssue.permissionDenied,
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: GpsLocationTile(locationService: service)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Location permission was denied.'), findsOneWidget);
      expect(find.textContaining('Latitude:'), findsNothing);
      expect(find.byTooltip('Retry location'), findsOneWidget);
    });
  });

  group('SOS form GPS integration', () {
    testWidgets('opening SOS form automatically requests and displays GPS', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: SosFormScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(GpsLocationTile), findsOneWidget);
      expect(geo.currentPositionCalls, 1);
      expect(find.text('Latitude: 1.537100'), findsOneWidget);
      expect(find.text('Longitude: 103.659000'), findsOneWidget);
    });

    testWidgets('SOS form remains usable when permission is denied', (
      tester,
    ) async {
      geo
        ..permission = LocationPermission.denied
        ..requestedPermission = LocationPermission.denied;

      await tester.pumpWidget(const MaterialApp(home: SosFormScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(GpsLocationTile), findsOneWidget);
      expect(find.text('Location permission was denied.'), findsOneWidget);
      expect(find.byType(TextFormField).first, findsOneWidget);
    });
  });
}
