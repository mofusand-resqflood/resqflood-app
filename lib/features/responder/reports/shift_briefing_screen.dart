// ResQFlood | First Responder | Reports: AI shift briefing (RQF-383)
// RQF-341: takes the flooded roads summary from the Reports tab.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../models/shift_briefing.dart';
import '../../../services/shift_briefing_service.dart';

/// RQF-341: one tap on "Include in Shift Briefing". A new object is a new tap.
class FloodedRoadsInsert {
  FloodedRoadsInsert(this.text);

  final String text;
}

/// Shown inside the Reports tab, which already has the app header.
class ShiftBriefingScreen extends StatefulWidget {
  const ShiftBriefingScreen({
    super.key,
    this.service,
    this.sharer,
    this.floodedRoads,
  });

  final ShiftBriefingService? service;

  /// Replaces the phone share menu (used in tests).
  final Future<void> Function(String text)? sharer;

  /// RQF-341: added to the draft when it changes.
  final FloodedRoadsInsert? floodedRoads;

  @override
  State<ShiftBriefingScreen> createState() => _ShiftBriefingScreenState();
}

class _ShiftBriefingScreenState extends State<ShiftBriefingScreen> {
  late final ShiftBriefingService _service =
      widget.service ?? ShiftBriefingService();
  final _textController = TextEditingController();

  ShiftBriefing? _briefing;
  String _generatedText = '';
  String? _savedText;
  bool _generating = false;
  bool _saving = false;

  String get _text => _textController.text.trim();

  @override
  void initState() {
    super.initState();
    _insertFloodedRoads();
  }

  @override
  void didUpdateWidget(covariant ShiftBriefingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.floodedRoads, oldWidget.floodedRoads)) {
      _insertFloodedRoads();
    }
  }

  void _insertFloodedRoads() {
    final roads = widget.floodedRoads;
    if (roads == null) return;
    _briefing ??= _service.manualDraft();
    _textController.text = ShiftBriefingService.insertFloodedRoads(
      _textController.text,
      roads.text,
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Asks before a new briefing replaces edits that are not saved.
  Future<bool> _mayReplace() async {
    if (_text.isEmpty || _text == _generatedText || _text == _savedText) {
      return true;
    }
    final replace = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Replace your edits?'),
        content: const Text('Your changes are not saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    return replace ?? false;
  }

  /// False after the responder deleted the summary from the draft.
  bool get _hasFloodedRoads =>
      widget.floodedRoads != null &&
      _textController.text.contains(widget.floodedRoads!.text);

  Future<void> _generate() async {
    if (!await _mayReplace() || !mounted) return;
    setState(() => _generating = true);
    try {
      final briefing = await _service.generate();
      if (!mounted) return;
      setState(() {
        _briefing = briefing;
        // RQF-341: keep the flooded roads that were added before.
        final roads = widget.floodedRoads;
        _textController.text = roads == null || !_hasFloodedRoads
            ? briefing.summaryText
            : ShiftBriefingService.insertFloodedRoads(
                briefing.summaryText,
                roads.text,
              );
        _generatedText = _text;
        _savedText = null;
      });
    } on ShiftBriefingException catch (e) {
      _message(e.message);
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _save() async {
    final current = _briefing;
    final text = _text;
    if (current == null || text.isEmpty) return;

    setState(() => _saving = true);
    try {
      final saved = await _service.save(current.copyWith(summaryText: text));
      if (!mounted) return;
      setState(() {
        _briefing = saved;
        _savedText = text;
      });
      _message('Shift briefing saved to shift logs.');
    } on ShiftBriefingException catch (e) {
      _message(e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _text));
    _message('Briefing copied to clipboard.');
  }

  Future<void> _share() async {
    try {
      final sharer = widget.sharer;
      if (sharer != null) {
        await sharer(_text);
        return;
      }
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          text: _text,
          subject: 'ResQFlood shift briefing',
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      _message('Unable to open the share menu. Use Copy instead.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final briefing = _briefing;
    final hasText = _text.isNotEmpty;
    final saved = _savedText != null && _savedText == _text;

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('AI Shift Briefing', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Last 24 hours of logged cases, open issues, road changes and '
            'equipment problems.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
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
          if (briefing != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                Chip(
                  label: Text(
                    briefing.sourceSnapshot.isEmpty
                        ? 'Written by hand'
                        : briefing.usedAi
                        ? 'AI summary - check before sending'
                        : 'Basic summary (AI not available)',
                  ),
                ),
                if (saved) const Chip(label: Text('Saved')),
              ],
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            key: const Key('briefing_editor'),
            controller: _textController,
            minLines: 10,
            maxLines: null,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Handover briefing (you can edit)',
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
                icon: const Icon(Icons.copy),
                label: const Text('Copy'),
              ),
              OutlinedButton.icon(
                key: const Key('share_briefing_button'),
                onPressed: hasText ? _share : null,
                icon: const Icon(Icons.share),
                label: const Text('Share'),
              ),
              FilledButton.icon(
                key: const Key('save_briefing_button'),
                onPressed: briefing != null && hasText && !saved && !_saving
                    ? _save
                    : null,
                icon: const Icon(Icons.save),
                label: Text(_saving ? 'Saving...' : 'Save to Shift Logs'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
