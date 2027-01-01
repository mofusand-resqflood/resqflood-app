// ResQFlood | Shelter Manager | Live Chat Thread Summary (RQF-425)
import 'package:supabase_flutter/supabase_flutter.dart';

class ThreadSummaryException implements Exception {
  const ThreadSummaryException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ThreadSummary {
  const ThreadSummary({
    required this.summaryText,
    required this.messageCount,
    required this.usedAi,
  });

  final String summaryText;
  final int messageCount;
  final bool usedAi;
}

class ThreadSummaryService {
  ThreadSummaryService({
    Future<Object?> Function(String channelId)? invokeFunction,
  }) : _invoke = invokeFunction;

  final Future<Object?> Function(String channelId)? _invoke;

  SupabaseClient get _client => Supabase.instance.client;

  /// Generates a summary using only messages loaded by the server for
  /// the requested channel. The client never sends message contents.
  Future<ThreadSummary> generate({required String channelId}) async {
    try {
      final response = await (_invoke ?? _invokeOnServer)(channelId)
          .timeout(const Duration(seconds: 45));

      if (response is! Map ||
          response['summary_text'] is! String ||
          response['message_count'] is! num) {
        throw const ThreadSummaryException(
          'The summary service returned an invalid response. Please retry.',
        );
      }

      final summaryText = (response['summary_text'] as String).trim();
      final messageCount = (response['message_count'] as num).toInt();
      final usedAi = response['used_ai'] == true;

      if (messageCount < 0) {
        throw const ThreadSummaryException(
          'The summary service returned an invalid message count.',
        );
      }

      if (usedAi) {
        final lines = summaryText
            .split('\n')
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty)
            .toList();

        if (lines.length < 3 || lines.length > 5) {
          throw const ThreadSummaryException(
            'The AI summary did not meet the required format. Please retry.',
          );
        }
      } else if (messageCount == 0 && summaryText.isEmpty) {
        throw const ThreadSummaryException(
          'The summary service returned an empty response.',
        );
      }

      return ThreadSummary(
        summaryText: summaryText,
        messageCount: messageCount,
        usedAi: usedAi,
      );
    } on ThreadSummaryException {
      rethrow;
    } catch (_) {
      throw const ThreadSummaryException(
        'Could not generate the chat summary. Check your connection and retry.',
      );
    }
  }

  Future<Object?> _invokeOnServer(String channelId) async {
    final response = await _client.functions.invoke(
      'thread_summary',
      body: {'channel_id': channelId},
    );
    return response.data;
  }
}
