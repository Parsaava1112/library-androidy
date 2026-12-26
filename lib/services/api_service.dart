import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../data/models/user_model.dart';
import '../data/models/book_model.dart';
import '../data/models/rating_model.dart';
import '../data/models/audio_episode_model.dart';
import '../core/database/db_helper.dart';
import '../core/services/achievement_service.dart';

class ApiService {
  // ==================== تنظیمات ====================
  static String baseUrl = 'https://api.fanoosy.ir/api';

  static String get fileBaseUrl {
    final url = baseUrl;
    if (url.endsWith('/api/')) {
      return url.substring(0, url.length - 5);
    }
    if (url.endsWith('/api')) {
      return url.substring(0, url.length - 4);
    }
    return url;
  }

  static String resolveFileUrl(String pathOrUrl) {
    final value = pathOrUrl.trim();
    if (value.isEmpty) return '';
    final parsed = Uri.tryParse(value);
    if (parsed != null && parsed.hasScheme) return value;
    final path = value.startsWith('/') ? value : '/$value';
    return '$fileBaseUrl$path';
  }

  static const Duration _timeout = Duration(seconds: 30);

  // AI generation can take longer than ordinary API calls.
  // Keep this below the API proxy timeout configured on the server.
  static const Duration _aiTimeout = Duration(seconds: 75);

  static const int _maxRetries = 3;
  static const Duration _retryDelay = Duration(seconds: 2);

  static String? _authToken;
  static UserModel? _currentUser;

  // ==================== مدیریت توکن و کاربر ====================

  static Future<void> setAuthToken(String token) async {
    _authToken = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_token', token);
  }

  static Future<void> loadAuthToken() async {
    final prefs = await SharedPreferences.getInstance();
    _authToken = prefs.getString('auth_token');
  }

  static Future<void> clearAuthToken() async {
    _authToken = null;
    _currentUser = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    await prefs.remove('current_user');
  }

  static Future<void> setCurrentUser(UserModel user) async {
    _currentUser = user;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('current_user', jsonEncode(user.toMap()));
  }

  static Future<UserModel?> getCurrentUser() async {
    if (_currentUser != null) return _currentUser;

    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getString('current_user');
    if (data != null) {
      try {
        final decoded = jsonDecode(data) as Map<String, dynamic>;
        final username = (decoded['username'] ?? '').toString();
        if (username.isEmpty || username.startsWith('legacy_')) {
          await prefs.remove('current_user');
        } else {
          _currentUser = UserModel.fromMap(decoded);
          return _currentUser;
        }
      } catch (_) {
        await prefs.remove('current_user');
      }
    }

    final users = await DBHelper.getAllUsers();
    final validLocalUsers = users.where(
      (user) =>
          user.username.isNotEmpty && !user.username.startsWith('legacy_'),
    );
    if (validLocalUsers.isNotEmpty) {
      _currentUser = validLocalUsers.first;
      return _currentUser;
    }

    return null;
  }

  /// بازیابی توکن و کاربر ذخیره‌شده هنگام شروع برنامه
  static Future<void> initializeSession() async {
    await loadAuthToken();
    await getCurrentUser();
  }

  static Map<String, dynamic> _responseMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((key, item) => MapEntry(key.toString(), item));
    }
    throw const FormatException('پاسخ سرور در قالب مورد انتظار نیست');
  }

  static String? _tokenFromResponse(Map<String, dynamic> data) {
    final candidates = [
      data['token'],
      data['access_token'],
      data['auth_token'],
      if (data['data'] is Map) (data['data'] as Map)['token'],
      if (data['data'] is Map) (data['data'] as Map)['access_token'],
    ];
    for (final candidate in candidates) {
      final token = candidate?.toString().trim();
      if (token != null && token.isNotEmpty) return token;
    }
    return null;
  }

  // ==================== هدرها ====================

  static Map<String, String> get _headers {
    final headers = <String, String>{
      'Content-Type': 'application/json; charset=UTF-8',
      'Accept': 'application/json',
    };
    if (_authToken != null) {
      headers['Authorization'] = 'Bearer $_authToken';
    }
    return headers;
  }

  // ==================== متدهای HTTP ====================

  static Future<http.Response> _get(String endpoint) async {
    return _retryRequest(() async {
      final uri = Uri.parse('$baseUrl$endpoint');
      debugPrint('🔵 GET: $uri');
      return await http.get(uri, headers: _headers).timeout(_timeout);
    });
  }

  static Future<http.Response> _post(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    return _retryRequest(() async {
      final uri = Uri.parse('$baseUrl$endpoint');
      debugPrint('🔵 POST: $uri');
      return await http
          .post(uri, headers: _headers, body: jsonEncode(body))
          .timeout(_timeout);
    });
  }

  // AI generation is not retried automatically: a timeout can happen after
  // the provider has already completed and billed the inference.
  static Future<http.Response> _postOnce(
    String endpoint,
    Map<String, dynamic> body, {
    Duration timeout = _timeout,
  }) async {
    final uri = Uri.parse('$baseUrl$endpoint');
    debugPrint('🤖 AI/API POST: $uri (timeout: ${timeout.inSeconds}s)');
    return http
        .post(uri, headers: _headers, body: jsonEncode(body))
        .timeout(timeout);
  }

  static Future<http.Response> _put(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    return _retryRequest(() async {
      final uri = Uri.parse('$baseUrl$endpoint');
      return await http
          .put(uri, headers: _headers, body: jsonEncode(body))
          .timeout(_timeout);
    });
  }

  static Future<http.Response> _retryRequest(
    Future<http.Response> Function() request,
  ) async {
    int attempts = 0;
    while (attempts < _maxRetries) {
      try {
        final response = await request();
        if (response.statusCode >= 500 && attempts < _maxRetries - 1) {
          attempts++;
          await Future.delayed(_retryDelay * attempts);
          continue;
        }
        return response;
      } on SocketException catch (e) {
        attempts++;
        debugPrint('SocketException (attempt $attempts): $e');
        if (attempts >= _maxRetries) rethrow;
        await Future.delayed(_retryDelay * attempts);
      } on TimeoutException catch (e) {
        attempts++;
        debugPrint('TimeoutException (attempt $attempts): $e');
        if (attempts >= _maxRetries) rethrow;
        await Future.delayed(_retryDelay * attempts);
      } catch (e) {
        rethrow;
      }
    }
    throw Exception('عدم پاسخگویی سرور پس از $_maxRetries تلاش');
  }

  static dynamic _handleResponse(http.Response response) {
    final bodyPreview = response.body.length > 200
        ? response.body.substring(0, 200)
        : response.body;
    debugPrint('🟢 Response [${response.statusCode}]: $bodyPreview...');

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isEmpty) return null;
      return jsonDecode(utf8.decode(response.bodyBytes));
    } else {
      String errorMessage = 'خطای نامشخص';
      try {
        final errorBody = jsonDecode(utf8.decode(response.bodyBytes));
        errorMessage = errorBody['error'] ??
            errorBody['message'] ??
            'خطای سرور (${response.statusCode})';
      } catch (_) {
        errorMessage = 'خطای سرور (${response.statusCode})';
      }
      throw ApiException(errorMessage, response.statusCode);
    }
  }

  // ==================== بررسی سلامت سرور ====================

  static Future<bool> isServerAvailable() async {
    try {
      final uri = Uri.parse('$baseUrl/health');
      final response = await http.get(uri).timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // ==================== احراز هویت ====================

  static Future<Map<String, dynamic>> login({
    required String username,
    required String password,
  }) async {
    try {
      final response = await _postOnce('/login', {
        'username': username,
        'password': password,
      });
      final data = _responseMap(_handleResponse(response));
      final userData = data['user'];
      if (userData is! Map) {
        throw const FormatException('اطلاعات کاربر در پاسخ ورود وجود ندارد');
      }
      final user = UserModel.fromMap(
        userData.map((key, value) => MapEntry(key.toString(), value)),
      );
      final token = _tokenFromResponse(data);
      await clearAuthToken();
      if (token != null) await setAuthToken(token);
      await setCurrentUser(user);
      await DBHelper.insertUser(user);
      return {
        'success': true,
        'user': user,
        'message': data['message'] ?? 'ورود موفق'
      };
    } on ApiException catch (e) {
      return {'success': false, 'error': e.message};
    } on SocketException {
      return {
        'success': false,
        'error':
            'برای ورود امن، اتصال به سرور لازم است. پس از اتصال دوباره تلاش کنید.',
        'offline': true
      };
    } catch (e) {
      return {'success': false, 'error': 'خطای غیرمنتظره: $e'};
    }
  }

  static Future<Map<String, dynamic>> register({
    required String username,
    required String name,
    required String password,
  }) async {
    try {
      final response = await _postOnce('/register', {
        'username': username,
        'name': name,
        'password': password,
      });
      final data = _responseMap(_handleResponse(response));
      final userData = data['user'];
      if (userData is! Map) {
        throw const FormatException('اطلاعات کاربر در پاسخ ورود وجود ندارد');
      }
      final user = UserModel.fromMap(
        userData.map((key, value) => MapEntry(key.toString(), value)),
      );
      final token = _tokenFromResponse(data);
      await clearAuthToken();
      if (token != null) await setAuthToken(token);
      await setCurrentUser(user);
      await DBHelper.insertUser(user);
      return {
        'success': true,
        'user': user,
        'message': data['message'] ?? 'ثبت‌نام موفق'
      };
    } on ApiException catch (e) {
      return {'success': false, 'error': e.message};
    } on SocketException {
      return {
        'success': false,
        'error': 'ثبت‌نام به اتصال سرور نیاز دارد.',
        'offline': true
      };
    } catch (e) {
      return {'success': false, 'error': 'خطای غیرمنتظره: $e'};
    }
  }

  // ==================== کتاب‌ها ====================

  static Future<List<BookModel>> fetchBooksAndCache({
    String? type,
    String? category,
    String? language,
    String? level,
  }) async {
    try {
      String endpoint = '/books';
      final params = <String>[];
      if (type != null) params.add('type=$type');
      if (category != null) params.add('category=$category');
      if (language != null) params.add('language=$language');
      if (level != null) params.add('level=$level');
      if (params.isNotEmpty) endpoint += '?${params.join('&')}';

      debugPrint('📚 Fetching books from: $baseUrl$endpoint');
      final response = await _get(endpoint);
      final data = _handleResponse(response) as List;
      debugPrint('📚 Server returned ${data.length} books');

      final serverBooks = data.map((e) => BookModel.fromMap(e)).toList();

      if (serverBooks.isNotEmpty) {
        await _saveBooksLocally(serverBooks);
        debugPrint('📚 Saved ${serverBooks.length} books to local DB');
      }

      final localBooks = <BookModel>[];
      for (final serverBook in serverBooks) {
        if (serverBook.serverId == null) continue;
        final local = await DBHelper.findBookByServerId(serverBook.serverId!);
        if (local != null) localBooks.add(local);
      }
      return localBooks;
    } catch (e) {
      debugPrint('❌ fetchBooksAndCache error: $e');
      return await DBHelper.getAllBooks();
    }
  }

  static Future<void> _saveBooksLocally(List<BookModel> serverBooks) async {
    for (final serverBook in serverBooks) {
      if (serverBook.serverId == null) continue;
      try {
        final existing =
            await DBHelper.findBookByServerId(serverBook.serverId!);
        final local = serverBook.copyWith(
          id: existing?.id,
          serverId: serverBook.serverId,
          filePath: existing?.filePath ?? '',
          isDownloaded: existing?.isDownloaded ?? false,
          downloadedAt: existing?.downloadedAt,
          fileSize: (existing?.isDownloaded == true && serverBook.type == 'audio')
              ? existing!.fileSize
              : serverBook.fileSize,
        );
        if (existing == null) {
          await DBHelper.insertBook(local);
        } else {
          await DBHelper.updateBook(local);
        }
      } catch (e) {
        debugPrint('Save book error for "${serverBook.title}": $e');
      }
    }
  }

  static Future<List<BookModel>> fetchBooks({
    String? type,
    String? category,
    String? language,
    String? level,
  }) async {
    return fetchBooksAndCache(
      type: type,
      category: category,
      language: language,
      level: level,
    );
  }

  static Future<BookModel?> fetchBookDetail(int bookId) async {
    try {
      final response = await _get('/books/$bookId');
      final data = _handleResponse(response);
      return BookModel.fromMap(data);
    } catch (e) {
      debugPrint('fetchBookDetail error: $e');
      return null;
    }
  }

  // ==================== قسمت‌های کتاب صوتی ====================

  static Future<List<AudioEpisode>> fetchAudioEpisodes(int bookServerId) async {
    try {
      final response = await _get('/books/$bookServerId/episodes');
      final data = _handleResponse(response) as List;
      final episodes = data
          .whereType<Map>()
          .map((item) => AudioEpisode.fromMap(
                item.map((key, value) => MapEntry(key.toString(), value)),
              ))
          .where((episode) => episode.serverId > 0)
          .toList()
        ..sort((a, b) => a.episodeNumber.compareTo(b.episodeNumber));

      await DBHelper.cacheAudioEpisodes(episodes);
      final cached = await DBHelper.getAudioEpisodes(bookServerId);
      final cachedById = {for (final item in cached) item.serverId: item};
      return episodes
          .map((episode) => episode.copyWith(
                filePath: cachedById[episode.serverId]?.filePath ?? '',
              ))
          .toList();
    } catch (e) {
      debugPrint('fetchAudioEpisodes error: $e');
      return DBHelper.getAudioEpisodes(bookServerId);
    }
  }

  // ==================== کتاب‌های انگلیسی ====================

  /// دریافت کتاب‌های انگلیسی از سرور
  static Future<List<BookModel>> fetchEnglishBooks({
    String? level,
  }) async {
    try {
      String endpoint = '/books?language=en';
      if (level != null) endpoint += '&level=$level';

      debugPrint('📚 Fetching English books: $baseUrl$endpoint');
      final response = await _get(endpoint);
      final data = _handleResponse(response) as List;
      debugPrint('📚 Server returned ${data.length} English books');

      final serverBooks = data.map((e) => BookModel.fromMap(e)).toList();

      if (serverBooks.isNotEmpty) {
        await _saveBooksLocally(serverBooks);
      }

      return await DBHelper.getEnglishBooks(level: level);
    } catch (e) {
      debugPrint('❌ fetchEnglishBooks error: $e');
      return await DBHelper.getEnglishBooks(level: level);
    }
  }

  /// دریافت لیست سطوح با تعداد
  static Future<List<Map<String, dynamic>>> fetchEnglishLevels() async {
    try {
      final response = await _get('/english/levels');
      final data = _handleResponse(response) as List;
      return data.cast<Map<String, dynamic>>();
    } catch (e) {
      debugPrint('❌ fetchEnglishLevels error: $e');
      final counts = await DBHelper.getEnglishLevelCounts();
      final labels = {
        'beginner': 'مبتدی',
        'elementary': 'پایه',
        'intermediate': 'متوسط',
        'upper': 'متوسط بالا',
        'advanced': 'پیشرفته',
      };
      return labels.entries.map((e) {
        return {
          'key': e.key,
          'label': e.value,
          'count': counts[e.key] ?? 0,
        };
      }).toList();
    }
  }

  // ==================== امتیازات ====================

  static Future<Map<String, dynamic>> submitRating({
    required int bookId,
    required String userName,
    required double rating,
    String? comment,
    bool queueOnFailure = true,
  }) async {
    try {
      final response = await _post('/ratings', {
        'book_id': bookId,
        'user_name': userName,
        'rating': rating,
        if (comment != null) 'comment': comment,
      });
      _handleResponse(response);
      return {'success': true, 'message': 'امتیاز ثبت شد'};
    } on ApiException catch (e) {
      if (queueOnFailure) {
        await _queueRating(bookId, userName, rating, comment);
      }
      return {'success': false, 'error': e.message, 'queued': queueOnFailure};
    } catch (e) {
      if (queueOnFailure) {
        await _queueRating(bookId, userName, rating, comment);
      }
      return {
        'success': false,
        'error': 'در صف آفلاین ذخیره شد',
        'queued': queueOnFailure,
      };
    }
  }

  static Future<void> _queueRating(
    int bookId,
    String userName,
    double rating,
    String? comment,
  ) async {
    final payload = jsonEncode({
      'book_id': bookId,
      'user_name': userName,
      'rating': rating,
      'comment': comment,
    });
    await DBHelper.addToSyncQueue('rating', payload);
  }

  static Future<List<RatingModel>> fetchRatings(int bookId) async {
    try {
      final response = await _get('/ratings/$bookId');
      final data = _handleResponse(response) as List;
      return data.map((e) => RatingModel.fromMap(e)).toList();
    } catch (e) {
      return await DBHelper.getRatingsForBook(bookId);
    }
  }

  // ==================== هوش مصنوعی و فایل خلاصه رسمی ====================

  static Uri summaryPdfUri(int bookId) =>
      Uri.parse('$baseUrl/books/$bookId/summary-pdf');

  static Future<Map<String, dynamic>> fetchLibraryOverview() async {
    final response = await _get('/ai/library-overview');
    return _responseMap(_handleResponse(response));
  }

  static Future<List<BookModel>> fetchRecommendations({
    required int userId,
    int limit = 5,
  }) async {
    try {
      final response = await _get('/ai/recommendations/smart/$userId');
      final data = _handleResponse(response) as List;
      return data.map((e) => BookModel.fromMap(e)).toList();
    } catch (e) {
      final all = await DBHelper.getAllBooks();
      all.sort((a, b) => b.rating.compareTo(a.rating));
      return all.take(limit).toList();
    }
  }

  static Future<String> chatAboutBook({
    required int bookId,
    required String question,
    List<Map<String, String>> history = const [],
  }) async {
    final response = await _postOnce(
      '/ai/books/$bookId/chat',
      {
        'question': question,
        'history': history,
      },
      timeout: _aiTimeout,
    );
    final data = _handleResponse(response) as Map<String, dynamic>;
    return (data['answer'] ?? '').toString();
  }

  /// گفت‌وگوی عمومی با دستیار هوشمند.
  /// سرور باید POST /ai/chat را با message و history پشتیبانی کند.
  static Future<String> chatWithAssistant({
    required String message,
    List<Map<String, String>> history = const [],
    int? bookId,
  }) async {
    final response = await _postOnce(
      '/ai/chat',
      {
        'message': message,
        'history': history,
        if (bookId != null) 'book_id': bookId,
      },
      timeout: _aiTimeout,
    );
    final data = _handleResponse(response) as Map<String, dynamic>;
    final answer = (data['answer'] ?? data['message'] ?? '').toString().trim();
    if (answer.isEmpty) throw Exception('پاسخ خالی از سرور دریافت شد');
    return answer;
  }

  static Future<List<Map<String, dynamic>>> fetchSmartRecommendations(
      int userId) async {
    final response = await _get('/ai/recommendations/smart/$userId');
    final data = _handleResponse(response) as List;
    return data.cast<Map<String, dynamic>>();
  }

  static Future<String> fetchMotivationalMessage(int userId) async {
    try {
      final response = await _get('/ai/message/$userId');
      final data = _handleResponse(response);
      return data['message'] ?? _getLocalMotivationalMessage();
    } catch (e) {
      return _getLocalMotivationalMessage();
    }
  }

  static String _getLocalMotivationalMessage() {
    final messages = [
      'امروز یه کتاب خوب بخون. حتی ۱۰ دقیقه.',
      'کتاب بهترین دوستیه که هیچ‌وقت تنهات نمی‌ذاره.',
      'با هر صفحه‌ای که می‌خونی، یه پله بالاتر می‌ری.',
      'دانش سلاح امروزه. با کتاب مسلح شو.',
      'هر روز یک صفحه، سالی یک کتاب.',
    ];
    messages.shuffle();
    return messages.first;
  }

  static Future<Map<String, dynamic>> fetchUserStats(int userId) async {
    try {
      final today = DateTime.now().toIso8601String().substring(0, 10);
      final response = await _get('/ai/stats/$userId?client_date=$today');
      final data = _handleResponse(response) as Map<String, dynamic>;
      return data;
    } catch (e) {
      return {
        'total_books_read': 0,
        'total_minutes_read': 0,
        'current_streak': 0,
        'badges': [],
      };
    }
  }

  static Future<bool> recordActivity({
    required int userId,
    required int bookId, // شناسه سرور
    int? localBookId,
    required String action,
    int minutes = 0,
    int seconds = 0,
    String? eventId,
    String? activityDate,
    int? clientHour,
    bool recordLocally = true,
  }) async {
    final actualSeconds = seconds > 0 ? seconds : minutes * 60;
    if (actualSeconds <= 0) return true;
    final id = eventId ?? const Uuid().v4();
    final payload = <String, dynamic>{
      'user_id': userId,
      'book_id': bookId,
      'action': action,
      'seconds': actualSeconds,
      'event_id': id,
      'activity_date': activityDate ??
          DateTime.now().toIso8601String().substring(0, 10),
      'client_hour': clientHour ?? DateTime.now().hour,
    };

    // Local statistics remain available offline and use the local SQLite ID.
    if (recordLocally) {
      await DBHelper.recordActivity(
        userId: userId,
        bookId: localBookId ?? bookId,
        action: action,
        seconds: actualSeconds,
      );
      AchievementService.notifyStatsChanged();
    }

    try {
      final response = await _postOnce(
        '/ai/activity',
        payload,
        timeout: const Duration(seconds: 12),
      );
      _handleResponse(response);
      return true;
    } catch (e) {
      await DBHelper.addToSyncQueue('activity', jsonEncode(payload));
      debugPrint('Activity queued for sync: $e');
      return false;
    }
  }

  static Future<void> saveReadingProgress({
    required int userId,
    required int bookId,
    required int currentPage,
    required int totalPages,
  }) async {
    try {
      final response = await _postOnce(
        '/reading/progress',
        {
          'user_id': userId,
          'book_id': bookId,
          'current_page': currentPage,
          'total_pages': totalPages,
        },
        timeout: const Duration(seconds: 12),
      );
      _handleResponse(response);
    } catch (e) {
      debugPrint('Reading progress sync failed: $e');
    }
  }

  // ==================== حلقه‌های مطالعه ====================

  static Future<List<Map<String, dynamic>>> fetchCircles() async {
    try {
      final response = await _get('/circles');
      final data = _handleResponse(response) as List;
      return data.cast<Map<String, dynamic>>();
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> createCircle({
    required String name,
    required int userId,
    String? description,
    int? bookId,
  }) async {
    try {
      final response = await _post('/circles', {
        'name': name,
        'user_id': userId,
        if (description != null) 'description': description,
        if (bookId != null) 'book_id': bookId,
      });
      final data = _handleResponse(response);
      return {'success': true, 'data': data};
    } on ApiException catch (e) {
      return {'success': false, 'error': e.message};
    } catch (e) {
      return {'success': false, 'error': 'خطای غیرمنتظره: $e'};
    }
  }

  static Future<Map<String, dynamic>> joinCircle({
    required int circleId,
    required int userId,
  }) async {
    try {
      final response = await _post('/circles/$circleId/join', {
        'user_id': userId,
      });
      _handleResponse(response);
      return {'success': true, 'message': 'عضو شدید'};
    } on ApiException catch (e) {
      return {'success': false, 'error': e.message};
    } catch (e) {
      return {'success': false, 'error': 'خطای غیرمنتظره: $e'};
    }
  }

  // ==================== همگام‌سازی آفلاین ====================

  static Future<Map<String, int>> syncPendingOperations() async {
    int successCount = 0;
    int failCount = 0;

    try {
      final queue = await DBHelper.getSyncQueue();
      debugPrint('Syncing ${queue.length} pending operations...');

      for (final item in queue) {
        try {
          final payload = jsonDecode(item['payload']);
          final operation = item['operation'];

          bool success = false;
          switch (operation) {
            case 'rating':
              final result = await submitRating(
                bookId: payload['book_id'],
                userName: payload['user_name'],
                rating: (payload['rating'] as num).toDouble(),
                comment: payload['comment'],
                queueOnFailure: false,
              );
              success = result['success'] == true;
              break;
            case 'activity':
              success = await recordActivity(
                userId: payload['user_id'],
                bookId: payload['book_id'],
                action: payload['action'],
                minutes: payload['minutes'] ?? 0,
                seconds: payload['seconds'] ?? 0,
                eventId: payload['event_id']?.toString(),
                activityDate: payload['activity_date']?.toString(),
                clientHour: (payload['client_hour'] as num?)?.toInt(),
                recordLocally: false,
              );
              break;
            default:
              success = true;
          }

          if (success) {
            await DBHelper.removeFromSyncQueue(item['id']);
            successCount++;
          } else {
            failCount++;
          }
        } catch (e) {
          failCount++;
        }
      }
    } catch (e) {
      debugPrint('syncPendingOperations error: $e');
    }

    return {'success': successCount, 'failed': failCount};
  }

  // ==================== FCM Token ====================

  static Future<bool> registerFcmToken({
    required int userId,
    required String token,
  }) async {
    try {
      final response = await _post('/users/$userId/fcm-token', {
        'fcm_token': token,
      });
      _handleResponse(response);
      return true;
    } catch (e) {
      return false;
    }
  }

  // ==================== آپلود تصویر پروفایل ====================

  static Future<Map<String, dynamic>> uploadUserAvatar({
    required int userId,
    required String filePath,
  }) async {
    try {
      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 60),
        sendTimeout: const Duration(seconds: 60),
        headers: {
          'Accept': 'application/json',
          if (_authToken != null) 'Authorization': 'Bearer $_authToken',
        },
      ));
      final form = FormData.fromMap({
        'file': await MultipartFile.fromFile(
          filePath,
          filename: filePath.split(RegExp(r'[/\\]')).last,
        ),
      });
      final response = await dio.post(
        '$baseUrl/users/$userId/avatar',
        data: form,
      );
      final payload = _responseMap(response.data);
      final userData = payload['user'];
      if (userData is Map) {
        final updated = UserModel.fromMap(
          userData.map((key, value) => MapEntry(key.toString(), value)),
        );
        await setCurrentUser(updated);
        await DBHelper.updateUser(updated);
      }
      return {'success': true, 'user': payload['user']};
    } on DioException catch (e) {
      final data = e.response?.data;
      final message = data is Map ? data['error']?.toString() : null;
      return {'success': false, 'error': message ?? 'آپلود تصویر ناموفق بود: ${e.message ?? 'خطای ارتباط'}'};
    } catch (e) {
      return {'success': false, 'error': 'آپلود تصویر ناموفق بود: $e'};
    }
  }

  // ==================== بروزرسانی پروفایل ====================

  static Future<Map<String, dynamic>> updateUserProfile({
    required int userId,
    String? name,
    String? bio,
    String? avatarSeed,
    String? avatarStyle,
    String? avatarUrl,
    String? themePreference,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (name != null) body['name'] = name;
      if (bio != null) body['bio'] = bio;
      if (avatarSeed != null) body['avatar_seed'] = avatarSeed;
      if (avatarStyle != null) body['avatar_style'] = avatarStyle;
      if (avatarUrl != null) body['avatar_url'] = avatarUrl;
      if (themePreference != null) body['theme_preference'] = themePreference;

      final response = await _put('/users/$userId', body);
      final data = _handleResponse(response);

      if (data['user'] != null) {
        final updated = UserModel.fromMap(data['user']);
        await setCurrentUser(updated);
        await DBHelper.updateUser(updated);
      }

      return {'success': true, 'user': data['user']};
    } on ApiException catch (e) {
      return {'success': false, 'error': e.message};
    } catch (e) {
      return {'success': false, 'error': 'خطای غیرمنتظره: $e'};
    }
  }
}

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, [this.statusCode]);

  @override
  String toString() => message;
}
