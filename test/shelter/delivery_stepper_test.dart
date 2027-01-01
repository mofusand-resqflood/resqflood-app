// ResQFlood | Shelter Manager | RQF-422 Delivery stepper
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/deliver/widgets/delivery_stepper.dart';
import 'package:resqflood_app/features/shelter/home/widgets/active_delivery_card.dart';
import 'package:resqflood_app/models/convoy.dart';
import 'package:resqflood_app/services/convoy_service.dart';

/// Fake "database": holds one convoy, applies the same forward-only rule as
/// ConvoyService.updateStep, and pushes every change to all listeners
/// (like Supabase real time does for the Deliver tab and the Home card).
class _FakeConvoyBackend {
  _FakeConvoyBackend(this._convoy);

  Convoy _convoy;
  final _controller = StreamController<Convoy?>.broadcast();
  int saves = 0;

  Stream<Convoy?> watch() async* {
    yield _convoy.isActive ? _convoy : null;
    yield* _controller.stream;
  }

  Future<ConvoyStep> updateStep(String convoyId, int stepOrder) async {
    final blocked = ConvoyService.checkStepChange(
      reached: _convoy.currentStep,
      requested: stepOrder,
    );
    if (blocked != null) throw ConvoyStepException(blocked);
    saves++;
    final saved = ConvoyStep(
      stepOrder: stepOrder,
      label: kDeliveryStepNames[stepOrder - 1],
      status: 'arrived',
      updatedAt: DateTime(2026, 12, 12, 10, stepOrder),
    );
    final steps = [
      for (final s in _convoy.steps) s.stepOrder == stepOrder ? saved : s,
    ];
    _convoy = _convoy.copyWith(
      status: ConvoyService.laterConvoyStatus(
        _convoy.status,
        ConvoyService.convoyStatusForStep(stepOrder),
      ),
      steps: steps,
    );
    _controller.add(_convoy.isActive ? _convoy : null);
    return saved;
  }

  Future<void> close() => _controller.close();
}

Convoy _newConvoy() {
  return Convoy(
    id: 'c-422',
    code: 'CV-422',
    status: 'planned',
    driverNames: const ['Aiman'],
    steps: [
      for (var i = 1; i <= 5; i++)
        ConvoyStep(
          stepOrder: i,
          label: kDeliveryStepNames[i - 1],
          status: 'pending',
        ),
    ],
  );
}

Future<void> _confirmStep(WidgetTester tester, int order) async {
  // Close the last "saved" message so it does not cover the steps.
  ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
      .removeCurrentSnackBar();
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(Key('delivery_step_$order')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('delivery_step_$order')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('delivery_step_confirm_yes')));
  await tester.pumpAndSettle();
}

void main() {
  group('ConvoyService rules', () {
    test('step names are the 5 assumed names in one constant', () {
      expect(kDeliveryStepNames, [
        'Loaded',
        'Departed Depot',
        'In Transit',
        'Arrived at PPS',
        'Delivered',
      ]);
      expect(Convoy.totalSteps, 5);
    });

    test('only the next step is allowed', () {
      expect(ConvoyService.checkStepChange(reached: 0, requested: 1), isNull);
      expect(ConvoyService.checkStepChange(reached: 2, requested: 3), isNull);
    });

    test('skipping a step is blocked', () {
      expect(
        ConvoyService.checkStepChange(reached: 0, requested: 3),
        contains('cannot be skipped'),
      );
    });

    test('going back is blocked', () {
      expect(
        ConvoyService.checkStepChange(reached: 3, requested: 2),
        contains('cannot go back'),
      );
      expect(
        ConvoyService.checkStepChange(reached: 3, requested: 3),
        contains('cannot go back'),
      );
    });

    test('nothing after Delivered', () {
      expect(
        ConvoyService.checkStepChange(reached: 5, requested: 5),
        contains('already complete'),
      );
    });

    test('convoy status follows the steps and never goes back', () {
      expect(ConvoyService.convoyStatusForStep(1), 'planned');
      expect(ConvoyService.convoyStatusForStep(2), 'en_route');
      expect(ConvoyService.convoyStatusForStep(4), 'en_route');
      expect(ConvoyService.convoyStatusForStep(5), 'arrived');
      expect(
        ConvoyService.laterConvoyStatus('en_route', 'planned'),
        'en_route',
      );
      expect(
        ConvoyService.laterConvoyStatus('planned', 'en_route'),
        'en_route',
      );
    });

    test('reached count stops at the first pending step', () {
      const steps = [
        ConvoyStep(stepOrder: 1, label: 'Loaded', status: 'arrived'),
        ConvoyStep(stepOrder: 2, label: 'Departed Depot', status: 'pending'),
        ConvoyStep(stepOrder: 3, label: 'In Transit', status: 'arrived'),
      ];
      expect(ConvoyService.reachedCount(steps), 1);
    });

    test('step timestamp is read from updated_at only when done', () {
      final done = ConvoyStep.fromJson({
        'step_order': 1,
        'label': 'Loaded',
        'status': 'arrived',
        'updated_at': '2026-12-12T02:05:00Z',
      });
      final pending = ConvoyStep.fromJson({
        'step_order': 2,
        'label': 'Departed Depot',
        'status': 'pending',
        'updated_at': '2026-12-12T02:05:00Z',
      });
      expect(done.reachedAt, isNotNull);
      expect(pending.reachedAt, isNull);
    });

    test('old RQF-412 sample labels show the new names', () {
      const convoy = Convoy(
        id: 'old',
        code: 'OLD',
        status: 'planned',
        steps: [
          ConvoyStep(stepOrder: 1, label: 'Planned', status: 'pending'),
          ConvoyStep(stepOrder: 3, label: 'En route', status: 'pending'),
        ],
      );
      expect(convoy.stepLabels, kDeliveryStepNames);
    });
  });

  group('DeliveryStepper', () {
    testWidgets('shows 5 tappable steps, only step 1 is next', (tester) async {
      final backend = _FakeConvoyBackend(_newConvoy());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DeliveryStepper(
                convoyStream: backend.watch(),
                onUpdateStep: backend.updateStep,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      for (var i = 1; i <= 5; i++) {
        expect(find.byKey(Key('delivery_step_$i')), findsOneWidget);
        expect(find.text(kDeliveryStepNames[i - 1]), findsOneWidget);
      }
      expect(find.text('Next: tap when this happens'), findsOneWidget);
      await backend.close();
    });

    testWidgets('tapping a later step is blocked and nothing is saved', (
      tester,
    ) async {
      final backend = _FakeConvoyBackend(_newConvoy());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DeliveryStepper(
                convoyStream: backend.watch(),
                onUpdateStep: backend.updateStep,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('delivery_step_3')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('delivery_step_confirm')), findsNothing);
      expect(find.textContaining('cannot be skipped'), findsOneWidget);
      expect(backend.saves, 0);
      await backend.close();
    });

    testWidgets('cancel in the dialog saves nothing', (tester) async {
      final backend = _FakeConvoyBackend(_newConvoy());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DeliveryStepper(
                convoyStream: backend.watch(),
                onUpdateStep: backend.updateStep,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('delivery_step_1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(backend.saves, 0);
      await backend.close();
    });

    testWidgets(
      'full chain: each step is timestamped, shown on Home, no going back',
      (tester) async {
        final backend = _FakeConvoyBackend(_newConvoy());
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    ActiveDeliveryCard(
                      convoyStream: backend.watch(),
                      onOpenLiveTracking: () {},
                    ),
                    DeliveryStepper(
                      convoyStream: backend.watch(),
                      onUpdateStep: backend.updateStep,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Not started yet. Next: Loaded'), findsOneWidget);

        for (var order = 1; order <= 4; order++) {
          await _confirmStep(tester, order);
          final name = kDeliveryStepNames[order - 1];
          final time = '10:0$order AM';
          // Stepper shows the saved time.
          final subtitle = tester.widget<Text>(
            find.byKey(Key('delivery_step_${order}_subtitle')),
          );
          expect(subtitle.data, 'Done at $time');
          // Home card shows the same step and time.
          expect(find.text('Step $order of 5: $name at $time'), findsOneWidget);
        }
        expect(backend.saves, 4);

        // Going back is blocked.
        await tester.ensureVisible(find.byKey(const Key('delivery_step_2')));
        await tester.tap(find.byKey(const Key('delivery_step_2')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('delivery_step_confirm')), findsNothing);
        expect(backend.saves, 4);

        // Delivered finishes the convoy: Home has no active delivery,
        // the stepper keeps showing the finished delivery.
        await _confirmStep(tester, 5);
        expect(backend.saves, 5);
        expect(find.byKey(const Key('active_delivery_empty')), findsOneWidget);
        expect(find.text('CV-422 · Delivery complete'), findsOneWidget);
        expect(find.text('Done at 10:05 AM'), findsOneWidget);

        await backend.close();
      },
    );

    testWidgets('server error is shown and the step stays pending', (
      tester,
    ) async {
      final backend = _FakeConvoyBackend(_newConvoy());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DeliveryStepper(
                convoyStream: backend.watch(),
                onUpdateStep: (_, _) async =>
                    throw const ConvoyStepException('Offline test error'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await _confirmStep(tester, 1);

      expect(find.text('Offline test error'), findsOneWidget);
      expect(find.text('Next: tap when this happens'), findsOneWidget);
      await backend.close();
    });
  });
}
