import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/chat/widgets/thread_summary_card.dart';
import 'package:resqflood_app/services/thread_summary_service.dart';

const _summaryText =
    'Water supplies are running low.\n'
    'Managers requested additional blankets.\n'
    'A delivery is being coordinated.';

Future<void> _pump(
  WidgetTester tester, {
  required String channelId,
  required ThreadSummaryService service,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ThreadSummaryCard(channelId: channelId, service: service),
      ),
    ),
  );
}

void main() {
  group('RQF-425 ThreadSummaryCard', () {
    testWidgets('shows the generate action before a summary exists', (
      tester,
    ) async {
      final service = ThreadSummaryService(
        invokeFunction: (_) async => {
          'summary_text': _summaryText,
          'message_count': 30,
          'used_ai': true,
          'quick_replies': [
            'We are checking supplies.',
            'Please share the latest update.',
            'We will coordinate support.',
          ],
        },
      );

      await _pump(tester, channelId: 'channel-1', service: service);

      expect(find.text('AI thread summary'), findsOneWidget);
      expect(find.text('Generate summary'), findsOneWidget);
      expect(find.textContaining('latest 30 messages'), findsOneWidget);
    });

    testWidgets('generates and displays the summary', (tester) async {
      String? requestedChannel;

      final service = ThreadSummaryService(
        invokeFunction: (channelId) async {
          requestedChannel = channelId;
          return {
            'summary_text': _summaryText,
            'message_count': 30,
            'used_ai': true,
            'quick_replies': [
              'We are checking supplies.',
              'Please share the latest update.',
              'We will coordinate support.',
            ],
          };
        },
      );

      await _pump(tester, channelId: 'channel-1', service: service);

      await tester.tap(find.byKey(const Key('thread_summary_generate')));
      await tester.pump();
      await tester.pump();

      expect(requestedChannel, 'channel-1');
      expect(find.text(_summaryText), findsOneWidget);
      expect(find.textContaining('30 messages summarised'), findsOneWidget);
      expect(find.byKey(const Key('thread_summary_refresh')), findsOneWidget);
    });

    testWidgets('shows loading while the summary is generated', (tester) async {
      final completer = Completer<Object?>();

      final service = ThreadSummaryService(
        invokeFunction: (_) => completer.future,
      );

      await _pump(tester, channelId: 'channel-1', service: service);

      await tester.tap(find.byKey(const Key('thread_summary_generate')));
      await tester.pump();

      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(
        find.text('Summarising the latest channel messages...'),
        findsOneWidget,
      );

      completer.complete({
        'summary_text': _summaryText,
        'message_count': 30,
        'used_ai': true,
        'quick_replies': [
          'We are checking supplies.',
          'Please share the latest update.',
          'We will coordinate support.',
        ],
      });

      await tester.pump();
      await tester.pump();

      expect(find.text(_summaryText), findsOneWidget);
    });

    testWidgets('shows an error and allows retry', (tester) async {
      var attempts = 0;

      final service = ThreadSummaryService(
        invokeFunction: (_) async {
          attempts++;
          if (attempts == 1) throw Exception('temporary failure');

          return {
            'summary_text': _summaryText,
            'message_count': 30,
            'used_ai': true,
            'quick_replies': [
              'We are checking supplies.',
              'Please share the latest update.',
              'We will coordinate support.',
            ],
          };
        },
      );

      await _pump(tester, channelId: 'channel-1', service: service);

      await tester.tap(find.byKey(const Key('thread_summary_generate')));
      await tester.pump();
      await tester.pump();

      expect(find.byKey(const Key('thread_summary_error')), findsOneWidget);
      expect(find.byKey(const Key('thread_summary_retry')), findsOneWidget);

      await tester.tap(find.byKey(const Key('thread_summary_retry')));
      await tester.pump();
      await tester.pump();

      expect(attempts, 2);
      expect(find.text(_summaryText), findsOneWidget);
    });

    testWidgets('refreshes an existing summary', (tester) async {
      var attempts = 0;

      final service = ThreadSummaryService(
        invokeFunction: (_) async {
          attempts++;
          return {
            'summary_text': attempts == 1
                ? _summaryText
                : 'The shelter has received new supplies.\n'
                      'Managers confirmed additional water stocks.\n'
                      'The team is monitoring remaining needs.',
            'message_count': attempts == 1 ? 30 : 31,
            'used_ai': true,
            'quick_replies': [
              'We are checking supplies.',
              'Please share the latest update.',
              'We will coordinate support.',
            ],
          };
        },
      );

      await _pump(tester, channelId: 'channel-1', service: service);

      await tester.tap(find.byKey(const Key('thread_summary_generate')));
      await tester.pump();
      await tester.pump();

      await tester.tap(find.byKey(const Key('thread_summary_refresh')));
      await tester.pump();
      await tester.pump();

      expect(attempts, 2);
      expect(
        find.textContaining('The shelter has received new supplies.'),
        findsOneWidget,
      );
      expect(find.textContaining('31 messages summarised'), findsOneWidget);
    });

    testWidgets('clears the previous summary when channel changes', (
      tester,
    ) async {
      final service = ThreadSummaryService(
        invokeFunction: (_) async => {
          'summary_text': _summaryText,
          'message_count': 30,
          'used_ai': true,
          'quick_replies': [
            'We are checking supplies.',
            'Please share the latest update.',
            'We will coordinate support.',
          ],
        },
      );

      await _pump(tester, channelId: 'channel-1', service: service);

      await tester.tap(find.byKey(const Key('thread_summary_generate')));
      await tester.pump();
      await tester.pump();

      expect(find.text(_summaryText), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ThreadSummaryCard(channelId: 'channel-2', service: service),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Generate summary'), findsOneWidget);
      expect(find.text(_summaryText), findsNothing);
    });
  });
}
