// ResQFlood | Shelter Manager | Deliver: Deliver tab
// RQF-421: DropoffTeamCard
// RQF-422: DeliveryStepper (5 steps)
// RQF-438: Unloading checklist per active convoy + Proof of Delivery entry
import 'package:flutter/material.dart';

import '../../../models/convoy.dart';
import '../../../services/convoy_service.dart';
import 'widgets/delivery_stepper.dart';
import 'widgets/dropoff_team_card.dart';
import 'widgets/proof_of_delivery_form.dart';
import 'widgets/unloading_checklist_section.dart';

class DeliverScreen extends StatelessWidget {
  const DeliverScreen({
    super.key,
    this.convoyStream,
    this.onUpdateStep,
  });

  final Stream<Convoy?>? convoyStream;
  final DeliveryStepUpdater? onUpdateStep;

  Stream<Convoy?>? _resolveStream() {
    if (convoyStream != null) return convoyStream;
    try {
      return ConvoyService().watchActiveConvoy();
    } catch (_) {
      // Supabase not initialized (widget tests) — let children handle null.
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveStream = _resolveStream();

    return StreamBuilder<Convoy?>(
      stream: effectiveStream,
      builder: (context, snapshot) {
        final convoy = snapshot.data;

        return ListView(
          key: const PageStorageKey<String>('shelter_deliver'),
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            DropoffTeamCard(convoyStream: effectiveStream),
            DeliveryStepper(
              convoyStream: effectiveStream,
              onUpdateStep: onUpdateStep,
            ),
            if (convoy != null) ...[
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: UnloadingChecklistSection(convoyId: convoy.id),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton.icon(
                    key: const Key('deliver_open_pod_button'),
                    onPressed: () {
                      Navigator.push<void>(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              ProofOfDeliveryForm(convoyId: convoy.id),
                        ),
                      );
                    },
                    icon: const Icon(Icons.edit_note),
                    label: const Text('Sign Proof of Delivery'),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}