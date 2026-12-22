import 'dart:ui' show FontFeature;

import 'package:ad_shop_pos/data/services/category_service.dart';
import 'package:ad_shop_pos/app/theme/app_accent.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

// ═══════════════════════════════════════════════════════════════
//  DESIGN SYSTEM — Codynest POS
//  Source of truth: design-system/codynest-pos/MASTER.md
//
//  Direction: native & restrained — system font, neutral greys,
//  grouped lists, green only for actions and money.
// ═══════════════════════════════════════════════════════════════

/// Platform font: SF Pro on iOS, Roboto on Android. Null = system default.
const String? kAppFontFamily = null;

/// ── Spacing ──
/// 4pt grid. Every value is a multiple of 4.
class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 40;
  static const double massive = 48;

  /// Horizontal page gutter.
  static const double gutter = 16;

  /// Border radius scale
  static const double radiusXs = 4;
  static const double radiusSm = 6;
  static const double radiusMd = 10;
  static const double radiusLg = 12;
  static const double radiusXl = 14;
  static const double radiusFull = 9999;

  /// Bottom clearance every AppShell tab page leaves for the floating nav
  /// bar, so scrollable content and docked bars never sit underneath it.
  static const double navClearance = 24;
}

/// ── Colors ──
/// Semantic color tokens. Brand constants are mode-independent; text colors
/// are getters that resolve against the current theme mode.
class AppColors {
  // ── Brand ── the user-selectable accent (More → App color). Getters, not
  // constants, so the whole app follows the choice; default is the
  // Codynest green (5.4:1 on white).
  static Color get seed => AppAccent.current.light;
  static const Color seedBright = Color(0xFF16A34A); // charts only
  static Color get seedLight => AppAccent.current.tint; // selected backgrounds
  static Color get seedDark => AppAccent.current.deep;
  static Color get primaryOnDark => AppAccent.current.dark;

  /// Ink — the strong neutral used for hero/total cards and dark chrome.
  static const Color accent = Color(0xFF1C1C1E); // near-black ink
  static const Color accentLight = Color(0xFFE5E5EA);

  // ── Semantic ──
  static const Color success = Color(0xFF059669); // Emerald 600
  static const Color successLight = Color(0xFFECFDF5);
  static const Color warning = Color(0xFFD97706); // Amber 600 (text-safe)
  static const Color warningLight = Color(0xFFFEF3C7);
  static const Color danger = Color(0xFFDC2626); // Red 600

  /// Neutral toast background used by every Get.snackbar in the app.
  static const Color snackBar = Color(0xF2313134);
  static const Color dangerLight = Color(0xFFFEE2E2);
  static const Color info = Color(0xFF2563EB); // Blue 600
  static const Color infoLight = Color(0xFFDBEAFE);

  // ── Extended (data-viz only, never chrome) ──
  static const Color violet = Color(0xFF7C3AED);
  static const Color rose = Color(0xFFDB2777);

  // ── Surfaces ──
  static const Color surfaceLight = Color(0xFFF2F2F5); // grouped background
  static const Color surfaceDark = Color(0xFF000000);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color cardDark = Color(0xFF1C1C1E);
  static const Color mutedLight = Color(0xFFEBEBF0); // fields, segmented
  static const Color mutedDark = Color(0xFF2C2C2E);

  // ── Borders & Dividers ──
  static const Color borderLight = Color(0xFFDEDEE3); // hairline separators
  static const Color borderDark = Color(0xFF38383A);

  // ── Text (mode-aware) ──
  static bool get _dark => Get.isDarkMode;
  static Color get textPrimary =>
      _dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E);
  static Color get textSecondary =>
      _dark ? const Color(0xFF98989F) : const Color(0xFF6C6C72);
  static Color get textTertiary =>
      _dark ? const Color(0xFF636366) : const Color(0xFFA1A1A8);
  static const Color textOnPrimary = Color(0xFFFFFFFF);

  /// Mode-aware surface helpers.
  static Color get card => _dark ? cardDark : cardLight;
  static Color get muted => _dark ? mutedDark : mutedLight;
  static Color get border => _dark ? borderDark : borderLight;

  // ── Category colors ──
  static const Map<String, Color> category = {
    'Watches': Color(0xFF6366F1),
    'Caps': Color(0xFF0EA5E9),
    'Perfumes': Color(0xFFEC4899),
    'Glasses': Color(0xFF14B8A6),
  };

  static Color forCategory(String category) {
    try {
      final catController = Get.find<CategoryController>();
      return catController.colorFor(category);
    } catch (_) {}
    return AppColors.category[category] ?? AppColors.seed;
  }
}

/// ── Text helpers ──
class AppText {
  /// Tabular figures so prices and quantities line up in lists and totals.
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  /// Apply tabular figures to any style.
  static TextStyle? money(TextStyle? base) =>
      base?.copyWith(fontFeatures: tabular);
}

/// ── Elevation ──
/// Flat system: cards rely on borders; only floating UI gets real shadow.
class AppElevation {
  static const double none = 0;
  static const double sm = 1;
  static const double md = 2;
  static const double lg = 4;
  static const double xl = 8;

  static List<BoxShadow> shadow([double elevation = 2]) {
    if (elevation <= 2) {
      return [
        BoxShadow(
          color: const Color(0xFF0F172A).withValues(alpha: 0.04),
          blurRadius: 2,
          offset: const Offset(0, 1),
        ),
      ];
    }
    return [
      BoxShadow(
        color: const Color(0xFF0F172A).withValues(alpha: 0.08),
        blurRadius: elevation * 3,
        offset: Offset(0, elevation),
      ),
      BoxShadow(
        color: const Color(0xFF0F172A).withValues(alpha: 0.04),
        blurRadius: 2,
        offset: const Offset(0, 1),
      ),
    ];
  }
}

/// ── Duration ──
class AppDuration {
  static const Duration instant = Duration(milliseconds: 100);
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);
  static const Duration page = Duration(milliseconds: 300);
}

/// ── Theme ──
class AppTheme {
  // Built for the current accent; cached until the accent changes.
  static String? _builtFor;
  static ThemeData? _light, _dark;

  static void _ensure() {
    if (_builtFor == AppAccent.current.id) return;
    _light = _build(Brightness.light);
    _dark = _build(Brightness.dark);
    _builtFor = AppAccent.current.id;
  }

  static ThemeData get lightTheme {
    _ensure();
    return _light!;
  }

  static ThemeData get darkTheme {
    _ensure();
    return _dark!;
  }

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    final bg = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final card = isDark ? AppColors.cardDark : AppColors.cardLight;
    final muted = isDark ? AppColors.mutedDark : AppColors.mutedLight;
    final border = isDark ? AppColors.borderDark : AppColors.borderLight;
    final onSurface = isDark
        ? const Color(0xFFF2F2F7)
        : const Color(0xFF1C1C1E);
    final onSurfaceVariant = isDark
        ? const Color(0xFF98989F)
        : const Color(0xFF6C6C72);
    final primary = isDark ? AppColors.primaryOnDark : AppColors.seed;

    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.seed,
          brightness: brightness,
        ).copyWith(
          primary: primary,
          onPrimary: isDark ? AppAccent.current.onDark : Colors.white,
          primaryContainer: isDark
              ? AppAccent.current.darkTint
              : AppColors.seedLight,
          onPrimaryContainer: isDark
              ? AppAccent.current.dark
              : AppColors.seedDark,
          secondary: isDark ? const Color(0xFFE5E5EA) : AppColors.accent,
          onSecondary: isDark ? AppColors.accent : Colors.white,
          secondaryContainer: muted,
          onSecondaryContainer: onSurface,
          tertiary: AppColors.info,
          error: isDark ? const Color(0xFFF87171) : AppColors.danger,
          errorContainer: isDark
              ? const Color(0xFF450A0A)
              : AppColors.dangerLight,
          surface: card,
          onSurface: onSurface,
          onSurfaceVariant: onSurfaceVariant,
          surfaceContainerLowest: card,
          surfaceContainerLow: bg,
          surfaceContainer: muted,
          surfaceContainerHigh: muted,
          surfaceContainerHighest: isDark
              ? const Color(0xFF3A3A3C)
              : const Color(0xFFE3E3E8),
          outline: isDark ? const Color(0xFF48484A) : const Color(0xFFC7C7CC),
          outlineVariant: border,
          surfaceTint: Colors.transparent,
          shadow: const Color(0xFF0F172A),
        );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      fontFamily: kAppFontFamily,
      scaffoldBackgroundColor: bg,
      splashFactory: InkRipple.splashFactory,
      visualDensity: VisualDensity.standard,
    );

    final t = base.textTheme;
    TextStyle? s(
      TextStyle? x,
      double size,
      FontWeight w,
      double h, [
      double ls = 0,
    ]) => x?.copyWith(
      fontSize: size,
      fontWeight: w,
      height: h,
      letterSpacing: ls,
      color: onSurface,
    );

    final textTheme = t.copyWith(
      displayLarge: s(t.displayLarge, 40, FontWeight.w700, 1.1, -0.5),
      displayMedium: s(t.displayMedium, 34, FontWeight.w700, 1.15, -0.4),
      displaySmall: s(t.displaySmall, 30, FontWeight.w700, 1.2, -0.3),
      headlineLarge: s(t.headlineLarge, 28, FontWeight.w700, 1.25, -0.3),
      headlineMedium: s(t.headlineMedium, 24, FontWeight.w700, 1.25, -0.2),
      headlineSmall: s(t.headlineSmall, 22, FontWeight.w600, 1.3, -0.2),
      titleLarge: s(t.titleLarge, 20, FontWeight.w600, 1.3, -0.2),
      titleMedium: s(t.titleMedium, 16, FontWeight.w600, 1.4, -0.1),
      titleSmall: s(t.titleSmall, 14, FontWeight.w600, 1.4),
      bodyLarge: s(t.bodyLarge, 16, FontWeight.w400, 1.5),
      bodyMedium: s(t.bodyMedium, 14, FontWeight.w400, 1.5),
      bodySmall: t.bodySmall?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
        height: 1.45,
        color: onSurfaceVariant,
      ),
      labelLarge: s(t.labelLarge, 14, FontWeight.w600, 1.35, 0),
      labelMedium: s(t.labelMedium, 13, FontWeight.w600, 1.35, 0.1),
      labelSmall: t.labelSmall?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.35,
        letterSpacing: 0,
        color: onSurfaceVariant,
      ),
    );

    final radiusMd = BorderRadius.circular(AppSpacing.radiusMd);
    const buttonText = TextStyle(
      fontFamily: kAppFontFamily,
      fontWeight: FontWeight.w600,
      fontSize: 16,
      letterSpacing: -0.2,
    );
    // Secondary button fill: a step darker than input fields so it still
    // shows on the grey page background, not just on white cards/sheets.
    final secondaryFill = isDark
        ? const Color(0xFF3A3A3C)
        : const Color(0xFFE3E3E8);
    final disabledText = isDark
        ? const Color(0xFF636366)
        : const Color(0xFFAEAEB2);

    return base.copyWith(
      textTheme: textTheme,
      primaryTextTheme: textTheme,

      // ── App Bar ── flat, sits on the page background
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: bg,
        foregroundColor: onSurface,
        surfaceTintColor: Colors.transparent,
        titleSpacing: AppSpacing.gutter,
        iconTheme: IconThemeData(color: onSurface, size: 22),
        actionsIconTheme: IconThemeData(color: onSurfaceVariant, size: 22),
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),

      // ── Cards ──
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: card,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
      ),

      // ── Inputs ── filled muted, border only on focus/error
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: muted,
        isDense: true,
        contentPadding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          12,
          AppSpacing.lg,
          12,
        ),
        prefixIconColor: onSurfaceVariant,
        suffixIconColor: onSurfaceVariant,
        border: UnderlineInputBorder(
          borderRadius: radiusMd,
          borderSide: BorderSide.none,
        ),
        enabledBorder: UnderlineInputBorder(
          borderRadius: radiusMd,
          borderSide: BorderSide.none,
        ),
        disabledBorder: UnderlineInputBorder(
          borderRadius: radiusMd,
          borderSide: BorderSide.none,
        ),
        focusedBorder: UnderlineInputBorder(
          borderRadius: radiusMd,
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
        errorBorder: UnderlineInputBorder(
          borderRadius: radiusMd,
          borderSide: BorderSide(color: colorScheme.error),
        ),
        focusedErrorBorder: UnderlineInputBorder(
          borderRadius: radiusMd,
          borderSide: BorderSide(color: colorScheme.error, width: 1.5),
        ),
        labelStyle: TextStyle(
          color: onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
        floatingLabelStyle: TextStyle(
          color: onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
        hintStyle: TextStyle(
          color: isDark ? const Color(0xFF636366) : const Color(0xFF9A9AA0),
          fontWeight: FontWeight.w400,
        ),
        helperStyle: TextStyle(color: onSurfaceVariant, fontSize: 12),
        errorStyle: TextStyle(
          color: colorScheme.error,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),

      // ── Buttons ──
      // Primary = solid green. Secondary (OutlinedButton) = soft grey fill,
      // no border — reads as clearly less important than green without
      // looking like an input. Same height/corner/type for both so they pair
      // cleanly side by side (Cancel | Confirm).
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 50),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          shape: RoundedRectangleBorder(borderRadius: radiusMd),
          textStyle: buttonText,
          iconSize: 20,
          elevation: 0,
          disabledBackgroundColor: secondaryFill,
          disabledForegroundColor: disabledText,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(64, 50),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          elevation: 0,
          shadowColor: Colors.transparent,
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          disabledBackgroundColor: secondaryFill,
          disabledForegroundColor: disabledText,
          shape: RoundedRectangleBorder(borderRadius: radiusMd),
          textStyle: buttonText,
          iconSize: 20,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 50),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          backgroundColor: secondaryFill,
          foregroundColor: onSurface,
          disabledBackgroundColor: secondaryFill.withValues(alpha: 0.5),
          disabledForegroundColor: disabledText,
          side: BorderSide.none,
          shape: RoundedRectangleBorder(borderRadius: radiusMd),
          textStyle: buttonText,
          iconSize: 20,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 44),
          foregroundColor: primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          ),
          textStyle: const TextStyle(
            fontFamily: kAppFontFamily,
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
          shape: RoundedRectangleBorder(borderRadius: radiusMd),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          minimumSize: const Size(0, 44),
          selectedBackgroundColor: colorScheme.primaryContainer,
          selectedForegroundColor: colorScheme.onPrimaryContainer,
          side: BorderSide(color: border),
          shape: RoundedRectangleBorder(borderRadius: radiusMd),
          textStyle: const TextStyle(
            fontFamily: kAppFontFamily,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),

      // ── FAB ──
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 3,
        focusElevation: 3,
        hoverElevation: 4,
        highlightElevation: 2,
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        extendedTextStyle: buttonText,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        ),
      ),

      // ── Chips ── pill filters
      chipTheme: ChipThemeData(
        backgroundColor: card,
        selectedColor: colorScheme.primaryContainer,
        disabledColor: muted,
        labelStyle: TextStyle(
          fontFamily: kAppFontFamily,
          fontWeight: FontWeight.w500,
          fontSize: 14,
          color: onSurface,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: kAppFontFamily,
          fontWeight: FontWeight.w700,
          fontSize: 13,
          color: colorScheme.onPrimaryContainer,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        labelPadding: const EdgeInsets.symmetric(horizontal: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm + 2),
        ),
        side: BorderSide(color: border),
        showCheckmark: false,
      ),

      // ── Dialogs ──
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: onSurfaceVariant,
        ),
      ),

      // ── Lists ──
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        minVerticalPadding: AppSpacing.md,
        iconColor: onSurfaceVariant,
        titleTextStyle: textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 15,
        ),
        subtitleTextStyle: textTheme.bodySmall,
        shape: RoundedRectangleBorder(borderRadius: radiusMd),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        shape: const Border(),
        collapsedShape: const Border(),
        iconColor: primary,
        collapsedIconColor: onSurfaceVariant,
      ),

      // ── Dividers ──
      dividerTheme: DividerThemeData(color: border, space: 1, thickness: 1),

      // ── Tabs ──
      tabBarTheme: TabBarThemeData(
        labelColor: primary,
        unselectedLabelColor: onSurfaceVariant,
        indicatorColor: primary,
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: border,
        labelStyle: const TextStyle(
          fontFamily: kAppFontFamily,
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
        unselectedLabelStyle: const TextStyle(
          fontFamily: kAppFontFamily,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),

      // ── Toggles ──
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? primary : null,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.transparent : null,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),

      // ── Progress ──
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: muted,
        circularTrackColor: Colors.transparent,
      ),

      // ── SnackBar ──
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? const Color(0xFFF2F2F7) : AppColors.accent,
        contentTextStyle: TextStyle(
          fontFamily: kAppFontFamily,
          color: isDark ? AppColors.accent : Colors.white,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: isDark ? AppColors.seed : AppColors.primaryOnDark,
        shape: RoundedRectangleBorder(borderRadius: radiusMd),
      ),

      // ── Bottom Sheet ──
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        dragHandleColor: colorScheme.outline,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusXl),
          ),
        ),
      ),

      // ── Popup menus ──
      popupMenuTheme: PopupMenuThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: radiusMd,
          side: BorderSide(color: border),
        ),
        textStyle: textTheme.bodyMedium,
      ),

      // ── Tooltips ──
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFFF2F2F7) : AppColors.accent,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
        textStyle: TextStyle(
          fontFamily: kAppFontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: isDark ? AppColors.accent : Colors.white,
        ),
      ),

      // ── Badges ──
      badgeTheme: const BadgeThemeData(
        backgroundColor: AppColors.danger,
        textColor: Colors.white,
        textStyle: TextStyle(
          fontFamily: kAppFontFamily,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),

      // ── Navigation bar (docked) ──
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark
            ? const Color(0xFF121212)
            : const Color(0xFFF9F9FB),
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        elevation: 0,
        height: 60,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            size: 25,
            color: s.contains(WidgetState.selected)
                ? primary
                : onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            fontFamily: kAppFontFamily,
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: s.contains(WidgetState.selected)
                ? primary
                : onSurfaceVariant,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: card,
        indicatorColor: colorScheme.primaryContainer,
      ),
    );
  }
}
