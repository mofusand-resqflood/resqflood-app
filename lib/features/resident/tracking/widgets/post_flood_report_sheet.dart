import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/tr.dart';
import '../../../../services/offline_queue_service.dart';
import '../../../../services/sos_service.dart';
import '../../../../services/sync_service.dart';

typedef RecoveryReportSubmitter = Future<bool> Function(
  Map<String, dynamic> payload,
);

class PostFloodReportSheet extends StatefulWidget {
  const PostFloodReportSheet({super.key, this.requestId, this.onSubmit});

  final String? requestId;

  /// Optional override for unit/widget tests.
  /// Returns true if synced immediately, false if queued offline.
  final RecoveryReportSubmitter? onSubmit;

  static Future<void> show(
    BuildContext context, {
    String? requestId,
    RecoveryReportSubmitter? onSubmit,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) =>
          PostFloodReportSheet(requestId: requestId, onSubmit: onSubmit),
    );
  }

  @override
  State<PostFloodReportSheet> createState() => _PostFloodReportSheetState();
}

class _PostFloodReportSheetState extends State<PostFloodReportSheet> {
  final _notesController = TextEditingController();
  final _picker = ImagePicker();

  bool _electricityOk = false;
  bool _cleanWaterOk = false;
  bool _roadAccessOk = false;
  bool _structuralDamage = false;

  Uint8List? _compressedPhotoBytes;
  double? _latitude;
  double? _longitude;

  bool _isGettingLocation = false;
  bool _isPickingPhoto = false;
  bool _isSubmitting = false;
  String? _statusMessage;
  String? _errorMessage;

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _captureGps() async {
    setState(() {
      _isGettingLocation = true;
      _errorMessage = null;
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() {
          _errorMessage = 'Location services are turned off.';
          _isGettingLocation = false;
        });
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        setState(() {
          _errorMessage = 'Location permission denied.';
          _isGettingLocation = false;
        });
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (!mounted) return;
      setState(() {
        _latitude = pos.latitude;
        _longitude = pos.longitude;
        _isGettingLocation = false;
        _statusMessage =
            'GPS captured (${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)})';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not get GPS location. You can still submit.';
        _isGettingLocation = false;
      });
    }
  }

  Future<void> _pickPhoto() async {
    setState(() {
      _isPickingPhoto = true;
      _errorMessage = null;
    });

    try {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 85,
      );
      if (file == null) {
        if (!mounted) return;
        setState(() => _isPickingPhoto = false);
        return;
      }

      final rawBytes = await file.readAsBytes();
      Uint8List finalBytes = rawBytes;
      try {
        final compressed = await FlutterImageCompress.compressWithList(
          rawBytes,
          minWidth: 1024,
          minHeight: 1024,
          quality: 70,
        );
        if (compressed.isNotEmpty) {
          finalBytes = Uint8List.fromList(compressed);
        }
      } catch (_) {
        // Fallback to raw bytes if compression fails on web/emulator.
      }

      if (!mounted) return;
      setState(() {
        _compressedPhotoBytes = finalBytes;
        _isPickingPhoto = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not capture photo. You can still submit.';
        _isPickingPhoto = false;
      });
    }
  }

  Future<void> _handleSubmit() async {
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final clientId = newSosCaseId();
    final photoBase64 = _compressedPhotoBytes == null
        ? null
        : base64Encode(_compressedPhotoBytes!);
    final notes = _notesController.text.trim();

    final payload = <String, dynamic>{
      'client_id': clientId,
      'request_id': widget.requestId,
      'electricity_ok': _electricityOk,
      'clean_water_ok': _cleanWaterOk,
      'road_access_ok': _roadAccessOk,
      'structural_damage': _structuralDamage,
      'notes': notes.isEmpty ? null : notes,
      'latitude': _latitude,
      'longitude': _longitude,
      'photo_base64': photoBase64,
    };

    try {
      bool syncedImmediately = false;

      if (widget.onSubmit != null) {
        syncedImmediately = await widget.onSubmit!(payload);
      } else {
        await OfflineQueueService.instance.queueRecoveryReport(
          clientId: clientId,
          requestId: widget.requestId,
          electricityOk: _electricityOk,
          cleanWaterOk: _cleanWaterOk,
          roadAccessOk: _roadAccessOk,
          structuralDamage: _structuralDamage,
          notes: notes.isEmpty ? null : notes,
          latitude: _latitude,
          longitude: _longitude,
          photoBase64: photoBase64,
        );

        try {
          await SyncService.instance.syncPendingItems();
          final pending = await OfflineQueueService.instance
              .pendingRecoveryReports();
          syncedImmediately = !pending.any((item) => item.clientId == clientId);
        } catch (_) {
          syncedImmediately = false;
        }
      }

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            syncedImmediately
                ? 'Post-flood recovery report sent.'
                : 'Saved offline. Will send when you are back online.',
          ),
        ),
      );
    } catch (e, st) {
      debugPrint('RQF-445 submit error: $e\n$st');
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _errorMessage = 'Could not save report. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TrText(
                'Post-flood status report',
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 6),
              Text(
                'Optional: let authorities know your home utility and damage status.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const TrText('Electricity is available'),
                secondary: const Icon(Icons.bolt_outlined),
                value: _electricityOk,
                onChanged: _isSubmitting
                    ? null
                    : (v) => setState(() => _electricityOk = v ?? false),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const TrText('Clean water is available'),
                secondary: const Icon(Icons.water_drop_outlined),
                value: _cleanWaterOk,
                onChanged: _isSubmitting
                    ? null
                    : (v) => setState(() => _cleanWaterOk = v ?? false),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const TrText('Road access is passable'),
                secondary: const Icon(Icons.alt_route_outlined),
                value: _roadAccessOk,
                onChanged: _isSubmitting
                    ? null
                    : (v) => setState(() => _roadAccessOk = v ?? false),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const TrText('Structural damage to home'),
                secondary: const Icon(Icons.home_repair_service_outlined),
                value: _structuralDamage,
                onChanged: _isSubmitting
                    ? null
                    : (v) => setState(() => _structuralDamage = v ?? false),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSubmitting || _isPickingPhoto
                          ? null
                          : _pickPhoto,
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: Text(
                        _compressedPhotoBytes == null
                            ? 'Add photo'
                            : 'Retake photo',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSubmitting || _isGettingLocation
                          ? null
                          : _captureGps,
                      icon: const Icon(Icons.my_location_outlined),
                      label: Text(_latitude == null ? 'Add GPS' : 'Update GPS'),
                    ),
                  ),
                ],
              ),
              if (_compressedPhotoBytes != null) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    _compressedPhotoBytes!,
                    height: 140,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
              ],
              if (_statusMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _statusMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _notesController,
                enabled: !_isSubmitting,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  hintText: 'e.g. Fallen pole blocking lane, roof leak',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorMessage!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: _isSubmitting
                          ? null
                          : () => Navigator.pop(context),
                      child: const TrText('Skip'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _isSubmitting ? null : _handleSubmit,
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const TrText('Submit report'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
