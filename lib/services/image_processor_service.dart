import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Offset;
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import '../models/scan_document.dart';

class _ProcessRequest {
  final String inputPath;
  final String outputPath;
  final ScanFilter filter;
  final double brightness;
  final double contrast;
  final double sharpness;
  final int rotationQuarterTurns;
  final bool autoStraighten;
  final bool autoCrop;
  final bool autoEdgeFill;
  final bool enhanceFadedText;
  final bool removeShadow;

  const _ProcessRequest({
    required this.inputPath,
    required this.outputPath,
    required this.filter,
    required this.brightness,
    required this.contrast,
    required this.sharpness,
    required this.rotationQuarterTurns,
    required this.autoStraighten,
    required this.autoCrop,
    required this.autoEdgeFill,
    required this.enhanceFadedText,
    required this.removeShadow,
  });
}

class _PerspectiveRequest {
  final String inputPath;
  final String outputPath;
  final List<List<double>> normalizedCorners; // [TL, TR, BR, BL] in 0..1
  final bool autoEdgeFill;

  const _PerspectiveRequest({
    required this.inputPath,
    required this.outputPath,
    required this.normalizedCorners,
    required this.autoEdgeFill,
  });
}

class ImageProcessorService {
  /// Full bestcamscan v1.7.0 Pro document pipeline running in a background isolate:
  /// 1. Straight Auto-Crop (normal photo orientation, generous padding)
  /// 2. Auto-Deskew (gentle tilt straightening)
  /// 3. Smart Edge & Missing-Corner Fill
  /// 4. Dark Shadow Removal (high-precision flat-field illumination correction)
  /// 5. 3 Distinct Modes: Magic Color (vibrant color + clean A4 white),
  ///    Original, and Black & White (crisp high-contrast monochrome)
  static Future<String> processPage({
    required String inputPath,
    required String outputPath,
    required ScanFilter filter,
    double brightness = 0.0,
    double contrast = 1.0,
    double sharpness = 1.2,
    int rotationQuarterTurns = 0,
    bool autoStraighten = true,
    bool autoCrop = true,
    bool autoEdgeFill = true,
    bool enhanceFadedText = true,
    bool removeShadow = true,
  }) async {
    return compute(
      _processInIsolate,
      _ProcessRequest(
        inputPath: inputPath,
        outputPath: outputPath,
        filter: filter,
        brightness: brightness,
        contrast: contrast,
        sharpness: sharpness,
        rotationQuarterTurns: rotationQuarterTurns,
        autoStraighten: autoStraighten,
        autoCrop: autoCrop,
        autoEdgeFill: autoEdgeFill,
        enhanceFadedText: enhanceFadedText,
        removeShadow: removeShadow,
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
  static Future<double> detectSkewAngle(String inputPath) async {
    return compute(_detectSkewAngleInIsolate, inputPath);
  }

  /// Applies a 4-corner projective perspective warp (homography) to the
  /// natural proportions of the selected quadrilateral.
  static Future<String> applyPerspectiveCrop({
    required String inputPath,
    required String outputPath,
    required List<Offset> normalizedCorners, // TL, TR, BR, BL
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
        autoEdgeFill: autoEdgeFill,
      ),
    );
  }

  /// Generates a realistic synthetic sample document image for demo / testing.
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

  // Preserve ultra-high detail up to 2800px so small Thai characters stay razor-sharp
  const maxDim = 2800;
  if (image.width > maxDim || image.height > maxDim) {
    if (image.width >= image.height) {
      image = img.copyResize(image, width: maxDim);
    } else {
      image = img.copyResize(image, height: maxDim);
    }
  }

  // Step 1: Straight Auto-Crop (normal photo orientation, generous padding so all text is visible)
  if (req.autoCrop) {
    final rect = _detectDocumentRectInImage(image);
    if (rect != null) {
      image = img.copyCrop(
        image,
        x: rect[0],
        y: rect[1],
        width: rect[2],
        height: rect[3],
      );
    }
  }

  // Step 2: Apply manual 90-degree rotations
  final turns = req.rotationQuarterTurns % 4;
  if (turns != 0) {
    image = img.copyRotate(image, angle: turns * 90);
  }

  // Step 3: Gentle auto-align & straighten residual tilt (max +/-8 degrees)
  if (req.autoStraighten) {
    final skewDeg = _estimateSkewAngle(image);
    if (skewDeg.abs() >= 0.8 && skewDeg.abs() <= 8.0) {
      image = _rotateWithPaperFill(image, -skewDeg);
    }
  }

  // Step 4: Smart Edge & Missing-Corner Fill (cleans dark desk strips & folded corners)
  if (req.autoEdgeFill) {
    image = _cleanAndFillDocumentEdges(image);
  }

  // Step 5: 3 Distinct Editing Modes (Magic Color, Original, Black & White)
  switch (req.filter) {
    case ScanFilter.original:
      if (req.removeShadow) {
        image = _applyDarkShadowRemoval(
          image,
          whitePoint: 250,
          blackPoint: 6,
        );
      }
      if (req.enhanceFadedText) {
        image = _enhanceFadedTextCrisp(image);
      }
      break;

    case ScanFilter.magicColor:
      image = _applyCleanA4MagicColor(
        image,
        enhanceFadedText: req.enhanceFadedText,
        removeShadow: req.removeShadow,
      );
      break;

    case ScanFilter.blackAndWhite:
      image = _applyCleanA4BlackAndWhite(
        image,
        enhanceFadedText: req.enhanceFadedText,
        removeShadow: req.removeShadow,
      );
      break;
  }

  // Step 6: Manual fine-tuning sliders (brightness, contrast, and extra sharpness)
  if (req.brightness.abs() > 0.01 || (req.contrast - 1.0).abs() > 0.01) {
    image = img.adjustColor(
      image,
      brightness: (1.0 + req.brightness).clamp(0.4, 1.6),
      contrast: req.contrast.clamp(0.5, 2.0),
    );
  }

  // User sharpness slider adjustment relative to baseline 1.2
  final extraSharp = (req.sharpness - 1.2).clamp(0.0, 1.3);
  if (extraSharp > 0.05) {
    image = _applyUnsharpMask(image, amount: extraSharp * 1.1);
  }

  final outBytes = img.encodeJpg(image, quality: 95);
  File(req.outputPath).writeAsBytesSync(outBytes);
  return req.outputPath;
}

/// Magic Color (Vibrant Full-Color + Clean A4 White Paper + Zero Text Loss):
/// - Removes dark shadows smoothly while keeping FULL RGB color (blue pens,
///   red/purple stamps, highlights, photos, and logos pop vividly!)
/// - Never erases interior text strokes or Thai tone marks
/// - Smoothly brightens clean paper to spotless A4 white while keeping text sharp
img.Image _applyCleanA4MagicColor(
  img.Image src, {
  required bool enhanceFadedText,
  required bool removeShadow,
}) {
  var result = removeShadow
      ? _applyDarkShadowRemoval(src, whitePoint: 246, blackPoint: 10)
      : src.clone();

  final inkGamma = enhanceFadedText ? 1.50 : 1.22;
  const whiteCutoff = 234.0;

  for (final pixel in result) {
    final r = pixel.r.toInt();
    final g = pixel.g.toInt();
    final b = pixel.b.toInt();
    final luma = (r * 299 + g * 587 + b * 114) / 1000.0;
    final maxC = math.max(r, math.max(g, b));
    final minC = math.min(r, math.min(g, b));
    final chroma = maxC - minC;

    if (luma >= whiteCutoff && chroma < 24) {
      // Clean spotless A4 white paper
      pixel
        ..r = 255
        ..g = 255
        ..b = 255;
    } else if (luma > 0) {
      // Preserve FULL color ratio (R:G:B) while applying smooth luminance curve!
      final norm = (luma / whiteCutoff).clamp(0.0, 1.0);
      final targetLuma = math.pow(norm, inkGamma) * 255.0;
      final scale = targetLuma / math.max(1.0, luma);
      pixel
        ..r = (r * scale).round().clamp(0, 255)
        ..g = (g * scale).round().clamp(0, 255)
        ..b = (b * scale).round().clamp(0, 255);
    }
  }

  // Boost color vibrancy so colored ink, stamps, and highlights clearly stand out
  result = img.adjustColor(result, saturation: 1.38, contrast: 1.06);
  return _applyUnsharpMask(result, amount: enhanceFadedText ? 0.95 : 0.70);
}

/// Black & White (Crisp High-Contrast Monochrome Photocopy Look):
/// - Clearly distinct from Magic Color: 100% pure monochrome
/// - Removes dark shadows, snaps paper to pure 255 white, and deepens text to
///   razor-sharp jet black (0) without erasing any characters or tone marks.
img.Image _applyCleanA4BlackAndWhite(
  img.Image src, {
  required bool enhanceFadedText,
  required bool removeShadow,
}) {
  var result = removeShadow
      ? _applyDarkShadowRemoval(src, whitePoint: 242, blackPoint: 16)
      : src.clone();

  result = img.grayscale(result);
  result = _applyUnsharpMask(result, amount: 1.15);

  final inkGamma = enhanceFadedText ? 2.35 : 1.90;
  const whiteCutoff = 212.0;
  const blackFloor = 128.0;

  for (final pixel in result) {
    final luma = pixel.r.toDouble();
    final int val;
    if (luma >= whiteCutoff) {
      val = 255;
    } else if (luma <= blackFloor) {
      val = 0;
    } else {
      final norm =
          ((luma - blackFloor) / (whiteCutoff - blackFloor)).clamp(0.0, 1.0);
      val = (math.pow(norm, inkGamma) * 255.0).round().clamp(0, 255);
    }
    pixel
      ..r = val
      ..g = val
      ..b = val;
  }
  return result;
}

/// True Unsharp Mask (USM) for crisp, high-definition text edges without halos.
img.Image _applyUnsharpMask(img.Image src, {required double amount}) {
  if (amount <= 0.05) return src;
  final blurred = img.gaussianBlur(src.clone(), radius: 1);
  final w = src.width;
  final h = src.height;
  final out = img.Image(width: w, height: h);

  const threshold = 6;

  int sharpenChannel(int orig, int blur) {
    final diff = orig - blur;
    if (diff.abs() < threshold) return orig;
    return (orig + diff * amount).round().clamp(0, 255);
  }

  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final p = src.getPixel(x, y);
      final b = blurred.getPixel(x, y);
      out.setPixelRgb(
        x,
        y,
        sharpenChannel(p.r.toInt(), b.r.toInt()),
        sharpenChannel(p.g.toInt(), b.g.toInt()),
        sharpenChannel(p.b.toInt(), b.b.toInt()),
      );
    }
  }
  return out;
}

/// Crisp non-bloating faded text enhancement for Original mode:
/// Deepens faint ink relative to local paper illumination without thickening strokes.
img.Image _enhanceFadedTextCrisp(img.Image src) {
  final w = src.width;
  final h = src.height;
  final bgFull = _buildIlluminationMap(src);
  final out = img.Image(width: w, height: h);

  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final p = src.getPixel(x, y);
      final b = bgFull.getPixel(x, y);
      final r = p.r.toInt();
      final g = p.g.toInt();
      final bl = p.b.toInt();
      final pLuma = (r * 299 + g * 587 + bl * 114) / 1000.0;
      final bLuma =
          (b.r.toInt() * 299 + b.g.toInt() * 587 + b.b.toInt() * 114) / 1000.0;

      final diff = bLuma - pLuma;
      if (diff > 18) {
        final strength = ((diff - 18) / 80.0).clamp(0.0, 1.0);
        final factor = 1.0 - strength * 0.38;
        out.setPixelRgb(
          x,
          y,
          (r * factor).round().clamp(0, 255),
          (g * factor).round().clamp(0, 255),
          (bl * factor).round().clamp(0, 255),
        );
      } else {
        out.setPixelRgb(x, y, r, g, bl);
      }
    }
  }

  return _applyUnsharpMask(out, amount: 0.65);
}

/// High-precision illumination map (140px wide, 7x7 local-max + radius-2 blur)
/// that tracks sharp dark shadow boundaries (hands, phone, book folds) cleanly.
img.Image _buildIlluminationMap(img.Image src) {
  final w = src.width;
  final h = src.height;

  final smallW = math.min(140, math.max(32, w ~/ 12));
  final smallH = math.max(32, (h * smallW / w).round());
  final small = img.copyResize(
    src,
    width: smallW,
    height: smallH,
    interpolation: img.Interpolation.average,
  );

  // Local 7x7 maximum filter removes text strokes while closely tracking shadow edges
  final dilated = img.Image(width: smallW, height: smallH);
  for (int y = 0; y < smallH; y++) {
    final y0 = math.max(0, y - 3);
    final y1 = math.min(smallH - 1, y + 3);
    for (int x = 0; x < smallW; x++) {
      final x0 = math.max(0, x - 3);
      final x1 = math.min(smallW - 1, x + 3);
      int maxR = 35, maxG = 35, maxB = 35;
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

  final smoothBg = img.gaussianBlur(dilated, radius: 2);
  return img.copyResize(
    smoothBg,
    width: w,
    height: h,
    interpolation: img.Interpolation.linear,
  );
}

/// Dark Shadow Removal (Flat-Field Illumination Normalization):
/// Divides every pixel by its local shadow illumination map so even heavy dark
/// shadows (luma 60-120) lift smoothly back to clean white paper while text stays crisp.
img.Image _applyDarkShadowRemoval(
  img.Image src, {
  required int whitePoint,
  required int blackPoint,
}) {
  final w = src.width;
  final h = src.height;
  final bgFull = _buildIlluminationMap(src);

  final out = img.Image(width: w, height: h);
  final range = math.max(1, whitePoint - blackPoint).toDouble();

  int mapChannel(int val, int bg) {
    final safeBg = math.max(35, bg);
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
/// Cleans dark desk slivers, scan shadows, and folded/missing corner triangles.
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

List<int> _estimatePaperBorderColor(img.Image src) {
  final w = src.width;
  final h = src.height;
  int rSum = 0, gSum = 0, bSum = 0, count = 0;
  final stepY = math.max(1, h ~/ 30);
  final stepX = math.max(1, w ~/ 30);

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

  if (count == 0) return const [242, 242, 242];
  return [rSum ~/ count, gSum ~/ count, bSum ~/ count];
}

double _detectSkewAngleInIsolate(String inputPath) {
  final bytes = File(inputPath).readAsBytesSync();
  var image = img.decodeImage(bytes);
  if (image == null) return 0.0;
  image = img.bakeOrientation(image);
  return _estimateSkewAngle(image);
}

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

  for (double a = -8.0; a <= 8.0; a += 1.0) {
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

  if (bestScore < zeroScore * 1.08) {
    return 0.0;
  }

  return bestAngle.clamp(-8.0, 8.0);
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

/// Detects a clean, axis-aligned bounding rectangle `[x, y, width, height]`
/// around the main document sheet with 3% safety padding so all text stays
/// visible and the photo's normal orientation is preserved.
List<int>? _detectDocumentRectInImage(img.Image src) {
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

      final brighterThanBg = (luma - bgLuma) > 22 && luma > 110;
      final distinctPaper = colorDistSq > 2400 && luma > 125 && chroma < 72;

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

        if (cx + 1 < w - 1 && mask[curr + 1] && !visited[curr + 1]) {
          visited[curr + 1] = true;
          queue.add(curr + 1);
        }
        if (cx - 1 > 0 && mask[curr - 1] && !visited[curr - 1]) {
          visited[curr - 1] = true;
          queue.add(curr - 1);
        }
        if (cy + 1 < h - 1 && mask[curr + w] && !visited[curr + w]) {
          visited[curr + w] = true;
          queue.add(curr + w);
        }
        if (cy - 1 > 0 && mask[curr - w] && !visited[curr - w]) {
          visited[curr - w] = true;
          queue.add(curr - w);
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

  int minX = w - 1, maxX = 0, minY = h - 1, maxY = 0;
  for (final idx in bestComp) {
    final x = idx % w;
    final y = idx ~/ w;
    if (x < minX) minX = x;
    if (x > maxX) maxX = x;
    if (y < minY) minY = y;
    if (y > maxY) maxY = y;
  }

  // Add 3% safety margin around all sides so no text near edges is ever clipped
  final padX = (w * 0.03).round();
  final padY = (h * 0.03).round();
  minX = math.max(0, minX - padX);
  minY = math.max(0, minY - padY);
  maxX = math.min(w - 1, maxX + padX);
  maxY = math.min(h - 1, maxY + padY);

  final normX0 = minX / w;
  final normY0 = minY / h;
  final normX1 = maxX / w;
  final normY1 = maxY / h;

  if ((normX1 - normX0) < 0.25 || (normY1 - normY0) < 0.25) {
    return null;
  }

  final cropX = (normX0 * src.width).round().clamp(0, src.width - 2);
  final cropY = (normY0 * src.height).round().clamp(0, src.height - 2);
  final cropW =
      ((normX1 - normX0) * src.width).round().clamp(10, src.width - cropX);
  final cropH =
      ((normY1 - normY0) * src.height).round().clamp(10, src.height - cropY);

  return [cropX, cropY, cropW, cropH];
}

/// Automatically detects normalized 4 corners [TL, TR, BR, BL] as a straight,
/// padded rectangle framing the entire document sheet.
List<List<double>>? _detectDocumentCornersInImage(img.Image src) {
  final rect = _detectDocumentRectInImage(src);
  if (rect == null) return null;
  final x0 = (rect[0] / src.width).clamp(0.0, 1.0);
  final y0 = (rect[1] / src.height).clamp(0.0, 1.0);
  final x1 = ((rect[0] + rect[2]) / src.width).clamp(0.0, 1.0);
  final y1 = ((rect[1] + rect[3]) / src.height).clamp(0.0, 1.0);
  return [
    [x0, y0],
    [x1, y0],
    [x1, y1],
    [x0, y1],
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

/// Perspective-warps [normalizedCorners] into the document's natural aspect ratio.
img.Image _warpQuadImage(
  img.Image src,
  List<List<double>> normalizedCorners,
) {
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

  final outW = rawW.round().clamp(120, 2200);
  final outH = rawH.round().clamp(120, 2600);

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

  var dst = _warpQuadImage(src, req.normalizedCorners);
  if (req.autoEdgeFill) {
    dst = _cleanAndFillDocumentEdges(dst);
  }
  File(req.outputPath).writeAsBytesSync(img.encodeJpg(dst, quality: 93));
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
  img.fill(canvas, color: img.ColorRgb8(242, 241, 236));

  img.drawRect(
    canvas,
    x1: 44,
    y1: 44,
    x2: 856,
    y2: 1228,
    color: img.ColorRgb8(205, 210, 215),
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
    'BESTCAMSCAN PRO v1.3 - HD SCAN',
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
    'Developer: Tanaphot B. (v1.3.0)',
    '',
    '1. Smart Auto-Crop (Natural Document Size)',
    '2. Faded & Broken Text Stroke Restoration',
    '3. Lower Glare + Ultra-Sharp Unsharp Mask',
    '4. 9 Pro Image Editing Modes & Dark UI',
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
