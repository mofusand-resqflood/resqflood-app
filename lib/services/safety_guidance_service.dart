import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/sos_request.dart';

enum VictimType {
  elderly,
  child,
  pet,
  medical;

  String label(String lang) {
    switch (this) {
      case VictimType.elderly:
        return lang == 'ms' ? 'Warga Emas' : 'Elderly';
      case VictimType.child:
        return lang == 'ms' ? 'Kanak-kanak' : 'Child';
      case VictimType.pet:
        return lang == 'ms' ? 'Haiwan Peliharaan' : 'Pet';
      case VictimType.medical:
        return lang == 'ms' ? 'Kecemasan Perubatan' : 'Medical';
    }
  }
}

enum GuidanceWaterDepth {
  ankle,
  knee,
  waist,
  chest,
  roof;

  String label(String lang) {
    switch (this) {
      case GuidanceWaterDepth.ankle:
        return lang == 'ms' ? 'Paras Buku Lali' : 'Ankle';
      case GuidanceWaterDepth.knee:
        return lang == 'ms' ? 'Paras Lutut' : 'Knee';
      case GuidanceWaterDepth.waist:
        return lang == 'ms' ? 'Paras Pinggang' : 'Waist';
      case GuidanceWaterDepth.chest:
        return lang == 'ms' ? 'Paras Dada' : 'Chest';
      case GuidanceWaterDepth.roof:
        return lang == 'ms' ? 'Paras Bumbung' : 'Roof';
    }
  }

  bool get isHighWater =>
      this == GuidanceWaterDepth.waist ||
      this == GuidanceWaterDepth.chest ||
      this == GuidanceWaterDepth.roof;

  static GuidanceWaterDepth? tryParse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final normalized = raw.trim().toLowerCase();
    for (final value in GuidanceWaterDepth.values) {
      if (value.name == normalized || normalized.contains(value.name)) {
        return value;
      }
    }
    if (normalized.contains('buku lali')) return GuidanceWaterDepth.ankle;
    if (normalized.contains('lutut')) return GuidanceWaterDepth.knee;
    if (normalized.contains('pinggang')) return GuidanceWaterDepth.waist;
    if (normalized.contains('dada')) return GuidanceWaterDepth.chest;
    if (normalized.contains('bumbung')) return GuidanceWaterDepth.roof;
    return null;
  }
}

class SafetyChecklistItem {
  const SafetyChecklistItem({
    required this.id,
    required this.category,
    required this.textEn,
    required this.textMs,
    this.isUrgent = false,
  });

  final String id;
  final String category;
  final String textEn;
  final String textMs;
  final bool isUrgent;

  String text(String lang) => lang == 'ms' ? textMs : textEn;

  Map<String, dynamic> toJson() => {
    'id': id,
    'category': category,
    'textEn': textEn,
    'textMs': textMs,
    'isUrgent': isUrgent,
  };

  factory SafetyChecklistItem.fromJson(Map<String, dynamic> json) {
    return SafetyChecklistItem(
      id: json['id']?.toString() ?? '',
      category: json['category']?.toString() ?? 'general',
      textEn: json['textEn']?.toString() ?? '',
      textMs: json['textMs']?.toString() ?? '',
      isUrgent: json['isUrgent'] == true,
    );
  }
}

class SafetyGuidancePlan {
  const SafetyGuidancePlan({
    required this.requestId,
    required this.victimTypes,
    required this.waterDepth,
    required this.items,
    required this.checkedIds,
    required this.languageCode,
  });

  final String requestId;
  final Set<VictimType> victimTypes;
  final GuidanceWaterDepth? waterDepth;
  final List<SafetyChecklistItem> items;
  final Set<String> checkedIds;
  final String languageCode;

  SafetyGuidancePlan copyWith({
    Set<VictimType>? victimTypes,
    GuidanceWaterDepth? waterDepth,
    bool clearWaterDepth = false,
    List<SafetyChecklistItem>? items,
    Set<String>? checkedIds,
    String? languageCode,
  }) {
    return SafetyGuidancePlan(
      requestId: requestId,
      victimTypes: victimTypes ?? this.victimTypes,
      waterDepth: clearWaterDepth ? null : (waterDepth ?? this.waterDepth),
      items: items ?? this.items,
      checkedIds: checkedIds ?? this.checkedIds,
      languageCode: languageCode ?? this.languageCode,
    );
  }

  Map<String, dynamic> toJson() => {
    'requestId': requestId,
    'victimTypes': victimTypes.map((e) => e.name).toList(),
    'waterDepth': waterDepth?.name,
    'items': items.map((e) => e.toJson()).toList(),
    'checkedIds': checkedIds.toList(),
    'languageCode': languageCode,
  };

  factory SafetyGuidancePlan.fromJson(Map<String, dynamic> json) {
    final rawVictims = (json['victimTypes'] as List<dynamic>? ?? const []);
    final parsedVictims = <VictimType>{};
    for (final raw in rawVictims) {
      final name = raw.toString();
      for (final v in VictimType.values) {
        if (v.name == name) {
          parsedVictims.add(v);
        }
      }
    }

    final rawItems = (json['items'] as List<dynamic>? ?? const []);
    final parsedItems = <SafetyChecklistItem>[];
    for (final raw in rawItems) {
      if (raw is Map<String, dynamic>) {
        parsedItems.add(SafetyChecklistItem.fromJson(raw));
      } else if (raw is Map) {
        parsedItems.add(
          SafetyChecklistItem.fromJson(Map<String, dynamic>.from(raw)),
        );
      }
    }

    final rawChecked = (json['checkedIds'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toSet();

    return SafetyGuidancePlan(
      requestId: json['requestId']?.toString() ?? 'default',
      victimTypes: parsedVictims,
      waterDepth: GuidanceWaterDepth.tryParse(json['waterDepth']?.toString()),
      items: parsedItems,
      checkedIds: rawChecked,
      languageCode: json['languageCode']?.toString() == 'ms' ? 'ms' : 'en',
    );
  }
}

class SafetyGuidanceService {
  SafetyGuidanceService._();

  static final SafetyGuidanceService instance = SafetyGuidanceService._();

  static const String _storagePrefix = 'resqflood_safety_guidance_v1_';

  Set<VictimType> detectVictimTypes(SosRequest? request) {
    if (request == null) return <VictimType>{};
    final detected = <VictimType>{};

    if (request.medicalEmergency) {
      detected.add(VictimType.medical);
    }

    // RQF-309: categories chosen in the SOS form are the most reliable source.
    for (final category in request.victimCategories) {
      switch (category.trim().toLowerCase()) {
        case 'elderly':
          detected.add(VictimType.elderly);
        case 'child':
          detected.add(VictimType.child);
        case 'pets':
          detected.add(VictimType.pet);
        case 'pregnant':
        case 'disabled':
          detected.add(VictimType.medical);
      }
    }

    final text = '${request.emergencyType} ${request.description}'
        .toLowerCase();

    if (_matchesAny(text, const [
      'elderly',
      'senior',
      'grandma',
      'grandpa',
      'wheelchair',
      'bedridden',
      'warga emas',
      'orang tua',
      'nenek',
      'datuk',
      'uzur',
    ])) {
      detected.add(VictimType.elderly);
    }

    if (_matchesAny(text, const [
      'child',
      'children',
      'kid',
      'kids',
      'baby',
      'infant',
      'toddler',
      'kanak-kanak',
      'kanak',
      'budak',
      'bayi',
    ])) {
      detected.add(VictimType.child);
    }

    if (_matchesAny(text, const [
      'pet',
      'pets',
      'dog',
      'cat',
      'kitten',
      'puppy',
      'animal',
      'haiwan',
      'kucing',
      'anjing',
    ])) {
      detected.add(VictimType.pet);
    }

    if (_matchesAny(text, const [
      'medical',
      'medicine',
      'insulin',
      'oxygen',
      'dialysis',
      'pregnant',
      'injury',
      'injured',
      'ubat',
      'sakit',
      'mengandung',
      'cedera',
    ])) {
      detected.add(VictimType.medical);
    }

    return detected;
  }

  GuidanceWaterDepth? detectWaterDepth(SosRequest? request) {
    if (request == null) return null;
    // RQF-312: the depth chosen in the SOS form is stored in waterDepth.
    final fromForm = GuidanceWaterDepth.tryParse(request.waterDepth);
    if (fromForm != null) return fromForm;
    final combined = '${request.emergencyType} ${request.description}';
    return GuidanceWaterDepth.tryParse(combined);
  }

  List<SafetyChecklistItem> buildChecklist({
    required Set<VictimType> victimTypes,
    GuidanceWaterDepth? waterDepth,
  }) {
    final items = <SafetyChecklistItem>[];

    if (waterDepth != null) {
      switch (waterDepth) {
        case GuidanceWaterDepth.roof:
          items.addAll(const [
            SafetyChecklistItem(
              id: 'depth_roof_signal',
              category: 'depth',
              isUrgent: true,
              textEn: 'Stay on the highest sturdy roof/attic point and wave a bright cloth or flashlight for responders.',
              textMs: 'Kekal di bahagian bumbung atau loteng yang paling tinggi dan kukuh serta lambaikan kain cerah atau lampu suluh untuk pasukan penyelamat.',
            ),
            SafetyChecklistItem(
              id: 'depth_roof_escape',
              category: 'depth',
              isUrgent: true,
              textEn: 'Avoid trapped attic spaces without roof access; keep an exit route open if water rises further.',
              textMs: 'Elakkan ruang loteng tertutup tanpa laluan ke bumbung; pastikan laluan keluar sentiasa terbuka jika air terus naik.',
            ),
          ]);
          break;
        case GuidanceWaterDepth.chest:
        case GuidanceWaterDepth.waist:
          items.addAll(const [
            SafetyChecklistItem(
              id: 'depth_high_move_up',
              category: 'depth',
              isUrgent: true,
              textEn: 'Move immediately to an upper floor or elevated structure. Do not attempt to wade through deep or fast-moving water.',
              textMs: 'Berpindah segera ke tingkat atas atau struktur yang tinggi. Jangan cuba meredah air banjir yang dalam atau berarus deras.',
            ),
            SafetyChecklistItem(
              id: 'depth_high_power',
              category: 'depth',
              isUrgent: true,
              textEn: 'Switch off the main electrical breaker only if safe and dry to reach; never touch switches while standing in water.',
              textMs: 'Tutup suis utama elektrik hanya jika selamat dan kering; jangan sentuh suis ketika berdiri di dalam air.',
            ),
          ]);
          break;
        case GuidanceWaterDepth.knee:
          items.add(
            const SafetyChecklistItem(
              id: 'depth_knee_hazards',
              category: 'depth',
              isUrgent: true,
              textEn: 'Knee-deep water can hide open drains, sharp debris, and strong currents. Stay indoors on elevated surfaces.',
              textMs: 'Air separas lutut boleh menyembunyikan longkang terbuka, serpihan tajam, dan arus deras. Kekal di dalam rumah di tempat tinggi.',
            ),
          );
          break;
        case GuidanceWaterDepth.ankle:
          items.add(
            const SafetyChecklistItem(
              id: 'depth_ankle_prep',
              category: 'depth',
              textEn: 'Move essential items, IC/documents, and chargers above floor level in case water continues rising.',
              textMs: 'Alihkan barang penting, kad pengenalan/dokumen, dan pengecas ke tempat lebih tinggi sekiranya air terus naik.',
            ),
          );
          break;
      }
    }

    if (victimTypes.contains(VictimType.elderly)) {
      items.addAll(const [
        SafetyChecklistItem(
          id: 'victim_elderly_meds',
          category: 'elderly',
          isUrgent: true,
          textEn: 'Keep elderly family members seated in a warm, dry, elevated area with daily medications, spectacles, and mobility aids within reach.',
          textMs: 'Pastikan warga emas duduk di kawasan tinggi yang kering dan selesa bersama ubat harian, cermin mata, dan alat bantuan berjalan.',
        ),
        SafetyChecklistItem(
          id: 'victim_elderly_id',
          category: 'elderly',
          textEn: 'Place IC, medical card, and emergency contact details in a waterproof bag attached to the elderly person.',
          textMs: 'Simpan kad pengenalan, kad perubatan, dan nombor kecemasan di dalam beg kalis air bersama warga emas.',
        ),
      ]);
    }

    if (victimTypes.contains(VictimType.child)) {
      items.addAll(const [
        SafetyChecklistItem(
          id: 'victim_child_supervision',
          category: 'child',
          isUrgent: true,
          textEn: 'Keep children within arm reach at all times and away from windows, balconies, and floodwater.',
          textMs: 'Sentiasa awasi kanak-kanak dalam jarak capaian tangan dan jauhkan mereka daripada tingkap, balkoni, serta air banjir.',
        ),
        SafetyChecklistItem(
          id: 'victim_child_essentials',
          category: 'child',
          textEn: 'Pack clean drinking water, baby formula/snacks, dry clothes, and a comfort item in a grab-and-go bag.',
          textMs: 'Sediakan air minuman bersih, susu/makanan ringan kanak-kanak, pakaian kering, dan barang kesayangan di dalam beg kecemasan.',
        ),
      ]);
    }

    if (victimTypes.contains(VictimType.pet)) {
      items.addAll(const [
        SafetyChecklistItem(
          id: 'victim_pet_carrier',
          category: 'pet',
          textEn: 'Bring pets indoors to an elevated room; keep a carrier, leash, or harness ready so they do not bolt during rescue.',
          textMs: 'Bawa haiwan peliharaan masuk ke bilik yang tinggi; sediakan sangkar mudah alih atau tali pengikat supaya tidak terlepas semasa penyelamatan.',
        ),
        SafetyChecklistItem(
          id: 'victim_pet_water',
          category: 'pet',
          textEn: 'Keep pets away from contaminated floodwater and prepare a small bag of pet food and clean water.',
          textMs: 'Jauhkan haiwan peliharaan daripada air banjir yang tercemar dan sediakan sedikit makanan serta air bersih untuknya.',
        ),
      ]);
    }

    if (victimTypes.contains(VictimType.medical)) {
      items.addAll(const [
        SafetyChecklistItem(
          id: 'victim_medical_kit',
          category: 'medical',
          isUrgent: true,
          textEn: 'Keep critical medical supplies (inhalers, insulin, bandages, medical records) dry and ready to hand to paramedics.',
          textMs: 'Simpan bekalan perubatan penting (inhaler, insulin, pembalut luka, rekod perubatan) dalam keadaan kering untuk diserahkan kepada pasukan perubatan.',
        ),
      ]);
    }

    items.addAll(const [
      SafetyChecklistItem(
        id: 'core_phone_battery',
        category: 'general',
        textEn: 'Keep your phone on low-power mode and line open for calls or updates from the rescue team.',
        textMs: 'Aktifkan mod jimat bateri telefon dan pastikan talian sedia menerima panggilan atau maklumat daripada pasukan penyelamat.',
      ),
      SafetyChecklistItem(
        id: 'core_avoid_water',
        category: 'general',
        textEn: 'Avoid walking, swimming, or driving through floodwater—just 15 cm of moving water can knock you down.',
        textMs: 'Elakkan berjalan, berenang, atau memandu meredah air banjir—air bergerak sedalam 15 cm sudah cukup untuk menghanyutkan anda.',
      ),
      SafetyChecklistItem(
        id: 'core_electrical',
        category: 'general',
        textEn: 'Stay away from fallen power lines, submerged sockets, and wet electrical appliances.',
        textMs: 'Jauhi talian elektrik yang tumbang, soket yang tenggelam, dan peralatan elektrik yang basah.',
      ),
      SafetyChecklistItem(
        id: 'core_responders',
        category: 'general',
        textEn: 'Keep household members together and follow instructions from official emergency responders (JPAM, BOMBA, PDRM).',
        textMs: 'Pastikan ahli keluarga sentiasa berkumpul bersama dan patuhi arahan pasukan penyelamat rasmi (APM, BOMBA, PDRM).',
      ),
    ]);

    return items;
  }

  Future<SafetyGuidancePlan> loadOrCreatePlan({
    SosRequest? request,
    String? preferredLanguage,
  }) async {
    final requestId = request?.id ?? 'active_sos_default';
    final prefs = await SharedPreferences.getInstance();
    final key = '$_storagePrefix$requestId';
    final raw = prefs.getString(key);

    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final existing = SafetyGuidancePlan.fromJson(decoded);
          if (existing.items.isNotEmpty) {
            return existing;
          }
        }
      } catch (_) {}
    }

    final detectedVictims = detectVictimTypes(request);
    final detectedDepth = detectWaterDepth(request);
    final items = buildChecklist(
      victimTypes: detectedVictims,
      waterDepth: detectedDepth,
    );

    final plan = SafetyGuidancePlan(
      requestId: requestId,
      victimTypes: detectedVictims,
      waterDepth: detectedDepth,
      items: items,
      checkedIds: const <String>{},
      languageCode: preferredLanguage == 'ms' ? 'ms' : 'en',
    );

    await savePlan(plan);
    return plan;
  }

  Future<SafetyGuidancePlan> updateSituation(
    SafetyGuidancePlan current, {
    Set<VictimType>? victimTypes,
    GuidanceWaterDepth? waterDepth,
    bool clearWaterDepth = false,
  }) async {
    final nextVictims = victimTypes ?? current.victimTypes;
    final nextDepth = clearWaterDepth
        ? null
        : (waterDepth ?? current.waterDepth);
    final nextItems = buildChecklist(
      victimTypes: nextVictims,
      waterDepth: nextDepth,
    );
    final validIds = nextItems.map((e) => e.id).toSet();
    final preservedChecked = current.checkedIds.intersection(validIds);

    final updated = current.copyWith(
      victimTypes: nextVictims,
      waterDepth: nextDepth,
      clearWaterDepth: clearWaterDepth,
      items: nextItems,
      checkedIds: preservedChecked,
    );
    await savePlan(updated);
    return updated;
  }

  Future<SafetyGuidancePlan> toggleItem(
    SafetyGuidancePlan current,
    String itemId,
  ) async {
    final nextChecked = Set<String>.from(current.checkedIds);
    if (nextChecked.contains(itemId)) {
      nextChecked.remove(itemId);
    } else {
      nextChecked.add(itemId);
    }
    final updated = current.copyWith(checkedIds: nextChecked);
    await savePlan(updated);
    return updated;
  }

  Future<SafetyGuidancePlan> setLanguage(
    SafetyGuidancePlan current,
    String languageCode,
  ) async {
    final normalized = languageCode == 'ms' ? 'ms' : 'en';
    final updated = current.copyWith(languageCode: normalized);
    await savePlan(updated);
    return updated;
  }

  Future<void> savePlan(SafetyGuidancePlan plan) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_storagePrefix${plan.requestId}',
      jsonEncode(plan.toJson()),
    );
  }

  bool _matchesAny(String text, List<String> keywords) {
    // Whole words only, so 'cat' does not match 'location' and 'pet' does
    // not match 'carpet'.
    for (final keyword in keywords) {
      final pattern = RegExp('(^|[^a-z])${RegExp.escape(keyword)}(\$|[^a-z])');
      if (pattern.hasMatch(text)) return true;
    }
    return false;
  }
}
