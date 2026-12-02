import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../models/scan_document.dart';
import '../services/image_processor_service.dart';
import '../services/storage_service.dart';
import 'perspective_crop_screen.dart';

class DocumentEditorScreen extends StatefulWidget {
  final ScanPage page;
  final StorageService storageService;

  const DocumentEditorScreen({
    super.key,
    required this.page,
    required this.storageService,
  });

  @override
  State<DocumentEditorScreen> createState() => _DocumentEditorScreenState();
}

class _DocumentEditorScreenState extends State<DocumentEditorScreen> {
  late String _workingOriginalPath;
  late String _previewPath;
  late ScanFilter _filter;
  late double _brightness;
  late double _contrast;
  late int _rotationQuarterTurns;
  late bool _autoStraighten;
  late bool _autoCropA4;
  late bool _autoEdgeFill;
  bool _isProcessing = false;
  bool _showAdjustSliders = false;
  int _imageVersion = 0;

  @override
  void initState() {
    super.initState();
    _workingOriginalPath = widget.page.originalPath;
    _previewPath = widget.page.processedPath;
    _filter = widget.page.filter;
    _brightness = widget.page.brightness;
    _contrast = widget.page.contrast;
    _rotationQuarterTurns = widget.page.rotationQuarterTurns;
    _autoStraighten = widget.page.autoStraighten;
    _autoCropA4 = widget.page.autoCropA4;
    _autoEdgeFill = widget.page.autoEdgeFill;
  }

  Future<void> _reprocess() async {
    setState(() => _isProcessing = true);
    try {
      final newOutPath =
          await widget.storageService.createOutputImagePath('edit');
      await ImageProcessorService.processPage(
        inputPath: _workingOriginalPath,
        outputPath: newOutPath,
        filter: _filter,
        brightness: _brightness,
        contrast: _contrast,
        rotationQuarterTurns: _rotationQuarterTurns,
        autoStraighten: _autoStraighten,
        autoCropA4: _autoCropA4,
        autoEdgeFill: _autoEdgeFill,
      );
      if (!mounted) return;
      setState(() {
        _previewPath = newOutPath;
        _imageVersion++;
        _isProcessing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ประมวลผลภาพไม่สำเร็จ: $e')),
      );
    }
  }

  Future<void> _openPerspectiveCrop() async {
    final croppedPath = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => PerspectiveCropScreen(
          imagePath: _workingOriginalPath,
          storageService: widget.storageService,
          initialForceA4: _autoCropA4,
        ),
      ),
    );
    if (croppedPath != null && mounted) {
      _workingOriginalPath = croppedPath;
      await _reprocess();
    }
  }

  void _rotate(int delta) {
    _rotationQuarterTurns = (_rotationQuarterTurns + delta) % 4;
    if (_rotationQuarterTurns < 0) _rotationQuarterTurns += 4;
    _reprocess();
  }

  void _toggleAutoStraighten() {
    setState(() => _autoStraighten = !_autoStraighten);
    _reprocess();
  }

  void _toggleAutoCropA4() {
    setState(() => _autoCropA4 = !_autoCropA4);
    _reprocess();
  }

  void _toggleAutoEdgeFill() {
    setState(() => _autoEdgeFill = !_autoEdgeFill);
    _reprocess();
  }

  void _saveAndExit() {
    final updated = widget.page.copyWith(
      originalPath: _workingOriginalPath,
      processedPath: _previewPath,
      filter: _filter,
      brightness: _brightness,
      contrast: _contrast,
      rotationQuarterTurns: _rotationQuarterTurns,
      autoStraighten: _autoStraighten,
      autoCropA4: _autoCropA4,
      autoEdgeFill: _autoEdgeFill,
    );
    Navigator.of(context).pop(updated);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        title: const Text('ปรับแต่งเอกสาร'),
        actions: [
          FilledButton(
            onPressed: _isProcessing ? null : _saveAndExit,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF19B596),
            ),
            child: const Text('บันทึก'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          // Main document preview
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.0,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Image.file(
                      File(_previewPath),
                      key: ValueKey('$_previewPath-$_imageVersion'),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                if (_isProcessing)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Color(0xFF19B596),
                          ),
                        ),
                        SizedBox(width: 12),
                        Text(
                          'กำลังปรับภาพ...',
                          style: TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          // Fine-tune brightness & contrast sliders
          if (_showAdjustSliders)
            Container(
              color: const Color(0xFF1E293B),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Column(
                children: [
                  Row(
                    children: [
                      const SizedBox(
                        width: 78,
                        child: Text(
                          'ความสว่าง',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: _brightness,
                          min: -0.4,
                          max: 0.4,
                          activeColor: const Color(0xFF19B596),
                          onChanged: (v) => setState(() => _brightness = v),
                          onChangeEnd: (_) => _reprocess(),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const SizedBox(
                        width: 78,
                        child: Text(
                          'คอนทราสต์',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: _contrast,
                          min: 0.6,
                          max: 1.8,
                          activeColor: const Color(0xFF19B596),
                          onChanged: (v) => setState(() => _contrast = v),
                          onChangeEnd: (_) => _reprocess(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

          // Filter selector strip (CamScanner style)
          Container(
            color: const Color(0xFF1E293B),
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: SizedBox(
              height: 76,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: ScanFilter.values.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final f = ScanFilter.values[index];
                  final selected = f == _filter;
                  return GestureDetector(
                    onTap: _isProcessing
                        ? null
                        : () {
                            setState(() => _filter = f);
                            _reprocess();
                          },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 82,
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xFF19B596).withValues(alpha: 0.22)
                            : const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected
                              ? const Color(0xFF19B596)
                              : Colors.white12,
                          width: selected ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _filterIcon(f),
                            color: selected
                                ? const Color(0xFF19B596)
                                : Colors.white70,
                            size: 22,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            f.label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: selected
                                  ? const Color(0xFF19B596)
                                  : Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          // Bottom transform toolbar
          SafeArea(
            top: false,
            child: Container(
              color: const Color(0xFF0F172A),
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _BottomToolBtn(
                      icon: Icons.crop_free_rounded,
                      label: 'จับขอบ A4',
                      active: _autoCropA4,
                      onTap: _isProcessing ? null : _toggleAutoCropA4,
                    ),
                    _BottomToolBtn(
                      icon: Icons.auto_fix_normal_rounded,
                      label: 'เติมขอบเต็ม',
                      active: _autoEdgeFill,
                      onTap: _isProcessing ? null : _toggleAutoEdgeFill,
                    ),
                    _BottomToolBtn(
                      icon: Icons.straighten_rounded,
                      label: 'จัดหน้าตรง',
                      active: _autoStraighten,
                      onTap: _isProcessing ? null : _toggleAutoStraighten,
                    ),
                    _BottomToolBtn(
                      icon: Icons.crop_rounded,
                      label: 'ตัดขอบเอง',
                      onTap: _isProcessing ? null : _openPerspectiveCrop,
                    ),
                    _BottomToolBtn(
                      icon: Icons.rotate_left_rounded,
                      label: 'หมุนซ้าย',
                      onTap: _isProcessing ? null : () => _rotate(-1),
                    ),
                    _BottomToolBtn(
                      icon: Icons.rotate_right_rounded,
                      label: 'หมุนขวา',
                      onTap: _isProcessing ? null : () => _rotate(1),
                    ),
                    _BottomToolBtn(
                      icon: Icons.tune_rounded,
                      label: 'ปรับแสง',
                      active: _showAdjustSliders,
                      onTap: () => setState(
                        () => _showAdjustSliders = !_showAdjustSliders,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _filterIcon(ScanFilter f) {
    switch (f) {
      case ScanFilter.original:
        return Icons.image_outlined;
      case ScanFilter.magicColor:
        return Icons.auto_fix_high_rounded;
      case ScanFilter.lighten:
        return Icons.wb_sunny_outlined;
      case ScanFilter.blackAndWhite:
        return Icons.contrast_rounded;
      case ScanFilter.grayscale:
        return Icons.filter_b_and_w_rounded;
    }
  }
}

class _BottomToolBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;

  const _BottomToolBtn({
    required this.icon,
    required this.label,
    this.active = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? const Color(0xFF19B596) : Colors.white;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(color: color, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
