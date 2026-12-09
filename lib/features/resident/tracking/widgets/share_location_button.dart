
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../models/sos_request.dart';

class ShareLocationButton extends StatefulWidget {
  final SosRequest request;

  const ShareLocationButton({
    super.key,
    required this.request,
  });

  @override
  State<ShareLocationButton> createState() => _ShareLocationButtonState();
}

class _ShareLocationButtonState extends State<ShareLocationButton> {
  bool _sharing = false;

  String _buildShareMessage() {
    final request = widget.request;

    final lines = <String>[
      'ResQFlood emergency request',
      'Request ID: ${request.id ?? 'Unavailable'}',
      'Emergency type: ${request.emergencyType}',
      'Status: ${request.statusLabel}',
      'People affected: ${request.peopleAffected}',
      'Location: ${request.location.isEmpty ? 'Not available' : request.location}',
    ];

    final latitude = request.latitude;
    final longitude = request.longitude;

    final hasValidCoordinates =
        latitude != null &&
            longitude != null &&
            latitude.isFinite &&
            longitude.isFinite &&
            latitude >= -90 &&
            latitude <= 90 &&
            longitude >= -180 &&
            longitude <= 180;

    if (hasValidCoordinates) {
      final mapUrl =
          'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude';
      lines.add('Map location: $mapUrl');
    }

    lines.add('');
    lines.add('Shared from the ResQFlood app.');

    return lines.join('\n');
  }

  Future<void> _shareRequest() async {
    if (_sharing) return;

    setState(() => _sharing = true);

    try {
      await SharePlus.instance.share(
        ShareParams(
          title: 'ResQFlood emergency request',
          subject: 'Emergency request details',
          text: _buildShareMessage(),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to open the share menu. Please try again.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _sharing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: _sharing ? null : _shareRequest,
        icon: _sharing
            ? const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        )
            : const Icon(Icons.share_outlined),
        label: Text(_sharing ? 'Opening share menu...' : 'Share Request'),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }
}
