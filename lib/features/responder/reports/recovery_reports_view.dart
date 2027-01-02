// ResQFlood | RQF-445: recovery reports for coordinators.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../services/recovery_report_service.dart';

class RecoveryReportsView extends StatefulWidget {
  const RecoveryReportsView({super.key, this.service});

  final RecoveryReportService? service;

  @override
  State<RecoveryReportsView> createState() => _RecoveryReportsViewState();
}

class _RecoveryReportsViewState extends State<RecoveryReportsView> {
  late final RecoveryReportService _service =
      widget.service ?? RecoveryReportService();
  late Future<List<RecoveryReport>> _reports = _service.latest();

  Future<void> _refresh() async {
    final next = _service.latest();
    setState(() {
      _reports = next;
    });
    try {
      await next;
    } catch (_) {
      // The error is shown by the list.
    }
  }

  Future<void> _showPhoto(String path) async {
    try {
      final url = await _service.photoUrl(path);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => Dialog(child: Image.network(url, fit: BoxFit.contain)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Could not open photo.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<RecoveryReport>>(
      future: _reports,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final reports = snapshot.data ?? const <RecoveryReport>[];
        int count(bool Function(RecoveryReport r) test) =>
            reports.where(test).length;

        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Recovery reports',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh recovery reports',
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              if (snapshot.hasError)
                const Text('Could not load recovery reports.')
              else if (reports.isEmpty)
                const Text(
                  'No recovery reports to show. Only dispatchers and team '
                  'leads can see them.',
                )
              else ...[
                Text(
                  '${reports.length} report(s). '
                  'No electricity: ${count((r) => !r.electricityOk)}. '
                  'No clean water: ${count((r) => !r.cleanWaterOk)}. '
                  'Road blocked: ${count((r) => !r.roadAccessOk)}. '
                  'Damaged homes: ${count((r) => r.structuralDamage)}.',
                ),
                const SizedBox(height: 8),
                for (final report in reports) _card(report),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _card(RecoveryReport r) {
    final notes = r.notes?.trim() ?? '';
    final path = r.photoPath;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              DateFormat('dd/MM/yyyy HH:mm').format(r.reportedAt.toLocal()),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text('Electricity: ${r.electricityOk ? 'available' : 'none'}'),
            Text('Clean water: ${r.cleanWaterOk ? 'available' : 'none'}'),
            Text('Road: ${r.roadAccessOk ? 'passable' : 'blocked'}'),
            Text('Structural damage: ${r.structuralDamage ? 'yes' : 'no'}'),
            if (notes.isNotEmpty) Text('Notes: $notes'),
            SelectableText(
              r.latitude == null || r.longitude == null
                  ? 'GPS: not given'
                  : 'GPS: ${r.latitude!.toStringAsFixed(5)}, '
                        '${r.longitude!.toStringAsFixed(5)}',
            ),
            if (path != null && path.isNotEmpty)
              TextButton.icon(
                onPressed: () => _showPhoto(path),
                icon: const Icon(Icons.photo_outlined),
                label: const Text('View photo'),
              ),
          ],
        ),
      ),
    );
  }
}
