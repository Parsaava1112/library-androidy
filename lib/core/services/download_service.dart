import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/models/book_model.dart';
import '../../data/models/audio_episode_model.dart';
import '../database/db_helper.dart';
import '../../services/api_service.dart';

class DownloadService {
  static final DownloadService _i = DownloadService._();
  factory DownloadService() => _i;
  DownloadService._();

  final Map<int, double> _progress = {};
  final Map<int, bool> _downloading = {};
  final Map<int, double> _episodeProgress = {};
  final Map<int, bool> _episodeDownloading = {};

  double? progressFor(int bookId) => _progress[bookId];
  bool isDownloading(int bookId) => _downloading[bookId] == true;

  double episodeProgress(int episodeId) => _episodeProgress[episodeId] ?? 0;
  bool isEpisodeDownloading(int episodeId) =>
      _episodeDownloading[episodeId] == true;

  Future<String?> downloadAudioEpisode({
    required AudioEpisode episode,
    Function(double)? onProgress,
  }) async {
    final episodeId = episode.serverId;
    if (episodeId <= 0 || episode.fileUrl.trim().isEmpty) return null;
    if (_episodeDownloading[episodeId] == true) return null;

    _episodeDownloading[episodeId] = true;
    _episodeProgress[episodeId] = 0;
    onProgress?.call(0);

    try {
      final appDir = await getApplicationDocumentsDirectory();
      final dir = Directory(
        '${appDir.path}/library/audio/${episode.bookServerId}',
      );
      await dir.create(recursive: true);

      final savePath =
          '${dir.path}/episode_${episode.serverId}.${episode.fileExtension}';
      final existing = File(savePath);
      if (await existing.exists() &&
          await existing.length() > 0 &&
          await _hasValidAudioSignature(existing, episode.fileExtension)) {
        await DBHelper.updateAudioEpisodeDownload(episodeId, savePath);
        _episodeProgress[episodeId] = 1;
        onProgress?.call(1);
        return savePath;
      }

      // Remove partial, truncated, or HTML/JSON error responses saved as audio.
      if (await existing.exists()) await existing.delete();
      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(minutes: 30),
        headers: const {
          'Accept': '*/*',
          'User-Agent': 'ShahidLibrary/1.0',
        },
        followRedirects: true,
      ));
      final response = await dio.download(
        _buildFullUrl(episode.fileUrl),
        savePath,
        deleteOnError: true,
        onReceiveProgress: (received, total) {
          if (total <= 0) return;
          final value = (received / total).clamp(0.0, 1.0);
          _episodeProgress[episodeId] = value;
          onProgress?.call(value);
        },
      );

      if (response.statusCode == null ||
          response.statusCode! < 200 ||
          response.statusCode! >= 300) {
        throw Exception('خطای سرور هنگام دریافت قسمت (${response.statusCode})');
      }
      if (!await existing.exists() || await existing.length() == 0) {
        throw Exception('فایل صوتی دریافت‌شده خالی است.');
      }
      if (!await _hasValidAudioSignature(existing, episode.fileExtension)) {
        await existing.delete();
        throw Exception('محتوای فایل با فرمت صوتی اعلام‌شده مطابقت ندارد.');
      }

      await DBHelper.updateAudioEpisodeDownload(episodeId, savePath);
      _episodeProgress[episodeId] = 1;
      onProgress?.call(1);
      return savePath;
    } catch (e) {
      debugPrint('Audio episode download failed ($episodeId): $e');
      _episodeProgress[episodeId] = 0;
      return null;
    } finally {
      _episodeDownloading[episodeId] = false;
    }
  }

  /// Returns true only for a complete local audio file with a matching
  /// container/header signature. This is also used to detect stale DB paths.
  Future<bool> isValidAudioFile(String filePath, String extension) async {
    final path = filePath.trim();
    if (path.isEmpty) return false;
    final file = File(path);
    try {
      if (!await file.exists() || await file.length() < 16) return false;
      return await _hasValidAudioSignature(file, extension);
    } catch (error) {
      debugPrint('Audio file validation failed: $error');
      return false;
    }
  }

  Future<bool> _hasValidAudioSignature(File file, String extension) async {
    RandomAccessFile? handle;
    try {
      handle = await file.open(mode: FileMode.read);
      final bytes = await handle.read(16);
      final ext = extension.toLowerCase().replaceFirst('.', '');
      if (ext == 'mp3') {
        return (bytes.length >= 3 &&
                bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) ||
            (bytes.length >= 2 && bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0);
      }
      if (ext == 'wav') {
        return bytes.length >= 12 &&
            String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
            String.fromCharCodes(bytes.sublist(8, 12)) == 'WAVE';
      }
      if (ext == 'ogg') {
        return bytes.length >= 4 && String.fromCharCodes(bytes.sublist(0, 4)) == 'OggS';
      }
      return false;
    } catch (error) {
      debugPrint('Audio signature check failed: $error');
      return false;
    } finally {
      await handle?.close();
    }
  }

  Future<bool> deleteAudioBookDownloads({required int bookServerId}) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final dir = Directory('${appDir.path}/library/audio/$bookServerId');
      if (await dir.exists()) await dir.delete(recursive: true);
      await DBHelper.clearAudioEpisodeDownloads(bookServerId);
      return true;
    } catch (e) {
      debugPrint('Delete audiobook downloads failed: $e');
      return false;
    }
  }

  /// ساخت URL کامل و صحیح
  String _buildFullUrl(String fileUrl, {String? baseUrl}) {
    final trimmedUrl = fileUrl.trim();
    if (trimmedUrl.isEmpty) {
      throw ArgumentError('آدرس فایل کتاب خالی است');
    }

    final parsed = Uri.tryParse(trimmedUrl);
    if (parsed != null && parsed.hasScheme) {
      if ((parsed.scheme == 'http' || parsed.scheme == 'https') &&
          parsed.host.isNotEmpty) {
        return trimmedUrl;
      }
      throw ArgumentError('طرح آدرس فایل پشتیبانی نمی‌شود');
    }

    final configuredBase = (baseUrl?.trim().isNotEmpty == true)
        ? baseUrl!.trim()
        : ApiService.fileBaseUrl;
    final cleanBase = configuredBase.endsWith('/')
        ? configuredBase.substring(0, configuredBase.length - 1)
        : configuredBase;
    final cleanPath = trimmedUrl.startsWith('/')
        ? trimmedUrl
        : '/$trimmedUrl';
    return '$cleanBase$cleanPath';
  }

  /// دانلود کتاب با dio
  Future<String?> download({
    required BookModel book,
    String? baseUrl,
    Function(double)? onProgress,
  }) async {
    if (book.id == null) {
      debugPrint('❌ Download: book.id == null');
      return null;
    }
    final bookId = book.id!;

    if (_downloading[bookId] == true) {
      debugPrint('⚠️ Already downloading book $bookId');
      return null;
    }

    _downloading[bookId] = true;
    _progress[bookId] = 0;
    onProgress?.call(0);

    try {
      // ========== ۱. ساخت URL ==========
      final fullUrl = _buildFullUrl(book.fileUrl, baseUrl: baseUrl);
      debugPrint('════════════════════════════════════════');
      debugPrint('🌐 Book: ${book.title}');
      debugPrint('🌐 Full URL: $fullUrl');
      debugPrint('════════════════════════════════════════');

      final uri = Uri.tryParse(fullUrl);
      if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
        throw Exception('URL نامعتبر: $fullUrl');
      }

      // ========== ۲. مسیر ذخیره ==========
      final appDir = await getApplicationDocumentsDirectory();
      final subFolder = _folderFor(book.type);
      final dir = Directory('${appDir.path}/library/$subFolder');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      final ext = _extensionFor(book.type);
      final safeTitle = _sanitize(book.title);
      final fileName = 'book_${book.id}_$safeTitle.$ext';
      final savePath = '${dir.path}/$fileName';

      debugPrint('💾 Save to: $savePath');

      // ========== ۳. اگر فایل موجود و کامل است، برگردان ==========
      final existingFile = File(savePath);
      if (await existingFile.exists()) {
        final size = await existingFile.length();
        if (size > 0) {
          debugPrint('✅ File already exists ($size bytes)');
          await _markDownloaded(book, savePath);
          _progress[bookId] = 1.0;
          onProgress?.call(1.0);
          return savePath;
        } else {
          // فایل خالی، حذف کن
          await existingFile.delete();
        }
      }

      // ========== ۴. دانلود با dio ==========
      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(minutes: 30),
        sendTimeout: const Duration(minutes: 5),
        headers: {
          'Accept': '*/*',
          'User-Agent': 'ShahidLibrary/1.0',
        },
        followRedirects: true,
      ));

      debugPrint('📡 Starting download...');

      final response = await dio.download(
        fullUrl,
        savePath,
        deleteOnError: true,
        onReceiveProgress: (received, total) {
          if (total > 0) {
            final p = received / total;
            _progress[bookId] = p;
            onProgress?.call(p);
            if (kDebugMode && received % (1024 * 1024) < 4096) {
              debugPrint(
                  '📥 ${(received / 1024 / 1024).toStringAsFixed(1)} MB / '
                  '${(total / 1024 / 1024).toStringAsFixed(1)} MB');
            }
          }
        },
      );

      debugPrint('📡 Response status: ${response.statusCode}');

      if (response.statusCode == null || response.statusCode! < 200 || response.statusCode! >= 300) {
        throw Exception('خطای سرور: ${response.statusCode}');
      }

      // ========== ۵. بررسی فایل دانلود شده ==========
      final downloadedFile = File(savePath);
      if (!await downloadedFile.exists()) {
        throw Exception('فایل دانلود شده یافت نشد');
      }

      final fileSize = await downloadedFile.length();
      debugPrint('💾 File size after download: $fileSize bytes');

      if (fileSize == 0) {
        await downloadedFile.delete();
        throw Exception('فایل دانلود شده خالی است');
      }

      // ========== ۶. ذخیره در دیتابیس ==========
      await _markDownloaded(book, savePath);

      _progress[bookId] = 1.0;
      onProgress?.call(1.0);

      debugPrint('✅✅✅ DOWNLOAD COMPLETE');
      debugPrint('════════════════════════════════════════');

      return savePath;
    } on DioException catch (e) {
      debugPrint('❌❌❌ DIO ERROR');
      debugPrint('❌ Type: ${e.type}');
      debugPrint('❌ Message: ${e.message}');
      debugPrint('❌ Response: ${e.response?.statusCode}');
      if (e.response?.data != null) {
        debugPrint('❌ Body: ${e.response?.data}');
      }
      _progress[bookId] = 0;
      return null;
    } catch (e, stackTrace) {
      debugPrint('❌❌❌ DOWNLOAD FAILED');
      debugPrint('❌ Error: $e');
      debugPrint('❌ Stack: $stackTrace');
      _progress[bookId] = 0;
      return null;
    } finally {
      _downloading[bookId] = false;
    }
  }

  // ==================== حذف دانلود ====================

  Future<bool> deleteDownload(BookModel book) async {
    if (book.id == null) return false;
    try {
      if (book.filePath.isNotEmpty) {
        final file = File(book.filePath);
        if (await file.exists()) await file.delete();
      }
      final db = await DBHelper.database;
      await db.update(
        'books',
        {
          'is_downloaded': 0,
          'file_path': '',
          'downloaded_at': null,
        },
        where: 'id = ?',
        whereArgs: [book.id],
      );
      return true;
    } catch (e) {
      debugPrint('Delete error: $e');
      return false;
    }
  }

  // ==================== توابع کمکی ====================

  Future<void> _markDownloaded(BookModel book, String path) async {
    final db = await DBHelper.database;
    await db.update(
      'books',
      {
        'is_downloaded': 1,
        'file_path': path,
        'downloaded_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [book.id],
    );
  }

  String _folderFor(String type) {
    switch (type) {
      case 'pdf':
        return 'books';
      case 'audio':
        return 'audio';
      default:
        return 'other';
    }
  }

  String _extensionFor(String type) {
    switch (type) {
      case 'pdf':
        return 'pdf';
      case 'audio':
        return 'mp3';
      default:
        return 'dat';
    }
  }

  String _sanitize(String name) {
    return name.replaceAll(RegExp(r'[^\w\u0600-\u06FF]'), '_');
  }
}
