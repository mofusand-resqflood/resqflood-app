// ResQFlood | Shelter Manager | Deliver: Photo, officer, signature (RQF-423)
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:signature/signature.dart';
import '../../../../services/pod_service.dart';

class ProofOfDeliveryForm extends StatefulWidget {
  final PodService? service;
  final String? deliveryId;
  final String organisationId;
  final String shelterId;
  final String? convoyId;
  final String? aidPledgeId;
  final String? stockItemId;
  final double quantity;
  final bool initiallyDelivered;
  final VoidCallback? onCompleted;

  const ProofOfDeliveryForm({
    super.key,
    this.service,
    this.deliveryId,
    required this.organisationId,
    required this.shelterId,
    this.convoyId,
    this.aidPledgeId,
    this.stockItemId,
    this.quantity = 1,
    this.initiallyDelivered = false,
    this.onCompleted,
  });

  @override
  State<ProofOfDeliveryForm> createState() => _ProofOfDeliveryFormState();
}

class _ProofOfDeliveryFormState extends State<ProofOfDeliveryForm> {
  final _officerController = TextEditingController();
  final _notesController = TextEditingController();
  final _picker = ImagePicker();
  late final SignatureController _signatureController;
  late final PodService _service;

  Uint8List? _photoBytes;
  bool _isSubmitting = false;
  bool _isDelivered = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? PodService();
    _isDelivered = widget.initiallyDelivered;
    _signatureController = SignatureController(
      penStrokeWidth: 2.5,
      penColor: Colors.black,
      exportBackgroundColor: Colors.white,
    );
  }

  @override
  void dispose() {
    _officerController.dispose();
    _notesController.dispose();
    _signatureController.dispose();
    super.dispose();
  }

  Future<void> _capturePhoto(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: 75,
        maxWidth: 1600,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photoBytes = bytes;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Failed to capture photo: $e');
    }
  }

  Future<void> _submit() async {
    if (_isDelivered || _isSubmitting) return;

    final officer = _officerController.text.trim();
    if (_photoBytes == null || _photoBytes!.isEmpty) {
      setState(() => _error = 'Please capture a handover photo.');
      return;
    }
    if (officer.isEmpty) {
      setState(() => _error = 'Please enter the receiving officer name.');
      return;
    }
    if (_signatureController.isEmpty) {
      setState(() => _error = 'Please provide a digital signature.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      final sigBytes = await _signatureController.toPngBytes();
      if (sigBytes == null || sigBytes.isEmpty) {
        throw Exception('Could not export digital signature.');
      }

      await _service.submitProofOfDelivery(
        deliveryId: widget.deliveryId,
        organisationId: widget.organisationId,
        shelterId: widget.shelterId,
        convoyId: widget.convoyId,
        aidPledgeId: widget.aidPledgeId,
        stockItemId: widget.stockItemId,
        quantity: widget.quantity,
        receivingOfficerName: officer,
        photoBytes: _photoBytes!,
        signatureBytes: sigBytes,
        notes: _notesController.text,
      );

      if (!mounted) return;
      setState(() {
        _isDelivered = true;
        _isSubmitting = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Proof of delivery saved. Handover complete.'),
          backgroundColor: Colors.green,
        ),
      );
      widget.onCompleted?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = '$e'.replaceAll('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    if (_isDelivered) {
      return Card(
        color: Colors.green.shade50,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.verified, color: Colors.green, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Delivery completed and verified. Proof of delivery cannot be resubmitted.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: Colors.green.shade900,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Handover Photo *',
          style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (_photoBytes != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(
              _photoBytes!,
              height: 180,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('pod_camera_button'),
                onPressed: _isSubmitting
                    ? null
                    : () => _capturePhoto(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined),
                label: Text(_photoBytes == null ? 'Take Photo' : 'Retake'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('pod_gallery_button'),
                onPressed: _isSubmitting
                    ? null
                    : () => _capturePhoto(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Gallery'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('pod_officer_field'),
          controller: _officerController,
          enabled: !_isSubmitting,
          decoration: const InputDecoration(
            labelText: 'Receiving Officer Name *',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Digital Signature *',
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            TextButton(
              onPressed: _isSubmitting ? null : () => _signatureController.clear(),
              child: const Text('Clear'),
            ),
          ],
        ),
        Container(
          height: 160,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey.shade400),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Signature(
              key: const Key('pod_signature_pad'),
              controller: _signatureController,
              backgroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _notesController,
          enabled: !_isSubmitting,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Handover Notes (optional)',
            border: OutlineInputBorder(),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w500),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const Key('pod_submit_button'),
          onPressed: _isSubmitting ? null : _submit,
          icon: _isSubmitting
              ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
              : const Icon(Icons.check_circle_outline),
          label: Text(
            _isSubmitting
                ? 'Saving Handover...'
                : 'Mark Delivered and Complete Handover',
          ),
        ),
      ],
    );
  }
}