import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/art_image.dart';
import '../../../data/repository/finance_repository.dart';

/// A category's total for the month. Tapping it filters the list below.
class CategoryTile extends StatelessWidget {
  const CategoryTile({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final CategoryTotal item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              width: 2,
              color: selected
                  ? p.accentText
                  : p.accentText.withValues(alpha: 0),
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                right: 6,
                bottom: 2,
                child: ArtImage(
                  iconName: item.category.iconName,
                  color: item.category.color,
                  size: 88,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.category.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: p.inkSoft,
                      ),
                    ),
                    AmountText(
                      item.total,
                      showSymbol: false,
                      showDecimals: false,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.8,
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
