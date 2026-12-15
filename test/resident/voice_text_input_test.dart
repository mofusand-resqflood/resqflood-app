import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/sos/widgets/voice_text_input.dart';

// RQF-308: voice or text input. The speech plugin is replaced by a fake
// platform channel, so these tests prove the widget logic. They do NOT prove
// the real microphone and Android speech service: test that on a phone.
const _channelName = 'plugin.csdcorp.com/speech_to_text';
const _channel = MethodChannel(_channelName);

class _FakeSpeech {
  bool permission = true;
  final List<Map<dynamic, dynamic>> listenCalls = [];
  int stopCalls = 0;

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          switch (call.method) {
            case 'has_permission':
              return permission;
            case 'initialize':
              return true;
            case 'listen':
              listenCalls.add(call.arguments as Map<dynamic, dynamic>);
              return true;
            case 'stop':
              stopCalls++;
              return null;
            case 'cancel':
              return null;
            case 'locales':
              return <String>['ms_MY:Bahasa Melayu', 'en_US:English'];
          }
          return null;
        });
  }

  void uninstall() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  }

  /// Sends a callback from the "platform" to the plugin.
  Future<void> send(String method, Object? arguments) async {
    final data = const StandardMethodCodec().encodeMethodCall(
      MethodCall(method, arguments),
    );
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(_channelName, data, (_) {});
  }

  Future<void> say(String words, {required bool finalResult}) => send(
    'textRecognition',
    jsonEncode({
      'alternates': [
        {'recognizedWords': words, 'confidence': 0.9},
      ],
      // 0 = partial result, 2 = final result.
      'resultType': finalResult ? 2 : 0,
    }),
  );
}

Widget _app(
  TextEditingController controller, {
  ValueChanged<String>? onChanged,
}) {
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: VoiceTextInput(controller: controller, onChanged: onChanged),
      ),
    ),
  );
}

/// Same as testWidgets, but removes the widget and waits at the end. The
/// speech plugin starts a 2 second timer when the widget stops listening.
void voiceTest(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeSpeech speech;

  setUp(() {
    speech = _FakeSpeech()..install();
  });

  tearDown(() => speech.uninstall());

  voiceTest('the text box can be typed in and edited', (tester) async {
    final controller = TextEditingController();
    final changes = <String>[];
    await tester.pumpWidget(_app(controller, onChanged: changes.add));

    await tester.enterText(
      find.byKey(const Key('sos_voice_text_field')),
      'Air naik di rumah',
    );

    expect(controller.text, 'Air naik di rumah');
    expect(changes.last, 'Air naik di rumah');
  });

  voiceTest('BM is the default language and EN can be selected', (
    tester,
  ) async {
    final controller = TextEditingController();
    await tester.pumpWidget(_app(controller));

    ChoiceChip chip(String key) =>
        tester.widget<ChoiceChip>(find.byKey(Key(key)));
    expect(chip('locale_bm_chip').selected, isTrue);
    expect(chip('locale_en_chip').selected, isFalse);

    await tester.tap(find.byKey(const Key('locale_en_chip')));
    await tester.pump();

    expect(chip('locale_bm_chip').selected, isFalse);
    expect(chip('locale_en_chip').selected, isTrue);
  });

  voiceTest('mic starts listening in BM by default', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(_app(controller));

    await tester.tap(find.byKey(const Key('sos_mic_button')));
    await tester.pump();
    await tester.pump();

    expect(speech.listenCalls, hasLength(1));
    expect(speech.listenCalls.single['localeId'], 'ms_MY');
    expect(find.byKey(const Key('live_transcript_banner')), findsOneWidget);
    expect(find.text('Listening... speak now'), findsOneWidget);
  });

  voiceTest('mic listens in EN after the EN chip is chosen', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(_app(controller));

    await tester.tap(find.byKey(const Key('locale_en_chip')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('sos_mic_button')));
    await tester.pump();
    await tester.pump();

    expect(speech.listenCalls.single['localeId'], 'en_US');
  });

  const sentences = <(String, String)>[
    ('ms_MY', 'Air sudah naik setinggi lutut di rumah saya'),
    ('ms_MY', 'Ada warga emas yang tidak boleh berjalan'),
    ('ms_MY', 'Tolong hantar bot ke Taman Sri Muda'),
    ('en_US', 'My family is stuck on the second floor'),
    ('en_US', 'We need drinking water and medicine'),
  ];

  for (var i = 0; i < sentences.length; i++) {
    final (locale, words) = sentences[i];

    voiceTest('spoken sentence ${i + 1} ($locale) fills the text box', (
      tester,
    ) async {
      final controller = TextEditingController();
      await tester.pumpWidget(_app(controller));
      if (locale == 'en_US') {
        await tester.tap(find.byKey(const Key('locale_en_chip')));
        await tester.pump();
      }

      await tester.tap(find.byKey(const Key('sos_mic_button')));
      await tester.pump();
      await tester.pump();
      await speech.send('notifyStatus', 'listening');

      // Live transcript while speaking.
      await speech.say(words.split(' ').take(3).join(' '), finalResult: false);
      await tester.pump();
      expect(find.textContaining('Live:'), findsOneWidget);

      await speech.say(words, finalResult: true);
      await tester.pump();

      expect(controller.text, words);
      expect(speech.listenCalls.last['localeId'], locale);
      expect(find.byKey(const Key('live_transcript_banner')), findsNothing);

      // The user can still edit the filled text.
      await tester.enterText(
        find.byKey(const Key('sos_voice_text_field')),
        '$words, edited',
      );
      expect(controller.text, '$words, edited');
    });
  }

  voiceTest('speech is added after text that was already typed', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'Rumah no 5');
    await tester.pumpWidget(_app(controller));

    await tester.tap(find.byKey(const Key('sos_mic_button')));
    await tester.pump();
    await tester.pump();
    await speech.send('notifyStatus', 'listening');
    await speech.say('air makin naik', finalResult: true);
    await tester.pump();

    expect(controller.text, 'Rumah no 5 air makin naik');
  });

  voiceTest('denied microphone permission shows a message, text still works', (
    tester,
  ) async {
    speech.permission = false;
    final controller = TextEditingController();
    await tester.pumpWidget(_app(controller));

    await tester.tap(find.byKey(const Key('sos_mic_button')));
    await tester.pump();
    await tester.pump();

    expect(speech.listenCalls, isEmpty);
    expect(find.textContaining('Microphone permission denied'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('sos_voice_text_field')),
      'typed instead',
    );
    expect(controller.text, 'typed instead');
  });

  voiceTest('a permission error while listening is explained', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(_app(controller));

    await tester.tap(find.byKey(const Key('sos_mic_button')));
    await tester.pump();
    await tester.pump();
    await speech.send('notifyStatus', 'listening');
    await speech.send(
      'notifyError',
      jsonEncode({'errorMsg': 'error_permission', 'permanent': true}),
    );
    await tester.pump();

    expect(find.textContaining('Microphone permission denied'), findsOneWidget);
    expect(find.byKey(const Key('live_transcript_banner')), findsNothing);
  });

  voiceTest('no speech detected is explained', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(_app(controller));

    await tester.tap(find.byKey(const Key('sos_mic_button')));
    await tester.pump();
    await tester.pump();
    await speech.send('notifyStatus', 'listening');
    await speech.send(
      'notifyError',
      jsonEncode({'errorMsg': 'error_no_match', 'permanent': true}),
    );
    await tester.pump();

    expect(find.textContaining('No speech detected'), findsOneWidget);
    expect(controller.text, isEmpty);
  });

  voiceTest('a second SOS form still gets speech errors', (tester) async {
    // First form: use the mic so the plugin is initialised, then close it.
    final first = TextEditingController();
    await tester.pumpWidget(_app(first));
    await tester.tap(find.byKey(const Key('sos_mic_button')));
    await tester.pump();
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));

    // Second form (new widget): an error must reach it.
    final second = TextEditingController();
    await tester.pumpWidget(_app(second));
    await tester.tap(find.byKey(const Key('sos_mic_button')));
    await tester.pump();
    await tester.pump();
    await speech.send('notifyStatus', 'listening');
    await speech.send(
      'notifyError',
      jsonEncode({'errorMsg': 'error_no_match', 'permanent': true}),
    );
    await tester.pump();

    expect(find.textContaining('No speech detected'), findsOneWidget);
  });
}
