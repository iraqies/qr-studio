import 'dart:io';

import 'package:image/image.dart' as img;

import 'package:qr_studio/features/fix/seam_fixer.dart';

/// Runs the QR seam repair on a photo and writes a repaired preview.
///
///   dart run tools/verify_seam_fixer.dart photo.jpg [out.png]
void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('usage: dart run tools/verify_seam_fixer.dart photo.jpg [out.png]');
    exit(64);
  }
  final decoded = img.decodeImage(File(args[0]).readAsBytesSync());
  if (decoded == null) {
    stderr.writeln('could not decode ${args[0]}');
    exit(1);
  }

  final gray = img.grayscale(decoded);
  final pixels = gray.getBytes();
  final frame = GrayFrame(gray.width, gray.height, pixels);

  final result = SeamFixer.fix(frame);
  stdout.writeln('frame: ${gray.width}x${gray.height}');
  stdout.writeln('seams: ${result.seams.length}');
  for (final seam in result.seams) {
    stdout.writeln('  $seam');
  }

  final out = img.Image.fromBytes(
    width: result.fixed.width,
    height: result.fixed.height,
    bytes: result.fixed.pixels.buffer,
    numChannels: 1,
  ).convert(numChannels: 3);
  final outPath = args.length > 1 ? args[1] : 'repaired_preview.png';
  File(outPath).writeAsBytesSync(img.encodePng(out));
  stdout.writeln('wrote $outPath');
}
