import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/live_eta.dart';
import '../models/sos_request.dart';
import 'session_work.dart';

abstract interface class LiveEtaCacheStore {
  Future<EtaReading?> read(SosRequest request);
  Future<void> save(SosRequest request, EtaReading eta, int generation);
  Future<void> clear(String userId, int generation);
}

class LiveEtaCache implements LiveEtaCacheStore {
  // Matches PR33's account-cache logout cleanup prefix.
  static String key(String userId) => 'rqf307.active_request.eta.v1.$userId';

  Future<void> _tail = Future<void>.value();

  Future<void> _serialize(Future<void> Function() action) async {
    final previous = _tail;
    final done = Completer<void>();
    _tail = done.future;

    await previous;

    try {
      await action();
    } finally {
      done.complete();
    }
  }

  @override
  Future<EtaReading?> read(SosRequest request) async {
    final userId = request.residentId;
    final generation = SessionWork.generation;

    if (!request.isActive ||
        !request.hasAssignment ||
        userId == null ||
        !SessionWork.allows(generation, userId: userId)) {
      return null;
    }

    try {
      final prefs = await SharedPreferences.getInstance();

      if (!SessionWork.allows(generation, userId: userId)) {
        return null;
      }

      final raw = prefs.getString(key(userId));
      if (raw == null) return null;

      final data = jsonDecode(raw);

      if (data is! Map ||
          data['version'] != 1 ||
          data['resident_id'] != userId ||
          data['request_id'] != request.id ||
          data['team_id'] != request.assignedTeamId ||
          data['responder_id'] != request.assignedResponderId) {
        return null;
      }

      final minutes = data['minutes'];
      final at = DateTime.tryParse('${data['at']}');

      if (minutes is! int ||
          minutes < 0 ||
          at == null ||
          at.difference(DateTime.now()) > const Duration(minutes: 1)) {
        return null;
      }

      return EtaReading(
        minutes: minutes,
        at: at,
        approximate: data['approximate'] == true,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(SosRequest request, EtaReading eta, int generation) async {
    final userId = request.residentId;

    if (userId == null ||
        !request.isActive ||
        !request.hasAssignment ||
        eta.minutes < 0) {
      return;
    }

    // Deliberately do not persist either person's GPS coordinates.
    final raw = jsonEncode({
      'version': 1,
      'resident_id': userId,
      'request_id': request.id,
      'team_id': request.assignedTeamId,
      'responder_id': request.assignedResponderId,
      'minutes': eta.minutes,
      'at': eta.at.toUtc().toIso8601String(),
      'approximate': eta.approximate,
    });

    await SessionWork.write(
      generation,
      () => _serialize(() async {
        final prefs = await SharedPreferences.getInstance();

        if (!SessionWork.allows(generation, userId: userId)) {
          return;
        }

        if (!await prefs.setString(key(userId), raw)) {
          throw StateError('ETA cache write failed.');
        }
      }),
      userId: userId,
    );
  }

  @override
  Future<void> clear(String userId, int generation) async {
    await SessionWork.write(
      generation,
      () => _serialize(() async {
        final prefs = await SharedPreferences.getInstance();

        if (!SessionWork.allows(generation, userId: userId)) {
          return;
        }

        if (!await prefs.remove(key(userId))) {
          throw StateError('ETA cache cleanup failed.');
        }
      }),
      userId: userId,
    );
  }
}
