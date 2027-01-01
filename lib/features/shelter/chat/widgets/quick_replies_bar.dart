import 'package:flutter/material.dart';

class QuickRepliesBar extends StatelessWidget {
  const QuickRepliesBar({
    super.key,
    required this.replies,
    required this.onSelected,
    this.enabled = true,
  });

  final List<String> replies;
  final ValueChanged<String> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (replies.length != 3 || replies.any((reply) => reply.trim().isEmpty)) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      key: const Key('quick_replies_bar'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      color: colors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Suggested replies',
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (var i = 0; i < replies.length; i++)
                ActionChip(
                  key: Key('quick_reply_$i'),
                  label: Text(replies[i]),
                  onPressed: enabled ? () => onSelected(replies[i]) : null,
                  backgroundColor: colors.surfaceContainerLow,
                  side: BorderSide(color: colors.outlineVariant),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
