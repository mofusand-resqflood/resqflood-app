// ResQFlood | Shelter Manager | Deliver: Proof of delivery (RQF-423)
import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef PodStorageUploader = Future<String> Function({
required String path,
required Uint8List bytes,
required String contentType,
});

typedef PodDeliveryWriter = Future<void> Function(Map<String, dynamic> payload);

typedef PodConvoyStatusWriter = Future<void> Function(
    String convoyId,
    String status,
    );

typedef PodAlreadyDeliveredChecker = Future<bool> Function({
String? deliveryId,
String? convoyId,
});

class PodSubmissionResult {
  final String photoUrl;
  final String signatureUrl;
  final DateTime receivedAt;

  const PodSubmissionResult({
    required this.photoUrl,
    required this.signatureUrl,
    required this.receivedAt,
  });
}

class PodService {
  static const String bucketName = 'proof-of-delivery';

  final SupabaseClient? _client;
  final PodStorageUploader? _uploader;
  final PodDeliveryWriter? _deliveryWriter;
  final PodConvoyStatusWriter? _convoyWriter;
  final PodAlreadyDeliveredChecker? _alreadyDeliveredChecker;

  PodService({
    SupabaseClient? client,
    PodStorageUploader? uploader,
    PodDeliveryWriter? deliveryWriter,
    PodConvoyStatusWriter? convoyWriter,
    PodAlreadyDeliveredChecker? alreadyDeliveredChecker,
  })  : _client = client,
        _uploader = uploader,
        _deliveryWriter = deliveryWriter,
        _convoyWriter = convoyWriter,
        _alreadyDeliveredChecker = alreadyDeliveredChecker;

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  Future<bool> isAlreadyDelivered({
    String? deliveryId,
    String? convoyId,
  }) async {
    if (_alreadyDeliveredChecker != null) {
      return _alreadyDeliveredChecker(
        deliveryId: deliveryId,
        convoyId: convoyId,
      );
    }

    if (deliveryId != null && deliveryId.isNotEmpty) {
      final row = await _supabase
          .from('deliveries')
          .select('status')
          .eq('id', deliveryId)
          .maybeSingle();
      if (row != null && row['status'] == 'received') return true;
    }

    if (convoyId != null && convoyId.isNotEmpty) {
      final row = await _supabase
          .from('convoys')
          .select('status')
          .eq('id', convoyId)
          .maybeSingle();
      if (row != null && row['status'] == 'delivered') return true;
    }

    return false;
  }

  Future<String> _uploadBytes({
    required String path,
    required Uint8List bytes,
    required String contentType,
  }) async {
    if (_uploader != null) {
      return _uploader(path: path, bytes: bytes, contentType: contentType);
    }
    await _supabase.storage.from(bucketName).uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: contentType, upsert: true),
    );
    return _supabase.storage.from(bucketName).getPublicUrl(path);
  }

  /// Validates required inputs, blocks duplicate submissions, uploads the
  /// handover photo and signature, saves the `deliveries` row with status
  /// `received` (which triggers RQF-429 to mark the pledge `delivered`),
  /// and sets the convoy status to `delivered`.
  Future<PodSubmissionResult> submitProofOfDelivery({
    String? deliveryId,
    required String organisationId,
    required String shelterId,
    String? convoyId,
    String? aidPledgeId,
    String? stockItemId,
    required double quantity,
    required String receivingOfficerName,
    required Uint8List photoBytes,
    required Uint8List signatureBytes,
    String? notes,
  }) async {
    final officer = receivingOfficerName.trim();
    if (officer.isEmpty) {
      throw Exception('Receiving officer name is required.');
    }
    if (photoBytes.isEmpty) {
      throw Exception('Handover photo is required.');
    }
    if (signatureBytes.isEmpty) {
      throw Exception('Digital signature is required.');
    }
    if (quantity <= 0) {
      throw Exception('Delivery quantity must be greater than zero.');
    }

    final alreadyDone = await isAlreadyDelivered(
      deliveryId: deliveryId,
      convoyId: convoyId,
    );
    if (alreadyDone) {
      throw Exception('This delivery has already been completed.');
    }

    final stamp = DateTime.now().toUtc().millisecondsSinceEpoch;
    final key = deliveryId ?? convoyId ?? aidPledgeId ?? 'pod';

    final photoUrl = await _uploadBytes(
      path: '$key/${stamp}_photo.jpg',
      bytes: photoBytes,
      contentType: 'image/jpeg',
    );
    final signatureUrl = await _uploadBytes(
      path: '$key/${stamp}_signature.png',
      bytes: signatureBytes,
      contentType: 'image/png',
    );

    final receivedAt = DateTime.now().toUtc();
    final payload = <String, dynamic>{
      if (deliveryId != null && deliveryId.isNotEmpty) 'id': deliveryId,
      'organisation_id': organisationId,
      'shelter_id': shelterId,
      if (convoyId != null && convoyId.isNotEmpty) 'convoy_id': convoyId,
      if (aidPledgeId != null && aidPledgeId.isNotEmpty)
        'aid_pledge_id': aidPledgeId,
      if (stockItemId != null && stockItemId.isNotEmpty)
        'stock_item_id': stockItemId,
      'quantity': quantity,
      'status': 'received',
      'received_at': receivedAt.toIso8601String(),
      'photo_url': photoUrl,
      'receiving_officer_name': officer,
      'signature_url': signatureUrl,
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
    };

    if (_deliveryWriter != null) {
      await _deliveryWriter(payload);
    } else if (deliveryId != null && deliveryId.isNotEmpty) {
      await _supabase.from('deliveries').update(payload).eq('id', deliveryId);
    } else {
      await _supabase.from('deliveries').insert(payload);
    }

    if (convoyId != null && convoyId.isNotEmpty) {
      if (_convoyWriter != null) {
        await _convoyWriter(convoyId, 'delivered');
      } else {
        await _supabase
            .from('convoys')
            .update({'status': 'delivered'})
            .eq('id', convoyId);
      }
    }

    return PodSubmissionResult(
      photoUrl: photoUrl,
      signatureUrl: signatureUrl,
      receivedAt: receivedAt,
    );
  }
}