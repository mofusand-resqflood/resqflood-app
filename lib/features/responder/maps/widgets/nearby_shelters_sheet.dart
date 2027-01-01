import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../models/shelter.dart';
import '../../../../services/mission_service.dart';
import '../../../shelter/checkin/widgets/qr_scanner_view.dart';

/// RQF-377: the PPS the responder picked in this sheet. The mission buttons
/// read it when the responder taps "Transporting to PPS", so the destination
/// is saved in the case history. It is cleared when the mission is completed.
class ChosenPps {
  ChosenPps._();

  static final ValueNotifier<Shelter?> current = ValueNotifier<Shelter?>(null);

  static void choose(Shelter shelter) => current.value = shelter;

  static void clear() => current.value = null;

  /// Text added to the "Transporting to PPS" history entry, or null when no
  /// PPS was chosen.
  static String? get note {
    final shelter = current.value;
    if (shelter == null) return null;
    final spaces = shelter.freePlaces < 0 ? 0 : shelter.freePlaces;
    return 'Destination PPS: ${shelter.name} ($spaces spaces left).';
  }
}

/// Loads the shelters shown in the sheet (nearest first). Tests pass a fake.
typedef ShelterLoader = Future<List<Shelter>> Function();

class NearbySheltersSheet extends StatefulWidget {
  const NearbySheltersSheet({super.key, this.loadShelters});

  /// Replaces the Supabase and GPS lookup. The app leaves it empty.
  final ShelterLoader? loadShelters;

  @override
  State<NearbySheltersSheet> createState() => _NearbySheltersSheetState();
}

class _NearbySheltersSheetState extends State<NearbySheltersSheet> {
  bool _isLoading = true;
  List<Shelter> _shelters = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchShelters();
  }

  Future<List<Shelter>> _loadFromSupabase() async {
    // 1. Get the current location. Without it no distance is shown.
    Position? position;
    try {
      position = await Geolocator.getCurrentPosition();
    } catch (_) {}

    // 2. Fetch ALL shelters from Supabase (not just open ones)
    final response = await Supabase.instance.client.from('shelters').select();

    final List<Shelter> shelters = response.map((json) {
      final lat = (json['latitude'] ?? 0.0).toDouble();
      final lng = (json['longitude'] ?? 0.0).toDouble();
      final dist = position == null
          ? null
          : Geolocator.distanceBetween(
              position.latitude,
              position.longitude,
              lat,
              lng,
            );

      return Shelter.fromJson(json, distance: dist);
    }).toList();

    // 3. Sort by distance, or by name when the location is unknown
    shelters.sort(
      (a, b) => position == null
          ? a.name.compareTo(b.name)
          : a.distance!.compareTo(b.distance!),
    );
    return shelters;
  }

  Future<void> _fetchShelters() async {
    try {
      final shelters = await (widget.loadShelters ?? _loadFromSupabase)();

      if (mounted) {
        setState(() {
          _shelters = shelters;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  void _handleSelection(Shelter shelter) {
    final isFull =
        shelter.freePlaces <= 0 ||
        shelter.status.toLowerCase() == 'full' ||
        shelter.status.toLowerCase() == 'closed';

    if (isFull) {
      // Show Warning Dialog for Full Shelters
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Shelter Full'),
          content: Text(
            '${shelter.name} is currently marked as ${shelter.status.toUpperCase()}. Do you still want to proceed to this location?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context), // Close dialog only
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(context); // Close dialog
                Navigator.pop(
                  context,
                  shelter,
                ); // Return the shelter to the map screen
              },
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('Proceed Anyway'),
            ),
          ],
        ),
      );
    } else {
      // Return the selected shelter immediately if it has space
      Navigator.pop(context, shelter);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Nearby Shelters',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Select a destination to transport evacuees.',
            style: TextStyle(color: Colors.grey, fontSize: 13),
          ),
          const SizedBox(height: 16),

          if (_isLoading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            Expanded(
              child: Center(
                child: Text(
                  'Error: $_error',
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            )
          else if (_shelters.isEmpty)
            const Expanded(child: Center(child: Text('No shelters found.')))
          else
            Expanded(
              child: ListView.builder(
                itemCount: _shelters.length,
                itemBuilder: (context, index) {
                  final shelter = _shelters[index];
                  final isFull =
                      shelter.freePlaces <= 0 ||
                      shelter.status.toLowerCase() == 'full' ||
                      shelter.status.toLowerCase() == 'closed';

                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: isFull
                            ? Colors.red.shade300
                            : Colors.green.shade300,
                      ),
                    ),
                    child: ListTile(
                      onTap: () => _handleSelection(shelter),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: CircleAvatar(
                        backgroundColor: isFull
                            ? Colors.red.shade50
                            : Colors.green.shade50,
                        child: Icon(
                          isFull
                              ? Icons.warning_amber_rounded
                              : Icons.home_work,
                          color: isFull ? Colors.red : Colors.green,
                        ),
                      ),
                      title: Text(
                        shelter.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text(
                            shelter.distance == null
                                ? 'Location unknown'
                                : '${(shelter.distance! / 1000).toStringAsFixed(1)} km away',
                          ),
                          const SizedBox(height: 4),
                          // RQF-431: Open, Nearly Full, Full or Closed.
                          Text(
                            shelter.statusLabel,
                            key: Key('shelter_status_${shelter.id}'),
                            style: TextStyle(
                              color: shelter.statusColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isFull
                                ? 'FULL / CLOSED'
                                : '${shelter.freePlaces} spaces available',
                            style: TextStyle(
                              color: isFull
                                  ? Colors.red
                                  : Colors.green.shade700,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      trailing: Icon(
                        isFull ? Icons.block : Icons.arrow_forward_ios,
                        size: isFull ? 24 : 16,
                        color: isFull ? Colors.red : Colors.grey,
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// RQF-447: the responder's answer in [PpsDropoffDialog]. [dropoff] is null
/// when the mission is completed without a PPS.
class PpsDropoffAnswer {
  const PpsDropoffAnswer(this.dropoff);

  final PpsDropoff? dropoff;
}

/// RQF-447: asked before a mission is marked Completed. The responder selects
/// the destination PPS and can scan the household's anonymous QR pass.
/// Returns null when the responder cancels.
class PpsDropoffDialog extends StatefulWidget {
  const PpsDropoffDialog({super.key, this.loadShelters});

  /// Replaces the Supabase and GPS lookup. The app leaves it empty.
  final ShelterLoader? loadShelters;

  @override
  State<PpsDropoffDialog> createState() => _PpsDropoffDialogState();
}

class _PpsDropoffDialogState extends State<PpsDropoffDialog> {
  // Starts with the PPS picked on the map, if there is one.
  Shelter? _shelter = ChosenPps.current.value;
  String? _householdCode;

  Future<void> _selectPps() async {
    final picked = await showModalBottomSheet<Shelter>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.7,
        child: NearbySheltersSheet(loadShelters: widget.loadShelters),
      ),
    );
    if (picked == null || !mounted) return;
    ChosenPps.choose(picked);
    setState(() => _shelter = picked);
  }

  Future<void> _scanHousehold() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const _HouseholdScanPage()),
    );
    if (code == null || !mounted) return;
    setState(() => _householdCode = code);
  }

  void _confirm() {
    final shelter = _shelter;
    Navigator.of(context).pop(
      PpsDropoffAnswer(
        shelter == null
            ? null
            : PpsDropoff(
                shelterId: shelter.id,
                shelterName: shelter.name,
                householdCode: _householdCode,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shelter = _shelter;
    final code = _householdCode;

    return AlertDialog(
      title: const Text('Complete this mission?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'The resident will see "Rescue completed" and the mission '
              'will close. This cannot be undone from the app.',
            ),
            const SizedBox(height: 16),
            Text(
              shelter == null
                  ? 'No PPS selected. The Shelter Manager will not be notified.'
                  : 'Drop-off PPS: ${shelter.name}',
              key: const Key('dropoff_pps_name'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('dropoff_select_pps'),
              onPressed: _selectPps,
              icon: const Icon(Icons.home_work),
              label: Text(shelter == null ? 'Select PPS' : 'Change PPS'),
            ),
            if (shelter != null) ...[
              const SizedBox(height: 8),
              if (code == null)
                OutlinedButton.icon(
                  key: const Key('dropoff_scan_household'),
                  onPressed: _scanHousehold,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan household QR (optional)'),
                )
              else
                InputChip(
                  key: const Key('dropoff_household_code'),
                  avatar: const Icon(Icons.qr_code),
                  label: Text(code),
                  deleteButtonTooltipMessage: 'Remove scan',
                  onDeleted: () => setState(() => _householdCode = null),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('mission_complete_cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('mission_complete_confirm'),
          onPressed: _confirm,
          child: Text(shelter == null ? 'Yes, Completed' : 'Confirm drop-off'),
        ),
      ],
    );
  }
}

/// RQF-447: full-screen camera. Closes with the first valid household code.
class _HouseholdScanPage extends StatefulWidget {
  const _HouseholdScanPage();

  @override
  State<_HouseholdScanPage> createState() => _HouseholdScanPageState();
}

class _HouseholdScanPageState extends State<_HouseholdScanPage> {
  bool _done = false;

  Future<void> _onScanned(String code) async {
    if (_done || !mounted) return;
    _done = true;
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan household QR')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: QrScannerView(onScanned: _onScanned),
        ),
      ),
    );
  }
}
