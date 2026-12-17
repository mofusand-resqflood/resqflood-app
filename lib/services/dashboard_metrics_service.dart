import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';

class DashboardMetrics {
  final int activePledges;
  final int familiesAided;
  final int shelterCapacity;
  final int shelterOccupancy;
  final int lowStockItems;

  const DashboardMetrics({
    this.activePledges = 0,
    this.familiesAided = 0,
    this.shelterCapacity = 0,
    this.shelterOccupancy = 0,
    this.lowStockItems = 0,
  });

  int get bedsLeft {
    final left = shelterCapacity - shelterOccupancy;
    return left < 0 ? 0 : left;
  }

  /// Percentage of beds still available (0–100).
  int get spacePercentage {
    if (shelterCapacity <= 0) return 0;
    final pct = ((bedsLeft / shelterCapacity) * 100).round();
    return pct.clamp(0, 100);
  }

  bool get isLowSpace => shelterCapacity > 0 && spacePercentage < 20;
}

class DashboardMetricsService {
  Stream<DashboardMetrics> watchMetrics({String? shelterId}) {
    final client = Supabase.instance.client;
    final controller = StreamController<DashboardMetrics>.broadcast();
    final subs = <StreamSubscription>[];

    List<Map<String, dynamic>> pledges = [];
    List<Map<String, dynamic>> households = [];
    List<Map<String, dynamic>> shelters = [];
    List<Map<String, dynamic>> stockItems = [];

    void emit() {
      if (controller.isClosed) return;

      // 1. Active pledges
      final activePledges = pledges.where((p) {
        final s = (p['status'] ?? '').toString().toLowerCase();
        return s == 'pending' || s == 'in_transit' || s == 'active';
      }).length;

      // 2. Families aided
      final families = households.where((h) {
        if (shelterId == null || shelterId.isEmpty) return true;
        return h['shelter_id']?.toString() == shelterId;
      }).length;

      // 3. Shelter space
      Map<String, dynamic>? shelter;
      if (shelterId != null && shelterId.isNotEmpty) {
        for (final s in shelters) {
          if (s['id']?.toString() == shelterId) {
            shelter = s;
            break;
          }
        }
      }
      shelter ??= shelters.isNotEmpty ? shelters.first : null;

      final capacity = (shelter?['capacity'] as num?)?.toInt() ?? 0;
      final occupancy = (shelter?['current_occupancy'] as num?)?.toInt() ?? 0;

      // 4. Low stock items
      final lowStock = stockItems.where((item) {
        if (shelterId != null &&
            shelterId.isNotEmpty &&
            item['shelter_id'] != null &&
            item['shelter_id'].toString() != shelterId) {
          return false;
        }
        final qty = (item['quantity'] as num?)?.toInt() ?? 0;
        final min = (item['minimum_threshold'] as num?)?.toInt() ?? 0;
        return qty < min;
      }).length;

      controller.add(DashboardMetrics(
        activePledges: activePledges,
        familiesAided: families,
        shelterCapacity: capacity,
        shelterOccupancy: occupancy,
        lowStockItems: lowStock,
      ));
    }

    // Pledges stream
    subs.add(
      client.from('pledges').stream(primaryKey: ['id']).listen(
            (rows) {
          pledges = rows;
          emit();
        },
        onError: (_) => emit(),
      ),
    );

    // Households stream
    subs.add(
      client.from('households').stream(primaryKey: ['id']).listen(
            (rows) {
          households = rows;
          emit();
        },
        onError: (_) => emit(),
      ),
    );

    // Shelters stream
    subs.add(
      client.from('shelters').stream(primaryKey: ['id']).listen(
            (rows) {
          shelters = rows;
          emit();
        },
        onError: (_) => emit(),
      ),
    );

    // Stock items stream
    subs.add(
      client.from('stock_items').stream(primaryKey: ['id']).listen(
            (rows) {
          stockItems = rows;
          emit();
        },
        onError: (_) => emit(),
      ),
    );

    controller.onCancel = () {
      for (final s in subs) {
        s.cancel();
      }
      controller.close();
    };

    return controller.stream;
  }
}