class ChatChannel {
  final String id;
  final String name;
  final String description;
  final String channelType; // 'district' | 'agency'
  final String? organisationId;
  final String? district;
  final DateTime? createdAt;

  const ChatChannel({
    required this.id,
    required this.name,
    required this.description,
    required this.channelType,
    this.organisationId,
    this.district,
    this.createdAt,
  });

  factory ChatChannel.fromJson(Map<String, dynamic> json) {
    final created = json['created_at'];
    return ChatChannel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Channel',
      description: json['description']?.toString() ?? '',
      channelType: (json['channel_type'] ?? json['type'] ?? 'agency')
          .toString(),
      organisationId: json['organisation_id']?.toString(),
      district: json['district']?.toString(),
      createdAt: created == null
          ? null
          : DateTime.tryParse(created.toString())?.toLocal(),
    );
  }

  bool get isDistrict => channelType == 'district';
  bool get isAgency => channelType == 'agency';
}

class ChatMessage {
  final String id;
  final String channelId;
  final String senderId;
  final String senderName;
  final String senderRole;
  final String body;
  final DateTime createdAt;

  const ChatMessage({
    required this.id,
    required this.channelId,
    required this.senderId,
    required this.senderName,
    required this.senderRole,
    required this.body,
    required this.createdAt,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final created = json['created_at'];
    return ChatMessage(
      id: json['id']?.toString() ?? '',
      channelId: json['channel_id']?.toString() ?? '',
      senderId: json['sender_id']?.toString() ?? '',
      senderName: json['sender_name']?.toString() ?? 'Manager',
      senderRole: json['sender_role']?.toString() ?? 'shelter_manager',
      body: json['body']?.toString() ?? '',
      createdAt: created == null
          ? DateTime.now()
          : DateTime.tryParse(created.toString())?.toLocal() ?? DateTime.now(),
    );
  }
}
