import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_palette.dart';

const double _barHeight = 70;

/// Gap between the bar and the edges of the screen.
const double _margin = 16;

/// Space a scrolling screen leaves so its last row clears the floating bar,
/// including a device's own bottom inset.
const double kNavBarScrollPadding = 132;

class NavDestination {
  const NavDestination(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const navDestinations = <NavDestination>[
  NavDestination('Home', Icons.home_outlined, Icons.home_rounded),
  NavDestination('Spending', Icons.bar_chart_rounded, Icons.bar_chart_rounded),
  NavDestination(
    'Plan',
    Icons.track_changes_rounded,
    Icons.track_changes_rounded,
  ),
  NavDestination('Udhaar', Icons.people_outline_rounded, Icons.people_rounded),
];

/// The floating dark bar, with the lime add button in the middle. Content
/// fades out behind it rather than being cut off.
class KharchaBottomNav extends StatelessWidget {
  const KharchaBottomNav({
    super.key,
    required this.index,
    required this.onSelect,
    required this.onAdd,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    // The system gesture bar already provides part of the gap.
    final bottom = inset > _margin ? inset : _margin;

    return SizedBox(
      height: _barHeight + bottom + 24,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    stops: const [0.3, 1],
                    colors: [p.scaffold, p.scaffold.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: _margin,
            right: _margin,
            bottom: bottom,
            height: _barHeight,
            child: Material(
              color: p.navBar,
              borderRadius: BorderRadius.circular(28),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    _item(0),
                    _item(1),
                    Expanded(
                      child: Center(child: _AddButton(onTap: onAdd)),
                    ),
                    _item(2),
                    _item(3),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _item(int i) {
    final d = navDestinations[i];
    final selected = i == index;
    final color = selected ? Colors.white : const Color(0xFFA4A9BD);
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: () => onSelect(i),
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: 58,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  selected ? d.selectedIcon : d.icon,
                  size: 24,
                  color: color,
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    d.label,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.1,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.lime,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: const SizedBox.square(
        dimension: 54,
        child: Icon(
          Icons.add_rounded,
          size: 30,
          color: AppColors.night,
          semanticLabel: 'Add a transaction',
        ),
      ),
    ),
  );
}
