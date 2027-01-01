import 'package:flutter/material.dart';

class InventoryFilterBar extends StatelessWidget {
  final String searchQuery;
  final String selectedCategory;
  final bool showLowStockOnly;
  final Function(String) onSearchChanged;
  final Function(String) onCategoryChanged;
  final Function(bool) onLowStockToggled;

  const InventoryFilterBar({
    super.key,
    required this.searchQuery,
    required this.selectedCategory,
    required this.showLowStockOnly,
    required this.onSearchChanged,
    required this.onCategoryChanged,
    required this.onLowStockToggled,
  });

  @override
  Widget build(BuildContext context) {
    final categories = [
      'All',
      'Food and Water',
      'Infant Care',
      'Medical',
      'Shelter',
      'Hygiene',
      'Power and Light',
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Search by name...',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
            ),
            onChanged: onSearchChanged,
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            children: categories.map((cat) {
              final isSelected = selectedCategory == cat;
              return Padding(
                padding: const EdgeInsets.only(right: 8.0),
                child: ChoiceChip(
                  label: Text(cat),
                  selected: isSelected,
                  onSelected: (selected) => onCategoryChanged(cat),
                ),
              );
            }).toList(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Show Low Stock Only',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              Switch(
                value: showLowStockOnly,
                onChanged: onLowStockToggled,
                activeThumbColor: Colors.red,
              ),
            ],
          ),
        ),
        const Divider(),
      ],
    );
  }
}
