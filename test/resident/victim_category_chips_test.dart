import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/sos/widgets/victim_category_chips.dart';

Future<void> _pump(
  WidgetTester tester, {
  required List<String> selected,
  required ValueChanged<List<String>> onChanged,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: VictimCategoryChips(selected: selected, onChanged: onChanged),
      ),
    ),
  );
}

void main() {
  group('RQF-309 VictimCategoryChips', () {
    testWidgets('shows the five chips', (tester) async {
      await _pump(tester, selected: const [], onChanged: (_) {});

      for (final label in [
        'Elderly',
        'Child',
        'Disabled',
        'Pregnant',
        'Pets',
      ]) {
        expect(find.text(label), findsOneWidget);
      }

      expect(find.byType(FilterChip), findsNWidgets(5));
    });

    testWidgets('shows the selected chips as selected', (tester) async {
      await _pump(
        tester,
        selected: const ['elderly', 'pets'],
        onChanged: (_) {},
      );

      bool isSelected(String key) => tester
          .widget<FilterChip>(find.byKey(Key('victim_chip_$key')))
          .selected;

      expect(isSelected('elderly'), isTrue);
      expect(isSelected('pets'), isTrue);
      expect(isSelected('child'), isFalse);
      expect(isSelected('disabled'), isFalse);
      expect(isSelected('pregnant'), isFalse);
    });

    testWidgets('tapping a chip adds it in the standard order', (tester) async {
      List<String>? result;

      await _pump(
        tester,
        selected: const ['pets'],
        onChanged: (value) => result = value,
      );

      await tester.tap(find.byKey(const Key('victim_chip_elderly')));
      await tester.pump();

      expect(result, ['elderly', 'pets']);
    });

    testWidgets('tapping a selected chip removes it', (tester) async {
      List<String>? result;

      await _pump(
        tester,
        selected: const ['elderly', 'child'],
        onChanged: (value) => result = value,
      );

      await tester.tap(find.byKey(const Key('victim_chip_elderly')));
      await tester.pump();

      expect(result, ['child']);
    });
  });
}
