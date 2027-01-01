import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/services/thread_summary_service.dart';

const goodReplies = [
  'We are checking the current supply requirements.',
  'Could you confirm the latest delivery status?',
  'Please share an update when the team has confirmed it.',
];

const goodSummary =
    'Water supplies are running low.\n'
    'Managers requested additional blankets.\n'
    'A delivery is being coordinated.';

void main() {
  group('ThreadSummaryService', () {
    test('parses an AI summary and three quick replies', () async {
      final service = ThreadSummaryService(
        invokeFunction: (_) async => {
          'summary_text': goodSummary,
          'message_count': 30,
          'used_ai': true,
          'quick_replies': goodReplies,
        },
      );

      final result = await service.generate(channelId: 'channel-1');

      expect(result.messageCount, 30);
      expect(result.usedAi, isTrue);
      expect(result.summaryText, contains('Water supplies'));
      expect(result.quickReplies, goodReplies);
    });

    test('sends only the channel ID to the function', () async {
      String? receivedChannelId;

      final service = ThreadSummaryService(
        invokeFunction: (channelId) async {
          receivedChannelId = channelId;
          return {
            'summary_text': 'No messages are available to summarise yet.',
            'message_count': 0,
            'used_ai': false,
          };
        },
      );

      final result = await service.generate(channelId: 'channel-123');

      expect(receivedChannelId, 'channel-123');
      expect(result.quickReplies, isEmpty);
    });

    test('rejects an AI summary outside the required line count', () async {
      final service = ThreadSummaryService(
        invokeFunction: (_) async => {
          'summary_text': 'Only one line.',
          'message_count': 3,
          'used_ai': true,
          'quick_replies': goodReplies,
        },
      );

      expect(
        () => service.generate(channelId: 'channel-1'),
        throwsA(isA<ThreadSummaryException>()),
      );
    });

    test('rejects missing quick replies for an AI response', () async {
      final service = ThreadSummaryService(
        invokeFunction: (_) async => {
          'summary_text': goodSummary,
          'message_count': 3,
          'used_ai': true,
        },
      );

      expect(
        () => service.generate(channelId: 'channel-1'),
        throwsA(isA<ThreadSummaryException>()),
      );
    });

    test('rejects duplicate quick replies', () async {
      final service = ThreadSummaryService(
        invokeFunction: (_) async => {
          'summary_text': goodSummary,
          'message_count': 3,
          'used_ai': true,
          'quick_replies': [goodReplies[0], goodReplies[0], goodReplies[2]],
        },
      );

      expect(
        () => service.generate(channelId: 'channel-1'),
        throwsA(isA<ThreadSummaryException>()),
      );
    });

    test('rejects quick replies containing Malaysian personal data', () async {
      final service = ThreadSummaryService(
        invokeFunction: (_) async => {
          'summary_text': goodSummary,
          'message_count': 3,
          'used_ai': true,
          'quick_replies': [
            'The identification number is 900101-01-1234.',
            goodReplies[1],
            goodReplies[2],
          ],
        },
      );

      expect(
        () => service.generate(channelId: 'channel-1'),
        throwsA(isA<ThreadSummaryException>()),
      );
    });

    test('rejects quick replies when there are not exactly three', () async {
      final service = ThreadSummaryService(
        invokeFunction: (_) async => {
          'summary_text': goodSummary,
          'message_count': 3,
          'used_ai': true,
          'quick_replies': [goodReplies[0], goodReplies[1]],
        },
      );

      expect(
        () => service.generate(channelId: 'channel-1'),
        throwsA(isA<ThreadSummaryException>()),
      );
    });

    test('converts function failures into a safe exception', () async {
      final service = ThreadSummaryService(
        invokeFunction: (_) async => throw Exception('server failure'),
      );

      expect(
        () => service.generate(channelId: 'channel-1'),
        throwsA(isA<ThreadSummaryException>()),
      );
    });

    test('rejects an invalid response', () async {
      final service = ThreadSummaryService(
        invokeFunction: (_) async => {'unexpected': true},
      );

      expect(
        () => service.generate(channelId: 'channel-1'),
        throwsA(isA<ThreadSummaryException>()),
      );
    });
  });
}
