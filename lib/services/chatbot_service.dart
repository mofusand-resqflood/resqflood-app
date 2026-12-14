import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../models/saved_topic.dart';
import 'topic_repository.dart';

enum ChatbotResponseStatus { answered, outsideProcedures, offline, error }

class ChatbotReply {
  const ChatbotReply({
    required this.status,
    required this.text,
    this.matchedTopics = const [],
  });

  final ChatbotResponseStatus status;
  final String text;
  final List<String> matchedTopics;
}

class _ApprovedProcedure {
  const _ApprovedProcedure({
    required this.id,
    required this.titleEn,
    required this.titleBm,
    required this.contentEn,
    required this.contentBm,
    required this.keywords,
  });

  final String id;
  final String titleEn;
  final String titleBm;
  final String contentEn;
  final String contentBm;
  final Set<String> keywords;
}

typedef ConnectivityChecker = Future<bool> Function();
typedef RemoteProcedureAsker = Future<String?> Function(
  String question,
  String groundedContext,
  bool isBm,
);

class ChatbotService {
  ChatbotService({
    ConnectivityChecker? isOnlineChecker,
    RemoteProcedureAsker? remoteAsker,
    TopicRepository? topicRepository,
  }) : _isOnlineChecker = isOnlineChecker ?? _defaultConnectivityCheck,
       _remoteAsker = remoteAsker,
       _topicRepository = topicRepository ?? TopicRepository();

  final ConnectivityChecker _isOnlineChecker;
  final RemoteProcedureAsker? _remoteAsker;
  final TopicRepository _topicRepository;

  static Future<bool> _defaultConnectivityCheck() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      return true;
    }
  }

  static const List<_ApprovedProcedure> _fallbackProcedures = [
    _ApprovedProcedure(
      id: 'food_safety',
      titleEn: 'Food Safety During Floods',
      titleBm: 'Keselamatan Makanan Semasa Banjir',
      contentEn:
          '1. Throw away any food that has come into contact with floodwater.\n'
          '2. Wash all cans and packages with soap and clean water before opening.\n'
          '3. Cook food thoroughly and eat it while it is still hot.\n'
          '4. Boil water before drinking if bottled water is unavailable.\n'
          '5. Keep food covered to prevent contamination.',
      contentBm:
          '1. Buang sebarang makanan yang telah terkena air banjir.\n'
          '2. Basuh semua tin dan bungkusan dengan sabun dan air bersih sebelum dibuka.\n'
          '3. Masak makanan dengan sempurna dan makan semasa masih panas.\n'
          '4. Didihkan air sebelum diminum jika air botol tidak tersedia.\n'
          '5. Pastikan makanan sentiasa bertutup untuk mengelakkan pencemaran.',
      keywords: {
        'food',
        'eat',
        'water',
        'drink',
        'drinking',
        'boil',
        'can',
        'cans',
        'spoiled',
        'contaminated',
        'cook',
        'makanan',
        'makan',
        'air',
        'minum',
        'didih',
        'tin',
        'rosak',
      },
    ),
    _ApprovedProcedure(
      id: 'first_aid',
      titleEn: 'Basic First Aid',
      titleBm: 'Pertolongan Cemas Asas',
      contentEn:
          '1. Ensure the scene is safe before helping others.\n'
          '2. Check for responsiveness and breathing.\n'
          '3. Apply firm pressure with a clean cloth to stop bleeding.\n'
          '4. Keep the injured person warm and comfortable.\n'
          '5. Call emergency services (999) immediately for serious injuries.',
      contentBm:
          '1. Pastikan tempat kejadian selamat sebelum membantu orang lain.\n'
          '2. Periksa tindak balas dan pernafasan mangsa.\n'
          '3. Tekan luka dengan kain bersih untuk menghentikan pendarahan.\n'
          '4. Pastikan mangsa sentiasa panas dan selesa.\n'
          '5. Hubungi perkhidmatan kecemasan (999) dengan segera untuk kecederaan serius.',
      keywords: {
        'first',
        'aid',
        'bleed',
        'bleeding',
        'wound',
        'cut',
        'injury',
        'injured',
        'breath',
        'breathing',
        'unconscious',
        '999',
        'cpr',
        'hurt',
        'pain',
        'pertolongan',
        'cemas',
        'luka',
        'darah',
        'pendarahan',
        'kecederaan',
        'pernafasan',
        'pengsan',
      },
    ),
    _ApprovedProcedure(
      id: 'pets',
      titleEn: 'Pets During Evacuation',
      titleBm: 'Haiwan Peliharaan Semasa Pemindahan',
      contentEn:
          '1. Never leave pets behind during an evacuation.\n'
          '2. Keep pets on a leash or in a secure carrier.\n'
          '3. Pack pet food, water, and medications for at least 3 days.\n'
          '4. Ensure pets wear collars with ID tags.\n'
          '5. Check which evacuation shelters accept pets.',
      contentBm:
          '1. Jangan sekali-kali meninggalkan haiwan peliharaan semasa pemindahan.\n'
          '2. Pastikan haiwan peliharaan diikat atau berada di dalam sangkar yang selamat.\n'
          '3. Sediakan makanan, air, dan ubat haiwan peliharaan untuk sekurang-kurangnya 3 hari.\n'
          '4. Pastikan haiwan peliharaan memakai kolar dengan tag pengenalan.\n'
          '5. Semak pusat pemindahan yang membenarkan haiwan peliharaan.',
      keywords: {
        'pet',
        'pets',
        'dog',
        'cat',
        'animal',
        'animals',
        'leash',
        'carrier',
        'collar',
        'haiwan',
        'peliharaan',
        'kucing',
        'anjing',
        'sangkar',
      },
    ),
    _ApprovedProcedure(
      id: 'evacuation',
      titleEn: 'Evacuation Guide',
      titleBm: 'Panduan Pemindahan',
      contentEn:
          '1. Evacuate immediately when ordered by authorities or if water levels rise rapidly.\n'
          '2. Turn off electricity, gas, and water main valves before leaving.\n'
          '3. Take your emergency kit, important documents, and medications.\n'
          '4. Avoid walking or driving through moving floodwater.\n'
          '5. Follow designated evacuation routes to the nearest relief center.',
      contentBm:
          '1. Berpindah dengan segera apabila diarahkan oleh pihak berkuasa atau jika paras air meningkat dengan cepat.\n'
          '2. Matikan suis utama elektrik, gas, dan air sebelum keluar.\n'
          '3. Bawa kit kecemasan, dokumen penting, dan ubat-ubatan anda.\n'
          '4. Elakkan berjalan atau memandu melalui air banjir yang mengalir.\n'
          '5. Ikuti laluan pemindahan yang ditetapkan ke pusat pemindahan terdekat.',
      keywords: {
        'evacuate',
        'evacuation',
        'leave',
        'shelter',
        'relief',
        'center',
        'centre',
        'pps',
        'electricity',
        'gas',
        'documents',
        'kit',
        'drive',
        'driving',
        'floodwater',
        'route',
        'routes',
        'flood',
        'pindah',
        'pemindahan',
        'pusat',
        'elektrik',
        'dokumen',
        'banjir',
        'laluan',
      },
    ),
  ];

  static const Set<String> _malayMarkers = {
    'apa',
    'bagaimana',
    'macam',
    'mana',
    'bila',
    'kenapa',
    'siapa',
    'saya',
    'kami',
    'kita',
    'untuk',
    'dan',
    'atau',
    'dengan',
    'semasa',
    'banjir',
    'air',
    'makanan',
    'pertolongan',
    'cemas',
    'pindah',
    'pemindahan',
    'haiwan',
    'kucing',
    'anjing',
    'luka',
    'darah',
    'boleh',
    'perlu',
    'cara',
    'selamat',
    'tolong',
    'hentikan',
    'pendarahan',
    'berpindah',
  };

  static const Set<String> _englishMarkers = {
    'what',
    'how',
    'when',
    'where',
    'why',
    'who',
    'should',
    'can',
    'could',
    'would',
    'the',
    'and',
    'for',
    'with',
    'during',
    'flood',
    'water',
    'food',
    'first',
    'aid',
    'evacuate',
    'evacuation',
    'pet',
    'pets',
    'dog',
    'cat',
    'bleeding',
    'stop',
    'safe',
    'safety',
    'help',
    'my',
    'our',
  };

  // Common words that must not count as a match, otherwise any question
  // (for example "what is the price of ...") would match a procedure.
  static const Set<String> _stopWords = {
    'the',
    'and',
    'for',
    'with',
    'are',
    'was',
    'were',
    'you',
    'your',
    'our',
    'his',
    'her',
    'its',
    'not',
    'but',
    'can',
    'could',
    'would',
    'should',
    'what',
    'when',
    'where',
    'why',
    'who',
    'how',
    'which',
    'that',
    'this',
    'these',
    'those',
    'from',
    'into',
    'out',
    'any',
    'all',
    'has',
    'have',
    'had',
    'will',
    'does',
    'did',
    'too',
    'also',
    'than',
    'then',
    'there',
    'their',
    'they',
    'them',
    'been',
    'being',
    'before',
    'after',
    'during',
    'until',
    'while',
    'about',
    'over',
    'under',
    'only',
    'some',
    'more',
    'most',
    'such',
    'each',
    'other',
    'may',
    'might',
    'must',
    'shall',
    'let',
    'get',
    'got',
    'make',
    'made',
    'use',
    'used',
    'one',
    'two',
    'three',
    'yang',
    'dan',
    'atau',
    'dengan',
    'untuk',
    'dari',
    'dalam',
    'pada',
    'ini',
    'itu',
    'ada',
    'tidak',
    'jika',
    'akan',
    'kepada',
    'oleh',
    'sebelum',
    'selepas',
    'semasa',
    'apa',
    'bagaimana',
    'bila',
    'mana',
    'siapa',
    'kenapa',
    'saya',
    'kami',
    'kita',
    'anda',
    'boleh',
    'perlu',
    'cara',
    'agar',
    'supaya',
    'sudah',
    'telah',
    'lebih',
    'semua',
    'setiap',
  };

  List<_ApprovedProcedure>? _cachedProcedures;

  /// Loads the approved procedures from the same saved topics that the
  /// resident can open offline. If they cannot be loaded, the built-in copy
  /// is used so the assistant still answers from approved text.
  Future<List<_ApprovedProcedure>> _loadProcedures() async {
    if (_cachedProcedures != null) return _cachedProcedures!;

    try {
      final topics = await _topicRepository.getSavedTopics();
      if (topics.isEmpty) {
        throw StateError('No saved topics found');
      }
      final fallbackById = {
        for (final item in _fallbackProcedures) item.id: item,
      };

      _cachedProcedures = topics.map((SavedTopic topic) {
        final tokens = <String>{
          ...?fallbackById[topic.id]?.keywords,
          ..._tokenize(
            '${topic.titleEn} ${topic.titleBm} '
            '${topic.contentEn} ${topic.contentBm}',
          ),
        };

        return _ApprovedProcedure(
          id: topic.id,
          titleEn: topic.titleEn,
          titleBm: topic.titleBm,
          contentEn: topic.contentEn,
          contentBm: topic.contentBm,
          keywords: tokens,
        );
      }).toList();
    } catch (e) {
      debugPrint('ChatbotService using built-in procedures fallback: $e');
      _cachedProcedures = _fallbackProcedures;
    }

    return _cachedProcedures!;
  }

  static Set<String> _tokenize(String text, {bool dropStopWords = true}) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where(
          (w) =>
              w.length >= (dropStopWords ? 3 : 2) &&
              !(dropStopWords && _stopWords.contains(w)),
        )
        .toSet();
  }

  static bool _resolveReplyLanguage(String question, {bool defaultBm = false}) {
    // Language words such as "what" or "apa" are stop words, so keep them here.
    final tokens = _tokenize(question, dropStopWords: false);
    final malayHits = tokens.intersection(_malayMarkers).length;
    final englishHits = tokens.intersection(_englishMarkers).length;

    if (malayHits > englishHits) return true;
    if (englishHits > malayHits) return false;
    return defaultBm;
  }

  Future<ChatbotReply> askProcedures(
    String rawQuestion, {
    bool? forceBm,
  }) async {
    final question = rawQuestion.trim();
    final defaultBm = forceBm ?? false;

    if (question.isEmpty) {
      return ChatbotReply(
        status: ChatbotResponseStatus.outsideProcedures,
        text: defaultBm
            ? 'Sila taip soalan keselamatan berkaitan pertolongan cemas, pemindahan, keselamatan makanan, atau haiwan peliharaan semasa banjir.'
            : 'Please enter a safety question related to flood first aid, evacuation, food safety, or pets.',
      );
    }

    final isBm = _resolveReplyLanguage(question, defaultBm: defaultBm);

    final online = await _isOnlineChecker();
    if (!online) {
      return ChatbotReply(
        status: ChatbotResponseStatus.offline,
        text: isBm
            ? 'Anda sedang di luar talian. Pembantu AI memerlukan sambungan internet, tetapi semua panduan kecemasan tersedia dalam tab Topik Disimpan.'
            : 'You are currently offline. The AI assistant needs an internet connection, but all approved emergency guides are available in Saved Topics.',
      );
    }

    try {
      final procedures = await _loadProcedures();
      final queryTokens = _tokenize(question);

      final scored = <({int score, _ApprovedProcedure procedure})>[];
      for (final proc in procedures) {
        final overlap = queryTokens.intersection(proc.keywords).length;
        if (overlap > 0) {
          scored.add((score: overlap, procedure: proc));
        }
      }

      scored.sort((a, b) => b.score.compareTo(a.score));

      if (scored.isEmpty) {
        return ChatbotReply(
          status: ChatbotResponseStatus.outsideProcedures,
          text: isBm
              ? 'Saya hanya boleh menjawab soalan berdasarkan prosedur kecemasan banjir yang diluluskan (Pertolongan Cemas, Panduan Pemindahan, Keselamatan Makanan, dan Haiwan Peliharaan). Sila semak Topik Disimpan atau hubungi 999 untuk kecemasan.'
              : 'I can only answer questions grounded in ResQFlood\'s approved emergency procedures (First Aid, Evacuation Guide, Food Safety, and Pets During Evacuation). Please check Saved Topics or call 999 in an emergency.',
        );
      }

      final topMatches = scored.take(2).map((e) => e.procedure).toList();
      final matchedTitles = topMatches
          .map((p) => isBm ? p.titleBm : p.titleEn)
          .toList();

      if (_remoteAsker != null) {
        final groundedContext = topMatches
            .map(
              (p) =>
                  '${isBm ? p.titleBm : p.titleEn}:\n'
                  '${isBm ? p.contentBm : p.contentEn}',
            )
            .join('\n\n');

        final remoteAnswer = await _remoteAsker(
          question,
          groundedContext,
          isBm,
        );
        if (remoteAnswer != null && remoteAnswer.trim().isNotEmpty) {
          return ChatbotReply(
            status: ChatbotResponseStatus.answered,
            text: remoteAnswer.trim(),
            matchedTopics: matchedTitles,
          );
        }
      }

      final buffer = StringBuffer();
      buffer.writeln(
        isBm
            ? 'Berdasarkan prosedur keselamatan banjir yang diluluskan:'
            : 'Based on ResQFlood\'s approved flood safety procedures:',
      );

      for (final proc in topMatches) {
        buffer.writeln();
        buffer.writeln('• ${isBm ? proc.titleBm : proc.titleEn}');
        buffer.writeln(isBm ? proc.contentBm : proc.contentEn);
      }

      return ChatbotReply(
        status: ChatbotResponseStatus.answered,
        text: buffer.toString().trim(),
        matchedTopics: matchedTitles,
      );
    } catch (_) {
      return ChatbotReply(
        status: ChatbotResponseStatus.error,
        text: isBm
            ? 'Maaf, berlaku ralat semasa memproses soalan anda. Sila cuba lagi atau buka Topik Disimpan untuk panduan luar talian.'
            : 'Sorry, something went wrong while checking the safety procedures. Please try again or open Saved Topics for offline guides.',
      );
    }
  }
}
