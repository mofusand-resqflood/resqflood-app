class EmergencyHelpline {
  final String id;
  final String category;
  final String agencyEn;
  final String agencyBm;
  final String serviceEn;
  final String serviceBm;
  final String phone;
  final String dialNumber;
  final String alternate;
  final String notesEn;
  final String notesBm;

  const EmergencyHelpline({
    required this.id,
    required this.category,
    required this.agencyEn,
    required this.agencyBm,
    required this.serviceEn,
    required this.serviceBm,
    required this.phone,
    required this.dialNumber,
    required this.alternate,
    required this.notesEn,
    required this.notesBm,
  });

  factory EmergencyHelpline.fromJson(Map<String, dynamic> json) {
    return EmergencyHelpline(
      id: json['id']?.toString() ?? '',
      category: json['category']?.toString() ?? 'other',
      agencyEn: json['agency_en']?.toString() ?? '',
      agencyBm: json['agency_bm']?.toString() ?? '',
      serviceEn: json['service_en']?.toString() ?? '',
      serviceBm: json['service_bm']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      dialNumber:
          json['dial_number']?.toString() ?? json['phone']?.toString() ?? '',
      alternate: json['alternate']?.toString() ?? '',
      notesEn: json['notes_en']?.toString() ?? '',
      notesBm: json['notes_bm']?.toString() ?? '',
    );
  }

  String agency(bool isMalay) =>
      isMalay && agencyBm.isNotEmpty ? agencyBm : agencyEn;
  String service(bool isMalay) =>
      isMalay && serviceBm.isNotEmpty ? serviceBm : serviceEn;
  String notes(bool isMalay) =>
      isMalay && notesBm.isNotEmpty ? notesBm : notesEn;
}
