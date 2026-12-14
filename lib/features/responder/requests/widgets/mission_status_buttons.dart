import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MissionStatusButtons extends StatefulWidget {
  final String caseId;
  final String currentStatus;

  const MissionStatusButtons({
    super.key,
    required this.caseId,
    required this.currentStatus,
  });

  @override
  State<MissionStatusButtons> createState() => _MissionStatusButtonsState();
}

class _MissionStatusButtonsState extends State<MissionStatusButtons> {
  bool _isUpdating = false;

  Future<void> _updateStatus(String newStatus) async {
    setState(() => _isUpdating = true);
    try {
      await Supabase.instance.client
          .from('cases')
          .update({'status': newStatus})
          .eq('id', widget.caseId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Mission updated to: ${newStatus.toUpperCase()}'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isUpdating) {
      return const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()));
    }

    // Define the phases a responder goes through
    final phases = ['in_progress', 'on_scene', 'resolved'];

    return Column(
      children: phases.map((phase) {
        final isCurrent = widget.currentStatus == phase;

        // Choose color based on phase
        Color activeColor;
        if (phase == 'resolved') activeColor = Colors.green;
        else if (phase == 'on_scene') activeColor = Colors.orange;
        else activeColor = Colors.blue;

        return Padding(
          padding: const EdgeInsets.only(bottom: 8.0),
          child: SizedBox(
            width: double.infinity,
            height: 50, // Easy to tap
            child: OutlinedButton(
              onPressed: () {
                if (!isCurrent) _updateStatus(phase);
              },
              style: OutlinedButton.styleFrom(
                backgroundColor: isCurrent ? activeColor : Colors.transparent,
                foregroundColor: isCurrent ? Colors.white : activeColor,
                side: BorderSide(color: activeColor, width: 2),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Text(
                phase.replaceAll('_', ' ').toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: 1.0),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}