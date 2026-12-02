import 'package:material_ui/material_ui.dart';

class QuickToolBar extends StatelessWidget {
  final VoidCallback onSmartScan;
  final VoidCallback onImportGallery;
  final VoidCallback onQuickPdf;
  final VoidCallback onQuickOcr;

  const QuickToolBar({
    super.key,
    required this.onSmartScan,
    required this.onImportGallery,
    required this.onQuickPdf,
    required this.onQuickOcr,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF131C2E),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF243247)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _ToolItem(
            icon: Icons.document_scanner_rounded,
            label: 'สแกนเอกสาร',
            color: const Color(0xFF22D3AA),
            onTap: onSmartScan,
          ),
          _ToolItem(
            icon: Icons.photo_library_rounded,
            label: 'นำเข้ารูปภาพ',
            color: const Color(0xFF60A5FA),
            onTap: onImportGallery,
          ),
          _ToolItem(
            icon: Icons.picture_as_pdf_rounded,
            label: 'ส่งออก PDF',
            color: const Color(0xFFF87171),
            onTap: onQuickPdf,
          ),
          _ToolItem(
            icon: Icons.text_fields_rounded,
            label: 'แปลง OCR',
            color: const Color(0xFFA78BFA),
            onTap: onQuickOcr,
          ),
        ],
      ),
    );
  }
}

class _ToolItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ToolItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: color.withValues(alpha: 0.25)),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 7),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFFE2E8F0),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
