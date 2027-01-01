// ResQFlood | Shelter Manager | Organisation Profile (RQF-435)
import 'package:flutter/material.dart';

import '../../../services/org_profile_service.dart';
import '../../../services/session_service.dart';
import 'widgets/capabilities_equipment_list.dart';
import 'widgets/recognition_card.dart';
import 'widgets/volunteers_list.dart';

class OrgProfileSheet extends StatefulWidget {
  const OrgProfileSheet({super.key, this.onSignOut, this.loadProfile});

  /// Tests pass their own log out. In the app this stays null and
  /// SessionService signs out.
  final Future<void> Function()? onSignOut;

  /// Tests pass their own profile. In the app this stays null and the
  /// profile is read from Supabase.
  final Future<OrgProfileSnapshot> Function()? loadProfile;

  @override
  State<OrgProfileSheet> createState() => _OrgProfileSheetState();
}

class _OrgProfileSheetState extends State<OrgProfileSheet> {
  late Future<OrgProfileSnapshot> _profileFuture;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  void _loadProfile() {
    _profileFuture =
        widget.loadProfile?.call() ?? OrgProfileService().getProfile();
  }

  void _refresh() {
    setState(_loadProfile);
  }

  Future<void> _confirmSignOut() async {
    if (_signingOut) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
          'You will be returned to Role Selection. Sign in again to continue '
          'as a Shelter Manager, Responder or Resident.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Log Out'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _signingOut = true);
    Navigator.of(context).pop(); // close the profile sheet

    try {
      await (widget.onSignOut?.call() ?? SessionService.instance.signOut());
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Log out could not finish. Please retry.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        height: MediaQuery.sizeOf(context).height * 0.88,
        decoration: const BoxDecoration(
          color: Color(0xFFF7F9FC),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Organisation Profile',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0A3D8A),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh profile',
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<OrgProfileSnapshot>(
                future: _profileFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF147D70),
                      ),
                    );
                  }

                  if (snapshot.hasError) {
                    return _ProfileError(
                      message: snapshot.error.toString(),
                      onRetry: _refresh,
                    );
                  }

                  final profile = snapshot.data;
                  if (profile == null) {
                    return _ProfileError(
                      message: 'Organisation profile is unavailable.',
                      onRetry: _refresh,
                    );
                  }

                  return _ProfileContent(
                    profile: profile,
                    signingOut: _signingOut,
                    onLogout: _confirmSignOut,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileContent extends StatelessWidget {
  const _ProfileContent({
    required this.profile,
    required this.signingOut,
    required this.onLogout,
  });

  final OrgProfileSnapshot profile;
  final bool signingOut;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final percentage = profile.occupancyPercentage.clamp(0.0, 100.0);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      children: [
        // Organisation header
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE5EAF0)),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F4F1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.apartment_rounded,
                  color: Color(0xFF147D70),
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.organisationName,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0A3D8A),
                      ),
                    ),
                    if (profile.organisationCode.isNotEmpty)
                      Text(
                        'Code: ${profile.organisationCode}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF667085),
                        ),
                      ),
                    const SizedBox(height: 6),
                    _StatusChip(
                      label: profile.organisationIsActive
                          ? 'Active organisation'
                          : 'Inactive organisation',
                      active: profile.organisationIsActive,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // RQF-435: Recognition card
        RecognitionCard(profile: profile),

        const SizedBox(height: 20),

        // Authorised zones
        const _SectionHeading(
          icon: Icons.map_outlined,
          title: 'Authorised zones',
        ),
        const SizedBox(height: 10),
        if (profile.authorisedZones.isEmpty)
          const _EmptyHint(text: 'No authorised zones listed.')
        else
          Wrap(
            key: const Key('authorised_zones'),
            spacing: 6,
            runSpacing: 6,
            children: profile.authorisedZones
                .map(
                  (zone) => Chip(
                    avatar: const Icon(
                      Icons.location_on_outlined,
                      size: 16,
                      color: Color(0xFF147D70),
                    ),
                    label: Text(zone, style: const TextStyle(fontSize: 11.5)),
                    visualDensity: VisualDensity.compact,
                    backgroundColor: const Color(0xFFE8F4F1),
                    side: const BorderSide(color: Color(0xFFCDE7E2)),
                  ),
                )
                .toList(),
          ),

        const SizedBox(height: 20),

        // Assigned shelter
        const _SectionHeading(
          icon: Icons.location_on_outlined,
          title: 'Assigned shelter',
        ),
        const SizedBox(height: 10),
        _InfoCard(
          children: [
            _InfoRow(
              icon: Icons.home_work_outlined,
              label: 'Shelter',
              value: profile.shelterName,
            ),
            if (profile.shelterAddress.isNotEmpty)
              _InfoRow(
                icon: Icons.place_outlined,
                label: 'Address',
                value: profile.shelterAddress,
              ),
            if (profile.shelterZone.isNotEmpty)
              _InfoRow(
                icon: Icons.map_outlined,
                label: 'Zone',
                value: profile.shelterZone,
              ),
            if (profile.contactPhone.isNotEmpty)
              _InfoRow(
                icon: Icons.phone_outlined,
                label: 'Contact',
                value: profile.contactPhone,
              ),
            _InfoRow(
              icon: Icons.info_outline,
              label: 'Shelter status',
              value: profile.shelterStatus.replaceAll('_', ' '),
              last: true,
            ),
          ],
        ),

        const SizedBox(height: 20),

        // Occupancy
        const _SectionHeading(
          icon: Icons.people_alt_outlined,
          title: 'Shelter occupancy',
        ),
        const SizedBox(height: 10),
        _InfoCard(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Current occupancy',
                  style: TextStyle(
                    color: Color(0xFF667085),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  '${profile.currentOccupancy} / ${profile.capacity}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0A3D8A),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: percentage / 100,
                minHeight: 10,
                backgroundColor: const Color(0xFFE9EEF4),
                color: percentage >= 100
                    ? const Color(0xFFD92D20)
                    : const Color(0xFF147D70),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '${percentage.toStringAsFixed(1)}% occupied · '
              '${profile.availableCapacity} spaces available',
              style: const TextStyle(color: Color(0xFF667085), fontSize: 13),
            ),
          ],
        ),

        const SizedBox(height: 20),

        // Volunteers
        _SectionHeading(
          icon: Icons.volunteer_activism_outlined,
          title: 'Active volunteers (${profile.volunteers.length})',
        ),
        const SizedBox(height: 10),
        VolunteersList(volunteers: profile.volunteers),

        const SizedBox(height: 20),

        // Capabilities & equipment
        CapabilitiesEquipmentList(profile: profile),

        const SizedBox(height: 28),

        // Log Out
        SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton.icon(
            key: const Key('org_profile_logout_button'),
            onPressed: signingOut ? null : onLogout,
            icon: const Icon(Icons.logout),
            label: Text(
              signingOut ? 'Logging out...' : 'Log Out',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFD92D20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Logging out returns you to Role Selection.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Color(0xFF667085)),
        ),
      ],
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 13, color: Color(0xFF667085)),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: const Color(0xFF147D70)),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0A3D8A),
          ),
        ),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5EAF0)),
      ),
      child: Column(children: children),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: Color(0xFFF0F2F5))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: const Color(0xFF667085)),
          const SizedBox(width: 12),
          SizedBox(
            width: 105,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: Color(0xFF667085)),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF344054),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? const Color(0xFF147D70) : const Color(0xFFD92D20);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ProfileError extends StatelessWidget {
  const _ProfileError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 42, color: Color(0xFFD92D20)),
            const SizedBox(height: 12),
            const Text(
              'Unable to load organisation profile',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF667085)),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF147D70),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
