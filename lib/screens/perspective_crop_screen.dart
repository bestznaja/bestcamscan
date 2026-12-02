import 'dart:io';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import '../services/image_processor_service.dart';
import '../services/storage_service.dart';

/// Interactive 4-corner Perspective Cropper (like CamScanner's corner adjustment screen).
class PerspectiveCropScreen extends StatefulWidget {
  final String imagePath;
  final StorageService storageService;
  final bool initialForceA4;

  const PerspectiveCropScreen({
    super.key,
    required this.imagePath,
    required this.storageService,
    this.initialForceA4 = true,
  });

  @override
  State<PerspectiveCropScreen> createState() => _PerspectiveCropScreenState();
}

class _PerspectiveCropScreenState extends State<PerspectiveCropScreen> {
  // Normalized corners [TL, TR, BR, BL] in 0..1 range
  List<Offset> _corners = [
    const Offset(0.08, 0.08),
    const Offset(0.92, 0.08),
    const Offset(0.92, 0.92),
    const Offset(0.08, 0.92),
  ];

  Size? _imageSize;
  int? _activeHandle;
  bool _isProcessing = false;
  late bool _forceA4;

  @override
  void initState() {
    super.initState();
    _forceA4 = widget.initialForceA4;
    _loadImageDimensions();
    _autoDetectCorners();
  }

  Future<void> _autoDetectCorners() async {
    try {
      final detected =
          await ImageProcessorService.detectDocumentCorners(widget.imagePath);
      if (!mounted || detected.length != 4) return;
      setState(() => _corners = detected);
    } catch (_) {}
  }

  Future<void> _loadImageDimensions() async {
    final bytes = await File(widget.imagePath).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    if (!mounted) return;
    setState(() {
      _imageSize = Size(
        frame.image.width.toDouble(),
        frame.image.height.toDouble(),
      );
    });
  }

  void _selectFullPage() {
    setState(() {
      _corners = [
        const Offset(0.0, 0.0),
        const Offset(1.0, 0.0),
        const Offset(1.0, 1.0),
        const Offset(0.0, 1.0),
      ];
    });
  }

  Future<void> _applyCrop() async {
    setState(() => _isProcessing = true);
    try {
      final outPath =
          await widget.storageService.createOutputImagePath('cropped');
      final resultPath = await ImageProcessorService.applyPerspectiveCrop(
        inputPath: widget.imagePath,
        outputPath: outPath,
        normalizedCorners: _corners,
        forceA4: _forceA4,
      );
      if (!mounted) return;
      Navigator.of(context).pop(resultPath);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ไม่สามารถตัดขอบเอกสารได้: $e')),
      );
      setState(() => _isProcessing = false);
    }
  }

  Rect _computeFittedRect(Size containerSize) {
    final imgSize = _imageSize;
    if (imgSize == null) {
      return Offset.zero & containerSize;
    }
    final fitted = applyBoxFit(BoxFit.contain, imgSize, containerSize);
    final dest = fitted.destination;
    final dx = (containerSize.width - dest.width) / 2;
    final dy = (containerSize.height - dest.height) / 2;
    return Rect.fromLTWH(dx, dy, dest.width, dest.height);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        title: const Text('ปรับมุมและตัดขอบเอกสาร'),
        actions: [
          TextButton.icon(
            onPressed: _isProcessing
                ? null
                : () => setState(() => _forceA4 = !_forceA4),
            icon: Icon(
              _forceA4 ? Icons.check_box : Icons.check_box_outline_blank,
              size: 18,
              color: _forceA4 ? const Color(0xFF19B596) : Colors.white60,
            ),
            label: Text(
              'A4',
              style: TextStyle(
                color: _forceA4 ? const Color(0xFF19B596) : Colors.white60,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(
            onPressed: _isProcessing ? null : _selectFullPage,
            child: const Text(
              'เต็มหน้า',
              style: TextStyle(color: Color(0xFF19B596)),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text(
              'ลากจุดมุมทั้ง 4 ด้านให้ตรงกับขอบกระดาษเพื่อดัดมุมเอกสารอัตโนมัติ',
              style: TextStyle(color: Colors.white70, fontSize: 12.5),
              textAlign: TextAlign.center,
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final containerSize = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  final imgRect = _computeFittedRect(containerSize);

                  Offset toScreen(Offset norm) => Offset(
                        imgRect.left + norm.dx * imgRect.width,
                        imgRect.top + norm.dy * imgRect.height,
                      );

                  Offset toNorm(Offset screen) => Offset(
                        ((screen.dx - imgRect.left) / imgRect.width)
                            .clamp(0.0, 1.0),
                        ((screen.dy - imgRect.top) / imgRect.height)
                            .clamp(0.0, 1.0),
                      );

                  final screenCorners = _corners.map(toScreen).toList();

                  return GestureDetector(
                    onPanStart: (details) {
                      final pos = details.localPosition;
                      int? nearest;
                      double bestDist = 48.0;
                      for (int i = 0; i < 4; i++) {
                        final d = (screenCorners[i] - pos).distance;
                        if (d < bestDist) {
                          bestDist = d;
                          nearest = i;
                        }
                      }
                      setState(() => _activeHandle = nearest);
                    },
                    onPanUpdate: (details) {
                      if (_activeHandle == null) return;
                      setState(() {
                        _corners[_activeHandle!] = toNorm(details.localPosition);
                      });
                    },
                    onPanEnd: (_) => setState(() => _activeHandle = null),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.file(
                          File(widget.imagePath),
                          fit: BoxFit.contain,
                        ),
                        CustomPaint(
                          painter: _QuadOverlayPainter(
                            corners: screenCorners,
                            activeIndex: _activeHandle,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              color: const Color(0xFF1E293B),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _isProcessing ? null : _autoDetectCorners,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white30),
                    ),
                    icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                    label: const Text('จับขอบอัตโนมัติ'),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: _isProcessing ? null : _applyCrop,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF19B596),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                    ),
                    icon: _isProcessing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_rounded),
                    label: Text(_isProcessing ? 'กำลังดัดมุม...' : 'ยืนยันตัดขอบ'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuadOverlayPainter extends CustomPainter {
  final List<Offset> corners;
  final int? activeIndex;

  const _QuadOverlayPainter({
    required this.corners,
    required this.activeIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (corners.length != 4) return;

    final quadPath = Path()
      ..moveTo(corners[0].dx, corners[0].dy)
      ..lineTo(corners[1].dx, corners[1].dy)
      ..lineTo(corners[2].dx, corners[2].dy)
      ..lineTo(corners[3].dx, corners[3].dy)
      ..close();

    // Darken region outside the selected quad
    final fullPath = Path()..addRect(Offset.zero & size);
    final maskPath = Path.combine(PathOperation.difference, fullPath, quadPath);
    canvas.drawPath(
      maskPath,
      Paint()..color = Colors.black.withValues(alpha: 0.45),
    );

    // Emerald border lines
    final borderPaint = Paint()
      ..color = const Color(0xFF19B596)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6;
    canvas.drawPath(quadPath, borderPaint);

    // Draw corner handles
    for (int i = 0; i < 4; i++) {
      final isSelected = activeIndex == i;
      final radius = isSelected ? 15.0 : 12.0;

      canvas.drawCircle(
        corners[i],
        radius,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        corners[i],
        radius,
        Paint()
          ..color = const Color(0xFF19B596)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _QuadOverlayPainter oldDelegate) {
    return oldDelegate.corners != corners ||
        oldDelegate.activeIndex != activeIndex;
  }
}
