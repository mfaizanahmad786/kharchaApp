import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_palette.dart';
import '../../core/utils/app_date.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/art_image.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/text_prompt_dialog.dart';
import '../../core/widgets/undo_toast.dart';
import '../../data/models/models.dart';
import '../../providers/providers.dart';
import '../transaction/widgets/account_picker.dart';
import 'edit_goal_sheet.dart';
import 'widgets/goal_card.dart';

enum _MenuItem { direction, pin, edit, delete }

/// One goal, full screen: how far along it is, and a quick way to move money
/// into it from an account or back out again.
class GoalScreen extends ConsumerStatefulWidget {
  const GoalScreen({super.key, required this.goalId});

  final String goalId;

  /// On the root navigator: the picture takes the whole screen.
  static Future<void> open(BuildContext context, String goalId) => Navigator.of(
    context,
    rootNavigator: true,
  ).push(MaterialPageRoute(builder: (_) => GoalScreen(goalId: goalId)));

  @override
  ConsumerState<GoalScreen> createState() => _GoalScreenState();
}

class _GoalScreenState extends ConsumerState<GoalScreen> {
  static const _steps = [100000, 500000, 1000000];

  int _amount = _steps[1];
  bool _takingOut = false;
  bool _saving = false;
  String? _accountId;

  Future<void> _other() async {
    final entered = await TextPromptDialog.show(
      context,
      title: _takingOut ? 'How much to take out?' : 'How much to add?',
      hintText: '0',
      prefixText: kCurrencySymbol,
      keyboardType: TextInputType.number,
      confirmLabel: 'Done',
    );
    final amount = Money.parse(entered ?? '') ?? 0;
    if (amount > 0) setState(() => _amount = amount);
  }

  Future<void> _move(Goal goal, Account account) async {
    setState(() => _saving = true);
    final actions = ref.read(actionsProvider);
    final overlay = Overlay.of(context, rootOverlay: true);
    final amount = _amount;
    final takingOut = _takingOut;
    final id = await actions.addGoalMove(
      goalId: goal.id,
      accountId: account.id,
      amount: takingOut ? -amount : amount,
      date: DateTime.now(),
    );
    HapticFeedback.mediumImpact();
    UndoToast.show(
      overlay,
      '${takingOut ? 'Took out' : 'Added'} ${Money.tidy(amount)}',
      onUndo: () => actions.deleteGoalMove(id),
    );
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _delete(Goal goal) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${goal.name}?'),
        content: Text(
          goal.contributed > 0
              ? '${ref.read(settingsProvider).hideAmounts ? 'The money' : Money.tidy(goal.contributed)} '
                    'you added goes back to the accounts it came from.'
              : 'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Delete', style: TextStyle(color: ctx.palette.expense)),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    Navigator.of(context).pop();
    await ref.read(actionsProvider).deleteGoal(goal.id);
  }

  void _onMenu(_MenuItem item, Goal goal) {
    switch (item) {
      case _MenuItem.direction:
        setState(() => _takingOut = !_takingOut);
      case _MenuItem.pin:
        ref.read(actionsProvider).setPinnedGoal(goal.id, pinned: !goal.pinned);
      case _MenuItem.edit:
        EditGoalSheet.show(context, existing: goal);
      case _MenuItem.delete:
        _delete(goal);
    }
  }

  /// What is left to do, in the most useful terms the goal allows.
  String _ahead(Goal goal, DateTime today) {
    if (goal.remaining == 0) return 'You made it';
    final monthly = goal.monthlyNeeded(today);
    if (monthly != null) return '${ref.rupees(monthly)} a month';
    return '${ref.rupees(goal.remaining)} to go';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final goal = ref
        .watch(goalsProvider)
        .value
        ?.where((g) => g.id == widget.goalId)
        .firstOrNull;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final balances = ref.watch(homeProvider).value?.balances ?? const {};
    // Savings come from the fullest account unless another is chosen.
    final account =
        accounts.where((a) => a.id == _accountId).firstOrNull ??
        accounts.fold<Account?>(
          null,
          (best, a) =>
              best == null || (balances[a.id] ?? 0) > (balances[best.id] ?? 0)
              ? a
              : best,
        );
    final tooMuch = goal != null && _takingOut && _amount > goal.saved;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: p.accent,
        body: goal == null
            ? const SizedBox.shrink()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: MediaQuery.viewPaddingOf(context).top + 8),
                  _TopBar(
                    goal: goal,
                    takingOut: _takingOut,
                    onMenu: (item) => _onMenu(item, goal),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Your goal',
                          style: TextStyle(
                            fontSize: 16,
                            color: Color(0xFFE3E4FF),
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            goal.name,
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 48,
                              height: 1.1,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -2,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: FittedBox(
                        child: ArtImage(
                          iconName: goal.iconName,
                          color: Colors.white,
                          size: 300,
                        ),
                      ),
                    ),
                  ),
                  _panel(goal, account, balances[account?.id] ?? 0, tooMuch),
                ],
              ),
      ),
    );
  }

  Widget _panel(Goal goal, Account? account, int balance, bool tooMuch) {
    final custom = !_steps.contains(_amount);
    final deadline = goal.deadline;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.night,
        borderRadius: AppRadii.sheetTop,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    AmountText(
                      goal.saved,
                      showDecimals: false,
                      color: Colors.white,
                      style: const TextStyle(
                        fontSize: 42,
                        height: 1,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -1.8,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'of ${ref.rupees(goal.target, symbol: false)}',
                      style: const TextStyle(
                        fontSize: 17,
                        color: AppColors.onNightSoft,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              GoalBar(progress: goal.progress, height: 18),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      deadline == null
                          ? '${(goal.progress * 100).floor()}% saved'
                          : '${(goal.progress * 100).floor()}%, by ${AppDate.shortDay(deadline)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _ahead(goal, ref.watch(todayProvider)),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.lime,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  for (final step in _steps) ...[
                    Expanded(
                      child: _Step(
                        label: Money.format(
                          step,
                          symbol: false,
                          decimals: false,
                        ),
                        selected: _amount == step,
                        onTap: () => setState(() => _amount = step),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: _Step(
                      label: 'Other',
                      selected: custom,
                      onTap: _other,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              PrimaryButton(
                label: tooMuch
                    ? 'More than you have saved'
                    : '${_takingOut ? 'Take out' : 'Add'} ${Money.tidy(_amount)}',
                background: AppColors.lime,
                foreground: AppColors.night,
                onPressed: account == null || tooMuch || _saving
                    ? null
                    : () => _move(goal, account),
              ),
              TextButton(
                onPressed: account == null
                    ? null
                    : () async {
                        final id = await AccountPicker.show(
                          context,
                          title: _takingOut ? 'Goes into' : 'Comes out of',
                          selectedId: account.id,
                        );
                        if (id != null) setState(() => _accountId = id);
                      },
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.onNightSoft,
                  minimumSize: const Size(48, 48),
                ),
                child: Text(
                  account == null
                      ? 'Add an account in Settings first'
                      : '${_takingOut ? 'Goes into' : 'Comes out of'} '
                            '${account.name}, which has ${ref.rupees(balance)}',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.goal,
    required this.takingOut,
    required this.onMenu,
  });

  final Goal goal;
  final bool takingOut;
  final ValueChanged<_MenuItem> onMenu;

  @override
  Widget build(BuildContext context) {
    final style = IconButton.styleFrom(
      backgroundColor: Colors.white.withValues(alpha: 0.18),
      foregroundColor: Colors.white,
      fixedSize: const Size.square(48),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            tooltip: 'Back',
            style: style,
            icon: const Icon(Icons.chevron_left_rounded, size: 28),
          ),
          PopupMenuButton<_MenuItem>(
            tooltip: 'Goal options',
            style: style,
            icon: const Icon(Icons.more_horiz_rounded),
            onSelected: onMenu,
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _MenuItem.direction,
                child: Text(takingOut ? 'Add money' : 'Take money out'),
              ),
              PopupMenuItem(
                value: _MenuItem.pin,
                child: Text(goal.pinned ? 'Stop showing first' : 'Show first'),
              ),
              const PopupMenuItem(
                value: _MenuItem.edit,
                child: Text('Edit goal'),
              ),
              const PopupMenuItem(
                value: _MenuItem.delete,
                child: Text('Delete goal'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? Colors.white : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          width: 1.5,
          color: selected ? Colors.white : const Color(0xFF6A7088),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 50,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: selected ? AppColors.night : Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
