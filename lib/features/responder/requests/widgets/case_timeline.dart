import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
 
import '../../../../models/case_update.dart';
 
class CaseTimeline extends StatefulWidget {
  final String caseId;
 
  /// Tests pass their own rows. In the app this stays null and the rows are
  /// streamed live from `case_updates` for this case.
  final Stream<List<Map<String, dynamic>>>? updatesStream;
 
  const CaseTimeline({super.key, required this.caseId, this.updatesStream});
 
  @override
  State<CaseTimeline> createState() => _CaseTimelineState();
}
 
class _CaseTimelineState extends State<CaseTimeline> {
  late final Stream<List<Map<String, dynamic>>> _stream;
 
  @override
  void initState() {
    super.initState();
    // Opened once, so a rebuild of the details screen does not reconnect.
    _stream = widget.updatesStream ?? _openStream();
  }
 
  Stream<List<Map<String, dynamic>>> _openStream() {
    try {
      return Supabase.instance.client
          .from('case_updates')
          .stream(primaryKey: ['id'])
          .eq('case_id', widget.caseId)
          .order('created_at', ascending: true);
    } catch (error) {
      return Stream.error(error);
    }
  }
 
  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
 
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _stream,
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
              'Could not load the case history. Check your connection.',
              key: const Key('case_timeline_error'),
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
    // Today: "10:42 AM". Earlier days also show the date: "16 Dec, 10:42 AM".
    final now = DateTime.now();
    final sameDay = update.createdAt.year == now.year &&
        update.createdAt.month == now.month &&
        update.createdAt.day == now.day;
    final timeText = sameDay
        ? DateFormat.jm().format(update.createdAt)
        : DateFormat('d MMM, h:mm a').format(update.createdAt);
 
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