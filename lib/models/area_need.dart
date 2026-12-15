// ResQFlood | Shelter Manager | Needs
import 'aid_pledge.dart';

/// Aggregated flood-relief need for an area / PPS (RQF-427).
class AreaNeed {
  const AreaNeed({
    required this.id,
    required this.targetArea,
    required this.destinationPps,
    required this.aidType,
    required this.category,
    required this.quantityNeeded,
    required this.unit,
    required this.urgency,
    required this.evacueeCount,
    required this.accessAdvisory,
    this.recommendedConvoyRequirements = const [],
    this.notes = '',
  });

  final String id;
  final String targetArea;
  final String destinationPps;
  final String aidType;
  final String category;
  final double quantityNeeded;
  final String unit;
  final String urgency;
  final int evacueeCount;
  final String accessAdvisory;
  final List<String> recommendedConvoyRequirements;
  final String notes;

  AidPledgePrefill toPledgePrefill({String sourceLabel = 'Area Needs'}) {
    return AidPledgePrefill(
      sourceLabel: sourceLabel,
      aidType: aidType,
      category: category,
      quantity: quantityNeeded,
      unit: unit,
      targetArea: targetArea,
      destinationPps: destinationPps,
      deliveryTime: DateTime.now().add(const Duration(hours: 2)),
      convoyRequirements: recommendedConvoyRequirements,
      notes: notes.isNotEmpty
          ? notes
          : 'Fulfilling $urgency priority need for $destinationPps.',
    );
  }
}