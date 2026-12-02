import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:resqflood_app/models/live_eta.dart';
import 'package:resqflood_app/models/sos_request.dart';
import 'package:resqflood_app/services/live_eta_cache.dart';
import 'package:resqflood_app/services/session_work.dart';
import 'package:resqflood_app/services/tracking_request_cache.dart';
import 'package:resqflood_app/services/tracking_service.dart';

const userA = 'resident-a';
const userB = 'resident-b';
final instant = DateTime.now().toUtc();

Map<String, dynamic> requestRow({
  String id = 'case-a',
  String user = userA,
  String? team = 'team-a',
  int? eta,
  String status = 'on_the_way',
}) => {
  'id': id,
  'resident_id': user,
  'assigned_team': team,
  'latitude': 1.6,
  'longitude': 103.6,
  'status': status,
  'last_known_eta_minutes': eta,
  'created_at': instant.toIso8601String(),
  'updated_at': instant.toIso8601String(),
};

Map<String, dynamic> teamRow({
  String request = 'case-a',
  String team = 'team-a',
  double lat = 1.61,
  DateTime? at,
}) => {
  'team_id': team,
  'request_id': request,
  'responder_id': 'member-a',
  'latitude': lat,
  'longitude': 103.6,
  'recorded_at': (at ?? instant).toIso8601String(),
  'is_on_duty': true,
  'is_broadcasting': true,
  'mission_status': 'en_route',
};

Future<void> until(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 3));

  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for tracking state');
    }

    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SessionWork.release(userA);
  });

  tearDown(() async {
    SessionWork.freeze();
    await SessionWork.drain();
    SessionWork.release(null);
  });

  test('parses GPS and assignment without persisting coordinates', () {
    final request = SosRequest.fromJson(requestRow());

    expect(request.hasCoordinates, isTrue);
    expect(request.hasAssignment, isTrue);
    expect(request.withServerConfirmation().asCached().latitude, 1.6);

    final cached = request.toTrackingCache();

    expect(cached['assigned_team'], 'team-a');
    expect(cached.containsKey('latitude'), isFalse);
    expect(cached.containsKey('longitude'), isFalse);
    expect(cached.containsKey('description'), isFalse);
  });

  test(
    'rejects invalid GPS, missing request binding, stale and future GPS',
    () {
      final request = SosRequest.fromJson(requestRow());

      for (final change in <Map<String, dynamic>>[
        {'latitude': double.nan},
        {'longitude': 181},
        {'latitude': null},
        {'recorded_at': 'invalid'},
        {'request_id': null},
      ]) {
        expect(TeamPosition.fromJson({...teamRow(), ...change}), isNull);
      }

      for (final at in [
        instant.subtract(const Duration(minutes: 3)),
        instant.add(const Duration(minutes: 2)),
      ]) {
        final team = TeamPosition.fromJson(teamRow(at: at))!;
        expect(EtaReading.estimate(request, team, instant), isNull);
      }

      final unrelated = TeamPosition.fromJson(teamRow(request: 'other-case'))!;

      expect(EtaReading.estimate(request, unrelated, instant), isNull);

      final paused = TeamPosition.fromJson({
        ...teamRow(),
        'is_broadcasting': false,
      })!;

      expect(EtaReading.estimate(request, paused, instant), isNull);
    },
  );

  test(
    'fake coordinates produce a labelled estimate and decrease when closer',
    () {
      final request = SosRequest.fromJson(requestRow());

      final far = EtaReading.estimate(
        request,
        TeamPosition.fromJson(teamRow())!,
        instant,
      )!;

      final near = EtaReading.estimate(
        request,
        TeamPosition.fromJson(teamRow(lat: 1.601))!,
        instant,
      )!;

      expect(far.approximate, isTrue);
      expect(far.minutes, greaterThan(near.minutes));
      expect(near.minutes, greaterThanOrEqualTo(0));
    },
  );

  test(
    'ETA cache is request/assignment/account scoped and contains no GPS',
    () async {
      final request = SosRequest.fromJson(requestRow());
      final cache = LiveEtaCache();
      final at = DateTime.now().toUtc();

      await cache.save(
        request,
        EtaReading(minutes: 12, at: at),
        SessionWork.generation,
      );

      expect((await cache.read(request))?.minutes, 12);
      expect(
        await cache.read(SosRequest.fromJson(requestRow(id: 'case-b'))),
        isNull,
      );
      expect(
        await cache.read(SosRequest.fromJson(requestRow(team: 'team-b'))),
        isNull,
      );

      final prefs = await SharedPreferences.getInstance();
      final saved =
          jsonDecode(prefs.getString(LiveEtaCache.key(userA))!) as Map;

      expect(saved.containsKey('latitude'), isFalse);
      expect(saved.containsKey('longitude'), isFalse);

      SessionWork.release(userB);

      expect(await cache.read(request), isNull);
      expect(
        await cache.read(SosRequest.fromJson(requestRow(user: userB))),
        isNull,
      );
    },
  );

  test('frozen or old session cannot repopulate ETA after logout', () async {
    final cache = LiveEtaCache();
    final request = SosRequest.fromJson(requestRow());
    final oldGeneration = SessionWork.generation;

    SessionWork.freeze();

    await cache.save(
      request,
      EtaReading(minutes: 12, at: DateTime.now()),
      oldGeneration,
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(LiveEtaCache.key(userA)), isNull);
  });

  test('live stream prefers server ETA and retains it offline', () async {
    final rig = _Rig();
    addTearDown(rig.close);

    await rig.start();
    await rig.sendRequest(requestRow(eta: 12));

    rig.team('case-a').add([teamRow()]);
    await until(() => rig.latest.liveTeam);

    expect(rig.latest.eta?.minutes, 12);
    expect(rig.latest.eta?.approximate, isFalse);
    expect(rig.latest.etaLabel, 'ETA: 12 min');

    rig.network.add(false);
    await until(() => !rig.latest.online);

    expect(rig.latest.etaLabel, 'Last-known ETA: 12 min');
    expect(rig.latest.liveTeam, isFalse);
  });

  test(
    'stale server ETA falls back to fresh GPS with an approximation label',
    () async {
      final rig = _Rig();
      addTearDown(rig.close);

      await rig.start();
      await rig.sendRequest({
        ...requestRow(eta: 12),
        'updated_at': instant
            .subtract(const Duration(minutes: 10))
            .toIso8601String(),
      });

      expect(rig.latest.lastKnown, isTrue);

      rig.team('case-a').add([teamRow()]);
      await until(() => rig.latest.liveTeam);

      expect(rig.latest.eta?.approximate, isTrue);
      expect(rig.latest.etaLabel, startsWith('ETA: ~'));
    },
  );

  test(
    'cold offline restart restores approximate ETA without GPS persistence',
    () async {
      final request = SosRequest.fromJson(requestRow())
          .withServerConfirmation(confirmedAt: instant);

      await TrackingRequestCache().write(userA, request);

      await LiveEtaCache().save(
        request,
        EtaReading(minutes: 8, at: instant, approximate: true),
        SessionWork.generation,
      );

      final rig = _Rig();
      addTearDown(rig.close);

      await rig.start();
      rig.network.add(false);

      await until(() => rig.latest.eta != null && !rig.latest.online);

      expect(rig.latest.request?.isCached, isTrue);
      expect(rig.latest.request?.hasCoordinates, isFalse);
      expect(rig.latest.team, isNull);
      expect(rig.latest.etaLabel, 'Last-known ETA: ~8 min');
    },
  );

  test(
    'missing team does not invent an ETA; fake GPS starts an estimate',
    () async {
      final rig = _Rig();
      addTearDown(rig.close);

      await rig.start();
      await rig.sendRequest(requestRow());

      rig.team('case-a').add([]);
      await until(() => rig.latest.teamConnected);

      expect(rig.latest.eta, isNull);
      expect(rig.latest.etaLabel, 'ETA unavailable');
      expect(rig.latest.statusLabel, contains('not available'));

      rig.team('case-a').add([teamRow()]);
      await until(() => rig.latest.eta != null);

      expect(rig.latest.eta?.approximate, isTrue);
      expect(rig.latest.etaLabel, startsWith('ETA: ~'));
    },
  );

  test(
    'stale GPS turns into last-known information without a network event',
    () async {
      final rig = _Rig();
      addTearDown(rig.close);

      await rig.start();
      await rig.sendRequest(requestRow());

      rig.team('case-a').add([teamRow()]);
      await until(() => rig.latest.liveTeam);

      rig.now = instant.add(const Duration(minutes: 3));
      await until(() => !rig.latest.liveTeam);

      expect(rig.latest.etaLabel, startsWith('Last-known ETA:'));
    },
  );

  test('team stream error preserves ETA and reconnects', () async {
    final rig = _Rig();
    addTearDown(rig.close);

    await rig.start();
    await rig.sendRequest(requestRow());

    rig.team('case-a').add([teamRow()]);
    await until(() => rig.latest.liveTeam);

    final eta = rig.latest.eta!.minutes;

    rig.team('case-a').addError(StateError('Disconnected'));
    await until(() => rig.teamSubscriptions >= 2);

    expect(rig.latest.eta?.minutes, eta);
    expect(rig.latest.lastKnown, isTrue);

    rig.team('case-a').add([teamRow(lat: 1.601)]);
    await until(() => rig.latest.liveTeam);

    expect(rig.latest.eta!.minutes, lessThan(eta));
  });

  test(
    'reassignment clears the old marker and refuses old-team packets',
    () async {
      final rig = _Rig();
      addTearDown(rig.close);

      await rig.start();
      await rig.sendRequest(requestRow());

      rig.team('case-a').add([teamRow()]);
      await until(() => rig.latest.liveTeam);

      rig.requests(userA).add([requestRow(team: 'team-b')]);

      await until(() => rig.latest.request?.assignedTeamId == 'team-b');

      expect(rig.latest.team, isNull);
      expect(rig.latest.eta, isNull);

      await until(() => rig.teamSubscriptions >= 2);

      rig.team('case-a').add([teamRow()]);
      await until(() => rig.latest.teamConnected);

      expect(rig.latest.team, isNull);

      rig.team('case-a').add([teamRow(team: 'team-b')]);

      await until(() => rig.latest.team?.teamId == 'team-b');
    },
  );

  test(
    'account switch immediately clears old request and ignores late GPS',
    () async {
      final rig = _Rig();
      addTearDown(rig.close);

      await rig.start();
      await rig.sendRequest(requestRow(eta: 12));

      rig.team('case-a').add([teamRow()]);
      await until(() => rig.latest.liveTeam);

      final before = rig.states.length;

      SessionWork.release(userB);
      rig.auth.add(userB);

      await until(() => rig.requests(userB).hasListener);

      expect(
        rig.states.skip(before).any((s) => s.request == null && s.team == null),
        isTrue,
      );

      rig.team('case-a').add([teamRow(lat: 1.602)]);

      await rig.sendRequest(
        requestRow(id: 'case-b', user: userB, team: 'team-b'),
      );

      expect(rig.latest.request?.residentId, userB);
      expect(rig.latest.team, isNull);
      expect(rig.latest.eta, isNull);
    },
  );

  test('completion clears cached ETA and removes team marker', () async {
    final rig = _Rig();
    addTearDown(rig.close);

    await rig.start();
    await rig.sendRequest(requestRow(eta: 12));

    rig.team('case-a').add([teamRow()]);
    await until(() => rig.latest.liveTeam);

    final prefs = await SharedPreferences.getInstance();

    await until(() => prefs.getString(LiveEtaCache.key(userA)) != null);

    rig.requests(userA).add([requestRow(status: 'rescued')]);

    await until(() => rig.latest.request == null);
    await until(() => prefs.getString(LiveEtaCache.key(userA)) == null);

    expect(rig.latest.team, isNull);
    expect(rig.latest.eta, isNull);
  });

  test(
    'permission revocation is cleared, not presented as offline data',
    () async {
      final rig = _Rig();
      addTearDown(rig.close);

      await rig.start();
      await rig.sendRequest(requestRow(eta: 12));

      rig
          .requests(userA)
          .addError(PostgrestException(message: 'Denied', code: '42501'));

      await until(() => rig.latest.request == null);

      expect(rig.latest.eta, isNull);
    },
  );
}

class _Rig {
  final auth = StreamController<String?>.broadcast();
  final network = StreamController<bool>.broadcast();

  final _requests = <String, StreamController<List<Map<String, dynamic>>>>{};
  final _teams = <String, StreamController<List<Map<String, dynamic>>>>{};

  final states = <LiveEtaState>[];

  StreamSubscription<LiveEtaState>? _subscription;
  DateTime now = instant;
  int teamSubscriptions = 0;

  LiveEtaState get latest => states.last;

  StreamController<List<Map<String, dynamic>>> requests(String id) =>
      _requests.putIfAbsent(
        id,
        () => StreamController<List<Map<String, dynamic>>>.broadcast(),
      );

  StreamController<List<Map<String, dynamic>>> team(String id) =>
      _teams.putIfAbsent(
        id,
        () => StreamController<List<Map<String, dynamic>>>.broadcast(),
      );

  Future<void> start() async {
    final service = TrackingService.forTesting(
      cache: TrackingRequestCache(),
      requestStreamFactory: (id) => requests(id).stream,
      userIdStreamFactory: () => auth.stream,
      teamLocationStreamFactory: (id) {
        teamSubscriptions++;
        return team(id).stream;
      },
      connectivityStreamFactory: () => network.stream,
      etaCache: LiveEtaCache(),
      now: () => now,
      reconnectDelay: const Duration(milliseconds: 5),
      staleCheckInterval: const Duration(milliseconds: 5),
    );

    _subscription = service.watchLiveEta().listen(states.add);

    await until(() => auth.hasListener);
    auth.add(userA);
    await until(() => requests(userA).hasListener);
  }

  Future<void> sendRequest(Map<String, dynamic> row) async {
    requests(row['resident_id'] as String).add([row]);

    await until(
      () =>
          latest.request?.id == row['id'] && latest.request?.isCached == false,
    );

    if (row['assigned_team'] != null) {
      await until(() => team(row['id'] as String).hasListener);
    }
  }

  Future<void> close() async {
    await _subscription?.cancel();
    await auth.close();
    await network.close();

    for (final controller in [..._requests.values, ..._teams.values]) {
      await controller.close();
    }
  }
}
