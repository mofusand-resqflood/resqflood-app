// ResQFlood | Resident | Nearby: report a blocked or flooded road
//
// RQF-324: GPS, road name, note, photo and offline queue.
// RQF-341: passability, water depth and trend, FT/J route or KM landmark, and
// a check for the same road within 200 m before sending.
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../models/road_status.dart';
import '../../../services/blocked_road_service.dart';
import '../../../services/offline_queue_service.dart';
import 'widgets/flood_labels.dart';
import '../../../services/time_limits.dart';

/// A GPS point for the report.
class RoadReportPosition {
  const RoadReportPosition(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}

/// RQF-324: how long the app waits for the network before it saves the
/// report on the phone instead.
const Duration roadReportNetworkTimeout = Duration(seconds: 10);

class ReportBlockedRoadScreen extends StatefulWidget {
  const ReportBlockedRoadScreen({
    super.key,
    this.locate,
    this.pickPhoto,
    this.currentUserId,
    this.uploadPhoto,
    this.insertReport,
    this.queueReport,
    this.feedbackService,
  });

  // The app leaves all of these empty and uses GPS, the camera, Supabase and
  // the offline queue. Tests pass fakes.
  final Future<RoadReportPosition> Function()? locate;
  final Future<XFile?> Function()? pickPhoto;
  final String? Function()? currentUserId;
  final Future<String> Function(String userId, Uint8List bytes)? uploadPhoto;
  final Future<void> Function(Map<String, dynamic> row)? insertReport;
  final Future<void> Function(Map<String, dynamic> payload)? queueReport;
  final RoadFeedbackService? feedbackService;

  @override
  State<ReportBlockedRoadScreen> createState() => _ReportBlockedRoadScreenState();
}

class _ReportBlockedRoadScreenState extends State<ReportBlockedRoadScreen> {
  final _roadNameController = TextEditingController();
  final _noteController = TextEditingController();
  final _routeController = TextEditingController();
  final _kmController = TextEditingController();
  final _picker = ImagePicker();
  late final RoadFeedbackService _feedback =
      widget.feedbackService ?? RoadFeedbackService();

  double? _latitude;
  double? _longitude;
  XFile? _imageFile;
  bool _isLoading = false;
  bool _isFetchingLocation = true;

  // RQF-341: all optional.
  PassabilityTier? _passability;
  DepthTier? _depth;
  WaterTrend? _trend;
  RoadCategory? _category;

  @override
  void initState() {
    super.initState();
    _getLocation();
  }

  @override
  void dispose() {
    _roadNameController.dispose();
    _noteController.dispose();
    _routeController.dispose();
    _kmController.dispose();
    super.dispose();
  }

  String? _trimmed(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty ? null : text;
  }

  /// RQF-341: true when the report may be sent. When the same road is already
  /// reported within 200 m, the resident is asked to confirm that report.
  Future<bool> _mayCreateReport() async {
    final match = await _feedback.findDuplicate(_latitude!, _longitude!);
    if (match == null) return true;
    if (!mounted) return false;

    final t = floodTexts(context);
    final flood = match.flood;
    final details = [
      if (flood.passability != null) t.tier(flood.passability!),
      ?t.depthOf(flood),
      if (flood.trend != null) t.trend(flood.trend!),
    ].join(' · ');

    // A vote, true for "different road", or null when closed.
    final answer = await showDialog<Object>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('flood_duplicate_dialog'),
        title: Text(t.floodDuplicateTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t.floodDuplicateBody(
                match.roadName ?? t.floodDuplicateUnverified,
                '${match.distanceMeters.round()}',
              ),
            ),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                details,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ],
        ),
        actions: [
          FilledButton(
            key: const Key('duplicate_still_flooded'),
            onPressed: () =>
                Navigator.pop(dialogContext, RoadVote.stillFlooded),
            child: Text(t.floodVoteStill),
          ),
          OutlinedButton(
            key: const Key('duplicate_water_receded'),
            onPressed: () =>
                Navigator.pop(dialogContext, RoadVote.waterReceded),
            child: Text(t.floodVoteReceded),
          ),
          TextButton(
            key: const Key('duplicate_other_road'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(t.floodDuplicateOther),
          ),
        ],
      ),
    );
    if (answer == true) return true;
    if (answer is! RoadVote) return false;

    final result = await _feedback.vote(
      roadId: match.id,
      roadName: match.roadName,
      updatedAt: flood.updatedAt,
      vote: answer,
    );
    if (!mounted) return false;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(roadVoteText(t, result))));
    if (result != RoadVoteResult.refused &&
        result != RoadVoteResult.roadUpdated) {
      Navigator.pop(context);
    }
    return false;
  }

  Future<void> _getLocation() async {
    try {
      final locate = widget.locate;
      if (locate != null) {
        final point = await locate();
        if (mounted) {
          setState(() {
            _latitude = point.latitude;
            _longitude = point.longitude;
            _isFetchingLocation = false;
          });
        }
        return;
      }

      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) throw Exception('Location services are disabled.');

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) throw Exception('Location permissions denied.');
      }

      final position = await Geolocator.getCurrentPosition().timeout(
        locationTimeLimit,
      );
      if (mounted) {
        setState(() {
          _latitude = position.latitude;
          _longitude = position.longitude;
          _isFetchingLocation = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isFetchingLocation = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(floodTexts(context).reportLocationFailed('$e')), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _pickImage() async {
    final pickedFile =
        await (widget.pickPhoto ??
            () => _picker.pickImage(
              source: ImageSource.camera,
              imageQuality: 50,
            ))();
    if (pickedFile != null) {
      setState(() => _imageFile = pickedFile);
    }
  }

  String? _readUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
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

  Future<void> _insertOnServer(Map<String, dynamic> row) async {
    await Supabase.instance.client.from('blocked_roads').insert(row);
  }

  Future<void> _submitReport() async {
    final t = floodTexts(context);
    if (_roadNameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t.roadNameRequired)),
      );
      return;
    }

    if (_latitude == null || _longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t.waitingForGps)),
      );
      return;
    }

    setState(() => _isLoading = true);

    // 1. Who is reporting? The server only accepts a report from the
    // signed-in resident (reporter_id = auth.uid()).
    final userId = (widget.currentUserId ?? _readUserId)();
    if (userId == null) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(t.reportSignInAgain),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    // RQF-341: the same road within 200 m? Checked before the photo upload.
    var mayCreate = false;
    try {
      mayCreate = await _mayCreateReport();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(t.floodVoteFailed)));
      }
    }
    if (!mayCreate) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    final floodFields = FloodRoadInfo(
      passability: _passability,
      depthTier: _depth,
      trend: _trend,
      category: _category,
      routeNumber: _trimmed(_routeController),
      sectionKm: _trimmed(_kmController),
    ).toReportJson();

    // 2. Upload the photo to Supabase Storage (same folder rule as the
    // responder road report: <user id>/roads/<time>.jpg). If the upload
    // fails, the report is still sent without the photo.
    String? photoPath;
    var photoDropped = false;
    final photo = _imageFile;
    if (photo != null) {
      try {
        final bytes = await photo.readAsBytes();
        photoPath = await (widget.uploadPhoto ?? _uploadToStorage)(
          userId,
          bytes,
        ).timeout(roadReportNetworkTimeout);
      } catch (_) {
        photoDropped = true;
      }
    }

    final reportData = <String, dynamic>{
      'reporter_id': userId,
      'road_name': _roadNameController.text.trim(),
      'note': _noteController.text.trim(),
      'latitude': _latitude,
      'longitude': _longitude,
      'status': 'pending',
      'photo_path': ?photoPath,
      ...floodFields,
    };

    final photoNote = photoDropped ? t.reportPhotoNotSent : '';

    try {
      // 3. Try to save directly to Supabase (Online). The report stays
      // "pending" until a responder verifies it.
      await (widget.insertReport ?? _insertOnServer)(
        reportData,
      ).timeout(roadReportNetworkTimeout);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(t.reportSubmittedPending(photoNote)),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } on PostgrestException catch (e) {
      // The server refused it, so sending it again later would fail too.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(t.reportNotAccepted(e.message)),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      // 4. OFFLINE FALLBACK: Save to the local queue. SyncService sends it
      // in order when the connection returns (see RQF-329).
      try {
        await (widget.queueReport ??
            OfflineQueueService.instance.queueRoadReport)({
          'road_name': reportData['road_name'],
          'note': reportData['note'],
          'latitude': reportData['latitude'],
          'longitude': reportData['longitude'],
          'photo_path': ?photoPath,
          ...floodFields,
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(t.reportSavedOfflineNote(photoNote)),
              backgroundColor: Colors.orange,
            ),
          );
          Navigator.pop(context);
        }
      } catch (queueError) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(t.reportSaveFailed('$queueError')), backgroundColor: Colors.red),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// RQF-341: optional choices. Tapping the chosen chip again clears it.
  Widget _choices<T>(
    String title,
    List<T> options,
    T? value,
    String Function(T) labelOf,
    ValueChanged<T?> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          Wrap(
            spacing: 8,
            children: [
              for (final option in options)
                ChoiceChip(
                  label: Text(labelOf(option)),
                  selected: value == option,
                  onSelected: (on) =>
                      setState(() => onChanged(on ? option : null)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = floodTexts(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.reportBlockedRoadTitle)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Location Display
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.location_on, color: Colors.blue),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _isFetchingLocation
                          ? t.fetchingGps
                          : _latitude != null
                          ? t.locationCaptured(
                              _latitude!.toStringAsFixed(4),
                              _longitude!.toStringAsFixed(4),
                            )
                          : t.locationUnavailable,
                      style: TextStyle(color: Colors.blue.shade900),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Road Name
            TextField(
              controller: _roadNameController,
              decoration: InputDecoration(
                labelText: t.roadNameLabel,
                hintText: t.roadNameHint,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            // RQF-341: flood details
            _choices<PassabilityTier>(
              t.floodFormPassability,
              PassabilityTier.values,
              _passability,
              t.tier,
              (value) => _passability = value,
            ),
            _choices<DepthTier>(
              t.floodFormDepth,
              DepthTier.values,
              _depth,
              t.depth,
              (value) => _depth = value,
            ),
            _choices<WaterTrend>(
              t.floodFilterTrend,
              WaterTrend.values,
              _trend,
              t.trend,
              (value) => _trend = value,
            ),
            _choices<RoadCategory>(
              t.floodFormCategory,
              RoadCategory.values,
              _category,
              t.category,
              (value) => _category = value,
            ),
            TextField(
              key: const Key('route_number_field'),
              controller: _routeController,
              maxLength: 20,
              decoration: InputDecoration(
                labelText: t.floodFormRouteNumber,
                hintText: 'FT 001 / J 46',
                counterText: '',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('km_landmark_field'),
              controller: _kmController,
              maxLength: 80,
              decoration: InputDecoration(
                labelText: t.floodFormKm,
                hintText: 'KM 12.5',
                counterText: '',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            // Note
            TextField(
              controller: _noteController,
              decoration: InputDecoration(
                labelText: t.additionalNotes,
                hintText: t.additionalNotesHint,
                border: const OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
            const SizedBox(height: 16),

            // Photo Upload
            OutlinedButton.icon(
              onPressed: _pickImage,
              icon: const Icon(Icons.camera_alt),
              label: Text(
                _imageFile == null ? t.takePhotoOptional : t.photoAttached,
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),

            // Image Preview
            if (_imageFile != null) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: kIsWeb
                    ? Image.network(
                  _imageFile!.path,
                  height: 200,
                  fit: BoxFit.cover,
                )
                    : Image.file(
                  File(_imageFile!.path),
                  height: 200,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox(
                    height: 200,
                    child: Center(child: Icon(Icons.image_not_supported)),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 32),

            // Submit Button
            SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: _isLoading ? null : _submitReport,
                child: _isLoading
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : Text(t.submitReport),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
