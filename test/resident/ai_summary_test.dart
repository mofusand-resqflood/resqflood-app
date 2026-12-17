// RQF-311: AI summary and auto-filled details before sending.
import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/sos/widgets/ai_summary_card.dart';
import 'package:resqflood_app/services/ai_service.dart';

class _OfflineConnectivity extends ConnectivityPlatform {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [
    ConnectivityResult.none,
  ];

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream<List<ConnectivityResult>>.empty();
}

/// 10 sample sentences (5 BM, 5 EN) with the answer the Edge Function should
/// give. The model output is simulated here, because the real call needs the
/// Gemini key; this checks that the app handles each answer correctly.
const _samples = <Map<String, Object>>[
  {
    'text': 'Air masuk rumah, kami 4 orang perlu keluar',
    'people': 4,
    'help': 'Evacuation',
  },
  {
    'text': 'Nenek saya tidak boleh berjalan, 2 orang',
    'people': 2,
    'help': 'Walking Support',
  },
  {
    'text': 'Air sudah paras lutut dalam rumah, 5 orang',
    'people': 5,
    'help': 'Water Inside House',
  },
  {
    'text': 'Tolong, saya seorang diri, perlu pindah',
    'people': 1,
    'help': 'Evacuation',
  },
  {
    'text': 'Bapa kerusi roda, kami 3 orang',
    'people': 3,
    'help': 'Walking Support',
  },
  {
    'text': 'Water is inside our house, 6 of us',
    'people': 6,
    'help': 'Water Inside House',
  },
  {
    'text': 'We need to evacuate, 2 adults and 1 child',
    'people': 3,
    'help': 'Evacuation',
  },
  {
    'text': 'My father cannot walk, we are 2',
    'people': 2,
    'help': 'Walking Support',
  },
  {
    'text': 'Flood is rising, 8 people on the roof',
    'people': 8,
    'help': 'Evacuation',
  },
  {
    'text': 'Knee-deep water in the living room, family of 4',
    'people': 4,
    'help': 'Water Inside House',
  },
];

void main() {
  group('SosAiExtraction.fromJson', () {
    test('reads people count, help type and summary', () {
      final e = SosAiExtraction.fromJson({
        'people_count': 4,
        'help_type': 'Walking Support',
        'summary': '  Elderly cannot walk  ',
      });
      expect(e.peopleCount, 4);
      expect(e.helpType, 'Walking Support');
      expect(e.summary, 'Elderly cannot walk');
    });

    test('all 10 sample sentences map to an allowed help type', () {
      expect(_samples.length, 10);
      for (final s in _samples) {
        final e = SosAiExtraction.fromJson({
          'people_count': s['people'],
          'help_type': s['help'],
          'summary': s['text'],
        });
        expect(e.peopleCount, s['people'], reason: s['text'] as String);
        expect(SosAiExtraction.allowedHelpTypes, contains(e.helpType));
        expect(e.helpType, s['help']);
      }
    });

    test('unknown help type falls back to Evacuation', () {
      final e = SosAiExtraction.fromJson({
        'people_count': 2,
        'help_type': 'Medical',
        'summary': 'x',
      });
      expect(e.helpType, 'Evacuation');
    });

    test('people count is clamped to 1..999 and parsed from text', () {
      expect(SosAiExtraction.fromJson({'people_count': 0}).peopleCount, 1);
      expect(SosAiExtraction.fromJson({'people_count': 5000}).peopleCount, 999);
      expect(SosAiExtraction.fromJson({'people_count': '7'}).peopleCount, 7);
      expect(SosAiExtraction.fromJson({'people_count': 'many'}).peopleCount, 1);
      expect(SosAiExtraction.fromJson({}).peopleCount, 1);
    });

    test('copyWith changes only the given fields', () {
      const e = SosAiExtraction(
        peopleCount: 2,
        helpType: 'Evacuation',
        summary: 'a',
      );
      final c = e.copyWith(peopleCount: 5);
      expect(c.peopleCount, 5);
      expect(c.helpType, 'Evacuation');
      expect(c.summary, 'a');
    });
  });

  group('AiService fallback', () {
    test('empty text asks the user to describe the emergency', () async {
      await expectLater(
        AiService.instance.extractSosInfo('   '),
        throwsA(
          isA<AiExtractionException>().having(
            (e) => e.message,
            'message',
            contains('describe your emergency'),
          ),
        ),
      );
    });

    test('offline gives a message that points to the manual form', () async {
      final old = ConnectivityPlatform.instance;
      ConnectivityPlatform.instance = _OfflineConnectivity();
      addTearDown(() => ConnectivityPlatform.instance = old);

      await expectLater(
        AiService.instance.extractSosInfo('Air masuk rumah'),
        throwsA(
          isA<AiExtractionException>()
              .having((e) => e.message, 'message', contains('offline'))
              .having((e) => e.message, 'message', contains('manual')),
        ),
      );
    });
  });

  group('AiSummaryCard', () {
    const extraction = SosAiExtraction(
      peopleCount: 3,
      helpType: 'Evacuation',
      summary: 'Family of three, water rising',
    );

    Future<void> pump(
      WidgetTester tester, {
      required ValueChanged<SosAiExtraction> onConfirm,
      VoidCallback? onManual,
      bool confirmed = false,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AiSummaryCard(
                extraction: extraction,
                isConfirmed: confirmed,
                onConfirm: onConfirm,
                onManualFallback: onManual ?? () {},
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('shows the AI details as read-only rows first', (tester) async {
      await pump(tester, onConfirm: (_) {});
      expect(find.text('Edit'), findsOneWidget);
      expect(
        find.textContaining('Evacuation', findRichText: true),
        findsWidgets,
      );
      expect(
        find.textContaining('Family of three', findRichText: true),
        findsWidgets,
      );
    });

    testWidgets('user can edit the number and confirm', (tester) async {
      SosAiExtraction? confirmed;
      await pump(tester, onConfirm: (e) => confirmed = e);

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Cancel'), findsOneWidget);

      final fields = find.byType(TextFormField);
      expect(fields, findsWidgets);
      await tester.enterText(fields.first, '5');
      await tester.pump();

      await tester.tap(find.byIcon(Icons.check));
      await tester.pumpAndSettle();

      expect(confirmed, isNotNull);
      expect(confirmed!.peopleCount, 5);
      expect(confirmed!.helpType, 'Evacuation');
    });

    testWidgets('zero people is refused with a message', (tester) async {
      SosAiExtraction? confirmed;
      await pump(tester, onConfirm: (e) => confirmed = e);

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '0');
      await tester.tap(find.byIcon(Icons.check));
      await tester.pump();

      expect(confirmed, isNull);
      expect(
        find.text('Please enter at least 1 person affected.'),
        findsOneWidget,
      );
    });

    testWidgets('Switch to manual form button calls the fallback', (
      tester,
    ) async {
      var manual = 0;
      await pump(tester, onConfirm: (_) {}, onManual: () => manual++);
      await tester.tap(find.text('Switch to manual form instead'));
      expect(manual, 1);
    });

    testWidgets('confirmed card shows the confirmed title', (tester) async {
      await pump(tester, onConfirm: (_) {}, confirmed: true);
      expect(find.text('AI Details Confirmed'), findsOneWidget);
    });
  });
}
