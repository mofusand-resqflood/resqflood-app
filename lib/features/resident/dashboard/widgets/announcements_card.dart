import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../models/announcement.dart';
import '../../../../services/announcement_service.dart';

class AnnouncementsCard extends StatefulWidget {
  const AnnouncementsCard({super.key, this.announcementService});

  /// Tests pass a fake service. The app uses the real one.
  final AnnouncementService? announcementService;

  @override
  State<AnnouncementsCard> createState() => _AnnouncementsCardState();
}

class _AnnouncementsCardState extends State<AnnouncementsCard> {
  late final AnnouncementService _service =
      widget.announcementService ?? AnnouncementService();

  StreamSubscription<List<Announcement>>? _subscription;

  List<Announcement> _announcements = [];
  Announcement? _cachedAnnouncement;

  bool _cacheLoaded = false;
  bool _hasLiveData = false;
  bool _hasStreamError = false;
  bool _isWaiting = true;

  @override
  void initState() {
    super.initState();
    _loadCachedAnnouncement();
    _subscribeToAnnouncements();
  }

  Future<void> _loadCachedAnnouncement() async {
    final cached = await _service.getCachedAnnouncement();

    if (!mounted) return;

    setState(() {
      _cachedAnnouncement = cached;
      _cacheLoaded = true;
    });
  }

  void _subscribeToAnnouncements() {
    setState(() {
      _isWaiting = true;
      _hasStreamError = false;
      _hasLiveData = false;
      _announcements = [];
    });

    _subscription = _service.getLatestAnnouncements().listen(
      (announcements) {
        if (!mounted) return;

        setState(() {
          _announcements = announcements;
          _hasLiveData = true;
          _hasStreamError = false;
          _isWaiting = false;
        });

        if (announcements.isNotEmpty) {
          _cachedAnnouncement = announcements.first;
        }
      },
      onError: (Object error) {
        if (!mounted) return;

        setState(() {
          _hasStreamError = true;
          _isWaiting = false;
        });

        debugPrint('Announcements stream error: $error');
      },
      onDone: () {
        if (!mounted) return;

        setState(() {
          _hasStreamError = true;
          _isWaiting = false;
        });

        debugPrint('Announcements stream closed.');
      },
    );
  }

  Future<void> _retry() async {
    // Block repeated taps before starting asynchronous cancellation.
    if (_isWaiting) return;

    setState(() {
      _isWaiting = true;
      _hasStreamError = false;
    });

    final previousSubscription = _subscription;
    _subscription = null;

    try {
      await previousSubscription?.cancel();

      if (!mounted) return;

      _subscribeToAnnouncements();
    } catch (error) {
      debugPrint('Announcements retry failed: $error');

      if (!mounted) return;

      setState(() {
        _hasStreamError = true;
        _isWaiting = false;
      });
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A successful live response always takes priority over cached data.
    if (_hasLiveData) {
      if (_announcements.isEmpty) {
        return _buildStatusMessage(
          'No announcements available yet.',
          showRetry: _hasStreamError,
        );
      }

      return _buildAnnouncementsList(
        context,
        _announcements.take(3).toList(),
        isOffline: false,
      );
    }

    if (_hasStreamError) {
      if (!_cacheLoaded) {
        return const SizedBox.shrink();
      }

      if (_cachedAnnouncement != null) {
        return _buildAnnouncementsList(context, [
          _cachedAnnouncement!,
        ], isOffline: true);
      }

      return _buildStatusMessage(
        'Unable to load announcements.',
        showRetry: true,
      );
    }

    if (!_cacheLoaded) {
      return const SizedBox.shrink();
    }

    if (_cachedAnnouncement != null) {
      return _buildAnnouncementsList(context, [
        _cachedAnnouncement!,
      ], isOffline: true);
    }

    if (_isWaiting) {
      return const SizedBox.shrink();
    }

    return _buildStatusMessage(
      'No announcements available yet.',
      showRetry: false,
    );
  }

  Widget _buildStatusMessage(String message, {required bool showRetry}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'From Coordinators',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(message, style: const TextStyle(color: Colors.grey)),
        if (showRetry)
          TextButton.icon(
            onPressed: _retry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
      ],
    );
  }

  Widget _buildAnnouncementsList(
    BuildContext context,
    List<Announcement> announcements, {
    required bool isOffline,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'From Coordinators',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            if (isOffline) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.orange,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'Offline',
                  style: TextStyle(color: Colors.white, fontSize: 10),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        ...announcements.map(
          (announcement) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      announcement.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      announcement.message,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(
                          Icons.campaign,
                          size: 16,
                          color: Colors.blue,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          announcement.authorName,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.blue,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (isOffline)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Showing the last saved announcement. '
              'Connect to the internet to receive updates.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ),
        if (_hasStreamError)
          TextButton.icon(
            onPressed: _retry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
      ],
    );
  }
}
