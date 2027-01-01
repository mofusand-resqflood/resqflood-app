// ResQFlood | Shelter Manager | Live Chat Thread Summary (RQF-425/RQF-426)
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
    this.quickReplies = const [],
  });

  final String summaryText;
  final int messageCount;
  final bool usedAi;
  final List<String> quickReplies;
}

class ThreadSummaryService {
  ThreadSummaryService({
    Future<Object?> Function(String channelId)? invokeFunction,
  }) : _invoke = invokeFunction;

  final Future<Object?> Function(String channelId)? _invoke;

  SupabaseClient get _client => Supabase.instance.client;

  /// Generates a summary and suggested replies using messages loaded server-side.
  /// The client never sends message contents.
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

      final quickReplies = usedAi
          ? _validateQuickReplies(response['quick_replies'])
          : <String>[];

      if (usedAi && quickReplies == null) {
        throw const ThreadSummaryException(
          'The suggested replies were invalid. Please retry.',
        );
      }

      return ThreadSummary(
        summaryText: summaryText,
        messageCount: messageCount,
        usedAi: usedAi,
        quickReplies: quickReplies ?? const [],
      );
    } on ThreadSummaryException {
      rethrow;
    } catch (_) {
      throw const ThreadSummaryException(
        'Could not generate the chat summary. Check your connection and retry.',
      );
    }
  }

  List<String>? _validateQuickReplies(Object? value) {
    if (value is! List || value.length != 3) return null;

    final replies = <String>[];

    for (final item in value) {
      if (item is! String) return null;

      final reply = item.trim();
      if (reply.length < 5 || reply.length > 180) return null;
      if (reply.contains('\n') || reply.contains('\r')) return null;

      if (RegExp(r'\b\d{6}-\d{2}-\d{4}\b|\b\d{12}\b').hasMatch(reply)) {
        return null;
      }

      final compact = reply.replaceAll(RegExp(r'[\s-]'), '');
      if (RegExp(r'\+?6?01\d{7,9}').hasMatch(compact)) return null;

      replies.add(reply);
    }

    if (replies.map((reply) => reply.toLowerCase()).toSet().length != 3) {
      return null;
    }

    return replies;
  }

  Future<Object?> _invokeOnServer(String channelId) async {
    final response = await _client.functions.invoke(
      'thread_summary',
      body: {'channel_id': channelId},
    );
    return response.data;
  }
}
