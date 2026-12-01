import 'package:url_launcher/url_launcher.dart';

class SmsService {
  SmsService({
    this.recipient = const String.fromEnvironment('RESCUE_SMS_NUMBER'),
  });

  final String recipient;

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
}
