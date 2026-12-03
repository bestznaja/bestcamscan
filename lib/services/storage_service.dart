import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../models/scan_document.dart';
import 'image_processor_service.dart';

class StorageService {
  static const _uuid = Uuid();
  static const _metaFileName = 'camscan_metadata.json';

  Future<Directory> _baseDir() async {
    final appDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(appDir.path, 'camscan_data'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  Future<Directory> _imagesDir() async {
    final base = await _baseDir();
    final dir = Directory(p.join(base.path, 'images'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  Future<File> _metaFile() async {
    final base = await _baseDir();
    return File(p.join(base.path, _metaFileName));
  }

  Future<AppMetadata> loadMetadata() async {
    final file = await _metaFile();
    if (!file.existsSync()) {
      return AppMetadata(
        documents: const [],
        folders: ScanFolder.defaultFolders(),
      );
    }
    try {
      final raw = await file.readAsString();
      return AppMetadata.fromJsonString(raw);
    } catch (_) {
      return AppMetadata(
        documents: const [],
        folders: ScanFolder.defaultFolders(),
      );
    }
  }

  Future<void> saveMetadata(AppMetadata metadata) async {
    final file = await _metaFile();
    await file.writeAsString(metadata.toJsonString());
  }

  /// Copies a newly scanned/picked image into managed app storage and applies default Pro settings.
  Future<ScanPage> importPageFromFile(
    String sourcePath, {
    ScanFilter defaultFilter = ScanFilter.magicColor,
    bool autoCrop = true,
    bool autoEdgeFill = true,
    bool enhanceFadedText = true,
    bool removeShadow = true,
  }) async {
    final imgDir = await _imagesDir();
    final pageId = _uuid.v4();
    final origPath = p.join(imgDir.path, '${pageId}_orig.jpg');
    final procPath = p.join(imgDir.path, '${pageId}_proc.jpg');

    await File(sourcePath).copy(origPath);
    await ImageProcessorService.processPage(
      inputPath: origPath,
      outputPath: procPath,
      filter: defaultFilter,
      autoCrop: autoCrop,
      autoEdgeFill: autoEdgeFill,
      enhanceFadedText: enhanceFadedText,
      removeShadow: removeShadow,
    );

    return ScanPage(
      id: pageId,
      originalPath: origPath,
      processedPath: procPath,
      filter: defaultFilter,
      autoCrop: autoCrop,
      autoEdgeFill: autoEdgeFill,
      enhanceFadedText: enhanceFadedText,
      removeShadow: removeShadow,
      createdAt: DateTime.now(),
    );
  }

  Future<String> createOutputImagePath(String prefix) async {
    final imgDir = await _imagesDir();
    return p.join(imgDir.path, '${prefix}_${_uuid.v4()}.jpg');
  }

  Future<void> deletePageFiles(ScanPage page) async {
    for (final path in [page.originalPath, page.processedPath]) {
      final f = File(path);
      if (f.existsSync()) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> deleteDocumentFiles(ScanDocument doc) async {
    for (final page in doc.pages) {
      await deletePageFiles(page);
    }
  }

  /// Creates a 2-page demo document so users can test editing, cropping, OCR, and PDF export immediately.
  Future<ScanDocument> createDemoDocument() async {
    final imgDir = await _imagesDir();
    final docId = _uuid.v4();
    final pages = <ScanPage>[];

    for (int i = 1; i <= 2; i++) {
      final pageId = _uuid.v4();
      final origPath = p.join(imgDir.path, '${pageId}_orig.jpg');
      final procPath = p.join(imgDir.path, '${pageId}_proc.jpg');
      await ImageProcessorService.generateSampleDocumentImage(
        origPath,
        titleText: 'RECEIPT-DEMO',
        pageNumber: i,
      );
      await ImageProcessorService.processPage(
        inputPath: origPath,
        outputPath: procPath,
        filter: ScanFilter.magicColor,
      );
      pages.add(
        ScanPage(
          id: pageId,
          originalPath: origPath,
          processedPath: procPath,
          filter: ScanFilter.magicColor,
          createdAt: DateTime.now(),
        ),
      );
    }

    final now = DateTime.now();
    return ScanDocument(
      id: docId,
      title: 'เอกสารตัวอย่าง bestcamscan',
      folderId: 'receipts',
      pages: pages,
      tags: const ['ตัวอย่าง', 'ใบเสร็จ'],
      createdAt: now,
      updatedAt: now,
    );
  }
}
