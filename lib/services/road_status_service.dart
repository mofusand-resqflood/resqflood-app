// ResQFlood | First Responder | Maps
//
// RQF-378: verify a resident's road report, or report a new road.
// RQF-388: tag electrical, swift-water and structural hazards on the map,
//          with severity/notes and offline queue fallback.

import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/road_status.dart';
import 'offline_queue_service.dart';

enum RoadReportOutcome { sent, savedOffline }

class RoadReportResult {
  const RoadReportResult({required this.outcome, this.photoDropped = false});

  final RoadReportOutcome outcome;
  final bool photoDropped;
}

class RoadStatusException implements Exception {
  const RoadStatusException(this.message);

  final String message;

  @override
  String toString() => message;
}

class RoadStatusService {
  RoadStatusService({
    String? Function()? userIdReader,
    Future<void> Function(Map<String, dynamic> row)? rowInserter,
    Future<void> Function(String roadId)? verifier,
    Future<String> Function(String userId, Uint8List bytes)? photoUploader,
    Future<void> Function(Map<String, dynamic> payload)? offlineQueuer,
    Future<void> Function(String roadId, Map<String, dynamic> patch)?
    hazardUpdater,
    Future<void> Function(Map<String, dynamic> payload)? hazardUpdateQueuer,
  }) : _readUserId = userIdReader,
        _insertRow = rowInserter,
        _verify = verifier,
        _uploadPhoto = photoUploader,
        _queueOffline = offlineQueuer,
        _updateHazardRow = hazardUpdater,
        _queueHazardUpdate = hazardUpdateQueuer;

  final String? Function()? _readUserId;
  final Future<void> Function(Map<String, dynamic> row)? _insertRow;
  final Future<void> Function(String roadId)? _verify;
  final Future<String> Function(String userId, Uint8List bytes)? _uploadPhoto;
  final Future<void> Function(Map<String, dynamic> payload)? _queueOffline;
  final Future<void> Function(String roadId, Map<String, dynamic> patch)?
  _updateHazardRow;
  final Future<void> Function(Map<String, dynamic> payload)?
  _queueHazardUpdate;

  static const Duration _networkTimeout = Duration(seconds: 12);

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static const List<String> hazardTypes = [
    'fallen_power_line',
    'live_wire',
    'strong_current',
    'collapsed_structure',
    'culvert_damage',
  ];

  static const List<String> severities = [
    'critical',
    'high',
    'medium',
    'low',
  ];

  static const List<String> infrastructureTags = [
    'power_grid',
    'drainage_culvert',
    'bridge',
    'building_structure',
    'waterway',
    'road_surface',
  ];

  /// Pending and verified road reports, newest first.
  Future<List<RoadStatus>> loadRoads() async {
    final rows = await Supabase.instance.client
        .from('blocked_roads')
        .select()
        .order('created_at', ascending: false)
        .limit(100)
        .timeout(_networkTimeout);

    return [for (final row in rows) RoadStatus.fromJson(row)];
  }

  /// Realtime stream for the tactical map (hazards + road closures).
  Stream<List<RoadStatus>> watchRoads() {
    return Supabase.instance.client
        .from('blocked_roads')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(100)
        .map((rows) {
      final byId = <String, RoadStatus>{};
      for (final row in rows) {
        final road = RoadStatus.fromJson(row);
        byId[road.id] = road;
      }
      return byId.values.toList();
    });
  }

  /// Marks a resident report as verified, so residents see it in Nearby.
  Future<void> verifyRoad(String roadId) async {
    if (!_uuidPattern.hasMatch(roadId)) {
      throw const RoadStatusException(
        'This is a sample road, so it cannot be verified.',
      );
    }

    try {
      await (_verify ?? _verifyOnServer)(roadId).timeout(_networkTimeout);
    } on PostgrestException catch (e) {
      throw RoadStatusException(
        e.code == '42501'
            ? 'Only approved responders can verify a road.'
            : e.message,
      );
    } catch (_) {
      throw const RoadStatusException(
        'You are offline. Verify this road again when you are connected.',
      );
    }
  }

  /// Reports a new road. Returns whether it was sent now or saved for later.
  Future<RoadReportResult> reportRoad({
    required String roadName,
    required double latitude,
    required double longitude,
    String waterLevel = 'None',
    String obstacle = 'None',
    String note = '',
    XFile? photo,
  }) async {
    final name = roadName.trim();
    if (name.isEmpty) {
      throw const RoadStatusException('Please enter a road name.');
    }

    final userId = (_readUserId ?? _currentUserId)();
    if (userId == null) {
      throw const RoadStatusException('Sign in again to report a road.');
    }

    String? photoPath;
    var photoDropped = false;
    if (photo != null) {
      try {
        final bytes = await photo.readAsBytes();
        photoPath =
        await (_uploadPhoto ?? _uploadToStorage)(userId, bytes)
            .timeout(_networkTimeout);
      } catch (_) {
        photoDropped = true;
      }
    }

    final savedNote = RoadStatus.composeNote(
      waterLevel: waterLevel,
      obstacle: obstacle,
      note: note,
    );

    final row = <String, dynamic>{
      'reporter_id': userId,
      'road_name': name,
      'note': savedNote,
      'status': 'pending',
      'water_level': waterLevel,
      'obstacle': obstacle,
      'latitude': latitude,
      'longitude': longitude,
      'photo_path': ?photoPath,
    };

    try {
      await (_insertRow ?? _insertOnServer)(row).timeout(_networkTimeout);
      return RoadReportResult(
        outcome: RoadReportOutcome.sent,
        photoDropped: photoDropped,
      );
    } on PostgrestException catch (e) {
      throw RoadStatusException(e.message);
    } catch (_) {
      await (_queueOffline ?? _queueOnDevice)({
        'road_name': name,
        'note': savedNote,
        'latitude': latitude,
        'longitude': longitude,
        'photo_path': ?photoPath,
      });
      return RoadReportResult(
        outcome: RoadReportOutcome.savedOffline,
        photoDropped: photoDropped,
      );
    }
  }

  /// RQF-388: tag an electrical, swift-water or structural hazard.
  /// Stored as verified so it appears on maps and resident warnings.
  Future<RoadReportResult> reportHazard({
    required String hazardType,
    required String severity,
    required double latitude,
    required double longitude,
    String roadName = '',
    String note = '',
    String? infrastructureTag,
  }) async {
    if (!hazardTypes.contains(hazardType)) {
      throw const RoadStatusException('Choose a valid hazard type.');
    }
    if (!severities.contains(severity)) {
      throw const RoadStatusException('Choose a valid severity.');
    }

    final userId = (_readUserId ?? _currentUserId)();
    if (userId == null) {
      throw const RoadStatusException('Sign in again to tag a hazard.');
    }

    final name = roadName.trim().isEmpty
        ? hazardType.replaceAll('_', ' ')
        : roadName.trim();

    final row = <String, dynamic>{
      'reporter_id': userId,
      'road_name': name,
      'note': note.trim(),
      'status': 'verified',
      'latitude': latitude,
      'longitude': longitude,
      'hazard_type': hazardType,
      'severity': severity,
      'infrastructure_tag': ?infrastructureTag,
      'verified_by': userId,
      'verified_at': DateTime.now().toUtc().toIso8601String(),
    };

    try {
      await (_insertRow ?? _insertOnServer)(row).timeout(_networkTimeout);
      return const RoadReportResult(outcome: RoadReportOutcome.sent);
    } on PostgrestException catch (e) {
      throw RoadStatusException(e.message);
    } catch (_) {
      await (_queueOffline ?? _queueOnDevice)({
        'road_name': name,
        'note': note.trim(),
        'latitude': latitude,
        'longitude': longitude,
        'status': 'verified',
        'hazard_type': hazardType,
        'severity': severity,
        'infrastructure_tag': ?infrastructureTag,
      });
      return const RoadReportResult(outcome: RoadReportOutcome.savedOffline);
    }
  }

  /// RQF-388: update hazard tags/severity on an existing pin.
  Future<void> updateHazard({
    required String roadId,
    required String hazardType,
    required String severity,
    String note = '',
    String? infrastructureTag,
  }) async {
    if (!_uuidPattern.hasMatch(roadId)) {
      throw const RoadStatusException(
        'This is a sample road, so it cannot be updated.',
      );
    }
    if (!hazardTypes.contains(hazardType)) {
      throw const RoadStatusException('Choose a valid hazard type.');
    }
    if (!severities.contains(severity)) {
      throw const RoadStatusException('Choose a valid severity.');
    }

    final userId = (_readUserId ?? _currentUserId)();
    if (userId == null) {
      throw const RoadStatusException('Sign in again to update a hazard.');
    }

    final patch = <String, dynamic>{
      'hazard_type': hazardType,
      'severity': severity,
      'infrastructure_tag': ?infrastructureTag,
      'note': note.trim(),
      'status': 'verified',
      'verified_by': userId,
      'verified_at': DateTime.now().toUtc().toIso8601String(),
    };

    try {
      await (_updateHazardRow ?? _updateHazardOnServer)(roadId, patch)
          .timeout(_networkTimeout);
    } on PostgrestException catch (e) {
      throw RoadStatusException(
        e.code == '42501'
            ? 'Only approved responders can update a hazard.'
            : e.message,
      );
    } catch (_) {
      await (_queueHazardUpdate ?? _queueHazardUpdateOnDevice)({
        'road_id': roadId,
        ...patch,
      });
      throw const RoadStatusException(
        'You are offline. The hazard update was saved to the queue.',
      );
    }
  }

  String? _currentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  Future<void> _verifyOnServer(String roadId) async {
    await Supabase.instance.client.rpc(
      'verify_blocked_road',
      params: {'p_road_id': roadId},
    );
  }

  Future<void> _insertOnServer(Map<String, dynamic> row) async {
    await Supabase.instance.client.from('blocked_roads').insert(row);
  }

  Future<String> _uploadToStorage(String userId, Uint8List bytes) async {
    final path = '$userId/roads/${DateTime.now().millisecondsSinceEpoch}.jpg';
    await Supabase.instance.client.storage
        .from('incident-photos')
        .uploadBinary(
      path,
      bytes,
      fileOptions: const FileOptions(contentType: 'image/jpeg'),
    );
    return path;
  }

  Future<void> _queueOnDevice(Map<String, dynamic> payload) async {
    await OfflineQueueService.instance.queueRoadReport(payload);
  }

  Future<void> _updateHazardOnServer(
      String roadId,
      Map<String, dynamic> patch,
      ) async {
    await Supabase.instance.client
        .from('blocked_roads')
        .update(patch)
        .eq('id', roadId);
  }

  Future<void> _queueHazardUpdateOnDevice(
      Map<String, dynamic> payload,
      ) async {
    await OfflineQueueService.instance.queueQuickUpdate(payload);
  }
}