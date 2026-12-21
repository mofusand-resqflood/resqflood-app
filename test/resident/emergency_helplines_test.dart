// RQF-338 | Resident | Offline flood emergency helplines
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:resqflood_app/features/resident/profile/emergency_helplines_screen.dart';
import 'package:resqflood_app/models/emergency_helpline.dart';
import 'package:resqflood_app/services/topic_repository.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// Records what the app asks the phone to open, instead of opening a dialer.
class _FakeLauncher extends UrlLauncherPlatform
    with MockPlatformInterfaceMixin {
  _FakeLauncher({this.canOpen = true});

  final bool canOpen;
  final List<String> launched = [];

  // Only canLaunch and launchUrl are used here.
  @override
  dynamic noSuchMethod(Invocation invocation) => null;

  @override
  Future<bool> canLaunch(String url) async => canOpen;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    if (!canOpen) return false;
    launched.add(url);
    return true;
  }
}

/// Gives the screen helplines that were read from the real bundled file.
class _LoadedRepository extends TopicRepository {
  _LoadedRepository(this.helplines);

  final List<EmergencyHelpline> helplines;

  @override
  Future<List<EmergencyHelpline>> getEmergencyHelplines() async => helplines;
}

/// Reading the bundled asset needs real time, so it is done outside the
/// test's fake clock. The data is the real emergency_helplines.json.
Future<Widget> _app(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
}) async {
  final helplines = (await tester.runAsync(
    () => TopicRepository().getEmergencyHelplines(),
  ))!;
  return MaterialApp(
    locale: locale,
    supportedLocales: const [Locale('en'), Locale('ms')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: EmergencyHelplinesScreen(repository: _LoadedRepository(helplines)),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late UrlLauncherPlatform originalLauncher;
  late List<String> copied;

  setUp(() {
    originalLauncher = UrlLauncherPlatform.instance;
    copied = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });

  tearDown(() {
    UrlLauncherPlatform.instance = originalLauncher;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('RQF-338 helpline data (bundled, so it works offline)', () {
    late List<EmergencyHelpline> helplines;

    setUp(() async {
      helplines = await TopicRepository().getEmergencyHelplines();
    });

    test('lists NADMA, Bomba, APM, medical and district control', () {
      expect(helplines.map((h) => h.id), [
        'nadma',
        'bomba',
        'apm',
        'medical',
        'district_control',
      ]);
    });

    test('every entry has English and Malay text', () {
      for (final h in helplines) {
        expect(h.agencyEn, isNotEmpty, reason: h.id);
        expect(h.agencyBm, isNotEmpty, reason: h.id);
        expect(h.serviceEn, isNotEmpty, reason: h.id);
        expect(h.serviceBm, isNotEmpty, reason: h.id);
        expect(h.notesEn, isNotEmpty, reason: h.id);
        expect(h.notesBm, isNotEmpty, reason: h.id);
      }
    });

    test('every number that can be dialled is a plain phone number', () {
      final dialable = RegExp(r'^\+?\d{3,15}$');
      for (final h in helplines) {
        if (h.dialNumber.isEmpty) continue;
        expect(dialable.hasMatch(h.dialNumber), isTrue, reason: h.id);
      }
    });

    test('emergencies go to 999 and NADMA to its command centre', () {
      String phone(String id) => helplines.firstWhere((h) => h.id == id).phone;
      expect(phone('bomba'), '999');
      expect(phone('apm'), '999');
      expect(phone('medical'), '999');
      expect(phone('nadma'), '03-8064 2400');
    });

    test('the old 994 and 991 lines are not listed any more', () {
      final all = helplines.map((h) => '${h.phone} ${h.alternate}').join(' ');
      expect(all.contains('994'), isFalse);
      expect(all.contains('991'), isFalse);
    });

    test('district control has no made-up number', () {
      final district = helplines.firstWhere((h) => h.id == 'district_control');
      expect(district.dialNumber, isEmpty);
    });

    test(
      'the copy inside evacuation.json matches the helplines file',
      () async {
        final bundle = rootBundle;
        final main =
            jsonDecode(
                  await bundle.loadString(
                    'assets/topics/emergency_helplines.json',
                  ),
                )['helplines']
                as List;
        final fallback =
            jsonDecode(
                  await bundle.loadString('assets/topics/evacuation.json'),
                )['helplines']
                as List;
        expect(fallback, main);
      },
    );
  });

  group('RQF-338 helplines screen', () {
    testWidgets('shows the helplines in English with an offline notice', (
      tester,
    ) async {
      await tester.pumpWidget(await _app(tester));
      await tester.pumpAndSettle();

      expect(find.text('Flood Emergency Helplines'), findsOneWidget);
      expect(find.textContaining('Available offline'), findsOneWidget);
      expect(
        find.text('NADMA (National Disaster Management Agency)'),
        findsOneWidget,
      );
      expect(find.text('Fire and Rescue Department (Bomba)'), findsOneWidget);
      expect(find.text('Civil Defence Force (APM)'), findsOneWidget);
      expect(find.text('03-8064 2400'), findsOneWidget);
    });

    testWidgets('shows the helplines in Bahasa Melayu', (tester) async {
      await tester.pumpWidget(await _app(tester, locale: const Locale('ms')));
      await tester.pumpAndSettle();

      expect(find.text('Talian Bantuan Banjir'), findsOneWidget);
      expect(find.textContaining('Tersedia luar talian'), findsOneWidget);
      expect(
        find.text('NADMA (Agensi Pengurusan Bencana Negara)'),
        findsOneWidget,
      );
      expect(find.text('Salin'), findsWidgets);
    });

    testWidgets('tapping a number opens the dialer with that number', (
      tester,
    ) async {
      final launcher = _FakeLauncher();
      UrlLauncherPlatform.instance = launcher;
      await tester.pumpWidget(await _app(tester));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('helpline_dial_nadma')));
      await tester.tap(find.byKey(const Key('helpline_dial_nadma')));
      await tester.pumpAndSettle();

      expect(launcher.launched, ['tel:+60380642400']);

      await tester.ensureVisible(find.byKey(const Key('helpline_dial_bomba')));
      await tester.tap(find.byKey(const Key('helpline_dial_bomba')));
      await tester.pumpAndSettle();

      expect(launcher.launched.last, 'tel:999');
    });

    testWidgets('copies the number when the dialer cannot open', (
      tester,
    ) async {
      UrlLauncherPlatform.instance = _FakeLauncher(canOpen: false);
      await tester.pumpWidget(await _app(tester));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('helpline_dial_nadma')));
      await tester.tap(find.byKey(const Key('helpline_dial_nadma')));
      await tester.pumpAndSettle();

      expect(copied, ['03-8064 2400']);
      expect(find.textContaining('Copied 03-8064 2400'), findsOneWidget);
    });

    testWidgets('the Copy button copies the number', (tester) async {
      await tester.pumpWidget(await _app(tester));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('helpline_copy_nadma')));
      await tester.tap(find.byKey(const Key('helpline_copy_nadma')));
      await tester.pumpAndSettle();

      expect(copied, ['03-8064 2400']);
    });

    testWidgets('the district entry has no dial or copy button', (
      tester,
    ) async {
      await tester.pumpWidget(await _app(tester));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('helpline_dial_district_control')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('helpline_copy_district_control')),
        findsNothing,
      );
      await tester.scrollUntilVisible(
        find.textContaining('The number is different in each district'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.textContaining('The number is different in each district'),
        findsOneWidget,
      );
    });
  });
}
