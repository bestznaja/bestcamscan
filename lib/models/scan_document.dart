import 'dart:convert';

enum ScanFilter {
  original,
  magicColor,
  lighten,
  blackAndWhite,
  grayscale,
}

extension ScanFilterExtension on ScanFilter {
  String get label {
    switch (this) {
      case ScanFilter.original:
        return 'ต้นฉบับ';
      case ScanFilter.magicColor:
        return 'Magic Color';
      case ScanFilter.lighten:
        return 'เพิ่มแสง';
      case ScanFilter.blackAndWhite:
        return 'ขาว-ดำ';
      case ScanFilter.grayscale:
        return 'โทนเทา';
    }
  }
}

class ScanPage {
  final String id;
  final String originalPath;
  final String processedPath;
  final ScanFilter filter;
  final double brightness; // -0.5 to 0.5
  final double contrast; // 0.5 to 2.0
  final int rotationQuarterTurns; // 0, 1, 2, 3
  final bool autoStraighten;
  final bool autoCropA4;
  final bool autoEdgeFill;
  final String? ocrText;
  final DateTime createdAt;

  const ScanPage({
    required this.id,
    required this.originalPath,
    required this.processedPath,
    this.filter = ScanFilter.magicColor,
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.rotationQuarterTurns = 0,
    this.autoStraighten = true,
    this.autoCropA4 = true,
    this.autoEdgeFill = true,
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
    int? rotationQuarterTurns,
    bool? autoStraighten,
    bool? autoCropA4,
    bool? autoEdgeFill,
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
      rotationQuarterTurns: rotationQuarterTurns ?? this.rotationQuarterTurns,
      autoStraighten: autoStraighten ?? this.autoStraighten,
      autoCropA4: autoCropA4 ?? this.autoCropA4,
      autoEdgeFill: autoEdgeFill ?? this.autoEdgeFill,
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
        'rotationQuarterTurns': rotationQuarterTurns,
        'autoStraighten': autoStraighten,
        'autoCropA4': autoCropA4,
        'autoEdgeFill': autoEdgeFill,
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
        orElse: () => ScanFilter.original,
      ),
      brightness: (json['brightness'] as num?)?.toDouble() ?? 0.0,
      contrast: (json['contrast'] as num?)?.toDouble() ?? 1.0,
      rotationQuarterTurns: (json['rotationQuarterTurns'] as num?)?.toInt() ?? 0,
      autoStraighten: json['autoStraighten'] as bool? ?? true,
      autoCropA4: json['autoCropA4'] as bool? ?? true,
      autoEdgeFill: json['autoEdgeFill'] as bool? ?? true,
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
  final bool autoCropA4Enabled;
  final bool autoEdgeFillEnabled;

  const AppMetadata({
    required this.documents,
    required this.folders,
    this.autoCropA4Enabled = true,
    this.autoEdgeFillEnabled = true,
  });

  String toJsonString() => jsonEncode({
        'documents': documents.map((d) => d.toJson()).toList(),
        'folders': folders.map((f) => f.toJson()).toList(),
        'autoCropA4Enabled': autoCropA4Enabled,
        'autoEdgeFillEnabled': autoEdgeFillEnabled,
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
      autoCropA4Enabled: decoded['autoCropA4Enabled'] as bool? ?? true,
      autoEdgeFillEnabled: decoded['autoEdgeFillEnabled'] as bool? ?? true,
    );
  }
}
