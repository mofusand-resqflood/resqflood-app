import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../models/chat_message.dart';
import '../../../services/chat_service.dart';
import 'widgets/channel_selector.dart';
import 'widgets/message_list.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final ChatService _service = ChatService.instance;
  final TextEditingController _controller = TextEditingController();

  StreamSubscription<List<ChatChannel>>? _channelsSub;
  StreamSubscription<List<ChatMessage>>? _messagesSub;

  List<ChatChannel> _channels = [];
  List<ChatMessage> _messages = [];
  Map<String, DateTime> _reads = {};

  String? _selectedChannelId;
  String? _currentUserId;
  bool _loading = true;
  String? _error;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _currentUserId = Supabase.instance.client.auth.currentUser?.id;
    _loadReads();

    _channelsSub = _service.watchChannels().listen(
          (channels) {
        if (!mounted) return;
        setState(() {
          _channels = channels;
          _loading = false;
          _error = null;

          if (_selectedChannelId == null && channels.isNotEmpty) {
            _selectedChannelId = channels.first.id;
            _markRead(channels.first.id);
          } else if (_selectedChannelId != null &&
              !channels.any((c) => c.id == _selectedChannelId)) {
            _selectedChannelId =
            channels.isNotEmpty ? channels.first.id : null;
          }
        });
      },
      onError: (e) {
        if (!mounted) return;
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      },
    );

    _messagesSub = _service.watchAllMessages().listen(
          (messages) {
        if (!mounted) return;
        setState(() => _messages = messages);
        _markSelectedIfNeeded();
      },
      onError: (e) {
        if (!mounted) return;
        setState(() => _error = e.toString());
      },
    );
  }

  Future<void> _loadReads() async {
    try {
      final reads = await _service.fetchReadMarkers();
      if (!mounted) return;
      setState(() => _reads = reads);
    } catch (_) {}
  }

  void _markSelectedIfNeeded() {
    final selected = _selectedChannelId;
    if (selected == null) return;

    ChatMessage? last;
    for (final m in _messages) {
      if (m.channelId == selected) last = m;
    }
    if (last == null) return;

    final lastRead = _reads[selected];
    if (last.senderId != _currentUserId &&
        (lastRead == null || last.createdAt.isAfter(lastRead))) {
      _markRead(selected);
    }
  }

  Future<void> _markRead(String channelId) async {
    try {
      await _service.markChannelRead(channelId);
    } catch (_) {}
    if (!mounted) return;
    setState(() => _reads[channelId] = DateTime.now());
  }

  Map<String, int> get _unreadCounts {
    final counts = <String, int>{};
    for (final channel in _channels) {
      final lastRead = _reads[channel.id];
      int count = 0;
      for (final m in _messages) {
        if (m.channelId != channel.id) continue;
        if (m.senderId == _currentUserId) continue;
        if (lastRead == null || m.createdAt.isAfter(lastRead)) count++;
      }
      if (count > 0) counts[channel.id] = count;
    }
    return counts;
  }

  List<ChatMessage> get _selectedMessages {
    final id = _selectedChannelId;
    if (id == null) return [];
    return _messages.where((m) => m.channelId == id).toList();
  }

  bool _containsPersonalData(String text) {
    final lower = text.toLowerCase();
    // NRIC formats
    if (RegExp(r'\b\d{6}-\d{2}-\d{4}\b').hasMatch(text)) return true;
    if (RegExp(r'\b\d{12}\b').hasMatch(text)) return true;
    // Malaysian phone numbers
    final compact = text.replaceAll(RegExp(r'[\s\-]'), '');
    if (RegExp(r'(\+?6?01\d{7,9})').hasMatch(compact)) return true;

    const keywords = [
      'nric',
      'ic number',
      'phone number',
      'medical record',
      'full name',
      'victim name',
    ];
    return keywords.any(lower.contains);
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    final channelId = _selectedChannelId;
    if (text.isEmpty || channelId == null || _sending) return;

    if (_containsPersonalData(text)) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Message blocked'),
          content: const Text(
            'Do not send victim personal data such as names, phone numbers, NRIC or medical details. '
                'Share only aggregated operational information.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    setState(() => _sending = true);
    try {
      await _service.sendMessage(channelId: channelId, body: text);
      _controller.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not send message: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _channelsSub?.cancel();
    _messagesSub?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _channels.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Could not load chat: $_error', textAlign: TextAlign.center),
        ),
      );
    }

    return Column(
      children: [
        // Privacy warning text (AC)
        Container(
          width: double.infinity,
          color: Colors.orange.shade50,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(Icons.privacy_tip_outlined,
                  size: 16, color: Colors.orange.shade800),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Privacy warning: Do not include victim names, phone numbers, NRIC or medical details. '
                      'Share only aggregated operational information.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.orange.shade900,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Channel selector with unread badges
        ChannelSelector(
          channels: _channels,
          selectedChannelId: _selectedChannelId,
          unreadCounts: _unreadCounts,
          onSelected: (channel) {
            setState(() => _selectedChannelId = channel.id);
            _markRead(channel.id);
          },
        ),

        const Divider(height: 1),

        // Realtime messages for selected channel
        Expanded(
          child: MessageList(
            messages: _selectedMessages,
            currentUserId: _currentUserId,
          ),
        ),

        // Input row
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              border: Border(top: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    enabled: _selectedChannelId != null,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: _selectedChannelId == null
                          ? 'Select a channel'
                          : 'Message ${_channels.where((c) => c.id == _selectedChannelId).firstOrNull?.name ?? ''}...',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  onPressed: _sending || _selectedChannelId == null ? null : _send,
                  icon: _sending
                      ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                      : const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}