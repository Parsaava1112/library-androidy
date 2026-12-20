class AudioEpisode {
  static String _normalizeExtension(String value) {
    final normalized = value.toLowerCase().replaceFirst('.', '');
    return const {'mp3', 'wav', 'ogg'}.contains(normalized) ? normalized : 'mp3';
  }

  final int serverId;
  final int bookServerId;
  final int episodeNumber;
  final String title;
  final String description;
  final String fileUrl;
  final int fileSize;
  final int durationSeconds;
  final String fileExtension;
  final String filePath;

  const AudioEpisode({
    required this.serverId,
    required this.bookServerId,
    required this.episodeNumber,
    required this.title,
    this.description = '',
    required this.fileUrl,
    this.fileSize = 0,
    this.durationSeconds = 0,
    this.fileExtension = 'mp3',
    this.filePath = '',
  });

  bool get isDownloaded => filePath.trim().isNotEmpty;

  String get readableSize {
    if (fileSize <= 0) return 'حجم نامشخص';
    if (fileSize < 1024 * 1024) {
      return '${(fileSize / 1024).toStringAsFixed(0)} KB';
    }
    return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String get readableDuration {
    if (durationSeconds <= 0) return 'مدت نامشخص';
    final duration = Duration(seconds: durationSeconds);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  factory AudioEpisode.fromMap(Map<String, dynamic> map) {
    int asInt(dynamic value, [int fallback = 0]) {
      if (value is int) return value;
      if (value is num) return value.toInt();
      return int.tryParse(value?.toString() ?? '') ?? fallback;
    }

    return AudioEpisode(
      serverId: asInt(map['server_id'] ?? map['id']),
      bookServerId: asInt(map['book_id'] ?? map['book_server_id']),
      episodeNumber: asInt(map['episode_number'], 1),
      title: (map['title'] ?? 'قسمت ${asInt(map['episode_number'], 1)}').toString(),
      description: (map['description'] ?? '').toString(),
      fileUrl: (map['file_url'] ?? '').toString(),
      fileSize: asInt(map['file_size']),
      durationSeconds: asInt(map['duration_seconds']),
      fileExtension: _normalizeExtension(map['file_extension']?.toString() ?? ''),
      filePath: (map['file_path'] ?? '').toString(),
    );
  }

  factory AudioEpisode.fromLocalMap(Map<String, dynamic> map) =>
      AudioEpisode.fromMap(map);

  Map<String, dynamic> toLocalMap() => {
        'server_id': serverId,
        'book_server_id': bookServerId,
        'episode_number': episodeNumber,
        'title': title,
        'description': description,
        'file_url': fileUrl,
        'file_size': fileSize,
        'duration_seconds': durationSeconds,
        'file_extension': fileExtension,
        'file_path': filePath,
      };

  AudioEpisode copyWith({String? filePath}) => AudioEpisode(
        serverId: serverId,
        bookServerId: bookServerId,
        episodeNumber: episodeNumber,
        title: title,
        description: description,
        fileUrl: fileUrl,
        fileSize: fileSize,
        durationSeconds: durationSeconds,
        fileExtension: fileExtension,
        filePath: filePath ?? this.filePath,
      );
}
