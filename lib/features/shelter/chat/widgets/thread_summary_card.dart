// ResQFlood | Shelter Manager | Live Chat Thread Summary (RQF-425)
import 'package:flutter/material.dart';

import '../../../../services/thread_summary_service.dart';

class ThreadSummaryCard extends StatefulWidget {
  const ThreadSummaryCard({super.key, required this.channelId, this.service});

  final String channelId;
  final ThreadSummaryService? service;

  @override
  State<ThreadSummaryCard> createState() => _ThreadSummaryCardState();
}

class _ThreadSummaryCardState extends State<ThreadSummaryCard> {
  late final ThreadSummaryService _service =
      widget.service ?? ThreadSummaryService();

  ThreadSummary? _summary;
  String? _error;
  bool _loading = false;

  @override
  void didUpdateWidget(covariant ThreadSummaryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.channelId != widget.channelId) {
      _summary = null;
      _error = null;
      _loading = false;
    }
  }

  Future<void> _generate() async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await _service.generate(channelId: widget.channelId);
      if (!mounted) return;
      setState(() => _summary = result);
    } on ThreadSummaryException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not generate the summary. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      key: const Key('thread_summary_card'),
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      elevation: 0,
      color: colors.primaryContainer.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, color: colors.primary, size: 19),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'AI thread summary',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (_summary != null)
                  TextButton.icon(
                    key: const Key('thread_summary_refresh'),
                    onPressed: _loading ? null : _generate,
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Refresh'),
                  )
                else
                  TextButton(
                    key: const Key('thread_summary_generate'),
                    onPressed: _loading ? null : _generate,
                    child: const Text('Generate summary'),
                  ),
              ],
            ),
            if (_loading) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(),
              const SizedBox(height: 6),
              Text(
                'Summarising the latest channel messages...',
                style: theme.textTheme.bodySmall,
              ),
            ] else if (_error != null) ...[
              const SizedBox(height: 6),
              Text(
                _error!,
                key: const Key('thread_summary_error'),
                style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: const Key('thread_summary_retry'),
                  onPressed: _generate,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Retry'),
                ),
              ),
            ] else if (_summary != null) ...[
              const SizedBox(height: 6),
              // Scrolls so a long summary cannot push the chat off screen.
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 100),
                child: SingleChildScrollView(
                  child: Text(
                    _summary!.summaryText,
                    key: const Key('thread_summary_text'),
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.45),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    _summary!.usedAi ? Icons.auto_awesome : Icons.info_outline,
                    size: 14,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${_summary!.messageCount} messages summarised'
                    '${_summary!.usedAi
                        ? ' · AI generated'
                        : _summary!.messageCount > 0
                        ? ' · basic summary'
                        : ''}',
                    key: const Key('thread_summary_count'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ] else ...[
              const SizedBox(height: 2),
              Text(
                'Get a concise overview of the latest 30 messages in this channel.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
