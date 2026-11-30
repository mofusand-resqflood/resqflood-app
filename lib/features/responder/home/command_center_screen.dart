// ResQFlood | First Responder | Home: Command Center tab
import 'package:flutter/material.dart';

import '../../../services/location_broadcast_service.dart';
import '../shell/profile_sheet.dart';
import 'widgets/mission_status_buttons.dart';

class CommandCenterScreen extends StatefulWidget {
  const CommandCenterScreen({
    super.key,
    this.broadcastService,
    this.teamId,
    this.stationId,
    this.memberId,
    this.fullName,
    this.activeRequestId,
  });

  final LocationBroadcastService? broadcastService;
  final String? teamId;
  final String? stationId;
  final String? memberId;
  final String? fullName;
  final String? activeRequestId;

  @override
  State<CommandCenterScreen> createState() => _CommandCenterScreenState();
}

class _CommandCenterScreenState extends State<CommandCenterScreen> {
  late final LocationBroadcastService _broadcastService;
  late final bool _ownsService;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.broadcastService == null;
    _broadcastService = widget.broadcastService ?? LocationBroadcastService();
    if (widget.teamId != null && widget.teamId!.isNotEmpty) {
      _broadcastService.configureTeam(
        teamId: widget.teamId!,
        stationId: widget.stationId ?? '',
      );
    }
  }

  @override
  void dispose() {
    if (_ownsService) {
      _broadcastService.dispose();
    }
    super.dispose();
  }

  void _openProfileSheet() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (_) => ProfileSheet(
        broadcastService: _broadcastService,
        stationId: widget.stationId,
        memberId: widget.memberId,
        fullName: widget.fullName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Command Center'),
        actions: [
          IconButton(
            tooltip: 'Responder Profile & Duty',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: _openProfileSheet,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          MissionStatusButtons(
            broadcastService: _broadcastService,
            requestId: widget.activeRequestId,
          ),
        ],
      ),
    );
  }
}
