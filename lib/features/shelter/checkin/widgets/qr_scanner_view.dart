import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class QrScannerView extends StatefulWidget {
  const QrScannerView({
    super.key,
    required this.onScanned,
    this.enabled = true,
  });

  final Future<void> Function(String token) onScanned;
  final bool enabled;

  @override
  State<QrScannerView> createState() => _QrScannerViewState();
}

class _QrScannerViewState extends State<QrScannerView> {
  final MobileScannerController _controller = MobileScannerController();
  bool _processing = false;

  Future<void> _handleDetection(BarcodeCapture capture) async {
    if (_processing || !widget.enabled) return;

    final value = capture.barcodes
        .map((barcode) => barcode.rawValue)
        .whereType<String>()
        .firstWhere(
          (value) => RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(value),
          orElse: () => '',
        );

    if (value.isEmpty) return;

    _processing = true;
    await _controller.stop();

    try {
      await widget.onScanned(value);
    } finally {
      if (mounted) {
        _processing = false;
        if (widget.enabled) {
          await _controller.start();
        }
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio: 1,
        child: Stack(
          fit: StackFit.expand,
          children: [
            MobileScanner(
              controller: _controller,
              onDetect: _handleDetection,
            ),
            IgnorePointer(
              child: Center(
                child: Container(
                  width: 230,
                  height: 230,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: Colors.greenAccent,
                      width: 3,
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              ),
            ),
            const Positioned(
              bottom: 16,
              left: 12,
              right: 12,
              child: Text(
                'Align the resident QR pass inside the frame',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  shadows: [Shadow(blurRadius: 5)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
 