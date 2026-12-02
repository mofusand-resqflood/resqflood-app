import 'dart:math' as math;

import 'sos_request.dart';

class TeamPosition {
  const TeamPosition({
    required this.teamId,
    required this.requestId,
    required this.responderId,
    required this.latitude,
    required this.longitude,
    required this.recordedAt,
    required this.onDuty,
    required this.broadcasting,
    required this.missionStatus,
  });

  final String teamId;
  final String requestId;
  final String responderId;
  final double latitude;
  final double longitude;
  final DateTime recordedAt;
  final bool onDuty;
  final bool broadcasting;
  final String missionStatus;

  static TeamPosition? fromJson(Map<String, dynamic> row) {
    double? number(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse('$v');

    final lat = number(row['latitude']);
    final lon = number(row['longitude']);
    final at = DateTime.tryParse('${row['recorded_at']}');
    final team = row['team_id']?.toString().trim() ?? '';
    final request = row['request_id']?.toString().trim() ?? '';
    final responder = row['responder_id']?.toString().trim() ?? '';

    if (lat == null ||
        lon == null ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 90 ||
        lon.abs() > 180 ||
        at == null ||
        team.isEmpty ||
        request.isEmpty ||
        responder.isEmpty) {
      return null;
    }

    return TeamPosition(
      teamId: team,
      requestId: request,
      responderId: responder,
      latitude: lat,
      longitude: lon,
      recordedAt: at,
      onDuty: row['is_on_duty'] == true,
      broadcasting: row['is_broadcasting'] == true,
      missionStatus: '${row['mission_status']}',
    );
  }

  bool belongsTo(SosRequest request) =>
      request.isActive &&
      request.id == requestId &&
      (request.assignedTeamId != null
          ? request.assignedTeamId == teamId
          : request.assignedResponderId != null &&
                request.assignedResponderId == responderId);

  bool get available =>
      onDuty &&
      broadcasting &&
      const {'en_route', 'on_scene', 'transporting'}.contains(missionStatus);

  bool freshAt(DateTime now) {
    final age = now.difference(recordedAt);
    return age >= const Duration(minutes: -1) &&
        age <= const Duration(minutes: 2);
  }
}

class EtaReading {
  const EtaReading({
    required this.minutes,
    required this.at,
    this.approximate = false,
  });

  final int minutes;
  final DateTime at;
  final bool approximate;

  /// Straight-line fallback at 15 km/h, not road routing or flood prediction.
  static EtaReading? estimate(
    SosRequest request,
    TeamPosition team,
    DateTime now,
  ) {
    if (!request.hasCoordinates ||
        !team.belongsTo(request) ||
        !team.freshAt(now) ||
        !team.available ||
        !team.latitude.isFinite ||
        !team.longitude.isFinite ||
        team.latitude.abs() > 90 ||
        team.longitude.abs() > 180) {
      return null;
    }

    double radians(double degrees) => degrees * math.pi / 180;

    final a = radians(request.latitude!);
    final b = radians(team.latitude);
    final dLat = b - a;
    final dLon = radians(team.longitude - request.longitude!);

    final h =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(a) * math.cos(b) * math.pow(math.sin(dLon / 2), 2);

    final km = 6371 * 2 * math.asin(math.sqrt(h.clamp(0, 1).toDouble()));

    return EtaReading(
      minutes: km < 0.05 ? 0 : (km / 15 * 60).ceil(),
      at: team.recordedAt,
      approximate: true,
    );
  }
}

class LiveEtaState {
  const LiveEtaState({
    required this.now,
    this.request,
    this.team,
    this.eta,
    this.online = true,
    this.teamConnected = false,
    this.etaCurrent = false,
    this.loading = false,
    this.error,
  });

  final DateTime now;
  final SosRequest? request;
  final TeamPosition? team;
  final EtaReading? eta;
  final bool online;
  final bool teamConnected;
  final bool etaCurrent;
  final bool loading;
  final String? error;

  bool get liveTeam =>
      online &&
      request != null &&
      !request!.isCached &&
      teamConnected &&
      team != null &&
      team!.belongsTo(request!) &&
      team!.available &&
      team!.freshAt(now);

  bool get lastKnown =>
      !online ||
      request?.isCached != false ||
      !etaCurrent ||
      eta == null ||
      now.difference(eta!.at) > const Duration(minutes: 2) ||
      eta!.at.difference(now) > const Duration(minutes: 1) ||
      (eta!.approximate && !liveTeam);

  String get etaLabel {
    final requestStale =
        !online ||
        request?.isCached != false ||
        request?.lastConfirmedAt == null ||
        now.difference(request!.lastConfirmedAt!) > const Duration(minutes: 2);

    if (request?.status == 'on_scene') {
      return '${requestStale ? 'Last-known status: ' : ''}'
          'Team at your SOS location';
    }

    if (request?.status == 'transporting') {
      return '${requestStale ? 'Last-known status: ' : ''}'
          'Transport in progress';
    }

    if (eta == null) return 'ETA unavailable';

    final value = eta!.minutes == 0 ? '<1 min' : '${eta!.minutes} min';

    return '${lastKnown ? 'Last-known ETA' : 'ETA'}: '
        '${eta!.approximate ? '~' : ''}$value';
  }

  String get statusLabel {
    if (!online) {
      return 'Offline — showing last-known information';
    }
    if (request?.isCached == true) {
      return 'Reconnecting — showing saved information';
    }
    if (request?.hasAssignment != true) {
      return 'Waiting for a rescue team assignment';
    }
    if (team == null) {
      return 'Team location is not available yet';
    }
    if (!team!.available) {
      return 'Team GPS is paused — last-known position';
    }
    if (!liveTeam) {
      return 'Team GPS is out of date — last-known position';
    }
    return 'Live team GPS';
  }
}
