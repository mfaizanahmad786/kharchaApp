import 'package:flutter/material.dart';

import '../../core/theme/app_palette.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/art_image.dart';

/// One line in any list of money: the drawing, what it was, and how much.
class EntryRow extends StatelessWidget {
  const EntryRow({
    super.key,
    required this.iconName,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.amount,
    this.isIncome = false,
    this.onTap,
  });

  final String iconName;
  final Color color;
  final String title;
  final String subtitle;

  /// A magnitude, in paisa. Income is marked with a plus; spending is the
  /// ordinary case here and carries no sign.
  final int amount;
  final bool isIncome;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      container: true,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: ArtImage(iconName: iconName, color: color, size: 42),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: p.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AmountText(
                amount,
                showSign: isIncome,
                showSymbol: false,
                showDecimals: amount % 100 != 0,
                color: isIncome ? p.income : p.ink,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
