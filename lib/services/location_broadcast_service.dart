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

  bool get isBroadcasting =>
      _isOnDuty && _status.isActiveMission && _periodicTimer != null;

  TeamLocationPayload? get lastBroadcast => _lastBroadcast;
  String? get lastError => _lastError;
  int get broadcastCount => _broadcastCount;
  Duration get broadcastInterval => _broadcastInterval;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  StreamSubscription<Position>? _keepAlive;

  /// Android stops timers when the screen is locked. A foreground location
  /// service, with its notification, keeps the app running while it shares.
  void _startForegroundService() {
    if (_positionReader != null ||
        _keepAlive != null ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    _keepAlive = Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.medium,
        intervalDuration: _broadcastInterval,
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'ResQFlood is sharing your location',
          notificationText: 'Your team can be seen until the mission ends.',
          enableWakeLock: true,
        ),
      ),
    ).listen((_) {}, onError: (Object _) {});
  }

  void _stopTimer() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
    unawaited(_keepAlive?.cancel());
    _keepAlive = null;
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
    _revision++;
    _sessionGeneration = SessionWork.generation;
    _teamId = teamId.trim();
    _stationId = stationId.trim();
    _responderId = responderId ?? _resolveCurrentUserId();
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

    // Injected writer is used by unit tests.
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
    if (teamId != null && teamId.trim().isNotEmpty) {
      _teamId = teamId.trim();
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

    final broadcast = _isOnDuty && _status.isActiveMission;

    if (broadcast) {
      _startTimerIfNeeded();
    } else {
      _stopTimer();
    }

    final payload = await _sendLocationSnapshot(isBroadcastingFlag: broadcast);

    if (_status == ResponderMissionStatus.completed) {
      _requestId = null;
    }

    if (progressError != null) {
      _lastError = 'Progress update failed: $progressError';
    }

    _notify();
    return payload;
  }

  Future<TeamLocationPayload?> setOnDuty(bool onDuty) async {
    _isOnDuty = onDuty;

    final broadcast = onDuty && _status.isActiveMission;

    if (broadcast) {
      _startTimerIfNeeded();
    } else {
      _stopTimer();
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
    if (_disposed || _periodicTimer?.isActive == true) {
      return;
    }

    _startForegroundService();

    _periodicTimer = Timer.periodic(_broadcastInterval, (_) {
      if (!_isOnDuty ||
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
    if (_disposed) return null;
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
      _lastError = 'Missing responder team identity for GPS broadcast.';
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

    // The database saves it under the responder's real team.
    await (_client ?? Supabase.instance.client).rpc(
      'upsert_team_location',
      params: {'p_row': row},
    );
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
    if (_teamId?.isNotEmpty == true) {
      return _teamId;
    }

    final id = _resolveResponderId();

    return id == null ? null : 'TEAM-$id';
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
