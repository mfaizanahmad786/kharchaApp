import 'package:flutter/material.dart';

/// Colours that are the same in both appearances.
///
/// Anything whose value depends on the surface behind it — ink, surfaces,
/// borders, shadows, the positive and negative hues — lives in [AppPalette]
/// and is read from the theme as `context.palette`.
abstract final class AppColors {
  // Brand. White on [brand] is 6.6:1 and [night] on [lime] is 16:1.
  static const brand = Color(0xFF3B40F2);
  static const brandDark = Color(0xFF2528B8);
  static const brandSoft = Color(0xFFDFE1FF);

  /// The one loud accent: "today", the add button, progress. It only ever
  /// carries [night] text, and is never text itself on a light surface.
  static const lime = Color(0xFFD8F84E);

  /// Near-black used for the hero, the nav bar and text on [lime].
  static const night = Color(0xFF0B0D17);

  /// Secondary text on [night] and on the dark hero.
  static const onNightSoft = Color(0xFFC9CCDC);

  // The month dial.
  static const dialPast = Color(0xFF8C90FF);
  static const dialPlanned = Color(0xFFFF9E5E);

  static const headerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [brandDark, brand],
  );

  /// Warning state on goals and budgets.
  static const warning = Color(0xFFE8743B);

  /// Category accents. A chart needs distinct hues whatever the brand is, so
  /// these stay fixed; a category's own colour is user data besides.
  static const catPurple = Color(0xFF8B5CF6);
  static const catBlue = Color(0xFF4A9BF0);
  static const catGreen = Color(0xFF4CBF7F);
  static const catOrange = Color(0xFFE8743B);
  static const catPink = Color(0xFFEC6A9C);
  static const catTeal = Color(0xFF2CBFBF);
  static const catAmber = Color(0xFFF0B429);
  static const catIndigo = Color(0xFF5B6CF0);

  static const chartPalette = <Color>[
    catPurple,
    catBlue,
    catGreen,
    catOrange,
    catPink,
    catTeal,
    catAmber,
    catIndigo,
  ];
}
