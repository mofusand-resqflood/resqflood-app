// RQF-443: dispatcher / team lead review of aid pledges.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/home/widgets/pledge_approval_list_widget.dart';
import 'package:resqflood_app/models/aid_pledge.dart';
import 'package:resqflood_app/services/case_service.dart';

class _FakeCaseService extends CaseService {
  final approved = <String>[];
  final rejected = <String, String>{};

  @override
  Stream<List<AidPledge>> watchOfferedPledges() => Stream.value([
    AidPledge.fromJson({
      'id': 'p1',
      'item_name': 'Blankets',
      'aid_type': 'Blankets',
      'quantity': 40,
      'unit': 'pcs',
      'target_area': 'Seksyen 7',
      'destination_pps': 'Hall A',
      'status': 'pledged',
    }),
  ]);

  @override
  Future<void> approvePledge(String pledgeId) async => approved.add(pledgeId);

  @override
  Future<void> rejectPledge({
    required String pledgeId,
    required String reason,
  }) async => rejected[pledgeId] = reason;
}

Future<_FakeCaseService> _show(WidgetTester tester) async {
  final service = _FakeCaseService();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: PledgeApprovalListWidget(caseService: service)),
    ),
  );
  await tester.pumpAndSettle();
  return service;
}

void main() {
  testWidgets('lists aid, quantity, sector and PPS, and accepts', (
    tester,
  ) async {
    final service = await _show(tester);
    expect(find.textContaining('40 pcs'), findsOneWidget);
    expect(find.text('Target Sector: Seksyen 7'), findsOneWidget);
    expect(find.text('Destination PPS: Hall A'), findsOneWidget);

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(service.approved, ['p1']);
  });

  testWidgets('rejecting needs a reason', (tester) async {
    final service = await _show(tester);
    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();

    final confirm = find.widgetWithText(FilledButton, 'Reject');
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(service.rejected, isEmpty);

    await tester.enterText(find.byType(TextField), 'PPS is full');
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(service.rejected, {'p1': 'PPS is full'});
  });

  test('only dispatchers and team leads may review', () {
    CaseService.ensureCanReviewPledge('dispatcher');
    CaseService.ensureCanReviewPledge('team_lead');
    expect(
      () => CaseService.ensureCanReviewPledge('shelter_manager'),
      throwsException,
    );
  });

  test('a rejected pledge keeps its status and reason', () {
    final pledge = AidPledge.fromJson({
      'id': 'p1',
      'item_name': 'Rice',
      'quantity': 1,
      'unit': 'bag',
      'status': 'rejected',
      'rejection_reason': 'PPS is full',
    });
    expect(pledge.status, AidPledge.statusRejected);
    expect(pledge.rejectionReason, 'PPS is full');
  });
}
