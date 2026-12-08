import 'dart:math' as math;
import 'dart:typed_data';

/// A tiny grayscale frame.
///
/// Everything in the repair pipeline works on this type, which keeps the
/// algorithm pure Dart: no platform channels, fully unit-testable.
class GrayFrame {
  GrayFrame(this.width, this.height, this.pixels)
      : assert(pixels.length == width * height, 'pixels must match width*height');

  /// Copies [bytes] into a tight buffer, dropping row padding when needed.
  factory GrayFrame.fromBytes({
    required int width,
    required int height,
    required Uint8List bytes,
    int? rowStride,
  }) {
    final stride = rowStride ?? width;
    if (stride == width) {
      return GrayFrame(width, height, Uint8List.fromList(bytes.sublist(0, width * height)));
    }
    final out = Uint8List(width * height);
    for (var y = 0; y < height; y++) {
      out.setRange(y * width, (y + 1) * width, bytes, y * stride);
    }
    return GrayFrame(width, height, out);
  }

  final int width;
  final int height;
  final Uint8List pixels;

  int at(int x, int y) => pixels[y * width + x];

  void set(int x, int y, int value) => pixels[y * width + x] = value;

  GrayFrame clone() => GrayFrame(width, height, Uint8List.fromList(pixels));

  /// Integer box-downscale so the largest side is at most [maxSide].
  GrayFrame downscaled(int maxSide) {
    final factor = math.max(1, (math.max(width, height) / maxSide).ceil());
    if (factor == 1) return this;
    final w = width ~/ factor;
    final h = height ~/ factor;
    final out = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        var sum = 0;
        for (var dy = 0; dy < factor; dy++) {
          for (var dx = 0; dx < factor; dx++) {
            sum += at(x * factor + dx, y * factor + dy);
          }
        }
        out[y * w + x] = sum ~/ (factor * factor);
      }
    }
    return GrayFrame(w, h, out);
  }
}

enum SeamOrientation { horizontal, vertical }

/// A long, thin line crossing the QR code: a tile gap, a crease, a paper fold.
class Seam {
  const Seam({
    required this.orientation,
    required this.offset,
    this.slope = 0,
    this.strength = 0,
  });

  final SeamOrientation orientation;

  /// Center of the seam on the short axis: `y` at `x = 0` for horizontal
  /// seams, `x` at `y = 0` for vertical ones.
  final double offset;

  /// Drift per pixel along the long axis.
  final double slope;
  final double strength;

  double offsetAt(double along) => offset + slope * along;

  @override
  String toString() =>
      '${orientation.name} seam @ ${offset.toStringAsFixed(1)} '
      '(slope ${slope.toStringAsFixed(3)}, strength ${strength.toStringAsFixed(0)})';
}

class SeamFixResult {
  const SeamFixResult({required this.fixed, required this.seams});

  final GrayFrame fixed;
  final List<Seam> seams;
}

/// Detects and removes seam lines crossing a QR code.
///
/// Two complementary detectors are used:
///  * [darkLineSeams] - Hough voting restricted to near-axis angles, which
///    finds continuous dark gaps even when they are tilted.
///  * [gradientPairSeams] - finds faint seams that appear as a shadow/highlight
///    pair (consistent gradient sign across the whole frame).
class SeamFixer {
  const SeamFixer._();

  /// Larger frames are downscaled before analysis for speed.
  static const int maxAnalysisSide = 960;

  /// Half-width of the repaired band, in pixels.
  static const int defaultBand = 7;

  static SeamFixResult fix(GrayFrame frame, {int band = defaultBand}) {
    final working = frame.downscaled(maxAnalysisSide);
    final seams = detect(working);
    final fixed = working.clone();
    for (final seam in seams) {
      _inpaint(fixed, seam, band);
    }
    return SeamFixResult(fixed: fixed, seams: seams);
  }

  /// Detects seams without modifying the frame.
  static List<Seam> detect(GrayFrame frame) {
    final working = frame.downscaled(maxAnalysisSide);
    final threshold = _darkThreshold(working);
    final seams = <Seam>[
      ...darkLineSeams(working, threshold, horizontal: true),
      ...darkLineSeams(working, threshold, horizontal: false),
      ...gradientPairSeams(working, horizontal: true),
      ...gradientPairSeams(working, horizontal: false),
    ];
    return _merge(seams);
  }

  static int _darkThreshold(GrayFrame f) {
    var sum = 0;
    for (final p in f.pixels) {
      sum += p;
    }
    final mean = sum / f.pixels.length;
    return (0.72 * mean).clamp(80, 160).round();
  }

  /// Hough voting for near-horizontal / near-vertical dark lines.
  static List<Seam> darkLineSeams(GrayFrame f, int threshold, {required bool horizontal}) {
    final long = horizontal ? f.width : f.height;
    final cross = horizontal ? f.height : f.width;
    const step = 2;
    const maxAngle = 8.0;
    const angleStep = 2.0;
    const binSize = 3;
    final angles = <double>[for (var a = -maxAngle; a <= maxAngle + 0.01; a += angleStep) a];
    final maxDrift = (math.tan(maxAngle * math.pi / 180) * long).ceil();
    final binCount = ((cross + 2 * maxDrift) / binSize).ceil() + 1;

    final alongPts = <int>[];
    final acrossPts = <int>[];
    for (var y = 0; y < f.height; y += step) {
      for (var x = 0; x < f.width; x += step) {
        if (f.at(x, y) < threshold) {
          alongPts.add(horizontal ? x : y);
          acrossPts.add(horizontal ? y : x);
        }
      }
    }
    if (alongPts.isEmpty) return const [];

    final minVotes = 0.30 * long / step;
    final seams = <Seam>[];
    final used = List.generate(angles.length, (_) => <int>{});

    for (var iteration = 0; iteration < 12; iteration++) {
      var bestVotes = 0;
      var bestAngleIndex = 0;
      var bestBin = 0;
      for (var a = 0; a < angles.length; a++) {
        final t = math.tan(angles[a] * math.pi / 180);
        final hist = Int32List(binCount);
        final blocked = used[a];
        for (var i = 0; i < alongPts.length; i++) {
          final r = acrossPts[i] - t * alongPts[i];
          final b = ((r + maxDrift) / binSize).round();
          if (b >= 0 && b < binCount && !blocked.contains(b)) hist[b]++;
        }
        for (var b = 0; b < binCount; b++) {
          if (hist[b] > bestVotes) {
            bestVotes = hist[b];
            bestAngleIndex = a;
            bestBin = b;
          }
        }
      }
      if (bestVotes < minVotes) break;

      final tBest = math.tan(angles[bestAngleIndex] * math.pi / 180);
      final target = (bestBin * binSize - maxDrift).toDouble();
      var n = 0.0, sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0;
      for (var i = 0; i < alongPts.length; i++) {
        final along = alongPts[i].toDouble();
        final across = acrossPts[i].toDouble();
        if ((across - tBest * along - target).abs() <= 3) {
          n++;
          sx += along;
          sy += across;
          sxx += along * along;
          sxy += along * across;
        }
      }
      if (n < 3) break;
      final denom = n * sxx - sx * sx;
      final slope = denom.abs() < 1e-6 ? tBest : (n * sxy - sx * sy) / denom;
      final offset = (sy - slope * sx) / n;

      // The user aims the QR at the center: ignore lines near the frame edges
      // (UI bars, screen borders) - they are not seams crossing the code.
      final mid = offset + slope * long / 2;
      if (mid < 0.2 * cross || mid > 0.8 * cross) {
        _suppress(used, angles, bestBin, binSize, maxDrift, tBest, target, long, binCount);
        continue;
      }

      // A real seam runs across a large part of the frame; the rows of a dot
      // matrix only cover about half of their extent.
      final samples = long ~/ step;
      var covered = 0;
      for (var i = 0; i < samples; i++) {
        final along = (i * step).clamp(0, long - 1);
        final center = offset + slope * along;
        for (var d = -3; d <= 3; d++) {
          final across = (center + d).round();
          if (across < 0 || across >= cross) continue;
          final value = horizontal ? f.at(along, across) : f.at(across, along);
          if (value < threshold) {
            covered++;
            break;
          }
        }
      }
      if (covered < 0.55 * samples) {
        _suppress(used, angles, bestBin, binSize, maxDrift, tBest, target, long, binCount);
        continue;
      }
      seams.add(Seam(
        orientation: horizontal ? SeamOrientation.horizontal : SeamOrientation.vertical,
        offset: offset,
        slope: slope,
        strength: bestVotes.toDouble(),
      ));
      _suppress(used, angles, bestBin, binSize, maxDrift, tBest, target, long, binCount);
    }
    return seams;
  }

  static void _suppress(
    List<Set<int>> used,
    List<double> angles,
    int bestBin,
    int binSize,
    int maxDrift,
    double tBest,
    double target,
    int long,
    int binCount,
  ) {
    for (var a = 0; a < angles.length; a++) {
      final ta = math.tan(angles[a] * math.pi / 180);
      for (var b = 0; b < binCount; b++) {
        final r = b * binSize - maxDrift;
        final mid = r + ta * long / 2;
        final midBest = target + tBest * long / 2;
        if ((mid - midBest).abs() < 10) used[a].add(b);
      }
    }
  }

  /// Finds faint seams that read as a consistent shadow/highlight pair.
  static List<Seam> gradientPairSeams(GrayFrame f, {required bool horizontal}) {
    final long = horizontal ? f.height : f.width;
    final cross = horizontal ? f.width : f.height;
    const half = 3;
    if (cross <= 2 * half || long < 16) return const [];

    final profile = Float64List(cross);
    for (var c = half; c < cross - half; c++) {
      var sum = 0;
      for (var l = 0; l < long; l++) {
        final a = horizontal ? f.at(l, c - half) : f.at(c - half, l);
        final b = horizontal ? f.at(l, c + half) : f.at(c + half, l);
        sum += b - a;
      }
      profile[c] = sum / long;
    }

    final magnitudes = [for (var c = 0; c < cross; c++) profile[c].abs()]..sort();
    final medianAbs = magnitudes.isEmpty ? 0.0 : magnitudes[magnitudes.length ~/ 2];
    final minPeak = math.max(4.0, 4 * medianAbs);

    final candidates = <Seam>[];
    for (var c1 = 1; c1 < cross - 1; c1++) {
      final v1 = profile[c1];
      // Non-strict comparisons so flat-topped plateaus still count as peaks.
      if (v1 > -minPeak || profile[c1 - 1] < v1 || profile[c1 + 1] < v1) continue;
      for (var c2 = c1 + 4; c2 <= math.min(cross - 2, c1 + 24); c2++) {
        final v2 = profile[c2];
        if (v2 < minPeak || profile[c2 - 1] > v2 || profile[c2 + 1] > v2) continue;

        // The pair brackets a shadow and a highlight: gradient centers sit
        // half a kernel away from the actual features, so search the widened
        // window and find their true positions.
        var trough = c1;
        var peak = c2;
        var troughMean = double.infinity;
        var peakMean = double.negativeInfinity;
        final from = math.max(0, c1 - half);
        final to = math.min(cross - 1, c2 + half);
        for (var c = from; c <= to; c++) {
          var sum = 0;
          for (var l = 0; l < long; l += 2) {
            sum += horizontal ? f.at(l, c) : f.at(c, l);
          }
          final mean = sum / (long / 2);
          if (mean < troughMean) {
            troughMean = mean;
            trough = c;
          }
          if (mean > peakMean) {
            peakMean = mean;
            peak = c;
          }
        }
        if (peak - trough < 3 || peakMean - troughMean < 3) continue;

        // A real groove is consistently dark on one side and bright on the
        // other in every row; QR modules and text flip sign.
        var agree = 0;
        var total = 0;
        for (var l = 0; l < long; l += 2) {
          final d = horizontal ? f.at(l, peak) - f.at(l, trough) : f.at(peak, l) - f.at(trough, l);
          if (d.abs() > 1) {
            total++;
            if (d > 0) agree++;
          }
        }
        if (total == 0 || agree / total < 0.62) continue;
        candidates.add(Seam(
          orientation: horizontal ? SeamOrientation.horizontal : SeamOrientation.vertical,
          offset: (trough + peak) / 2,
          slope: 0,
          strength: peakMean - troughMean,
        ));
      }
    }
    return candidates;
  }

  static List<Seam> _merge(List<Seam> seams) {
    final sorted = [...seams]..sort((a, b) => b.strength.compareTo(a.strength));
    final kept = <Seam>[];
    for (final seam in sorted) {
      final index = kept.indexWhere(
        (k) => k.orientation == seam.orientation && (k.offset - seam.offset).abs() < 25,
      );
      if (index == -1) {
        kept.add(seam);
      } else {
        // One wide seam often produces several parallel edges: collapse them
        // into a single line at the strength-weighted center.
        final existing = kept[index];
        final total = existing.strength + seam.strength;
        kept[index] = Seam(
          orientation: seam.orientation,
          offset: (existing.offset * existing.strength + seam.offset * seam.strength) / total,
          slope: seam.strength > existing.strength ? seam.slope : existing.slope,
          strength: total,
        );
      }
      if (kept.length >= 8) break; // never shred the image with false positives
    }
    return kept;
  }

  /// Linearly interpolates across the seam band, perpendicular to the seam.
  static void _inpaint(GrayFrame f, Seam seam, int band) {
    final horizontal = seam.orientation == SeamOrientation.horizontal;
    final long = horizontal ? f.width : f.height;
    final cross = horizontal ? f.height : f.width;
    const gap = 3;

    for (var t = 0; t < long; t++) {
      final center = seam.offsetAt(t.toDouble()).round();
      if (center - band - gap < 0 || center + band + gap >= cross) continue;

      int read(int c) => horizontal ? f.at(t, c) : f.at(c, t);
      void write(int c, int v) {
        if (horizontal) {
          f.set(t, c, v);
        } else {
          f.set(c, t, v);
        }
      }

      var topSum = 0, bottomSum = 0;
      for (var i = 1; i <= gap; i++) {
        topSum += read(center - band - i);
        bottomSum += read(center + band + i);
      }
      final top = topSum / gap;
      final bottom = bottomSum / gap;

      for (var d = -band; d <= band; d++) {
        final x = center + d;
        if (x < 0 || x >= cross) continue;
        final ratio = (d + band + 1) / (2 * band + 2);
        write(x, (top + (bottom - top) * ratio).round().clamp(0, 255));
      }
    }
  }
}
