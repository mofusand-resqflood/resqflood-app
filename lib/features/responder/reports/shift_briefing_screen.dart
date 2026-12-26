// ResQFlood | First Responder | Reports: AI shift briefing (RQF-383)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/shift_briefing.dart';
import '../../../services/shift_briefing_service.dart';

class ShiftBriefingScreen extends StatefulWidget {
  const ShiftBriefingScreen({super.key, this.service});

  final ShiftBriefingService? service;

  @override
  State<ShiftBriefingScreen> createState() => _ShiftBriefingScreenState();
}

class _ShiftBriefingScreenState extends State<ShiftBriefingScreen> {
  late final ShiftBriefingService _service =
      widget.service ?? ShiftBriefingService();

  final _textController = TextEditingController();
  final _equipmentController = TextEditingController();

  ShiftBriefing? _briefing;
  bool _generating = false;
  bool _saving = false;

  @override
  void dispose() {
    _textController.dispose();
    _equipmentController.dispose();
    super.dispose();
  }

  List<String> _parseEquipmentNotes() {
    return _equipmentController.text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
  }

  Future<void> _generate() async {
    setState(() => _generating = true);
    try {
      final data = await _service.loadShiftData(
        equipmentProblems: _parseEquipmentNotes(),
      );
      final briefing = await _service.generateBriefing(data);
      if (!mounted) return;
      setState(() {
        _briefing = briefing;
        _textController.text = briefing.summaryText;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not generate briefing. Please retry.'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _save() async {
    final current = _briefing;
    final editedText = _textController.text.trim();
    if (current == null || editedText.isEmpty) return;

    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final saved = await _service.saveBriefing(
        current.copyWith(summaryText: editedText),
      );
      if (!mounted) return;
      setState(() => _briefing = saved);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Shift briefing saved to shift logs.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not save to shift_logs. Check connection.'),
          backgroundColor: Colors.orange,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copy() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Briefing copied to clipboard.')),
    );
  }

  Future<void> _share() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Share Shift Briefing'),
        content: const Text(
          'The briefing has been copied to your clipboard so you can paste '
              'and send it to the incoming team via WhatsApp, SMS, or email.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasText = _textController.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Shift Briefing'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Summarise the last 24 hours of logged cases, open issues, road '
                'changes, and equipment problems for the next team. Uses only '
                'logged data.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _equipmentController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Equipment problems (optional, one per line)',
              hintText: 'e.g. Boat 2 outboard stall\nRadio Ch 3 static',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const Key('generate_briefing_button'),
              onPressed: _generating ? null : _generate,
              icon: _generating
                  ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
                  : const Icon(Icons.auto_awesome),
              label: Text(
                _generating ? 'Generating...' : 'Generate Shift Briefing',
              ),
            ),
          ),
          if (_briefing != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Chip(
                  avatar: Icon(
                    _briefing!.usedAi ? Icons.auto_awesome : Icons.description,
                    size: 16,
                  ),
                  label: Text(
                    _briefing!.usedAi
                        ? 'AI Summary (logged data only)'
                        : 'Local Summary (logged data only)',
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                if (_briefing!.id != null) ...[
                  const SizedBox(width: 8),
                  const Chip(
                    avatar: Icon(
                      Icons.check_circle,
                      size: 16,
                      color: Colors.green,
                    ),
                    label: Text('Saved'),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            key: const Key('briefing_editor'),
            controller: _textController,
            maxLines: 14,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Handover Briefing (editable)',
              hintText: 'Tap "Generate Shift Briefing" to populate.',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('copy_briefing_button'),
                onPressed: hasText ? _copy : null,
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('Copy'),
              ),
              OutlinedButton.icon(
                key: const Key('share_briefing_button'),
                onPressed: hasText ? _share : null,
                icon: const Icon(Icons.share, size: 18),
                label: const Text('Share'),
              ),
              FilledButton.icon(
                key: const Key('save_briefing_button'),
                onPressed: (_briefing != null && hasText && !_saving)
                    ? _save
                    : null,
                icon: _saving
                    ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Icon(Icons.save, size: 18),
                label: const Text('Save to Shift Logs'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}