import 'dart:async';

import 'package:flutter/material.dart';

import '../../../models/chat_message.dart';
import '../../../services/chat_service.dart';
import '../../../services/thread_summary_service.dart';
import 'widgets/thread_summary_card.dart';
import 'widgets/quick_replies_bar.dart';
import 'widgets/channel_selector.dart';
import 'widgets/message_list.dart';

/// Warning text shown above the chat (RQF-424 acceptance criteria).
const String chatPrivacyWarning =
    'Privacy warning: Do not include victim names, phone numbers, NRIC or '
    'medical details. Share only aggregated operational information.';

/// True when [text] looks like it contains victim personal data.
///
/// This is a simple safety net on top of the warning banner. It checks for
/// NRIC numbers, Malaysian phone numbers and a few sensitive phrases.
bool containsVictimPersonalData(String text) {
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

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.service, this.summaryService});

  /// Defaults to the real [ChatService]. Tests pass a fake one.
  final ChatService? service;

  /// Optional summary service, injectable in widget tests.
  final ThreadSummaryService? summaryService;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final ChatService _service = widget.service ?? ChatService.instance;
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
  List<String> _quickReplies = [];

  @override
  void initState() {
    super.initState();
    _currentUserId = _service.currentUserId;
    _loadReads();

    try {
      _channelsSub = _service.watchChannels().listen(
        (channels) {
          if (!mounted) return;
          setState(() {
            final previousChannelId = _selectedChannelId;

            _channels = channels;
            _loading = false;
            _error = null;

            if (_selectedChannelId == null && channels.isNotEmpty) {
              _selectedChannelId = channels.first.id;
              _markRead(channels.first.id);
            } else if (_selectedChannelId != null &&
                !channels.any((c) => c.id == _selectedChannelId)) {
              _selectedChannelId = channels.isNotEmpty
                  ? channels.first.id
                  : null;
            }

            if (previousChannelId != _selectedChannelId) {
              _quickReplies = [];
            }
          });
        },
        onError: (Object e) {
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
        onError: (Object e) {
          if (!mounted) return;
          setState(() => _error = e.toString());
        },
      );
    } catch (e) {
      _error = e.toString();
      _loading = false;
    }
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

  Future<void> _send() => _sendText(_controller.text.trim(), clearInput: true);

  Future<void> _sendSuggestedReply(String reply) =>
      _sendText(reply, clearInput: false);

  Future<void> _sendText(String text, {required bool clearInput}) async {
    final channelId = _selectedChannelId;
    final safeText = text.trim();
    if (safeText.isEmpty || channelId == null || _sending) return;

    if (containsVictimPersonalData(safeText)) {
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
      await _service.sendMessage(channelId: channelId, body: safeText);
      if (clearInput) _controller.clear();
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
          child: Text(
            'Could not load chat: $_error',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Column(
      children: [
        // Privacy warning text (AC)
        Container(
          key: const Key('chat_privacy_warning'),
          width: double.infinity,
          color: Colors.orange.shade50,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(
                Icons.privacy_tip_outlined,
                size: 16,
                color: Colors.orange.shade800,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  chatPrivacyWarning,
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
            setState(() {
              if (_selectedChannelId != channel.id) {
                _quickReplies = [];
              }
              _selectedChannelId = channel.id;
            });
            _markRead(channel.id);
          },
        ),

        const Divider(height: 1),

        // AI summary of the selected channel (RQF-425)
        if (_selectedChannelId != null)
          ThreadSummaryCard(
            channelId: _selectedChannelId!,
            service: widget.summaryService,
            onQuickRepliesChanged: (replies) {
              if (mounted) {
                setState(() => _quickReplies = replies);
              }
            },
          ),

        // Realtime messages for selected channel
        Expanded(
          child: MessageList(
            messages: _selectedMessages,
            currentUserId: _currentUserId,
          ),
        ),

        // AI suggested replies (RQF-426), directly above the input.
        QuickRepliesBar(
          replies: _quickReplies,
          onSelected: _sendSuggestedReply,
          enabled: !_sending,
        ),

        // Input row
        SafeArea(
          top: false,
          child: Container(
            // Right padding keeps the Send button clear of the floating "+"
            // button that the shelter shell shows on every tab.
            padding: const EdgeInsets.fromLTRB(12, 8, 84, 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              border: Border(top: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('chat_input_field'),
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
                  key: const Key('chat_send_button'),
                  onPressed: _sending || _selectedChannelId == null
                      ? null
                      : _send,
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
