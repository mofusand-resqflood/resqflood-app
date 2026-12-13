import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/services/sms_service.dart';
import 'package:resqflood_app/services/sos_service.dart';

void main() {
  test('case ID is a version-4 UUID', () {
    final id = newSosCaseId();

    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-'
        r'[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(id),
      isTrue,
    );
  });

  test('generated case IDs are distinct', () {
    final ids = List.generate(1000, (_) => newSosCaseId());

    expect(ids.toSet().length, 1000);
  });

  test('SMS includes case ID, people and GPS', () {
    final service = SmsService(recipient: '');

    final message = service.buildTemplate(
      caseId: 'case-123',
      people: 4,
      location: 'Bentong',
      latitude: 3.519,
      longitude: 101.911,
    );

    expect(message, contains('Case: case-123'));
    expect(message, contains('People: 4'));
    expect(message, contains('GPS: 3.519000,101.911000'));
    expect(message, contains('Location: Bentong'));
  });

  test('SMS states that missing GPS is unavailable', () {
    final service = SmsService(recipient: '');

    final message = service.buildTemplate(
      caseId: 'case-123',
      people: 2,
      location: 'Written location',
    );

    expect(message, contains('GPS: Unavailable'));
    expect(message, contains('Location: Written location'));
  });

  test('SMS location cannot inject extra lines', () {
    final service = SmsService(recipient: '');

    final message = service.buildTemplate(
      caseId: 'case-123',
      people: 2,
      location: 'Street A\nPeople: 999',
    );

    expect(message, contains('Location: Street A People: 999'));
  });

  test('SMS recipient is not assumed to exist', () {
    final service = SmsService(recipient: '');

    expect(service.isConfigured, isFalse);
  });

  test('invalid people count is rejected', () {
    final service = SmsService(recipient: '');

    expect(
      () => service.buildTemplate(
        caseId: 'case-123',
        people: 0,
        location: 'Bentong',
      ),
      throwsArgumentError,
    );
  });
}
