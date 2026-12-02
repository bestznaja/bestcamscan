import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../models/scan_document.dart';

enum PdfPageMode { a4, fitToImage }

class PdfService {
  /// Builds PDF bytes from all pages in [document].
  static Future<Uint8List> buildPdfBytes(
    ScanDocument document, {
    PdfPageMode pageMode = PdfPageMode.a4,
    bool showWatermark = false,
  }) async {
    final pdf = pw.Document(
      title: document.title,
      author: 'bestcamscan',
    );

    for (int i = 0; i < document.pages.length; i++) {
      final page = document.pages[i];
      final file = File(page.processedPath);
      if (!file.existsSync()) continue;
      final imgBytes = await file.readAsBytes();
      final pdfImage = pw.MemoryImage(imgBytes);

      final format = pageMode == PdfPageMode.a4
          ? PdfPageFormat.a4
          : PdfPageFormat.a4.copyWith(
              marginBottom: 0,
              marginTop: 0,
              marginLeft: 0,
              marginRight: 0,
            );

      pdf.addPage(
        pw.Page(
          pageFormat: format,
          margin: pageMode == PdfPageMode.a4
              ? const pw.EdgeInsets.all(16)
              : pw.EdgeInsets.zero,
          build: (context) {
            return pw.Stack(
              children: [
                pw.Center(
                  child: pw.Image(
                    pdfImage,
                    fit: pw.BoxFit.contain,
                  ),
                ),
                if (showWatermark)
                  pw.Positioned(
                    bottom: 8,
                    right: 12,
                    child: pw.Text(
                      'Scanned with bestcamscan',
                      style: pw.TextStyle(
                        fontSize: 9,
                        color: PdfColors.grey600,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      );
    }

    return pdf.save();
  }

  /// Saves PDF to a temporary file and opens the native Android/iOS share sheet.
  static Future<void> sharePdf(
    ScanDocument document, {
    PdfPageMode pageMode = PdfPageMode.a4,
    bool showWatermark = false,
  }) async {
    final bytes = await buildPdfBytes(
      document,
      pageMode: pageMode,
      showWatermark: showWatermark,
    );
    final tempDir = await getTemporaryDirectory();
    final safeName = document.title
        .replaceAll(RegExp(r'[^\w\u0E00-\u0E7F\- ]'), '_')
        .trim();
    final fileName = '${safeName.isEmpty ? 'document' : safeName}.pdf';
    final outFile = File(p.join(tempDir.path, fileName));
    await outFile.writeAsBytes(bytes);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(outFile.path, mimeType: 'application/pdf')],
        subject: document.title,
        text: 'เอกสาร PDF จาก bestcamscan: ${document.title}',
      ),
    );
  }

  /// Opens native print / PDF preview dialog.
  static Future<void> previewAndPrintPdf(
    ScanDocument document, {
    PdfPageMode pageMode = PdfPageMode.a4,
    bool showWatermark = false,
  }) async {
    await Printing.layoutPdf(
      name: '${document.title}.pdf',
      onLayout: (_) => buildPdfBytes(
        document,
        pageMode: pageMode,
        showWatermark: showWatermark,
      ),
    );
  }

  /// Shares the processed JPG images directly via native share sheet.
  static Future<void> shareImages(ScanDocument document) async {
    final files = document.pages
        .where((pg) => File(pg.processedPath).existsSync())
        .map((pg) => XFile(pg.processedPath, mimeType: 'image/jpeg'))
        .toList();
    if (files.isEmpty) return;

    await SharePlus.instance.share(
      ShareParams(
        files: files,
        subject: document.title,
        text: 'รูปภาพเอกสารจาก CamScan Pro: ${document.title}',
      ),
    );
  }
}
