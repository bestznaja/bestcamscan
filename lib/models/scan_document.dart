import 'dart:convert';

enum ScanFilter {
  magicColor,
  original,
  blackAndWhite,
}

extension ScanFilterExtension on ScanFilter {
  String get label {
    switch (this) {
      case ScanFilter.magicColor:
        return 'Magic Color';
      case ScanFilter.original:
        return 'ต้นฉบับ';
      case ScanFilter.blackAndWhite:
        return 'ขาว-ดำ';
    }
  }
}

class ScanPage {
  final String id;
  final String originalPath;
  final String processedPath;
  final ScanFilter filter;
  final double brightness; // -0.5 to 0.4
  final double contrast; // 0.5 to 2.0
  final double sharpness; // 0.0 to 2.5
  final int rotationQuarterTurns; // 0, 1, 2, 3
  final bool autoStraighten;
  final bool autoCrop;
  final bool autoEdgeFill;
  final bool enhanceFadedText;
  final bool removeShadow;
  final String? ocrText;
  final DateTime createdAt;

  const ScanPage({
    required this.id,
    required this.originalPath,
    required this.processedPath,
    this.filter = ScanFilter.magicColor,
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.sharpness = 1.2,
    this.rotationQuarterTurns = 0,
    this.autoStraighten = true,
    this.autoCrop = true,
    this.autoEdgeFill = true,
    this.enhanceFadedText = true,
    this.removeShadow = true,
    this.ocrText,
    required this.createdAt,
  });

  ScanPage copyWith({
    String? id,
    String? originalPath,
    String? processedPath,
    ScanFilter? filter,
    double? brightness,
    double? contrast,
    double? sharpness,
    int? rotationQuarterTurns,
    bool? autoStraighten,
    bool? autoCrop,
    bool? autoEdgeFill,
    bool? enhanceFadedText,
    bool? removeShadow,
    String? ocrText,
    DateTime? createdAt,
  }) {
    return ScanPage(
      id: id ?? this.id,
      originalPath: originalPath ?? this.originalPath,
      processedPath: processedPath ?? this.processedPath,
      filter: filter ?? this.filter,
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      sharpness: sharpness ?? this.sharpness,
      rotationQuarterTurns: rotationQuarterTurns ?? this.rotationQuarterTurns,
      autoStraighten: autoStraighten ?? this.autoStraighten,
      autoCrop: autoCrop ?? this.autoCrop,
      autoEdgeFill: autoEdgeFill ?? this.autoEdgeFill,
      enhanceFadedText: enhanceFadedText ?? this.enhanceFadedText,
      removeShadow: removeShadow ?? this.removeShadow,
      ocrText: ocrText ?? this.ocrText,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'originalPath': originalPath,
        'processedPath': processedPath,
        'filter': filter.name,
        'brightness': brightness,
        'contrast': contrast,
        'sharpness': sharpness,
        'rotationQuarterTurns': rotationQuarterTurns,
        'autoStraighten': autoStraighten,
        'autoCrop': autoCrop,
        'autoEdgeFill': autoEdgeFill,
        'enhanceFadedText': enhanceFadedText,
        'removeShadow': removeShadow,
        'ocrText': ocrText,
        'createdAt': createdAt.toIso8601String(),
      };

  factory ScanPage.fromJson(Map<String, dynamic> json) {
    return ScanPage(
      id: json['id'] as String,
      originalPath: json['originalPath'] as String,
      processedPath: json['processedPath'] as String,
      filter: ScanFilter.values.firstWhere(
        (e) => e.name == json['filter'],
        orElse: () => ScanFilter.magicColor,
      ),
      brightness: (json['brightness'] as num?)?.toDouble() ?? 0.0,
      contrast: (json['contrast'] as num?)?.toDouble() ?? 1.0,
      sharpness: (json['sharpness'] as num?)?.toDouble() ?? 1.2,
      rotationQuarterTurns: (json['rotationQuarterTurns'] as num?)?.toInt() ?? 0,
      autoStraighten: json['autoStraighten'] as bool? ?? true,
      autoCrop: json['autoCrop'] as bool? ?? true,
      autoEdgeFill: json['autoEdgeFill'] as bool? ?? true,
      enhanceFadedText: json['enhanceFadedText'] as bool? ?? true,
      removeShadow: json['removeShadow'] as bool? ?? true,
      ocrText: json['ocrText'] as String?,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class ScanDocument {
  final String id;
  final String title;
  final String folderId;
  final List<ScanPage> pages;
  final List<String> tags;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ScanDocument({
    required this.id,
    required this.title,
    required this.folderId,
    required this.pages,
    this.tags = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  ScanDocument copyWith({
    String? id,
    String? title,
    String? folderId,
    List<ScanPage>? pages,
    List<String>? tags,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ScanDocument(
      id: id ?? this.id,
      title: title ?? this.title,
      folderId: folderId ?? this.folderId,
      pages: pages ?? this.pages,
      tags: tags ?? this.tags,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'folderId': folderId,
        'pages': pages.map((p) => p.toJson()).toList(),
        'tags': tags,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory ScanDocument.fromJson(Map<String, dynamic> json) {
    return ScanDocument(
      id: json['id'] as String,
      title: json['title'] as String,
      folderId: json['folderId'] as String? ?? 'all',
      pages: (json['pages'] as List<dynamic>? ?? [])
          .map((e) => ScanPage.fromJson(e as Map<String, dynamic>))
          .toList(),
      tags: (json['tags'] as List<dynamic>? ?? []).cast<String>(),
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class ScanFolder {
  final String id;
  final String name;
  final bool isSystem;

  const ScanFolder({
    required this.id,
    required this.name,
    this.isSystem = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'isSystem': isSystem,
      };

  factory ScanFolder.fromJson(Map<String, dynamic> json) {
    return ScanFolder(
      id: json['id'] as String,
      name: json['name'] as String,
      isSystem: json['isSystem'] as bool? ?? false,
    );
  }

  static List<ScanFolder> defaultFolders() => const [
        ScanFolder(id: 'all', name: 'ทั้งหมด', isSystem: true),
        ScanFolder(id: 'important', name: 'เอกสารสำคัญ', isSystem: true),
        ScanFolder(id: 'receipts', name: 'ใบเสร็จ', isSystem: true),
        ScanFolder(id: 'cards', name: 'บัตร/สำเนา', isSystem: true),
      ];
}

class AppMetadata {
  final List<ScanDocument> documents;
  final List<ScanFolder> folders;
  final bool autoCropEnabled;
  final bool autoEdgeFillEnabled;
  final bool enhanceFadedTextEnabled;
  final bool removeShadowEnabled;

  const AppMetadata({
    required this.documents,
    required this.folders,
    this.autoCropEnabled = true,
    this.autoEdgeFillEnabled = true,
    this.enhanceFadedTextEnabled = true,
    this.removeShadowEnabled = true,
  });

  String toJsonString() => jsonEncode({
        'documents': documents.map((d) => d.toJson()).toList(),
        'folders': folders.map((f) => f.toJson()).toList(),
        'autoCropEnabled': autoCropEnabled,
        'autoEdgeFillEnabled': autoEdgeFillEnabled,
        'enhanceFadedTextEnabled': enhanceFadedTextEnabled,
        'removeShadowEnabled': removeShadowEnabled,
      });

  factory AppMetadata.fromJsonString(String raw) {
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final docs = (decoded['documents'] as List<dynamic>? ?? [])
        .map((e) => ScanDocument.fromJson(e as Map<String, dynamic>))
        .toList();
    final folders = (decoded['folders'] as List<dynamic>? ?? [])
        .map((e) => ScanFolder.fromJson(e as Map<String, dynamic>))
        .toList();
    return AppMetadata(
      documents: docs,
      folders: folders.isEmpty ? ScanFolder.defaultFolders() : folders,
      autoCropEnabled: decoded['autoCropEnabled'] as bool? ?? true,
      autoEdgeFillEnabled: decoded['autoEdgeFillEnabled'] as bool? ?? true,
      enhanceFadedTextEnabled:
          decoded['enhanceFadedTextEnabled'] as bool? ?? true,
      removeShadowEnabled: decoded['removeShadowEnabled'] as bool? ?? true,
    );
  }
}
