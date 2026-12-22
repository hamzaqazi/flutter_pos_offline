import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

/// A user-selectable main ("brand") color for the app.
///
/// Each accent is a hand-picked set rather than a computed one, so every
/// option keeps white button text readable (≥ 4.5:1 on [light]) and has a
/// lighter variant that reads well on the dark theme.
class AppAccent {
  const AppAccent({
    required this.id,
    required this.name,
    required this.light,
    required this.dark,
    required this.tint,
    required this.deep,
    required this.darkTint,
    required this.onDark,
  });

  final String id;
  final String name;

  /// Primary on light backgrounds (buttons, links, selected tab).
  final Color light;

  /// Primary on the dark theme (lighter so it stands out on black).
  final Color dark;

  /// Very light background for selected rows/chips (light theme).
  final Color tint;

  /// Deep shade for text on [tint].
  final Color deep;

  /// Selected-background on the dark theme.
  final Color darkTint;

  /// Text/icon color on top of [dark] buttons.
  final Color onDark;

  static const green = AppAccent(
    id: 'green',
    name: 'Green',
    light: Color(0xFF0B7A4B),
    dark: Color(0xFF3DD68C),
    tint: Color(0xFFE3F1EA),
    deep: Color(0xFF064A2D),
    darkTint: Color(0xFF123524),
    onDark: Color(0xFF00200F),
  );

  /// Presets, ordered by hue. Every one is hand-tuned so white button text
  /// stays readable (≥ 4.5:1).
  static const all = <AppAccent>[
    green,
    AppAccent(
      id: 'teal',
      name: 'Teal',
      light: Color(0xFF0F766E),
      dark: Color(0xFF2DD4BF),
      tint: Color(0xFFE0F2F0),
      deep: Color(0xFF08443F),
      darkTint: Color(0xFF0F3330),
      onDark: Color(0xFF00201D),
    ),
    AppAccent(
      id: 'cyan',
      name: 'Cyan',
      light: Color(0xFF0E7490),
      dark: Color(0xFF22D3EE),
      tint: Color(0xFFDFF3F7),
      deep: Color(0xFF08495B),
      darkTint: Color(0xFF0E3038),
      onDark: Color(0xFF00222B),
    ),
    AppAccent(
      id: 'sky',
      name: 'Sky',
      light: Color(0xFF0369A1),
      dark: Color(0xFF38BDF8),
      tint: Color(0xFFE0F0FA),
      deep: Color(0xFF03466B),
      darkTint: Color(0xFF0C2C40),
      onDark: Color(0xFF00253D),
    ),
    AppAccent(
      id: 'blue',
      name: 'Blue',
      light: Color(0xFF0A5BD3),
      dark: Color(0xFF5AA2FF),
      tint: Color(0xFFE3EEFC),
      deep: Color(0xFF063A86),
      darkTint: Color(0xFF10284D),
      onDark: Color(0xFF001A3F),
    ),
    AppAccent(
      id: 'navy',
      name: 'Navy',
      light: Color(0xFF1E3A8A),
      dark: Color(0xFF8AA8F0),
      tint: Color(0xFFE4E9F5),
      deep: Color(0xFF132558),
      darkTint: Color(0xFF172340),
      onDark: Color(0xFF0B1838),
    ),
    AppAccent(
      id: 'indigo',
      name: 'Indigo',
      light: Color(0xFF4F46E5),
      dark: Color(0xFF9D97FF),
      tint: Color(0xFFECEBFD),
      deep: Color(0xFF2E2793),
      darkTint: Color(0xFF221F4D),
      onDark: Color(0xFF140F45),
    ),
    AppAccent(
      id: 'purple',
      name: 'Purple',
      light: Color(0xFF7E22CE),
      dark: Color(0xFFC084FC),
      tint: Color(0xFFF2E8FC),
      deep: Color(0xFF4C1480),
      darkTint: Color(0xFF2C1846),
      onDark: Color(0xFF26063F),
    ),
    AppAccent(
      id: 'rose',
      name: 'Rose',
      light: Color(0xFFBE185D),
      dark: Color(0xFFF472B6),
      tint: Color(0xFFFBE7F0),
      deep: Color(0xFF74103A),
      darkTint: Color(0xFF3D1526),
      onDark: Color(0xFF3B0019),
    ),
    AppAccent(
      id: 'red',
      name: 'Red',
      light: Color(0xFFB91C1C),
      dark: Color(0xFFF87171),
      tint: Color(0xFFFBE4E4),
      deep: Color(0xFF741212),
      darkTint: Color(0xFF3D1616),
      onDark: Color(0xFF3B0000),
    ),
    AppAccent(
      id: 'orange',
      name: 'Orange',
      light: Color(0xFFC2410C),
      dark: Color(0xFFFB923C),
      tint: Color(0xFFFCEBE2),
      deep: Color(0xFF7A2907),
      darkTint: Color(0xFF3D2010),
      onDark: Color(0xFF3A1200),
    ),
    AppAccent(
      id: 'brown',
      name: 'Brown',
      light: Color(0xFF92400E),
      dark: Color(0xFFE8A66B),
      tint: Color(0xFFF5EAE0),
      deep: Color(0xFF5C2909),
      darkTint: Color(0xFF35210F),
      onDark: Color(0xFF2E1400),
    ),
    AppAccent(
      id: 'olive',
      name: 'Olive',
      light: Color(0xFF4D7C0F),
      dark: Color(0xFFA3D95B),
      tint: Color(0xFFEAF2DE),
      deep: Color(0xFF304F08),
      darkTint: Color(0xFF22300F),
      onDark: Color(0xFF182600),
    ),
    AppAccent(
      id: 'graphite',
      name: 'Graphite',
      light: Color(0xFF2C2C2E),
      dark: Color(0xFFE5E5EA),
      tint: Color(0xFFE8E8ED),
      deep: Color(0xFF000000),
      darkTint: Color(0xFF2C2C2E),
      onDark: Color(0xFF1C1C1E),
    ),
  ];

  static const _boxKey = 'theme_accent';

  /// The accent in use. Read by [AppColors] and [AppTheme].
  static AppAccent current = green;

  static const customPrefix = 'custom:';

  bool get isCustom => id.startsWith(customPrefix);

  static AppAccent byId(String? id) {
    if (id != null && id.startsWith(customPrefix)) {
      final v = int.tryParse(id.substring(customPrefix.length), radix: 16);
      if (v != null) return fromColor(Color(0xFF000000 | v));
    }
    return all.firstWhere((a) => a.id == id, orElse: () => green);
  }

  // ── Custom colors ──

  /// WCAG contrast ratio between two colors (1–21).
  static double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }

  /// Darkens [c] (keeping its hue) until white text on it is readable.
  static Color readableOnWhiteText(Color c) {
    var hsl = HSLColor.fromColor(c);
    while (contrast(hsl.toColor(), Colors.white) < 4.5 &&
        hsl.lightness > 0.05) {
      hsl = hsl.withLightness((hsl.lightness - 0.02).clamp(0.0, 1.0));
    }
    return hsl.toColor();
  }

  /// Builds a full accent from any color the user picks: the light-theme
  /// primary is darkened if needed for readable white text, and the other
  /// shades are derived from its hue.
  static AppAccent fromColor(Color picked) {
    final light = readableOnWhiteText(picked.withAlpha(0xFF));
    final h = HSLColor.fromColor(light);
    final sat = h.saturation;
    Color shade(double l, {double? s}) =>
        h.withLightness(l).withSaturation((s ?? sat).clamp(0.0, 1.0)).toColor();

    // Dark theme: lighten until it stands out on near-black.
    var dark = HSLColor.fromColor(light);
    const darkBg = Color(0xFF1C1C1E);
    while (contrast(dark.toColor(), darkBg) < 6 && dark.lightness < 0.9) {
      dark = dark.withLightness(dark.lightness + 0.02);
    }

    final hex = (light.toARGB32() & 0xFFFFFF)
        .toRadixString(16)
        .padLeft(6, '0')
        .toUpperCase();
    return AppAccent(
      id: '$customPrefix$hex',
      name: 'Custom',
      light: light,
      dark: dark.toColor(),
      tint: shade(0.94, s: sat * 0.6),
      deep: shade(0.22),
      darkTint: shade(0.16, s: sat * 0.5),
      onDark: shade(0.08),
    );
  }

  /// Restore the saved choice. Call once at startup, after the 'settings'
  /// Hive box is open and before the theme is built.
  static void loadSaved() {
    current = byId(Hive.box('settings').get(_boxKey) as String?);
  }

  static Future<void> save(AppAccent accent) async {
    current = accent;
    await Hive.box('settings').put(_boxKey, accent.id);
  }
}
