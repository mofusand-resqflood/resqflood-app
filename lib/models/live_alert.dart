import 'package:flutter/material.dart';

enum AlertType { waterRising, medicalNeed, weHaveMoved, roadClosure, panic }

class LiveAlert {
  final String id;
  final AlertType type;
  final String title;
  final String message;
  final DateTime timestamp;
  final String? caseId; // Used to navigate to the case details

  LiveAlert({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.timestamp,
    this.caseId,
  });

  // Helper to get the right icon and color for the UI
  Map<String, dynamic> get uiData {
    switch (type) {
      case AlertType.waterRising:
        return {'icon': Icons.waves, 'color': Colors.blue};
      case AlertType.medicalNeed:
        return {'icon': Icons.local_hospital, 'color': Colors.red};
      case AlertType.weHaveMoved:
        return {'icon': Icons.directions_run, 'color': Colors.orange};
      case AlertType.roadClosure:
        return {'icon': Icons.block, 'color': Colors.deepOrange};
      case AlertType.panic:
        return {'icon': Icons.warning_amber_rounded, 'color': Colors.purple};
    }
  }
}