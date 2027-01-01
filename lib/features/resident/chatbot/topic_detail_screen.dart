import 'package:flutter/material.dart';
import 'package:resqflood_app/models/saved_topic.dart';
import 'package:resqflood_app/services/topic_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TopicDetailScreen extends StatefulWidget {
  final SavedTopic topic;

  const TopicDetailScreen({super.key, required this.topic});

  @override
  State<TopicDetailScreen> createState() => _TopicDetailScreenState();
}

class _TopicDetailScreenState extends State<TopicDetailScreen> {
  static const String _checkedPrefsKey = 'go_bag_checked_items_v1';

  bool _isEnglish = true;
  bool _loadingChecklist = false;
  List<GoBagCategory> _checklist = const [];
  Set<String> _checkedIds = <String>{};

  bool get _isEvacuation => widget.topic.id == 'evacuation';

  IconData get _topicIcon {
    switch (widget.topic.id) {
      case 'food_safety':
        return Icons.restaurant_menu;
      case 'first_aid':
        return Icons.health_and_safety;
      case 'pets':
        return Icons.pets;
      case 'evacuation':
        return Icons.directions_run;
      default:
        return Icons.article;
    }
  }

  @override
  void initState() {
    super.initState();
    if (_isEvacuation) {
      _loadChecklist();
    }
  }

  Future<void> _loadChecklist() async {
    setState(() => _loadingChecklist = true);
    final categories = await TopicRepository().getGoBagChecklist();
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_checkedPrefsKey) ?? const [];
    if (!mounted) return;
    setState(() {
      _checklist = categories;
      _checkedIds = saved.toSet();
      _loadingChecklist = false;
    });
  }

  Future<void> _toggleItem(String itemId, bool checked) async {
    setState(() {
      if (checked) {
        _checkedIds.add(itemId);
      } else {
        _checkedIds.remove(itemId);
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_checkedPrefsKey, _checkedIds.toList());
  }

  Future<void> _resetChecklist() async {
    setState(() => _checkedIds.clear());
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_checkedPrefsKey);
  }

  @override
  Widget build(BuildContext context) {
    final title = _isEnglish ? widget.topic.titleEn : widget.topic.titleBm;
    final content = _isEnglish
        ? widget.topic.contentEn
        : widget.topic.contentBm;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(
          _isEnglish ? 'Guide Details' : 'Butiran Panduan',
          style: textTheme.titleMedium,
        ),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 10.0,
            ),
            child: ElevatedButton(
              key: const Key('topicLanguageToggleButton'),
              onPressed: () {
                setState(() {
                  _isEnglish = !_isEnglish;
                });
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _isEnglish
                    ? Colors.blue.shade700
                    : Colors.green.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: Text(
                _isEnglish ? 'BM' : 'EN',
                style: textTheme.labelLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _topicIcon,
                      size: 48,
                      color: Colors.blue.shade700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 32),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Text(
                content,
                style: textTheme.bodyLarge?.copyWith(
                  height: 1.6,
                  color: Colors.grey.shade800,
                ),
              ),
            ),

            if (_isEvacuation) ...[
              const SizedBox(height: 28),
              _buildGoBagChecklist(textTheme),
            ],

            const SizedBox(height: 24),

            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.check_circle,
                    size: 16,
                    color: Colors.green.shade600,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _isEnglish
                        ? 'Available offline'
                        : 'Boleh diakses tanpa internet',
                    style: textTheme.labelSmall?.copyWith(
                      color: Colors.green.shade700,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildGoBagChecklist(TextTheme textTheme) {
    if (_loadingChecklist) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_checklist.isEmpty) {
      return const SizedBox.shrink();
    }

    final totalItems = _checklist.fold<int>(
      0,
      (sum, c) => sum + c.items.length,
    );
    final checkedCount = _checklist.fold<int>(
      0,
      (sum, c) => sum + c.items.where((i) => _checkedIds.contains(i.id)).length,
    );
    final progress = totalItems == 0 ? 0.0 : checkedCount / totalItems;

    return Column(
      key: const Key('goBagChecklistSection'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                _isEnglish ? 'Go-Bag Checklist' : 'Senarai Semak Beg Sedia',
                style: textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
            ),
            if (checkedCount > 0)
              TextButton.icon(
                key: const Key('goBagResetButton'),
                onPressed: _resetChecklist,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(_isEnglish ? 'Reset' : 'Set Semula'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          _isEnglish
              ? '$checkedCount of $totalItems items ready (saved offline)'
              : '$checkedCount daripada $totalItems barang sedia (disimpan luar talian)',
          style: textTheme.bodySmall?.copyWith(color: Colors.grey.shade700),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: Colors.grey.shade200,
            color: Colors.green.shade600,
          ),
        ),
        const SizedBox(height: 16),
        for (final category in _checklist) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            // A Material (not a coloured Container) so the tick ripple of
            // each item is visible and Flutter raises no ListTile error.
            child: Material(
              color: Colors.grey.shade50,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                    child: Text(
                      _isEnglish ? category.titleEn : category.titleBm,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade800,
                      ),
                    ),
                  ),
                  for (final item in category.items)
                    CheckboxListTile(
                      key: Key('goBagItem_${item.id}'),
                      value: _checkedIds.contains(item.id),
                      onChanged: (val) => _toggleItem(item.id, val ?? false),
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: Colors.green.shade700,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      dense: true,
                      title: Text(
                        _isEnglish ? item.labelEn : item.labelBm,
                        style: textTheme.bodyMedium?.copyWith(
                          decoration: _checkedIds.contains(item.id)
                              ? TextDecoration.lineThrough
                              : null,
                          color: _checkedIds.contains(item.id)
                              ? Colors.grey.shade500
                              : Colors.grey.shade900,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
