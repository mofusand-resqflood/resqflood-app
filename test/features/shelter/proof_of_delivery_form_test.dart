// RQF-423: three sample deliveries, required inputs, no double submission.
// No Supabase is used.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/deliver/widgets/proof_of_delivery_form.dart';
import 'package:resqflood_app/models/convoy.dart';
import 'package:resqflood_app/models/convoy_cargo_item.dart';
import 'package:resqflood_app/services/convoy_service.dart';
import 'package:resqflood_app/services/pod_service.dart';

class _Convoys extends ConvoyService {
  @override
  Stream<UnloadingChecklist?> watchUnloadingChecklist(String convoyId) =>
      Stream.value(
        UnloadingChecklist(id: 'l', convoyId: convoyId, isComplete: true),
      );
}

class _Pod extends PodService {
  final saved = <String>[];
  Completer<void>? hold;

  @override
  Future<List<PledgeOption>> openPledges(String convoyId) async => [
    PledgeOption(id: 'pledge-$convoyId', label: 'Water of $convoyId'),
  ];

  @override
  Future<void> submitProofOfDelivery({
    required String convoyId,
    required String receivedBy,
    required Uint8List photoBytes,
    required Uint8List signatureBytes,
    String? aidPledgeId,
    String? notes,
  }) async {
    saved.add('$convoyId|$receivedBy|$aidPledgeId');
    await hold?.future;
  }
}

Future<void> _open(WidgetTester tester, _Pod pod, String convoyId) async {
  await tester.binding.setSurfaceSize(const Size(800, 2000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      key: ValueKey(convoyId),
      home: ProofOfDeliveryForm(
        convoyId: convoyId,
        convoyService: _Convoys(),
        podService: pod,
        photoPicker: (_) async => Uint8List.fromList([1]),
        signatureExporter: () async => Uint8List.fromList([2]),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _fill(WidgetTester tester, String convoyId, String officer) async {
  await tester.tap(find.byKey(const Key('pod_camera_button')));
  await tester.pump();
  await tester.enterText(
    find.byKey(const Key('pod_received_by_field')),
    officer,
  );
  await tester.tap(find.byKey(const Key('pod_pledge_field')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Water of $convoyId').last);
  await tester.pumpAndSettle();
}

const _submit = Key('pod_submit_button');

void main() {
  testWidgets('completes 3 sample deliveries', (tester) async {
    final pod = _Pod();
    const samples = {'c1': 'Aiman', 'c2': 'Nurul', 'c3': 'Ramesh'};

    for (final sample in samples.entries) {
      await _open(tester, pod, sample.key);
      await _fill(tester, sample.key, sample.value);
      await tester.tap(find.byKey(_submit));
      await tester.pump();
      await tester.pump();
    }

    expect(pod.saved, [
      'c1|Aiman|pledge-c1',
      'c2|Nurul|pledge-c2',
      'c3|Ramesh|pledge-c3',
    ]);
  });

  testWidgets('needs a photo, officer and pledge', (tester) async {
    final pod = _Pod();
    await _open(tester, pod, 'c1');

    await tester.tap(find.byKey(_submit));
    await tester.pump();
    expect(find.text('Please take a handover photo.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pod_gallery_button')));
    await tester.pump();
    await tester.tap(find.byKey(_submit));
    await tester.pump();
    expect(
      find.text('Please enter the receiving officer name.'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const Key('pod_received_by_field')),
      'Aiman',
    );
    await tester.tap(find.byKey(_submit));
    await tester.pump();
    expect(
      find.text('Please choose the pledge that was delivered.'),
      findsOneWidget,
    );
    expect(pod.saved, isEmpty);
  });

  testWidgets('cannot be submitted twice', (tester) async {
    final pod = _Pod()..hold = Completer<void>();
    await _open(tester, pod, 'c1');
    await _fill(tester, 'c1', 'Aiman');

    await tester.tap(find.byKey(_submit));
    await tester.pump();
    await tester.tap(find.byKey(_submit), warnIfMissed: false);
    await tester.pump();

    expect(tester.widget<FilledButton>(find.byKey(_submit)).onPressed, isNull);
    expect(pod.saved, hasLength(1));
    pod.hold!.complete();
    await tester.pump();
  });

  test('a delivered convoy is finished', () {
    const convoy = Convoy(id: 'c', code: 'C', status: 'delivered');

    expect(convoy.statusLabel, 'Delivered');
    expect(convoy.isActive, isFalse);
    expect(convoy.isDelivered, isTrue);
  });
}
