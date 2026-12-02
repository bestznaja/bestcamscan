import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../models/scan_document.dart';

enum DocumentMenuAction { rename, moveFolder, exportPdf, share, delete }

class DocumentCard extends StatelessWidget {
  final ScanDocument document;
  final bool isGrid;
  final VoidCallback onTap;
  final ValueChanged<DocumentMenuAction> onMenuAction;

  const DocumentCard({
    super.key,
    required this.document,
    required this.isGrid,
    required this.onTap,
    required this.onMenuAction,
  });

  Widget _buildThumbnail({double? width, double? height}) {
    final firstPath =
        document.pages.isNotEmpty ? document.pages.first.processedPath : null;
    final hasFile = firstPath != null && File(firstPath).existsSync();

    return Stack(
      fit: StackFit.expand,
      children: [
        Container(
          color: const Color(0xFF1E293B),
          child: hasFile
              ? Image.file(
                  File(firstPath),
                  width: width,
                  height: height,
                  fit: BoxFit.cover,
                  cacheWidth: 400,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.description_outlined,
                    size: 36,
                    color: Color(0xFF64748B),
                  ),
                )
              : const Center(
                  child: Icon(
                    Icons.description_outlined,
                    size: 36,
                    color: Color(0xFF64748B),
                  ),
                ),
        ),
        Positioned(
          right: 6,
          bottom: 6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFF0B1120).withValues(alpha: 0.82),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color(0xFF22D3AA).withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.layers, size: 11, color: Color(0xFF22D3AA)),
                const SizedBox(width: 3),
                Text(
                  '${document.pages.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMenuButton() {
    return PopupMenuButton<DocumentMenuAction>(
      icon: const Icon(Icons.more_vert, size: 20, color: Color(0xFF94A3B8)),
      onSelected: onMenuAction,
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: DocumentMenuAction.rename,
          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 18),
              SizedBox(width: 10),
              Text('เปลี่ยนชื่อ'),
            ],
          ),
        ),
        PopupMenuItem(
          value: DocumentMenuAction.moveFolder,
          child: Row(
            children: [
              Icon(Icons.drive_file_move_outlined, size: 18),
              SizedBox(width: 10),
              Text('ย้ายโฟลเดอร์'),
            ],
          ),
        ),
        PopupMenuItem(
          value: DocumentMenuAction.exportPdf,
          child: Row(
            children: [
              Icon(Icons.picture_as_pdf_outlined,
                  size: 18, color: Color(0xFFF87171)),
              SizedBox(width: 10),
              Text('ส่งออกเป็น PDF'),
            ],
          ),
        ),
        PopupMenuItem(
          value: DocumentMenuAction.share,
          child: Row(
            children: [
              Icon(Icons.share_outlined, size: 18),
              SizedBox(width: 10),
              Text('แชร์เอกสาร'),
            ],
          ),
        ),
        PopupMenuDivider(),
        PopupMenuItem(
          value: DocumentMenuAction.delete,
          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 18, color: Color(0xFFF87171)),
              SizedBox(width: 10),
              Text('ลบเอกสาร', style: TextStyle(color: Color(0xFFF87171))),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('dd/MM/yyyy HH:mm').format(document.updatedAt);

    if (isGrid) {
      return Card(
        elevation: 0,
        color: const Color(0xFF131C2E),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF243247)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _buildThumbnail()),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 2, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            document.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                              color: Color(0xFFF1F5F9),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            dateStr,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _buildMenuButton(),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      color: const Color(0xFF131C2E),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF243247)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 64,
                  height: 84,
                  child: _buildThumbnail(width: 64, height: 84),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      document.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: Color(0xFFF1F5F9),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$dateStr  •  ${document.pages.length} หน้า',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                    if (document.tags.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        children: document.tags
                            .take(3)
                            .map(
                              (t) => Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF19B596)
                                      .withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  t,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: Color(0xFF22D3AA),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
              _buildMenuButton(),
            ],
          ),
        ),
      ),
    );
  }
}
