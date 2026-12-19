import 'package:flutter/material.dart';

import '../../../../services/org_profile_service.dart';

class VolunteersList extends StatelessWidget {
  const VolunteersList({super.key, required this.volunteers});

  final List<OrgVolunteer> volunteers;

  @override
  Widget build(BuildContext context) {
    if (volunteers.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Center(child: Text('No active volunteers found.')),
      );
    }

    return Column(
      children: volunteers.map((volunteer) {
        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: Colors.grey.shade200),
          ),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: const Color(0xFFE8F5E9),
              child: Text(
                volunteer.name.trim().isEmpty
                    ? '?'
                    : volunteer.name.trim()[0].toUpperCase(),
                style: const TextStyle(
                  color: Color(0xFF147D70),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text(
              volunteer.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              volunteer.skills.isEmpty
                  ? 'No skills listed'
                  : volunteer.skills.join(' · '),
            ),
            trailing: const Icon(
              Icons.check_circle,
              color: Color(0xFF147D70),
              size: 18,
            ),
          ),
        );
      }).toList(),
    );
  }
}
