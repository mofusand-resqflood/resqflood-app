class SavedTopic {
  final String id;
  final String titleEn;
  final String titleBm;
  final String contentEn;
  final String contentBm;

  SavedTopic({
    required this.id,
    required this.titleEn,
    required this.titleBm,
    required this.contentEn,
    required this.contentBm,
  });

  factory SavedTopic.fromJson(Map<String, dynamic> json) {
    return SavedTopic(
      id: json['id'] ?? '',
      titleEn: json['title_en'] ?? '',
      titleBm: json['title_bm'] ?? '',
      contentEn: json['content_en'] ?? '',
      contentBm: json['content_bm'] ?? '',
    );
  }
}
