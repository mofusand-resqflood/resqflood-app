import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/rescue_case.dart';

class CaseService {
  static const _cacheKey = 'cached_rescue_cases';

  Stream<List<RescueCase>> getCases() {
    return Supabase.instance.client
        .from('cases')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .map((data) {
      final cases = data.map((json) => RescueCase.fromJson(json)).toList();

      // Sort by Priority (P1 -> P2 -> P3 -> P4)
      cases.sort((a, b) => a.priority.compareTo(b.priority));

      _cacheCases(cases);
      return cases;
    });
  }

  Future<void> _cacheCases(List<RescueCase> cases) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = jsonEncode(cases.map((e) => e.toJson()).toList());
    await prefs.setString(_cacheKey, jsonString);
  }

  Future<List<RescueCase>> getCachedCases() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_cacheKey);
    if (jsonString != null) {
      final List<dynamic> decoded = jsonDecode(jsonString);
      final cases = decoded.map((e) => RescueCase.fromJson(e)).toList();
      cases.sort((a, b) => a.priority.compareTo(b.priority));
      return cases;
    }
    return [];
  }
}