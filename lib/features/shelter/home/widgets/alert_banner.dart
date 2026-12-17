import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The latest published command alert, from the same `announcements` table
/// that residents see under "From Coordinators".
class AlertBanner extends StatefulWidget {
  final VoidCallback? onTap;
  final Stream<List<Map<String, dynamic>>>? alertStream;

  /// Tests pass a fixed time. The app leaves this null.
  final DateTime Function()? clock;

  const AlertBanner({
    super.key,
    this.onTap,
    this.alertStream,
    this.clock,
  });

  /// The newest alert that is published, already started and not expired.
  static Map<String, dynamic>? pickLatest(
    List<Map<String, dynamic>> rows,
    DateTime now,
  ) {
    DateTime? read(Object? value) =>
        value == null ? null : DateTime.tryParse(value.toString());

    final valid = rows.where((row) {
      if (row['is_published'] == false) return false;
      final publishedAt = read(row['published_at']);
      final expiresAt = read(row['expires_at']);
      if (publishedAt != null && publishedAt.isAfter(now)) return false;
      if (expiresAt != null && !expiresAt.isAfter(now)) return false;
      return true;
    }).toList();

    if (valid.isEmpty) return null;

    valid.sort((a, b) {
      final da = read(a['published_at']) ?? DateTime.fromMillisecondsSinceEpoch(0);
      final db = read(b['published_at']) ?? DateTime.fromMillisecondsSinceEpoch(0);
      return db.compareTo(da);
    });
    return valid.first;
  }

  @override
  State<AlertBanner> createState() => _AlertBannerState();
}

class _AlertBannerState extends State<AlertBanner> {
  late final Stream<List<Map<String, dynamic>>> _stream = _resolveStream();

  Stream<List<Map<String, dynamic>>> _resolveStream() {
    if (widget.alertStream != null) return widget.alertStream!;

    try {
      return Supabase.instance.client
          .from('announcements')
          .stream(primaryKey: ['id'])
          .order('published_at', ascending: false)
          .limit(10);
    } catch (_) {
      return Stream<List<Map<String, dynamic>>>.value(
        const <Map<String, dynamic>>[],
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snapshot) {
        final rows = snapshot.data;
        if (rows == null || rows.isEmpty) return const SizedBox.shrink();

        final alert = AlertBanner.pickLatest(
          rows,
          (widget.clock ?? DateTime.now)(),
        );
        if (alert == null) return const SizedBox.shrink();

        final title = alert['title']?.toString() ?? 'Operational Alert';
        final body = alert['body']?.toString() ?? '';

        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Material(
            color: Colors.red.shade700,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.campaign_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'LATEST COMMAND ALERT',
                            style: textTheme.labelSmall?.copyWith(
                              color: Colors.white70,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.1,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (body.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              body,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Colors.white),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
