// ResQFlood | Shelter Manager | Check-in: Urgent need (RQF-431)

/// What a shelter needs. [value] is saved in `urgent_needs.need_type`.
enum UrgentNeedType {
  foodWater('food_water', 'Food and water'),
  medical('medical', 'Medical help'),
  bedding('bedding', 'Bedding'),
  baby('baby', 'Baby supplies'),
  transport('transport', 'Transport'),
  other('other', 'Other');

  const UrgentNeedType(this.value, this.label);

  final String value;
  final String label;

  static String labelFor(String? value) => values
      .firstWhere((type) => type.value == value, orElse: () => other)
      .label;
}
