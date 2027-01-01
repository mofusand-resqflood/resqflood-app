import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/household_profile.dart';
import '../../../models/sos_request.dart';
import '../../../services/ai_service.dart';
import '../../../services/depth_estimator.dart';
import '../../../services/location_service.dart';
import '../../../services/profile_service.dart';
import 'widgets/ai_summary_card.dart';
import 'widgets/depth_photo_capture.dart';
import 'widgets/victim_category_chips.dart';
import 'widgets/voice_text_input.dart';
import 'widgets/send_options_bar.dart';
import 'widgets/gps_location_tile.dart';
import '../../../core/app_routes.dart';
import '../../../core/tr.dart';
import '../../../services/sos_service.dart';

class SosFormScreen extends StatefulWidget {
  const SosFormScreen({super.key, this.recoveredFile});

  final XFile? recoveredFile;

  @override
  State<SosFormScreen> createState() => _SosFormScreenState();
}

class _SosFormScreenState extends State<SosFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _locationController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _peopleController = TextEditingController(text: '1');

  static const List<String> _helpTypes = [
    'Evacuation',
    'Walking Support',
    'Water Inside House',
    'Flooding',
    'Trapped',
    'Medical emergency',
    'Other',
  ];

  String _emergencyType = 'Evacuation';
  bool _medicalEmergency = false;

  bool _sendingQuick = false;

  // GPS result shared with SendOptionsBar.
  LocationResult? _gpsResult;

  // Flood photo and manual/AI water depth state (RQF-312).
  Uint8List? _floodPhoto;
  FloodDepthLevel? _waterDepth;

  // AI extraction state.
  bool _isAnalyzing = false;
  SosAiExtraction? _aiExtraction;
  bool _aiConfirmed = false;
  String? _aiFallbackMessage;
  bool _showManualFields = true;

  // Household details from the resident profile (RQF-333).
  HouseholdProfile? _profileHousehold;

  // Who needs help (RQF-309). Pre-selected from the household profile
  // until the resident changes a chip.
  List<String> _victimCategories = const [];
  bool _victimCategoriesEdited = false;

  @override
  void initState() {
    super.initState();
    _loadProfileHousehold();
  }

  // Shows the saved household in the form. If the profile cannot be loaded
  // (offline, not signed in), the form works exactly as before.
  Future<void> _loadProfileHousehold() async {
    try {
      final profile = await ProfileService().loadResidentProfile();
      if (!mounted || profile == null) return;
      setState(() {
        _profileHousehold = profile.householdProfile;

        if (!_victimCategoriesEdited) {
          _victimCategories = VictimCategoryChips.fromHousehold(
            profile.householdProfile,
          );
        }
      });
    } catch (_) {
      // Keep the manual form only.
    }
  }

  void _handleVictimCategoriesChanged(List<String> categories) {
    setState(() {
      _victimCategories = categories;
      _victimCategoriesEdited = true;
    });
  }

  void _useHouseholdCount(int count) {
    setState(() {
      _peopleController.text = count.toString();
    });
  }

  Widget _buildProfileHouseholdCard(HouseholdProfile household) {
    final t = AppLocalizations.of(context)!;
    final count = ProfileService.householdPeopleCount(household);
    final medical = household.medicalNotes.trim();
    final mobility = household.mobilityNotes.trim();

    return Card(
      key: const Key('sos_profile_household_card'),
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t.sosProfileCardTitle,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(t.sosHouseholdPeople(count)),
            Text(
              '${t.householdAdults}: ${household.adults}, '
              '${t.householdElderly}: ${household.elderly}, '
              '${t.householdChildren}: ${household.children}, '
              '${t.householdDisabled}: ${household.disabled}',
            ),
            const SizedBox(height: 6),
            Text(
              '${t.profileMedicalNotes}: '
              '${medical.isEmpty ? t.profileNoNotes : medical}',
            ),
            Text(
              '${t.profileMobilityNotes}: '
              '${mobility.isEmpty ? t.profileNoNotes : mobility}',
            ),
            if (count > 0) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('sos_use_household_count_button'),
                onPressed: () => _useHouseholdCount(count),
                icon: const Icon(Icons.people_outline),
                label: Text(t.sosUseHouseholdCount(count)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _analyzeWithAi() async {
    final description = _descriptionController.text.trim();

    if (description.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please describe what is happening first.'),
        ),
      );
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _isAnalyzing = true;
      _aiFallbackMessage = null;
      _aiConfirmed = false;
    });

    try {
      final result = await AiService.instance.extractSosInfo(description);

      if (!mounted) return;

      setState(() {
        _aiExtraction = result;
        _emergencyType = result.helpType;
        _peopleController.text = result.peopleCount.toString();
        _showManualFields = false;
      });
    } on AiExtractionException catch (e) {
      if (!mounted) return;

      setState(() {
        _aiExtraction = null;
        _aiConfirmed = false;
        _aiFallbackMessage = e.message;
        _showManualFields = true;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isAnalyzing = false;
        });
      }
    }
  }

  void _handleAiConfirmed(SosAiExtraction confirmed) {
    setState(() {
      _aiExtraction = confirmed;
      _aiConfirmed = true;
      _emergencyType = confirmed.helpType;
      _peopleController.text = confirmed.peopleCount.toString();

      if (confirmed.helpType == 'Walking Support') {
        _medicalEmergency = true;
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('AI details confirmed and applied to your SOS request.'),
      ),
    );
  }

  void _switchToManualFallback() {
    setState(() {
      _showManualFields = true;
      _aiConfirmed = false;
    });
  }

  Future<SosRequest?> _buildReviewedRequest() async {
    if (_aiExtraction != null && !_aiConfirmed && !_showManualFields) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please confirm the AI summary details or switch to manual form '
            'before submitting.',
          ),
        ),
      );
      return null;
    }

    if (_formKey.currentState?.validate() != true) return null;

    final finalDescription = (_aiConfirmed && _aiExtraction != null)
        ? '${_aiExtraction!.summary}\n\n'
              'Original note: ${_descriptionController.text.trim()}'
        : _descriptionController.text.trim();

    return SosRequest(
      emergencyType: _emergencyType,
      description: finalDescription,
      location: _locationController.text.trim().isEmpty
          ? 'GPS location attached'
          : _locationController.text.trim(),
      peopleAffected: int.parse(_peopleController.text.trim()),
      medicalEmergency: _medicalEmergency,
      victimCategories: List<String>.from(_victimCategories),
      waterDepth: _waterDepth?.value,
      createdAt: DateTime.now(),
    );
  }

  /// One tap: sends the GPS point with the household details.
  Future<void> _sendQuickSos() async {
    if (_sendingQuick) return;
    final location = _gpsResult?.location;
    if (location == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: TrText(
            'GPS is not ready. Wait a moment, or fill in the form below.',
          ),
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const TrText('Send Quick SOS?'),
        content: const TrText(
          'Your GPS location will be sent to rescuers now.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const TrText('Cancel'),
          ),
          FilledButton(
            key: const Key('quick_sos_confirm'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const TrText('Send now'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _sendingQuick = true);
    try {
      final household = _profileHousehold;
      final count = household == null
          ? 0
          : ProfileService.householdPeopleCount(household);
      final prepared = SosService.instance.prepare(
        SosRequest(
          emergencyType: 'Evacuation',
          description: 'Quick SOS',
          location: 'GPS location attached',
          peopleAffected: count > 0 ? count : 1,
          medicalEmergency: false,
          victimCategories: List<String>.from(_victimCategories),
          createdAt: DateTime.now(),
        ),
        latitude: location.latitude,
        longitude: location.longitude,
      );
      final result = await SosService.instance.submit(prepared);
      if (!mounted) return;
      Navigator.pushReplacementNamed(
        context,
        AppRoutes.sosConfirmation,
        arguments: result,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not send. Try again, or use the form and SMS below.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _sendingQuick = false);
    }
  }

  void _handleLocationChanged(LocationResult result) {
    setState(() {
      _gpsResult = result;
    });
  }

  @override
  void dispose() {
    _locationController.dispose();
    _descriptionController.dispose();
    _peopleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const TrText('Request Emergency Help')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('quick_sos_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    onPressed: _sendingQuick ? null : _sendQuickSos,
                    icon: const Icon(Icons.sos),
                    label: const TrText('Quick SOS (send my GPS now)'),
                  ),
                ),
                const SizedBox(height: 20),
                const TrText(
                  'Tell us what is happening',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const TrText(
                  'Describe your situation in Bahasa Melayu or English. '
                  'AI can auto-fill the help type and number of people for you.',
                ),
                const SizedBox(height: 20),

                VoiceTextInput(
                  controller: _descriptionController,
                  labelText: tr(context, 'Describe your situation'),
                  hintText:
                      'e.g. Air naik paras pinggang, ada 4 orang termasuk '
                      'warga emas perlukan bantuan pindah',
                ),
                const SizedBox(height: 12),

                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _isAnalyzing ? null : _analyzeWithAi,
                    icon: _isAnalyzing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome),
                    label: Text(
                      _isAnalyzing
                          ? 'Analyzing with AI...'
                          : 'Auto-Fill Details with AI',
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),

                if (_aiFallbackMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.orange.shade400),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, color: Colors.orange.shade800),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _aiFallbackMessage!,
                            style: TextStyle(
                              color: Colors.orange.shade900,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                if (_aiExtraction != null && !_showManualFields) ...[
                  const SizedBox(height: 16),
                  AiSummaryCard(
                    extraction: _aiExtraction!,
                    isConfirmed: _aiConfirmed,
                    onConfirm: _handleAiConfirmed,
                    onManualFallback: _switchToManualFallback,
                  ),
                ],

                const SizedBox(height: 20),

                const TrText(
                  'Your location',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),

                GpsLocationTile(onLocationChanged: _handleLocationChanged),

                const SizedBox(height: 12),

                TextFormField(
                  controller: _locationController,
                  decoration: const InputDecoration(
                    hintText: 'Enter your address or current location',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.location_on),
                  ),
                  textInputAction: TextInputAction.next,
                  validator: (value) {
                    // Attached GPS is enough on its own.
                    if (_gpsResult?.location == null &&
                        (value == null || value.trim().isEmpty)) {
                      return tr(context, 'Please enter your location.');
                    }
                    return null;
                  },
                ),

                if (_showManualFields) ...[
                  const SizedBox(height: 20),
                  const TrText(
                    'Help / Emergency type',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _emergencyType,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                    ),
                    items: _helpTypes
                        .map(
                          (type) => DropdownMenuItem(
                            value: type,
                            child: TrText(type),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() {
                          _emergencyType = value;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 20),
                  const TrText(
                    'Number of people affected',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _peopleController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      hintText: 'Enter number of people',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.people),
                    ),
                    validator: (value) {
                      final count = int.tryParse(value ?? '');

                      if (count == null || count < 1) {
                        return 'Enter a number of at least 1.';
                      }

                      return null;
                    },
                  ),
                ],

                const SizedBox(height: 20),
                const TrText(
                  'Who needs help?',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                const TrText(
                  'Select everyone who needs help. Some chips may be '
                  'selected from your household profile. You can change them.',
                ),
                const SizedBox(height: 8),
                VictimCategoryChips(
                  selected: _victimCategories,
                  onChanged: _handleVictimCategoriesChanged,
                ),

                if (_profileHousehold != null)
                  _buildProfileHouseholdCard(_profileHousehold!),

                const SizedBox(height: 12),

                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const TrText(
                    'Medical assistance is needed',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  value: _medicalEmergency,
                  onChanged: (value) {
                    setState(() {
                      _medicalEmergency = value ?? false;
                    });
                  },
                ),

                const SizedBox(height: 16),

                DepthPhotoCapture(
                  initialFile: widget.recoveredFile,
                  onChanged: (photo, depth) {
                    setState(() {
                      _floodPhoto = photo;
                      _waterDepth = depth;
                    });
                  },
                ),

                const SizedBox(height: 24),

                SendOptionsBar(
                  buildRequest: _buildReviewedRequest,
                  locationResult: _gpsResult,
                  externalPhoto: _floodPhoto,
                  useExternalPhoto: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
