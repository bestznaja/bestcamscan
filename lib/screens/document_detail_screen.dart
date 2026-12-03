import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../models/scan_document.dart';
import '../services/ocr_service.dart';
import '../services/pdf_service.dart';
import '../services/scanner_service.dart';
import '../services/storage_service.dart';
import 'document_editor_screen.dart';
import 'ocr_result_screen.dart';

class DocumentDetailScreen extends StatefulWidget {
  final ScanDocument document;
  final StorageService storageService;
  final ValueChanged<ScanDocument> onDocumentUpdated;
  final bool autoCrop;
  final bool autoEdgeFill;
  final bool enhanceFadedText;
  final bool removeShadow;

  const DocumentDetailScreen({
    super.key,
    required this.document,
    required this.storageService,
    required this.onDocumentUpdated,
    this.autoCrop = true,
    this.autoEdgeFill = true,
    this.enhanceFadedText = true,
    this.removeShadow = true,
  });

  @override
  State<DocumentDetailScreen> createState() => _DocumentDetailScreenState();
}

class _DocumentDetailScreenState extends State<DocumentDetailScreen> {
  late ScanDocument _doc;
  late PageController _pageController;
  int _currentIndex = 0;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _doc = widget.document;
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _updateDoc(ScanDocument updated) {
    final withTimestamp = updated.copyWith(updatedAt: DateTime.now());
    setState(() => _doc = withTimestamp);
    widget.onDocumentUpdated(withTimestamp);
  }

  Future<void> _renameDocument() async {
    final controller = TextEditingController(text: _doc.title);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('เปลี่ยนชื่อเอกสาร'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'ชื่อเอกสาร'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('บันทึก'),
          ),
        ],
      ),
    );
    if (newName != null && newName.isNotEmpty) {
      _updateDoc(_doc.copyWith(title: newName));
    }
  }

  Future<void> _addPages({required bool fromCamera}) async {
    setState(() => _isBusy = true);
    try {
      final paths = fromCamera
          ? await ScannerService.scanWithNativeCamera()
          : await ScannerService.importFromGallery();
      if (paths.isEmpty) {
        if (mounted) setState(() => _isBusy = false);
        return;
      }

      final newPages = <ScanPage>[];
      for (final path in paths) {
        final page = await widget.storageService.importPageFromFile(
          path,
          autoCrop: widget.autoCrop,
          autoEdgeFill: widget.autoEdgeFill,
          enhanceFadedText: widget.enhanceFadedText,
          removeShadow: widget.removeShadow,
        );
        newPages.add(page);
      }

      final updatedPages = [..._doc.pages, ...newPages];
      _updateDoc(_doc.copyWith(pages: updatedPages));
      if (mounted) {
        setState(() {
          _isBusy = false;
          _currentIndex = updatedPages.length - 1;
        });
        _pageController.animateToPage(
          _currentIndex,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('เพิ่มหน้าไม่สำเร็จ: $e')),
      );
    }
  }

  Future<void> _editCurrentPage() async {
    if (_doc.pages.isEmpty) return;
    final page = _doc.pages[_currentIndex];
    final updated = await Navigator.of(context).push<ScanPage>(
      MaterialPageRoute(
        builder: (_) => DocumentEditorScreen(
          page: page,
          storageService: widget.storageService,
        ),
      ),
    );
    if (updated != null && mounted) {
      final pages = [..._doc.pages];
      pages[_currentIndex] = updated;
      _updateDoc(_doc.copyWith(pages: pages));
    }
  }

  Future<void> _runOcrCurrentPage() async {
    if (_doc.pages.isEmpty) return;
    final page = _doc.pages[_currentIndex];
    setState(() => _isBusy = true);
    try {
      final recognized = await OcrService.recognizeText(page.processedPath);
      if (!mounted) return;
      setState(() => _isBusy = false);
      final editedText = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => OcrResultScreen(
            initialText: recognized.isNotEmpty
                ? recognized
                : (page.ocrText ?? ''),
            documentTitle: _doc.title,
          ),
        ),
      );
      if (editedText != null && mounted) {
        final pages = [..._doc.pages];
        pages[_currentIndex] = page.copyWith(ocrText: editedText);
        _updateDoc(_doc.copyWith(pages: pages));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('OCR ไม่สำเร็จ: $e')),
      );
    }
  }

  Future<void> _deleteCurrentPage() async {
    if (_doc.pages.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('เอกสารต้องมีอย่างน้อย 1 หน้า')),
      );
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ลบหน้านี้?'),
        content: Text('ต้องการลบหน้าที่ ${_currentIndex + 1} ออกจากเอกสารหรือไม่?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ลบ'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final removed = _doc.pages[_currentIndex];
    await widget.storageService.deletePageFiles(removed);
    final remaining = [..._doc.pages]..removeAt(_currentIndex);
    final nextIdx = _currentIndex.clamp(0, remaining.length - 1);
    _updateDoc(_doc.copyWith(pages: remaining));
    if (mounted) {
      setState(() => _currentIndex = nextIdx);
      _pageController.jumpToPage(nextIdx);
    }
  }

  Future<void> _showExportPdfSheet() async {
    PdfPageMode pageMode = PdfPageMode.a4;
    bool showWatermark = false;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'ส่งออกเป็นไฟล์ PDF',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<PdfPageMode>(
                      segments: const [
                        ButtonSegment(
                          value: PdfPageMode.a4,
                          label: Text('ขนาดมาตรฐาน A4'),
                          icon: Icon(Icons.description_outlined),
                        ),
                        ButtonSegment(
                          value: PdfPageMode.fitToImage,
                          label: Text('เต็มขอบภาพ'),
                          icon: Icon(Icons.fit_screen_outlined),
                        ),
                      ],
                      selected: {pageMode},
                      onSelectionChanged: (s) =>
                          setSheetState(() => pageMode = s.first),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('ใส่ลายน้ำ bestcamscan'),
                      value: showWatermark,
                      onChanged: (v) => setSheetState(() => showWatermark = v),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              PdfService.previewAndPrintPdf(
                                _doc,
                                pageMode: pageMode,
                                showWatermark: showWatermark,
                              );
                            },
                            icon: const Icon(Icons.print_outlined),
                            label: const Text('ดูตัวอย่าง/พิมพ์'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              PdfService.sharePdf(
                                _doc,
                                pageMode: pageMode,
                                showWatermark: showWatermark,
                              );
                            },
                            icon: const Icon(Icons.share_rounded),
                            label: const Text('แชร์ PDF'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1120),
      appBar: AppBar(
        title: GestureDetector(
          onTap: _renameDocument,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  _doc.title,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.edit, size: 16),
            ],
          ),
        ),
        actions: [
          PopupMenuButton<String>(
            onSelected: (val) {
              if (val == 'scan') _addPages(fromCamera: true);
              if (val == 'gallery') _addPages(fromCamera: false);
              if (val == 'share_img') PdfService.shareImages(_doc);
              if (val == 'delete_page') _deleteCurrentPage();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'scan',
                child: Row(
                  children: [
                    Icon(Icons.camera_alt_outlined, size: 18),
                    SizedBox(width: 10),
                    Text('สแกนเพิ่มหน้า'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'gallery',
                child: Row(
                  children: [
                    Icon(Icons.add_photo_alternate_outlined, size: 18),
                    SizedBox(width: 10),
                    Text('เพิ่มรูปจากคลัง'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'share_img',
                child: Row(
                  children: [
                    Icon(Icons.image_outlined, size: 18),
                    SizedBox(width: 10),
                    Text('แชร์เป็นรูปภาพ JPG'),
                  ],
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                value: 'delete_page',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline,
                        size: 18, color: Color(0xFFF87171)),
                    SizedBox(width: 10),
                    Text('ลบหน้านี้',
                        style: TextStyle(color: Color(0xFFF87171))),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              // Page indicator
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF131C2E),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF243247)),
                  ),
                  child: Text(
                    'หน้า ${_currentIndex + 1} / ${_doc.pages.length}  •  ${_doc.pages[_currentIndex].filter.label}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFCBD5E1),
                    ),
                  ),
                ),
              ),

              // Main PageView
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _doc.pages.length,
                  onPageChanged: (i) => setState(() => _currentIndex = i),
                  itemBuilder: (context, index) {
                    final page = _doc.pages[index];
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF131C2E),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFF243247)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.4),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InteractiveViewer(
                          minScale: 0.8,
                          maxScale: 4.0,
                          child: Image.file(
                            File(page.processedPath),
                            key: ValueKey(page.processedPath),
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              // Thumbnail strip for quick page switching
              if (_doc.pages.length > 1)
                SizedBox(
                  height: 74,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    itemCount: _doc.pages.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final active = index == _currentIndex;
                      return GestureDetector(
                        onTap: () {
                          _pageController.animateToPage(
                            index,
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOut,
                          );
                        },
                        child: Container(
                          width: 48,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: active
                                  ? const Color(0xFF22D3AA)
                                  : const Color(0xFF243247),
                              width: active ? 2.5 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Image.file(
                            File(_doc.pages[index].processedPath),
                            fit: BoxFit.cover,
                            cacheWidth: 160,
                          ),
                        ),
                      );
                    },
                  ),
                ),

              // Bottom Action Bar
              SafeArea(
                top: false,
                child: Container(
                  decoration: const BoxDecoration(
                    color: Color(0xFF131C2E),
                    border: Border(
                      top: BorderSide(color: Color(0xFF243247)),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _DetailAction(
                        icon: Icons.auto_fix_high_rounded,
                        label: 'แต่งภาพ',
                        color: const Color(0xFF22D3AA),
                        onTap: _editCurrentPage,
                      ),
                      _DetailAction(
                        icon: Icons.add_a_photo_outlined,
                        label: 'เพิ่มหน้า',
                        onTap: () => _addPages(fromCamera: true),
                      ),
                      _DetailAction(
                        icon: Icons.text_fields_rounded,
                        label: 'แปลง OCR',
                        onTap: _runOcrCurrentPage,
                      ),
                      _DetailAction(
                        icon: Icons.picture_as_pdf_rounded,
                        label: 'ส่งออก PDF',
                        color: const Color(0xFFF87171),
                        onTap: _showExportPdfSheet,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_isBusy)
            Container(
              color: Colors.black.withValues(alpha: 0.45),
              child: const Center(
                child: CircularProgressIndicator(color: Color(0xFF22D3AA)),
              ),
            ),
        ],
      ),
    );
  }
}

class _DetailAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _DetailAction({
    required this.icon,
    required this.label,
    this.color = const Color(0xFFE2E8F0),
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
