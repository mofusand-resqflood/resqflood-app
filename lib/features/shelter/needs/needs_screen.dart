// ResQFlood | Shelter Manager | Needs: Area needs tab
import 'package:flutter/material.dart';

import '../../../models/area_need.dart';
import '../../../services/needs_service.dart';
import '../../../services/pledge_service.dart';
import '../pledge/new_aid_pledge_sheet.dart';
import 'widgets/area_need_card.dart';
import 'widgets/demand_inundation_map.dart';
import 'widgets/need_filter_chips.dart';

class NeedsScreen extends StatefulWidget {
  const NeedsScreen({
    super.key,
    this.needsService = const NeedsService(),
    this.pledgeService,
    this.showMapTiles = true,
  });

  final NeedsService needsService;
  final PledgeService? pledgeService;

  /// Tests set this to false so no map tiles are downloaded.
  final bool showMapTiles;

  @override
  State<NeedsScreen> createState() => _NeedsScreenState();
}

class _NeedsScreenState extends State<NeedsScreen> {
  late Future<List<AreaNeed>> _needs;

  /// RQF-416: one key per area card, so a map pin can scroll to its card.
  final Map<String, GlobalKey> _cardKeys = {};
  String? _focusedAreaId;
  NeedFilter _selectedFilter = NeedFilter.all;

  @override
  void initState() {
    super.initState();
    _needs = widget.needsService.getAreaNeeds();
  }

  Future<void> _reload() async {
    final next = widget.needsService.getAreaNeeds();
    setState(() {
      _needs = next;
    });
    try {
      await next;
    } catch (_) {
      // The error state is shown by the FutureBuilder.
    }
  }

  Future<void> _openPledgeForNeed(AreaNeed need) async {
    await NewAidPledgeSheet.show(
      context,
      prefill: need.toPledgePrefill(sourceLabel: 'Area Needs'),
      pledgeService: widget.pledgeService,
    );
  }

  /// RQF-416: highlights the card of the tapped pin and scrolls to it.
  void _focusArea(AreaNeed need) {
    setState(() {
      _focusedAreaId = need.id;
    });
    final cardContext = _cardKeys[need.id]?.currentContext;
    if (cardContext == null) return;
    Scrollable.ensureVisible(
      cardContext,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOut,
    );
  }

  Widget _areaCard(BuildContext context, AreaNeed need) {
    final theme = Theme.of(context);
    final isFocused = need.id == _focusedAreaId;
    return Theme(
      key: _cardKeys.putIfAbsent(need.id, GlobalKey.new),
      data: isFocused
          ? theme.copyWith(
              cardTheme: theme.cardTheme.copyWith(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: theme.colorScheme.primary, width: 3),
                ),
              ),
            )
          : theme,
      child: Semantics(
        selected: isFocused,
        child: AreaNeedCard(
          need: need,
          onPledge: () => _openPledgeForNeed(need),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _reload,
      child: FutureBuilder<List<AreaNeed>>(
        future: _needs,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return ListView(
              children: const [
                SizedBox(height: 120),
                Center(
                  child: CircularProgressIndicator(key: Key('needs_loading')),
                ),
              ],
            );
          }
          if (snapshot.hasError) {
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 80),
                const Text(
                  'Could not load area needs. Check your connection and try again.',
                  key: Key('needs_error'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Center(
                  child: FilledButton(
                    key: const Key('needs_retry'),
                    onPressed: _reload,
                    child: const Text('Try again'),
                  ),
                ),
              ],
            );
          }
          final needs = snapshot.data ?? const <AreaNeed>[];
          if (needs.isEmpty) {
            return ListView(
              children: const [
                SizedBox(height: 120),
                Center(
                  child: Text('No areas to show yet.', key: Key('needs_empty')),
                ),
              ],
            );
          }
          final filteredNeeds = needs.where((need) {
            switch (_selectedFilter) {
              case NeedFilter.all:
                return true;
              case NeedFilter.critical:
                return need.severity == 'critical';
              case NeedFilter.high:
                return need.severity == 'high';
              case NeedFilter.potableWater:
              case NeedFilter.infantNutrition:
              case NeedFilter.medicalTriage:
                return false;
            }
          }).toList();

          // Not a lazy list: every visible card must exist so a pin can scroll to it.
          return SingleChildScrollView(
            key: const Key('shelter_needs_list'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                NeedFilterChips(
                  selected: _selectedFilter,
                  onSelected: (filter) {
                    setState(() {
                      _selectedFilter = filter;
                      _focusedAreaId = null;
                    });
                  },
                ),
                DemandInundationMap(
                  areas: filteredNeeds,
                  selectedAreaId: _focusedAreaId,
                  onAreaSelected: _focusArea,
                  showTiles: widget.showMapTiles,
                  filterToAreas: true,
                ),
                if (filteredNeeds.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: Text(
                        'No areas match this filter.',
                        key: Key('needs_no_filter_results'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                else
                  for (final need in filteredNeeds) _areaCard(context, need),
              ],
            ),
          );
        },
      ),
    );
  }
}
