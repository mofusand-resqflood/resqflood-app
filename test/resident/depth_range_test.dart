// RQF-313: AI water depth range, user correction and manual fallback.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_image_compress_platform_interface/flutter_image_compress_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:resqflood_app/features/resident/sos/widgets/depth_photo_capture.dart';
import 'package:resqflood_app/services/depth_estimator.dart';

final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

class _FakePicker extends ImagePickerPlatform {
  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async => XFile.fromData(_png);

  @override
  Future<LostDataResponse> getLostData() async => LostDataResponse.empty();
}

class _FakeCompressor extends FlutterImageCompressPlatform {
  @override
  Future<Uint8List> compressWithList(
    Uint8List image, {
    int minWidth = 1920,
    int minHeight = 1080,
    int quality = 95,
    int rotate = 0,
    int inSampleSize = 1,
    bool autoCorrectionAngle = true,
    CompressFormat format = CompressFormat.jpeg,
    bool keepExif = false,
  }) async => image;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not used here');
}

/// Pretends that a trained model is bundled and answers with [result].
class _FakeEstimator extends DepthEstimator {
  _FakeEstimator(this.result) : super.forTesting();

  final DepthEstimationResult? result;

  @override
  Future<DepthEstimationResult?> estimateDepth(Uint8List jpegBytes) async =>
      result;
}

class _Result {
  FloodDepthLevel? depth;
}

Future<_Result> _pump(WidgetTester tester, DepthEstimator estimator) async {
  tester.view.physicalSize = const Size(1080, 3000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);

  final result = _Result();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DepthPhotoCapture(
            estimator: estimator,
            onChanged: (photo, depth) => result.depth = depth,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return result;
}

Future<void> _takePhoto(WidgetTester tester) async {
  await tester.tap(find.text('Take Flood Photo'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ImagePickerPlatform originalPicker;
  late FlutterImageCompressPlatform originalCompressor;

  setUp(() {
    originalPicker = ImagePickerPlatform.instance;
    originalCompressor = FlutterImageCompressPlatform.instance;
    ImagePickerPlatform.instance = _FakePicker();
    FlutterImageCompressPlatform.instance = _FakeCompressor();
  });

  tearDown(() {
    ImagePickerPlatform.instance = originalPicker;
    FlutterImageCompressPlatform.instance = originalCompressor;
  });

  group('RQF-313 depth ranges', () {
    test('each level has a range in metres', () {
      expect(FloodDepthLevel.ankle.rangeLabel, '0.0 to 0.15 m');
      expect(FloodDepthLevel.knee.rangeLabel, '0.3 to 0.5 m');
      expect(FloodDepthLevel.waist.rangeLabel, '0.7 to 1.0 m');
      expect(FloodDepthLevel.chest.rangeLabel, '1.1 to 1.3 m');
      expect(FloodDepthLevel.roof.rangeLabel, '1.5 to 2.5 m');
    });

    test('an estimate uses the level range unless the model gives its own', () {
      const byLevel = DepthEstimationResult(
        level: FloodDepthLevel.knee,
        isAiEstimated: true,
      );
      expect(byLevel.rangeText, '0.3 to 0.5 m');

      const own = DepthEstimationResult(
        level: FloodDepthLevel.knee,
        isAiEstimated: true,
        minMeters: 0.35,
        maxMeters: 0.45,
      );
      expect(own.rangeText, '0.35 to 0.45 m');
    });

    test('formatMeters keeps a second decimal only when it matters', () {
      expect(formatMeters(0.3), '0.3');
      expect(formatMeters(0.15), '0.15');
      expect(formatMeters(1.0), '1.0');
      expect(formatMeters(0), '0.0');
    });
  });

  group('RQF-313 DepthEstimator talks to the Edge Function', () {
    final photo = Uint8List.fromList([1, 2, 3, 4]);

    test('sends the photo and turns the answer into an estimate', () async {
      Map<String, dynamic>? sent;
      final estimator = DepthEstimator.forTesting(
        remoteCall: (body) async {
          sent = body;
          return {'available': true, 'level': 'knee', 'confidence': 0.82};
        },
      );

      final result = await estimator.estimateDepth(photo);

      expect(sent!['image_base64'], base64Encode(photo));
      expect(sent!['mime_type'], 'image/jpeg');
      expect(result, isNotNull);
      expect(result!.level, FloodDepthLevel.knee);
      expect(result.isAiEstimated, isTrue);
      expect(result.confidence, 0.82);
      expect(result.rangeText, '0.3 to 0.5 m');
    });

    test('gives null when the function has no estimate', () async {
      final estimator = DepthEstimator.forTesting(
        remoteCall: (_) async => {'available': false},
      );
      expect(await estimator.estimateDepth(photo), isNull);
    });

    test('gives null for an unknown level or an empty answer', () async {
      final unknown = DepthEstimator.forTesting(
        remoteCall: (_) async => {'available': true, 'level': 'deep'},
      );
      final empty = DepthEstimator.forTesting(remoteCall: (_) async => null);
      expect(await unknown.estimateDepth(photo), isNull);
      expect(await empty.estimateDepth(photo), isNull);
    });

    test('gives null when the call fails (offline, signed out)', () async {
      final estimator = DepthEstimator.forTesting(
        remoteCall: (_) async => throw Exception('offline'),
      );
      expect(await estimator.estimateDepth(photo), isNull);
    });

    test('does not call the function for an empty photo', () async {
      var called = false;
      final estimator = DepthEstimator.forTesting(
        remoteCall: (_) async {
          called = true;
          return {'available': true, 'level': 'knee'};
        },
      );
      expect(await estimator.estimateDepth(Uint8List(0)), isNull);
      expect(called, isFalse);
    });
  });

  group('RQF-313 AI estimate in the photo card', () {
    testWidgets('shows the AI depth range and selects that depth', (
      tester,
    ) async {
      final result = await _pump(
        tester,
        _FakeEstimator(
          const DepthEstimationResult(
            level: FloodDepthLevel.knee,
            isAiEstimated: true,
            confidence: 0.8,
          ),
        ),
      );

      await _takePhoto(tester);

      expect(
        find.textContaining('AI estimated: 0.3 to 0.5 m (Knee)'),
        findsOneWidget,
      );
      expect(
        find.textContaining('select the water depth manually'),
        findsNothing,
      );
      expect(result.depth, FloodDepthLevel.knee);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Knee'))
            .selected,
        isTrue,
      );
    });

    testWidgets('the resident can correct the AI estimate', (tester) async {
      final result = await _pump(
        tester,
        _FakeEstimator(
          const DepthEstimationResult(
            level: FloodDepthLevel.knee,
            isAiEstimated: true,
          ),
        ),
      );
      await _takePhoto(tester);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Waist'));
      await tester.pump();

      expect(result.depth, FloodDepthLevel.waist);
      expect(find.textContaining('AI estimated'), findsNothing);
      expect(
        find.textContaining('Selected: Waist (0.7 to 1.0 m)'),
        findsOneWidget,
      );
    });

    testWidgets('uses the manual list when the model is unavailable', (
      tester,
    ) async {
      final result = await _pump(tester, _FakeEstimator(null));

      await _takePhoto(tester);

      expect(find.textContaining('AI estimated'), findsNothing);
      expect(
        find.textContaining('Please select the water depth manually'),
        findsOneWidget,
      );
      expect(result.depth, isNull);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Ankle'));
      await tester.pump();
      expect(result.depth, FloodDepthLevel.ankle);
      expect(
        find.textContaining('Selected: Ankle (0.0 to 0.15 m)'),
        findsOneWidget,
      );
    });
  });
}
