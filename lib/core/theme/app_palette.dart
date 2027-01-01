import 'package:flutter/material.dart';

import 'app_colors.dart';

/// The colours that differ between the light and dark appearances.
///
/// `AppColors` keeps everything that does not change — the brand ramp, the
/// header gradient and the category hues — because those are the same in both
/// appearances. Anything whose value depends on the surface behind it lives
/// here and is read from the theme, since a `static const` cannot adapt.
///
/// Read it as `context.palette`.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.brightness,
    required this.scaffold,
    required this.surface,
    required this.surfaceMuted,
    required this.track,
    required this.divider,
    required this.border,
    required this.borderSoft,
    required this.ink,
    required this.inkSoft,
    required this.inkFaint,
    required this.hero,
    required this.navBar,
    required this.accent,
    required this.accentText,
    required this.income,
    required this.expense,
    required this.badgeGreenBg,
    required this.badgeGreenFg,
    required this.badgeRedBg,
    required this.badgeRedFg,
    required this.incomeTint,
    required this.expenseTint,
    required this.chipBg,
    required this.chipBorder,
    required this.chipText,
    required this.cardShadow,
    required this.softShadow,
  });

  final Brightness brightness;

  final Color scaffold;
  final Color surface;
  final Color surfaceMuted;
  final Color track;
  final Color divider;
  final Color border;
  final Color borderSoft;

  final Color ink;
  final Color inkSoft;
  final Color inkFaint;

  /// The dark block at the top of Home, and the floating nav bar.
  final Color hero;
  final Color navBar;

  /// Brand blue as a fill under white text, and as text or an icon on a
  /// surface. They differ in the dark appearance, where the fill is too deep
  /// to read as text.
  final Color accent;
  final Color accentText;

  final Color income;
  final Color expense;
  final Color badgeGreenBg;
  final Color badgeGreenFg;
  final Color badgeRedBg;
  final Color badgeRedFg;
  final Color incomeTint;
  final Color expenseTint;

  final Color chipBg;
  final Color chipBorder;
  final Color chipText;

  final List<BoxShadow> cardShadow;
  final List<BoxShadow> softShadow;

  bool get isDark => brightness == Brightness.dark;

  /// A soft wash of [c] for the glyph tiles. In the dark appearance it blends
  /// toward the surface rather than toward white, or the tile glows.
  Color tint(Color c, {double alpha = 0.12}) =>
      Color.alphaBlend(c.withValues(alpha: alpha), surface);

  // ------------------------------------------------------------------ light

  static const light = AppPalette(
    brightness: Brightness.light,
    scaffold: Color(0xFFF3F4F8),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF3F4F8),
    track: Color(0xFFE1E4EE),
    divider: Color(0xFFE1E4EE),
    border: Color(0xFFE1E4EE),
    borderSoft: Color(0xFFD5D9E6),
    ink: Color(0xFF0B0D17),
    inkSoft: Color(0xFF5F6377),
    inkFaint: Color(0xFF656A7E),
    hero: Color(0xFF0B0D17),
    navBar: Color(0xFF0B0D17),
    accent: Color(0xFF3B40F2),
    accentText: Color(0xFF3B40F2),
    income: Color(0xFF0A7A4B),
    expense: Color(0xFFCC2440),
    badgeGreenBg: Color(0xFFD3F3E1),
    badgeGreenFg: Color(0xFF0A7A4B),
    badgeRedBg: Color(0xFFFDE8EB),
    badgeRedFg: Color(0xFFCC2440),
    incomeTint: Color(0xFFEAF3FF),
    expenseTint: Color(0xFFFDEDEC),
    chipBg: Color(0xFFE4F7EC),
    chipBorder: Color(0xFFB5E6CB),
    chipText: Color(0xFF0A7A4B),
    cardShadow: [
      BoxShadow(color: Color(0x0D1A1A2E), blurRadius: 18, offset: Offset(0, 6)),
    ],
    softShadow: [
      BoxShadow(color: Color(0x0A1A1A2E), blurRadius: 10, offset: Offset(0, 3)),
    ],
  );

  // ------------------------------------------------------------------- dark
  // Every foreground here clears 4.5:1 against both the card and the page.
  // Elevation reads through lightness, not shadow, so the shadows all but
  // disappear: a drop shadow on a dark ground only muddies the edge.

  static const dark = AppPalette(
    brightness: Brightness.dark,
    scaffold: Color(0xFF0B0D14),
    surface: Color(0xFF191C28),
    surfaceMuted: Color(0xFF232738),
    track: Color(0xFF2B2F40),
    divider: Color(0xFF2B2F40),
    border: Color(0xFF2B2F40),
    borderSoft: Color(0xFF3A3F54),
    ink: Color(0xFFF4F5FA),
    inkSoft: Color(0xFFA4A9BD),
    inkFaint: Color(0xFF9398AD),
    hero: Color(0xFF151824),
    navBar: Color(0xFF232738),
    accent: Color(0xFF5358F6),
    accentText: Color(0xFFA9ACFF),
    income: Color(0xFF6BE0A5),
    expense: Color(0xFFFF7A8A),
    badgeGreenBg: Color(0xFF12301F),
    badgeGreenFg: Color(0xFF6BE0A5),
    badgeRedBg: Color(0xFF351317),
    badgeRedFg: Color(0xFFFF7A8A),
    incomeTint: Color(0xFF14283D),
    expenseTint: Color(0xFF331A1D),
    chipBg: Color(0xFF12301F),
    chipBorder: Color(0xFF1F5138),
    chipText: Color(0xFF6BE0A5),
    cardShadow: [],
    softShadow: [],
  );

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    // The two appearances swap rather than cross-fade; a half-blended palette
    // is never a state the app should paint.
    if (other is! AppPalette) return this;
    return t < 0.5 ? this : other;
  }
}

extension AppPaletteX on BuildContext {
  /// The colours for the current appearance.
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.light;
}

/// Kept so the static brand ramp and the palette can be imported together.
typedef Brand = AppColors;
