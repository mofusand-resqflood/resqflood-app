import 'dart:async';

import 'package:flutter/material.dart';

import '../../../models/sos_request.dart';
import '../../../services/location_service.dart';
import '../../../services/sms_service.dart';
import '../../../services/tracking_service.dart';

/// RQF-331: a resident sends an emergency SMS update to the coordinators.
///
/// The screen builds the SMS (case ID + GPS + short note), shows a preview,
/// and opens the phone's SMS app addressed to the coordinator number.
/// The resident must press Send in the SMS app.
///
/// The case ID comes from (in order): [caseId], the route argument
/// (a String), or the resident's active request. If none is found, the
/// resident can type the case ID shown on their SOS confirmation screen.
class SmsUpdateScreen extends StatefulWidget {
  const SmsUpdateScreen({
    super.key,
    this.caseId,
    this.smsService,
    this.getLocation,
    this.requestStream,
    this.clock,
    this.activeRequestTimeout = const Duration(seconds: 10),
  });

  final String? caseId;

  /// Optional overrides, used by widget tests.
  final SmsService? smsService;
  final Future<LocationResult> Function()? getLocation;
  final Stream<SosRequest?>? requestStream;
  final DateTime Function()? clock;
  final Duration activeRequestTimeout;

  @override
  State<SmsUpdateScreen> createState() => _SmsUpdateScreenState();
}

class _SmsUpdateScreenState extends State<SmsUpdateScreen> {
  late final SmsService _sms = widget.smsService ?? SmsService.coordinator();

  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _caseIdController = TextEditingController();

  String? _foundCaseId;
  bool _lookingForCase = true;
  bool _started = false;

  ResidentLocation? _location;
  LocationIssue? _locationIssue;
  bool _loadingLocation = true;

  bool _opening = false;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_started) return;
    _started = true;

    final routeArgument = ModalRoute.of(context)?.settings.arguments;
    final givenCaseId =
        widget.caseId ?? (routeArgument is String ? routeArgument : null);

    if (givenCaseId != null && givenCaseId.trim().isNotEmpty) {
      _foundCaseId = givenCaseId.trim();
      _lookingForCase = false;
    } else {
      unawaited(_findActiveCase());
    }

    unawaited(_loadLocation());
  }

  @override
  void dispose() {
    _noteController.dispose();
    _caseIdController.dispose();
    super.dispose();
  }

  Future<void> _findActiveCase() async {
    String? id;

    try {
      final stream =
          widget.requestStream ?? TrackingService.instance.watchActiveRequest();

      final request = await stream
          .firstWhere((request) => request != null && request.isActive)
          .timeout(widget.activeRequestTimeout);

      id = request?.id;
    } catch (_) {
      // No active request found (or offline with no saved request).
      // The resident can type the case ID instead.
      id = null;
    }

    if (!mounted) return;

    setState(() {
      _foundCaseId = id;
      _lookingForCase = false;
    });
  }

  Future<void> _loadLocation() async {
    setState(() => _loadingLocation = true);

    LocationResult result;

    try {
      final getLocation =
          widget.getLocation ?? LocationService().getCurrentLocation;
      result = await getLocation();
    } catch (_) {
      result = const LocationResult(
        location: null,
        issue: LocationIssue.currentLocationUnavailable,
      );
    }

    if (!mounted) return;

    setState(() {
      _location = result.location;
      _locationIssue = result.issue;
      _loadingLocation = false;
    });
  }

  String get _caseId => (_foundCaseId ?? _caseIdController.text).trim();

  String? _buildMessage() {
    if (_caseId.isEmpty) return null;

    return _sms.buildCoordinatorUpdate(
      caseId: _caseId,
      sentAt: _now(),
      latitude: _location?.latitude,
      longitude: _location?.longitude,
      accuracyMeters: _location?.accuracyMeters,
      isLastKnown: _location?.isLastKnown ?? false,
      note: _noteController.text,
    );
  }

  Future<void> _openSmsApp() async {
    final body = _buildMessage();
    if (body == null || _opening) return;

    setState(() => _opening = true);

    final messenger = ScaffoldMessenger.of(context);
    String text;
    var failed = false;

    try {
      await _sms.openCoordinatorComposer(body);
      text =
          'SMS app opened. Press Send in your SMS app. '
          'This app cannot confirm that the SMS was sent.';
    } on StateError catch (error) {
      failed = true;
      text = '${error.message} No SMS was sent.';
    } catch (_) {
      failed = true;
      text = 'Could not open the SMS app. No SMS was sent.';
    }

    if (!mounted) return;

    setState(() => _opening = false);

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: failed ? Colors.red : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _locationIssueText(LocationIssue? issue) {
    switch (issue) {
      case LocationIssue.locationServicesDisabled:
        return 'Location is turned off.';
      case LocationIssue.permissionDenied:
      case LocationIssue.permissionDeniedForever:
        return 'Location permission is not allowed.';
      case LocationIssue.currentLocationUnavailable:
      case null:
        return 'Current GPS is not available.';
    }
  }

  Widget _buildRecipientCard() {
    if (!_sms.isConfigured) {
      return Card(
        key: const ValueKey('sms_update_not_configured'),
        color: Colors.orange.shade50,
        child: const ListTile(
          leading: Icon(Icons.warning_amber_rounded, color: Colors.orange),
          title: Text('Coordinator number not set'),
          subtitle: Text(
            'No coordinator SMS number is configured in this app, so the '
            'SMS app cannot be opened. Call 999 if you are in danger.',
          ),
        ),
      );
    }

    return Card(
      child: ListTile(
        leading: const Icon(Icons.support_agent, color: Colors.blue),
        title: const Text('To: Flood coordinators'),
        subtitle: Text(_sms.recipient),
      ),
    );
  }

  Widget _buildCaseSection() {
    if (_lookingForCase) {
      return const ListTile(
        leading: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        title: Text('Finding your active case...'),
      );
    }

    if (_foundCaseId != null) {
      return ListTile(
        key: const ValueKey('sms_update_case_id'),
        leading: const Icon(Icons.confirmation_number_outlined),
        title: const Text('Case ID'),
        subtitle: SelectableText(_foundCaseId!),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: TextField(
        key: const ValueKey('sms_update_case_input'),
        controller: _caseIdController,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
          labelText: 'Case ID',
          helperText:
              'No active case found. Type the case ID from your SOS '
              'confirmation screen.',
          helperMaxLines: 2,
          border: OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _buildGpsSection() {
    if (_loadingLocation) {
      return const ListTile(
        leading: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        title: Text('Getting your GPS location...'),
      );
    }

    final location = _location;

    final refresh = IconButton(
      key: const ValueKey('sms_update_refresh_gps'),
      tooltip: 'Refresh GPS',
      icon: const Icon(Icons.refresh),
      onPressed: _loadLocation,
    );

    if (location == null) {
      return ListTile(
        leading: const Icon(Icons.location_off, color: Colors.red),
        title: const Text('GPS unavailable'),
        subtitle: Text(
          '${_locationIssueText(_locationIssue)} '
          'The SMS will say "GPS: Unavailable". Add your location in the '
          'note below.',
        ),
        trailing: refresh,
      );
    }

    return ListTile(
      leading: Icon(
        Icons.my_location,
        color: location.isLastKnown ? Colors.orange : Colors.green,
      ),
      title: Text(
        '${location.latitude.toStringAsFixed(6)}, '
        '${location.longitude.toStringAsFixed(6)}',
      ),
      subtitle: Text(
        location.isLastKnown
            ? 'Last known location. ${_locationIssueText(_locationIssue)}'
            : 'Current location, about ${location.accuracyMeters.round()} m',
      ),
      trailing: refresh,
    );
  }

  Widget _buildPreview(String? message) {
    return Container(
      key: const ValueKey('sms_update_preview'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade400),
      ),
      child: message == null
          ? const Text(
              'Enter the case ID to see the SMS preview.',
              style: TextStyle(fontStyle: FontStyle.italic),
            )
          : SelectableText(
              message,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final message = _buildMessage();
    final canOpen = message != null && _sms.isConfigured && !_opening;

    return Scaffold(
      appBar: AppBar(title: const Text('Emergency SMS update')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Send an update to the flood coordinators by SMS. This works '
              'without mobile data, but needs cellular signal.',
            ),
            const SizedBox(height: 12),
            _buildRecipientCard(),
            const SizedBox(height: 8),
            _buildCaseSection(),
            _buildGpsSection(),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('sms_update_note'),
              controller: _noteController,
              maxLength: SmsService.maxUpdateNoteLength,
              maxLines: 3,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Your update (optional)',
                hintText: 'Example: Water at chest level, 2 children with us.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'SMS preview',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            _buildPreview(message),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const ValueKey('sms_update_open_sms'),
              onPressed: canOpen ? _openSmsApp : null,
              icon: _opening
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sms_outlined),
              label: const Text('Open SMS app'),
            ),
            const SizedBox(height: 8),
            const Text(
              'You must press Send in your SMS app. SMS charges may apply. '
              'This app cannot confirm that the SMS was sent or delivered.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
