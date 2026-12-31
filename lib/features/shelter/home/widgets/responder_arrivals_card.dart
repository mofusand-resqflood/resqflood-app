// ResQFlood | Shelter Manager | Home: Responder drop-offs (RQF-447)
//
// Tells the manager when a responder drops a family off at this PPS. The rows
// come from `arrival_logs`, and the database only sends the manager's own PPS.
// There is no resident name, only the anonymous household ID.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ResponderArrivalsCard extends StatefulWidget {
  const ResponderArrivalsCard({
    super.key,
    this.onTap,
    this.arrivals,
    this.clock,
  });

  /// Opens the Check-in tab.
  final VoidCallback? onTap;

  /// Tests pass their own rows. The app leaves it null.
  final Stream<List<Map<String, dynamic>>>? arrivals;

  /// Tests pass a fixed time. The app leaves this null.
  final DateTime Function()? clock;

  /// What the manager must know about one drop-off.
  static String describe(Map<String, dynamic> row) {
    final code = row['household_code']?.toString();
        final people = row['people_count'] == 1
        ? '1 person'
        : '${row['people_count']} people';
    return switch (row['check_in_result']) {
      'checked_in' => '$code, $people. Checked in by the responder.',
      'already_here' => '$code, $people. Was already checked in here.',
      'at_another_pps' =>
        '$code, $people. NOT checked in: still checked in at another PPS.',
      'shelter_full' => '$code, $people. NOT checked in: not enough places.',
      'shelter_closed' => '$code, $people. NOT checked in: the PPS is closed.',
      'details_missing' =>
        '$code. NOT checked in: household details are not complete.',
      _ => 'About $people. No QR was scanned. Please check them in.',
    };
  }

  @override
  State<ResponderArrivalsCard> createState() => _ResponderArrivalsCardState();
}

class _ResponderArrivalsCardState extends State<ResponderArrivalsCard> {
  static const int _maxShown = 3;
  static const Duration _maxAge = Duration(hours: 24);

  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  List<Map<String, dynamic>> _rows = [];

  /// Null until the first rows arrive, so old drop-offs show no message.
  Set<String>? _knownIds;

  @override
  void initState() {
    super.initState();
    try {
      _subscription = (widget.arrivals ?? _open()).listen(
        _onRows,
        onError: (_) {
          // The last list stays. The stream tries to connect again.
        },
      );
    } catch (_) {
      // No connection was set up, so there is nothing to show.
    }
  }

  Stream<List<Map<String, dynamic>>> _open() => Supabase.instance.client
      .from('arrival_logs')
      .stream(primaryKey: ['id'])
      .eq('source', 'responder')
      .order('arrived_at', ascending: false)
      .limit(10);

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  DateTime? _time(Map<String, dynamic> row) =>
      DateTime.tryParse('${row['arrived_at']}')?.toLocal();

  void _onRows(List<Map<String, dynamic>> rows) {
    if (!mounted) return;
    final oldest = (widget.clock ?? DateTime.now)().subtract(_maxAge);
    final recent = [
      for (final row in rows)
        if (_time(row)?.isAfter(oldest) ?? false) row,
    ]..sort((a, b) => _time(b)!.compareTo(_time(a)!));

    final known = _knownIds;
    final added = known == null
        ? const <Map<String, dynamic>>[]
        : recent.where((row) => !known.contains('${row['id']}')).toList();

    setState(() {
      _rows = recent;
      _knownIds = {...?known, for (final row in recent) '${row['id']}'};
    });

    if (added.isEmpty) return;
    // Shown on every tab, because the Home tab stays loaded.
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          'Responder drop-off: ${ResponderArrivalsCard.describe(added.first)}',
        ),
        duration: const Duration(seconds: 8),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_rows.isEmpty) return const SizedBox.shrink();

    return Card(
      key: const Key('responder_arrivals_card'),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              'Responder drop-offs',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          for (final row in _rows.take(_maxShown))
            ListTile(
              leading: const Icon(Icons.airport_shuttle),
              title: Text(ResponderArrivalsCard.describe(row)),
              subtitle: Text(DateFormat('d MMM, h:mm a').format(_time(row)!)),
              onTap: widget.onTap,
            ),
        ],
      ),
    );
  }
}
