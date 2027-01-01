import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens the phone's SMS app with a pre-filled message.
///
/// The app never sends an SMS by itself: the resident must press Send in
/// their own SMS app.
typedef SmsLauncher = Future<bool> Function(Uri uri);

class SmsService {
  SmsService({
    this.recipient = const String.fromEnvironment(
      'RESCUE_SMS_NUMBER',
      defaultValue: coordinatorNumberFromConfig,
    ),
    this.launcher,
  });

  /// RQF-331: an SmsService addressed to the coordinator number from app
  /// config. Pass [number] only in tests.
  factory SmsService.coordinator({String? number, SmsLauncher? launcher}) {
    return SmsService(
      recipient: number ?? coordinatorNumberFromConfig,
      launcher: launcher,
    );
  }

  /// RQF-331: coordinator SMS number, stored in app config.
  ///
  /// It is read at build time from COORDINATOR_SMS_NUMBER in the
  /// git-ignored .env.json (passed by run_resqflood.ps1 as a
  /// --dart-define). It is never hard-coded in the app source.
  static const String coordinatorNumberFromConfig = String.fromEnvironment(
    'COORDINATOR_SMS_NUMBER',
  );

  /// RQF-331: longest resident note kept in the coordinator SMS.
  static const int maxUpdateNoteLength = 200;

  final String recipient;

  /// Optional override, used by tests. Defaults to url_launcher.
  final SmsLauncher? launcher;

  bool get isConfigured {
    return RegExp(r'^\+?[0-9]{3,20}$').hasMatch(recipient);
  }

  String buildTemplate({
    required String caseId,
    required int people,
    required String location,
    double? latitude,
    double? longitude,
  }) {
    if (people < 1) {
      throw ArgumentError('People count must be positive.');
    }

    final safeLocation = location.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();

    final shortenedLocation = String.fromCharCodes(
      safeLocation.runes.take(160),
    );

    final gps = latitude != null && longitude != null
        ? '${latitude.toStringAsFixed(6)},'
              '${longitude.toStringAsFixed(6)}'
        : 'Unavailable';

    return [
      'RESQFLOOD SOS',
      'Case: $caseId',
      'People: $people',
      'GPS: $gps',
      'Location: $shortenedLocation',
      'Please coordinate using this case ID.',
    ].join('\n');
  }

  /// RQF-331: SMS template for an emergency update to the coordinators.
  ///
  /// Always contains the case ID and a GPS line. When GPS is missing the
  /// line says "Unavailable" so the coordinator knows it was not left out
  /// by mistake.
  String buildCoordinatorUpdate({
    required String caseId,
    required DateTime sentAt,
    double? latitude,
    double? longitude,
    double? accuracyMeters,
    bool isLastKnown = false,
    String note = '',
  }) {
    final safeCaseId = _singleLine(caseId);

    if (safeCaseId.isEmpty) {
      throw ArgumentError('Case ID is required.');
    }

    final hasGps = latitude != null && longitude != null;

    final lines = <String>['RESQFLOOD EMERGENCY UPDATE', 'Case: $safeCaseId'];

    if (hasGps) {
      final coordinates =
          '${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)}';

      final details = <String>[
        if (accuracyMeters != null && accuracyMeters > 0)
          '+/-${accuracyMeters.round()}m',
        if (isLastKnown) 'last known',
      ];

      lines.add(
        details.isEmpty
            ? 'GPS: $coordinates'
            : 'GPS: $coordinates (${details.join(', ')})',
      );
      lines.add('Map: https://maps.google.com/?q=$coordinates');
    } else {
      lines.add('GPS: Unavailable');
    }

    final safeNote = String.fromCharCodes(
      _singleLine(note).runes.take(maxUpdateNoteLength),
    );

    lines.add(
      'Update: ${safeNote.isEmpty ? 'Resident needs help. Please call back.' : safeNote}',
    );
    lines.add(
      'Time: ${DateFormat('d MMM yyyy, h:mm a').format(sentAt.toLocal())}',
    );

    return lines.join('\n');
  }

  /// RQF-331: the sms: link that opens the SMS app addressed to
  /// [recipient] with [body] pre-filled.
  Uri buildSmsUri(String body) {
    // Explicit encoding avoids converting spaces to "+" in non-HTTP URIs.
    return Uri.parse('sms:$recipient?body=${Uri.encodeComponent(body)}');
  }

  /// RQF-331: opens the SMS app addressed to the coordinator number.
  ///
  /// Throws [StateError] when no valid number is configured or when the
  /// phone has no SMS app.
  Future<void> openCoordinatorComposer(String body) async {
    if (!isConfigured) {
      throw StateError('No coordinator SMS number is configured.');
    }

    final uri = buildSmsUri(body);

    final launch =
        launcher ??
        (Uri value) => launchUrl(value, mode: LaunchMode.externalApplication);

    final opened = await launch(uri);

    if (!opened) {
      throw StateError('This device could not open an SMS application.');
    }
  }

  Future<void> openComposer({
    required String caseId,
    required int people,
    required String location,
    double? latitude,
    double? longitude,
  }) async {
    if (!isConfigured) {
      throw StateError('No approved rescue SMS recipient is configured.');
    }

    final body = buildTemplate(
      caseId: caseId,
      people: people,
      location: location,
      latitude: latitude,
      longitude: longitude,
    );

    // Explicit encoding avoids converting spaces to "+" in non-HTTP URIs.
    final uri = Uri.parse('sms:$recipient?body=${Uri.encodeComponent(body)}');

    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);

    if (!opened) {
      throw StateError('This device could not open an SMS application.');
    }
  }

  static String _singleLine(String value) {
    return value.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
  }
}
