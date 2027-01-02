import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Formats a depth in metres for display: 0.3 -> "0.3", 0.15 -> "0.15".
///
/// One decimal is enough for most values. A second decimal is kept only when
/// it matters, so the ankle level shows "0.15" and not a rounded "0.1".
String formatMeters(double meters) {
  final two = meters.toStringAsFixed(2);
  return two.endsWith('0') ? meters.toStringAsFixed(1) : two;
}

/// Supported water depth levels for RQF-312 & RQF-313.
enum FloodDepthLevel {
  ankle('ankle', 'Ankle', 'Up to ~15 cm (shoe/ankle level)', 0.0, 0.15),
  knee('knee', 'Knee', 'Up to ~50 cm (knee level)', 0.3, 0.5),
  waist('waist', 'Waist', 'Up to ~100 cm (hip/waist level)', 0.7, 1.0),
  chest('chest', 'Chest', 'Up to ~130 cm (chest/shoulder level)', 1.1, 1.3),
  roof('roof', 'Roof', 'Above head / trapped on roof', 1.5, 2.5);

  const FloodDepthLevel(
      this.value,
      this.label,
      this.description,
      this.minMeters,
      this.maxMeters,
      );

  final String value;
  final String label;
  final String description;
  final double minMeters;
  final double maxMeters;

  /// The depth range in metres, such as "0.3 to 0.5 m".
  String get rangeLabel =>
      '${formatMeters(minMeters)} to ${formatMeters(maxMeters)} m';

  static FloodDepthLevel? fromValue(String? raw) {
    if (raw == null) return null;
    for (final level in FloodDepthLevel.values) {
      if (level.value == raw.toLowerCase().trim()) return level;
    }
    return null;
  }
}

class DepthEstimationResult {
  const DepthEstimationResult({
    required this.level,
    required this.isAiEstimated,
    this.confidence,
    this.minMeters,
    this.maxMeters,
  });

  final FloodDepthLevel level;
  final bool isAiEstimated;
  final double? confidence;
  final double? minMeters;
  final double? maxMeters;

  String get rangeText {
    final min = minMeters ?? level.minMeters;
    final max = maxMeters ?? level.maxMeters;
    return '${formatMeters(min)} to ${formatMeters(max)} m';
  }
}

/// Sends the photo body to the `estimate_flood_depth` Edge Function and gives
/// back its answer, or null when there is none.
typedef DepthRemoteCall =
    Future<Map<String, dynamic>?> Function(Map<String, dynamic> body);

/// Estimates the water depth from a flood photo (RQF-313).
///
/// The photo goes to the `estimate_flood_depth` Edge Function, where Gemini
/// picks one of the five depth levels. Every failure (offline, not signed in,
/// unclear photo, AI down) gives null, so the resident picks the depth by hand
/// from the manual list. The answer is only an estimate and the resident can
/// always correct it.
class DepthEstimator {
  // ignore: prefer_initializing_formals
  DepthEstimator._({DepthRemoteCall? remoteCall}) : _remoteCall = remoteCall;

  /// For tests: a separate estimator with its own remote call. A test can
  /// also extend this class and override [estimateDepth].
  @visibleForTesting
  // ignore: prefer_initializing_formals
  DepthEstimator.forTesting({DepthRemoteCall? remoteCall}) : _remoteCall = remoteCall;

  static final DepthEstimator instance = DepthEstimator._();

  static const String modelAssetPath = 'assets/ml/flood_depth.tflite';

  /// How long to wait for the AI before the manual list is offered.
  static const Duration timeout = Duration(seconds: 20);

  final DepthRemoteCall? _remoteCall;
  bool? _cachedModelAvailable;

  /// Checks whether a non-empty, valid TFLite model exists in assets/ml/.
  /// The AI estimate does not need it (it runs on the server), so
  /// assets/ml/flood_depth.tflite is still only a 0-byte placeholder.
  Future<bool> isModelAvailable() async {
    if (_cachedModelAvailable != null) return _cachedModelAvailable!;

    try {
      final data = await rootBundle.load(modelAssetPath);
      if (data.lengthInBytes < 8) {
        _cachedModelAvailable = false;
        return false;
      }
      // A valid FlatBuffer TFLite model has at least 8 bytes and 'TFL3' magic.
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final hasTfl3Header =
          bytes[4] == 0x54 && // 'T'
              bytes[5] == 0x46 && // 'F'
              bytes[6] == 0x4C && // 'L'
              bytes[7] == 0x33; // '3'
      _cachedModelAvailable = hasTfl3Header;
      return hasTfl3Header;
    } catch (_) {
      _cachedModelAvailable = false;
      return false;
    }
  }

  /// Estimates the water depth from compressed JPEG bytes.
  ///
  /// Returns null when no estimate could be made, so the resident can pick
  /// the water depth manually.
  Future<DepthEstimationResult?> estimateDepth(Uint8List jpegBytes) async {
    if (jpegBytes.isEmpty) return null;

    final body = <String, dynamic>{
      'image_base64': base64Encode(jpegBytes),
      'mime_type': 'image/jpeg',
    };

    try {
      final data = await _invoke(body).timeout(timeout);
      if (data == null || data['available'] != true) return null;

      final level = FloodDepthLevel.fromValue(data['level']?.toString());
      if (level == null) return null;

      final confidence = data['confidence'];
      return DepthEstimationResult(
        level: level,
        isAiEstimated: true,
        confidence: confidence is num ? confidence.toDouble() : null,
      );
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _invoke(Map<String, dynamic> body) async {
    final custom = _remoteCall;
    if (custom != null) return custom(body);

    final response = await Supabase.instance.client.functions.invoke(
      'estimate_flood_depth',
      body: body,
    );
    final data = response.data;
    return data is Map ? Map<String, dynamic>.from(data) : null;
  }
}
