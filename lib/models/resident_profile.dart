import 'household_profile.dart';

class ResidentProfile {
  final String id;
  final HouseholdProfile householdProfile;

  // Basic information (RQF-333). Optional so existing callers that only
  // save the household profile keep working without changes.
  final String fullName;
  final String phone;
  final String address;
  final String languageCode;

  const ResidentProfile({
    required this.id,
    required this.householdProfile,
    this.fullName = '',
    this.phone = '',
    this.address = '',
    this.languageCode = 'en',
  });
}
