import 'package:flutter/foundation.dart';

import '../../data/models/book_model.dart';
import '../../data/models/user_model.dart';

/// وضعیت کاربر در لایه رابط کاربری.
/// این پروژه از package:provider استفاده می‌کند، نه Riverpod.
class UserProfileNotifier extends ChangeNotifier {
  UserModel? _user;

  UserModel? get user => _user;

  void setUser(UserModel user) {
    _user = user;
    notifyListeners();
  }

  void clearUser() {
    if (_user == null) return;
    _user = null;
    notifyListeners();
  }
}

/// مدیریت علاقه‌مندی‌ها در حافظه برنامه.
class FavoritesNotifier extends ChangeNotifier {
  final Set<int> _favoriteIds = <int>{};

  List<int> get favoriteIds => List<int>.unmodifiable(_favoriteIds);

  bool isFavorite(int bookId) => _favoriteIds.contains(bookId);

  void toggleFavorite(int bookId) {
    if (!_favoriteIds.add(bookId)) {
      _favoriteIds.remove(bookId);
    }
    notifyListeners();
  }

  void addFavorite(int bookId) {
    if (_favoriteIds.add(bookId)) notifyListeners();
  }

  void removeFavorite(int bookId) {
    if (_favoriteIds.remove(bookId)) notifyListeners();
  }

  void clear() {
    if (_favoriteIds.isEmpty) return;
    _favoriteIds.clear();
    notifyListeners();
  }
}

/// نگهدارنده ساده فهرست کتاب‌ها؛ داده اصلی از DBHelper و ApiService می‌آید.
class BooksNotifier extends ChangeNotifier {
  List<BookModel> _books = const <BookModel>[];

  List<BookModel> get books => List<BookModel>.unmodifiable(_books);

  void setBooks(List<BookModel> books) {
    _books = List<BookModel>.unmodifiable(books);
    notifyListeners();
  }

  void clear() {
    if (_books.isEmpty) return;
    _books = const <BookModel>[];
    notifyListeners();
  }
}
