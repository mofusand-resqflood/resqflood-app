// ResQFlood | Shelter Manager | Deliver: Deliver tab
import 'package:flutter/material.dart';

import '../../../models/convoy.dart';
import '../../../services/convoy_service.dart';
import 'widgets/delivery_stepper.dart';
import 'widgets/dropoff_team_card.dart';
import 'widgets/proof_of_delivery_form.dart';
import 'widgets/unloading_checklist_section.dart';

class DeliverScreen extends StatefulWidget {
  const DeliverScreen({super.key, this.convoyStream, this.onUpdateStep});

  final Stream<Convoy?>? convoyStream;
  final DeliveryStepUpdater? onUpdateStep;

  @override
  State<DeliverScreen> createState() => _DeliverScreenState();
}

class _DeliverScreenState extends State<DeliverScreen> {
  /// The active convoy. Created once, so the cards below do not restart
  /// their stream every time this screen rebuilds.
  late final Stream<Convoy?>? _stream = widget.convoyStream ?? _defaultStream();

  static Stream<Convoy?>? _defaultStream() {
    try {
      return ConvoyService().watchActiveConvoy();
    } catch (_) {
      // Supabase is not started (widget tests): the cards handle null.
      return null;
    }
  }

  // RQF-421: DropoffTeamCard (destination PPS address, radio channel,
  // convoy drivers & vehicles, cargo details).
  // RQF-422: 5-step delivery stepper.
  // RQF-438: unloading checklist and proof of delivery for the active convoy.
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Convoy?>(
      stream: _stream,
      builder: (context, snapshot) {
        final convoy = snapshot.data;
        return ListView(
          key: const PageStorageKey<String>('shelter_deliver'),
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            DropoffTeamCard(convoyStream: _stream),
            DeliveryStepper(
              convoyStream: _stream,
              onUpdateStep: widget.onUpdateStep,
            ),
            if (convoy != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: UnloadingChecklistSection(convoyId: convoy.id),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    key: const Key('deliver_open_pod_button'),
                    onPressed: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            ProofOfDeliveryForm(convoyId: convoy.id),
                      ),
                    ),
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
