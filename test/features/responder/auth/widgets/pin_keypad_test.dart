import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/auth/widgets/pin_keypad.dart';

void main() {
  group('PinKeypad', () {
    testWidgets('displays all ten digits, clear and backspace', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PinKeypad(
              onDigit: _noopDigit,
              onBackspace: _noop,
              onClear: _noop,
            ),
          ),
        ),
      );

      for (var digit = 0; digit <= 9; digit++) {
        expect(find.text('$digit'), findsOneWidget);
      }

      expect(find.text('C'), findsOneWidget);
      expect(find.text('⌫'), findsOneWidget);
    });

    testWidgets('digit buttons call onDigit with the selected digit', (
      tester,
    ) async {
      String? selectedDigit;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PinKeypad(
              onDigit: (digit) => selectedDigit = digit,
              onBackspace: _noop,
              onClear: _noop,
            ),
          ),
        ),
      );

      await tester.tap(find.text('5'));
      expect(selectedDigit, '5');

      await tester.tap(find.text('0'));
      expect(selectedDigit, '0');
    });

    testWidgets('clear button calls onClear', (tester) async {
      var cleared = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PinKeypad(
              onDigit: _noopDigit,
              onBackspace: _noop,
              onClear: () => cleared = true,
            ),
          ),
        ),
      );

      await tester.tap(find.text('C'));
      expect(cleared, isTrue);
    });

    testWidgets('backspace button calls onBackspace', (tester) async {
      var deleted = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PinKeypad(
              onDigit: _noopDigit,
              onBackspace: () => deleted = true,
              onClear: _noop,
            ),
          ),
        ),
      );

      await tester.tap(find.text('⌫'));
      expect(deleted, isTrue);
    });

    testWidgets('disabled keypad does not accept input', (tester) async {
      var digitCalled = false;
      var clearCalled = false;
      var backspaceCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PinKeypad(
              enabled: false,
              onDigit: (_) => digitCalled = true,
              onBackspace: () => backspaceCalled = true,
              onClear: () => clearCalled = true,
            ),
          ),
        ),
      );

      await tester.tap(find.text('1'));
      await tester.tap(find.text('C'));
      await tester.tap(find.text('⌫'));

      expect(digitCalled, isFalse);
      expect(clearCalled, isFalse);
      expect(backspaceCalled, isFalse);
    });
  });
}

void _noop() {}

void _noopDigit(String digit) {}
