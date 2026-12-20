import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Full-screen camera scanner that resolves to the first decoded barcode.
///
/// The value is popped through [Navigator.pop] so the caller (the order
/// screen) can resolve it to a product. Manual SKU entry is always on screen
/// because web cameras and permissions are unreliable in the demo.
class ScanScreen extends StatefulWidget {
  /// Creates the scanner.
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final TextEditingController _manualController = TextEditingController();

  /// The camera can report the same code several times before the route pops;
  /// this makes the first detection win.
  bool _handled = false;

  @override
  void dispose() {
    _controller.dispose();
    _manualController.dispose();
    super.dispose();
  }

  /// Pops [value] once; later detections and empty payloads are ignored.
  void _finish(String value) {
    final trimmed = value.trim();
    if (_handled || trimmed.isEmpty) {
      return;
    }
    _handled = true;
    Navigator.of(context).pop(trimmed);
  }

  void _onDetect(BarcodeCapture capture) {
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw != null && raw.trim().isNotEmpty) {
        _finish(raw);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Scan product')),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  controller: _controller,
                  onDetect: _onDetect,
                  errorBuilder: (context, error) => const _CameraUnavailable(),
                ),
                // Keep the camera usable while still hinting what to do.
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    margin: const EdgeInsets.all(16),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Point the camera at the product QR code',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _ManualSkuEntry(controller: _manualController, onSubmit: _finish),
        ],
      ),
    );
  }
}

/// Message shown in place of the camera preview when it cannot start.
class _CameraUnavailable extends StatelessWidget {
  const _CameraUnavailable();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.no_photography_outlined,
                size: 40,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                'Camera unavailable — enter the SKU manually',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// SKU text field pinned under the camera area, usable on every platform.
class _ManualSkuEntry extends StatelessWidget {
  const _ManualSkuEntry({required this.controller, required this.onSubmit});

  final TextEditingController controller;
  final ValueChanged<String> onSubmit;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('scan-manual-sku'),
                  controller: controller,
                  textInputAction: TextInputAction.done,
                  onSubmitted: onSubmit,
                  decoration: const InputDecoration(
                    labelText: 'SKU (manual entry)',
                    hintText: 'e.g. DC-EXT-001',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('scan-use-sku'),
                onPressed: () => onSubmit(controller.text),
                child: const Text('Use SKU'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
