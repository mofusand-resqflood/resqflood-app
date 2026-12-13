import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/services/case_update_service.dart';

void main() {
  group('CaseUpdateService resident updates', () {
    final submittedUpdates = <Map<String, String>>[];

    late CaseUpdateService service;

    setUp(() {
      submittedUpdates.clear();

      service = CaseUpdateService.forTesting(
        streamFactory: (_) => const Stream.empty(),
        residentUpdateWriter: (requestId, note) async {
          submittedUpdates.add({'requestId': requestId, 'note': note});
        },
      );
    });

    test('submits a resident update', () async {
      await service.addResidentUpdate(
        requestId: 'request-123',
        note: 'Water level is rising.',
      );

      expect(submittedUpdates, hasLength(1));
      expect(submittedUpdates.first['requestId'], 'request-123');
      expect(submittedUpdates.first['note'], 'Water level is rising.');
    });

    test('trims request ID and update note', () async {
      await service.addResidentUpdate(
        requestId: ' request-123 ',
        note: '  I need evacuation help.  ',
      );

      expect(submittedUpdates.first['requestId'], 'request-123');
      expect(submittedUpdates.first['note'], 'I need evacuation help.');
    });

    test('rejects an empty request ID', () async {
      await expectLater(
        service.addResidentUpdate(requestId: ' ', note: 'I am safe.'),
        throwsArgumentError,
      );

      expect(submittedUpdates, isEmpty);
    });

    test('rejects an empty update note', () async {
      await expectLater(
        service.addResidentUpdate(requestId: 'request-123', note: '   '),
        throwsArgumentError,
      );

      expect(submittedUpdates, isEmpty);
    });

    test('rejects notes longer than 4000 characters', () async {
      await expectLater(
        service.addResidentUpdate(requestId: 'request-123', note: 'a' * 4001),
        throwsArgumentError,
      );

      expect(submittedUpdates, isEmpty);
    });

    test('propagates database writer errors', () async {
      final failingService = CaseUpdateService.forTesting(
        streamFactory: (_) => const Stream.empty(),
        residentUpdateWriter: (_, _) async {
          throw StateError('Database unavailable');
        },
      );

      await expectLater(
        failingService.addResidentUpdate(
          requestId: 'request-123',
          note: 'I am safe.',
        ),
        throwsA(isA<StateError>()),
      );
    });
  });
}
