// ResQFlood | Shelter Manager | Deliver: Deliver tab
import 'package:flutter/material.dart';

import '../../../models/convoy.dart';
import 'widgets/delivery_stepper.dart';
import 'widgets/dropoff_team_card.dart';

class DeliverScreen extends StatelessWidget {
  const DeliverScreen({
    super.key,
    this.convoyStream,
    this.onUpdateStep,
  });

  final Stream<Convoy?>? convoyStream;
  final DeliveryStepUpdater? onUpdateStep;

  // RQF-421: DropoffTeamCard (destination PPS address, radio channel,
  // convoy drivers & vehicles, cargo details).
  // RQF-422: 5-step delivery stepper.
  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const PageStorageKey<String>('shelter_deliver'),
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        DropoffTeamCard(convoyStream: convoyStream),
        DeliveryStepper(
          convoyStream: convoyStream,
          onUpdateStep: onUpdateStep,
        ),
      ],
    );
  }
}