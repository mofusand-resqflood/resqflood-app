// ResQFlood | Shelter Manager | Deliver: Deliver tab
import 'package:flutter/material.dart';

import '../../../models/convoy.dart';
import 'widgets/delivery_stepper.dart';
import 'widgets/dropoff_team_card.dart';
import 'widgets/proof_of_delivery_form.dart';

class DeliverScreen extends StatefulWidget {
  const DeliverScreen({
    super.key,
    this.convoyStream,
    this.onUpdateStep,
  });

  final Stream<Convoy?>? convoyStream;
  final DeliveryStepUpdater? onUpdateStep;

  @override
  State<DeliverScreen> createState() => _DeliverScreenState();
}

class _DeliverScreenState extends State<DeliverScreen> {
  Stream<Convoy?>? _broadcastStream;

  @override
  void initState() {
    super.initState();
    _initStream();
  }

  @override
  void didUpdateWidget(covariant DeliverScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.convoyStream != widget.convoyStream) {
      _initStream();
    }
  }

  void _initStream() {
    final s = widget.convoyStream;
    _broadcastStream = s == null
        ? null
        : (s.isBroadcast ? s : s.asBroadcastStream());
  }

  // RQF-421: DropoffTeamCard (destination PPS address, radio channel,
  // convoy drivers & vehicles, cargo details).
  // RQF-422: 5-step delivery stepper.
  // RQF-423: Proof of delivery form (photo, officer name, signature).
  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const PageStorageKey<String>('shelter_deliver'),
      padding: const EdgeInsets.only(bottom: 120),
      children: [
        DropoffTeamCard(convoyStream: _broadcastStream),
        DeliveryStepper(
          convoyStream: _broadcastStream,
          onUpdateStep: widget.onUpdateStep,
        ),
        StreamBuilder<Convoy?>(
          stream: _broadcastStream,
          builder: (context, snapshot) {
            final convoy = snapshot.data ?? Convoy.sample();
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Proof of Delivery',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 12),
                      ProofOfDeliveryForm(
                        organisationId:
                        convoy.organisationId ?? '10000000-0000-4000-8000-000000000002',
                        shelterId: convoy.shelterId ?? '5e1e0000-0000-4000-8000-000000000003S',
                        convoyId: '5b291d63-c7cd-4618-994d-2d835a2fb48f',
                        initiallyDelivered:
                        convoy.status == 'delivered' || convoy.isDelivered,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}