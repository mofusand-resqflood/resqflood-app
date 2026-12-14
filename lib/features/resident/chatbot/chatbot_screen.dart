import 'package:flutter/material.dart';

import '../../../services/chatbot_service.dart';
import 'widgets/message_bubble.dart';

class ChatbotScreen extends StatefulWidget {
  const ChatbotScreen({super.key, this.chatbotService, this.onOpenSavedTopics});

  final ChatbotService? chatbotService;
  final VoidCallback? onOpenSavedTopics;

  @override
  State<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends State<ChatbotScreen> {
  late final ChatbotService _service;
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<ChatMessageItem> _messages = [];
  bool _isSending = false;
  bool _isBm = false;

  static const List<String> _starterPromptsEn = [
    'How do I stop bleeding?',
    'When should we evacuate?',
    'Is flood food safe?',
    'Pet safety during flood',
  ];

  static const List<String> _starterPromptsBm = [
    'Cara hentikan pendarahan?',
    'Bila perlu berpindah?',
    'Makanan banjir selamat?',
    'Keselamatan haiwan peliharaan',
  ];

  @override
  void initState() {
    super.initState();
    _service =
        widget.chatbotService ??
        ChatbotService(remoteAsker: askProceduresFunction);
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendQuestion([String? presetQuestion]) async {
    final text = (presetQuestion ?? _controller.text).trim();
    if (text.isEmpty || _isSending) return;

    if (presetQuestion == null) {
      _controller.clear();
    }

    setState(() {
      _messages.add(ChatMessageItem(text: text, isUser: true));
      _isSending = true;
    });
    _scrollToBottom();

    final reply = await _service.askProcedures(text, forceBm: _isBm);

    if (!mounted) return;
    setState(() {
      _isSending = false;
      _messages.add(
        ChatMessageItem(
          text: reply.text,
          isUser: false,
          status: reply.status,
          matchedTopics: reply.matchedTopics,
        ),
      );
    });
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final starterPrompts = _isBm ? _starterPromptsBm : _starterPromptsEn;

    return Column(
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          decoration: BoxDecoration(
            color: Colors.blue.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.blue.shade100),
          ),
          child: Row(
            children: [
              Icon(
                Icons.verified_user_outlined,
                color: Colors.blue.shade700,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _isBm
                      ? 'Tanya soalan keselamatan banjir berdasarkan prosedur kecemasan rasmi.'
                      : 'Ask flood safety questions grounded in approved emergency procedures.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.blue.shade900,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: () => setState(() => _isBm = !_isBm),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: Text(_isBm ? 'EN' : 'BM'),
              ),
            ],
          ),
        ),
        if (_messages.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: starterPrompts
                    .map(
                      (prompt) => ActionChip(
                        label: Text(prompt),
                        onPressed: () => _sendQuestion(prompt),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        Expanded(
          child: _messages.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.support_agent_rounded,
                          size: 48,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _isBm
                              ? 'Pembantu Keselamatan Banjir AI'
                              : 'AI Flood Safety Assistant',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _isBm
                              ? 'Tanya dalam Bahasa Melayu atau English tentang pertolongan cemas, pemindahan, makanan, atau haiwan peliharaan.'
                              : 'Ask in English or Bahasa Melayu about first aid, evacuation, food & water safety, or pets.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: _messages.length + (_isSending ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (_isSending && index == _messages.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              _isBm
                                  ? 'Menyemak prosedur kecemasan...'
                                  : 'Checking approved procedures...',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    final msg = _messages[index];
                    final showSavedTopicsAction =
                        !msg.isUser &&
                        (msg.status == ChatbotResponseStatus.offline ||
                            msg.status ==
                                ChatbotResponseStatus.outsideProcedures) &&
                        widget.onOpenSavedTopics != null;

                    return Column(
                      crossAxisAlignment: msg.isUser
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      children: [
                        MessageBubble(message: msg),
                        if (showSavedTopicsAction)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: OutlinedButton.icon(
                              onPressed: widget.onOpenSavedTopics,
                              icon: const Icon(
                                Icons.menu_book_outlined,
                                size: 18,
                              ),
                              label: Text(
                                _isBm
                                    ? 'Buka Topik Disimpan'
                                    : 'Open Saved Topics',
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendQuestion(),
                    decoration: InputDecoration(
                      hintText: _isBm
                          ? 'Tanya dalam BM atau English...'
                          : 'Ask in English or Bahasa Melayu...',
                      filled: true,
                      fillColor: Colors.grey.shade100,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _isSending ? null : () => _sendQuestion(),
                  icon: const Icon(Icons.send),
                  tooltip: _isBm ? 'Hantar' : 'Send',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
