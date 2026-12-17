import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../models/case_update.dart';

class CaseTimeline extends StatelessWidget {
  final String caseId;

  const CaseTimeline({super.key, required this.caseId});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: Supabase.instance.client
          .from('case_updates')
          .stream(primaryKey: ['id'])
          .eq('case_id', caseId)
          .order('created_at', ascending: true),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'Unable to load timeline: ${snapshot.error}',
              style: const TextStyle(color: Colors.red, fontSize: 12),
            ),
          );
        }

        final updates = (snapshot.data ?? [])
            .map((row) => CaseUpdate.fromJson(row))
            .toList();

        if (updates.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No updates recorded for this case yet.',
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        return Column(
          children: List.generate(updates.length, (index) {
            final update = updates[index];
            final isLast = index == updates.length - 1;
            return _TimelineTile(
              update: update,
              isLast: isLast,
              textTheme: textTheme,
            );
          }),
        );
      },
    );
  }
}

class _TimelineTile extends StatelessWidget {
  final CaseUpdate update;
  final bool isLast;
  final TextTheme textTheme;

  const _TimelineTile({
    required this.update,
    required this.isLast,
    required this.textTheme,
  });

  @override
  Widget build(BuildContext context) {
    final timeText = DateFormat.jm().format(update.createdAt); // e.g. 10:42 AM

    Color dotColor;
    IconData icon;
    switch (update.updateType.toLowerCase()) {
      case 'resident':
        dotColor = Colors.orange.shade700;
        icon = Icons.person_outline;
        break;
      case 'status':
        dotColor = Colors.blue.shade700;
        icon = Icons.sync;
        break;
      default:
        dotColor = Colors.blueGrey;
        icon = Icons.notes;
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Timeline line + dot
          SizedBox(
            width: 32,
            child: Column(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: dotColor.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(color: dotColor, width: 1.5),
                  ),
                  child: Icon(icon, size: 15, color: dotColor),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: Colors.grey.shade300,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Content
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 4 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          update.message,
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        timeText,
                        style: textTheme.labelSmall?.copyWith(
                          color: Colors.grey.shade600,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        '${update.actorName} · ${update.formattedRole}',
                        style: textTheme.bodySmall?.copyWith(
                          color: Colors.grey.shade700,
                        ),
                      ),
                      if (update.status != null &&
                          update.status!.trim().isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            update.status!.toUpperCase().replaceAll('_', ' '),
                            style: textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}