import 'package:flutter/material.dart';

class NeedsScreen extends StatefulWidget {
  const NeedsScreen({super.key});

  @override
  State<NeedsScreen> createState() => _NeedsScreenState();
}

class _NeedsScreenState extends State<NeedsScreen> {
  String _selectedFilter = 'All';

  final List<_ShelterNeed> _needs = const [
    _ShelterNeed(
      title: 'Drinking Water',
      category: 'Food',
      quantity: '500 bottles',
      priority: 'Urgent',
      icon: Icons.water_drop,
      color: Color(0xFF1976D2),
      location: 'Flood Relief Area A',
    ),
    _ShelterNeed(
      title: 'Ready-to-eat Meals',
      category: 'Food',
      quantity: '200 packs',
      priority: 'High',
      icon: Icons.restaurant,
      color: Color(0xFFEF6C00),
      location: 'Flood Relief Area B',
    ),
    _ShelterNeed(
      title: 'Blankets',
      category: 'Supplies',
      quantity: '100 units',
      priority: 'High',
      icon: Icons.bed,
      color: Color(0xFF7E57C2),
      location: 'Flood Relief Area A',
    ),
    _ShelterNeed(
      title: 'First Aid Kits',
      category: 'Medical',
      quantity: '50 kits',
      priority: 'Urgent',
      icon: Icons.medical_services,
      color: Color(0xFFD32F2F),
      location: 'Flood Relief Area C',
    ),
    _ShelterNeed(
      title: 'Baby Supplies',
      category: 'Supplies',
      quantity: '80 packs',
      priority: 'Normal',
      icon: Icons.child_care,
      color: Color(0xFF00897B),
      location: 'Flood Relief Area B',
    ),
  ];

  List<_ShelterNeed> get _filteredNeeds {
    if (_selectedFilter == 'All') return _needs;

    return _needs
        .where((need) => need.priority == _selectedFilter)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final filteredNeeds = _filteredNeeds;

    return ListView(
      key: const PageStorageKey<String>('shelter_needs'),
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Area Needs',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          'View essential supplies required by affected communities.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 20),

        Row(
          children: [
            Expanded(
              child: _SummaryCard(
                title: 'Total Needs',
                value: '${_needs.length}',
                icon: Icons.inventory,
                color: colors.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _SummaryCard(
                title: 'Urgent',
                value: '${_needs.where((n) => n.priority == 'Urgent').length}',
                icon: Icons.warning_amber,
                color: Colors.red,
              ),
            ),
          ],
        ),

        const SizedBox(height: 24),

        Text(
          'Priority Filter',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 12),

        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: ['All', 'Urgent', 'High', 'Normal'].map((filter) {
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(filter),
                  selected: _selectedFilter == filter,
                  onSelected: (_) {
                    setState(() => _selectedFilter = filter);
                  },
                ),
              );
            }).toList(),
          ),
        ),

        const SizedBox(height: 20),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Required Supplies',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            Text(
              '${filteredNeeds.length} items',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),

        const SizedBox(height: 12),

        if (filteredNeeds.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(
              child: Text('No needs found for this priority.'),
            ),
          )
        else
          ...filteredNeeds.map(
            (need) => _NeedCard(need: need),
          ),
      ],
    );
  }
}

class _ShelterNeed {
  final String title;
  final String category;
  final String quantity;
  final String priority;
  final IconData icon;
  final Color color;
  final String location;

  const _ShelterNeed({
    required this.title,
    required this.category,
    required this.quantity,
    required this.priority,
    required this.icon,
    required this.color,
    required this.location,
  });
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _SummaryCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(height: 12),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _NeedCard extends StatelessWidget {
  final _ShelterNeed need;

  const _NeedCard({required this.need});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    final priorityColor = switch (need.priority) {
      'Urgent' => Colors.red,
      'High' => Colors.deepOrange,
      _ => Colors.green,
    };

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: need.color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                need.icon,
                color: need.color,
                size: 26,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    need.title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    need.category,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Required: ${need.quantity}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    need.location,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: priorityColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        need.priority,
                        style: TextStyle(
                          color: priorityColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
