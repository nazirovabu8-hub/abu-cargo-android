import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/i18n.dart';

/// Result line shown on top of the camera after each scan.
typedef ScanFeedback = ({String text, Color color});

/// Phone camera barcode / QR scanner.
///
/// * [onCode] given → continuous mode (warehouse acceptance): every new code is
///   passed to [onCode] and its feedback is shown; the camera stays open.
/// * [onCode] null → single-shot mode: the page closes and returns the code.
class CameraScannerPage extends StatefulWidget {
  final String title;
  final Future<ScanFeedback> Function(String code)? onCode;
  const CameraScannerPage({super.key, required this.title, this.onCode});

  /// Opens the camera and returns the first scanned code (or null).
  static Future<String?> scanOnce(BuildContext context, String title) =>
      Navigator.push<String>(context, MaterialPageRoute(builder: (_) => CameraScannerPage(title: title)));

  @override
  State<CameraScannerPage> createState() => _CameraScannerPageState();
}

class _CameraScannerPageState extends State<CameraScannerPage> {
  final _controller = MobileScannerController(detectionSpeed: DetectionSpeed.normal, detectionTimeoutMs: 400);
  final _recent = <String, DateTime>{};
  ScanFeedback? _last;
  bool _busy = false;
  int _count = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_busy) return;
    final code = capture.barcodes.map((b) => b.rawValue).whereType<String>().map((s) => s.trim()).firstWhere(
          (s) => s.isNotEmpty,
          orElse: () => '',
        );
    if (code.isEmpty) return;
    // The camera sees the same label many times per second: ignore repeats for 4 s.
    final now = DateTime.now();
    final seen = _recent[code];
    if (seen != null && now.difference(seen).inSeconds < 4) return;
    _recent[code] = now;
    HapticFeedback.mediumImpact();
    SystemSound.play(SystemSoundType.click);

    if (widget.onCode == null) {
      if (mounted) Navigator.pop(context, code);
      return;
    }
    setState(() => _busy = true);
    try {
      final fb = await widget.onCode!(code);
      if (mounted) {
        setState(() {
          _last = fb;
          _count++;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _last = (text: '${tr('error')}: $e', color: Colors.red));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final continuous = widget.onCode != null;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(continuous ? '${widget.title} · $_count' : widget.title),
        actions: [
          IconButton(
            tooltip: tr('cam_torch'),
            icon: const Icon(Icons.flashlight_on_outlined),
            onPressed: () => _controller.toggleTorch(),
          ),
        ],
      ),
      body: Stack(children: [
        Positioned.fill(
          child: MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('${tr('cam_error')}\n${error.errorCode.name}',
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
              ),
            ),
          ),
        ),
        // Aim frame
        Center(
          child: Container(
            width: 280,
            height: 180,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 3),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 24,
          child: _last == null
              ? Text(tr('cam_hint'),
                  textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16))
              : Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: _last!.color, borderRadius: BorderRadius.circular(14)),
                  child: Text(_last!.text,
                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                ),
        ),
        if (_busy) const Positioned(top: 12, right: 12, child: CircularProgressIndicator(color: Colors.white)),
      ]),
    );
  }
}
