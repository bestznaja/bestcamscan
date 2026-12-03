import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../constants/app_info.dart';
import '../models/scan_document.dart';
import '../services/ocr_service.dart';
import '../services/pdf_service.dart';
import '../services/scanner_service.dart';
import '../services/storage_service.dart';
import '../widgets/document_card.dart';
import '../widgets/quick_tool_bar.dart';
import 'document_detail_screen.dart';
import 'ocr_result_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _uuid = Uuid();
  final _storage = StorageService();
  final _searchController = TextEditingController();

  List<ScanDocument> _documents = [];
  List<ScanFolder> _folders = ScanFolder.defaultFolders();
  String _selectedFolderId = 'all';
  String _searchQuery = '';
  bool _isGridView = false;
  bool _autoCrop = true;
  bool _autoEdgeFill = true;
  bool _enhanceFadedText = true;
  bool _removeShadow = true;
  bool _isLoading = true;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final meta = await _storage.loadMetadata();
    if (!mounted) return;
    setState(() {
      _documents = meta.documents;
      _folders = meta.folders;
      _autoCrop = meta.autoCropEnabled;
      _autoEdgeFill = meta.autoEdgeFillEnabled;
      _enhanceFadedText = meta.enhanceFadedTextEnabled;
      _removeShadow = meta.removeShadowEnabled;
      _isLoading = false;
    });
  }

  Future<void> _persist() async {
    await _storage.saveMetadata(
      AppMetadata(
        documents: _documents,
        folders: _folders,
        autoCropEnabled: _autoCrop,
        autoEdgeFillEnabled: _autoEdgeFill,
        enhanceFadedTextEnabled: _enhanceFadedText,
        removeShadowEnabled: _removeShadow,
      ),
    );
  }

  void _toggleAutoCrop(bool value) {
    setState(() => _autoCrop = value);
    _persist();
  }

  void _toggleAutoEdgeFill(bool value) {
    setState(() => _autoEdgeFill = value);
    _persist();
  }

  void _toggleEnhanceFadedText(bool value) {
    setState(() => _enhanceFadedText = value);
    _persist();
  }

  void _toggleRemoveShadow(bool value) {
    setState(() => _removeShadow = value);
    _persist();
  }

  void _showAboutDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF19B596), Color(0xFF0D9488)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.document_scanner_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  AppInfo.appName,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: Color(0xFFF8FAFC),
                  ),
                ),
                Text(
                  'เวอร์ชัน ${AppInfo.fullVersion}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF94A3B8),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF19B596).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF22D3AA).withValues(alpha: 0.28),
                ),
              ),
              child: const Row(
                children: [
                  Icon(Icons.person_rounded,
                      color: Color(0xFF22D3AA), size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ผู้พัฒนา: ${AppInfo.developerName}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: Color(0xFFF8FAFC),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'ความสามารถระดับ Pro:',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: Color(0xFFE2E8F0),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              '• ลบเงาดำอัตโนมัติ (เงามือ/เงามือถือ/แสงไม่เท่ากัน) โดยไม่ลบตัวหนังสือ\n'
              '• โหมดแต่งภาพ 3 แบบชัดเจน: Magic Color (สีสด), ต้นฉบับ, ขาว-ดำ (คมเข้ม)\n'
              '• ครอปขอบเอกสารอัตโนมัติตามแนวปกติ (เปิด/ปิดได้)\n'
              '• เพิ่มความคมชัดตัวหนังสือที่จาง พร้อมพื้นกระดาษขาวสะอาดเหมือน A4\n'
              '• เติมขอบเต็ม จัดหน้าตรง ส่งออก PDF และแปลง OCR',
              style: TextStyle(
                fontSize: 12.5,
                color: Color(0xFF94A3B8),
                height: 1.55,
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ปิด'),
          ),
        ],
      ),
    );
  }

  List<ScanDocument> get _filteredDocuments {
    final q = _searchQuery.trim().toLowerCase();
    return _documents.where((doc) {
      final matchesFolder =
          _selectedFolderId == 'all' || doc.folderId == _selectedFolderId;
      if (!matchesFolder) return false;
      if (q.isEmpty) return true;
      final inTitle = doc.title.toLowerCase().contains(q);
      final inTags = doc.tags.any((t) => t.toLowerCase().contains(q));
      return inTitle || inTags;
    }).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  Future<void> _scanNewDocument({required bool fromCamera}) async {
    setState(() => _isBusy = true);
    try {
      final paths = fromCamera
          ? await ScannerService.scanWithNativeCamera()
          : await ScannerService.importFromGallery();

      if (paths.isEmpty) {
        if (mounted) setState(() => _isBusy = false);
        return;
      }

      final pages = <ScanPage>[];
      for (final path in paths) {
        final page = await _storage.importPageFromFile(
          path,
          autoCrop: _autoCrop,
          autoEdgeFill: _autoEdgeFill,
          enhanceFadedText: _enhanceFadedText,
          removeShadow: _removeShadow,
        );
        pages.add(page);
      }

      final now = DateTime.now();
      final title = 'bestcamscan ${DateFormat('dd-MM-yyyy HH.mm').format(now)}';
      final newDoc = ScanDocument(
        id: _uuid.v4(),
        title: title,
        folderId: _selectedFolderId == 'all' ? 'important' : _selectedFolderId,
        pages: pages,
        createdAt: now,
        updatedAt: now,
      );

      setState(() {
        _documents = [newDoc, ..._documents];
        _isBusy = false;
      });
      await _persist();

      if (mounted) {
        _openDocument(newDoc);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ไม่สามารถสแกนเอกสารได้: $e')),
      );
    }
  }

  Future<void> _createDemoDocument() async {
    setState(() => _isBusy = true);
    try {
      final demo = await _storage.createDemoDocument();
      setState(() {
        _documents = [demo, ..._documents];
        _isBusy = false;
      });
      await _persist();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('สร้างเอกสารตัวอย่าง 2 หน้าเรียบร้อย')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('สร้างตัวอย่างไม่สำเร็จ: $e')),
      );
    }
  }

  void _openDocument(ScanDocument doc) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DocumentDetailScreen(
          document: doc,
          storageService: _storage,
          autoCrop: _autoCrop,
          autoEdgeFill: _autoEdgeFill,
          enhanceFadedText: _enhanceFadedText,
          removeShadow: _removeShadow,
          onDocumentUpdated: (updated) {
            setState(() {
              _documents = _documents
                  .map((d) => d.id == updated.id ? updated : d)
                  .toList();
            });
            _persist();
          },
        ),
      ),
    );
  }

  Future<void> _quickExportLatestPdf() async {
    final list = _filteredDocuments;
    if (list.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ยังไม่มีเอกสารสำหรับส่งออก PDF')),
      );
      return;
    }
    await PdfService.sharePdf(list.first);
  }

  Future<void> _quickOcrScan() async {
    setState(() => _isBusy = true);
    try {
      final paths = await ScannerService.importFromGallery();
      if (paths.isEmpty) {
        if (mounted) setState(() => _isBusy = false);
        return;
      }
      final text = await OcrService.recognizeText(paths.first);
      if (!mounted) return;
      setState(() => _isBusy = false);
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => OcrResultScreen(
            initialText: text,
            documentTitle: 'Quick OCR',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('OCR ไม่สำเร็จ: $e')),
      );
    }
  }

  Future<void> _createFolder() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('สร้างโฟลเดอร์ใหม่'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'เช่น ภาษี, สัญญา, เรียน'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('สร้าง'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;

    final folder = ScanFolder(id: _uuid.v4(), name: name);
    setState(() {
      _folders = [..._folders, folder];
      _selectedFolderId = folder.id;
    });
    await _persist();
  }

  Future<void> _handleDocumentAction(
    ScanDocument doc,
    DocumentMenuAction action,
  ) async {
    switch (action) {
      case DocumentMenuAction.rename:
        final controller = TextEditingController(text: doc.title);
        final newTitle = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('เปลี่ยนชื่อเอกสาร'),
            content: TextField(controller: controller, autofocus: true),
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
        if (newTitle != null && newTitle.isNotEmpty) {
          setState(() {
            _documents = _documents
                .map(
                  (d) => d.id == doc.id
                      ? d.copyWith(title: newTitle, updatedAt: DateTime.now())
                      : d,
                )
                .toList();
          });
          await _persist();
        }
        break;

      case DocumentMenuAction.moveFolder:
        final selectable = _folders.where((f) => f.id != 'all').toList();
        final targetId = await showModalBottomSheet<String>(
          context: context,
          showDragHandle: true,
          builder: (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ListTile(
                  title: Text(
                    'เลือกโฟลเดอร์ปลายทาง',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                ...selectable.map(
                  (f) => ListTile(
                    leading: const Icon(Icons.folder_outlined),
                    title: Text(f.name),
                    trailing: doc.folderId == f.id
                        ? const Icon(Icons.check, color: Color(0xFF22D3AA))
                        : null,
                    onTap: () => Navigator.pop(ctx, f.id),
                  ),
                ),
              ],
            ),
          ),
        );
        if (targetId != null) {
          setState(() {
            _documents = _documents
                .map(
                  (d) => d.id == doc.id
                      ? d.copyWith(folderId: targetId, updatedAt: DateTime.now())
                      : d,
                )
                .toList();
          });
          await _persist();
        }
        break;

      case DocumentMenuAction.exportPdf:
        await PdfService.previewAndPrintPdf(doc);
        break;

      case DocumentMenuAction.share:
        await PdfService.sharePdf(doc);
        break;

      case DocumentMenuAction.delete:
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('ลบเอกสาร?'),
            content: Text('ต้องการลบ "${doc.title}" ถาวรหรือไม่?'),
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
        if (ok == true) {
          await _storage.deleteDocumentFiles(doc);
          setState(() {
            _documents = _documents.where((d) => d.id != doc.id).toList();
          });
          await _persist();
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleDocs = _filteredDocuments;

    return Scaffold(
      backgroundColor: const Color(0xFF0B1120),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        surfaceTintColor: Colors.transparent,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF22D3AA), Color(0xFF0D9488)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF19B596).withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(
                Icons.document_scanner_rounded,
                color: Colors.white,
                size: 19,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              AppInfo.appName,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 19,
                color: Color(0xFFF8FAFC),
                letterSpacing: 0.2,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF19B596).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: const Color(0xFF22D3AA).withValues(alpha: 0.35),
                ),
              ),
              child: const Text(
                'HD',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF22D3AA),
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _isGridView ? 'มุมมองรายการ' : 'มุมมองตาราง',
            icon: Icon(
              _isGridView ? Icons.view_list_rounded : Icons.grid_view_rounded,
              color: const Color(0xFFCBD5E1),
            ),
            onPressed: () => setState(() => _isGridView = !_isGridView),
          ),
          IconButton(
            tooltip: 'สร้างเอกสารตัวอย่าง',
            icon: const Icon(
              Icons.auto_awesome_outlined,
              color: Color(0xFFCBD5E1),
            ),
            onPressed: _isBusy ? null : _createDemoDocument,
          ),
          IconButton(
            tooltip: 'เกี่ยวกับแอป',
            icon: const Icon(
              Icons.info_outline_rounded,
              color: Color(0xFFCBD5E1),
            ),
            onPressed: _showAboutDialog,
          ),
        ],
      ),
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              // Search bar
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: const TextStyle(color: Color(0xFFF1F5F9)),
                    decoration: InputDecoration(
                      hintText: 'ค้นหาเอกสาร หรือแท็ก...',
                      hintStyle: const TextStyle(color: Color(0xFF64748B)),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: Color(0xFF94A3B8),
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close,
                                  size: 18, color: Color(0xFF94A3B8)),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: const Color(0xFF131C2E),
                      contentPadding: const EdgeInsets.symmetric(vertical: 0),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFF243247)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFF243247)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFF22D3AA)),
                      ),
                    ),
                  ),
                ),
              ),

              // Quick tool bar (Dark Pro CamScanner style)
              SliverToBoxAdapter(
                child: QuickToolBar(
                  onSmartScan: () => _scanNewDocument(fromCamera: true),
                  onImportGallery: () => _scanNewDocument(fromCamera: false),
                  onQuickPdf: _quickExportLatestPdf,
                  onQuickOcr: _quickOcrScan,
                ),
              ),

              // Smart Scan Settings Panel (Auto Crop + Restore Faded Text + Edge Fill)
              SliverToBoxAdapter(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF131C2E),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF243247)),
                  ),
                  child: Column(
                    children: [
                      _ProToggleTile(
                        icon: Icons.wb_sunny_rounded,
                        title: 'ลบเงาดำอัตโนมัติ (Remove Shadow)',
                        subtitle: _removeShadow
                            ? 'เปิด: ลบเงามือ เงามือถือ และเงาพับกระดาษโดยไม่ลบตัวหนังสือ'
                            : 'ปิด: คงแสงเงาตามภาพถ่ายเดิม',
                        value: _removeShadow,
                        onChanged: _toggleRemoveShadow,
                      ),
                      const Divider(
                        height: 1,
                        indent: 14,
                        endIndent: 14,
                        color: Color(0xFF243247),
                      ),
                      _ProToggleTile(
                        icon: Icons.crop_free_rounded,
                        title: 'ครอปอัตโนมัติ (Auto Crop)',
                        subtitle: _autoCrop
                            ? 'เปิด: จับขอบและครอปเอกสารอัตโนมัติตามขนาดจริง'
                            : 'ปิด: คงภาพเต็มเฟรมเดิมโดยไม่ครอปอัตโนมัติ',
                        value: _autoCrop,
                        onChanged: _toggleAutoCrop,
                      ),
                      const Divider(
                        height: 1,
                        indent: 14,
                        endIndent: 14,
                        color: Color(0xFF243247),
                      ),
                      _ProToggleTile(
                        icon: Icons.font_download_rounded,
                        title: 'เพิ่มความชัดตัวหนังสือที่จาง',
                        subtitle: _enhanceFadedText
                            ? 'เปิด: เพิ่มความคมเข้มตัวอักษรที่ไม่ชัดโดยไม่ลบเส้น'
                            : 'ปิด: ไม่ปรับเสริมความเข้มตัวอักษรเพิ่มเติม',
                        value: _enhanceFadedText,
                        onChanged: _toggleEnhanceFadedText,
                      ),
                      const Divider(
                        height: 1,
                        indent: 14,
                        endIndent: 14,
                        color: Color(0xFF243247),
                      ),
                      _ProToggleTile(
                        icon: Icons.auto_fix_normal_rounded,
                        title: 'เติมขอบเต็มอัตโนมัติ',
                        subtitle: _autoEdgeFill
                            ? 'เปิด: เติมมุมแหว่งและล้างขอบโต๊ะรอบกระดาษ'
                            : 'ปิด: ไม่เติมขอบกระดาษอัตโนมัติ',
                        value: _autoEdgeFill,
                        onChanged: _toggleAutoEdgeFill,
                      ),
                    ],
                  ),
                ),
              ),

              // Folder chips
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      ..._folders.map((folder) {
                        final selected = folder.id == _selectedFolderId;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(folder.name),
                            selected: selected,
                            selectedColor: const Color(0xFF19B596)
                                .withValues(alpha: 0.22),
                            backgroundColor: const Color(0xFF131C2E),
                            side: BorderSide(
                              color: selected
                                  ? const Color(0xFF22D3AA)
                                  : const Color(0xFF243247),
                            ),
                            labelStyle: TextStyle(
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: selected
                                  ? const Color(0xFF22D3AA)
                                  : const Color(0xFF94A3B8),
                            ),
                            onSelected: (_) =>
                                setState(() => _selectedFolderId = folder.id),
                          ),
                        );
                      }),
                      ActionChip(
                        backgroundColor: const Color(0xFF131C2E),
                        side: const BorderSide(color: Color(0xFF243247)),
                        avatar: const Icon(
                          Icons.create_new_folder_outlined,
                          size: 16,
                          color: Color(0xFF94A3B8),
                        ),
                        label: const Text(
                          'โฟลเดอร์ใหม่',
                          style: TextStyle(color: Color(0xFFCBD5E1)),
                        ),
                        onPressed: _createFolder,
                      ),
                    ],
                  ),
                ),
              ),

              // Section header
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Row(
                    children: [
                      Text(
                        'เอกสารล่าสุด (${visibleDocs.length})',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: Color(0xFFF1F5F9),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Content
              if (_isLoading)
                const SliverFillRemaining(
                  child: Center(
                    child: CircularProgressIndicator(color: Color(0xFF22D3AA)),
                  ),
                )
              else if (visibleDocs.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyState(
                    onScan: () => _scanNewDocument(fromCamera: true),
                    onDemo: _createDemoDocument,
                  ),
                )
              else if (_isGridView)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.72,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final doc = visibleDocs[index];
                        return DocumentCard(
                          document: doc,
                          isGrid: true,
                          onTap: () => _openDocument(doc),
                          onMenuAction: (action) =>
                              _handleDocumentAction(doc, action),
                        );
                      },
                      childCount: visibleDocs.length,
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 20),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final doc = visibleDocs[index];
                        return DocumentCard(
                          document: doc,
                          isGrid: false,
                          onTap: () => _openDocument(doc),
                          onMenuAction: (action) =>
                              _handleDocumentAction(doc, action),
                        );
                      },
                      childCount: visibleDocs.length,
                    ),
                  ),
                ),

              // Version & Developer Footer
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  child: GestureDetector(
                    onTap: _showAboutDialog,
                    child: const Text(
                      '${AppInfo.appName} v${AppInfo.version}  •  พัฒนาโดย ${AppInfo.developerName}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_isBusy)
            Container(
              color: Colors.black.withValues(alpha: 0.5),
              child: const Center(
                child: CircularProgressIndicator(color: Color(0xFF22D3AA)),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isBusy ? null : () => _scanNewDocument(fromCamera: true),
        backgroundColor: const Color(0xFF19B596),
        foregroundColor: Colors.white,
        elevation: 6,
        icon: const Icon(Icons.camera_alt_rounded, size: 24),
        label: const Text(
          'สแกนเลย',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
    );
  }
}

class _ProToggleTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ProToggleTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: value
                  ? const Color(0xFF19B596).withValues(alpha: 0.16)
                  : const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              icon,
              size: 19,
              color: value ? const Color(0xFF22D3AA) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: Color(0xFFF1F5F9),
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onScan;
  final VoidCallback onDemo;

  const _EmptyState({
    required this.onScan,
    required this.onDemo,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: const Color(0xFF19B596).withValues(alpha: 0.14),
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFF22D3AA).withValues(alpha: 0.3),
                ),
              ),
              child: const Icon(
                Icons.document_scanner_outlined,
                size: 42,
                color: Color(0xFF22D3AA),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'ยังไม่มีเอกสารในคลัง',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: Color(0xFFF1F5F9),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'กดปุ่มกล้องด้านล่างเพื่อเริ่มสแกนเอกสาร\nหรือสร้างเอกสารตัวอย่างเพื่อลองใช้งานทันที',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: Color(0xFF94A3B8),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: onScan,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF19B596),
                  ),
                  icon: const Icon(Icons.camera_alt_rounded, size: 18),
                  label: const Text('สแกนเอกสารแรก'),
                ),
                OutlinedButton.icon(
                  onPressed: onDemo,
                  icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                  label: const Text('สร้างเอกสารตัวอย่าง'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
