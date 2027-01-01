import 'dart:math';

import 'package:flutter/foundation.dart' show immutable;

enum Verdict {
  /// Fits inside what is safe to spend today.
  easy,

  /// Fits in the month, but leaves less for each remaining day.
  tight,

  /// More than the month has left.
  no,
}

/// How the month stands on [today], and what that leaves to spend. Pure
/// arithmetic in paisa, so it can be tested without a database or a clock.
@immutable
class MonthOutlook {
  const MonthOutlook({
    required this.today,
    required this.spentByDay,
    this.billsDue = 0,
    this.billsPaidToday = 0,
    this.budget,
  });

  final DateTime today;

  /// Spending on each day of the month; index 0 is the 1st. Entries dated
  /// ahead of today are money already set aside, and count as spent.
  final List<int> spentByDay;

  /// Bills still to be paid before the month is out, overdue ones included.
  final int billsDue;

  /// How much of today's spending was bills. That money had been set aside, so
  /// paying it must not look like running past today's share.
  final int billsPaidToday;

  /// The ceiling on all spending this month, or null when none is set.
  final int? budget;

  int get daysInMonth => spentByDay.length;

  /// Including today.
  int get daysLeft => daysInMonth - today.day + 1;

  int get spent => spentByDay.fold(0, (a, b) => a + b);
  int get spentToday => spentByDay[today.day - 1];

  /// What the budget has left once every bill is covered.
  int? get left => budget == null ? null : budget! - spent - billsDue;

  /// Today's even share of what was left this morning, less what has gone
  /// already today. Negative once today has run past its share.
  int? get safeToday {
    final l = left;
    if (l == null) return null;
    final day = spentToday - billsPaidToday;
    return ((l + day) / daysLeft).floor() - day;
  }

  /// What each remaining day could take if [price] were spent now.
  int? perDayAfter(int price) {
    final l = left;
    return l == null ? null : max(0, l - price) ~/ daysLeft;
  }

  Verdict? verdictFor(int price) {
    final l = left;
    if (l == null) return null;
    if (price <= safeToday!) return Verdict.easy;
    return price <= l ? Verdict.tight : Verdict.no;
  }
}
