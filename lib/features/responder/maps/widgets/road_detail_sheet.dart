import 'package:flutter/material.dart';
import '../../../../models/road_status.dart';

class RoadDetailSheet extends StatelessWidget {
  final RoadStatus road;
  final VoidCallback onVerify;

  const RoadDetailSheet({super.key, required this.road, required this.onVerify});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isVerified = road.status == 'verified';
    final isImpassable = road.isImpassable;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('ROAD STATUS', style: textTheme.labelLarge?.copyWith(letterSpacing: 1.5, color: Colors.grey.shade600)),
              if (isVerified)
                const Chip(avatar: Icon(Icons.verified, size: 16, color: Colors.green), label: Text('VERIFIED'), backgroundColor: Color(0xFFE8F5E9)),
            ],
          ),
          const SizedBox(height: 8),
          Text(road.roadName, style: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),

          // Passable / Impassable Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isImpassable ? Colors.red.shade50 : Colors.green.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: isImpassable ? Colors.red : Colors.green),
            ),
            child: Row(
              children: [
                Icon(isImpassable ? Icons.block : Icons.check_circle, color: isImpassable ? Colors.red : Colors.green),
                const SizedBox(width: 12),
                Text(
                  isImpassable ? 'IMPASSABLE' : 'PASSABLE',
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isImpassable ? Colors.red.shade800 : Colors.green.shade800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Details
          _buildDetailRow(Icons.water, 'Water Level', road.waterLevel ?? 'None reported'),
          const SizedBox(height: 8),
          _buildDetailRow(Icons.warning_amber, 'Obstacles', road.obstacle ?? 'None reported'),
          const SizedBox(height: 8),
          _buildDetailRow(Icons.notes, 'Notes', road.note.isEmpty ? 'No notes' : road.note),

          const SizedBox(height: 24),

          // Actions
          if (!isVerified)
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton.icon(
                onPressed: onVerify,
                icon: const Icon(Icons.verified_user),
                label: const Text('Verify Report'),
                style: FilledButton.styleFrom(backgroundColor: Colors.blue.shade800),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: Colors.grey.shade600),
        const SizedBox(width: 8),
        SizedBox(
          width: 90,
          child: Text(label, style: TextStyle(color: Colors.grey.shade600, fontWeight: FontWeight.w500)),
        ),
        Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600))),
      ],
    );
  }
}