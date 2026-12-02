
import 'package:flutter/material.dart';

class VictimCategoryChips extends StatelessWidget {
  const VictimCategoryChips({
    super.key,
    required this.selectedCategories,
    required this.onChanged,
  });

  final List<String> selectedCategories;
  final ValueChanged<List<String>> onChanged;

  static const List<String> categories = [
    'Elderly',
    'Child',
    'Disabled',
    'Pregnant',
    'Pets',
  ];

  static const Map<String, IconData> categoryIcons = {
    'Elderly': Icons.elderly,
    'Child': Icons.child_care,
    'Disabled': Icons.accessible,
    'Pregnant': Icons.pregnant_woman,
    'Pets': Icons.pets,
  };

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: categories.map((category) {
        final isSelected = selectedCategories.contains(category);

        return FilterChip(
          avatar: Icon(
            categoryIcons[category],
            size: 18,
            color: isSelected ? Colors.white : Colors.blueGrey,
          ),
          label: Text(category),
          selected: isSelected,
          showCheckmark: true,
          selectedColor: Colors.blue.shade700,
          checkmarkColor: Colors.white,
          labelStyle: TextStyle(
            color: isSelected ? Colors.white : Colors.black87,
            fontWeight: FontWeight.w600,
          ),
          onSelected: (selected) {
            final updatedCategories =
            List<String>.from(selectedCategories);

            if (selected) {
              updatedCategories.add(category);
            } else {
              updatedCategories.remove(category);
            }

            onChanged(updatedCategories);
          },
        );
      }).toList(),
    );
  }
}
