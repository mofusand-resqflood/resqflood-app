// RQF-389: shows the resident the latest ETA delay a responder broadcast.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../services/case_update_service.dart';

class EtaDelayBanner extends StatelessWidget {
  const EtaDelayBanner({super.key, required this.notice});

  final EtaDelayNotice notice;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final time = DateFormat('h:mm a').format(notice.createdAt.toLocal());

    return Container(
      key: const Key('eta_delay_banner'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.shade300),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.schedule, color: Colors.amber.shade900),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your rescue team is delayed by '
                  '${notice.delayMinutes} min',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.amber.shade900,
                  ),
                ),
                if (notice.reason.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    notice.reason,
                    style: textTheme.bodyMedium?.copyWith(
                      color: Colors.grey.shade800,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  'Updated $time. Help is still on the way.',
                  style: textTheme.bodySmall?.copyWith(
                    color: Colors.grey.shade700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
