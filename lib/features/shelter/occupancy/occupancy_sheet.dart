// ResQFlood | Shelter Manager | Occupancy Dashboard
// RQF-439: adds privacy-safe VulnerabilitySummaryCard under current occupancy.

import 'package:flutter/material.dart';

import '../../../core/app_error.dart';
import '../../../core/last_updated_label.dart';
import '../../../models/household.dart';
import '../../../services/occupancy_service.dart';

class OccupancySheet extends StatefulWidget {
  const OccupancySheet({super.key, this.service});

  final OccupancyService? service;

  @override
  State<OccupancySheet> createState() => _OccupancySheetState();
}

class _OccupancySheetState extends State<OccupancySheet> {
  late final OccupancyService _service = widget.service ?? OccupancyService();
  late Future<OccupancySnapshot> _snapshotFuture;
  late Future<VulnerabilitySummary> _vulnerabilityFuture;

  @override
  void initState() {
    super.initState();
    _loadSnapshot();
  }

  void _loadSnapshot() {
    _snapshotFuture = _service.getSnapshot();
    _vulnerabilityFuture = _service.getVulnerabilitySummary();
    // Shown by the FutureBuilder below, which may start listening later.
    _vulnerabilityFuture.ignore();
  }

  Future<void> _refresh() async {
    setState(_loadSnapshot);
    await _snapshotFuture;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        height: MediaQuery.sizeOf(context).height * 0.85,
        decoration: const BoxDecoration(
          color: Color(0xFFF7F9FC),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Shelter Occupancy',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0A3D8A),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh occupancy',
                    onPressed: () => _refresh(),
                    icon: const Icon(Icons.refresh),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<OccupancySnapshot>(
                future: _snapshotFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF147D70),
                      ),
                    );
                  }

                  if (snapshot.hasError) {
                    return _ErrorView(
                      message: AppError.from(
                        snapshot.error!,
                        fallback: snapshot.error.toString(),
                      ).message,
                      onRetry: () {
                        setState(_loadSnapshot);
                      },
                    );
                  }

                  final data = snapshot.data;
                  if (data == null) {
                    return _ErrorView(
                      message: 'Occupancy information is unavailable.',
                      onRetry: () {
                        setState(_loadSnapshot);
                      },
                    );
                  }

                  return _OccupancyContent(
                    data: data,
                    vulnerabilityFuture: _vulnerabilityFuture,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OccupancyContent extends StatelessWidget {
  const _OccupancyContent({
    required this.data,
    required this.vulnerabilityFuture,
  });

  final OccupancySnapshot data;
  final Future<VulnerabilitySummary> vulnerabilityFuture;

  @override
  Widget build(BuildContext context) {
    final percentage = data.occupancyPercentage.clamp(0.0, 100.0);
    final isFull = data.capacity > 0 && data.currentOccupancy >= data.capacity;

    return RefreshIndicator(
      color: const Color(0xFF147D70),
      onRefresh: () async {
        // Refresh is handled by the sheet header.
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        children: [
          Text(
            data.shelterName,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF344054),
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE5EAF0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Current occupancy',
                  style: TextStyle(
                    color: Color(0xFF667085),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${data.currentOccupancy}',
                      style: const TextStyle(
                        fontSize: 38,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0A3D8A),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Text(
                        ' / ${data.capacity} people',
                        style: const TextStyle(
                          color: Color(0xFF667085),
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: percentage / 100,
                    minHeight: 11,
                    backgroundColor: const Color(0xFFE9EEF4),
                    color: isFull
                        ? const Color(0xFFD92D20)
                        : const Color(0xFF147D70),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${percentage.toStringAsFixed(1)}% occupied',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF344054),
                      ),
                    ),
                    Text(
                      isFull
                          ? 'At capacity'
                          : '${data.availableCapacity} spaces left',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: isFull
                            ? const Color(0xFFD92D20)
                            : const Color(0xFF147D70),
                      ),
                    ),
                  ],
                ),
                // RQF-450: how old these numbers are.
                LastUpdatedLabel(
                  updatedAt: data.updatedAt,
                  isOffline: data.isCached,
                  staleAfter: const Duration(minutes: 5),
                ),
              ],
            ),
          ),

          // RQF-439: Vulnerable occupants & needs
          const SizedBox(height: 16),
          FutureBuilder<VulnerabilitySummary>(
            future: vulnerabilityFuture,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: CircularProgressIndicator(color: Color(0xFF147D70)),
                  ),
                );
              }
              final summary = snap.data;
              if (snap.hasError || summary == null) {
                return const Card(
                  key: Key('vulnerability_summary_error'),
                  child: ListTile(
                    leading: Icon(Icons.error_outline, color: Colors.orange),
                    title: Text('Vulnerable occupants not available'),
                    subtitle: Text('Check your connection, then refresh.'),
                  ),
                );
              }
              return _VulnerabilitySummaryCard(summary: summary);
            },
          ),

          const SizedBox(height: 16),
          _MetricCard(
            icon: Icons.people_alt_outlined,
            title: 'New arrivals',
            value: '${data.arrivalsLast24Hours}',
            subtitle: 'People arrived in the last 24 hours',
          ),
          const SizedBox(height: 20),
          const Text(
            'Hourly arrivals',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0A3D8A),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Arrival activity over the past 24 hours',
            style: TextStyle(fontSize: 13, color: Color(0xFF667085)),
          ),
          const SizedBox(height: 14),
          _HourlyArrivalChart(arrivals: data.hourlyArrivals),
        ],
      ),
    );
  }
}

/// RQF-439: privacy-safe vulnerability summary card.
/// Displays aggregate counts and note text only. No names or phone numbers.
class _VulnerabilitySummaryCard extends StatelessWidget {
  const _VulnerabilitySummaryCard({required this.summary});

  final VulnerabilitySummary summary;

  @override
  Widget build(BuildContext context) {
    final notesEmpty =
        summary.medicalNotes.isEmpty && summary.dietaryNotes.isEmpty;

    return Container(
      key: const Key('vulnerability_summary_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5EAF0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.health_and_safety_outlined,
                color: Color(0xFF0A3D8A),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Vulnerable occupants & needs',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0A3D8A),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF1FB),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${summary.households} checked-in',
                  key: const Key('vuln_households_count'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0A3D8A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: _CountTile(
                  key: const Key('vuln_count_elderly'),
                  icon: Icons.elderly,
                  label: 'Elderly',
                  count: summary.elderly,
                  color: const Color(0xFF0A3D8A),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CountTile(
                  key: const Key('vuln_count_children'),
                  icon: Icons.child_care,
                  label: 'Children',
                  count: summary.children,
                  color: const Color(0xFF147D70),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _CountTile(
                  key: const Key('vuln_count_infants'),
                  icon: Icons.child_friendly,
                  label: 'Infants',
                  count: summary.infants,
                  color: const Color(0xFFD97706),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CountTile(
                  key: const Key('vuln_count_disabled'),
                  icon: Icons.accessible,
                  label: 'Disabled',
                  count: summary.disabled,
                  color: const Color(0xFF7C3AED),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 10),

          if (notesEmpty)
            const Text(
              'No medical or dietary notes recorded for checked-in households.',
              style: TextStyle(fontSize: 13, color: Color(0xFF667085)),
            )
          else ...[
            if (summary.medicalNotes.isNotEmpty)
              _NotesBlock(
                key: const Key('vuln_medical_notes'),
                icon: Icons.medical_services_outlined,
                title: 'Medical notes',
                notes: summary.medicalNotes,
                color: const Color(0xFFD92D20),
              ),
            if (summary.medicalNotes.isNotEmpty &&
                summary.dietaryNotes.isNotEmpty)
              const SizedBox(height: 10),
            if (summary.dietaryNotes.isNotEmpty)
              _NotesBlock(
                key: const Key('vuln_dietary_notes'),
                icon: Icons.restaurant_outlined,
                title: 'Dietary notes',
                notes: summary.dietaryNotes,
                color: const Color(0xFFD97706),
              ),
          ],

          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F4F1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.privacy_tip_outlined,
                  size: 16,
                  color: Color(0xFF147D70),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Totals and notes only. Phone numbers and the '
                    'resident\'s own name are removed from notes.',
                    style: TextStyle(fontSize: 11.5, color: Color(0xFF147D70)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({
    super.key,
    required this.icon,
    required this.label,
    required this.count,
    required this.color,
  });

  final IconData icon;
  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 22, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF667085),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NotesBlock extends StatelessWidget {
  const _NotesBlock({
    super.key,
    required this.icon,
    required this.title,
    required this.notes,
    required this.color,
  });

  final IconData icon;
  final String title;
  final List<String> notes;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ...notes.map(
          (note) => Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('•  ', style: TextStyle(fontSize: 12)),
                Expanded(
                  child: Text(
                    note,
                    style: const TextStyle(fontSize: 12.5, height: 1.3),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String value;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5EAF0)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F4F1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: const Color(0xFF147D70)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xFF667085),
                    fontSize: 13,
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    color: Color(0xFF0A3D8A),
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Color(0xFF667085),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HourlyArrivalChart extends StatelessWidget {
  const _HourlyArrivalChart({required this.arrivals});

  final List<HourlyArrival> arrivals;

  @override
  Widget build(BuildContext context) {
    final maximum = arrivals.fold<int>(
      0,
      (previous, item) =>
          item.peopleCount > previous ? item.peopleCount : previous,
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5EAF0)),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 145,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: arrivals.map((item) {
                final barHeight = maximum == 0
                    ? 3.0
                    : (item.peopleCount / maximum * 105).clamp(3.0, 105.0);

                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1.5),
                    child: Tooltip(
                      message:
                          '${item.hour.hour.toString().padLeft(2, '0')}:00 — ${item.peopleCount} people',
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            height: barHeight,
                            decoration: BoxDecoration(
                              color: const Color(0xFF147D70),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('24h ago', style: TextStyle(fontSize: 11)),
              Text('12h ago', style: TextStyle(fontSize: 11)),
              Text('Now', style: TextStyle(fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 42, color: Color(0xFFD92D20)),
            const SizedBox(height: 12),
            const Text(
              'Unable to load occupancy',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF667085)),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF147D70),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
