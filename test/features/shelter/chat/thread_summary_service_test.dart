import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/services/thread_summary_service.dart';

void main() {
  group('ThreadSummaryService', () {
    test('parses a valid AI summary response', () async {
      final service = ThreadSummaryService(
        invokeFunction: (_) async => {
          'summary_text':
              'Water supplies are running low.\n'
              'Managers requested additional blankets.\n'
              'A delivery is being coordinated.',
          'message_count': 30,
          'used_ai': true,
        },
      );

      final result = await service.generate(channelId: 'channel-1');

      expect(result.messageCount, 30);
      expect(result.usedAi, isTrue);
      expect(result.summaryText, contains('Water supplies'));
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

      await service.generate(channelId: 'channel-123');

      expect(receivedChannelId, 'channel-123');
    });

    test('rejects an AI summary outside the required line count', () async {
      final service = ThreadSummaryService(
        invokeFunction: (_) async => {
          'summary_text': 'Only one line.',
          'message_count': 3,
          'used_ai': true,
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
