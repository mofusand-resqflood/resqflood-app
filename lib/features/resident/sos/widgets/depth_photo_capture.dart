import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../services/depth_estimator.dart';

class DepthPhotoCapture extends StatefulWidget {
  const DepthPhotoCapture({
    super.key,
    required this.onChanged,
    this.initialPhoto,
    this.initialFile,
    this.initialDepth,
    this.enabled = true,
    this.estimator,
  });

  final void Function(Uint8List? compressedJpeg, FloodDepthLevel? depth)
  onChanged;
  final Uint8List? initialPhoto;
  final XFile? initialFile;
  final FloodDepthLevel? initialDepth;
  final bool enabled;

  /// Defaults to [DepthEstimator.instance]. Tests pass a fake one.
  final DepthEstimator? estimator;

  @override
  State<DepthPhotoCapture> createState() => _DepthPhotoCaptureState();
}

class _DepthPhotoCaptureState extends State<DepthPhotoCapture> {
  final ImagePicker _picker = ImagePicker();

  Uint8List? _compressedPhoto;
  int? _originalByteSize;
  FloodDepthLevel? _selectedDepth;
  DepthEstimationResult? _aiResult;
  bool _isProcessing = false;
  bool _aiUnavailableNotice = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _compressedPhoto = widget.initialPhoto;
    _selectedDepth = widget.initialDepth;
    if (widget.initialFile != null) {
      _loadInitialFile(widget.initialFile!);
    } else {
      _recoverLostPhoto();
    }
  }

  Future<void> _loadInitialFile(XFile file) async {
    setState(() => _isProcessing = true);
    try {
      await _processPickedFile(file);
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Could not load recovered photo: $e');
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  /// Recovers the picked photo if Android killed MainActivity while the
  /// camera or gallery intent was in the foreground.
  Future<void> _recoverLostPhoto() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final response = await _picker.retrieveLostData();
      if (response.isEmpty || response.file == null || !mounted) return;
      await _loadInitialFile(response.file!);
    } catch (e) {
      debugPrint('retrieveLostData error: $e');
    }
  }

  Future<Uint8List> _compressImage(Uint8List rawBytes) async {
    try {
      final compressed = await FlutterImageCompress.compressWithList(
        rawBytes,
        minWidth: 1200,
        minHeight: 1200,
        quality: 75,
        format: CompressFormat.jpeg,
      );
      if (compressed.isNotEmpty) {
        return compressed;
      }
    } catch (e) {
      debugPrint('FlutterImageCompress fallback to raw bytes: $e');
    }
    return rawBytes;
  }

  Future<void> _processPickedFile(XFile picked) async {
    final rawBytes = await picked.readAsBytes();
    if (rawBytes.isEmpty) {
      throw StateError('Selected image file is empty.');
    }
    if (rawBytes.length > 20 * 1024 * 1024) {
      throw StateError('Please choose an image smaller than 20 MB.');
    }

    final compressed = await _compressImage(rawBytes);

    if (compressed.isEmpty || compressed.length > 5 * 1024 * 1024) {
      throw StateError('Photo must be under 5 MB after compression.');
    }

    final aiResult = await (widget.estimator ?? DepthEstimator.instance)
        .estimateDepth(compressed);

    if (!mounted) return;

    setState(() {
      _compressedPhoto = compressed;
      _originalByteSize = rawBytes.length;
      if (aiResult != null) {
        _aiResult = aiResult;
        _selectedDepth = aiResult.level;
        _aiUnavailableNotice = false;
      } else {
        _aiResult = null;
        _aiUnavailableNotice = true;
      }
    });

    widget.onChanged(_compressedPhoto, _selectedDepth);
  }

  Future<void> _capturePhoto(ImageSource source) async {
    if (!widget.enabled || _isProcessing) return;

    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });

    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );

      if (picked == null) {
        if (mounted) {
          setState(() => _errorMessage = 'No photo was selected.');
        }
        return;
      }

      await _processPickedFile(picked);
    } on StateError catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (e) {
      debugPrint('Photo capture error: $e');
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not load photo ($e). Please try another image.';
      });
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _removePhoto() {
    if (!widget.enabled) return;
    setState(() {
      _compressedPhoto = null;
      _originalByteSize = null;
      _aiResult = null;
      _aiUnavailableNotice = false;
      _errorMessage = null;
    });
    widget.onChanged(null, _selectedDepth);
  }

  void _selectDepth(FloodDepthLevel level) {
    if (!widget.enabled) return;
    setState(() {
      _selectedDepth = level;
      _aiResult = null; // User manually corrected/overrode the AI estimate.
    });
    widget.onChanged(_compressedPhoto, _selectedDepth);
  }

  String _formatKb(int bytes) => '${(bytes / 1024).round()} KB';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.dividerColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.flood_outlined, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Flood Photo & Water Depth',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                if (_compressedPhoto != null && _originalByteSize != null)
                  Text(
                    '${_formatKb(_originalByteSize!)} → ${_formatKb(_compressedPhoto!.length)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.green.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Take a photo of the flood water so responders can assess severity.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),

            if (_isProcessing)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Column(
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 8),
                      Text('Processing photo...'),
                    ],
                  ),
                ),
              )
            else if (_compressedPhoto == null)
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: widget.enabled
                          ? () => _capturePhoto(ImageSource.camera)
                          : null,
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Take Flood Photo'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: widget.enabled
                        ? () => _capturePhoto(ImageSource.gallery)
                        : null,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Gallery'),
                  ),
                ],
              )
            else ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    _compressedPhoto!,
                    width: double.infinity,
                    height: 190,
                    fit: BoxFit.cover,
                    errorBuilder: (_, error, _) => Container(
                      height: 120,
                      color: Colors.grey.shade200,
                      alignment: Alignment.center,
                      child: Text('Preview unavailable: $error'),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: widget.enabled
                            ? () => _capturePhoto(ImageSource.camera)
                            : null,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retake Photo'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: widget.enabled ? _removePhoto : null,
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Remove'),
                    ),
                  ],
                ),
              ],

            if (_errorMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                style: TextStyle(color: theme.colorScheme.error, fontSize: 13),
              ),
            ],

            if (_aiUnavailableNotice) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 18,
                      color: Colors.blue.shade800,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'AI depth estimate is not available right now (offline or '
                            'unclear photo). Please select the water depth manually below.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.blue.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_aiResult != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      size: 18,
                      color: Colors.green.shade800,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'AI estimated: ${_aiResult!.rangeText} (${_aiResult!.level.label}). '
                            'This is only an estimate. Tap another option below to correct it.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.green.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 14),
            const Text(
              'Select water depth',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: FloodDepthLevel.values.map((level) {
                final selected = _selectedDepth == level;
                return ChoiceChip(
                  label: Text(level.label),
                  selected: selected,
                  onSelected: widget.enabled
                      ? (_) => _selectDepth(level)
                      : null,
                );
              }).toList(),
            ),
            if (_selectedDepth != null) ...[
              const SizedBox(height: 6),
              Text(
                'Selected: ${_selectedDepth!.label} (${_selectedDepth!.rangeLabel}) — ${_selectedDepth!.description}',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
