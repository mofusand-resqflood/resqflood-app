import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/auth/tactical_login_screen.dart';

void main() {
  Future<void> pumpLoginScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: TacticalLoginScreen(),
      ),
    );
  }

  Finder filledPinIndicators() {
    return find.byWidgetPredicate((widget) {
      if (widget is! Container) return false;
      final decoration = widget.decoration;
      return decoration is BoxDecoration &&
          decoration.shape == BoxShape.circle &&
          decoration.color == Colors.greenAccent;
    });
  }

  group('TacticalLoginScreen', () {
    testWidgets('displays responder login fields and keypad', (tester) async {
      await pumpLoginScreen(tester);

      expect(find.text('Responder Login'), findsOneWidget);
      expect(find.text('RESPONDER ACCESS'), findsOneWidget);
      expect(find.text('Station ID'), findsOneWidget);
      expect(find.text('Member ID'), findsOneWidget);
      expect(find.text('ENTER SIX-DIGIT PIN'), findsOneWidget);
      expect(find.text('SIGN IN'), findsOneWidget);

      for (var digit = 0; digit <= 9; digit++) {
        expect(find.text('$digit'), findsOneWidget);
      }
    });

    testWidgets('shows validation error when credentials are missing',
        (tester) async {
      await pumpLoginScreen(tester);

      await tester.tap(find.text('SIGN IN'));
      await tester.pump();

      expect(
        find.text(
          'Enter your Station ID, Member ID and six-digit PIN.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('PIN entry is limited to six digits', (tester) async {
      await pumpLoginScreen(tester);

      for (final digit in ['1', '2', '3', '4', '5', '6', '7']) {
        await tester.tap(find.text(digit));
      }
      await tester.pump();

      expect(filledPinIndicators(), findsNWidgets(6));
    });

    testWidgets('clear button removes all entered PIN digits',
        (tester) async {
      await pumpLoginScreen(tester);

      for (final digit in ['1', '2', '3']) {
        await tester.tap(find.text(digit));
      }
      await tester.pump();

      expect(filledPinIndicators(), findsNWidgets(3));

      await tester.tap(find.text('C'));
      await tester.pump();

      expect(filledPinIndicators(), findsNothing);
    });

    testWidgets('backspace removes only the last PIN digit',
        (tester) async {
      await pumpLoginScreen(tester);

      for (final digit in ['1', '2', '3']) {
        await tester.tap(find.text(digit));
      }
      await tester.pump();

      await tester.tap(find.text('⌫'));
      await tester.pump();

      expect(filledPinIndicators(), findsNWidgets(2));
    });
  });
}
