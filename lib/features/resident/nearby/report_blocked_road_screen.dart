import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../services/offline_queue_service.dart';

class ReportBlockedRoadScreen extends StatefulWidget {
  const ReportBlockedRoadScreen({super.key});

  @override
  State<ReportBlockedRoadScreen> createState() => _ReportBlockedRoadScreenState();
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
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) throw Exception('Location services are disabled.');

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) throw Exception('Location permissions denied.');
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
          SnackBar(content: Text('Could not get location: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _pickImage() async {
    final pickedFile = await _picker.pickImage(source: ImageSource.camera, imageQuality: 50);
    if (pickedFile != null) {
      setState(() => _imageFile = pickedFile);
    }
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
        const SnackBar(content: Text('Waiting for GPS location... Please try again.')),
      );
      return;
    }

    setState(() => _isLoading = true);

    // 1. Prepare the payload (MUST be defined before the try/catch)
    final userId = Supabase.instance.client.auth.currentUser?.id;
    String? photoUrl;
    if (_imageFile != null) {
      photoUrl = 'pending_upload_${DateTime.now().millisecondsSinceEpoch}.jpg';
    }

    final reportData = {
      'reporter_id': userId,
      'road_name': _roadNameController.text.trim(),
      'note': _noteController.text.trim(),
      'latitude': _latitude,
      'longitude': _longitude,
      'status': 'pending',
      'photo_url': photoUrl,
    };

    try {
      // 2. Try to save directly to Supabase (Online)
      await Supabase.instance.client.from('blocked_roads').insert(reportData);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Report submitted successfully!'), backgroundColor: Colors.green),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      // 3. OFFLINE FALLBACK: Save to the local queue
      try {
        await OfflineQueueService.instance.queueRoadReport(reportData);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Offline: Report saved locally and will sync later.'),
              backgroundColor: Colors.orange,
            ),
          );
          Navigator.pop(context);
        }
      } catch (queueError) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to save report: $queueError'), backgroundColor: Colors.red),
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
              label: Text(_imageFile == null ? 'Take a Photo (Optional)' : 'Photo Attached'),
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
                    : const Text('Submit Report'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}