// ResQFlood | Shelter Manager | Check-in: Household (RQF-430)
//
// RQF-439: VulnerabilitySummary added below for the privacy-safe occupancy
// breakdown. The Check-in Household model stays unchanged.

/// A household as a Shelter Manager sees it at check-in.
///
/// It is found by an anonymous code such as `HH-8402`. The QR holds only that
/// code. The resident's name comes from the database, for approved managers
/// only. There is no phone number or account ID.
class Household {
  const Household({
    required this.code,
    required this.peopleCount,
    this.residentName = '',
    this.elderly = 0,
    this.adults = 0,
    this.children = 0,
    this.infants = 0,
    this.disabled = 0,
    this.medicalNotes = '',
    this.mobilityNotes = '',
    this.alreadyCheckedIn = false,
  });

  /// Anonymous household ID, for example `HH-8402`.
  final String code;
  final int peopleCount;

  /// Name on the resident's account, so the manager can recognise them.
  final String residentName;

  final int elderly;
  final int adults;

  /// Age 2 to 17. Infants are not included here.
  final int children;

  /// Below age 2.
  final int infants;

  /// People who need extra support. They are also counted in an age group.
  final int disabled;

  final String medicalNotes;
  final String mobilityNotes;
  final bool alreadyCheckedIn;

  bool get hasAlerts =>
      disabled > 0 || medicalNotes.isNotEmpty || mobilityNotes.isNotEmpty;

  static final RegExp _codePattern = RegExp(r'^HH-[0-9]{4,8}$');

  /// Returns the clean code, or null when [value] is not a household code.
  static String? parseCode(String? value) {
    final code = (value ?? '').trim().toUpperCase();
    return _codePattern.hasMatch(code) ? code : null;
  }

  factory Household.fromJson(Map<String, dynamic> json) {
    final code = parseCode(json['household_code'] as String?);
    if (code == null) {
      throw const FormatException('The server returned an invalid household.');
    }

    int count(String key) => (json[key] as num?)?.toInt() ?? 0;
    String text(String key) => (json[key] as String? ?? '').trim();

    return Household(
      code: code,
      peopleCount: count('people_count'),
      residentName: text('full_name'),
      elderly: count('elderly'),
      adults: count('adults'),
      children: count('children'),
      infants: count('infants'),
      disabled: count('disabled'),
      medicalNotes: text('medical_notes'),
      mobilityNotes: text('mobility_notes'),
      alreadyCheckedIn: json['already_checked_in'] == true,
    );
  }
}

/// RQF-439: aggregate counts and notes for checked-in households.
/// Contains no names, phone numbers, anonymous codes or resident IDs.
class VulnerabilitySummary {
  const VulnerabilitySummary({
    this.households = 0,
    this.elderly = 0,
    this.children = 0,
    this.infants = 0,
    this.disabled = 0,
    this.medicalNotes = const [],
    this.dietaryNotes = const [],
  });

  final int households;
  final int elderly;
  final int children;
  final int infants;
  final int disabled;
  final List<String> medicalNotes;
  final List<String> dietaryNotes;

  static const VulnerabilitySummary empty = VulnerabilitySummary();

  bool get isEmpty =>
      households == 0 &&
          elderly == 0 &&
          children == 0 &&
          infants == 0 &&
          disabled == 0 &&
          medicalNotes.isEmpty &&
          dietaryNotes.isEmpty;

  int get totalVulnerable => elderly + children + infants + disabled;

  static List<String> _readList(Object? raw) {
    if (raw is List) {
      return raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList();
    }
    return const [];
  }

  factory VulnerabilitySummary.fromJson(Map<String, dynamic> json) {
    return VulnerabilitySummary(
      households: (json['households'] as num?)?.toInt() ?? 0,
      elderly: (json['elderly'] as num?)?.toInt() ?? 0,
      children: (json['children'] as num?)?.toInt() ?? 0,
      infants: (json['infants'] as num?)?.toInt() ?? 0,
      disabled: (json['disabled'] as num?)?.toInt() ?? 0,
      medicalNotes: _readList(json['medical_notes']),
      dietaryNotes: _readList(json['dietary_notes']),
    );
  }

  /// Fallback aggregation from safe-column rows (no names or phone numbers).
  factory VulnerabilitySummary.aggregate(List<Map<String, dynamic>> rows) {
    var elderly = 0, children = 0, infants = 0, disabled = 0, count = 0;
    final medical = <String>{};
    final dietary = <String>{};

    int readInt(Map<String, dynamic> r, List<String> keys) {
      for (final k in keys) {
        final v = r[k];
        if (v is num) return v.toInt();
        if (v is String) {
          final p = int.tryParse(v);
          if (p != null) return p;
        }
      }
      return 0;
    }

    for (final row in rows) {
      final status = (row['status']?.toString() ?? 'checked_in').trim();
      if (status.isNotEmpty && status != 'checked_in') continue;

      count++;
      elderly += readInt(row, const ['num_elderly', 'elderly']);
      children += readInt(row, const ['num_children', 'children']);
      infants += readInt(row, const ['num_infants', 'infants']);
      disabled += readInt(row, const ['num_disabled', 'disabled']);

      final med = (row['medical_notes']?.toString() ?? '').trim();
      if (med.isNotEmpty) medical.add(med);

      final die = (row['dietary_notes']?.toString() ?? '').trim();
      if (die.isNotEmpty) dietary.add(die);
    }

    return VulnerabilitySummary(
      households: count,
      elderly: elderly,
      children: children,
      infants: infants,
      disabled: disabled,
      medicalNotes: medical.toList(),
      dietaryNotes: dietary.toList(),
    );
  }
}