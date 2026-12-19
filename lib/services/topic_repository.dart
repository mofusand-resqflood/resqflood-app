import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:resqflood_app/models/saved_topic.dart';
import 'package:flutter/foundation.dart';

class TopicRepository {
  Future<List<SavedTopic>> getSavedTopics() async {
    final files = [
      'assets/topics/food_safety.json',
      'assets/topics/first_aid.json',
      'assets/topics/pets.json',
      'assets/topics/evacuation.json',
    ];

    List<SavedTopic> topics = [];

    for (String path in files) {
      try {
        final String response = await rootBundle.loadString(path);
        final data = jsonDecode(response);
        topics.add(SavedTopic.fromJson(data));
      } catch (e) {
        debugPrint('Error loading $path: $e');
      }
    }

    return topics;
  }
}