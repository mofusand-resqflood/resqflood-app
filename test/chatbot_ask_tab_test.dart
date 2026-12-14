import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/chatbot/chatbot_tab.dart';
import 'package:resqflood_app/models/saved_topic.dart';
import 'package:resqflood_app/services/chatbot_service.dart';
import 'package:resqflood_app/services/topic_repository.dart';

class _FakeTopicRepository extends TopicRepository {
  @override
  Future<List<SavedTopic>> getSavedTopics() async {
    return [
      SavedTopic(
        id: 'first_aid',
        titleEn: 'Basic First Aid',
        titleBm: 'Pertolongan Cemas Asas',
        contentEn: '1. Ensure the scene is safe before helping.',
        contentBm: '1. Pastikan tempat kejadian selamat.',
      ),
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RQF-327 ChatbotService.askProcedures (10 questions inside & outside)', () {
    final onlineService = ChatbotService(isOnlineChecker: () async => true);

    final insideQuestions = <String>[
      'How do I stop bleeding during first aid?',
      'What should I do if someone is not breathing?',
      'When should my family evacuate during a flood?',
      'What documents should we bring for evacuation?',
      'Is flood-contaminated food safe to eat?',
      'Should we boil drinking water after a flood?',
      'How do I keep my cat and dog safe during a flood?',
      'Bagaimana cara hentikan pendarahan pertolongan cemas?',
    ];

    final outsideQuestions = <String>[
      'What is the stock price of Apple today?',
      'Who won the World Cup football match last night?',
    ];

    for (final q in insideQuestions) {
      test('answers approved procedure question: "$q"', () async {
        final reply = await onlineService.askProcedures(q);
        expect(reply.status, ChatbotResponseStatus.answered);
        expect(reply.matchedTopics, isNotEmpty);
        expect(reply.text, isNotEmpty);
      });
    }

    for (final q in outsideQuestions) {
      test('rejects out-of-scope question safely: "$q"', () async {
        final reply = await onlineService.askProcedures(q);
        expect(reply.status, ChatbotResponseStatus.outsideProcedures);
        expect(reply.matchedTopics, isEmpty);
        expect(reply.text.toLowerCase(), contains('saved topics'));
      });
    }

    test('answers with the same approved text as Saved Topics', () async {
      final reply = await onlineService.askProcedures(
        'Do pets need identification tags?',
      );

      expect(reply.status, ChatbotResponseStatus.answered);
      expect(reply.matchedTopics, contains('Pets During Evacuation'));
      // Sentence from assets/topics/pets.json, not from the built-in copy.
      expect(reply.text, contains('Ensure pets have identification tags.'));
    });
    
    test('does not match a question made only of common words', () async {
      final reply = await onlineService.askProcedures(
        'What is the best way to do it?',
      );

      expect(reply.status, ChatbotResponseStatus.outsideProcedures);
    });

    test('answers only the steps that match the question (English)', () async {
      final reply = await onlineService.askProcedures(
        'How do I stop bleeding?',
      );

      expect(reply.status, ChatbotResponseStatus.answered);
      expect(
        reply.text,
        contains('Stop bleeding by applying firm pressure with a clean cloth.'),
      );
      expect(reply.text, isNot(contains('Keep the injured person warm')));
    });

    test('answers only the steps that match the question (Malay)', () async {
      final reply = await onlineService.askProcedures(
        'Cara hentikan pendarahan?',
      );

      expect(reply.status, ChatbotResponseStatus.answered);
      expect(
        reply.text,
        contains(
          'Hentikan pendarahan dengan menekan kuat menggunakan kain bersih.',
        ),
      );
      expect(reply.text, isNot(contains('Pastikan tempat kejadian selamat')));
    });

    test(
      'returns offline fallback message pointing to Saved Topics when offline',
      () async {
        final offlineService = ChatbotService(
          isOnlineChecker: () async => false,
        );

        final reply = await offlineService.askProcedures(
          'How do I stop bleeding?',
        );

        expect(reply.status, ChatbotResponseStatus.offline);
        expect(reply.text.toLowerCase(), contains('offline'));
        expect(reply.text.toLowerCase(), contains('saved topics'));
      },
    );
  });

  group('ChatbotService with the AI call', () {
    test('uses the AI answer and sends all approved topics', () async {
      String? sentContext;
      final service = ChatbotService(
        isOnlineChecker: () async => true,
        remoteAsker: (question, context, isBm) async {
          sentContext = context;
          return 'Keep the child cool and see a doctor.';
        },
      );

      final reply = await service.askProcedures(
        'my baby has a fever after the flood',
      );

      expect(reply.status, ChatbotResponseStatus.answered);
      expect(reply.text, 'Keep the child cool and see a doctor.');
      expect(sentContext, contains('Basic First Aid'));
      expect(sentContext, contains('Pets During Evacuation'));
    });

    test('shows the outside message when the AI says not covered', () async {
      final service = ChatbotService(
        isOnlineChecker: () async => true,
        remoteAsker: (question, context, isBm) async =>
            ChatbotService.notCoveredMarker,
      );

      final reply = await service.askProcedures('Who won the football match?');

      expect(reply.status, ChatbotResponseStatus.outsideProcedures);
      expect(reply.text.toLowerCase(), contains('saved topics'));
    });

    test('falls back to the approved topic text when the AI fails', () async {
      final service = ChatbotService(
        isOnlineChecker: () async => true,
        remoteAsker: (question, context, isBm) async => null,
      );

      final reply = await service.askProcedures('How do I stop bleeding?');

      expect(reply.status, ChatbotResponseStatus.answered);
      expect(reply.text, contains('Stop bleeding by applying firm pressure'));
    });

    test('falls back to the approved topic text when the AI throws', () async {
      final service = ChatbotService(
        isOnlineChecker: () async => true,
        remoteAsker: (question, context, isBm) async =>
            throw Exception('network error'),
      );

      final reply = await service.askProcedures('How do I stop bleeding?');

      expect(reply.status, ChatbotResponseStatus.answered);
      expect(reply.text, contains('Stop bleeding by applying firm pressure'));
    });

    test('does not call the AI when offline', () async {
      var called = false;
      final service = ChatbotService(
        isOnlineChecker: () async => false,
        remoteAsker: (question, context, isBm) async {
          called = true;
          return 'should not be used';
        },
      );

      final reply = await service.askProcedures('How do I stop bleeding?');

      expect(reply.status, ChatbotResponseStatus.offline);
      expect(called, isFalse);
    });
  });

  testWidgets(
    'ChatbotTab switches between Saved Topics and Ask the AI and handles offline link',
    (tester) async {
      final offlineService = ChatbotService(isOnlineChecker: () async => false);

      await tester.pumpWidget(
        MaterialApp(
          home: ChatbotTab(
            chatbotService: offlineService,
            topicRepository: _FakeTopicRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Starts on Saved Topics
      expect(find.text('Available Offline'), findsOneWidget);

      // Switch to Ask the AI
      await tester.tap(find.text('Ask the AI'));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);

      // Submit a question while offline
      await tester.enterText(find.byType(TextField), 'How do I stop bleeding?');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      expect(find.text('Offline Mode'), findsOneWidget);
      expect(find.text('Open Saved Topics'), findsOneWidget);

      // Tap "Open Saved Topics" link to switch back to Saved Topics section
      await tester.tap(find.text('Open Saved Topics'));
      await tester.pumpAndSettle();

      expect(find.text('Available Offline'), findsOneWidget);
    },
  );
}
