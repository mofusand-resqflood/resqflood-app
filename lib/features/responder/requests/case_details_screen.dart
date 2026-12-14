// ResQFlood | First Responder | Requests: Case details (RQF-371)
import 'package:flutter/material.dart';

import '../../../models/rescue_case.dart';
import 'widgets/incident_info_section.dart';
import 'widgets/visual_evidence_gallery.dart';

class CaseDetailsScreen extends StatelessWidget {
  const CaseDetailsScreen({
    super.key,
    this.rescueCase,
    this.photoLoader,
  });

  final RescueCase? rescueCase;
  final IncidentPhotoLoader? photoLoader;

  @override
  Widget build(BuildContext context) {
    final routeArg = ModalRoute.of(context)?.settings.arguments;
    final activeCase =
        rescueCase ?? (routeArg is RescueCase ? routeArg : null);

    if (activeCase == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Case Details')),
        body: const Center(child: Text('No case selected.')),
      );
    }

    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text('${activeCase.caseRef} • Case Details'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              activeCase.title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Priority ${activeCase.priority} • Status: ${activeCase.status.toUpperCase()}',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            IncidentInfoSection(
              headcount: activeCase.headcount,
              vulnerableTags: activeCase.vulnerableTags,
              aiDepthMinMeters: activeCase.aiDepthMinMeters,
              aiDepthMaxMeters: activeCase.aiDepthMaxMeters,
              waterDepthCategory: activeCase.waterDepthCategory,
              description: activeCase.description,
            ),
            const SizedBox(height: 16),
            VisualEvidenceGallery(
              photoPaths: activeCase.photoPaths,
              photoLoader: photoLoader,
            ),
          ],
        ),
      ),
    );
  }
}
