import 'package:supabase_flutter/supabase_flutter.dart';

/// Reads and updates the signed-in responder's persistent duty status.
class DutyStatusService {
  DutyStatusService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  Future<bool> getMyDutyStatus() async {
    final result = await _supabase.rpc('get_my_duty_status');

    if (result == 'on_duty') return true;
    if (result == 'off_duty') return false;

    throw StateError('The server returned an invalid duty status.');
  }

  Future<bool> setMyDutyStatus(bool onDuty) async {
    final result = await _supabase.rpc(
      'set_my_duty_status',
      params: {'p_duty_status': onDuty ? 'on_duty' : 'off_duty'},
    );

    if (result == 'on_duty') return true;
    if (result == 'off_duty') return false;

    throw StateError('The server returned an invalid duty status.');
  }
}
