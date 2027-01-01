import 'dart:math';
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_fonts.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/utils/app_date.dart';
import '../../../core/utils/money.dart';

/// The month's running total as a filled line, over a dotted one for the month
/// before. Touch or drag to read any day.
class MonthChart extends StatefulWidget {
  const MonthChart({
    super.key,
    required this.month,
    required this.current,
    required this.previous,
    required this.isCurrentMonth,
    required this.hideAmounts,
  });

  final DateTime month;

  /// Running totals, one per day from the 1st. [current] stops at the last day
  /// that has happened.
  final List<int> current;
  final List<int> previous;
  final bool isCurrentMonth;
  final bool hideAmounts;

  static const height = 184.0;

  @override
  State<MonthChart> createState() => _MonthChartState();
}

class _MonthChartState extends State<MonthChart> {
  int? _touched;

  static const _inset = 16.0;

  @override
  void didUpdateWidget(MonthChart old) {
    super.didUpdateWidget(old);
    if (old.month != widget.month) _touched = null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final last = widget.current.length - 1;
    final index = min(_touched ?? last, last);
    final day = DateTime(widget.month.year, widget.month.month, index + 1);
    final previousMonth = AppDate.month(AppDate.addMonths(widget.month, -1));
    final amount = widget.hideAmounts
        ? '$kCurrencySymbol••••'
        : Money.format(widget.current[index], decimals: false);

    return LayoutBuilder(
      builder: (context, c) {
        final slots = max(widget.current.length, widget.previous.length);
        final days = max(slots, AppDate.endOfMonth(widget.month).day);
        void touch(Offset at) {
          final t = (at.dx - _inset) / (c.maxWidth - 2 * _inset);
          setState(() => _touched = (t * (days - 1)).round().clamp(0, last));
        }

        return Semantics(
          label:
              'Running total for ${AppDate.month(widget.month)} '
              'against $previousMonth',
          value: '${AppDate.dayMonth(day)}, $amount',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => touch(d.localPosition),
            onHorizontalDragUpdate: (d) => touch(d.localPosition),
            child: CustomPaint(
              size: Size(c.maxWidth, MonthChart.height),
              painter: _ChartPainter(
                current: widget.current,
                previous: widget.previous,
                days: days,
                index: index,
                inset: _inset,
                label: _touched == null && widget.isCurrentMonth
                    ? 'Today'
                    : '${AppDate.dayMonth(day)}  $amount',
                previousLabel: widget.previous.last > 0 ? previousMonth : null,
                palette: p,
                textScaler: MediaQuery.textScalerOf(context),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.current,
    required this.previous,
    required this.days,
    required this.index,
    required this.inset,
    required this.label,
    required this.previousLabel,
    required this.palette,
    required this.textScaler,
  });

  final List<int> current;
  final List<int> previous;
  final int days;
  final int index;
  final double inset;
  final String label;
  final String? previousLabel;
  final AppPalette palette;
  final TextScaler textScaler;

  @override
  void paint(Canvas canvas, Size size) {
    final top = max(1, max(current.last, previous.last));
    // Room above for the previous month's name and for the touched day.
    const ceiling = 42.0;
    final floor = size.height - 6;
    Offset at(List<int> totals, int i) => Offset(
      inset + i / (days - 1) * (size.width - 2 * inset),
      floor - totals[i] / top * (floor - ceiling),
    );
    Path line(List<int> totals) {
      final path = Path()..moveTo(at(totals, 0).dx, at(totals, 0).dy);
      for (var i = 1; i < totals.length; i++) {
        path.lineTo(at(totals, i).dx, at(totals, i).dy);
      }
      return path;
    }

    final blue = palette.accentText;
    final now = line(current);
    final area = Path.from(now)
      ..lineTo(at(current, current.length - 1).dx, size.height)
      ..lineTo(inset, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [blue.withValues(alpha: 0.32), blue.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );

    if (previousLabel != null) {
      final dots = Paint()
        ..color = palette.inkSoft
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round;
      for (final metric in line(previous).computeMetrics()) {
        for (var d = 0.0; d < metric.length; d += 8) {
          canvas.drawPoints(PointMode.points, [
            metric.getTangentForOffset(d)!.position,
          ], dots);
        }
      }
    }

    canvas.drawPath(
      now,
      Paint()
        ..color = blue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final point = at(current, index);
    canvas
      ..drawCircle(point, 8.5, Paint()..color = palette.ink)
      ..drawCircle(point, 5.5, Paint()..color = AppColors.lime);

    Rect? nameBox;
    if (previousLabel != null) {
      final name = _text(previousLabel!, palette.inkSoft, FontWeight.w500);
      final end = at(previous, previous.length - 1);
      final origin = Offset(
        size.width - inset - name.width,
        max(0, end.dy - name.height - 8),
      );
      nameBox = origin & name.size;
      name.paint(canvas, origin);
    }

    final tip = _text(label, palette.scaffold, FontWeight.w600);
    final box = Size(tip.width + 22, tip.height + 10);
    final left = (point.dx - box.width / 2).clamp(
      inset,
      size.width - inset - box.width,
    );
    // Under the line's end when there is room, otherwise over it, and never
    // on top of the other month's name.
    var rect = Offset(left, point.dy + 16) & box;
    if (rect.bottom > size.height) {
      rect = Offset(left, point.dy - 16 - box.height) & box;
    }
    if (nameBox != null && rect.overlaps(nameBox)) {
      rect =
          Offset(left, min(nameBox.bottom + 4, size.height - box.height)) & box;
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(12)),
      Paint()..color = palette.ink,
    );
    tip.paint(canvas, rect.topLeft + const Offset(11, 5));
  }

  TextPainter _text(String text, Color color, FontWeight weight) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: AppFonts.family,
        fontSize: 13,
        fontWeight: weight,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
  )..layout();

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.current != current ||
      old.previous != previous ||
      old.index != index ||
      old.label != label ||
      old.palette != palette ||
      old.textScaler != textScaler;
}
