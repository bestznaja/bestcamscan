import 'dart:io';
import 'package:camscan_app/constants/app_info.dart';
import 'package:camscan_app/main.dart';
import 'package:camscan_app/models/scan_document.dart';
import 'package:camscan_app/services/image_processor_service.dart';
import 'package:camscan_app/services/pdf_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

void main() {
  testWidgets(
      'Home screen shows Remove Shadow + Auto Crop toggles, About v1.7.0, and 3 modes',
      (tester) async {
    await tester.pumpWidget(const CamScanApp());
    await tester.pump();

    expect(find.text('bestcamscan'), findsOneWidget);
    expect(find.text('ลบเงาดำอัตโนมัติ (Remove Shadow)'), findsOneWidget);
    expect(find.text('ครอปอัตโนมัติ (Auto Crop)'), findsOneWidget);
    expect(find.byType(Switch), findsNWidgets(4));

    expect(ScanFilter.values.length, 3);
    expect(
      ScanFilter.values.map((f) => f.label).toList(),
      ['Magic Color', 'ต้นฉบับ', 'ขาว-ดำ'],
    );

    await tester.tap(find.byIcon(Icons.info_outline_rounded));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('เวอร์ชัน ${AppInfo.fullVersion}'), findsOneWidget);
    expect(find.text('ผู้พัฒนา: Tanaphot B.'), findsOneWidget);
  });

  test(
      'Dark shadow removal cleans deep shadows, preserves all text/dots, and Magic Color differs clearly from B&W',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('bestcamscan_v17_');
    try {
      final shadowedPath = p.join(tempDir.path, 'shadowed.jpg');
      final magicPath = p.join(tempDir.path, 'magic.jpg');
      final bwPath = p.join(tempDir.path, 'bw.jpg');

      // Create document with heavy dark shadow on left half (luma ~95) and bright right half (luma ~230)
      final docImg = img.Image(width: 400, height: 400);
      for (int y = 0; y < 400; y++) {
        for (int x = 0; x < 400; x++) {
          if (x < 200) {
            docImg.setPixelRgb(x, y, 98, 96, 94); // heavy dark shadow
          } else {
            docImg.setPixelRgb(x, y, 232, 230, 226); // bright paper
          }
        }
      }

      // 1. Tiny 2x2 tone-mark dot inside bright area (must NOT be erased!)
      img.fillRect(
        docImg,
        x1: 260,
        y1: 120,
        x2: 261,
        y2: 121,
        color: img.ColorRgb8(30, 30, 30),
      );
      // 2. Dark text stroke inside the deep shadow area (must remain dark & readable!)
      img.fillRect(
        docImg,
        x1: 40,
        y1: 200,
        x2: 150,
        y2: 204,
        color: img.ColorRgb8(28, 28, 28),
      );
      // 3. Vivid blue pen signature on bright side
      img.fillRect(
        docImg,
        x1: 240,
        y1: 260,
        x2: 340,
        y2: 268,
        color: img.ColorRgb8(25, 70, 210),
      );
      // 4. Vivid red stamp on bright side
      img.fillRect(
        docImg,
        x1: 240,
        y1: 310,
        x2: 320,
        y2: 325,
        color: img.ColorRgb8(210, 35, 35),
      );

      File(shadowedPath).writeAsBytesSync(img.encodeJpg(docImg, quality: 96));

      // Process with Magic Color + Remove Shadow
      await ImageProcessorService.processPage(
        inputPath: shadowedPath,
        outputPath: magicPath,
        filter: ScanFilter.magicColor,
        autoCrop: false,
        autoStraighten: false,
        autoEdgeFill: false,
        enhanceFadedText: true,
        removeShadow: true,
      );
      final magicImg = img.decodeImage(File(magicPath).readAsBytesSync())!;

      // Heavy dark shadow paper at (80, 100) should be lifted to clean A4 white (>= 240)
      expect(magicImg.getPixel(80, 100).r, greaterThanOrEqualTo(240));
      // Bright paper at (320, 100) should be clean A4 white (>= 245)
      expect(magicImg.getPixel(320, 100).r, greaterThanOrEqualTo(245));
      // Tiny 2x2 tone-mark dot must still be dark (NEVER erased!)
      expect(magicImg.getPixel(260, 120).r, lessThan(120));
      // Text inside the dark shadow must remain dark & readable
      expect(magicImg.getPixel(95, 202).r, lessThan(100));
      // Magic Color preserves vivid blue pen & red stamp!
      final bluePx = magicImg.getPixel(290, 264);
      expect(bluePx.b - bluePx.r, greaterThan(60));
      final redPx = magicImg.getPixel(280, 317);
      expect(redPx.r - redPx.b, greaterThan(60));

      // Process with Black & White + Remove Shadow
      await ImageProcessorService.processPage(
        inputPath: shadowedPath,
        outputPath: bwPath,
        filter: ScanFilter.blackAndWhite,
        autoCrop: false,
        autoStraighten: false,
        autoEdgeFill: false,
        enhanceFadedText: true,
        removeShadow: true,
      );
      final bwImg = img.decodeImage(File(bwPath).readAsBytesSync())!;

      // B&W lifts dark shadow to pure white (>= 245) and is pure monochrome (r == g == b)
      expect(bwImg.getPixel(80, 100).r, greaterThanOrEqualTo(245));
      final bwBlue = bwImg.getPixel(290, 264);
      expect((bwBlue.b - bwBlue.r).abs(), lessThanOrEqualTo(3));
      // Text inside dark shadow is crisp jet-black (< 40)
      expect(bwImg.getPixel(95, 202).r, lessThan(40));

      // Verify PDF export works cleanly
      final doc = ScanDocument(
        id: 'test-v17-1',
        title: 'bestcamscan v1.7 PDF',
        folderId: 'all',
        pages: [
          ScanPage(
            id: 'p1',
            originalPath: shadowedPath,
            processedPath: magicPath,
            createdAt: DateTime.now(),
          ),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      final pdfBytes = await PdfService.buildPdfBytes(doc, showWatermark: true);
      expect(pdfBytes.length, greaterThan(1000));
      expect(String.fromCharCodes(pdfBytes.take(5)), '%PDF-');
    } finally {
      await tempDir.delete(recursive: true);
    }
  });
}
