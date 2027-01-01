import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_palette.dart';
import '../../core/utils/app_date.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/buttons.dart';
import '../../data/models/models.dart';
import '../../data/models/month_outlook.dart';
import '../../providers/providers.dart';
import '../../providers/reminders_controller.dart';
import '../shell/bottom_nav.dart';
import 'edit_bill_sheet.dart';
import 'edit_budget_sheet.dart';
import 'edit_goal_sheet.dart';
import 'goal_screen.dart';
import 'widgets/bill_row.dart';
import 'widgets/budget_row.dart';
import 'widgets/goal_card.dart';

/// What is left this month, what is being saved for, and what is coming up.
/// Always about the current month.
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key});

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  /// Goals shown before "Show more".
  static const _preview = 4;

  bool _allGoals = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final today = ref.watch(todayProvider);
    final home = ref.watch(homeProvider).value;
    final goals = ref.watch(goalsProvider).value;
    final statuses = ref.watch(budgetStatusesProvider).value;
    final bills = home?.bills;

    // The first budget on all spending is the month's own, and leads the
    // screen instead of sitting in the list.
    final overall = statuses
        ?.where((s) => s.budget.categoryId == null)
        .firstOrNull
        ?.budget;
    final budgets = statuses?.where((s) => s.budget.id != overall?.id).toList();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (p.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: p.scaffold,
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              16,
              10,
              16,
              kNavBarScrollPadding,
            ),
            children: [
              if (home != null && statuses != null)
                _MonthLeft(outlook: home.outlook, budget: overall),
              _Heading(
                'Goals',
                addLabel: 'Add a goal',
                onAdd: () => EditGoalSheet.show(context),
              ),
              if (goals != null && goals.isEmpty)
                _EmptyCard(
                  text: 'Saving for something? Give it a picture and a target.',
                  action: 'Add a goal',
                  onTap: () => EditGoalSheet.show(context),
                )
              else if (goals != null) ...[
                _goalGrid(goals),
                if (goals.length > _preview)
                  ShowMoreButton(
                    hidden: goals.length - _preview,
                    expanded: _allGoals,
                    onPressed: () => setState(() => _allGoals = !_allGoals),
                  ),
              ],
              _Heading(
                'Budgets',
                addLabel: 'Add a budget',
                onAdd: () => EditBudgetSheet.show(context),
              ),
              if (budgets != null && budgets.isEmpty)
                _EmptyCard(
                  text: 'Keep one kind of spending in check, like groceries.',
                  action: 'Add a budget',
                  onTap: () => EditBudgetSheet.show(context),
                )
              else if (budgets != null)
                Material(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(28),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: [
                        for (final s in budgets)
                          BudgetRow(
                            status: s,
                            today: today,
                            onTap: () => EditBudgetSheet.show(
                              context,
                              existing: s.budget,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              _Heading(
                'Bills',
                addLabel: 'Add a bill',
                onAdd: () => EditBillSheet.show(context),
              ),
              if (bills != null && bills.isEmpty)
                _EmptyCard(
                  text:
                      'Add rent, electricity and the rest, and they are kept '
                      'out of what’s safe to spend.',
                  action: 'Add a bill',
                  onTap: () => EditBillSheet.show(context),
                )
              else if (bills != null) ...[
                for (final b in bills) BillRow(bill: b, today: today),
                const _ReminderOffer(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _goalGrid(List<Goal> goals) {
    final p = context.palette;
    final shown = _allGoals ? goals : goals.take(_preview).toList();
    return GridView.builder(
      shrinkWrap: true,
      primary: false,
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: GoalCard.height,
      ),
      itemCount: shown.length,
      itemBuilder: (context, i) => GoalCard(
        goal: shown[i],
        background: i == 0 ? p.accent : p.hero,
        onTap: () => GoalScreen.open(context, shown[i].id),
      ),
    );
  }
}

/// "Left for January", with the budget and the bills it allows for.
class _MonthLeft extends ConsumerWidget {
  const _MonthLeft({required this.outlook, required this.budget});

  final MonthOutlook outlook;
  final Budget? budget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final month = AppDate.month(outlook.today);
    final budget = this.budget;
    final left = outlook.left;
    if (budget == null || left == null) {
      return _EmptyCard(
        text:
            'Set one budget for the whole month and Kharcha works out what’s '
            'safe to spend each day.',
        action: 'Set a monthly budget',
        onTap: () => EditBudgetSheet.show(context),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                left < 0 ? 'Over for $month by' : 'Left for $month',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: p.inkSoft,
                ),
              ),
            ),
            TextButton(
              onPressed: () => EditBudgetSheet.show(context, existing: budget),
              style: TextButton.styleFrom(
                minimumSize: const Size(AppSizes.hitArea, AppSizes.hitArea),
              ),
              child: const Text('Change'),
            ),
          ],
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: AmountText(
            left.abs(),
            showDecimals: false,
            color: left < 0 ? p.expense : p.ink,
            style: const TextStyle(
              fontSize: 46,
              height: 1.1,
              fontWeight: FontWeight.w600,
              letterSpacing: -2,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          outlook.billsDue > 0
              ? 'Of ${ref.rupees(budget.limit)}, with '
                    '${ref.rupees(outlook.billsDue)} kept for bills'
              : 'Of ${ref.rupees(budget.limit)}',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: p.inkSoft,
          ),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {required this.addLabel, required this.onAdd});

  final String text;
  final String addLabel;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.titleLarge),
        ),
        IconButton(
          onPressed: onAdd,
          tooltip: addLabel,
          color: context.palette.accentText,
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    ),
  );
}

/// Offered once, under the first bills. After that it lives in Settings.
class _ReminderOffer extends ConsumerWidget {
  const _ReminderOffer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wanted = ref.watch(settingsProvider.select((s) => s.billReminders));
    if (wanted != null) return const SizedBox.shrink();
    final p = context.palette;
    final controller = ref.read(remindersProvider.notifier);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Get a reminder the day before a bill is due, and on the day.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 14),
          PrimaryButton(
            label: 'Remind me',
            onPressed: () => controller.turn(on: true),
          ),
          TextButton(
            onPressed: () => controller.turn(on: false),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: const Text('No thanks'),
          ),
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.text,
    required this.action,
    required this.onTap,
  });

  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(text, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 14),
          PrimaryButton(label: action, onPressed: onTap),
        ],
      ),
    );
  }
}
