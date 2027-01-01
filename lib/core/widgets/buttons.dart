import 'package:flutter/material.dart';

import '../theme/app_palette.dart';

/// The full-width button that does the main thing on a screen or sheet.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.background,
    this.foreground = Colors.white,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color? background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: background ?? p.accent,
        foregroundColor: foreground,
        disabledBackgroundColor: p.track,
        disabledForegroundColor: p.inkSoft,
        minimumSize: const Size.fromHeight(58),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        textStyle: Theme.of(context).textTheme.titleMedium,
      ),
      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}

/// A quiet text button under a shortened list.
class ShowMoreButton extends StatelessWidget {
  const ShowMoreButton({
    super.key,
    required this.hidden,
    required this.expanded,
    required this.onPressed,
  });

  final int hidden;
  final bool expanded;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      child: Text(expanded ? 'Show fewer' : 'Show $hidden more'),
    ),
  );
}
