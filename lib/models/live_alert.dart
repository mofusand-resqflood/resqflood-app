// ResQFlood | First Responder | Home
// RQF-366: One item in the Live Alerts feed.
// RQF-388: Verified hazard pins (electrical / swift-water / structural)
//          appear as hazard alerts with severity and note, without personal data.
//
// Three kinds of rows become alerts:
//  * case_updates: the resident quick updates (Water Rising, Someone Injured,
//    Need Medicine, We Have Moved). They are written by the resident app as a
//    note that starts with "QUICK UPDATE: <label>".
//  * blocked_roads: a verified road closure, or a hazard pin when hazard_type is set.
//  * panic_alerts: a station member pressed the panic button (RQF-361).
//  * urgent_needs: a shelter manager flagged an urgent need (RQF-431).
//  * tactical_alerts: a responder tapped a one-tap tactical alert (RQF-446).
import 'package:flutter/material.dart';

import 'panic_alert.dart';
import 'urgent_need.dart';

enum LiveAlertType {
  waterRising,
  medicalNeed,
  weHaveMoved,
  roadClosure,
  panic,
  urgentNeed,
  tactical,
}

/// RQF-446: the canned alerts a responder can send with one tap.
enum TacticalAlertPreset {
  needSecondBoat('need_second_boat', 'Need 2nd Boat', Icons.directions_boat),
  roadCutOff('road_cut_off', 'Road Cut Off', Icons.remove_road),
  medicalEscortNeeded(
    'medical_escort_needed',
    'Medical Escort Needed',
    Icons.medical_services,
  ),
  lzClear('lz_clear', 'LZ Clear', Icons.flight_land);

  const TacticalAlertPreset(this.value, this.label, this.icon);

  /// Value saved in `tactical_alerts.alert_type`.
  final String value;

  /// Text on the button and in the station feed.
  final String label;
  final IconData icon;

  static TacticalAlertPreset? fromValue(Object? value) {
    for (final preset in values) {
      if (preset.value == value) return preset;
    }
    return null;
  }
}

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
    this.hazardType,
    this.severity,
  });

  /// Unique in the feed, for example `update:<uuid>`, `road:<uuid>` or `hazard:<uuid>`.
  final String id;
  final LiveAlertType type;
  final String title;
  final String message;
  final DateTime timestamp;

  /// The request this alert belongs to. Only resident updates have one.
  final String? requestId;

  /// Set only for panic alerts, so the feed can show the full panic card.
  final PanicAlert? panic;

  /// RQF-388: hazard type when this alert came from a hazard pin.
  final String? hazardType;

  /// RQF-388: hazard severity (critical / high / medium / low).
  final String? severity;

  bool get isHazard => hazardType != null && hazardType!.trim().isNotEmpty;

  String get hazardLabel =>
      (hazardType ?? '').replaceAll('_', ' ').trim();

  IconData get icon {
    if (isHazard) {
      return switch (hazardType) {
        'fallen_power_line' => Icons.power_off,
        'live_wire' => Icons.bolt,
        'strong_current' => Icons.waves,
        'collapsed_structure' => Icons.foundation,
        'culvert_damage' => Icons.water_damage,
        _ => Icons.warning_amber_rounded,
      };
    }
    return switch (type) {
      LiveAlertType.waterRising => Icons.water,
      LiveAlertType.medicalNeed => Icons.medical_services_outlined,
      LiveAlertType.weHaveMoved => Icons.directions_walk,
      LiveAlertType.roadClosure => Icons.block,
      LiveAlertType.panic => Icons.sos,
      LiveAlertType.urgentNeed => Icons.campaign,
      LiveAlertType.tactical => Icons.cell_tower,
    };
  }

  Color get color {
    if (isHazard) {
      return switch (hazardType) {
        'fallen_power_line' || 'live_wire' => Colors.amber.shade800,
        'strong_current' => Colors.blue.shade800,
        'collapsed_structure' || 'culvert_damage' =>
        Colors.deepOrange.shade800,
        _ => Colors.deepPurple,
      };
    }
    return switch (type) {
      LiveAlertType.waterRising => Colors.blue,
      LiveAlertType.medicalNeed => Colors.red,
      LiveAlertType.weHaveMoved => Colors.teal,
      LiveAlertType.roadClosure => Colors.deepOrange,
      LiveAlertType.panic => Colors.red.shade900,
      LiveAlertType.urgentNeed => Colors.red.shade700,
      LiveAlertType.tactical => Colors.indigo,
    };
  }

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
      message: lines.length > 1
          ? lines[1]
          : lines.first.substring(prefix.length).trim(),
      timestamp: createdAt,
      requestId: row['request_id']?.toString(),
    );
  }

  /// A verified road closure or hazard pin from a `blocked_roads` row.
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
    final hazardType = '${row['hazard_type'] ?? ''}'.trim();

    // RQF-388: hazard pin.
    if (hazardType.isNotEmpty) {
      final severity = '${row['severity'] ?? 'medium'}'.trim().toUpperCase();
      final infra = '${row['infrastructure_tag'] ?? ''}'.trim();
      final location = road.isEmpty ? 'Hazard location' : road;
      final parts = <String>[
        location,
        'Severity: $severity',
        if (infra.isNotEmpty) 'Infra: ${infra.replaceAll('_', ' ')}',
        if (note.isNotEmpty) note,
      ];

      return LiveAlert(
        id: 'hazard:$id',
        type: LiveAlertType.roadClosure,
        title: 'HAZARD: ${hazardType.replaceAll('_', ' ').toUpperCase()}',
        message: parts.join(' · '),
        timestamp: at,
        hazardType: hazardType,
        severity: severity,
      );
    }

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

  /// RQF-431: "Broadcast Urgent Need" from a shelter, an `urgent_needs` row.
  static LiveAlert? fromUrgentNeed(Map<String, dynamic> row) {
    final id = row['id']?.toString();
    final at = DateTime.tryParse('${row['created_at']}');
    if (id == null || at == null) return null;

    final need = UrgentNeedType.labelFor(row['need_type']?.toString());
    final people = row['people_count'];
    final details = '${row['details'] ?? ''}'.trim();

    return LiveAlert(
      id: 'need:$id',
      type: LiveAlertType.urgentNeed,
      title: 'Urgent need: $need',
      message: [
        '${row['shelter_name'] ?? 'Shelter'}',
        if (people != null) '$people people',
        if (details.isNotEmpty) details,
      ].join(' · '),
      timestamp: at,
    );
  }

  /// RQF-446: a one-tap tactical alert, a `tactical_alerts` row.
  /// The time shown is when the responder tapped the button, so an alert
  /// that waited offline is not shown as new.
  static LiveAlert? fromTacticalAlert(Map<String, dynamic> row) {
    final id = row['id']?.toString();
    final preset = TacticalAlertPreset.fromValue(row['alert_type']);
    final at =
        DateTime.tryParse('${row['tapped_at']}') ??
        DateTime.tryParse('${row['created_at']}');
    if (id == null || preset == null || at == null) return null;

    final team = '${row['team_name'] ?? ''}'.trim();
    final member = '${row['member_name'] ?? ''}'.trim();
    final latitude = row['latitude'];
    final longitude = row['longitude'];
    final lastKnown = row['location_is_last_known'] == true;

    return LiveAlert(
      id: 'tactical:$id',
      type: LiveAlertType.tactical,
      title: preset.label,
      message: [
        team.isEmpty ? 'No team' : team,
        if (member.isNotEmpty) member,
        if (latitude is num && longitude is num)
          'GPS ${latitude.toStringAsFixed(5)}, '
              '${longitude.toStringAsFixed(5)}'
              '${lastKnown ? ' (last known)' : ''}'
        else
          'GPS not available',
      ].join(' · '),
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