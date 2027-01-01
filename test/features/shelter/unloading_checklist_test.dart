// RQF-438: unloading checklist and proof of delivery gate.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/deliver/widgets/proof_of_delivery_form.dart';
import 'package:resqflood_app/features/shelter/deliver/widgets/unloading_checklist_section.dart';
import 'package:resqflood_app/models/convoy_cargo_item.dart';
import 'package:resqflood_app/services/convoy_service.dart';
import 'package:resqflood_app/services/pod_service.dart';

const _convoyId = 'c-438';

/// Sample convoy cargo, like the real CONVOY-001 manifest.
List<ConvoyCargoItem> _sampleCargo() => const [
  ConvoyCargoItem(
    id: 'rice',
    convoyId: _convoyId,
    itemName: 'Rice 5kg',
    unit: 'bags',
    expectedQuantity: 60,
  ),
  ConvoyCargoItem(
    id: 'water',
    convoyId: _convoyId,
    itemName: 'Drinking Water 1.5L',
    unit: 'bottles',
    expectedQuantity: 300,
  ),
];

/// Fake database: keeps the cargo list, applies the same rules as the
/// database (confirm only when every line is checked), and pushes changes
/// to the screen like Supabase real time does.
class _FakeConvoyService extends ConvoyService {
  _FakeConvoyService(this.cargo);

  List<ConvoyCargoItem> cargo;
  UnloadingChecklist? checklist;
  final _cargoController = StreamController<List<ConvoyCargoItem>>.broadcast();
  final _checklistController =
      StreamController<UnloadingChecklist?>.broadcast();
  String? confirmedNote;

  @override
  Stream<List<ConvoyCargoItem>> watchConvoyCargo(String convoyId) async* {
    yield cargo;
    yield* _cargoController.stream;
  }

  @override
  Stream<UnloadingChecklist?> watchUnloadingChecklist(String convoyId) async* {
    yield checklist;
    yield* _checklistController.stream;
  }

  @override
  Future<void> updateCargoItem({
    required String cargoItemId,
    double? receivedQuantity,
    double? damagedQuantity,
    double? missingQuantity,
    String? storageNote,
    bool? isChecked,
  }) async {
    cargo = [
      for (final item in cargo)
        if (item.id != cargoItemId)
          item
        else
          ConvoyCargoItem(
            id: item.id,
            convoyId: item.convoyId,
            itemName: item.itemName,
            unit: item.unit,
            expectedQuantity: item.expectedQuantity,
            receivedQuantity: receivedQuantity ?? item.receivedQuantity,
            damagedQuantity: damagedQuantity ?? item.damagedQuantity,
            missingQuantity: missingQuantity ?? item.missingQuantity,
            storageNote: storageNote ?? item.storageNote,
            isChecked: isChecked ?? item.isChecked,
          ),
    ];
    _cargoController.add(cargo);
  }

  @override
  Future<void> confirmUnloadingChecklist({
    required String convoyId,
    String? generalNotes,
  }) async {
    if (!ConvoyCargoItem.allChecked(cargo)) {
      throw const ConvoyStepException(
        'Check every cargo item before confirming.',
      );
    }
    confirmedNote = generalNotes;
    checklist = UnloadingChecklist(
      id: 'l1',
      convoyId: convoyId,
      generalNotes: generalNotes,
      isComplete: true,
    );
    _checklistController.add(checklist);
  }

  void dispose() {
    _cargoController.close();
    _checklistController.close();
  }
}

class _FakePodService extends PodService {
  String? receivedBy;
  String? notes;
  Object? failWith;

  @override
  Future<List<PledgeOption>> openPledges(String convoyId) async => const [];

  @override
  Future<void> submitProofOfDelivery({
    required String convoyId,
    required String receivedBy,
    required Uint8List photoBytes,
    required Uint8List signatureBytes,
    String? aidPledgeId,
    String? notes,
  }) async {
    if (failWith != null) throw failWith!;
    this.receivedBy = receivedBy;
    this.notes = notes;
  }
}

Future<_FakeConvoyService> _openSection(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(800, 2000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final service = _FakeConvoyService(_sampleCargo());
  addTearDown(service.dispose);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: UnloadingChecklistSection(
            convoyId: _convoyId,
            service: service,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return service;
}

FilledButton _confirmButton(WidgetTester tester) => tester.widget<FilledButton>(
  find.byKey(const Key('confirm_unloading_checklist_button')),
);

void main() {
  group('Cargo rules', () {
    test('quantities must be 0 or more and not above expected', () {
      String? check(double? r, double d, double m) =>
          ConvoyCargoItem.checkQuantities(
            received: r,
            damaged: d,
            missing: m,
            expected: 60,
          );

      expect(check(60, 0, 0), isNull);
      expect(check(55, 3, 2), isNull);
      expect(check(null, 0, 0), isNotNull);
      expect(check(-1, 0, 0), isNotNull);
      expect(check(50, -2, 0), isNotNull);
      expect(check(50, 0, -2), isNotNull);
      expect(check(50, 10, 5), isNotNull);
    });

    test('a damaged or missing quantity is a discrepancy', () {
      final clean = _sampleCargo().first;
      const bad = ConvoyCargoItem(
        id: 'x',
        convoyId: _convoyId,
        itemName: 'Rice',
        expectedQuantity: 60,
        damagedQuantity: 5,
      );

      expect(clean.hasDiscrepancy, isFalse);
      expect(bad.hasDiscrepancy, isTrue);
      expect(bad.effectiveReceived, 55);
    });

    test('confirmation needs cargo and every line checked', () {
      final items = _sampleCargo();
      const checked = ConvoyCargoItem(
        id: 'a',
        convoyId: _convoyId,
        itemName: 'A',
        expectedQuantity: 1,
        isChecked: true,
      );

      expect(ConvoyCargoItem.allChecked(const []), isFalse);
      expect(ConvoyCargoItem.allChecked(items), isFalse);
      expect(ConvoyCargoItem.allChecked([checked, checked]), isTrue);
      expect(ConvoyCargoItem.allChecked([checked, items.first]), isFalse);
    });
  });

  group('Unloading checklist section', () {
    testWidgets('shows the expected items and quantities', (tester) async {
      await _openSection(tester);

      expect(find.text('Rice 5kg'), findsOneWidget);
      expect(find.textContaining('Expected: 60 bags'), findsOneWidget);
      expect(find.text('Drinking Water 1.5L'), findsOneWidget);
      expect(find.textContaining('Expected: 300 bottles'), findsOneWidget);
      expect(find.text('0 of 2 items checked'), findsOneWidget);
    });

    testWidgets('Confirm stays off until every item is checked', (
      tester,
    ) async {
      await _openSection(tester);
      expect(_confirmButton(tester).onPressed, isNull);

      await tester.tap(find.byKey(const Key('cargo_check_rice')));
      await tester.pump();
      expect(find.text('1 of 2 items checked'), findsOneWidget);
      expect(_confirmButton(tester).onPressed, isNull);

      await tester.tap(find.byKey(const Key('cargo_check_water')));
      await tester.pump();
      expect(find.text('2 of 2 items checked'), findsOneWidget);
      expect(_confirmButton(tester).onPressed, isNotNull);
    });

    testWidgets('records damaged items, a storage note and a discrepancy', (
      tester,
    ) async {
      final service = await _openSection(tester);

      await tester.tap(find.byKey(const Key('cargo_edit_rice')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('cargo_received_field')),
        '55',
      );
      await tester.enterText(find.byKey(const Key('cargo_damaged_field')), '5');
      await tester.enterText(
        find.byKey(const Key('cargo_note_field')),
        'Keep dry, top shelf',
      );
      await tester.tap(find.byKey(const Key('cargo_save_button')));
      await tester.pumpAndSettle();

      final rice = service.cargo.first;
      expect(rice.receivedQuantity, 55);
      expect(rice.damagedQuantity, 5);
      expect(rice.storageNote, 'Keep dry, top shelf');
      expect(find.textContaining('Damaged: 5'), findsOneWidget);
      expect(find.text('Note: Keep dry, top shelf'), findsOneWidget);
      expect(find.text('1 discrepancy item(s)'), findsOneWidget);
    });

    testWidgets('refuses negative and too-large quantities', (tester) async {
      final service = await _openSection(tester);

      await tester.tap(find.byKey(const Key('cargo_edit_rice')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('cargo_damaged_field')),
        '-3',
      );
      await tester.tap(find.byKey(const Key('cargo_save_button')));
      await tester.pumpAndSettle();
      expect(find.text('Enter numbers that are 0 or more.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('cargo_damaged_field')),
        '10',
      );
      await tester.tap(find.byKey(const Key('cargo_save_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Received + damaged + missing cannot be more than expected.'),
        findsOneWidget,
      );
      expect(service.cargo.first.damagedQuantity, 0);
    });

    testWidgets('confirming saves the discrepancy note and locks the list', (
      tester,
    ) async {
      final service = await _openSection(tester);

      await tester.tap(find.byKey(const Key('cargo_check_rice')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('cargo_check_water')));
      await tester.pump();
      await tester.enterText(
        find.widgetWithText(TextField, 'General discrepancy / handover note'),
        '5 rice bags were wet',
      );
      await tester.tap(
        find.byKey(const Key('confirm_unloading_checklist_button')),
      );
      await tester.pumpAndSettle();

      expect(service.confirmedNote, '5 rice bags were wet');
      expect(
        find.byKey(const Key('checklist_confirmed_badge')),
        findsOneWidget,
      );
      expect(find.text('Checklist confirmed'), findsOneWidget);
      final checkbox = tester.widget<Checkbox>(
        find.byKey(const Key('cargo_check_rice')),
      );
      expect(checkbox.onChanged, isNull);
    });
  });

  group('Proof of delivery gate', () {
    Future<(_FakeConvoyService, _FakePodService)> openForm(
      WidgetTester tester, {
      bool confirmed = false,
    }) async {
      final convoyService = _FakeConvoyService(_sampleCargo());
      if (confirmed) {
        convoyService.checklist = const UnloadingChecklist(
          id: 'l1',
          convoyId: _convoyId,
          isComplete: true,
        );
      }
      addTearDown(convoyService.dispose);
      final podService = _FakePodService();
      await tester.binding.setSurfaceSize(const Size(800, 2000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: ProofOfDeliveryForm(
            convoyId: _convoyId,
            convoyService: convoyService,
            podService: podService,
            photoPicker: (_) async => Uint8List.fromList([1, 2, 3]),
            signatureExporter: () async => Uint8List.fromList([4, 5, 6]),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      return (convoyService, podService);
    }

    FilledButton submitButton(WidgetTester tester) =>
        tester.widget<FilledButton>(find.byKey(const Key('pod_submit_button')));

    testWidgets('is blocked until the checklist is confirmed', (tester) async {
      await openForm(tester);

      expect(
        find.byKey(const Key('pod_checklist_gate_warning')),
        findsOneWidget,
      );
      expect(find.text('Checklist required'), findsOneWidget);
      expect(submitButton(tester).onPressed, isNull);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('pod_received_by_field')))
            .enabled,
        isFalse,
      );
    });

    testWidgets('opens when the checklist is confirmed and then submits', (
      tester,
    ) async {
      final (_, pod) = await openForm(tester, confirmed: true);

      expect(find.byKey(const Key('pod_checklist_gate_warning')), findsNothing);
      expect(submitButton(tester).onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('pod_camera_button')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('pod_received_by_field')),
        'Aini binti Ali',
      );
      await tester.enterText(
        find.byKey(const Key('pod_notes_field')),
        '5 rice bags were wet',
      );
      await tester.tap(find.byKey(const Key('pod_submit_button')));
      await tester.pumpAndSettle();

      expect(pod.receivedBy, 'Aini binti Ali');
      expect(pod.notes, '5 rice bags were wet');
    });

    testWidgets('asks for the receiver name and shows a refused save', (
      tester,
    ) async {
      final (_, pod) = await openForm(tester, confirmed: true);

      await tester.tap(find.byKey(const Key('pod_camera_button')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pod_submit_button')));
      await tester.pump();
      expect(
        find.text('Please enter the receiving officer name.'),
        findsOneWidget,
      );

      pod.failWith = const ConvoyStepException(
        'Proof of delivery was already signed for this convoy.',
      );
      await tester.enterText(
        find.byKey(const Key('pod_received_by_field')),
        'Aini',
      );
      await tester.tap(find.byKey(const Key('pod_submit_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Proof of delivery was already signed for this convoy.'),
        findsOneWidget,
      );
    });
  });
}
