// ResQFlood | First Responder | Maps
//
// RQF-378: verify a resident's road report, or report a new road.
//
//  * Verify calls the verify_blocked_road function (migration 024). Only an
//    approved responder can run it, and it needs a connection.
//  * Report saves to blocked_roads as "pending". When there is no connection
//    (or the request is too slow) the report goes into the offline queue and is
//    sent later by SyncService.
//  * The photo is uploaded to the incident-photos bucket under the
//    responder's own folder. If the upload fails the report is still sent,
//    without the photo, and the result says so.
 
import 'dart:typed_data';
 
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
 
import '../models/road_status.dart';
import 'offline_queue_service.dart';
 
enum RoadReportOutcome { sent, savedOffline }
 
class RoadReportResult {
  const RoadReportResult({required this.outcome, this.photoDropped = false});
 
  final RoadReportOutcome outcome;
 
  /// True when a photo was chosen but could not be uploaded.
  final bool photoDropped;
}
 
/// A problem the responder can read and act on.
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
  }) : _readUserId = userIdReader,
       _insertRow = rowInserter,
       _verify = verifier,
       _uploadPhoto = photoUploader,
       _queueOffline = offlineQueuer;
 
  // Tests replace these. In the app they stay null and Supabase is used.
  final String? Function()? _readUserId;
  final Future<void> Function(Map<String, dynamic> row)? _insertRow;
  final Future<void> Function(String roadId)? _verify;
  final Future<String> Function(String userId, Uint8List bytes)? _uploadPhoto;
  final Future<void> Function(Map<String, dynamic> payload)? _queueOffline;
 
  static const Duration _networkTimeout = Duration(seconds: 12);
 
  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
 
  /// Pending and verified road reports, newest first.
  /// Responders can read both once migration 024 is applied.
  Future<List<RoadStatus>> loadRoads() async {
    final rows = await Supabase.instance.client
        .from('blocked_roads')
        .select()
        .order('created_at', ascending: false)
        .limit(100)
        .timeout(_networkTimeout);
 
    return [for (final row in rows) RoadStatus.fromJson(row)];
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
        photoPath = await (_uploadPhoto ?? _uploadToStorage)(
          userId,
          bytes,
        ).timeout(_networkTimeout);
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
      // The server refused it, so sending it again later would fail too.
      throw RoadStatusException(e.message);
    } catch (_) {
      // No connection: keep it in the offline queue. SyncService reads these
      // keys (road name, note, position, photo path) when it sends the report.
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
}
 