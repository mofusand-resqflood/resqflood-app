import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/services/location_service.dart';
import 'package:resqflood_app/services/share_link_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeLocationService extends LocationService {
  _FakeLocationService(this.result);

  final LocationResult result;
  int calls = 0;

  @override
  Future<LocationResult> getCurrentLocation({
    bool requestPermission = true,
  }) async {
    calls++;
    return result;
  }
}

ResidentLocation _location({bool isLastKnown = false}) {
  return ResidentLocation(
    latitude: 1.559,
    longitude: 103.638,
    accuracyMeters: 12.4,
    capturedAt: DateTime(2026, 12, 10, 8, 5),
    isLastKnown: isLastKnown,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ShareLinkService.buildMapLink', () {
    test('builds a Google Maps link with 6 decimals', () {
      final link = ShareLinkService.buildMapLink(1.5591234567, 103.6381);

      expect(
        link.toString(),
        'https://www.google.com/maps/search/?api=1&query=1.559123,103.638100',
      );
    });

    test('rejects invalid coordinates', () {
      expect(() => ShareLinkService.buildMapLink(91, 0), throwsArgumentError);
      expect(() => ShareLinkService.buildMapLink(0, 0), throwsArgumentError);
      expect(
        () => ShareLinkService.buildMapLink(double.nan, 103),
        throwsArgumentError,
      );
    });
  });

  group('Location Sharing setting', () {
    test('defaults to ON when never set', () async {
      SharedPreferences.setMockInitialValues({});

      final service = ShareLinkService(
        locationService: _FakeLocationService(
          LocationResult(location: _location()),
        ),
      );

      expect(await service.isLocationSharingEnabled(), isTrue);
    });

    test('when OFF, no location is read and no link is made', () async {
      SharedPreferences.setMockInitialValues({
        ShareLinkService.locationSharingKey: false,
      });

      final fake = _FakeLocationService(LocationResult(location: _location()));
      final service = ShareLinkService(locationService: fake);

      final result = await service.createShareLink(
        fallbackLatitude: 1.5,
        fallbackLongitude: 103.6,
      );

      expect(result.isSuccess, isFalse);
      expect(result.issue, ShareLinkIssue.sharingDisabled);
      expect(result.message, isNull);
      expect(fake.calls, 0);
    });
  });

  group('ShareLinkService.createShareLink', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        ShareLinkService.locationSharingKey: true,
      });
    });

    test('uses current GPS location', () async {
      final service = ShareLinkService(
        locationService: _FakeLocationService(
          LocationResult(location: _location()),
        ),
      );

      final result = await service.createShareLink(
        requestStatusLabel: 'Team on the way',
      );

      expect(result.isSuccess, isTrue);
      expect(result.source, ShareLocationSource.currentGps);
      expect(result.message, contains('My current location:'));
      expect(
        result.message,
        contains(
          'https://www.google.com/maps/search/?api=1&query=1.559000,103.638000',
        ),
      );
      expect(result.message, contains('Accuracy: about 12 m'));
      expect(
        result.message,
        contains('Rescue request status: Team on the way'),
      );
    });

    test('labels a last known location', () async {
      final service = ShareLinkService(
        locationService: _FakeLocationService(
          LocationResult(
            location: _location(isLastKnown: true),
            issue: LocationIssue.currentLocationUnavailable,
          ),
        ),
      );

      final result = await service.createShareLink();

      expect(result.source, ShareLocationSource.lastKnown);
      expect(result.message, contains('My last known location:'));
    });

    test('falls back to the SOS request location', () async {
      final service = ShareLinkService(
        locationService: _FakeLocationService(
          const LocationResult(
            location: null,
            issue: LocationIssue.permissionDenied,
          ),
        ),
      );

      final result = await service.createShareLink(
        fallbackLatitude: 1.5,
        fallbackLongitude: 103.6,
      );

      expect(result.isSuccess, isTrue);
      expect(result.source, ShareLocationSource.sosRequest);
      expect(
        result.message,
        contains('My location when I sent my SOS request:'),
      );
    });

    test('fails when no location exists', () async {
      final service = ShareLinkService(
        locationService: _FakeLocationService(
          const LocationResult(
            location: null,
            issue: LocationIssue.permissionDenied,
          ),
        ),
      );

      final result = await service.createShareLink();

      expect(result.isSuccess, isFalse);
      expect(result.issue, ShareLinkIssue.locationUnavailable);
    });
  });
}
