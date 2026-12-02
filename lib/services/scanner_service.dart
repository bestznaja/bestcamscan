import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:image_picker/image_picker.dart';

class ScannerService {
  static final ImagePicker _picker = ImagePicker();

  /// Launches the native document scanner:
  /// - Android: Google ML Kit Document Scanner (auto edge detection, perspective crop, multi-page)
  /// - iOS: Apple VisionKit VNDocumentCameraViewController
  static Future<List<String>> scanWithNativeCamera({int maxPages = 20}) async {
    try {
      final result = await CunningDocumentScanner.scanDocuments(
        noOfPages: maxPages,
        scannerSource: ScannerSource.cameraAndGallery,
      );
      if (result != null && result.images.isNotEmpty) {
        return result.images;
      }
      return const [];
    } catch (_) {
      // Fallback to standard camera capture if native scanner is unavailable (e.g. emulator)
      final photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 95,
      );
      if (photo != null) return [photo.path];
      return const [];
    }
  }

  /// Picks one or more images from the device photo library.
  static Future<List<String>> importFromGallery() async {
    final files = await _picker.pickMultiImage(imageQuality: 95);
    return files.map((f) => f.path).toList();
  }
}
