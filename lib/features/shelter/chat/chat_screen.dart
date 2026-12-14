import 'package:flutter/material.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final List<_ChatChannel> _channels = [
    _ChatChannel(
      name: 'Operations Team',
      message: 'Please confirm the latest supply delivery.',
      time: '10:30 AM',
      unread: 2,
      icon: Icons.groups,
      color: Color(0xFF1565C0),
    ),
    _ChatChannel(
      name: 'Shelter Managers',
      message: 'Shelter capacity update received.',
      time: '9:45 AM',
      unread: 1,
      icon: Icons.home_work,
      color: Color(0xFF00897B),
    ),
    _ChatChannel(
      name: 'Rescue Coordination',
      message: 'Rescue team is on the way.',
      time: 'Yesterday',
      unread: 0,
      icon: Icons.support_agent,
      color: Color(0xFF7E57C2),
    ),
    _ChatChannel(
      name: 'Aid Distribution',
      message: 'Distribution schedule updated.',
      time: 'Yesterday',
      unread: 0,
      icon: Icons.local_shipping,
      color: Color(0xFFEF6C00),
    ),
  ];

  int get _totalUnread =>
      _channels.fold(0, (total, channel) => total + channel.unread);

  void _openChannel(_ChatChannel channel) {
    setState(() {
      channel.unread = 0;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${channel.name} chat is not connected yet.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return ListView(
      key: const PageStorageKey<String>('shelter_chat'),
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Communication',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          'Stay connected with your response and shelter teams.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 20),

        Card(
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: colors.primaryContainer,
                  child: Icon(
                    Icons.mark_chat_unread,
                    color: colors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Unread Messages',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$_totalUnread unread messages',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                if (_totalUnread > 0)
                  Badge(
                    label: Text('$_totalUnread'),
                  ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 24),

        Text(
          'Chat Channels',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 12),

        ..._channels.map(
          (channel) => Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              leading: CircleAvatar(
                radius: 25,
                backgroundColor: channel.color.withValues(alpha: 0.12),
                child: Icon(
                  channel.icon,
                  color: channel.color,
                ),
              ),
              title: Text(
                channel.name,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  channel.message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    channel.time,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const SizedBox(height: 8),
                  if (channel.unread > 0)
                    Badge(
                      label: Text('${channel.unread}'),
                    ),
                ],
              ),
              onTap: () => _openChannel(channel),
            ),
          ),
        ),

        const SizedBox(height: 16),

        Card(
          elevation: 0,
          color: colors.surfaceContainerHighest,
          child: const Padding(
            padding: EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Chat messaging is currently a UI preview. '
                    'Live messages and notifications will be connected '
                    'when the chat service is implemented.',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ChatChannel {
  final String name;
  final String message;
  final String time;
  int unread;
  final IconData icon;
  final Color color;

  _ChatChannel({
    required this.name,
    required this.message,
    required this.time,
    required this.unread,
    required this.icon,
    required this.color,
  });
}
