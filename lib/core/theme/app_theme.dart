import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppThemes {
  static const List<AppColorScheme> palettes = [
    // Default: Turquoise Green
    AppColorScheme(
      name: 'سبز فیروزه‌ای',
      primary: Color(0xFF008577),
      secondary: Color(0xFF4DB6AC),
      accent: Color(0xFF1DE9B6),
      surface: Color(0xFFE8F5F2),
      darkBg: Color(0xFF071F1D),
    ),

    AppColorScheme(
      name: 'نیلی شب',
      primary: Color(0xFF0D47A1),
      secondary: Color(0xFF64B5F6),
      accent: Color(0xFF00E5FF),
      surface: Color(0xFFE3F2FD),
      darkBg: Color(0xFF061423),
    ),

    AppColorScheme(
      name: 'بنفش سلطنتی',
      primary: Color(0xFF4A148C),
      secondary: Color(0xFFBA68C8),
      accent: Color(0xFFE040FB),
      surface: Color(0xFFF3E5F5),
      darkBg: Color(0xFF1A0B2E),
    ),

    AppColorScheme(
      name: 'قرمز عاشورا',
      primary: Color(0xFFB71C1C),
      secondary: Color(0xFFFF8A65),
      accent: Color(0xFFFFB300),
      surface: Color(0xFFFFEBEE),
      darkBg: Color(0xFF2A0A0A),
    ),

    AppColorScheme(
      name: 'فیروزه شرقی',
      primary: Color(0xFF00695C),
      secondary: Color(0xFF4DB6AC),
      accent: Color(0xFF1DE9B6),
      surface: Color(0xFFE0F2F1),
      darkBg: Color(0xFF04211E),
    ),

    AppColorScheme(
      name: 'طلایی کویر',
      primary: Color(0xFF8D6E63),
      secondary: Color(0xFFFFCA28),
      accent: Color(0xFFFF7043),
      surface: Color(0xFFFBE9E7),
      darkBg: Color(0xFF1C1410),
    ),
  ];

  static ThemeData buildTheme({
    required int paletteIndex,
    required Brightness brightness,
  }) {
    final safeIndex = paletteIndex.clamp(
      0,
      palettes.length - 1,
    );

    final p = palettes[safeIndex];
    final isDark = brightness == Brightness.dark;

    final background = isDark
        ? p.darkBg
        : p.surface;

    final surface = isDark
        ? const Color(0xFF142E2A)
        : const Color(0xFFFFFEFB);

    final scheme = ColorScheme.fromSeed(
      seedColor: p.primary,
      brightness: brightness,
    ).copyWith(
      primary: p.primary,
      secondary: p.secondary,
      tertiary: p.accent,
      surface: surface,
      onPrimary: Colors.white,
      onSecondary: const Color(0xFF102C28),
      onSurface: isDark
          ? const Color(0xFFE8F5F2)
          : const Color(0xFF203B36),
      surfaceVariant: isDark
          ? const Color(0xFF24433D)
          : const Color(0xFFDCEFEA),
      outline: isDark
          ? const Color(0xFF416B62)
          : const Color(0xFFB9D8D0),
    );

    final textTheme = GoogleFonts.vazirmatnTextTheme(
      isDark
          ? ThemeData.dark().textTheme
          : ThemeData.light().textTheme,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      fontFamily: GoogleFonts.vazirmatn().fontFamily,
      textTheme: textTheme,
      splashFactory: InkSparkle.splashFactory,

      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: true,
        scrolledUnderElevation: 0,
        titleTextStyle: GoogleFonts.vazirmatn(
          fontSize: 19,
          fontWeight: FontWeight.w800,
          color: scheme.onSurface,
        ),
      ),

      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(
            color: scheme.outline.withOpacity(.55),
          ),
        ),
        clipBehavior: Clip.antiAlias,
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: 22,
            vertical: 15,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(17),
          ),
          textStyle: GoogleFonts.vazirmatn(
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? Colors.white.withOpacity(.045)
            : Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(
            color: scheme.outline,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(
            color: scheme.outline.withOpacity(.7),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(
            color: scheme.secondary,
            width: 1.7,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: scheme.surfaceContainerHighest,
        selectedColor: scheme.primary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(30),
        ),
        side: BorderSide(
          color: scheme.outline.withOpacity(.5),
        ),
        labelStyle: GoogleFonts.vazirmatn(
          fontWeight: FontWeight.w600,
        ),
      ),

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: scheme.secondary.withOpacity(.22),
        elevation: 0,
        labelTextStyle:
            MaterialStateProperty.resolveWith((states) {
          return GoogleFonts.vazirmatn(
            fontSize: 10,
            fontWeight: states.contains(
              MaterialState.selected,
            )
                ? FontWeight.w800
                : FontWeight.w500,
          );
        }),
      ),

      snackBarTheme: SnackBarThemeData(
        backgroundColor: scheme.primary,
        contentTextStyle: GoogleFonts.vazirmatn(
          color: Colors.white,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),

      dividerTheme: DividerThemeData(
        color: scheme.outline.withOpacity(.55),
      ),
    );
  }
}

class AppColorScheme {
  final String name;
  final Color primary;
  final Color secondary;
  final Color accent;
  final Color surface;
  final Color darkBg;

  const AppColorScheme({
    required this.name,
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.surface,
    required this.darkBg,
  });
}