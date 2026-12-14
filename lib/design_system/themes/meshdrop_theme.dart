import 'package:material_ui/material_ui.dart';

/// Vercel-inspired pure pitch black (#000000) & crisp white (#FFFFFF) color
/// tokens and large, smooth flowing Geist typography (100% offline bundled).
class MeshDropColors {
  MeshDropColors._();

  // Vercel Pitch Black Dark Palette (#000000 / #FFFFFF)
  static const Color darkBackground = Color(0xFF000000);
  static const Color darkSurface = Color(0xFF0A0A0A);
  static const Color darkSurfaceElevated = Color(0xFF141414);
  static const Color darkBorder = Color(0xFF222222);
  static const Color darkBorderSubtle = Color(0xFF181818);
  static const Color darkTextPrimary = Color(0xFFFFFFFF);
  static const Color darkTextSecondary = Color(0xFF8A8A8A);
  static const Color darkAccent = Color(0xFFFFFFFF);
  static const Color darkAccentSoft = Color(0xFFD4D4D4);

  // Vercel Crisp White Light Palette (#FFFFFF / #000000)
  static const Color lightBackground = Color(0xFFFFFFFF);
  static const Color lightSurface = Color(0xFFFAFAFA);
  static const Color lightSurfaceElevated = Color(0xFFF3F3F3);
  static const Color lightBorder = Color(0xFFE5E5E5);
  static const Color lightBorderSubtle = Color(0xFFEFEFEF);
  static const Color lightTextPrimary = Color(0xFF000000);
  static const Color lightTextSecondary = Color(0xFF666666);
  static const Color lightAccent = Color(0xFF000000);
  static const Color lightAccentSoft = Color(0xFF333333);

  // Restrained functional status indicators
  static const Color online = Color(0xFF22C55E);
  static const Color onlineLight = Color(0xFF16A34A);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);

  /// Bundled offline Vercel Geist Sans + clean system sans fallbacks.
  static const String fontFamily = 'Geist';
  static const List<String> fontFallback = <String>[
    'Inter',
    'SF Pro Display',
    'Adwaita Sans',
    'Roboto',
    'Segoe UI',
    'sans-serif',
  ];

  /// Bundled offline Vercel Geist Mono for fingerprints, ports, and code.
  static const String monoFontFamily = 'GeistMono';
}

class MeshDropTheme {
  MeshDropTheme._();

  static ThemeData dark({Color? accentColor, bool pureOledBlack = true}) {
    final accent = accentColor ?? MeshDropColors.darkAccent;
    final onAccent = accent.computeLuminance() > 0.5
        ? const Color(0xFF000000)
        : const Color(0xFFFFFFFF);
    final bg = pureOledBlack
        ? MeshDropColors.darkBackground
        : const Color(0xFF09090B);

    final colorScheme = ColorScheme.dark(
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: const Color(0xFF1A1A1A),
      onPrimaryContainer: const Color(0xFFFFFFFF),
      secondary: MeshDropColors.darkAccentSoft,
      onSecondary: const Color(0xFF000000),
      secondaryContainer: const Color(0xFF1A1A1A),
      onSecondaryContainer: const Color(0xFFFFFFFF),
      tertiary: MeshDropColors.online,
      onTertiary: const Color(0xFF000000),
      surface: MeshDropColors.darkSurface,
      onSurface: MeshDropColors.darkTextPrimary,
      onSurfaceVariant: MeshDropColors.darkTextSecondary,
      outline: MeshDropColors.darkBorder,
      outlineVariant: MeshDropColors.darkBorderSubtle,
      error: const Color(0xFFFF4545),
      onError: const Color(0xFF000000),
    );

    return _buildBaseTheme(
      colorScheme: colorScheme,
      scaffoldBackground: bg,
      cardBackground: MeshDropColors.darkSurface,
      elevatedBackground: MeshDropColors.darkSurfaceElevated,
      borderColor: MeshDropColors.darkBorder,
      textPrimary: MeshDropColors.darkTextPrimary,
      textSecondary: MeshDropColors.darkTextSecondary,
    );
  }

  static ThemeData light({Color? accentColor}) {
    final accent = (accentColor != null && accentColor.toARGB32() != 0xFFFFFFFF)
        ? accentColor
        : MeshDropColors.lightAccent;
    final onAccent = accent.computeLuminance() > 0.5
        ? const Color(0xFF000000)
        : const Color(0xFFFFFFFF);

    final colorScheme = ColorScheme.light(
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: const Color(0xFFEEEEEE),
      onPrimaryContainer: const Color(0xFF000000),
      secondary: MeshDropColors.lightAccentSoft,
      onSecondary: const Color(0xFFFFFFFF),
      secondaryContainer: const Color(0xFFEEEEEE),
      onSecondaryContainer: const Color(0xFF000000),
      tertiary: MeshDropColors.onlineLight,
      onTertiary: const Color(0xFFFFFFFF),
      surface: MeshDropColors.lightSurface,
      onSurface: MeshDropColors.lightTextPrimary,
      onSurfaceVariant: MeshDropColors.lightTextSecondary,
      outline: MeshDropColors.lightBorder,
      outlineVariant: MeshDropColors.lightBorderSubtle,
      error: MeshDropColors.error,
      onError: const Color(0xFFFFFFFF),
    );

    return _buildBaseTheme(
      colorScheme: colorScheme,
      scaffoldBackground: MeshDropColors.lightBackground,
      cardBackground: MeshDropColors.lightSurface,
      elevatedBackground: MeshDropColors.lightSurfaceElevated,
      borderColor: MeshDropColors.lightBorder,
      textPrimary: MeshDropColors.lightTextPrimary,
      textSecondary: MeshDropColors.lightTextSecondary,
    );
  }

  static ThemeData _buildBaseTheme({
    required ColorScheme colorScheme,
    required Color scaffoldBackground,
    required Color cardBackground,
    required Color elevatedBackground,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final isDark = colorScheme.brightness == Brightness.dark;
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBackground,
      fontFamily: MeshDropColors.fontFamily,
      fontFamilyFallback: MeshDropColors.fontFallback,
    );

    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 72,
        titleTextStyle: TextStyle(
          fontFamily: MeshDropColors.fontFamily,
          fontFamilyFallback: MeshDropColors.fontFallback,
          color: textPrimary,
          fontSize: 34,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardBackground,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: borderColor, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardBackground,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: borderColor),
        ),
        titleTextStyle: TextStyle(
          fontFamily: MeshDropColors.fontFamily,
          fontFamilyFallback: MeshDropColors.fontFallback,
          color: textPrimary,
          fontSize: 26,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.8,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: borderColor,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark
            ? const Color(0xFF141414)
            : const Color(0xFF000000),
        contentTextStyle: const TextStyle(
          fontFamily: MeshDropColors.fontFamily,
          color: Color(0xFFFFFFFF),
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: Colors.white.withValues(alpha: isDark ? 0.16 : 0.0),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: elevatedBackground,
        side: BorderSide(color: borderColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        labelStyle: TextStyle(
          fontFamily: MeshDropColors.fontFamily,
          color: textPrimary,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return colorScheme.onPrimary;
          }
          return textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return colorScheme.primary;
          }
          return elevatedBackground;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.transparent;
          }
          return borderColor;
        }),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colorScheme.primary,
        linearTrackColor: borderColor,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: elevatedBackground,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        labelStyle: TextStyle(color: textSecondary, fontSize: 15),
        hintStyle: TextStyle(color: textSecondary, fontSize: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
          textStyle: const TextStyle(
            fontFamily: MeshDropColors.fontFamily,
            fontWeight: FontWeight.w600,
            fontSize: 16,
            letterSpacing: -0.3,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          backgroundColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          side: BorderSide(color: borderColor, width: 1.1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
          textStyle: const TextStyle(
            fontFamily: MeshDropColors.fontFamily,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
            letterSpacing: -0.2,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: textPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
          textStyle: const TextStyle(
            fontFamily: MeshDropColors.fontFamily,
            fontWeight: FontWeight.w600,
            fontSize: 15,
            letterSpacing: -0.2,
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return colorScheme.primary;
            }
            return elevatedBackground;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return colorScheme.onPrimary;
            }
            return textPrimary;
          }),
          side: WidgetStatePropertyAll(BorderSide(color: borderColor)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(
              fontFamily: MeshDropColors.fontFamily,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      textTheme: base.textTheme.copyWith(
        displaySmall: TextStyle(
          fontFamily: MeshDropColors.fontFamily,
          fontFamilyFallback: MeshDropColors.fontFallback,
          fontSize: 44,
          fontWeight: FontWeight.w700,
          letterSpacing: -2.0,
          height: 1.04,
          color: textPrimary,
        ),
        headlineLarge: TextStyle(
          fontFamily: MeshDropColors.fontFamily,
          fontFamilyFallback: MeshDropColors.fontFallback,
          fontSize: 38,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.6,
          height: 1.08,
          color: textPrimary,
        ),
        headlineMedium: TextStyle(
          fontFamily: MeshDropColors.fontFamily,
          fontFamilyFallback: MeshDropColors.fontFallback,
          fontSize: 30,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.1,
          height: 1.14,
          color: textPrimary,
        ),
        titleLarge: TextStyle(
          fontFamily: MeshDropColors.fontFamily,
          fontFamilyFallback: MeshDropColors.fontFallback,
          fontSize: 24,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.7,
          height: 1.2,
          color: textPrimary,
        ),
        titleMedium: TextStyle(
          fontFamily: MeshDropColors.fontFamily,
          fontFamilyFallback: MeshDropColors.fontFallback,
          fontSize: 18.5,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.4,
          height: 1.28,
          color: textPrimary,
        ),
        bodyLarge: TextStyle(
          fontFamily: MeshDropColors.fontFamily,
          fontFamilyFallback: MeshDropColors.fontFallback,
          fontSize: 17,
          fontWeight: FontWeight.w400,
          letterSpacing: -0.2,
          height: 1.5,
          color: textPrimary,
        ),
        bodyMedium: TextStyle(
          fontFamily: MeshDropColors.fontFamily,
          fontFamilyFallback: MeshDropColors.fontFallback,
          fontSize: 16,
          fontWeight: FontWeight.w400,
          letterSpacing: -0.15,
          height: 1.5,
          color: textPrimary,
        ),
        bodySmall: TextStyle(
          fontFamily: MeshDropColors.fontFamily,
          fontFamilyFallback: MeshDropColors.fontFallback,
          fontSize: 14.5,
          fontWeight: FontWeight.w400,
          letterSpacing: -0.05,
          height: 1.45,
          color: textSecondary,
        ),
      ),
    );
  }
}
