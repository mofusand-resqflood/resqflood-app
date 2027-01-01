import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../models/emergency_helpline.dart';
import '../../../services/topic_repository.dart';

class EmergencyHelplinesScreen extends StatefulWidget {
  const EmergencyHelplinesScreen({super.key, this.repository});

  final TopicRepository? repository;

  @override
  State<EmergencyHelplinesScreen> createState() =>
      _EmergencyHelplinesScreenState();
}

class _EmergencyHelplinesScreenState extends State<EmergencyHelplinesScreen> {
  late final TopicRepository _repo = widget.repository ?? TopicRepository();
  late Future<List<EmergencyHelpline>> _future;

  @override
  void initState() {
    super.initState();
    _future = _repo.getEmergencyHelplines();
  }

  /// Opens the phone dialer for [dialNumber]. If that is not possible, the
  /// number as shown on screen ([shown]) is copied instead.
  Future<void> _dial(String dialNumber, String shown) async {
    final number = shown;
    final cleaned = dialNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri(scheme: 'tel', path: cleaned);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!launched) {
        await Clipboard.setData(ClipboardData(text: number));
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(
            content: Text('Dialer unavailable. Copied $number to clipboard.'),
          ),
        );
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: number));
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Could not open dialer. Copied $number to clipboard.'),
        ),
      );
    }
  }

  Future<void> _copy(String number) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: number));
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(content: Text('Copied $number to clipboard.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMalay = Localizations.localeOf(context).languageCode == 'ms';
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isMalay ? 'Talian Bantuan Banjir' : 'Flood Emergency Helplines',
        ),
      ),
      body: FutureBuilder<List<EmergencyHelpline>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Text(
                isMalay
                    ? 'Tidak dapat memuatkan talian bantuan.'
                    : 'Could not load emergency helplines.',
              ),
            );
          }

          final helplines = snapshot.data ?? const <EmergencyHelpline>[];
          if (helplines.isEmpty) {
            return Center(
              child: Text(
                isMalay
                    ? 'Tiada talian bantuan tersedia.'
                    : 'No emergency helplines available.',
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Offline availability notice
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.offline_pin, color: Colors.green.shade700),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isMalay
                            ? 'Tersedia luar talian. Tekan nombor untuk mendail atau salin.'
                            : 'Available offline. Tap a number to dial or copy.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.green.shade900,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              ...helplines.map(
                (item) => _buildCard(context, item, isMalay, theme),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCard(
    BuildContext context,
    EmergencyHelpline item,
    bool isMalay,
    ThemeData theme,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: Colors.red.shade50,
                  child: Icon(Icons.phone_in_talk, color: Colors.red.shade700),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.agency(isMalay),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(item.service(isMalay), style: theme.textTheme.bodySmall),
            if (item.notes(isMalay).isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                item.notes(isMalay),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: Colors.grey.shade700,
                ),
              ),
            ],
            const SizedBox(height: 10),
            // Some entries (such as the district office) have no single
            // number, so there is nothing to dial or copy.
            if (item.dialNumber.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    key: Key('helpline_dial_${item.id}'),
                    onPressed: () => _dial(item.dialNumber, item.phone),
                    icon: const Icon(Icons.call, size: 18),
                    label: Text(item.phone),
                  ),
                  OutlinedButton.icon(
                    key: Key('helpline_copy_${item.id}'),
                    onPressed: () => _copy(item.phone),
                    icon: const Icon(Icons.copy, size: 18),
                    label: Text(isMalay ? 'Salin' : 'Copy'),
                  ),
                  if (item.alternate.isNotEmpty && item.alternate != item.phone)
                    TextButton.icon(
                      key: Key('helpline_alternate_${item.id}'),
                      onPressed: () => _dial(item.alternate, item.alternate),
                      icon: const Icon(Icons.call_outlined, size: 16),
                      label: Text(
                        '${isMalay ? 'Alternatif' : 'Alternate'}: ${item.alternate}',
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
