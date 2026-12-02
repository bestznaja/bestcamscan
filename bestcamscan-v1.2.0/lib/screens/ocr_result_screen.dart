import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

class OcrResultScreen extends StatefulWidget {
  final String initialText;
  final String documentTitle;

  const OcrResultScreen({
    super.key,
    required this.initialText,
    required this.documentTitle,
  });

  @override
  State<OcrResultScreen> createState() => _OcrResultScreenState();
}

class _OcrResultScreenState extends State<OcrResultScreen> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _copyText() async {
    await Clipboard.setData(ClipboardData(text: _controller.text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('คัดลอกข้อความเรียบร้อยแล้ว')),
    );
  }

  Future<void> _shareText() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject: 'OCR: ${widget.documentTitle}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ผลลัพธ์ OCR ข้อความ'),
        actions: [
          IconButton(
            tooltip: 'คัดลอกทั้งหมด',
            icon: const Icon(Icons.copy_rounded),
            onPressed: _copyText,
          ),
          IconButton(
            tooltip: 'แชร์ข้อความ',
            icon: const Icon(Icons.share_rounded),
            onPressed: _shareText,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF19B596).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF22D3AA).withValues(alpha: 0.25),
                ),
              ),
              child: const Row(
                children: [
                  Icon(Icons.auto_awesome, color: Color(0xFF22D3AA), size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'คุณสามารถแก้ไขข้อความด้านล่างก่อนคัดลอกหรือบันทึกได้',
                      style:
                          TextStyle(fontSize: 12.5, color: Color(0xFFE2E8F0)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TextField(
                controller: _controller,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                decoration: InputDecoration(
                  hintText: 'ไม่พบข้อความในภาพ...',
                  hintStyle: const TextStyle(color: Color(0xFF64748B)),
                  filled: true,
                  fillColor: const Color(0xFF131C2E),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFF243247)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFF243247)),
                  ),
                ),
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.5,
                  color: Color(0xFFF1F5F9),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _copyText,
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('คัดลอก'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () =>
                        Navigator.of(context).pop(_controller.text.trim()),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('บันทึกข้อความ'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
