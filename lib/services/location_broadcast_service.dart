import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'session_work.dart';

enum ResponderMissionStatus {
  idle('idle'),
  enRoute('en_route'),
  onScene('on_scene'),
  transporting('transporting'),
  completed('completed'),
  offDuty('off_duty');

  const ResponderMissionStatus(this.dbValue);

  final String dbValue;

  String get label => switch (this) {
    idle => 'Standby',
    enRoute => 'En Route',
    onScene => 'On Scene',
    transporting => 'Transporting',
    completed => 'Completed',
    offDuty => 'Off Duty',
  };

  bool get isActiveMission =>
      this == enRoute || this == onScene || this == transporting;

  String? get requestStatus => switch (this) {
    enRoute => 'on_the_way',
    onScene => 'on_scene',
    transporting => 'transporting',
    completed => 'rescued',
    idle || offDuty => null,
  };

  static ResponderMissionStatus fromDb(String? value) => values.firstWhere(
    (status) => status.dbValue == value,
    orElse: () => idle,
  );
}

class TeamLocationPayload {
  const TeamLocationPayload({
    required this.teamId,
    required this.stationId,
    required this.responderId,
    required this.missionStatus,
    required this.isOnDuty,
    required this.isBroadcasting,
    required this.latitude,
    required this.longitude,
    required this.recordedAt,
    this.requestId,
    this.accuracyMeters,
    this.heading,
    this.speedMps,
  });

  final String teamId;
  final String stationId;
  final String responderId;
  final String? requestId;
  final ResponderMissionStatus missionStatus;
  final bool isOnDuty;
  final bool isBroadcasting;
  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final double? heading;
  final double? speedMps;
  final DateTime recordedAt;

  Map<String, dynamic> toUpsertMap() => {
    'team_id': teamId,
    'station_id': stationId,
    'responder_id': responderId,
    'request_id': requestId,
    'mission_status': missionStatus.dbValue,
    'is_on_duty': isOnDuty,
    'is_broadcasting': isBroadcasting,
    'latitude': latitude,
    'longitude': longitude,
    'accuracy_m': accuracyMeters,
    'heading': heading,
    'speed_mps': speedMps,
    'recorded_at': recordedAt.toUtc().toIso8601String(),
  };
}

class BroadcastBatteryReport {
  const BroadcastBatteryReport({
    required this.duration,
    required this.interval,
    required this.totalBroadcasts,
    required this.estimatedBatteryDrainPercent,
  });

  final Duration duration;
  final Duration interval;
  final int totalBroadcasts;
  final double estimatedBatteryDrainPercent;

  bool get isWithinBudget => estimatedBatteryDrainPercent < 3.0;
}

typedef TeamPositionReader = Future<Position?> Function();

typedef TeamLocationUpsertWriter = Future<void> Function(
  Map<String, dynamic> row,
);

typedef RequestStatusWriter = Future<void> Function(
  String requestId,
  String status,
  String note,
);

class LocationBroadcastService extends ChangeNotifier {
  LocationBroadcastService({
    SupabaseClient? supabaseClient,
    TeamPositionReader? positionReader,
    TeamLocationUpsertWriter? upsertWriter,
    RequestStatusWriter? requestStatusWriter,
    Duration broadcastInterval = const Duration(seconds: 30),
  }) : _client = supabaseClient,
       _positionReader = positionReader,
       _upsertWriter = upsertWriter,
       _requestStatusWriter = requestStatusWriter,
       _broadcastInterval = broadcastInterval {
    _instances.add(this);
  }

  static const defaultBroadcastInterval = Duration(seconds: 30);
  static final Set<LocationBroadcastService> _instances = {};

  final SupabaseClient? _client;
  final TeamPositionReader? _positionReader;
  final TeamLocationUpsertWriter? _upsertWriter;
  final RequestStatusWriter? _requestStatusWriter;
  final Duration _broadcastInterval;

  Timer? _periodicTimer;
  bool _disposed = false;
  bool _isSending = false;

  int _sessionGeneration = SessionWork.generation;
  int _revision = 0;

  String? _teamId;
  String _stationId = '';
  String? _responderId;
  String? _requestId;

  ResponderMissionStatus _status = ResponderMissionStatus.idle;
  bool _isOnDuty = true;

  TeamLocationPayload? _lastBroadcast;
  String? _lastError;
  int _broadcastCount = 0;

  String? get teamId => _teamId;
  String? get requestId => _requestId;
  ResponderMissionStatus get status => _status;
  bool get isOnDuty => _isOnDuty;

  bool get hasValidTeam => _teamId != null && _teamId!.trim().isNotEmpty;

  bool get isBroadcasting =>
      _isOnDuty &&
      hasValidTeam &&
      _status.isActiveMission &&
      _periodicTimer != null;

  TeamLocationPayload? get lastBroadcast => _lastBroadcast;
  String? get lastError => _lastError;
  int get broadcastCount => _broadcastCount;
  Duration get broadcastInterval => _broadcastInterval;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _stopTimer() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
  }

  static void stopAllForLogout() {
    for (final service in _instances.toList()) {
      service._stopTimer();
      service._revision++;
      service._broadcastCount = 0;
      service._teamId = null;
      service._responderId = null;
      service._requestId = null;
      service._stationId = '';
      service._lastBroadcast = null;
      service._lastError = null;
      service._status = ResponderMissionStatus.offDuty;
      service._isOnDuty = false;
      service._notify();
    }
  }

  void configureTeam({
    required String teamId,
    String stationId = '',
    String? responderId,
  }) {
    final normalizedTeamId = teamId.trim();

    if (normalizedTeamId.isEmpty) {
      throw ArgumentError.value(
        teamId,
        'teamId',
        'A real team ID is required.',
      );
    }

    _revision++;
    _sessionGeneration = SessionWork.generation;
    _teamId = normalizedTeamId;
    _stationId = stationId.trim();
    _responderId = responderId ?? _resolveCurrentUserId();
    _lastError = null;
    _notify();
  }

  /// Clears team identity when the signed-in responder has no assignment.
  ///
  /// This prevents accidental writes using a fabricated team identifier.
  void clearTeam() {
    _revision++;
    _stopTimer();
    _teamId = null;
    _stationId = '';
    _lastBroadcast = null;
    _lastError = null;
    _notify();
  }

  Future<void> _writeMissionProgress(String requestId, String status) async {
    final note = switch (status) {
      'on_the_way' => 'Rescue team is on the way.',
      'on_scene' => 'Rescue team has arrived at the location.',
      'transporting' => 'Resident is being transported.',
      'rescued' => 'Rescue operation completed.',
      _ => 'Rescue progress updated.',
    };

    if (_requestStatusWriter != null) {
      await _requestStatusWriter(requestId, status, note);
      return;
    }

    await (_client ?? Supabase.instance.client).rpc(
      'update_responder_request_status',
      params: {'p_request_id': requestId, 'p_status': status, 'p_note': note},
    );
  }

  Future<TeamLocationPayload?> onMissionStatusUpdated(
    ResponderMissionStatus nextStatus, {
    String? requestId,
    String? teamId,
    String? stationId,
    String? responderId,
  }) async {
    if (teamId != null) {
      final normalizedTeamId = teamId.trim();

      if (normalizedTeamId.isNotEmpty) {
        _teamId = normalizedTeamId;
      }
    }

    if (stationId != null) {
      _stationId = stationId.trim();
    }

    if (responderId != null && responderId.trim().isNotEmpty) {
      _responderId = responderId.trim();
    }

    if (requestId != null) {
      _requestId = requestId;
    }

    _status = nextStatus;

    if (nextStatus == ResponderMissionStatus.offDuty) {
      _isOnDuty = false;
    }

    final generation = _sessionGeneration;
    final revision = _revision;
    final activeRequestId = _requestId;
    final requestStatus = nextStatus.requestStatus;

    String? progressError;

    if (requestStatus != null &&
        activeRequestId != null &&
        activeRequestId.trim().isNotEmpty) {
      try {
        await SessionWork.write(
          generation,
          () => _writeMissionProgress(activeRequestId, requestStatus),
          userId: _resolveResponderId(),
        );
      } catch (error) {
        progressError = error.toString();
      }
    }

    if (_disposed || revision != _revision) {
      return null;
    }

    final broadcast = _isOnDuty && hasValidTeam && _status.isActiveMission;

    if (broadcast) {
      _startTimerIfNeeded();
    } else {
      _stopTimer();
    }

    final payload = hasValidTeam
        ? await _sendLocationSnapshot(isBroadcastingFlag: broadcast)
        : null;

    if (_status == ResponderMissionStatus.completed) {
      _requestId = null;
    }

    if (progressError != null) {
      _lastError = 'Progress update failed: $progressError';
    }

    _notify();
    return payload;
  }

  /// Updates local GPS broadcasting state.
  ///
  /// Persistent duty status must be saved through DutyStatusService.
  /// This method deliberately does not write to team_locations when the
  /// responder has no configured team.
  Future<TeamLocationPayload?> setOnDuty(bool onDuty) async {
    if (_disposed) return null;

    _isOnDuty = onDuty;

    if (onDuty && _status == ResponderMissionStatus.offDuty) {
      _status = ResponderMissionStatus.idle;
    } else if (!onDuty) {
      _status = ResponderMissionStatus.offDuty;
    }

    final broadcast = onDuty && hasValidTeam && _status.isActiveMission;

    if (broadcast) {
      _startTimerIfNeeded();
    } else {
      _stopTimer();
    }

    if (!hasValidTeam) {
      _lastError = null;
      _notify();
      return null;
    }

    if (!onDuty || broadcast) {
      final payload = await _sendLocationSnapshot(
        isBroadcastingFlag: broadcast,
      );

      _notify();
      return payload;
    }

    _notify();
    return _lastBroadcast;
  }

  void stopBroadcasting() {
    _stopTimer();
    _notify();
  }

  BroadcastBatteryReport estimate30MinBatteryUsage({
    Duration duration = const Duration(minutes: 30),
  }) {
    final ticks = (duration.inMilliseconds / _broadcastInterval.inMilliseconds)
        .floor();

    return BroadcastBatteryReport(
      duration: duration,
      interval: _broadcastInterval,
      totalBroadcasts: ticks,
      estimatedBatteryDrainPercent: double.parse(
        (ticks * 0.025).toStringAsFixed(2),
      ),
    );
  }

  void _startTimerIfNeeded() {
    if (_disposed ||
        !hasValidTeam ||
        !_isOnDuty ||
        !_status.isActiveMission ||
        _periodicTimer?.isActive == true) {
      return;
    }

    _periodicTimer = Timer.periodic(_broadcastInterval, (_) {
      if (!_isOnDuty ||
          !hasValidTeam ||
          !_status.isActiveMission ||
          !SessionWork.allows(
            _sessionGeneration,
            userId: _resolveResponderId(),
          )) {
        _stopTimer();
        _notify();
        return;
      }

      unawaited(_sendLocationSnapshot(isBroadcastingFlag: true));
    });
  }

  Future<TeamLocationPayload?> _sendLocationSnapshot({
    required bool isBroadcastingFlag,
  }) async {
    if (_disposed || !hasValidTeam) return null;
    if (_isSending) return _lastBroadcast;

    final generation = _sessionGeneration;
    final revision = _revision;
    final team = _resolveTeamId();
    final responder = _resolveResponderId();

    bool current() =>
        !_disposed &&
        revision == _revision &&
        SessionWork.allows(generation, userId: responder);

    if (!current()) {
      _stopTimer();
      return null;
    }

    if (team == null || responder == null) {
      _lastError = 'Missing configured team or responder identity.';
      _notify();
      return null;
    }

    _isSending = true;

    try {
      final position = await _readCurrentPosition();

      if (!current()) return null;

      if (position == null) {
        _lastError = 'Current GPS coordinates unavailable.';
        return null;
      }

      final payload = TeamLocationPayload(
        teamId: team,
        stationId: _stationId,
        responderId: responder,
        requestId: _requestId,
        missionStatus: _status,
        isOnDuty: _isOnDuty,
        isBroadcasting: isBroadcastingFlag,
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: position.accuracy,
        heading: position.heading >= 0 ? position.heading : null,
        speedMps: position.speed >= 0 ? position.speed : null,
        recordedAt: position.timestamp,
      );

      final written = await SessionWork.write(
        generation,
        () => _writeUpsert(payload.toUpsertMap()),
        userId: responder,
      );

      if (!written || !current()) return null;

      _lastBroadcast = payload;
      _lastError = null;
      _broadcastCount++;
      _notify();

      return payload;
    } catch (error) {
      if (!current()) return null;

      _lastError = error.toString();
      _notify();
      return null;
    } finally {
      _isSending = false;
    }
  }

  Future<Position?> _readCurrentPosition() async {
    if (_positionReader != null) {
      return _positionReader();
    }

    if (!await Geolocator.isLocationServiceEnabled()) {
      return null;
    }

    var permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      return null;
    }

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        distanceFilter: 10,
        timeLimit: Duration(seconds: 12),
      ),
    );
  }

  Future<void> _writeUpsert(Map<String, dynamic> row) async {
    if (_upsertWriter != null) {
      await _upsertWriter(row);
      return;
    }

    await (_client ?? Supabase.instance.client)
        .from('team_locations')
        .upsert(row, onConflict: 'team_id');
  }

  String? _resolveCurrentUserId() {
    try {
      return (_client ?? Supabase.instance.client).auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  String? _resolveResponderId() {
    final id = _responderId ?? _resolveCurrentUserId();

    return id == null || id.trim().isEmpty ? null : id.trim();
  }

  String? _resolveTeamId() {
    final id = _teamId?.trim();

    if (id == null || id.isEmpty) {
      return null;
    }

    return id;
  }

  @override
  void dispose() {
    _disposed = true;
    _instances.remove(this);
    _stopTimer();
    _lastBroadcast = null;
    _lastError = null;
    super.dispose();
  }
}
