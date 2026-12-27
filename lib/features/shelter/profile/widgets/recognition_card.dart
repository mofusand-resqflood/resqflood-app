// ResQFlood | Shelter Manager | Organisation Profile: Recognition card
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../services/org_profile_service.dart';

class RecognitionCard extends StatelessWidget {
  const RecognitionCard({super.key, required this.profile});

  final OrgProfileSnapshot profile;

  @override
  Widget build(BuildContext context) {
    final isNadma = profile.isNadmaVerified;
    final isField = profile.isActiveFieldPass;
    final Color color;
    final Color bgColor;
    final IconData icon;
    if (isNadma) {
      color = const Color(0xFF147D70);
      bgColor = const Color(0xFFE8F4F1);
      icon = Icons.verified;
    } else if (isField) {
      color = const Color(0xFF0A3D8A);
      bgColor = const Color(0xFFEAF1FB);
      icon = Icons.badge_outlined;
    } else {
      // Pending or expired.
      color = const Color(0xFFB54708);
      bgColor = const Color(0xFFFFF4E5);
      icon = Icons.hourglass_bottom_outlined;
    }

    final expires = profile.recognitionExpiresAt;
    final expiryText = expires == null
        ? null
        : profile.isRecognitionExpired
        ? 'Expired on ${DateFormat('d MMM y').format(expires)}'
        : 'Valid until ${DateFormat('d MMM y').format(expires)}';

    return Container(
      key: const Key('recognition_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.recognitionLabel,
                      key: const Key('recognition_status_label'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                    if (expiryText != null)
                      Text(
                        expiryText,
                        style: TextStyle(
                          fontSize: 12,
                          color: color.withValues(alpha: 0.85),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.confirmation_number_outlined,
                size: 18,
                color: Color(0xFF667085),
              ),
              const SizedBox(width: 8),
              const SizedBox(
                width: 110,
                child: Text(
                  'Registration',
                  style: TextStyle(fontSize: 13, color: Color(0xFF667085)),
                ),
              ),
              Expanded(
                child: Text(
                  profile.registrationNumber.isEmpty
                      ? 'Not provided'
                      : profile.registrationNumber,
                  key: const Key('recognition_registration_number'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF344054),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
