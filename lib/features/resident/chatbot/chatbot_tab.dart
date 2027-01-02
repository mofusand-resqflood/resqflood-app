import 'package:flutter/material.dart';

import '../../../models/saved_topic.dart';
import '../../../services/chatbot_service.dart';
import '../../../services/topic_repository.dart';
import 'chatbot_screen.dart';
import 'topic_detail_screen.dart';

enum AskTabSection {
  savedTopics,
  askAi,
}

class ChatbotTab extends StatefulWidget {
  const ChatbotTab({
    super.key,
    this.initialSection = AskTabSection.savedTopics,
    this.chatbotService,
    this.topicRepository,
  });

  final AskTabSection initialSection;
  final ChatbotService? chatbotService;
  final TopicRepository? topicRepository;

  @override
  State<ChatbotTab> createState() => _ChatbotTabState();
}

class _ChatbotTabState extends State<ChatbotTab> {
  late AskTabSection _selectedSection;
  late final Future<List<SavedTopic>> _topicsFuture;

  @override
  void initState() {
    super.initState();
    _selectedSection = widget.initialSection;
    final repo = widget.topicRepository ?? TopicRepository();
    _topicsFuture = repo.getSavedTopics();
  }

  void _switchSection(AskTabSection section) {
    if (_selectedSection == section) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _selectedSection = section;
    });
  }

  Map<String, dynamic> _getTopicStyle(String id) {
    switch (id) {
      case 'food_safety':
        return {'icon': Icons.restaurant_menu, 'color': Colors.orange};
      case 'first_aid':
        return {'icon': Icons.health_and_safety, 'color': Colors.red};
      case 'pets':
        return {'icon': Icons.pets, 'color': Colors.brown};
      case 'evacuation':
        return {'icon': Icons.directions_run, 'color': Colors.blue};
      default:
        return {'icon': Icons.article, 'color': Colors.grey};
    }
  }

  Widget _buildSavedTopicsSection(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return FutureBuilder<List<SavedTopic>>(
      future: _topicsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        final topics = snapshot.data ?? [];
        if (topics.isEmpty) {
          return const Center(child: Text('No topics found.'));
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Available Offline',
              style: textTheme.labelMedium?.copyWith(
                color: Colors.grey,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            ...topics.map((topic) {
              final style = _getTopicStyle(topic.id);
              return Padding(
                padding: const EdgeInsets.only(bottom: 12.0),
                child: Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: Colors.grey.shade200),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => TopicDetailScreen(topic: topic),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: style['color'].withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              style['icon'],
                              color: style['color'],
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  topic.titleEn,
                                  style: textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  topic.titleBm,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right,
                            color: Colors.grey.shade400,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: Text(
          'Ask ResQFlood',
          style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: Colors.black,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(54),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<AskTabSection>(
                segments: const [
                  ButtonSegment<AskTabSection>(
                    value: AskTabSection.savedTopics,
                    icon: Icon(Icons.menu_book_outlined, size: 18),
                    label: Text('Saved Topics'),
                  ),
                  ButtonSegment<AskTabSection>(
                    value: AskTabSection.askAi,
                    icon: Icon(Icons.smart_toy_outlined, size: 18),
                    label: Text('Ask the AI'),
                  ),
                ],
                selected: {_selectedSection},
                onSelectionChanged: (selection) {
                  if (selection.isNotEmpty) {
                    _switchSection(selection.first);
                  }
                },
              ),
            ),
          ),
        ),
      ),
      body: IndexedStack(
        index: _selectedSection == AskTabSection.savedTopics ? 0 : 1,
        children: [
          _buildSavedTopicsSection(context),
          ChatbotScreen(
            chatbotService: widget.chatbotService,
            onOpenSavedTopics: () => _switchSection(AskTabSection.savedTopics),
          ),
        ],
      ),
    );
  }
}
