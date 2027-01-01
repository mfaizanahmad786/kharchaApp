import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_palette.dart';
import '../../data/models/models.dart';

/// A person's initial: lime when they owe the user, dark when the user owes
/// them, plain when nothing is owed.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar(this.ledger, {super.key, this.size = 50});

  final PersonLedger ledger;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (background, foreground) = switch (ledger.balance) {
      > 0 => (AppColors.lime, AppColors.night),
      < 0 when p.isDark => (p.accent, Colors.white),
      < 0 => (p.hero, Colors.white),
      _ => (p.track, p.ink),
    };
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: background, shape: BoxShape.circle),
        child: Text(
          ledger.person.initial,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: size * 0.38,
            fontWeight: FontWeight.w600,
            color: foreground,
          ),
        ),
      ),
    );
  }
}
