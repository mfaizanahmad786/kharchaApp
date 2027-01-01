import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// The month as a ring: one tick per day, longer when more was spent. Today
/// is lime, days ahead with money already set aside are orange, and the day
/// being looked at is white.
class MonthDial extends StatelessWidget {
  const MonthDial({
    super.key,
    required this.size,
    required this.amounts,
    required this.today,
    required this.selected,
    required this.onSelect,
    required this.semanticValue,
    required this.child,
  });

  final double size;

  /// Spending for each day; index 0 is the 1st.
  final List<int> amounts;

  /// Days of the month, counted from 1.
  final int today;
  final int selected;
  final ValueChanged<int> onSelect;
  final String semanticValue;

  /// Sits in the middle of the ring.
  final Widget child;

  void _tap(Offset at) {
    final v = at - Offset(size / 2, size / 2);
    // Only the ring itself: a tap in the middle belongs to [child].
    if (v.distance < size * 0.3) return;
    final turn = (atan2(v.dy, v.dx) + pi / 2) / (2 * pi) % 1;
    onSelect((turn * amounts.length).round() % amounts.length + 1);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Spending for each day of the month',
      value: semanticValue,
      increasedValue: selected < amounts.length ? 'Next day' : null,
      decreasedValue: selected > 1 ? 'Previous day' : null,
      onIncrease: selected < amounts.length
          ? () => onSelect(selected + 1)
          : null,
      onDecrease: selected > 1 ? () => onSelect(selected - 1) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => _tap(d.localPosition),
        child: SizedBox.square(
          dimension: size,
          child: TweenAnimationBuilder<double>(
            tween: Tween(
              begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0,
              end: 1,
            ),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, grow, child) => CustomPaint(
              painter: _DialPainter(
                amounts: amounts,
                today: today,
                selected: selected,
                grow: grow,
              ),
              child: child,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: size * 0.17),
              child: Center(child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.amounts,
    required this.today,
    required this.selected,
    required this.grow,
  });

  final List<int> amounts;
  final int today;
  final int selected;
  final double grow;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on the 272-unit square of the design, then scaled to fit.
    final scale = size.width / 272;
    final most = amounts.take(today).fold(1, max);
    final paint = Paint()..strokeCap = StrokeCap.round;
    canvas.translate(size.width / 2, size.height / 2);

    for (var day = 1; day <= amounts.length; day++) {
      final amount = amounts[day - 1];
      final ahead = day > today;
      final angle = (day - 1) / amounts.length * 2 * pi - pi / 2;
      final direction = Offset(cos(angle), sin(angle));
      final reach = ahead ? 4.0 : 2 + max(2, amount / most * 32) * grow;

      paint
        ..strokeWidth = (day == today || day == selected ? 9 : 8) * scale
        ..color = day == selected && day != today
            ? Colors.white
            : day == today
            ? AppColors.lime
            : !ahead
            ? AppColors.dialPast
            : amount > 0
            ? AppColors.dialPlanned
            : Colors.white.withValues(alpha: 0.22);
      canvas.drawLine(
        direction * 95 * scale,
        direction * (95 + reach) * scale,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.amounts != amounts ||
      old.today != today ||
      old.selected != selected ||
      old.grow != grow;
}
