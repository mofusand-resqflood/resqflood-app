import 'privacy_notice_screen.dart';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/app_routes.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/household_profile.dart';
import '../../../services/profile_service.dart';
import '../../../services/session_service.dart';
import '../../../services/settings_service.dart';
import 'emergency_helplines_screen.dart';

/// Resident profile (RQF-333): basic information, language, household
/// summary, Save Profile button, PPS Registration QR shortcut and sign out.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();

  ProfileService? _profileService;
  final SettingsService _settings = SettingsService.instance;

  HouseholdProfile _household = const HouseholdProfile();
  String _languageCode = SettingsService.instance.languageCode;

  bool _isLoading = true;
  bool _isSaving = false;
  bool _loadFailed = false;
  bool _profileMissing = false;

  ProfileService get _service => _profileService ??= ProfileService();

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _isLoading = true;
      _loadFailed = false;
      _profileMissing = false;
    });

    try {
      final profile = await _service.loadResidentProfile();
      if (!mounted) return;

      if (profile == null) {
        setState(() {
          _profileMissing = true;
          _isLoading = false;
        });
        return;
      }

      // The language chosen on this phone wins. If this phone has never
      // saved a language (for example a new phone), use the account value.
      var languageCode = _settings.languageCode;
      if (!await _settings.hasSavedLanguage() &&
          profile.languageCode != languageCode) {
        try {
          await _settings.setLanguageCode(profile.languageCode);
        } catch (_) {
          // The app language still changed for this session.
        }
        languageCode = profile.languageCode;
      }
      if (!mounted) return;

      setState(() {
        _nameController.text = profile.fullName;
        _phoneController.text = profile.phone;
        _addressController.text = profile.address;
        _household = profile.householdProfile;
        _languageCode = languageCode;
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

  String? _errorText(AppLocalizations t, ProfileFieldError? error) {
    switch (error) {
      case null:
        return null;
      case ProfileFieldError.nameRequired:
        return t.validationNameRequired;
      case ProfileFieldError.nameLength:
        return t.validationNameLength;
      case ProfileFieldError.phoneInvalid:
        return t.validationPhoneInvalid;
      case ProfileFieldError.addressRequired:
        return t.validationAddressRequired;
      case ProfileFieldError.addressLength:
        return t.validationAddressLength;
      case ProfileFieldError.languageInvalid:
        return t.validationLanguageInvalid;
      case ProfileFieldError.notesTooLong:
        return t.validationNotesTooLong;
      case ProfileFieldError.householdEmpty:
        return t.validationHouseholdEmpty;
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _changeLanguage(String? code) async {
    if (code == null || code == _languageCode) return;

    setState(() => _languageCode = code);

    try {
      await _settings.setLanguageCode(code);
      if (!mounted) return;
      // Read the strings again: the app has just switched language.
      _showMessage(lookupAppLocalizations(Locale(code)).profileLanguageChanged);
    } catch (_) {
      if (!mounted) return;
      _showMessage(
        lookupAppLocalizations(Locale(code)).profileLanguageStoreFailed,
      );
    }
  }

  Future<void> _saveProfile() async {
    final t = AppLocalizations.of(context)!;
    FocusScope.of(context).unfocus();

    if (Supabase.instance.client.auth.currentUser == null) {
      _showMessage(t.signInRequired);
      return;
    }

    if (_formKey.currentState?.validate() != true) {
      _showMessage(t.profileFixErrors);
      return;
    }

    setState(() => _isSaving = true);

    try {
      await _service.saveBasicInfo(
        fullName: _nameController.text,
        phone: _phoneController.text,
        address: _addressController.text,
        languageCode: _languageCode,
      );
      if (!mounted) return;

      setState(() {
        _nameController.text = _nameController.text.trim();
        _phoneController.text = ProfileService.formatPhone(
          _phoneController.text,
        );
        _addressController.text = _addressController.text.trim();
      });
      _showMessage(t.profileSaveSuccess);
    } catch (_) {
      if (!mounted) return;
      _showMessage(t.profileSaveError);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _openHouseholdEdit() async {
    final saved = await Navigator.of(context)
        .pushNamed(AppRoutes.householdEdit);
    if (saved == true && mounted) {
      await _loadProfile();
    }
  }

  void _openPpsQr() {
    Navigator.of(context).pushNamed(AppRoutes.shelterQrPass);
  }

  Future<void> _confirmSignOut() async {
    final t = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t.signOutConfirmTitle),
        content: Text(t.signOutConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(t.signOutCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(t.signOutTitle),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await SessionService.instance.signOut();
    } catch (_) {
      if (mounted) _showMessage(t.signOutFailed);
    }
  }

  Widget _sectionTitle(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _buildBasicInfo(AppLocalizations t) {
    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const Key('profile_full_name_field'),
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            maxLength: ProfileService.nameMaxLength,
            decoration: InputDecoration(
              labelText: t.profileFullNameLabel,
              prefixIcon: const Icon(Icons.person_outline),
              border: const OutlineInputBorder(),
              counterText: '',
            ),
            validator: (value) =>
                _errorText(t, ProfileService.validateFullName(value)),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('profile_phone_field'),
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: t.profilePhoneLabel,
              hintText: t.profilePhoneHint,
              helperText: t.profilePhoneNote,
              helperMaxLines: 3,
              prefixIcon: const Icon(Icons.phone_outlined),
              border: const OutlineInputBorder(),
            ),
            validator: (value) =>
                _errorText(t, ProfileService.validatePhone(value)),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('profile_address_field'),
            controller: _addressController,
            textCapitalization: TextCapitalization.sentences,
            minLines: 2,
            maxLines: 4,
            maxLength: ProfileService.addressMaxLength,
            decoration: InputDecoration(
              labelText: t.profileAddressLabel,
              prefixIcon: const Icon(Icons.home_outlined),
              border: const OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
            validator: (value) =>
                _errorText(t, ProfileService.validateAddress(value)),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageSelector(AppLocalizations t) {
    return DropdownButtonFormField<String>(
      // A new key rebuilds the field when the language is set from the
      // loaded profile, because initialValue is only read once.
      key: ValueKey('profile_language_selector_$_languageCode'),
      initialValue: _languageCode,
      decoration: InputDecoration(
        labelText: t.profileLanguageLabel,
        prefixIcon: const Icon(Icons.language),
        border: const OutlineInputBorder(),
      ),
      items: [
        DropdownMenuItem(
          value: SettingsService.english,
          child: Text(t.languageEnglish),
        ),
        DropdownMenuItem(
          value: SettingsService.malay,
          child: Text(t.languageMalay),
        ),
      ],
      onChanged: _isSaving ? null : _changeLanguage,
    );
  }

  Widget _countRow(String label, int count) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text('$count', style: const TextStyle(fontWeight: FontWeight.bold)),
      ],
    ),
  );

  Widget _notesBlock(BuildContext context, String title, String notes) {
    final t = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 4),
          Text(notes.trim().isEmpty ? t.profileNoNotes : notes.trim()),
        ],
      ),
    );
  }

  Widget _buildHouseholdCard(BuildContext context, AppLocalizations t) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _countRow(t.householdAdults, _household.adults),
            _countRow(t.householdElderly, _household.elderly),
            _countRow(t.householdChildren, _household.children),
            _countRow(t.householdDisabled, _household.disabled),
            _notesBlock(
              context,
              t.profileMedicalNotes,
              _household.medicalNotes,
            ),
            _notesBlock(
              context,
              t.profileMobilityNotes,
              _household.mobilityNotes,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('profile_edit_household_button'),
              onPressed: _openHouseholdEdit,
              icon: const Icon(Icons.edit_outlined),
              label: Text(t.profileEditHousehold),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadError(AppLocalizations t) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_profileMissing ? t.profileNotFound : t.profileLoadError),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _loadProfile,
              icon: const Icon(Icons.refresh),
              label: Text(t.profileRetry),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _requestAccountDeletion() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'An administrator will delete your account and personal details.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Send request'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    var message = 'Your deletion request was sent.';
    try {
      await Supabase.instance.client.rpc('request_account_deletion');
    } catch (_) {
      message = 'Could not send the request. Check your connection.';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final profileReady = !_isLoading && !_loadFailed && !_profileMissing;

    return Scaffold(
      appBar: AppBar(title: Text(t.profileTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (!profileReady)
              _buildLoadError(t)
            else ...[
              _sectionTitle(context, t.profileBasicInfoTitle),
              _buildBasicInfo(t),
            ],
            const SizedBox(height: 4),
            _buildLanguageSelector(t),
            if (profileReady) ...[
              _sectionTitle(context, t.profileHouseholdTitle),
              _buildHouseholdCard(context, t),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('profile_save_button'),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                onPressed: _isSaving ? null : _saveProfile,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(_isSaving ? t.profileSaving : t.profileSaveButton),
              ),
            ],
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                key: const Key('profile_pps_qr_shortcut'),
                leading: const Icon(Icons.qr_code_2, size: 36),
                title: Text(t.ppsQrShortcutTitle),
                subtitle: Text(t.ppsQrShortcutSubtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: _openPpsQr,
              ),
            ),
            // RQF-332: download the resident's area for offline use.
            Card(
              child: ListTile(
                key: const Key('profileDownloadMyAreaTile'),
                leading: const Icon(Icons.download_for_offline, size: 36),
                title: const Text('Download my area'),
                subtitle: const Text(
                  'Save map, shelters and safety tips for offline use',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    Navigator.of(context).pushNamed(AppRoutes.downloadMyArea),
              ),
            ),
            // RQF-334: link to the emergency contacts screen.
            Card(
              child: ListTile(
                key: const Key('profileEmergencyContactsTile'),
                leading: const Icon(Icons.contact_phone_outlined, size: 36),
                title: const Text('Emergency contacts'),
                subtitle: const Text('Add, edit or delete people to contact'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    Navigator.of(context)
                        .pushNamed(AppRoutes.emergencyContacts),
              ),
            ),
            // RQF-338: offline flood emergency helplines
            Card(
              child: ListTile(
                key: const Key('profile_flood_helplines_shortcut'),
                leading: const Icon(
                  Icons.emergency_share_outlined,
                  size: 36,
                  color: Colors.red,
                ),
                title: Text(t.emergencyHelplinesTitle),
                subtitle: Text(t.emergencyHelplinesSubtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const EmergencyHelplinesScreen(),
                    ),
                  );
                },
              ),
            ),
            Card(
              child: ListTile(
                key: const Key('profileAccessibilitySettingsTile'),
                leading: const Icon(Icons.accessibility_new, size: 36),
                title: const Text('Accessibility & privacy'),
                subtitle: const Text(
                  'Text size, voice help and location sharing',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    Navigator.of(context)
                        .pushNamed(AppRoutes.accessibilitySettings),
              ),
            ),
            Card(
              child: ListTile(
                key: const Key('profile_privacy_tile'),
                leading: const Icon(Icons.privacy_tip_outlined, size: 36),
                title: const Text('Privacy notice'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const PrivacyNoticeScreen(),
                  ),
                ),
              ),
            ),
            Card(
              child: ListTile(
                key: const Key('profile_delete_account_tile'),
                leading: const Icon(Icons.delete_outline, size: 36),
                title: const Text('Delete my account'),
                subtitle: const Text('Send a deletion request to the team'),
                onTap: _requestAccountDeletion,
              ),
            ),
            const Divider(height: 32),
            ListTile(
              leading: const Icon(Icons.logout),
              title: Text(t.signOutTitle),
              onTap: _confirmSignOut,
            ),
          ],
        ),
      ),
    );
  }
}
