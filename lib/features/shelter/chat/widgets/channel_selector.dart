import 'package:flutter/material.dart';

import '../../../../models/chat_message.dart';

class ChannelSelector extends StatelessWidget {
  final List<ChatChannel> channels;
  final String? selectedChannelId;
  final Map<String, int> unreadCounts;
  final ValueChanged<ChatChannel> onSelected;

  const ChannelSelector({
    super.key,
    required this.channels,
    required this.selectedChannelId,
    required this.unreadCounts,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    if (channels.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('No channels available.'),
      );
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SizedBox(
      height: 82,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: channels.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final channel = channels[index];
          final selected = channel.id == selectedChannelId;
          final unread = unreadCounts[channel.id] ?? 0;

          return InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => onSelected(channel),
            child: Container(
              width: 165,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: selected
                    ? colors.primaryContainer
                    : colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected ? colors.primary : Colors.grey.shade300,
                ),
              ),
              child: Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(
                        channel.isDistrict
                            ? Icons.location_city
                            : Icons.apartment,
                        color: selected ? colors.primary : Colors.grey.shade700,
                      ),
                      if (unread > 0)
                        Positioned(
                          right: -6,
                          top: -6,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: Colors.red,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              unread > 99 ? '99+' : '$unread',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          channel.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          channel.isDistrict ? 'District' : 'Agency',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
