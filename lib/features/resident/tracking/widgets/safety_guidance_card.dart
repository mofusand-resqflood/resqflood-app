
import 'package:flutter/material.dart';

class SafetyGuidanceCard extends StatelessWidget {
  const SafetyGuidanceCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.health_and_safety_outlined, color: Colors.blue),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'SAFETY GUIDANCE',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _GuidanceItem(
              icon: Icons.phone_in_talk_outlined,
              text: 'Keep your phone available for updates from the rescue team.',
            ),
            _GuidanceItem(
              icon: Icons.water_outlined,
              text: 'Avoid walking or driving through floodwater.',
            ),
            _GuidanceItem(
              icon: Icons.electrical_services_outlined,
              text: 'Stay away from fallen power lines and electrical equipment.',
            ),
            _GuidanceItem(
              icon: Icons.groups_outlined,
              text: 'Keep household members together in a safer location if possible.',
            ),
            _GuidanceItem(
              icon: Icons.campaign_outlined,
              text: 'Follow instructions from official emergency responders.',
            ),
          ],
        ),
      ),
    );
  }
}

class _GuidanceItem extends StatelessWidget {
  final IconData icon;
  final String text;

  const _GuidanceItem({
    required this.icon,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: Colors.blueGrey),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
