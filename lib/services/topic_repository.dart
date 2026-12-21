import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/emergency_helpline.dart';
import '../models/saved_topic.dart';

class TopicRepository {
  Future<List<SavedTopic>> getSavedTopics() async {
    final files = [
      'assets/topics/food_safety.json',
      'assets/topics/first_aid.json',
      'assets/topics/pets.json',
      'assets/topics/evacuation.json',
    ];

    final List<SavedTopic> topics = [];

    for (final path in files) {
      try {
        final response = await rootBundle.loadString(path);
        final data = jsonDecode(response);
        if (data is Map<String, dynamic>) {
          topics.add(SavedTopic.fromJson(data));
        }
      } catch (e) {
        debugPrint('Error loading $path: $e');
      }
    }

    return topics;
  }

  /// Loads emergency helplines from bundled assets so they work offline.
  Future<List<EmergencyHelpline>> getEmergencyHelplines() async {
    try {
      final response =
      await rootBundle.loadString('assets/topics/emergency_helplines.json');
      final data = jsonDecode(response);
      final list = data is Map ? data['helplines'] : null;
      if (list is List) {
        return list
            .map((e) => EmergencyHelpline.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (e) {
      debugPrint('Error loading emergency_helplines.json: $e');
    }

    // Fallback to evacuation.json embedded helplines
    try {
      final response = await rootBundle.loadString('assets/topics/evacuation.json');
      final data = jsonDecode(response);
      final list = data is Map ? data['helplines'] : null;
      if (list is List) {
        return list
            .map((e) => EmergencyHelpline.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (e) {
      debugPrint('Error loading fallback helplines from evacuation.json: $e');
    }

    return const [];
  }
}