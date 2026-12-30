import 'package:flutter/material.dart';

import '../../../../models/household_profile.dart';
import '../../../../core/tr.dart';

/// RQF-309: "Who needs help?" chips on the SOS form.
///
/// Selections are stored as lower-case keys (elderly, child, disabled,
/// pregnant, pets). The keys are sent to the server in `victim_categories`.
class VictimCategoryChips extends StatelessWidget {
  const VictimCategoryChips({
    super.key,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
  });

  final List<String> selected;
  final ValueChanged<List<String>> onChanged;
  final bool enabled;

  /// The five categories, in the order they are shown and stored.
  static const List<String> categoryKeys = [
    'elderly',
    'child',
    'disabled',
    'pregnant',
    'pets',
  ];

  static const Map<String, String> labels = {
    'elderly': 'Elderly',
    'child': 'Child',
    'disabled': 'Disabled',
    'pregnant': 'Pregnant',
    'pets': 'Pets',
  };

  static const Map<String, IconData> icons = {
    'elderly': Icons.elderly,
    'child': Icons.child_care,
    'disabled': Icons.accessible,
    'pregnant': Icons.pregnant_woman,
    'pets': Icons.pets,
  };

  /// Chips to pre-select from the saved household profile (RQF-333).
  /// The profile has no pregnant or pets counts, so those stay off.
  static List<String> fromHousehold(HouseholdProfile household) {
    return [
      if (household.elderly > 0) 'elderly',
      if (household.children > 0) 'child',
      if (household.disabled > 0) 'disabled',
    ];
  }

  /// Keeps only known keys, without duplicates, in the standard order.
  static List<String> normalize(Iterable<String> values) {
    final wanted = values.toSet();
    return [
      for (final key in categoryKeys)
        if (wanted.contains(key)) key,
    ];
  }

  void _toggle(String key, bool isSelected) {
    final next = selected.toSet();

    if (isSelected) {
      next.add(key);
    } else {
      next.remove(key);
    }

    onChanged(normalize(next));
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final key in categoryKeys)
          FilterChip(
            key: Key('victim_chip_$key'),
            avatar: Icon(icons[key], size: 18),
            label: TrText(labels[key]!),
            selected: selected.contains(key),
            showCheckmark: true,
            onSelected: enabled
                ? (isSelected) => _toggle(key, isSelected)
                : null,
          ),
      ],
    );
  }
}
