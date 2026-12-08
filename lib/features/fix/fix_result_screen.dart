import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/widgets/expressive.dart';
import '../../data/repositories/history_repository.dart';

class FixResultScreen extends StatefulWidget {
  const FixResultScreen({
    super.key,
    required this.originalJpeg,
    required this.fixedJpeg,
    required this.width,
    required this.height,
    required this.seamCount,
    required this.history,
  });

  final Uint8List originalJpeg;
  final Uint8List fixedJpeg;
  final int width;
  final int height;
  final int seamCount;
  final HistoryRepository history;

  @override
  State<FixResultScreen> createState() => _FixResultScreenState();
}

class _FixResultScreenState extends State<FixResultScreen> {
  double _split = 0.5;

  Future<void> _share() async {
    final directory = await getTemporaryDirectory();
    final file = File('${directory.path}/qrstudio_fixed_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await file.writeAsBytes(widget.fixedJpeg);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], text: 'Repaired with QR Studio'));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final aspect = widget.height == 0 ? 0.75 : widget.width / widget.height;

    return Scaffold(
      appBar: AppBar(title: const Text('Repair')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              void moveTo(double dx) =>
                  setState(() => _split = (dx / width).clamp(0.0, 1.0));
              return GestureDetector(
                onTapDown: (d) => moveTo(d.localPosition.dx),
                onHorizontalDragUpdate: (d) => moveTo(d.localPosition.dx),
                child: AspectRatio(
                  aspectRatio: aspect,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(widget.originalJpeg, fit: BoxFit.cover),
                        ClipRect(
                          clipper: _LeftClipper(_split),
                          child: Image.memory(widget.fixedJpeg, fit: BoxFit.cover),
                        ),
                        Positioned(
                          left: width * _split - 1,
                          top: 0,
                          bottom: 0,
                          child: Container(width: 2, color: Colors.white),
                        ),
                        Positioned(
                          left: width * _split - 18,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 10),
                                ],
                              ),
                              child: Icon(Icons.compare_arrows_rounded, size: 20, color: scheme.primary),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 14,
                          top: 14,
                          child: PillTag(label: 'FIXED', color: scheme.primary),
                        ),
                        Positioned(
                          right: 14,
                          top: 14,
                          child: PillTag(label: 'ORIGINAL', color: Colors.black.withValues(alpha: 0.6)),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          ExpressiveCard(
            child: Row(
              children: [
                Icon(Icons.healing_rounded, color: scheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.seamCount == 0
                        ? 'No seam lines were detected in this shot.'
                        : '${widget.seamCount} seam line${widget.seamCount == 1 ? '' : 's'} repaired.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                PillTag(label: '${widget.width}Ã—${widget.height}'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _share,
            icon: const Icon(Icons.ios_share_rounded),
            label: const Text('Share repaired image'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text('Scan it from the Scan tab'),
          ),
        ],
      ),
    );
  }
}

class _LeftClipper extends CustomClipper<Rect> {
  _LeftClipper(this.fraction);

  final double fraction;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(covariant _LeftClipper oldClipper) => oldClipper.fraction != fraction;
}
