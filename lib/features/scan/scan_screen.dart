import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models/qr_entry.dart';
import '../../data/repositories/history_repository.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, required this.history});

  final HistoryRepository history;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_busy || capture.barcodes.isEmpty) return;
    final barcode = capture.barcodes.first;
    final value = barcode.rawValue;
    if (value == null || value.isEmpty) return;

    _busy = true;
    await HapticFeedback.mediumImpact();
    if (!mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ScanResultSheet(value: value, history: widget.history),
    );
    _busy = false;
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved to history')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan'),
        actions: [
          IconButton(
            tooltip: 'Torch',
            onPressed: () => _controller.toggleTorch(),
            icon: const Icon(Icons.flash_on_rounded),
          ),
          IconButton(
            tooltip: 'Switch camera',
            onPressed: () => _controller.switchCamera(),
            icon: const Icon(Icons.cameraswitch_rounded),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(controller: _controller, onDetect: _onDetect),
          IgnorePointer(
            child: CustomPaint(painter: _ScanOverlayPainter(color: scheme.primary)),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 32,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'Point at a QR code',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanOverlayPainter extends CustomPainter {
  _ScanOverlayPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final window = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: size.shortestSide * 0.72,
      height: size.shortestSide * 0.72,
    );
    final rrect = RRect.fromRectAndRadius(window, const Radius.circular(32));

    final dim = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addRRect(rrect),
    );
    canvas.drawPath(dim, Paint()..color = Colors.black.withValues(alpha: 0.35));

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const corner = 36.0;
    final left = window.left;
    final right = window.right;
    final top = window.top;
    final bottom = window.bottom;
    canvas.drawLine(Offset(left, top + corner), Offset(left, top), stroke);
    canvas.drawLine(Offset(left, top), Offset(left + corner, top), stroke);
    canvas.drawLine(Offset(right - corner, top), Offset(right, top), stroke);
    canvas.drawLine(Offset(right, top), Offset(right, top + corner), stroke);
    canvas.drawLine(Offset(left, bottom - corner), Offset(left, bottom), stroke);
    canvas.drawLine(Offset(left, bottom), Offset(left + corner, bottom), stroke);
    canvas.drawLine(Offset(right - corner, bottom), Offset(right, bottom), stroke);
    canvas.drawLine(Offset(right, bottom), Offset(right, bottom - corner), stroke);
  }

  @override
  bool shouldRepaint(covariant _ScanOverlayPainter oldDelegate) => oldDelegate.color != color;
}

class _ScanResultSheet extends StatelessWidget {
  const _ScanResultSheet({required this.value, required this.history});

  final String value;
  final HistoryRepository history;

  Uri? get _openable {
    final uri = Uri.tryParse(value);
    if (uri == null) return null;
    const schemes = {'http', 'https', 'mailto', 'tel', 'sms', 'geo'};
    return schemes.contains(uri.scheme) ? uri : null;
  }

  String get _label {
    final uri = Uri.tryParse(value);
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty) {
      return uri.host;
    }
    return value.length > 48 ? '${value.substring(0, 48)}…' : value;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final openable = _openable;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.qr_code_rounded, color: scheme.primary),
                const SizedBox(width: 8),
                Text('QR code found', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 180),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(16),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace'),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: value));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Copied')),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copy'),
                  ),
                ),
                if (openable != null) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => launchUrl(openable, mode: LaunchMode.externalApplication),
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('Open'),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  await history.add(QrEntry(
                    id: DateTime.now().microsecondsSinceEpoch.toString(),
                    kind: EntryKind.scanned,
                    format: 'Scanned',
                    content: value,
                    label: _label,
                    createdAt: DateTime.now(),
                  ));
                  if (context.mounted) Navigator.of(context).pop(true);
                },
                icon: const Icon(Icons.bookmark_add_rounded),
                label: const Text('Save to history'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
