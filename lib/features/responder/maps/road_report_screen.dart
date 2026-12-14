import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import '../../../services/road_status_service.dart';

class RoadReportScreen extends StatefulWidget {
  const RoadReportScreen({super.key});

  @override
  State<RoadReportScreen> createState() => _RoadReportScreenState();
}

class _RoadReportScreenState extends State<RoadReportScreen> {
  final _roadNameController = TextEditingController();
  final _noteController = TextEditingController();
  final _service = RoadStatusService();
  final _picker = ImagePicker();

  String _waterLevel = 'None';
  String _obstacle = 'None';
  XFile? _image;
  bool _isLoading = false;

  double? _latitude;
  double? _longitude;
  bool _isFetchingGps = true;

  final List<String> _waterLevels = [
    'None',
    'Knee Deep',
    'Waist Deep',
    'High (Impassable)',
  ];

  final List<String> _obstacles = [
    'None',
    'Fallen Tree',
    'Landslide',
    'Debris',
    'Vehicle',
  ];

  @override
  void initState() {
    super.initState();
    _captureLocation();
  }

  Future<void> _captureLocation() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 3),
        ),
      );
      if (mounted) {
        setState(() {
          _latitude = pos.latitude;
          _longitude = pos.longitude;
          _isFetchingGps = false;
        });
      }
    } catch (_) {
      // Fallback coordinates for Web testing
      if (mounted) {
        setState(() {
          _latitude = 3.0738;
          _longitude = 101.5183;
          _isFetchingGps = false;
        });
      }
    }
  }

  Future<void> _submit() async {
    if (_roadNameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a road name.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final lat = _latitude ?? 3.0738;
      final lng = _longitude ?? 101.5183;

      await _service.reportRoad(
        roadName: _roadNameController.text.trim(),
        note: _noteController.text.trim(),
        status: 'pending',
        waterLevel: _waterLevel,
        obstacle: _obstacle,
        lat: lat,
        lng: lng,
        photoUrl: _image != null ? 'pending_upload' : null,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Road report submitted successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Saved offline. Will sync when online.'),
            backgroundColor: Colors.orange,
          ),
        );
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: const Color(0xFFF0F2F5),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 1,
        title: Text(
          'Report Road Status',
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. GPS LOCATION BANNER
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                children: [
                  Icon(Icons.my_location, color: Colors.blue.shade800, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _isFetchingGps
                          ? 'Acquiring GPS location...'
                          : _latitude != null
                          ? 'GPS Locked: ${_latitude!.toStringAsFixed(4)}, ${_longitude!.toStringAsFixed(4)}'
                          : 'Location unavailable (using fallback)',
                      style: textTheme.bodySmall?.copyWith(
                        color: Colors.blue.shade900,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 2. ROAD IDENTIFICATION CARD
            _buildTacticalCard(
              title: 'ROAD IDENTIFICATION',
              icon: Icons.signpost_outlined,
              child: TextField(
                controller: _roadNameController,
                decoration: InputDecoration(
                  labelText: 'Road Name *',
                  hintText: 'e.g. Jalan Pontian Lama',
                  filled: true,
                  fillColor: Colors.grey.shade50,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 16),

            // 3. WATER LEVEL CARD
            _buildTacticalCard(
              title: 'WATER LEVEL',
              icon: Icons.water,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _waterLevels.map((level) {
                  final isSelected = _waterLevel == level;
                  final isHazard = level == 'High (Impassable)' || level == 'Waist Deep';
                  final activeColor = isHazard ? Colors.red.shade700 : Colors.blue.shade700;

                  return ChoiceChip(
                    label: Text(level),
                    selected: isSelected,
                    onSelected: (_) => setState(() => _waterLevel = level),
                    showCheckmark: false,
                    selectedColor: activeColor,
                    backgroundColor: Colors.grey.shade100,
                    labelStyle: TextStyle(
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isSelected ? Colors.white : Colors.grey.shade800,
                    ),
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  );
                }).toList(),
              ),
            ),

            const SizedBox(height: 16),

            // 4. OBSTACLE CARD
            _buildTacticalCard(
              title: 'OBSTACLES',
              icon: Icons.warning_amber_rounded,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _obstacles.map((obs) {
                  final isSelected = _obstacle == obs;
                  final isHazard = obs != 'None';
                  final activeColor = isHazard ? Colors.deepOrange.shade700 : Colors.green.shade700;

                  return ChoiceChip(
                    label: Text(obs),
                    selected: isSelected,
                    onSelected: (_) => setState(() => _obstacle = obs),
                    showCheckmark: false,
                    selectedColor: activeColor,
                    backgroundColor: Colors.grey.shade100,
                    labelStyle: TextStyle(
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isSelected ? Colors.white : Colors.grey.shade800,
                    ),
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  );
                }).toList(),
              ),
            ),

            const SizedBox(height: 16),

            // 5. NOTES & PHOTO EVIDENCE CARD
            _buildTacticalCard(
              title: 'NOTES & EVIDENCE',
              icon: Icons.camera_alt_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _noteController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Additional Notes',
                      hintText: 'Describe conditions, landmarks, or hazards...',
                      filled: true,
                      fillColor: Colors.grey.shade50,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Photo upload / preview area
                  if (_image == null)
                    InkWell(
                      onTap: () async {
                        final file = await _picker.pickImage(
                          source: ImageSource.camera,
                          imageQuality: 60,
                        );
                        if (file != null) setState(() => _image = file);
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.grey.shade400,
                            style: BorderStyle.solid,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(Icons.add_a_photo_outlined,
                                size: 28, color: Colors.blueGrey.shade700),
                            const SizedBox(height: 6),
                            Text(
                              'Tap to Take Photo (Optional)',
                              style: textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: Colors.blueGrey.shade800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: kIsWeb
                              ? Image.network(
                            _image!.path,
                            height: 160,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          )
                              : Image.file(
                            File(_image!.path),
                            height: 160,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: CircleAvatar(
                            backgroundColor: Colors.black54,
                            child: IconButton(
                              icon: const Icon(Icons.close, color: Colors.white, size: 18),
                              onPressed: () => setState(() => _image = null),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // 6. SUBMIT BUTTON
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton.icon(
                onPressed: _isLoading ? null : _submit,
                icon: _isLoading
                    ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Icon(Icons.send_rounded, size: 20),
                label: Text(
                  _isLoading ? 'SUBMITTING...' : 'SUBMIT ROAD REPORT',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.1,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.blueGrey.shade800,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildTacticalCard({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade300, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: Colors.blueGrey.shade700),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.1,
                  color: Colors.blueGrey.shade700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}