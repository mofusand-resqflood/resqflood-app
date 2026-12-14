// ResQFlood | First Responder | Home: Command Center tab
//
// RQF-367: the Home tab assembles its sections in one scrolling list:
// current mission (RQF-362), AI dispatch command card and the mini
// operational map. The live alerts feed (RQF-361) is pinned above every
// tab by ResponderShell, so it also shows at the top of this tab.
//
// RQF-358: showAppBar allows this screen to be embedded inside
// ResponderShell without displaying a second AppBar. It defaults to true
// so existing routes and tests retain their original behaviour.

import 'package:flutter/material.dart';

import '../../../services/location_broadcast_service.dart';
import '../../../services/mission_service.dart';
import '../shell/profile_sheet.dart';
import 'widgets/current_mission_card.dart';
import 'widgets/dispatch_command_card.dart';
import 'widgets/mini_operational_map.dart';

class CommandCenterScreen extends StatefulWidget {
  const CommandCenterScreen({
    super.key,
    this.broadcastService,
    this.teamId,
    this.stationId,
    this.memberId,
    this.fullName,
    this.activeRequestId,
    this.missionService,
    this.mapData,
    this.showMapTiles = true,
    this.showAppBar = true,
    this.showMiniMap = true,
  });

  final LocationBroadcastService? broadcastService;
  final String? teamId;
  final String? stationId;
  final String? memberId;
  final String? fullName;
  final String? activeRequestId;

  /// Whether to display this screen's own AppBar.
  ///
  /// Set to false when this screen is embedded inside ResponderShell,
  /// which already provides the global header.
  final bool showAppBar;

  /// Whether to display the mini operational map below the cards.
  ///
  /// ResponderShell sets this to false because the map has its own Maps tab.
  final bool showMiniMap;

  /// Passed to [CurrentMissionCard]. Defaults to a Supabase-backed service.
  final MissionService? missionService;

  /// Data for the mini operational map.
  /// Defaults to [MiniOperationalMapData.sample] until live feeds exist.
  final MiniOperationalMapData? mapData;

  /// Tests set this to false so no map tiles are downloaded.
  final bool showMapTiles;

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
      appBar: widget.showAppBar
          ? AppBar(
              title: const Text('Command Center'),
              actions: [
                IconButton(
                  tooltip: 'Responder Profile & Duty',
                  icon: const Icon(Icons.account_circle_outlined),
                  onPressed: _openProfileSheet,
                ),
              ],
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          CurrentMissionCard(
            broadcastService: _broadcastService,
            missionService: widget.missionService,
            requestId: widget.activeRequestId,
          ),
          const SizedBox(height: 12),
          const DispatchCommandCard(),
          if (widget.showMiniMap) ...[
            const SizedBox(height: 12),
            MiniOperationalMap(
              data: widget.mapData ?? MiniOperationalMapData.sample(),
              showTiles: widget.showMapTiles,
            ),
          ],
        ],
      ),
    );
  }
}