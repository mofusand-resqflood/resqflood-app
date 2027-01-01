import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/emergency_helpline.dart';
import '../models/saved_topic.dart';

/// A single checkable item inside a Go-Bag category (RQF-340).
class GoBagItem {
  const GoBagItem({
    required this.id,
    required this.labelEn,
    required this.labelBm,
  });

  final String id;
  final String labelEn;
  final String labelBm;

  factory GoBagItem.fromJson(Map<String, dynamic> json) {
    return GoBagItem(
      id: (json['id'] ?? '').toString(),
      labelEn: (json['label_en'] ?? '').toString(),
      labelBm: (json['label_bm'] ?? '').toString(),
    );
  }
}

/// A group of Go-Bag checklist items (documents, medicine, power, food, hygiene).
class GoBagCategory {
  const GoBagCategory({
    required this.id,
    required this.titleEn,
    required this.titleBm,
    required this.items,
  });

  final String id;
  final String titleEn;
  final String titleBm;
  final List<GoBagItem> items;

  factory GoBagCategory.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = rawItems is List
        ? rawItems
              .map(
                (e) => GoBagItem.fromJson(Map<String, dynamic>.from(e as Map)),
              )
              .toList()
        : const <GoBagItem>[];

    return GoBagCategory(
      id: (json['id'] ?? '').toString(),
      titleEn: (json['title_en'] ?? '').toString(),
      titleBm: (json['title_bm'] ?? '').toString(),
      items: items,
    );
  }
}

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

  /// Loads the offline flood readiness / go-bag checklist from evacuation.json.
  Future<List<GoBagCategory>> getGoBagChecklist() async {
    try {
      final response = await rootBundle.loadString(
        'assets/topics/evacuation.json',
      );
      final data = jsonDecode(response);
      final list = data is Map ? data['go_bag_checklist'] : null;
      if (list is List) {
        return list
            .map(
              (e) =>
                  GoBagCategory.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList();
      }
    } catch (e) {
      debugPrint('Error loading go_bag_checklist from evacuation.json: $e');
    }

    return const [];
  }

  /// Loads emergency helplines from bundled assets so they work offline.
  Future<List<EmergencyHelpline>> getEmergencyHelplines() async {
    try {
      final response = await rootBundle.loadString(
        'assets/topics/emergency_helplines.json',
      );
      final data = jsonDecode(response);
      final list = data is Map ? data['helplines'] : null;
      if (list is List) {
        return list
            .map(
              (e) => EmergencyHelpline.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList();
      }
    } catch (e) {
      debugPrint('Error loading emergency_helplines.json: $e');
    }

    // Fallback to evacuation.json embedded helplines
    try {
      final response = await rootBundle.loadString(
        'assets/topics/evacuation.json',
      );
      final data = jsonDecode(response);
      final list = data is Map ? data['helplines'] : null;
      if (list is List) {
        return list
            .map(
              (e) => EmergencyHelpline.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList();
      }
    } catch (e) {
      debugPrint('Error loading fallback helplines from evacuation.json: $e');
    }

    return const [];
  }
}
