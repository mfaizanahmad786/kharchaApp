import 'package:flutter/material.dart';

import '../theme/app_art.dart';
import '../theme/app_icons.dart';
import '../theme/app_palette.dart';

/// A category's drawing at [size], or its tinted glyph when there is none.
class ArtImage extends StatelessWidget {
  const ArtImage({
    super.key,
    required this.iconName,
    required this.color,
    required this.size,
  });

  final String iconName;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = AppArt.assetFor(iconName);
    if (asset == null) {
      return SizedBox.square(
        dimension: size,
        child: Icon(
          AppIcons.byName(iconName),
          size: size * 0.62,
          color: context.palette.isDark
              ? Color.lerp(color, Colors.white, 0.35)
              : color,
        ),
      );
    }
    return Image.asset(
      asset,
      width: size,
      height: size,
      // Decode at the drawn size: the files are 600px and a list shows many.
      cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
      excludeFromSemantics: true,
    );
  }
}
