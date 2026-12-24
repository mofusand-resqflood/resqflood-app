// ResQFlood | First Responder | Requests: Priority filter bar
import 'package:flutter/material.dart';

class PriorityFilterBar extends StatelessWidget {
  final String selectedFilter;
  final ValueChanged<String> onFilterChanged;
  final Map<String, int>? counts;

  const PriorityFilterBar({
    super.key,
    required this.selectedFilter,
    required this.onFilterChanged,
    this.counts,
  });

  static const List<String> filters = [
    'All',
    'Unassigned',
    'Active',
    'Resolved',
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: filters.map((filter) {
            final selected = selectedFilter == filter;
            final count = counts?[filter];
            final label = count != null ? '$filter ($count)' : filter;

            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                    color: selected
                        ? colors.onPrimary
                        : colors.onSurfaceVariant,
                  ),
                ),
                selected: selected,
                showCheckmark: false,
                selectedColor: const Color(0xFF1E3A5F),
                backgroundColor: const Color(0xFFF1F5F9),
                side: BorderSide(
                  color: selected
                      ? const Color(0xFF1E3A5F)
                      : Colors.grey.shade300,
                ),
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onFilterChanged(filter),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}