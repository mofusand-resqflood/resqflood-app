import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/responder_shell.dart';
import 'package:resqflood_app/features/responder/shell/global_header.dart';

class _CounterPage extends StatefulWidget {
  const _CounterPage({required this.title});

  final String title;

  @override
  State<_CounterPage> createState() => _CounterPageState();
}

class _CounterPageState extends State<_CounterPage> {
  int count = 0;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.title),
          Text('Count: $count'),
          ElevatedButton(
            key: Key('${widget.title}_increment'),
            onPressed: () => setState(() => count++),
            child: const Text('Increment'),
          ),
        ],
      ),
    );
  }
}

Widget _buildShell({
  Widget? homePage,
  Widget? requestsPage,
  Widget? mapsPage,
  Widget? teamsPage,
}) {
  return MaterialApp(
    home: ResponderShell(
      homePage: homePage ?? const Text('Test Home Page'),
      requestsPage: requestsPage ?? const Text('Test Requests Page'),
      mapsPage: mapsPage ?? const Text('Test Maps Page'),
      teamsPage: teamsPage ?? const Text('Test Teams Page'),
      liveAlertsFeed: const SizedBox.shrink(),
      panicButton: const SizedBox.shrink(),
      networkIndicator: const SizedBox.shrink(),
    ),
  );
}

Finder _navigationLabel(String label) {
  return find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(label),
  );
}

void main() {
  group('RQF-358 ResponderShell', () {
    testWidgets('displays all five navigation tabs', (tester) async {
      await tester.pumpWidget(_buildShell());

      expect(_navigationLabel('Home'), findsOneWidget);
      expect(_navigationLabel('Requests'), findsOneWidget);
      expect(_navigationLabel('Maps'), findsOneWidget);
      expect(_navigationLabel('Teams'), findsOneWidget);
      expect(_navigationLabel('Reports'), findsOneWidget);
    });

    testWidgets('switches between all five tabs', (tester) async {
      await tester.pumpWidget(_buildShell());

      expect(find.text('Test Home Page'), findsOneWidget);

      await tester.tap(_navigationLabel('Requests'));
      await tester.pumpAndSettle();
      expect(find.text('Test Requests Page'), findsOneWidget);

      await tester.tap(_navigationLabel('Maps'));
      await tester.pumpAndSettle();
      expect(find.text('Test Maps Page'), findsOneWidget);

      await tester.tap(_navigationLabel('Teams'));
      await tester.pumpAndSettle();
      expect(find.text('Test Teams Page'), findsOneWidget);

      await tester.tap(_navigationLabel('Reports'));
      await tester.pumpAndSettle();
      expect(
        find.text('Responder reports and activity summaries will appear here.'),
        findsOneWidget,
      );

      await tester.tap(_navigationLabel('Home'));
      await tester.pumpAndSettle();
      expect(find.text('Test Home Page'), findsOneWidget);
    });

    testWidgets('retains tab state when switching tabs', (tester) async {
      await tester.pumpWidget(
        _buildShell(
          requestsPage: const _CounterPage(title: 'Requests Counter'),
          mapsPage: const _CounterPage(title: 'Maps Counter'),
        ),
      );

      await tester.tap(_navigationLabel('Requests'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('Requests Counter_increment')));
      await tester.pumpAndSettle();

      expect(find.text('Count: 1'), findsOneWidget);

      await tester.tap(_navigationLabel('Maps'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('Maps Counter_increment')));
      await tester.pumpAndSettle();

      expect(find.text('Count: 1'), findsOneWidget);

      await tester.tap(_navigationLabel('Requests'));
      await tester.pumpAndSettle();

      expect(find.text('Count: 1'), findsOneWidget);
    });

    testWidgets('keeps the global header visible on every tab', (tester) async {
      await tester.pumpWidget(_buildShell());

      for (final tab in ['Home', 'Requests', 'Maps', 'Teams', 'Reports']) {
        await tester.tap(_navigationLabel(tab));
        await tester.pumpAndSettle();

        expect(find.byType(GlobalHeader), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(GlobalHeader),
            matching: find.text(tab),
          ),
          findsOneWidget,
        );

        expect(find.byTooltip('Lock screen'), findsOneWidget);
        expect(find.byTooltip('Responder Profile'), findsOneWidget);
        expect(find.byTooltip('Sign Out'), findsOneWidget);
      }
    });

    testWidgets('renders without overflow on a small phone', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_buildShell());
      await tester.pumpAndSettle();

      expect(find.byType(ResponderShell), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders without overflow on a large phone', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_buildShell());
      await tester.pumpAndSettle();

      expect(find.byType(ResponderShell), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}