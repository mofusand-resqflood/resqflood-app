// RQF-312: take a flood photo (preview, retake, compress) and pick the water
// depth by hand when no AI model is available.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_image_compress_platform_interface/flutter_image_compress_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:resqflood_app/features/resident/sos/widgets/depth_photo_capture.dart';
import 'package:resqflood_app/services/depth_estimator.dart';

/// A real 1x1 PNG, so the preview can decode it.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

Uint8List _photoOfSize(int bytes) {
  final data = Uint8List(bytes);
  data.setRange(0, _png.length, _png);
  return data;
}

/// Gives the widget the photos it asks for, in order.
class _FakePicker extends ImagePickerPlatform {
  _FakePicker(this.photos);

  final List<XFile?> photos;
  int calls = 0;
  ImageSource? lastSource;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    lastSource = source;
    final index = calls < photos.length ? calls : photos.length - 1;
    calls++;
    return photos[index];
  }

  @override
  Future<LostDataResponse> getLostData() async => LostDataResponse.empty();
}

/// Replaces the phone's JPEG compressor. [shrink] decides the new size, or a
/// null result makes the compressor fail (the widget then keeps the original).
class _FakeCompressor extends FlutterImageCompressPlatform {
  _FakeCompressor(this.shrink);

  final int Function(int rawLength)? shrink;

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
  }) async {
    final fn = shrink;
    if (fn == null) throw StateError('compress failed');
    return _photoOfSize(fn(image.length));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not used here');
}

void _mockCompressor(WidgetTester tester, int Function(int rawLength) shrink) {
  final original = FlutterImageCompressPlatform.instance;
  FlutterImageCompressPlatform.instance = _FakeCompressor(shrink);
  addTearDown(() => FlutterImageCompressPlatform.instance = original);
}

void _mockBrokenCompressor(WidgetTester tester) {
  final original = FlutterImageCompressPlatform.instance;
  FlutterImageCompressPlatform.instance = _FakeCompressor(null);
  addTearDown(() => FlutterImageCompressPlatform.instance = original);
}

class _Result {
  Uint8List? photo;
  FloodDepthLevel? depth;
  int calls = 0;
}

Future<_Result> _pump(
  WidgetTester tester, {
  Uint8List? initialPhoto,
  FloodDepthLevel? initialDepth,
  bool enabled = true,
}) async {
  tester.view.physicalSize = const Size(1080, 3000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);

  final result = _Result();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DepthPhotoCapture(
            initialPhoto: initialPhoto,
            initialDepth: initialDepth,
            enabled: enabled,
            onChanged: (photo, depth) {
              result.photo = photo;
              result.depth = depth;
              result.calls++;
            },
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

  setUp(() => originalPicker = ImagePickerPlatform.instance);
  tearDown(() => ImagePickerPlatform.instance = originalPicker);

  group('RQF-312 DepthEstimator', () {
    test('the 5 depth levels are ankle, knee, waist, chest and roof', () {
      expect(FloodDepthLevel.values.map((l) => l.value), [
        'ankle',
        'knee',
        'waist',
        'chest',
        'roof',
      ]);
    });

    test('fromValue reads a stored value and ignores case and spaces', () {
      expect(FloodDepthLevel.fromValue('Knee'), FloodDepthLevel.knee);
      expect(FloodDepthLevel.fromValue('  ROOF '), FloodDepthLevel.roof);
      expect(FloodDepthLevel.fromValue('deep'), isNull);
      expect(FloodDepthLevel.fromValue(null), isNull);
    });

    test(
      'the bundled model is an empty placeholder, so AI is not used',
      () async {
        expect(await DepthEstimator.instance.isModelAvailable(), isFalse);
      },
    );

    test('estimateDepth gives null, so the resident picks the depth', () async {
      expect(await DepthEstimator.instance.estimateDepth(_png), isNull);
    });
  });

  group('RQF-312 DepthPhotoCapture manual depth', () {
    testWidgets('lists the 5 depths when there is no photo yet', (
      tester,
    ) async {
      await _pump(tester);
      for (final label in ['Ankle', 'Knee', 'Waist', 'Chest', 'Roof']) {
        expect(find.widgetWithText(ChoiceChip, label), findsOneWidget);
      }
      expect(find.text('Take Flood Photo'), findsOneWidget);
      expect(find.text('Gallery'), findsOneWidget);
    });

    testWidgets('picking a depth reports it with the description', (
      tester,
    ) async {
      final result = await _pump(tester);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Waist'));
      await tester.pump();

      expect(result.depth, FloodDepthLevel.waist);
      expect(result.photo, isNull);
      expect(find.textContaining('Selected: Waist'), findsOneWidget);
    });

    testWidgets('a saved depth is shown again when the form reopens', (
      tester,
    ) async {
      await _pump(tester, initialDepth: FloodDepthLevel.chest);
      expect(find.textContaining('Selected: Chest'), findsOneWidget);
    });

    testWidgets('a disabled form cannot be changed', (tester) async {
      final result = await _pump(tester, enabled: false);
      await tester.tap(
        find.widgetWithText(ChoiceChip, 'Knee'),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(result.calls, 0);
    });
  });

  group('RQF-312 DepthPhotoCapture photo', () {
    testWidgets('takes a photo, compresses it and shows the preview', (
      tester,
    ) async {
      final raw = _photoOfSize(400 * 1024);
      ImagePickerPlatform.instance = _FakePicker([XFile.fromData(raw)]);
      _mockCompressor(tester, (n) => n ~/ 4);
      final result = await _pump(tester);

      await _takePhoto(tester);

      expect(ImagePickerPlatform.instance, isA<_FakePicker>());
      expect(
        (ImagePickerPlatform.instance as _FakePicker).lastSource,
        ImageSource.camera,
      );
      expect(result.photo, isNotNull);
      expect(result.photo!.length, raw.length ~/ 4);
      expect(find.text('400 KB → 100 KB'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Retake Photo'), findsOneWidget);
    });

    testWidgets('with no AI model it asks for the depth by hand', (
      tester,
    ) async {
      ImagePickerPlatform.instance = _FakePicker([
        XFile.fromData(_photoOfSize(50 * 1024)),
      ]);
      _mockCompressor(tester, (n) => n ~/ 2);
      final result = await _pump(tester);

      await _takePhoto(tester);
      expect(
        find.textContaining('Please select the water depth manually'),
        findsOneWidget,
      );
      expect(result.depth, isNull);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Knee'));
      await tester.pump();
      expect(result.depth, FloodDepthLevel.knee);
      expect(result.photo, isNotNull);
    });

    testWidgets('Gallery uses the gallery source', (tester) async {
      final picker = _FakePicker([XFile.fromData(_photoOfSize(20 * 1024))]);
      ImagePickerPlatform.instance = picker;
      _mockCompressor(tester, (n) => n ~/ 2);
      await _pump(tester);

      await tester.tap(find.text('Gallery'));
      await tester.pumpAndSettle();

      expect(picker.lastSource, ImageSource.gallery);
    });

    testWidgets('Retake Photo asks the camera again and replaces the photo', (
      tester,
    ) async {
      final picker = _FakePicker([
        XFile.fromData(_photoOfSize(100 * 1024)),
        XFile.fromData(_photoOfSize(300 * 1024)),
      ]);
      ImagePickerPlatform.instance = picker;
      _mockCompressor(tester, (n) => n ~/ 2);
      final result = await _pump(tester);

      await _takePhoto(tester);
      expect(result.photo!.length, 50 * 1024);

      await tester.tap(find.text('Retake Photo'));
      await tester.pumpAndSettle();

      expect(picker.calls, 2);
      expect(result.photo!.length, 150 * 1024);
    });

    testWidgets('Remove clears the photo and keeps the chosen depth', (
      tester,
    ) async {
      ImagePickerPlatform.instance = _FakePicker([
        XFile.fromData(_photoOfSize(60 * 1024)),
      ]);
      _mockCompressor(tester, (n) => n ~/ 2);
      final result = await _pump(tester, initialDepth: FloodDepthLevel.ankle);

      await _takePhoto(tester);
      expect(result.photo, isNotNull);

      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();

      expect(result.photo, isNull);
      expect(result.depth, FloodDepthLevel.ankle);
      expect(find.text('Take Flood Photo'), findsOneWidget);
    });

    testWidgets('a photo that was already compressed shows its preview', (
      tester,
    ) async {
      await _pump(tester, initialPhoto: _photoOfSize(30 * 1024));
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Retake Photo'), findsOneWidget);
    });

    testWidgets('if compression fails the original photo is kept', (
      tester,
    ) async {
      final raw = _photoOfSize(80 * 1024);
      ImagePickerPlatform.instance = _FakePicker([XFile.fromData(raw)]);
      _mockBrokenCompressor(tester);
      final result = await _pump(tester);

      await _takePhoto(tester);

      expect(result.photo!.length, raw.length);
    });
  });

  group('RQF-312 DepthPhotoCapture refuses bad photos', () {
    testWidgets('cancelling the camera says no photo was selected', (
      tester,
    ) async {
      ImagePickerPlatform.instance = _FakePicker([null]);
      final result = await _pump(tester);

      await _takePhoto(tester);

      expect(find.text('No photo was selected.'), findsOneWidget);
      expect(result.photo, isNull);
    });

    testWidgets('an empty file is refused', (tester) async {
      ImagePickerPlatform.instance = _FakePicker([
        XFile.fromData(Uint8List(0)),
      ]);
      final result = await _pump(tester);

      await _takePhoto(tester);

      expect(find.text('Selected image file is empty.'), findsOneWidget);
      expect(result.photo, isNull);
    });

    testWidgets('a photo over 20 MB is refused', (tester) async {
      ImagePickerPlatform.instance = _FakePicker([
        XFile.fromData(Uint8List(20 * 1024 * 1024 + 1)),
      ]);
      final result = await _pump(tester);

      await _takePhoto(tester);

      expect(
        find.text('Please choose an image smaller than 20 MB.'),
        findsOneWidget,
      );
      expect(result.photo, isNull);
    });

    testWidgets('a photo still over 5 MB after compression is refused', (
      tester,
    ) async {
      ImagePickerPlatform.instance = _FakePicker([
        XFile.fromData(_photoOfSize(8 * 1024 * 1024)),
      ]);
      _mockCompressor(tester, (n) => n);
      final result = await _pump(tester);

      await _takePhoto(tester);

      expect(
        find.text('Photo must be under 5 MB after compression.'),
        findsOneWidget,
      );
      expect(result.photo, isNull);
    });
  });

  group('RQF-312 10 sample flood photos', () {
    // Sizes in KB: phone photos from small to large. Each must be compressed
    // below the original and stay under the 5 MB upload limit.
    const sizesKb = [80, 150, 320, 600, 900, 1400, 2200, 3500, 6000, 12000];

    for (final kb in sizesKb) {
      testWidgets('sample photo of $kb KB is compressed and accepted', (
        tester,
      ) async {
        final raw = _photoOfSize(kb * 1024);
        ImagePickerPlatform.instance = _FakePicker([XFile.fromData(raw)]);
        _mockCompressor(tester, (n) => n ~/ 3);
        final result = await _pump(tester);

        await _takePhoto(tester);

        expect(result.photo, isNotNull, reason: '$kb KB photo');
        expect(result.photo!.length, lessThan(raw.length));
        expect(result.photo!.length, lessThan(5 * 1024 * 1024));
        expect(find.text('Retake Photo'), findsOneWidget);
      });
    }
  });
}
