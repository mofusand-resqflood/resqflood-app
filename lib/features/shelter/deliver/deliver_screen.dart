// ResQFlood | Shelter Manager | Deliver: Deliver tab
import 'package:flutter/material.dart';

import 'widgets/delivery_stepper.dart';

class DeliverScreen extends StatelessWidget {
  const DeliverScreen({super.key});

  // RQF-422: 5-step delivery stepper. Live Tracking, POD and the other
  // Deliver widgets are added by their own stories.
  @override
  Widget build(BuildContext context) {
    return ListView(children: const [DeliveryStepper()]);
  }
}