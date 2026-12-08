import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../../data/repositories/history_repository.dart';
import 'fix_result_screen.dart';
import 'seam_fixer.dart';

/// Runs in a background isolate: detects seams in a live camera frame,
/// repairs them and encodes a small JPEG preview.
Map<String, dynamic> _analyzeFrame(Map<String, dynamic> input) {
  final frame = GrayFrame(
    input['width'] as int,
    input['height'] as int,
    input['bytes'] as Uint8List,
  );
  final result = SeamFixer.fix(frame);
  final preview = img.Image.fromBytes(
    width: result.fixed.width,
    height: result.fixed.height,
    bytes: result.fixed.pixels.buffer,
    numChannels: 1,
  ).convert(numChannels: 3);
  return {
    'width': result.fixed.width,
    'height': result.fixed.height,
    'seams': [
      for (final s in result.seams) {'o': s.orientation.name, 'off': s.offset, 'sl': s.slope},
    ],
    'preview': Uint8List.fromList(img.encodeJpg(preview, quality: 70)),
  };
}

/// Runs in a background isolate: repairs a full camera photo.
Map<String, dynamic> _fixPhoto(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return {'error': 'Could not decode photo'};

  final gray = img.grayscale(decoded);
  final width = gray.width;
  final height = gray.height;
  final pixels = Uint8List(width * height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final p = gray.getPixel(x, y);
      pixels[y * width + x] = p.r.round().clamp(0, 255);
    }
  }

  final result = SeamFixer.fix(GrayFrame(width, height, pixels));
  var fixed = img.Image.fromBytes(
    width: result.fixed.width,
    height: result.fixed.height,
    bytes: result.fixed.pixels.buffer,
    numChannels: 1,
  ).convert(numChannels: 3);
  // The sensor frame is landscape; rotate it back for portrait captures.
  if (height > width && fixed.width > fixed.height) {
    fixed = img.copyRotate(fixed, angle: 90);
  }
  return {
    'jpg': Uint8List.fromList(img.encodeJpg(fixed, quality: 88)),
    'width': fixed.width,
    'height': fixed.height,
    'seams': [
      for (final s in result.seams) {'o': s.orientation.name, 'off': s.offset, 'sl': s.slope},
    ],
  };
}

class FixScreen extends StatefulWidget {
  const FixScreen({super.key, required this.history});

  final HistoryRepository history;

  @override
  State<FixScreen> createState() => _FixScreenState();
}

class _FixScreenState extends State<FixScreen> with WidgetsBindingObserver {
  CameraController? _camera;
  bool _ready = false;
  String? _error;
  bool _autoFix = true;
  bool _processing = false;
  bool _capturing = false;
  bool _torch = false;
  int _frameCount = 0;
  List<Seam> _seams = const [];
  Uint8List? _preview;
  int _analysisWidth = 0;
  int _analysisHeight = 0;
  DateTime _lastPreviewAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _camera?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _camera?.dispose();
      _camera = null;
      _ready = false;
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() => _error = 'No camera found on this device');
        return;
      }
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _camera = controller;
        _ready = true;
      });
      await controller.startImageStream(_onFrame);
    } on CameraException catch (e) {
      if (mounted) setState(() => _error = e.description ?? 'Camera unavailable');
    }
  }

  GrayFrame? _grayFromCameraImage(CameraImage image) {
    if (image.planes.isEmpty) return null;
    final plane = image.planes.first;
    if (image.format.group == ImageFormatGroup.bgra8888) {
      final out = Uint8List(image.width * image.height);
      final stride = plane.bytesPerRow;
      for (var y = 0; y < image.height; y++) {
        for (var x = 0; x < image.width; x++) {
          final i = y * stride + x * 4;
          if (i + 2 >= plane.bytes.length) continue;
          out[y * image.width + x] =
              (plane.bytes[i] * 29 + plane.bytes[i + 1] * 150 + plane.bytes[i + 2] * 77) >> 8;
        }
      }
      return GrayFrame(image.width, image.height, out);
    }
    // yuv420 (and anything else exposing a luma plane): plane 0 is luma.
    return GrayFrame.fromBytes(
      width: image.width,
      height: image.height,
      bytes: plane.bytes,
      rowStride: plane.bytesPerRow,
    );
  }

  void _onFrame(CameraImage image) {
    if (!_autoFix || _processing || !mounted) return;
    _frameCount++;
    if (_frameCount % 5 != 0) return;

    final frame = _grayFromCameraImage(image)?.downscaled(720);
    if (frame == null) return;
    _processing = true;
    compute(_analyzeFrame, {
      'width': frame.width,
      'height': frame.height,
      'bytes': frame.pixels,
    }).then((result) {
      if (!mounted) return;
      final now = DateTime.now();
      final seams = <Seam>[
        for (final s in result['seams'] as List)
          Seam(
            orientation: (s['o'] as String) == 'horizontal'
                ? SeamOrientation.horizontal
                : SeamOrientation.vertical,
            offset: (s['off'] as num).toDouble(),
            slope: (s['sl'] as num).toDouble(),
          ),
      ];
      final refreshPreview =
          now.difference(_lastPreviewAt) > const Duration(milliseconds: 700);
      setState(() {
        _seams = seams;
        _analysisWidth = result['width'] as int;
        _analysisHeight = result['height'] as int;
        if (refreshPreview) {
          _preview = result['preview'] as Uint8List;
          _lastPreviewAt = now;
        }
      });
    }).catchError((Object error) {
      debugPrint('live analysis failed: $error');
    }).whenComplete(() => _processing = false);
  }

  Future<void> _capture() async {
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized || _capturing) return;
    setState(() => _capturing = true);
    try {
      await camera.stopImageStream();
      final shot = await camera.takePicture();
      final bytes = await shot.readAsBytes();
      final result = await compute(_fixPhoto, bytes);
      if (!mounted) return;
      if (result['error'] != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(result['error'] as String)));
      } else {
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => FixResultScreen(
            originalJpeg: bytes,
            fixedJpeg: result['jpg'] as Uint8List,
            width: result['width'] as int,
            height: result['height'] as int,
            seamCount: (result['seams'] as List).length,
            history: widget.history,
          ),
        ));
      }
    } on CameraException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.description ?? 'Capture failed')));
      }
    } finally {
      _capturing = false;
      if (mounted) {
        setState(() {});
        await camera.startImageStream(_onFrame);
      }
    }
  }

  Future<void> _toggleTorch() async {
    final camera = _camera;
    if (camera == null) return;
    _torch = !_torch;
    await camera.setFlashMode(_torch ? FlashMode.torch : FlashMode.off);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Fix'),
        actions: [
          IconButton(
            tooltip: 'Torch',
            onPressed: _toggleTorch,
            icon: Icon(_torch ? Icons.flash_on_rounded : Icons.flash_off_rounded),
          ),
        ],
      ),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.no_photography_rounded, size: 48, color: scheme.error),
                    const SizedBox(height: 16),
                    Text(_error!, textAlign: TextAlign.center),
                  ],
                ),
              ),
            )
          : !_ready
              ? const Center(child: CircularProgressIndicator())
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    CameraPreview(_camera!),
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _SeamOverlayPainter(
                          seams: _seams,
                          frameWidth: _analysisWidth,
                          frameHeight: _analysisHeight,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 12,
                      left: 20,
                      right: 20,
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _seams.isEmpty ? Icons.check_circle_outline_rounded : Icons.healing_rounded,
                                  size: 16,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _seams.isEmpty ? 'No seams in view' : '${_seams.length} seam${_seams.length == 1 ? '' : 's'} detected',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text('Auto', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                                Switch(
                                  value: _autoFix,
                                  onChanged: (value) => setState(() => _autoFix = value),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 20,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Row(
                          children: [
                            _PreviewThumbnail(
                              preview: _preview,
                              seamCount: _seams.length,
                            ),
                            const Spacer(),
                            _CaptureButton(busy: _capturing, onTap: _capture),
                            const Spacer(),
                            SizedBox(
                              width: 56,
                              child: Column(
                                children: [
                                  Icon(Icons.grid_on_rounded, color: Colors.white.withValues(alpha: 0.8), size: 18),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Live fix',
                                    style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 10, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _PreviewThumbnail extends StatelessWidget {
  const _PreviewThumbnail({required this.preview, required this.seamCount});

  final Uint8List? preview;
  final int seamCount;

  @override
  Widget build(BuildContext context) {
    final image = preview;
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: image == null
          ? Icon(Icons.image_outlined, color: Colors.white.withValues(alpha: 0.7))
          : Image.memory(
              image,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            ),
    );
  }
}

class _CaptureButton extends StatelessWidget {
  const _CaptureButton({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: busy ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        width: 68,
        height: 68,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 4),
        ),
        padding: const EdgeInsets.all(5),
        child: DecoratedBox(
          decoration: BoxDecoration(color: busy ? scheme.outline : Colors.white, shape: BoxShape.circle),
          child: busy
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : null,
        ),
      ),
    );
  }
}

class _SeamOverlayPainter extends CustomPainter {
  _SeamOverlayPainter({
    required this.seams,
    required this.frameWidth,
    required this.frameHeight,
    required this.color,
  });

  final List<Seam> seams;
  final int frameWidth;
  final int frameHeight;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (seams.isEmpty || frameWidth == 0 || frameHeight == 0) return;
    // The analysis frame is in sensor orientation (usually landscape) while
    // the preview is portrait: map image axes onto screen axes.
    final rotated = (frameWidth >= frameHeight) != (size.width >= size.height);
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    for (final seam in seams) {
      late Offset a;
      late Offset b;
      if (seam.orientation == SeamOrientation.horizontal) {
        final y0 = seam.offsetAt(0);
        final y1 = seam.offsetAt(frameWidth.toDouble());
        if (rotated) {
          a = Offset(y0 / frameHeight * size.width, 0);
          b = Offset(y1 / frameHeight * size.width, size.height);
        } else {
          a = Offset(0, y0 / frameHeight * size.height);
          b = Offset(size.width, y1 / frameHeight * size.height);
        }
      } else {
        final x0 = seam.offsetAt(0);
        final x1 = seam.offsetAt(frameHeight.toDouble());
        if (rotated) {
          a = Offset(0, x0 / frameWidth * size.height);
          b = Offset(size.width, x1 / frameWidth * size.height);
        } else {
          a = Offset(x0 / frameWidth * size.width, 0);
          b = Offset(x1 / frameWidth * size.width, size.height);
        }
      }
      canvas.drawLine(a, b, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SeamOverlayPainter oldDelegate) =>
      oldDelegate.seams != seams ||
      oldDelegate.frameWidth != frameWidth ||
      oldDelegate.frameHeight != frameHeight;
}
