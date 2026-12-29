import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/app_error.dart';
import '../../../../core/app_routes.dart';
import '../../../../models/sos_request.dart';
import '../../../../services/connectivity_service.dart';
import '../../../../services/location_service.dart';
import '../../../../services/sms_service.dart';
import '../../../../services/sos_service.dart';

class SendOptionsBar extends StatefulWidget {
  const SendOptionsBar({
    super.key,
    required this.buildRequest,
    this.locationResult,
    this.externalPhoto,
    this.useExternalPhoto = false,
  });

  /// Validate the existing form and return its reviewed request.
  ///
  /// Return null when validation fails.
  final Future<SosRequest?> Function() buildRequest;

  /// GPS result received from the form's GpsLocationTile.
  final LocationResult? locationResult;

  /// Compressed JPEG photo managed by DepthPhotoCapture.
  final Uint8List? externalPhoto;

  /// When true, photo capture is handled externally by DepthPhotoCapture.
  final bool useExternalPhoto;

  @override
  State<SendOptionsBar> createState() => _SendOptionsBarState();
}

class _SendOptionsBarState extends State<SendOptionsBar> {
  late final Stream<bool> _connectionStream;

  final _sms = SmsService();

  bool _busy = false;
  bool _smsOpened = false;

  String? _message;

  /// RQF-450: why the last send failed. Shown in the standard error banner.
  AppError? _error;
  Uint8List? _photo;

  double? _latitude;
  double? _longitude;

  PreparedSos? _prepared;

  bool get _locked => _prepared != null;

  Uint8List? get _effectivePhoto =>
      widget.useExternalPhoto ? widget.externalPhoto : _photo;

  double? get _effectiveLatitude =>
      widget.locationResult?.location?.latitude ?? _latitude;

  double? get _effectiveLongitude =>
      widget.locationResult?.location?.longitude ?? _longitude;

  @override
  void initState() {
    super.initState();
    _connectionStream = ConnectivityService().connectionStream;
  }

  Future<void> _getGps() async {
    setState(() {
      _busy = true;
      _message = null;
    });

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw StateError('Location services are disabled.');
      }

      var permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw StateError('Location permission was not granted.');
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );

      if (!mounted) return;

      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
        _message = 'GPS captured. Confirm your written location too.';
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _message =
        'GPS unavailable. You can still submit using your written '
            'location; the SMS will state GPS is unavailable.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickPhoto() async {
    setState(() {
      _busy = true;
      _message = null;
    });

    try {
      final selected = await ImagePicker().pickImage(
        source: ImageSource.gallery,
      );

      if (selected == null) return;

      if (await selected.length() > 20971520) {
        throw StateError('Choose an image below 20 MB.');
      }

      final compressed = await FlutterImageCompress.compressWithList(
        await selected.readAsBytes(),
        minWidth: 1200,
        minHeight: 1200,
        quality: 75,
        format: CompressFormat.jpeg,
      );

      if (compressed.isEmpty || compressed.length > 5242880) {
        throw StateError('The compressed photo must be below 5 MB.');
      }

      if (mounted) {
        setState(() => _photo = compressed);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message =
          'Could not attach this photo. Choose another image or '
              'continue without a photo.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<PreparedSos?> _prepare() async {
    if (_prepared != null) return _prepared;

    final request = await widget.buildRequest();

    if (request == null || !mounted) return null;

    final prepared = SosService.instance.prepare(
      request,
      latitude: _effectiveLatitude,
      longitude: _effectiveLongitude,
      jpegPhoto: _effectivePhoto,
    );

    setState(() => _prepared = prepared);

    return prepared;
  }

  Future<void> _sendOnline() async {
    // RQF-450: a second tap before the button is redrawn would prepare a
    // second case with its own case ID, so it is ignored here.
    if (_busy) return;

    setState(() {
      _busy = true;
      _message = null;
      _error = null;
    });

    try {
      final prepared = await _prepare();
      if (prepared == null) return;

      final result = await SosService.instance.submit(prepared);

      if (!mounted) return;

      Navigator.pushReplacementNamed(
        context,
        AppRoutes.sosConfirmation,
        arguments: result,
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = AppError(
            AppError.from(error).kind,
            'Could not confirm that this request was saved locally. '
            'Keep this screen open and retry. Do not assume rescue '
            'services received it.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirmOfflineForSms() async {
    try {
      final online = await ConnectivityService().checkConnection();
      if (!mounted) return false;

      if (online) {
        setState(() {
          _message =
          'A network connection is now available. Use Send Rescue '
              'Request instead. No SMS application was opened.';
        });
        return false;
      }

      return true;
    } catch (_) {
      if (mounted) {
        setState(() {
          _message =
          'Could not check connectivity. Retry after the connection '
              'status is known. No SMS application was opened.';
        });
      }
      return false;
    }
  }

  Future<void> _sendSms() async {
    if (_busy) return;

    setState(() {
      _busy = true;
      _message = null;
      _error = null;
    });

    try {
      if (!await _confirmOfflineForSms()) return;

      final prepared = await _prepare();
      if (prepared == null || !mounted) return;

      SosSubmissionResult? savedResult;

      try {
        savedResult = await SosService.instance.submit(
          prepared,
          queueOnly: true,
        );
      } catch (_) {
        // A local-save failure must not disable the independent SMS path.
        // The confirmation dialog must explicitly disclose this uncertainty.
      }

      if (!mounted) return;

      if (savedResult != null && !savedResult.isQueued) {
        Navigator.pushReplacementNamed(
          context,
          AppRoutes.sosConfirmation,
          arguments: savedResult,
        );
        return;
      }

      final savedLocally = savedResult != null;
      final localStatus = savedLocally
          ? 'Case ${prepared.id} was saved locally for internet sync.'
          : 'Could not confirm a local save for case ${prepared.id}. '
          'No automatic internet retry is confirmed. Keep this '
          'screen open and retain the case ID.';

      setState(() {
        _message = '$localStatus No SMS has been sent by this app.';
      });

      if (!_sms.isConfigured) {
        setState(() {
          _message =
          '$localStatus No approved rescue SMS number is configured, '
              'so no SMS application was opened.';
        });
        return;
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Open SMS application?'),
          content: Text(
            '$localStatus\n\n'
                'You must press Send in your SMS app. SMS charges may apply. '
                'Cellular service is required. This app cannot confirm SMS '
                'sending or delivery. The SMS will use the same case ID.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Open SMS'),
            ),
          ],
        ),
      );

      if (confirmed != true || !mounted) return;

      // Connectivity may have changed while the dialog was open.
      if (!await _confirmOfflineForSms()) return;

      await _sms.openComposer(
        caseId: prepared.id,
        people: prepared.request.peopleAffected,
        location: prepared.request.location,
        latitude: prepared.latitude,
        longitude: prepared.longitude,
      );

      if (mounted) {
        setState(() {
          _smsOpened = true;
          _message =
          'SMS application opened for case ${prepared.id}. Sending '
              'and delivery are not confirmed. $localStatus';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          final caseId = _prepared?.id;
          _message =
          'Could not complete the SMS handoff. '
              '${caseId == null ? '' : 'Case ID: $caseId. '}'
              'Keep this screen open and verify the local save status. '
              'Do not assume an SMS was sent.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<bool>(
      stream: _connectionStream,
      builder: (context, snapshot) {
        // Unknown connectivity is not automatically labelled offline.
        final known = snapshot.hasData && !snapshot.hasError;
        final online = snapshot.data == true;
        final offline = known && !online;

        final hasGps =
            _effectiveLatitude != null && _effectiveLongitude != null;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy || _locked ? null : _getGps,
                  icon: const Icon(Icons.my_location),
                  label: Text(hasGps ? 'GPS attached' : 'Add GPS'),
                ),
                if (!widget.useExternalPhoto) ...[
                  OutlinedButton.icon(
                    onPressed: _busy || _locked ? null : _pickPhoto,
                    icon: const Icon(Icons.add_a_photo_outlined),
                    label: Text(
                      _photo == null ? 'Optional photo' : 'Photo attached',
                    ),
                  ),
                  if (_photo != null && !_locked)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() => _photo = null),
                      child: const Text('Remove photo'),
                    ),
                ],
              ],
            ),
            if (hasGps) ...[
              const SizedBox(height: 8),
              Text(
                'GPS coordinates ready for submission.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (!widget.useExternalPhoto && _photo != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Image.memory(_photo!, height: 120, fit: BoxFit.contain),
              ),
            if (_prepared != null) ...[
              const SizedBox(height: 8),
              SelectableText(
                'Case ID: ${_prepared!.id}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const Text(
                'This case is locked to the reviewed contents for safe '
                    'retry. Later form edits will not change this case.',
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _sendOnline,
              icon: const Icon(Icons.sos),
              label: Text(
                _busy
                    ? 'Saving / sending...'
                    : offline
                    ? 'Save Rescue Request for Sync'
                    : 'Send Rescue Request',
              ),
            ),
            if (offline) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : _sendSms,
                icon: const Icon(Icons.sms_outlined),
                label: Text(
                  _smsOpened ? 'Open SMS Again' : 'Send by SMS Instead',
                ),
              ),
              const Text(
                'No network connection detected. SMS still requires '
                    'cellular service and a configured agency recipient.',
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              AppErrorBanner(error: _error!),
            ],
            if (_message != null) ...[
              const SizedBox(height: 12),
              Text(_message!),
            ],
          ],
        );
      },
    );
  }
}
