import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// The four numbers on the shelter Home grid.
class DashboardMetrics {
  final int activePledges;
  final int familiesAided;
  final int shelterCapacity;
  final int shelterOccupancy;
  final int lowStockItems;

  /// RQF-450: when this phone last got the shelter row.
  final DateTime? shelterUpdatedAt;

  const DashboardMetrics({
    this.activePledges = 0,
    this.familiesAided = 0,
    this.shelterCapacity = 0,
    this.shelterOccupancy = 0,
    this.lowStockItems = 0,
    this.shelterUpdatedAt,
  });

  int get bedsLeft {
    final left = shelterCapacity - shelterOccupancy;
    return left < 0 ? 0 : left;
  }

  /// Percentage of beds still free (0 to 100).
  int get spacePercentage {
    if (shelterCapacity <= 0) return 0;
    final pct = ((bedsLeft / shelterCapacity) * 100).round();
    return pct.clamp(0, 100);
  }

  bool get isLowSpace => shelterCapacity > 0 && spacePercentage < 20;

  /// Pledges that are offered or on their way count as active.
  static const Set<String> activePledgeStatuses = {
    'pledged',
    'offered',
    'in_transit',
  };

  /// Works out the four numbers for one shelter from the table rows.
  /// Only rows of [shelterId] are counted. With no shelter, all are zero.
  factory DashboardMetrics.fromRows({
    required String? shelterId,
    required List<Map<String, dynamic>> pledges,
    required List<Map<String, dynamic>> households,
    required List<Map<String, dynamic>> shelters,
    required List<Map<String, dynamic>> stockItems,
    DateTime? shelterUpdatedAt,
  }) {
    if (shelterId == null || shelterId.isEmpty) {
      return const DashboardMetrics();
    }

    bool mine(Map<String, dynamic> row, [String key = 'shelter_id']) =>
        row[key]?.toString() == shelterId;

    final active = pledges.where((p) {
      final status = (p['status'] ?? '').toString().toLowerCase();
      return mine(p) && activePledgeStatuses.contains(status);
    }).length;

    final families = households.where(mine).length;

    Map<String, dynamic>? shelter;
    for (final row in shelters) {
      if (mine(row, 'id')) {
        shelter = row;
        break;
      }
    }
    final capacity = (shelter?['capacity'] as num?)?.toInt() ?? 0;
    final occupancy =
        ((shelter?['current_occupancy'] ?? shelter?['occupied']) as num?)
            ?.toInt() ??
        0;

    // Same rule as the Stock tab: quantity is below the low threshold.
    final lowStock = stockItems.where((item) {
      if (!mine(item)) return false;
      final quantity = (item['quantity'] as num?)?.toDouble() ?? 0;
      final threshold =
          ((item['low_threshold'] ?? item['minimum_threshold']) as num?)
              ?.toDouble() ??
          0;
      return quantity < threshold;
    }).length;

    return DashboardMetrics(
      activePledges: active,
      familiesAided: families,
      shelterCapacity: capacity,
      shelterOccupancy: occupancy,
      lowStockItems: lowStock,
      shelterUpdatedAt: shelterUpdatedAt,
    );
  }
}

typedef TableStream = Stream<List<Map<String, dynamic>>> Function(String table);

class DashboardMetricsService {
  /// The app uses Supabase. Tests pass fakes for the two parameters.
  DashboardMetricsService({
    TableStream? tableStream,
    Future<String?> Function()? shelterResolver,
  }) : _tableStream = tableStream,
       _shelterResolver = shelterResolver;

  final TableStream? _tableStream;
  final Future<String?> Function()? _shelterResolver;

  Stream<List<Map<String, dynamic>>> _stream(String table) {
    final custom = _tableStream;
    if (custom != null) return custom(table);
    return Supabase.instance.client.from(table).stream(primaryKey: ['id']);
  }

  /// The shelter of the signed-in shelter manager.
  Future<String?> _resolveShelter() async {
    final custom = _shelterResolver;
    if (custom != null) return custom();
    try {
      final client = Supabase.instance.client;
      final userId = client.auth.currentUser?.id;
      if (userId == null) return null;
      final row = await client
          .from('shelter_managers')
          .select('shelter_id')
          .eq('id', userId)
          .maybeSingle();
      return row?['shelter_id']?.toString();
    } catch (_) {
      return null;
    }
  }

  /// Emits new numbers whenever pledges, households, the shelter or stock
  /// change in the database. Pass [shelterId] to skip the manager lookup.
  Stream<DashboardMetrics> watchMetrics({String? shelterId}) {
    late final StreamController<DashboardMetrics> controller;
    final subscriptions = <StreamSubscription<dynamic>>[];

    var pledges = <Map<String, dynamic>>[];
    var households = <Map<String, dynamic>>[];
    var shelters = <Map<String, dynamic>>[];
    var stockItems = <Map<String, dynamic>>[];
    String? resolvedShelter = shelterId;
    DateTime? shelterUpdatedAt;

    void emit() {
      if (controller.isClosed) return;
      controller.add(
        DashboardMetrics.fromRows(
          shelterId: resolvedShelter,
          pledges: pledges,
          households: households,
          shelters: shelters,
          stockItems: stockItems,
          shelterUpdatedAt: shelterUpdatedAt,
        ),
      );
    }

    void listen(
      String table,
      void Function(List<Map<String, dynamic>> rows) store,
    ) {
      try {
        subscriptions.add(
          _stream(table).listen((rows) {
            store(rows);
            emit();
          }, onError: (Object _) => emit()),
        );
      } catch (_) {
        // No database (for example in tests): the numbers stay at zero.
      }
    }

    Future<void> start() async {
      resolvedShelter ??= await _resolveShelter();
      if (controller.isClosed) return;
      emit();
      listen('aid_pledges', (rows) => pledges = rows);
      listen('households', (rows) => households = rows);
      listen('shelters', (rows) {
        shelters = rows;
        shelterUpdatedAt = DateTime.now();
      });
      listen('stock_items', (rows) => stockItems = rows);
    }

    controller = StreamController<DashboardMetrics>(
      onListen: () => unawaited(start()),
      onCancel: () async {
        for (final subscription in subscriptions) {
          await subscription.cancel();
        }
      },
    );

    return controller.stream;
  }
}
 