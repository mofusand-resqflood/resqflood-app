import 'package:flutter/material.dart';
import '../../../../models/blocked_road.dart';

class RoadDetailSheet extends StatelessWidget {
  final BlockedRoad road;
  final VoidCallback onVerify;

  const RoadDetailSheet({
    super.key,
    required this.road,
    required this.onVerify,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isVerified = road.status == 'verified';
    final noteLower = road.note.toLowerCase();

    final isImpassable = noteLower.contains('tree') ||
        noteLower.contains('landslide') ||
        noteLower.contains('deep') ||
        noteLower.contains('blocked') ||
        noteLower.contains('impassable');

    String waterLevel = 'None reported';
    if (noteLower.contains('1m') || noteLower.contains('meter') || noteLower.contains('high')) {
      waterLevel = 'High (Impassable)';
    } else if (noteLower.contains('knee')) {
      waterLevel = 'Knee Deep';
    } else if (noteLower.contains('waist')) {
      waterLevel = 'Waist Deep';
    }

    String obstacle = 'None reported';
    if (noteLower.contains('tree')) obstacle = 'Fallen Tree';
    if (noteLower.contains('landslide')) obstacle = 'Landslide';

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
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'ROAD STATUS',
                style: textTheme.labelLarge?.copyWith(
                  letterSpacing: 1.5,
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (isVerified)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.green.shade200),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.verified, size: 14, color: Colors.green),
                      const SizedBox(width: 4),
                      Text(
                        'VERIFIED',
                        style: TextStyle(
                          color: Colors.green.shade800,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            road.roadName,
            style: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isImpassable ? Colors.red.shade50 : Colors.green.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isImpassable ? Colors.red.shade300 : Colors.green.shade300,
                width: 2,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isImpassable ? Icons.block : Icons.check_circle,
                  color: isImpassable ? Colors.red : Colors.green,
                ),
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
          const SizedBox(height: 24),
          _buildDetailRow(Icons.water, 'Water Level', waterLevel),
          const SizedBox(height: 12),
          _buildDetailRow(Icons.warning_amber_rounded, 'Obstacles', obstacle),
          const SizedBox(height: 12),
          _buildDetailRow(
            Icons.notes,
            'Notes',
            road.note.isEmpty ? 'No additional notes' : road.note,
          ),
          const SizedBox(height: 32),
          if (!isVerified)
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton.icon(
                onPressed: onVerify,
                icon: const Icon(Icons.verified_user),
                label: const Text(
                  'Verify Report',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.blue.shade800,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              height: 54,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
                label: const Text(
                  'Close',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: Colors.grey.shade500),
        const SizedBox(width: 12),
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: TextStyle(color: Colors.grey.shade600, fontWeight: FontWeight.w500),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600, height: 1.3),
          ),
        ),
      ],
    );
  }
}