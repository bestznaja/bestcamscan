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
  late double _sharpness;
  late int _rotationQuarterTurns;
  late bool _autoStraighten;
  late bool _autoCrop;
  late bool _autoEdgeFill;
  late bool _enhanceFadedText;
  late bool _removeShadow;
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
    _sharpness = widget.page.sharpness;
    _rotationQuarterTurns = widget.page.rotationQuarterTurns;
    _autoStraighten = widget.page.autoStraighten;
    _autoCrop = widget.page.autoCrop;
    _autoEdgeFill = widget.page.autoEdgeFill;
    _enhanceFadedText = widget.page.enhanceFadedText;
    _removeShadow = widget.page.removeShadow;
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
        sharpness: _sharpness,
        rotationQuarterTurns: _rotationQuarterTurns,
        autoStraighten: _autoStraighten,
        autoCrop: _autoCrop,
        autoEdgeFill: _autoEdgeFill,
        enhanceFadedText: _enhanceFadedText,
        removeShadow: _removeShadow,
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
        ),
      ),
    );
    if (croppedPath != null && mounted) {
      _workingOriginalPath = croppedPath;
      _autoCrop = false;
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

  void _toggleAutoCrop() {
    setState(() => _autoCrop = !_autoCrop);
    _reprocess();
  }

  void _toggleAutoEdgeFill() {
    setState(() => _autoEdgeFill = !_autoEdgeFill);
    _reprocess();
  }

  void _toggleEnhanceFadedText() {
    setState(() => _enhanceFadedText = !_enhanceFadedText);
    _reprocess();
  }

  void _toggleRemoveShadow() {
    setState(() => _removeShadow = !_removeShadow);
    _reprocess();
  }

  void _saveAndExit() {
    final updated = widget.page.copyWith(
      originalPath: _workingOriginalPath,
      processedPath: _previewPath,
      filter: _filter,
      brightness: _brightness,
      contrast: _contrast,
      sharpness: _sharpness,
      rotationQuarterTurns: _rotationQuarterTurns,
      autoStraighten: _autoStraighten,
      autoCrop: _autoCrop,
      autoEdgeFill: _autoEdgeFill,
      enhanceFadedText: _enhanceFadedText,
      removeShadow: _removeShadow,
    );
    Navigator.of(context).pop(updated);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1120),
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
                      color: const Color(0xFF0F172A).withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF243247)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Color(0xFF22D3AA),
                          ),
                        ),
                        SizedBox(width: 12),
                        Text(
                          'กำลังปรับแต่งภาพ...',
                          style: TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          // Fine-tune brightness, contrast, and sharpness sliders
          if (_showAdjustSliders)
            Container(
              color: const Color(0xFF131C2E),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  _AdjustSliderRow(
                    label: 'ความสว่าง',
                    value: _brightness,
                    min: -0.5,
                    max: 0.4,
                    onChanged: (v) => setState(() => _brightness = v),
                    onChangeEnd: (_) => _reprocess(),
                  ),
                  _AdjustSliderRow(
                    label: 'คอนทราสต์',
                    value: _contrast,
                    min: 0.6,
                    max: 1.9,
                    onChanged: (v) => setState(() => _contrast = v),
                    onChangeEnd: (_) => _reprocess(),
                  ),
                  _AdjustSliderRow(
                    label: 'ความคมชัด',
                    value: _sharpness,
                    min: 0.0,
                    max: 2.5,
                    onChanged: (v) => setState(() => _sharpness = v),
                    onChangeEnd: (_) => _reprocess(),
                  ),
                ],
              ),
            ),

          // 3 Clean Editing Modes: Magic Color, Original, Black & White
          Container(
            color: const Color(0xFF131C2E),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: ScanFilter.values.map((f) {
                final selected = f == _filter;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: GestureDetector(
                      onTap: _isProcessing
                          ? null
                          : () {
                              setState(() => _filter = f);
                              _reprocess();
                            },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        height: 70,
                        decoration: BoxDecoration(
                          color: selected
                              ? const Color(0xFF19B596).withValues(alpha: 0.22)
                              : const Color(0xFF0B1120),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? const Color(0xFF22D3AA)
                                : const Color(0xFF243247),
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _filterIcon(f),
                              color: selected
                                  ? const Color(0xFF22D3AA)
                                  : const Color(0xFF94A3B8),
                              size: 22,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              f.label,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected
                                    ? const Color(0xFF22D3AA)
                                    : const Color(0xFFCBD5E1),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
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
                  children: [
                    _BottomToolBtn(
                      icon: Icons.wb_sunny_rounded,
                      label: 'ลบเงาดำ',
                      active: _removeShadow,
                      onTap: _isProcessing ? null : _toggleRemoveShadow,
                    ),
                    _BottomToolBtn(
                      icon: Icons.crop_free_rounded,
                      label: 'ครอปอัตโนมัติ',
                      active: _autoCrop,
                      onTap: _isProcessing ? null : _toggleAutoCrop,
                    ),
                    _BottomToolBtn(
                      icon: Icons.font_download_rounded,
                      label: 'ซ่อมตัวอักษร',
                      active: _enhanceFadedText,
                      onTap: _isProcessing ? null : _toggleEnhanceFadedText,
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
                      label: 'ปรับแสง/คม',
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
      case ScanFilter.magicColor:
        return Icons.auto_awesome_rounded;
      case ScanFilter.original:
        return Icons.image_outlined;
      case ScanFilter.blackAndWhite:
        return Icons.contrast_rounded;
    }
  }
}

class _AdjustSliderRow extends StatelessWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  const _AdjustSliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.onChangeEnd,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 78,
          child: Text(
            label,
            style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: const Color(0xFF22D3AA),
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
      ],
    );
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
    final color = active ? const Color(0xFF22D3AA) : const Color(0xFFE2E8F0);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 21),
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
