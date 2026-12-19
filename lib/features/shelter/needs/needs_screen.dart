// ResQFlood | Shelter Manager | Needs: Area needs tab
import 'package:flutter/material.dart';

import '../../../models/aid_pledge.dart';
import '../../../models/area_need.dart';
import '../../../services/needs_service.dart';
import '../../../services/pledge_service.dart';
import '../pledge/new_aid_pledge_sheet.dart';
import 'widgets/area_need_card.dart';

class NeedsScreen extends StatefulWidget {
  const NeedsScreen({
    super.key,
    this.needsService = const NeedsService(),
    this.pledgeService,
  });

  final NeedsService needsService;
  final PledgeService? pledgeService;

  @override
  State<NeedsScreen> createState() => _NeedsScreenState();
}

class _NeedsScreenState extends State<NeedsScreen> {
  /// Base needs from service (without local PledgeService offers).
  List<AreaNeedWithProgress> _baseNeeds = [];
  bool _loading = true;
  String? _error;

  PledgeService get _pledgeService =>
      widget.pledgeService ?? PledgeService.instance;

  @override
  void initState() {
    super.initState();
    _pledgeService.pledgesNotifier.addListener(_onPledgesChanged);
    _load();
  }

  @override
  void didUpdateWidget(covariant NeedsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pledgeService != widget.pledgeService) {
      (oldWidget.pledgeService ?? PledgeService.instance)
          .pledgesNotifier
          .removeListener(_onPledgesChanged);
      _pledgeService.pledgesNotifier.addListener(_onPledgesChanged);
      _load();
    }
  }

  @override
  void dispose() {
    _pledgeService.pledgesNotifier.removeListener(_onPledgesChanged);
    super.dispose();
  }

  void _onPledgesChanged() {
    if (!mounted) return;
    setState(() {}); // Rebuild using updated pledgesNotifier.
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    List<AreaNeedWithProgress> base = [];

    try {
      base = await widget.needsService.fetchAreaNeeds();
    } catch (e) {
      _error = e.toString();
    }

    if (base.isEmpty) {
      base = widget.needsService
          .getAreaNeeds()
          .map(
            (need) => AreaNeedWithProgress(
          need: need,
          pledgedQuantity: 0,
          stockMatchPercent: 0,
        ),
      )
          .toList();
    }

    if (!mounted) return;
    setState(() {
      _baseNeeds = base;
      _loading = false;
    });
  }

  /// Merges offers made via PledgeService into the progress and removes
  /// needs that are fully fulfilled.
  List<AreaNeedWithProgress> _applyLocalPledges(
      List<AreaNeedWithProgress> base,
      ) {
    final List<AidPledge> offers = _pledgeService.pledgesNotifier.value;

    final merged = base.map((item) {
      final need = item.need;
      double extra = 0;

      for (final p in offers) {
        final status = p.status.toLowerCase();
        if (status == 'cancelled' || status == 'rejected') continue;

        final samePps =
            p.destinationPps.toLowerCase() == need.destinationPps.toLowerCase();
        final pType = p.aidType.toLowerCase();
        final nType = need.aidType.toLowerCase();
        final sameItem = pType.contains(nType) || nType.contains(pType);

        if (samePps && sameItem) {
          extra += p.quantity;
        }
      }

      return AreaNeedWithProgress(
        need: need,
        pledgedQuantity: item.pledgedQuantity + extra,
        stockMatchPercent: item.stockMatchPercent,
      );
    }).toList();

    // Hide fully fulfilled needs (remaining <= 0).
    return merged.where((item) => item.remainingQuantity > 0).toList();
  }

  Future<void> _openPledgeForNeed(BuildContext context, AreaNeed need) async {
    await NewAidPledgeSheet.show(
      context,
      prefill: need.toPledgePrefill(sourceLabel: 'Area Needs'),
      pledgeService: widget.pledgeService,
    );

    if (mounted) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final visibleNeeds = _applyLocalPledges(_baseNeeds);

    if (visibleNeeds.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          key: const Key('shelter_needs_list'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          children: [
            const SizedBox(height: 80),
            const Icon(
              Icons.volunteer_activism_outlined,
              size: 56,
              color: Colors.grey,
            ),
            const SizedBox(height: 12),
            Text(
              _error != null
                  ? 'Could not load aggregated area needs.\n$_error'
                  : 'All area needs are fulfilled or none found.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Center(
              child: OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        key: const Key('shelter_needs_list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        itemCount: visibleNeeds.length,
        itemBuilder: (context, index) {
          final item = visibleNeeds[index];
          return AreaNeedCard(
            need: item.need,
            pledgedQuantity: item.pledgedQuantity,
            stockMatchPercent: item.stockMatchPercent,
            onPledge: () => _openPledgeForNeed(context, item.need),
          );
        },
      ),
    );
  }
}