import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../models/sos_request.dart';
import '../../../../services/share_link_service.dart';
import '../../../../core/tr.dart';

/// RQF-320: lets the resident share a live location link with family
/// through any app on the phone (WhatsApp, Telegram, SMS, email...).
///
/// It respects the Location Sharing setting: when the setting is off,
/// no location is read and nothing is shared.
class ShareLocationButton extends StatefulWidget {
  final SosRequest request;
  final ShareLinkService? shareLinkService;

  const ShareLocationButton({
    super.key,
    required this.request,
    this.shareLinkService,
  });

  @override
  State<ShareLocationButton> createState() => _ShareLocationButtonState();
}

class _ShareLocationButtonState extends State<ShareLocationButton> {
  late final ShareLinkService _service =
      widget.shareLinkService ?? ShareLinkService();

  bool _sharing = false;
  bool? _sharingEnabled;

  @override
  void initState() {
    super.initState();
    _loadSetting();
  }

  Future<void> _loadSetting() async {
    final enabled = await _service.isLocationSharingEnabled();
    if (!mounted) return;
    setState(() => _sharingEnabled = enabled);
  }

  void _showMessage(String text) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Rect? _shareOrigin() {
    // iPad needs a position for the share sheet.
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      return box.localToGlobal(Offset.zero) & box.size;
    }
    return null;
  }

  Future<void> _shareLocation() async {
    if (_sharing) return;

    setState(() => _sharing = true);

    try {
      final request = widget.request;

      final result = await _service.createShareLink(
        fallbackLatitude: request.latitude,
        fallbackLongitude: request.longitude,
        fallbackCapturedAt: request.createdAt,
        requestStatusLabel: request.statusLabel,
      );

      if (!mounted) return;

      if (result.issue == ShareLinkIssue.sharingDisabled) {
        setState(() => _sharingEnabled = false);
        _showMessage(
          'Location Sharing is off. Turn it on in Settings to share '
          'your location link.',
        );
        return;
      }

      if (!result.isSuccess) {
        _showMessage(
          'Your location is not available yet. Turn on GPS and '
          'location permission, then try again.',
        );
        return;
      }

      setState(() => _sharingEnabled = true);

      final shareResult = await SharePlus.instance.share(
        ShareParams(
          title: 'Share my location',
          subject: 'My location from ResQFlood',
          text: result.message,
          sharePositionOrigin: _shareOrigin(),
        ),
      );

      if (!mounted) return;

      if (shareResult.status == ShareResultStatus.success) {
        _showMessage('Location link shared.');
      }
    } catch (_) {
      _showMessage('Unable to open the share menu. Please try again.');
    } finally {
      if (mounted) {
        setState(() => _sharing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sharingOff = _sharingEnabled == false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _sharing ? null : _shareLocation,
          icon: _sharing
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  sharingOff
                      ? Icons.location_off_outlined
                      : Icons.share_location_outlined,
                ),
          label: TrText(
            _sharing ? 'Getting your location...' : 'Share My Location',
          ),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          sharingOff
              ? 'Location Sharing is off in Settings. Your location will '
                    'not be shared.'
              : 'Sends a map link of where you are now to family through '
                    'WhatsApp, SMS or any app.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: sharingOff
                ? Theme.of(context).colorScheme.error
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
