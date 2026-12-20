import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/theme/theme_controller.dart';
import '../../core/database/db_helper.dart';
import '../../core/services/achievement_service.dart';
import '../../data/models/book_model.dart';
import '../../data/models/user_model.dart';
import '../../services/api_service.dart';
import '../widgets/animated_background.dart';
import '../widgets/dicebear_avatar.dart';
import '../widgets/book_cover.dart';
import 'book_detail_screen.dart';
import 'profile_screen.dart';
import 'settings_screen.dart';
import 'achievements_screen.dart';
import 'ai_assistant_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<BookModel> _books = [];
  List<BookModel> _filteredBooks = [];

  UserModel? _user;
  Map<String, dynamic> _stats = {};

  bool _loading = true;

  String _selectedCategory = 'همه';

  final List<String> _categories = [
    'همه',
    'کتاب',
    'کتاب صوتی',
    'پادکست تصویری',
    'کتاب انگلیسی',
  ];

  @override
  void initState() {
    super.initState();
    AchievementService.statsRevision.addListener(_onStatsRevision);
    _loadAll();
  }

  void _onStatsRevision() {
    unawaited(_refreshStatsFromActivity());
  }

  Future<void> _refreshStatsFromActivity() async {
    final user = _user ?? await ApiService.getCurrentUser();
    if (user?.id == null) return;
    try {
      final stats = await DBHelper.getUserStats(
        user!.id!, username: user.username, displayName: user.name,
      );
      await AchievementService.checkAndUnlock(
        user.id!, username: user.username, displayName: user.name,
      );
      if (!mounted) return;
      setState(() => _stats = stats);
    } catch (e) {
      debugPrint('Live stats refresh failed: $e');
    }
  }

  @override
  void dispose() {
    AchievementService.statsRevision.removeListener(_onStatsRevision);
    super.dispose();
  }

  // ==================== Load Data ====================

  Future<void> _loadAll() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
    });

    try {
      List<BookModel> books = [];

      try {
        final serverAvailable = await ApiService.isServerAvailable();

        if (serverAvailable) {
          debugPrint('Server available. Fetching books...');

          books = await ApiService.fetchBooksAndCache();

          debugPrint('Books from server: ${books.length}');
        } else {
          debugPrint('Server unavailable. Using local database.');
        }
      } catch (e) {
        debugPrint('Server fetch error: $e');
      }

      // استفاده از دیتابیس محلی در صورت نبود کتاب از سرور
      if (books.isEmpty) {
        try {
          books = await DBHelper.getAllBooks();
          debugPrint('Books from local DB: ${books.length}');
        } catch (e) {
          debugPrint('Local DB error: $e');
        }
      }

      final user = await ApiService.getCurrentUser();
      await AchievementService.initialize(userId: user?.id);

      Map<String, dynamic> stats = {
        'total_books_read': 0,
        'total_minutes_read': 0,
        'current_streak': 0,
        'xp': 0,
      };

      if (user?.id != null) {
        try {
          stats = await DBHelper.getUserStats(user!.id!, username: user.username, displayName: user.name);

          await AchievementService.checkAndUnlock(user.id!, username: user.username, displayName: user.name);
        } catch (e) {
          debugPrint('Stats loading error: $e');
        }
      }

      if (!mounted) return;

      setState(() {
        _books = books;
        _user = user;
        _stats = stats;

        _applyFilter();

        _loading = false;
      });
    } catch (e) {
      debugPrint('Home loading error: $e');

      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  // ==================== Filtering ====================

  void _applyFilter() {
    if (_selectedCategory == 'همه') {
      _filteredBooks = List<BookModel>.from(_books);
    } else if (_selectedCategory == 'کتاب انگلیسی') {
      _filteredBooks = _books
          .where((book) => book.language.toLowerCase() == 'en')
          .toList();
    } else {
      final type = _getTypeFromCategory(_selectedCategory);

      _filteredBooks = _books
          .where((book) => book.type.toLowerCase() == type)
          .toList();
    }
  }

  void _filterBooks(String category) {
    setState(() {
      _selectedCategory = category;
      _applyFilter();
    });
  }

  String _getTypeFromCategory(String category) {
    switch (category) {
      case 'کتاب':
        return 'pdf';

      case 'کتاب صوتی':
        return 'audio';
      case 'پادکست تصویری':
        return 'video';
      default:
        return 'pdf';
    }
  }

  // ==================== XP and Level ====================

  int get _xp {
    return (_stats['xp'] as num?)?.toInt() ?? 0;
  }

  int get _level {
    return AchievementService.levelForXp(_xp);
  }

  // ==================== Manual Sync ====================

  Future<void> _manualSync() async {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              'در حال همگام‌سازی...',
              style: GoogleFonts.vazirmatn(),
            ),
          ],
        ),
        duration: const Duration(seconds: 2),
      ),
    );

    await _loadAll();

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: Colors.white,
            ),
            const SizedBox(width: 10),
            Text(
              '${_books.length} اثر بارگذاری شد',
              style: GoogleFonts.vazirmatn(),
            ),
          ],
        ),
        backgroundColor: Colors.green.shade700,
      ),
    );
  }

  // ==================== Build ====================

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final themeController = context.watch<ThemeController>();

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,

      // دکمه همگام‌سازی در گوشه پایین صفحه و بالاتر از نوار ناوبری قرار می‌گیرد.
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 76),
        child: FloatingActionButton(
          onPressed: _manualSync,
          backgroundColor: theme.colorScheme.primary,
          tooltip: 'همگام‌سازی با سرور',
          elevation: 6,
          child: const Icon(
            Icons.sync_rounded,
            color: Colors.white,
          ),
        ),
      ),

      body: AnimatedBackground(
        blobCount: 5,
        intensity: 0.8,
        child: SafeArea(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(),
                )
              : RefreshIndicator(
                  onRefresh: _loadAll,
                  color: theme.colorScheme.primary,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      _buildAppBar(theme, themeController),
                      _buildWelcomeBanner(theme),
                      _buildAiSpotlight(theme),
                      _buildStatsRow(theme),
                      _buildCategoryChips(theme),
                      _buildBookList(theme),
                      const SliverToBoxAdapter(
                        child: SizedBox(height: 100),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildAiSpotlight(ThemeData theme) {
    final cs = theme.colorScheme;
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AiAssistantScreen()),
            ),
            child: Ink(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [
                    cs.primary.withOpacity(.98),
                    cs.primary.withOpacity(.86),
                    cs.tertiary.withOpacity(.85),
                  ],
                ),
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: cs.primary.withOpacity(.18),
                    blurRadius: 18,
                    offset: const Offset(0, 7),
                  ),
                ],
              ),
              child: Row(children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(.17),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withOpacity(.2)),
                  ),
                  child: const Icon(Icons.auto_awesome_rounded,
                      color: Colors.white, size: 26),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('همراه هوشمند مطالعه',
                        style: GoogleFonts.vazirmatn(
                          color: Colors.white, fontSize: 14,
                          fontWeight: FontWeight.w900)),
                      const SizedBox(height: 3),
                      Text('هر چیزی می‌خواهی بپرس؛ از کتاب‌ها تا درس‌ها',
                        maxLines: 2,
                        style: GoogleFonts.vazirmatn(
                          color: Colors.white.withOpacity(.86), fontSize: 10.5)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.arrow_back_ios_new_rounded,
                    color: Colors.white, size: 16),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  // ==================== AppBar ====================

  Widget _buildAppBar(
    ThemeData theme,
    ThemeController themeController,
  ) {
    return SliverAppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      floating: true,
      pinned: false,
      expandedHeight: 80,

      flexibleSpace: FlexibleSpaceBar(
        titlePadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 8,
        ),

        title: Row(
          children: [
            DiceBearAvatar(
              seed: _user?.avatarSeed ?? _user?.username ?? 'shahid',
              style: _user?.avatarStyle ?? 'adventurer',
              size: 40,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ProfileScreen(),
                  ),
                ).then((_) => _loadAll());
              },
            ),

            const SizedBox(width: 12),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'سلام، ${_user?.name.split(' ').first ?? 'کاربر'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.vazirmatn(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),

                  Text(
                    'کتابخانه شهید بهشتی',
                    style: GoogleFonts.vazirmatn(
                      fontSize: 11,
                      color: theme.colorScheme.onSurface.withOpacity(0.6),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),

      actions: [
        IconButton(
          tooltip: 'تغییر پوسته',
          icon: Icon(
            themeController.isDark
                ? Icons.light_mode_rounded
                : Icons.dark_mode_rounded,
            color: theme.colorScheme.onSurface,
          ),
          onPressed: () => themeController.toggle(),
        ),

        IconButton(
          tooltip: 'تنظیمات',
          icon: Icon(
            Icons.settings_rounded,
            color: theme.colorScheme.onSurface,
          ),
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const SettingsScreen(),
              ),
            );
          },
        ),
      ],
    );
  }

  // ==================== Welcome Banner ====================

  Widget _buildWelcomeBanner(ThemeData theme) {
    final xpInLevel =
        AchievementService.xpInCurrentLevel(_xp).toDouble();

    final xpNeeded =
        AchievementService.xpForLevel(_level).toDouble();

    final progress = xpNeeded > 0
        ? (xpInLevel / xpNeeded).clamp(0.0, 1.0)
        : 0.0;

    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Container(
          padding: const EdgeInsets.all(20),

          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [
                theme.colorScheme.primary,
                theme.colorScheme.primary.withOpacity(0.75),
                theme.colorScheme.secondary.withOpacity(0.9),
              ],
            ),

            borderRadius: BorderRadius.circular(24),

            boxShadow: [
              BoxShadow(
                color: theme.colorScheme.primary.withOpacity(0.3),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.25),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.auto_awesome,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'سطح $_level',
                          style: GoogleFonts.vazirmatn(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),

                        Text(
                          '$_xp XP کل',
                          style: GoogleFonts.vazirmatn(
                            fontSize: 12,
                            color: Colors.white.withOpacity(0.85),
                          ),
                        ),
                      ],
                    ),
                  ),

                  _bannerButton(
                    icon: Icons.workspace_premium_rounded,
                    tooltip: 'دستاوردها',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AchievementsScreen(),
                        ),
                      ).then((_) => _loadAll());
                    },
                  ),

                ],
              ),

              const SizedBox(height: 16),

              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  backgroundColor: Colors.white.withOpacity(0.2),
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              ),

              const SizedBox(height: 8),

              Text(
                '${xpInLevel.toInt()} / ${xpNeeded.toInt()} XP تا سطح ${_level + 1}',
                style: GoogleFonts.vazirmatn(
                  fontSize: 11,
                  color: Colors.white.withOpacity(0.85),
                ),
              ),
            ],
          ),
        )
            .animate()
            .fadeIn(duration: 500.ms)
            .slideY(
              begin: 0.15,
              end: 0,
              curve: Curves.easeOutCubic,
            ),
      ),
    );
  }

  Widget _bannerButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.25),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            icon,
            color: Colors.white,
            size: 22,
          ),
        ),
      ),
    );
  }

  // ==================== Stats Row ====================

  Widget _buildStatsRow(ThemeData theme) {
    final booksRead =
        (_stats['total_books_read'] as num?)?.toInt() ?? 0;

    final minutes =
        (_stats['total_minutes_read'] as num?)?.toInt() ?? 0;

    final streak =
        (_stats['current_streak'] as num?)?.toInt() ?? 0;

    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 8,
        ),
        child: Row(
          children: [
            _statCard(
              theme,
              icon: Icons.menu_book_rounded,
              label: 'کتاب',
              value: '$booksRead',
              color: theme.colorScheme.primary,
            ),

            const SizedBox(width: 12),

            _statCard(
              theme,
              icon: Icons.timer_rounded,
              label: 'دقیقه',
              value: '$minutes',
              color: Colors.orange,
            ),

            const SizedBox(width: 12),

            _statCard(
              theme,
              icon: Icons.local_fire_department_rounded,
              label: 'استریک',
              value: '$streak',
              color: Colors.redAccent,
            ),
          ],
        )
            .animate()
            .fadeIn(delay: 100.ms, duration: 500.ms)
            .slideY(begin: 0.15, end: 0),
      ),
    );
  }

  Widget _statCard(
    ThemeData theme, {
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          vertical: 16,
          horizontal: 8,
        ),

        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: color.withOpacity(0.15),
            width: 1.5,
          ),

          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),

        child: Column(
          children: [
            Icon(
              icon,
              color: color,
              size: 26,
            ),

            const SizedBox(height: 8),

            Text(
              value,
              style: GoogleFonts.vazirmatn(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: theme.colorScheme.onSurface,
              ),
            ),

            Text(
              label,
              style: GoogleFonts.vazirmatn(
                fontSize: 11,
                color: theme.colorScheme.onSurface.withOpacity(0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== Category Chips ====================

  Widget _buildCategoryChips(ThemeData theme) {
    return SliverToBoxAdapter(
      child: SizedBox(
        height: 60,

        child: ListView.builder(
          scrollDirection: Axis.horizontal,

          padding: const EdgeInsets.symmetric(horizontal: 16),

          itemCount: _categories.length,

          itemBuilder: (context, index) {
            final category = _categories[index];

            final active = _selectedCategory == category;

            final isEnglish = category == 'کتاب انگلیسی';

            final activeColor = isEnglish
                ? const Color(0xFF1976D2)
                : theme.colorScheme.primary;

            return Padding(
              padding: const EdgeInsets.only(
                left: 8,
                top: 8,
                bottom: 8,
              ),

              child: ChoiceChip(
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isEnglish) ...[
                      Icon(
                        Icons.language_rounded,
                        size: 14,
                        color: active ? Colors.white : activeColor,
                      ),
                      const SizedBox(width: 4),
                    ],

                    Text(category),
                  ],
                ),

                selected: active,

                onSelected: (_) => _filterBooks(category),

                labelStyle: GoogleFonts.vazirmatn(
                  color: active
                      ? Colors.white
                      : theme.colorScheme.onSurface,
                  fontWeight:
                      active ? FontWeight.bold : FontWeight.normal,
                  fontSize: 13,
                ),

                selectedColor: activeColor,
                backgroundColor: theme.colorScheme.surface,

                side: BorderSide(
                  color: active
                      ? activeColor
                      : activeColor.withOpacity(0.25),
                ),

                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // ==================== Book List ====================

  Widget _buildBookList(ThemeData theme) {
    if (_filteredBooks.isEmpty) {
      final isEnglish = _selectedCategory == 'کتاب انگلیسی';

      return SliverFillRemaining(
        hasScrollBody: false,

        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),

            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isEnglish
                      ? Icons.translate_rounded
                      : Icons.menu_book_outlined,
                  size: 80,
                  color: theme.colorScheme.primary.withOpacity(0.3),
                ),

                const SizedBox(height: 16),

                Text(
                  isEnglish
                      ? 'هنوز کتاب انگلیسی اضافه نشده'
                      : 'کتابی یافت نشد',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.vazirmatn(
                    fontSize: 16,
                    color: theme.colorScheme.onSurface.withOpacity(0.6),
                  ),
                ),

                const SizedBox(height: 12),

                ElevatedButton.icon(
                  onPressed: _manualSync,

                  icon: const Icon(Icons.sync_rounded),

                  label: Text(
                    'همگام‌سازی با سرور',
                    style: GoogleFonts.vazirmatn(),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.all(16),

      sliver: SliverList.builder(
        itemCount: _filteredBooks.length,

        itemBuilder: (context, index) {
          final book = _filteredBooks[index];

          return _BookCard(
            key: ValueKey('book_card_${book.id ?? book.serverId ?? index}'),

            book: book,

            index: index,

            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => BookDetailScreen(book: book),
                ),
              );

              if (mounted) {
                await _loadAll();
              }
            },
          );
        },
      ),
    );
  }
}

// ======================================================
// Book Card
// ======================================================

class _BookCard extends StatelessWidget {
  final BookModel book;
  final int index;
  final VoidCallback onTap;

  const _BookCard({
    super.key,
    required this.book,
    required this.index,
    required this.onTap,
  });

  // ==================== Book Color ====================

  Color _color(ThemeData theme) {
    if (book.language.toLowerCase() == 'en') {
      return const Color(0xFF1976D2);
    }

    switch (book.type.toLowerCase()) {
      case 'pdf':
        return theme.colorScheme.primary;

      case 'audio':
        return Colors.orange;
      case 'video':
        return Colors.redAccent;
      default:
        return theme.colorScheme.primary;
    }
  }

  // ==================== Book Cover ====================

  Widget _buildCover(Color color) {
    final hasLevel =
        book.language.toLowerCase() == 'en' &&
        book.level != null &&
        book.level!.isNotEmpty;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        BookCover(
          book: book,
          width: 64,
          height: 84,
          radius: 14,
          baseUrl: ApiService.fileBaseUrl,
        ),

        if (hasLevel)
          Positioned(
            bottom: 2,
            left: 2,

            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 5,
                vertical: 2,
              ),

              decoration: BoxDecoration(
                color: Color(book.levelColorValue),
                borderRadius: BorderRadius.circular(6),

                boxShadow: [
                  BoxShadow(
                    color: Color(book.levelColorValue).withOpacity(0.5),
                    blurRadius: 4,
                  ),
                ],
              ),

              child: Text(
                book.levelLabelFa,
                style: GoogleFonts.vazirmatn(
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ==================== Build ====================

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final color = _color(theme);

    final isEnglish = book.language.toLowerCase() == 'en';

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),

      child: Material(
        color: Colors.transparent,

        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),

          child: Container(
            padding: const EdgeInsets.all(14),

            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(20),

              border: Border.all(
                color: color.withOpacity(0.15),
                width: 1.5,
              ),

              boxShadow: [
                BoxShadow(
                  color: color.withOpacity(0.08),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),

            child: Row(
              children: [
                Hero(
                  tag: 'book_cover_${book.id ?? book.serverId ?? book.title}',
                  child: _buildCover(color),
                ),

                const SizedBox(width: 14),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Book title
                      Row(
                        children: [
                          if (isEnglish) ...[
                            Icon(
                              Icons.language_rounded,
                              size: 14,
                              color: color,
                            ),

                            const SizedBox(width: 4),
                          ],

                          Expanded(
                            child: Text(
                              book.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,

                              style: GoogleFonts.vazirmatn(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 4),

                      // Author
                      Text(
                        book.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,

                        style: GoogleFonts.vazirmatn(
                          fontSize: 12,
                          color:
                              theme.colorScheme.onSurface.withOpacity(0.6),
                        ),
                      ),

                      const SizedBox(height: 8),

                      // Rating and download status
                      Row(
                        children: [
                          Icon(
                            Icons.star_rounded,
                            color: theme.colorScheme.secondary,
                            size: 16,
                          ),

                          const SizedBox(width: 4),

                          Text(
                            book.rating.toStringAsFixed(1),

                            style: GoogleFonts.vazirmatn(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),

                          const SizedBox(width: 4),

                          Text(
                            '(${book.ratingCount})',

                            style: GoogleFonts.vazirmatn(
                              fontSize: 11,
                              color: theme.colorScheme.onSurface
                                  .withOpacity(0.5),
                            ),
                          ),

                          const Spacer(),

                          if (book.isDownloaded)
                            Icon(
                              Icons.download_done_rounded,
                              color: color,
                              size: 18,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 8),

                Icon(
                  Icons.arrow_back_ios_rounded,
                  size: 16,
                  color: theme.colorScheme.onSurface.withOpacity(0.3),
                ),
              ],
            ),
          ),
        ),
      ),
    )
        .animate()
        .fadeIn(
          delay: (60 * index).ms,
          duration: 400.ms,
        )
        .slideX(
          begin: 0.1,
          end: 0,
          curve: Curves.easeOutCubic,
        );
  }
}
