// ResQFlood | Shelter Manager | Deliver: Photo, officer, signature
import 'package:flutter/material.dart';

import '../../../../models/convoy_cargo_item.dart';
import '../../../../services/convoy_service.dart';
import '../../../../services/pod_service.dart';

class ProofOfDeliveryForm extends StatefulWidget {
  const ProofOfDeliveryForm({
    super.key,
    required this.convoyId,
    this.convoyService,
    this.podService,
  });

  final String convoyId;

  /// Tests pass their own services. The app uses the real ones.
  final ConvoyService? convoyService;
  final PodService? podService;

  @override
  State<ProofOfDeliveryForm> createState() => _ProofOfDeliveryFormState();
}

class _ProofOfDeliveryFormState extends State<ProofOfDeliveryForm> {
  late final Stream<UnloadingChecklist?> _checklistStream =
      (widget.convoyService ?? ConvoyService())
          .watchUnloadingChecklist(widget.convoyId);
  final _receivedByController = TextEditingController();
  final _notesController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _receivedByController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _receivedByController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Please enter the name of the person receiving.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await (widget.podService ?? PodService()).submitProofOfDelivery(
        convoyId: widget.convoyId,
        receivedBy: name,
        notes: _notesController.text.trim(),
      );
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Proof of delivery submitted.'),
          backgroundColor: Colors.green,
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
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
              TextField(
                key: const Key('pod_received_by_field'),
                controller: _receivedByController,
                enabled: complete && !_submitting,
                decoration: const InputDecoration(
                  labelText: 'Received by (name)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('pod_notes_field'),
                controller: _notesController,
                enabled: complete && !_submitting,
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
              const SizedBox(height: 24),
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  key: const Key('pod_submit_button'),
                  onPressed: (!complete || _submitting) ? null : _submit,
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
                    complete ? 'Sign and Submit' : 'Checklist required',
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
        },
      ),
    );
  }
}
