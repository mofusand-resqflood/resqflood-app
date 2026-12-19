import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/chat_message.dart';

class ChatService {
  ChatService._();
  static final ChatService instance = ChatService._();

  SupabaseClient get _db => Supabase.instance.client;

  Stream<List<ChatChannel>> watchChannels() {
    return _db.from('chat_channels').stream(primaryKey: ['id']).map((rows) {
      final list = rows.map((r) => ChatChannel.fromJson(r)).toList();
      list.sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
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
    final userId = _db.auth.currentUser?.id;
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
    final userId = _db.auth.currentUser?.id;
    if (userId == null) return;

    await _db.from('chat_channel_reads').upsert(
      {
        'user_id': userId,
        'channel_id': channelId,
        'last_read_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'user_id,channel_id',
    );
  }

  Future<void> sendMessage({
    required String channelId,
    required String body,
  }) async {
    final user = _db.auth.currentUser;
    if (user == null) throw Exception('Not signed in.');

    String senderName =
        user.userMetadata?['full_name']?.toString() ??
            user.phone ??
            'Shelter Manager';
    String senderRole = 'shelter_manager';

    try {
      final profile = await _db
          .from('profiles')
          .select('full_name, role')
          .eq('id', user.id)
          .maybeSingle();

      if (profile != null) {
        senderName = profile['full_name']?.toString() ?? senderName;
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