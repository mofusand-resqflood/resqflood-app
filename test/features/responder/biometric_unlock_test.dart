import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:resqflood_app/features/responder/auth/biometric_unlock_screen.dart';
import 'package:resqflood_app/features/responder/shell/profile_sheet.dart';
import 'package:resqflood_app/services/biometric_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeBiometricService extends BiometricService {
  _FakeBiometricService({
    this.supported = true,
    this.enabled = false,
    this.savedSession,
    this.unlockResult,
    this.toggleResult,
  });

  bool supported;
  bool enabled;
  SavedResponderSession? savedSession;
  Session? unlockResult;
  bool? toggleResult;

  int unlockCalls = 0;
  bool cleared = false;

  @override
  Future<bool> isDeviceSupported() async => supported;

  @override
  Future<List<BiometricType>> getAvailableBiometrics() async =>
      supported ? const [BiometricType.fingerprint] : const [];

  @override
  Future<bool> isBiometricEnabled() async => enabled;

  @override
  Future<SavedResponderSession?> readSavedSession() async => savedSession;

  @override
  Future<bool> setBiometricEnabled(
      bool nextValue, {
        String? stationId,
        String? memberId,
        String? fullName,
      }) async {
    if (!nextValue) {
      enabled = false;
      cleared = true;
      return false;
    }
    if (!supported) return false;
    enabled = toggleResult ?? true;
    return enabled;
  }

  @override
  Future<Session?> unlockSavedSession() async {
    unlockCalls++;
    return unlockResult;
  }

  @override
  Future<void> clearBiometricData() async {
    enabled = false;
    savedSession = null;
    cleared = true;
  }
}

void main() {
  group('RQF-356 Biometric Unlock & Profile Toggle', () {
    testWidgets(
      'BiometricUnlockScreen displays saved responder details and triggers PIN fallback',
          (tester) async {
        var fellBackToPin = false;
        final fakeService = _FakeBiometricService(
          savedSession: const SavedResponderSession(
            userId: 'user-123',
            refreshToken: 'refresh-token-abc',
            stationId: 'STN-04',
            memberId: 'MEM-88',
            fullName: 'Aina Zulkifli',
          ),
          unlockResult: null,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BiometricUnlockScreen(
              biometricService: fakeService,
              autoPrompt: false,
              onFallbackToPin: () => fellBackToPin = true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Quick Biometric Unlock'), findsOneWidget);
        expect(find.text('Aina Zulkifli'), findsOneWidget);
        expect(find.textContaining('Station STN-04'), findsOneWidget);

        await tester.tap(find.text('Unlock with Fingerprint'));
        await tester.pumpAndSettle();

        expect(fakeService.unlockCalls, 1);
        expect(
          find.textContaining('Biometric verification was not completed'),
          findsOneWidget,
        );

        await tester.tap(find.text('Use 6-Digit PIN Instead'));
        await tester.pumpAndSettle();

        expect(fellBackToPin, isTrue);
      },
    );

    testWidgets(
      'ProfileSheet toggles Biometric Unlock switch on and off when supported',
          (tester) async {
        final fakeService = _FakeBiometricService(
          supported: true,
          enabled: false,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ProfileSheet(
                biometricService: fakeService,
                stationId: 'STN-04',
                memberId: 'MEM-88',
                fullName: 'Aina Zulkifli',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final switchFinder = find.byKey(const Key('biometric_unlock_switch'));
        expect(switchFinder, findsOneWidget);

        // Turn biometric unlock ON
        await tester.tap(switchFinder);
        await tester.pumpAndSettle();
        expect(fakeService.enabled, isTrue);

        // Turn biometric unlock OFF
        await tester.tap(switchFinder);
        await tester.pumpAndSettle();
        expect(fakeService.enabled, isFalse);
        expect(fakeService.cleared, isTrue);
      },
    );

    testWidgets(
      'ProfileSheet disables Biometric Unlock switch when hardware is unsupported',
          (tester) async {
        final fakeService = _FakeBiometricService(
          supported: false,
          enabled: false,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ProfileSheet(biometricService: fakeService),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Biometric authentication is not set up on this device'),
          findsOneWidget,
        );
      },
    );
  });
}