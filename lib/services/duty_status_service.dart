// ResQFlood | First Responder | Header
//
// RQF-360: saves and reads the signed-in responder's duty status.
// The server functions (migration 023) check that the caller is an
// approved responder and only ever touch the caller's own record.
 
import 'package:supabase_flutter/supabase_flutter.dart';
 
/// The team and station of the signed-in responder.
class MyTeamInfo {
  const MyTeamInfo({required this.teamName, required this.stationName});
 
  final String teamName;
  final String stationName;
}
 
/// Reads and updates the signed-in responder's saved On Duty / Off Duty
/// status. `true` means On Duty.
class DutyStatusService {
  DutyStatusService({SupabaseClient? client}) : _client = client;
 
  final SupabaseClient? _client;
 
  SupabaseClient get _supabase => _client ?? Supabase.instance.client;
 
  Future<bool> getMyDutyStatus() async {
    final result = await _supabase.rpc('get_my_duty_status');
    return _parse(result);
  }
 
  Future<bool> setMyDutyStatus(bool onDuty) async {
    final result = await _supabase.rpc(
      'set_my_duty_status',
      params: {'p_duty_status': onDuty ? 'on_duty' : 'off_duty'},
    );
    return _parse(result);
  }
 
  /// Returns null when the responder has no team yet.
  Future<MyTeamInfo?> getMyTeam() async {
    final result = await _supabase.rpc('get_my_team');
    if (result is! List || result.isEmpty) return null;
 
    final row = Map<String, dynamic>.from(result.first as Map);
    final team = (row['team_name'] as String?)?.trim() ?? '';
    final station = (row['station_name'] as String?)?.trim() ?? '';
    if (team.isEmpty) return null;
 
    return MyTeamInfo(teamName: team, stationName: station);
  }
 
  static bool _parse(dynamic result) {
    if (result == 'on_duty') return true;
    if (result == 'off_duty') return false;
    throw StateError('The server returned an invalid duty status.');
  }
}
 