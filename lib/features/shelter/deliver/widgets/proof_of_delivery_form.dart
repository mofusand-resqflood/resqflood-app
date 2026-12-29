// ResQFlood | Shelter Manager | Deliver: Photo, officer, signature (RQF-423)
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:signature/signature.dart';

import '../../../../core/app_error.dart';
import '../../../../models/convoy_cargo_item.dart';
import '../../../../services/convoy_service.dart';
import '../../../../services/pod_service.dart';

/// Returns the bytes of a photo, or null when the user cancels.
typedef PodPhotoPicker = Future<Uint8List?> Function(ImageSource source);

class ProofOfDeliveryForm extends StatefulWidget {
  const ProofOfDeliveryForm({
    super.key,
    required this.convoyId,
    this.convoyService,
    this.podService,
    this.photoPicker,
    this.signatureExporter,
  });

  final String convoyId;

  /// Tests pass their own services and inputs. The app uses the real ones.
  final ConvoyService? convoyService;
  final PodService? podService;
  final PodPhotoPicker? photoPicker;
  final Future<Uint8List?> Function()? signatureExporter;

  @override
  State<ProofOfDeliveryForm> createState() => _ProofOfDeliveryFormState();
}

class _ProofOfDeliveryFormState extends State<ProofOfDeliveryForm> {
  late final Stream<UnloadingChecklist?> _checklistStream =
      (widget.convoyService ?? ConvoyService()).watchUnloadingChecklist(
        widget.convoyId,
      );
  late final PodService _podService = widget.podService ?? PodService();
  late Future<List<PledgeOption>> _pledges = _loadPledges();
  final _receivedByController = TextEditingController();
  final _notesController = TextEditingController();
  final _signatureController = SignatureController(
    penStrokeWidth: 2.5,
    penColor: Colors.black,
    exportBackgroundColor: Colors.white,
  );
  Uint8List? _photo;
  String? _pledgeId;
  bool _submitting = false;
  bool _done = false;
  String? _error;

  /// RQF-450: why the server did not save it.
  AppError? _failure;

  Future<List<PledgeOption>> _loadPledges() =>
      _podService.openPledges(widget.convoyId);

  @override
  void dispose() {
    _receivedByController.dispose();
    _notesController.dispose();
    _signatureController.dispose();
    super.dispose();
  }

  static Future<Uint8List?> _pickWithDevice(ImageSource source) async {
    final file = await ImagePicker().pickImage(
      source: source,
      imageQuality: 75,
      maxWidth: 1600,
    );
    return file?.readAsBytes();
  }

  Future<void> _addPhoto(ImageSource source) async {
    try {
      final bytes = await (widget.photoPicker ?? _pickWithDevice)(source);
      if (bytes == null || !mounted) return;
      setState(() {
        _photo = bytes;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not open the camera or gallery.');
    }
  }

  Future<void> _submit(List<PledgeOption> pledges) async {
    if (_submitting || _done) return;

    final name = _receivedByController.text.trim();
    final signed =
        widget.signatureExporter != null || _signatureController.isNotEmpty;
    final missing = _photo == null
        ? 'Please take a handover photo.'
        : name.isEmpty
        ? 'Please enter the receiving officer name.'
        : !signed
        ? 'Please sign in the signature box.'
        : pledges.isNotEmpty && _pledgeId == null
        ? 'Please choose the pledge that was delivered.'
        : null;
    if (missing != null) {
      setState(() => _error = missing);
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
      _failure = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final signature =
          await (widget.signatureExporter ?? _signatureController.toPngBytes)();
      await _podService.submitProofOfDelivery(
        convoyId: widget.convoyId,
        receivedBy: name,
        photoBytes: _photo!,
        signatureBytes: signature ?? Uint8List(0),
        aidPledgeId: _pledgeId,
        notes: _notesController.text.trim(),
      );
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Delivery completed. Proof of delivery saved.'),
          backgroundColor: Colors.green,
        ),
      );
      if (!mounted) return;
      // A saved delivery cannot be sent again.
      setState(() {
        _done = true;
        _submitting = false;
      });
      if (navigator.canPop()) navigator.pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _failure = e is PodException
              ? e.error
              : AppError.from(e, fallback: e.toString());
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('proof_of_delivery_form'),
      appBar: AppBar(title: const Text('Proof of Delivery')),
      body: StreamBuilder<UnloadingChecklist?>(
        stream: _checklistStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final complete = snapshot.data?.isComplete == true;
          return FutureBuilder<List<PledgeOption>>(
            future: _pledges,
            builder: (context, pledges) => _buildForm(complete, pledges),
          );
        },
      ),
    );
  }

  Widget _buildForm(
    bool complete,
    AsyncSnapshot<List<PledgeOption>> pledgeSnapshot,
  ) {
    final pledges = pledgeSnapshot.data;
    final enabled = complete && !_submitting && !_done;
    final heading = Theme.of(context).textTheme.titleSmall
        ?.copyWith(fontWeight: FontWeight.bold);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!complete)
          Container(
            key: const Key('pod_checklist_gate_warning'),
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.shade300),
            ),
            child: const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.orange),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Complete and confirm the unloading checklist before signing proof of delivery.',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        Text('Handover photo *', style: heading),
        const SizedBox(height: 8),
        if (_photo != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              _photo!,
              key: const Key('pod_photo_preview'),
              height: 180,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Text('Photo added.'),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('pod_camera_button'),
                onPressed: enabled ? () => _addPhoto(ImageSource.camera) : null,
                icon: const Icon(Icons.camera_alt_outlined),
                label: Text(_photo == null ? 'Take photo' : 'Retake'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('pod_gallery_button'),
                onPressed: enabled
                    ? () => _addPhoto(ImageSource.gallery)
                    : null,
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Gallery'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (pledgeSnapshot.hasError)
          ListTile(
            key: const Key('pod_pledge_error'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Could not load the pledges.'),
            trailing: TextButton(
              onPressed: () => setState(() => _pledges = _loadPledges()),
              child: const Text('Retry'),
            ),
          )
        else if (pledges != null && pledges.isNotEmpty) ...[
          DropdownButtonFormField<String>(
            key: const Key('pod_pledge_field'),
            initialValue: _pledgeId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Pledge delivered *',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final pledge in pledges)
                DropdownMenuItem(
                  value: pledge.id,
                  child: Text(pledge.label, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: enabled
                ? (value) => setState(() => _pledgeId = value)
                : null,
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          key: const Key('pod_received_by_field'),
          controller: _receivedByController,
          enabled: enabled,
          decoration: const InputDecoration(
            labelText: 'Receiving officer name *',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: Text('Digital signature *', style: heading)),
            TextButton(
              key: const Key('pod_signature_clear'),
              onPressed: enabled ? _signatureController.clear : null,
              child: const Text('Clear'),
            ),
          ],
        ),
        Container(
          height: 160,
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade400),
          ),
          child: IgnorePointer(
            ignoring: !enabled,
            child: Signature(
              key: const Key('pod_signature_pad'),
              controller: _signatureController,
              backgroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('pod_notes_field'),
          controller: _notesController,
          enabled: enabled,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Handover notes (optional)',
            border: OutlineInputBorder(),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: Colors.red)),
        ],
        if (_failure != null) ...[
          const SizedBox(height: 12),
          AppErrorBanner(error: _failure!),
        ],
        const SizedBox(height: 24),
        SizedBox(
          height: 50,
          child: FilledButton.icon(
            key: const Key('pod_submit_button'),
            onPressed: (enabled && pledges != null)
                ? () => _submit(pledges)
                : null,
            icon: _submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.verified_outlined),
            label: Text(
              _done
                  ? 'Delivery completed'
                  : complete
                  ? 'Mark Delivered and Complete Handover'
                  : 'Checklist required',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF147D70),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
