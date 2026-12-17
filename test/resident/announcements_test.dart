// RQF-306: official announcements from coordinators, with an offline copy.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/dashboard/widgets/announcements_card.dart';
import 'package:resqflood_app/models/announcement.dart';
import 'package:resqflood_app/services/announcement_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeService extends AnnouncementService {
  _FakeService({this.live, this.cached, this.fail = false});

  final List<Announcement>? live;
  final Announcement? cached;
  final bool fail;

  @override
  Stream<List<Announcement>> getLatestAnnouncements() => fail
      ? Stream<List<Announcement>>.error(StateError('offline'))
      : Stream.value(live ?? const []);

  @override
  Future<Announcement?> getCachedAnnouncement() async => cached;
}

Announcement _a(String id, String title) => Announcement(
  id: id,
  title: title,
  message: 'Message $id',
  authorName: 'Coordinator',
  authorRole: 'Coordinator',
  createdAt: DateTime.utc(2026, 12, 15, 8),
);

Future<void> _show(WidgetTester tester, AnnouncementService service) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: AnnouncementsCard(announcementService: service),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('RQF-306 Announcement model', () {
    test('reads the database row', () {
      final a = Announcement.fromJson({
        'id': '7',
        'title': 'Road closed',
        'body': 'Use Jalan Utama',
        'published_at': '2026-12-15T08:00:00Z',
      });
      expect(a.title, 'Road closed');
      expect(a.message, 'Use Jalan Utama');
      expect(a.authorName, 'Coordinator');
      expect(a.createdAt.toUtc().hour, 8);
    });

    test('toJson and fromJson round trip (used for the offline copy)', () {
      final back = Announcement.fromJson(_a('1', 'Hello').toJson());
      expect(back.id, '1');
      expect(back.title, 'Hello');
      expect(back.message, 'Message 1');
    });
  });

  group('RQF-306 saved announcement', () {
    test('reads back what was saved', () async {
      SharedPreferences.setMockInitialValues({
        'cached_latest_announcement': jsonEncode(_a('9', 'Saved').toJson()),
      });
      final cached = await AnnouncementService().getCachedAnnouncement();
      expect(cached?.title, 'Saved');
    });

    test('returns nothing when nothing is saved', () async {
      expect(await AnnouncementService().getCachedAnnouncement(), isNull);
    });

    test('returns nothing for a broken saved value', () async {
      SharedPreferences.setMockInitialValues({
        'cached_latest_announcement': 'not json',
      });
      expect(await AnnouncementService().getCachedAnnouncement(), isNull);
    });
  });

  group('RQF-306 From Coordinators card', () {
    testWidgets('shows the latest announcements', (tester) async {
      await _show(
        tester,
        _FakeService(live: [_a('1', 'First'), _a('2', 'Second')]),
      );
      expect(find.text('From Coordinators'), findsOneWidget);
      expect(find.text('First'), findsOneWidget);
      expect(find.text('Second'), findsOneWidget);
      expect(find.text('Offline'), findsNothing);
    });

    testWidgets('shows at most 3 announcements', (tester) async {
      await _show(
        tester,
        _FakeService(live: [for (var i = 1; i <= 5; i++) _a('$i', 'T$i')]),
      );
      expect(find.text('T1'), findsOneWidget);
      expect(find.text('T3'), findsOneWidget);
      expect(find.text('T4'), findsNothing);
    });

    testWidgets('a new announcement appears when it arrives', (tester) async {
      final controller = StreamController<List<Announcement>>();
      addTearDown(controller.close);
      final service = _StreamService(controller.stream);
      await _show(tester, service);

      controller.add([_a('1', 'Old')]);
      await tester.pumpAndSettle();
      expect(find.text('Old'), findsOneWidget);

      controller.add([_a('2', 'Brand new'), _a('1', 'Old')]);
      await tester.pumpAndSettle();
      expect(find.text('Brand new'), findsOneWidget);
    });

    testWidgets('offline: the last saved announcement stays visible', (
      tester,
    ) async {
      await _show(tester, _FakeService(fail: true, cached: _a('5', 'Saved')));
      expect(find.text('Saved'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(find.textContaining('Showing the last saved'), findsOneWidget);
    });

    testWidgets('offline with nothing saved says it cannot load', (
      tester,
    ) async {
      await _show(tester, _FakeService(fail: true));
      expect(find.text('Unable to load announcements.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('online with no announcements says so', (tester) async {
      await _show(tester, _FakeService(live: const []));
      expect(find.text('No announcements available yet.'), findsOneWidget);
    });
  });
}

class _StreamService extends AnnouncementService {
  _StreamService(this._stream);
  final Stream<List<Announcement>> _stream;

  @override
  Stream<List<Announcement>> getLatestAnnouncements() => _stream;

  @override
  Future<Announcement?> getCachedAnnouncement() async => null;
}
