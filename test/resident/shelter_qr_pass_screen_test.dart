// ResQFlood | Resident | Testing
//
// RQF-321: the personal Shelter QR pass shows a QR with the resident's name
// and household size, is kept on the phone for offline use, and keeps the
// existing one-time SOS pass working.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:resqflood_app/features/resident/tracking/shelter_qr_pass_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _userId = 'resident-1';
final _token = 'a1' * 32; // 64 characters, like the server token
const _cacheKey = 'rqf321.resident_shelter_qr.$_userId';

Map<String, dynamic> _pass({
  String? token,
  String name = 'Siti Aminah',
  int people = 4,
}) => {'token': token ?? _token, 'full_name': name, 'people_count': people};

Future<void> _open(
  WidgetTester tester, {
  Future<Map<String, dynamic>> Function()? fetch,
  String? userId = _userId,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: ShelterQrPassScreen(fetchPass: fetch, currentUserId: () => userId),
    ),
  );
  await tester.pumpAndSettle();
}

/// The QR widget is keyed by the token it shows.
Finder _qrFor(String token) => find.byWidgetPredicate(
  (widget) => widget is QrImageView && widget.key == ValueKey(token),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('RQF-321 personal shelter QR pass', () {
    testWidgets('shows the QR with name and household size', (tester) async {
      await _open(tester, fetch: () async => _pass());

      expect(find.text('Personal Shelter Pass'), findsOneWidget);
      expect(_qrFor(_token), findsOneWidget);
      expect(find.text('Siti Aminah'), findsOneWidget);
      expect(find.text('Household size: 4'), findsOneWidget);
      expect(find.textContaining('Offline cached pass'), findsNothing);
    });

    testWidgets('shows a loading message while the pass is prepared', (
      tester,
    ) async {
      var finish = () {};
      await tester.pumpWidget(
        MaterialApp(
          home: ShelterQrPassScreen(
            fetchPass: () {
              final done = Future<Map<String, dynamic>>.delayed(
                const Duration(seconds: 1),
                _pass,
              );
              finish = () {};
              return done;
            },
            currentUserId: () => _userId,
          ),
        ),
      );
      await tester.pump();

      expect(
        find.text('Preparing your personal shelter pass...'),
        findsOneWidget,
      );
      expect(find.byType(QrImageView), findsNothing);
      finish();
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
    });

    testWidgets('keeps a copy on the phone for offline use', (tester) async {
      await _open(tester, fetch: () async => _pass());

      final prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(prefs.getString(_cacheKey)!) as Map;
      expect(saved['token'], _token);
      expect(saved['full_name'], 'Siti Aminah');
      expect(saved['people_count'], 4);
    });

    testWidgets('opens the saved pass when there is no connection', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({_cacheKey: jsonEncode(_pass())});

      await _open(tester, fetch: () async => throw Exception('no network'));

      expect(_qrFor(_token), findsOneWidget);
      expect(find.text('Siti Aminah'), findsOneWidget);
      expect(find.text('Household size: 4'), findsOneWidget);
      expect(find.textContaining('Offline cached pass'), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off), findsOneWidget);
    });

    testWidgets('shows a message and Try again when there is no saved pass', (
      tester,
    ) async {
      await _open(tester, fetch: () async => throw Exception('no network'));

      expect(
        find.text('Your personal shelter pass is unavailable.'),
        findsOneWidget,
      );
      expect(find.byType(QrImageView), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('Try again loads the pass once the connection is back', (
      tester,
    ) async {
      var online = false;
      await _open(
        tester,
        fetch: () async {
          if (!online) throw Exception('no network');
          return _pass();
        },
      );
      expect(find.byType(QrImageView), findsNothing);

      online = true;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(_qrFor(_token), findsOneWidget);
      expect(find.textContaining('Offline cached pass'), findsNothing);
    });

    testWidgets('Refresh pass asks the server again', (tester) async {
      var calls = 0;
      await _open(
        tester,
        fetch: () async {
          calls++;
          return _pass(people: calls);
        },
      );
      expect(find.text('Household size: 1'), findsOneWidget);

      await tester.tap(find.text('Refresh pass'));
      await tester.pumpAndSettle();

      expect(calls, 2);
      expect(find.text('Household size: 2'), findsOneWidget);
    });

    testWidgets('does not show a pass with a badly formed token', (
      tester,
    ) async {
      await _open(tester, fetch: () async => _pass(token: 'too-short'));

      expect(find.byType(QrImageView), findsNothing);
      expect(
        find.text('Your personal shelter pass is unavailable.'),
        findsOneWidget,
      );
    });

    testWidgets('ignores a damaged saved pass', (tester) async {
      SharedPreferences.setMockInitialValues({
        _cacheKey: jsonEncode(_pass(token: 'too-short')),
      });

      await _open(tester, fetch: () async => throw Exception('no network'));

      expect(find.byType(QrImageView), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('never shows the saved pass of another resident', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'rqf321.resident_shelter_qr.someone-else': jsonEncode(_pass()),
      });

      await _open(tester, fetch: () async => throw Exception('no network'));

      expect(find.byType(QrImageView), findsNothing);
    });

    testWidgets('asks a signed-out user to sign in', (tester) async {
      var asked = false;
      await _open(
        tester,
        userId: null,
        fetch: () async {
          asked = true;
          return _pass();
        },
      );

      expect(find.textContaining('Please sign in'), findsOneWidget);
      expect(asked, isFalse);
      expect(find.byType(QrImageView), findsNothing);
    });

    testWidgets('the one-time SOS pass still shows its own QR', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    settings: const RouteSettings(arguments: 'sos-token-123'),
                    builder: (_) => ShelterQrPassScreen(
                      fetchPass: () async =>
                          throw StateError('must not be called'),
                      currentUserId: () => _userId,
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('You have confirmed your arrival'), findsOneWidget);
      expect(_qrFor('sos-token-123'), findsOneWidget);
      expect(find.text('Personal Shelter Pass'), findsNothing);
    });
  });
}
