// ResQFlood | First Responder | Header
// RQF-361: Responder panic alert.

/// Status values stored in `public.panic_alerts.status`.
enum PanicAlertStatus {
  open('open'),
  acknowledged('acknowledged'),
  resolved('resolved'),
  cancelled('cancelled');

  const PanicAlertStatus(this.value);

  final String value;

  static PanicAlertStatus fromValue(Object? value) {
    for (final status in PanicAlertStatus.values) {
      if (status.value == value) return status;
    }
    return PanicAlertStatus.open;
  }
}

/// One panic alert row, as other members of the station see it.
///
/// `station_id`, `member_name`, `member_code` and `member_role` are filled
/// by the database from the sender's profile, so a client cannot fake them.
class PanicAlert {
  const PanicAlert({
    required this.id,
    required this.clientId,
    required this.createdBy,
    required this.status,
    required this.triggeredAt,
    this.stationId,
    this.memberName = '',
    this.memberCode,
    this.memberRole,
    this.latitude,
    this.longitude,
    this.accuracyMeters,
    this.isLastKnownLocation = false,
    this.cancelledAt,
  });

  final String id;
  final String clientId;
  final String createdBy;
  final String? stationId;
  final String memberName;
  final String? memberCode;
  final String? memberRole;
  final double? latitude;
  final double? longitude;
  final double? accuracyMeters;
  final bool isLastKnownLocation;
  final PanicAlertStatus status;
  final DateTime triggeredAt;
  final DateTime? cancelledAt;

  bool get hasLocation => latitude != null && longitude != null;

  bool get isActive =>
      status == PanicAlertStatus.open ||
      status == PanicAlertStatus.acknowledged;

  /// Name shown in the feed. Falls back to the member code.
  String get displayName {
    if (memberName.trim().isNotEmpty) return memberName.trim();
    if ((memberCode ?? '').trim().isNotEmpty) return memberCode!.trim();
    return 'Responder';
  }

  factory PanicAlert.fromJson(Map<String, dynamic> json) {
    return PanicAlert(
      id: json['id'].toString(),
      clientId: (json['client_id'] ?? '').toString(),
      createdBy: (json['created_by'] ?? '').toString(),
      stationId: json['station_id']?.toString(),
      memberName: (json['member_name'] ?? '').toString(),
      memberCode: json['member_code']?.toString(),
      memberRole: json['member_role']?.toString(),
      latitude: _toDouble(json['latitude']),
      longitude: _toDouble(json['longitude']),
      accuracyMeters: _toDouble(json['accuracy_m']),
      isLastKnownLocation: json['location_is_last_known'] == true,
      status: PanicAlertStatus.fromValue(json['status']),
      triggeredAt:
          _toDate(json['triggered_at']) ??
          _toDate(json['created_at']) ??
          DateTime.now().toUtc(),
      cancelledAt: _toDate(json['cancelled_at']),
    );
  }

  static double? _toDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  static DateTime? _toDate(Object? value) {
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value);
    }
    return null;
  }
}
