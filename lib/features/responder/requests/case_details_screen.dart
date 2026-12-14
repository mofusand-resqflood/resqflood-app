import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../models/rescue_case.dart';
import 'widgets/mission_status_buttons.dart';

class CaseDetailsScreen extends StatelessWidget {
  final String caseId;

  const CaseDetailsScreen({super.key, required this.caseId});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: const Color(0xFFF0F2F5), // Slightly darker background to make cards pop
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 1,
        foregroundColor: Colors.black,
        title: Text('Mission Briefing', style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: Supabase.instance.client
            .from('cases')
            .stream(primaryKey: ['id'])
            .eq('id', caseId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(child: Text('Mission data unavailable.'));
          }

          final caseData = snapshot.data!.first;
          final rescueCase = RescueCase.fromJson(caseData);
          final priorityColor = _getPriorityColor(rescueCase.priority);

          return SingleChildScrollView(
            child: Column(
              children: [
                // --- TACTICAL HEADER BANNER ---
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                  decoration: BoxDecoration(
                    color: priorityColor,
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${rescueCase.priority} PRIORITY',
                              style: textTheme.labelLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1.5),
                            ),
                          ),
                          Text(
                            rescueCase.caseRef,
                            style: textTheme.titleMedium?.copyWith(color: Colors.white70, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        rescueCase.title,
                        style: textTheme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      // --- LOCATION CARD ---
                      _buildTacticalCard(
                        title: 'LOCATION',
                        icon: Icons.my_location,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                rescueCase.latitude != null && rescueCase.longitude != null
                                    ? '${rescueCase.latitude!.toStringAsFixed(5)}, ${rescueCase.longitude!.toStringAsFixed(5)}'
                                    : 'GPS Not Provided',
                                style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (rescueCase.latitude != null && rescueCase.longitude != null)
                              FilledButton.icon(
                                onPressed: () => _openMap(rescueCase.latitude!, rescueCase.longitude!),
                                icon: const Icon(Icons.navigation, size: 18),
                                label: const Text('NAVIGATE'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.blueGrey.shade800,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // --- STATUS & ACTION CARD ---
                      _buildTacticalCard(
                        title: 'MISSION STATUS',
                        icon: Icons.radar,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: _getStatusColor(rescueCase.status).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: _getStatusColor(rescueCase.status), width: 2),
                              ),
                              child: Text(
                                rescueCase.status.toUpperCase().replaceAll('_', ' '),
                                style: textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: _getStatusColor(rescueCase.status).withValues(alpha: 0.9),
                                ),
                              ),
                            ),

                            const SizedBox(height: 24),

                            if (rescueCase.assignedTeamId == null)
                              SizedBox(
                                width: double.infinity,
                                height: 60, // Massive button for gloves/urgency
                                child: FilledButton(
                                  onPressed: () => _acceptMission(context, rescueCase),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.green.shade600,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.check_circle, size: 28, color: Colors.white),
                                      SizedBox(width: 12),
                                      Text('ACCEPT MISSION', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
                                    ],
                                  ),
                                ),
                              )
                            else
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('UPDATE PHASE:', style: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.bold, color: Colors.grey.shade600)),
                                  const SizedBox(height: 12),
                                  MissionStatusButtons(
                                    caseId: rescueCase.id,
                                    currentStatus: rescueCase.status,
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTacticalCard({required String title, required IconData icon, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade300, width: 1.5), // Solid border for tactical look
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: Colors.blueGrey.shade700),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 1.1, color: Colors.blueGrey.shade700),
              ),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Color _getPriorityColor(String priority) {
    switch (priority) {
      case 'P1': return Colors.red.shade800; // Deep tactical red
      case 'P2': return Colors.orange.shade800;
      case 'P3': return Colors.blue.shade800;
      default: return Colors.grey.shade800;
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'resolved': return Colors.green;
      case 'on_scene': return Colors.orange;
      case 'in_progress': return Colors.blue;
      case 'assigned': return Colors.purple;
      default: return Colors.grey;
    }
  }

  Future<void> _openMap(double lat, double lng) async {
    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _acceptMission(BuildContext context, RescueCase rescueCase) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    try {
      final currentCase = await Supabase.instance.client
          .from('cases')
          .select('assigned_team_id')
          .eq('id', rescueCase.id)
          .maybeSingle();

      if (currentCase != null && currentCase['assigned_team_id'] != null) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('ABORT: Another unit has taken this mission.'), backgroundColor: Colors.red),
          );
        }
        return;
      }

      await Supabase.instance.client.from('cases').update({
        'assigned_team_id': userId,
        'status': 'assigned',
      }).eq('id', rescueCase.id);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('MISSION ACCEPTED. Proceed to location.'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    }
  }
}