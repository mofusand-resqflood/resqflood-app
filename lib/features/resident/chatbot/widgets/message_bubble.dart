import 'package:flutter/material.dart';

import '../../../../services/chatbot_service.dart';

class ChatMessageItem {
  const ChatMessageItem({
    required this.text,
    required this.isUser,
    this.status,
    this.matchedTopics = const [],
  });

  final String text;
  final bool isUser;
  final ChatbotResponseStatus? status;
  final List<String> matchedTopics;
}

class MessageBubble extends StatelessWidget {
  const MessageBubble({super.key, required this.message});

  final ChatMessageItem message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = message.isUser;
    final isOffline = message.status == ChatbotResponseStatus.offline;
    final isWarning =
        message.status == ChatbotResponseStatus.outsideProcedures ||
        message.status == ChatbotResponseStatus.error;

    Color bubbleColor;
    Color textColor;
    BorderSide borderSide = BorderSide.none;

    if (isUser) {
      bubbleColor = theme.colorScheme.primary;
      textColor = theme.colorScheme.onPrimary;
    } else if (isOffline) {
      bubbleColor = Colors.orange.shade50;
      textColor = Colors.orange.shade900;
      borderSide = BorderSide(color: Colors.orange.shade200);
    } else if (isWarning) {
      bubbleColor = Colors.amber.shade50;
      textColor = Colors.brown.shade900;
      borderSide = BorderSide(color: Colors.amber.shade200);
    } else {
      bubbleColor = Colors.white;
      textColor = Colors.black87;
      borderSide = BorderSide(color: Colors.grey.shade200);
    }

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isUser ? 16 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 16),
          ),
          border: Border.fromBorderSide(borderSide),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isUser && isOffline) ...[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.wifi_off_rounded,
                    size: 16,
                    color: Colors.orange.shade800,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Offline Mode',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.orange.shade900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
            if (!isUser && message.matchedTopics.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: message.matchedTopics
                    .map(
                      (topic) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.green.shade200),
                        ),
                        child: Text(
                          'Approved Guide: $topic',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Colors.green.shade800,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 8),
            ],
            Text(
              message.text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: textColor,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
