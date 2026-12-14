import 'package:flutter/material.dart';
import '../../../../models/live_alert.dart';
import '../../../../services/live_alerts_service.dart';
import '../../requests/case_details_screen.dart';

class LiveAlertsFeed extends StatefulWidget {
  const LiveAlertsFeed({super.key});

  @override
  State<LiveAlertsFeed> createState() => _LiveAlertsFeedState();
}

class _LiveAlertsFeedState extends State<LiveAlertsFeed> {
  final LiveAlertsService _service = LiveAlertsService();

  @override
  void initState() {
    super.initState();
    _service.startListening();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  String _timeAgo(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<LiveAlert>>(
      stream: _service.alertsStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const Center(child: Text('Waiting for live alerts...'));
        }

        final alerts = snapshot.data!;

        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: alerts.length,
          itemBuilder: (context, index) {
            final alert = alerts[index];
            final ui = alert.uiData;

            return Card(
              margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: ui['color'].withValues(alpha: 0.1),
                  child: Icon(ui['icon'], color: ui['color'], size: 20),
                ),
                title: Text(alert.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: Text(alert.message, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Text(
                  _timeAgo(alert.timestamp),
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                ),
                onTap: () {
                  if (alert.caseId != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Opening case ${alert.caseId}')),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('This alert has no linked case.')),
                    );
                  }
                },
              ),
            );
          },
        );
      },
    );
  }
}