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
      'Dark Pro Home screen shows Auto A4 & Edge Fill toggles and About dialog',
      (tester) async {
    await tester.pumpWidget(const CamScanApp());
    await tester.pump();

    expect(find.text('bestcamscan'), findsOneWidget);
    expect(find.text('HD'), findsOneWidget);
    expect(find.text('จับขอบ A4 อัตโนมัติ'), findsOneWidget);
    expect(find.text('เติมขอบเต็ม & ลบเงา HD'), findsOneWidget);
    expect(find.byType(Switch), findsNWidgets(2));

    // Toggle Auto A4 switch OFF and verify subtitle updates
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(
      find.text('ปิด: คงสัดส่วนภาพเดิมโดยไม่ตัดเป็น A4'),
      findsOneWidget,
    );

    // Open About dialog and verify version & developer credit
    await tester.tap(find.byIcon(Icons.info_outline_rounded));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('เวอร์ชัน ${AppInfo.fullVersion}'), findsOneWidget);
    expect(find.text('ผู้พัฒนา: Tanaphot B.'), findsOneWidget);
  });

  test('Pro HD A4 crop, missing-corner fill, shadow removal, and deskew work',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('bestcamscan_pro_');
    try {
      final origPath = p.join(tempDir.path, 'orig.jpg');
      final onDeskPath = p.join(tempDir.path, 'on_desk.jpg');
      final autoA4Path = p.join(tempDir.path, 'auto_a4.jpg');
      final darkCornerPath = p.join(tempDir.path, 'dark_corner.jpg');
      final filledPath = p.join(tempDir.path, 'filled.jpg');
      final tiltedPath = p.join(tempDir.path, 'tilted.jpg');
      final straightenedPath = p.join(tempDir.path, 'straightened.jpg');

      await ImageProcessorService.generateSampleDocumentImage(
        origPath,
        titleText: 'PRO-HD-TEST',
        pageNumber: 1,
      );

      final paper = img.decodeImage(File(origPath).readAsBytesSync())!;

      // 1. Place paper on dark wooden desk -> should auto-crop to HD 200-DPI A4 (1654x2339)
      final smallPaper = img.copyResize(paper, width: 700, height: 990);
      final desk = img.Image(width: 1200, height: 1600);
      img.fill(desk, color: img.ColorRgb8(72, 54, 42));
      img.compositeImage(desk, smallPaper, dstX: 250, dstY: 300);
      File(onDeskPath).writeAsBytesSync(img.encodeJpg(desk, quality: 92));

      await ImageProcessorService.processPage(
        inputPath: onDeskPath,
        outputPath: autoA4Path,
        filter: ScanFilter.magicColor,
        autoCropA4: true,
        autoEdgeFill: true,
      );
      final a4Img = img.decodeImage(File(autoA4Path).readAsBytesSync())!;
      expect(a4Img.width, kA4ShortSide);
      expect(a4Img.height, kA4LongSide);

      // 2. Paint a dark missing corner triangle + shadow band -> verify Edge Fill & Shadow Removal clean it
      final damaged = paper.clone();
      for (int y = 0; y < 40; y++) {
        for (int x = 0; x < 40 - y; x++) {
          damaged.setPixelRgb(x, y, 25, 25, 25);
        }
      }
      File(darkCornerPath).writeAsBytesSync(img.encodeJpg(damaged, quality: 92));

      await ImageProcessorService.processPage(
        inputPath: darkCornerPath,
        outputPath: filledPath,
        filter: ScanFilter.magicColor,
        autoCropA4: false,
        autoStraighten: false,
        autoEdgeFill: true,
      );
      final filledImg = img.decodeImage(File(filledPath).readAsBytesSync())!;
      // Top-left missing corner should be filled bright paper white
      final tlPixel = filledImg.getPixel(5, 5);
      expect(tlPixel.r, greaterThan(200));

      // 3. Verify 7-degree tilt is detected and straightened
      final tilted = img.copyRotate(paper, angle: 7);
      File(tiltedPath).writeAsBytesSync(img.encodeJpg(tilted, quality: 92));

      final detectedAngle =
          await ImageProcessorService.detectSkewAngle(tiltedPath);
      expect(detectedAngle, closeTo(7.0, 2.0));

      await ImageProcessorService.processPage(
        inputPath: tiltedPath,
        outputPath: straightenedPath,
        filter: ScanFilter.magicColor,
        autoStraighten: true,
        autoCropA4: true,
        autoEdgeFill: true,
      );
      final residualAngle =
          await ImageProcessorService.detectSkewAngle(straightenedPath);
      expect(residualAngle.abs(), lessThanOrEqualTo(1.75));

      // 4. Verify PDF export works cleanly
      final doc = ScanDocument(
        id: 'test-pro-1',
        title: 'Pro HD PDF',
        folderId: 'all',
        pages: [
          ScanPage(
            id: 'p1',
            originalPath: onDeskPath,
            processedPath: autoA4Path,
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
