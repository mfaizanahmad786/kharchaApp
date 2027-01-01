import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/utils/app_date.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/art_image.dart';
import '../../../data/repository/finance_repository.dart';

/// How a budget is going on a given day, in the order it gets worse.
enum BudgetPace {
  onTrack('On track'),
  fast('Going a bit fast'),
  nearLimit('Almost at your limit'),
  over('Over the limit');

  const BudgetPace(this.label);
  final String label;

  static BudgetPace of(BudgetStatus status, DateTime today) {
    if (status.isOver) return over;
    if (status.isNearLimit) return nearLimit;
    // One shop on the 1st is not a trend, so wait for a quarter to go, and
    // allow some slack over an even pace.
    final elapsed = today.day / AppDate.endOfMonth(today).day;
    final used = status.rawProgress;
    return used >= 0.25 && used > elapsed + 0.1 ? fast : onTrack;
  }
}

class BudgetRow extends ConsumerWidget {
  const BudgetRow({
    super.key,
    required this.status,
    required this.today,
    required this.onTap,
  });

  final BudgetStatus status;
  final DateTime today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final b = status.budget;
    final pace = BudgetPace.of(status, today);
    final color = switch (pace) {
      BudgetPace.onTrack => p.accentText,
      BudgetPace.fast => const Color(0xFFFFB020),
      BudgetPace.nearLimit => AppColors.warning,
      BudgetPace.over => p.expense,
    };
    const title = TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.2,
    );

    return Semantics(
      container: true,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              ArtImage(iconName: b.iconName, color: b.color, size: 46),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            b.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: title,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${ref.rupees(status.remaining.abs(), symbol: false)} '
                          '${status.isOver ? 'over' : 'left'}',
                          style: title,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ExcludeSemantics(
                      child: LinearProgressIndicator(
                        value: status.progress,
                        minHeight: 10,
                        borderRadius: BorderRadius.circular(5),
                        color: color,
                        backgroundColor: p.track,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      pace.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: pace == BudgetPace.over ? p.expense : p.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
