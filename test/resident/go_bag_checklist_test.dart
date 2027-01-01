// RQF-340: offline flood readiness / go-bag checklist (English and BM).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/chatbot/topic_detail_screen.dart';
import 'package:resqflood_app/models/saved_topic.dart';
import 'package:resqflood_app/services/topic_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _prefsKey = 'go_bag_checked_items_v1';

SavedTopic _topic(String id) => SavedTopic(
  id: id,
  titleEn: 'Evacuation Guide',
  titleBm: 'Panduan Pemindahan',
  contentEn: 'English guide text',
  contentBm: 'Teks panduan BM',
);

Future<void> _open(WidgetTester tester, {String id = 'evacuation'}) async {
  // Real file reads do not finish inside the fake test clock, so load the
  // bundled file first. The screen then gets it from the cache.
  await tester.runAsync(
    () => rootBundle.loadString('assets/topics/evacuation.json'),
  );
  await tester.pumpWidget(
    MaterialApp(home: TopicDetailScreen(topic: _topic(id))),
  );
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

Future<void> _tick(WidgetTester tester, String itemId) async {
  final finder = find.byKey(Key('goBagItem_$itemId'));
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

bool _isTicked(WidgetTester tester, String itemId) => tester
    .widget<CheckboxListTile>(find.byKey(Key('goBagItem_$itemId')))
    .value!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Go-bag checklist data', () {
    test(
      'has the five essential groups in English and Bahasa Melayu',
      () async {
        final groups = await TopicRepository().getGoBagChecklist();

        expect(
          groups.map((g) => g.id),
          containsAll(['documents', 'medicine', 'power', 'food', 'hygiene']),
        );
        for (final g in groups) {
          expect(g.titleEn.trim(), isNotEmpty, reason: g.id);
          expect(g.titleBm.trim(), isNotEmpty, reason: g.id);
          expect(g.items, isNotEmpty, reason: g.id);
          for (final item in g.items) {
            expect(item.labelEn.trim(), isNotEmpty, reason: item.id);
            expect(item.labelBm.trim(), isNotEmpty, reason: item.id);
            expect(item.labelBm, isNot(item.labelEn), reason: item.id);
          }
        }
      },
    );

    test('every item id is unique, so saved ticks never clash', () async {
      final groups = await TopicRepository().getGoBagChecklist();
      final ids = [for (final g in groups) ...g.items.map((i) => i.id)];

      expect(ids, isNotEmpty);
      expect(ids.toSet().length, ids.length);
    });

    test(
      'the evacuation guide text still loads next to the checklist',
      () async {
        final topics = await TopicRepository().getSavedTopics();
        final evacuation = topics.firstWhere((t) => t.id == 'evacuation');

        expect(evacuation.titleEn, isNotEmpty);
        expect(evacuation.contentBm, isNotEmpty);
      },
    );
  });

  group('Go-bag checklist screen', () {
    testWidgets('shows the checklist on the evacuation guide only', (
      tester,
    ) async {
      await _open(tester);
      expect(find.byKey(const Key('goBagChecklistSection')), findsOneWidget);
      expect(find.text('Go-Bag Checklist'), findsOneWidget);

      await _open(tester, id: 'pets');
      expect(find.byKey(const Key('goBagChecklistSection')), findsNothing);
    });

    testWidgets('switches between English and Bahasa Melayu', (tester) async {
      await _open(tester);
      expect(find.text('Go-Bag Checklist'), findsOneWidget);
      expect(find.text('Important Documents'), findsOneWidget);

      await tester.tap(find.byKey(const Key('topicLanguageToggleButton')));
      await tester.pumpAndSettle();

      expect(find.text('Senarai Semak Beg Sedia'), findsOneWidget);
      expect(find.text('Dokumen Penting'), findsOneWidget);
      expect(find.text('Important Documents'), findsNothing);

      await tester.tap(find.byKey(const Key('topicLanguageToggleButton')));
      await tester.pumpAndSettle();
      expect(find.text('Important Documents'), findsOneWidget);
    });

    testWidgets('a tick is saved on the phone and kept after reopening', (
      tester,
    ) async {
      await _open(tester);
      await _tick(tester, 'pwr_bank');

      expect(_isTicked(tester, 'pwr_bank'), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(_prefsKey), ['pwr_bank']);

      // Close the screen and open it again (a new screen, same phone storage).
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await _open(tester);

      expect(_isTicked(tester, 'pwr_bank'), isTrue);
      expect(find.textContaining('1 of'), findsOneWidget);
    });

    testWidgets('ticks stay when the language changes', (tester) async {
      await _open(tester);
      await _tick(tester, 'doc_ic');

      await tester.scrollUntilVisible(
        find.byKey(const Key('topicLanguageToggleButton')),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('topicLanguageToggleButton')));
      await tester.pumpAndSettle();

      expect(_isTicked(tester, 'doc_ic'), isTrue);
      expect(find.textContaining('1 daripada'), findsOneWidget);
    });

    testWidgets('untick and reset clear the saved ticks', (tester) async {
      SharedPreferences.setMockInitialValues({
        _prefsKey: ['doc_ic', 'med_first_aid'],
      });
      await _open(tester);
      expect(find.textContaining('2 of'), findsOneWidget);

      await _tick(tester, 'doc_ic');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(_prefsKey), ['med_first_aid']);

      await tester.scrollUntilVisible(
        find.byKey(const Key('goBagResetButton')),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('goBagResetButton')));
      await tester.pumpAndSettle();

      expect(prefs.getStringList(_prefsKey), isNull);
      expect(find.textContaining('0 of'), findsOneWidget);
    });
  });
}
