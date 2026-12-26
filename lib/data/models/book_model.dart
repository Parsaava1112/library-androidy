class BookModel {
  static int? _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  static double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }

  static bool _toBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final normalized = value?.toString().trim().toLowerCase();
    return normalized == '1' ||
        normalized == 'true' ||
        normalized == 'yes' ||
        normalized == 'on';
  }

  static String _toStringValue(dynamic value, [String fallback = '']) {
    return value == null ? fallback : value.toString();
  }

  final int? id; // شناسه محلی SQLite
  final int? serverId; // شناسه مرجع در سرور
  final String title;
  final String author;
  final String description;
  final String coverUrl;
  final String fileUrl;
  final String filePath;
  final String summaryPdfUrl;
  final int fileSize;
  final String type;
  final String category;
  final String language; // 👈 جدید
  final String? level; // 👈 جدید
  final double rating;
  final int ratingCount;
  final bool isDownloaded;
  final DateTime? downloadedAt;

  BookModel({
    this.id,
    this.serverId,
    required this.title,
    required this.author,
    required this.description,
    required this.coverUrl,
    required this.fileUrl,
    required this.filePath,
    this.summaryPdfUrl = '',
    this.fileSize = 0,
    required this.type,
    required this.category,
    this.language = 'fa',
    this.level,
    this.rating = 0.0,
    this.ratingCount = 0,
    this.isDownloaded = false,
    this.downloadedAt,
  });

  bool get hasSummaryPdf => type != 'audio' && summaryPdfUrl.trim().isNotEmpty;

  String get readableSize {
    if (fileSize < 1024) return '$fileSize B';
    if (fileSize < 1024 * 1024) {
      return '${(fileSize / 1024).toStringAsFixed(1)} KB';
    }
    if (fileSize < 1024 * 1024 * 1024) {
      return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(fileSize / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  /// برچسب فارسی سطح
  String get levelLabelFa {
    switch (level) {
      case 'beginner':
        return 'مبتدی';
      case 'elementary':
        return 'پایه';
      case 'intermediate':
        return 'متوسط';
      case 'upper':
        return 'متوسط بالا';
      case 'advanced':
        return 'پیشرفته';
      default:
        return level ?? '';
    }
  }

  /// رنگ سطح
  int get levelColorValue {
    switch (level) {
      case 'beginner':
        return 0xFF4CAF50; // سبز
      case 'elementary':
        return 0xFF8BC34A; // سبز روشن
      case 'intermediate':
        return 0xFFFF9800; // نارنجی
      case 'upper':
        return 0xFFFF5722; // نارنجی تیره
      case 'advanced':
        return 0xFFF44336; // قرمز
      default:
        return 0xFF9E9E9E;
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'server_id': serverId,
      'title': title,
      'author': author,
      'description': description,
      'cover_url': coverUrl,
      'file_url': fileUrl,
      'file_path': filePath,
      'summary_pdf_url': summaryPdfUrl,
      'file_size': fileSize,
      'type': type,
      'category': category,
      'language': language, // 👈 جدید
      'level': level, // 👈 جدید
      'rating': rating,
      'rating_count': ratingCount,
      'is_downloaded': isDownloaded ? 1 : 0,
      'downloaded_at': downloadedAt?.toIso8601String(),
    };
  }

  factory BookModel.fromMap(Map<String, dynamic> map) {
    final rawId = map['local_id'] ?? map['id'];
    final rawServerId = map.containsKey('server_id')
        ? map['server_id']
        : (map['local_id'] == null ? map['id'] : null);

    final rawDownloadedAt = map['downloaded_at'];
    DateTime? downloadedAt;
    if (rawDownloadedAt is DateTime) {
      downloadedAt = rawDownloadedAt;
    } else if (rawDownloadedAt != null) {
      downloadedAt = DateTime.tryParse(rawDownloadedAt.toString());
    }

    return BookModel(
      id: _toInt(rawId),
      serverId: _toInt(rawServerId),
      title: _toStringValue(map['title']),
      author: _toStringValue(map['author']),
      description: _toStringValue(map['description']),
      coverUrl: _toStringValue(map['cover_url']),
      fileUrl: _toStringValue(map['file_url']),
      filePath: _toStringValue(map['file_path']),
      summaryPdfUrl: _toStringValue(map['summary_pdf_url']),
      fileSize: _toInt(map['file_size']) ?? 0,
      type: _toStringValue(map['type'], 'pdf'),
      category: _toStringValue(map['category']),
      language: _toStringValue(map['language'], 'fa'),
      level: map['level']?.toString(),
      rating: _toDouble(map['rating']),
      ratingCount: _toInt(map['rating_count']) ?? 0,
      isDownloaded: _toBool(map['is_downloaded']),
      downloadedAt: downloadedAt,
    );
  }

  BookModel copyWith({
    int? id,
    int? serverId,
    String? title,
    String? author,
    String? description,
    String? coverUrl,
    String? fileUrl,
    String? filePath,
    String? summaryPdfUrl,
    int? fileSize,
    String? type,
    String? category,
    String? language,
    String? level,
    double? rating,
    int? ratingCount,
    bool? isDownloaded,
    DateTime? downloadedAt,
  }) {
    return BookModel(
      id: id ?? this.id,
      serverId: serverId ?? this.serverId,
      title: title ?? this.title,
      author: author ?? this.author,
      description: description ?? this.description,
      coverUrl: coverUrl ?? this.coverUrl,
      fileUrl: fileUrl ?? this.fileUrl,
      filePath: filePath ?? this.filePath,
      summaryPdfUrl: summaryPdfUrl ?? this.summaryPdfUrl,
      fileSize: fileSize ?? this.fileSize,
      type: type ?? this.type,
      category: category ?? this.category,
      language: language ?? this.language,
      level: level ?? this.level,
      rating: rating ?? this.rating,
      ratingCount: ratingCount ?? this.ratingCount,
      isDownloaded: isDownloaded ?? this.isDownloaded,
      downloadedAt: downloadedAt ?? this.downloadedAt,
    );
  }
}
