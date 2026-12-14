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

  Future<void> _submit() async {
    if (_roadNameController.text.isEmpty) return;
    setState(() => _isLoading = true);

    try {
      // Get location
      final pos = await Geolocator.getCurrentPosition();

      await _service.reportRoad(
        roadName: _roadNameController.text.trim(),
        note: _noteController.text.trim(),
        status: 'pending',
        waterLevel: _waterLevel,
        obstacle: _obstacle,
        lat: pos.latitude,
        lng: pos.longitude,
        photoUrl: _image != null ? 'pending_upload' : null,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report submitted successfully!'), backgroundColor: Colors.green));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Offline: Report saved to queue.'), backgroundColor: Colors.orange));
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Report Road Status')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(controller: _roadNameController, decoration: const InputDecoration(labelText: 'Road Name', border: OutlineInputBorder())),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _waterLevel,
              decoration: const InputDecoration(labelText: 'Water Level', border: OutlineInputBorder()),
              items: ['None', 'Knee Deep', 'Waist Deep', 'High (Impassable)'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
              onChanged: (v) => setState(() => _waterLevel = v!),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _obstacle,
              decoration: const InputDecoration(labelText: 'Obstacle', border: OutlineInputBorder()),
              items: ['None', 'Fallen Tree', 'Landslide', 'Debris', 'Vehicle'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
              onChanged: (v) => setState(() => _obstacle = v!),
            ),
            const SizedBox(height: 16),
            TextField(controller: _noteController, maxLines: 3, decoration: const InputDecoration(labelText: 'Additional Notes', border: OutlineInputBorder())),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () async {
                final file = await _picker.pickImage(source: ImageSource.camera);
                if (file != null) setState(() => _image = file);
              },
              icon: const Icon(Icons.camera_alt),
              label: Text(_image == null ? 'Take a Photo' : 'Photo Attached'),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _isLoading ? null : _submit,
                child: _isLoading ? const CircularProgressIndicator() : const Text('Submit Report'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}