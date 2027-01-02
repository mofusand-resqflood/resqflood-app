// ResQFlood | First Responder | Command Center: Incoming Aid Pledges (RQF-443)

import 'package:flutter/material.dart';

import '../../../../models/aid_pledge.dart';
import '../../../../services/case_service.dart';

class PledgeApprovalListWidget extends StatefulWidget {
  const PledgeApprovalListWidget({super.key, required this.caseService});

  final CaseService caseService;

  @override
  State<PledgeApprovalListWidget> createState() =>
      _PledgeApprovalListWidgetState();
}

class _PledgeApprovalListWidgetState extends State<PledgeApprovalListWidget> {
  final Set<String> _busyIds = {};
  late Stream<List<AidPledge>> _pledgesStream;

  @override
  void initState() {
    super.initState();
    _pledgesStream = widget.caseService.watchOfferedPledges();
  }

  @override
  void didUpdateWidget(covariant PledgeApprovalListWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.caseService != widget.caseService) {
      _pledgesStream = widget.caseService.watchOfferedPledges();
    }
  }

  String _formatQuantity(double qty, String unit) {
    final formatted = qty == qty.roundToDouble()
        ? qty.toInt().toString()
        : qty.toString();
    return '$formatted $unit';
  }

  Future<void> _onAccept(AidPledge pledge) async {
    final id = pledge.id;
    if (id == null) return;

    setState(() => _busyIds.add(id));
    try {
      await widget.caseService.approvePledge(id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Accepted pledge: ${pledge.aidType}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  Future<void> _onReject(AidPledge pledge) async {
    final id = pledge.id;
    if (id == null) return;

    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _RejectPledgeDialog(),
    );
    if (reason == null || reason.isEmpty) return;

    setState(() => _busyIds.add(id));
    try {
      await widget.caseService.rejectPledge(pledgeId: id, reason: reason);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Rejected pledge: ${pledge.aidType}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AidPledge>>(
      stream: _pledgesStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Incoming Aid Pledges',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Unable to load incoming aid pledges: ${snapshot.error}',
                  ),
                ],
              ),
            ),
          );
        }

        final pledges = snapshot.data ?? const [];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Incoming Aid Pledges (${pledges.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (pledges.isEmpty)
                  const Text('No incoming pledges awaiting approval.')
                else
                  ...pledges.map((pledge) {
                    final isBusy =
                        pledge.id != null && _busyIds.contains(pledge.id);
                    return Container(
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Theme.of(context).dividerColor,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${pledge.aidType} — ${_formatQuantity(pledge.quantity, pledge.unit)}',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Target Sector: ${pledge.targetArea.isEmpty ? "Unassigned" : pledge.targetArea}',
                          ),
                          Text(
                            'Destination PPS: ${pledge.destinationPps.isEmpty ? "Unassigned" : pledge.destinationPps}',
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              OutlinedButton(
                                onPressed: isBusy
                                    ? null
                                    : () => _onReject(pledge),
                                child: const Text('Reject'),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: isBusy
                                    ? null
                                    : () => _onAccept(pledge),
                                child: isBusy
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text('Accept'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RejectPledgeDialog extends StatefulWidget {
  const _RejectPledgeDialog();

  @override
  State<_RejectPledgeDialog> createState() => _RejectPledgeDialogState();
}

class _RejectPledgeDialogState extends State<_RejectPledgeDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _errorText = 'Please enter a reason for rejection.');
      return;
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reject Aid Pledge'),
      content: TextField(
        controller: _controller,
        maxLines: 3,
        autofocus: true,
        onChanged: (_) {
          if (_errorText != null) {
            setState(() => _errorText = null);
          }
        },
        decoration: InputDecoration(
          labelText: 'Rejection reason',
          hintText: 'e.g. PPS already at full supply capacity',
          errorText: _errorText,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Reject')),
      ],
    );
  }
}
