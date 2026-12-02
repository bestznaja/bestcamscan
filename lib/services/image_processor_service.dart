import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Offset;
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import '../models/scan_document.dart';

/// HD 200-DPI A4 dimensions (exact 1 : 1.4141 aspect ratio for crisp printing).
const int kA4ShortSide = 1654;
const int kA4LongSide = 2339;

class _ProcessRequest {
  final String inputPath;
  final String outputPath;
  final ScanFilter filter;
  final double brightness;
  final double contrast;
  final int rotationQuarterTurns;
  final bool autoStraighten;
  final bool autoCropA4;
  final bool autoEdgeFill;

  const _ProcessRequest({
    required this.inputPath,
    required this.outputPath,
    required this.filter,
    required this.brightness,
    required this.contrast,
    required this.rotationQuarterTurns,
    required this.autoStraighten,
    required this.autoCropA4,
    required this.autoEdgeFill,
  });
}

class _PerspectiveRequest {
  final String inputPath;
  final String outputPath;
  final List<List<double>> normalizedCorners; // [TL, TR, BR, BL] in 0..1
  final bool forceA4;
  final bool autoEdgeFill;

  const _PerspectiveRequest({
    required this.inputPath,
    required this.outputPath,
    required this.normalizedCorners,
    required this.forceA4,
    required this.autoEdgeFill,
  });
}

class ImageProcessorService {
  /// Full CamScanner Pro-grade document pipeline running in a background isolate:
  /// 1. Auto edge detection & perspective warp to HD A4 (200 DPI)
  /// 2. Auto-deskew (straighten tilted pages)
  /// 3. Smart edge & missing-corner fill (border shadow/desk cleanup)
  /// 4. Flat-field shadow removal + white/black levels + unsharp mask (Magic Color / B&W)
  static Future<String> processPage({
    required String inputPath,
    required String outputPath,
    required ScanFilter filter,
    double brightness = 0.0,
    double contrast = 1.0,
    int rotationQuarterTurns = 0,
    bool autoStraighten = true,
    bool autoCropA4 = true,
    bool autoEdgeFill = true,
  }) async {
    return compute(
      _processInIsolate,
      _ProcessRequest(
        inputPath: inputPath,
        outputPath: outputPath,
        filter: filter,
        brightness: brightness,
        contrast: contrast,
        rotationQuarterTurns: rotationQuarterTurns,
        autoStraighten: autoStraighten,
        autoCropA4: autoCropA4,
        autoEdgeFill: autoEdgeFill,
      ),
    );
  }

  /// Detects normalized 4 corners [TL, TR, BR, BL] of a document sheet on a
  /// contrasting background in a background isolate.
  static Future<List<Offset>> detectDocumentCorners(String inputPath) async {
    final raw = await compute(_detectCornersInIsolate, inputPath);
    return raw.map((pair) => Offset(pair[0], pair[1])).toList();
  }

  /// Estimates the fine tilt/skew angle (in degrees, -16..+16) of a page.
  /// Positive means the page is tilted clockwise and should be rotated by -angle.
  static Future<double> detectSkewAngle(String inputPath) async {
    return compute(_detectSkewAngleInIsolate, inputPath);
  }

  /// Applies a 4-corner projective perspective warp (homography) in a background isolate.
  /// When [forceA4] is true, warps directly to HD A4 proportions (1654x2339).
  static Future<String> applyPerspectiveCrop({
    required String inputPath,
    required String outputPath,
    required List<Offset> normalizedCorners, // TL, TR, BR, BL
    bool forceA4 = true,
    bool autoEdgeFill = true,
  }) async {
    assert(normalizedCorners.length == 4);
    return compute(
      _perspectiveWarpInIsolate,
      _PerspectiveRequest(
        inputPath: inputPath,
        outputPath: outputPath,
        normalizedCorners: normalizedCorners
            .map((o) => <double>[o.dx.clamp(0.0, 1.0), o.dy.clamp(0.0, 1.0)])
            .toList(),
        forceA4: forceA4,
        autoEdgeFill: autoEdgeFill,
      ),
    );
  }

  /// Generates a realistic synthetic sample document image for demo / emulator testing.
  static Future<String> generateSampleDocumentImage(
    String outputPath, {
    required String titleText,
    required int pageNumber,
  }) async {
    return compute(
      _generateSampleInIsolate,
      <String, dynamic>{
        'outputPath': outputPath,
        'titleText': titleText,
        'pageNumber': pageNumber,
      },
    );
  }
}

String _processInIsolate(_ProcessRequest req) {
  final bytes = File(req.inputPath).readAsBytesSync();
  var image = img.decodeImage(bytes);
  if (image == null) {
    File(req.inputPath).copySync(req.outputPath);
    return req.outputPath;
  }

  // Normalize orientation from EXIF
  image = img.bakeOrientation(image);

  // Preserve high detail up to 2400px (HD 200-DPI class)
  const maxDim = 2400;
  if (image.width > maxDim || image.height > maxDim) {
    if (image.width >= image.height) {
      image = img.copyResize(image, width: maxDim);
    } else {
      image = img.copyResize(image, height: maxDim);
    }
  }

  // Step 1: Automatic edge detection & perspective warp straight to HD A4
  if (req.autoCropA4) {
    final corners = _detectDocumentCornersInImage(image);
    if (corners != null) {
      image = _warpQuadImage(image, corners, forceA4: true);
    }
  }

  // Step 2: Apply manual 90-degree rotations
  final turns = req.rotationQuarterTurns % 4;
  if (turns != 0) {
    image = img.copyRotate(image, angle: turns * 90);
  }

  // Step 3: Auto-align & straighten residual tilt (deskew + paper-tone corner fill)
  if (req.autoStraighten) {
    final skewDeg = _estimateSkewAngle(image);
    if (skewDeg.abs() >= 0.6 && skewDeg.abs() <= 16.0) {
      image = _rotateWithPaperFill(image, -skewDeg);
    }
  }

  // Step 4: Normalize final page canvas to exact HD A4 proportions when autoCropA4 is on
  if (req.autoCropA4) {
    image = _fitToA4Canvas(image);
  }

  // Step 5: Smart Edge & Missing-Corner Fill (cleans dark desk strips, torn corners & shadows)
  if (req.autoEdgeFill) {
    image = _cleanAndFillDocumentEdges(image);
  }

  // Step 6: CamScanner Pro-grade filters (Flat-Field Shadow Removal + Sharpness)
  switch (req.filter) {
    case ScanFilter.original:
      break;
    case ScanFilter.magicColor:
      image = _applyProMagicColor(image);
      break;
    case ScanFilter.lighten:
      image = _applyFlatFieldShadowRemoval(image, whitePoint: 238, blackPoint: 10);
      image = img.adjustColor(
        image,
        brightness: 1.08,
        contrast: 1.08,
        gamma: 0.92,
      );
      break;
    case ScanFilter.grayscale:
      image = _applyFlatFieldShadowRemoval(image, whitePoint: 235, blackPoint: 18);
      image = img.grayscale(image);
      image = img.adjustColor(image, contrast: 1.18, brightness: 1.04);
      break;
    case ScanFilter.blackAndWhite:
      image = _applyFlatFieldShadowRemoval(image, whitePoint: 230, blackPoint: 24);
      image = img.grayscale(image);
      for (final pixel in image) {
        final luma = pixel.r;
        final val = luma > 186
            ? 255
            : (luma < 92 ? 0 : ((luma - 92) * 2.7).round().clamp(0, 255));
        pixel
          ..r = val
          ..g = val
          ..b = val;
      }
      break;
  }

  // Step 7: Manual user fine-tuning sliders
  if (req.brightness.abs() > 0.01 || (req.contrast - 1.0).abs() > 0.01) {
    image = img.adjustColor(
      image,
      brightness: (1.0 + req.brightness).clamp(0.4, 1.8),
      contrast: req.contrast.clamp(0.5, 2.0),
    );
  }

  final outBytes = img.encodeJpg(image, quality: 92);
  File(req.outputPath).writeAsBytesSync(outBytes);
  return req.outputPath;
}

/// CamScanner Pro Magic Color:
/// Flat-Field shadow removal + White/Black point levels + crisp text sharpening.
img.Image _applyProMagicColor(img.Image src) {
  var result = _applyFlatFieldShadowRemoval(
    src,
    whitePoint: 230,
    blackPoint: 18,
  );
  // Subtle vibrancy boost for colored stamps/logos while keeping white paper spotless
  result = img.adjustColor(result, saturation: 1.18, contrast: 1.06);
  // Crisp text-edge unsharp mask convolution
  result = img.convolution(
    result,
    filter: [
      0, -1, 0,
      -1, 6, -1,
      0, -1, 0,
    ],
    div: 2,
  );
  return result;
}

/// Estimates a smooth local background illumination map via downscaled local
/// maximum (morphological closing approximation) + Gaussian blur, then divides
/// the image by the background map to erase uneven lighting & shadows.
img.Image _applyFlatFieldShadowRemoval(
  img.Image src, {
  required int whitePoint,
  required int blackPoint,
}) {
  final w = src.width;
  final h = src.height;

  // Build coarse illumination map (~96px wide)
  final smallW = math.min(96, math.max(24, w ~/ 16));
  final smallH = math.max(24, (h * smallW / w).round());
  final small = img.copyResize(
    src,
    width: smallW,
    height: smallH,
    interpolation: img.Interpolation.average,
  );

  // Local 5x5 maximum filter removes dark text strokes, leaving pure paper illumination
  final dilated = img.Image(width: smallW, height: smallH);
  for (int y = 0; y < smallH; y++) {
    final y0 = math.max(0, y - 2);
    final y1 = math.min(smallH - 1, y + 2);
    for (int x = 0; x < smallW; x++) {
      final x0 = math.max(0, x - 2);
      final x1 = math.min(smallW - 1, x + 2);
      int maxR = 60, maxG = 60, maxB = 60;
      for (int ny = y0; ny <= y1; ny++) {
        for (int nx = x0; nx <= x1; nx++) {
          final p = small.getPixel(nx, ny);
          final r = p.r.toInt();
          final g = p.g.toInt();
          final b = p.b.toInt();
          if (r > maxR) maxR = r;
          if (g > maxG) maxG = g;
          if (b > maxB) maxB = b;
        }
      }
      dilated.setPixelRgb(x, y, maxR, maxG, maxB);
    }
  }

  final smoothBg = img.gaussianBlur(dilated, radius: 4);
  final bgFull = img.copyResize(
    smoothBg,
    width: w,
    height: h,
    interpolation: img.Interpolation.linear,
  );

  final out = img.Image(width: w, height: h);
  final range = math.max(1, whitePoint - blackPoint).toDouble();

  int mapChannel(int val, int bg) {
    final safeBg = math.max(60, bg);
    final normalized = (val * 255.0) / safeBg;
    final leveled = ((normalized - blackPoint) * 255.0) / range;
    return leveled.round().clamp(0, 255);
  }

  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final p = src.getPixel(x, y);
      final b = bgFull.getPixel(x, y);
      out.setPixelRgb(
        x,
        y,
        mapChannel(p.r.toInt(), b.r.toInt()),
        mapChannel(p.g.toInt(), b.g.toInt()),
        mapChannel(p.b.toInt(), b.b.toInt()),
      );
    }
  }
  return out;
}

/// Smart Edge & Corner Fill:
/// Cleans dark desk slivers, scan shadows, and folded/missing corner triangles
/// along the outer margin of the page and fills them seamlessly with paper tone.
img.Image _cleanAndFillDocumentEdges(img.Image src) {
  final w = src.width;
  final h = src.height;
  final out = src.clone();

  final paper = _estimatePaperBorderColor(src);
  final paperLuma = (paper[0] * 299 + paper[1] * 587 + paper[2] * 114) ~/ 1000;
  final darkThreshold = math.max(90, paperLuma - 42);

  final borderX = math.max(10, (w * 0.032).round());
  final borderY = math.max(10, (h * 0.032).round());
  final cornerSpan = math.max(24, (math.min(w, h) * 0.065).round());

  bool isDarkEdgeArtifact(int x, int y) {
    final p = out.getPixel(x, y);
    final r = p.r.toInt();
    final g = p.g.toInt();
    final b = p.b.toInt();
    final luma = (r * 299 + g * 587 + b * 114) ~/ 1000;
    return luma < darkThreshold;
  }

  // Sweep inward from top & bottom edges while continuous dark border exists
  for (int x = 0; x < w; x++) {
    for (int y = 0; y < borderY; y++) {
      if (isDarkEdgeArtifact(x, y)) {
        out.setPixelRgb(x, y, paper[0], paper[1], paper[2]);
      } else {
        break;
      }
    }
    for (int y = h - 1; y >= h - borderY; y--) {
      if (isDarkEdgeArtifact(x, y)) {
        out.setPixelRgb(x, y, paper[0], paper[1], paper[2]);
      } else {
        break;
      }
    }
  }

  // Sweep inward from left & right edges while continuous dark border exists
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < borderX; x++) {
      if (isDarkEdgeArtifact(x, y)) {
        out.setPixelRgb(x, y, paper[0], paper[1], paper[2]);
      } else {
        break;
      }
    }
    for (int x = w - 1; x >= w - borderX; x--) {
      if (isDarkEdgeArtifact(x, y)) {
        out.setPixelRgb(x, y, paper[0], paper[1], paper[2]);
      } else {
        break;
      }
    }
  }

  // Clean dark folded/missing corner triangles in all 4 corners
  void cleanCorner(int startX, int startY, int dx, int dy) {
    for (int iy = 0; iy < cornerSpan; iy++) {
      final maxIx = cornerSpan - iy;
      for (int ix = 0; ix < maxIx; ix++) {
        final px = startX + ix * dx;
        final py = startY + iy * dy;
        if (px >= 0 && px < w && py >= 0 && py < h) {
          if (isDarkEdgeArtifact(px, py)) {
            out.setPixelRgb(px, py, paper[0], paper[1], paper[2]);
          }
        }
      }
    }
  }

  cleanCorner(0, 0, 1, 1);
  cleanCorner(w - 1, 0, -1, 1);
  cleanCorner(0, h - 1, 1, -1);
  cleanCorner(w - 1, h - 1, -1, -1);

  return out;
}

/// Ensures [src] has exact HD A4 dimensions (1654x2339 portrait or 2339x1654 landscape).
img.Image _fitToA4Canvas(img.Image src) {
  final isLandscape = src.width > src.height;
  final targetW = isLandscape ? kA4LongSide : kA4ShortSide;
  final targetH = isLandscape ? kA4ShortSide : kA4LongSide;

  if (src.width == targetW && src.height == targetH) {
    return src;
  }

  final srcRatio = src.width / src.height;
  final targetRatio = targetW / targetH;
  final ratioDiff = ((srcRatio - targetRatio) / targetRatio).abs();

  if (ratioDiff <= 0.03) {
    return img.copyResize(
      src,
      width: targetW,
      height: targetH,
      interpolation: img.Interpolation.linear,
    );
  }

  final scale = math.min(targetW / src.width, targetH / src.height);
  final fitW = (src.width * scale).round().clamp(1, targetW);
  final fitH = (src.height * scale).round().clamp(1, targetH);
  final resized = img.copyResize(
    src,
    width: fitW,
    height: fitH,
    interpolation: img.Interpolation.linear,
  );

  final bg = _estimatePaperBorderColor(src);
  final canvas = img.Image(width: targetW, height: targetH);
  img.fill(canvas, color: img.ColorRgb8(bg[0], bg[1], bg[2]));

  final offsetX = (targetW - fitW) ~/ 2;
  final offsetY = (targetH - fitH) ~/ 2;
  img.compositeImage(canvas, resized, dstX: offsetX, dstY: offsetY);
  return canvas;
}

List<int> _estimatePaperBorderColor(img.Image src) {
  final w = src.width;
  final h = src.height;
  int rSum = 0, gSum = 0, bSum = 0, count = 0;
  final stepY = math.max(1, h ~/ 30);
  final stepX = math.max(1, w ~/ 30);

  // Sample bright paper pixels from interior margin ring
  for (int y = (h * 0.08).round(); y < (h * 0.92).round(); y += stepY) {
    for (final x in [(w * 0.08).round(), (w * 0.92).round()]) {
      final p = src.getPixel(x, y);
      if (p.r > 170 && p.g > 170 && p.b > 170) {
        rSum += p.r.toInt();
        gSum += p.g.toInt();
        bSum += p.b.toInt();
        count++;
      }
    }
  }
  for (int x = (w * 0.08).round(); x < (w * 0.92).round(); x += stepX) {
    for (final y in [(h * 0.08).round(), (h * 0.92).round()]) {
      final p = src.getPixel(x, y);
      if (p.r > 170 && p.g > 170 && p.b > 170) {
        rSum += p.r.toInt();
        gSum += p.g.toInt();
        bSum += p.b.toInt();
        count++;
      }
    }
  }

  if (count == 0) return const [250, 250, 250];
  return [rSum ~/ count, gSum ~/ count, bSum ~/ count];
}

double _detectSkewAngleInIsolate(String inputPath) {
  final bytes = File(inputPath).readAsBytesSync();
  var image = img.decodeImage(bytes);
  if (image == null) return 0.0;
  image = img.bakeOrientation(image);
  return _estimateSkewAngle(image);
}

/// Estimates document tilt angle in degrees (-16..+16) by maximizing horizontal
/// projection profile variance on an edge/text feature map.
double _estimateSkewAngle(img.Image src) {
  final small = src.width > 240 ? img.copyResize(src, width: 240) : src.clone();
  final w = small.width;
  final h = small.height;
  if (w < 40 || h < 40) return 0.0;

  final luma = List<int>.filled(w * h, 0);
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final p = small.getPixel(x, y);
      luma[y * w + x] = ((p.r * 299 + p.g * 587 + p.b * 114) ~/ 1000);
    }
  }

  final ptsX = <double>[];
  final ptsY = <double>[];
  final cx = w / 2.0;
  final cy = h / 2.0;

  final xMin = (w * 0.12).round();
  final xMax = (w * 0.88).round();
  final yMin = (h * 0.12).round();
  final yMax = (h * 0.88).round();

  for (int y = yMin; y < yMax; y++) {
    for (int x = xMin; x < xMax; x++) {
      final gx = (luma[y * w + (x + 1)] - luma[y * w + (x - 1)]).abs();
      final gy = (luma[(y + 1) * w + x] - luma[(y - 1) * w + x]).abs();
      if (gy > 26 || (gx + gy) > 48) {
        ptsX.add(x - cx);
        ptsY.add(y - cy);
      }
    }
  }

  if (ptsX.length < 80) return 0.0;

  final diag = math.sqrt(w * w + h * h).ceil();
  final halfDiag = diag / 2.0;
  final binCount = (diag ~/ 2) + 4;
  final bins = List<int>.filled(binCount, 0);

  double scoreAngle(double angleDeg) {
    final rad = -angleDeg * math.pi / 180.0;
    final sinA = math.sin(rad);
    final cosA = math.cos(rad);
    bins.fillRange(0, bins.length, 0);

    for (int i = 0; i < ptsX.length; i++) {
      final ry = ((ptsX[i] * sinA + ptsY[i] * cosA + halfDiag) * 0.5).floor();
      if (ry >= 0 && ry < binCount) {
        bins[ry]++;
      }
    }

    double energy = 0.0;
    for (int i = 1; i < binCount; i++) {
      final diff = bins[i] - bins[i - 1];
      energy += bins[i] * bins[i] + diff * diff * 0.5;
    }
    return energy;
  }

  double bestAngle = 0.0;
  double bestScore = scoreAngle(0.0);
  final zeroScore = bestScore;

  for (double a = -16.0; a <= 16.0; a += 1.0) {
    final s = scoreAngle(a);
    if (s > bestScore) {
      bestScore = s;
      bestAngle = a;
    }
  }

  final center = bestAngle;
  for (double a = center - 1.25; a <= center + 1.25; a += 0.25) {
    final s = scoreAngle(a);
    if (s > bestScore) {
      bestScore = s;
      bestAngle = a;
    }
  }

  if (bestScore < zeroScore * 1.04) {
    return 0.0;
  }

  return bestAngle;
}

img.Image _rotateWithPaperFill(img.Image src, double angleDeg) {
  final w = src.width;
  final h = src.height;
  final cx = (w - 1) / 2.0;
  final cy = (h - 1) / 2.0;
  final rad = angleDeg * math.pi / 180.0;
  final cosA = math.cos(rad);
  final sinA = math.sin(rad);

  final bg = _estimatePaperBorderColor(src);
  final dst = img.Image(width: w, height: h);
  final maxX = w - 1;
  final maxY = h - 1;

  for (int y = 0; y < h; y++) {
    final dy = y - cy;
    for (int x = 0; x < w; x++) {
      final dx = x - cx;
      final sx = dx * cosA + dy * sinA + cx;
      final sy = -dx * sinA + dy * cosA + cy;

      if (sx >= 0 && sx <= maxX && sy >= 0 && sy <= maxY) {
        final x0 = sx.floor();
        final y0 = sy.floor();
        final x1 = math.min(x0 + 1, maxX);
        final y1 = math.min(y0 + 1, maxY);
        final fx = sx - x0;
        final fy = sy - y0;

        final p00 = src.getPixel(x0, y0);
        final p10 = src.getPixel(x1, y0);
        final p01 = src.getPixel(x0, y1);
        final p11 = src.getPixel(x1, y1);

        final r = ((p00.r * (1 - fx) + p10.r * fx) * (1 - fy) +
                (p01.r * (1 - fx) + p11.r * fx) * fy)
            .round();
        final g = ((p00.g * (1 - fx) + p10.g * fx) * (1 - fy) +
                (p01.g * (1 - fx) + p11.g * fx) * fy)
            .round();
        final b = ((p00.b * (1 - fx) + p10.b * fx) * (1 - fy) +
                (p01.b * (1 - fx) + p11.b * fx) * fy)
            .round();
        dst.setPixelRgb(x, y, r, g, b);
      } else {
        dst.setPixelRgb(x, y, bg[0], bg[1], bg[2]);
      }
    }
  }
  return dst;
}

/// Automatically detects normalized 4 corners [TL, TR, BR, BL] of a document
/// sheet using border-background modeling + largest connected component BFS.
List<List<double>>? _detectDocumentCornersInImage(img.Image src) {
  final small = src.width > 240 ? img.copyResize(src, width: 240) : src;
  final w = small.width;
  final h = small.height;
  if (w < 40 || h < 40) return null;

  final borderR = <int>[];
  final borderG = <int>[];
  final borderB = <int>[];
  final borderL = <int>[];

  void addBorderSample(int x, int y) {
    final p = small.getPixel(x, y);
    final r = p.r.toInt();
    final g = p.g.toInt();
    final b = p.b.toInt();
    borderR.add(r);
    borderG.add(g);
    borderB.add(b);
    borderL.add((r * 299 + g * 587 + b * 114) ~/ 1000);
  }

  for (int x = 0; x < w; x += 2) {
    addBorderSample(x, 1);
    addBorderSample(x, h - 2);
  }
  for (int y = 0; y < h; y += 2) {
    addBorderSample(1, y);
    addBorderSample(w - 2, y);
  }

  borderR.sort();
  borderG.sort();
  borderB.sort();
  borderL.sort();

  final mid = borderL.length ~/ 2;
  final bgR = borderR[mid];
  final bgG = borderG[mid];
  final bgB = borderB[mid];
  final bgLuma = borderL[mid];

  final mask = List<bool>.filled(w * h, false);
  for (int y = 2; y < h - 2; y++) {
    for (int x = 2; x < w - 2; x++) {
      final p = small.getPixel(x, y);
      final r = p.r.toInt();
      final g = p.g.toInt();
      final b = p.b.toInt();
      final luma = (r * 299 + g * 587 + b * 114) ~/ 1000;
      final maxC = math.max(r, math.max(g, b));
      final minC = math.min(r, math.min(g, b));
      final chroma = maxC - minC;

      final dr = r - bgR;
      final dg = g - bgG;
      final db = b - bgB;
      final colorDistSq = dr * dr + dg * dg + db * db;

      final brighterThanBg = (luma - bgLuma) > 24 && luma > 115;
      final distinctPaper = colorDistSq > 2600 && luma > 128 && chroma < 68;

      if (brighterThanBg || distinctPaper) {
        mask[y * w + x] = true;
      }
    }
  }

  final visited = List<bool>.filled(w * h, false);
  List<int> bestComp = const [];
  final queue = Queue<int>();

  for (int y = 2; y < h - 2; y++) {
    for (int x = 2; x < w - 2; x++) {
      final startIdx = y * w + x;
      if (!mask[startIdx] || visited[startIdx]) continue;

      final comp = <int>[];
      visited[startIdx] = true;
      queue.add(startIdx);

      while (queue.isNotEmpty) {
        final curr = queue.removeFirst();
        comp.add(curr);
        final cx = curr % w;
        final cy = curr ~/ w;

        if (cx + 1 < w - 1) {
          final n = curr + 1;
          if (mask[n] && !visited[n]) {
            visited[n] = true;
            queue.add(n);
          }
        }
        if (cx - 1 > 0) {
          final n = curr - 1;
          if (mask[n] && !visited[n]) {
            visited[n] = true;
            queue.add(n);
          }
        }
        if (cy + 1 < h - 1) {
          final n = curr + w;
          if (mask[n] && !visited[n]) {
            visited[n] = true;
            queue.add(n);
          }
        }
        if (cy - 1 > 0) {
          final n = curr - w;
          if (mask[n] && !visited[n]) {
            visited[n] = true;
            queue.add(n);
          }
        }
      }

      if (comp.length > bestComp.length) {
        bestComp = comp;
      }
    }
  }

  final totalPixels = w * h;
  final coverage = bestComp.length / totalPixels;
  if (coverage < 0.14 || coverage > 0.94) {
    return null;
  }

  int bestTLVal = 1 << 30;
  int bestTRVal = -(1 << 30);
  int bestBRVal = -(1 << 30);
  int bestBLVal = 1 << 30;
  List<int> tl = [0, 0];
  List<int> tr = [w - 1, 0];
  List<int> br = [w - 1, h - 1];
  List<int> bl = [0, h - 1];

  for (final idx in bestComp) {
    final x = idx % w;
    final y = idx ~/ w;
    final sum = x + y;
    final diff = x - y;
    if (sum < bestTLVal) {
      bestTLVal = sum;
      tl = [x, y];
    }
    if (diff > bestTRVal) {
      bestTRVal = diff;
      tr = [x, y];
    }
    if (sum > bestBRVal) {
      bestBRVal = sum;
      br = [x, y];
    }
    if (diff < bestBLVal) {
      bestBLVal = diff;
      bl = [x, y];
    }
  }

  final quadArea = 0.5 *
      ((tl[0] * tr[1] - tr[0] * tl[1]) +
              (tr[0] * br[1] - br[0] * tr[1]) +
              (br[0] * bl[1] - bl[0] * br[1]) +
              (bl[0] * tl[1] - tl[0] * bl[1]))
          .abs();

  if (quadArea < totalPixels * 0.14 || quadArea > totalPixels * 0.95) {
    return null;
  }

  double segDist(List<int> a, List<int> b) =>
      math.sqrt(math.pow(a[0] - b[0], 2) + math.pow(a[1] - b[1], 2));
  if (segDist(tl, tr) < w * 0.25 ||
      segDist(bl, br) < w * 0.25 ||
      segDist(tl, bl) < h * 0.25 ||
      segDist(tr, br) < h * 0.25) {
    return null;
  }

  return [
    [(tl[0] / w).clamp(0.0, 1.0), (tl[1] / h).clamp(0.0, 1.0)],
    [(tr[0] / w).clamp(0.0, 1.0), (tr[1] / h).clamp(0.0, 1.0)],
    [(br[0] / w).clamp(0.0, 1.0), (br[1] / h).clamp(0.0, 1.0)],
    [(bl[0] / w).clamp(0.0, 1.0), (bl[1] / h).clamp(0.0, 1.0)],
  ];
}

List<List<double>> _detectCornersInIsolate(String inputPath) {
  const fallback = <List<double>>[
    [0.06, 0.06],
    [0.94, 0.06],
    [0.94, 0.94],
    [0.06, 0.94],
  ];

  final bytes = File(inputPath).readAsBytesSync();
  var src = img.decodeImage(bytes);
  if (src == null) return fallback;
  src = img.bakeOrientation(src);

  return _detectDocumentCornersInImage(src) ?? fallback;
}

img.Image _warpQuadImage(
  img.Image src,
  List<List<double>> normalizedCorners, {
  required bool forceA4,
}) {
  final w = src.width.toDouble();
  final h = src.height.toDouble();

  final tl = [normalizedCorners[0][0] * w, normalizedCorners[0][1] * h];
  final tr = [normalizedCorners[1][0] * w, normalizedCorners[1][1] * h];
  final br = [normalizedCorners[2][0] * w, normalizedCorners[2][1] * h];
  final bl = [normalizedCorners[3][0] * w, normalizedCorners[3][1] * h];

  double dist(List<double> a, List<double> b) =>
      math.sqrt(math.pow(a[0] - b[0], 2) + math.pow(a[1] - b[1], 2));

  final rawW = math.max(dist(tl, tr), dist(bl, br));
  final rawH = math.max(dist(tl, bl), dist(tr, br));

  final int outW;
  final int outH;
  if (forceA4) {
    final isLandscape = rawW > rawH;
    outW = isLandscape ? kA4LongSide : kA4ShortSide;
    outH = isLandscape ? kA4ShortSide : kA4LongSide;
  } else {
    outW = rawW.round().clamp(100, 2200);
    outH = rawH.round().clamp(100, 2600);
  }

  final dstPts = <List<double>>[
    [0, 0],
    [outW - 1.0, 0],
    [outW - 1.0, outH - 1.0],
    [0, outH - 1.0],
  ];
  final srcPts = <List<double>>[tl, tr, br, bl];
  final hMat = _computeHomography(dstPts, srcPts);

  final bg = _estimatePaperBorderColor(src);
  final dst = img.Image(width: outW, height: outH);
  final maxX = src.width - 1;
  final maxY = src.height - 1;

  for (int y = 0; y < outH; y++) {
    for (int x = 0; x < outW; x++) {
      final denom = hMat[6] * x + hMat[7] * y + 1.0;
      if (denom.abs() < 1e-8) continue;
      final sx = (hMat[0] * x + hMat[1] * y + hMat[2]) / denom;
      final sy = (hMat[3] * x + hMat[4] * y + hMat[5]) / denom;

      if (sx >= 0 && sx <= maxX && sy >= 0 && sy <= maxY) {
        final x0 = sx.floor();
        final y0 = sy.floor();
        final x1 = math.min(x0 + 1, maxX);
        final y1 = math.min(y0 + 1, maxY);
        final fx = sx - x0;
        final fy = sy - y0;

        final p00 = src.getPixel(x0, y0);
        final p10 = src.getPixel(x1, y0);
        final p01 = src.getPixel(x0, y1);
        final p11 = src.getPixel(x1, y1);

        final r = ((p00.r * (1 - fx) + p10.r * fx) * (1 - fy) +
                (p01.r * (1 - fx) + p11.r * fx) * fy)
            .round();
        final g = ((p00.g * (1 - fx) + p10.g * fx) * (1 - fy) +
                (p01.g * (1 - fx) + p11.g * fx) * fy)
            .round();
        final b = ((p00.b * (1 - fx) + p10.b * fx) * (1 - fy) +
                (p01.b * (1 - fx) + p11.b * fx) * fy)
            .round();
        dst.setPixelRgb(x, y, r, g, b);
      } else {
        dst.setPixelRgb(x, y, bg[0], bg[1], bg[2]);
      }
    }
  }

  return dst;
}

String _perspectiveWarpInIsolate(_PerspectiveRequest req) {
  final bytes = File(req.inputPath).readAsBytesSync();
  var src = img.decodeImage(bytes);
  if (src == null) {
    File(req.inputPath).copySync(req.outputPath);
    return req.outputPath;
  }
  src = img.bakeOrientation(src);

  var dst = _warpQuadImage(
    src,
    req.normalizedCorners,
    forceA4: req.forceA4,
  );
  if (req.autoEdgeFill) {
    dst = _cleanAndFillDocumentEdges(dst);
  }
  File(req.outputPath).writeAsBytesSync(img.encodeJpg(dst, quality: 92));
  return req.outputPath;
}

List<double> _computeHomography(
  List<List<double>> from,
  List<List<double>> to,
) {
  final a = List.generate(8, (_) => List<double>.filled(9, 0.0));
  for (int i = 0; i < 4; i++) {
    final x = from[i][0];
    final y = from[i][1];
    final u = to[i][0];
    final v = to[i][1];

    a[2 * i][0] = x;
    a[2 * i][1] = y;
    a[2 * i][2] = 1;
    a[2 * i][6] = -u * x;
    a[2 * i][7] = -u * y;
    a[2 * i][8] = u;

    a[2 * i + 1][3] = x;
    a[2 * i + 1][4] = y;
    a[2 * i + 1][5] = 1;
    a[2 * i + 1][6] = -v * x;
    a[2 * i + 1][7] = -v * y;
    a[2 * i + 1][8] = v;
  }

  for (int col = 0; col < 8; col++) {
    int pivot = col;
    for (int row = col + 1; row < 8; row++) {
      if (a[row][col].abs() > a[pivot][col].abs()) pivot = row;
    }
    final tmp = a[col];
    a[col] = a[pivot];
    a[pivot] = tmp;

    final div = a[col][col];
    if (div.abs() < 1e-12) continue;
    for (int j = col; j < 9; j++) {
      a[col][j] /= div;
    }
    for (int row = 0; row < 8; row++) {
      if (row == col) continue;
      final factor = a[row][col];
      for (int j = col; j < 9; j++) {
        a[row][j] -= factor * a[col][j];
      }
    }
  }

  return List<double>.generate(8, (i) => a[i][8]);
}

String _generateSampleInIsolate(Map<String, dynamic> args) {
  final outputPath = args['outputPath'] as String;
  final titleText = args['titleText'] as String;
  final pageNumber = args['pageNumber'] as int;

  final canvas = img.Image(width: 900, height: 1272);
  img.fill(canvas, color: img.ColorRgb8(246, 245, 240));

  img.drawRect(
    canvas,
    x1: 44,
    y1: 44,
    x2: 856,
    y2: 1228,
    color: img.ColorRgb8(210, 215, 220),
    thickness: 2,
  );

  img.fillRect(
    canvas,
    x1: 72,
    y1: 80,
    x2: 828,
    y2: 165,
    color: img.ColorRgb8(25, 181, 150),
  );

  img.drawString(
    canvas,
    'BESTCAMSCAN PRO - HD DOCUMENT',
    font: img.arial24,
    x: 100,
    y: 108,
    color: img.ColorRgb8(255, 255, 255),
  );

  img.drawString(
    canvas,
    'DOC: $titleText   |   PAGE $pageNumber',
    font: img.arial24,
    x: 84,
    y: 210,
    color: img.ColorRgb8(30, 41, 59),
  );

  img.drawLine(
    canvas,
    x1: 84,
    y1: 255,
    x2: 816,
    y2: 255,
    color: img.ColorRgb8(180, 190, 200),
    thickness: 2,
  );

  final lines = [
    'Invoice No: BCS-2026-00$pageNumber',
    'Date: 02 Dec 2026',
    'Developer: Tanaphot B. (v1.2.0)',
    '',
    '1. HD 200-DPI A4 Auto Edge & Perspective Warp',
    '2. Flat-Field Shadow Removal & Crisp Sharpening',
    '3. Smart Missing-Corner & Edge Fill Cleanup',
    '4. Auto-Deskew Straightening & Dark Pro UI',
    '5. Multi-Page PDF Export & On-Device OCR',
    '',
    'Total Amount: THB 1,450.00',
  ];

  int y = 295;
  for (final line in lines) {
    if (line.isNotEmpty) {
      img.drawString(
        canvas,
        line,
        font: img.arial24,
        x: 88,
        y: y,
        color: img.ColorRgb8(45, 55, 72),
      );
    }
    y += 58;
  }

  img.drawRect(
    canvas,
    x1: 520,
    y1: 1020,
    x2: 810,
    y2: 1140,
    color: img.ColorRgb8(148, 163, 184),
    thickness: 2,
  );
  img.drawString(
    canvas,
    'Authorized Signature',
    font: img.arial14,
    x: 585,
    y: 1152,
    color: img.ColorRgb8(100, 116, 139),
  );

  File(outputPath).writeAsBytesSync(img.encodeJpg(canvas, quality: 92));
  return outputPath;
}
