class OrgProfile {
  final String id;
  final String name;
  final String contactEmail;
  final String phone;
  final String registrationNumber;
  final String recognitionStatus; // 'nadma_verified', 'active_field_pass', 'pending'
  final DateTime? recognitionExpiresAt;
  final List<String> authorisedZones;
  final List<String> capabilities;
  final List<String> equipment;

  const OrgProfile({
    required this.id,
    required this.name,
    this.contactEmail = '',
    this.phone = '',
    this.registrationNumber = '',
    this.recognitionStatus = 'active_field_pass',
    this.recognitionExpiresAt,
    this.authorisedZones = const [],
    this.capabilities = const [],
    this.equipment = const [],
  });

  bool get isNadmaVerified => recognitionStatus == 'nadma_verified';
  bool get isActiveFieldPass => recognitionStatus == 'active_field_pass';

  String get recognitionLabel {
    switch (recognitionStatus) {
      case 'nadma_verified':
        return 'NADMA Verified';
      case 'active_field_pass':
        return 'Active Field Pass';
      default:
        return 'Pending Recognition';
    }
  }

  factory OrgProfile.fromJson(Map<String, dynamic> json) {
    List<String> readArray(dynamic raw) {
      if (raw is List) {
        return raw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
      }
      if (raw is String && raw.trim().isNotEmpty) {
        // Postgres text[] may come as a string like "{a,b}"
        final trimmed = raw.trim();
        if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
          return trimmed
              .substring(1, trimmed.length - 1)
              .split(',')
              .map((e) => e.replaceAll('"', '').trim())
              .where((e) => e.isNotEmpty)
              .toList();
        }
        return trimmed.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      }
      return const [];
    }

    final rawExpires = json['recognition_expires_at'];
    return OrgProfile(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Unknown Organisation',
      contactEmail: json['contact_email']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      registrationNumber: json['registration_number']?.toString() ?? '',
      recognitionStatus: json['recognition_status']?.toString() ?? 'active_field_pass',
      recognitionExpiresAt: rawExpires != null
          ? DateTime.tryParse(rawExpires.toString())?.toLocal()
          : null,
      authorisedZones: readArray(json['authorised_zones']),
      capabilities: readArray(json['capabilities']),
      equipment: readArray(json['equipment']),
    );
  }
}