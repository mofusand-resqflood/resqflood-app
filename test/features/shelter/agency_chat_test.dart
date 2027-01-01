// RQF-424 | Shelter Manager agency chat
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/chat/chat_screen.dart';
import 'package:resqflood_app/models/chat_message.dart';
import 'package:resqflood_app/services/chat_service.dart';
import 'package:resqflood_app/services/thread_summary_service.dart';

class _FakeChatService extends ChatService {
  _FakeChatService({
    required this.channels,
    List<ChatMessage> messages = const [],
    Map<String, DateTime> reads = const {},
    this.failToLoad = false,
  }) : _reads = Map.of(reads) {
    _messageList.addAll(messages);
  }

  final List<ChatChannel> channels;
  final bool failToLoad;
  final Map<String, DateTime> _reads;
  final List<ChatMessage> _messageList = [];
  final _messageController = StreamController<List<ChatMessage>>.broadcast(
    sync: true,
  );

  final List<String> markedRead = [];
  final List<({String channelId, String body})> sent = [];

  @override
  String? get currentUserId => 'me';

  @override
  Stream<List<ChatChannel>> watchChannels() {
    if (failToLoad) return Stream.error(Exception('boom'));
    return Stream.value(channels);
  }

  @override
  Stream<List<ChatMessage>> watchAllMessages() {
    late final StreamController<List<ChatMessage>> out;
    StreamSubscription<List<ChatMessage>>? sub;
    out = StreamController<List<ChatMessage>>(
      sync: true,
      onListen: () {
        out.add(List.of(_messageList));
        sub = _messageController.stream.listen(out.add);
      },
      onCancel: () => sub?.cancel(),
    );
    return out.stream;
  }

  void arrive(ChatMessage m) {
    _messageList.add(m);
    _messageController.add(List.of(_messageList));
  }

  @override
  Future<Map<String, DateTime>> fetchReadMarkers() async => _reads;

  @override
  Future<void> markChannelRead(String channelId) async {
    markedRead.add(channelId);
  }

  @override
  Future<void> sendMessage({
    required String channelId,
    required String body,
  }) async {
    sent.add((channelId: channelId, body: body.trim()));
  }
}

class _FakeThreadSummaryService extends ThreadSummaryService {
  _FakeThreadSummaryService({
    this.replies = const [
      'We are checking the water supply.',
      'Please share the latest shelter update.',
      'We will coordinate additional support.',
    ],
  });

  final List<String> replies;

  @override
  Future<ThreadSummary> generate({required String channelId}) async {
    return ThreadSummary(
      summaryText:
          'Water supply is being monitored.\n'
          'Shelter teams are coordinating resources.\n'
          'Further updates are being requested.',
      messageCount: 5,
      usedAi: true,
      quickReplies: replies,
    );
  }
}

const _agency = ChatChannel(
  id: 'ch-agency',
  name: 'Red Crescent Agency',
  description: 'Agency coordination channel',
  channelType: 'agency',
  organisationId: 'org-1',
);

const _district = ChatChannel(
  id: 'ch-district',
  name: 'Shah Alam District',
  description: 'District shelter managers channel',
  channelType: 'district',
  district: 'Shah Alam',
);

ChatMessage _msg(
  String id,
  String channelId,
  String body, {
  String sender = 'other',
  DateTime? at,
}) {
  return ChatMessage(
    id: id,
    channelId: channelId,
    senderId: sender,
    senderName: sender == 'me' ? 'Me' : 'Aina',
    senderRole: 'shelter_manager',
    body: body,
    createdAt: at ?? DateTime.now(),
  );
}

Future<void> _open(
  WidgetTester tester,
  _FakeChatService service, {
  ThreadSummaryService? summaryService,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ChatScreen(service: service, summaryService: summaryService),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  group('RQF-424 models', () {
    test('ChatChannel reads a database row', () {
      final c = ChatChannel.fromJson({
        'id': 'c1',
        'name': 'Shah Alam District',
        'channel_type': 'district',
        'district': 'Shah Alam',
        'description': 'District managers',
        'created_at': '2026-12-19T10:00:00Z',
      });
      expect(c.isDistrict, isTrue);
      expect(c.isAgency, isFalse);
      expect(c.district, 'Shah Alam');
      expect(c.createdAt, isNotNull);
    });

    test('ChatChannel defaults to an agency channel', () {
      final c = ChatChannel.fromJson({'id': 'c2', 'name': 'Mercy'});
      expect(c.isAgency, isTrue);
      expect(c.description, '');
    });

    test('ChatMessage reads a database row with safe defaults', () {
      final m = ChatMessage.fromJson({
        'id': 'm1',
        'channel_id': 'c1',
        'sender_id': 'u1',
        'body': 'Stock running low',
        'created_at': '2026-12-19T18:05:37Z',
      });
      expect(m.senderName, 'Manager');
      expect(m.senderRole, 'shelter_manager');
      expect(m.body, 'Stock running low');
    });
  });

  group('RQF-424 personal data check', () {
    test('blocks NRIC numbers, phone numbers and sensitive words', () {
      expect(containsVictimPersonalData('IC 900101-14-5678'), isTrue);
      expect(containsVictimPersonalData('900101145678'), isTrue);
      expect(containsVictimPersonalData('call 012-345 6789'), isTrue);
      expect(containsVictimPersonalData('+60123456789'), isTrue);
      expect(containsVictimPersonalData('her NRIC is missing'), isTrue);
      expect(containsVictimPersonalData('medical record attached'), isTrue);
    });

    test('allows normal operational messages', () {
      expect(containsVictimPersonalData('Stock running low'), isFalse);
      expect(
        containsVictimPersonalData('Need 40 blankets and 20 water crates'),
        isFalse,
      );
      expect(containsVictimPersonalData('Shelter at 85% capacity'), isFalse);
    });
  });

  group('RQF-424 ChatScreen', () {
    testWidgets('shows the privacy warning and both channels', (tester) async {
      await _open(tester, _FakeChatService(channels: [_agency, _district]));

      expect(find.text(chatPrivacyWarning), findsOneWidget);
      expect(find.text('Red Crescent Agency'), findsWidgets);
      expect(find.text('Shah Alam District'), findsOneWidget);
      expect(find.text('Agency'), findsOneWidget);
      expect(find.text('District'), findsOneWidget);
    });

    testWidgets('shows an unread badge on a channel and clears it on open', (
      tester,
    ) async {
      final service = _FakeChatService(
        channels: [_agency, _district],
        messages: [
          _msg('1', 'ch-district', 'Road to PPS closed'),
          _msg('2', 'ch-district', 'Boats needed'),
          _msg('3', 'ch-agency', 'My own note', sender: 'me'),
        ],
      );
      await _open(tester, service);

      // The agency channel is open first, so only the district one is unread.
      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.text('Shah Alam District'));
      await tester.pump();

      expect(service.markedRead, contains('ch-district'));
      expect(find.text('2'), findsNothing);
      expect(find.text('Road to PPS closed'), findsOneWidget);
      expect(find.text('Boats needed'), findsOneWidget);
    });

    testWidgets('only shows messages of the selected channel', (tester) async {
      await _open(
        tester,
        _FakeChatService(
          channels: [_agency, _district],
          messages: [
            _msg('1', 'ch-agency', 'Agency only note'),
            _msg('2', 'ch-district', 'District only note'),
          ],
        ),
      );

      expect(find.text('Agency only note'), findsOneWidget);
      expect(find.text('District only note'), findsNothing);

      await tester.tap(find.text('Shah Alam District'));
      await tester.pump();

      expect(find.text('Agency only note'), findsNothing);
      expect(find.text('District only note'), findsOneWidget);
    });

    testWidgets('a new message appears in real time', (tester) async {
      final service = _FakeChatService(channels: [_agency, _district]);
      await _open(tester, service);

      expect(
        find.text('No messages yet. Send a message to start.'),
        findsOneWidget,
      );

      service.arrive(_msg('9', 'ch-agency', 'Convoy has left the depot'));
      await tester.pump();

      expect(find.text('Convoy has left the depot'), findsOneWidget);
    });

    testWidgets('sends a normal message to the selected channel', (
      tester,
    ) async {
      final service = _FakeChatService(channels: [_agency, _district]);
      await _open(tester, service);

      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        '  Need 40 blankets  ',
      );
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pump();
      await tester.pump();

      expect(service.sent.length, 1);
      expect(service.sent.single.channelId, 'ch-agency');
      expect(service.sent.single.body, 'Need 40 blankets');
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('chat_input_field')))
            .controller!
            .text,
        isEmpty,
      );
    });

    testWidgets('blocks a message that contains victim personal data', (
      tester,
    ) async {
      final service = _FakeChatService(channels: [_agency, _district]);
      await _open(tester, service);

      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'Family IC 900101-14-5678 needs a bed',
      );
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();

      expect(find.text('Message blocked'), findsOneWidget);
      expect(service.sent, isEmpty);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Message blocked'), findsNothing);
    });

    testWidgets('shows three AI suggestions and sends a tapped reply', (
      tester,
    ) async {
      final service = _FakeChatService(channels: [_agency, _district]);
      await _open(tester, service, summaryService: _FakeThreadSummaryService());

      await tester.tap(find.byKey(const Key('thread_summary_generate')));
      await tester.pumpAndSettle();

      expect(find.text('Suggested replies'), findsOneWidget);
      expect(find.byKey(const Key('quick_reply_0')), findsOneWidget);
      expect(find.byKey(const Key('quick_reply_1')), findsOneWidget);
      expect(find.byKey(const Key('quick_reply_2')), findsOneWidget);

      await tester.tap(find.byKey(const Key('quick_reply_1')));
      await tester.pumpAndSettle();

      expect(service.sent, hasLength(1));
      expect(service.sent.single.channelId, 'ch-agency');
      expect(
        service.sent.single.body,
        'Please share the latest shelter update.',
      );
    });

    testWidgets('suggested reply preserves manually typed draft', (
      tester,
    ) async {
      final service = _FakeChatService(channels: [_agency, _district]);
      await _open(tester, service, summaryService: _FakeThreadSummaryService());

      await tester.tap(find.byKey(const Key('thread_summary_generate')));
      await tester.pumpAndSettle();

      final input = find.byKey(const Key('chat_input_field'));
      await tester.enterText(input, 'My unsent operational update');

      await tester.tap(find.byKey(const Key('quick_reply_0')));
      await tester.pumpAndSettle();

      expect(service.sent, hasLength(1));
      expect(service.sent.single.body, 'We are checking the water supply.');
      expect(
        tester.widget<TextField>(input).controller!.text,
        'My unsent operational update',
      );
    });

    testWidgets('privacy guard blocks an unsafe suggested reply', (
      tester,
    ) async {
      final service = _FakeChatService(channels: [_agency, _district]);
      await _open(
        tester,
        service,
        summaryService: _FakeThreadSummaryService(
          replies: const [
            'Call 012-345 6789 for the victim details.',
            'Please share the latest shelter update.',
            'We will coordinate additional support.',
          ],
        ),
      );

      await tester.tap(find.byKey(const Key('thread_summary_generate')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('quick_reply_0')));
      await tester.pumpAndSettle();

      expect(find.text('Message blocked'), findsOneWidget);
      expect(service.sent, isEmpty);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('Message blocked'), findsNothing);
    });

    testWidgets('says so when the chat cannot be loaded', (tester) async {
      await _open(
        tester,
        _FakeChatService(channels: const [], failToLoad: true),
      );

      expect(find.textContaining('Could not load chat'), findsOneWidget);
    });
  });
}
