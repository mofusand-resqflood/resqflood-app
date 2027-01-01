/// RQF-334: one emergency contact saved by a resident.
///
/// Stored in the Supabase table `public.emergency_contacts` and cached on
/// the phone so the list can still be shown when the network is down.
class EmergencyContact {
  /// Database ID. It is `null` for a contact that has not been saved yet.
  final String? id;

  /// Owner of the contact (the signed-in resident's auth user ID).
  final String residentId;

  final String name;

  /// Phone number with spaces and dashes removed, e.g. `0123456789` or
  /// `+60123456789`.
  final String phone;

  /// For example: Spouse, Parent, Neighbour. May be empty.
  final String relationship;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  static const int maxNameLength = 80;
  static const int maxRelationshipLength = 40;

  /// Suggestions shown in the form. The resident can also type their own.
  static const List<String> relationshipSuggestions = [
    'Spouse',
    'Parent',
    'Child',
    'Sibling',
    'Relative',
    'Friend',
    'Neighbour',
  ];

  const EmergencyContact({
    this.id,
    required this.residentId,
    required this.name,
    required this.phone,
    this.relationship = '',
    this.createdAt,
    this.updatedAt,
  });

  bool get isSaved => id != null;

  EmergencyContact copyWith({
    String? id,
    String? residentId,
    String? name,
    String? phone,
    String? relationship,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return EmergencyContact(
      id: id ?? this.id,
      residentId: residentId ?? this.residentId,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      relationship: relationship ?? this.relationship,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // ---------------------------------------------------------------------
  // Validation (used by the form and before saving).
  // ---------------------------------------------------------------------

  /// Removes spaces, dashes, dots and brackets. Keeps a leading `+`.
  static String normalizePhone(String input) {
    final trimmed = input.trim();
    final hasPlus = trimmed.startsWith('+');
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    return hasPlus ? '+$digits' : digits;
  }

  /// Returns an error message, or `null` when the name is valid.
  static String? validateName(String? input) {
    final value = (input ?? '').trim();
    if (value.isEmpty) return 'Please enter a name.';
    if (value.length > maxNameLength) {
      return 'Name must be $maxNameLength characters or fewer.';
    }
    return null;
  }

  /// Returns an error message, or `null` when the phone number is valid.
  ///
  /// Accepts 7 to 15 digits with an optional leading `+`, so mobile and
  /// landline numbers both work. Spaces and dashes are allowed while typing.
  static String? validatePhone(String? input) {
    final raw = (input ?? '').trim();
    if (raw.isEmpty) return 'Please enter a phone number.';
    if (!RegExp(r'^\+?[0-9 ()\-.]+$').hasMatch(raw)) {
      return 'Use numbers only, for example 012-345 6789.';
    }
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 7 || digits.length > 15) {
      return 'Phone number must have 7 to 15 digits.';
    }
    return null;
  }

  /// Returns an error message, or `null` when the relationship is valid.
  static String? validateRelationship(String? input) {
    final value = (input ?? '').trim();
    if (value.length > maxRelationshipLength) {
      return 'Relationship must be $maxRelationshipLength characters or fewer.';
    }
    return null;
  }

  // ---------------------------------------------------------------------
  // JSON.
  // ---------------------------------------------------------------------

  /// Columns the app is allowed to write. `id`, `created_at` and
  /// `updated_at` are set by the database.
  Map<String, dynamic> toWriteJson() {
    return {
      'name': name.trim(),
      'phone': normalizePhone(phone),
      'relationship': relationship.trim(),
    };
  }

  /// Insert payload. `resident_id` must equal the signed-in user (RLS).
  Map<String, dynamic> toInsertJson() {
    return {'resident_id': residentId, ...toWriteJson()};
  }

  /// Full JSON, used for the local cache.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'resident_id': residentId,
      'name': name,
      'phone': phone,
      'relationship': relationship,
      'created_at': createdAt?.toUtc().toIso8601String(),
      'updated_at': updatedAt?.toUtc().toIso8601String(),
    };
  }

  factory EmergencyContact.fromJson(Map<String, dynamic> json) {
    return EmergencyContact(
      id: json['id'] as String?,
      residentId: json['resident_id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      relationship: json['relationship'] as String? ?? '',
      createdAt: _parseDate(json['created_at']),
      updatedAt: _parseDate(json['updated_at']),
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }

  @override
  bool operator ==(Object other) {
    return other is EmergencyContact &&
        other.id == id &&
        other.residentId == residentId &&
        other.name == name &&
        other.phone == phone &&
        other.relationship == relationship;
  }

  @override
  int get hashCode => Object.hash(id, residentId, name, phone, relationship);

  @override
  String toString() =>
      'EmergencyContact(id: $id, name: $name, relationship: $relationship)';
}
