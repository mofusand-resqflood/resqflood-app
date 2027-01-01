import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:resqflood_app/features/resident/tracking/widgets/quick_update_buttons.dart';
import 'package:resqflood_app/services/sms_service.dart';

class _Fakes {
  bool online = true;
  Object? sendError;

  final sent = <({String requestId, String note})>[];
  final queued =
      <({String clientId, Map<String, dynamic> payload, DateTime createdAt})>[];

  Future<void> send(String requestId, String note) async {
    final error = sendError;
    if (error != null) throw error;
    sent.add((requestId: requestId, note: note));
  }

  Future<int> queue({
    required String clientId,
    required String payload,
    required DateTime createdAt,
  }) async {
    queued.add((
      clientId: clientId,
      payload: jsonDecode(payload) as Map<String, dynamic>,
      createdAt: createdAt,
    ));
    return queued.length;
  }
}

void main() {
  const requestId = 'req-123';
  final tappedAt = DateTime(2026, 12, 9, 17, 5);

  Future<_Fakes> pump(WidgetTester tester, {bool online = true}) async {
    final fakes = _Fakes()..online = online;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: QuickUpdateButtons(
              requestId: requestId,
              sendUpdate: fakes.send,
              queueUpdate: fakes.queue,
              checkConnection: () async => fakes.online,
              smsService: SmsService(recipient: ''),
              clock: () => tappedAt,
            ),
          ),
        ),
      ),
    );

    return fakes;
  }

  testWidgets('shows exactly the four quick update buttons', (tester) async {
    await pump(tester);

    expect(find.text('Water Rising'), findsOneWidget);
    expect(find.text('Someone Injured'), findsOneWidget);
    expect(find.text('Need Medicine'), findsOneWidget);
    expect(find.text('We Have Moved'), findsOneWidget);
    expect(find.byType(OutlinedButton), findsNWidgets(4));
  });

  for (final type in QuickUpdateType.values) {
    testWidgets('online: ${type.label} is sent with a timestamp', (
      tester,
    ) async {
      final fakes = await pump(tester);

      await tester.tap(find.byKey(ValueKey('quick_update_${type.name}')));
      await tester.pumpAndSettle();

      expect(fakes.queued, isEmpty);
      expect(fakes.sent, hasLength(1));
      expect(fakes.sent.single.requestId, requestId);
      expect(fakes.sent.single.note, contains('QUICK UPDATE: ${type.label}'));
      expect(
        fakes.sent.single.note,
        contains('Tapped at: 9 Dec 2026, 5:05 PM'),
      );
      expect(fakes.sent.single.note, contains('[ref:'));

      expect(find.text('${type.label}: sent at 5:05 PM'), findsOneWidget);
    });

    testWidgets('offline: ${type.label} is queued with a timestamp', (
      tester,
    ) async {
      final fakes = await pump(tester, online: false);

      await tester.tap(find.byKey(ValueKey('quick_update_${type.name}')));
      await tester.pumpAndSettle();

      expect(fakes.sent, isEmpty);
      expect(fakes.queued, hasLength(1));

      final item = fakes.queued.single;
      expect(item.createdAt, tappedAt);
      expect(item.payload['request_id'], requestId);
      expect(item.payload['update_type'], type.name);
      expect(item.payload['note'], contains('[ref:${item.clientId}]'));
      expect(item.payload['tapped_at'], tappedAt.toUtc().toIso8601String());

      expect(find.text('${type.label}: queued at 5:05 PM'), findsOneWidget);
    });
  }

  testWidgets('a network error while online falls back to the queue', (
    tester,
  ) async {
    final fakes = await pump(tester);
    fakes.sendError = TimeoutException('no network');

    await tester.tap(find.byKey(const ValueKey('quick_update_waterRising')));
    await tester.pumpAndSettle();

    expect(fakes.sent, isEmpty);
    expect(fakes.queued, hasLength(1));
    expect(find.text('Water Rising: queued at 5:05 PM'), findsOneWidget);
  });

  testWidgets('a server refusal is shown and not queued', (tester) async {
    final fakes = await pump(tester);
    fakes.sendError = const PostgrestException(
      message: 'new row violates row-level security policy',
      code: '42501',
    );

    await tester.tap(find.byKey(const ValueKey('quick_update_needMedicine')));
    await tester.pumpAndSettle();

    expect(fakes.queued, isEmpty);
    expect(
      find.byKey(const ValueKey('quick_update_last_result')),
      findsNothing,
    );
    expect(find.textContaining('could not accept this update'), findsOneWidget);
  });

  test('SMS template has the case, update and time', () {
    final text = QuickUpdateButtons.buildSmsTemplate(
      requestId: requestId,
      type: QuickUpdateType.weHaveMoved,
      tappedAt: tappedAt,
    );

    expect(text, startsWith('RESQFLOOD UPDATE'));
    expect(text, contains('Case: $requestId'));
    expect(text, contains('Update: We Have Moved'));
    expect(text, contains('Time: 9 Dec 2026, 5:05 PM'));
  });
}
