// ResQFlood | First Responder | Home
// RQF-366: One item in the Live Alerts feed.
//
// Three kinds of rows become alerts:
//  * case_updates: the resident quick updates (Water Rising, Someone Injured,
//    Need Medicine, We Have Moved). They are written by the resident app as a
//    note that starts with "QUICK UPDATE: <label>".
//  * blocked_roads: a road closure that has been verified.
//  * panic_alerts: a station member pressed the panic button (RQF-361).
import 'package:flutter/material.dart';
 
import 'panic_alert.dart';
 
enum LiveAlertType { waterRising, medicalNeed, weHaveMoved, roadClosure, panic }
 
@immutable
class LiveAlert {
  const LiveAlert({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.timestamp,
    this.requestId,
    this.panic,
  });
 
  /// Unique in the feed, for example `update:<uuid>` or `road:<uuid>`.
  final String id;
  final LiveAlertType type;
  final String title;
  final String message;
  final DateTime timestamp;
 
  /// The request this alert belongs to. Only resident updates have one.
  final String? requestId;
 
  /// Set only for panic alerts, so the feed can show the full panic card.
  final PanicAlert? panic;
 
  IconData get icon => switch (type) {
    LiveAlertType.waterRising => Icons.water,
    LiveAlertType.medicalNeed => Icons.medical_services_outlined,
    LiveAlertType.weHaveMoved => Icons.directions_walk,
    LiveAlertType.roadClosure => Icons.block,
    LiveAlertType.panic => Icons.sos,
  };
 
  Color get color => switch (type) {
    LiveAlertType.waterRising => Colors.blue,
    LiveAlertType.medicalNeed => Colors.red,
    LiveAlertType.weHaveMoved => Colors.teal,
    LiveAlertType.roadClosure => Colors.deepOrange,
    LiveAlertType.panic => Colors.red.shade900,
  };
 
  /// A resident quick update from a `case_updates` row.
  /// Returns null for any other kind of update (for example responder status
  /// notes), so they never appear in the feed.
  static LiveAlert? fromCaseUpdate(Map<String, dynamic> row) {
    final id = row['id']?.toString();
    final createdAt = DateTime.tryParse('${row['created_at']}');
    final lines = '${row['note'] ?? ''}'
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (id == null || createdAt == null || lines.isEmpty) return null;
 
    const prefix = 'QUICK UPDATE:';
    if (!lines.first.toUpperCase().startsWith(prefix)) return null;
    final label = lines.first.substring(prefix.length).trim().toLowerCase();
 
    final LiveAlertType type;
    final String title;
    if (label == 'water rising') {
      type = LiveAlertType.waterRising;
      title = 'Water Rising';
    } else if (label == 'someone injured' || label == 'need medicine') {
      type = LiveAlertType.medicalNeed;
      title = 'Medical Need';
    } else if (label == 'we have moved') {
      type = LiveAlertType.weHaveMoved;
      title = 'We Have Moved';
    } else {
      return null;
    }
 
    return LiveAlert(
      id: 'update:$id',
      type: type,
      title: title,
      message: lines.length > 1 ? lines[1] : lines.first.substring(prefix.length).trim(),
      timestamp: createdAt,
      requestId: row['request_id']?.toString(),
    );
  }
 
  /// A verified road closure from a `blocked_roads` row.
  /// Returns null for roads that are still waiting for verification.
  static LiveAlert? fromBlockedRoad(Map<String, dynamic> row) {
    if ('${row['status']}' != 'verified') return null;
    final id = row['id']?.toString();
    final at =
        DateTime.tryParse('${row['verified_at']}') ??
        DateTime.tryParse('${row['created_at']}');
    if (id == null || at == null) return null;
 
    final road = '${row['road_name'] ?? ''}'.trim();
    final note = '${row['note'] ?? ''}'.trim();
    final message = road.isEmpty
        ? 'Road reported blocked'
        : (note.isEmpty ? road : '$road · $note');
 
    return LiveAlert(
      id: 'road:$id',
      type: LiveAlertType.roadClosure,
      title: 'Road closed',
      message: message,
      timestamp: at,
    );
  }
 
  /// A panic alert from a station member.
  static LiveAlert fromPanic(PanicAlert alert) {
    return LiveAlert(
      id: 'panic:${alert.id}',
      type: LiveAlertType.panic,
      title: 'PANIC',
      message: '${alert.displayName} needs backup',
      timestamp: alert.triggeredAt,
      panic: alert,
    );
  }
}
 