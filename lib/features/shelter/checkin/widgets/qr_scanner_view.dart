// ResQFlood | Shelter Manager | Check-in: QR scanner (RQF-430)
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../models/household.dart';

/// Camera scanner with a flashlight button and a camera switch button.
///
/// [onScanned] only receives a valid household code such as `HH-8402`.
class QrScannerView extends StatelessWidget {
  const QrScannerView({
    super.key,
    required this.onScanned,
    this.enabled = true,
  });

  final Future<void> Function(String code) onScanned;

  /// When false, the camera stays open but new codes are ignored.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio: 1,
        // The shelter tabs all stay loaded. Use the camera only while the
        // Check-in tab is the one on screen.
        child: Visibility.of(context)
            ? _CameraScanner(onScanned: onScanned, enabled: enabled)
            : const ColoredBox(color: Colors.black),
      ),
    );
  }
}

class _CameraScanner extends StatefulWidget {
  const _CameraScanner({required this.onScanned, required this.enabled});

  final Future<void> Function(String code) onScanned;
  final bool enabled;

  @override
  State<_CameraScanner> createState() => _CameraScannerState();
}

class _CameraScannerState extends State<_CameraScanner> {
  /// The same QR is not read again until this time has passed.
  static const Duration _repeatDelay = Duration(seconds: 5);

  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );

  bool _processing = false;
  bool _wrongQr = false;
  String? _lastCode;
  DateTime? _lastScanAt;

  Future<void> _handleDetection(BarcodeCapture capture) async {
    if (_processing || !widget.enabled) return;

    final values = capture.barcodes
        .map((barcode) => barcode.rawValue)
        .whereType<String>();
    if (values.isEmpty) return;

    final code = values
        .map(Household.parseCode)
        .whereType<String>()
        .firstOrNull;
    if (_wrongQr != (code == null)) {
      setState(() => _wrongQr = code == null);
    }
    if (code == null) return;

    final lastScanAt = _lastScanAt;
    if (code == _lastCode &&
        lastScanAt != null &&
        DateTime.now().difference(lastScanAt) < _repeatDelay) {
      return;
    }

    _processing = true;
    try {
      await widget.onScanned(code);
    } finally {
      _processing = false;
      _lastCode = code;
      _lastScanAt = DateTime.now();
    }
  }

  Future<void> _runCameraAction(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The camera could not do that.')),
      );
    }
  }

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          controller: _controller,
          onDetect: _handleDetection,
          errorBuilder: (context, error) => _CameraError(error: error),
        ),
        IgnorePointer(
          child: Center(
            child: FractionallySizedBox(
              widthFactor: 0.65,
              heightFactor: 0.65,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.greenAccent, width: 3),
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 8,
          right: 8,
          child: ValueListenableBuilder<MobileScannerState>(
            valueListenable: _controller,
            builder: (context, camera, _) => _buildButtons(camera),
          ),
        ),
        Positioned(
          bottom: 12,
          left: 12,
          right: 12,
          child: IgnorePointer(
            child: Text(
              _wrongQr
                  ? 'This is not a household QR pass'
                  : 'Align the household QR pass inside the frame',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                shadows: [Shadow(blurRadius: 5)],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildButtons(MobileScannerState camera) {
    final torchOn = camera.torchState == TorchState.on;
    final hasTorch =
        camera.isRunning && camera.torchState != TorchState.unavailable;
    // The number of cameras is unknown (null) on some devices.
    final canSwitch = camera.isRunning && (camera.availableCameras ?? 2) > 1;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          key: const Key('scanner_flashlight_button'),
          tooltip: torchOn ? 'Turn flashlight off' : 'Turn flashlight on',
          onPressed: hasTorch
              ? () => _runCameraAction(_controller.toggleTorch)
              : null,
          icon: Icon(torchOn ? Icons.flash_on : Icons.flash_off),
        ),
        const SizedBox(width: 4),
        IconButton.filledTonal(
          key: const Key('scanner_switch_camera_button'),
          tooltip: 'Switch camera',
          onPressed: canSwitch
              ? () => _runCameraAction(_controller.switchCamera)
              : null,
          icon: const Icon(Icons.cameraswitch),
        ),
      ],
    );
  }
}

class _CameraError extends StatelessWidget {
  const _CameraError({required this.error});

  final MobileScannerException error;

  @override
  Widget build(BuildContext context) {
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;

    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            denied
                ? 'Camera permission is off. Allow the camera for ResQFlood in '
                      'your settings, then open this tab again.'
                : 'The camera could not start. Close other apps that use the '
                      'camera, then open this tab again.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ),
    );
  }
}
