// ResQFlood | Shelter Manager | Check-in: Household (RQF-430)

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
