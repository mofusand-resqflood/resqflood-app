// ResQFlood | Shelter Manager | Chat: agency and district chat data
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/chat_message.dart';

/// Talks to Supabase for the agency chat (RQF-424).
///
/// Access rules are enforced by Row Level Security in the database
/// (see supabase/migrations/20261220000100_rqf424_agency_chat.sql): a manager
/// only ever receives channels of their own organisation or district.
///
/// The Supabase client is only touched when a method is called, so a screen
/// can be built in a test with a fake subclass of this service.
class ChatService {
  ChatService();

  static final ChatService instance = ChatService();

  SupabaseClient get _db => Supabase.instance.client;

  /// The signed-in user's id, or null when nobody is signed in.
  String? get currentUserId {
    try {
      return _db.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  Stream<List<ChatChannel>> watchChannels() {
    return _db.from('chat_channels').stream(primaryKey: ['id']).map((rows) {
      final list = rows.map((r) => ChatChannel.fromJson(r)).toList();
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return list;
    });
  }

  Stream<List<ChatMessage>> watchAllMessages() {
    return _db.from('chat_messages').stream(primaryKey: ['id']).map((rows) {
      final list = rows.map((r) => ChatMessage.fromJson(r)).toList();
      list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      return list;
    });
  }

  Future<Map<String, DateTime>> fetchReadMarkers() async {
    final userId = currentUserId;
    if (userId == null) return {};

    final rows = await _db
        .from('chat_channel_reads')
        .select('channel_id, last_read_at')
        .eq('user_id', userId);

    final map = <String, DateTime>{};
    for (final row in rows) {
      final channelId = row['channel_id']?.toString();
      final ts = DateTime.tryParse(row['last_read_at']?.toString() ?? '');
      if (channelId != null && ts != null) {
        map[channelId] = ts.toLocal();
      }
    }
    return map;
  }

  Future<void> markChannelRead(String channelId) async {
    final userId = currentUserId;
    if (userId == null) return;

    await _db.from('chat_channel_reads').upsert({
      'user_id': userId,
      'channel_id': channelId,
      'last_read_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'user_id,channel_id');
  }

  Future<void> sendMessage({
    required String channelId,
    required String body,
  }) async {
    final user = _db.auth.currentUser;
    if (user == null) throw Exception('Not signed in.');

    var senderName =
        user.userMetadata?['full_name']?.toString() ??
        user.phone ??
        'Shelter Manager';
    var senderRole = 'shelter_manager';

    try {
      final profile = await _db
          .from('profiles')
          .select('full_name, role')
          .eq('id', user.id)
          .maybeSingle();

      if (profile != null) {
        final fullName = profile['full_name']?.toString().trim() ?? '';
        if (fullName.isNotEmpty) senderName = fullName;
        senderRole = profile['role']?.toString() ?? senderRole;
      }
    } catch (_) {}

    await _db.from('chat_messages').insert({
      'channel_id': channelId,
      'sender_id': user.id,
      'sender_name': senderName,
      'sender_role': senderRole,
      'body': body.trim(),
    });
  }
}
