import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../models/shelter.dart';
import '../../../../services/time_limits.dart';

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
    // 1. Get current location (fallback to Shah Alam for testing if GPS fails)
    double userLat = 3.0738;
    double userLng = 101.5183;
    try {
      // RQF-341: give up on a silent GPS instead of loading forever.
      final position = await Geolocator.getCurrentPosition().timeout(
        locationTimeLimit,
      );
      userLat = position.latitude;
      userLng = position.longitude;
    } catch (_) {}

    // 2. Fetch ALL shelters from Supabase (not just open ones)
    final response = await Supabase.instance.client.from('shelters').select();

    final List<Shelter> shelters = response.map((json) {
      final lat = (json['latitude'] ?? 0.0).toDouble();
      final lng = (json['longitude'] ?? 0.0).toDouble();
      final dist = Geolocator.distanceBetween(userLat, userLng, lat, lng);

      return Shelter.fromJson(json, distance: dist);
    }).toList();

    // 3. Sort by distance
    shelters.sort((a, b) => (a.distance ?? 0).compareTo(b.distance ?? 0));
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
    final isFull = shelter.freePlaces <= 0 || shelter.status.toLowerCase() == 'full' || shelter.status.toLowerCase() == 'closed';

    if (isFull) {
      // Show Warning Dialog for Full Shelters
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Shelter Full'),
          content: Text('${shelter.name} is currently marked as ${shelter.status.toUpperCase()}. Do you still want to proceed to this location?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context), // Close dialog only
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(context); // Close dialog
                Navigator.pop(context, shelter); // Return the shelter to the map screen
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
              decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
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
            Expanded(child: Center(child: Text('Error: $_error', style: const TextStyle(color: Colors.red))))
          else if (_shelters.isEmpty)
              const Expanded(child: Center(child: Text('No shelters found.')))
            else
              Expanded(
                child: ListView.builder(
                  itemCount: _shelters.length,
                  itemBuilder: (context, index) {
                    final shelter = _shelters[index];
                    final isFull = shelter.freePlaces <= 0 || shelter.status.toLowerCase() == 'full' || shelter.status.toLowerCase() == 'closed';

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: isFull ? Colors.red.shade300 : Colors.green.shade300),
                      ),
                      child: ListTile(
                        onTap: () => _handleSelection(shelter),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        leading: CircleAvatar(
                          backgroundColor: isFull ? Colors.red.shade50 : Colors.green.shade50,
                          child: Icon(
                            isFull ? Icons.warning_amber_rounded : Icons.home_work,
                            color: isFull ? Colors.red : Colors.green,
                          ),
                        ),
                        title: Text(shelter.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text('${(shelter.distance! / 1000).toStringAsFixed(1)} km away'),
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
                              isFull ? 'FULL / CLOSED' : '${shelter.freePlaces} spaces available',
                              style: TextStyle(
                                color: isFull ? Colors.red : Colors.green.shade700,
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