// ResQFlood | Shelter Manager | Needs: Filter chips
import 'package:flutter/material.dart';

enum NeedFilter {
  all,
  critical,
  high,
  potableWater,
  infantNutrition,
  medicalTriage,
}

class NeedFilterChips extends StatelessWidget {
  const NeedFilterChips({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final NeedFilter selected;
  final ValueChanged<NeedFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          _chip(
            label: 'All Sectors',
            filter: NeedFilter.all,
            keyName: 'need_filter_all',
          ),
          _chip(
            label: 'Zone 1 (Critical)',
            filter: NeedFilter.critical,
            keyName: 'need_filter_zone_1',
          ),
          _chip(
            label: 'Zone 2 (High Risk)',
            filter: NeedFilter.high,
            keyName: 'need_filter_zone_2',
          ),
          _chip(
            label: 'Potable Water',
            filter: NeedFilter.potableWater,
            keyName: 'need_filter_potable_water',
            enabled: false,
          ),
          _chip(
            label: 'Infant Nutrition',
            filter: NeedFilter.infantNutrition,
            keyName: 'need_filter_infant_nutrition',
            enabled: false,
          ),
          _chip(
            label: 'Medical Triage',
            filter: NeedFilter.medicalTriage,
            keyName: 'need_filter_medical_triage',
            enabled: false,
          ),
        ],
      ),
    );
  }

  Widget _chip({
    required String label,
    required NeedFilter filter,
    required String keyName,
    bool enabled = true,
  }) {
    return ChoiceChip(
      key: Key(keyName),
      label: Text(label),
      selected: selected == filter,
      onSelected: enabled ? (_) => onSelected(filter) : null,
    );
  }
}
