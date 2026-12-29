// RQF-341: flooded road status board, votes and the 200 m duplicate check for
// residents, in English and Malay. No network, GPS or Supabase is used.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/nearby/report_blocked_road_screen.dart';
import 'package:resqflood_app/features/resident/nearby/widgets/blocked_roads_list.dart';
import 'package:resqflood_app/l10n/app_localizations.dart';
import 'package:resqflood_app/models/blocked_road.dart';
import 'package:resqflood_app/models/road_status.dart';
import 'package:resqflood_app/services/blocked_road_service.dart';
import 'package:resqflood_app/services/session_work.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _updated = DateTime.utc(2026, 12, 29, 1);

BlockedRoad _road(
  String id,
  PassabilityTier tier, {
  FloodType type = FloodType.flashFlood,
  String district = 'Kluang',
  WaterTrend trend = WaterTrend.rising,
  RoadCategory category = RoadCategory.federal,
  String? detour,
  FloodStage stage = FloodStage.activeFlood,
}) => BlockedRoad(
  id: id,
  roadName: 'Jalan $id',
  note: '',
  latitude: 2.0,
  longitude: 103.3,
  status: 'verified',
  verifiedAt: _updated,
  flood: FloodRoadInfo(
    floodType: type,
    passability: tier,
    trend: trend,
    category: category,
    district: district,
    detourNote: detour,
    stage: stage,
    source: RoadSourceType.officialJkr,
    updatedAt: _updated,
  ),
);

final _roads = [
  _road('A', PassabilityTier.closedAll, detour: 'Use Jalan B'),
  _road('B', PassabilityTier.closedLight, category: RoadCategory.state),
  _road(
    'C',
    PassabilityTier.oneLane,
    type: FloodType.tidalFlood,
    district: 'Muar',
    trend: WaterTrend.receding,
  ),
  _road('D', PassabilityTier.passable, stage: FloodStage.monitoring),
];

class _Roads implements BlockedRoadService {
  _Roads(this.stream);

  final Stream<List<BlockedRoad>> stream;

  @override
  Stream<List<BlockedRoad>> getVerifiedRoads() => stream;
}

class _Server {
  _Server({this.error, this.near = const []});

  Object? error;
  List<Map<String, dynamic>> near;
  final calls = <String>[];
  final votes = <Map<String, dynamic>>[];
  final queued = <Map<String, dynamic>>[];

  late final feedback = RoadFeedbackService(
    userIdReader: () => 'resident-1',
    rpc: (function, params) async {
      calls.add(function);
      if (error != null) throw error!;
      if (function == 'find_flooded_roads_near') return near;
      votes.add(params);
      return null;
    },
    offlineQueuer: (payload) async => queued.add(payload),
  );
}

Future<void> _openBoard(
  WidgetTester tester,
  RoadFeedbackService feedback, {
  String language = 'en',
  Stream<List<BlockedRoad>>? stream,
}) async {
  tester.view.physicalSize = const Size(1080, 6000);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: BlockedRoadsList(
            blockedRoadService: _Roads(stream ?? Stream.value(_roads)),
            feedbackService: feedback,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await _tapOnly(tester, finder);
}

Future<void> _tapOnly(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  // Not pumpAndSettle: the form shows a spinner behind the duplicate prompt.
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _card(String id) => find.byKey(ValueKey('flood_road_$id'));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (language, words) in [
    (
      'en',
      (
        counts: [
          'Closed to All',
          'Light Vehicles Blocked',
          'One Lane',
          'Receded',
        ],
        tidal: 'Tidal Flood',
        state: 'State (J)',
        receding: 'Receding',
        detour: 'Official detour: Use Jalan B',
        still: 'Still Flooded',
        thanks: 'Thank you',
      ),
    ),
    (
      'ms',
      (
        counts: [
          'Tutup Semua',
          'Kenderaan Ringan Dihalang',
          'Satu Lorong',
          'Surut',
        ],
        tidal: 'Banjir Air Pasang',
        state: 'Negeri (J)',
        receding: 'Menyurut',
        detour: 'Lencongan rasmi: Use Jalan B',
        still: 'Masih Banjir',
        thanks: 'Terima kasih',
      ),
    ),
  ]) {
    group('status board in $language', () {
      testWidgets('counters, detour and trust badge', (tester) async {
        await _openBoard(tester, _Server().feedback, language: language);
        for (final (index, tier) in PassabilityTier.values.indexed) {
          final counter = find.byKey(Key('flood_count_${tier.code}'));
          expect(
            find.descendant(of: counter, matching: find.text('1')),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: counter,
              matching: find.text(words.counts[index]),
            ),
            findsOneWidget,
          );
        }
        expect(find.text(words.detour), findsOneWidget);
      });

      testWidgets('every filter', (tester) async {
        await _openBoard(tester, _Server().feedback, language: language);
        for (final (key, option, expected) in [
          ('type', words.tidal, {'C'}),
          ('district', 'Muar', {'C'}),
          ('trend', words.receding, {'C'}),
          ('category', words.state, {'B'}),
        ]) {
          await _tap(tester, find.byKey(Key('flood_filter_$key')));
          await tester.tap(find.widgetWithText(MenuItemButton, option));
          await tester.pumpAndSettle();
          for (final id in ['A', 'B', 'C', 'D']) {
            expect(
              _card(id),
              expected.contains(id) ? findsOneWidget : findsNothing,
              reason: '$key $id',
            );
          }
          await _tap(tester, find.byKey(const Key('flood_filter_clear')));
          expect(_card('A'), findsOneWidget);
        }
      });

      testWidgets('one vote for each road update', (tester) async {
        final server = _Server();
        await _openBoard(tester, server.feedback, language: language);
        final button = find.byKey(const Key('vote_still_A'));
        expect(
          find.descendant(of: button, matching: find.text(words.still)),
          findsOneWidget,
        );
        await _tap(tester, button);

        expect(server.votes.single['p_road_id'], 'A');
        expect(server.votes.single['p_vote'], 'still_flooded');
        expect(find.textContaining(words.thanks), findsOneWidget);
        expect(await server.feedback.hasVoted('A', _updated), isTrue);
        // A newer road update can be answered again.
        expect(
          await server.feedback.hasVoted(
            'A',
            _updated.add(const Duration(hours: 1)),
          ),
          isFalse,
        );
      });
    });
  }

  testWidgets('offline shows the saved roads and detour', (tester) async {
    await BlockedRoadCache.save(SessionWork.generation, _roads);
    await _openBoard(
      tester,
      _Server().feedback,
      stream: Stream.error(const SocketException('offline')),
    );
    expect(find.byKey(const Key('flood_offline_note')), findsOneWidget);
    expect(find.text('Official detour: Use Jalan B'), findsOneWidget);
  });

  group('votes', () {
    Future<RoadVoteResult> vote(_Server server) => server.feedback.vote(
      roadId: 'A',
      roadName: 'Jalan A',
      updatedAt: _updated,
      vote: RoadVote.waterReceded,
    );

    test('saved offline once', () async {
      final server = _Server(error: const SocketException('offline'));
      expect(await vote(server), RoadVoteResult.savedOffline);
      expect(await vote(server), RoadVoteResult.alreadyVoted);
      expect(server.queued.single['vote'], 'water_receded');
      expect(server.queued.single['road_id'], 'A');
    });

    test('server answers', () async {
      for (final (code, result) in [
        ('RD001', RoadVoteResult.roadUpdated),
        ('42501', RoadVoteResult.refused),
        ('RD002', RoadVoteResult.alreadyVoted),
      ]) {
        final server = _Server(
          error: PostgrestException(message: 'no', code: code),
        );
        expect(await vote(server), result);
        expect(server.queued, isEmpty);
      }
    });

    test('a signed-out person cannot vote', () async {
      final service = RoadFeedbackService(
        userIdReader: () => null,
        rpc: (_, _) async => fail('Should not be sent.'),
      );
      expect(
        await service.vote(
          roadId: 'A',
          roadName: null,
          updatedAt: _updated,
          vote: RoadVote.stillFlooded,
        ),
        RoadVoteResult.refused,
      );
    });
  });

  group('200 m duplicate check', () {
    test('offline it uses the saved roads', () async {
      await BlockedRoadCache.save(SessionWork.generation, [
        _road('A', PassabilityTier.closedAll),
      ]);
      final feedback = _Server(error: const SocketException('offline'))
          .feedback;
      // 0.001 degrees is about 111 m, 0.002 about 222 m.
      expect((await feedback.findDuplicate(2.001, 103.3))?.id, 'A');
      expect(await feedback.findDuplicate(2.002, 103.3), isNull);
    });

    test('a reopened road is not a duplicate', () async {
      await BlockedRoadCache.save(SessionWork.generation, [
        _road('A', PassabilityTier.passable, stage: FloodStage.reopened),
      ]);
      final feedback = _Server(error: const SocketException('offline'))
          .feedback;
      expect(await feedback.findDuplicate(2.0, 103.3), isNull);
    });

    Future<
      ({List<Map<String, dynamic>> sent, List<Map<String, dynamic>> queued})
    >
    submit(WidgetTester tester, _Server server, {bool offline = false}) async {
      final sent = <Map<String, dynamic>>[];
      final queued = <Map<String, dynamic>>[];
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ReportBlockedRoadScreen(
                      locate: () async => const RoadReportPosition(2.0, 103.3),
                      currentUserId: () => 'resident-1',
                      insertReport: (row) async {
                        if (offline) throw const SocketException('offline');
                        sent.add(row);
                      },
                      queueReport: (row) async => queued.add(row),
                      feedbackService: server.feedback,
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Road Name *'),
        'Jalan A',
      );
      for (final label in ['Knee', 'Rising', 'Federal (FT)']) {
        await _tap(tester, find.widgetWithText(ChoiceChip, label));
      }
      await tester.enterText(
        find.byKey(const Key('route_number_field')),
        'FT 001',
      );
      await tester.enterText(
        find.byKey(const Key('km_landmark_field')),
        'KM 12',
      );
      await _tap(tester, find.text('Submit Report'));
      return (sent: sent, queued: queued);
    }

    const near = {
      'id': 'A',
      'road_name': 'Jalan A',
      'status': 'verified',
      'distance_m': 90,
      'passability': 'closed_all',
      'flood_updated_at': '2026-12-29T01:00:00Z',
    };

    testWidgets('confirming the existing report sends a vote', (tester) async {
      final server = _Server(near: [near]);
      final report = await submit(tester, server);
      expect(find.text('Confirm Existing Flood Report'), findsOneWidget);

      await _tapOnly(tester, find.byKey(const Key('duplicate_still_flooded')));
      expect(server.votes.single['p_road_id'], 'A');
      expect(report.sent, isEmpty);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('another road can still be reported', (tester) async {
      final server = _Server(near: [near]);
      final report = await submit(tester, server);
      await _tapOnly(tester, find.byKey(const Key('duplicate_other_road')));

      expect(server.votes, isEmpty);
      final row = report.sent.single;
      expect(row['depth_tier'], 'knee');
      expect(row['water_trend'], 'rising');
      expect(row['road_category'], 'FT');
      expect(row['route_number'], 'FT 001');
      expect(row['section_km'], 'KM 12');
    });

    testWidgets('airplane mode queues the report with its flood fields', (
      tester,
    ) async {
      final server = _Server(error: const SocketException('offline'));
      final report = await submit(tester, server, offline: true);
      expect(report.queued.single['depth_tier'], 'knee');
      expect(report.queued.single['section_km'], 'KM 12');
    });
  });
}
