import 'package:flutter/material.dart';

class HouseholdResultCard extends StatelessWidget {
  const HouseholdResultCard({
    super.key,
    required this.resident,
  });

  final Map<String, dynamic> resident;

  @override
  Widget build(BuildContext context) {
    final name = resident['full_name'] as String? ?? 'Resident';
    final phone = resident['phone'] as String? ?? '';
    final adults = (resident['adults'] as num?)?.toInt() ?? 0;
    final elderly = (resident['elderly'] as num?)?.toInt() ?? 0;
    final children = (resident['children'] as num?)?.toInt() ?? 0;
    final disabled = (resident['disabled'] as num?)?.toInt() ?? 0;
    final people = (resident['people_count'] as num?)?.toInt() ?? 0;
    final medical = resident['medical_notes'] as String? ?? '';
    final mobility = resident['mobility_notes'] as String? ?? '';
    final alreadyCheckedIn = resident['already_checked_in'] == true;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.verified_user, color: Colors.green),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Verified resident',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (alreadyCheckedIn)
                  const Chip(
                    label: Text('Already checked in'),
                    avatar: Icon(Icons.warning_amber, size: 18),
                  ),
              ],
            ),
            const Divider(height: 24),
            Text(name, style: Theme.of(context).textTheme.titleLarge),
            if (phone.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('Phone: $phone'),
            ],
            const SizedBox(height: 16),
            Text(
              'Household size: $people',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            _detail('Adults', adults),
            _detail('Elderly', elderly),
            _detail('Children', children),
            _detail('Persons with disabilities', disabled),
            if (medical.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'Medical notes',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(medical),
            ],
            if (mobility.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'Mobility notes',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(mobility),
            ],
            if (alreadyCheckedIn) ...[
              const SizedBox(height: 12),
              const Text(
                'This resident already has an active shelter check-in. '
                'A second check-in is not allowed.',
                style: TextStyle(color: Colors.red),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _detail(String label, int value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            value.toString(),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
 