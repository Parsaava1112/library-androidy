import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/database/db_helper.dart';
import '../../core/services/achievement_service.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/achievement_model.dart';
import '../../data/models/user_model.dart';
import '../../services/api_service.dart';
import '../widgets/animated_background.dart';
import '../widgets/dicebear_avatar.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  UserModel? _user;
  Map<String, dynamic> _stats = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    AchievementService.statsRevision.addListener(_onStatsRevision);
    _load();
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
      debugPrint('Profile stats refresh failed: $e');
    }
  }

  @override
  void dispose() {
    AchievementService.statsRevision.removeListener(_onStatsRevision);
    super.dispose();
  }

  Future<void> _load() async {
    final user = await ApiService.getCurrentUser();
    Map<String, dynamic> stats = {
      'total_books_read': 0,
      'total_minutes_read': 0,
      'current_streak': 0,
      'xp': 0,
    };
    if (user?.id != null) {
      await AchievementService.initialize(userId: user!.id);
      await AchievementService.checkAndUnlock(user.id!, username: user.username, displayName: user.name);
      stats = await DBHelper.getUserStats(user.id!, username: user.username, displayName: user.name);
    } else {
      await AchievementService.initialize();
    }
    if (!mounted) return;
    setState(() {
      _user = user;
      _stats = stats;
      _loading = false;
    });
  }

  int get _xp => (_stats['xp'] as num?)?.toInt() ?? 0;
  int get _level => AchievementService.levelForXp(_xp);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = context.watch<ThemeController>();

    return Scaffold(
      backgroundColor: theme.colorScheme.background,
      appBar: AppBar(
        title: Text('پروفایل من',
            style: GoogleFonts.vazirmatn(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(controller.isDark
                ? Icons.light_mode_rounded
                : Icons.dark_mode_rounded),
            onPressed: () => controller.toggle(),
          ),
        ],
      ),
      body: AnimatedBackground(
        blobCount: 4,
        intensity: 0.7,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                color: theme.colorScheme.primary,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _buildAvatarHeader(theme),
                    const SizedBox(height: 24),
                    _buildLevelCard(theme),
                    const SizedBox(height: 16),
                    _buildStatsGrid(theme),
                    const SizedBox(height: 24),
                    _buildBadgesSection(theme),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
      ),
    );
  }

  // ==================== Avatar Header ====================

  Widget _buildAvatarHeader(ThemeData theme) {
    return Column(
      children: [
        DiceBearAvatar(
          seed: _user?.avatarSeed ?? _user?.username ?? 'shahid',
          style: _user?.avatarStyle ?? 'adventurer',
          imageUrl: (_user?.avatarUrl?.trim().isNotEmpty ?? false)
              ? ApiService.resolveFileUrl(_user!.avatarUrl!)
              : null,
          size: 130,
          onTap: _showAvatarPicker,
        ).animate().scale(duration: 500.ms, curve: Curves.easeOutBack),
        const SizedBox(height: 16),
        Text(
          _user?.name ?? 'کاربر',
          style: GoogleFonts.vazirmatn(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: theme.colorScheme.onSurface,
          ),
        ).animate().fadeIn(delay: 200.ms),
        const SizedBox(height: 4),
        Text(
          'شناسه کاربری: ${_user?.username ?? '---'}',
          style: GoogleFonts.vazirmatn(
            fontSize: 13,
            color: theme.colorScheme.onSurface.withOpacity(0.6),
          ),
        ).animate().fadeIn(delay: 300.ms),
      ],
    );
  }

  // ==================== Level Card ====================

  Widget _buildLevelCard(ThemeData theme) {
    final xpInLevel = AchievementService.xpInCurrentLevel(_xp).toDouble();
    final xpNeeded = AchievementService.xpForLevel(_level).toDouble();
    final progress =
        xpNeeded > 0 ? (xpInLevel / xpNeeded).clamp(0.0, 1.0) : 0.0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            theme.colorScheme.primary,
            theme.colorScheme.secondary,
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
        children: [
          Row(
            children: [
              const Icon(Icons.emoji_events_rounded,
                  color: Colors.white, size: 32),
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
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress.toDouble(),
              minHeight: 10,
              backgroundColor: Colors.white.withOpacity(0.2),
              valueColor: const AlwaysStoppedAnimation(Colors.white),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${xpInLevel.toInt()} / ${xpNeeded.toInt()} XP تا سطح ${_level + 1}',
              style: GoogleFonts.vazirmatn(
                fontSize: 11,
                color: Colors.white.withOpacity(0.85),
              ),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(delay: 400.ms).slideY(begin: 0.15, end: 0);
  }

  // ==================== Stats Grid ====================

  Widget _buildStatsGrid(ThemeData theme) {
    final books = (_stats['total_books_read'] as num?)?.toInt() ?? 0;
    final minutes = (_stats['total_minutes_read'] as num?)?.toInt() ?? 0;
    final streak = (_stats['current_streak'] as num?)?.toInt() ?? 0;
    final ratings = (_stats['total_ratings'] as num?)?.toInt() ?? 0;

    return Column(
      children: [
        Row(
          children: [
            _statCard(
              theme,
              Icons.menu_book_rounded,
              'کتاب‌های خوانده',
              '$books',
              theme.colorScheme.primary,
            ),
            const SizedBox(width: 12),
            _statCard(
              theme,
              Icons.timer_rounded,
              'دقیقه مطالعه',
              '$minutes',
              Colors.orange,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _statCard(
              theme,
              Icons.local_fire_department_rounded,
              'استریک روزانه',
              '$streak',
              Colors.redAccent,
            ),
            const SizedBox(width: 12),
            _statCard(
              theme,
              Icons.star_rounded,
              'امتیازها',
              '$ratings',
              Colors.amber,
            ),
          ],
        ),
      ],
    ).animate().fadeIn(delay: 500.ms).slideY(begin: 0.15, end: 0);
  }

  Widget _statCard(
    ThemeData theme,
    IconData icon,
    String label,
    String value,
    Color color,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withOpacity(0.15), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: GoogleFonts.vazirmatn(
                fontSize: 22,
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

  // ==================== Badges ====================

  Widget _buildBadgesSection(ThemeData theme) {
    final unlocked =
        AchievementService.allAchievements.where((a) => a.isUnlocked).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.workspace_premium_rounded,
                color: theme.colorScheme.primary, size: 22),
            const SizedBox(width: 8),
            Text(
              'نشان‌های شما',
              style: GoogleFonts.vazirmatn(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${unlocked.length} / ${AchievementService.allAchievements.length}',
                style: GoogleFonts.vazirmatn(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (unlocked.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: theme.colorScheme.primary.withOpacity(0.15),
                style: BorderStyle.solid,
              ),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.emoji_events_outlined,
                  size: 50,
                  color: theme.colorScheme.primary.withOpacity(0.3),
                ),
                const SizedBox(height: 12),
                Text(
                  'هنوز نشانی کسب نکرده‌اید',
                  style: GoogleFonts.vazirmatn(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'با مطالعه کتاب، نشان‌های خود را باز کنید!',
                  style: GoogleFonts.vazirmatn(
                    fontSize: 12,
                    color: theme.colorScheme.onSurface.withOpacity(0.6),
                  ),
                ),
              ],
            ),
          )
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: unlocked.map((a) => _badgeChip(theme, a)).toList(),
          ),
      ],
    ).animate().fadeIn(delay: 600.ms);
  }

  Widget _badgeChip(ThemeData theme, AchievementModel a) {
    final color = AchievementService.colorForTier(a.tier);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withOpacity(0.2), color.withOpacity(0.08)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.4), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.2),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(a.icon, style: const TextStyle(fontSize: 22)),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                a.title,
                style: GoogleFonts.vazirmatn(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              Text(
                AchievementService.labelForTier(a.tier),
                style: GoogleFonts.vazirmatn(
                  fontSize: 10,
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==================== Avatar Picker ====================

  void _showAvatarPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => _AvatarPickerSheet(
        currentSeed: _user?.avatarSeed ?? _user?.username ?? 'shahid',
        currentStyle: _user?.avatarStyle ?? 'adventurer',
        currentImageUrl: (_user?.avatarUrl?.trim().isNotEmpty ?? false)
            ? ApiService.resolveFileUrl(_user!.avatarUrl!)
            : null,
        onSave: (seed, style, imagePath, clearUploadedImage) async {
          final user = _user;
          if (user?.id == null) return false;

          Map<String, dynamic> result;
          if (imagePath != null) {
            result = await ApiService.uploadUserAvatar(
              userId: user!.id!,
              filePath: imagePath,
            );
          } else {
            result = await ApiService.updateUserProfile(
              userId: user!.id!,
              avatarSeed: seed,
              avatarStyle: style,
              avatarUrl: clearUploadedImage ? '' : null,
            );
          }

          if (result['success'] == true) {
            final refreshed = await ApiService.getCurrentUser();
            if (mounted && refreshed != null) {
              setState(() => _user = refreshed);
            }
            return true;
          } else {
            if (mounted) {
              ScaffoldMessenger.of(this.context).showSnackBar(
                SnackBar(
                  content: Text(
                    result['error']?.toString() ?? 'ذخیره آواتار انجام نشد.',
                    style: GoogleFonts.vazirmatn(),
                  ),
                ),
              );
            }
            return false;
          }
        },
      ),
    );
  }
}

// ==================== Avatar Picker Sheet ====================

class _AvatarPickerSheet extends StatefulWidget {
  final String currentSeed;
  final String currentStyle;
  final String? currentImageUrl;
  final Future<bool> Function(
    String seed,
    String style,
    String? imagePath,
    bool clearUploadedImage,
  ) onSave;

  const _AvatarPickerSheet({
    required this.currentSeed,
    required this.currentStyle,
    required this.currentImageUrl,
    required this.onSave,
  });

  @override
  State<_AvatarPickerSheet> createState() => _AvatarPickerSheetState();
}

class _AvatarPickerSheetState extends State<_AvatarPickerSheet> {
  late String _style;
  late String _seed;
  String? _pickedImagePath;
  late bool _useUploadedImage;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _style = widget.currentStyle;
    _seed = widget.currentSeed;
    _useUploadedImage = widget.currentImageUrl != null;
  }

  Future<void> _pickFromGallery() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 86,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _pickedImagePath = picked.path;
        _useUploadedImage = true;
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('باز کردن گالری ناموفق بود: $error',
              style: GoogleFonts.vazirmatn()),
        ),
      );
    }
  }

  Widget _preview(double size) {
    if (_pickedImagePath != null) {
      return ClipOval(
        child: Image.file(
          File(_pickedImagePath!),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Icon(Icons.person, size: size * .6),
        ),
      );
    }
    if (_useUploadedImage && widget.currentImageUrl != null) {
      return ClipOval(
        child: Image.network(
          widget.currentImageUrl!,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => DiceBearAvatar(
            seed: _seed,
            style: _style,
            size: size,
          ),
        ),
      );
    }
    return DiceBearAvatar(seed: _seed, style: _style, size: size);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final saved = await widget.onSave(
        _seed,
        _style,
        _pickedImagePath,
        !_useUploadedImage && widget.currentImageUrl != null,
      );
      if (saved && mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: MediaQuery.of(context).size.height * 0.82,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface.withOpacity(0.2),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
            child: Row(
              children: [
                Text(
                  'انتخاب آواتار',
                  style: GoogleFonts.vazirmatn(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          'ذخیره',
                          style: GoogleFonts.vazirmatn(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                ),
              ],
            ),
          ),
          _preview(100),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _saving ? null : _pickFromGallery,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text('انتخاب از گالری', style: GoogleFonts.vazirmatn()),
                ),
                if (_useUploadedImage)
                  TextButton.icon(
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                              _useUploadedImage = false;
                              _pickedImagePath = null;
                            }),
                    icon: const Icon(Icons.face_retouching_natural),
                    label: Text('آواتارهای آماده', style: GoogleFonts.vazirmatn()),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Text(
              'یا یکی از آواتارهای آماده را انتخاب کنید',
              style: GoogleFonts.vazirmatn(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: DiceBearAvatar.availableStyles.length,
              itemBuilder: (context, i) {
                final style = DiceBearAvatar.availableStyles[i];
                final active = !_useUploadedImage && style == _style;
                return GestureDetector(
                  onTap: _saving
                      ? null
                      : () => setState(() {
                            _style = style;
                            _seed = DateTime.now().millisecondsSinceEpoch.toString();
                            _useUploadedImage = false;
                            _pickedImagePath = null;
                          }),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: active
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurface.withOpacity(0.1),
                        width: active ? 2.5 : 1,
                      ),
                      color: active
                          ? theme.colorScheme.primary.withOpacity(0.08)
                          : null,
                    ),
                    child: DiceBearAvatar(
                      seed: _seed,
                      style: style,
                      size: 60,
                      withBorder: false,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
