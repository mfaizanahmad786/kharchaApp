import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/art_image.dart';
import '../../../data/models/models.dart';

/// A goal as a picture and a bar. Tapping it opens the goal.
class GoalCard extends StatelessWidget {
  const GoalCard({
    super.key,
    required this.goal,
    required this.background,
    required this.onTap,
  });

  static const height = 196.0;

  final Goal goal;
  final Color background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: background,
    borderRadius: BorderRadius.circular(28),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    goal.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.3,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${(goal.progress * 100).floor()}%',
                  style: const TextStyle(
                    fontSize: 16,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: AppColors.lime,
                  ),
                ),
              ],
            ),
            Expanded(
              child: FittedBox(
                child: ArtImage(
                  iconName: goal.iconName,
                  color: Colors.white,
                  size: 112,
                ),
              ),
            ),
            const SizedBox(height: 6),
            GoalBar(progress: goal.progress, height: 12),
          ],
        ),
      ),
    ),
  );
}

/// Lime on a translucent track, for dark and brand-blue grounds.
class GoalBar extends StatelessWidget {
  const GoalBar({super.key, required this.progress, required this.height});

  final double progress;
  final double height;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: progress),
        duration: Duration(milliseconds: still ? 0 : 450),
        curve: Curves.easeOutCubic,
        builder: (_, value, _) => LinearProgressIndicator(
          value: value,
          minHeight: height,
          borderRadius: BorderRadius.circular(height / 2),
          color: AppColors.lime,
          backgroundColor: Colors.white.withValues(alpha: 0.22),
        ),
      ),
    );
  }
}
