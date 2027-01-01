import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/household_profile.dart';
import '../../../models/resident_profile.dart';
import '../../../services/profile_service.dart';
import '../auth/widgets/household_profile_form.dart';

/// Edit household counts, medical notes and mobility notes (RQF-333).
///
/// Reuses [HouseholdProfileForm] from sign-up and saves to the signed-in
/// resident's `profiles` row. Pops with `true` after a successful save so the
/// profile screen can reload.
class HouseholdEditScreen extends StatefulWidget {
  const HouseholdEditScreen({super.key});

  @override
  State<HouseholdEditScreen> createState() => _HouseholdEditScreenState();
}

class _HouseholdEditScreenState extends State<HouseholdEditScreen> {
  ProfileService? _profileService;

  HouseholdProfile _household = const HouseholdProfile();
  ResidentProfile? _loadedProfile;

  bool _isLoading = true;
  bool _isSaving = false;
  bool _loadFailed = false;
  String? _validationMessage;

  ProfileService get _service => _profileService ??= ProfileService();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _loadFailed = false;
    });

    try {
      final profile = await _service.loadResidentProfile();
      if (!mounted) return;

      setState(() {
        _loadedProfile = profile;
        _household = profile?.householdProfile ?? const HouseholdProfile();
        _loadFailed = profile == null;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadFailed = true;
        _isLoading = false;
      });
    }
  }

  String _errorText(AppLocalizations t, ProfileFieldError error) {
    switch (error) {
      case ProfileFieldError.householdEmpty:
        return t.validationHouseholdEmpty;
      case ProfileFieldError.notesTooLong:
        return t.validationNotesTooLong;
      default:
        return t.profileFixErrors;
    }
  }

  void _onChanged(HouseholdProfile household) {
    setState(() {
      _household = household;
      if (_validationMessage != null &&
          ProfileService.validateHousehold(household) == null) {
        _validationMessage = null;
      }
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    final t = AppLocalizations.of(context)!;
    FocusScope.of(context).unfocus();

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      _showMessage(t.signInRequired);
      return;
    }

    final error = ProfileService.validateHousehold(_household);
    if (error != null) {
      setState(() => _validationMessage = _errorText(t, error));
      _showMessage(_errorText(t, error));
      return;
    }

    setState(() {
      _isSaving = true;
      _validationMessage = null;
    });

    try {
      await _service.saveResidentProfile(
        ResidentProfile(
          id: user.id,
          householdProfile: _household,
          fullName: _loadedProfile?.fullName ?? '',
          phone: _loadedProfile?.phone ?? '',
          address: _loadedProfile?.address ?? '',
          languageCode: _loadedProfile?.languageCode ?? 'en',
        ),
      );
      if (!mounted) return;

      _showMessage(t.householdSaveSuccess);
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      _showMessage(t.householdSaveError);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(title: Text(t.householdEditTitle)),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _loadFailed
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(t.profileLoadError, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _load,
                        icon: const Icon(Icons.refresh),
                        label: Text(t.profileRetry),
                      ),
                    ],
                  ),
                ),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(t.householdEditIntro),
                    const SizedBox(height: 24),
                    HouseholdProfileForm(
                      initialValue: _household,
                      onChanged: _onChanged,
                    ),
                    if (_validationMessage != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        _validationMessage!,
                        key: const Key('household_validation_message'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      key: const Key('household_save_button'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 52),
                      ),
                      onPressed: _isSaving ? null : _save,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_outlined),
                      label: Text(
                        _isSaving ? t.profileSaving : t.householdSaveButton,
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
