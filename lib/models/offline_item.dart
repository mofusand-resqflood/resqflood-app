import 'dart:convert';

enum OfflineItemType {
  sos('sos'),
  update('update'),
  roadReport('road_report'),
  recoveryReport('recovery_report');

  final String value;

  const OfflineItemType(this.value);

  static OfflineItemType fromString(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'sos':
        return OfflineItemType.sos;
      case 'update':
        return OfflineItemType.update;
      case 'road_report':
      case 'blocked_road':
        return OfflineItemType.roadReport;
      case 'recovery_report':
        return OfflineItemType.recoveryReport;
      default:
        throw ArgumentError(
          'Unsupported OfflineItemType "$raw". '
              'Expected one of: sos, update, road_report, blocked_road, recovery_report.',
        );
    }
  }
}

enum OfflineItemStatus {
  pending,
  syncing,
  synced,
  failed;

  static OfflineItemStatus fromString(String value) {
    return OfflineItemStatus.values.firstWhere(
          (status) => status.name == value,
      orElse: () => OfflineItemStatus.pending,
    );
  }
}

class OfflineItem {
  final int? id;
  final String clientId;
  final String requestType;
  final String payload;
  final OfflineItemStatus status;
  final DateTime createdAt;
  final int retryCount;
  final DateTime? nextRetryAt;
  final String? lastError;

  OfflineItem({
    this.id,
    String? clientId,
    String? requestType,
    OfflineItemType? type,
    required Object payload,
    Object? status,
    required this.createdAt,
    this.retryCount = 0,
    this.nextRetryAt,
    this.lastError,
  }) : clientId = clientId ?? '',
        requestType = requestType ?? type!.value,
        payload = payload is String ? payload : jsonEncode(payload),
        status = status is OfflineItemStatus
            ? status
            : OfflineItemStatus.fromString(status?.toString() ?? 'pending');

  OfflineItemType get type => OfflineItemType.fromString(requestType);

  String get encodedPayload => payload;

  Map<String, dynamic> get decodedPayload {
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Return an empty map for malformed or non-object payloads.
    }
    return <String, dynamic>{};
  }

  bool isReadyToSync(DateTime now) {
    if (status == OfflineItemStatus.synced ||
        status == OfflineItemStatus.syncing) {
      return false;
    }

    if (nextRetryAt == null) return true;
    return !now.isBefore(nextRetryAt!);
  }

  OfflineItem copyWith({
    int? id,
    String? clientId,
    String? requestType,
    OfflineItemType? type,
    Object? payload,
    Object? status,
    DateTime? createdAt,
    int? retryCount,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
    String? lastError,
    bool clearLastError = false,
  }) {
    return OfflineItem(
      id: id ?? this.id,
      clientId: clientId ?? this.clientId,
      requestType: requestType ?? type?.value ?? this.requestType,
      payload: payload ?? this.payload,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      retryCount: retryCount ?? this.retryCount,
      nextRetryAt: clearNextRetryAt ? null : (nextRetryAt ?? this.nextRetryAt),
      lastError: clearLastError ? null : (lastError ?? this.lastError),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'client_id': clientId,
      'request_type': requestType,
      'payload': payload,
      'status': status.name,
      'created_at': createdAt.toIso8601String(),
      'retry_count': retryCount,
      'next_retry_at': nextRetryAt?.toIso8601String(),
      'last_error': lastError,
    };
  }

  factory OfflineItem.fromMap(Map<String, dynamic> map) {
    final rawPayload = map['payload'];
    final encodedPayload = rawPayload is String
        ? rawPayload
        : jsonEncode(rawPayload ?? {});

    return OfflineItem(
      id: map['id'] as int?,
      clientId: (map['client_id'] as String?) ?? 'legacy-${map['id']}',
      requestType: map['request_type'] as String,
      payload: encodedPayload,
      status: OfflineItemStatus.fromString(
        (map['status'] as String?) ?? 'pending',
      ),
      createdAt: DateTime.parse(map['created_at'] as String),
      retryCount: (map['retry_count'] as int?) ?? 0,
      nextRetryAt: map['next_retry_at'] != null
          ? DateTime.tryParse(map['next_retry_at'] as String)
          : null,
      lastError: map['last_error'] as String?,
    );
  }
}