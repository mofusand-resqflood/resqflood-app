class StockItem {
  final String id;
  final String name;
  final String category;
  final int quantity;
  final int minimumThreshold;
  final String unit;

  StockItem({
    required this.id,
    required this.name,
    required this.category,
    required this.quantity,
    required this.minimumThreshold,
    required this.unit,
  });

  bool get isLowStock => quantity < minimumThreshold;

  factory StockItem.fromJson(Map<String, dynamic> json) {
    return StockItem(
      id: json['id'] ?? '',
      name: json['name'] ?? 'Unknown Item',
      category: json['category'] ?? 'Other',
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      // The database column is low_threshold. minimum_threshold is an older
      // copy that can be out of date, so it is only a fallback.
      minimumThreshold:
          ((json['low_threshold'] ?? json['minimum_threshold']) as num?)
              ?.toInt() ??
          0,
      unit: json['unit'] ?? 'pcs',
    );
  }
}
