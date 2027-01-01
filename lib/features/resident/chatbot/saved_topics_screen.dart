import 'package:flutter/material.dart';
import 'package:resqflood_app/models/saved_topic.dart';
import 'package:resqflood_app/services/topic_repository.dart';

import 'topic_detail_screen.dart';

class SavedTopicsScreen extends StatelessWidget {
  const SavedTopicsScreen({super.key});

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

  @override
  Widget build(BuildContext context) {
    final repository = TopicRepository();
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: Text(
          'Emergency Guides',
          style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: Colors.black,
      ),
      body: FutureBuilder<List<SavedTopic>>(
        future: repository.getSavedTopics(),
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
                            builder: (context) =>
                                TopicDetailScreen(topic: topic),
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
      ),
    );
  }
}
