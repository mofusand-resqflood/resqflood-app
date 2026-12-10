import 'package:flutter/material.dart';
import 'package:resqflood_app/models/saved_topic.dart';

class TopicDetailScreen extends StatefulWidget {
  final SavedTopic topic;

  const TopicDetailScreen({super.key, required this.topic});

  @override
  State<TopicDetailScreen> createState() => _TopicDetailScreenState();
}

class _TopicDetailScreenState extends State<TopicDetailScreen> {
  bool _isEnglish = true;

  IconData get _topicIcon {
    switch (widget.topic.id) {
      case 'food_safety': return Icons.restaurant_menu;
      case 'first_aid': return Icons.health_and_safety;
      case 'pets': return Icons.pets;
      case 'evacuation': return Icons.directions_run;
      default: return Icons.article;
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _isEnglish ? widget.topic.titleEn : widget.topic.titleBm;
    final content = _isEnglish ? widget.topic.contentEn : widget.topic.contentBm;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text('Guide Details', style: textTheme.titleMedium),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 10.0),
            child: ElevatedButton(
              onPressed: () {
                setState(() {
                  _isEnglish = !_isEnglish;
                });
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _isEnglish ? Colors.blue.shade700 : Colors.green.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: Text(
                _isEnglish ? 'BM' : 'EN',
                style: textTheme.labelLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(_topicIcon, size: 48, color: Colors.blue.shade700),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 32),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Text(
                content,
                style: textTheme.bodyLarge?.copyWith(
                  height: 1.6,
                  color: Colors.grey.shade800,
                ),
              ),
            ),

            const SizedBox(height: 24),

            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle, size: 16, color: Colors.green.shade600),
                  const SizedBox(width: 6),
                  Text(
                    'Available offline',
                    style: textTheme.labelSmall?.copyWith(color: Colors.green.shade700, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}