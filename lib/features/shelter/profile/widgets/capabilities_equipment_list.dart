// ResQFlood | Shelter Manager | Organisation Profile: Capabilities & Equipment
import 'package:flutter/material.dart';

import '../../../../services/org_profile_service.dart';

class CapabilitiesEquipmentList extends StatelessWidget {
  const CapabilitiesEquipmentList({super.key, required this.profile});

  final OrgProfileSnapshot profile;

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    required List<String> items,
    required Color color,
    required String emptyText,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 20, color: const Color(0xFF147D70)),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0A3D8A),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (items.isEmpty)
          Text(
            emptyText,
            style: const TextStyle(fontSize: 13, color: Color(0xFF667085)),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: items.map((item) => _chip(item, color)).toList(),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('capabilities_equipment_list'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _section(
          title: 'Capabilities',
          icon: Icons.verified_user_outlined,
          items: profile.capabilities,
          color: const Color(0xFF147D70),
          emptyText: 'No capabilities listed.',
        ),
        const SizedBox(height: 16),
        _section(
          title: 'Equipment',
          icon: Icons.handyman_outlined,
          items: profile.equipment,
          color: const Color(0xFFD97706),
          emptyText: 'No equipment listed.',
        ),
      ],
    );
  }
}
