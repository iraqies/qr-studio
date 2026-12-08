import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:qr_studio/features/fix/seam_fixer.dart';

GrayFrame blankFrame({int width = 240, int height = 240, int background = 200}) {
  final pixels = Uint8List(width * height)..fillRange(0, width * height, background);
  return GrayFrame(width, height, pixels);
}

/// QR-like dot matrix: 8px dots every 16px, so no long dark runs exist.
void paintDots(GrayFrame f) {
  for (var y = 20; y < f.height - 20; y += 16) {
    for (var x = 20; x < f.width - 20; x += 16) {
      for (var dy = 0; dy < 8; dy++) {
        for (var dx = 0; dx < 8; dx++) {
          f.set(x + dx, y + dy, 40);
        }
      }
    }
  }
}

void paintLine(GrayFrame f, {required bool horizontal, required int at, int thickness = 3, int value = 40}) {
  final half = thickness ~/ 2;
  for (var t = -half; t <= half; t++) {
    for (var i = 0; i < (horizontal ? f.width : f.height); i++) {
      if (horizontal) {
        f.set(i, at + t, value);
      } else {
        f.set(at + t, i, value);
      }
    }
  }
}

void main() {
  group('GrayFrame', () {
    test('drops row padding when copying bytes', () {
      final bytes = Uint8List.fromList([
        1, 2, 99, 99, //
        3, 4, 99, 99, //
      ]);
      final frame = GrayFrame.fromBytes(width: 2, height: 2, bytes: bytes, rowStride: 4);
      expect([frame.at(0, 0), frame.at(1, 0), frame.at(0, 1), frame.at(1, 1)], [1, 2, 3, 4]);
    });

    test('downscales by box averaging', () {
      final f = blankFrame(width: 4, height: 4, background: 100);
      final small = f.downscaled(2);
      expect(small.width, 2);
      expect(small.height, 2);
      expect(small.at(0, 0), 100);
    });
  });

  group('SeamFixer', () {
    test('finds nothing in a clean dot matrix', () {
      final f = blankFrame();
      paintDots(f);
      expect(SeamFixer.detect(f), isEmpty);
    });

    test('detects a horizontal seam crossing a dot matrix', () {
      final f = blankFrame();
      paintDots(f);
      paintLine(f, horizontal: true, at: 130);
      final seams = SeamFixer.detect(f);
      expect(seams.where((s) => s.orientation == SeamOrientation.horizontal), isNotEmpty);
      final seam = seams.firstWhere((s) => s.orientation == SeamOrientation.horizontal);
      expect(seam.offsetAt(120), closeTo(130, 12));
    });

    test('detects a vertical seam crossing a dot matrix', () {
      final f = blankFrame();
      paintDots(f);
      paintLine(f, horizontal: false, at: 130);
      final seams = SeamFixer.detect(f);
      expect(seams.where((s) => s.orientation == SeamOrientation.vertical), isNotEmpty);
    });

    test('repair restores the background across the seam', () {
      final f = blankFrame();
      paintDots(f);
      paintLine(f, horizontal: true, at: 130);
      final result = SeamFixer.fix(f);
      var sum = 0;
      for (var x = 0; x < result.fixed.width; x++) {
        sum += result.fixed.at(x, 130);
      }
      expect(sum / result.fixed.width, greaterThan(150));
    });

    test('finds a faint shadow/highlight crease', () {
      final f = blankFrame();
      // shadow at x=100, highlight at x=108 - no dark line, just a groove
      for (var y = 0; y < f.height; y++) {
        for (var x = 96; x < 100; x++) {
          f.set(x, y, 180);
        }
        for (var x = 108; x < 112; x++) {
          f.set(x, y, 224);
        }
      }
      final seams = SeamFixer.detect(f);
      expect(seams.where((s) => s.orientation == SeamOrientation.vertical), isNotEmpty);
    });

    test('leaves a clean frame untouched', () {
      final f = blankFrame();
      paintDots(f);
      final result = SeamFixer.fix(f);
      expect(result.seams, isEmpty);
      expect(result.fixed.pixels, f.pixels);
    });
  });
}
