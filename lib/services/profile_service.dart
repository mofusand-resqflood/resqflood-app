import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/household_profile.dart';
import '../models/resident_profile.dart';
import 'phone_auth_service.dart';
import 'settings_service.dart';

/// Why a profile field is not valid (RQF-333).
///
/// The screen turns each value into a message in the selected language.
enum ProfileFieldError {
  nameRequired,
  nameLength,
  phoneInvalid,
  addressRequired,
  addressLength,
  languageInvalid,
  notesTooLong,
  householdEmpty,
}

class ProfileService {
  final SupabaseClient _supabase = Supabase.instance.client;

  static const int nameMinLength = 2;
  static const int nameMaxLength = 100;
  static const int addressMinLength = 5;
  static const int addressMaxLength = 300;
  static const int notesMaxLength = 500;

  // ---------------------------------------------------------------------
  // Validation (RQF-333). Static so it can be unit tested without Supabase.
  // ---------------------------------------------------------------------

  static ProfileFieldError? validateFullName(String? value) {
    final name = (value ?? '').trim();
    if (name.isEmpty) return ProfileFieldError.nameRequired;
    if (name.length < nameMinLength || name.length > nameMaxLength) {
      return ProfileFieldError.nameLength;
    }
    return null;
  }

  /// Uses the same Malaysian mobile number rule as sign-up.
  static ProfileFieldError? validatePhone(String? value) {
    return PhoneAuthService().validateMalaysianPhone(value) == null
        ? null
        : ProfileFieldError.phoneInvalid;
  }

  static ProfileFieldError? validateAddress(String? value) {
    final address = (value ?? '').trim();
    if (address.isEmpty) return ProfileFieldError.addressRequired;
    if (address.length < addressMinLength ||
        address.length > addressMaxLength) {
      return ProfileFieldError.addressLength;
    }
    return null;
  }

  static ProfileFieldError? validateLanguageCode(String? value) {
    return SettingsService.isSupportedLanguage(value)
        ? null
        : ProfileFieldError.languageInvalid;
  }

  /// Checks household counts and note lengths before saving.
  static ProfileFieldError? validateHousehold(HouseholdProfile household) {
    final total =
        household.adults +
        household.elderly +
        household.children +
        household.disabled;
    if (total < 1) return ProfileFieldError.householdEmpty;

    if (household.medicalNotes.trim().length > notesMaxLength ||
        household.mobilityNotes.trim().length > notesMaxLength) {
      return ProfileFieldError.notesTooLong;
    }
    return null;
  }

  /// Number of people in the household, used by the SOS form.
  ///
  /// Adults, elderly and children are age groups that cover everyone, so
  /// they are added up. "Disabled" can overlap with those groups, so it is
  /// only used when no age group has been filled in.
  static int householdPeopleCount(HouseholdProfile household) {
    final byAge = household.adults + household.elderly + household.children;
    return byAge > 0 ? byAge : household.disabled;
  }

  /// Phone number in the same +60 format that sign-up stores.
  static String formatPhone(String value) =>
      PhoneAuthService().formatMalaysianPhone(value.trim());

  // ---------------------------------------------------------------------
  // Supabase
  // ---------------------------------------------------------------------

  // Save the household profile belonging to a resident.
  Future<void> saveResidentProfile(ResidentProfile profile) async {
    final user = _supabase.auth.currentUser;

    if (user == null) {
      throw Exception('Please sign in before saving your profile.');
    }

    if (profile.id != user.id) {
      throw Exception('The profile does not belong to the signed-in user.');
    }

    final updated = await _supabase
        .from('profiles')
        .update(profile.householdProfile.toJson())
        .eq('id', user.id)
        .select('id');

    if (updated.isEmpty) {
      throw Exception('No profile found for this account.');
    }
  }

  /// Save name, phone, address and language to the signed-in resident's
  /// profiles row (RQF-333). Values are validated again before saving.
  Future<void> saveBasicInfo({
    required String fullName,
    required String phone,
    required String address,
    required String languageCode,
  }) async {
    final user = _supabase.auth.currentUser;

    if (user == null) {
      throw Exception('Please sign in before saving your profile.');
    }

    final error =
        validateFullName(fullName) ??
        validatePhone(phone) ??
        validateAddress(address) ??
        validateLanguageCode(languageCode);
    if (error != null) {
      throw ArgumentError('Invalid profile field: ${error.name}');
    }

    final updated = await _supabase
        .from('profiles')
        .update({
          'full_name': fullName.trim(),
          'phone': formatPhone(phone),
          'address': address.trim(),
          'language_code': languageCode.trim(),
        })
        .eq('id', user.id)
        .select('id');

    if (updated.isEmpty) {
      throw Exception('No profile found for this account.');
    }
  }

  // Load the profile belonging to the signed-in resident.
  Future<ResidentProfile?> loadResidentProfile() async {
    final user = _supabase.auth.currentUser;

    if (user == null) {
      throw Exception('Please sign in before loading your profile.');
    }

    final data = await _supabase
        .from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle();

    if (data == null) {
      return null;
    }

    return ResidentProfile(
      id: user.id,
      householdProfile: HouseholdProfile.fromJson(data),
      fullName: data['full_name'] as String? ?? '',
      phone: data['phone'] as String? ?? user.phone ?? '',
      address: data['address'] as String? ?? '',
      languageCode: SettingsService.normalizeLanguageCode(
        data['language_code'] as String?,
      ),
    );
  }
}
