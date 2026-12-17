// ResQFlood | Shelter Manager | Needs: Area needs tab
import 'package:flutter/material.dart';

import '../../../models/area_need.dart';
import '../../../services/needs_service.dart';
import '../../../services/pledge_service.dart';
import '../pledge/new_aid_pledge_sheet.dart';
import 'widgets/area_need_card.dart';

class NeedsScreen extends StatelessWidget {
  const NeedsScreen({
    super.key,
    this.needsService = const NeedsService(),
    this.pledgeService,
  });

  final NeedsService needsService;
  final PledgeService? pledgeService;

  Future<void> _openPledgeForNeed(BuildContext context, AreaNeed need) async {
    await NewAidPledgeSheet.show(
      context,
      prefill: need.toPledgePrefill(sourceLabel: 'Area Needs'),
      pledgeService: pledgeService,
    );
  }

  @override
  Widget build(BuildContext context) {
    final needs = needsService.getAreaNeeds();

    return ListView.builder(
      key: const Key('shelter_needs_list'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      itemCount: needs.length,
      itemBuilder: (context, index) {
        final need = needs[index];
        return AreaNeedCard(
          need: need,
          onPledge: () => _openPledgeForNeed(context, need),
        );
      },
    );
  }
}