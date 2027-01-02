import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
 
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/requests/widgets/incident_info_section.dart';
import 'package:resqflood_app/features/responder/requests/widgets/visual_evidence_gallery.dart';
import 'package:resqflood_app/models/rescue_case.dart';
 
final Uint8List _kSamplePngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);
 
void main() {
  setUp(() {
    IncidentPhotoCache.instance.clearMemory();
    IncidentPhotoCache.instance.diskDirectoryProvider = () async => null;
  });
 
  group('IncidentInfoSection (RQF-371)', () {
    testWidgets(
      'displays headcount, all 5 vulnerable tags, AI depth range, and description',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: IncidentInfoSection(
                  headcount: 4,
                  vulnerableTags: [
                    'elderly',
                    'child',
                    'disabled',
                    'pregnant',
                    'pets',
                  ],
                  aiDepthMinMeters: 0.5,
                  aiDepthMaxMeters: 0.8,
                  description:
                      'Water rising quickly on ground floor near Taman Sri Muda.',
                ),
              ),
            ),
          ),
        );
 
        expect(find.text('Incident Information'), findsOneWidget);
        expect(find.text('4 people'), findsOneWidget);
        expect(find.text('0.5 to 0.8 m'), findsOneWidget);
 
        expect(find.text('Elderly'), findsOneWidget);
        expect(find.text('Child'), findsOneWidget);
        expect(find.text('Disabled'), findsOneWidget);
        expect(find.text('Pregnant'), findsOneWidget);
        expect(find.text('Pets'), findsOneWidget);
 
        expect(
          find.text(
            'Water rising quickly on ground floor near Taman Sri Muda.',
          ),
          findsOneWidget,
        );
      },
    );
  });
 
  group('VisualEvidenceGallery (RQF-371)', () {
    testWidgets('shows empty message when no photo exists', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VisualEvidenceGallery(photoPaths: []),
          ),
        ),
      );
 
      expect(
        find.text('No photo evidence attached for this incident.'),
        findsOneWidget,
      );
    });
 
    testWidgets(
      'loads photo from storage, caches it across rebuilds, and opens full-screen zoom',
      (tester) async {
        var fetchCount = 0;
        Future<Uint8List> fakeLoader(String path) async {
          fetchCount++;
          return _kSamplePngBytes;
        }
 
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: VisualEvidenceGallery(
                photoPaths: const ['user-1/case-1/photo.jpg'],
                photoLoader: fakeLoader,
              ),
            ),
          ),
        );
 
        await tester.pumpAndSettle();
        expect(fetchCount, 1);
        expect(find.text('Zoom'), findsOneWidget);
 
        await tester.tap(find.text('Zoom'));
        await tester.pumpAndSettle();
 
        expect(find.byType(FullScreenEvidenceViewer), findsOneWidget);
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(fetchCount, 1);
 
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();
        expect(find.byType(FullScreenEvidenceViewer), findsNothing);
      },
    );
 
    testWidgets('handles slow network state and timeout retry gracefully', (
      tester,
    ) async {
      final completer = Completer<Uint8List>();
 
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VisualEvidenceGallery(
              photoPaths: const ['user-1/slow-case/photo.jpg'],
              loadTimeout: const Duration(seconds: 5),
              photoLoader: (_) => completer.future,
            ),
          ),
        ),
      );
 
      expect(find.text('Loading photo...'), findsOneWidget);
 
      await tester.pump(const Duration(seconds: 3));
      expect(
        find.text('Slow connection... still loading photo'),
        findsOneWidget,
      );
 
      await tester.pump(const Duration(seconds: 3));
      expect(
        find.text('Slow network timeout. Tap to retry.'),
        findsOneWidget,
      );
    });
  });
 
  group('RescueCase incident fields (RQF-371)', () {
    test('reads headcount, tags, AI depth range, description and photo', () {
      final rescueCase = RescueCase.fromJson({
        'id': 'case-371',
        'case_ref': 'RQF-371-A',
        'title': 'Elderly Couple Trapped',
        'priority': 'P1',
        'status': 'pending',
        'people_count': 2,
        'victim_categories': ['elderly', 'disabled'],
        'water_depth_min_m': 0.5,
        'water_depth_max_m': 0.8,
        'description': 'Knee-to-waist deep water inside single-storey house.',
        'photo_path': 'resident-9/case-371/photo.jpg',
      });
 
      expect(rescueCase.headcount, 2);
      expect(rescueCase.vulnerableTags, ['Elderly', 'Disabled']);
      expect(rescueCase.aiDepthMinMeters, 0.5);
      expect(rescueCase.aiDepthMaxMeters, 0.8);
      expect(
        rescueCase.description,
        'Knee-to-waist deep water inside single-storey house.',
      );
      expect(rescueCase.photoPaths, ['resident-9/case-371/photo.jpg']);
    });
 
    test('uses safe defaults when a case has no incident details', () {
      final rescueCase = RescueCase.fromJson({
        'id': 'case-1',
        'case_ref': 'C-1',
        'title': 'Rescue',
        'priority': 'P2',
        'status': 'pending',
      });
 
      expect(rescueCase.headcount, 1);
      expect(rescueCase.vulnerableTags, isEmpty);
      expect(rescueCase.aiDepthMinMeters, isNull);
      expect(rescueCase.photoPaths, isEmpty);
    });
  });
}
 