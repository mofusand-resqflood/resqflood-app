// ResQFlood | Shelter Manager | Needs
import '../models/aid_pledge.dart';
import '../models/area_need.dart';

/// Provides prioritized flood-relief area needs for Shelter Managers (RQF-427).
class NeedsService {
  const NeedsService();

  static const AreaNeed topUrgentNeed = AreaNeed(
    id: 'need-shah-alam-water',
    targetArea: 'Shah Alam, Selangor',
    destinationPps: 'SMK Shah Alam Shelter',
    aidType: 'Bottled Water (1.5L)',
    category: 'Food & Water',
    quantityNeeded: 300,
    unit: 'cartons',
    urgency: 'Critical',
    evacueeCount: 420,
    accessAdvisory: '0.4m standing water on access road — 4WD advised',
    recommendedConvoyRequirements: [
      AidPledge.convoy4wdHighClearance,
      AidPledge.convoyWaterproofWrap,
    ],
    notes: 'Urgent clean drinking water replenishment for 420 evacuees.',
  );

  List<AreaNeed> getAreaNeeds() {
    return const [
      topUrgentNeed,
      AreaNeed(
        id: 'need-klang-hygiene',
        targetArea: 'Klang, Selangor',
        destinationPps: 'Dewan Klang',
        aidType: 'Family Hygiene & Sanitary Kits',
        category: 'Hygiene',
        quantityNeeded: 120,
        unit: 'kits',
        urgency: 'High',
        evacueeCount: 280,
        accessAdvisory: 'Heavy rain; waterproof pallet wrapping required',
        recommendedConvoyRequirements: [
          AidPledge.convoyWaterproofWrap,
        ],
        notes: 'Includes soap, toothbrushes, sanitary pads, and wet wipes.',
      ),
      AreaNeed(
        id: 'need-pj-baby',
        targetArea: 'Petaling Jaya, Selangor',
        destinationPps: 'PJ Community Hall',
        aidType: 'Infant Formula & Diapers',
        category: 'Baby & Elderly Care',
        quantityNeeded: 80,
        unit: 'boxes',
        urgency: 'High',
        evacueeCount: 165,
        accessAdvisory: 'Clear main route via Federal Highway',
        recommendedConvoyRequirements: [
          AidPledge.convoyWaterproofWrap,
        ],
        notes: '35 infants and toddlers currently sheltered at hall.',
      ),
      AreaNeed(
        id: 'need-kota-tinggi-bedding',
        targetArea: 'Kota Tinggi, Johor',
        destinationPps: 'Dewan Jubli Intan Kota Tinggi',
        aidType: 'Thermal Blankets & Sleeping Mats',
        category: 'Bedding & Shelter',
        quantityNeeded: 200,
        unit: 'pcs',
        urgency: 'Moderate',
        evacueeCount: 310,
        accessAdvisory: 'Low-lying bridge approach — high-clearance vehicle needed',
        recommendedConvoyRequirements: [
          AidPledge.convoy4wdHighClearance,
          AidPledge.convoyWaterproofWrap,
        ],
        notes: 'Overnight arrivals expected from Sungai Johor basin.',
      ),
    ];
  }
}