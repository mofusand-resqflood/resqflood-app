// ResQFlood | Shelter Manager | Testing: household QR at check-in (RQF-430)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/checkin/shelter_checkin_sheet.dart';
import 'package:resqflood_app/features/shelter/checkin/widgets/household_result_card.dart';
import 'package:resqflood_app/features/shelter/checkin/widgets/qr_scanner_view.dart';
import 'package:resqflood_app/models/household.dart';
import 'package:resqflood_app/models/shelter.dart';
import 'package:resqflood_app/services/household_service.dart';
import 'package:resqflood_app/services/occupancy_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The same 5 households as supabase/seed_household_codes.sql.
const _samples = [
  Household(
    code: 'HH-8402',
    peopleCount: 6,
    residentName: 'RQF-430 Sample 1',
    elderly: 1,
    adults: 2,
    children: 2,
    infants: 1,
    medicalNotes: 'Diabetic, needs insulin',
  ),
  Household(
    code: 'HH-1157',
    peopleCount: 2,
    residentName: 'RQF-430 Sample 2',
    adults: 2,
  ),
  Household(
    code: 'HH-3926',
    peopleCount: 2,
    residentName: 'RQF-430 Sample 3',
    elderly: 2,
    disabled: 1,
    medicalNotes: 'High blood pressure',
    mobilityNotes: 'Uses a wheelchair',
  ),
  Household(
    code: 'HH-5073',
    peopleCount: 3,
    residentName: 'RQF-430 Sample 4',
    adults: 1,
    infants: 2,
    medicalNotes: 'Baby formula needed',
  ),
  Household(
    code: 'HH-9418',
    peopleCount: 5,
    residentName: 'RQF-430 Sample 5',
    adults: 4,
    children: 1,
    disabled: 1,
    mobilityNotes: 'Needs help on stairs',
  ),
];

class _FakeHouseholdService extends HouseholdService {
  final List<String> pending = [];
  bool offline = false;

  @override
  Future<Household> findByCode(String code) async {
    if (offline) throw Exception('Failed host lookup');
    return _samples.firstWhere(
      (household) => household.code == code,
      orElse: () =>
          throw PostgrestException(message: 'No household was found for $code'),
    );
  }

  @override
  Future<void> savePendingScan(String code) async => pending.add(code);

  @override
  Future<List<String>> getPendingScans() async => [...pending];

  @override
  Future<void> removePendingScan(String code) async => pending.remove(code);
}

class _FakeOccupancyService extends OccupancyService {
  final List<String> checkedIn = [];

  @override
  Stream<Shelter?> watchMyShelter() => Stream.value(null);

  @override
  Future<OccupancyChange> checkIn(String householdCode) async {
    checkedIn.add(householdCode);
    return const OccupancyChange(
      peopleCount: 6,
      currentOccupancy: 6,
      capacity: 100,
      status: 'open',
    );
  }
}

/// Pretends to be the phone camera, and records what the app asks it to do.
class _FakeCamera {
  static const _methods = MethodChannel(
    'dev.steenbakker.mobile_scanner/scanner/method',
  );

  final List<String> calls = [];
  final List<Object?> facings = [];
  MockStreamHandlerEventSink? _events;

  /// Puts a QR with this text in front of the camera.
  void show(String text) => _events!.success({
    'name': 'barcode',
    'data': [
      {'rawValue': text},
    ],
  });

  int count(String method) => calls.where((call) => call == method).length;

  void install(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_methods, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'state':
          return 1; // Permission allowed.
        case 'start':
          facings.add((call.arguments as Map)['facing']);
          return <String, Object?>{
            'textureId': 1,
            'size': {'width': 100.0, 'height': 100.0},
            'currentTorchState': 0,
            'numberOfCameras': 2,
            'cameraDirection': (call.arguments as Map)['facing'],
            'handlesCropAndRotation': true,
            'naturalDeviceOrientation': 'PORTRAIT_UP',
            'initialDeviceOrientation': 'PORTRAIT_UP',
            'sensorOrientation': 90,
          };
      }
      return null;
    });
    messenger.setMockStreamHandler(
      const EventChannel('dev.steenbakker.mobile_scanner/scanner/event'),
      MockStreamHandler.inline(
        onListen: (_, events) {
          _events = events;
        },
      ),
    );
    messenger.setMockStreamHandler(
      const EventChannel(
        'dev.steenbakker.mobile_scanner/scanner/deviceOrientation',
      ),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
    addTearDown(() => messenger.setMockMethodCallHandler(_methods, null));
  }
}

Future<void> _openSheet(
  WidgetTester tester,
  _FakeHouseholdService service, [
  _FakeOccupancyService? occupancy,
]) async {
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: ShelterCheckinSheet(
        householdService: service,
        occupancyService: occupancy ?? _FakeOccupancyService(),
      ),
    ),
  );
  await tester.pump();
}

/// Does what the camera does when it reads a QR.
Future<void> _scan(WidgetTester tester, String code) async {
  await tester
      .widget<QrScannerView>(find.byType(QrScannerView))
      .onScanned(code);
  await tester.pump();
}

String _count(WidgetTester tester, String group) =>
    tester.widget<Text>(find.byKey(Key('household_count_$group'))).data!;

void main() {
  group('RQF-430 household code', () {
    test('accepts household IDs only', () {
      expect(Household.parseCode('HH-8402'), 'HH-8402');
      expect(Household.parseCode(' hh-840212 '), 'HH-840212');
      for (final value in [
        null,
        '',
        'HH-84',
        'HH-ABCD',
        'HH-8402 Siti Aminah',
        'https://example.com/HH-8402',
        'a1' * 32, // The old RQF-321 token.
      ]) {
        expect(Household.parseCode(value), isNull, reason: '$value');
      }
    });

    test('reads the lookup result', () {
      final household = Household.fromJson({
        'household_code': 'HH-8402',
        'full_name': 'Siti Aminah',
        'people_count': 6,
        'elderly': 1,
        'adults': 2,
        'children': 2,
        'infants': 1,
        'disabled': 0,
        'medical_notes': ' Diabetic ',
        'mobility_notes': '',
        'already_checked_in': true,
      });

      expect(household.residentName, 'Siti Aminah');
      expect(household.peopleCount, 6);
      expect(household.infants, 1);
      expect(household.medicalNotes, 'Diabetic');
      expect(household.hasAlerts, isTrue);
      expect(household.alreadyCheckedIn, isTrue);
    });
  });

  group('RQF-430 scanner', () {
    Widget scanner({
      bool visible = true,
      Future<void> Function(String)? onScanned,
    }) => MaterialApp(
      home: Scaffold(
        body: IndexedStack(
          index: visible ? 0 : 1,
          children: [
            QrScannerView(onScanned: onScanned ?? (_) async {}),
            const SizedBox(),
          ],
        ),
      ),
    );

    testWidgets('flashlight and camera switch control the camera', (
      tester,
    ) async {
      final camera = _FakeCamera()..install(tester);
      await tester.pumpWidget(scanner());
      await tester.pump();
      await tester.pump();

      await tester.tap(find.byKey(const Key('scanner_flashlight_button')));
      await tester.pump();
      expect(camera.count('toggleTorch'), 1);

      await tester.tap(find.byKey(const Key('scanner_switch_camera_button')));
      await tester.pump();
      await tester.pump();
      expect(camera.facings, hasLength(2));
      expect(camera.facings.first, isNot(camera.facings.last));

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });

    testWidgets('reads a household QR once and refuses other QR codes', (
      tester,
    ) async {
      final camera = _FakeCamera()..install(tester);
      final scanned = <String>[];
      await tester.pumpWidget(
        scanner(onScanned: (code) async => scanned.add(code)),
      );
      await tester.pump();
      await tester.pump();

      Future<void> show(String text) async {
        camera.show(text);
        await tester.pump();
        await tester.pump();
      }

      await show('https://example.com');
      expect(scanned, isEmpty);
      expect(find.text('This is not a household QR pass'), findsOneWidget);

      await show('HH-8402');
      await show('HH-8402');
      expect(scanned, ['HH-8402']);
      expect(find.text('This is not a household QR pass'), findsNothing);

      await show('HH-1157');
      expect(scanned, ['HH-8402', 'HH-1157']);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });

    testWidgets('camera is off while another tab is open', (tester) async {
      final camera = _FakeCamera()..install(tester);
      await tester.pumpWidget(scanner(visible: false));
      await tester.pump();
      expect(camera.count('start'), 0);

      await tester.pumpWidget(scanner());
      await tester.pump();
      await tester.pump();
      expect(camera.count('start'), 1);

      final stopsBefore = camera.count('stop');
      await tester.pumpWidget(scanner(visible: false));
      await tester.pump();
      expect(camera.count('stop'), greaterThan(stopsBefore));
    });
  });

  group('RQF-430 check-in with 5 sample codes', () {
    for (final sample in _samples) {
      testWidgets('${sample.code} shows name, members, groups and alerts', (
        tester,
      ) async {
        await _openSheet(tester, _FakeHouseholdService());
        await _scan(tester, sample.code);

        expect(find.text(sample.code), findsOneWidget);
        expect(find.text(sample.residentName), findsOneWidget);
        expect(
          find.text('Number of members: ${sample.peopleCount}'),
          findsOneWidget,
        );
        expect(_count(tester, 'elderly'), '${sample.elderly}');
        expect(_count(tester, 'adults'), '${sample.adults}');
        expect(_count(tester, 'children'), '${sample.children}');
        expect(_count(tester, 'infants'), '${sample.infants}');

        expect(
          find.byKey(const Key('household_alerts')),
          sample.hasAlerts ? findsOneWidget : findsNothing,
        );
        for (final note in [sample.medicalNotes, sample.mobilityNotes]) {
          if (note.isNotEmpty) {
            expect(find.textContaining(note), findsOneWidget);
          }
        }
      });
    }

    testWidgets('confirms the check-in, then scans the next household', (
      tester,
    ) async {
      final service = _FakeHouseholdService();
      final occupancy = _FakeOccupancyService();
      await _openSheet(tester, service, occupancy);
      await _scan(tester, 'HH-8402');

      await tester.tap(find.byKey(const Key('check_in_button')));
      await tester.pump();
      await tester.pump();

      expect(occupancy.checkedIn, ['HH-8402']);
      expect(
        find.textContaining(
          'Check-in completed successfully. Household ID: HH-8402',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Scan next household'));
      await tester.pump();
      expect(find.byType(QrScannerView), findsOneWidget);
    });

    testWidgets('shows a clear message for an unknown code', (tester) async {
      final service = _FakeHouseholdService();
      await _openSheet(tester, service);
      await _scan(tester, 'HH-0000');

      expect(
        find.text(
          'Household lookup failed: No household was found for HH-0000',
        ),
        findsOneWidget,
      );
      expect(find.byType(HouseholdResultCard), findsNothing);
      expect(find.byType(QrScannerView), findsOneWidget);
      expect(service.pending, isEmpty);
    });

    testWidgets('saves the code when offline and retries it later', (
      tester,
    ) async {
      final service = _FakeHouseholdService()..offline = true;
      await _openSheet(tester, service);
      await _scan(tester, 'HH-8402');

      expect(service.pending, ['HH-8402']);
      expect(find.text('1 pending scan(s)'), findsOneWidget);

      service.offline = false;
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(HouseholdResultCard), findsOneWidget);
    });

    testWidgets('does not allow a second check-in', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: HouseholdResultCard(
              household: Household(
                code: 'HH-8402',
                peopleCount: 1,
                adults: 1,
                alreadyCheckedIn: true,
              ),
            ),
          ),
        ),
      );

      expect(find.textContaining('already checked in'), findsOneWidget);
      expect(find.text('Name not provided'), findsOneWidget);
    });
  });
}
