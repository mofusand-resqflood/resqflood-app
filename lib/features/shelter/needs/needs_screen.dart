// ResQFlood | Shelter Manager | Needs: Area needs tab
import 'package:flutter/material.dart';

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
  late Future<List<AreaNeed>> _needs;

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
                  child: Text(
                    'No areas to show yet.',
                    key: Key('needs_empty'),
                  ),
                ),
              ],
            );
          }
          return ListView.builder(
            key: const Key('shelter_needs_list'),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            itemCount: needs.length,
            itemBuilder: (context, index) {
              final need = needs[index];
              return AreaNeedCard(
                need: need,
                onPledge: () => _openPledgeForNeed(need),
              );
            },
          );
        },
      ),
    );
  }
}
