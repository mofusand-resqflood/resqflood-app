import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/sos/sos_confirmation_screen.dart';
import 'package:resqflood_app/models/offline_item.dart';
import 'package:resqflood_app/services/sos_service.dart';

OfflineItem makeItem(OfflineItemStatus status) {
  return OfflineItem(
    id: 1,
    clientId: 'case-123',
    requestType: 'sos',
    payload: '{"version":2,"case_id":"case-123"}',
    status: status,
    createdAt: DateTime(2026, 11, 30),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SOS confirmation screen', () {
    testWidgets('remains pending until the matching queue item is synced', (
      tester,
    ) async {
      final controller = StreamController<List<OfflineItem>>.broadcast();

      addTearDown(controller.close);

      await tester.pumpWidget(
        MaterialApp(
          home: SosConfirmationScreen(
            initialResult: const SosSubmissionResult(
              id: 'case-123',
              isQueued: true,
            ),
            itemsStream: controller.stream,
            loadItems: () async => [makeItem(OfflineItemStatus.pending)],
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Saved — confirmation pending'), findsOneWidget);

      controller.add([makeItem(OfflineItemStatus.failed)]);
      await tester.pump();

      expect(find.text('Saved — confirmation pending'), findsOneWidget);

      controller.add([makeItem(OfflineItemStatus.syncing)]);
      await tester.pump();

      expect(find.text('Saved — confirmation pending'), findsOneWidget);

      controller.add([makeItem(OfflineItemStatus.synced)]);
      await tester.pumpAndSettle();

      expect(find.text('Request received by server'), findsOneWidget);
      expect(find.text('Saved — confirmation pending'), findsNothing);
      expect(find.text('case-123'), findsOneWidget);
    });

    testWidgets('does not confirm a different case ID', (tester) async {
      final controller = StreamController<List<OfflineItem>>.broadcast();

      addTearDown(controller.close);

      await tester.pumpWidget(
        MaterialApp(
          home: SosConfirmationScreen(
            initialResult: const SosSubmissionResult(
              id: 'case-123',
              isQueued: true,
            ),
            itemsStream: controller.stream,
            loadItems: () async => [],
          ),
        ),
      );

      await tester.pumpAndSettle();

      controller.add([
        makeItem(OfflineItemStatus.synced).copyWith(clientId: 'another-case'),
      ]);

      await tester.pumpAndSettle();

      expect(find.text('Saved — confirmation pending'), findsOneWidget);
    });

    testWidgets('keeps an initially server-confirmed result confirmed', (
      tester,
    ) async {
      final controller = StreamController<List<OfflineItem>>.broadcast();

      addTearDown(controller.close);

      await tester.pumpWidget(
        MaterialApp(
          home: SosConfirmationScreen(
            initialResult: const SosSubmissionResult(
              id: 'case-123',
              isQueued: false,
            ),
            itemsStream: controller.stream,
            loadItems: () async => [makeItem(OfflineItemStatus.pending)],
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Request received by server'), findsOneWidget);
    });
  });
}
