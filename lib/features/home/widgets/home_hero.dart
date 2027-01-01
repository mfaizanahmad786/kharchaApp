import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/utils/app_date.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/rolling_amount.dart';
import '../../../data/models/entry.dart';
import '../../../providers/providers.dart';
import '../../plan/edit_budget_sheet.dart';
import '../../transaction/add_transaction_sheet.dart';
import 'month_dial.dart';

/// The dark block at the top of Home: the month dial around the one number
/// that matters, and the three things people come here to do.
class HomeHero extends ConsumerWidget {
  const HomeHero({super.key, required this.data, required this.onAvatarTap});

  /// Null until the first load finishes.
  final HomeData? data;
  final VoidCallback onAvatarTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final day = ref.watch(homeDayProvider);
    final today = ref.watch(todayProvider);
    final hidden = ref.watch(settingsProvider.select((s) => s.hideAmounts));
    final name = ref.watch(settingsProvider.select((s) => s.userName));
    final days = AppDate.endOfMonth(today).day;
    final width = MediaQuery.sizeOf(context).width;
    // Leaves the arrows their full 48 either side on a narrow phone.
    final dial = (width - 108).clamp(200.0, 272.0);

    void select(int d) => ref
        .read(homeDayProvider.notifier)
        .select(DateTime(today.year, today.month, d));

    final centre = data == null ? null : _Centre.of(data!, day);

    return ColoredBox(
      color: p.hero,
      child: Stack(
        children: [
          Column(
            children: [
              SizedBox(height: MediaQuery.viewPaddingOf(context).top + 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    _RoundButton(
                      label: 'Settings',
                      color: AppColors.lime,
                      onTap: onAvatarTap,
                      child: Text(
                        name.trim().isEmpty
                            ? 'K'
                            : name.trim().characters.first.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: AppColors.night,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        AppDate.weekdayDayMonth(day),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    _RoundButton(
                      label: hidden ? 'Show amounts' : 'Hide amounts',
                      color: Colors.white.withValues(alpha: 0.14),
                      onTap: () => ref
                          .read(settingsProvider.notifier)
                          .setHideAmounts(!hidden),
                      child: Icon(
                        hidden
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 21,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: OverflowBox(
                        minWidth: 0,
                        minHeight: 0,
                        maxWidth: dial * 1.32,
                        maxHeight: dial * 1.32,
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [Color(0xBF3B40F2), Color(0x003B40F2)],
                            ),
                          ),
                          child: SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                  MonthDial(
                    size: dial,
                    amounts: data?.dialByDay ?? List.filled(days, 0),
                    today: today.day,
                    selected: day.day,
                    onSelect: select,
                    semanticValue: centre == null
                        ? ''
                        : '${AppDate.weekdayDayMonth(day)}. ${centre.top} '
                              '${centre.amount == null ? '' : ref.rupees(centre.amount!)} '
                              '${centre.bottom}',
                    child: centre == null
                        ? const SizedBox.shrink()
                        : _CentreText(centre: centre),
                  ),
                  Positioned(
                    left: 6,
                    child: _Arrow(
                      icon: Icons.chevron_left_rounded,
                      label: 'Previous day',
                      onTap: day.day > 1 ? () => select(day.day - 1) : null,
                    ),
                  ),
                  Positioned(
                    right: 6,
                    child: _Arrow(
                      icon: Icons.chevron_right_rounded,
                      label: 'Next day',
                      onTap: day.day < days ? () => select(day.day + 1) : null,
                    ),
                  ),
                  // Gives the stack the full width the arrows hang from.
                  const SizedBox(width: double.infinity),
                ],
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    for (final (kind, icon, label) in const [
                      (EntryKind.spent, Icons.north_east_rounded, 'Spent'),
                      (
                        EntryKind.received,
                        Icons.south_west_rounded,
                        'Received',
                      ),
                      (EntryKind.moved, Icons.swap_horiz_rounded, 'Move'),
                    ]) ...[
                      if (kind != EntryKind.spent) const SizedBox(width: 8),
                      Expanded(
                        child: _QuickButton(
                          icon: icon,
                          label: label,
                          onTap: () =>
                              AddTransactionSheet.show(context, kind: kind),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12 + AppRadii.sheet),
            ],
          ),

          // The rounded top of the sheet below, drawn over the dark block.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: AppRadii.sheet,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: p.scaffold,
                borderRadius: AppRadii.sheetTop,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What the middle of the dial says about the selected day.
class _Centre {
  const _Centre(
    this.top,
    this.amount,
    this.bottom, {
    this.offersBudget = false,
  });

  final String top;
  final int? amount;
  final String bottom;
  final bool offersBudget;

  factory _Centre.of(HomeData data, DateTime day) {
    final o = data.outlook;
    final spent = o.spentByDay[day.day - 1];
    if (day == o.today) {
      final safe = o.safeToday;
      if (safe == null) {
        return _Centre('Spent', spent, 'today', offersBudget: true);
      }
      if (o.left! < 0) return _Centre('Over budget by', -o.left!, 'this month');
      if (safe < 0) return _Centre('Over by', -safe, 'for today');
      return _Centre('Safe to spend', safe, 'today');
    }
    if (day.isAfter(o.today)) {
      final planned = data.bills
          .where((b) => AppDate.sameDay(b.nextDue, day))
          .fold(spent, (sum, b) => sum + b.amount);
      return planned == 0
          ? const _Centre('Nothing planned', null, 'so far')
          : _Centre('Planned', planned, 'already set aside');
    }
    final times = data.entries
        .whereType<TxnEntry>()
        .where((e) => e.view.txn.type.isExpense && e.date.day == day.day)
        .length;
    return _Centre('You spent', spent, switch (times) {
      0 => 'nothing at all',
      1 => 'once',
      _ => '$times times',
    });
  }
}

class _CentreText extends StatelessWidget {
  const _CentreText({required this.centre});

  final _Centre centre;

  static const _small = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: AppColors.onNightSoft,
  );
  static const _big = TextStyle(
    fontSize: 38,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: -1.6,
    color: Colors.white,
  );

  @override
  Widget build(BuildContext context) {
    final amount = centre.amount;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // The dial already reads this out as its value.
          ExcludeSemantics(
            child: Column(
              children: [
                Text(centre.top, style: _small),
                if (amount == null)
                  const Text('–', style: _big)
                else
                  RollingAmount(amount, showDecimals: false, style: _big),
                Text(centre.bottom, style: _small),
              ],
            ),
          ),
          if (centre.offersBudget)
            TextButton(
              onPressed: () => EditBudgetSheet.show(context),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.lime,
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Set a monthly budget'),
            ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.label,
    required this.color,
    required this.onTap,
    required this.child,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: Material(
      color: color,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox.square(
          dimension: AppSizes.hitArea,
          child: Center(child: child),
        ),
      ),
    ),
  );
}

class _Arrow extends StatelessWidget {
  const _Arrow({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onTap,
    tooltip: label,
    iconSize: 30,
    color: Colors.white,
    disabledColor: Colors.white.withValues(alpha: 0.25),
    icon: Icon(icon),
  );
}

class _QuickButton extends StatelessWidget {
  const _QuickButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: 0.14),
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 50,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                Icon(icon, size: 19, color: Colors.white),
                const SizedBox(width: 7),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
