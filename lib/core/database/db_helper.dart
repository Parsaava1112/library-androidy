import 'dart:math';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:flutter/foundation.dart';
import '../../data/models/user_model.dart';
import '../../data/models/book_model.dart';
import '../../data/models/rating_model.dart';
import '../../data/models/audio_episode_model.dart';

class DBHelper {
  static Database? _database;
  static const String _dbName = 'shahid_library.db';
  static const int _dbVersion = 10;

  // ==================== راه‌اندازی ====================

  static Future<Database> get database async {
    if (_database != null && _database!.isOpen) return _database!;
    _database = await _initDB();
    return _database!;
  }

  static Future<Database> _initDB() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);

    return await openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onConfigure: _onConfigure,
    );
  }

  static Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        username TEXT UNIQUE NOT NULL,
        role TEXT,
        avatar_seed TEXT,
        avatar_style TEXT,
        avatar_url TEXT,
        bio TEXT,
        theme_preference TEXT,
        created_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE books (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        server_id INTEGER UNIQUE,
        title TEXT NOT NULL,
        author TEXT,
        description TEXT,
        cover_url TEXT,
        file_url TEXT,
        file_path TEXT,
        summary_pdf_url TEXT,
        file_size INTEGER DEFAULT 0,
        type TEXT NOT NULL,
        category TEXT,
        language TEXT DEFAULT 'fa',
        level TEXT,
        rating REAL DEFAULT 0,
        rating_count INTEGER DEFAULT 0,
        is_downloaded INTEGER DEFAULT 0,
        downloaded_at TEXT,
        created_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE audio_episodes (
        server_id INTEGER PRIMARY KEY,
        book_server_id INTEGER NOT NULL,
        episode_number INTEGER NOT NULL,
        title TEXT NOT NULL,
        description TEXT,
        file_url TEXT NOT NULL,
        file_size INTEGER DEFAULT 0,
        duration_seconds INTEGER DEFAULT 0,
        file_extension TEXT DEFAULT 'mp3',
        file_path TEXT DEFAULT ''
      )
    ''');
    await db.execute('CREATE INDEX idx_audio_episodes_book ON audio_episodes(book_server_id, episode_number)');

    await db.execute('''
      CREATE TABLE ratings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        book_id INTEGER NOT NULL,
        user_name TEXT NOT NULL,
        rating REAL NOT NULL,
        comment TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE user_activities (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        book_id INTEGER,
        action TEXT NOT NULL,
        minutes_read INTEGER DEFAULT 0,
        reading_seconds INTEGER NOT NULL DEFAULT 0,
        current_streak INTEGER DEFAULT 1,
        last_activity TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE reading_progress (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        book_id INTEGER NOT NULL,
        current_page INTEGER DEFAULT 1,
        total_pages INTEGER DEFAULT 0,
        is_completed INTEGER DEFAULT 0,
        updated_at TEXT NOT NULL,
        UNIQUE(user_id, book_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE bookmarks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        book_id INTEGER NOT NULL,
        page INTEGER NOT NULL,
        note TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE achievements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        achievement_id TEXT NOT NULL,
        unlocked_at TEXT NOT NULL,
        UNIQUE(user_id, achievement_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE sync_queue (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        operation TEXT NOT NULL,
        payload TEXT NOT NULL,
        created_at TEXT NOT NULL,
        retry_count INTEGER DEFAULT 0
      )
    ''');

    await db.execute('CREATE INDEX idx_books_type ON books (type)');
    await db.execute('CREATE INDEX idx_books_language ON books (language)');
    await db.execute('CREATE INDEX idx_ratings_book ON ratings (book_id)');
    await db.execute('CREATE UNIQUE INDEX idx_rating_user_book_unique ON ratings(book_id, user_name)');
    await db.execute(
        'CREATE INDEX idx_activities_user ON user_activities (user_id)');
  }

  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      try {
        await db.execute(
            'ALTER TABLE books ADD COLUMN file_size INTEGER DEFAULT 0');
      } catch (_) {}
      try {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS reading_progress (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL,
            book_id INTEGER NOT NULL,
            current_page INTEGER DEFAULT 1,
            total_pages INTEGER DEFAULT 0,
            is_completed INTEGER DEFAULT 0,
            updated_at TEXT NOT NULL,
            UNIQUE(user_id, book_id)
          )
        ''');
      } catch (_) {}
      try {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS bookmarks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL,
            book_id INTEGER NOT NULL,
            page INTEGER NOT NULL,
            note TEXT,
            created_at TEXT NOT NULL
          )
        ''');
      } catch (_) {}
      try {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS achievements (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL,
            achievement_id TEXT NOT NULL,
            unlocked_at TEXT NOT NULL,
            UNIQUE(user_id, achievement_id)
          )
        ''');
      } catch (_) {}
      try {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS sync_queue (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            operation TEXT NOT NULL,
            payload TEXT NOT NULL,
            created_at TEXT NOT NULL,
            retry_count INTEGER DEFAULT 0
          )
        ''');
      } catch (_) {}
    }

    if (oldVersion < 3) {
      try {
        await db
            .execute("ALTER TABLE books ADD COLUMN language TEXT DEFAULT 'fa'");
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE books ADD COLUMN level TEXT');
      } catch (_) {}
      try {
        await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_books_language ON books (language)');
      } catch (_) {}
    }
    if (oldVersion < 4) {
      await db.execute('ALTER TABLE books ADD COLUMN server_id INTEGER');
      await db.execute(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_books_server_id ON books(server_id)');
    }
    if (oldVersion < 5) {
      // Rebuild the local users table: remove national_code and preserve local
      // profile IDs/data. Legacy profiles are marked and must sign in online again.
      await db.execute('ALTER TABLE users RENAME TO users_legacy');
      await db.execute('''
        CREATE TABLE users (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          username TEXT UNIQUE NOT NULL,
          name TEXT NOT NULL,
          role TEXT,
          avatar_seed TEXT,
          avatar_style TEXT,
          avatar_url TEXT,
          bio TEXT,
          theme_preference TEXT,
          created_at TEXT
        )
      ''');
      await db.execute('''
        INSERT INTO users (id, username, name, role, avatar_seed, avatar_style, bio, theme_preference, created_at)
        SELECT id, 'legacy_' || id, name, 'user', avatar_seed, avatar_style, bio, theme_preference, created_at
        FROM users_legacy
      ''');
      await db.execute('DROP TABLE users_legacy');
    }

    if (oldVersion < 6) {
      try {
        await db.execute('ALTER TABLE books ADD COLUMN summary_pdf_url TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE user_activities ADD COLUMN reading_seconds INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
      // Convert historical minute-only records without discarding history.
      try {
        await db.execute('UPDATE user_activities SET reading_seconds = COALESCE(minutes_read, 0) * 60 WHERE reading_seconds = 0');
      } catch (_) {}
    }

    if (oldVersion < 7) {
      // Keep the latest rating per user/book; the backend follows the same rule.
      await db.execute('''
        DELETE FROM ratings
        WHERE id NOT IN (
          SELECT MAX(id) FROM ratings GROUP BY book_id, user_name
        )
      ''');
      await db.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_rating_user_book_unique ON ratings(book_id, user_name)'
      );
    }

    if (oldVersion < 8) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS audio_episodes (
          server_id INTEGER PRIMARY KEY,
          book_server_id INTEGER NOT NULL,
          episode_number INTEGER NOT NULL,
          title TEXT NOT NULL,
          description TEXT,
          file_url TEXT NOT NULL,
          file_size INTEGER DEFAULT 0,
          duration_seconds INTEGER DEFAULT 0,
          file_path TEXT DEFAULT ''
        )
      ''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_audio_episodes_book ON audio_episodes(book_server_id, episode_number)');
    }

    if (oldVersion < 9) {
      try {
        await db.execute("ALTER TABLE audio_episodes ADD COLUMN file_extension TEXT DEFAULT 'mp3'");
      } catch (_) {
        // Fresh databases already include this column in onCreate.
      }
    }

    if (oldVersion < 10) {
      try {
        await db.execute('ALTER TABLE users ADD COLUMN avatar_url TEXT');
      } catch (_) {
        // The column may already exist in a database created by a newer build.
      }
    }
  }

  // ==================== کاربران ====================

  static Future<int> insertUser(UserModel user) async {
    final db = await database;
    final map = user.toMap();
    map.remove('id');
    map['created_at'] = DateTime.now().toIso8601String();
    final existing = await db.query(
      'users',
      where: 'username = ?',
      whereArgs: [user.username],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      final id = existing.first['id'] as int;
      await db.update('users', map, where: 'id = ?', whereArgs: [id]);
      return id;
    }
    return db.insert('users', map,
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<UserModel?> getUserById(int id) async {
    final db = await database;
    final maps = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (maps.isNotEmpty) return UserModel.fromMap(maps.first);
    return null;
  }

  static Future<List<UserModel>> getAllUsers() async {
    final db = await database;
    final maps = await db.query('users', orderBy: 'created_at DESC');
    return maps.map((e) => UserModel.fromMap(e)).toList();
  }

  static Future<int> updateUser(UserModel user) async {
    if (user.id == null) return 0;
    final db = await database;
    return await db.update(
      'users',
      user.toMap(),
      where: 'id = ?',
      whereArgs: [user.id],
    );
  }

  // ==================== کتاب‌ها ====================

  static Future<int> insertBook(BookModel book) async {
    final db = await database;
    final map = book.toMap();
    map.remove('id');
    map['created_at'] = DateTime.now().toIso8601String();
    return await db.insert(
      'books',
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<void> insertBooks(List<BookModel> books) async {
    final db = await database;
    final batch = db.batch();
    for (final book in books) {
      final map = book.toMap();
      map.remove('id');
      map['created_at'] = DateTime.now().toIso8601String();
      batch.insert(
        'books',
        map,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  static Future<List<BookModel>> getAllBooks() async {
    final db = await database;
    final maps = await db.query('books', where: "type != 'video'", orderBy: 'title ASC');
    return maps.map((e) => BookModel.fromMap(e)).toList();
  }

  static Future<List<BookModel>> getBooksByType(String type) async {
    final db = await database;
    final maps = await db.query(
      'books',
      where: 'type = ?',
      whereArgs: [type],
      orderBy: 'title ASC',
    );
    return maps.map((e) => BookModel.fromMap(e)).toList();
  }

  static Future<List<BookModel>> getDownloadedBooks() async {
    final db = await database;
    final maps = await db.query(
      'books',
      where: "is_downloaded = 1 AND type != 'video'",
      orderBy: 'downloaded_at DESC',
    );
    return maps.map((e) => BookModel.fromMap(e)).toList();
  }

  static Future<BookModel?> getBookById(int id) async {
    final db = await database;
    final maps = await db.query(
      'books',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (maps.isNotEmpty) return BookModel.fromMap(maps.first);
    return null;
  }

  static Future<BookModel?> findBookByServerId(int serverId) async {
    final db = await database;
    final maps = await db.query('books',
        where: 'server_id = ?', whereArgs: [serverId], limit: 1);
    if (maps.isNotEmpty) return BookModel.fromMap(maps.first);
    return null;
  }

  static Future<BookModel?> findBookByTitle(String title) async {
    final db = await database;
    final maps = await db.query(
      'books',
      where: 'title = ?',
      whereArgs: [title],
      limit: 1,
    );
    if (maps.isNotEmpty) return BookModel.fromMap(maps.first);
    return null;
  }

  static Future<int> updateBook(BookModel book) async {
    if (book.id == null) return 0;
    final db = await database;
    return await db.update(
      'books',
      book.toMap(),
      where: 'id = ?',
      whereArgs: [book.id],
    );
  }

  static Future<int> markBookAsDownloaded(int bookId, String filePath) async {
    final db = await database;
    return await db.update(
      'books',
      {
        'is_downloaded': 1,
        'file_path': filePath,
        'downloaded_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [bookId],
    );
  }

  static Future<int> deleteBook(int id) async {
    final db = await database;
    return await db.delete('books', where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> deleteAllBooks() async {
    final db = await database;
    await db.delete('books');
  }

  // ==================== قسمت‌های کتاب صوتی ====================

  static Future<void> cacheAudioEpisodes(List<AudioEpisode> episodes) async {
    if (episodes.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final episode in episodes) {
      final existing = await db.query(
        'audio_episodes',
        columns: ['file_path'],
        where: 'server_id = ?',
        whereArgs: [episode.serverId],
        limit: 1,
      );
      final savedPath = existing.isNotEmpty
          ? (existing.first['file_path']?.toString() ?? '')
          : episode.filePath;
      batch.insert(
        'audio_episodes',
        episode.copyWith(filePath: savedPath).toLocalMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  static Future<List<AudioEpisode>> getAudioEpisodes(int bookServerId) async {
    final db = await database;
    final rows = await db.query(
      'audio_episodes',
      where: 'book_server_id = ?',
      whereArgs: [bookServerId],
      orderBy: 'episode_number ASC',
    );
    return rows.map(AudioEpisode.fromLocalMap).toList();
  }

  static Future<void> updateAudioEpisodeDownload(
    int episodeServerId,
    String filePath,
  ) async {
    final db = await database;
    await db.update(
      'audio_episodes',
      {'file_path': filePath},
      where: 'server_id = ?',
      whereArgs: [episodeServerId],
    );
  }

  static Future<void> clearAudioEpisodeDownloads(int bookServerId) async {
    final db = await database;
    await db.update(
      'audio_episodes',
      {'file_path': ''},
      where: 'book_server_id = ?',
      whereArgs: [bookServerId],
    );
  }

  static Future<void> setAudioBookDownloaded(
    int localBookId,
    bool downloaded, {
    int totalFileSize = 0,
  }) async {
    final db = await database;
    await db.update(
      'books',
      {
        'is_downloaded': downloaded ? 1 : 0,
        'file_path': '',
        'file_size': totalFileSize,
        'downloaded_at': downloaded ? DateTime.now().toIso8601String() : null,
      },
      where: 'id = ?',
      whereArgs: [localBookId],
    );
  }

  // ==================== کتاب‌های انگلیسی ====================

  /// دریافت کتاب‌های انگلیسی (با فیلتر اختیاری سطح)
  static Future<List<BookModel>> getEnglishBooks({String? level}) async {
    final db = await database;
    final where = <String>['language = ?'];
    final args = <dynamic>['en'];

    if (level != null && level.isNotEmpty) {
      where.add('level = ?');
      args.add(level);
    }

    final maps = await db.query(
      'books',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'title ASC',
    );
    return maps.map((e) => BookModel.fromMap(e)).toList();
  }

  /// تعداد کتاب‌ها در هر سطح
  static Future<Map<String, int>> getEnglishLevelCounts() async {
    final db = await database;
    final result = await db.rawQuery(
      "SELECT level, COUNT(*) as count FROM books "
      "WHERE language = 'en' AND level IS NOT NULL "
      "GROUP BY level",
    );
    final map = <String, int>{};
    for (final row in result) {
      map[row['level'] as String] = (row['count'] as num).toInt();
    }
    return map;
  }

  // ==================== امتیازات ====================

  static Future<int> insertRating(RatingModel rating) async {
    final db = await database;
    final existing = await db.query(
      'ratings',
      where: 'book_id = ? AND user_name = ?',
      whereArgs: [rating.bookId, rating.userName],
      orderBy: 'created_at DESC',
      limit: 1,
    );
    if (existing.isNotEmpty) {
      final id = (existing.first['id'] as num).toInt();
      await db.update(
        'ratings',
        rating.toMap()..remove('id'),
        where: 'id = ?',
        whereArgs: [id],
      );
      return id;
    }
    return db.insert('ratings', rating.toMap());
  }

  static Future<List<RatingModel>> getRatingsForBook(int bookId) async {
    final db = await database;
    final maps = await db.query(
      'ratings',
      where: 'book_id = ?',
      whereArgs: [bookId],
      orderBy: 'created_at DESC',
    );
    return maps.map((e) => RatingModel.fromMap(e)).toList();
  }

  static Future<void> updateBookRating(int bookId) async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT AVG(rating) as avg_rating, COUNT(*) as count '
      'FROM ratings WHERE book_id = ?',
      [bookId],
    );
    if (result.isNotEmpty) {
      final avg = (result.first['avg_rating'] as num?)?.toDouble() ?? 0.0;
      final count = (result.first['count'] as num?)?.toInt() ?? 0;
      await db.update(
        'books',
        {'rating': avg, 'rating_count': count},
        where: 'id = ?',
        whereArgs: [bookId],
      );
    }
  }

  // ==================== فعالیت‌ها ====================

  static Future<int> recordActivity({
    required int userId,
    int? bookId,
    required String action,
    int minutes = 0,
    int seconds = 0,
  }) async {
    final db = await database;
    final now = DateTime.now();
    final todayStr = now.toIso8601String().substring(0, 10);
    final addedSeconds = seconds > 0 ? seconds : minutes * 60;
    if (addedSeconds <= 0) return 0;

    final bookClause = bookId == null ? 'book_id IS NULL' : 'book_id = ?';
    final args = bookId == null
        ? <Object?>[userId, todayStr]
        : <Object?>[userId, bookId, todayStr];
    final existing = await db.query(
      'user_activities',
      where: 'user_id = ? AND $bookClause AND DATE(last_activity) = ?',
      whereArgs: args,
      orderBy: 'last_activity DESC',
      limit: 1,
    );

    if (existing.isNotEmpty) {
      final row = existing.first;
      final oldSeconds = (row['reading_seconds'] as num?)?.toInt() ??
          ((row['minutes_read'] as num?)?.toInt() ?? 0) * 60;
      final totalSeconds = oldSeconds + addedSeconds;
      return db.update(
        'user_activities',
        {
          'reading_seconds': totalSeconds,
          'minutes_read': totalSeconds ~/ 60,
          'action': action,
          'last_activity': now.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }

    final yesterdayStr = now.subtract(const Duration(days: 1))
        .toIso8601String().substring(0, 10);
    final yesterday = await db.query(
      'user_activities',
      where: 'user_id = ? AND DATE(last_activity) = ?',
      whereArgs: [userId, yesterdayStr],
      orderBy: 'last_activity DESC',
      limit: 1,
    );
    final streak = yesterday.isNotEmpty
        ? ((yesterday.first['current_streak'] as num?)?.toInt() ?? 0) + 1
        : 1;

    return db.insert('user_activities', {
      'user_id': userId,
      'book_id': bookId,
      'action': action,
      'minutes_read': addedSeconds ~/ 60,
      'reading_seconds': addedSeconds,
      'current_streak': streak,
      'last_activity': now.toIso8601String(),
    });
  }

  // ==================== آمار واقعی کاربر ====================

  static Future<Map<String, dynamic>> getUserStats(int userId, {String? username, String? displayName}) async {
    final db = await database;
    final activities = await db.query(
      'user_activities',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'last_activity DESC',
    );

    var totalSeconds = 0;
    final secondsByBook = <int, int>{};
    final activeDays = <String>{};
    var readAtNight = false;
    for (final row in activities) {
      final seconds = max(
        (row['reading_seconds'] as num?)?.toInt() ?? 0,
        ((row['minutes_read'] as num?)?.toInt() ?? 0) * 60,
      );
      totalSeconds += seconds;
      final rawBookId = row['book_id'];
      if (rawBookId is num && seconds > 0) {
        final id = rawBookId.toInt();
        secondsByBook[id] = (secondsByBook[id] ?? 0) + seconds;
      }
      final rawDate = row['last_activity']?.toString() ?? '';
      if (seconds > 0 && rawDate.length >= 10) {
        activeDays.add(rawDate.substring(0, 10));
        final localTimestamp = DateTime.tryParse(rawDate);
        if (localTimestamp != null &&
            localTimestamp.hour >= 2 && localTimestamp.hour < 4) {
          readAtNight = true;
        }
      }
    }

    final now = DateTime.now();
    var cursor = DateTime(now.year, now.month, now.day);
    String key(DateTime date) => date.toIso8601String().substring(0, 10);
    if (!activeDays.contains(key(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var streak = 0;
    while (activeDays.contains(key(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    final booksRead = secondsByBook.length;
    final completedResult = await db.rawQuery(
      'SELECT COUNT(*) AS count FROM reading_progress WHERE user_id = ? AND is_completed = 1',
      [userId],
    );
    final completedBooks = (completedResult.first['count'] as num?)?.toInt() ?? 0;

    final userRows = await db.query('users', where: 'id = ?', whereArgs: [userId], limit: 1);
    var ratingsCount = 0;
    final ratingUsername = username ??
        (userRows.isNotEmpty ? userRows.first['username']?.toString() : null);
    if (ratingUsername != null && ratingUsername.isNotEmpty) {
      final ratingRows = await db.rawQuery(
        'SELECT COUNT(*) AS count FROM ratings WHERE user_name = ? OR user_name = ?',
        [ratingUsername, displayName ?? ratingUsername],
      );
      ratingsCount = (ratingRows.first['count'] as num?)?.toInt() ?? 0;
    }

    final minutesRead = totalSeconds ~/ 60;
    // Stable, auditable XP: two points per real minute, plus book milestones.
    final xp = (minutesRead * 2) + (booksRead * 25) + (completedBooks * 50);
    return {
      'total_books_read': booksRead,
      'total_completed_books': completedBooks,
      'total_reading_seconds': totalSeconds,
      'total_minutes_read': minutesRead,
      'current_streak': streak,
      'total_ratings': ratingsCount,
      'read_at_night': readAtNight,
      'xp': xp,
    };
  }

  // ==================== دستاوردها ====================

  static Future<List<String>> getUnlockedAchievements(int userId) async {
    final db = await database;
    try {
      final rows = await db.query(
        'achievements',
        columns: ['achievement_id'],
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      return rows.map((r) => r['achievement_id'] as String).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> unlockAchievement(
      int userId, String achievementId) async {
    final db = await database;
    try {
      await db.insert(
        'achievements',
        {
          'user_id': userId,
          'achievement_id': achievementId,
          'unlocked_at': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>> getAchievements() async {
    final db = await database;
    try {
      return await db.query('achievements');
    } catch (_) {
      return [];
    }
  }

  // ==================== پیشرفت مطالعه ====================

  static Future<void> saveReadingProgress({
    required int userId,
    required int bookId,
    required int page,
    required int totalPages,
    required bool isCompleted,
  }) async {
    final db = await database;
    try {
      await db.insert(
        'reading_progress',
        {
          'user_id': userId,
          'book_id': bookId,
          'current_page': page,
          'total_pages': totalPages,
          'is_completed': isCompleted ? 1 : 0,
          'updated_at': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  static Future<int?> getReadingProgress({
    required int userId,
    required int bookId,
  }) async {
    final db = await database;
    try {
      final rows = await db.query(
        'reading_progress',
        where: 'user_id = ? AND book_id = ?',
        whereArgs: [userId, bookId],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return rows.first['current_page'] as int?;
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> getReadingProgressFull({
    required int userId,
    required int bookId,
  }) async {
    final db = await database;
    try {
      final rows = await db.query(
        'reading_progress',
        where: 'user_id = ? AND book_id = ?',
        whereArgs: [userId, bookId],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return Map<String, dynamic>.from(rows.first);
    } catch (_) {
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>> getAllReadingProgress(
      int userId) async {
    final db = await database;
    try {
      return await db.query(
        'reading_progress',
        where: 'user_id = ?',
        whereArgs: [userId],
        orderBy: 'updated_at DESC',
      );
    } catch (_) {
      return [];
    }
  }

  // ==================== نشانک‌ها ====================

  static Future<void> addBookmark({
    required int userId,
    required int bookId,
    required int page,
    String? note,
  }) async {
    final db = await database;
    try {
      await db.insert('bookmarks', {
        'user_id': userId,
        'book_id': bookId,
        'page': page,
        'note': note,
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>> getBookmarks({
    required int userId,
    required int bookId,
  }) async {
    final db = await database;
    try {
      return await db.query(
        'bookmarks',
        where: 'user_id = ? AND book_id = ?',
        whereArgs: [userId, bookId],
        orderBy: 'page ASC',
      );
    } catch (_) {
      return [];
    }
  }

  // ==================== صف همگام‌سازی ====================

  static Future<int> addToSyncQueue(String operation, String payload) async {
    final db = await database;
    try {
      return await db.insert('sync_queue', {
        'operation': operation,
        'payload': payload,
        'created_at': DateTime.now().toIso8601String(),
        'retry_count': 0,
      });
    } catch (_) {
      return -1;
    }
  }

  static Future<List<Map<String, dynamic>>> getSyncQueue() async {
    final db = await database;
    try {
      return await db.query('sync_queue', orderBy: 'created_at ASC');
    } catch (_) {
      return [];
    }
  }

  static Future<void> removeFromSyncQueue(int id) async {
    final db = await database;
    try {
      await db.delete('sync_queue', where: 'id = ?', whereArgs: [id]);
    } catch (_) {}
  }

  static Future<void> incrementSyncRetry(int id) async {
    final db = await database;
    try {
      await db.rawUpdate(
        'UPDATE sync_queue SET retry_count = retry_count + 1 WHERE id = ?',
        [id],
      );
    } catch (_) {}
  }

  static Future<void> clearSyncQueue() async {
    final db = await database;
    try {
      await db.delete('sync_queue');
    } catch (_) {}
  }

  // ==================== آمار کلی ====================

  static Future<Map<String, dynamic>> getOverallStats() async {
    final db = await database;
    final books = await db.rawQuery('SELECT COUNT(*) as count FROM books');
    final downloaded = await db.rawQuery(
        'SELECT COUNT(*) as count FROM books WHERE is_downloaded = 1');
    final users = await db.rawQuery('SELECT COUNT(*) as count FROM users');

    return {
      'total_books': (books.first['count'] as num?)?.toInt() ?? 0,
      'downloaded_books': (downloaded.first['count'] as num?)?.toInt() ?? 0,
      'total_users': (users.first['count'] as num?)?.toInt() ?? 0,
    };
  }

  // ==================== پاک‌سازی ====================

  static Future<void> clearAllData() async {
    final db = await database;
    await db.delete('user_activities');
    await db.delete('ratings');
    await db.delete('sync_queue');
    await db.delete('achievements');
    await db.delete('reading_progress');
    await db.delete('bookmarks');
  }

  static Future<void> deleteDatabaseFile() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);
    await deleteDatabase(path);
    _database = null;
  }

  static Future<void> close() async {
    if (_database != null && _database!.isOpen) {
      await _database!.close();
      _database = null;
    }
  }
}
