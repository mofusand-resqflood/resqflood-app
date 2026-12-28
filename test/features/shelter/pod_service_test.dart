import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import '../../../lib/services/pod_service.dart';

void main() {
  final samplePhoto = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]);
  final sampleSignature = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]);

  test('submits 3 sample deliveries, uploads proof, and marks convoy delivered', () async {
    final deliveredIds = <String>{};
    final uploads = <String>[];
    final deliveryPayloads = <Map<String, dynamic>>[];
    final convoyUpdates = <String, String>{};

    final service = PodService(
      uploader: ({required path, required bytes, required contentType}) async {
        uploads.add(path);
        return 'https://example.supabase.co/storage/v1/object/public/proof-of-delivery/$path';
      },
      deliveryWriter: (payload) async {
        deliveryPayloads.add(payload);
        if (payload['id'] != null) deliveredIds.add(payload['id'] as String);
      },
      convoyWriter: (convoyId, status) async {
        convoyUpdates[convoyId] = status;
        deliveredIds.add(convoyId);
      },
      alreadyDeliveredChecker: ({deliveryId, convoyId}) async {
        return (deliveryId != null && deliveredIds.contains(deliveryId)) ||
            (convoyId != null && deliveredIds.contains(convoyId));
      },
    );

    final samples = [
      (
        deliveryId: 'del-001',
        convoyId: 'conv-001',
        pledgeId: 'plg-001',
        officer: 'Aiman Hakim',
        qty: 20.0,
      ),
      (
        deliveryId: 'del-002',
        convoyId: 'conv-002',
        pledgeId: 'plg-002',
        officer: 'Nurul Izzah',
        qty: 15.5,
      ),
      (
        deliveryId: 'del-003',
        convoyId: 'conv-003',
        pledgeId: 'plg-003',
        officer: 'Ramesh Kumar',
        qty: 40.0,
      ),
    ];

    for (final s in samples) {
      final result = await service.submitProofOfDelivery(
        deliveryId: s.deliveryId,
        organisationId: 'org-1',
        shelterId: 'shl-1',
        convoyId: s.convoyId,
        aidPledgeId: s.pledgeId,
        quantity: s.qty,
        receivingOfficerName: s.officer,
        photoBytes: samplePhoto,
        signatureBytes: sampleSignature,
      );
      expect(result.photoUrl, contains('${s.deliveryId}/'));
      expect(result.signatureUrl, contains('${s.deliveryId}/'));
      expect(convoyUpdates[s.convoyId], 'delivered');
    }

    expect(uploads.length, 6);
    expect(deliveryPayloads.length, 3);
    expect(deliveryPayloads.every((p) => p['status'] == 'received'), isTrue);

    await expectLater(
      service.submitProofOfDelivery(
        deliveryId: 'del-001',
        organisationId: 'org-1',
        shelterId: 'shl-1',
        convoyId: 'conv-001',
        aidPledgeId: 'plg-001',
        quantity: 20.0,
        receivingOfficerName: 'Aiman Hakim',
        photoBytes: samplePhoto,
        signatureBytes: sampleSignature,
      ),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains('already been completed'),
        ),
      ),
    );
  });

  test('rejects submission when officer name, photo, or signature is missing', () async {
    final service = PodService(
      uploader: ({required path, required bytes, required contentType}) async =>
          'https://example.com/$path',
      deliveryWriter: (_) async {},
      convoyWriter: (_, _) async {},
      alreadyDeliveredChecker: ({deliveryId, convoyId}) async => false,
    );

    await expectLater(
      service.submitProofOfDelivery(
        organisationId: 'org-1',
        shelterId: 'shl-1',
        quantity: 1,
        receivingOfficerName: '   ',
        photoBytes: samplePhoto,
        signatureBytes: sampleSignature,
      ),
      throwsException,
    );

    await expectLater(
      service.submitProofOfDelivery(
        organisationId: 'org-1',
        shelterId: 'shl-1',
        quantity: 1,
        receivingOfficerName: 'Aiman Hakim',
        photoBytes: Uint8List(0),
        signatureBytes: sampleSignature,
      ),
      throwsException,
    );

    await expectLater(
      service.submitProofOfDelivery(
        organisationId: 'org-1',
        shelterId: 'shl-1',
        quantity: 1,
        receivingOfficerName: 'Aiman Hakim',
        photoBytes: samplePhoto,
        signatureBytes: Uint8List(0),
      ),
      throwsException,
    );
  });
}
