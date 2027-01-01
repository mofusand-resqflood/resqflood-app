import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../services/offline_queue_service.dart';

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
  });

  // The app leaves all of these empty and uses GPS, the camera, Supabase and
  // the offline queue. Tests pass fakes.
  final Future<RoadReportPosition> Function()? locate;
  final Future<XFile?> Function()? pickPhoto;
  final String? Function()? currentUserId;
  final Future<String> Function(String userId, Uint8List bytes)? uploadPhoto;
  final Future<void> Function(Map<String, dynamic> row)? insertReport;
  final Future<void> Function(Map<String, dynamic> payload)? queueReport;

  @override
  State<ReportBlockedRoadScreen> createState() =>
      _ReportBlockedRoadScreenState();
}

class _ReportBlockedRoadScreenState extends State<ReportBlockedRoadScreen> {
  final _roadNameController = TextEditingController();
  final _noteController = TextEditingController();
  final _picker = ImagePicker();

  double? _latitude;
  double? _longitude;
  XFile? _imageFile;
  bool _isLoading = false;
  bool _isFetchingLocation = true;

  @override
  void initState() {
    super.initState();
    _getLocation();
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
        if (permission == LocationPermission.denied)
          throw Exception('Location permissions denied.');
      }

      final position = await Geolocator.getCurrentPosition();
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
          SnackBar(
            content: Text('Could not get location: $e'),
            backgroundColor: Colors.red,
          ),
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
    if (_roadNameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a road name.')),
      );
      return;
    }

    if (_latitude == null || _longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Waiting for GPS location... Please try again.'),
        ),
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
          const SnackBar(
            content: Text('Sign in again to report a blocked road.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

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
    };

    final photoNote = photoDropped ? ' The photo could not be sent.' : '';

    try {
      // 3. Try to save directly to Supabase (Online). The report stays
      // "pending" until a responder verifies it.
      await (widget.insertReport ?? _insertOnServer)(reportData)
          .timeout(roadReportNetworkTimeout);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Report submitted. It is pending verification.$photoNote',
            ),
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
            content: Text('Report was not accepted: ${e.message}'),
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
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Offline: Report saved locally and will sync later.$photoNote',
              ),
              backgroundColor: Colors.orange,
            ),
          );
          Navigator.pop(context);
        }
      } catch (queueError) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to save report: $queueError'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Report a Blocked Road')),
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
                          ? 'Fetching GPS location...'
                          : _latitude != null
                          ? 'Location captured: ${_latitude!.toStringAsFixed(4)}, ${_longitude!.toStringAsFixed(4)}'
                          : 'Location not available',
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
              decoration: const InputDecoration(
                labelText: 'Road Name *',
                hintText: 'e.g. Jalan Kebun',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            // Note
            TextField(
              controller: _noteController,
              decoration: const InputDecoration(
                labelText: 'Additional Notes',
                hintText: 'e.g. Flood water 1m high, tree fallen',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
            const SizedBox(height: 16),

            // Photo Upload
            OutlinedButton.icon(
              onPressed: _pickImage,
              icon: const Icon(Icons.camera_alt),
              label: Text(
                _imageFile == null
                    ? 'Take a Photo (Optional)'
                    : 'Photo Attached',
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
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text('Submit Report'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
